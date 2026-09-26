extends SceneTree
func _initialize() -> void:
	var names := ["none","show","space","behind","box","decoy","second","wide"]
	for trial in 6:
		var opts := SimRunner.Options.new()
		opts.seed_value = 4000 + trial
		opts.minutes = 90.0
		opts.scenario = SimScenarios.by_name("cross-right")
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var line := "trial %d:" % trial
		for i in 300:
			m.tick()
			if i % 30 == 0:
				var counts := {}
				var in_box := 0
				for p in ctx.players:
					if p.team != 0 or p.is_keeper: continue
					var k := SimOffBall.intent_of(ctx, p)
					counts[names[k]] = int(counts.get(names[k], 0)) + 1
					if ctx.pitch.in_opponent_penalty_area(0, p.pos): in_box += 1
				var holder := ctx.possession_player
				line += "\n  t%.1f holder %s  box men %d  intents %s" % [i / 60.0, SimRole.name_of(ctx.players[holder].role) if holder >= 0 else "-", in_box, counts]
		print(line)
	quit()
