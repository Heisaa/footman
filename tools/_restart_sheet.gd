extends SceneTree
## How both sides stand at a restart and what the kick does. Plays one match
## and, for every corner, free kick and goal kick, takes the moment the ball
## is struck: how many of each side are in the penalty area the kick is aimed
## at and how many stayed in their own half, then what the kick was and whose
## the ball is at the next touch and `LATER` seconds on. Draws the first
## `--frames` of the asked kind as a top-down sheet turned so the kicking
## side attacks to the right (`ToolBoard`).
##
##   godot --headless --script res://tools/_restart_sheet.gd -- [--seed 1]
##       [--minutes 30] [--kind corner|free|goal|kickoff|throw] [--frames 8]
##       [--exp Class.var=v,...] [--out PATH] [--plan NAME] [--away-plan NAME]
##       [--world N]: the first two clubs of the league at world seed N, as
##       `view3d --world N` plays them
##       [--bookmarks]: each drawn restart also as `bookmarks/reel/seedN-tT.md`
##       at its strike, for `tools/reel.sh` (a match, not a scenario)
##       [--scenario NAME --trials N]: that restart scenario N times instead of
##       a match (`corner-left`, `fk-deep`, `goal-kick`, ...), each for
##       `SCENARIO_SECONDS`

const LATER := 5.0
## The plans' names, for a bookmark's `.json`.
var _plans := ["", ""]
const SCENARIO_SECONDS := 22.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := 1
	var minutes := 30.0
	var kind_name := "corner"
	var frames_wanted := 8
	var out := ""
	var scenario := ""
	var trials := 1
	var plan := ""
	var away_plan := ""
	var marks := false
	var world := -1
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": seed_value = int(v)
			"--minutes": minutes = float(v)
			"--kind": kind_name = v
			"--frames": frames_wanted = int(v)
			"--out": out = v
			"--exp": ToolExperiments.apply(v)
			"--scenario": scenario = v
			"--trials": trials = int(v)
			"--plan": plan = v
			"--away-plan": away_plan = v
			"--bookmarks": marks = true
			"--world": world = int(v)
	_plans = [plan, away_plan]
	if scenario != "":
		kind_name = scenario
	if out == "":
		out = "runs/sheets/restart_%s_seed%d.png" % [kind_name, seed_value]
	var drawn_kind: int = {"corner": SimSetPiece.Kind.CORNER, "goal": SimSetPiece.Kind.GOAL_KICK,
		"kickoff": SimSetPiece.Kind.KICKOFF, "throw": SimSetPiece.Kind.THROW_IN}.get(kind_name, -1)
	if scenario != "":
		drawn_kind = -2  # every one
	var rows: Array[Dictionary] = []
	var frames := []
	var ctx: SimContext = null
	for t in trials:
		var opts := SimRunner.Options.new()
		opts.seed_value = seed_value + t
		opts.minutes = minutes
		opts.trace = false
		opts.world_seed = world
		if plan != "":
			opts.home_tactics = SimTactics.by_name(plan)
		if away_plan != "":
			opts.away_tactics = SimTactics.by_name(away_plan)
		if scenario != "":
			opts.scenario = SimScenarios.by_name(scenario)
		var m := SimRunner.build(opts)
		ctx = m.ctx
		var limit := ctx.tick_index + int(SCENARIO_SECONDS / SimConsts.DT) if scenario != "" else 1 << 30
		_play(m, limit, drawn_kind, frames_wanted, rows, frames, opts if marks and scenario == "" else null)
	_report(rows)
	if frames.is_empty():
		quit()
		return
	ToolBoard.view_center = Vector2.ZERO
	ToolBoard.view_half = Vector2(52.5, 34.0)
	ToolBoard.px = 8.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
	ToolBoard.sheet(ctx, frames, ProjectSettings.globalize_path("res://" + out))
	print("drew %d frames: %s" % [frames.size(), ProjectSettings.globalize_path("res://" + out)])
	quit()


