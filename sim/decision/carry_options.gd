class_name SimCarryOptions
extends RefCounted
## The carry, the dribble, the burst, the opening and the feint as candidates.


## How close the man on the carrier has to be for there to be anything to move
## him off, and the touch that does it.
const OPENING_RANGE := 4.0
const OPENING_TOUCH := 2.0
## How much better the pass has to price from the new spot before the two-step
## act is offered beside the one-step one. Below this it is the same option
## twice, and the softmax reads the pair as evidence for the act.
const OPENING_MIN := 0.05


## The carry that opens the pass: push it to the side of the man on you and play
## the ball from where he is not.
##
## A carry is valued by the grass it lands on, so a touch sideways under
## pressure read as "0.6 m left, gain 0.03" and never saw the cut-back it would
## have opened -- while the through ball it was standing beside, played straight
## into the keeper's hands at succ 0.15, won the pick at 92% because nothing on
## the list competed with its gain (`cross-pullback` seed 12, tick 28). The
## alternative was never a candidate. `docs/DIAGNOSTICS.md`: a value knob cannot
## create an option that was never generated.
##
## So the sideways touch is offered again, worth the pass it opens. The carry's
## own odds are the scored probe's, unchanged. The pass is re-priced from where
## the touch leaves the ball, with the challenger where he will be by then --
## still closing on where the ball *was*, for the length of the touch, because
## the touch is not news until it is played -- and the two are multiplied: he
## has to get the touch right and then the ball has to arrive. Only the through
## ball and the cut-back are asked, because those are the balls a man on the
## byline is blocked from playing, and only when the re-priced ball is clearly
## better than the same ball played now.
##
## The window is real in the engine as it stands: the challenger reacts late
## (`reaction_of`), sheds momentum before he can turn (`time_to_arrive`), and
## the carrier re-decides every touch cooldown, 0.17 to 0.27 s. What was missing
## was a candidate that could see two touches ahead.
static func add_opening(ctx: SimContext, player: SimPlayer, uncontrolled: bool, challenger: SimPlayer) -> void:
	if uncontrolled or challenger == null or challenger.recovery_ticks > 0:
		return
	if challenger.dist_to(player.pos) > OPENING_RANGE:
		return
	# The balls he is blocked from playing, as already scored from here.
	var blocked: Array[Dictionary] = []
	for c in SimDecision.candidates:
		if int(c["action"]) == SimDecision.Action.THROUGH_BALL or c.get("pullback", false):
			blocked.append(c)
	if blocked.is_empty():
		return
	var ball := ctx.ball.ground_pos()
	var to_man := SimConsts.horizontal(challenger.pos - ball)
	if to_man.length_squared() < 1e-6:
		return
	to_man = to_man.normalized()
	# Where he will be when the ball is played again: closing on where it is
	# now, for as long as the touch takes plus the cooldown before the next one.
	var offered := false
	for side in [-1.0, 1.0]:
		var want := Vector3(-to_man.z * side, 0.0, to_man.x * side)
		# The scored probe nearest that way. Its odds are the carry's odds, and
		# the touch that gets played is the one that was scored.
		var probe := {}
		var best := 0.5
		for c in SimDecision.candidates:
			if int(c["action"]) != SimDecision.Action.DRIBBLE or c.has("push") or c.has("opening"):
				continue
			var d: float = Vector3(c["dir"]).dot(want)
			if d > best:
				best = d
				probe = c
		if probe.is_empty():
			continue
		var dir: Vector3 = probe["dir"]
		var touch: float = minf(float(probe["max_ahead"]), OPENING_TOUCH)
		var landing := ctx.pitch.clamp_to_pitch(ball + dir * touch, 1.0)
		var when := SimValueField.time_to_arrive(player, landing, 0.0) + player.touch_cooldown_length()
		var step: float = minf(SimConsts.horizontal_length(challenger.vel) * when,
			maxf(challenger.dist_to(ball) - SimConsts.CONTROL_RANGE, 0.0))
		var then := challenger.pos
		if step > 0.0:
			then += SimConsts.horizontal(challenger.vel).normalized() * step
		for c in blocked:
			var point: Vector3 = c["point"]
			var distance := SimConsts.horizontal_length(point - landing)
			if distance < 4.0 or distance > SimStrikeModel.strike_range(player, point - landing, SimDecision.MAX_GROUND_PASS):
				continue
			var receiver: SimPlayer = ctx.players[int(c["target"])]
			var travel := ctx.ballistics.ground_travel_time(distance,
				ctx.ballistics.ground_pass_speed(distance, float(c["pace"]), ctx.env), ctx.env)
			var success := SimPassModel.pass_success(ctx, player, landing, point, travel, receiver, true)
			# The lane priced him where he stands. Swap that charge for the one
			# where he will be.
			var seg := SimConsts.horizontal(point - landing)
			var lane_dir := seg / maxf(seg.length(), 0.1)
			var journey: float = maxf(distance - SimPassModel.LANE_TAIL, distance * 0.5)
			var now_cut := SimPassModel.cut_chance(ctx, player, challenger, challenger.pos, landing, lane_dir, distance, journey, travel)
			var then_cut := SimPassModel.cut_chance(ctx, player, challenger, then, landing, lane_dir, distance, journey, travel)
			if now_cut < 0.995:
				success *= (1.0 - then_cut) / (1.0 - now_cut)
			success = clampf(success, 0.0, 0.99)
			if success < float(c["success"]) + OPENING_MIN:
				continue
			SimDecision.candidates.append({
				"action": SimDecision.Action.DRIBBLE,
				"point": landing,
				# Possession settles where the pass does; that is what the
				# turnover is priced at.
				"end": c["end"],
				"dir": dir,
				"escape": probe["escape"],
				"away": probe["away"],
				"space": probe["space"],
				"max_ahead": touch,
				"success": clampf(float(probe["success"]) * success, 0.0, 0.98),
				"gain": c["gain"],
				"loss": c["loss"],
				"bias": float(probe.get("bias", 1.0)) * float(c.get("bias", 1.0)),
				# The touch's own delay on top of what any pass is charged: the
				# one-step ball is discounted at `DISCOUNT_SECONDS` flat, not at
				# its travel, so this one is too.
				"seconds": when + SimDecision.DISCOUNT_SECONDS,
				"opening": int(c["action"]),
				"target": c["target"],
			})
			SimDecision.keep_parts()
			SimDecision.keep_factors()
			offered = true
	if offered:
		ctx.tallies.decision.note_rare(SimDecisionTally.RARE_OPENING, false)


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


## The feint: a body turned without the ball, and the knock the other way.
##
## `try_beat` already rolls a feint from a standstill *inside* a scored touch,
## which is a cut priced as the touch it rides on. This is the act on its own:
## the carrier stands, the man is closing on him, and he sells a step at the
## man for `FEINT_HOLD`, then knocks it past him on the scored probe across
## him. Priced as a lottery in front of that probe: with `beat_odds` the man is
## left -- his race for the landing void, so the probe's `success` over its own
## `escape` -- and otherwise the probe as it stands, which is generous by the
## quarter of a second given away. The gain and the loss are the probe's, a
## quarter of a second later. Offered on both sides, whichever has a probe;
## `RARE_FEINT` counts whether it was on the list at all, which is the first
## thing to know about it (CLAUDE.md, "a value knob cannot create an option").
static func add_feint(ctx: SimContext, player: SimPlayer, uncontrolled: bool, challenger: SimPlayer) -> void:
	if ctx.tallies.decision.feint_gate.size() != FEINT_GATES.size():
		ctx.tallies.decision.feint_gate.resize(FEINT_GATES.size())
	if uncontrolled or challenger == null or challenger.recovery_ticks > 0:
		ctx.tallies.decision.feint_gate[0] += 1
		return
	if player.speed() >= 1.5:
		ctx.tallies.decision.feint_gate[1] += 1
		return
	var gap := challenger.dist_to(player.pos)
	if gap > FEINT_RANGE or gap < 1e-3:
		ctx.tallies.decision.feint_gate[2] += 1
		return
	var to_me := SimConsts.horizontal(player.pos - challenger.pos) / gap
	var closing: float = challenger.vel.dot(to_me)
	if closing < 1.5:
		ctx.tallies.decision.feint_gate[3] += 1
		return
	var to_man := -to_me
	var odds := beat_odds(player, challenger, closing, true)
	var offered := false
	for side in [-1.0, 1.0]:
		var want := Vector3(-to_man.z * side, 0.0, to_man.x * side)
		var probe := {}
		var best := 0.5
		for c in SimDecision.candidates:
			if int(c["action"]) != SimDecision.Action.DRIBBLE or c.has("push") or c.has("opening"):
				continue
			var d: float = Vector3(c["dir"]).dot(want)
			if d > best:
				best = d
				probe = c
		if probe.is_empty():
			ctx.tallies.decision.feint_gate[4] += 1
			continue
		var stood: float = float(probe["success"])
		var left: float = clampf(stood / maxf(float(probe.get("escape", 1.0)), 0.05), stood, 0.98)
		SimDecision.candidates.append({
			"action": SimDecision.Action.FEINT,
			"point": probe["point"],
			"end": probe["end"],
			"dir": probe["dir"],
			"sell": to_man,
			"escape": probe["escape"],
			"away": probe["away"],
			"space": probe["space"],
			"max_ahead": probe.get("max_ahead", INF),
			"success": clampf(odds * left + (1.0 - odds) * stood, 0.0, 0.98),
			"gain": probe["gain"],
			"loss": probe["loss"],
			"bias": float(probe.get("bias", 1.0)),
			"seconds": float(probe.get("seconds", SimDecision.DISCOUNT_SECONDS)) + SimDecision.FEINT_HOLD,
			"odds": odds,
		})
		SimDecision.keep_parts()
		SimDecision.keep_factors()
		offered = true
	if offered:
		ctx.tallies.decision.feint_gate[5] += 1
		ctx.tallies.decision.note_rare(SimDecisionTally.RARE_FEINT, false)


