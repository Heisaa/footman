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
	var aim := goal
	var quality := 0.0
	var parts := {}
	if aim_by_price:
		# Where his own price says: the middle or a low corner (`goals_at_best`,
		# the aims the ball that found him was priced at).
		quality = expected_goals(ctx, player, from, aim, first_time)
		parts = last_parts.duplicate() if keep_parts else {}
		for side in [-1.0, 1.0]:
			var at := Vector3(goal.x, BEST_AIM_HIGH, goal.z + side * (ctx.pitch.goal_half_width - BEST_AIM_IN))
			var q := expected_goals(ctx, player, from, at, first_time)
			if q > quality:
				quality = q
				aim = at
				parts = last_parts.duplicate() if keep_parts else {}
	else:
		aim = pick_shot_aim(ctx, player, goal)
		quality = expected_goals(ctx, player, from, aim, first_time)
		parts = last_parts.duplicate() if keep_parts else {}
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
	# (`TRIVELA_CONTROL`, `SimTouch.TRIVELA_SIGMA`). Each is priced where its
	# ball goes -- the bodies its path clears (`shot_blockers` on its bow) and
	# the keeper it beats (`SimKeeper.beaten_chance`: the path, his reach, the
	# pace and the swerve he reads short) -- as a ratio to the straight ball,
	# which `expected_goals` has already priced. The best of the three is the
	# candidate: a variant inside it, never a candidate beside it.
	var power := shot_power(distance)
	var curl := 0.0
	var trivela := false
	var line := aim - from
	var foot_sign: float = 1.0 if SimStrikeModel.striking_foot(player, line) \
		== SimAttributes.FOOT_RIGHT else -1.0
	var technique := clampf(player.attrs.technique, 0.0, 1.0)
	var meant: float = SimStrikeModel.SHOT_CURL_BENT * technique * foot_sign
	var speed := SimTouch.shot_speed(player, power, line) * SimTouch.volley_power(from.y)
	var windup := SimExecution.plant_wait(ctx, player, from, aim,
		SimTouch.windup_for(SimTelemetry.Touch.SHOT, distance, power, first_time))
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
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	var straight_blockers := shot_blockers(ctx, player, from, aim)
	var straight_beat := maxf(SimKeeper.beaten_chance(ctx, keeper, from, aim, speed,
		SimStrikeModel.SHOT_CURL * technique * foot_sign, windup, sigma * distance), 0.01)
	var best := 1.0
	for flip in [1.0, -1.0]:
		var outside: bool = flip < 0.0
		var v_speed: float = speed if outside else speed * SimStrikeModel.SHOT_BENT_PACE
		var v_curl: float = meant * flip
		var bow := SimBallistics.curl_bow(v_curl, v_speed, distance)
		var bought := pow(0.72, float(shot_blockers(ctx, player, from, aim, bow) - straight_blockers))
		if not bend_bodies_only:
			bought *= SimKeeper.beaten_chance(ctx, keeper, from, aim, v_speed, v_curl, windup,
				sigma * distance * (SimTouch.TRIVELA_SIGMA if outside else 1.0)) / straight_beat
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
				SimTouch.shot_speed(player, power, line) * SimStrikeModel.SHOT_BENT_PACE,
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


