extends SceneTree
## The defence under a cross (5). For each ball the attacking side puts into
## the air in the crossing and corner scenarios: who is nearest as it drops
## through heading height, who touches it first and with what, and what came
## of a defender's touch -- ours again, theirs, or out for a corner.
##
##   godot --headless --script res://tools/_cross_defence_probe.gd -- [--trials N]

const ROWS := ["cross-early", "cross-right", "cross-left", "cross-loaded", "cross-deep",
	"corner-right", "corner-left", "fk-wide"]
## Heading height on the way down: the drop is read here.
const DROP_Y := 2.6


func _initialize() -> void:
	var trials := 40
	var args := OS.get_cmdline_user_args()
	var i := args.find("--trials")
	if i >= 0 and i + 1 < args.size():
		trials = int(args[i + 1])
	var total := {}
	for name in ROWS:
		var row := {}
		for t in trials:
			var s: SimScenario = null
			for sc in SimScenarios.all():
				if sc.name == name:
					s = sc
			var drop := {}
			s.checks.append(SimScenario.on_tick("probe", func(sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
				_watch_drop(sc, ctx, st, drop)
				_watch_turn(sc, ctx, st, row)
				return false))
			var opts := SimRunner.Options.new()
			opts.seed_value = ScenarioBench.SEED_BASE + t
			opts.home_quality = 0.6
			opts.away_quality = 0.6
			opts.minutes = 90.0
			opts.scenario = s
			var m := SimRunner.build(opts)
			s.run(m)
			_read(s, m.ctx, drop, row)
		print("\n%s  (%d trials)" % [name, trials])
		_print(row)
		for k in row:
			total[k] = int(total.get(k, 0)) + int(row[k])
	print("\nall rows")
	_print(total)
	quit()


## The angle between where a defender's clearing header went and where he
## was facing the tick before: how far the neck had to turn it.
static func _watch_turn(sc: SimScenario, ctx: SimContext, st: Dictionary, row: Dictionary) -> void:
	var ev := ctx.telemetry.events
	var seen := int(st.get("seen", 0))
	for j in range(seen, ev.size()):
		var e := ev[j]
		if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e["kind"]) != SimTelemetry.Touch.HEADER \
				or int(e["team"]) == sc.attacking_team or int(e.get("head", -1)) != SimAerial.CLEAR:
			continue
		var facing: float = st.get("facing", {}).get(int(e["p"]), ctx.players[int(e["p"])].facing)
		var face := Vector3(cos(facing), 0.0, sin(facing))
		var v := SimConsts.horizontal(e["vel"] as Vector3)
		if v.length() < 0.1:
			continue
		var deg := rad_to_deg(face.angle_to(v))
		var b := "under 60" if deg < 60.0 else ("60-100" if deg < 100.0 else ("100-140" if deg < 140.0 else "140+"))
		_add(row, "    clearing header, degrees off his facing: " + b)
		var came := -SimConsts.horizontal(st.get("ball_vel", Vector3.ZERO) as Vector3)
		if came.length() > 0.1:
			var cdeg := rad_to_deg(face.angle_to(came))
			_add(row, "    ...and the ball came from, degrees off his facing: " + ("under 60" if cdeg < 60.0 else ("60-120" if cdeg < 120.0 else "120+")))
		var toward_own := face.x * ctx.pitch.attack_dir(int(e["team"])) < 0.0
		if toward_own:
			_add(row, "    clearing header by a man facing his own goal")
	st["seen"] = ev.size()
	var f := {}
	for p in ctx.players:
		f[p.id] = p.facing
	st["facing"] = f
	st["ball_vel"] = ctx.ball.vel


## Live, because the trace is 5 Hz and a ball through heading height is gone
## in a tenth of a second.
static func _watch_drop(sc: SimScenario, ctx: SimContext, st: Dictionary, drop: Dictionary) -> void:
	if drop.has("done"):
		return
	var b := ctx.ball
	if not st.has("up"):
		if b.last_touch_team == sc.attacking_team and b.pos.y > 3.0 and b.vel.y > 0.0:
			st["up"] = true
		return
	if b.pos.y > DROP_Y or b.vel.y > 0.0:
		return
	drop["done"] = true
	var ours := INF
	var theirs := INF
	for p in ctx.players:
		if not p.on_pitch or p.is_keeper:
			continue
		var d := SimConsts.horizontal_length(p.pos - b.pos)
		if p.team == sc.attacking_team:
			ours = minf(ours, d)
		else:
			theirs = minf(theirs, d)
	drop["ours"] = ours
	drop["theirs"] = theirs
	drop["in_box"] = ctx.pitch.in_own_penalty_area(SimConsts.other_team(sc.attacking_team), b.pos)


