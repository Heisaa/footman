class_name SimShotOptions
extends RefCounted
## The shot and the chip as candidates, and what a shot is worth.


## And below this much orientation there is no strike at goal on the list at all.
##
## The damp above prices a rushed strike and cannot forbid one. Measured on
## `shot-edge` (`./run.sh replay --scenario shot-edge --seed 4001 --tick 1`):
## with `set 0.50` already applied the shot scores 0.1356 against the settling
## touch's 0.0820, takes **98%** of the softmax, and is struck at **0.01 s** --
## 1.0 shots and 0.0 carries a trial, every trial, from a man who has this
## instant come by the ball with two centre-backs four metres in front of him
## (`docs/THE_FOOTBALL.md` 41).
##
## The beat is a fact about a body, so it is a gate as well as a price, and
## the gate is narrow -- only a man whose ball is already under his control and who has had *no* look at all. A ball
## arriving with pace is a first-time strike and a different act: `readiness`
## counts its flight as preparation, and this is skipped for it besides.
## Everything above the floor is priced by the damp exactly as before.
const SET_STRIKE_FLOOR := 0.25


## Experiment switch: the shot's pace is priced on the hips he strikes it with.
## The wind-up turns him onto the line (`SimExecution.wind_up`) and
## `SimTouch.shot` reads `SimStrikeModel.strike_scale` after the turn; the
## price read it before, on the hips as they stood, while the aim beside it
## already read the turn (`SimStrikeModel.faced_line`). A man side-on to goal
## was priced a 12 to 15 m/s poke and struck it at 23, so a shot from the edge
## of the box was worth nothing to him until he happened to face it. False is
## the pace of the hips as they stand.
static var pace_on_turn := true


## The pace a shot leaves at after a wind-up of `windup` seconds: on the hips
## the turn leaves him with. One reading for the price, the keeper's bend
## and the blockers at the plant.
static func struck_pace(player: SimPlayer, power: float, line: Vector3, windup: float) -> float:
	return SimTouch.shot_speed(player, power,
		SimStrikeModel.faced_line(player, line, windup) if pace_on_turn else line)


