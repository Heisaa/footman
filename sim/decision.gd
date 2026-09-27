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

## Which term an option that was on the list lost on.
##
## `received` in the off-ball table says a run was not found. It cannot say
## whether the ball to it scored badly or scored perfectly well and was beaten by
## something better, and those want opposite fixes -- one is the pass model, the
## other is the rest of the list. Guessing between them is how two changes went in
## backwards in one afternoon.
##
## So: on every decision, the best-scoring candidate of each kind is compared with
## the one actually played, and the four numbers the score is made of are summed
## for both sides. The averages come out as "a through ball, when it was the best
## of its kind and lost, had a success of 0.24 against the played option's 0.58" --
## which names the term without anybody having to reason about the softmax.
##
## Counted rather than logged, and for the same reason as `SimOffBall`'s tallies:
## a decision happens several times a second, `SimTelemetry.canonical_text` is
## hashed by the golden replay test, and a diagnostic has no business moving a
## digest. Nothing in `sim/` reads it back and it never touches `ctx.rng`.
const LOST_N := 0
const LOST_SUCCESS := 1
const LOST_GAIN := 2
const LOST_LOSS := 3
const LOST_BIAS := 4
const LOST_SCORE := 5
const WON_SUCCESS := 6
const WON_GAIN := 7
const WON_LOSS := 8
const WON_BIAS := 9
const WON_SCORE := 10
## And the five factors the losing candidate's `success` is a product of, for the
## pass kinds. A success of 0.05 can be one factor at 0.05 or three at 0.4, and
## those are unrelated faults in unrelated code, so the product on its own sends
## you looking in the wrong place.
const LOST_SPACE := 11
const LOST_IN_TIME := 12
const LOST_LANE := 13
const LOST_CONTROL := 14
const LOST_STRUCK := 15
## And the same model's claim about the balls it *played*, which is the only
## thing that can calibrate it.
##
## `LOST_SUCCESS` is the best rejected candidate of its kind and `completed` in
## the diagnostics is what the played ones did, so the two sit in one table and
## are not comparable: selection puts the second above the first by however much
## that kind is selected, and a kind that loses fourteen times for every one it
## plays is selected hard. A through ball reading 0.12 against 56% completed was
## either a model that is wrong by a factor of five or a model that is right and
## picking well, and nothing in the project could tell those apart.
##
## `PLAYED_MODEL` is the same number for the same balls: the product of the five
## factors, for the candidate that got played, averaged over the ones that did.
## Against the completion rate of that same population it is a calibration and
## not an insinuation. It is the product rather than `success` because
## `off_balance` is a penalty on the choice and not a claim about the ball.
## The same five factors again, for the played ball, because a calibration gap is
## a product and a product names nothing.
const PLAYED_N := 16
const PLAYED_MODEL := 17
const PLAYED_SPACE := 18
const PLAYED_IN_TIME := 19
const PLAYED_LANE := 20
const PLAYED_CONTROL := 21
const PLAYED_STRUCK := 22
const LOST_STRIDE := 23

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


## Scratch for the tally: the best-scoring candidate of each kind this decision.
static var _best_of_kind := PackedInt32Array()

## --- The model against what became of the ball ------------------------------
##
## `PLAYED_MODEL` beside `completed` says the model is out by a factor and stops
## there. It is a mean against a mean, so it cannot say whether the factor is one
## term charging for something that never happens or every term being a little
## strict, and those are different repairs in different functions.
##
## What separates them is the same balls resolved one at a time. A factor that is
## a probability of something the match can actually do is *higher on the balls
## that arrived than on the ones that did not*; a factor that is a flat discount
## on a thing nothing resolves reads the same on both, and its whole contribution
## is a constant the model is wrong by.
##
## Buckets of the product carry the other half: a model that is strict but ordered
## rises across them, and one that is not ordered at all is not a model.
const CALIB_BUCKETS := [0.25, 0.40, 0.55, 0.70, 0.85]
const CAL_N := 0
const CAL_SAID := 1
const CAL_OK := 2
const CAL_SLOTS := 3
## Every played ball's factors and whether it arrived, for a probe that wants
## them one at a time. Off unless asked; nothing in `sim/` reads it.
static var calib_logging := false
const CALIB_PART_STRIDE := PARTS + 1
const CALIB_KIND_STRIDE := 2 * CALIB_PART_STRIDE


