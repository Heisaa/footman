extends SceneTree
## Where defenders stand against where they are sent. Plays one match and,
## while a side is out of possession, reads every outfielder of it on a
## station or a mark: how far he is from his target, and for a marker how far
## goal-side of his man he stands against how far goal-side the target is
## (negative is the wrong side of him). Draws the first frames of defending in
## their own half as a top-down sheet, turned so they defend the left goal:
## each such man's target as a grey line and cross, his man as an orange line
## (`ToolBoard`, `station`).
##
##   godot --headless --script res://tools/_mark_sheet.gd -- [--seed 1]
##       [--minutes 30] [--frames 12] [--exp Class.var=v,...] [--out PATH]
##       [--marking M]: both sides' plan's marking (`SimTactics.marking`)
##       [--bookmarks N]: the first N passes of theirs, the ball within
##       `NEAR_GOAL` of the defended goal, to a man somebody marks, as
##       `bookmarks/reel/seedS-tT.md` for `tools/reel.sh`, captioned with
##       where his marker stood

const EVERY := 30  # ticks between readings
const FRAME_GAP := 900  # ticks between drawn frames
const NEAR_GOAL := 35.0
const NEAR_BALL := 16.0
const ON_MAN := [0.5, 1.5, 3.0]  # seconds
const MOMENT_GAP := 600  # ticks between bookmarked moments


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := 1
	var minutes := 30.0
	var frames_wanted := 12
	var bookmarks := 0
	var marking := -1.0
	var moments := []
	var out := "runs/sheets/marks.png"
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": seed_value = int(v)
			"--minutes": minutes = float(v)
			"--frames": frames_wanted = int(v)
			"--out": out = v
			"--exp": ToolExperiments.apply(v)
			"--bookmarks": bookmarks = int(v)
			"--marking": marking = float(v)
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = minutes
	opts.trace = false
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	if marking >= 0.0:
		for team in ctx.teams:
			team.ensure_tactics().marking = marking
	var frames := []
	var last_frame := -FRAME_GAP
	# [count, sum gap to target, sum goal-side of man, sum target goal-side, wrong side, dist to man]
	var mark := [0, 0.0, 0.0, 0.0, 0, 0.0]
	# The same for a man near the ball (the neutral plan's
	# `SimTactics.mark_tight_ball`), whom marking is for.
	var near := [0, 0.0, 0.0, 0.0, 0, 0.0]
	var station := [0, 0.0]
	# Markers whose man another of theirs marks too, of all markers read.
	var shared := 0
	var far_marks := 0
	# Near the ball: [readings, his speed cap, his speed, his man's speed].
	var pace := [0, 0.0, 0.0, 0.0]
	# Near the ball, the gap to his target by how long he has marked this man
	# without a break: [readings, gap, distance to the man] per band of `ON_MAN`.
	var on_man := []
	for _b in ON_MAN.size() + 1:
		on_man.append([0, 0.0, 0.0])
	var since := {}  # player id -> [man, tick he took him]
	var last_errand := {}  # player id -> his errand at the last reading
	# Take-ups near the ball: [count, metres to the man, switched from another
	# man, back from another errand, a teammate of his nearer that man]
	var takes := [0, 0.0, 0, 0, 0]
	var came_from := {}
	var gaps := PackedFloat32Array()
	var seen := 0
	while not m.finished:
		m.tick()
		var ev: Array[Dictionary] = ctx.telemetry.events
		while seen < ev.size():
			var e: Dictionary = ev[seen]
			seen += 1
			if moments.size() >= bookmarks or int(e["ev"]) != SimTelemetry.Ev.PASS_ATTEMPT:
				continue
			if moments.size() > 0 and ctx.tick_index - int(moments[-1][0]) < MOMENT_GAP:
				continue
			var tid := int(e.get("target", -1))
			var gl := ctx.pitch.own_goal(SimConsts.other_team(int(e["team"])))
			if tid < 0 or SimConsts.horizontal_length(ctx.ball.pos - gl) > NEAR_GOAL:
				continue
			for q in ctx.players:
				if q.on_pitch and q.team != int(e["team"]) and q.errand == SimMovement.Errand.MARK and q.marking_target == tid:
					var man := ctx.players[tid]
					var up := SimConsts.horizontal(gl - man.pos).normalized()
					var side := SimConsts.horizontal(q.pos - man.pos).dot(up)
					moments.append([ctx.tick_index, "%s pass to their %d, marked by %d %.0f m off him, %s" % [
						"home" if int(e["team"]) == 0 else "away", man.shirt, q.shirt,
						q.dist_to(man.pos), "goal-side" if side > 0.0 else "on the wrong side"]])
					break
		if not ctx.in_play or ctx.possession_team < 0 or ctx.tick_index % EVERY != 0:
			continue
		var dfn := SimConsts.other_team(ctx.possession_team)
		var goal := ctx.pitch.own_goal(dfn)
		var marked := {}
		for p in ctx.players:
			if p.on_pitch and p.team == dfn and p.errand == SimMovement.Errand.MARK and p.marking_target >= 0:
				marked[p.marking_target] = int(marked.get(p.marking_target, 0)) + 1
		for k in marked:
			if marked[k] > 1:
				shared += marked[k]
		for p in ctx.players:
			if not p.on_pitch or p.is_keeper or p.team != dfn:
				continue
			var gap := SimConsts.horizontal_length(p.move_target - p.pos)
			if p.errand == SimMovement.Errand.MARK and p.marking_target >= 0:
				var man := ctx.players[p.marking_target]
				var up := SimConsts.horizontal(goal - man.pos).normalized()
				var side := SimConsts.horizontal(p.pos - man.pos).dot(up)
				far_marks += 1 if p.dist_to(man.pos) > 25.0 else 0
				var row := [1, gap, side, SimConsts.horizontal(p.move_target - man.pos).dot(up),
					1 if side < 0.0 else 0, p.dist_to(man.pos)]
				var tight := man.dist_to(ctx.ball.ground_pos()) < NEAR_BALL
				for k in row.size():
					mark[k] += row[k]
					if tight:
						near[k] += row[k]
				var held: Array = since.get(p.id, [-1, 0])
				if int(held[0]) != man.id:
					if tight:
						takes[0] += 1
						takes[1] += p.dist_to(man.pos)
						if int(held[0]) >= 0:
							takes[2] += 1
						elif int(last_errand.get(p.id, -1)) != SimMovement.Errand.MARK:
							takes[3] += 1
							var was := int(last_errand.get(p.id, -1))
							var nm: String = SimMovement.ERRAND_NAMES[was] if was >= 0 else "not defending"
							came_from[nm] = int(came_from.get(nm, 0)) + 1
						for q in ctx.players:
							if q != p and q.on_pitch and not q.is_keeper and q.team == dfn \
									and q.dist_to(man.pos) < p.dist_to(man.pos) - 2.0:
								takes[4] += 1
								break
					held = [man.id, ctx.tick_index]
					since[p.id] = held
				if tight:
					var secs := float(ctx.tick_index - int(held[1])) * SimConsts.DT
					var band := ON_MAN.size()
					for bi in ON_MAN.size():
						if secs < ON_MAN[bi]:
							band = bi
							break
					on_man[band][0] += 1
					on_man[band][1] += gap
					on_man[band][2] += p.dist_to(man.pos)
				if tight:
					pace[0] += 1
					pace[1] += minf(p.move_speed_cap, p.max_speed())
					pace[2] += SimConsts.horizontal_length(p.vel)
					pace[3] += SimConsts.horizontal_length(man.vel)
				gaps.append(gap)
			else:
				since.erase(p.id)
			last_errand[p.id] = p.errand
			if p.errand == SimMovement.Errand.STATION:
				station[0] += 1
				station[1] += gap
		# A frame of defending in their own half, now and then.
		var in_own := SimConsts.horizontal(ctx.ball.pos - goal).length() < ctx.pitch.half_length - 8.0
		if frames.size() < frames_wanted and in_own and ctx.tick_index - last_frame >= FRAME_GAP:
			last_frame = ctx.tick_index
			var f := ToolBoard.snapshot(ctx, ctx.ball.intended_target)
			# Turned so the defending side defends the left goal.
			f["dir"] = ctx.pitch.attack_dir(dfn)
			var st := PackedVector3Array()
			var mk := PackedInt32Array()
			for p in ctx.players:
				var shown := p.on_pitch and not p.is_keeper and p.team == dfn \
					and (p.errand == SimMovement.Errand.MARK or p.errand == SimMovement.Errand.STATION)
				st.append(p.move_target if shown else Vector3.INF)
				mk.append(p.marking_target if shown and p.errand == SimMovement.Errand.MARK else -1)
			f["station"] = st
			f["mark"] = mk
			frames.append(f)
	for pair in [["marking", mark], ["  his man within 16 m of the ball", near]]:
		var a: Array = pair[1]
		var n := maxi(a[0], 1)
		print("%s, %d readings: %.1f m from his target, %.1f m goal-side of his man (target %.1f m), %.0f%% on the wrong side, %.1f m from him" % [
			pair[0], a[0], a[1] / n, a[2] / n, a[3] / n, 100.0 * a[4] / n, a[5] / n])
	var np := maxi(pace[0], 1)
	print("  near the ball: his pace capped at %.1f m/s, going %.1f, his man going %.1f" % [pace[1] / np, pace[2] / np, pace[3] / np])
	var nt := maxi(takes[0], 1)
	print("  take-ups near the ball %d: %.1f m to the man, %.0f%% switched from another man, %.0f%% back from another errand, %.0f%% with a teammate 2 m nearer him" % [
		takes[0], takes[1] / nt, 100.0 * takes[2] / nt, 100.0 * takes[3] / nt, 100.0 * takes[4] / nt])
	print("    back from: %s" % [came_from])
	var lo := 0.0
	for bi in on_man.size():
		var hi: float = ON_MAN[bi] if bi < ON_MAN.size() else INF
		var b: Array = on_man[bi]
		if b[0] > 0:
			print("  near the ball, on this man %.1f-%s s: %d readings, %.1f m from his target, %.1f m from him" % [
				lo, "%.1f" % hi if hi < INF else "", b[0], b[1] / b[0], b[2] / b[0]])
		lo = hi
	print("  marking a man over 25 m away: %.0f%% of readings" % [100.0 * far_marks / maxi(mark[0], 1)])
	print("  marking a man another of theirs marks too: %.0f%% of readings" % [100.0 * shared / maxi(mark[0], 1)])
	gaps.sort()
	if gaps.size() > 0:
		print("  gap to target: median %.1f m, 90th %.1f m" % [gaps[gaps.size() / 2], gaps[int(gaps.size() * 0.9)]])
	print("station, %d readings: %.1f m from it" % [station[0], station[1] / maxi(station[0], 1)])
	for mo in moments:
		_write_bookmark(opts, int(mo[0]), str(mo[1]))
		print("bookmarked seed%d-t%d: %s" % [seed_value, int(mo[0]), mo[1]])
	ToolBoard.view_center = Vector2(-24.0, 0.0)
	ToolBoard.view_half = Vector2(29.0, 34.0)
	ToolBoard.px = 12.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
	ToolBoard.sheet(ctx, frames, ProjectSettings.globalize_path("res://" + out))
	print("drew %d frames: %s" % [frames.size(), ProjectSettings.globalize_path("res://" + out)])
	quit()


func _write_bookmark(opts: SimRunner.Options, tick: int, what: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://bookmarks/reel"))
	var f := FileAccess.open("res://bookmarks/reel/seed%d-t%d.md" % [opts.seed_value, tick], FileAccess.WRITE)
	f.store_string("# seed %d, tick %d: %s\n\n    ./run.sh replay --seed %d --tick %d --around 6 --clock-rate %s --home %s --away %s --minutes %s\n" % [
		opts.seed_value, tick, what, opts.seed_value, tick, str(opts.clock_rate), str(opts.home_quality),
		str(opts.away_quality), str(opts.minutes)])
