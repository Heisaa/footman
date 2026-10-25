extends SceneTree
## Real passing moments put on the engine's pitch: what the man on the ball
## is offered there and what he would choose, set beside what the
## professional played (`tools/reference/dfl_moments.py` writes the moments;
## `docs/reference/real_moments.md` reads the result).
##
## Each moment's twenty-two men stand where they stood, moving as they moved,
## in the engine's bodies (a balanced squad at `--quality`, each real man
## given the engine's man of his role, paired across the pitch). The man on
## the ball is asked once, and nothing is played on.
##
## Read for whether the engine sees and chooses football, not for agreement
## to fit: a pick that differs from the professional's can be the format's
## own game (`docs/THE_FORMAT.md`), and the drawn sheets are for the eye.
##   - offered: whether the ball the professional played is on the list at
##     all -- to the same man, along the ground or in the air as he struck it.
##     A ball never generated cannot be chosen whatever it is priced at.
##   - its price: the engine's success for that ball, against whether it
##     arrived, by band.
##   - the pick: the act and its direction, against his; and the engine's
##     share for his ball once the list is weighed.
##
##   godot --headless --script res://tools/_real_moments.gd -- FILE
##       [--limit N] [--every K --offset J] [--quality 0.8] [--rows] [--list] [--exp Class.var=v,...]
##       [--draw N --out PATH]: the first N moments where the pick and his
##       ball part, drawn (`ToolBoard`): his in yellow, the pick in white
##   --play also plays his ball, when it is on the list, from the moment
##   in the engine, and says whose the ball was at the next touch: the
##   engine's own act beside its price and beside what really happened
##   --rows prints a `ROW {json}` line a moment, for
##   `tools/reference/real_moments_report.py` to pool split runs

const FORWARD := 5.0
## A candidate is the professional's ball when it goes to the same man and
## ends within this of where his did; for a ball that went to nobody, the
## point alone.
const SAME_POINT := 6.0

