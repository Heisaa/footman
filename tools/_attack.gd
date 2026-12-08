extends SceneTree
## The final third, set: attacking situations run until a shot, a loss or the
## clock, many trials each. Scored on what a good attack is judged on --
## not whether a shot came, but whether it came at the moment:
##
## - how it ended: goal, saved, missed, blocked, lost, a restart to us
##   (`ours`: a foul on us, a corner, a throw), nothing; and how a move with
##   no shot ended (`no shot`): a pass cut out, the ball taken on the ball,
##   the ball out to them, a restart to us;
## - the chance taken: the engine's own price of the shot struck (`success` on
##   the SHOOT candidate, a goal probability), against the best shot it had
##   been offered in the move -- `let go` is a move that ended without a shot
##   after one priced at `LET_GO` or more was on, `late` a shot taken at under
##   `LATE` of the best one seen;
## - the keeper at the strike: metres off his line, and whether he was already
##   committed (diving) when the ball was struck, and when his dive began;
## - how far out the shots were struck from: the mean, and how many from `FAR`
##   or further;
## - a man in behind: a touch of ours, before any shot, by a man deeper than
##   every outfield player of theirs (onside, or the touch is a free kick).
##
##   godot --headless --script res://tools/_attack.gd -- [--rows 2v1,3v2,...|all] [--trials 40]
##       [--att 1.0] [--def 0.6] [--exp Class.var=v,...] [--trace N --row NAME]
##       [--set dribbling=0.3,...]: those attributes of ours, after `--att`;
##       [--def-set tackling=0.3,...]: theirs, after `--def`
##       [--def-marking M]: their plan's marking (`SimTactics.marking`)
##       [--list]: each trial's end; [--draw N]: trial N of each row as a contact sheet (`tools/board.gd`)
##       With SQUARE=1 in the environment, one `SQ {json}` line a trial with a
##       square ball into the box: the shot it bought as priced (before
##       `SQUARE_CONVERT`), the pass's success, whether its man shot, and the end.
##       [--balls 0.6-0.8]: every through ball of ours priced in that band, who
##       touched it first and where -- on its road, at its point -- and where he
##       stood when it was struck

const LET_GO := 0.25
const LATE := 0.6
## A shot from this far out or further is counted as a long one (`far`).
const FAR := 22.0
## Lines of each traced decision printed.
const TRACE_LINES := 16
const ROWS := ["2v1", "3v2", "4v3", "1v1-clear", "1v1-chased", "shot-edge", "pocket", "through-ball", "cross-pullback", "block"]

var _att := 1.0
var _def := 0.6
var _trace := -1
var _draw := -1
## `--set first_touch=0.4,...`: those attributes of ours, after `--att`.
var _sets := {}
## `--def-set tackling=0.3,...`: those attributes of theirs, after `--def`.
var _def_sets := {}
## Long carries of ours (`> 6 m`): [priced success, kept].
var _lc := []
## Carries priced on their shot: [the shot priced, the best shot once it lands, the carry's success].
var _cs := []
var _list := false
## Over a row: challenges of theirs on a man of ours before any shot, by where
## they came from (`front`, `side`, `behind` of his heading): won and the next
## touch theirs, won and the next touch ours, won and nobody touched it again,
## lost, lost with a foul.
var _duels := {}
## `--takes`: carries of ours with a man of theirs near, over every row:
## [the carry price's chance he takes it in the touch's time
## (`SimDuel.take_chance`), how it went: "won" a challenge of his won,
## "foul" lost and fouled, "kept" neither inside the time].
var _takes := []
var _takes_on := false
var _def_marking := -1.0
## `--balls`: the band of through-ball prices to print one by one; empty, none.
var _balls := PackedFloat32Array()
## `--balls`: each opponent's priced race for the through ball being wound up,
## by passer id (`_race`).
var _priced := {}
## `--balls`: the ball's flight since the strike, a position a tick, and the
## touch that ended it.
var _flight: Array = []
## And every man of theirs over the same ticks: [id -> [pos, speed, errand]].
var _theirs: Array = []
var _touch_kind := -1
## Over a row: why each man was refused a run in behind (`BEHIND_WHY`), and
## the ticks with a man of ours on one, of all ticks.
var _why := PackedInt64Array()
var _run_ticks := 0
## Off-ball choices of ours with the run in behind on the list: [count, its
## weight share, its score over holding, the kind that won] by role.
var _listed := {}
## Over a row: the through ball's gates (`SimDecisionTally.BEHIND_GATES`), and
## the same for decisions made while a man of ours was on a run in behind.
var _gates := PackedInt64Array()
var _gates_run := PackedInt64Array()
## Decisions of ours with a through ball on the list: [count, its success, its
## weight] and what was played instead, by action name.
var _thr := [0, 0.0, 0.0]
var _thr_won := {}
var _ticks := 0
var _pending: SimPlayer = null
## Every shot of the run by how far out it was struck: [n, priced, goals,
## then the price's parts summed -- on, beat, through the bodies -- and the
## act's: unblocked, on target of those, goals of those].
const BANDS := [12.0, 16.0, 20.0, 24.0, 28.0]
var _by_range := {}
## Every pass of ours, through balls apart and by how the receiver meets them
## (`_through_kind`): [said, arrived, space, lane, struck].
var _passes := {"through": [], "other": []}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var rows: Array = ROWS
	var trials := 40
	var trace_row := ""
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--rows":
				if v != "all":
					rows = Array(v.split(","))
			"--trials": trials = int(v)
			"--att": _att = float(v)
			"--set":
				for kv in v.split(","):
					var pair: PackedStringArray = kv.split("=")
					_sets[pair[0]] = float(pair[1])
			"--def-set":
				for kv in v.split(","):
					var pair: PackedStringArray = kv.split("=")
					_def_sets[pair[0]] = float(pair[1])
			"--def": _def = float(v)
			"--def-marking": _def_marking = float(v)
			"--exp": ToolExperiments.apply(v)
			"--trace": _trace = int(v)
			"--draw": _draw = int(v)
			"--list": _list = true
			"--takes":
				_takes_on = true
				SimCarryOptions.debug_parts = true
			"--balls":
				var lh := v.split("-")
				_balls = PackedFloat32Array([float(lh[0]), float(lh[1])])
			"--row": trace_row = v
	if trace_row != "":
		rows = [trace_row]
	SimShotOptions.keep_parts = true
	SimOffBall.choice_probe = func(_ctx: SimContext, p: SimPlayer, scores: PackedFloat32Array,
			weights: PackedFloat32Array, kind: int) -> void:
		if p.team != SimConsts.TEAM_HOME or is_inf(scores[SimOffBall.BEHIND]):
			return
		var total := 0.0
		for w in weights:
			total += w
		var role: String = SimRole.NAMES[p.role]
		var acc: Dictionary = _listed.get(role, {"n": 0, "share": 0.0, "behind": 0.0, "none": 0.0, "box": 0.0, "box_n": 0, "won": {}})
		acc["n"] += 1
		acc["share"] += weights[SimOffBall.BEHIND] / maxf(total, 1e-9)
		acc["behind"] += scores[SimOffBall.BEHIND]
		acc["none"] += scores[SimOffBall.NONE]
		if not is_inf(scores[SimOffBall.BOX]):
			acc["box"] += scores[SimOffBall.BOX]
			acc["box_n"] += 1
		var kn: String = SimOffBall.KIND_NAMES[kind]
		acc["won"][kn] = int(acc["won"].get(kn, 0)) + 1
		_listed[role] = acc
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _pending = p
	print("attack, %d trials, ours %.2f v theirs %.2f" % [trials, _att, _def])
	print("  row             goal saved missed block  lost  ours  none | shots priced scored best  let-go late |  dist  far | keeper off-line  committed  dive-strike")
	var tot := {"goal": 0, "n": 0}
	for r in rows:
		var res := _row(String(r), trials)
		tot["goal"] += res["goal"]
		tot["n"] += trials
	print("  all: goals %.0f%%" % [100.0 * tot["goal"] / maxf(tot["n"], 1)])
	_report_passes()
	print("  by range, every row:   shots  priced  scored | said: bodies  on  beat | did: bodies  on  beat")
	for b in BANDS.size() + 1:
		if not _by_range.has(b):
			continue
		var r: Array = _by_range[b]
		var lo: String = "0" if b == 0 else str(int(BANDS[b - 1]))
		var hi: String = "+" if b == BANDS.size() else "-%d" % int(BANDS[b])
		var np := maxf(r[9], 1)
		print("    %5s m             %5d   %.2f    %.2f  |        %.2f  %.2f  %.2f |       %.2f  %.2f  %.2f" % [lo + hi, r[0], r[1] / r[0], r[2] / r[0],
			r[5] / np, r[3] / np, r[4] / np,
			float(r[6]) / r[0], float(r[7]) / maxf(r[6], 1), float(r[8]) / maxf(r[7], 1)])
	if _takes_on:
		_report_takes()
	quit()


