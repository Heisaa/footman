extends SceneTree
## The keeper against the bend (`SimTrajectory.seen`): the same shot, struck
## at the same corner with the same seed, straight and bent, at a keeper with
## nobody else in the way. Prints how often each goes in and how far the bend
## was misread when he resolved the save.
##     godot --headless --script res://tools/_bend_read_probe.gd

const SEEDS := 80
const AIM_Y := 1.7
const DISTANCES := [16.0, 22.0, 28.0]
## The shot's shape (`SHOT_CURL`), then the meant bend each way.
const VARIANTS := [["straight", NAN, false], ["bent in", 1.0, false], ["trivela", -1.0, true]]


func _init() -> void:
	print("Shots at a lone keeper, %d seeds each (corners at %.1f m, alternating sides)" % [SEEDS, AIM_Y])
	print("  %-6s %-9s %6s %6s %8s %9s" % ["dist", "strike", "goals", "saved", "wide", "misread"])
	for d in DISTANCES:
		for v in VARIANTS:
			_row(d, v)
	quit()


func _row(distance: float, v: Array) -> void:
	var goals := 0
	var saved := 0
	var wide := 0
	var misread := 0.0
	var faced := 0
	var priced := 0.0
	for i in SEEDS:
		var opts := SimRunner.Options.new()
		opts.seed_value = 1 + i
		opts.minutes = 90.0
		opts.scenario = SimScenarios.by_name("long-range")
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var man: SimPlayer = ctx.players[ctx.ball.last_touch_player]
		var team := man.team
		var dir := ctx.pitch.attack_dir(team)
		# Everybody but the keeper out of it.
		for p in ctx.players:
			if p != man and not p.is_keeper:
				p.pos = Vector3(-dir * 20.0, 0.0, p.pos.z)
				p.vel = Vector3.ZERO
		man.pos = Vector3((ctx.pitch.half_length - distance) * dir, 0.0, 0.0)
		ctx.ball.reset(man.pos + Vector3(dir * 0.5, SimConsts.BALL_RADIUS, 0.0))
		var goal := ctx.pitch.target_goal(team)
		var side := 1.0 if i % 2 == 0 else -1.0
		var aim := Vector3(goal.x, AIM_Y, side * (ctx.pitch.goal_half_width - 0.6))
		var curl := NAN
		if not is_nan(float(v[1])):
			var foot := 1.0 if SimStrikeModel.striking_foot(man, aim - ctx.ball.pos) \
				== SimAttributes.FOOT_RIGHT else -1.0
			curl = float(v[1]) * foot * SimStrikeModel.SHOT_CURL_BENT \
				* clampf(man.attrs.technique, 0.0, 1.0)
		var keeper := ctx.teams[SimConsts.other_team(team)].keeper()
		var power := SimShotOptions.shot_power(distance)
		var line := aim - ctx.ball.pos
		var speed := SimTouch.shot_speed(man, power, line)
		var sigma := SimStrikeModel.aim_sigma(ctx, man, man.attrs.finishing, distance,
			SimTouch.SHOT_AIM_BASE * ctx.config.shot_sigma_scale(), line)
		var tech := clampf(man.attrs.technique, 0.0, 1.0)
		var s0 := SimKeeper.beaten_chance(ctx, keeper, ctx.ball.pos, aim, speed,
			SimStrikeModel.SHOT_CURL * tech, 0.0, sigma * distance)
		var v_speed := speed if bool(v[2]) or is_nan(curl) else speed * SimStrikeModel.SHOT_BENT_PACE
		var s1 := SimKeeper.beaten_chance(ctx, keeper, ctx.ball.pos, aim, v_speed,
			SimStrikeModel.SHOT_CURL * tech if is_nan(curl) else curl, 0.0,
			sigma * distance * (SimTouch.TRIVELA_SIGMA if bool(v[2]) else 1.0))
		priced += s1
		SimTouch.shot(ctx, man, aim, power, false, 0.2, false, curl, bool(v[2]))
		var outcome := ""
		for t in 240:
			m.tick()
			for e in ctx.telemetry.events:
				if int(e["ev"]) == SimTelemetry.Ev.GOAL:
					outcome = "goal"
				elif int(e["ev"]) == SimTelemetry.Ev.SAVE:
					outcome = "saved"
			if outcome != "":
				break
			if not ctx.in_play:
				outcome = "wide"
				break
		for e in ctx.telemetry.events:
			if int(e["ev"]) == SimTelemetry.Ev.SHOT and e.has("k_misread"):
				misread += float(e["k_misread"])
				faced += 1
		match outcome:
			"goal": goals += 1
			"saved": saved += 1
			_: wide += 1
	print("  %4.0f m %-9s %6d %6d %8d %7.2f m   priced beaten %.2f, on target beat %.2f" % [
		distance, v[0], goals, saved, wide, misread / maxf(float(faced), 1.0), priced / SEEDS,
		float(goals) / maxf(float(goals + saved), 1.0)])
