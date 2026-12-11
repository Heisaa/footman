extends SceneTree
## Footed strikes against the leg that played them, over the scenarios that
## ask the most of a boot and, with `--matches`, over matches: how fast the
## boot had to move against his body to turn the ball that came into the
## ball that left (`SimStrikeModel.boot_speed_for`), against the fastest his
## leg swings (`SimStrikeModel.boot_speed`); the pace in and out and the turn
## between; and where the push came from against his hips.
##
##   tools/strike_drill.sh [--trials N] [--rows a,b,...] [--matches 3,7,11]
##       [--minutes M] [--exp Class.var=v,...] [--worst N]
##
## which plays the trials in four processes and merges them. Read a change
## against the engine before it with `--exp`, the two side by side. On its
## own this script takes `--shard K/N` (every Nth trial from the Kth),
## `--json FILE` to keep what it read and `--merge FILE,FILE,...` to print
## several kept runs as one.

const ROWS := ["cross-open", "cross-early", "cross-right", "cross-left", "cross-loaded",
	"cross-deep", "cross-byline", "cross-pullback", "corner-right", "corner-left", "fk-wide",
	"fk-deep", "volley", "goal-kick", "switch", "build-up", "wall-pass", "third-man", "rondo",
	"through-ball", "shot-edge", "long-range", "counter-press"]
const KINDS := [SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.THROUGH_BALL,
	SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.CROSS, SimTelemetry.Touch.SHOT,
	SimTelemetry.Touch.CLEARANCE]
## What a strike's columns are, in the order they are kept.
enum { REACH, IN, OUT, TURN, NEED, LEG, PUSH_OFF, OUT_OFF, RUN, INTO, WINDUP, RUSHED, HEIGHT, SEED, TICK }
## A ball arriving slower than this against him has no way it was going.
const ARRIVING := 2.0
## A strike is over his leg past this, m/s: his run is read the tick before
## the strike and the law reads it at the strike.
const OVER := 0.3


func _initialize() -> void:
	var trials := 24
	var rows: Array = ROWS.duplicate()
	var seeds: Array = []
	var minutes := 20.0
	var shard := 0
	var shards := 1
	var json := ""
	var merge := ""
	var worst := 6
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i + 1 < args.size():
		match args[i]:
			"--trials": trials = int(args[i + 1])
			"--rows": rows = Array(args[i + 1].split(",", false))
			"--matches":
				seeds = Array(args[i + 1].split(",", false))
				rows = []
			"--minutes": minutes = float(args[i + 1])
			"--worst": worst = int(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
			"--shard":
				shard = int(args[i + 1].get_slice("/", 0))
				shards = maxi(int(args[i + 1].get_slice("/", 1)), 1)
			"--json": json = args[i + 1]
			"--merge": merge = args[i + 1]
		i += 2
	var by_kind := {}   # "kind, set" or "kind, first time" -> Array of rows
	var played := {}    # where -> [trials, strikes]
	if merge != "":
		for path in merge.split(","):
			var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			for key in kept["by_kind"]:
				if not by_kind.has(key):
					by_kind[key] = []
				by_kind[key].append_array(kept["by_kind"][key])
			for key in kept["played"]:
				var was: Array = played.get(key, [0, 0])
				for k in 2:
					was[k] = int(was[k]) + int(kept["played"][key][k])
				played[key] = was
	else:
		for name in rows:
			var n := 0
			var strikes := 0
			for t in trials:
				if t % shards != shard:
					continue
				var s := SimScenarios.by_name(name)
				if s == null:
					push_error("no scenario %s" % name)
					break
				n += 1
				var found: Array = []
				var seed_value := ScenarioBench.SEED_BASE + t
				s.checks.append(SimScenario.on_tick("strikes", func(_sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
					_watch(ctx, st, found, name, seed_value)
					return false))
				var opts := SimRunner.Options.new()
				opts.seed_value = seed_value
				opts.home_quality = 0.6
				opts.away_quality = 0.6
				opts.minutes = 90.0
				opts.scenario = s
				var m := SimRunner.build(opts)
				s.run(m)
				strikes += found.size()
				_keep(by_kind, found)
			played[name] = [n, strikes]
		for k in seeds.size():
			if k % shards != shard:
				continue
			var opts := SimRunner.Options.new()
			opts.seed_value = int(seeds[k])
			opts.minutes = minutes
			var m := SimRunner.build(opts)
			var found: Array = []
			var st := {}
			while not m.finished:
				m.tick()
				_watch(m.ctx, st, found, "match", int(seeds[k]))
			_keep(by_kind, found)
			played["match %s" % seeds[k]] = [1, found.size()]
	if json != "":
		var file := FileAccess.open(json, FileAccess.WRITE)
		file.store_string(JSON.stringify({"by_kind": by_kind, "played": played}))
		file.close()
		quit()
		return
	var where := played.keys()
	where.sort()
	for name in where:
		print("  %-14s %3d trials   %4d strikes" % [name, int(played[name][0]), int(played[name][1])])
	print("\nFooted strikes against the leg that played them")
	print("  (in: the ball's pace against him, m/s; out: its pace off him; turn: degrees between its way in and its way out,")
	print("   of balls arriving at %.0f m/s or more; need: m/s his boot had to move at against his body; leg: the fastest his" % ARRIVING)
	print("   leg swings; over: strikes that needed more; push: degrees between the push he gave it and his hips;")
	print("   way: degrees between the way it left and his hips; run: his own pace; into: his pace along the push)")
	print("  %-26s %5s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s %6s" % ["", "n", "in", "in90", "out", "out90", "outmax",
		"turn", "turn90", "need", "need95", "needmax", "leg", "over", "push", "push95", "way95", "into"])
	var all: Array = []
	var names := by_kind.keys()
	names.sort()
	for key in names:
		_line(key, by_kind[key])
		all.append_array(by_kind[key])
	_line("all", all)
	all.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[NEED]) - float(a[LEG]) > float(b[NEED]) - float(b[LEG]))
	print("\nThe %d that asked most of a leg" % mini(worst, all.size()))
	for k in mini(worst, all.size()):
		var r: Array = all[k]
		print("  %-26s seed %-6d tick %-6d in %4.1f out %4.1f turn %3.0f need %4.1f leg %4.1f push %3.0f way %3.0f wind-up %.2f%s" % [
			r[TICK + 1], int(r[SEED]), int(r[TICK]), float(r[IN]), float(r[OUT]), float(r[TURN]), float(r[NEED]),
			float(r[LEG]), float(r[PUSH_OFF]), float(r[OUT_OFF]), float(r[WINDUP]),
			"" if float(r[RUSHED]) <= 0.0 else " rushed %.2f" % float(r[RUSHED])])
	quit()