## The carry price's man on the carrier against what he did inside the touch.
func _report_takes() -> void:
	const EDGES := [0.02, 0.05, 0.1, 0.2, 0.35, 1.01]
	print("  carries with a man near, every row: priced take | n  priced  won  fouled")
	var lo := 0.0
	for hi in EDGES:
		var n := 0
		var said := 0.0
		var won := 0
		var foul := 0
		for x in _takes:
			if x[0] >= lo and x[0] < hi:
				n += 1
				said += x[0]
				won += 1 if x[1] == "won" else 0
				foul += 1 if x[1] == "foul" else 0
		if n > 0:
			print("    %.2f-%.2f                                 %5d  %.3f  %.3f  %.3f" % [lo, minf(hi, 1.0), n, said / n,
				float(won) / n, float(foul) / n])
		lo = hi


static func make(name: String) -> SimScenario:
	if name == "4v3":
		return _four_v_three()
	if name == "block":
		return _block()
	return SimScenarios.by_name(name)


## Four of ours against three and the keeper, from thirty metres: a carrier in
## the middle, a man either side, one in the hole; their back three flat.
static func _four_v_three() -> SimScenario:
	var sc := SimScenario.new()
	sc.name = "4v3"
	sc.seconds = 9.0
	sc.attacking_team = SimConsts.TEAM_HOME
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var at := Vector3((ctx.pitch.half_length - 30.0) * dir, 0.0, 0.0)
		var ours := (SimScenarios._of_role(ctx, team, SimRole.AM) + SimScenarios._of_role(ctx, team, SimRole.CM)
			+ SimScenarios._of_role(ctx, team, SimRole.ST) + SimScenarios._of_role(ctx, team, SimRole.WIDE)).slice(0, 4)
		s.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), ours[0])
		ours[0].pos = at
		var spots := [Vector3(dir * 4.0, 0.0, -12.0), Vector3(dir * 4.0, 0.0, 12.0), Vector3(dir * 9.0, 0.0, 2.0)]
		for i in range(1, ours.size()):
			var p: SimPlayer = ours[i]
			p.pos = at + spots[i - 1]
			p.vel = Vector3(dir * 3.0, 0.0, 0.0)
			SimScenarios._face(p, ctx.pitch.target_goal(team))
		SimScenarios._face(ours[0], ctx.pitch.target_goal(team))
		var opp := SimConsts.other_team(team)
		var backs := (SimScenarios._of_role(ctx, opp, SimRole.CB) + SimScenarios._of_role(ctx, opp, SimRole.FB)).slice(0, 3)
		for i in backs.size():
			var q: SimPlayer = backs[i]
			q.pos = at + Vector3(dir * 13.0, 0.0, -8.0 + 8.0 * float(i))
			SimScenarios._face(q, at)
		SimScenarios._only(ctx, ours + backs)
		ctx.update_possession()
	return sc