static func add_shot(ctx: SimContext, player: SimPlayer, first_time: bool) -> void:
	var goal := ctx.pitch.target_goal(player.team)
	var from := ctx.ball.pos
	var distance := SimConsts.horizontal_length(goal - from)
	if distance > 38.0:
		return
	# The beat, as a gate. See `SET_STRIKE_FLOOR`; `_apply_set_damp` is the price
	# either side of it, and this is before `add_chip` because a chip at goal is
	# a strike and earns the same beat.
	if not first_time and SimDecision.readiness(ctx, player) < SET_STRIKE_FLOOR:
		return
	var aim := pick_shot_aim(ctx, player, goal)
	var quality := expected_goals(ctx, player, from, aim, first_time)
	var parts := last_parts.duplicate() if keep_parts else {}
	# Not every sight of goal is a shot, and the floor is here to keep a hopeless
	# attempt out of the softmax rather than to decide anything: a candidate
	# nobody would ever take still widens the spread of scores, and the spread is
	# what the temperature is measured against.
	#
	# At 0.075 it was doing a quite different job. The calibration in
	# `expected_goals` puts the edge of the box at about 0.09 before pressure and
	# bodies in the way are counted, so a shot from beyond eighteen yards -- or
	# from the edge of it with a man closing -- was not scored badly, it was never
	# generated at all. Whether a shot from twenty-two metres is worth taking is a
	# question the score answers on its own, against a turnover priced at
	# POSSESSION_VALUE plus the threat conceded, and answering it a second time
	# with a gate is how a team ends up with no long shots in it. 0.025 is roughly
	# twenty-five metres for an ordinary player with a clear sight of goal, and
	# less than that for one who has neither.
	var tactics := ctx.tactics(player.team)
	# Losing the ball with a shot costs little: the ball ends up deep in the
	# opponent's half either way. That restart is also where the possession
	# stands afterwards, so it is the point `score_of` prices the turnover at.
	var restart := Vector3(goal.x * 0.75, 0.0, 0.0)
	var loss := ctx.value.xt_at(SimConsts.other_team(player.team), restart, ctx.pitch)
	# The chip is generated whether or not the driven shot clears its floor: the
	# moment it exists for is exactly the one where the straight shot is poor.
	add_chip(ctx, player, from, goal, distance, first_time, tactics, restart, loss)
	# The strike. Three ways to hit the same ball at the same corner, and the
	# foot picks the side of the bend (`curl_for`'s sign), so the choice is how,
	# never which way: through the laces, straight at full pace; with the
	# inside, bent and slower (`SimStrikeModel.SHOT_BENT_PACE`); with the
	# outside, bent the other way at full pace for a control tax
	# (`TRIVELA_CONTROL`, `SimTouch.TRIVELA_SIGMA`). Each is priced by the
	# bodies its path clears (`shot_blockers` on its bow) as a ratio to the
	# straight ball, which `expected_goals` has already priced. The best of the
	# three is the candidate: a variant inside it, never a candidate beside it.
	var power := shot_power(distance)
	var curl := 0.0
	var trivela := false
	var line := aim - from
	var foot_sign: float = 1.0 if SimStrikeModel.striking_foot(player, line) \
		== SimAttributes.FOOT_RIGHT else -1.0
	var technique := clampf(player.attrs.technique, 0.0, 1.0)
	var meant: float = SimStrikeModel.SHOT_CURL_BENT * technique * foot_sign
	var speed := struck_pace(player, power, line, SimExecution.plant_wait(ctx, player, from, aim,
		SimTouch.windup_for(SimTelemetry.Touch.SHOT, maxf(distance, 1.0), power, first_time)) if pace_on_turn else 0.0) \
		* SimTouch.volley_power(from.y)
	# The strike's aim error, as `SimTouch.shot` will charge it: a first-time
	# ball by the turn and pace it needs (`first_time_aim`), a ball met off the
	# grass by its height (`volley_sigma`). `expected_goals` is calibrated on
	# shots as football takes them and reads none of this, so what these make
	# harder is priced as the share of the frame the strike still finds against
	# the same shot set (`SimStrikeModel.on_target`). It replaces a flat 0.6 on
	# every first-time shot, which charged a layoff struck back up its own line
	# the same as a ball forced square at pace.
	var set_sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.finishing, distance,
		SimTouch.SHOT_AIM_BASE * ctx.config.shot_sigma_scale(distance), line)
	var sigma := set_sigma * SimTouch.volley_sigma(player, from.y) \
		* (SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), line) if first_time else 1.0)
	var struck := 1.0
	if sigma > set_sigma:
		struck = SimStrikeModel.on_target(ctx, from, aim, sigma, SimTouch.SHOT_ELEVATION_SPREAD, speed) \
			/ maxf(SimStrikeModel.on_target(ctx, from, aim, set_sigma, SimTouch.SHOT_ELEVATION_SPREAD, speed), 1e-3)
		quality *= clampf(struck, 0.0, 1.0)
	var straight_blockers := shot_blockers(ctx, player, from, aim)
	var best := 1.0
	for flip in [1.0, -1.0]:
		var outside: bool = flip < 0.0
		var v_speed: float = speed if outside else speed * SimStrikeModel.SHOT_BENT_PACE
		var v_curl: float = meant * flip
		var bow := SimBallistics.curl_bow(v_curl, v_speed, distance)
		var bought := pow(0.72, float(shot_blockers(ctx, player, from, aim, bow) - straight_blockers))
		if outside:
			bought *= SimDecision.TRIVELA_CONTROL
		if bought > best:
			best = bought
			curl = v_curl
			trivela = outside
	if curl != 0.0:
		quality = minf(quality * best, 0.92)
		ctx.tallies.decision.note_rare(SimDecisionTally.RARE_TRIVELA if trivela \
			else SimDecisionTally.RARE_BEND, false)
		# What the bend buys, as the exact multiplier it put on `quality`, so
		# `--ablate` can take it back out.
		SimDecision.note_factor(SimAblation.F_CURL, best)
	if quality < 0.025:
		return
	SimDecision.candidates.append({
		"action": SimDecision.Action.SHOOT,
		"aim": aim,
		# Not `point`: the debug overlay draws the arrow at that key, and a shot's
		# arrow is its aim.
		"end": restart,
		"success": quality,
		"gain": 1.0,
		"loss": loss,
		"first_time": first_time,
		# A shot is already scored in the same currency as everything else --
		# success times gain, where the success is the chance of scoring and the
		# gain is the goal -- so this multiplier is not the knob for how often the
		# engine shoots. It is what a shot is worth *over and above* the goal it
		# might be: the corner, the rebound, the ball that stays in their half.
		# Somewhere around one, in other words.
		#
		# At a third to two thirds, which is where it was, it was instead a
		# standing tax, and the tax decided the whole of the engine's behaviour in
		# the penalty area. Expected threat peaks at 0.38 near the penalty spot,
		# and a shot from there with a man closing and two bodies in the way is
		# worth about 0.12 once `expected_goals` has counted them -- so carrying
		# the ball in the six-yard box scored better than striking it, every time,
		# and the carry is what got played.
		"bias": lerpf(0.75, 1.25, tactics.directness),
		"power": power,
	})
	if keep_parts:
		SimDecision.candidates[-1]["parts"] = parts
	if curl != 0.0:
		SimDecision.candidates[-1]["curl"] = curl
		if trivela:
			SimDecision.candidates[-1]["trivela"] = true
	# The same shot struck once he has it under control, which is what taking
	# it down defers to (`SimDecision.hold_score`): with a wind-up the bodies in
	# front of him can read, and the set strike's aim.
	if first_time:
		var set_xg := expected_goals(ctx, player, from, aim, false)
		var ft_xg := expected_goals(ctx, player, from, aim, true)
		SimDecision.candidates[-1]["set_success"] = minf(
			quality / maxf(struck, 1e-3) * set_xg / maxf(ft_xg, 1e-4), 0.92)
	SimDecision.keep_factors()


