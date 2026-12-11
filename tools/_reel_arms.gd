extends SceneTree
## What a reel's two arms played: from the build's saved state, each mark
## played on as built and with the switch turned on `--lead` seconds before
## it (the view's `--exp-late`, `tools/reel.sh`'s `EXP_LEAD`), to `--after`
## seconds past it. Every pass struck (who, to whom, from where to where, how
## far, the kind) with the options its maker weighed (`SimDebug`), and every
## show begun (who, for whom, his point), in order.
##
##   godot --headless --script res://tools/_reel_arms.gd -- --seed 1 --marks 251,2215 \
##       --exp Class.var=v [--lead 2] [--after 4] [--minutes 30]
##
## The options are SimRunner's defaults, as the reel bookmarks carry them.
## Players by shirt, as the options name them, home (H) or away (A).
## Pitch x runs the length (home attacks +x), z the width.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.minutes = 30.0
	var spec := ""
	var lead := 2.0
	var after := 4.0
	var marks: Array = []
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--exp": spec = v
			"--lead": lead = float(v)
			"--after": after = float(v)
			"--marks":
				for t in v.split(","):
					marks.append(int(t))
	for mark in marks:
		print("=== seed %d tick %d" % [opts.seed_value, mark])
		print("  -- as built")
		_play(opts, int(mark), "", lead, after)
		print("  -- %s" % spec)
		_play(opts, int(mark), spec, lead, after)
	quit()


func _play(opts: SimRunner.Options, mark: int, spec: String, lead: float, after: float) -> void:
	var start := mark - int(lead * SimConsts.TICK_HZ)
	var m := ToolCheckpoints.reach(opts, start)
	var undo := ToolExperiments.flip(spec) if spec != "" else ""
	var ctx := m.ctx
	SimDebug.enabled = true
	SimDebug.reset()
	var ev := ctx.telemetry.events
	var seen := ev.size()
	var since := {}
	while not m.finished and ctx.tick_index < mark + int(after * SimConsts.TICK_HZ):
		m.tick()
		var at := "%+5.1fs" % ((ctx.tick_index - mark) * SimConsts.DT)
		while seen < ev.size():
			var e: Dictionary = ev[seen]
			seen += 1
			if int(e["ev"]) != SimTelemetry.Ev.PASS_ATTEMPT:
				continue
			var a: Vector3 = e["from"]
			var b: Vector3 = e["to"]
			print("    %s  %s passes to %s  (%.0f,%.0f) -> (%.0f,%.0f), %.0f m, %s" % [at, _who(ctx, int(e["p"])),
				_who(ctx, int(e["target"])), a.x, a.z, b.x, b.z, SimConsts.horizontal_length(b - a),
				SimTelemetry.touch_name(int(e["kind"]))])
			var d := SimDebug.newest()
			if not d.is_empty() and int(d["id"]) == int(e["p"]):
				for k in mini(d["options"].size(), 6):
					var o: Dictionary = d["options"][k]
					print("             %s %-30s succ %.2f  gain %.3f  loss %.3f  w %2.0f%%" % [
						">" if k == int(d["chosen"]) else " ", o["label"], o["success"], o["gain"],
						o["loss"], 100.0 * float(o["weight"])])
		for pid in ctx.offer_intent.size():
			if ctx.offer_intent[pid] == SimOffBall.SHOW:
				if int(since.get(pid, -1)) != ctx.offer_since[pid]:
					since[pid] = ctx.offer_since[pid]
					var q: Vector3 = ctx.offer_point[pid]
					print("    %s  %s shows for %s, to (%.0f,%.0f)" % [at, _who(ctx, pid), _who(ctx, ctx.offer_for[pid]), q.x, q.z])
			elif since.has(pid):
				print("    %s  %s's show ends" % [at, _who(ctx, pid)])
				since.erase(pid)
	SimDebug.enabled = false
	if undo != "":
		ToolExperiments.flip(undo)


static func _who(ctx: SimContext, id: int) -> String:
	if id < 0 or id >= ctx.players.size():
		return "nobody"
	var p := ctx.players[id]
	return "%s#%d" % ["H" if p.team == SimConsts.TEAM_HOME else "A", p.shirt]
