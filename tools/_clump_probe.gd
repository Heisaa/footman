extends SceneTree
## How bunched the men are, second by second of the match clock: pairs
## within 1.5 m, the most men within 4 m of one man, and the seconds with
## seven or more; draws the six most bunched. `--detail S,S` prints the men
## near the ball at those seconds (errand, target, marking).
##
##   godot --headless --script res://tools/_clump_probe.gd -- [--seed 1] [--world 4]
##       [--from 5] [--to 9] [--quiet] [--detail 396,420] [--out PATH] [--exp Class.var=v,...]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.world_seed = 4
	opts.trace = false
	var from_min := 5.0
	var to_min := 9.0
	var out := "runs/sheets/clump.png"
	var detail := []
	var quiet := false
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--world": opts.world_seed = int(v)
			"--from": from_min = float(v)
			"--to": to_min = float(v)
			"--out": out = v
			"--quiet": quiet = true
			"--exp": ToolExperiments.apply(v)
			"--detail": detail = Array(v.split(",")).map(func(x): return int(x))
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var rows: Array = []
	var last_sec := -1
	while not m.finished and ctx.minute() < to_min:
		m.tick()
		if ctx.minute() < from_min:
			continue
		var sec := int(ctx.minute() * 60.0)
		if sec == last_sec:
			continue
		last_sec = sec
		# Pairs within 1.5 m, and the most men within 4 m of one man.
		var close := 0
		var same := 0
		var crowd := 0
		var on: Array[SimPlayer] = []
		for p in ctx.players:
			if p.on_pitch and not p.is_keeper:
				on.append(p)
		for a in on.size():
			var near := 0
			for b in on.size():
				if a == b:
					continue
				var d := on[a].dist_to(on[b].pos)
				if d < 4.0:
					near += 1
				if b > a and d < 1.5:
					close += 1
					if on[a].team == on[b].team:
						same += 1
			crowd = maxi(crowd, near)
		if detail.has(sec):
			_detail(ctx, sec)
		rows.append({"sec": sec, "close": close, "same": same, "crowd": crowd, "phase": ctx.in_play,
			"f": ToolBoard.snapshot(ctx, ctx.possession_player)})
	var tot_close := 0
	var tot_same := 0
	for r in rows:
		tot_close += int(r["close"])
		tot_same += int(r["same"])
	print("%d seconds, %.2f to %.2f min: pairs within 1.5 m %.2f a second (teammates %.2f)" % [rows.size(), from_min, to_min,
		float(tot_close) / rows.size(), float(tot_same) / rows.size()])
	var piles := 0
	for r in rows:
		if int(r["crowd"]) >= 7:
			piles += 1
	print("seconds with seven or more men within 4 m of one man: %d" % piles)
	for r in rows:
		if not quiet and (int(r["close"]) >= 3 or int(r["crowd"]) >= 6):
			print("  %d:%02d  close pairs %d (teammates %d), most within 4 m of one man %d%s" % [int(r["sec"]) / 60, int(r["sec"]) % 60,
				r["close"], r["same"], r["crowd"], "" if r["phase"] else " (dead ball)"])
	var worst := rows.duplicate()
	worst.sort_custom(func(a, b): return int(a["crowd"]) * 10 + int(a["close"]) > int(b["crowd"]) * 10 + int(b["close"]))
	var frames := []
	for r in worst.slice(0, 6):
		frames.append(r["f"])
	frames.sort_custom(func(a, b): return int(a["tick"]) < int(b["tick"]))
	ToolBoard.view_center = Vector2.ZERO
	ToolBoard.view_half = Vector2(52.5, 34.0)
	ToolBoard.px = 8.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
	ToolBoard.sheet(ctx, frames, ProjectSettings.globalize_path("res://" + out))
	print("drew %s" % out)
	quit()


func _detail(ctx: SimContext, sec: int) -> void:
	var b := ctx.ball
	print("-- %d:%02d tick %d, in play %s, possession team %d player %d, ball at (%.1f, %.1f, %.1f) speed %.1f, last touch %d, phase %s" % [sec / 60, sec % 60, ctx.tick_index,
		ctx.in_play, ctx.possession_team, ctx.possession_player, b.pos.x, b.pos.y, b.pos.z, b.vel.length(), b.last_touch_player, ctx.shape_phase])
	for p in ctx.players:
		if not p.on_pitch or p.dist_to(b.pos) > 6.0:
			continue
		print("   %d t%d %-3s %.1f m from ball, speed %.1f, errand %s, target (%.1f, %.1f) %.1f m off, marking %d, next decision in %d" % [p.id, p.team, SimRole.name_of(p.role),
			p.dist_to(b.pos), p.vel.length(), SimMovement.ERRAND_NAMES[p.errand], p.move_target.x, p.move_target.z,
			SimConsts.horizontal_length(p.move_target - p.pos), p.marking_target, p.next_decision_tick - ctx.tick_index])
