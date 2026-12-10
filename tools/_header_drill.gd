extends SceneTree
## Headers against the body that played them, over the scenarios that put a
## ball in the air: how many there are, what each was for, where the ball was
## from his feet, the pace it came and left at and the turn between, how
## fast his head had to move to send it (`SimAerial.head_speed_for`), where
## on his head the push came from, and what came of it.
##
##   tools/header_drill.sh [--trials N] [--rows a,b,...] [--exp Class.var=v,...]
##
## which plays the trials in four processes and merges them: twelve rows of
## 40 trials in about three minutes. Read a change against the engine before
## it with `--exp`, the two side by side. On its own this script takes
## `--shard K/N` (every Nth trial from the Kth), `--json FILE` to keep what
## it read and `--merge FILE,FILE,...` to print several kept runs as one.

const ROWS := ["cross-open", "cross-early", "cross-right", "cross-left", "cross-loaded",
	"cross-deep", "corner-right", "corner-left", "fk-wide", "aerial", "volley", "goal-kick"]
## What a header's columns are, in the order they are kept.
enum { REACH, IN, OUT, TURN, NEED, FOREHEAD, LEAN, BODY, INTO, CAME, LANDS, KEPT }


func _initialize() -> void:
	var trials := 40
	var rows: Array = ROWS.duplicate()
	var shard := 0
	var shards := 1
	var json := ""
	var merge := ""
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i + 1 < args.size():
		match args[i]:
			"--trials": trials = int(args[i + 1])
			"--rows": rows = Array(args[i + 1].split(","))
			"--exp": ToolExperiments.apply(args[i + 1])
			"--shard":
				shard = int(args[i + 1].get_slice("/", 0))
				shards = maxi(int(args[i + 1].get_slice("/", 1)), 1)
			"--json": json = args[i + 1]
			"--merge": merge = args[i + 1]
		i += 2
	var by_intent := {}   # intent name -> Array of rows
	var counts := {}
	var played := {}      # scenario -> [trials, trials with a header, headers]
	if merge != "":
		for path in merge.split(","):
			var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			for key in kept["by_intent"]:
				if not by_intent.has(key):
					by_intent[key] = []
				by_intent[key].append_array(kept["by_intent"][key])
			for key in kept["counts"]:
				counts[key] = int(counts.get(key, 0)) + int(kept["counts"][key])
			for key in kept["played"]:
				var was: Array = played.get(key, [0, 0, 0])
				for k in 3:
					was[k] = int(was[k]) + int(kept["played"][key][k])
				played[key] = was
		rows = rows.filter(func(name: String) -> bool: return played.has(name))
	for name in ([] if merge != "" else rows):
		var row_headers := 0
		var row_trials_with := 0
		var row_trials := 0
		for t in trials:
			if t % shards != shard:
				continue
			row_trials += 1
			var s: SimScenario = null
			for sc in SimScenarios.all():
				if sc.name == name:
					s = sc
			if s == null:
				push_error("no scenario %s" % name)
				continue
			var found: Array = []
			s.checks.append(SimScenario.on_tick("headers", func(sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
				_watch(sc, ctx, st, found)
				return false))
			var opts := SimRunner.Options.new()
			opts.seed_value = ScenarioBench.SEED_BASE + t
			opts.home_quality = 0.6
			opts.away_quality = 0.6
			opts.minutes = 90.0
			opts.scenario = s
			var m := SimRunner.build(opts)
			s.run(m)
			_close(m.ctx, s, found, counts)
			row_headers += found.size()
			if not found.is_empty():
				row_trials_with += 1
			for h in found:
				var key: String = h["intent"]
				if not by_intent.has(key):
					by_intent[key] = []
				by_intent[key].append(h["row"])
		played[name] = [row_trials, row_trials_with, row_headers]
	if json != "":
		var file := FileAccess.open(json, FileAccess.WRITE)
		file.store_string(JSON.stringify({"by_intent": by_intent, "counts": counts, "played": played}))
		file.close()
		quit()
		return
	for name in rows:
		print("  %-13s %3d trials   a header in %3d   %3d headers" % [name, int(played[name][0]),
			int(played[name][1]), int(played[name][2])])
	print("\nHeaders by what they were for")
	print("  (reach: the ball from his feet, m; lean: his head from his feet, behind the ball along the push;")
	print("   in, out: the ball's pace, m/s; turn: degrees between its way in and its way out; need: m/s his head")
	print("   had to move at against his body; came: degrees between where the ball came from and the way he faced;")
	print("   fore: degrees between the push and the way he faced; run: his own pace, m/s; into: his pace along the push;")
	print("   lands: metres off, no drag)")
	print("  %-17s %5s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s" % ["", "n", "reach", "lean", "run", "into", "into90", "came", "in", "out",
		"out90", "turn", "need", "need95", "fore", "fore95", "past80", "lands", "lands90", "kept"])
	var all: Array = []
	var names := by_intent.keys()
	names.sort()
	for key in names:
		_line(key, by_intent[key])
		all.append_array(by_intent[key])
	_line("all", all)
	print("\nWhat came of them")
	var keys := counts.keys()
	keys.sort()
	for key in keys:
		print("  %-58s %4d" % [key, int(counts[key])])
	quit()


static func _line(key: String, rows: Array) -> void:
	if rows.is_empty():
		return
	var past := rows.filter(func(r: Array) -> bool: return float(r[FOREHEAD]) > rad_to_deg(SimAerial.NECK_ARC)).size()
	var kept := rows.filter(func(r: Array) -> bool: return int(r[KEPT]) == 1).size()
	var settled := rows.filter(func(r: Array) -> bool: return int(r[KEPT]) >= 0).size()
	print("  %-17s %5d %6.2f %6.2f %6.1f %6.1f %6.1f %6.0f %6.1f %6.1f %6.1f %6.0f %6.1f %6.1f %6.0f %6.0f %6d %6.0f %6.0f %6s" % [key, rows.size(),
		_pct(rows, REACH, 0.5), _pct(rows, LEAN, 0.5), _pct(rows, BODY, 0.5), _pct(rows, INTO, 0.5), _pct(rows, INTO, 0.9), _pct(rows, CAME, 0.5),
		_pct(rows, IN, 0.5), _pct(rows, OUT, 0.5), _pct(rows, OUT, 0.9),
		_pct(rows, TURN, 0.5), _pct(rows, NEED, 0.5), _pct(rows, NEED, 0.95),
		_pct(rows, FOREHEAD, 0.5), _pct(rows, FOREHEAD, 0.95), past, _pct(rows, LANDS, 0.5), _pct(rows, LANDS, 0.9),
		"-" if settled == 0 else "%d%%" % roundi(100.0 * kept / settled)])


static func _pct(rows: Array, col: int, q: float) -> float:
	var v: Array = []
	for r in rows:
		v.append(float(r[col]))
	v.sort()
	return v[clampi(int(floor(q * (v.size() - 1) + 0.5)), 0, v.size() - 1)]


## Each header the tick it is played, against the man as he was the tick
## before: his facing and his run are the body the ball met.
static func _watch(_sc: SimScenario, ctx: SimContext, st: Dictionary, found: Array) -> void:
	var ev := ctx.telemetry.events
	var seen := int(st.get("seen", 0))
	for j in range(seen, ev.size()):
		var e := ev[j]
		if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e["kind"]) != SimTelemetry.Touch.HEADER:
			continue
		var who: SimPlayer = ctx.players[int(e["p"])]
		var facing: float = st.get("facing", {}).get(who.id, who.facing)
		var body: Vector3 = st.get("vel", {}).get(who.id, who.vel)
		var face := Vector3(cos(facing), 0.0, sin(facing))
		var v_in: Vector3 = who.anim_touch_in
		var v_out: Vector3 = e["vel"]
		var ball: Vector3 = e["from"]
		var at: Vector3 = e["at"]
		var push := v_out - v_in
		var back := push.normalized() if push.length() > 1.0 else SimConsts.horizontal(ball - at).normalized()
		var head := ball - back * (SimConsts.BALL_RADIUS + SimAerial.HEAD_RADIUS)
		var row := []
		row.resize(KEPT + 1)
		row[REACH] = SimConsts.horizontal_length(ball - at)
		row[IN] = v_in.length()
		row[OUT] = v_out.length()
		row[TURN] = rad_to_deg(SimConsts.horizontal(v_in).angle_to(SimConsts.horizontal(v_out)))
		row[NEED] = SimAerial.head_speed_for(v_in, v_out, body)
		row[FOREHEAD] = rad_to_deg(push.angle_to(face)) if push.length() > 1e-3 else 0.0
		row[LEAN] = SimConsts.horizontal_length(head - at)
		row[BODY] = SimConsts.horizontal_length(body)
		row[INTO] = body.dot(push.normalized()) if push.length() > 0.01 else 0.0
		row[CAME] = rad_to_deg(SimConsts.horizontal(-v_in).angle_to(face)) if SimConsts.horizontal_length(v_in) > 0.5 else 0.0
		var g := SimConsts.GRAVITY
		row[LANDS] = SimConsts.horizontal_length(v_out) \
			* (v_out.y + sqrt(maxf(v_out.y * v_out.y + 2.0 * g * maxf(ball.y, 0.0), 0.0))) / g
		row[KEPT] = -1
		found.append({"intent": SimAerial.INTENT_NAMES[clampi(int(e.get("head", 0)), 0, SimAerial.INTENT_NAMES.size() - 1)],
			"row": row, "event": j, "team": int(e["team"]), "p": who.id})
	st["seen"] = ev.size()
	var f := {}
	var v := {}
	for p in ctx.players:
		f[p.id] = p.facing
		v[p.id] = p.vel
	st["facing"] = f
	st["vel"] = v