## Six of ours against a settled back four and two holding midfielders, the
## ball with a midfielder 35 m out: a striker on the line, a man between the
## lines, the wide men high and wide, a second midfielder behind the ball.
## Nobody is running. What a patient side does with it is the question:
## does a man get in behind, does a shot come.
static func _block() -> SimScenario:
	var sc := SimScenario.new()
	sc.name = "block"
	sc.seconds = 12.0
	sc.attacking_team = SimConsts.TEAM_HOME
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var gx := ctx.pitch.target_goal(team).x
		var at := func(out: float, z: float) -> Vector3: return Vector3(gx - dir * out, 0.0, z)
		var cms := SimScenarios._of_role(ctx, team, SimRole.CM) + SimScenarios._of_role(ctx, team, SimRole.DM)
		var carrier: SimPlayer = cms[0]
		var ours := [carrier, cms[1], SimScenarios._of_role(ctx, team, SimRole.ST)[0]]
		var am := SimScenarios._of_role(ctx, team, SimRole.AM)
		ours.append(am[0] if not am.is_empty() else cms[2])
		ours += SimScenarios._of_role(ctx, team, SimRole.WIDE).slice(0, 2)
		var spots := [at.call(35.0, 0.0), at.call(38.0, 12.0), at.call(19.0, 2.0), at.call(27.0, -5.0),
			at.call(22.0, -24.0), at.call(22.0, 24.0)]
		s.settle(ctx, spots[0] + Vector3(dir * 0.6, 0.0, 0.0), carrier)
		for i in ours.size():
			var p: SimPlayer = ours[i]
			p.pos = spots[i]
			p.vel = Vector3.ZERO
			SimScenarios._face(p, ctx.pitch.target_goal(team))
		var opp := SimConsts.other_team(team)
		var backs := SimScenarios._of_role(ctx, opp, SimRole.CB).slice(0, 2) + SimScenarios._of_role(ctx, opp, SimRole.FB).slice(0, 2)
		var mids := (SimScenarios._of_role(ctx, opp, SimRole.DM) + SimScenarios._of_role(ctx, opp, SimRole.CM)).slice(0, 2)
		var theirs := backs + mids
		var their_spots := [at.call(18.0, -5.0), at.call(18.0, 5.0), at.call(18.5, -16.0), at.call(18.5, 16.0),
			at.call(28.0, -6.0), at.call(28.0, 6.0)]
		for i in theirs.size():
			var q: SimPlayer = theirs[i]
			q.pos = their_spots[i]
			q.vel = Vector3.ZERO
			SimScenarios._face(q, spots[0])
		SimScenarios._only(ctx, ours + theirs)
		ctx.update_possession()
	return sc


func _row(name: String, trials: int) -> Dictionary:
	var ends := {"goal": 0, "saved": 0, "missed": 0, "blocked": 0, "lost": 0, "ours": 0, "none": 0}
	var shots := 0
	var taken_sum := 0.0
	var best_sum := 0.0
	var let_go := 0
	var late := 0
	var k_off := 0.0
	var k_committed := 0
	var k_dive_sum := 0.0
	var k_dive_n := 0
	var dist_sum := 0.0
	var far := 0
	var behind := 0
	var behind_shot := 0
	_why.resize(SimOffBallTally.BEHIND_WHY.size())
	_why.fill(0)
	_gates.resize(SimDecisionTally.BEHIND_GATES.size())
	_gates.fill(0)
	_gates_run.resize(SimDecisionTally.BEHIND_GATES.size())
	_gates_run.fill(0)
	_run_ticks = 0
	_ticks = 0
	var lost_by := {}
	_duels.clear()
	for t in trials:
		var r := _trial(name, t)
		ends[r["end"]] += 1
		if r.has("lost_by"):
			lost_by[r["lost_by"]] = int(lost_by.get(r["lost_by"], 0)) + 1
		behind += 1 if r.has("behind") else 0
		if _list:
			print("    t%d %s%s%s" % [t, r["end"], " shot %.0f m" % r["dist"] if r["shot"] else "",
				" behind at %.1f s" % r["behind"] if r.has("behind") else ""])
		behind_shot += 1 if r.has("behind") and r["shot"] else 0
		if r["shot"]:
			var band := BANDS.size()
			for b in BANDS.size():
				if r["dist"] < BANDS[b]:
					band = b
					break
			var acc: Array = _by_range.get(band, [0, 0.0, 0.0, 0.0, 0.0, 0.0, 0, 0, 0, 0])
			acc[0] += 1
			acc[1] += r["taken"]
			acc[2] += 1.0 if r["end"] == "goal" else 0.0
			var pp: Dictionary = r.get("parts", {})
			if not pp.is_empty():
				acc[9] += 1
				acc[3] += pp["on"]
				acc[4] += pp["beat"]
				acc[5] += pp["lunge"] * pp["corridor"]
			var through: bool = r["end"] != "blocked" and r["end"] != "lost"
			var on: bool = through and r["end"] != "missed"
			acc[6] += 1 if through else 0
			acc[7] += 1 if on else 0
			acc[8] += 1 if r["end"] == "goal" else 0
			_by_range[band] = acc
			shots += 1
			taken_sum += r["taken"]
			best_sum += r["best"]
			if r["taken"] < LATE * r["best"]:
				late += 1
			k_off += r["k_off"]
			dist_sum += r["dist"]
			far += 1 if r["dist"] >= FAR else 0
			k_committed += 1 if r["k_committed"] else 0
			if r.has("k_dive"):
				k_dive_sum += r["k_dive"]
				k_dive_n += 1
		elif r["best"] >= LET_GO:
			let_go += 1
	var pct := func(k: String) -> String: return "%4.0f%%" % (100.0 * ends[k] / trials)
	print("  %-14s %s %s %s %s %s %s %s | %4d   %.2f  %.2f  %.2f  %3d  %3d  | %4.1f m %3d |   %.1f m      %3d%%     %+.2f s" % [name,
		pct.call("goal"), pct.call("saved"), pct.call("missed"), pct.call("blocked"), pct.call("lost"), pct.call("ours"), pct.call("none"),
		shots, taken_sum / maxf(shots, 1), float(ends["goal"]) / maxf(shots, 1), best_sum / maxf(shots, 1), let_go, late,
		dist_sum / maxf(shots, 1), far,
		k_off / maxf(shots, 1), int(100.0 * k_committed / maxf(shots, 1)), k_dive_sum / maxf(k_dive_n, 1)])
	if not lost_by.is_empty():
		var keys := lost_by.keys()
		keys.sort_custom(func(x, y): return lost_by[x] > lost_by[y])
		print("  %-14s   no shot: %s" % ["", ", ".join(keys.map(func(k): return "%s %d" % [k, lost_by[k]]))])
	for at in ["front", "side", "behind"]:
		if _duels.has(at):
			var d: Dictionary = _duels[at]
			print("  %-14s   their challenges from %s: won %d (ball to them %d, back to us %d, nobody %d), lost %d, fouls %d" % ["",
				at, d["them"] + d["us"] + d["loose"], d["them"], d["us"], d["loose"], d["lost"], d["foul"]])
	if _duels.has("other fouls"):
		print("  %-14s   their fouls outside a challenge: %d" % ["", _duels["other fouls"]])
	if not _cs.is_empty():
		var a := 0.0
		var b := 0.0
		var c := 0.0
		var pd := {"on": 0.0, "beat": 0.0, "lunge": 0.0, "sigma": 0.0}
		var pn := {"on": 0.0, "beat": 0.0, "lunge": 0.0, "sigma": 0.0}
		for x in _cs:
			a += float(x[0])
			b += float(x[1])
			c += float(x[3])
			for k in pd:
				pd[k] += float(x[4].get(k, 0.0))
				pn[k] += float(x[5].get(k, 0.0))
		var n := float(_cs.size())
		print("  %-14s   carries toward a shot %d: the shot priced %.3f, priced on landing %.3f, his best on landing %.3f" % ["", _cs.size(), a / n, c / n, b / n])
		print("  %-14s     middle aim, decision v landing: on %.2f v %.2f, beat %.2f v %.2f, lunge %.2f v %.2f, sigma %.3f v %.3f" % ["",
			pd["on"] / n, pn["on"] / n, pd["beat"] / n, pn["beat"] / n, pd["lunge"] / n, pn["lunge"] / n, pd["sigma"] / n, pn["sigma"] / n])
		_cs.clear()
	if not _lc.is_empty():
		var said := 0.0
		var kept := 0.0
		for x in _lc:
			said += float(x[0])
			kept += 1.0 if x[1] else 0.0
		print("  %-14s   long carries %d: priced to keep %.2f, kept %.2f" % ["", _lc.size(), said / _lc.size(), kept / _lc.size()])
		_lc.clear()
	if behind > 0 or name == "block":
		print("  %-14s   a man in behind in %d of %d trials, %d of them ending in a shot; a man of ours on a run in behind %.0f%% of ticks" % [
			"", behind, trials, behind_shot, 100.0 * _run_ticks / maxf(_ticks, 1)])
		for role in _listed:
			var a: Dictionary = _listed[role]
			print("  %-14s   %s: run in behind listed %d times, weight %.0f%%, scored %.4f against holding %.4f and the box run %.4f (%d listed); chosen: %s" % [
				"", role, a["n"], 100.0 * a["share"] / a["n"], a["behind"] / a["n"], a["none"] / a["n"],
				a["box"] / maxf(a["box_n"], 1), a["box_n"], str(a["won"])])
		_listed.clear()
		if _thr[0] > 0:
			print("  %-14s   a through ball on the list at %d decisions, its success %.2f, its weight %.0f%%; played: %s" % [
				"", _thr[0], _thr[1] / _thr[0], 100.0 * _thr[2] / _thr[0], str(_thr_won)])
		_thr = [0, 0.0, 0.0]
		_thr_won = {}
		var g := "  %-14s   the through ball's gates (while a man was running in behind):" % ""
		for i in _gates.size():
			g += "  %s %d (%d)" % [SimDecisionTally.BEHIND_GATES[i], _gates[i], _gates_run[i]]
		print(g)
		var why := "  %-14s   runs in behind refused:" % ""
		for i in _why.size():
			why += "  %s %d" % [SimOffBallTally.BEHIND_WHY[i], _why[i]]
		print(why)
	return ends