## Which test the feint failed, per decision it was asked on. The off-ball
## table's "first test failed" for this act: a zero on the list is a gate
## before it is a price.
const FEINT_GATES := ["no man closing", "moving", "too far", "not committed", "no probe", "offered"]


## The race for a dribble's landing point, between the carrier and the man
## closing on him.
##
## This is what makes a change of direction a real option. Pitch control cannot
## express it: `control_at` counts the carrier on his own side, and he is the
## nearest man to every one of his own probes, so every direction comes back at
## roughly the same value and the eight candidates are told apart by nothing but
## expected threat -- which is why the carrier only ever dribbled forward, into
## the man.
##
## Asked as one race between two known players it discriminates sharply, because
## `SimValueField.time_to_arrive` charges each of them for the momentum he has
## to shed before he can travel across his own line. A touch played square
## across a committed challenger beats him; the same touch played down the pitch
## in front of him does not. Neither case is authored -- both fall out of the
## locomotion model.
##
## Returns 1.0 when nobody is challenging, so an uncontested carry is unchanged.
static func _escape_value(challenger: SimPlayer, player: SimPlayer, target: Vector3) -> float:
	if challenger == null:
		return 1.0
	# The carrier is not reacting to anything: he has just chosen this himself.
	var mine := SimValueField.time_to_arrive(player, target, 0.0)
	var theirs := SimValueField.time_to_arrive(challenger, target, challenger.reaction)
	# The lane's race, refitted to the engine's defender: he has it if
	# he is there before it, or up to `lane_late` after.
	return clampf(1.0 - 1.0 / (1.0 + exp(-(mine - theirs + SimPassModel.lane_late) / SimPassModel.lane_tau)),
		0.02, 1.0)


## Beating a man with the cut. The knock past a man is a foot race; this is the other
## way, and it needs no new candidate: when a carrier at pace plays a scored
## touch sharply across a challenger who has committed at speed, the
## challenger's momentum is spent the wrong way and he is left. Resolved as a
## contest of dribbling-and-agility against tackling-and-agility, at the moment
## the touch is played -- and sometimes the man who is left brings him down
## instead, which is where the foul on the edge of the box comes from.
const BEAT_RANGE := 3.2
const BEAT_TURN := 0.6
const BEAT_BASE := 0.45
const BEAT_RECOVERY := 0.45
const BEAT_FOUL := 0.16


## What a carry is worth where it puts him, over and above the grass: the shot
## he would have from there.
##
## Expected threat is a map of the pitch, and a map cannot see a situation. The
## same six metres from goal is worth 0.38 whether the keeper is set on his
## line or stranded halfway out, so a striker one-on-one read his carry as
## ordinary grass, his early shot as the only shot there was, and the ball
## back to a midfielder as the highest success on the list -- which is exactly
## the "shoots early or passes back" the owner watched. Priced as the shot,
## the carry deeper is worth what it is actually for, waiting becomes the
## winning option while the shot is still improving, and the moment it stops
## improving -- the keeper set, a body recovered into the lane -- the strike
## wins, which is the well-timed finish falling out of the scoring rather
## than being authored.
##
## `CARRY_SHOT_CONVERT` is under 1.0 because a shot now is certain to be taken
## and a shot a touch from now is not, and `score_of`'s own discount charges
## the wait on top.
const CARRY_SHOT_RANGE := 26.0
## Experiment switch: the shot a carry leads to priced as he will take it,
## over the aims he draws by lottery (`SimShotOptions.goals_by_lottery`), not
## at his best aim. Off, every carry promised the shot at the corner and the
## shot he took was drawn: in `cross-pullback` a striker 9 m out with his
## shot priced 0.57 carried on, each carry priced 0.70-0.83 a second on,
## until a man was on him and it read 0.23. On, in `tools/_attack.gd` balls
## lost fall 50.8% -> 47.6% of trials at 0.75 and 43.3% -> 39.7% at 1.0,
## goals as they were (12.6% -> 11.9%, 18.2% -> 18.1%); ten matches, goals
## a side 1.65 -> 1.50, shots 5.45 both. A ball into the box stays priced at
## its man's best aim (`SimShotOptions.goals_at_best`): by the lottery the
## cut-back read below what it scores. On since 2026-10-23; false is the
## best aim.
static var carry_by_lottery := true
const CARRY_SHOT_CONVERT := 0.9

## The wide sibling of the pair. A carry toward the byline is worth the
## delivery it buys, and only a player-aware term can say so: the value map
## prices the byline cell level with the infield one (probed at every depth,
## `tools/_byline_probe.gd`), so the facing and control taxes turned the wide
## man infield every time and nothing ever approached the byline -- which is
## 51. Priced like the cross prices itself -- the box point's map value times
## who owns the dropping ball -- and discounted twice over `CARRY_SHOT_CONVERT`
## because the delivery is two acts away, not one.
const CARRY_DELIVERY_CONVERT := 0.55


## What a delivery from `target` would be worth, for a carry heading into
## crossing ground. The gates are the cross's own trigger asked of the horizon
## instead of the ball, so a carry is credited exactly where arriving would put
## the cross on the list.
static func _carry_delivery_gain(ctx: SimContext, player: SimPlayer, target: Vector3) -> float:
	var attack := ctx.pitch.attack_dir(player.team)
	if target.x * attack <= ctx.pitch.half_length / 3.0 \
			or absf(target.z) <= ctx.pitch.half_width * SimPassOptions.CROSS_WIDE:
		return 0.0
	if SimPassOptions.byline_priced:
		return _carry_delivery_gain_priced(ctx, player, target)
	var points := SimOfferPoints.box_targets(ctx, player.team, target)
	if points.size() == 0:
		return 0.0
	var spot: Vector3 = points[mini(1, points.size() - 1)]
	var reach := SimConsts.horizontal_length(spot - target)
	var flight: float = SimStrikeModel.strikable_flight(player, reach, SimStrikeModel.cross_flight(reach),
		SimStrikeModel.CROSS_ARRIVE - SimConsts.BALL_RADIUS)
	if is_inf(flight):
		return 0.0
	var worth: float = ctx.value.xt_at(player.team, spot, ctx.pitch) \
		* ctx.value.control_at_time(ctx, spot, player.team, flight, player.id)
	# Measured flat on purpose. The length-law gradient (/ (1 + reach * 0.055))
	# was tried and pushed the term under the map everywhere -- dead. Flat, the
	# term's signal is the box: loaded it reads ~0.036 against the empty box's
	# ~0.02, which is "the wide man goes when his mates arrive" -- and the
	# probes say a few metres of direction cannot carry a gradient that beats
	# the facing tax anyway. Which direction he goes stays with `success`.
	return worth * CARRY_DELIVERY_CONVERT