## Files every kind that was on the list and did not get played, against the one
## that did.
static func _note_rejections(ctx: SimContext, passer: int, chosen: int) -> void:
	if _best_of_kind.size() != Action.size():
		_best_of_kind.resize(Action.size())
	for k in Action.size():
		_best_of_kind[k] = -1
	for i in candidates.size():
		var kind := int(candidates[i]["action"])
		var at: int = _best_of_kind[kind]
		if at < 0 or float(candidates[i]["score"]) > float(candidates[at]["score"]):
			_best_of_kind[kind] = i
	var won: Dictionary = candidates[chosen]
	var won_kind := int(won["action"])
	_note_in_flight(ctx, passer, won_kind, chosen)
	if is_pass(won_kind):
		var won_at := chosen * PARTS
		if won_at + PARTS <= cand_parts.size():
			var model := 1.0
			for k in PARTS:
				model *= cand_parts[won_at + k]
			var won_base := won_kind * LOST_STRIDE
			ctx.tallies.decision.lost[won_base + PLAYED_N] += 1.0
			ctx.tallies.decision.lost[won_base + PLAYED_MODEL] += model
			ctx.tallies.decision.lost[won_base + PLAYED_SPACE] += cand_parts[won_at + PART_SPACE]
			ctx.tallies.decision.lost[won_base + PLAYED_IN_TIME] += cand_parts[won_at + PART_IN_TIME]
			ctx.tallies.decision.lost[won_base + PLAYED_LANE] += cand_parts[won_at + PART_LANE]
			ctx.tallies.decision.lost[won_base + PLAYED_CONTROL] += cand_parts[won_at + PART_CONTROL]
			ctx.tallies.decision.lost[won_base + PLAYED_STRUCK] += cand_parts[won_at + PART_STRUCK]
	for k in Action.size():
		var i: int = _best_of_kind[k]
		if i < 0 or i == chosen:
			continue
		var c: Dictionary = candidates[i]
		var base := k * LOST_STRIDE
		ctx.tallies.decision.lost[base + LOST_N] += 1.0
		ctx.tallies.decision.lost[base + LOST_SUCCESS] += float(c.get("success", 0.0))
		ctx.tallies.decision.lost[base + LOST_GAIN] += float(c.get("gain", 0.0))
		ctx.tallies.decision.lost[base + LOST_LOSS] += float(c.get("loss", 0.0))
		ctx.tallies.decision.lost[base + LOST_BIAS] += float(c.get("bias", 1.0))
		ctx.tallies.decision.lost[base + LOST_SCORE] += float(c.get("score", 0.0))
		ctx.tallies.decision.lost[base + WON_SUCCESS] += float(won.get("success", 0.0))
		ctx.tallies.decision.lost[base + WON_GAIN] += float(won.get("gain", 0.0))
		ctx.tallies.decision.lost[base + WON_LOSS] += float(won.get("loss", 0.0))
		ctx.tallies.decision.lost[base + WON_BIAS] += float(won.get("bias", 1.0))
		ctx.tallies.decision.lost[base + WON_SCORE] += float(won.get("score", 0.0))
		if is_pass(k):
			var at := i * PARTS
			if at + PARTS <= cand_parts.size():
				ctx.tallies.decision.lost[base + LOST_SPACE] += cand_parts[at + PART_SPACE]
				ctx.tallies.decision.lost[base + LOST_IN_TIME] += cand_parts[at + PART_IN_TIME]
				ctx.tallies.decision.lost[base + LOST_LANE] += cand_parts[at + PART_LANE]
				ctx.tallies.decision.lost[base + LOST_CONTROL] += cand_parts[at + PART_CONTROL]
				ctx.tallies.decision.lost[base + LOST_STRUCK] += cand_parts[at + PART_STRUCK]


## The touch each pass action is struck as, so a claim made about a candidate can
## be matched to the ball that resolves. One map, because two would drift.
const PASS_TOUCH := {
	Action.GROUND_PASS: SimTelemetry.Touch.GROUND_PASS,
	Action.LOFTED_PASS: SimTelemetry.Touch.LOFTED_PASS,
	Action.THROUGH_BALL: SimTelemetry.Touch.THROUGH_BALL,
	Action.CROSS: SimTelemetry.Touch.CROSS,
}