## Picks where in the goal to aim.
##
## Chosen by softmax over the available corners, not by always taking the one
## furthest from the keeper. Always picking the best corner means every shot
## that stays on target is an unsaveable one, and the conversion rate ends up
## three times what football produces. Composure and finishing sharpen the
## choice; a hurried player often just hits it down the middle.
static func pick_shot_aim(ctx: SimContext, player: SimPlayer, goal: Vector3) -> Vector3:
	var options := _aim_lottery(ctx, player, ctx.ball.pos, goal, SimDecision.aim_weights)
	var idx: int = ctx.rng.weighted_index(SimDecision.aim_weights)
	return options[maxi(idx, 0)]


## The aims `pick_shot_aim` draws from, for a strike from `from`, with their
## weights written into `weights`.
static func _aim_lottery(ctx: SimContext, player: SimPlayer, from: Vector3, goal: Vector3,
		weights: PackedFloat32Array) -> Array:
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	var half := ctx.pitch.goal_half_width - 0.5
	var options := [
		Vector3(goal.x, 0.5, -half),
		Vector3(goal.x, 0.5, half),
		Vector3(goal.x, 1.7, -half * 0.8),
		Vector3(goal.x, 1.7, half * 0.8),
		Vector3(goal.x, 0.6, -half * 0.35),
		Vector3(goal.x, 0.6, half * 0.35),
		Vector3(goal.x, 0.5, 0.0),
	]
	if weights.size() != options.size():
		weights.resize(options.size())
	var scores := PackedFloat32Array()
	scores.resize(options.size())
	var best := -INF
	# His foot's own bend, the inside of the boot: a corner it carries away from
	# the keeper is further from him by what he reads short
	# (`SimKeeper.bend_cost`), and a finisher picks the corner his foot bends
	# into. The same metres as the distance beside it.
	var power := shot_power(SimConsts.horizontal_length(goal - from))
	var windup := SimExecution.plant_wait(ctx, player, from, goal, SimTouch.windup_for(SimTelemetry.Touch.SHOT,
		SimConsts.horizontal_length(goal - from), power, false))
	for i in options.size():
		var o: Vector3 = options[i]
		var score := 0.0
		if keeper != null:
			var line: Vector3 = o - from
			var sign: float = 1.0 if SimStrikeModel.striking_foot(player, line) \
				== SimAttributes.FOOT_RIGHT else -1.0
			var bend := SimKeeper.bend_cost(keeper, from, o,
				struck_pace(player, power, line, windup) * SimStrikeModel.SHOT_BENT_PACE,
				SimStrikeModel.SHOT_CURL_BENT * clampf(player.attrs.technique, 0.0, 1.0) * sign, windup)
			score += minf(keeper.dist_to(o) + bend, 8.0)
		score += (2.0 - o.y) * 0.6
		scores[i] = score
		best = maxf(best, score)
	# Placement is a skill: a composed finisher discriminates between corners,
	# a panicked one barely does.
	var temperature: float = lerpf(4.0, 0.7, (player.attrs.composure + player.attrs.finishing) * 0.5)
	temperature /= maxf(1.0 + ctx.pressure_on(player) * 0.6, 1.0)
	for i in options.size():
		weights[i] = exp((scores[i] - best) / maxf(temperature, 0.05))
	return options