var _quality := 0.8
var _play := false
## How each played ball was first touched, by whose it was then.
var _how := {"ours": [], "theirs": []}
## The nearest of theirs to the played ball's line at the strike, in the
## stretch a man can cut it out.
var _lane_gap := 99.0
var _lane_along := -1.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if not args.is_empty() else ""
	var limit := 1 << 30
	var every := 1
	var offset := 0
	var listing := false
	var rows_out := args.has("--rows")
	var draw := 0
	var out := "runs/sheets/real_moments.png"
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--limit": limit = int(v)
			"--every": every = int(v)
			"--offset": offset = int(v)
			"--quality": _quality = float(v)
			"--play": _play = true
			"--list": listing = true
			"--draw": draw = int(v)
			"--out": out = v
			"--exp": ToolExperiments.apply(v)
	var moments: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var n := 0
	var offered := 0
	var offered_to_man := 0
	var share_sum := 0.0
	var pick_acts := {}
	var pick_dir := {"forward": 0, "square": 0, "back": 0}
	var pro_dir := {"forward": 0, "square": 0, "back": 0}
	# Pro forward, pick back, and the reverse.
	var parted := {"he forward, the pick back": 0, "he back, the pick forward": 0}
	var by_third := {}
	# success band -> [n, arrived]
	var calib := {}
	var drawn: Array = []
	for k in moments.size():
		if k % every != offset:
			continue
		if n >= limit:
			break
		var mo: Dictionary = moments[k]
		var r := _ask(mo)
		if r.is_empty():
			continue
		n += 1
		var third := "own third" if float(mo["ball"]["x"]) < -17.5 else "middle" if float(mo["ball"]["x"]) < 17.5 else "final third"
		if not by_third.has(third):
			by_third[third] = [0, 0, 0.0]
		by_third[third][0] += 1
		if r["offered"]:
			offered += 1
			by_third[third][1] += 1
			share_sum += r["share"]
			by_third[third][2] += r["share"]
			var band := clampi(int(r["success"] * 5.0), 0, 4)
			if not calib.has(band):
				calib[band] = [0, 0]
			calib[band][0] += 1
			calib[band][1] += 1 if mo["first_ours"] else 0
		if r["to_man"]:
			offered_to_man += 1
		pick_acts[r["pick_act"]] = int(pick_acts.get(r["pick_act"], 0)) + 1
		pick_dir[r["pick_dir"]] += 1
		pro_dir[r["pro_dir"]] += 1
		if r["pro_dir"] == "forward" and r["pick_dir"] == "back":
			parted["he forward, the pick back"] += 1
		if r["pro_dir"] == "back" and r["pick_dir"] == "forward":
			parted["he back, the pick forward"] += 1
		if rows_out and _play and not _how["theirs"].is_empty() and _how["theirs"][-1].has("t") and not _how["theirs"][-1].has("printed"):
			_how["theirs"][-1]["printed"] = true
			print("LOST " + JSON.stringify(_how["theirs"][-1]))
		if rows_out:
			print("ROW " + JSON.stringify({"match": mo["match"], "t": mo["t"], "third": third, "kind": mo["kind"],
				"height": mo["height"], "offered": r["offered"], "to_man": r["to_man"], "success": r["success"],
				"share": r["share"], "arrived": mo["first_ours"], "pick_act": r["pick_act"], "pick_dir": r["pick_dir"],
				"pro_dir": r["pro_dir"], "parts": r["parts"], "dist": snappedf(r["dist"], 0.1),
				"played": r["played"], "lane_gap": r.get("lane_gap", 99.0), "lane_along": r.get("lane_along", -1.0),
				"real_lane_gap": mo.get("lane_gap", 99.0)}))
		if listing:
			print("%s t %7.1f  %-6s %-5s %s -> pick %s %s  (his offered %s, success %.2f, share %.2f)" % [
				mo["match"], mo["t"], mo["kind"], mo["height"], r["pro_dir"], r["pick_act"], r["pick_dir"],
				r["offered"], r["success"], r["share"]])
		if drawn.size() < draw and not r["offered"] or (drawn.size() < draw and r["pick_dir"] != r["pro_dir"]):
			drawn.append(r)
	print("Real moments in the engine: %d (of %d in the file), quality %.2f" % [n, moments.size(), _quality])
	print("\n== Is his ball on the list?")
	print("  offered as he struck it (to the same man, ground or air, ending within %.0f m): %.0f%%" % [SAME_POINT, 100.0 * offered / n])
	print("  a ball of any kind to the same man: %.0f%%" % (100.0 * offered_to_man / n))
	for t in ["own third", "middle", "final third"]:
		if by_third.has(t):
			var b: Array = by_third[t]
			print("    %-12s %4d moments, offered %3.0f%%, the engine's share for it when offered %.2f" % [
				t, b[0], 100.0 * b[1] / b[0], b[2] / maxf(b[1], 1.0)])
	print("  the engine's share for his ball, when offered: %.2f" % (share_sum / maxf(offered, 1)))
	print("\n== The engine's price for his ball, against whether it arrived")
	for band in 5:
		if calib.has(band):
			print("  priced %.1f-%.1f: %4d balls, %3.0f%% arrived" % [band / 5.0, (band + 1) / 5.0, calib[band][0], 100.0 * calib[band][1] / calib[band][0]])
	print("\n== What the engine picks")
	var acts := pick_acts.keys()
	acts.sort_custom(func(a, b): return pick_acts[a] > pick_acts[b])
	print("  " + ", ".join(acts.map(func(a): return "%s %.0f%%" % [a, 100.0 * pick_acts[a] / n])))
	print("  direction of the pick: forward %.0f%%, square %.0f%%, back %.0f%%; his: forward %.0f%%, square %.0f%%, back %.0f%%" % [
		100.0 * pick_dir["forward"] / n, 100.0 * pick_dir["square"] / n, 100.0 * pick_dir["back"] / n,
		100.0 * pro_dir["forward"] / n, 100.0 * pro_dir["square"] / n, 100.0 * pro_dir["back"] / n])
	print("  he went forward and the pick back: %.0f%%; he went back and the pick forward: %.0f%%" % [
		100.0 * parted["he forward, the pick back"] / n, 100.0 * parted["he back, the pick forward"] / n])
	if draw > 0:
		_draw(drawn, out)
	quit()