## What came of each header, off the finished trial: the next touch by
## another man, a goal, or the restart it went out for.
static func _close(ctx: SimContext, s: SimScenario, found: Array, counts: Dictionary) -> void:
	var ev := ctx.telemetry.events
	for h in found:
		var side := "the attackers'" if int(h["team"]) == s.attacking_team else "the defenders'"
		var what := "%s header %s" % [side, h["intent"]]
		_add(counts, what)
		var came := "the trial ended"
		for j in range(int(h["event"]) + 1, ev.size()):
			var e := ev[j]
			var kind := int(e["ev"])
			if kind == SimTelemetry.Ev.TOUCH and int(e["p"]) != int(h["p"]):
				var ours := int(e["team"]) == int(h["team"])
				h["row"][KEPT] = 1 if ours else 0
				came = "his side's next" if ours else "the other side's next"
				break
			if kind == SimTelemetry.Ev.GOAL:
				h["row"][KEPT] = 1
				came = "a goal"
				break
			if kind == SimTelemetry.Ev.SET_PIECE:
				var ours := int(e["team"]) == int(h["team"])
				h["row"][KEPT] = 1 if ours else 0
				came = "out, his side's restart" if ours else "out, the other side's restart"
				break
		_add(counts, "  %s: %s" % [what, came])
		# The shot a header at goal put on the books, as it ended.
		for j in range(int(h["event"]) + 1, mini(int(h["event"]) + 4, ev.size())):
			var e := ev[j]
			if int(e["ev"]) != SimTelemetry.Ev.SHOT or int(e["p"]) != int(h["p"]):
				continue
			_add(counts, "headed shots")
			if bool(e.get("on_target", false)):
				_add(counts, "headed shots: on target")
			if bool(e.get("goal", false)):
				_add(counts, "headed shots: goals")
			if bool(e.get("blocked", false)):
				_add(counts, "headed shots: blocked")
			break


static func _add(row: Dictionary, key: String) -> void:
	row[key] = int(row.get(key, 0)) + 1
