extends SceneTree
## Two settings of the engine played on from the same real moments.
##
## A match changed and replayed parts from the old one within seconds of the
## first decision the change touches, and from there the two are different
## matches: a before-and-after over whole matches measures the change through
## everything else that happened differently, and needs dozens of them to see
## through it. This takes moments the engine really reaches -- every `--every`
## seconds of play, with a side on the ball -- copies each whole
## (`SimClone`), and plays the copy on under arm A and arm B, `--continuations`
## times each with a fresh random stream that both arms share. The switch is
## then the only difference between the two, and the answer is a paired
## difference per moment, read across moments.
##
## Measured for the side on the ball at the moment, over `--horizon` seconds:
## the ball lost to them at any point, kept at the end, metres gained toward
## their goal, passes completed and tried, shots and their summed chance
## quality, goals (the keeper's as much as anybody's; see `docs/DIAGNOSTICS.md`),
## and the other side's shots. And how often the two arms parted at all and
## how soon: a switch that never parts them is dead or never reached.
##
##   ./run.sh branch --b "Class.var=value" [--a "Class.var=value"]
##       [--seeds 1,2,3,4,5] [--minutes 10] [--every 2] [--continuations 2]
##       [--horizon 6] [--workers K]
##
## A worker is this script with `--worker W --of K --out FILE`; the seeds, or
## with fewer seeds than workers their moments, are dealt round the workers.
## `--aggregate FILE...` reads them.

const MEASURES := ["lost", "kept", "gain_m", "passes_ok", "passes", "shots", "chance", "goals", "against"]

var _a := ""
var _b := ""
var _seeds: Array[int] = [1, 2, 3, 4, 5]
var _minutes := 10.0
var _every := 2.0
var _continuations := 2
var _horizon := 6.0
var _worker := 0
var _of := 1
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var aggregate: Array[String] = []
	var i := 0
	while i < args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--a": _a = v; i += 1
			"--b": _b = v; i += 1
			"--seeds":
				_seeds.clear()
				for s in v.split(",", false):
					_seeds.append(int(s))
				i += 1
			"--minutes": _minutes = float(v); i += 1
			"--every": _every = float(v); i += 1
			"--continuations": _continuations = int(v); i += 1
			"--horizon": _horizon = float(v); i += 1
			"--worker": _worker = int(v); i += 1
			"--of": _of = int(v); i += 1
			"--out": _out = v; i += 1
			"--aggregate":
				aggregate.assign(args.slice(i + 1))
				i = args.size()
		i += 1
	if not aggregate.is_empty():
		_aggregate(aggregate)
	else:
		_work()
	quit()


# --- A worker ---------------------------------------------------------------


func _work() -> void:
	if _b == "" and _a == "":
		push_error("branch: --b Class.var=value names arm B")
		return
	var file := FileAccess.open(_out, FileAccess.WRITE) if _out != "" else null
	var moment := 0
	var stride := maxi(int(round(_every * SimConsts.TICK_HZ)), 1)
	# With a seed for every worker, each plays its own seeds whole; with fewer,
	# every worker plays every seed and takes its share of the moments.
	var by_seed := _seeds.size() >= _of
	for si in _seeds.size():
		var seed_value := _seeds[si]
		if by_seed and si % _of != _worker:
			continue
		# The match the moments come from is arm A's.
		var undo_a := ToolExperiments.flip(_a)
		var opts := SimRunner.Options.new()
		opts.seed_value = seed_value
		opts.minutes = _minutes
		var m := SimRunner.build(opts)
		var since := 0
		while not m.finished:
			m.tick()
			if not m.ctx.in_play or m.ctx.possession_team < 0:
				continue
			since += 1
			if since < stride:
				continue
			since = 0
			moment += 1
			if not by_seed and moment % _of != _worker:
				continue
			var row := _branch(m, seed_value, undo_a)
			if file != null:
				file.store_line(JSON.stringify(row))
		ToolExperiments.flip(undo_a)
	if file != null:
		file.close()


## Both arms from one moment, `_continuations` times. The source match is left
## as it was, and the switches as arm A has them.
func _branch(m: SimMatch, seed_value: int, undo_a: String) -> Dictionary:
	var side := m.ctx.possession_team
	var base := SimClone.of_match(m)
	var row := {"seed": seed_value, "tick": m.ctx.tick_index, "a": [], "b": [], "parted": []}
	for k in _continuations:
		var stream := hash([seed_value, m.ctx.tick_index, k])
		var trace := PackedVector3Array()
		row["a"].append(_play(base, side, stream, trace, false))
		# Arm B is arm A's switches put back, then B's.
		ToolExperiments.flip(undo_a)
		var undo_b := ToolExperiments.flip(_b)
		var b_trace := trace.duplicate()
		var b := _play(base, side, stream, b_trace, true)
		ToolExperiments.flip(undo_b)
		ToolExperiments.flip(_a)
		row["b"].append(b)
		row["parted"].append(b["parted"])
	return row