## The moment in the engine, asked once. Empty when it cannot be placed.
func _ask(mo: Dictionary) -> Dictionary:
	var sc := SimScenario.new()
	sc.name = "real"
	var ids := {}
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		ids.merge(_place(s, ctx, mo))
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.trace = false
	opts.events = false
	opts.home_quality = _quality
	opts.away_quality = _quality
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	if not ids.has(mo["passer"]):
		return {}
	var passer := ctx.players[int(ids[mo["passer"]])]
	var dir := ctx.pitch.attack_dir(passer.team)
	var from := ctx.ball.pos
	SimDecision._generate(ctx, passer)
	if SimDecision.candidates.is_empty():
		return {}
	var picked := SimDecision._softmax_pick(ctx, passer)
	var total := 0.0
	for w in SimDecision._weights:
		total += w
	var end := _engine_point(mo["end"], dir)
	var to_id := -1
	var who: String = mo["recipient"] if mo["recipient"] != "" else mo["first_to_it"]
	if who != "" and ids.has(who) and ctx.players[int(ids[who])].team == passer.team:
		to_id = int(ids[who])
	var high: bool = mo["height"] == "high"
	var best_i := -1
	var to_man := false
	for i in SimDecision.candidates.size():
		var c: Dictionary = SimDecision.candidates[i]
		var a := int(c["action"])
		if not [SimDecision.Action.GROUND_PASS, SimDecision.Action.THROUGH_BALL, SimDecision.Action.LOFTED_PASS,
				SimDecision.Action.CROSS].has(a):
			continue
		var t := int(c.get("target", -1))
		if to_id >= 0 and t == to_id:
			to_man = true
		var air := a == SimDecision.Action.LOFTED_PASS or a == SimDecision.Action.CROSS
		if air != high:
			continue
		var point: Vector3 = c.get("point", Vector3.INF)
		var near := SimConsts.horizontal_length(point - end) <= SAME_POINT
		if (to_id >= 0 and t == to_id) or (to_id < 0 and near):
			if best_i < 0 or SimDecision._weights[i] > SimDecision._weights[best_i]:
				best_i = i
	var pick_end: Vector3 = picked.get("point", picked.get("end", from))
	var parts := []
	if best_i >= 0 and SimDecision.cand_parts.size() >= (best_i + 1) * SimDecision.PARTS:
		for j in SimDecision.PARTS:
			parts.append(snappedf(SimDecision.cand_parts[best_i * SimDecision.PARTS + j], 0.001))
	var out := {
		"offered": best_i >= 0,
		"played": "",
		"parts": parts,
		"dist": SimConsts.horizontal_length(end - from),
		"to_man": to_man,
		"success": float(SimDecision.candidates[best_i]["success"]) if best_i >= 0 else 0.0,
		"share": SimDecision._weights[best_i] / total if best_i >= 0 and total > 0.0 else 0.0,
		"pick_act": SimDecision.Action.keys()[int(picked["action"])].to_lower(),
		"pick_dir": _dir_of((pick_end.x - from.x) * dir),
		"pro_dir": _dir_of((end.x - from.x) * dir),
		"ctx": ctx, "from": from, "end": end, "pick_end": pick_end, "dir": dir, "match": m,
	}
	# Played last: the match ticking on overwrites the lists read above.
	if _play and best_i >= 0:
		var real_at := {}
		for man in mo["men"]:
			if ids.has(man["id"]) and man.has("sx"):
				real_at[int(ids[man["id"]])] = Vector3(float(man["sx"]) * dir, 0.0, float(man["sz"]) * dir)
		_lane_gap = 99.0
		out["played"] = _play_it(m, passer, SimDecision.candidates[best_i].duplicate(), real_at)
		out["lane_gap"] = _lane_gap
		out["lane_along"] = _lane_along
	return out