## Wide delivery value from `target` under `SimPassOptions.byline_priced`:
## prices both the cross header opportunity into the box and, when `target`
## reaches byline cut-back ground (`PULLBACK_DEEP`), the best open pull-back
## shot it unlocks.
static func _carry_delivery_gain_priced(ctx: SimContext, player: SimPlayer, target: Vector3) -> float:
	var attack := ctx.pitch.attack_dir(player.team)
	var goal := ctx.pitch.target_goal(player.team)
	# Only credit a carry that advances toward the byline or drives along it
	# toward the box, never a retreat away from the opponent goal line.
	if (target.x - player.pos.x) * attack < -0.5:
		return 0.0
	var arrive_t := SimValueField.time_to_arrive(player, target, 0.0) + CARRY_SHOT_BEAT
	var best_val := 0.0
	# 1. Crossing opportunity from `target` to the best box claimant / runner.
	var points := SimOfferPoints.box_targets(ctx, player.team, target)
	if points.size() > 0:
		var spot: Vector3 = points[mini(1, points.size() - 1)]
		var mate_id := SimOfferPoints.box_claimant(ctx, player.team, target, mini(1, points.size() - 1))
		if mate_id < 0:
			for i in points.size():
				var cid := SimOfferPoints.box_claimant(ctx, player.team, target, i)
				if cid >= 0 and cid != player.id:
					mate_id = cid
					spot = points[i]
					break
		var reach := SimConsts.horizontal_length(spot - target)
		# The cross his leg can strike from there (`SimStrikeModel.strikable_flight`);
		# past its reach there is none to be worth anything.
		var flight: float = SimStrikeModel.strikable_flight(player, reach, SimStrikeModel.cross_flight(reach),
			SimStrikeModel.CROSS_ARRIVE - SimConsts.BALL_RADIUS)
		var in_reach := is_finite(flight)
		if not in_reach:
			flight = SimStrikeModel.cross_flight(reach)
		var ctrl := ctx.value.control_at_time(ctx, spot, player.team, arrive_t + flight, player.id) if in_reach else 0.0
		var spot_val := ctx.value.xt_at(player.team, spot, ctx.pitch)
		if in_reach and mate_id >= 0 and mate_id != player.id:
			var mate_p := ctx.players[mate_id]
			if SimValueField.time_to_arrive(mate_p, spot, SimValueField.reaction_of(mate_p)) \
					<= arrive_t + flight + SimPassOptions.CROSS_LATE:
				var met := Vector3(spot.x, SimStrikeModel.CROSS_ARRIVE, spot.z)
				var hdr := SimAerial.header_xg_best(ctx, mate_p, met,
					reach / maxf(flight, 0.5), arrive_t + flight, flight,
					SimAerial.cross_arriving(target, met, flight))
				spot_val = maxf(spot_val, hdr)
		best_val = maxf(best_val, spot_val * ctrl)
	# 2. Byline pull-back opportunity when carrying into `PULLBACK_DEEP`.
	if absf(goal.x - target.x) <= SimPassOptions.PULLBACK_DEEP:
		var side: float = signf(target.z)
		if side == 0.0:
			side = 1.0
		var pb_pts: Array[Vector3] = [
			Vector3(goal.x - attack * 11.5, 0.0, 0.0),
			Vector3(goal.x - attack * 11.5, 0.0, side * ctx.pitch.penalty_half_width * 0.35),
			Vector3(goal.x - attack * SimPassOptions.PULLBACK_BACK, 0.0, side * ctx.pitch.penalty_half_width * 0.45),
		]
		var best_prob := 0.0
		var best_pb_pt := Vector3.ZERO
		var best_pb_mate: SimPlayer = null
		var best_pb_travel := 0.0
		for pt in pb_pts:
			var dist := SimConsts.horizontal_length(pt - target)
			if dist < 6.0 or dist > SimDecision.MAX_GROUND_PASS:
				continue
			var pace := SimPassModel.arrival_pace(ctx, dist, player.team)
			var travel := ctx.ballistics.ground_travel_time(
				dist, ctx.ballistics.ground_pass_speed(dist, pace, ctx.env), ctx.env)
			var mate: SimPlayer = null
			var soonest := INF
			for mid in ctx.teammate_ids(player.team):
				if mid == player.id:
					continue
				var m := ctx.players[mid]
				if not m.on_pitch or m.is_keeper:
					continue
				var t_arr := SimValueField.time_to_arrive(m, pt, SimValueField.reaction_of(m))
				if t_arr <= arrive_t + travel + SimPassOptions.PULLBACK_LATE and t_arr < soonest:
					soonest = t_arr
					mate = m
			if mate == null:
				continue
			var lane := SimPassModel.lane_survival(ctx, player, target, pt, travel, 0.0)
			var ctrl := ctx.value.control_at_time(ctx, pt, player.team, arrive_t + travel, player.id)
			var prob := lane * ctrl
			if prob > best_prob:
				best_prob = prob
				best_pb_pt = pt
				best_pb_mate = mate
				best_pb_travel = travel
		if best_pb_mate != null and best_prob > 0.05:
			var shot := SimShotOptions.goals_at_best(ctx, best_pb_mate, best_pb_pt, true,
				arrive_t + best_pb_travel, best_pb_travel)
			var pb_gain := maxf(ctx.value.xt_at(player.team, best_pb_pt, ctx.pitch), shot)
			best_val = maxf(best_val, pb_gain * best_prob)
	return best_val * CARRY_DELIVERY_CONVERT


## The beat between arriving with the ball and striking it.
const CARRY_SHOT_BEAT := 0.25


static func carry_shot_gain(ctx: SimContext, player: SimPlayer, target: Vector3) -> float:
	var goal := ctx.pitch.target_goal(player.team)
	if SimConsts.horizontal_length(goal - target) > CARRY_SHOT_RANGE:
		return 0.0
	# Struck once he gets there and has set himself: the carry and a beat.
	var delay := SimValueField.time_to_arrive(player, target, 0.0) + CARRY_SHOT_BEAT
	var chance := SimShotOptions.goals_by_lottery(ctx, player, target, false, delay) if carry_by_lottery \
		else SimShotOptions.goals_at_best(ctx, player, target, false, delay)
	return chance * CARRY_SHOT_CONVERT


## Whether a knock past the man in front is a finish round the keeper: he is
## out, he is close, the knock goes at goal, and nobody else covers. The other
## two answers to the one-on-one are `SimShotOptions.add_chip` and the square ball in
## `SimPassOptions.add_passes`; this one needs no candidate of its own, only the gates that
## were refusing the burst inside the box.
static func _round_the_keeper(ctx: SimContext, player: SimPlayer, dir: Vector3) -> bool:
	var goal := ctx.pitch.target_goal(player.team)
	var to_goal := SimConsts.horizontal(goal - player.pos)
	var d := to_goal.length()
	if d > 20.0 or d < 3.0:
		return false
	if dir.dot(to_goal / d) < 0.5:
		return false
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	if keeper == null or not keeper.on_pitch:
		return false
	if SimConsts.horizontal_length(goal - keeper.pos) < SimShotOptions.CHIP_KEEPER_OUT:
		return false
	if keeper.dist_to(player.pos) > 10.0:
		return false
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		if o.is_keeper or not o.on_pitch:
			continue
		if SimExecution.near_segment(o.pos, player.pos, goal, 3.0):
			return false
	return true


## Rolls the cut against the man closing. Returns true when the roll ended in a
## foul, which stops play -- the touch that was about to be played is not.
static func try_beat(ctx: SimContext, player: SimPlayer, dir: Vector3) -> bool:
	var challenger := ctx.nearest_challenger(player)
	if challenger == null or challenger.recovery_ticks > 0:
		return false
	if challenger.dist_to(player.pos) > BEAT_RANGE:
		return false
	# It is only a cut if he changes line at pace...
	#
	# ...or a feint if he is standing still. The two are the same act at opposite
	# ends of the carrier's own momentum, and the engine only had the first: a man
	# stopped on the ball with a defender arriving could shield it or lose it, and
	# the third thing a footballer does there -- drop a shoulder from a standstill
	# and go -- was `docs/THE_FOOTBALL.md` 32's missing half.
	#
	# It is harder from nothing, because the cut spends momentum the carrier
	# already has and the feint has to manufacture it. `FEINT_COST` is what that
	# costs, applied to the same roll below, and `agility` is the attribute that
	# buys it back -- the small clever one's act, which is the roster this game is
	# built to have both ends of (`PLAN.md` §14).
	var travel := SimConsts.horizontal(player.vel)
	var standing := travel.length() < 1.5
	if standing and challenger.dist_to(player.pos) > FEINT_RANGE:
		return false
	var d := SimConsts.horizontal(dir)
	if d.length() < 1e-4:
		return false
	# A standing man has no line to change, so the turn test is about where he is
	# facing rather than where he is going -- and the body is its own state
	# now, so a man who has turned his hips has turned the defender's read.
	var from_dir := travel.normalized() if not standing \
		else SimConsts.horizontal(player.heading_dir()).normalized()
	if from_dir.length() < 1e-4:
		return false
	var swing := acos(clampf(from_dir.dot(d.normalized()), -1.0, 1.0))
	if swing < BEAT_TURN:
		return false
	# ...and only a beat if the man is committed across it. Momentum is what a
	# feint spends: a defender sitting off at a jockey is not beaten by it, so
	# what counts is his speed *toward the carrier*, not his speed.
	var to_me := SimConsts.horizontal(player.pos - challenger.pos)
	var gap := to_me.length()
	if gap < 1e-3:
		return false
	var closing: float = challenger.vel.dot(to_me / gap)
	if closing < 1.5:
		return false
	return beat_roll(ctx, player, challenger, closing, standing)


