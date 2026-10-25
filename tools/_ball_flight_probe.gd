extends SceneTree
## How the engine's balls fly and what becomes of them, read the way
## `tools/reference/` reads real ones, per ball, in whole matches:
##   FLIGHT kind length seconds highest -- a lofted pass or a cross, from
##     leaving the grass to first coming back under 0.3 m
##   GROUND length launch average -- a ground pass, its speed off the boot and
##     on average to the next man who touches it
##   LANE length gap along kept priced first share touch meant_off from_aim
##     parts -- the same ground pass: the nearest of theirs to the line it took
##     where he stood at the strike, whether it was ours next, its price (-1
##     when unknown), whether it was struck first time, how far along its aim it
##     was taken and by what touch, the man it was for and the aim's distance
##     from where it was taken, and the price's five parts
##     (`tools/reference/lane_curve.py --engine` reads the lane)
##   OPENLOST {json} -- a ground pass along a clean lane (nobody within 4 m)
##     that was theirs next: who, how, and his forecast
##   FIRSTPICK score best_keep keep_share keep_kind share -- a first-time pass
##     against the best way of taking the ball first
##   HOLD priced kept -- a ball taken down, and whether it was ours next
##   AIR length kept -- a lofted pass, whether it was ours next
## `tools/reference/flight_pool.py` pools the FLIGHT and GROUND lines.
##
##   godot --headless --script res://tools/_ball_flight_probe.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]