## Files what the model said about the ball this man is about to strike, and
## clears the slot for anything that is not a pass, so a claim can never outlive
## the decision that made it.
static func _note_in_flight(ctx: SimContext, passer: int, action: int, chosen: int) -> void:
	if passer < 0:
		return
	if ctx.tallies.decision.in_flight_kind.size() <= passer:
		ctx.tallies.decision.in_flight_kind.resize(passer + 1)
		ctx.tallies.decision.in_flight_action.resize(passer + 1)
		ctx.tallies.decision.in_flight.resize((passer + 1) * PARTS)
	var at := chosen * PARTS
	if not is_pass(action) or at + PARTS > cand_parts.size():
		ctx.tallies.decision.in_flight_kind[passer] = -1
		return
	ctx.tallies.decision.in_flight_kind[passer] = int(PASS_TOUCH.get(action, -1))
	ctx.tallies.decision.in_flight_action[passer] = action
	if calib_logging:
		ctx.tallies.decision.calib_claims.append([passer, action, int(candidates[chosen].get("target", -1)),
			candidates[chosen].get("point", Vector3.ZERO)])
	for k in PARTS:
		ctx.tallies.decision.in_flight[passer * PARTS + k] = cand_parts[at + k]


## And what became of it, from wherever the pass resolves. `touch` is checked
## against the claim so a restart -- a throw-in is a pass kind and never came out
## of a decision -- cannot be filed against the last ball this man played.
static func note_pass_outcome(ctx: SimContext, passer: int, touch: int, ok: bool) -> void:
	if passer < 0 or passer >= ctx.tallies.decision.in_flight_kind.size():
		return
	if ctx.tallies.decision.in_flight_kind[passer] != touch or touch < 0:
		return
	var action := ctx.tallies.decision.in_flight_action[passer]
	ctx.tallies.decision.in_flight_kind[passer] = -1
	var model := 1.0
	for k in PARTS:
		model *= ctx.tallies.decision.in_flight[passer * PARTS + k]
	var b := 0
	while b < CALIB_BUCKETS.size() and model >= float(CALIB_BUCKETS[b]):
		b += 1
	var base := (action * (CALIB_BUCKETS.size() + 1) + b) * CAL_SLOTS
	ctx.tallies.decision.calib[base + CAL_N] += 1.0
	ctx.tallies.decision.calib[base + CAL_SAID] += model
	if ok:
		ctx.tallies.decision.calib[base + CAL_OK] += 1.0
	if calib_logging:
		var row := [action, ok]
		for k in PARTS:
			row.append(ctx.tallies.decision.in_flight[passer * PARTS + k])
		ctx.tallies.decision.calib_log.append(row)
	var side := action * CALIB_KIND_STRIDE + (1 if ok else 0) * CALIB_PART_STRIDE
	ctx.tallies.decision.calib_parts[side] += 1.0
	for k in PARTS:
		ctx.tallies.decision.calib_parts[side + 1 + k] += ctx.tallies.decision.in_flight[passer * PARTS + k]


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
## Dribble probe directions, in the canonical attacking frame.
const DRIBBLE_DIRS := 8
const DRIBBLE_DISTANCE := 4.5
## How far a dribbler knocks it when he is running away from a challenge rather
## than carrying it. Long enough that the man on his back has to win a foot race
## for it instead of reaching round him for it.
const BURST_DISTANCE := 9.0
## How far in front of himself a carrier puts the ball, in seconds of his own
## running. `SimTouch.dribble` has claimed since it was written that the touch is
## "matched to stride", and nothing in it ever was: the size came off the room and
## the score and never once off the speed of the man playing it.
##
## Measured on seed 7, that is the whole of the complaint that the ball gets away
## from them. A carry pushed it 2.3 m in front while the carrier was travelling at
## about 2.9 m/s -- the ball leaves his foot at 5.3 -- so a jogging player struck
## every touch as though he were sprinting onto it, and then had to sprint onto
## it. A footballer's touch is about half a second of his own running ahead, and
## that is a *rate*: it is what makes a man at full pace push it four metres and
## the same man shifting it inside his own body length keep it under his sole,
## from one rule rather than two.
##
## It bootstraps rather than locking, which is the thing to watch. A standing
## player gets the floor, the floor is enough of a gap for `SimMovement` to pace
## him at it, and the touch after that is bigger because he is quicker. That is
## also how a footballer starts a run.
const TOUCH_SECONDS := 0.55
## The same measure for the knock past a man, which is deliberately further than
## his stride -- that is what makes it a foot race rather than a carry -- and the
## pace below which the knock into empty space is not a foot race at all. A
## jogger who launches it nine metres into nothing has not gone anywhere, he
## has given it away. The knock past a *man* has no pace gate: the stride he
## can make from his pace sizes it (`stride_run`), and a knock that does not
## finish past the man is not offered.
const BURST_SECONDS := 1.2
const BURST_PACE := 3.5
## How far off the line to the man the knock past him is aimed, in radians:
## past his shoulder, either side. See `SimCarryOptions.add_dribbles`.
const BURST_SHOULDER := 0.7
## How far past the man the ball has to finish for the knock to be a foot race
## rather than a touch he can stick a boot on -- his reach and a stride.
##
## In metres over the *grass*, which is the frame the man is standing in. The
## gate this replaces was `push < BURST_DISTANCE * 0.55`, five metres of *gap*,
## and the two are not the same test at any pace a footballer runs: measured on
## `take-on` at 5 m/s, five metres of gap is a **21.6 m** ball arriving 4.3
## seconds later, which `control_at_time` correctly prices at nothing because by
## then the whole defence is level with it. The engine's only take-on was a hoof
## into the corner wearing a take-on's name, and it scored `succ 0.00`
## (`docs/THE_FOOTBALL.md` 45).
const BURST_CLEAR := 2.5
## And how far past him is still a take-on rather than a ball into the corner.
## The upper end of the same window, in the same frame.
const BURST_PAST_MAX := 8.0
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
## Where a touch stops being a way of covering ground and starts being a way of
## setting yourself: the distance from the goal at which touches begin to shorten,
## and the size they shorten to on top of it.
## How far down a line a carrier is judged to be going, in seconds of his own
## running. The distance every term in a carry's score is read at.
##
## It is not the size of the touch, and the two had been one expression for a
## long time without it showing. `carry_room` answers "how big a touch fits
## here", which is a *gap* between him and the ball; this answers "how far down
## this line is he going", which is where the defender, the touchline and the
## goalkeeper actually are. The mixture was survivable only because the number
## that dominated it was `carry_travel` -- the ball's journey if he never touched
## it again, which is eight to twenty times the journey he plays. Correcting that
## to `touch_travel` collapsed the horizon with it: at twenty-one metres from
## goal the forward probe came back priced **two metres in front of his own
## feet**, which is exactly the short-sightedness `SimCarryOptions.add_dribbles`' own comment was
## written to prevent, and it is why a striker through on goal could never price
## running the ball into the box and shot from wherever he stood instead (owner,
## watching the one-on-one).
##
## A second or so of his own running is what "still going this way a few touches
## from now" means for a man at pace, and it is bounded below by the ordinary
## probe distance so a walking carrier still looks further than his own boot.
const CARRY_HORIZON_SECONDS := 1.2
## The share of the dribbling tax a carry pays with nobody near. See
## `SimCarryOptions.add_dribbles`.
const CARRY_SKILL_FLOOR := 0.25
const CLOSE_CONTROL_FAR := 22.0
const CLOSE_CONTROL_NEAR := 6.0
const CLOSE_CONTROL_TOUCH := 1.6
## Logistic width, in seconds, on the race between carrier and challenger for a
## dribble's landing point. Tighter than the pitch-control equivalent because
## this is one race between two known men, not a field-wide average.
const ESCAPE_TAU := 0.30
## How long after winning the ball back the priority is still to secure it
## rather than to advance it, in seconds.
const REGAIN_WINDOW := 2.0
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
## Generated against chosen, for the acts that exist and almost never happen.
##
## `The small acts` counts what got played: `chips 0`, `cuts tried 5, beat his man
## 0`. A zero there has two causes that want opposite fixes -- the act was never a
## candidate, or it was a candidate every time and lost the softmax -- and this
## project has been caught by the first four times. One tally, so the next zero is
## answered by reading a line rather than by adding an instrument.
##
## Indexed by `RARE_ACTS`. One-way, like every tally here.
const RARE_ACTS := ["chip", "round him", "dummy", "cut back", "open it", "bend it", "trivela", "feint"]