## The odds the man is left. One model, so the candidate that prices a feint
## (`add_feint`) and the roll that settles one read the same number.
static func beat_odds(player: SimPlayer, challenger: SimPlayer, closing: float, standing: bool) -> float:
	var edge: float = (player.attrs.dribbling * 0.6 + player.attrs.agility * 0.4) \
		- (challenger.attrs.tackling * 0.5 + challenger.attrs.agility * 0.5)
	var p: float = BEAT_BASE * clampf(0.5 + edge, 0.15, 0.95) * clampf(closing / 6.0, 0.4, 1.2)
	if standing:
		p *= lerpf(FEINT_COST, 1.0, player.attrs.agility)
	return clampf(p, 0.02, 0.7)


## The roll, and what follows it: the man left for `BEAT_RECOVERY`, or the foul.
## True when the foul stopped play.
static func beat_roll(ctx: SimContext, player: SimPlayer, challenger: SimPlayer, closing: float, standing: bool) -> bool:
	ctx.tallies.decision.tally_feint += 1
	if ctx.rng.chance(beat_odds(player, challenger, closing, standing)):
		ctx.tallies.decision.tally_beat += 1
		# Left. The recovery is the turn he now has to make from a standing
		# start, and it is what the eye reads as a man being beaten.
		challenger.recovery_ticks = maxi(challenger.recovery_ticks,
			int(BEAT_RECOVERY * float(SimConsts.TICK_HZ)))
		if ctx.rng.chance(BEAT_FOUL * lerpf(0.6, 1.5, challenger.attrs.aggression)):
			ctx.tallies.decision.tally_beat_foul += 1
			SimReferee.award_foul(ctx, challenger, player, closing)
			return true
	return false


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


## How far off the line to the man the knock past him is aimed, in radians:
## past his shoulder, either side. See `SimCarryOptions.add_dribbles`.
const BURST_SHOULDER := 0.7


## The same measure for the knock past a man, which is deliberately further than
## his stride -- that is what makes it a foot race rather than a carry -- and the
## pace below which the knock into empty space is not a foot race at all. A
## jogger who launches it nine metres into nothing has not gone anywhere, he
## has given it away. The knock past a *man* has no pace gate: the stride he
## can make from his pace sizes it (`stride_run`), and a knock that does not
## finish past the man is not offered.
const BURST_SECONDS := 1.2
const BURST_PACE := 3.5


## Dribble probe directions, in the canonical attacking frame.
const DRIBBLE_DIRS := 8
const DRIBBLE_DISTANCE := 4.5


## Probe switch: when true, a dribble candidate carries a "parts" dictionary of
## its success factors. Off in play -- the dictionary is allocation per probe --
## and turned on only by the factor probes in tools/.
static var debug_parts := false
## Experiment switch: the man running onto the ball as the touch is played
## (`met_at_touch`), read with the race to the landing as the one man there
## first. Without it the race was run to where the touch lands, the man on
## him charged his reaction: on the flank (`tools/_flank_drill.gd --rows`) a
## carry with a man within 1.2 m of the ball said 0.85 and was kept 0.66,
## How many moments of the touch's way out `met_at_touch` reads.
const MET_STEPS := 6
## How far past his reaction `met_at_touch` reads on with his leg.
const MET_AFTER := 0.3
## `met_at_touch`'s edge, fitted to the contests the contact rules gave the
## same touches (480 carries on the flank, by how far inside his reach the
## ball came at the pace he came at): he has it half the time when it comes
## `MET_INSIDE` seconds inside his reach, on a width of `MET_TAU`. A man on
## his way to a carrier pulls up as he gets there and a body's width keeps
## him off (`SimMatch._separate_players`); read at the edge of his reach on
## the lane's width, a ball 0-0.06 s short of it said 0.33 and was contested
## 0.09.
const MET_INSIDE := 0.04
const MET_TAU := 0.035


## The chance the man closing on him has the ball in his reach as the touch is
## played, running on as he is: the contact rules ask no reaction of a man for
## a ball still within its carrier's reach, or one at his own feet
## (`SimDuel._ready_for`), and a touch takes the ball away at a few metres a
## second. Read over his reaction and `MET_AFTER` past it (`met_after`) --
## after that he is the race to the landing's (`_escape_value`) -- and as far
## as where he is going (a man coming to stand
## off him pulls up there), with the reach the rules give him: the leg he can
## get to it (`SimLegs.reach`), inside the arc he can reach without turning
## (`SimDuel.in_reach_arc`), on `MET_INSIDE` and `MET_TAU` at the pace he comes
## at.
static func met_at_touch(ctx: SimContext, player: SimPlayer, challenger: SimPlayer, dir: Vector3,
		ahead: float, when: float) -> float:
	if challenger == null:
		return 0.0
	var reaction := SimValueField.reaction_of(challenger)
	var window := minf(reaction + MET_AFTER, when)
	var busy := float(challenger.recovery_ticks) * SimConsts.DT
	if window <= busy:
		return 0.0
	var steps := MET_STEPS * 2
	var decel: float = maxf(ctx.env.roll_decel, 0.1)
	var along: float = maxf(player.vel.dot(dir), 0.0)
	var pace: float = along \
		+ SimTouch.knock_delta(ctx, SimTouch.dribble_opening(ctx, player, dir, ahead), along)
	# The knock as it rolls (`SimBall.ground_drag`), where the constant's
	# parabola was.
	var curve: SimBallistics.RollCurve = SimBallistics.roll_curve(ctx.env) if SimBall.ground_drag else null
	var on_curve: float = curve.at(pace) if curve != null else 0.0
	var ball := ctx.ball.ground_pos()
	var his := SimConsts.horizontal(player.vel)
	var theirs := SimConsts.horizontal(challenger.vel)
	var comes := maxf(theirs.length(), 1.0)
	# As far as where he is going: a man coming to stand off him pulls up there.
	var stops := INF
	if theirs.length() > 0.1:
		stops = maxf(SimConsts.horizontal(challenger.move_target - challenger.pos).dot(theirs.normalized()), 0.0) / theirs.length()
	var short := INF
	for i in steps + 1:
		var t := lerpf(busy, window, float(i) / float(steps))
		var at := ball + dir * (curve.run(on_curve, t) if curve != null
				else maxf(pace * t - 0.5 * decel * t * t, 0.0))
		var from := challenger.pos + theirs * minf(t, stops)
		var gap := SimConsts.horizontal(at - from)
		if gap.length() > 0.2 and gap.normalized().dot(challenger.heading_dir()) < cos(SimDuel.REACH_ARC):
			continue
		# His reach for it while it is still in its carrier's, his feet after.
		# And his leg again once he has reacted (`met_after`).
		var reach := SimDuel.AT_FEET
		var in_his: bool = SimConsts.horizontal_length(at - (player.pos + his * t)) <= SimConsts.CONTROL_RANGE
		if in_his or t >= reaction:
			reach = SimConsts.CONTROL_RANGE * SimLegs.reach(challenger, at, t)
		var margin := (gap.length() - reach) / comes
		if margin < short:
			short = margin
			_met_alone = not in_his
	return 1.0 / (1.0 + exp((short + MET_INSIDE) / MET_TAU))


## Experiment switch: the man who meets a ball that is out of its carrier's
## reach has it, with no contest. The contact rules settle a ball between
## the men who can reach it (`SimDuel.resolve_contacts`), and a touch played
## past the edge of the carrier's reach leaves one man there. Every meeting
## was charged the contest's share (`met_share`, about 0.4): a carry whose
## ball went past a man in its road read `met` 0.70, was priced 0.67 and was
## kept in 8 of 48 (`tools/_run_at_drill.gd`, before this).
static var met_takes_alone := true
## Whether the ball was out of its carrier's reach at the moment
## `met_at_touch` last read the man nearest to having it.
static var _met_alone := false


## The chance the man on him takes the ball as the touch is played: that he
## meets it (`met_at_touch`), and then the contest for it (`met_share`) where
## the carrier is still on it, or all of it where he is not
## (`met_takes_alone`).
static func met_first(ctx: SimContext, player: SimPlayer, challenger: SimPlayer, dir: Vector3,
		ahead: float, when: float) -> float:
	_met_alone = false
	var met := met_at_touch(ctx, player, challenger, dir, ahead, when)
	if met_takes_alone and _met_alone:
		return met
	return met * met_share(ctx, player, challenger)


