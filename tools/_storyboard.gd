extends SceneTree
## A spell of possession drawn from above as a contact sheet: one frame every
## `--step` seconds, the side being watched in blue (lighter for the man on the
## ball), the other in red, keepers darker, the ball white with a yellow line
## to where a pass in flight is going, and each man's last second as a faint
## trail. Spells are the watched side's controlled ones, longest first.
##
##   godot --headless --script res://tools/_storyboard.gd -- --seed 5 [--minutes 30] [--home 1.0] [--away 0.6]
##       [--spells 3] [--step 0.5] [--out runs/story] [--exp Class.var=v] [--pick longest|lost|random]

var _home_q := 1.0
var _away_q := 0.6
var _frames: Array = []  # per snapshot: {tick, pos: PackedVector3Array, team, ball, target, holder}
var _snap_every := 15


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var sd := 5
	var minutes := 30.0
	var n_spells := 3
	var step := 0.5
	var out := "runs/story"
	var pick := "longest"
	for i in args.size() - 1:
		match args[i]:
			"--seed": sd = int(args[i + 1])
			"--minutes": minutes = float(args[i + 1])
			"--home": _home_q = float(args[i + 1])
			"--away": _away_q = float(args[i + 1])
			"--spells": n_spells = int(args[i + 1])
			"--step": step = float(args[i + 1])
			"--out": out = args[i + 1]
			"--pick": pick = args[i + 1]
			"--exp": ToolExperiments.apply(args[i + 1])
	_snap_every = maxi(int(round(step / SimConsts.DT)), 1)
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = minutes
	opts.home_quality = _home_q
	opts.away_quality = _away_q
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var target := -1
	var spells: Array = []
	var ev: Array[Dictionary] = ctx.telemetry.events
	var controlled := {}
	var passes := {}
	var starts := {}
	while not m.finished:
		var before := ev.size()
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			var poss := int(e.get("poss", -1))
			if not starts.has(poss):
				starts[poss] = ctx.tick_index
			match int(e["ev"]):
				SimTelemetry.Ev.PASS_ATTEMPT:
					target = int(e.get("target", -1))
					passes[poss] = int(passes.get(poss, 0)) + 1
				SimTelemetry.Ev.TOUCH:
					var kind := int(e.get("kind", -1))
					if kind in [SimTelemetry.Touch.FIRST_TOUCH, SimTelemetry.Touch.DRIBBLE, SimTelemetry.Touch.GROUND_PASS]:
						controlled[poss] = true
					if not SimTelemetry.is_pass_kind(kind):
						target = -1
				SimTelemetry.Ev.POSSESSION_END:
					if int(e["team"]) == 0 and controlled.has(poss):
						spells.append({"from": int(starts[poss]), "to": ctx.tick_index, "passes": int(passes.get(poss, 0)),
							"gained": float(e.get("gained", 0.0))})
		if ctx.tick_index % _snap_every == 0:
			_frames.append(ToolBoard.snapshot(ctx, target))
	match pick:
		"longest":
			spells.sort_custom(func(a, b): return a["passes"] > b["passes"])
		"random":
			spells.shuffle()
		_:
			spells = spells.filter(func(s): return s["passes"] >= 2)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	for si in mini(n_spells, spells.size()):
		var s: Dictionary = spells[si]
		var path := "res://%s/seed%d_t%d.png" % [out, sd, int(s["from"])]
		var lo := int(s["from"]) - _snap_every * 2
		var hi := int(s["to"]) + _snap_every * 2
		ToolBoard.sheet(ctx, _frames.filter(func(f): return f["tick"] >= lo and f["tick"] <= hi), path)
		print("spell t%d-%d  %.1f s  %d passes  gained %.0f m  -> %s" % [s["from"], s["to"],
			(s["to"] - s["from"]) * SimConsts.DT, s["passes"], s["gained"], ProjectSettings.globalize_path(path)])
	quit()