## The candidate struck from the moment as it stands, and the match played on
## until somebody other than the passer touches the ball: "ours", "theirs",
## or "out" (or "none" after five seconds).
func _play_it(m: SimMatch, passer: SimPlayer, c: Dictionary, real_at := {}) -> String:
	var ctx := m.ctx
	SimExecution.execute(ctx, passer, c, SimDecision._uncontrolled)
	var limit := ctx.tick_index + int(5.0 / SimConsts.DT)
	var struck := -1
	var aim: Vector3 = c.get("point", Vector3.INF)
	var target := int(c.get("target", -1))
	var passer_at := ctx.ball.pos
	var at_strike := {}
	var strike_from := Vector3.ZERO
	while not m.finished and ctx.tick_index < limit:
		m.tick()
		if struck < 0 and ctx.ball.last_touch_player == passer.id and ctx.ball.vel.length() > 3.0:
			struck = ctx.tick_index
			at_strike.clear()
			for q in ctx.players:
				at_strike[q.id] = [q.pos, q.vel]
			strike_from = ctx.ball.pos
			_lane_gap = 99.0
			var line := SimConsts.horizontal(aim - strike_from)
			for q in ctx.players:
				if q.team == passer.team or not q.on_pitch or line.length() < 1.0:
					continue
				var along := SimConsts.horizontal(q.pos - strike_from).dot(line.normalized())
				if along > 0.1 * line.length() and along < 0.95 * line.length() \
						and _off_line(q.pos, strike_from, aim) < _lane_gap:
					_lane_gap = _off_line(q.pos, strike_from, aim)
					_lane_along = along
		if not ctx.in_play:
			return "out"
		var t := ctx.ball.last_touch_player
		if t >= 0 and t != passer.id and struck >= 0:
			var who := ctx.players[t]
			var tag := "ours" if who.team == passer.team else "theirs"
			# How it was lost: when, by what touch, how high, and where
			# against the aim and the man it was for.
			_how[tag].append({"t": (ctx.tick_index - struck) * SimConsts.DT,
				"flight": float(c.get("flight", 0.0)), "kind": SimTelemetry.touch_name(ctx.ball.last_touch_kind),
				"h": ctx.ball.pos.y, "from_aim": SimConsts.horizontal_length(ctx.ball.pos - aim),
				"from_passer": SimConsts.horizontal_length(ctx.ball.pos - passer_at),
				"aim_dist": SimConsts.horizontal_length(aim - passer_at), "role": SimRole.name_of(who.role),
				"off_line": _off_line(at_strike.get(t, [who.pos])[0], strike_from, aim),
				"real_off_line": _off_line(real_at[t], strike_from, aim) if real_at.has(t) else -1.0,
				"closing": _closing(at_strike.get(t, [who.pos, Vector3.ZERO]), strike_from, aim),
				"reaction": who.reaction,
				"target_off": ctx.players[target].dist_to(ctx.ball.pos) if target >= 0 else -1.0,
				"air": int(c["action"]) == SimDecision.Action.LOFTED_PASS})
			return tag
	return "none"


