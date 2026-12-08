class_name SimDecision
extends RefCounted
## On-ball decision making (PLAN.md §4.2).
##
## Candidates are generated, each is scored as
##   success x gain - (1 - success) x risk_weight x loss
## and one is chosen by softmax, never by argmax. Deterministic argmax selection
## is the most common way this kind of engine ends up feeling robotic; the
## temperature falls with the decisions attribute, so better decision-makers
## more often pick the genuinely best option and weaker ones make
## plausible-but-wrong choices.
##
## All values are in goal-probability units, so expected threat, expected goals
## and the counter-attacking threat conceded on a turnover are directly
## comparable.
##
## This class is the core: the actions, generation, scoring and selection. The
## candidates and the models they are priced with live beside it in
## `sim/decision/`: `SimShotOptions`, `SimPassOptions`, `SimPassModel`,
## `SimCarryOptions`, `SimCarryModel`, `SimHoldOptions`, `SimPossessionValue`,
## and `SimExecution`, which carries the chosen action out.

## `FEINT` is appended: the enum's numbers index the lost/calib tallies and
## the probes' name tables.
enum Action { HOLD, DRIBBLE, GROUND_PASS, LOFTED_PASS, THROUGH_BALL, CROSS, SHOOT, CLEAR, SET, DUMMY, FEINT }

## Slots of `_parts`, which is what a success model leaves behind for the tally.
##
## Named for what they mean rather than for either model's internals, so the two
## can share a table. A ball in the air has no `IN_TIME` and no `LANE` -- it
## cannot be cut out along the ground, which is the whole difference between it
## and a pass -- and a ball on the floor has no `CONTROL`, because a first touch
## does not decide whether a pass arrives; see `receiver_touch`. Each comes back
## as 1.0 for the model that does not have it rather than as a gap.
const PART_SPACE := 0
const PART_IN_TIME := 1
const PART_LANE := 2
const PART_CONTROL := 3
const PART_STRUCK := 4
const PARTS := 5

## What the last success model computed, and the same per candidate, written as
## each one is appended so index i means candidate i. Both are scratch, reused
## every decision.
static var _parts := PackedFloat32Array()
static var cand_parts := PackedFloat32Array()
## Instruments only: a pass on a ball still arriving keeps the parts of its
## price as struck after the touch, as `set_parts` beside `set_success`
## (`tools/_after_touch_probe.gd`).
static var debug_set_parts := false


## Files the factors of the success just computed. Called by the two success
## models; picked up by `keep_parts` when the candidate they belong to is
## appended.
static func note_parts(space: float, in_time: float, lane: float, control: float, struck: float) -> void:
	if _parts.size() != PARTS:
		_parts.resize(PARTS)
	_parts[PART_SPACE] = space
	_parts[PART_IN_TIME] = in_time
	_parts[PART_LANE] = lane
	_parts[PART_CONTROL] = control
	_parts[PART_STRUCK] = struck


## Attaches them to the candidate that has just gone on the list.
static func keep_parts() -> void:
	var at := (candidates.size() - 1) * PARTS
	if cand_parts.size() < at + PARTS:
		cand_parts.resize(at + PARTS)
	for k in PARTS:
		cand_parts[at + k] = _parts[k] if _parts.size() == PARTS else 1.0
	if debug_set_parts and SimPassModel.lane_kinds.size() == 4:
		candidates[-1]["lane_kinds"] = SimPassModel.lane_kinds.duplicate()

## The named factors that went into the candidate being built, and the same per
## candidate, on the pattern `_parts` and `cand_parts` set above.
##
## `SimAblation` takes a term back out of a score rather than rebuilding the
## candidate without it, which it could not do: candidate generation draws from
## `ctx.rng`, so a second pass through it would move the match. A factor applied
## here is therefore recorded here, and the instrument subtracts or divides it
## back out at the point `score_of` uses it.
##
## Both are scratch and both cost one boolean test when nobody is measuring.
static var _factors := PackedFloat32Array()
static var _cand_factors := PackedFloat32Array()


## Files one named factor of the candidate being built. Multiplicative priors are
## recorded as themselves; a factor that scales only part of a term is recorded
## as the amount it contributed, because dividing the whole term by it would take
## out everything else added alongside.
static func note_factor(slot: int, v: float) -> void:
	if not SimAblation.enabled:
		return
	if _factors.size() != SimAblation.FACTORS:
		_clear_factors()
	_factors[slot] = v


## Attaches them to the candidate that has just gone on the list, and blanks the
## scratch so the next candidate starts from a term it does not have rather than
## from the last one's.
static func keep_factors() -> void:
	if not SimAblation.enabled:
		return
	if _factors.size() != SimAblation.FACTORS:
		_clear_factors()
	var at := (candidates.size() - 1) * SimAblation.FACTORS
	if _cand_factors.size() < at + SimAblation.FACTORS:
		_cand_factors.resize(at + SimAblation.FACTORS)
	for k in SimAblation.FACTORS:
		_cand_factors[at + k] = _factors[k]
	_clear_factors()


static func _clear_factors() -> void:
	_factors.resize(SimAblation.FACTORS)
	for k in SimAblation.FACTORS:
		_factors[k] = SimAblation.neutral_of(k)


## What one term contributed to one candidate, for the instrument to take out.
static func _undo(index: int, term: int) -> float:
	if term < 0 or index < 0:
		return 1.0
	var slot: int = SimAblation.TERM_SLOT[term]
	if slot < 0:
		return 1.0
	var at := index * SimAblation.FACTORS + slot
	if at < 0 or at >= _cand_factors.size():
		return SimAblation.neutral_of(slot)
	return _cand_factors[at]


## The kinds whose `success` is a product of the five factors above.
static func is_pass(action: int) -> bool:
	return action == Action.GROUND_PASS or action == Action.THROUGH_BALL \
		or action == Action.LOFTED_PASS or action == Action.CROSS

## Softmax temperature bounds, as a fraction of the spread of candidate scores.
## Low temperature means near-optimal play.
const TEMP_POOR := 0.55
const TEMP_GOOD := 0.11
## The success below which a candidate is not drawn at all, by the decisions
## attribute.
##
## A softmax never puts anything at zero, and a list of eighteen has a tail of
## balls priced at nothing -- a 28 m pass to a marked centre-half at `succ 0.000`
## carried 0.15% (seed 2, t695, 1.0 v 1.0, owner's bookmark). One in six
## hundred, and a side makes several hundred decisions a match, so the pick a
## footballer never makes landed once or twice a match and looked like this
## every time.
##
## On success, not on share. A floor at a share of the best option's weight
## (0.12, tried) cut the same tail and, with it, every forward pass sitting at
## 2-8% against a hold at 45%: over five matches box touches went 6.5 to 4.3 a
## team while completion rose. The near-tie is still the coin's
## (`docs/INVARIANTS.md`); what is cut is the ball that will not arrive, and a
## better decision-maker cuts deeper. Not the shot: its `success` is the chance
## of a goal, a different currency, and a long shot at 0.05 is a real option.
##
## Raised to 0.30-0.45 (with the beat off the passes) it kept the ball longer
## still and cost the final ball: over sixty matches through-ball assists fell
## 38 to 30 and scrambles rose from 37% to 46% of goals. Left low.
const SUCCESS_FLOOR_POOR := 0.05
const SUCCESS_FLOOR_GOOD := 0.15
## And a share floor beside it, low. The success floor cannot see the ball the
## owner marked next: a lofted 28 m ball back to the marked centre-half at
## `succ 0.36`, drawn at 2.2% of the hold's weight over a hold at 97% and a
## forward pass at 65% (seed 2, t695 again). At 0.12 of the best this floor
## cut the forward balls at 4-8% too; at 0.05 for the best decision-maker it
## cuts the one-in-fifty and leaves them. The same kinds as the success floor,
## `_floored_kind`: applied to every kind it took shots from 4.1 a team to 2.9
## and offsides from 1.1 to 0.3 over five matches, because the engine takes
## most of its shots and balls in behind from the tail -- a 2-5% option against
## a hold. That they live there is the attack's problem to fix by pricing them,
## not a floor's to hide.
const SHARE_FLOOR_POOR := 0.005
const SHARE_FLOOR_GOOD := 0.05
## How far a dribbler knocks it when he is running away from a challenge rather
## than carrying it. Long enough that the man on his back has to win a foot race
## for it instead of reaching round him for it.
const BURST_DISTANCE := 9.0
## How far in front of himself a man puts the ball when he is not trying to go
## anywhere with it. The smallest touch the engine has: `SimTouch.dribble`'s own
## floor, a ball kept inside the width of his own stride.
##
## It is the size that makes the hold the option it was scored as. See
## `SimExecution.play_hold` -- and note that it is a *rate* only for the carry, deliberately
## not here. A hold does not grow with his pace, because a man who wants the ball
## to stay where it is does not push it further for running faster.
##
## The constant never did grow with his pace. The strike did, for as long as the
## hold went out through `SimTouch.dribble`, which adds the carrier's own speed
## to every touch because a carry is a distance measured against a moving man.
## `SimTouch.settle` is the same distance measured against the grass, which is
## the frame `SimHoldOptions.add_hold` scores in.
const HOLD_AHEAD := SimTouch.DRIBBLE_AHEAD_FLOOR
## The share of the dribbling tax a carry pays with nobody near. See
## `SimCarryOptions.add_dribbles`.
const CARRY_SKILL_FLOOR := 0.25
const CLOSE_CONTROL_FAR := 22.0
const CLOSE_CONTROL_NEAR := 6.0
const CLOSE_CONTROL_TOUCH := 1.6
## Where a pass stops being a thing you can play along the grass.
##
## These two numbers, and the lofted pass's own threshold, are the whole of the
## rule that a longer ball is a higher ball. Below the lofted threshold the only
## pass on offer is along the ground; between it and the ground limit both are
## generated and the softmax chooses; past the ground limit the ball in the air
## is the only pass there is. Nothing weights one against the other by distance —
## the share of passes that are lofted rises with length because that is which
## options exist, which is also how it works on a pitch.
##
## Thirty-two metres is already a driven ball rather than a pass, and the ground
## limit sat at thirty-eight, which is a ball nobody hits along the floor. Past
## the lofted limit it is not a pass at all, it is a clearance, and `SimHoldOptions.add_clear`
## is where those live.
## The driven ball: how much of the lane it buys back by being in the air over the
## middle of its journey, how much firmer it is struck than the roller beside it,
## and what the receiver pays for taking a ball that arrives at that pace.
##
## `docs/THE_FOOTBALL.md` 26. The strike was already built -- `ground_launch` lofts
## anything above `SimBallistics.DRIVE_FROM` and solves the hops -- and what was
## missing was the reason to choose one: the score priced it as a roller, so the
## engine drove balls without ever deciding to. It is a second candidate beside the
## rolled one rather than a replacement for it, because the choice between them is
## the football, and the softmax is what makes it.
## What a shot struck at a flat-out run is worth against the same shot standing
## still, and what is left of a man's finish when his legs have gone. The two
## things `expected_goals` could not see; see the note where they are applied.