## One continuation of `base`, under whatever the switches are now. With
## `compare`, `trace` is arm A's and the first tick that differs is noted;
## otherwise it is filled.
func _play(base: SimMatch, side: int, stream: int, trace: PackedVector3Array, compare: bool) -> Dictionary:
	var c := SimClone.of_match(base)
	c.ctx.rng.set_seed(stream)
	var ctx := c.ctx
	var attack := ctx.pitch.attack_dir(side)
	var start := ctx.ball.pos
	var from := ctx.telemetry.events.size()
	var lost := 0
	var parted := -1
	var ticks := int(round(_horizon * SimConsts.TICK_HZ))
	for t in ticks:
		if c.finished:
			break
		c.tick()
		if ctx.possession_team >= 0 and ctx.possession_team != side:
			lost = 1
		# Every body and the ball, folded into one point: equal while the two
		# arms are the same match, and apart from the first tick they are not.
		var sig := ctx.ball.pos
		for p in ctx.players:
			sig += p.pos * float(p.id + 1)
		if compare:
			if parted < 0 and (t >= trace.size() or trace[t] != sig):
				parted = t
		else:
			trace.append(sig)
	var r := {
		"lost": lost,
		"kept": 1 if ctx.possession_team == side else 0,
		"gain_m": (ctx.ball.pos.x - start.x) * attack,
		"passes_ok": 0, "passes": 0, "shots": 0, "chance": 0.0, "goals": 0, "against": 0,
		"parted": parted,
	}
	var events := ctx.telemetry.events
	for i in range(from, events.size()):
		var e: Dictionary = events[i]
		var ours := int(e.get("team", -1)) == side
		match int(e["ev"]):
			SimTelemetry.Ev.PASS_OUTCOME:
				if ours:
					r["passes"] += 1
					if bool(e.get("ok", false)):
						r["passes_ok"] += 1
			SimTelemetry.Ev.SHOT:
				if ours:
					r["shots"] += 1
					r["chance"] += float(e.get("quality", 0.0))
				else:
					r["against"] += 1
			SimTelemetry.Ev.GOAL:
				if ours:
					r["goals"] += 1
	return r


# --- Reading the workers ----------------------------------------------------


func _aggregate(files: Array[String]) -> void:
	var rows: Array = []
	for path in files:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		while not f.eof_reached():
			var line := f.get_line()
			if line.strip_edges() != "":
				rows.append(JSON.parse_string(line))
	if rows.is_empty():
		print("branch: no moments")
		return
	var pairs := 0
	var parted := 0
	var part_ticks := PackedFloat64Array()
	for row in rows:
		for p in row["parted"]:
			pairs += 1
			if int(p) >= 0:
				parted += 1
				part_ticks.append(float(p))
	part_ticks.sort()
	print("%d moments, %d pairs over %.0f s each" % [rows.size(), pairs, _horizon])
	if parted == 0:
		print("the arms never parted: the switch is dead, or never reached in these moments")
		return
	print("parted in %d of %d pairs (%.0f%%), after a median %.2f s" % [parted, pairs,
		100.0 * parted / pairs, part_ticks[part_ticks.size() / 2] / SimConsts.TICK_HZ])
	print("")
	print("for the side on the ball   %8s %8s %8s %7s %6s" % ["A", "B", "B - A", "se", "t"])
	for key in MEASURES:
		# A moment's continuations are one sample: averaged first, then the
		# difference is read across moments.
		var diffs := PackedFloat64Array()
		var sum_a := 0.0
		var sum_b := 0.0
		for row in rows:
			var a := _mean(row["a"], key)
			var b := _mean(row["b"], key)
			sum_a += a
			sum_b += b
			diffs.append(b - a)
		var n := float(diffs.size())
		var mean := 0.0
		for d in diffs:
			mean += d
		mean /= n
		var var_sum := 0.0
		for d in diffs:
			var_sum += (d - mean) * (d - mean)
		var se := sqrt(var_sum / maxf(n - 1.0, 1.0) / n)
		var t := mean / se if se > 0.0 else 0.0
		print("  %-24s %8.3f %8.3f %+8.3f %7.3f %6.1f%s" % [key, sum_a / n, sum_b / n, mean, se, t,
			"  *" if absf(t) >= 2.0 else ""])
	print("")
	print("A is %s, B is %s. * is two standard errors or more." % [
		_a if _a != "" else "the engine as built", _b if _b != "" else "the engine as built"])


static func _mean(runs: Array, key: String) -> float:
	var s := 0.0
	for r in runs:
		s += float(r[key])
	return s / maxf(runs.size(), 1)