## `first_time` is a strike at an arriving ball, which has no wind-up for
## the bodies in front of it to read. `keeper_run` is how much of `delay` the
## keeper has to move in, when he cannot start at once: a ball played across
## to the man who will strike it moves him only once it is struck, not while
## the passer turns with it, and to his station for where it is going rather
## than narrowed on a man who has not got it yet (`delay` when not given).
static func expected_goals(ctx: SimContext, player: SimPlayer, from: Vector3, aim: Vector3,
		first_time := false, delay := 0.0, keeper_run := NAN) -> float:
	if shot_from_act:
		return _goals_from_act(ctx, player, from, aim, first_time, delay,
			delay if is_nan(keeper_run) else keeper_run)
	var goal := ctx.pitch.target_goal(player.team)
	var dx := absf(goal.x - from.x)
	var dz := absf(from.z)
	var d: float = maxf(sqrt(dx * dx + dz * dz), 1.0)
	var half := ctx.pitch.goal_half_width
	var theta := absf(atan2(half - from.z, maxf(dx, 0.4)) - atan2(-half - from.z, maxf(dx, 0.4)))
	var angle_factor: float = pow(clampf(theta / 1.047, 0.0, 1.0), 0.7)
	# Calibrated against real shot data: about 0.26 from the penalty spot, 0.09
	# from the edge of the box, 0.03 from 25 m. Expected goals and expected
	# threat are compared directly when a player decides whether to shoot, so
	# getting their relative scale wrong means a team that walks it in or a team
	# that shoots from the halfway line.
	var base := 1.35 * exp(-0.11 * d) * angle_factor
	base *= lerpf(0.55, 1.35, player.attrs.finishing)
	# `delay` is how long before the shot is struck: a carry to the spot, a
	# setting touch. The defence does not wait for it -- what a shot *later* is
	# worth is priced against where they will be then, not where they stand
	# now. Priced now, a carry of half a metre was credited with a better shot
	# than the one on offer, every time, and the volley was taken down, the
	# cut-back held and the chance walked into two centre-backs.
	var pressure := ctx.pressure_on(player)
	if delay > 0.0:
		pressure = maxf(pressure, _pressure_after(ctx, player, from, delay))
	base *= lerpf(1.0, 0.35, clampf(pressure, 0.0, 1.5) / 1.5)
	base *= lerpf(0.8, 1.05, player.attrs.composure)
	# The backlift: `SimTouch.windup_for`, the same function `wind_up` plants
	# him with. The block reads it as its window and the body as its turn.
	var windup := SimExecution.plant_wait(ctx, player, from, aim,
		SimTouch.windup_for(SimTelemetry.Touch.SHOT, d, shot_power(d), first_time))
	# And whether there is a shot there at all from where his body is pointing
	# -- after the run-up has turned him onto the line (`faced_line`).
	# `SimOffBallTally.shot` scales the strike by the same number, so the chance the
	# engine prices and the ball it then hits are the same event: a man with the
	# goal over his shoulder gets a scuffed poke, and the way to a real shot is to
	# turn first.
	base *= SimStrikeModel.strike_scale(player, SimStrikeModel.faced_line(player, aim - from, windup))
	# The two things the model was blind to, and only those two
	# (`docs/THE_FOOTBALL.md` 2). The trap this proposal names is double-counting:
	# `aim_sigma` prices skill, pressure, speed, distance, composure, facing and
	# fatigue, and four of those are already above -- so multiplying by execution
	# accuracy, which was the obvious fix, counts them twice. Body facing is done,
	# by the other route, through `strike_scale` a line up.
	#
	# What is left is a man shooting while running flat out, who cannot get his
	# body over it, and a man at the end of ninety minutes, whose strike has gone.
	# Neither appears anywhere else in this function.
	var running: float = SimConsts.horizontal_length(player.vel) / maxf(player.max_speed(), 0.1)
	base *= lerpf(1.0, SHOT_AT_PACE, clampf(running, 0.0, 1.0))
	base *= lerpf(SHOT_SPENT, 1.0, clampf(player.stamina, 0.0, 1.0))
	# Bodies in the way. A man mid-recovery is not one of them: a keeper who
	# has committed and a defender the cut has just left are on the ground or
	# facing the wrong way, and the moment they are is *the* moment to strike
	# -- it is what waiting for the right moment waits for, and until this the
	# model could not see it, so the number never rose and there was never a
	# reason not to shoot early.
	# Two populations. Inside `SimDuel.BLOCK_RANGE` a body throws itself at
	# the strike on the backlift, and the chance is the act's own
	# (`block_chance`, one function for the price and the block); beyond it a
	# body in the corridor sticks a leg out after his reaction, the old count.
	base *= SimDuel.block_survival(ctx, player, from, aim, SHOT_PRICED_SPEED, windup + delay)
	base *= pow(0.72, float(shot_blockers(ctx, player, from, aim, 0.0, delay)))
	return clampf(base, 0.002, 0.92)