## How far a man stood off the line from `a` to `b`, and how fast he was
## moving toward it.
static func _off_line(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := SimConsts.horizontal(b - a)
	if ab.length() < 1e-3:
		return SimConsts.horizontal_length(p - a)
	var u := ab.normalized()
	var r := SimConsts.horizontal(p - a)
	return (r - u * r.dot(u)).length()


static func _closing(pv: Array, a: Vector3, b: Vector3) -> float:
	var ab := SimConsts.horizontal(b - a)
	if ab.length() < 1e-3 or pv.size() < 2:
		return 0.0
	var u := ab.normalized()
	var r := SimConsts.horizontal(pv[0] - a)
	var lat := r - u * r.dot(u)
	if lat.length() < 1e-3:
		return 0.0
	return -SimConsts.horizontal(pv[1]).dot(lat.normalized())


static func _dir_of(dx: float) -> String:
	return "forward" if dx > FORWARD else "back" if dx < -FORWARD else "square"


## A moment's point in the engine's frame: ours attack +x in the moment, and
## the home side attacks whichever way the engine says.
static func _engine_point(p: Dictionary, dir: float) -> Vector3:
	return Vector3(float(p["x"]) * dir, 0.0, float(p["z"]) * dir)


## Puts the moment's men on the engine's: each side's by role, paired across
## the pitch, keepers first; a role the engine side has run out of takes the
## nearest it has left. Returns the real id -> engine id.
func _place(s: SimScenario, ctx: SimContext, mo: Dictionary) -> Dictionary:
	var ids := {}
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var men: Array = mo["men"]
	var passer_real: Dictionary = {}
	for man in men:
		if man["id"] == mo["passer"]:
			passer_real = man
	for side in [true, false]:
		var t := team if side else SimConsts.other_team(team)
		var free: Array = []
		for pid in ctx.team_players[t]:
			if ctx.players[pid].on_pitch:
				free.append(ctx.players[pid])
		var real := men.filter(func(x): return x["ours"] == side)
		# Keepers, then by role, then whoever is left; within a role across the pitch.
		real.sort_custom(func(a, b): return a["z"] < b["z"])
		for pass_i in 3:
			for man in real:
				if ids.has(man["id"]):
					continue
				var want: String = "GK" if man["role"] == "GK" else man["role"]
				var best: SimPlayer = null
				for p: SimPlayer in free:
					var name := "GK" if p.is_keeper else SimRole.name_of(p.role)
					var ok := (pass_i == 0 and want == "GK" and p.is_keeper) \
						or (pass_i == 1 and want != "GK" and name == want) \
						or (pass_i == 2 and not p.is_keeper and want != "GK")
					if ok:
						best = p
						break
				if best != null:
					ids[man["id"]] = best.id
					free.erase(best)
	if not ids.has(mo["passer"]):
		return ids
	var holder := ctx.players[int(ids[mo["passer"]])]
	var ball := _engine_point(mo["ball"], dir)
	s.settle(ctx, ball, holder)
	for man in men:
		if not ids.has(man["id"]):
			continue
		var p := ctx.players[int(ids[man["id"]])]
		p.pos = Vector3(float(man["x"]) * dir, 0.0, float(man["z"]) * dir)
		p.vel = Vector3(float(man["vx"]) * dir, 0.0, float(man["vz"]) * dir)
		var face := SimConsts.horizontal(p.vel)
		if face.length() < 1.0:
			face = SimConsts.horizontal(ball - p.pos) if p != holder else SimConsts.horizontal(ctx.pitch.target_goal(p.team) - p.pos)
		if face.length() > 1e-3:
			p.facing = atan2(face.z, face.x)
	# The ball at his feet, a stride's reach ahead of him the way he faces.
	var heading := Vector3(cos(holder.facing), 0.0, sin(holder.facing))
	ctx.ball.reset(Vector3(holder.pos.x, SimConsts.BALL_RADIUS, holder.pos.z) + heading * 0.4)
	ctx.ball.vel = holder.vel
	ctx.ball.last_touch_player = holder.id
	ctx.ball.last_touch_team = holder.team
	ctx.shape_ball = ctx.ball.ground_pos()
	ctx.update_possession()
	SimPerception.look_round(ctx)
	return ids


func _draw(rows: Array, out: String) -> void:
	if rows.is_empty():
		return
	var frames: Array = []
	for r in rows:
		var f := ToolBoard.snapshot(r["ctx"], -1)
		f["no_trail"] = true
		f["dir"] = float(r["dir"])
		frames.append(f)
	var px := ToolBoard.px
	var pw := int(ToolBoard.view_half.x * 2.0 * px)
	var ph := int(ToolBoard.view_half.y * 2.0 * px)
	var cols := ToolBoard.COLS
	var img := Image.create(cols * (pw + 8), int(ceil(float(rows.size()) / cols)) * (ph + 8), false, Image.FORMAT_RGB8)
	img.fill(Color(0.1, 0.1, 0.1))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var ctx: SimContext = r["ctx"]
		var ox := (i % cols) * (pw + 8) + 4
		var oy := (i / cols) * (ph + 8) + 4
		ToolBoard._draw_frame(ctx, img, frames, i, ox, oy, pw, ph)
		var dir := float(r["dir"])
		var a := ToolBoard._to_px(ctx, r["from"], dir, ox, oy)
		ToolBoard._line(img, a, ToolBoard._to_px(ctx, r["end"], dir, ox, oy), Color.YELLOW)
		ToolBoard._line(img, a, ToolBoard._to_px(ctx, r["pick_end"], dir, ox, oy), Color.WHITE)
	img.save_png(out)
	print("drew %d moments: %s" % [rows.size(), out])
