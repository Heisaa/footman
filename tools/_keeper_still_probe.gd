extends SceneTree
## Whether a keeper keeps still while he is off his feet: from a dive's start
## to his being stood again, how far he moves and turns in the air and on the
## floor (the getting up included, `SimKeeper.get_up`). The view draws him
## lying for exactly that long (`match_view_3d.gd`, the dive), so anything
## here is a body on its side sliding or spinning. One line per dive, then the
## totals.
##
##   godot --headless --script res://tools/_keeper_still_probe.gd -- \
##       --seeds 1-3 [--minutes 10] [--exp Class.var=v,...]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var first := 1
	var last := 3
	var minutes := 10.0
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				var r: PackedStringArray = args[i + 1].split("-")
				first = int(r[0])
				last = int(r[r.size() - 1])
			"--minutes": minutes = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
	var total := {"dives": 0, "air_push": 0.0, "air_turn": 0.0, "floor_move": 0.0,
		"floor_turn": 0.0, "up": 0.0}
	for sd in range(first, last + 1):
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		# Per keeper id: the dive being watched.
		var watch := {}
		var last_anim := {}
		var last_pos := {}
		var last_facing := {}
		var last_vel := {}
		while not m.finished:
			m.tick()
			for p in ctx.players:
				if not p.is_keeper or not p.on_pitch:
					continue
				var diving: bool = p.anim == SimConsts.Anim.DIVE_LEFT or p.anim == SimConsts.Anim.DIVE_RIGHT
				if diving and int(last_anim.get(p.id, -1)) != p.anim and not watch.has(p.id):
					watch[p.id] = {"tick": ctx.tick_index, "air_push": 0.0, "air_turn": 0.0,
						"floor_move": 0.0, "floor_turn": 0.0}
				elif watch.has(p.id):
					var w: Dictionary = watch[p.id]
					var moved := SimConsts.horizontal_length(p.pos - (last_pos[p.id] as Vector3))
					var turned := absf(angle_difference(float(last_facing[p.id]), p.facing))
					if p.commit_ticks > 0 and p.commit_airborne:
						# In the air he flies on the velocity he left with: anything
						# else moved him.
						w["air_push"] += SimConsts.horizontal_length(p.pos - (last_pos[p.id] as Vector3)
							- (last_vel[p.id] as Vector3) * SimConsts.DT)
						w["air_turn"] += turned
					elif p.recovery_ticks > 0 or p.commit_ticks > 0:
						w["floor_move"] += moved
						w["floor_turn"] += turned
					else:
						var up := float(ctx.tick_index - int(w["tick"])) * SimConsts.DT
						print("seed %d t %.1f k %d  air push %.2f m turn %.0f deg | floor move %.2f m turn %.0f deg | up at %.2f s" % [
							sd, ctx.tick_index * SimConsts.DT, p.id, w["air_push"], rad_to_deg(w["air_turn"]),
							w["floor_move"], rad_to_deg(w["floor_turn"]), up])
						total["dives"] += 1
						total["up"] += up
						for key in ["air_push", "air_turn", "floor_move", "floor_turn"]:
							total[key] += float(w[key])
						watch.erase(p.id)
				last_anim[p.id] = p.anim
				last_pos[p.id] = p.pos
				last_facing[p.id] = p.facing
				last_vel[p.id] = p.vel
	var n := maxf(float(total["dives"]), 1.0)
	print("TOTAL dives %d  mean: air push %.2f m turn %.0f deg | floor move %.2f m turn %.0f deg | up at %.2f s" % [
		total["dives"], total["air_push"] / n, rad_to_deg(total["air_turn"] / n), total["floor_move"] / n,
		rad_to_deg(total["floor_turn"] / n), total["up"] / n])
	quit()