## Experiment switch: the chance of a goal read off this engine's own strike
## and keeper rather than a curve fitted to real shots -- the strike on target
## with the aim error `SimTouch.shot` will charge (`SimStrikeModel.on_target`),
## the keeper beaten by `_shot_response`'s numbers (`SimKeeper.beaten_chance`),
## and the bodies in the way as before. The attack drill (`tools/_attack.gd`)
## has shots priced 0.13 scoring 0.42-0.49: the curve is real football's, the
## keeper is not. On since 2026-10-19; false is the fitted curve.
static var shot_from_act := true
## Experiment switch: a shot struck later is priced against the keeper where
## he will be by then (`SimKeeper.priced_stand`). Off, he is where he stands at
## the decision, so a carry around him or a ball across him reads him beaten
## for certain: in `1v1-clear` a 1.7 m carry from a 0.37 shot was credited
## the cap, 0.92, and won. On since 2026-10-22; false is where he stands.
static var keeper_moves := true
## Experiment switch: the strike's aim error priced with the press and the
## challenge on him when it is struck, every man of theirs carried on as he
## is moving, the keeper too. Off, the pressure is forecast without the
## keeper and the challenge is the decision's: in `1v1-clear` the challenge
## on the striker went 0.14 at the decision to 0.70 at the strike, the keeper
## coming, and the strike drew 1.18 times the error priced (1.0 with it).
## In matches it does not earn its place: ten matches, the struck error 1.08
## times the priced at the median with it and without, on target priced
## 0.61 and played 0.52 (0.60 and 0.58 off), and shots a side 6.05 -> 4.40.
## Carried on at their pace, the men of theirs are not where they are when
## he strikes.
static var strike_closing := false
## Experiment switch: a shot struck now is priced against the keeper where his
## pace carries him through the wind-up. Off, where he stands at the
## decision: the attack drill's struck balls, priced from where the keeper
## was at the decision, read him beaten 0.82 where he was beaten 0.70 with
## the corner aimed at (`aim_by_price`); carried on at his pace, 0.69. With
## the aim drawn as now it moves the drill's rows little; ten matches, goals
## a side 2.25 -> 1.65, priced 1.92 -> 1.74, shots 6.05 -> 5.45. On since
## 2026-10-23; false is where he stands.
static var keeper_carries := true
## Experiment switch: the bend in a shot priced on the bodies its path clears
## and nothing else (`add_shot`). Off, it is priced on the keeper it beats as
## well (`SimKeeper.beaten_chance`), read off where he stands at the decision:
## from 30-38 m the bent ball was beaten 1.00 against 0.15 struck straight,
## the shot's price x1.6-3.5, where the act's keeper, who moves across before
## he dives, was beaten by a third of those on target
## (`tools/_long_shot_drill.gd --why`). The keeper is not yet a model to price
## against. On since 2026-10-20; false is the keeper's bend.
static var bend_bodies_only := true