static func note_shortlist_unseen(ctx: SimContext) -> void:
	ctx.tallies.decision.unseen += 1


static func note_rare(ctx: SimContext, which: int, played: bool) -> void:
	if ctx.tallies.decision.rare_offered.size() != RARE_ACTS.size():
		ctx.tallies.decision.rare_offered.resize(RARE_ACTS.size())
		ctx.tallies.decision.rare_played.resize(RARE_ACTS.size())
	ctx.tallies.decision.rare_offered[which] += 1
	if played:
		ctx.tallies.decision.rare_played[which] += 1


const RARE_CHIP := 0
const RARE_ROUND := 1
const RARE_DUMMY := 2
const RARE_PULLBACK := 3
const RARE_OPENING := 4
const RARE_BEND := 5
const RARE_TRIVELA := 6
const RARE_FEINT := 7

## Measured on the day it landed, twenty seeds: **it costs 1.58 goals a match**
## (4.04 to 2.46) and 0.07 of the conversion rate. That is the largest single
## scoring move in the engine's history and it is a *correction*, not a tuning
## choice -- the model was pricing a shot struck at a flat-out sprint by a spent
## man as if he were set and fresh. `PLAN.md` §11.1.1 and `CLAUDE.md` both say a
## mechanic is not softened to protect a statistic, so it stays and the number is
## recorded here rather than absorbed. One line each to lift if the owner wants
## the goal count back before the tuning freeze.
const SHOT_AT_PACE := 0.72
const SHOT_SPENT := 0.80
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


