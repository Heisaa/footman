extends SceneTree
## Who closes a man taking a dropping ball down in the box (`volley` row). At
## each carrying touch the striker makes before his shot: every defender within
## twelve metres, with his errand, chase role, pace, distance and target.
##     godot --headless --script res://tools/_close_drop_probe.gd -- [--trials N] [--from K] [--verbose]

func _init() -> void:
	var trials := 20
	var from := 0
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--trials":
			trials = int(args[i + 1])
		if args[i] == "--from":
			from = int(args[i + 1])
	var s := SimScenarios.by_name("volley")
	var carried := 0
	var verbose := "--verbose" in args
	# Nearest defender at the first, second and third carrying touch and at
	# the shot: sums and counts.
	var near_sum := [0.0, 0.0, 0.0, 0.0]
	var near_n := [0, 0, 0, 0]
	for trial in range(from, from + trials):
		var opts := SimRunner.Options.new()
		opts.seed_value = 4000 + trial
		opts.home_quality = 0.6
		opts.away_quality = 0.6
		opts.minutes = 90.0
		opts.scenario = s
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var st := SimScenarios._one(ctx, s.attacking_team, [SimRole.ST])
		var seen_tick := -1
		var lines: PackedStringArray = []
		var end := ""
		for t in int(s.seconds / SimConsts.DT):
			m.tick()
			var b := ctx.ball
			if b.last_touch_team != s.attacking_team and b.last_touch_player >= 0:
				end = "lost to #%d (%s) t%.2f" % [b.last_touch_player,
					SimTelemetry.Touch.keys()[b.last_touch_kind] if b.last_touch_kind >= 0 else "?", t * SimConsts.DT]
				break
			if b.last_touch_tick == seen_tick:
				continue
			seen_tick = b.last_touch_tick
			if b.last_touch_player != st.id:
				continue
			var nearest := INF
			for oid in ctx.opponent_ids(st.team):
				var q := ctx.players[oid]
				if not q.is_keeper and q.on_pitch:
					nearest = minf(nearest, q.dist_to(st.pos))
			if b.last_touch_kind == SimTelemetry.Touch.SHOT:
				end = "shot t%.2f, nearest %.1f" % [t * SimConsts.DT, nearest]
				near_sum[3] += nearest
				near_n[3] += 1
				break
			if b.last_touch_kind == SimTelemetry.Touch.DRIBBLE:
				var k := 0
				for l in lines:
					if l.contains("DRIBBLE"):
						k += 1
				if k < 3:
					near_sum[k] += nearest
					near_n[k] += 1
			lines.append("  t%.2f %s  st (%.1f, %.1f) v %.1f  press %.2f" % [t * SimConsts.DT,
				SimTelemetry.Touch.keys()[b.last_touch_kind], st.pos.x, st.pos.z,
				SimConsts.horizontal_length(st.vel), ctx.pressure_on(st)])
			for oid in ctx.opponent_ids(st.team):
				var o := ctx.players[oid]
				if o.is_keeper or not o.on_pitch or o.dist_to(st.pos) > 12.0:
					continue
				var role: int = ctx.chase_role[o.id] if o.id < ctx.chase_role.size() else -1
				var tgt := o.move_target
				lines.append("     #%d %-7s chase %d  d_st %.1f  v %.1f  target d_st %.1f d_me %.1f  goal-side %.2f  rec %d" % [
					o.id, SimMovement.ERRAND_NAMES[o.errand], role, o.dist_to(st.pos),
					SimConsts.horizontal_length(o.vel), st.dist_to(tgt), o.dist_to(tgt),
					SimConsts.horizontal(o.pos - st.pos).normalized().dot(
						SimConsts.horizontal(ctx.pitch.own_goal(o.team) - st.pos).normalized()),
					o.recovery_ticks])
		var dribbles := 0
		for l in lines:
			if l.contains("DRIBBLE"):
				dribbles += 1
		if dribbles > 0:
			carried += 1
		print("trial %d: %d carrying touches, %s" % [trial, dribbles, end])
		if dribbles > 0 and verbose:
			for l in lines:
				print(l)
	print("carried in %d of %d" % [carried, trials])
	var names := ["1st carry touch", "2nd carry touch", "3rd carry touch", "the shot"]
	for i in 4:
		print("  nearest defender at %s: %.1f m (n=%d)" % [names[i],
			near_sum[i] / maxf(near_n[i], 1), near_n[i]])
	quit()