## How much of the pass model's failure is one cause wearing three hats.
##
## `docs/THE_FOOTBALL.md` 24, and the entry is explicit that a scale factor is the
## wrong answer -- `which factor knew` would read a third constant exactly the same
## way. The defect is the *shape*: `space`, `lane` and `struck` are multiplied as
## though they were independent, and they are not. One defender standing in the
## line lowers `lane` and lowers `space`, because he is also the man who gets
## there; a passer under pressure strikes it worse, and pressure is what put the
## defender there in the first place. Multiplying three views of one cause charges
## for it three times, which is why the model is under-confident on exactly the
## balls that have a defender near them and calibrated on the ones that do not.
##
## The rule: combine them along the line from their product to their minimum. At
## `CORRELATED` 0 this is the plain product and nothing changes; at 1 it is the
## worst factor alone, which is what perfectly-shared failure means -- one cause,
## priced once. In between it is the geometric interpolation, which keeps it a
## probability, keeps it monotone in each term, and cannot be mimicked by any
## constant because how far the product sits below the minimum depends on how many
## of the three are biting at once. Three balls with the same product and different
## spreads now come out differently, which is the whole claim.
##
## `in_time` stays outside it: it is a fact about the receiver's legs, not about
## the defender, and it is the one term here with a different cause.
## **Measured, and it is not the answer.** Built and run over twenty seeds at
## `CORRELATED` 0.45: goals fell 4.08 to 3.24 and shots 5.61 to 4.87, and the
## calibration it exists to fix **did not move** — the bottom bucket still said
## 0.12 for balls that arrived 52% of the time, against 0.11 and 52% before. So
## the residual under-confidence is not the three terms sharing a cause, or not
## mostly; whatever it is survives pricing that cause once. Left here, wired to
## nothing, because the next person to read 24 will reach for exactly this and the
## fact that it has been tried is the useful part.
const CORRELATED := 0.45


static func _joint(a: float, b: float, c: float) -> float:
	var product := a * b * c
	var worst: float = minf(a, minf(b, c))
	if product <= 0.0 or worst <= 0.0:
		return product
	# product^(1-k) * worst^k, written as a log-lerp so the exponent is explicit.
	return exp(lerpf(log(product), log(worst), CORRELATED))


## The feint as a candidate (`SimCarryOptions.add_feint`): how long the body is sold before
## the ball moves. A quarter of a second is a dropped shoulder, and it is what
## the act costs against knocking it past him at once.
const FEINT_HOLD := 0.25
## The share of the way to a clear lane a driven ball earns by being off the
## floor mid-flight (`SimPassModel.pass_success`). 0.55 was set while the man in
## the lane was never sent to it; once he was (`SimChase.leg_point`), balls
## priced 0.7 on the lane arrived as if 0.58, and 0.4 is what the explored balls
## read (`tools/_pass_explore_probe.gd`, 24). A tuning constant, §11.1.1.
const DRIVEN_LANE := 0.4
const DRIVEN_PACE := 1.9
## What a trivela keeps of the success it was priced at. The outside of the
## boot is the harder surface, and `SimTouch.TRIVELA_SIGMA` charges the strike
## the same fact; this is the half the decision sees, so the flipped bend is a
## fallback and not a free second lane.
const TRIVELA_CONTROL := 0.85
const LOFTED_FROM := 24.0
const MAX_GROUND_PASS := 32.0
## How much grass a touch has to leave between the ball and the line. A ball
## that stops exactly on the paint is a ball nobody can do anything with.
const LINE_MARGIN := 1.2
## The switch of play: how far across the pitch a man has to be to count as
## one, and how much grass around him counts as free (`SimPassOptions.shortlist`
## keeps a slot for him).
const SWITCH_ACROSS := 12.0
const SWITCH_FREE_RADIUS := 8.0


## Scratch candidate list, reused so the decision path allocates as little as
## possible. Candidates are dictionaries; there are rarely more than 30.
static var candidates: Array[Dictionary] = []
## Experiment switch: every option charged, the same way, the chance that
## whoever has the ball after it loses it before he can play it on -- the
## receiver at the pass's arrival, the man himself where his carry or hold
## leaves him. Read off the time he will have there (`receiver_time`; a man
## with no time at the arrival lost it inside 2 s 38% of the time,
## `tools/_follow_loss_probe.gd`) and the way out he will have: the best
## teammate he could find from that point, by how clear the line to him is and
## how free he is (`outlet_quality`). A man about to be shut down with a wall
## to play off is cheap to give it to; one with nobody is the turnover he is.
## 1 since 2026-10-19; 0 is the engine before it.
static var onward_scale := 1.0
## Experiment switch: the hold is worth at least the ball itself where he
## stands (`SimPossessionValue.possession_value`), not only the best option
## a moment later. False is the football.
static var hold_keeps := false
## Experiment switch: a shot that does not score is not charged as a turnover
## in open play. Off, its loss -- their ball at the restart -- carries the
## exposure of our line and the stretch to the restart, the costs of being
## countered, up to 2.5 and 2.0: a 29 m shot priced 0.17 was charged 0.155
## for missing, three times their ball at a goal kick, and lost to holding it
## (`1v1-chased`). On, it is their ball at the restart: a goal kick or the
## keeper's, with time for the side to recover. On since 2026-10-22.
static var shot_restart := true
## Experiment switch: a carry's onward loss is the man on him taking it at his
## next decision, where the carry leaves him (`_carry_onward`), not the
## receiver's clock and outlet `onward_loss` reads for everyone else. In
## keep-ball a carry under pressure was charged 1.4% for the next decision,
## which lost it 10.6%. False is the shared reading.
static var carry_onward := false
## Experiment switch: a carry's onward loss is the men closing on him being on
## him before he can get the next ball away, where the touch leaves him
## (`_carry_pressed`): the press the pass he plays there will be charged
## (`SimPassModel.press_cut`), read a touch early. Without it the carry was
## charged the receiver's clock and outlet, which read his way out with the
## man closing on him left where he stands: on the flank
## (`tools/_flank_drill.gd --rows`) a carry with a man closing inside 3.6 m
## was charged 0.01-0.03 for what followed, 0.13-0.33 of them were lost
## before he played it on, and the pass he had went from 0.79 to 0.58 in the
## one touch. On since 2026-12-07; false is the shared reading.
static var carry_pressed := true
## Experiment switch: at a dead ball the way out is read with the press set
## off. The other side stands where the law and its press front hold it and
## goes at the kick, so a teammate free now is not free when the ball is
## played on to him: his freedom is read when it would get there, after the
## ball reaches the man it is for and the onward ball's own travel
## (`outlet_quality`'s `ahead`), as `receiver_time` already reads the man it
## is for. And the press that follows takes the man he plays it on to as
## well: the side keeps it if both keep it, the second read the same way
## when the ball gets to him. Only the men the restart holds in the kicking
## side's half are the press (`_free_when_there`): a long ball's second ball
## is won among their back line, defending where it stands. In open play
## the press stands where it presses from, and the outlet is read as it
## stands. Off, a short goal kick against a press priced the centre-half's
## way out 1.00 (his full-back 12-16 m clear at the kick) and its onward
## loss 0.00, and the first two men lost it 44% of the time
## (`tools/_goal_kick_price_probe.gd`). On, 0.41; the long ball's 0.16, and
## none of 14 won was lost after. Short 100% -> 65% against a press; the
## balanced plan and `branch` unchanged. On since 2026-10-25; false is the
## outlet as it stands.
static var restart_press := true
## Experiment switch: a ball into the wall priced for its return
## (`SimExecution.one_two_gain`) leaves the wall that return as his way out --
## the passer where it is played to, past his marker -- not the passer where
## he stands, behind the man about to follow him. In `wall-pass` the ball into
## the striker was charged 13-15% for his losing it before he played it on;
## forced in 400 trials he lost it before playing it on 0 times. On since
## 2026-10-21; false reads teammates where they stand.
static var one_two_outlet := true
## Experiment switch: on a ball still arriving, the touch to take it down is
## worth the carries he will have once it is down (`_after_touch`), as well as
## the options on the list played a moment later. On a moving ball no carry is
## offered (`SimCarryOptions.add_dribbles`), so the touch could only ever defer
## to a pass: in a match (seed 1, t25369) a striker through on goal from a
## one-two scored the touch -0.010 and gave it back 5 m behind him. On since
## 2026-10-21; false is the list alone.
static var touch_then_carry := true
## The carries a man taking a moving ball down will have, priced as if it were
## at his feet, and the long balls only the touch turns him for
## (`SimPassOptions._after_touch_only`); read only by the touch's
## continuation (`hold_score`).
static var _after_touch: Array[Dictionary] = []
## Set by `_score_all` when one of `_after_touch` is the touch's continuation.
static var _continuation := {}
## The candidate the touch's continuation was read off at the last pick, or
## -1; for instruments (`tools/_after_touch_probe.gd`).
static var hold_best := -1
## Experiment switch: the touch is worth what he will play once it is down
## as he picks it -- every option after the touch, weighted by the softmax
## the pick draws from -- not the best of them. Off, the best: the lane that
## happens to look open at that instant, so in four matches a take-down was
## priced on a pass at 0.94 that was 0.71 on his list at his next decision,
## where over every ball on the list the same moments dropped 0.43 -> 0.35
## (`tools/_after_touch_probe.gd`). On since 2026-10-27; false is the best
## of the list.
static var hold_expected := true
## The options after the touch, their pick weights (summing to 1) and the
## term each was undone by, filled by `_score_all` for `hold_score` when
## `hold_expected`.
static var _hold_list: Array[Dictionary] = []
static var _hold_weights := PackedFloat32Array()
static var _hold_undo := PackedFloat32Array()
static var _hold_scores := PackedFloat32Array()