static func _goals_from_act(ctx: SimContext, player: SimPlayer, from: Vector3, aim: Vector3,
		first_time: bool, delay: float, keeper_run: float) -> float:
	var goal := ctx.pitch.target_goal(player.team)
	var d: float = maxf(SimConsts.horizontal_length(goal - from), 1.0)
	var line := aim - from
	var power := shot_power(d)
	var windup := SimExecution.plant_wait(ctx, player, from, aim,
		SimTouch.windup_for(SimTelemetry.Touch.SHOT, d, power, first_time))
	var speed := SimTouch.shot_speed(player, power, line) * SimTouch.volley_power(from.y)
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.finishing, d,
		SimTouch.SHOT_AIM_BASE * ctx.config.shot_sigma_scale(d),
		SimStrikeModel.faced_line(player, line, windup))
	var until := delay + (windup if windup_pressure else 0.0)
	if strike_closing and delay + windup > 0.0:
		# The press and the challenge on him when he strikes, as the field
		# reads them (`SimContext.press_and_challenge`): every man of theirs,
		# the keeper too, carried on as he is moving, against him at the ball.
		var then := delay + windup
		var facing := SimConsts.horizontal(aim - from).normalized()
		var press_then := 0.0
		var chal_then := 0.0
		for oid in ctx.opponent_ids(player.team):
			var o := ctx.players[oid]
			if o.on_pitch:
				var pc := SimContext.press_and_challenge(from, player.vel, facing, o.pos + o.vel * then, o.vel,
					o.attrs.tackling)
				press_then += pc[0]
				chal_then += pc[1]
		var press_now := ctx.pressure_on(player)
		var chal_now := ctx.challenge_on(player)
		sigma *= (1.0 + 0.16 * clampf(press_then, 0.0, 2.5)) / (1.0 + 0.16 * press_now) \
			* (1.0 + SimStrikeModel.CHALLENGE_AIM * clampf(chal_then, 0.0, 2.0)) \
			/ (1.0 + SimStrikeModel.CHALLENGE_AIM * chal_now)
	elif until > 0.0:
		# Struck later, against the pressure that will be on him then.
		var later := _pressure_after(ctx, player, from, until)
		sigma *= (1.0 + 0.16 * maxf(later, ctx.pressure_on(player))) / (1.0 + 0.16 * ctx.pressure_on(player))
	var foot_sign: float = 1.0 if SimStrikeModel.striking_foot(player, line) == SimAttributes.FOOT_RIGHT else -1.0
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	var stand := Vector3.INF
	if keeper_moves and delay > 0.0 and keeper != null and keeper.on_pitch:
		stand = SimKeeper.priced_stand(ctx, keeper, from, keeper_run, keeper_run == delay)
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
	var lunge := SimDuel.block_survival(ctx, player, from, aim, SHOT_PRICED_SPEED, windup + delay)
	var corridor := pow(0.72, float(shot_blockers(ctx, player, from, aim, 0.0, delay)))
	if bodies_by_reach:
		# Each man in front: the better of his thrown block and the ball
		# running into him where his run has him (`SimDuel.standing_block`).
		var dir := SimConsts.horizontal(aim - from)
		var length := dir.length()
		dir /= maxf(length, 1e-3)
		lunge = 1.0
		corridor = 1.0
		for oid in ctx.opponent_ids(player.team):
			var o := ctx.players[oid]
			var thrown := SimDuel.block_chance(ctx, o, player, from, dir, speed, 0.0, 0.0, windup + delay)
			var standing := SimDuel.standing_block(o, from, dir, length, speed, sigma, delay, aim.y, windup,
				ctx.ball.last_touch_player == player.id)
			lunge *= 1.0 - maxf(thrown, standing)
	q *= lunge * corridor
	if keep_parts:
		last_parts = {"on": on, "beat": beat, "lunge": lunge, "corridor": corridor, "sigma": sigma}
	return clampf(q, 0.002, 0.92)


## Experiment switch: a shot not yet chosen -- the one a ball into the box
## buys, the carry toward a shot, the shot once he has turned onto it -- is
## priced at the best of the corners and the middle (`goals_at_best`), not
## at the middle of the goal; priced at the middle in some places and the
## corner in others, the ball into the box beat the carry and goals a side
## fell 1.8 -> 1.0 over five matches. Off, with the keeper at his station, the cut-back
## read a shot straight at him: `cross-byline`'s was priced 0.002 on arrival
## (`SimPassOptions.shot_when_met`), 0.31 at its best corner, about what a
## cut-back there scores. On since 2026-10-22; false is the middle.
static var best_aim := true
## Experiment switch: he aims where his own price is highest, of the aims a
## ball to him is priced at (`goals_at_best`). Off, the aim is drawn by
## lottery over `pick_shot_aim`'s own score -- distance from the keeper and
## height, sharper with composure and finishing -- and the shot is priced at
## the aim drawn: a square ball into the box priced 0.29 at its best aim was
## offered to its man at 0.16, and he passed it up for a hold or a pass. On,
## in `tools/_attack.gd` the square ball becomes his shot 45% of the time
## (17%) and scores 0.12 a ball (0.07), but where the keeper comes at the
## striker the corner is priced above what it scores (`1v1-clear` 0.54 v
## 0.35): the act's keeper takes those on his body, 2-6 m from the ball at
## the strike, more often than the price's -- most of it the keeper's run
## through the wind-up, which `keeper_carries` now prices (12-16 m 0.43 v
## 0.36 -> 0.43 v 0.42). Still off: from 16-20 m the corner goes on target
## 0.41 against 0.58 priced, and in ten matches shots from 23-40 m went 14
## -> 31 and from 17-23 m priced 0.22 and scored 0.12.
static var aim_by_price := false
## The corners, low, this far inside the post.
const BEST_AIM_IN := 0.5
const BEST_AIM_HIGH := 0.4


