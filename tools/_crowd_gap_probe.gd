extends SceneTree
## How close two men stand once a tick is over, against the spacing the sim
## keeps between them (`SimConsts.PLAYER_SEPARATION`).
##
##     godot --headless --script res://tools/_crowd_gap_probe.gd [-- --rows corner-left,corner-right --trials 8]
##
## The spacing is pushed out once per tick, pair by pair, so a crowd can end a
## tick tighter than it. This counts pairs of men standing (neither down) by how
## far inside the spacing they ended, and names the tightest.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var rows := PackedStringArray(["corner-left", "corner-right", "cross-left"])
	var trials := 8
	var i := 0
	while i < args.size():
		if args[i] == "--rows" and i + 1 < args.size():
			rows = args[i + 1].split(",")
			i += 1
		elif args[i] == "--trials" and i + 1 < args.size():
			trials = int(args[i + 1])
			i += 1
		i += 1
	var sep := SimConsts.PLAYER_SEPARATION
	var bands := [sep - 0.02, sep - 0.1, sep - 0.2, sep - 0.3]
	var counts := [0, 0, 0, 0]
	# A lambda takes a copy of a local float; a dictionary it shares.
	var tally := {"pairs": 0, "tightest": INF, "at": ""}
	for name in rows:
		for t in trials:
			var s := SimScenarios.by_name(name)
			if s == null:
				push_error("no scenario %s" % name)
				continue
			var seed_value := ScenarioBench.SEED_BASE + t
			s.checks.append(SimScenario.on_tick("gaps", func(_sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
				var ps := ctx.players
				for a in ps.size():
					var pa := ps[a]
					if not pa.on_pitch or pa.down:
						continue
					for b in range(a + 1, ps.size()):
						var pb := ps[b]
						if not pb.on_pitch or pb.down:
							continue
						var d := SimConsts.horizontal(pa.pos - pb.pos).length()
						if d >= sep + 0.3:
							continue
						tally["pairs"] += 1
						for k in bands.size():
							if d < bands[k]:
								counts[k] += 1
						if d < float(tally["tightest"]):
							tally["tightest"] = d
							tally["at"] = "%s:%d at %.1f s, #%d and #%d" % [name, seed_value,
								ctx.tick_index / float(SimConsts.TICK_HZ), pa.id, pb.id]
				return false))
			var opts := SimRunner.Options.new()
			opts.seed_value = seed_value
			opts.home_quality = 0.6
			opts.away_quality = 0.6
			opts.minutes = 90.0
			opts.scenario = s
			var m := SimRunner.build(opts)
			s.run(m)
	var pairs := int(tally["pairs"])
	print("pair-ticks within %.2f m of each other: %d" % [sep + 0.3, pairs])
	for k in bands.size():
		print("  closer than %.2f: %d (%.1f%%)" % [bands[k], counts[k], 100.0 * counts[k] / maxf(pairs, 1)])
	print("tightest %.3f m, %s" % [float(tally["tightest"]), tally["at"]])
	quit()