func _trial(name: String, t: int) -> Dictionary:
	var sc := make(name)
	var opts := SimRunner.Options.new()
	opts.seed_value = 5001 + t
	opts.home_quality = _att
	opts.away_quality = _def
	opts.scenario = sc
	if t == _trace:
		SimDebug.enabled = true
		SimDebug.reset()
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var team := sc.attacking_team
	var keeper := SimScenarios._keeper_of(ctx, SimConsts.other_team(team))
	# One attribute of ours moved, everything else as `--att` drew it.
	for p in ctx.players:
		# Their keeper keeps his own: `--def-set` is the outfield's.
		var mine: Dictionary = _sets if p.team == team else ({} if p.is_keeper else _def_sets)
		for a in mine:
			p.attrs.set(a, mine[a])
		if not mine.is_empty():
			p.refresh_caps()
	if _def_marking >= 0.0:
		ctx.teams[SimConsts.other_team(team)].ensure_tactics().marking = _def_marking
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var best := 0.0
	var res := {"end": "none", "shot": false, "taken": 0.0, "best": 0.0}
	var shot_tick := -1
	var said := -1.0
	var parts := {}
	var shot_rec := {}
	var said_pass := {}
	var flying: Array = []
	var ours_kind := -1
	var duel_at := ""
	var duel_tick := -1
	var take_rec := {}
	var duel_open := false
	var limit := int(maxf(sc.seconds, 8.0) / SimConsts.DT)
	var frames := []
	while ctx.tick_index - start < limit:
		if t == _draw and (ctx.tick_index - start) % 15 == 0:
			frames.append(ToolBoard.snapshot(ctx, ctx.ball.intended_target))
		_pending = null
		var before := ev.size()
		m.tick()
		if _balls.size() == 2:
			_flight.append(ctx.ball.pos)
			var them := {}
			for q in ctx.players:
				if q.on_pitch and q.team != team:
					them[q.id] = [q.pos, SimConsts.horizontal_length(q.vel), q.errand]
			_theirs.append(them)
		_ticks += 1
		for p in ctx.players:
			if p.on_pitch and p.team == team and SimOffBall.is_running_in_behind(ctx, p):
				_run_ticks += 1
				break
		# A through ball on the list: what it read and what beat it.
		if _pending != null and _pending.team == team:
			var bt := -1
			for ci in SimDecision.candidates.size():
				var c: Dictionary = SimDecision.candidates[ci]
				if int(c["action"]) == SimDecision.Action.THROUGH_BALL and (bt < 0 or float(c["success"]) > float(SimDecision.candidates[bt]["success"])):
					bt = ci
			if bt >= 0:
				_thr[0] += 1
				_thr[1] += float(SimDecision.candidates[bt]["success"])
				_thr[2] += float(SimDecision._weights[bt]) if bt < SimDecision._weights.size() else 0.0
				var pick := SimDecision._last_pick
				var nm: String = SimDecision.Action.keys()[int(SimDecision.candidates[pick]["action"])] \
					if pick >= 0 and pick < SimDecision.candidates.size() else "?"
				_thr_won[nm] = int(_thr_won.get(nm, 0)) + 1
		# A carry priced on the shot it leads to, against the best shot he has
		# once it lands.
		if _pending != null and _pending.team == team:
			if res.has("cs") and _pending.id == int(res["cs"][1]) and ctx.tick_index >= int(res["cs"][2]):
				var bs := 0.0
				for c2 in SimDecision.candidates:
					if int(c2["action"]) == SimDecision.Action.SHOOT:
						bs = maxf(bs, float(c2["success"]))
				var now := SimCarryOptions.carry_shot_gain(ctx, _pending, ctx.ball.pos) / SimCarryOptions.CARRY_SHOT_CONVERT
				var goal_l := ctx.pitch.target_goal(team)
				SimShotOptions.expected_goals(ctx, _pending, ctx.ball.pos, goal_l, false, SimCarryOptions.CARRY_SHOT_BEAT)
				var p_now: Dictionary = SimShotOptions.last_parts.duplicate()
				_cs.append([res["cs"][0], bs, res["cs"][3], now, res["cs"][4], p_now])
				res.erase("cs")
			var cp := SimDecision._last_pick
			if _takes_on and take_rec.is_empty() and cp >= 0 and cp < SimDecision.candidates.size():
				var tc: Dictionary = SimDecision.candidates[cp]
				# The ordinary carry's parts; the knock past him and the
				# feint price their man otherwise.
				if int(tc["action"]) == SimDecision.Action.DRIBBLE and tc.has("parts") \
						and float(tc["parts"].get("take", 0.0)) > 0.0:
					take_rec = {"take": float(tc["parts"]["take"]), "p": _pending.id,
						"until": ctx.tick_index + int(ceil(float(tc["when"]) / SimConsts.DT))}
			if not res.has("cs") and cp >= 0 and cp < SimDecision.candidates.size():
				var cc: Dictionary = SimDecision.candidates[cp]
				if int(cc["action"]) == SimDecision.Action.DRIBBLE and cc.has("point"):
					var csg := SimCarryOptions.carry_shot_gain(ctx, _pending, Vector3(cc["point"]))
					if csg > 0.0 and absf(csg - float(cc.get("gain", -1.0))) < 1e-4:
						var goal_d := ctx.pitch.target_goal(team)
						var dl := SimValueField.time_to_arrive(_pending, Vector3(cc["point"]), 0.0) + SimCarryOptions.CARRY_SHOT_BEAT
						SimShotOptions.expected_goals(ctx, _pending, Vector3(cc["point"]), goal_d, false, dl)
						res["cs"] = [csg / SimCarryOptions.CARRY_SHOT_CONVERT, _pending.id,
							ctx.tick_index + int(float(cc.get("when", 0.5)) * SimConsts.TICK_HZ), float(cc["success"]),
							SimShotOptions.last_parts.duplicate()]
		# A long carry of ours: priced to keep it, and whether he did.
		if _pending != null and _pending.team == team:
			if res.has("lc") and _pending.id == int(res["lc"][1]) and ctx.tick_index > int(res["lc"][2]):
				_lc.append([res["lc"][0], true])
				res.erase("lc")
			var lp := SimDecision._last_pick
			if lp >= 0 and lp < SimDecision.candidates.size():
				var lcand: Dictionary = SimDecision.candidates[lp]
				if int(lcand["action"]) == SimDecision.Action.DRIBBLE \
						and SimConsts.horizontal_length(Vector3(lcand.get("point", _pending.pos)) - _pending.pos) > 6.0:
					res["lc"] = [float(lcand["success"]), _pending.id, ctx.tick_index]
		# The best shot on offer at any decision of ours so far.
		if _pending != null and _pending.team == team and shot_tick < 0:
			for c in SimDecision.candidates:
				if int(c["action"]) == SimDecision.Action.SHOOT:
					best = maxf(best, float(c["success"]))
					if SimDecision._last_pick >= 0 and SimDecision._last_pick < SimDecision.candidates.size() \
							and SimDecision.candidates[SimDecision._last_pick] == c:
						said = float(c["success"])
		# When the keeper's dive began, against the strike.
		if shot_tick >= 0 and not res.has("k_dive") and keeper.commit_ticks > 0 and keeper.commit_airborne:
			res["k_dive"] = float(ctx.tick_index - shot_tick) * SimConsts.DT
		var done := ""
		if not take_rec.is_empty() and ctx.tick_index > int(take_rec["until"]):
			_takes.append([take_rec["take"], "kept"])
			take_rec = {}
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			var kind := int(e["ev"])
			if t == _trace and kind == SimTelemetry.Ev.TOUCH:
				print("    t%.2f #%d %s %s" % [(ctx.tick_index - start) * SimConsts.DT, int(e["p"]),
					"ours" if ctx.players[int(e["p"])].team == team else "THEIRS", SimTelemetry.touch_name(int(e.get("kind", -1)))])
			if not take_rec.is_empty() and kind == SimTelemetry.Ev.DUEL and bool(e["challenge"]):
				var tw := bool(e["challenger_won"])
				if int(e["loser"] if tw else e["winner"]) == int(take_rec["p"]) and tw:
					_takes.append([take_rec["take"], "won"])
					take_rec = {}
			elif not take_rec.is_empty() and kind == SimTelemetry.Ev.FOUL and int(e["victim"]) == int(take_rec["p"]):
				_takes.append([take_rec["take"], "foul"])
				take_rec = {}
			if kind == SimTelemetry.Ev.DUEL and bool(e["challenge"]) and shot_tick < 0 and done == "":
				var won := bool(e["challenger_won"])
				var chal: int = int(e["winner"]) if won else int(e["loser"])
				var him: int = int(e["loser"]) if won else int(e["winner"])
				if chal >= 0 and him >= 0 and ctx.players[chal].team != team:
					var to := SimConsts.horizontal(ctx.players[chal].pos - ctx.players[him].pos).normalized()
					var front := 0.5 * (to.dot(ctx.players[him].heading_dir()) + 1.0)
					duel_tick = ctx.tick_index
					duel_at = "front" if front > 0.67 else ("behind" if front < 0.33 else "side")
					var acc: Dictionary = _duels.get(duel_at, {"them": 0, "us": 0, "loose": 0, "lost": 0, "foul": 0})
					if won:
						duel_open = true
					else:
						acc["lost"] += 1
					_duels[duel_at] = acc
			elif kind == SimTelemetry.Ev.FOUL and int(e["team"]) != team and shot_tick < 0:
				# The foul roll of the contest just resolved, or one of
				# another act (a take-on's).
				if duel_tick == ctx.tick_index and not duel_open:
					_duels[duel_at]["foul"] += 1
					_duels[duel_at]["lost"] -= 1
				else:
					_duels["other fouls"] = int(_duels.get("other fouls", 0)) + 1
			elif kind == SimTelemetry.Ev.TOUCH and duel_open:
				_duels[duel_at]["them" if ctx.players[int(e["p"])].team != team else "us"] += 1
				duel_open = false
			match kind:
				SimTelemetry.Ev.WINDUP:
					var wp := ctx.players[int(e["p"])]
					if wp.team == team and wp.strike_act.has("c") and SimDecision.is_pass(int(wp.strike_act["c"]["action"])):
						var c: Dictionary = wp.strike_act["c"]
						var ci := SimDecision.candidates.find(c)
						var pp := SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS) \
							if ci >= 0 else PackedFloat32Array([-1, -1, -1, -1, -1])
						said_pass[wp.id] = [float(c.get("success", 0.0)), int(c["action"]) == SimDecision.Action.THROUGH_BALL,
							pp[SimDecision.PART_SPACE], pp[SimDecision.PART_LANE], pp[SimDecision.PART_STRUCK],
							c.get("point", Vector3.INF), int(c.get("target", -1)), _through_kind(ctx, c)]
						if _balls.size() == 2 and int(c["action"]) == SimDecision.Action.THROUGH_BALL:
							_priced[wp.id] = _race(ctx, wp, c)
					if OS.has_environment("SQUARE") and wp.team == team and wp.strike_act.has("c") \
							and int(wp.strike_act["c"]["action"]) == SimDecision.Action.GROUND_PASS \
							and float(wp.strike_act["c"].get("square_xg", -1.0)) > 0.0:
						res["sq"] = {"xg": float(wp.strike_act["c"]["square_xg"]), "to": int(wp.strike_act["c"].get("target", -1)),
							"tick": ctx.tick_index, "said": float(wp.strike_act["c"]["success"]), "from": wp.id}
					if wp.team == team and wp.strike_act.has("c") and int(wp.strike_act["c"]["action"]) == SimDecision.Action.SHOOT:
						said = float(wp.strike_act["c"].get("success", 0.0))
						parts = wp.strike_act["c"].get("parts", {})
				SimTelemetry.Ev.SHOT:
					if int(e["team"]) == team and shot_tick < 0:
						shot_tick = ctx.tick_index
						res["shot"] = true
						res["taken"] = maxf(said, 0.0)
						best = maxf(best, res["taken"])
						var gx := ctx.pitch.target_goal(team).x
						res["k_off"] = absf(keeper.pos.x - gx)
						res["dist"] = float(e["dist"])
						res["parts"] = parts
						shot_rec = e
						res["k_committed"] = keeper.commit_ticks > 0 and keeper.commit_airborne
						if res["k_committed"]:
							res["k_dive"] = 0.0
				SimTelemetry.Ev.PASS_ATTEMPT:
					if int(e["team"]) == team:
						flying = said_pass.get(int(e["p"]), [])
						said_pass.erase(int(e["p"]))
						if not flying.is_empty():
							# Where everyone stood at the strike, for `--balls`.
							var at := {}
							for q in ctx.players:
								if q.on_pitch:
									at[q.id] = q.pos
							flying.append_array([ctx.players[int(e["p"])].pos, at, ctx.tick_index,
								_priced.get(int(e["p"]), {})])
							_flight = [ctx.ball.pos]
							_theirs = [{}]
				SimTelemetry.Ev.GOAL:
					done = "goal" if int(e["team"]) == team else "lost"
					if done == "lost":
						res["lost_by"] = "a goal against"
				SimTelemetry.Ev.SAVE:
					if shot_tick >= 0 and done == "":
						done = "saved"
				SimTelemetry.Ev.SET_PIECE:
					# The ball went out (the engine logs no out-of-play event):
					# after a shot, the shot's own record says how.
					if done == "":
						if shot_tick < 0:
							# A restart to us (a foul on us, a corner, a throw)
							# is not a ball lost: its own end.
							var ours_sp: bool = int(e["team"]) == team
							done = "ours" if ours_sp else "lost"
							res["lost_by"] = ("%s to us" if ours_sp else "%s to them") % SimSetPiece.kind_name(int(e["kind"]))
						elif bool(shot_rec.get("blocked", false)):
							done = "blocked"
						else:
							done = "saved" if bool(shot_rec.get("on_target", false)) else "missed"
				SimTelemetry.Ev.TOUCH:
					var by := ctx.players[int(e["p"])]
					if res.has("lc") and int(e["p"]) != int(res["lc"][1]) and ctx.tick_index > int(res["lc"][2]):
						_lc.append([res["lc"][0], by.team == team])
						res.erase("lc")
					if res.has("sq") and not res["sq"].has("next") and ctx.tick_index > int(res["sq"]["tick"]) \
							and int(e["p"]) != int(res["sq"]["from"]):
						res["sq"]["next"] = 1 if int(e["p"]) == int(res["sq"]["to"]) else (0 if by.team != team else 2)
					var tk := int(e.get("kind", -1))
					if by.team == team and shot_tick < 0 and not res.has("behind") \
							and not SimTelemetry.is_pass_kind(tk) and tk != SimTelemetry.Touch.SHOT:
						var deepest := -INF
						var dir := ctx.pitch.attack_dir(team)
						for oid in ctx.opponent_ids(team):
							var o := ctx.players[oid]
							if o.on_pitch and not o.is_keeper:
								deepest = maxf(deepest, o.pos.x * dir)
						if by.pos.x * dir > deepest:
							res["behind"] = (ctx.tick_index - start) * SimConsts.DT
					if not flying.is_empty() and (by.team != team or not SimTelemetry.is_pass_kind(tk)):
						if _balls.size() == 2 and flying[1] and flying[0] >= _balls[0] and flying[0] < _balls[1]:
							_touch_kind = tk
							_print_ball(ctx, t, flying, by, start)
						var row := [flying[0], 1.0 if by.team == team else 0.0, flying[2], flying[3], flying[4]]
						_passes["through" if flying[1] else "other"].append(row)
						if flying[1]:
							if not _passes.has(flying[7]):
								_passes[flying[7]] = []
							_passes[flying[7]].append(row)
						flying = []
					if by.team != team and done == "":
						if shot_tick >= 0:
							done = "saved" if by.is_keeper else "blocked"
						else:
							done = "lost"
							res["lost_by"] = "a pass cut out" if SimTelemetry.is_pass_kind(ours_kind) else "taken on the ball"
					if by.team == team:
						ours_kind = tk
		if t == _trace:
			for rec in SimDebug.between(ctx.tick_index - 1, ctx.tick_index):
				print("    t%.2f decision" % ((ctx.tick_index - start) * SimConsts.DT))
				for line in SimDebug.describe(rec).slice(0, TRACE_LINES):
					print("      " + line)
		if done != "":
			res["end"] = done
			break
	SimDebug.enabled = false
	if duel_open:
		_duels[duel_at]["loose"] += 1
	for i in _why.size():
		_why[i] += int(ctx.tallies.off_ball.behind_why[i])
	for i in _gates.size():
		_gates[i] += int(ctx.tallies.decision.behind_gate[i])
		_gates_run[i] += int(ctx.tallies.decision.behind_gate_run[i])
	# Run out of clock after a shot nobody touched: the record says whether
	# it was ever on target.
	if res["end"] == "none" and shot_tick >= 0:
		res["end"] = "saved" if bool(shot_rec.get("on_target", false)) else "missed"
	if OS.has_environment("SQUARE") and res.has("sq"):
		var sq: Dictionary = res["sq"]
		var by_him := shot_tick >= 0 and int(shot_rec.get("p", -1)) == int(sq["to"])
		print("SQ " + JSON.stringify({"xg": sq["xg"], "said": sq["said"], "shot": by_him,
			"after": (shot_tick - int(sq["tick"])) * SimConsts.DT if by_him else -1.0,
			"next": int(sq.get("next", -1)), "t": t,
			"ft": bool(shot_rec.get("first_time", false)) if by_him else false,
			"goal": by_him and res["end"] == "goal", "end": res["end"], "row": name,
			"taken": float(res.get("taken", -1.0)) if by_him else -1.0}))
	res["best"] = best
	if t == _draw:
		frames.append(ToolBoard.snapshot(ctx, ctx.ball.intended_target))
		var gx := ctx.pitch.target_goal(team).x * ctx.pitch.attack_dir(0)
		ToolBoard.view_center = Vector2(gx - 20.0 * signf(gx), 0.0)
		ToolBoard.view_half = Vector2(24.0, 20.0)
		ToolBoard.px = 12.0
		var path := "res://runs/story/attack_%s_t%d.png" % [name, t]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://runs/story"))
		ToolBoard.sheet(ctx, frames, path)
		print("    drew %s (%s)" % [ProjectSettings.globalize_path(path), res["end"]])
	return res


