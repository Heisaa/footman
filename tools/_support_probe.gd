extends SceneTree
## How many safe passes the man on the ball has: at every on-ball decision of
## the watched side (home, `--home` quality), the distinct teammates his list
## prices at 0.85 or better and at 0.7 or better, teammates within 15 m, and
## the pressure on him.
##
##   godot --headless --script res://tools/_support_probe.gd -- --seeds 1,3 [--minutes 30] [--home 1.0] [--away 0.6] [--exp ...]

var _hist85 := {}
var _hist70 := {}
var _near := 0.0
var _n := 0
var _pressed := 0
var _pending: SimPlayer = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [1]
	var minutes := 30.0
	var hq := 1.0
	var aq := 0.6
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				seeds = []
				for s in args[i + 1].split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
			"--home": hq = float(args[i + 1])
			"--away": aq = float(args[i + 1])
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _pending = p
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		opts.home_quality = hq
		opts.away_quality = aq
		var m := SimRunner.build(opts)
		while not m.finished:
			_pending = null
			m.tick()
			if _pending != null and _pending.team == 0 and not _pending.is_keeper:
				_note(m.ctx, _pending)
	var keys := [0, 1, 2, 3]
	var l85 := ""
	var l70 := ""
	for k in keys:
		l85 += "  %d%s: %.0f%%" % [k, "+" if k == 3 else "", 100.0 * _hist85.get(k, 0) / maxf(_n, 1)]
		l70 += "  %d%s: %.0f%%" % [k, "+" if k == 3 else "", 100.0 * _hist70.get(k, 0) / maxf(_n, 1)]
	print("decisions %d, pressed (>0.6) %.0f%%, teammates within 15 m %.2f" % [_n, 100.0 * _pressed / maxf(_n, 1), _near / maxf(_n, 1)])
	print("  men priced 0.85+:%s" % l85)
	print("  men priced 0.70+:%s" % l70)
	quit()


func _note(ctx: SimContext, p: SimPlayer) -> void:
	var best := {}
	for c in SimDecision.candidates:
		if not SimDecision.is_pass(int(c["action"])):
			continue
		var t := int(c.get("target", -1))
		if t < 0:
			continue
		best[t] = maxf(float(best.get(t, 0.0)), float(c["success"]))
	var a85 := 0
	var a70 := 0
	for t in best:
		a85 += 1 if best[t] >= 0.85 else 0
		a70 += 1 if best[t] >= 0.7 else 0
	_hist85[mini(a85, 3)] = int(_hist85.get(mini(a85, 3), 0)) + 1
	_hist70[mini(a70, 3)] = int(_hist70.get(mini(a70, 3), 0)) + 1
	_n += 1
	if ctx.pressure_on(p) > 0.6:
		_pressed += 1
	for mid in ctx.teammate_ids(p.team):
		if mid != p.id and ctx.players[mid].on_pitch and ctx.players[mid].dist_to(p.pos) < 15.0:
			_near += 1.0