## **27, tried and not the answer.** Making a direct plan charge less per metre of
## pass length -- 0.165 against a patient plan's 0.255, either side of the single
## 0.21 that is still used -- was the mechanic the proposal named for "the direct
## plan does not play the longer pass". Measured, it did not separate the two
## plans on length either: `pass_length` t=1.32, and `test_tactics` went red
## because it took the second separating measure with it. So directness is not
## expressed through length, and the open football question in 27 is still open --
## with one candidate answer now struck off it.
## The feint from a standstill: how close the man has to be for there to be
## anything to feint at, and what starting from nothing costs against cutting at
## pace. See `SimCarryOptions.try_beat`.
const FEINT_RANGE := 3.2
const FEINT_COST := 0.55
## The feint as a candidate (`SimCarryOptions.add_feint`): how long the body is sold before
## the ball moves. A quarter of a second is a dropped shoulder, and it is what
## the act costs against knocking it past him at once.
const FEINT_HOLD := 0.25
const DRIVEN_LANE := 0.55
const DRIVEN_PACE := 1.9
const DRIVEN_TOUCH := 0.82
## How much more of the lane the bent ball must survive before the driven
## candidate becomes the curled one. `OPENING_MIN`'s shape and reason: below
## this it is the same option and the bend is theatre.
const CURL_MIN := 0.05
## What a trivela keeps of the success it was priced at. The outside of the
## boot is the harder surface, and `SimTouch.TRIVELA_SIGMA` charges the strike
## the same fact; this is the half the decision sees, so the flipped bend is a
## fallback and not a free second lane.
const TRIVELA_CONTROL := 0.85
const LOFTED_FROM := 24.0
const MAX_GROUND_PASS := 32.0
## **45 to 55, 2026-08-23** (owner). The old ceiling was shorter than football's
## own long ball: a switch from one touchline to the other on a 68 m pitch is
## fifty-odd metres and a goalkeeper's kick is more, and `switch` measured what
## that costs -- the free man on the far side was 54 m away, so the ball the
## scenario is named for was never a candidate and the first decision of every
## trial was twelve carries and a hold. `SimTouch.strike_range` still caps every
## ball by the man striking it, so this is a ceiling on the act and not a promise
## about anybody's leg.
const MAX_LOFTED_PASS := 55.0
## How much grass a touch has to leave between the ball and the line. A ball
## that stops exactly on the paint is a ball nobody can do anything with.
const LINE_MARGIN := 1.2
## Standing penalties on the two passes that flatter themselves: they look
## valuable because they end up further forward, and they are much harder than
## the value function alone admits.
const THROUGH_BALL_BIAS := 0.55
const LOFTED_BIAS := 0.30
## How many teammates get fully scored as pass targets.
##
## Scoring a pass properly costs a pitch-control evaluation, an interception
## sweep and an execution-accuracy estimate, so doing it for all ten teammates
## times three pass kinds is most of the cost of the whole engine. A cheap
## pre-filter over values already computed this tick throws away the options
## nobody was ever going to take, and the softmax cannot tell the difference.
##
## **Six was the cost of a saving that does not exist, and it is nine.** Measured
## once the tally beside it was built: at six the cap bound on **78% of decisions
## and threw away 2.6 men each**, so the passer's options were chosen by the proxy
## score above and its three guarantee patches rather than by the model. The
## paragraph above assumed a decision happens constantly; a full match holds about
## 650 of them, so the whole cap was saving about 1,700 pass scorings. A
## full-length `diagnose` on seed 7 runs 16.2 s at six and 16.6 s at nine, which is
## one run of a diverging match against another and therefore no measurable cost
## at all. At nine the cap binds on 20% and drops 0.9 men, which is a bound rather
## than a chooser.
const MAX_PASS_TARGETS := 9
## The nearest teammates are always considered whatever the filter thinks, so a
## player under pressure never loses their safe ball.
const ALWAYS_KEEP_NEAREST := 2
## The switch of play. How far across the pitch a man has to be to count as one,
## how much grass around him counts as free, and what the anti-hoof prior gives
## back for it. `LOFTED_BIAS` exists to stop the engine
## hoofing it, and a switch to a free man is not a hoof -- it is the one ball
## that beats a collapse without going long to the front (the cross makes the
## same argument about its own priors at `CROSS_BIAS`). The lift is folded
## into the recorded `F_LOFTED` factor, so the chain still takes the whole
## prior out exactly.
const SWITCH_ACROSS := 12.0
const SWITCH_FREE_RADIUS := 8.0
const SWITCH_LIFT := 2.0