## Each opponent's race for a through ball as the lane prices it
## (`SimPassModel._cut_by_intercept`, replayed station by station): his cut
## chance, the station he wins by most, the ball's time and height there and
## his time to it. The road alone: not the one contest's receiver or point.
func _race(ctx: SimContext, passer: SimPlayer, c: Dictionary) -> Dictionary:
	var from := ctx.ball.pos
	var to: Vector3 = c["point"]
	var length := SimConsts.horizontal_length(to - from)
	var dir := SimConsts.horizontal(to - from) / maxf(length, 0.1)
	var journey := length if SimPassModel.one_contest else maxf(length - SimPassModel.LANE_TAIL, length * 0.5)
	var speed := ctx.ballistics.ground_pass_speed(length, float(c["pace"]), ctx.env)
	var travel := ctx.ballistics.ground_travel_time(length, speed, ctx.env)
	var windup := SimTouch.windup_for(SimTelemetry.Touch.THROUGH_BALL, length, 0.0, bool(c.get("first_time", false)))
	var bow := SimBallistics.curl_bow(float(c["curl"]), speed, length, SimBallistics.BEND_BOW_SHARE) \
		if c.has("curl") else 0.0
	var sigma := SimStrikeModel.aim_sigma(ctx, passer, passer.attrs.passing, length, SimStrikeModel.GROUND_AIM_BASE,
		SimStrikeModel.faced_line(passer, to - from, windup))
	var out := {"_lane": SimPassModel.lane_survival(ctx, passer, from, to, travel, length - journey, -1, bow,
		speed, sigma, windup), "_lane0": SimPassModel.lane_survival(ctx, passer, from, to, travel, length - journey,
		-1, bow, speed, 0.0, windup), "_bow": bow, "_sigma": sigma}
	for oid in ctx.opponent_ids(passer.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		var head := SimReceiving.defence_head(ctx, passer, o, windup)
		var drift := maxf(SimValueField.reaction_of(o) - head, 0.0)
		var at := SimPassModel.carried(o, windup + drift)
		var going := SimPassModel._carry_vel
		var reaction := maxf(SimValueField.reaction_of(o) - head, 0.0)
		var best := [-INF, 0.0, 0.0, 0.0, 0.0]
		for k in SimPassModel.LANE_STATIONS:
			var along := lerpf(0.5, journey, (float(k) + 0.5) / float(SimPassModel.LANE_STATIONS))
			var bt := ctx.ballistics.ground_travel_time(along, speed, ctx.env)
			var by := ctx.ballistics.ground_height_at(speed, along, ctx.env, bow != 0.0)
			var u := along / length
			var pt := from + dir * along + Vector3(-dir.z, 0.0, dir.x) * (-4.0 * bow * u * (1.0 - u))
			var reach := SimPassModel.station_reach(ctx, passer, o, at, pt, by, reaction, drift, going)
			if bt - reach > best[0]:
				best = [bt - reach, along, bt, by, reach]
		var cut := SimPassModel.cut_chance(ctx, passer, o, SimPassModel.carried(o, windup), from, dir,
			length, journey, travel, bow, speed, head, windup)
		out[oid] = {"at": at, "pos": o.pos, "vel": o.vel, "react": SimValueField.reaction_of(o), "cut": cut, "best": best, "journey": journey, "windup": windup, "head": head,
			"face": SimPassModel.facing_cost(ctx, passer, o, at, from + dir * best[1]), "speed": speed}
	return out


## One through ball of `--balls`: who touched it first, and where against its
## road (from the strike to its point) and the point itself.
func _print_ball(ctx: SimContext, t: int, f: Array, by: SimPlayer, start: int) -> void:
	var point: Vector3 = f[5]
	var from: Vector3 = f[8]
	var at: Dictionary = f[9]
	var road := SimConsts.horizontal_length(point - from)
	var dir := (point - from) / maxf(road, 1e-6)
	dir.y = 0.0
	var b := ctx.ball.pos - from
	var along := b.x * dir.x + b.z * dir.z
	var off := absf(b.x * dir.z - b.z * dir.x)
	var to_point := SimConsts.horizontal_length(ctx.ball.pos - point)
	var where := "at the point" if to_point < 3.0 or along > road - 2.0 else "on its way"
	var stood: Vector3 = at.get(by.id, by.pos)
	var s_along := (stood - from).x * dir.x + (stood - from).z * dir.z
	var s_off := (stood - from).x * dir.z - (stood - from).z * dir.x
	var rec: SimPlayer = ctx.players[f[6]] if f[6] >= 0 else null
	var rec_gap := SimConsts.horizontal_length(rec.pos - ctx.ball.pos) if rec != null else -1.0
	var rec_stood: Vector3 = at.get(f[6], Vector3.ZERO)
	print("    t%-3d said %.2f (space %.2f lane %.2f)  %.1f m road, %.1f s in | %s #%d %s, %s: %.1f m along, %.1f m off, %.1f m from the point | he stood %.1f m along, %+.1f m off, moved %.1f m | receiver %.1f m from the ball, stood %.1f m from the point" % [
		t, f[0], f[2], f[3], road, (ctx.tick_index - f[10]) * SimConsts.DT,
		"ours" if by.team == ctx.players[f[6]].team else "THEIRS", by.id, SimRole.NAMES[by.role], where,
		along, off, to_point, s_along, s_off, SimConsts.horizontal_length(by.pos - stood),
		rec_gap, SimConsts.horizontal_length(rec_stood - point)])
	var priced: Dictionary = f[11]
	if by.team != ctx.players[f[6]].team and priced.has(by.id):
		var r: Dictionary = priced[by.id]
		var st: Array = r["best"]
		print("          at the decision he was at %s going %.1f m/s; priced at the strike (+ drift) %s, was at %s; reaction %.2f" % [
			str(Vector2(r["pos"].x, r["pos"].z).snapped(Vector2(0.1, 0.1))), SimConsts.horizontal_length(r["vel"]),
			str(Vector2(r["at"].x, r["at"].z).snapped(Vector2(0.1, 0.1))), str(Vector2(stood.x, stood.z).snapped(Vector2(0.1, 0.1))), r["react"]])
		print("          priced: cut %.2f, best station %.1f m (of %.1f) ball there %.2f s at %.2f m up, he %.2f s (turn and look %.2f, head %.2f), margin %+.2f; struck %.1f m/s, wind-up %.2f s" % [
			r["cut"], st[1], r["journey"], st[2], st[3], st[4], r["face"], r["head"], st[0], r["speed"], r["windup"]])
		print("          lane %.2f (on the aimed line %.2f), bow %+.2f m, aim sigma %.3f" % [priced["_lane"], priced["_lane0"],
			priced["_bow"], priced["_sigma"]])
		# The ball as it went, every few ticks: along, signed off the chord (+
		# toward his side), height; and the touch.
		var side := signf((stood - from).dot(Vector3(-dir.z, 0.0, dir.x)))
		var fl := "          flew (along/off/up):"
		for i in range(0, _flight.size(), 3):
			var q: Vector3 = _flight[i] - from
			fl += " %.1f/%+.2f/%.2f" % [q.x * dir.x + q.z * dir.z, side * (q.x * -dir.z + q.z * dir.x), _flight[i].y]
		print(fl + " | taken with %s at %.2f m up" % [SimTelemetry.touch_name(_touch_kind), ctx.ball.pos.y])
		# Him over the same ticks: off the road, along it, his speed, his errand.
		var hm := "          he went (t: along/off m/s errand):"
		for i in range(1, _theirs.size(), 2):
			if not _theirs[i].has(by.id):
				continue
			var e: Array = _theirs[i][by.id]
			var q: Vector3 = e[0] - from
			hm += " %.2f: %.1f/%+.1f %.1f %s" % [i * SimConsts.DT, q.x * dir.x + q.z * dir.z,
				side * (q.x * -dir.z + q.z * dir.x), e[1], SimMovement.ERRAND_NAMES[e[2]]]
		print(hm)


## How the receiver meets a through ball, as the act decides it
## (`SimReceiving.announce`): struck to his feet at the spot, met from the strike
## on a run in behind, or led onto on the run.
static func _through_kind(ctx: SimContext, c: Dictionary) -> String:
	if bool(c.get("to_feet", false)):
		return "  to feet"
	var tid := int(c.get("target", -1))
	if tid >= 0 and SimOffBall.is_running_in_behind(ctx, ctx.players[tid]):
		return "  in behind"
	return "  led"


## Price against arrival for every pass of ours: arrived is the next touch
## being ours. By price, with the parts' means.
func _report_passes() -> void:
	for kind in ["through", "  to feet", "  in behind", "  led", "other"]:
		var rows: Array = _passes.get(kind, [])
		if rows.is_empty():
			continue
		var brier := 0.0
		var b := {}
		for row in rows:
			brier += (row[0] - row[1]) * (row[0] - row[1])
			var k := mini(int(row[0] * 5.0), 4)
			var acc: Array = b.get(k, [0, 0.0, 0.0, 0.0, 0.0, 0.0])
			for j in 5:
				acc[j + 1] += row[j]
			acc[0] += 1
			b[k] = acc
		print("  %s balls: %d, Brier %.3f   (said, got | space lane struck)" % [kind, rows.size(), brier / rows.size()])
		var keys := b.keys()
		keys.sort()
		for k in keys:
			var a: Array = b[k]
			var n := float(a[0])
			print("    %.1f+  n %3d  %.2f %.2f | %.2f %.2f %.2f" % [k / 5.0, a[0], a[1] / n, a[2] / n, a[3] / n, a[4] / n, a[5] / n])
