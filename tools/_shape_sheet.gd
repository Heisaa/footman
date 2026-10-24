extends SceneTree
## How long, wide and deep both sides stand in open play, by where the ball is.
## Plays one match and, every `SAMPLE` seconds of sim time with the ball in
## play and a side on it,
## measures each side in its own frame: length (deepest to highest outfield
## man), width (widest pair), the last line and the highest man (each from the
## side's own goal line). Binned by the ball's third from the side on the
## ball's view and by the ball being wide (over 14 m from the middle) or
## central. The same measures as `docs/REFERENCE_SHAPES.md`, which has real
## matches' numbers beside them.
##
##   godot --headless --script res://tools/_shape_sheet.gd -- [--seed 1]
##       [--minutes 10] [--exp Class.var=v,...]

const WIDE_Z := 14.0
const SAMPLE := 0.2


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.minutes = 10.0
	opts.trace = false
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var every := maxi(1, int(round(SAMPLE / SimConsts.DT)))
	# key -> [n, on-ball length, width, last, highest, off-ball length, width, last, highest]
	var bins := {}
	while not m.finished:
		m.tick()
		if ctx.tick_index % every != 0 or not ctx.in_play or ctx.possession_team < 0:
			continue
		var att := ctx.possession_team
		var b := ctx.pitch.orient(att, ctx.ball.pos)
		var hl := ctx.pitch.half_length
		var third := "own third" if b.x < -hl / 3.0 else ("middle third" if b.x < hl / 3.0 else "final third")
		var key := "%s, %s" % [third, "ball wide" if absf(b.z) > WIDE_Z else "ball central"]
		if not bins.has(key):
			bins[key] = PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
		var row: PackedFloat64Array = bins[key]
		row[0] += 1.0
		for side in 2:
			var team := att if side == 0 else SimConsts.other_team(att)
			var lo := INF
			var hi := -INF
			var zl := INF
			var zh := -INF
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper or p.team != team:
					continue
				var q := ctx.pitch.orient(team, p.pos)
				lo = minf(lo, q.x)
				hi = maxf(hi, q.x)
				zl = minf(zl, q.z)
				zh = maxf(zh, q.z)
			row[1 + side * 4] += hi - lo
			row[2 + side * 4] += zh - zl
			row[3 + side * 4] += lo + hl
			row[4 + side * 4] += hi + hl
		bins[key] = row
	print("open play, a sample every %.1f s (seed %d, %.0f minutes); metres, from each side's own goal line" % [SAMPLE, opts.seed_value, opts.minutes])
	print("%-32s %5s | %-27s | %-27s" % ["ball", "n", "on the ball: len wid last high", "out of it: len wid last high"])
	for third in ["own third", "middle third", "final third"]:
		for side in ["ball central", "ball wide"]:
			var key := "%s, %s" % [third, side]
			if not bins.has(key):
				continue
			var r: PackedFloat64Array = bins[key]
			var n := r[0]
			print("%-32s %5d |   %4.0f %4.0f %4.0f %4.0f        |   %4.0f %4.0f %4.0f %4.0f" % [key, int(n),
				r[1] / n, r[2] / n, r[3] / n, r[4] / n, r[5] / n, r[6] / n, r[7] / n, r[8] / n])
	quit()