## The lofted prior's refund for a genuine switch: a ball across the pitch to a
## man with grass around him. 1.0 otherwise.
##
## **It used to be gated to the team's own half and that was the wrong half.**
## The gate read `from.x * attack_dir >= 0.0: return 1.0`, so the refund existed
## only while the ball was behind the halfway line -- and this function's own
## first line said the opposite of the constant above it, which is how it went
## unnoticed. A side is most compact in front of its own box, so the final third
## is where the ball across is worth most and where it was priced as a hoof:
## measured on `switch`, the 42 m ball to a free winger 14 m into the attacking
## half sat on the candidate list every tick at `bias 0.10` and never won one,
## and the row it is named for lost the ball in 88% of trials.
static func switch_lift(ctx: SimContext, player: SimPlayer, mate: SimPlayer,
		believed: Vector3, from: Vector3) -> float:
	if absf(believed.z - from.z) < SWITCH_ACROSS:
		return 1.0
	var near := ctx.nearest_to(mate.pos, SimConsts.other_team(player.team))
	if near != null and near.dist_to(mate.pos) < SWITCH_FREE_RADIUS:
		return 1.0
	return SWITCH_LIFT

## Scratch candidate list, reused so the decision path allocates as little as
## possible. Candidates are dictionaries; there are rarely more than 30.
static var candidates: Array[Dictionary] = []
static var _scores := PackedFloat32Array()
static var _weights := PackedFloat32Array()
static var aim_weights := PackedFloat32Array()

## What the last softmax did, for the debug sink alone. Three stores per
## decision, read by nothing in the simulation: `SimDebug` is a one-way tap and
## the pick itself has already happened by the time these are looked at.
static var _last_pick := -1
static var _last_temp := 0.0
static var _last_spread := 0.0