## The share of the contest he wins there (`SimDuel.contest_weight`): the ball
## at the edge of his reach, the carrier on it at his own pace.
static func met_share(ctx: SimContext, player: SimPlayer, challenger: SimPlayer) -> float:
	if challenger == null:
		return 0.0
	var ball := ctx.ball.ground_pos()
	var to_ball := SimConsts.horizontal(ball - player.pos)
	var gap := to_ball.length()
	var his_closing: float = maxf(player.vel.dot(to_ball / gap), 0.0) if gap > 1e-3 else player.speed()
	var theirs := SimDuel.contest_weight(ctx, challenger, false, false, false, challenger.speed(), 1.0, 1.0)
	var his := SimDuel.contest_weight(ctx, player, true, false, false, his_closing, gap / SimConsts.CONTROL_RANGE, 1.0)
	return theirs / (theirs + his)


## Experiment switch: a carry's touch is no bigger than leaves the ball his.
##
## The touch was sized by the grass: the touchline, the keeper's ground, and
## the pace he has that way. A man of theirs down the line did not shorten it,
## so a carrier running at a defender eight metres off had one carry that way
## on his list, the touch his pace asks for, whose ball runs ten metres before
## he is on it again. It was priced at nothing, rightly
## (`SimPassModel.lane_survival`), and he went square: nobody ran at a man.
## In matches the carry on along a man's run sent the ball as far as the man
## in his lane at 27 of 35 decisions (`tools/_run_at_probe.gd`).
##
## Now the touch that way is the one his pace asks for only where it costs
## him nothing in who gets to the ball, and the touch kept under his foot
## where it does (`_reach_still_his`): read with the terms the price reads
## where the ball goes with. Under his foot is how a man runs at a defender,
## and the direction stays on the list either way.
static var touch_still_his := true
## How much of the ball being his a bigger touch may cost before it is the
## smaller one he takes. By judgement.
const STILL_HIS_SLACK := 0.05
## How near the ball's road a man of theirs has to be for the touch to be
## asked about at all, in metres: nobody inside it gets to a ball the carrier
## plays again inside two seconds.
const STILL_HIS_NEAR := 9.0


## How much the ball is still his when he plays it again after a touch of
## `reach`: who is first to where it lands, the man on him having it as it is
## played, and a leg in its road. The terms `add_dribbles` multiplies into
## the carry's success that ask where the ball goes.
##
## Not the man on him taking it in the challenge (`SimDuel.take_chance`),
## which is charged by the second on the carrier himself, wherever the ball
## is: a touch played again sooner is charged less of it and has bought
## nothing, he is challenged again on the next. Read with it, a striker away
## with a defender on his shoulder took his touches under his foot, was
## caught, and shot from 27 m where he had shot from 21 (`1v1-chased`).
static func _still_his(ctx: SimContext, player: SimPlayer, challenger: SimPlayer, chal_id: int, dir: Vector3,
		reach: float) -> float:
	var space: float = clampf((reach - SimTouch.DRIBBLE_AHEAD_FLOOR)
		/ maxf(DRIBBLE_DISTANCE - SimTouch.DRIBBLE_AHEAD_FLOOR, 0.1), 0.0, 1.0)
	var ahead := SimTouch.dribble_ahead(ctx, player, space, 0.0, reach)
	var ball := ctx.ball.ground_pos()
	var landing := ctx.pitch.clamp_to_pitch(ball + dir * SimCarryModel.touch_travel(ctx, player, dir, ahead), 1.0)
	var when := SimValueField.time_to_arrive(player, landing, 0.0)
	var escape := _escape_value(challenger, player, landing)
	var first := maxf((1.0 - escape) * SimDuel.ball_share(ctx, player, challenger),
		met_first(ctx, player, challenger, dir, ahead, when))
	return ctx.value.control_at_pass(ctx, landing, player.team, when, player.id, chal_id) \
		* (1.0 - first) * SimPassModel.lane_survival(ctx, player, ball, landing, when, 0.0, chal_id)


## The touch this direction is played with: `reach` where the ball is as much
## his after it as after the touch kept under his foot, less
## `STILL_HIS_SLACK`, and that touch where it is not. `reach` itself where
## nobody of theirs is near its road, which is most touches.
##
## One of the two and nothing between, because there is nothing between: a
## touch either stays inside his reach (`SimConsts.CONTROL_RANGE`) and is
## played again a stride on, or leaves it and is gone until the ball comes
## back to him, several metres down the line at any pace
## (`SimCarryModel.touch_travel`). The biggest touch the price calls his sits
## on that step, where the price and the ball disagree as often as not: set
## there by halving, carries at a man five metres off priced 0.98 were lost
## in a third of the trials that forced them (`tools/_run_at_drill.gd`).
static func _reach_still_his(ctx: SimContext, player: SimPlayer, challenger: SimPlayer, chal_id: int, dir: Vector3,
		reach: float) -> float:
	var under: float = SimTouch.DRIBBLE_AHEAD_FLOOR
	if reach <= under + 0.05:
		return reach
	var ball := ctx.ball.ground_pos()
	var near := false
	for j in ctx.opponent_ids(player.team):
		var o: SimPlayer = ctx.players[j]
		if not o.on_pitch or o.is_keeper:
			continue
		var to := SimConsts.horizontal(o.pos - ball)
		if to.dot(dir) > -STILL_HIS_NEAR and to.length() < STILL_HIS_NEAR + 12.0 \
				and absf(to.x * -dir.z + to.z * dir.x) < STILL_HIS_NEAR:
			near = true
			break
	if not near:
		return reach
	var least := _still_his(ctx, player, challenger, chal_id, dir, under) - STILL_HIS_SLACK
	if _still_his(ctx, player, challenger, chal_id, dir, reach) >= least:
		return reach
	return under