static func _read(s: SimScenario, ctx: SimContext, drop: Dictionary, row: Dictionary) -> void:
	var ev := ctx.telemetry.events
	var att := s.attacking_team
	var k := -1
	for j in ev.size():
		var e := ev[j]
		if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e["team"]) != att:
			continue
		var kind := int(e["kind"])
		if (kind == SimTelemetry.Touch.CROSS or kind == SimTelemetry.Touch.LOFTED_PASS) \
				and (e["vel"] as Vector3).y > 2.0:
			k = j
			break
	if k < 0:
		_add(row, "no ball in the air")
		return
	_add(row, "balls in")
	if drop.has("done"):
		_add(row, "dropped in their box" if drop["in_box"] else "dropped outside the box")
		var o: float = drop["ours"]
		var t: float = drop["theirs"]
		_add(row, "at the drop: a defender nearer" if t < o else "at the drop: an attacker nearer")
		if t <= 1.5:
			_add(row, "at the drop: a defender within 1.5 m")
		row["_sum_theirs"] = float(row.get("_sum_theirs", 0.0)) + minf(t, 30.0)
		row["_sum_ours"] = float(row.get("_sum_ours", 0.0)) + minf(o, 30.0)
		row["_drops"] = int(row.get("_drops", 0)) + 1
	var first := -1
	for j in range(k + 1, ev.size()):
		if int(ev[j]["ev"]) == SimTelemetry.Ev.TOUCH:
			first = j
			break
		if int(ev[j]["ev"]) == SimTelemetry.Ev.SET_PIECE:
			break
	if first < 0:
		_add(row, "first touch: nobody before a restart")
		return
	var f := ev[first]
	var who := "attacker"
	if int(f["team"]) != att:
		who = "keeper" if ctx.players[int(f["p"])].is_keeper else "defender"
	var what := SimTelemetry.touch_name(int(f["kind"]))
	if int(f["kind"]) == SimTelemetry.Touch.HEADER:
		what = "header " + SimAerial.INTENT_NAMES[int(f.get("head", 0))]
	_add(row, "first touch: %s" % who)
	_add(row, "  %s: %s" % [who, what])
	if who != "defender":
		return
	_land(ctx, f, att, row)
	# What came of it: the next touch's side, or the restart it went out for.
	for j in range(first + 1, ev.size()):
		var e := ev[j]
		var kind := int(e["ev"])
		if kind == SimTelemetry.Ev.TOUCH and int(e["p"]) != int(f["p"]):
			_add(row, "  after the defender's touch: " + ("theirs (attackers) again" if int(e["team"]) == att else "his side's"))
			return
		if kind == SimTelemetry.Ev.SET_PIECE:
			_add(row, "  after the defender's touch: out, %s to %s" % [SimSetPiece.kind_name(int(e["kind"])),
				"the attackers" if int(e["team"]) == att else "his side"])
			return
		if kind == SimTelemetry.Ev.GOAL:
			_add(row, "  after the defender's touch: goal")
			return
	_add(row, "  after the defender's touch: trial ended")


## Where the defender's touch sends it, off its launch with no drag: behind
## his own line, over a touchline, or how far upfield and how wide.
static func _land(ctx: SimContext, f: Dictionary, att: int, row: Dictionary) -> void:
	var v: Vector3 = f["vel"]
	var at: Vector3 = f["from"]
	var g := SimConsts.GRAVITY
	var t: float = (v.y + sqrt(maxf(v.y * v.y + 2.0 * g * maxf(at.y, 0.0), 0.0))) / g
	var land := at + Vector3(v.x, 0.0, v.z) * t
	var dfn := SimConsts.other_team(att)
	var dir := ctx.pitch.attack_dir(dfn)
	var upfield: float = (land.x - at.x) * dir
	var own_line := -ctx.pitch.half_length * dir
	if land.x * dir < own_line * dir:
		_add(row, "    lands: behind his own line")
	elif absf(land.z) > ctx.pitch.half_width:
		_add(row, "    lands: over a touchline")
	elif upfield < 10.0:
		_add(row, "    lands: in play, under 10 m upfield")
	elif upfield < 25.0:
		_add(row, "    lands: in play, 10-25 m upfield")
	else:
		_add(row, "    lands: in play, 25 m+ upfield")
	row["_up_sum"] = float(row.get("_up_sum", 0.0)) + upfield
	row["_up_n"] = int(row.get("_up_n", 0)) + 1


static func _add(row: Dictionary, key: String) -> void:
	row[key] = int(row.get(key, 0)) + 1


static func _print(row: Dictionary) -> void:
	var keys := row.keys().filter(func(x: String) -> bool: return not x.begins_with("_"))
	keys.sort()
	for key in keys:
		print("  %-58s %4d" % [key, int(row[key])])
	if int(row.get("_up_n", 0)) > 0:
		print("  mean upfield of a defender's touch: %.1f m" % (float(row["_up_sum"]) / int(row["_up_n"])))
	var n := int(row.get("_drops", 0))
	if n > 0:
		print("  mean nearest at the drop: defender %.1f m, attacker %.1f m" % [
			float(row["_sum_theirs"]) / n, float(row["_sum_ours"]) / n])
