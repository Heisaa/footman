extends SceneTree
## Offsides given against how often a side attacks, so a compressed match can
## be set beside real football: per possession, and per attack that reaches
## the final third. A possession is a spell of one side on the ball
## (`SimContext.possession_team`) lasting at least `MIN_SPELL`; it reaches
## the final third when the ball is past two thirds of the pitch toward the
## goal it attacks while the spell lasts. Offsides are the referee's
## (`SimTelemetry.Ev.OFFSIDE`).
##
##     godot --headless --script res://tools/_offside_rate.gd [-- --seeds 1,2 --minutes 30 --exp Class.var=v]

const MIN_SPELL := 0.5


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var minutes := 30.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = []
				for s in v.split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	var offsides := 0
	var spells := 0
	var entries := 0
	var team_matches := 0
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		var ev := m.ctx.telemetry.events
		var seen := 0
		var spell_team := -1
		var spell_from := 0
		var spell_entered := false
		while not m.finished:
			m.tick()
			var ctx := m.ctx
			while seen < ev.size():
				var e: Dictionary = ev[seen]
				seen += 1
				if int(e["ev"]) == SimTelemetry.Ev.OFFSIDE:
					offsides += 1
			var team := ctx.possession_team
			if team != spell_team:
				if spell_team >= 0 and (ctx.tick_index - spell_from) * SimConsts.DT >= MIN_SPELL:
					spells += 1
					if spell_entered:
						entries += 1
				spell_team = team
				spell_from = ctx.tick_index
				spell_entered = false
			if team >= 0 and ctx.in_play:
				var depth := ctx.ball.pos.x * ctx.pitch.attack_dir(team)
				if depth > ctx.pitch.half_length / 3.0:
					spell_entered = true
		team_matches += 2
	var per := float(team_matches)
	print("%d matches of %.0f minutes, per side per match:" % [seeds.size(), minutes])
	print("  offsides given          %5.2f   (x%.0f for ninety minutes: %.1f)" % [offsides / per,
		90.0 / minutes, offsides / per * 90.0 / minutes])
	print("  possessions             %5.1f" % (spells / per))
	print("  reaching the final third %5.1f" % (entries / per))
	print("  offsides per 100 possessions   %5.2f" % (100.0 * offsides / maxf(spells, 1)))
	print("  offsides per final-third entry %5.3f" % (float(offsides) / maxf(entries, 1)))
	print("totals: offsides %d possessions %d entries %d side-matches %d" % [offsides, spells, entries, team_matches])
	quit()