static func add_dribbles(ctx: SimContext, player: SimPlayer, uncontrolled: bool, challenger: SimPlayer, regain: float) -> void:
	if uncontrolled:
		return
	var tactics := ctx.tactics(player.team)
	var attack := ctx.pitch.attack_dir(player.team)
	var press: float = lerpf(1.0, 0.55, clampf(ctx.pressure_on(player), 0.0, 1.6) / 1.6)
	var skill: float = lerpf(0.62, 1.0, player.attrs.dribbling)
	# Dribbling is what keeps the ball under a man in a challenge; in open
	# grass a heavy touch runs a metre further and costs nothing. Charged flat,
	# every carry by an ordinary dribbler paid seventeen points whether or not
	# anybody was near -- measured over eight seeds, the carry was priced
	# 0.50-0.60 and kept 79%, while the pass beside it was priced 0.80 and kept
	# 78%. The tax follows the man on him; `CARRY_SKILL_FLOOR` of it always.
	var pressed: float = clampf(ctx.pressure_on(player) + ctx.challenge_on(player), 0.0, 1.0)
	var open_skill: float = lerpf(1.0, skill, maxf(pressed, SimDecision.CARRY_SKILL_FLOOR))
	var chal_id: int = challenger.id if challenger != null else -1
	# Having just won the ball is the worst moment to try to beat a man: the one
	# you took it from is turning back onto you and his nearest support is still
	# in the pocket. Play it, do not carry it.
	var settle: float = lerpf(1.0, 0.45, regain)
	for i in DRIBBLE_DIRS:
		var angle := TAU * float(i) / float(DRIBBLE_DIRS)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		# How big a touch there is room for this way. A direction with no room
		# for even the smallest touch is not a direction he can carry the ball
		# in, and leaving it on the list was how an unpressured carrier walked
		# the ball over the line: clamped back inside the pitch, the probe
		# looked exactly like one played along it.
		var wanted := SimCarryModel.close_control(ctx, player, DRIBBLE_DISTANCE)
		var along_dir: float = maxf(player.vel.dot(dir), 0.0)
		var horizon := SimCarryModel.carry_room(ctx, player, dir, wanted)
		if horizon < SimTouch.DRIBBLE_AHEAD_FLOOR:
			continue
		# And only as big a touch as his own pace this way is worth.
		#
		# The distance he *looks* and the distance he *knocks it* are two numbers
		# and have to stay two numbers, which they briefly were not, with results
		# worth recording. Every term below is read at `pos + dir * <distance>`:
		# who owns the ground, whether the challenger beats him to it, what it is
		# worth, whether the ball stays on the field -- and, through `point`, where
		# he then runs. Sizing that off the touch made the whole risk model as
		# short-sighted as the touch was: a jogging carrier takes a 1.5 m touch, so
		# he was asking about the grass 1.5 m in front of his feet, where there is
		# never a defender and never a touchline. He ran into people and off the
		# side of the pitch, and every probe told him it was fine.
		#
		# A carry is not one touch, it is a direction he will still be going in
		# several touches from now, and `carry_room` and `close_control` already
		# say how far that direction can be pursued at all. That is the horizon to
		# price it over. The touch is the step he takes along it.
		# How far down this line he is going, which is a distance over the grass
		# and not a touch size. See `CARRY_HORIZON_SECONDS`.
		#
		# And as far as the grass will have him running. `SimMovement` paces a
		# carrier off the open lane in front of him -- from `CARRY_CLEAR` of it
		# he runs, at `CARRY_OPEN` flat out -- and the look reads the same rule,
		# so a man stood still with fifteen metres in front of him weighs the
		# carry he is about to make rather than the four metres his standing
		# pace bought. Read off the direction, at the pace it gives him, never
		# the pace he happens to have.
		var run_pace: float = SimMovement.carry_pace_for(ctx, player, dir) * player.max_speed()
		var pursuit: float = maxf(maxf(along_dir, run_pace) * CARRY_HORIZON_SECONDS, DRIBBLE_DISTANCE)
		pursuit = minf(pursuit, maxf(ctx.pitch.run_room(ctx.ball.ground_pos(), dir, SimDecision.LINE_MARGIN), 0.0))
		pursuit = minf(pursuit, maxf(SimCarryModel.keeper_room(ctx, ctx.ball.ground_pos(), dir, player.team, along_dir), 0.0))
		var reach: float = minf(horizon, SimCarryModel.stride_room(player, dir))
		# And no bigger than leaves the ball his (`touch_still_his`).
		if touch_still_his:
			reach = _reach_still_his(ctx, player, challenger, chal_id, dir, reach)
		# The size of the touch follows the room the direction actually buys, so
		# getting away from a man is a knock into space and being hemmed in is a
		# short one under the sole.
		#
		# Read off `reach` and not off `success`, which is what it used to be. The
		# score is a composite -- pitch control, the escape race, the body angle,
		# the touchline odds -- and every one of those terms is high for the
		# direction the softmax is about to pick, so taking the size from it meant
		# the chosen touch was the long one whatever the traffic in front of him.
		# This is the room, in metres, and nothing else.
		var space: float = clampf((reach - SimTouch.DRIBBLE_AHEAD_FLOOR)
			/ maxf(DRIBBLE_DISTANCE - SimTouch.DRIBBLE_AHEAD_FLOOR, 0.1), 0.0, 1.0)
		# And where that touch puts the ball, asked of the primitive that will play
		# it rather than guessed at here.
		#
		# This is the distance the horizon was never meant to stand in for. A man
		# jogging knocks it two metres and is back on it in half a second, which is
		# the carry the horizon describes. The same touch at 7 m/s is a different
		# act: his own pace goes into the strike, the ball leaves at 11, and it runs
		# twenty-six metres before he is near it again. Scored at the horizon, that
		# is a four-metre carry into open grass; played, it is a square ball to
		# whoever is standing twenty metres away, and the panel and the pitch
		# disagreed about which had happened.
		#
		# So the probe looks as far as the ball goes, or as far as the horizon,
		# whichever is further. The horizon stays because it is what stops a walking
		# carrier probing the metre in front of his feet and finding it empty; the
		# roll is added because it is where the ball ends up.
		var ahead := SimTouch.dribble_ahead(ctx, player, space, 0.0, reach)
		var look: float = maxf(pursuit, SimCarryModel.touch_travel(ctx, player, dir, ahead))
		# Bias the probe set toward the way this team attacks, so a right-back
		# does not consider dribbling into their own net as often as forward.
		var target := ctx.pitch.clamp_to_pitch(player.pos + dir * look, 1.0)
		# Where this touch actually leaves the ball, which is not where the
		# direction leads.
		#
		# The risk belongs to the touch and the reward belongs to the direction,
		# and reading both at one point is what stopped a striker running the
		# ball into the box. `target` is the horizon -- several touches down the
		# line, which is right for what a carry is *worth* -- and asking
		# `control_at_time` there means asking who owns grass six metres nearer
		# the keeper than the ball is going. Measured at twenty-two metres from
		# goal with nobody within twenty metres of him, the forward carry came
		# back at `success` **0.07** while the same probe's gain read 0.517: the
		# keeper owned the far end, so the man could never price carrying toward
		# him and struck it from where he stood instead.
		#
		# What survives here unchanged is `SimPassModel.lane_survival` below -- the ball's
		# own journey is this short, so the lane is this short -- and the gain
		# and the loss, which are read at the horizon because that is the
		# question they answer.
		var landing := ctx.pitch.clamp_to_pitch(
			ctx.ball.ground_pos() + dir * SimCarryModel.touch_travel(ctx, player, dir, ahead), 1.0)
		var forwardness: float = dir.x * attack
		var escape := _escape_value(challenger, player, landing)
		# When the contest at the far end happens, which is when he is there with
		# it. `control_at_time` is then the same question a ball into space is
		# priced with -- who owns that grass at the moment it matters, rather than
		# who is standing nearest to it now.
		var when := SimValueField.time_to_arrive(player, landing, 0.0)
		# A carrier arrives at his own touch with the ball, so the contest for
		# the landing is the one a ball to feet is priced with: an opponent
		# takes it only by getting in front of it and planting, and drawing
		# level is arriving second (`AIMED_STEP_IN`). The neutral race charged
		# every body half a second behind the play a third of the grass, which
		# on a two-metre touch was men six metres off who could not reach the
		# ball at all: `ctrl` read 0.81 for a free man with nine metres of
		# grass in front of him. And the challenger is priced once, in
		# `_escape_value` -- the burst's convention, which the ordinary carry
		# had missed: he was charged there, here and in the lane, three times
		# for the one race (`docs/INVARIANTS.md`, "Price the man an act is
		# about once").
		var success := ctx.value.control_at_pass(ctx, landing, player.team, when, player.id, chal_id)
		# Working the ball back across himself is a touch he is far less likely to
		# get right, and the probe set is the only place the engine can express
		# that as a *choice*. The race in `_escape_value` already charges him for
		# the momentum he has to shed to get there; this is the separate question
		# of whether the ball goes where he meant it to.
		success *= (1.0 - SimDuel.take_chance(ctx, player, challenger, when)) * SimExecution.carry_facing(player, dir)
		# And the man who is at the touch first contests the ball itself.
		var first := maxf((1.0 - escape) * SimDuel.ball_share(ctx, player, challenger),
			met_first(ctx, player, challenger, dir, ahead, when))
		success *= 1.0 - first
		# And it is only a carry if the ball is still on the field afterwards.
		#
		# Priced on what he *wanted* to do, not on what the touchline has already
		# cut it down to, and the difference is the whole of whether this term
		# does anything. `carry_room` shortens the touch to fit the grass, so by
		# the time `horizon` comes back it is a touch that fits by construction --
		# feed that in and the lateral spread, which is the yaw error times the
		# travel, is small because the travel is small, and the odds come back
		# near one for a man running along the paint. The protection then collapses
		# to the shortening alone, which is the failure this function was written
		# to replace: he stays beside the line longer and takes more touches there,
		# each with its own chance of the same mistake.
		#
		# Asked of the full-sized carry he would like to play, the direction beside
		# the line is priced as the riskier act it is even though the touch he gets
		# is short, and the softmax turns him infield on its own.
		var play_ahead := minf(wanted, SimCarryModel.stride_room(player, dir)) \
			if SimPassOptions.byline_priced else wanted
		success *= SimCarryModel.in_play_odds(ctx, player, dir, play_ahead)
		# And whether it survives the journey, which is the term a carry never had.
		#
		# A ball knocked past a man rolls through everything between here and
		# there. `control_at_time` asks who owns the far end; it cannot see the
		# defender standing eight metres along the line, because he is not near the
		# far end and never needed to be -- he sticks a leg out as it goes past. It
		# is the same question a pass is asked and the same function that answers
		# it, and a carry that outruns its own carrier *is* a pass, played to
		# whoever happens to be standing in it.
		#
		# It costs nothing on the carry that stays under his sole: the lane is two
		# metres long, and `SimPassModel.lane_survival` only counts opponents between the ends
		# of it.
		success *= SimPassModel.lane_survival(ctx, player, ctx.ball.ground_pos(), landing, when, 0.0, chal_id)
		var c_xt := ctx.value.xt_at(player.team, target, ctx.pitch)
		var c_focus := tactics.focus_at(target.z, ctx.pitch)
		# Near goal the carry is worth the shot it carries toward, not the
		# grass. See `carry_shot_gain`.
		var c_run := SimPassModel.arrival_gain(ctx, player.team, target, player.pos, player, when)
		var c_gain: float = maxf(c_xt * c_focus + c_run, carry_shot_gain(ctx, player, target))
		# And the delivery the direction carries toward, which is the wide
		# ground's version of the same idea.
		c_gain = maxf(c_gain, _carry_delivery_gain(ctx, player, target))
		SimDecision.note_factor(SimAblation.F_FOCUS, c_xt * c_focus - c_xt)
		SimDecision.note_factor(SimAblation.F_RETENTION, tactics.retention_bias())
		SimDecision.candidates.append({
			"action": SimDecision.Action.DRIBBLE,
			"point": target,
			"end": target,
			"dir": dir,
			"escape": escape,
			"landing": landing,
			"when": when,
			"away": SimCarryModel.awayness(challenger, player, dir),
			"success": clampf(success, 0.0, 0.98),
			"gain": c_gain,
			# Charged where the ball would be lost, which is where the touch was
			# going -- the convention every other candidate in the engine follows,
			# the knock past the man twenty lines below included. Read at the
			# carrier's own feet instead, as this was, it is the *same number for
			# all eight probes*, so the risk term cannot tell dribbling toward his
			# own goal from dribbling toward the other one.
			#
			# It is the only term that could, in one's own half. Expected threat
			# for the team in possession is flat back there -- of the order of
			# 0.0002 against the 0.013 the engine adds for merely having the ball
			# -- while the threat conceded on a turnover climbs steeply toward
			# one's own box, which is the whole reason a defender plays it long.
			"loss": ctx.value.xt_at(SimConsts.other_team(player.team), target, ctx.pitch),
			# The room the direction buys, in metres, and nothing else. Worked out
			# above, where the touch it sizes is worked out.
			"space": space,
			# And the touch that gets played has to be the touch that was scored.
			"max_ahead": reach,
			"bias": tactics.retention_bias() * lerpf(0.85, 1.1, 0.5 + forwardness * 0.5) * settle,
		})
		if debug_parts:
			SimDecision.candidates[SimDecision.candidates.size() - 1]["parts"] = {
				"ctrl": ctx.value.control_at_pass(ctx, landing, player.team, when, player.id, chal_id),
				"escape": escape,
				"skill_press": open_skill * press,
				"take": SimDuel.take_chance(ctx, player, challenger, when),
				"met": met_at_touch(ctx, player, challenger, dir, ahead, when),
				"share": SimDuel.ball_share(ctx, player, challenger),
				"met_share": met_share(ctx, player, challenger),
				"first": met_first(ctx, player, challenger, dir, ahead, when),
				"face": SimExecution.carry_facing(player, dir),
				"in_play": SimCarryModel.in_play_odds(ctx, player, dir, play_ahead),
				"lane": SimPassModel.lane_survival(ctx, player, ctx.ball.ground_pos(), landing, when, 0.0, chal_id),
			}
		SimDecision.keep_factors()

	# --- Knock it past him and run -------------------------------------------
	# A carrier with a man on his shoulder and grass ahead does not take another
	# short touch under his sole. He pushes it a long way in front and turns it
	# into a foot race, which is a different option from the carry and has to be
	# on the list as one: the short probes can never express it, because at four
	# metres the challenger is still within reach of every one of them.
	#
	# It used to require a challenger, and that left a hole exactly where the
	# behaviour is most obvious to watch: a man running into an empty half has
	# nobody near enough to be `nearest_challenger`, so the only touch on offer
	# to him was a four-metre carry, and the way `SimMovement` paces a carrier --
	# off the gap between him and his own next touch -- meant he then jogged
	# after it. Knocking it into space and going is the same act whether or not
	# somebody is chasing; when nobody is, `_escape_value` returns 1.0 and
	# `control_at` ignores nobody, so the knock is priced on the grass alone.
	# Which way. Along his run when he is running -- the knock into space --
	# and past the shoulders of the man in front of him at any pace: a
	# footballer at a jog with a defender two metres off does not need to be
	# sprinting to push it past him and go, he needs the stride he can make
	# from here, and `stride_run` sizes it. Between `BURST_PACE` and the feint's
	# standstill the engine had no take-on at all, which is where most of a
	# match's carriers are (mean speed 2.5 m/s): measured over three seeds,
	# the knock past a man was on the list at 7 of 125 decisions with a
	# challenger in sight.
	var running := SimConsts.horizontal(player.vel)
	var dirs: Array[Vector3] = []
	if running.length() >= BURST_PACE:
		dirs.append(running.normalized())
	if challenger != null:
		var to_man := SimConsts.horizontal(challenger.pos - ctx.ball.ground_pos())
		var gap := to_man.length()
		if gap > 0.3 and gap <= SimContext.CHALLENGE_SIGHT and to_man.dot(player.heading_dir()) > 0.0:
			var line := to_man / gap
			for side in [-1.0, 1.0]:
				var d := line.rotated(Vector3.UP, BURST_SHOULDER * side)
				if dirs.is_empty() or dirs[0].dot(d) < cos(BURST_SHOULDER * 0.5):
					dirs.append(d)
	for burst_dir in dirs:
		_add_burst(ctx, player, challenger, burst_dir, skill, settle, tactics)