func _play(m: SimMatch, limit: int, drawn_kind: int, frames_wanted: int, rows: Array[Dictionary], frames: Array,
		marks: SimRunner.Options = null) -> void:
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var seen := 0
	# The restart waiting to be struck, and the struck ones waiting on their
	# next touch and on `LATER`.
	var pending := {}
	var open: Array[Dictionary] = []
	var struck := 0
	while not m.finished and ctx.tick_index < limit:
		m.tick()
		while seen < ev.size():
			var e: Dictionary = ev[seen]
			seen += 1
			var k := int(e["ev"])
			if k == SimTelemetry.Ev.SET_PIECE:
				var sk := int(e["kind"])
				if sk == SimSetPiece.Kind.CORNER or sk == SimSetPiece.Kind.GOAL_KICK or sk == SimSetPiece.Kind.KICKOFF \
						or sk == SimSetPiece.Kind.THROW_IN \
						or sk == SimSetPiece.Kind.FREE_KICK or sk == SimSetPiece.Kind.INDIRECT_FREE_KICK:
					pending = {"kind": sk, "team": int(e["team"]), "spot": e["pos"]}
				else:
					pending = {}
			elif k == SimTelemetry.Ev.TOUCH:
				var by := ctx.players[int(e["p"])]
				if not pending.is_empty() and by.team == int(pending["team"]):
					var row := _struck(ctx, pending, by, int(e.get("kind", -1)))
					rows.append(row)
					open.append(row)
					var pk := int(pending["kind"])
					var draw: bool = drawn_kind == -2 or pk == drawn_kind or (drawn_kind == -1
						and (pk == SimSetPiece.Kind.FREE_KICK or pk == SimSetPiece.Kind.INDIRECT_FREE_KICK))
					# In a scenario only its own restart, not what follows it.
					if drawn_kind == -2 and struck > 0:
						draw = false
					struck += 1
					if draw and frames.size() < frames_wanted:
						var f := ToolBoard.snapshot(ctx, ctx.ball.intended_target)
						f["dir"] = ctx.pitch.attack_dir(by.team)
						f["no_trail"] = true
						frames.append(f)
						if marks != null:
							_write_bookmark(marks, ctx.tick_index, SimSetPiece.kind_name(int(pending["kind"])))
					pending = {}
				else:
					for r in open:
						if not r.has("next") and int(e["p"]) != int(r["taker"]):
							r["next"] = by.team == int(r["team"])
							r["to_him"] = int(e["p"]) == int(r["target"])
		for r in open:
			if not r.has("later") and ctx.tick_index - int(r["tick"]) >= int(LATER / SimConsts.DT):
				r["later"] = ctx.possession_team == int(r["team"])
		open = open.filter(func(r: Dictionary) -> bool: return not r.has("later"))


## The moment a restart is struck: who stands where, and the kick.
func _struck(ctx: SimContext, pending: Dictionary, taker: SimPlayer, touch: int) -> Dictionary:
	var team := int(pending["team"])
	var them := SimConsts.other_team(team)
	var row := {"kind": int(pending["kind"]), "team": team, "taker": taker.id, "tick": ctx.tick_index,
		"touch": touch, "target": ctx.ball.intended_target}
	# The box the kick attacks (a goal kick's is their own), and each side's
	# men in it and back in their own half.
	var box_team := team if int(pending["kind"]) == SimSetPiece.Kind.GOAL_KICK else them
	var counts := [0, 0, 0, 0]  # ours in the box, theirs in the box, ours back, theirs back
	for p in ctx.players:
		if not p.on_pitch or p.is_keeper:
			continue
		var mine := p.team == team
		if ctx.pitch.in_own_penalty_area(box_team, p.pos):
			counts[0 if mine else 1] += 1
		if ctx.pitch.orient(p.team, p.pos).x < 0.0:
			counts[2 if mine else 3] += 1
	row["counts"] = counts
	# The lines, from the kicking side's goal line: its deepest outfield man,
	# and the other side's highest and deepest. Teammates 8-30 m from the
	# ball, and those of them with no opponent within 4 m.
	var hl := ctx.pitch.half_length
	var ours_lo := INF
	var theirs_lo := INF
	var theirs_hi := -INF
	var ball := ctx.pitch.orient(team, ctx.ball.pos)
	var options := 0
	var free := 0
	for p in ctx.players:
		if not p.on_pitch or p.is_keeper:
			continue
		var q := ctx.pitch.orient(team, p.pos)
		if p.team == team:
			ours_lo = minf(ours_lo, q.x + hl)
			var d := Vector2(q.x - ball.x, q.z - ball.z).length()
			if p != taker and d >= 8.0 and d <= 30.0:
				options += 1
				var open := true
				for o in ctx.players:
					if o.on_pitch and o.team == them and o.pos.distance_to(p.pos) < 4.0:
						open = false
				free += 1 if open else 0
		else:
			theirs_lo = minf(theirs_lo, q.x + hl)
			theirs_hi = maxf(theirs_hi, q.x + hl)
	row["lines"] = [ours_lo, theirs_lo, theirs_hi, options, free]
	return row


