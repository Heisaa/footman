extends SceneTree
## One lofted pass struck at each length on an empty pitch, flown until it
## first comes back under 0.3 m: the time it was up, where it came down and
## the highest it went, against the length and flight it was asked for. The
## act alone (`SimBallistics.bounce_lands`); `SimStrikeModel.noise_scale=0`
## takes the strike's error out.
##
##   godot --headless --script res://tools/_loft_bench.gd -- [--exp Class.var=v,...] [--onto]
##       [--strikes N] [--passing S]
##
## `--onto` strikes the ball flighted onto its man (`SimTouch.loft_onto`,
## which it needs on) and adds the longer balls. `--strikes N` strikes each
## length N times with the strike's error on, by a passer of `--passing`
## (default 1), and prints how far from where it was asked to come down the
## ball did: along its line and across it.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var onto := false
	var strikes := 0
	var passing := 1.0
	for i in args.size():
		if args[i] == "--exp":
			ToolExperiments.apply(args[i + 1])
		if args[i] == "--onto":
			onto = true
		if args[i] == "--strikes":
			strikes = int(args[i + 1])
		if args[i] == "--passing":
			passing = float(args[i + 1])
	var lengths := [8.0, 12.0, 15.0, 20.0, 23.0, 30.0, 40.0]
	if onto:
		lengths = [30.0, 35.0, 40.0, 45.0, 48.0]
	for d in lengths:
		var opts := SimRunner.Options.new()
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var p := ctx.players[ctx.team_players[0][5]]
		for q in ctx.players:
			if q != p:
				q.pos = Vector3(0, 0, 33.0)
		p.pos = Vector3(-20, 0, 0)
		p.facing = 0.0
		p.attrs.passing = passing
		ctx.in_play = true
		if strikes > 0:
			_scatter(ctx, p, d, onto, strikes)
			continue
		ctx.ball.reset(Vector3(-19.6, SimConsts.BALL_RADIUS, 0))
		SimTouch.lofted_pass(ctx, p, Vector3(-19.6 + d, 0, 0), SimStrikeModel.lofted_flight(d), -1,
			SimTelemetry.Touch.LOFTED_PASS, 0.0, 0.0, false, onto)
		var launch := ctx.ball.vel.length()
		var t := 0.0
		var apex := 0.0
		var up := false
		while t < 6.0:
			ctx.ball.integrate(SimConsts.DT, ctx.env)
			t += SimConsts.DT
			apex = maxf(apex, ctx.ball.pos.y)
			if ctx.ball.pos.y >= 0.3:
				up = true
			elif up:
				break
		var down_at := ctx.ball.pos.x + 19.6
		var down_pace := SimConsts.horizontal_length(ctx.ball.vel)
		var fall := -ctx.ball.vel.y
		# And where it has run on to three seconds after it came down.
		for _i in int(3.0 / SimConsts.DT):
			ctx.ball.integrate(SimConsts.DT, ctx.env)
		print("asked %4.1f m in %.2f s (lands at %.1f): up %.2f s, came down at %4.1f m, highest %.1f m; left the boot at %.1f m/s, came down at %.1f m/s along and %.1f m/s falling, 3 s on at %.1f m" % [
			d, SimTouch.loft_hang(d, onto and SimTouch.loft_onto),
			SimConsts.horizontal_length(SimTouch.loft_down(Vector3.ZERO, Vector3(d, 0, 0), onto and SimTouch.loft_onto)),
			t, down_at, apex, launch, down_pace, fall, ctx.ball.pos.x + 19.6])
	quit()


## `strikes` balls of one length with the strike's error on: where each first
## came down against where it was asked to.
func _scatter(ctx: SimContext, p: SimPlayer, d: float, onto: bool, strikes: int) -> void:
	var from := Vector3(-19.6, SimConsts.BALL_RADIUS, 0)
	var asked := SimTouch.loft_down(from, from + Vector3(d, 0, 0), onto and SimTouch.loft_onto)
	var along := []
	var across := []
	var off := []
	for _k in strikes:
		ctx.ball.reset(from)
		p.touch_cooldown = 0.0
		SimTouch.lofted_pass(ctx, p, Vector3(-19.6 + d, 0, 0), SimStrikeModel.lofted_flight(d), -1,
			SimTelemetry.Touch.LOFTED_PASS, 0.0, 0.0, false, onto)
		var up := false
		for _i in int(6.0 / SimConsts.DT):
			ctx.ball.integrate(SimConsts.DT, ctx.env)
			if ctx.ball.pos.y >= 0.3:
				up = true
			elif up:
				break
		along.append(ctx.ball.pos.x - asked.x)
		across.append(ctx.ball.pos.z - asked.z)
		off.append(SimConsts.horizontal_length(ctx.ball.pos - asked))
	off.sort()
	print("asked %4.1f m, down at %.1f: along its line %+.1f m mean, %.1f m sigma; across %.1f m sigma; off by a median %.1f m, within 3 m %d%%, within 5 m %d%%" % [
		d, asked.x + 19.6, _avg(along), _sd(along), _sd(across), off[off.size() / 2],
		roundi(100.0 * off.filter(func(x): return x < 3.0).size() / strikes),
		roundi(100.0 * off.filter(func(x): return x < 5.0).size() / strikes)])


func _avg(a: Array) -> float:
	var t := 0.0
	for x in a:
		t += float(x)
	return t / maxf(a.size(), 1.0)


func _sd(a: Array) -> float:
	var m := _avg(a)
	var t := 0.0
	for x in a:
		t += pow(float(x) - m, 2.0)
	return sqrt(t / maxf(a.size(), 1.0))