## And how far past him is still a take-on rather than a ball into the corner.
## The upper end of the same window, in the same frame.
const BURST_PAST_MAX := 8.0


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


## The knock past a man (or into space) down one line, priced and listed.
## Split out of `add_dribbles` so it can be asked once per direction.
static func _add_burst(ctx: SimContext, player: SimPlayer, challenger: SimPlayer, burst_dir: Vector3,
		skill: float, settle: float, tactics: SimTactics) -> void:
	# Round the keeper. `close_control` exists to stop the box knock giving the
	# keeper the ball, and it is exactly wrong in the one case where the keeper
	# is the man to beat: advanced, committed, with nothing behind him. There
	# the knock past *is* the finish, and the race below prices it honestly --
	# a committed keeper has all his momentum to shed.
	var round_keeper := _round_the_keeper(ctx, player, burst_dir)
	# Only as far as there is pitch to run into. The ball goes a long way further
	# than the gap it opens up -- it is struck to be `push` metres clear of a man
	# still running, so in the world frame it rolls two or three times that before
	# he catches it -- and none of that is visible to the value function, which
	# scores a point clamped back inside the touchline. Knocking it into space you
	# do not have is a throw-in, and unchecked it produced them by the dozen.
	var wanted_burst: float = SimDecision.BURST_DISTANCE * 0.7 if round_keeper else SimCarryModel.close_control(ctx, player, SimDecision.BURST_DISTANCE)
	var push := minf(wanted_burst, SimCarryModel.room_ahead(ctx, player, burst_dir, round_keeper))
	# Beyond his stride, but still off it: the knock a man at full pace can run
	# onto is not the one a man who has just got going can -- and a man who
	# has just got going is accelerating, which `stride_run` knows and
	# `stride_room` does not. Read off his standing pace, a jogging carrier
	# was refused every knock past a man two metres in front of him.
	push = minf(push, SimCarryModel.stride_run(player, burst_dir, BURST_SECONDS))
	# In a one-on-one the man to beat is the keeper, who is never a challenger.
	var beat_man := challenger
	if round_keeper and beat_man == null:
		beat_man = ctx.teams[SimConsts.other_team(player.team)].keeper()
	# And the size of it is set by the man, not by a constant.
	#
	# A take-on is a ball put far enough past him that he cannot reach it and no
	# further -- `BURST_CLEAR` to `BURST_PAST_MAX` beyond where he stands, over
	# the grass. Left as a fixed gap the act was the same nine metres whoever was
	# in front of it and wherever he stood, which at pace is a twenty-metre ball
	# and a different act entirely. Nobody in front of him is the other case: the
	# knock into an empty half has no man to be sized by, and keeps the gap-frame
	# test it always had.
	var beat_along: float = -1.0
	if beat_man != null:
		beat_along = SimConsts.horizontal(beat_man.pos - ctx.ball.ground_pos()).dot(burst_dir)
	if beat_along > 0.0:
		push = minf(push, SimCarryModel.carry_push_for(ctx, player, burst_dir, beat_along + BURST_PAST_MAX))
		if SimCarryModel.carry_travel(ctx, player, burst_dir, push) < beat_along + BURST_CLEAR:
			return  # It does not finish past him, so it is not a foot race.
	elif push < SimDecision.BURST_DISTANCE * (0.35 if round_keeper else 0.55):
		return  # Not enough grass for this to be the knock it was scored as.
	# And every term below is read where the ball ends up, which is a long way
	# past where the gap opens.
	#
	# `push` is a distance between two moving things: the daylight left between
	# the ball and a man who keeps running. The ball's own journey is that plus
	# every metre he covers while it is still faster than him --
	# `travel = push + along * delta / decel`, which is `carry_travel`. At a
	# roll of 2.4 and a nine-metre knock the ball is out in front for 2.7 s, and
	# a carrier at 6 m/s runs 16 of the 25 metres it covers. Two and a half to
	# three and a half times `push`, rising with his pace.
	#
	# The ordinary carry has the same geometry and does not have the problem,
	# because he plays it again every third of a second and the gap never opens.
	# The burst is the one touch in the engine that runs to completion -- not
	# re-touching *is* the act -- so it is the only candidate whose ball really
	# travels the whole distance, and scoring it at `push` asked who owned the
	# grass, who won the race and what it was worth a third of the way there.
	# The touchline half of this was already converted, in `SimCarryModel.room_ahead`; these
	# four terms sat four lines below it and were not.
	#
	# `carry_travel` is where the ball has slowed to his pace, which is the
	# moment he starts closing rather than the moment he arrives. The contest is
	# near there, and it is the last point on the journey the engine can name
	# without modelling the chase itself.
	var arrival := ctx.pitch.clamp_to_pitch(
		ctx.ball.ground_pos() + burst_dir * SimCarryModel.carry_travel(ctx, player, burst_dir, push), 1.0)
	# How long the ball is out there, and it is the whole of what was wrong with
	# the terms below.
	#
	# `control_at` is a snapshot: it asks who reaches a point first from where
	# everyone stands *now*, and weighs each man by how far behind the earliest
	# arrival he is. Asked about a point 43 m away that is a question with a
	# perverse answer. The carrier's own arrival is 5.5 s, the nearest defender's
	# is 2, and `CONTROL_TAU` is 0.42 -- so the man whose carry this is counts
	# `exp(-3.5 / 0.42)`, a quarter of a thousandth, and what came back as the
	# success of his burst was his *teammates'* share of grass he is the one
	# running onto. It reads about 0.28 in midfield and it is not a claim about
	# him at all. The complaint that found it was the plain one: he can never get
	# there first, and nothing in the number ever asked whether he could.
	#
	# `control_at_time` is that question asked properly. Nobody wins a ball before
	# it arrives, so every arrival is floored at the ball's journey -- which puts
	# the carrier and every defender who can cover the ground in 5.5 s on level
	# terms, and then the count of bodies decides it, which is what a ball knocked
	# into a defended third is actually decided by. It is the same function a
	# lofted pass into the box is priced with, for the same reason.
	var burst_seconds := SimCarryModel.carry_time(ctx, player, burst_dir, push)
	var burst_escape := _escape_value(beat_man, player, arrival)
	# A knock that outruns its carrier is a ball into space with a named
	# runner -- himself -- and is priced as one (`control_at_pass`, the through
	# ball's clock): he pays no reaction for a ball he chose, and an opponent
	# takes it only by getting in front of it (`AIMED_STEP_IN`). The neutral
	# race put every body that could reach the arrival by the ball's time on
	# level terms with the man running onto it, and read 0.56 on knocks that,
	# forced, were kept 70% two seconds on.
	var burst_success := ctx.value.control_at_pass(
		ctx, arrival, player.team, burst_seconds, player.id,
		beat_man.id if beat_man != null else -1, true)
	burst_success *= skill * burst_escape
	burst_success *= 1.0 - met_first(ctx, player, beat_man, burst_dir, push, burst_seconds)
	# The same question the carry above is asked. `SimCarryModel.room_ahead` shortens the knock
	# to fit the grass, which stops him aiming it off the pitch, and says nothing
	# about his aiming it *near* the line and mishitting it -- and this is the
	# touch with the longest travel in the game, so the aim error has the furthest
	# to spread. Left unpriced while the carry was priced, the softmax simply
	# moved the problem: carries out of play fell by a fifth and bursts out of
	# play rose by a fifth.
	burst_success *= SimCarryModel.in_play_odds(ctx, player, burst_dir, push, true)
	# The longest lane in the game, and the one most likely to have somebody
	# standing in it. Same term as the carry above and as every pass.
	# ...and the man it is being knocked past is not charged here as well. See
	# `SimPassModel.lane_survival`'s `ignore_id`: `burst_escape` above is his race and it is
	# the same man and the same act.
	burst_success *= SimPassModel.lane_survival(ctx, player, ctx.ball.ground_pos(), arrival, burst_seconds,
		0.0, beat_man.id if beat_man != null else -1)
	# Pace, acceleration and the room already won decide whether it comes off,
	# and all three are in the race above.
	#
	# The knock commits him past the ball: lose this one and the opponent has
	# possession *and* a man behind it, where losing a short touch leaves the
	# carrier still in the contest. That cost waited here unmodelled for a long
	# time rather than be papered over with a coefficient, and is now priced
	# where every candidate pays it -- `turnover_stretch` in `score_of` reads
	# the arrival point, and the arrival of a burst is exactly where the
	# nearest recovering shirt is furthest away.
	var b_xt := ctx.value.xt_at(player.team, arrival, ctx.pitch)
	var b_focus := tactics.focus_at(arrival.z, ctx.pitch)
	# The knock round the keeper arrives at an empty net, and only the shot
	# value can say so. Same rule as the probes above.
	var b_run := SimPassModel.arrival_gain(ctx, player.team, arrival, player.pos, player, burst_seconds)
	var b_gain: float = maxf(b_xt * b_focus + b_run, carry_shot_gain(ctx, player, arrival))
	SimDecision.note_factor(SimAblation.F_FOCUS, b_xt * b_focus - b_xt)
	SimDecision.note_factor(SimAblation.F_RETENTION, tactics.retention_bias())
	SimDecision.candidates.append({
		"action": SimDecision.Action.DRIBBLE,
		# Where he runs, too. `SimExecution.execute` hands this to the movement layer, and a
		# man who has knocked it twenty-five metres past a defender should not be
		# setting off toward the nine-metre mark.
		"point": arrival,
		"end": arrival,
		"dir": burst_dir,
		"escape": burst_escape,
		"away": SimCarryModel.awayness(challenger, player, burst_dir),
		"success": clampf(burst_success, 0.0, 0.98),
		"gain": b_gain,
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), arrival, ctx.pitch),
		# The longest action in the game, and until this it was discounted as
		# though it took a second like everything else. See `DISCOUNT_SECONDS`.
		"seconds": burst_seconds,
		"space": 1.0,
		# The execution has to push it as far as the score assumed it would. A
		# candidate scored on a nine-metre knock and then played as a four-metre
		# touch is the decision layer lying to itself about its own option.
		"push": push,
		"bias": tactics.retention_bias() * lerpf(0.9, 1.25, player.attrs.pace) * settle,
		# For the rare-act tally: the knock past the keeper is this candidate.
		"round_keeper": round_keeper,
	})
	# Offered here, where the candidate is on the list, and not at the gate:
	# two returns between them dropped it, and the tally read 15 offered, 0
	# played (`scenario --checks`, "Instruments").
	if round_keeper:
		ctx.tallies.decision.note_rare(SimDecisionTally.RARE_ROUND, false)
	if debug_parts:
		var beat_id: int = beat_man.id if beat_man != null else -1
		SimDecision.candidates[SimDecision.candidates.size() - 1]["parts"] = {
			"ctrl": ctx.value.control_at_pass(ctx, arrival, player.team, burst_seconds, player.id, beat_id, true),
			"escape": burst_escape,
			"skill_press": skill,
			"face": 1.0,
			"in_play": SimCarryModel.in_play_odds(ctx, player, burst_dir, push, true),
			"lane": SimPassModel.lane_survival(ctx, player, ctx.ball.ground_pos(), arrival, burst_seconds, 0.0, beat_id),
			"seconds": burst_seconds,
			"travel": SimConsts.horizontal_length(arrival - ctx.ball.ground_pos()),
			"push": push,
			"knock_met": met_at_touch(ctx, player, beat_man, burst_dir, push, burst_seconds),
			"knock_share": met_share(ctx, player, beat_man),
			"knock_first": met_first(ctx, player, beat_man, burst_dir, push, burst_seconds),
			# The lane with the man it is knocked past left in it: what he
			# alone would be charged as a leg in its road.
			"lane_him": SimPassModel.lane_survival(ctx, player, ctx.ball.ground_pos(), arrival, burst_seconds, 0.0, -1),
		}
	SimDecision.keep_factors()
