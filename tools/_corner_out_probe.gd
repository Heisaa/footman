extends SceneTree
## What each corner did: the aim, the clean strike's room inside the goal
## line, the miss, and whether the ball left the pitch before anyone but the
## taker touched it, and where. Plays whole matches of `--world N` clubs.
##
##   godot --headless --script res://tools/_corner_out_probe.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var world := 4
	var minutes := 90.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(s): return int(s))
			"--world": world = int(v)
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	var n := 0
	var out := 0
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var ev: Array[Dictionary] = ctx.telemetry.events
		var seen := 0
		var state := 0  # 0 waiting, 1 corner set, 2 struck
		var row := {}
		while not m.finished:
			m.tick()
			if state == 1:
				for pid in ctx.team_players[int(row["team"])]:
					var q := ctx.players[pid]
					if not q.strike_act.is_empty() and q.strike_act.has("c"):
						row["point"] = q.strike_act["c"].get("point", Vector3.INF)
			if state == 2:
				var b := ctx.ball.pos
				if not row.has("left") and (absf(b.x) > ctx.pitch.half_length or absf(b.z) > ctx.pitch.half_width):
					row["left"] = Vector3(b.x, b.y, b.z)
					row["left_t"] = (ctx.tick_index - int(row["tick"])) * SimConsts.DT
				row["peak"] = maxf(float(row.get("peak", 0.0)), b.y)
			while seen < ev.size():
				var e: Dictionary = ev[seen]
				seen += 1
				var k := int(e["ev"])
				if k == SimTelemetry.Ev.SET_PIECE:
					if state == 2:
						row["then"] = SimSetPiece.kind_name(int(e["kind"]))
						_print(ctx, row)
						n += 1
						out += 1 if (row.has("left") and not row.has("first")) else 0
						state = 0
					if int(e["kind"]) == SimSetPiece.Kind.CORNER:
						state = 1
						row = {"team": int(e["team"]), "spot": e["pos"]}
				elif k == SimTelemetry.Ev.TOUCH:
					var by := ctx.players[int(e["p"])]
					if state == 1 and by.team == int(row["team"]):
						state = 2
						row["tick"] = ctx.tick_index
						row["taker"] = by
						row["aim"] = ctx.corner_target
						row["vel"] = ctx.ball.vel
						row["touch"] = SimTelemetry.touch_name(int(e.get("kind", -1)))
						row["from"] = ctx.ball.pos
						row["spin"] = ctx.ball.spin
					elif state == 2 and by.id != row["taker"].id and not row.has("first"):
						row["first"] = "%s %s" % ["ours" if by.team == int(row["team"]) else "theirs", SimRole.name_of(by.role) if not by.is_keeper else "GK"]
						row["first_t"] = (ctx.tick_index - int(row["tick"])) * SimConsts.DT
						row["first_at"] = ctx.ball.pos
				elif k == SimTelemetry.Ev.BLOCK_LUNGE and state == 2 and not row.has("first"):
					row["lunge"] = "%s" % str(e)
				elif k == SimTelemetry.Ev.GOAL and state == 2:
					row["then"] = "GOAL"
		print("seed %d done" % sv)
	print("corners %d, out before anyone touched it %d" % [n, out])
	quit()


func _print(ctx: SimContext, r: Dictionary) -> void:
	var spot: Vector3 = r["spot"]
	var aim: Vector3 = r.get("point", Vector3.INF)
	var from: Vector3 = r["from"]
	var v: Vector3 = r["vel"]
	var want := Vector2(aim.x - from.x, aim.z - from.z)
	var got := Vector2(v.x, v.z)
	var off := rad_to_deg(want.angle_to(got))
	# Positive: toward the goal line (out).
	var outward := signf(from.x) * signf(got.x)
	var taker: SimPlayer = r["taker"]
	var s := "corner z %+.0f by %s (passing %.2f, crossing %.2f) %s aim (%.1f, %.1f) %.1f m from the line, %.1f off the middle; peak %.1f m" % [
		signf(spot.z) * 1.0, SimRole.name_of(taker.role), taker.attrs.passing, taker.attrs.crossing,
		r["touch"], aim.x, aim.z, ctx.pitch.half_length - absf(aim.x), aim.z * -signf(spot.z), float(r["peak"])]
	if r.has("first"):
		s += "; first %s at %.1f s" % [r["first"], r["first_t"]]
	if r.has("left"):
		var l: Vector3 = r["left"]
		s += "; LEFT at %.1f s, (%.1f, %.1f, %.1f): %s" % [r["left_t"], l.x, l.y, l.z * -signf(spot.z), "goal line" if absf(l.x) > ctx.pitch.half_length else "touch line"]
	var a2 := aim
	a2.y = maxf(a2.y, SimStrikeModel.CROSS_ARRIVE)
	var clean := ctx.ballistics.solve_lofted(from, a2, 1.35, ctx.env, r["spin"])
	# Degrees inside the goal line the clean strike leaves at.
	var margin := rad_to_deg(atan2(-clean.x * signf(from.x), absf(clean.z)))
	s += "\n      clean strike %.1f deg inside the line (straight line %.1f)," % [margin, rad_to_deg(atan2(absf(a2.x - from.x), absf(a2.z - from.z)))]
	s += "\n      off the aim %+.1f deg, speed %.1f, up %.1f, x-speed %+.1f (out if +), spin %s%s" % [off, got.length(), v.y, got.x * signf(from.x), str(r["spin"]), ("; lunge " + r["lunge"]) if r.has("lunge") else ""]
	s += " -> %s" % r.get("then", "?")
	print(s)