static func _keep(by_kind: Dictionary, found: Array) -> void:
	for h in found:
		var key: String = h["key"]
		if not by_kind.has(key):
			by_kind[key] = []
		by_kind[key].append(h["row"])


static func _line(key: String, rows: Array) -> void:
	if rows.is_empty():
		return
	var over := rows.filter(func(r: Array) -> bool: return float(r[NEED]) > float(r[LEG]) + OVER).size()
	var turned: Array = rows.filter(func(r: Array) -> bool: return float(r[TURN]) >= 0.0)
	print("  %-26s %5d %6.1f %6.1f %6.1f %6.1f %6.1f %6s %6s %6.1f %6.1f %6.1f %6.1f %6d %6.0f %6.0f %6.0f %6.1f" % [key, rows.size(),
		_pct(rows, IN, 0.5), _pct(rows, IN, 0.9), _pct(rows, OUT, 0.5), _pct(rows, OUT, 0.9), _pct(rows, OUT, 1.0),
		"-" if turned.is_empty() else "%.0f" % _pct(turned, TURN, 0.5),
		"-" if turned.is_empty() else "%.0f" % _pct(turned, TURN, 0.9),
		_pct(rows, NEED, 0.5), _pct(rows, NEED, 0.95), _pct(rows, NEED, 1.0), _pct(rows, LEG, 0.5), over,
		_pct(rows, PUSH_OFF, 0.5), _pct(rows, PUSH_OFF, 0.95), _pct(rows, OUT_OFF, 0.95), _pct(rows, INTO, 0.5)])


static func _pct(rows: Array, col: int, q: float) -> float:
	var v: Array = []
	for r in rows:
		v.append(float(r[col]))
	v.sort()
	return v[clampi(int(floor(q * (v.size() - 1) + 0.5)), 0, v.size() - 1)]


## Each footed strike the tick it is played, against the man as he was the
## tick before: his hips and his run are the body the ball met.
static func _watch(ctx: SimContext, st: Dictionary, found: Array, where: String, seed_value: int) -> void:
	var ev := ctx.telemetry.events
	var seen := int(st.get("seen", 0))
	for j in range(seen, ev.size()):
		var e := ev[j]
		if int(e["ev"]) != SimTelemetry.Ev.TOUCH or not KINDS.has(int(e["kind"])):
			continue
		var who: SimPlayer = ctx.players[int(e["p"])]
		if who.is_keeper or who.anim_touch_tick != ctx.tick_index - 1 and who.anim_touch_tick != ctx.tick_index:
			continue
		var facing: float = st.get("facing", {}).get(who.id, who.facing)
		var body: Vector3 = st.get("vel", {}).get(who.id, who.vel)
		var face := Vector3(cos(facing), 0.0, sin(facing))
		var v_in: Vector3 = who.anim_touch_in
		var v_out: Vector3 = e["vel"]
		var ball: Vector3 = e["from"]
		var at: Vector3 = e["at"]
		var push := v_out - v_in
		if push.length() < 0.5:
			continue
		var first: bool = bool(e.get("ft", e.get("first_time", who.struck_windup <= 0.0)))
		var row := []
		row.resize(TICK + 2)
		row[REACH] = SimConsts.horizontal_length(ball - at)
		row[IN] = (v_in - body).length()
		row[OUT] = v_out.length()
		row[TURN] = -1.0
		if SimConsts.horizontal_length(v_in) > ARRIVING:
			row[TURN] = rad_to_deg(SimConsts.horizontal(v_in).angle_to(SimConsts.horizontal(v_out)))
		row[NEED] = SimStrikeModel.boot_speed_for(v_in, v_out, body)
		row[LEG] = SimStrikeModel.boot_speed(who)
		row[PUSH_OFF] = rad_to_deg(SimConsts.horizontal(push).angle_to(face))
		row[OUT_OFF] = rad_to_deg(SimConsts.horizontal(v_out).angle_to(face))
		row[RUN] = SimConsts.horizontal_length(body)
		row[INTO] = body.dot(push.normalized())
		row[WINDUP] = who.struck_windup
		row[RUSHED] = float(e.get("rushed", 0.0))
		row[HEIGHT] = ball.y
		row[SEED] = seed_value
		row[TICK] = ctx.tick_index - 1
		row[TICK + 1] = "%s, %s" % [where, SimTelemetry.touch_name(int(e["kind"]))]
		found.append({"key": "%s, %s" % [SimTelemetry.touch_name(int(e["kind"])), "first time" if first else "set"],
			"row": row})
	st["seen"] = ev.size()
	var f := {}
	var v := {}
	for p in ctx.players:
		f[p.id] = p.facing
		v[p.id] = p.vel
	st["facing"] = f
	st["vel"] = v