func _report(rows: Array[Dictionary]) -> void:
	for kind in [SimSetPiece.Kind.CORNER, SimSetPiece.Kind.FREE_KICK, SimSetPiece.Kind.GOAL_KICK, SimSetPiece.Kind.KICKOFF, SimSetPiece.Kind.THROW_IN]:
		var of_kind := rows.filter(func(r: Dictionary) -> bool:
			return int(r["kind"]) == kind or (kind == SimSetPiece.Kind.FREE_KICK
				and int(r["kind"]) == SimSetPiece.Kind.INDIRECT_FREE_KICK))
		if of_kind.is_empty():
			continue
		var n := float(of_kind.size())
		var c := [0.0, 0.0, 0.0, 0.0]
		var next := 0
		var later := 0
		var touches := {}
		var ln := [0.0, 0.0, 0.0, 0.0, 0.0]
		for r in of_kind:
			for i in 5:
				ln[i] += float(r["lines"][i])
			for i in 4:
				c[i] += float(r["counts"][i])
			next += 1 if bool(r.get("next", false)) else 0
			later += 1 if bool(r.get("later", false)) else 0
			var tn := SimTelemetry.touch_name(int(r["touch"]))
			touches[tn] = int(touches.get(tn, 0)) + 1
		print("%s, %d: in the box ours %.1f theirs %.1f, back in their own half ours %.1f theirs %.1f; next touch ours %.0f%%, ours %.0f s on %.0f%%; struck as %s" % [
			SimSetPiece.kind_name(kind), of_kind.size(), c[0] / n, c[1] / n, c[2] / n, c[3] / n,
			100.0 * next / n, LATER, 100.0 * later / n, touches])
		# By what it was struck as: whose the next touch and the ball later were.
		var by_touch := {}
		for r in of_kind:
			var tn := SimTelemetry.touch_name(int(r["touch"]))
			if not by_touch.has(tn):
				by_touch[tn] = [0, 0, 0, 0]
			by_touch[tn][0] += 1
			by_touch[tn][3] += 1 if bool(r.get("to_him", false)) else 0
			by_touch[tn][1] += 1 if bool(r.get("next", false)) else 0
			by_touch[tn][2] += 1 if bool(r.get("later", false)) else 0
		if by_touch.size() > 1:
			for tn in by_touch:
				var b: Array = by_touch[tn]
				print("    %s %d: next touch ours %.0f%% (the man it was for %.0f%%), ours %.0f s on %.0f%%" % [tn, b[0],
					100.0 * b[1] / b[0], 100.0 * b[3] / b[0], LATER, 100.0 * b[2] / b[0]])
		print("    from the kicking side's goal line: its deepest outfield man %.1f m, the other side's highest %.1f m and deepest %.1f m; teammates 8-30 m from the ball %.1f, free %.1f" % [
			ln[0] / n, ln[1] / n, ln[2] / n, ln[3] / n, ln[4] / n])


func _write_bookmark(opts: SimRunner.Options, tick: int, what: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://bookmarks/reel"))
	var f := FileAccess.open("res://bookmarks/reel/seed%d-t%d.md" % [opts.seed_value, tick], FileAccess.WRITE)
	f.store_string("# seed %d, tick %d: %s struck\n\n    ./run.sh replay --seed %d --tick %d --around 6 --clock-rate %s --minutes %s\n" % [
		opts.seed_value, tick, what, opts.seed_value, tick, str(opts.clock_rate), str(opts.minutes)])
	# And the `.json` that carries the plans and the match's length, which the
	# `.md`'s replay line does not (`ToolBookmark`).
	var data := {"seed": opts.seed_value, "tick": tick, "exp": ToolExperiments.changed(),
		"options": ToolBookmark.options_data(opts, _plans[0], _plans[1])}
	var j := FileAccess.open("res://bookmarks/reel/seed%d-t%d.json" % [opts.seed_value, tick], FileAccess.WRITE)
	j.store_string(JSON.stringify(data, "  "))
	print("bookmark seed%d-t%d %s" % [opts.seed_value, tick, what])