static func onward_loss(ctx: SimContext, player: SimPlayer, c: Dictionary) -> float:
	var action := int(c["action"])
	var holder := player
	var point: Vector3 = c["end"]
	var after: float
	match action:
		Action.GROUND_PASS, Action.THROUGH_BALL, Action.LOFTED_PASS:
			var tid := int(c.get("target", -1))
			if tid < 0:
				return 0.0
			holder = ctx.players[tid]
			point = c["point"]
			after = float(c["flight"]) if c.has("flight") \
				else _pass_travel(ctx, SimConsts.horizontal_length(point - ctx.ball.pos), player.team)
		Action.DRIBBLE, Action.FEINT, Action.SET, Action.HOLD:
			after = float(c.get("seconds", player.touch_cooldown_length()))
			if carry_onward and action == Action.DRIBBLE and c.has("landing"):
				return clampf(_carry_onward(ctx, player, c) * onward_scale, 0.0, 0.9)
			if carry_pressed and action == Action.DRIBBLE and c.has("landing"):
				return clampf(_carry_pressed(ctx, player, c) * onward_scale, 0.0, 0.9)
		_:
			return 0.0
	var t := SimPassModel.receiver_time(ctx, player, point, after)
	var pressed := restart_press and not ctx.in_play
	var outlet := outlet_quality(ctx, holder, point, after if pressed else -1.0)
	if one_two_outlet and c.has("return_to"):
		outlet = maxf(outlet, _return_quality(ctx, holder, point, c["return_to"]))
	var lost := _lost_before_on(t, holder, outlet)
	if pressed and _outlet_mate >= 0:
		# And the man he would play it on to, when it gets to him.
		var next := ctx.players[_outlet_mate]
		var t_next := _outlet_time
		var next_out := outlet_quality(ctx, next, next.pos, _outlet_at)
		lost = 1.0 - (1.0 - lost) * (1.0 - _lost_before_on(t_next, next, next_out))
	return clampf(lost * onward_scale, 0.0, 0.9)