## `expected_goals` at the best of the corners and the middle, for a shot not
## yet chosen (`best_aim`), at the middle without it.
static func goals_at_best(ctx: SimContext, player: SimPlayer, from: Vector3,
		first_time := false, delay := 0.0, keeper_run := NAN) -> float:
	var goal := ctx.pitch.target_goal(player.team)
	var best := expected_goals(ctx, player, from, goal, first_time, delay, keeper_run)
	if not best_aim:
		return best
	for side in [-1.0, 1.0]:
		var aim := Vector3(goal.x, BEST_AIM_HIGH, goal.z + side * (ctx.pitch.goal_half_width - BEST_AIM_IN))
		best = maxf(best, expected_goals(ctx, player, from, aim, first_time, delay, keeper_run))
	return best


## For the instruments: `_goals_from_act` leaves its parts in `last_parts`.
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
## Experiment switch: over a delay, a man is a body in the shot's lane if his
## legs get him into it in time (`SimValueField.time_to_arrive`, his momentum
## and reaction included), not if he is within a corridor widened at
## `CORRIDOR_CLOSE` of his pace. Off, a cut-back's shot priced on arrival two
## seconds on had every defender within seven metres of its line in the way,
## the men running back toward their own goal included (x0.37,
## `cross-byline`). False is the widened corridor.
static var blockers_run := false
## Experiment switch: the strike priced against the pressure forecast for
## when it is struck, at the end of its wind-up (`_pressure_after`), and not
## only after a delay. Off, against the pressure at the decision: in matches
## the strike drew 1.2-1.35 times the aim error priced, and shots from 12-20 m
## were priced on target 0.62 and went on 0.42 (0.59 and 0.55 with it),
## priced 0.31 a shot and scored 0.16 (0.34 with it). On since 2026-10-23;
## false is the decision's pressure.
static var windup_pressure := true
## Experiment switch: a shot's bodies as each man's thrown block or the ball
## running into him within his reach where his run takes him, through the
## wind-up and the flight, a man sent to the ball running at the striker
## (`SimDuel.standing_block`). Off, a man inside lunge range was the thrown
## block's alone and anyone else a leg in a 1.1 m corridor at 0.72 each: in
## the attack drill shots from 12-16 m priced through the bodies 0.95 and
## got through 0.83 (0.96 and 0.94 with it), `cross-byline` 0.98 and 0.64,
## blocked mostly by the man pressing the shooter from in front, standing
## when the shot was chosen. On since 2026-10-23; false is the corridor.
static var bodies_by_reach := true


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
		if blockers_run and delay > 0.0:
			# In it, or his legs get him into it before it is struck.
			if SimExecution.near_segment(o.pos, from, aim, CORRIDOR, bow) \
					or SimValueField.time_to_arrive(o, _lane_point(o.pos, from, aim, bow),
						SimValueField.reaction_of(o)) <= delay:
				blockers += 1
			continue
		var corridor := CORRIDOR + o.max_speed() * CORRIDOR_CLOSE * delay
		if SimExecution.near_segment(o.pos, from, aim, corridor, bow):
			blockers += 1
	return blockers


## The point of a shot's lane (bent by `bow`) nearest `p`.
static func _lane_point(p: Vector3, a: Vector3, b: Vector3, bow: float) -> Vector3:
	var ab := SimConsts.horizontal(b - a)
	var length_sq: float = ab.length_squared()
	if length_sq < 1e-6:
		return a
	var t: float = clampf(SimConsts.horizontal(p - a).dot(ab) / length_sq, 0.0, 1.0)
	var at := a + ab * t
	if bow != 0.0:
		var dir := ab / sqrt(length_sq)
		at += Vector3(-dir.z, 0.0, dir.x) * (-4.0 * bow * t * (1.0 - t))
	return Vector3(at.x, 0.0, at.z)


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