## `expected_goals` of a shot not yet chosen as he will take it: over the aims
## he draws (`pick_shot_aim`), each by its weight.
static func goals_by_lottery(ctx: SimContext, player: SimPlayer, from: Vector3,
		first_time := false, delay := 0.0, keeper_run := NAN) -> float:
	var goal := ctx.pitch.target_goal(player.team)
	var options := _aim_lottery(ctx, player, from, goal, _lottery_weights)
	var total := 0.0
	var weight := 0.0
	for i in options.size():
		var w: float = _lottery_weights[i]
		if w < LOTTERY_FLOOR:
			continue
		total += w * expected_goals(ctx, player, from, options[i], first_time, delay, keeper_run)
		weight += w
	return total / maxf(weight, 1e-6)


static var _lottery_weights := PackedFloat32Array()
## Aims drawn less often than this against the likeliest are left out of the
## expectation: they add a forecast each and nothing to the sum.
const LOTTERY_FLOOR := 0.02


## The engine's own estimate of shot quality. It informs the choice; the actual
## outcome is resolved physically by the flight of the ball and the keeper.
## The power a shot from this range is struck with, 0..1 over the shot
## speed range: one function for the candidate and the wind-up priced on it.
static func shot_power(distance: float) -> float:
	return clampf(0.5 + distance / 40.0, 0.45, 1.0)


## Experiment switch: a shot struck now is priced against the keeper where his
## pace carries him through the wind-up. Off, where he stands at the
## decision: the attack drill's struck balls, priced from where the keeper
## was at the decision, read him beaten 0.82 where he was beaten 0.70 with
## the corner aimed at (`aim_by_price`); carried on at his pace, 0.69. With
## the aim drawn as now it moves the drill's rows little; ten matches, goals
## a side 2.25 -> 1.65, priced 1.92 -> 1.74, shots 6.05 -> 5.45. On since
## 2026-10-23; false is where he stands.
static var keeper_carries := true


## `first_time` is a strike at an arriving ball, which has no wind-up for
## the bodies in front of it to read. `keeper_run` is how much of `delay` the
## keeper has to move in, when he cannot start at once: a ball played across
## to the man who will strike it moves him only once it is struck, not while
## the passer turns with it, and to his station for where it is going rather
## than narrowed on a man who has not got it yet (`delay` when not given).
static func expected_goals(ctx: SimContext, player: SimPlayer, from: Vector3, aim: Vector3,
		first_time := false, delay := 0.0, keeper_run := NAN) -> float:
	var kr := delay if is_nan(keeper_run) else keeper_run
	var goal := ctx.pitch.target_goal(player.team)
	var d: float = maxf(SimConsts.horizontal_length(goal - from), 1.0)
	var line := aim - from
	var power := shot_power(d)
	var windup := SimExecution.plant_wait(ctx, player, from, aim,
		SimTouch.windup_for(SimTelemetry.Touch.SHOT, d, power, first_time))
	var speed := struck_pace(player, power, line, windup) * SimTouch.volley_power(from.y)
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.finishing, d,
		SimTouch.SHOT_AIM_BASE * ctx.config.shot_sigma_scale(d),
		SimStrikeModel.faced_line(player, line, windup))
	var until := delay + windup
	if until > 0.0:
		# Struck later, against the pressure that will be on him then.
		var later := _pressure_after(ctx, player, from, until)
		sigma *= (1.0 + 0.16 * maxf(later, ctx.pressure_on(player))) / (1.0 + 0.16 * ctx.pressure_on(player))
	var foot_sign: float = 1.0 if SimStrikeModel.striking_foot(player, line) == SimAttributes.FOOT_RIGHT else -1.0
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	var stand := Vector3.INF
	if delay > 0.0 and keeper != null and keeper.on_pitch:
		stand = SimKeeper.priced_stand(ctx, keeper, from, kr, kr == delay)
	elif keeper_carries and keeper != null and keeper.on_pitch:
		# Struck now, at the end of the wind-up: he is where his pace has
		# carried him by then.
		var carried := keeper.pos + SimConsts.horizontal(keeper.vel) * windup
		stand = ctx.pitch.clamp_to_pitch(carried, 0.0)
	var on := SimStrikeModel.on_target(ctx, from, aim, sigma, SimTouch.SHOT_ELEVATION_SPREAD, speed)
	var beat := SimKeeper.beaten_chance(ctx, keeper, from, aim, speed,
		SimStrikeModel.SHOT_CURL * clampf(player.attrs.technique, 0.0, 1.0) * foot_sign, windup, sigma * d, stand,
		SimStrikeModel.weight_sigma(player, player.attrs.finishing),
		sigma * SimStrikeModel.ELEVATION_SHARE * SimTouch.SHOT_ELEVATION_SPREAD * d)
	var q := on * beat
	# Each man in front: the better of his thrown block and the ball
	# running into him where his run has him (`SimDuel.standing_block`).
	var dir := SimConsts.horizontal(aim - from)
	var length := dir.length()
	dir /= maxf(length, 1e-3)
	var lunge := 1.0
	# A first-time future strike (pull-back / cut-back) has no backlift to read
	# during the pass's flight; bodies already in the corridor are priced by
	# `standing_block` carried over `delay`.
	var block_wu := windup if (SimPassOptions.byline_priced and first_time) else windup + delay
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		var thrown := SimDuel.block_chance(ctx, o, player, from, dir, speed, 0.0, 0.0, block_wu)
		var standing := SimDuel.standing_block(o, from, dir, length, speed, sigma, delay, aim.y, windup,
			ctx.ball.last_touch_player == player.id)
		lunge *= 1.0 - maxf(thrown, standing)
	q *= lunge
	if keep_parts:
		last_parts = {"on": on, "beat": beat, "lunge": lunge, "corridor": 1.0, "sigma": sigma}
	return clampf(q, 0.002, 0.92)