## The soonest an opponent can be on `m` once the ball gets to him `at`
## seconds from now, the press set off now: the men in his side's half, where
## a restart holds the press (`SimSetPiece.gk_press_front`), run at him from
## now, the men in their own half from where they stand. `restart_press`.
static func _free_when_there(ctx: SimContext, m: SimPlayer, at: float) -> float:
	var soonest := INF
	var dir := ctx.pitch.attack_dir(m.team)
	for oid in ctx.opponent_ids(m.team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		var seen := SimPerception.believed_pos(ctx, m, o)
		if SimConsts.horizontal_length(seen - m.pos) > SimContext.TIME_FREE_RANGE:
			continue
		var t := SimValueField.time_to_arrive_from(o, seen, m.pos, o.reaction)
		if seen.x * dir < 0.0:
			t -= at
		soonest = minf(soonest, t)
	return soonest


## The chance a man with `t` seconds before an opponent is on him, and the
## way out `outlet`, loses it before he plays it on.
static func _lost_before_on(t: float, holder: SimPlayer, outlet: float) -> float:
	return clampf(0.36 - 0.18 * t, 0.04, 0.42) * lerpf(1.25, 0.8, holder.attrs.first_touch) \
		* (1.0 - outlet)


## The one-two's return as the wall's way out: how clear the line from him to
## where it is played is, as `outlet_quality` reads a line, the runner free
## (he is running into the grass past his marker). `one_two_outlet`.
static func _return_quality(ctx: SimContext, holder: SimPlayer, point: Vector3, to: Vector3) -> float:
	var line := SimConsts.horizontal(to - point)
	var d := line.length()
	if d < 1e-3:
		return 0.0
	var u := line / d
	var near := INF
	for oid in ctx.opponent_ids(holder.team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		var rel := SimConsts.horizontal(o.pos - point)
		var along := clampf(rel.dot(u), 0.0, d)
		near = minf(near, (rel - u * along).length())
	return clampf((near - 0.8) / 2.5, 0.0, 1.0)


## Where a carry leaves him, he decides again with the man on him following
## him there: his take over the next touch's time, as the carry itself
## was priced (`SimDuel.take_chance`). `carry_onward`.
static func _carry_onward(ctx: SimContext, player: SimPlayer, c: Dictionary) -> float:
	var challenger := ctx.nearest_challenger(player)
	if challenger == null:
		return 0.0
	var landing: Vector3 = c["landing"]
	var when := float(c.get("when", player.touch_cooldown_length()))
	# He follows: as far along the carry as he can run in its time, which for a
	# man pressing is the whole of it -- he is still on him.
	var moved := SimConsts.horizontal(landing - player.pos)
	var along := moved.length()
	var at := challenger.pos
	if along > 1e-3:
		at += moved / along * minf(along, SimValueField.reach_in(challenger, moved, when))
	return SimDuel.take_chance(ctx, player, challenger, when, landing, at)


## Where a carry leaves him he has to get the next ball away, and the men
## closing on him are a touch nearer: each of them within reach of the
## touch's landing before he is back on it and has wound up the quickest ball
## he has (`SimTouch.WINDUP_ROLLED`), as the pass price reads a presser
## (`SimPassModel.press_cut`: a man closing comes at the pace he closes at),
## and the nearest's challenge on him while he winds it up
## (`SimDuel.take_chance`, the man run on to there). `carry_pressed`.
static func _carry_pressed(ctx: SimContext, player: SimPlayer, c: Dictionary) -> float:
	var landing: Vector3 = c["landing"]
	var when := float(c.get("when", player.touch_cooldown_length()))
	var windup := SimTouch.WINDUP_ROLLED
	var kept := 1.0
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		if SimConsts.horizontal_length(o.pos - landing) > SimPassModel.RECEIVER_TIME_RANGE:
			continue
		kept *= 1.0 - SimPassModel.press_cut(o, landing, when + windup, SimPassModel.press_takes(ctx, player, o))
	var challenger := ctx.nearest_challenger(player)
	if challenger != null:
		var to := SimConsts.horizontal(landing - challenger.pos)
		var gap := to.length()
		var at := challenger.pos
		if gap > SimConsts.CONTROL_RANGE:
			at += to / gap * minf(gap - SimConsts.CONTROL_RANGE, SimValueField.reach_in(challenger, to, when))
		kept *= 1.0 - SimDuel.take_chance(ctx, player, challenger, windup, landing, at)
	return 1.0 - kept


## The best way out a man at `point` would have: over his teammates, how clear
## the line to each is (the nearest opponent to it, past a leg's reach) and how
## free each is now (`SimContext.time_free`), long balls worth less. 0 to 1.
## With `ahead` (the seconds before the holder has it), how free each is when
## the ball would get to him: `restart_press`, which reads the best of them
## after it (`_outlet_mate`, when the ball gets to him and the time he has
## then).
static func outlet_quality(ctx: SimContext, holder: SimPlayer, point: Vector3,
		ahead: float = -1.0) -> float:
	var best := 0.0
	_outlet_mate = -1
	var opp := ctx.opponent_ids(holder.team)
	for mid in ctx.teammate_ids(holder.team):
		var m := ctx.players[mid]
		if mid == holder.id or not m.on_pitch:
			continue
		var line := SimConsts.horizontal(m.pos - point)
		var d := line.length()
		if d < 3.0 or d > 35.0:
			continue
		var u := line / d
		var near := INF
		for oid in opp:
			var o := ctx.players[oid]
			if not o.on_pitch:
				continue
			var rel := SimConsts.horizontal(o.pos - point)
			var along := clampf(rel.dot(u), 0.0, d)
			near = minf(near, (rel - u * along).length())
		var lane := clampf((near - 0.8) / 2.5, 0.0, 1.0)
		var tf: float = ctx.time_free[mid] if mid < ctx.time_free.size() else INF
		var at := 0.0
		if ahead >= 0.0:
			at = ahead + _pass_travel(ctx, d, holder.team)
			tf = _free_when_there(ctx, m, at)
		var free := lerpf(0.3, 1.0, clampf(tf / 1.5, 0.0, 1.0))
		var reach := 1.0 if d < 25.0 else lerpf(1.0, 0.5, (d - 25.0) / 10.0)
		var q := lane * free * reach
		if q > best:
			best = q
			_outlet_mate = mid
			_outlet_at = at
			_outlet_time = tf
	return best


## `outlet_quality`'s best way out, scratch for `onward_loss`.
static var _outlet_mate := -1
static var _outlet_at := 0.0
static var _outlet_time := INF


static var _scores := PackedFloat32Array()
static var _weights := PackedFloat32Array()
static var aim_weights := PackedFloat32Array()

## What the last softmax did, for the debug sink alone. Three stores per
## decision, read by nothing in the simulation: `SimDebug` is a one-way tap and
## the pick itself has already happened by the time these are looked at.
static var _last_pick := -1
static var _last_temp := 0.0
static var _last_spread := 0.0

## An instrument's tap, called with `(ctx, player)` before every outfield
## decision. Off (invalid) in every match anyone plays; `tools/plan_pick.gd` is
## the one user, and it reprices the moment under two plans.
static var probe := Callable()


## Called when `player` is in contact with the ball and may act.
static func choose_and_execute(ctx: SimContext, player: SimPlayer) -> void:
	if player.is_keeper:
		SimKeeper.decide_with_ball(ctx, player)
		return
	if probe.is_valid():
		probe.call(ctx, player)

	# Cleared on every decision and set again by `SimExecution.play_hold`, so it describes the
	# touch just played rather than any earlier one. Shielding likewise.
	player.settling = false
	player.shielding = false

	var regain := _generate(ctx, player)

	if candidates.is_empty():
		SimReceive.first_touch(ctx, player, ctx.pitch.target_goal(player.team) - player.pos)
		return

	var chosen := _softmax_pick(ctx, player)
	if SimDebug.enabled:
		SimDebug.capture_decision(
			ctx, player, candidates, _last_pick, _weights, _last_temp, _last_spread, regain
		)
	if SimAblation.enabled:
		_ablation_pass(ctx, player)
	SimExecution.execute(ctx, player, chosen, _uncontrolled)


## Set beside `candidates` by `_generate`. Both `SimExecution.execute` and the debug capture
## need it and neither builds the list, so it travels with the list rather than
## being worked out twice.
static var _uncontrolled := false


## Fill `candidates` for this player and hand back his regain urgency, without
## anything being played. Split out of `choose_and_execute` so a drill can ask
## what a man is offered in a geometry it set up; `options_for` is the only other
## caller, and nothing in `sim/` uses it.
static func _generate(ctx: SimContext, player: SimPlayer) -> float:
	candidates.clear()
	# And the parts read off them. A candidate that keeps none read whatever
	# the last decision left at its index -- another match's, when two run at
	# the same tick (`tests/test_clone.gd`): only the tallies read them, and the
	# tallies are match state.
	cand_parts.clear()
	_parts.clear()
	var incoming := ctx.ball.vel.length()
	_uncontrolled = incoming > 5.0 and ctx.ball.last_touch_player != player.id
	# Both are situational facts about this moment rather than about any one
	# candidate, so they are established once and handed down: who is coming to
	# take the ball off him, and whether he has only just won it.
	var challenger := ctx.nearest_challenger(player)
	var regain := SimPossessionValue.regain_urgency(ctx, player)

	_after_touch.clear()
	SimShotOptions.add_shot(ctx, player, _uncontrolled)
	SimPassOptions.add_passes(ctx, player, _uncontrolled, regain)
	SimPassOptions.add_crosses(ctx, player, _uncontrolled)
	SimPassOptions.add_pullback(ctx, player, _uncontrolled)
	SimCarryOptions.add_dribbles(ctx, player, _uncontrolled, challenger, regain)
	if touch_then_carry and _uncontrolled:
		var listed := candidates.size()
		SimCarryOptions.add_dribbles(ctx, player, false, challenger, regain)
		for i in range(listed, candidates.size()):
			_after_touch.append(candidates[i])
		candidates.resize(listed)
	SimCarryOptions.add_opening(ctx, player, _uncontrolled, challenger)
	SimCarryOptions.add_feint(ctx, player, _uncontrolled, challenger)
	SimHoldOptions.add_hold(ctx, player, _uncontrolled, regain)
	SimHoldOptions.add_set_touch(ctx, player, _uncontrolled)
	if _uncontrolled:
		SimHoldOptions.add_dummy(ctx, player)
	SimHoldOptions.add_clear(ctx, player)
	_apply_set_damp(ctx, player)
	_file_develop(ctx, player)
	return regain


## Every option this player would be scored on, in a state nobody is going to
## play from. For `tools/behind_bench.gd`, which sets up one geometry and asks
## what ball comes out of it -- the whole point being that no match is running,
## so the answer is a property of the rule and not of the situation it was
## reached from.
## For the instruments: with `debug_score`, the last option `score_of` scored,
## as it scored it -- the chance it is kept (onward loss in), what it is worth
## kept, what it costs lost, and the time the man on it has where it ends.
static var debug_score := false
static var score_read := {}


static func options_for(ctx: SimContext, player: SimPlayer) -> Array[Dictionary]:
	_generate(ctx, player)
	return candidates.duplicate()


## `delay` is one further step of waiting, and only the hold passes anything but
## 1.0: it is how a deferred option is priced against the same option taken now.
## It multiplies the gain and never the loss, which is what makes waiting cost
## something at every sign -- a good option decays toward nothing while a bad one
## stays exactly as bad.
##
## `ablate` names one term to neutralise and `undo` is what that term contributed
## to this candidate; `-1` is the football, and only `SimAblation`'s pass ever
## passes anything else. The neutralisation is written here, at the point each
## term is applied, rather than in the instrument: a second copy of this formula
## would drift from this one and then report on an engine nobody is running.
static func score_of(ctx: SimContext, player: SimPlayer, c: Dictionary, delay: float = 1.0,
		ablate: int = -1, undo: float = 1.0) -> float:
	var tactics := ctx.tactics(player.team)
	var success: float = c["success"]
	if onward_scale > 0.0:
		success *= 1.0 - onward_loss(ctx, player, c)
	var gain: float = c["gain"] * delay
	var loss: float = c["loss"]
	var bias: float = float(c.get("bias", 1.0))
	var risk := tactics.risk_weight()
	var exposure := SimPossessionValue.turnover_exposure(ctx, player.team)
	if ablate >= 0:
		match SimAblation.TERM_COMPONENT[ablate]:
			SimAblation.C_SUCCESS:
				success = clampf(success / maxf(undo, 1e-6), 0.0, 1.0)
			SimAblation.C_GAIN_ADD:
				gain -= undo * delay
			SimAblation.C_BIAS:
				bias /= maxf(undo, 1e-6)
			_:
				match ablate:
					SimAblation.T_BIAS: bias = 1.0
					SimAblation.T_EXPOSURE: exposure = 1.0
					SimAblation.T_RISK: risk = 1.0
					SimAblation.T_RISK_HALF: risk = 0.0
	# Where the possession stands once the option has been played, which is what
	# decides what having it -- or handing it over -- is worth. Every candidate
	# carries it, the shot included, where it is the deep restart its `loss` is
	# already read at.
	var settles: Vector3 = c["end"]
	if c["action"] != Action.SHOOT:
		# Value that only arrives later is discounted; a high-tempo side
		# discounts harder and therefore releases the ball sooner.
		#
		# Charged per second of the action, because the actions are not the same
		# length. `future_discount` is a rate over `DISCOUNT_SECONDS`, and applying
		# it once to everything priced a five-second knock down the pitch exactly
		# as it priced a five-metre pass. A candidate that knows its own duration
		# says so; everything else is a second, which is what the flat version
		# assumed for all of them.
		var later: float = pow(_discount(ctx, player.team, ablate),
			float(c.get("seconds", DISCOUNT_SECONDS)) / DISCOUNT_SECONDS)
		gain *= later
		# The bias scales the positional value of the option, never the whole
		# expression: a penalty applied to a negative score would make a bad
		# option look better. Possession value is added after it for the same
		# reason it is not discounted: it is not a claim about a position the
		# plan has an opinion on, it is the ball.
		var kept := SimPossessionValue.possession_value(ctx, player.team, settles, ablate,
			tactics.territory_weight())
		if SimPossessionValue.pressed_worth and SimPossessionValue.measured:
			# With the time the man on it will have there.
			kept *= SimPossessionValue.pressed_share(SimPassModel.receiver_time(ctx, player, settles,
				float(c.get("seconds", DISCOUNT_SECONDS))))
		if SimPossessionValue.plan_on_worth and SimPossessionValue.measured:
			# The plan's say on the ball itself: how much its side wants it,
			# and how soon it wants what it is worth.
			kept *= later * (1.0 if ablate == SimAblation.T_RETENTION else tactics.retention_bias())
		if SimPossessionValue.one_currency and SimPossessionValue.measured:
			# What possessions make from there includes the shots they take:
			# the option is worth what it buys or what the ball there is
			# worth, the better of the two, not both.
			gain = maxf(gain * bias, kept)
		else:
			gain = gain * bias + kept
		if SimPossessionValue.given_back > 0.0:
			gain -= SimPossessionValue.attack_given_back(ctx, player.team, ctx.ball.pos, settles)
	else:
		gain *= bias
	var theirs := SimPossessionValue.possession_value(ctx, SimConsts.other_team(player.team), settles, ablate)
	if loss_one_currency and SimPossessionValue.one_currency and SimPossessionValue.measured:
		# Their measured worth there holds the shots they would take from it:
		# the threat and the ball are one price, the larger, as the gain's.
		loss = maxf(loss, theirs)
	else:
		loss += theirs
	if shot_restart and c["action"] == Action.SHOOT:
		return success * gain - (1.0 - success) * risk * loss
	# Per candidate, where exposure is per tick: what losing it *there* costs,
	# given who could put a challenge back on it.
	loss *= exposure * SimPossessionValue.stretch_applied(ctx, player.team, settles, ablate)
	if debug_score:
		score_read = {"success": success, "gain": gain, "loss": risk * loss,
			"free": SimPassModel.receiver_time(ctx, player, settles, float(c.get("seconds", DISCOUNT_SECONDS)))}
	return success * gain - (1.0 - success) * risk * loss


## `future_discount` at the possession's tempo (`SimTempo`), with the instrument
## able to turn either off: the whole discount, or only the phase's move on it.
static func _discount(ctx: SimContext, team: int, ablate: int) -> float:
	if ablate == SimAblation.T_DISCOUNT:
		return 1.0
	var tactics := ctx.tactics(team)
	if ablate == SimAblation.T_TEMPO:
		return tactics.future_discount()
	return tactics.discount_at(SimTempo.tempo_of(ctx, team))


## The delay one application of `tactics.future_discount()` stands for, in
## seconds, and so the duration assumed for any candidate that does not carry a
## `seconds` of its own.
##
## Implicit until a hold needed to be priced against the same option taken now,
## and wrong the moment it was left implicit. `future_discount` is a discount on
## an *action* -- a pass in flight, a carry into space, something on the order of
## a second. A hold defers by one touch cooldown, 0.17 to 0.27 s, and charging it
## a whole action's discount for a fifth of a second's wait is a units error.
##
## Measured, it is not a small one. Charged in full, the hold stops being chosen
## at all and the engine plays one-touch football: on seeds 7 and 3 at ten
## minutes, ground passes 218 and 314 (both teams), carries down to 31 and 55, and 27 first touches in a whole match because every ball is
## played away before it is controlled. Charged per second of actual delay, one
## hold costs about four per cent and eleven in a row cost a third, which is the
## shape that was wanted.
const DISCOUNT_SECONDS := 1.0


## An unpressured man is not rushed. The discount prices "the board gets worse
## while you wait" -- and the board gets worse because somebody is closing you
## down. With nobody near, it barely does: the option decays at this fraction
## of the nominal rate, rising to the full rate as pressure arrives. Owner's
## call (DECISIONS.md, "Waiting is a first-class option"): the old flat rate
## made every free man play like a pressed one, which is the rushed look the
## dwell was built to remove. Waiting stays a losing game even at zero
## pressure -- `success` is below one and the risk half still charges -- so a
## free man dwells while his look is worth something and then plays; he does
## not stand on the ball forever.
const FREE_WAIT_COST := 0.1


## What waiting one more touch costs, as a multiplier on the deferred option.
static func _wait_discount(ctx: SimContext, player: SimPlayer, ablate: int = -1) -> float:
	var pressed := ctx.closed_on(player)
	var steps: float = player.touch_cooldown_length() / DISCOUNT_SECONDS \
		* lerpf(FREE_WAIT_COST, 1.0, pressed)
	return pow(_discount(ctx, player.team, ablate), steps)


## The beat: orient, decide, then act. A footballer who has just come by the
## ball is not set to strike it -- the body has to get over the ball and the
## decision has to finish -- so for the first half-second of a spell his
## strikes are rushed, and a rushed strike is a worse strike. The flight of the
## incoming ball is preparation he has already banked: a man a long pass was
## played to has scanned and decided while it travelled, and plays first-time
## at full accuracy. A ball won in a tackle came with no warning and earns the
## whole beat.
##
## It is a damp on `success`, not a gate: nothing is forbidden, the rushed ball
## is just priced as what it is, and the settling touch or the dwell wins the
## first decision instead -- which is the visible beat. `Clear` is exempt,
## because the panic hack is precisely an unprepared strike and taking it away
## leaves a tackled man no way out.
##
## **And it is a price with no act behind it.** Nothing in the strike reads
## `readiness`: a ball played off the first touch is charged up to half its
## chance and goes exactly as well as a set one, which prices one- and
## two-touch passing off the list. `DAMP_PASSES` off, over twenty matches 15%
## more balls went to a man at the same completion and a spell went from
## 1.18-1.29 passes to 1.37-1.63; with the ball worth more besides
## (`SimPossessionValue.POSSESSION_VALUE`), worked moves were 13% of sixty
## matches' goals against 8%. It was left on because the through ball was
## priced above what it did and `1v1-chased` stopped shooting undamped. Off
## since 2026-10-19: the shot is priced off the act
## (`SimShotOptions.shot_from_act`) and `1v1-chased` shoots again, and the
## through ball is met on the run (`SimReceiving.through_met`,
## `docs/BACKLOG.md`, Management 3). The shot keeps its beat; this is the
## passes'.
static var DAMP_PASSES := false
## Experiment switch: a ball lost costs the larger of the threat it hands them
## (`loss`) and their measured worth of the ball there, not both, as the
## gain is priced (`SimPossessionValue.one_currency`). Off, the sum: the
## worth already holds the shots possessions from there take. Ten matches:
## goals a side 1.45 -> 1.80, the price of the shots taken 1.86 -> 1.76
## against them; keep-ball unchanged. On since 2026-10-23; false is the sum.
static var loss_one_currency := true
const PREPARE_SECONDS := 0.8


## What a wholly unprepared strike keeps of its accuracy.
const SET_SUCCESS_FLOOR := 0.5


## Seconds of orientation this player has had: time on the ball this spell,
## plus the flight he watched before his first touch of it.
static func readiness(ctx: SimContext, player: SimPlayer) -> float:
	if ctx.ball.last_touch_player == player.id and player.spell_start_tick >= 0:
		return player.spell_prep_seconds \
			+ float(ctx.tick_index - player.spell_start_tick) * SimConsts.DT
	if ctx.ball.last_touch_tick < 0:
		return PREPARE_SECONDS
	return float(ctx.tick_index - ctx.ball.last_touch_tick) * SimConsts.DT


## Damps the strike candidates of a man who is not set yet. Runs once, after
## generation, so every builder stays ignorant of it; the recorded factor keeps
## the chain able to take it back out exactly (`SimAblation.T_SET`).
static func _apply_set_damp(ctx: SimContext, player: SimPlayer) -> void:
	var ready := clampf(readiness(ctx, player) / PREPARE_SECONDS, 0.0, 1.0)
	if ready >= 1.0:
		return
	var damp := lerpf(SET_SUCCESS_FLOOR, 1.0, ready)
	for i in candidates.size():
		var c: Dictionary = candidates[i]
		match int(c["action"]):
			Action.GROUND_PASS, Action.LOFTED_PASS, Action.THROUGH_BALL, \
			Action.CROSS, Action.SHOOT:
				if not DAMP_PASSES and int(c["action"]) != Action.SHOOT:
					continue
				c["success"] = clampf(float(c["success"]) * damp, 0.01, 0.98)
				# For the debug overlay, printed as `set`.
				c["set"] = damp
				if SimAblation.enabled and _cand_factors.size() >= (i + 1) * SimAblation.FACTORS:
					_cand_factors[i * SimAblation.FACTORS + SimAblation.F_SET] = damp


## The dwell: what one more look is worth to a man with time to take one.
##
## The owner watched real football and named what the engine lacks: a free man
## lets the ball roll beside him while he looks, and the pass comes a second or
## two later than this engine plays it. The engine's reason to release at once
## is structural -- waiting can never improve the board, because `hold_score`
## prices the continuation off the board he sees now. But his board is not the
## board: `SimPerception` keeps his view of his teammates stale by design, and
## time on the ball is how a footballer buys the refresh. So a free man's
## continuation is understated by exactly as much as his picture is out of date,
## and this term puts it back.
##
## Zero under pressure -- a closed-down man has no time to look and the dwell
## must never make standing in a challenge attractive -- and zero once his
## picture is fresh, which is what ends the dwell and plays the pass. The decay
## is the perception cadence itself: awareness buys a faster scan, so the better
## reader of the game takes the shorter dwell, which is football.
const SCAN_GAIN := 1.0
## Mean teammate staleness, in seconds, that counts as a wholly out-of-date
## picture. Above it the bonus saturates.
##
## Both raised from 0.5 / 1.2: at those the look averaged 1.24 where it
## applied, flipped 5% of picks, and the owner watched a match and saw no
## dwell -- a chain of settling touches half a second long is not a behaviour,
## it is a stutter. The perception cadence keeps the mean teammate staleness
## well under the old saturation point, so the bonus rarely left the floor.
const SCAN_STALE_SECONDS := 0.7


## How much holding is worth over releasing now, 0 to `SCAN_GAIN`, as a
## fraction of the continuation.
## The run worth waiting for: the hold's continuation, priced off the board a
## live run is about to make rather than only the one he sees now.
##
## `hold_score` prices deferring as the best current option discounted, so a
## future better than the present is invisible by construction -- and the
## through ball measured exactly that (`docs/THE_FOOTBALL.md` 33): on the list,
## the largest `gain` of any candidate, refused at `lane 0.000` because a
## defender stands on the line *now*. That is the ball a footballer waits for
## rather than declines, and nothing here could wait for it.
##
## For each floor pass aimed at a man mid-run, the same ball is asked again at
## the point the run is taking him -- `SimPassModel.pass_success` reused with the future
## geometry, never copied (the two-models rule) -- and the candidate's own
## success is scaled by the ratio, so every factor the run cannot change (the
## set damp, offside) rides along unchanged. The best of those
## futures, discounted by the wait it costs, is filed here; the hold takes the
## better of present and future. It terminates itself: as the run completes the
## future converges on the present, the edge goes to zero, and the pass is
## played. The release trigger is the run arriving, unauthored.
##
## Guards: nothing is filed for a pressed man -- the dwell's own `freedom`
## rule, a closed-down man has no time to wait for anybody; the forecast is
## capped at `DEVELOP_HORIZON`; and only the floor balls runs are served by are
## asked -- a cross's runners are the box claim's business.
const DEVELOP_HORIZON := 1.2
## A run with less than this left, in metres, is already the present board.
const DEVELOP_REMAINING_MIN := 1.0
##
## And the defence moves too. The future was asked with the runner advanced and
## every defender where he stood, so a man already recovering into the lane read
## as staying out of it and the wait was priced on a board that would not exist.
## Each is put where his own legs are taking him (`SimPlayer.desired_vel`, the
## movement layer's answer this tick) for the same `dt`, the pass is asked, and
## everyone is put back exactly. One model: the same `pass_success` on the
## board as it will be.
static var _saved_pos := PackedVector3Array()
static var _saved_vel := PackedVector3Array()


static func _advance_defence(ctx: SimContext, team: int, dt: float) -> void:
	var ids := ctx.opponent_ids(team)
	_saved_pos.resize(ids.size())
	_saved_vel.resize(ids.size())
	for i in ids.size():
		var o := ctx.players[ids[i]]
		_saved_pos[i] = o.pos
		_saved_vel[i] = o.vel
		if not o.on_pitch or o.down:
			continue
		o.pos += SimConsts.horizontal(o.desired_vel) * dt
		o.vel = SimConsts.horizontal(o.desired_vel)


static func _restore_defence(ctx: SimContext, team: int) -> void:
	var ids := ctx.opponent_ids(team)
	for i in ids.size():
		var o := ctx.players[ids[i]]
		o.pos = _saved_pos[i]
		o.vel = _saved_vel[i]

## Best deferred ball a live run buys this decision, in score units, and the
## wait it needs. Reset every generation, like `SimHoldOptions.set_worth`.
static var _develop_value := -INF


static func _file_develop(ctx: SimContext, player: SimPlayer) -> void:
	_develop_value = -INF
	var freedom := 1.0 - ctx.closed_on(player)
	if freedom <= 0.0:
		return
	var from := ctx.ball.pos
	for i in candidates.size():
		var c: Dictionary = candidates[i]
		var action := int(c["action"])
		if action != Action.GROUND_PASS and action != Action.THROUGH_BALL:
			continue
		var mate_id := int(c.get("target", -1))
		if mate_id < 0:
			continue
		var mate := ctx.players[mate_id]
		match SimOffBall.intent_of(ctx, mate):
			SimOffBall.SHOW, SimOffBall.SPACE, SimOffBall.BEHIND, SimOffBall.BOX, SimOffBall.SECOND, SimOffBall.DROP:
				pass
			_:
				continue
		var dest := SimOffBall.destination_for(ctx, mate)
		if is_inf(dest.x):
			continue
		var whole := SimConsts.horizontal(dest - mate.pos)
		var remaining := whole.length()
		if remaining < DEVELOP_REMAINING_MIN:
			continue
		var speed: float = SimOffBall.pace_for(ctx, mate) * mate.max_speed()
		if speed < 0.5:
			continue
		var dt: float = clampf(remaining / speed, 0.2, DEVELOP_HORIZON)
		var aim: Vector3 = c["point"]
		var to: Vector3 = aim + whole / remaining * (speed * dt)
		# Scored where the run actually goes. A future point the pitch cannot
		# hold is no future -- clamped back it would hide that it was outside.
		if not ctx.pitch.in_bounds(to):
			continue
		var into_space := action == Action.THROUGH_BALL \
			or SimConsts.horizontal_length(aim - mate.pos) > 2.0
		var succ_now: float = maxf(SimPassModel.pass_success(ctx, player, from, aim,
			_pass_travel(ctx, SimConsts.horizontal_length(aim - from), player.team),
			mate, into_space), 0.01)
		_advance_defence(ctx, player.team, dt)
		var succ_fut := SimPassModel.pass_success(ctx, player, from, to,
			_pass_travel(ctx, SimConsts.horizontal_length(to - from), player.team),
			mate, into_space)
		_restore_defence(ctx, player.team)
		var patched := c.duplicate()
		patched["success"] = clampf(float(c["success"]) * succ_fut / succ_now, 0.01, 0.98)
		patched["gain"] = float(c["gain"]) \
			+ ctx.value.xt_at(player.team, to, ctx.pitch) \
			- ctx.value.xt_at(player.team, aim, ctx.pitch)
		patched["end"] = to
		var worth := score_of(ctx, player, patched,
			pow(_discount(ctx, player.team, -1), dt / DISCOUNT_SECONDS))
		if worth > _develop_value:
			_develop_value = worth


## The floor ball's flight, the way `SimPassOptions.add_passes` computes it.
static func _pass_travel(ctx: SimContext, distance: float, team: int) -> float:
	var pace := SimPassModel.arrival_pace(ctx, distance, team)
	return ctx.ballistics.ground_travel_time(
		distance, ctx.ballistics.ground_pass_speed(distance, pace, ctx.env), ctx.env)


static func scan_gain(ctx: SimContext, player: SimPlayer) -> float:
	var freedom := 1.0 - ctx.closed_on(player)
	if freedom <= 0.0:
		return 0.0
	var stale := 0.0
	var n := 0
	for pid in ctx.team_players[player.team]:
		var mate := ctx.players[pid]
		if mate.id == player.id or mate.is_keeper or not mate.on_pitch:
			continue
		stale += SimPerception.staleness(ctx, player, mate)
		n += 1
	if n == 0:
		return 0.0
	return SCAN_GAIN * clampf(stale / float(n) / SCAN_STALE_SECONDS, 0.0, 1.0) * freedom \
		* SimTempo.scan_scale(ctx, player.team)


## Whether an option's value depends on where this player's teammates are, which
## is the only thing a look up buys him. See the dwell in `hold_score`.
static func _reads_teammates(action: int) -> bool:
	match action:
		Action.GROUND_PASS, Action.LOFTED_PASS, Action.THROUGH_BALL, Action.CROSS:
			return true
	return false


## What a hold is worth: the decision it defers, not the ball it keeps.
##
## Every other candidate resolves the possession. A pass ends with the ball at
## the target and a new situation on the pitch; a shot ends the possession
## outright. `score_of` states what the possession is worth afterwards, and for
## those that is a complete statement.
##
## A hold states nothing. The ball is where it was, he still has it, and he still
## has to decide -- so scoring it as `POSSESSION_VALUE` plus the grass under his
## feet credited him for retaining what was never at stake, and did it again
## every touch cooldown. Since expected threat is flat through the middle third,
## `POSSESSION_VALUE` was thirteen times the whole positional signal there and
## every candidate's gain collapsed to roughly the same number. What was left
## discriminating between them was `success` -- and the hold is the highest
## success by construction, because it is the option defined as not attempting
## anything. Measured on seed 2, one midfielder held eleven times in a row at
## 95-100% of the softmax weight, with a through ball on the list whose
## positional gain was twelve times the hold's scoring negative.
##
## So a hold is priced as one step of waiting: with `success` he still has the
## ball and faces the board he faces now, one touch later; otherwise he has lost
## it here. The continuation is the best of his other options put through
## `score_of` again with an extra `future_discount`, which is what makes deferring
## cost something -- a good option decays toward nothing while a bad one stays as
## bad, so the hold can beat a list of losing options and cannot beat a winning
## one. That is the shape that was wanted: hold because there is nothing on, never
## because holding is safe.
##
## Two things it is not. It is not a lookahead -- the board it assumes he will
## face is this one, which is exactly wrong in the case that matters most, a man
## about to be closed down. `success` carries some of that and the extra discount
## carries the rest, crudely. And it is a per-*decision* fix to what is really a
## per-*possession* problem: nothing here counts how long he has already held it,
## because the engine has no representation of a possession as a thing with a
## history. `docs/THE_FOOTBALL.md` is where that belongs.
##
## A ball still arriving is the exception to "the board he faces now": taking it
## down changes the ball he will strike. The option he defers to is priced as he
## would play it under control (`as_controlled`) -- without the first-time aim
## error and its priors, with the wind-up -- so the take-down is worth what a
## clean strike buys over a first-time one, less what the wait costs. With time
## and space the wait costs little and he controls it; pressed, or with a ball
## that turns easily, he plays it first time.
static func hold_score(ctx: SimContext, player: SimPlayer, c: Dictionary, best_index: int,
		ablate: int = -1, undo: float = 1.0, best_undo: float = 1.0) -> float:
	var tactics := ctx.tactics(player.team)
	var success: float = c["success"]
	if onward_scale > 0.0:
		success *= 1.0 - onward_loss(ctx, player, c)
	var risk := tactics.risk_weight()
	var exposure := SimPossessionValue.turnover_exposure(ctx, player.team)
	if ablate >= 0:
		match SimAblation.TERM_COMPONENT[ablate]:
			SimAblation.C_SUCCESS:
				success = clampf(success / maxf(undo, 1e-6), 0.0, 1.0)
			_:
				match ablate:
					SimAblation.T_EXPOSURE: exposure = 1.0
					SimAblation.T_RISK: risk = 1.0
					SimAblation.T_RISK_HALF: risk = 0.0
	var loss: float = (float(c["loss"]) + SimPossessionValue.possession_value(
		ctx, SimConsts.other_team(player.team), c["end"], ablate)) * exposure \
		* SimPossessionValue.stretch_applied(ctx, player.team, c["end"], ablate)
	var continuation := 0.0
	if hold_expected and not _hold_list.is_empty():
		var discount := _wait_discount(ctx, player, ablate)
		for i in _hold_list.size():
			continuation += _hold_weights[i] * score_of(ctx, player, _hold_list[i], discount, ablate,
				_hold_undo[i])
	elif not _continuation.is_empty():
		continuation = score_of(ctx, player, _continuation, _wait_discount(ctx, player, ablate), ablate)
	elif best_index >= 0:
		continuation = score_of(ctx, player, as_controlled(candidates[best_index]),
			_wait_discount(ctx, player, ablate), ablate, best_undo)
	if hold_keeps:
		# Having it is worth the ball where he stands, whatever is on.
		continuation = maxf(continuation, SimPossessionValue.possession_value(ctx, player.team, c["end"],
			ablate, tactics.territory_weight()))
	# A prior has to move the option the same way whatever the sign of what it is
	# applied to, and multiplying does not: a bias of 1.5 on a negative
	# continuation makes waiting look *worse*, and `score_of`'s own guard --
	# ignore the bias when the value is negative -- silently drops the prior
	# instead. Both are wrong here, and the second is worse than it sounds: the
	# 1.5 on `uncontrolled` is the whole of "take a touch rather than play a ball
	# that is still moving", and in the middle third the continuation is usually
	# negative, so it was being dropped exactly where it does its work. Measured,
	# first touches fell from 142 in a match to 27. Scaling toward zero for a
	# prior above one, and away from it for one below, keeps a prior a prior.
	var raw_bias: float = float(c.get("bias", 1.0))
	if ablate == SimAblation.T_BIAS:
		raw_bias = 1.0
	elif ablate >= 0 and SimAblation.TERM_COMPONENT[ablate] == SimAblation.C_BIAS:
		raw_bias /= maxf(undo, 1e-6)
	var bias: float = maxf(raw_bias, 0.01)
	continuation = continuation * bias if continuation > 0.0 else continuation / bias
	# The dwell. Applied with the same sign guard as the bias: above zero the
	# look makes waiting worth more, below zero it makes waiting cost less --
	# both are "the board after a look is better than this one".
	#
	# **And only to a continuation a look could improve.** `scan_gain` is the
	# understatement in his continuation caused by `SimPerception` keeping his
	# view of his *teammates* stale -- that is the whole of its derivation. A
	# shot at goal, a carry and a clearance do not depend on where his teammates
	# are, so for those the understatement is zero and there is nothing to buy.
	#
	# Applied to them anyway it broke this function's own invariant. The
	# docstring above says a hold "cannot beat a winning one", and the arithmetic
	# of a man through on goal was `0.83 success x 1.05 bias x 1.28 look x 0.99
	# discount` = **1.10 times the option it was deferring** -- so waiting beat
	# acting outright, every decision, for as long as he was unpressured.
	# Measured, he took six touches, advanced nine metres of which seven were his
	# first, and then struck it from wherever the dwell had left him standing:
	# `1v1-clear` shot from 21.3 m however the shot and the carry were priced
	# (`docs/THE_FOOTBALL.md` 46, owner watching the one-on-one).
	var scan := scan_gain(ctx, player)
	if ablate == SimAblation.T_SCAN:
		scan = 0.0
	if not _continuation.is_empty():
		if not _reads_teammates(int(_continuation["action"])):
			scan = 0.0
	elif best_index >= 0 and not _reads_teammates(int(candidates[best_index]["action"])):
		scan = 0.0
	if scan > 0.0:
		var look := 1.0 + scan
		continuation = continuation * look if continuation > 0.0 else continuation / look
	if ablate < 0:
		# Stamped for the debug overlay, which prints it as `look`: a hold at
		# 1.0 is "nothing on", a hold above it is a dwell.
		c["scan"] = 1.0 + scan
	# The run worth waiting for. Taken *after* the bias and the look, so the
	# modeled future stands raw against the fully-blessed present: the hold
	# only waits when the ball a run is about to make genuinely beats the best
	# thing he could do now, priors and all. See `_file_develop`.
	var dev := _develop_value
	if ablate == SimAblation.T_DEVELOP:
		dev = -INF
	if dev > continuation:
		continuation = dev
		if ablate < 0:
			c["develop"] = dev
	c["gain"] = continuation
	return success * continuation - (1.0 - success) * risk * loss


## Softmax over candidate scores, never argmax. Temperature falls with the
## decisions attribute, so better decision-makers more often pick the genuinely
## best option and weaker ones make plausible-but-wrong choices.
##
## The temperature is *relative* to the spread of the candidate scores. An
## absolute temperature cannot work: scores here are goal probabilities, so the
## whole candidate list often fits inside a range of 0.02, and any fixed
## temperature is either indistinguishable from random or indistinguishable
## from argmax depending on the situation.
static func _marker_gap(ctx: SimContext, mate: SimPlayer) -> float:
	var near := ctx.nearest_to(mate.pos, SimConsts.other_team(mate.team))
	return near.dist_to(mate.pos) if near != null else 99.0


## Probe-only: the softmax plays the knock past a man whenever it is listed.
static var debug_force_push := false
## Probe-only: `func(ctx, player) -> int`, the candidate to play in place of
## the softmax's pick, or -1 for the pick (`tools/_flank_drill.gd --force`).
## Read after the pick is drawn, so the draws are the match's either way.
static var debug_force := Callable()

## Probe-only: in this share of decisions with a pass on the list, play one of
## the passes at random instead of the softmax's pick, so the pass model can be
## read against balls it would not have chosen (`tools/_pass_explore_probe.gd`).
## Selection is what makes the played balls' calibration flattering: a model
## only ever checked on the balls it liked cannot be caught under-pricing the
## ones it did not. `debug_explored` says whether the last pick was one;
## `debug_pick_share` is the softmax's own share for it either way.
static var debug_explore_pass := 0.0
static var debug_explored := false
static var debug_pick_share := 0.0


## Experiment switch: the pick's temperature is taken from the spread of the
## options that can be drawn. A ball under the success floor is never drawn
## (`SUCCESS_FLOOR_POOR`) and still set the temperature: one hopeless ball on
## a pressed man's list widened the spread, and he picked among the rest
## nearer to at random. On the flank (`tools/drill_pair.sh`, 240 trials) the
## ball is lost 55% -> 41% and gets out 16% -> 24%, 2.7 passes a trial ->
## 3.4; in matches (`branch`) and the scenario checks nothing moved. On since
## 2026-12-07; false is the spread of the whole list.
static var spread_of_drawn := true


## The weights again over the options still drawn, on the temperature their
## own spread gives (`spread_of_drawn`). Returns that temperature.
static func _sharpen_to_drawn(temp: float, spread: float) -> float:
	var n := candidates.size()
	var mean := 0.0
	var best := -INF
	var drawn := 0
	for i in n:
		if _weights[i] > 0.0:
			mean += _scores[i]
			best = maxf(best, _scores[i])
			drawn += 1
	mean /= float(drawn)
	var variance := 0.0
	for i in n:
		if _weights[i] > 0.0:
			variance += (_scores[i] - mean) * (_scores[i] - mean)
	var own := maxf(temp * sqrt(variance / float(drawn)) / maxf(spread, 1e-9), 1e-7)
	for i in n:
		if _weights[i] > 0.0:
			_weights[i] = exp((_scores[i] - best) / own)
	return own


static func _softmax_pick(ctx: SimContext, player: SimPlayer) -> Dictionary:
	var n := candidates.size()
	if _weights.size() != n:
		_weights.resize(n)

	_score_all(ctx, player, _scores, -1)
	for i in n:
		candidates[i]["score"] = _scores[i]
	var shape := _softmax_weights(player, _scores, _weights)
	var temp := shape.x
	var spread := shape.y
	# The ball that will not arrive is not drawn. See `SUCCESS_FLOOR_POOR`.
	var floor: float = lerpf(SUCCESS_FLOOR_POOR, SUCCESS_FLOOR_GOOD, player.attrs.decisions)
	var share: float = lerpf(SHARE_FLOOR_POOR, SHARE_FLOOR_GOOD, player.attrs.decisions)
	var kept := 0
	for i in n:
		# `_softmax_weights` puts the best at exactly 1, so a weight is its
		# share of the best.
		if _floored_kind(candidates[i]) \
				and (_weights[i] < share or float(candidates[i]["success"]) < floor):
			_weights[i] = 0.0
		elif _weights[i] > 0.0:
			kept += 1
	if kept == 0:
		_softmax_weights(player, _scores, _weights)
	elif spread_of_drawn and kept > 1:
		temp = _sharpen_to_drawn(temp, spread)

	var total := 0.0
	for i in n:
		total += _weights[i]
	# What each man offering for it was worth, back to the layer that sent him.
	# A tally and nothing else -- see `SimOffBallTally.note_offer`.
	if total > 0.0:
		var best := -INF
		for i in n:
			best = maxf(best, _scores[i])
		for i in n:
			var offer := int(candidates[i].get("target", -1))
			if offer >= 0:
				var at := i * PARTS
				var has_parts := cand_parts.size() >= at + PARTS
				ctx.tallies.off_ball.note_offer(ctx, offer, _weights[i] / total,
					float(candidates[i]["success"]), float(candidates[i]["gain"]),
					float(candidates[i]["loss"]), float(candidates[i].get("bias", 1.0)),
					_scores[i] - best,
					cand_parts[at + PART_SPACE] if has_parts else 0.0,
					cand_parts[at + PART_IN_TIME] if has_parts else 0.0,
					cand_parts[at + PART_LANE] if has_parts else 0.0,
					cand_parts[at + PART_STRUCK] if has_parts else 0.0,
					SimConsts.horizontal_length(candidates[i].get("point", ctx.players[offer].pos) - ctx.players[offer].pos),
					_marker_gap(ctx, ctx.players[offer]))
	var idx: int = ctx.rng.weighted_index(_weights)
	if idx < 0:
		idx = 0
	if debug_force_push:
		# An instrument, never the match: play the best knock past a man
		# whenever one is on the list, so its price can be read against what
		# it does. `tools/_pressure_probe.gd`.
		var best_push := -1
		for i in n:
			if candidates[i].has("push") and (best_push < 0 or _scores[i] > _scores[best_push]):
				best_push = i
		if best_push >= 0:
			idx = best_push
	if debug_force.is_valid():
		var forced: int = debug_force.call(ctx, player)
		if forced >= 0 and forced < n:
			idx = forced
	if debug_explore_pass > 0.0:
		debug_explored = false
		var passes: Array[int] = []
		for i in n:
			if is_pass(int(candidates[i]["action"])):
				passes.append(i)
		if not passes.is_empty() and ctx.rng.unit_float() < debug_explore_pass:
			idx = passes[ctx.rng.range_int(0, passes.size() - 1)]
			debug_explored = true
		debug_pick_share = _weights[idx] / total if total > 0.0 else 0.0
	ctx.tallies.decision.record_choice(player.id, player.team, idx)
	if SimChoices.enabled:
		SimChoices.note_decision(ctx, player, idx, _scores, _weights)
	_last_pick = idx
	_last_temp = temp
	_last_spread = spread
	return candidates[idx]


## Files this decision as a two-way coin between the best kind of act on the list
## and the best one that is a different kind. See `SimChoices`.
##
## Which *kind* was played, not which candidate: a pass to one man and a pass to
## another are the same act to anybody watching, and the comparison worth
## randomising is carry against pass. The propensity is therefore the weight of the
## whole kind against the whole of the other kind, which is exactly how likely the
## engine was to play one rather than the other.
## Which candidates the success floor applies to: the ball to feet and the
## carry, whose `success` is calibrated. Not the shot, whose success is a goal
## chance; and not the ball into space -- through ball, cross, cut-back -- which
## the model prices at 0.15-0.35 and which arrives 55-67% of the time
## (`docs/THE_FOOTBALL.md` 24). Floored with the rest, five matches went from
## 4.2 shots a team to 2.5 and offsides from 1.1 to 0.4: the floor was cutting
## the balls that make chances, on a number that is known to be low.
static func _floored_kind(c: Dictionary) -> bool:
	match int(c["action"]):
		Action.GROUND_PASS, Action.LOFTED_PASS:
			return not c.get("pullback", false)
		Action.DRIBBLE, Action.HOLD, Action.SET, Action.DUMMY, Action.CLEAR:
			return true
	return false


## Every candidate scored, with one term optionally neutralised.
##
## The candidate as it would be played once the arriving ball is under control:
## its `set_success` and `set_bias` where the first-time pricing left them
## (`SimPassOptions.add_passes`, `SimShotOptions.add_shot`), otherwise itself.
static func as_controlled(c: Dictionary) -> Dictionary:
	if not c.has("set_success") and not c.has("set_bias"):
		return c
	var d := c.duplicate()
	d["success"] = c.get("set_success", c["success"])
	d["bias"] = c.get("set_bias", c.get("bias", 1.0))
	return d


## Two passes, because a hold is not an action in the sense the others are and
## cannot be scored beside them. See `hold_score`. The hold defers to the best
## option as it would be played after it (`as_controlled`), which for a ball
## still arriving need not be the best one now.
##
## Shared by the pick and by `SimAblation`'s counterfactual, so the instrument
## cannot end up measuring a formula the engine does not play with.
static func _score_all(ctx: SimContext, player: SimPlayer, into: PackedFloat32Array,
		ablate: int) -> void:
	var n := candidates.size()
	if into.size() != n:
		into.resize(n)
	var best_other := -INF
	var best_index := -1
	for i in n:
		if int(candidates[i]["action"]) == Action.HOLD:
			continue
		var s := score_of(ctx, player, candidates[i], 1.0, ablate, _undo(i, ablate))
		into[i] = s
		var c := as_controlled(candidates[i])
		if not is_same(c, candidates[i]):
			s = score_of(ctx, player, c, 1.0, ablate, _undo(i, ablate))
		if s > best_other:
			best_other = s
			best_index = i
	var best_undo := _undo(best_index, ablate)
	if ablate < 0:
		hold_best = best_index
	_continuation = {}
	for d in _after_touch:
		var s := score_of(ctx, player, d, 1.0, ablate)
		if s > best_other:
			best_other = s
			_continuation = d
	if hold_expected or debug_set_parts and ablate < 0:
		_expect_hold(ctx, player, ablate)
	for i in n:
		if int(candidates[i]["action"]) == Action.HOLD:
			into[i] = hold_score(ctx, player, candidates[i], best_index,
				ablate, _undo(i, ablate), best_undo)


## The options after the touch and how he would pick among them, for
## `hold_score` (`hold_expected`): every candidate but the hold as played once
## the ball is down (`as_controlled`), and `_after_touch`.
static func _expect_hold(ctx: SimContext, player: SimPlayer, ablate: int) -> void:
	_hold_list.clear()
	_hold_undo.resize(0)
	_hold_scores.resize(0)
	for i in candidates.size():
		if int(candidates[i]["action"]) == Action.HOLD:
			continue
		var c := as_controlled(candidates[i])
		var undo := _undo(i, ablate)
		_hold_list.append(c)
		_hold_undo.append(undo)
		_hold_scores.append(score_of(ctx, player, c, 1.0, ablate, undo))
	for d in _after_touch:
		_hold_list.append(d)
		_hold_undo.append(1.0)
		_hold_scores.append(score_of(ctx, player, d, 1.0, ablate))
	if _hold_list.is_empty():
		return
	_softmax_weights(player, _hold_scores, _hold_weights)
	var total := 0.0
	for w in _hold_weights:
		total += w
	for i in _hold_weights.size():
		_hold_weights[i] /= maxf(total, 1e-9)


## The softmax over a set of scores, into `weights`. Returns the temperature and
## the spread it was taken from.
static func _softmax_weights(player: SimPlayer, scores: PackedFloat32Array,
		weights: PackedFloat32Array) -> Vector2:
	var n := scores.size()
	if weights.size() != n:
		weights.resize(n)
	var best := -INF
	var total_score := 0.0
	for i in n:
		total_score += scores[i]
		best = maxf(best, scores[i])
	var mean := total_score / float(n)
	var variance := 0.0
	for i in n:
		var d: float = scores[i] - mean
		variance += d * d
	var spread: float = sqrt(variance / float(n))

	var temp: float = lerpf(TEMP_POOR, TEMP_GOOD, player.attrs.decisions) * spread
	temp *= lerpf(1.3, 0.85, player.attrs.composure)
	temp /= maxf(player.fatigue_factor(), 0.6)
	temp = maxf(temp, 1e-7)

	for i in n:
		weights[i] = exp((scores[i] - best) / temp)
	return Vector2(temp, spread)


# --- What a term is worth ----------------------------------------------------
#
# See `SimAblation`. The pass below is the whole of the instrument that lives in
# this file; everything it records lives there.


static var _ab_scores := PackedFloat32Array()
static var _ab_weights := PackedFloat32Array()
static var _ab_real := PackedFloat32Array()
static var _ab_gain := PackedFloat32Array()
static var _ab_shares := PackedFloat32Array()
static var _ab_shares_now := PackedFloat32Array()


## Scores the list again with each term neutralised in turn, and records what
## that did to the choice.
##
## Run after the pick and before the touch, so what it compares against is the
## decision that was actually taken. It never draws from `ctx.rng`: the pick is
## compared on the best option rather than on a second sample, because a second
## sample would consume the stream and the match would no longer be the seed's.
static func _ablation_pass(ctx: SimContext, player: SimPlayer) -> void:
	var n := candidates.size()
	if n == 0:
		return
	# `hold_score` writes its continuation back into the candidate, so every
	# ablated re-score would leave behind a `gain` belonging to a match nobody
	# played -- and the overlay reads that field. Saved here, put back at the end.
	if _ab_gain.size() != n:
		_ab_gain.resize(n)
		_ab_real.resize(n)
	for i in n:
		_ab_gain[i] = float(candidates[i].get("gain", 0.0))
		_ab_real[i] = float(candidates[i]["score"])
	_action_shares(_weights, _ab_shares)
	var real_best := _best_of(_ab_real)

	SimAblation.note_decision()
	for term in SimAblation.TERMS:
		_note_term_values(ctx, player, term)
		_score_all(ctx, player, _ab_scores, term)
		var moved := 0.0
		var moved_n := 0
		for i in n:
			var d: float = absf(_ab_scores[i] - _ab_real[i])
			if d > 1e-9:
				moved += d
				moved_n += 1
		if moved_n == 0:
			# The term touched nothing on this list. Not a null result and not a
			# weak one: it is the term not being wired to this situation at all,
			# which is a different fault from being applied and losing.
			continue
		_softmax_weights(player, _ab_scores, _ab_weights)
		_action_shares(_ab_weights, _ab_shares_now)
		var tvd := 0.0
		for a in SimAblation.ACTIONS:
			tvd += absf(_ab_shares_now[a] - _ab_shares[a])
		var best := _best_of(_ab_scores)
		var from_action := -1
		var to_action := -1
		if best != real_best and real_best >= 0 and best >= 0:
			from_action = int(candidates[real_best]["action"])
			to_action = int(candidates[best]["action"])
		SimAblation.note(term, moved / float(moved_n), tvd * 0.5, from_action, to_action)

	for i in n:
		candidates[i]["gain"] = _ab_gain[i]


## What the term itself came out at on this decision, for the range column.
##
## Read per candidate where the term is a property of the option, and once where
## it is a property of the situation. A recorded factor sitting at its neutral
## value is skipped: that is the term not applying to that candidate, and
## averaging it in would flatten the swing the column exists to show.
static func _note_term_values(ctx: SimContext, player: SimPlayer, term: int) -> void:
	var tactics := ctx.tactics(player.team)
	match term:
		SimAblation.T_TERRITORY:
			SimAblation.note_value(term, SimPossessionValue.territory(ctx))
			return
		SimAblation.T_EXPOSURE:
			SimAblation.note_value(term, SimPossessionValue.turnover_exposure(ctx, player.team))
			return
		SimAblation.T_RISK:
			SimAblation.note_value(term, tactics.risk_weight())
			return
		SimAblation.T_TERRITORY_WEIGHT:
			SimAblation.note_value(term, tactics.territory_weight())
			return
		SimAblation.T_DISCOUNT:
			SimAblation.note_value(term, _discount(ctx, player.team, -1))
			return
		SimAblation.T_TEMPO:
			# The phase's move on the discount, noted only where there is one:
			# a probe is the plan's own tempo and would flatten the swing.
			if SimTempo.phase_of(ctx, player.team) != SimTempo.PROBE:
				SimAblation.note_value(term, _discount(ctx, player.team, -1) / tactics.future_discount())
			return
		SimAblation.T_SCAN:
			# A property of the situation, noted where it applies: zero is the
			# term not biting (pressured, or picture fresh), and averaging the
			# zeros in would flatten the swing the column exists to show.
			var scan := scan_gain(ctx, player)
			if scan > 0.0:
				SimAblation.note_value(term, 1.0 + scan)
			return
	for i in candidates.size():
		var c: Dictionary = candidates[i]
		match term:
			SimAblation.T_BIAS:
				SimAblation.note_value(term, float(c.get("bias", 1.0)))
			SimAblation.T_POSSESSION:
				SimAblation.note_value(term, SimPossessionValue.possession_value(ctx, player.team, c["end"]))
			SimAblation.T_RISK_HALF:
				var success: float = c["success"]
				SimAblation.note_value(term, (1.0 - success) * tactics.risk_weight()
					* (float(c["loss"]) + SimPossessionValue.possession_value(
						ctx, SimConsts.other_team(player.team), c["end"]))
					* SimPossessionValue.turnover_exposure(ctx, player.team)
					* SimPossessionValue.turnover_stretch(ctx, player.team, c["end"]))
			SimAblation.T_STRETCH:
				SimAblation.note_value(term, SimPossessionValue.turnover_stretch(ctx, player.team, c["end"]))
			_:
				var slot: int = SimAblation.TERM_SLOT[term]
				if slot < 0:
					continue
				var v := _undo(i, term)
				if not is_equal_approx(v, SimAblation.neutral_of(slot)):
					SimAblation.note_value(term, v)


## The softmax's weight on each kind of action, which is the distribution the
## counterfactual is compared against. Candidates are compared by what they *are*
## rather than one by one: eleven ways of passing that all lose a point of weight
## to a carry is one change to the football, not eleven.
static func _action_shares(weights: PackedFloat32Array, into: PackedFloat32Array) -> void:
	if into.size() != SimAblation.ACTIONS:
		into.resize(SimAblation.ACTIONS)
	for a in SimAblation.ACTIONS:
		into[a] = 0.0
	var total := 0.0
	for i in mini(weights.size(), candidates.size()):
		total += weights[i]
	if total <= 0.0:
		return
	for i in mini(weights.size(), candidates.size()):
		var a := int(candidates[i]["action"])
		if a >= 0 and a < SimAblation.ACTIONS:
			into[a] += weights[i] / total


static func _best_of(scores: PackedFloat32Array) -> int:
	var best := -1
	for i in mini(scores.size(), candidates.size()):
		if best < 0 or scores[i] > scores[best]:
			best = i
	return best