const UP := 0.3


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
	var rows := {"lofted": [], "cross": []}
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var watching := ""
		var touch_tick := -1
		var left := Vector3.INF
		var left_tick := -1
		var apex := 0.0
		var ground_from_tick := -1
		var ground_from := Vector3.ZERO
		var ground_by := -1
		var ground_launch := 0.0
		var ground_team := 0
		var ground_for := -1
		var ground_aim := Vector3.ZERO
		var ground_meant_touched := false
		var ground_pred := {}
		var priced := {}
		var ground_priced := -1.0
		var ground_first := false
		var ground_parts := []
		var hold_tick := -1
		var air_tick := -1
		var air_by := -1
		var air_team := 0
		var air_from := Vector3.ZERO
		var hold_by := -1
		var hold_team := 0
		var hold_priced := 0.0
		var ground_meet := -1.0
		var ground_at := {}
		while not m.finished:
			m.tick()
			var b := ctx.ball
			for q in ctx.players:
				if not q.strike_act.is_empty() and q.strike_act.has("c"):
					priced[q.id] = float(q.strike_act["c"].get("success", -1.0))
			# A ball taken down: its price, and whether his side was still on it
			# at the next touch by anyone but him, or three seconds on.
			if hold_tick >= 0 and b.last_touch_tick != touch_tick and b.last_touch_player != hold_by:
				print("HOLD %.3f %d" % [hold_priced, 1 if ctx.players[b.last_touch_player].team == hold_team else 0])
				hold_tick = -1
			elif hold_tick >= 0 and ctx.tick_index - hold_tick > 3 * SimConsts.TICK_HZ:
				print("HOLD %.3f %d" % [hold_priced, 1 if ctx.possession_team == hold_team else 0])
				hold_tick = -1
			# A lofted pass: whose the next touch by anyone but the passer was.
			if air_tick >= 0 and b.last_touch_tick != touch_tick and b.last_touch_player != air_by:
				print("AIR %.2f %d" % [SimConsts.horizontal_length(b.pos - air_from), 1 if ctx.players[b.last_touch_player].team == air_team else 0])
				air_tick = -1
			elif air_tick >= 0 and not ctx.in_play:
				print("AIR %.2f 0" % SimConsts.horizontal_length(b.pos - air_from))
				air_tick = -1
			if b.last_touch_tick != touch_tick and b.last_touch_kind == SimTelemetry.Touch.LOFTED_PASS:
				air_tick = ctx.tick_index
				air_by = b.last_touch_player
				air_team = ctx.players[air_by].team
				air_from = b.pos
			if b.last_touch_tick != touch_tick and b.last_touch_kind == SimTelemetry.Touch.FIRST_TOUCH and hold_tick < 0:
				var hp := SimDecision._last_pick
				if hp >= 0 and hp < SimDecision.candidates.size() \
						and int(SimDecision.candidates[hp]["action"]) == SimDecision.Action.HOLD:
					hold_tick = ctx.tick_index
					hold_by = b.last_touch_player
					hold_team = ctx.players[hold_by].team
					hold_priced = float(SimDecision.candidates[hp]["success"])
			if b.last_touch_tick != touch_tick:
				if ground_from_tick >= 0 and b.last_touch_player != ground_by:
					var gd := SimConsts.horizontal_length(b.pos - ground_from)
					var gt := (ctx.tick_index - ground_from_tick) * SimConsts.DT
					if gt > 0.1:
						print("GROUND %.2f %.2f %.2f" % [gd, ground_launch, gd / gt])
						# The nearest of theirs to the line it took, where he stood at
						# the strike, in the stretch a man can cut it out.
						var line := SimConsts.horizontal(b.pos - ground_from)
						var gap := 99.0
						var along_at := -1.0
						if line.length() > 1.0:
							var u := line.normalized()
							for q in ctx.players:
								if q.team == ground_team or not q.on_pitch:
									continue
								var r := SimConsts.horizontal(ground_at[q.id] - ground_from)
								var along := r.dot(u)
								var off := (r - u * along).length()
								if along > 0.1 * line.length() and along < 0.95 * line.length() and off < gap:
									gap = off
									along_at = along
						var kept := ctx.players[b.last_touch_player].team == ground_team
						var aim_len := maxf(SimConsts.horizontal_length(ground_aim - ground_from), 0.5)
						var meant_off := ctx.players[ground_for].dist_to(b.pos) if ground_for >= 0 else -1.0
						print("LANE %.2f %.2f %.2f %d %.2f %d %.2f %d %.2f %.2f %s" % [gd, gap, along_at, 1 if kept else 0, ground_priced,
							1 if ground_first else 0, gd / aim_len, b.last_touch_kind, meant_off,
							SimConsts.horizontal_length(b.pos - ground_aim),
							",".join(ground_parts.map(func(x): return "%.3f" % x)) if ground_parts.size() == 5 else "-"])
						if not kept and gap > 4.0:
							# A clean lane and theirs anyway: how.
							var who := ctx.players[b.last_touch_player]
							var meant := ctx.players[ground_for] if ground_for >= 0 else null
							print("OPENLOST " + JSON.stringify({"len": snappedf(gd, 0.1),
								"touch": SimTelemetry.touch_name(b.last_touch_kind), "by": SimRole.name_of(who.role),
								"t": snappedf(gt, 0.01), "speed_at": snappedf(SimConsts.horizontal_length(b.vel), 0.1),
								"meant_off": snappedf(meant.dist_to(b.pos), 0.1) if meant != null else -1.0,
								"meant_to_aim": snappedf(meant.dist_to(ground_aim), 0.1) if meant != null else -1.0,
								"touch_to_aim": snappedf(SimConsts.horizontal_length(b.pos - ground_aim), 0.1),
								"by_at_strike_to_aim": snappedf(SimConsts.horizontal_length(ground_at[who.id] - ground_aim), 0.1),
								"meant_at_strike_to_aim": snappedf(SimConsts.horizontal_length(ground_at[meant.id] - ground_aim), 0.1) if meant != null else -1.0,
								"meant_errand": SimMovement.ERRAND_NAMES[meant.errand] if meant != null else "",
								"meant_speed": snappedf(SimConsts.horizontal_length(meant.vel), 0.1) if meant != null else -1.0,
								"meant_toward_ball": snappedf(meant.vel.dot(SimConsts.horizontal(b.pos - meant.pos).normalized()), 0.1) if meant != null else 0.0,
								"by_errand": SimMovement.ERRAND_NAMES[who.errand],
								"by_pred": snappedf(float(ground_pred.get(who.id, -1.0)), 0.01),
								"meet_plan": snappedf(ground_meet, 0.01),
								"priced": snappedf(ground_priced, 0.01),
								"meant_touched": ground_meant_touched}))
				ground_from_tick = -1
				if b.last_touch_kind == SimTelemetry.Touch.GROUND_PASS:
					ground_from_tick = ctx.tick_index
					ground_from = b.pos
					ground_by = b.last_touch_player
					ground_launch = SimConsts.horizontal_length(b.vel)
					ground_team = ctx.players[b.last_touch_player].team
					# What each of theirs is forecast to need to get a leg on the
					# ball's road, as the receive reads it (`SimReceiving._threat`),
					# and the receiver's planned meeting.
					ground_pred.clear()
					ctx.invalidate_trajectory()
					var traj := ctx.trajectory_now()
					for q in ctx.players:
						if q.team == ground_team or not q.on_pitch or q.is_keeper:
							continue
						var react := SimValueField.reaction_of(q)
						for j in range(0, traj.count, 2):
							var smp := traj.at(j, SimTrajectory.bend_read(q))
							if smp.y > 1.0:
								continue
							var leg := SimChase.leg_point(q, Vector3(smp.x, 0.0, smp.z), true)
							if SimValueField.time_to_arrive(q, leg, react) <= traj.time_of_index(j) + SimReceiving.THREAT_LATE:
								ground_pred[q.id] = traj.time_of_index(j)
								break
					ground_meet = ctx.receive_meet_in if ctx.receive_for == b.intended_target else -1.0
					ground_priced = float(priced.get(b.last_touch_player, -1.0))
					ground_first = ground_priced < 0.0
					ground_parts = []
					if ground_first and b.last_touch_tick == ctx.tick_index - 1 or ground_first and b.last_touch_tick == ctx.tick_index:
						var lp := SimDecision._last_pick
						if lp >= 0 and lp < SimDecision.candidates.size() \
								and int(SimDecision.candidates[lp].get("target", -2)) == b.intended_target:
							ground_priced = float(SimDecision.candidates[lp]["success"])
							# What else he had: the best way of taking it first, and
							# the weight the pick gave each.
							var tot := 0.0
							for w in SimDecision._weights:
								tot += w
							var keep_w := 0.0
							var keep_s := -INF
							var keep_kind := ""
							for ci in SimDecision.candidates.size():
								var a := int(SimDecision.candidates[ci]["action"])
								var kind := ""
								if a == SimDecision.Action.HOLD or a == SimDecision.Action.SET:
									kind = SimDecision.Action.keys()[a]
								elif a == SimDecision.Action.DRIBBLE and SimDecision._after_touch.has(SimDecision.candidates[ci]):
									kind = "TOUCH_CARRY"
								if kind == "":
									continue
								if ci < SimDecision._weights.size():
									keep_w += SimDecision._weights[ci]
								if float(SimDecision.candidates[ci].get("score", -INF)) > keep_s:
									keep_s = float(SimDecision.candidates[ci].get("score", -INF))
									keep_kind = kind
							print("FIRSTPICK %.3f %.3f %.3f %s %.3f" % [float(SimDecision.candidates[lp].get("score", 0.0)),
								keep_s, keep_w / maxf(tot, 1e-6), keep_kind, SimDecision._weights[lp] / maxf(tot, 1e-6)])
							ground_parts = []
							if SimDecision.cand_parts.size() >= (lp + 1) * SimDecision.PARTS:
								for j in SimDecision.PARTS:
									ground_parts.append(SimDecision.cand_parts[lp * SimDecision.PARTS + j])
					priced.erase(b.last_touch_player)
					ground_for = b.intended_target
					ground_aim = b.pos
					var evs: Array[Dictionary] = ctx.telemetry.events
					for ei in range(evs.size() - 1, maxi(evs.size() - 12, -1), -1):
						if int(evs[ei]["ev"]) == SimTelemetry.Ev.PASS_ATTEMPT:
							ground_aim = evs[ei]["to"]
							break
					ground_meant_touched = false
					for q in ctx.players:
						ground_at[q.id] = q.pos
				touch_tick = b.last_touch_tick
				watching = ""
				left = Vector3.INF
				if b.last_touch_kind == SimTelemetry.Touch.LOFTED_PASS:
					watching = "lofted"
				elif b.last_touch_kind == SimTelemetry.Touch.CROSS:
					watching = "cross"
			if watching == "":
				continue
			if is_inf(left.x):
				if b.pos.y >= UP:
					left = b.pos
					left_tick = ctx.tick_index
					apex = b.pos.y
				continue
			apex = maxf(apex, b.pos.y)
			if b.pos.y < UP:
				var row := [SimConsts.horizontal_length(b.pos - left), (ctx.tick_index - left_tick) * SimConsts.DT, apex]
				rows[watching].append(row)
				print("FLIGHT %s %.2f %.3f %.2f" % [watching, row[0], row[1], row[2]])
				watching = ""
	for kind in rows:
		var rs: Array = rows[kind]
		print("The engine's %s balls: %d" % [kind, rs.size()])
		print("  length     n   time up (median)   highest (median, quartiles)")
		for band in [[5, 10], [10, 15], [15, 20], [20, 25], [25, 30], [30, 40], [40, 55], [55, 80]]:
			var g := rs.filter(func(r): return r[0] >= band[0] and r[0] < band[1])
			if g.size() < 3:
				continue
			var ts := g.map(func(r): return r[1])
			var ap := g.map(func(r): return r[2])
			ts.sort()
			ap.sort()
			var q := func(a: Array, p: float): return a[int(p * (a.size() - 1))]
			print("  %2d-%2d m %4d   %.2f s            %.1f m (%.1f-%.1f)" % [band[0], band[1], g.size(),
				q.call(ts, 0.5), q.call(ap, 0.5), q.call(ap, 0.25), q.call(ap, 0.75)])
	quit()