## The corners, low, this far inside the post.
const BEST_AIM_IN := 0.5
const BEST_AIM_HIGH := 0.4


## `expected_goals` at the best of the corners and the middle, for a shot not
## yet chosen.
static func goals_at_best(ctx: SimContext, player: SimPlayer, from: Vector3,
		first_time := false, delay := 0.0, keeper_run := NAN) -> float:
	var goal := ctx.pitch.target_goal(player.team)
	var best := expected_goals(ctx, player, from, goal, first_time, delay, keeper_run)
	for side in [-1.0, 1.0]:
		var aim := Vector3(goal.x, BEST_AIM_HIGH, goal.z + side * (ctx.pitch.goal_half_width - BEST_AIM_IN))
		best = maxf(best, expected_goals(ctx, player, from, aim, first_time, delay, keeper_run))
	return best


## For the instruments: `expected_goals` leaves its parts in `last_parts`.
static var keep_parts := false
static var last_parts := {}


## How closed down he will be at `from` after `seconds`: 1.5, the pressure
## scale's top, for a man who can be on him by then, falling to nothing for one
## `PRESS_LATE` behind that.
const PRESS_LATE := 0.5
const PRESS_ON := 1.5
## A man this close is on him.
const PRESS_REACH := 1.5


static func _pressure_after(ctx: SimContext, player: SimPlayer, from: Vector3, seconds: float) -> float:
	var worst := 0.0
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper or o.recovery_ticks > 0:
			continue
		var t := SimValueField.time_to_arrive(o, from, o.reaction) \
			- PRESS_REACH / maxf(o.max_speed(), 1.0)
		worst = maxf(worst, clampf(1.0 - (t - seconds) / PRESS_LATE, 0.0, 1.0) * PRESS_ON)
	return worst


## The pace the block model prices a shot at before the power is chosen.
const SHOT_PRICED_SPEED := 22.0
## The share of his top speed a defender closes the shooting corridor at, over a
## delay: sideways, off a standing start, reading it.
const CORRIDOR_CLOSE := 0.4
## How near a shot's line a man has to be to be a leg in it.
const CORRIDOR := 1.1


## Bodies on a shot's corridor, the count `expected_goals` charges -- and, with
## a `bow`, the same count on the bent corridor, which is what the curled shot
## is priced by. Split out so the two paths cannot drift apart.
static func shot_blockers(ctx: SimContext, player: SimPlayer, from: Vector3, aim: Vector3, bow: float = 0.0,
		delay := 0.0) -> int:
	var blockers := 0
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		# Inside lunge range he is `block_chance`'s, not a leg in the corridor.
		# A shot `delay` from now has the corridor as wide as he can close in it.
		if not o.on_pitch or o.recovery_ticks != 0 or o.dist_to(from) <= SimDuel.BLOCK_RANGE:
			continue
		var corridor := CORRIDOR + o.max_speed() * CORRIDOR_CLOSE * delay
		if SimExecution.near_segment(o.pos, from, aim, corridor, bow):
			blockers += 1
	return blockers