## Called when `player` is in contact with the ball and may act.
static func choose_and_execute(ctx: SimContext, player: SimPlayer) -> void:
	if player.is_keeper:
		SimKeeper.decide_with_ball(ctx, player)
		return

	# Cleared on every decision and set again by `SimExecution.play_hold`, so it describes the
	# touch just played rather than any earlier one. Shielding likewise.
	player.settling = false
	player.shielding = false

	var regain := _generate(ctx, player)

	if candidates.is_empty():
		SimTouch.first_touch(ctx, player, ctx.pitch.target_goal(player.team) - player.pos)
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
	var incoming := ctx.ball.vel.length()
	_uncontrolled = incoming > 5.0 and ctx.ball.last_touch_player != player.id
	# Both are situational facts about this moment rather than about any one
	# candidate, so they are established once and handed down: who is coming to
	# take the ball off him, and whether he has only just won it.
	var challenger := ctx.nearest_challenger(player)
	var regain := SimPossessionValue.regain_urgency(ctx, player)

	SimShotOptions.add_shot(ctx, player, _uncontrolled)
	SimPassOptions.add_passes(ctx, player, _uncontrolled, regain)
	SimPassOptions.add_crosses(ctx, player, _uncontrolled)
	SimPassOptions.add_pullback(ctx, player, _uncontrolled)
	SimCarryOptions.add_dribbles(ctx, player, _uncontrolled, challenger, regain)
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
		gain *= pow(_discount(ctx, player.team, ablate),
			float(c.get("seconds", DISCOUNT_SECONDS)) / DISCOUNT_SECONDS)
		# The bias scales the positional value of the option, never the whole
		# expression: a penalty applied to a negative score would make a bad
		# option look better. Possession value is added after it for the same
		# reason it is not discounted: it is not a claim about a position the
		# plan has an opinion on, it is the ball.
		gain = gain * bias + SimPossessionValue.possession_value(ctx, player.team, settles, ablate)
	else:
		gain *= bias
	loss += SimPossessionValue.possession_value(ctx, SimConsts.other_team(player.team), settles, ablate)
	# Per candidate, where exposure is per tick: what losing it *there* costs,
	# given who could put a challenge back on it.
	loss *= exposure * SimPossessionValue.stretch_applied(ctx, player.team, settles, ablate)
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
	var pressed := clampf(ctx.pressure_on(player) + ctx.challenge_on(player), 0.0, 1.0)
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
## leaves a tackled man no way out. One-touch combination football in tight
## areas is not this term's job: a pre-agreed ball is a decision already made,
## and the give-and-go and pattern biases still argue for it.
const PREPARE_SECONDS := 0.8
## How much of the beat the flight of an incoming ball can pay for. It used to
## pay all of it -- any ordinary flight banked the whole `PREPARE_SECONDS`, so
## the moment a receiver's controlled touch landed he was fully set to strike,
## and the reception was touch-pass with nothing between. The flight buys the
## scan; it cannot buy the body over the next ball, and that half starts at his
## first touch. Below `PREPARE_SECONDS` on purpose: every reception now carries
## a short visible beat -- touch, set, play -- which is the composed look the
## owner asked for (2026-08-25) in place of the machine-gun release. Above
## `SET_STRIKE_FLOOR`, also on purpose: a first-time strike at the end of a
## flight is a different act and keeps its full readiness through the other
## branch of `readiness`.
const FLIGHT_PREP_CAP := 0.1
## What a wholly unprepared strike keeps of its accuracy.
const SET_SUCCESS_FLOOR := 0.5
## And below this much orientation there is no strike at goal on the list at all.
##
## The damp above prices a rushed strike and cannot forbid one, and half of
## `success` is not enough to lose the pick against the compressed match's
## `shot_appetite`, which is 5.7 at the nine-minute clock. Measured on
## `shot-edge` (`./run.sh replay --scenario shot-edge --seed 4001 --tick 1`):
## with `set 0.50` already applied the shot scores 0.1356 against the settling
## touch's 0.0820, takes **98%** of the softmax, and is struck at **0.01 s** --
## 1.0 shots and 0.0 carries a trial, every trial, from a man who has this
## instant come by the ball with two centre-backs four metres in front of him
## (`docs/THE_FOOTBALL.md` 41).
##
## Two multipliers on opposite sides of one product cannot be compared by
## tuning either: the appetite is the compressed clock's scoring fit and is one
## object (`docs/INVARIANTS.md`), and the beat is a fact about a body. So the
## beat is a gate as well as a price, and the gate is narrow -- only a man whose
## ball is already under his control and who has had *no* look at all. A ball
## arriving with pace is a first-time strike and a different act: `readiness`
## counts its flight as preparation, and this is skipped for it besides.
## Everything above the floor is priced by the damp exactly as before.
const SET_STRIKE_FLOOR := 0.25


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
## off-balance, the set damp, offside) rides along unchanged. The best of those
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

## Best deferred ball a live run buys this decision, in score units, and the
## wait it needs. Reset every generation, like `SimHoldOptions.set_worth`.
static var _develop_value := -INF