## How far off his line the keeper has to be before there is anything to chip
## him over, or to knock the ball round.
const CHIP_KEEPER_OUT := 3.5
## What a chip is worth at most. It is a finish that trades power for placement
## over a stranded man, not a better way to shoot.
const CHIP_CEILING := 0.6


## The chip, one of the three answers to the keeper's one-on-one: a keeper
## off his line is a goal with a man standing in front of it, and the answer is
## over him. Generated beside the driven shot, never instead of it; the softmax
## takes whichever the situation pays.
static func add_chip(ctx: SimContext, player: SimPlayer, from: Vector3, goal: Vector3,
		distance: float, first_time: bool, tactics: SimTactics, restart: Vector3, loss: float) -> void:
	if distance < 7.0 or distance > 26.0:
		return
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	if keeper == null or not keeper.on_pitch:
		return
	var off_line := SimConsts.horizontal_length(goal - keeper.pos)
	if off_line < CHIP_KEEPER_OUT:
		return
	var quality := _chip_quality(ctx, player, from, goal, off_line)
	# Chipped first time, the same price as the driven shot's (`add_shot`).
	var struck := 1.0
	if first_time:
		var line := goal - from
		var set_sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.finishing, distance,
			SimTouch.SHOT_AIM_BASE * ctx.config.shot_sigma_scale(distance), line)
		var at := Vector3(goal.x, ctx.pitch.goal_height * 0.5, 0.0)
		struck = clampf(SimStrikeModel.on_target(ctx, from, at,
			set_sigma * SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), line),
			SimTouch.SHOT_ELEVATION_SPREAD)
			/ maxf(SimStrikeModel.on_target(ctx, from, at, set_sigma, SimTouch.SHOT_ELEVATION_SPREAD), 1e-3),
			0.0, 1.0)
		quality *= struck
	if quality < 0.02:
		return
	ctx.tallies.decision.note_rare(SimDecisionTally.RARE_CHIP, false)
	SimDecision.candidates.append({
		"action": SimDecision.Action.SHOOT,
		# Solved as a dropping arc: the aim is the grass just over the line, and
		# `SimOffBallTally.shot` lofts it there. The keeper's save model still gets its
		# say from the forecast, which is what makes a bad chip a catch.
		"aim": Vector3(goal.x + ctx.pitch.attack_dir(player.team) * 0.8, 0.0, 0.0),
		"chip": true,
		"end": restart,
		"success": quality,
		"gain": 1.0,
		"loss": loss,
		"first_time": first_time,
		"bias": lerpf(0.75, 1.25, tactics.directness),
		"power": 0.4,
	})
	if first_time:
		SimDecision.candidates[-1]["set_success"] = minf(quality / maxf(struck, 1e-3), CHIP_CEILING)
	SimDecision.keep_factors()


## The chance a chip from here beats a keeper standing `off_line` metres out.
## Its own small model rather than `expected_goals` with the keeper deleted: the
## things that decide a chip -- touch, composure, and how much goal is behind
## the man -- are not the things that decide a drive.
static func _chip_quality(ctx: SimContext, player: SimPlayer, from: Vector3, goal: Vector3,
		off_line: float) -> float:
	var dx := absf(goal.x - from.x)
	var dz := absf(from.z)
	var d: float = maxf(sqrt(dx * dx + dz * dz), 1.0)
	var half := ctx.pitch.goal_half_width
	var theta := absf(atan2(half - from.z, maxf(dx, 0.4)) - atan2(-half - from.z, maxf(dx, 0.4)))
	var base: float = 0.9 * exp(-0.085 * d) * pow(clampf(theta / 1.047, 0.0, 1.0), 0.7)
	base *= lerpf(0.45, 1.1, player.attrs.technique)
	base *= lerpf(0.85, 1.05, player.attrs.composure)
	base *= lerpf(1.0, 0.45, clampf(ctx.pressure_on(player), 0.0, 1.5) / 1.5)
	# The whole point of the act: the further out he is, the more net is behind
	# him, and on his line there is nothing to chip over at all.
	base *= clampf((off_line - CHIP_KEEPER_OUT) / 6.0, 0.0, 1.0)
	base *= SimStrikeModel.strike_scale(player, goal - from)
	# Only a body close to the striker can block a ball that leaves the ground.
	var blockers := 0
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		if o.on_pitch and not o.is_keeper and o.dist_to(from) < 4.0 \
				and o.dist_to(from) > 0.8 and SimExecution.near_segment(o.pos, from, goal, 1.1):
			blockers += 1
	base *= pow(0.72, float(blockers))
	return clampf(base, 0.0, CHIP_CEILING)