static func _file_develop(ctx: SimContext, player: SimPlayer) -> void:
	_develop_value = -INF
	var freedom := 1.0 - clampf(ctx.pressure_on(player) + ctx.challenge_on(player), 0.0, 1.0)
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
			SimOffBall.SHOW, SimOffBall.SPACE, SimOffBall.BEHIND, SimOffBall.BOX, SimOffBall.SECOND:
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
		var succ_fut := SimPassModel.pass_success(ctx, player, from, to,
			_pass_travel(ctx, SimConsts.horizontal_length(to - from), player.team),
			mate, into_space)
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
	var freedom := 1.0 - clampf(ctx.pressure_on(player) + ctx.challenge_on(player), 0.0, 1.0)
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
static func hold_score(ctx: SimContext, player: SimPlayer, c: Dictionary, best_index: int,
		ablate: int = -1, undo: float = 1.0, best_undo: float = 1.0) -> float:
	var tactics := ctx.tactics(player.team)
	var success: float = c["success"]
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
	if best_index >= 0:
		continuation = score_of(ctx, player, candidates[best_index],
			_wait_discount(ctx, player, ablate), ablate, best_undo)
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
	if best_index >= 0 and not _reads_teammates(int(candidates[best_index]["action"])):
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

	var total := 0.0
	for i in n:
		total += _weights[i]
	# What each man offering for it was worth, back to the layer that sent him.
	# A tally and nothing else -- see `SimOffBall.note_offer`.
	if total > 0.0:
		var best := -INF
		for i in n:
			best = maxf(best, _scores[i])
		for i in n:
			var offer := int(candidates[i].get("target", -1))
			if offer >= 0:
				var at := i * PARTS
				var has_parts := cand_parts.size() >= at + PARTS
				SimOffBall.note_offer(ctx, offer, _weights[i] / total,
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
	if SimPassOptions.debug_force_push:
		# An instrument, never the match: play the best knock past a man
		# whenever one is on the list, so its price can be read against what
		# it does. `tools/_pressure_probe.gd`.
		var best_push := -1
		for i in n:
			if candidates[i].has("push") and (best_push < 0 or _scores[i] > _scores[best_push]):
				best_push = i
		if best_push >= 0:
			idx = best_push
	_note_rejections(ctx, player.id, idx)
	if SimChoices.enabled:
		_note_choice(ctx, player, idx)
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


static func _note_choice(ctx: SimContext, player: SimPlayer, picked: int) -> void:
	var n := candidates.size()
	var best := -1
	for i in n:
		if best < 0 or _scores[i] > _scores[best]:
			best = i
	if best < 0:
		return
	var kind_a := int(candidates[best]["action"])
	var other := -1
	for i in n:
		if int(candidates[i]["action"]) == kind_a:
			continue
		if other < 0 or _scores[i] > _scores[other]:
			other = i
	if other < 0:
		return
	var kind_b := int(candidates[other]["action"])
	var wa := 0.0
	var wb := 0.0
	var kinds := 0
	for i in n:
		var k := int(candidates[i]["action"])
		kinds |= 1 << k
		if k == kind_a:
			wa += _weights[i]
		elif k == kind_b:
			wb += _weights[i]
	var total := wa + wb
	if total <= 0.0:
		return
	# Whether anybody was running in behind, which is the situation the through
	# ball exists to serve and the only stage of that chain no event can reach: a
	# run nobody played to leaves nothing in the log at all.
	var flags := 0
	for mate_id in ctx.teammate_ids(player.team):
		if mate_id != player.id and SimOffBall.intent_of(ctx, ctx.players[mate_id]) == SimOffBall.BEHIND:
			flags |= SimChoices.F_RUNNER_BEHIND
			break
	SimChoices.note(ctx.tick_index, ctx.possession_id, player.team,
		kind_a, kind_b, int(candidates[picked]["action"]), wa / total,
		ctx.ball.pos.x * ctx.pitch.attack_dir(player.team), absf(ctx.ball.pos.z),
		kinds, flags)


## Every candidate scored, with one term optionally neutralised.
##
## Two passes, because a hold is not an action in the sense the others are and
## cannot be scored beside them. See `hold_score`.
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
		if s > best_other:
			best_other = s
			best_index = i
	var best_undo := _undo(best_index, ablate)
	for i in n:
		if int(candidates[i]["action"]) == Action.HOLD:
			into[i] = hold_score(ctx, player, candidates[i], best_index,
				ablate, _undo(i, ablate), best_undo)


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
