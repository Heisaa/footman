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
##       [--minutes 10] [--exp Class.var=v,...] [--plan NAME] [--away-plan NAME]
##       [--of pos|station|target]: measure where the men are (default), where
##       the shape puts them (`SimShape.shape_position`), or where they are
##       going (`move_target`, the station after every errand)
##       [--roles]: each role's mean depth and side, by bin
##       [--settled]: only samples where the side on the ball is fully in its
##       possession shape and the other fully out (`SimContext.shape_phase`)
##       [--draw PATH]: each man's mean spot by bin, team 0 on the ball and
##       attacking right, a wide bin's ball on its right only, one panel a bin
##       in the order own/middle/final third, central then wide: the engine's
##       side of `docs/reference/dfl_open_play_shapes.png`
##       [--errands ROLE]: for that role (ST, W, ...; CB:off for the side out of
##       possession) on the ball, by bin, the
##       share of each errand and his mean depth, his target's and his
##       station's, from his own goal line
##       [--bookmarks N]: write N moments as `bookmarks/reel/seedN-tT.md`, each
##       a side that has had the ball `SETTLED` seconds in the middle third,
##       `SPACED` seconds apart, for `tools/reel.sh`; and draws each, top-down
##       with the side on the ball attacking right, to
##       `runs/sheets/shape_seedN.png` (`--out`)

const WIDE_Z := 14.0
const SAMPLE := 0.2
const SETTLED := 4.0
const SPACED := 25.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.minutes = 10.0
	opts.trace = false
	var of := "pos"
	var roles := false
	var settled := false
	var marks := 0
	var errand_role := ""
	var draw_path := ""
	# key -> [n, PackedVector3Array of summed positions, summed ball]
	var means := {}
	# key -> errand -> [n, pos depth, target depth, station depth]
	var errand_bins := {}
	var out := ""
	var frames := []
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--of": of = v
			"--roles": roles = true
			"--settled": settled = true
			"--bookmarks": marks = int(v)
			"--errands": errand_role = v
			"--draw": draw_path = v
			"--out": out = v
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--exp": ToolExperiments.apply(v)
			"--plan": opts.home_tactics = SimTactics.by_name(v)
			"--away-plan": opts.away_tactics = SimTactics.by_name(v)
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var every := maxi(1, int(round(SAMPLE / SimConsts.DT)))
	# key -> [n, on-ball length, width, last, highest, off-ball length, width, last, highest]
	var bins := {}
	var held_by := -1
	var held_since := 0
	var last_mark := -(1 << 30)
	var marked := 0
	# key -> side -> role name -> [n, depth from own goal, |z|]
	var role_bins := {}
	while not m.finished:
		m.tick()
		# A ball between two men of the same side is still theirs.
		if ctx.possession_team >= 0 and ctx.possession_team != held_by:
			held_by = ctx.possession_team
			held_since = ctx.tick_index
		if marked < marks and held_by >= 0 and ctx.in_play \
				and float(ctx.tick_index - held_since) * SimConsts.DT >= SETTLED \
				and float(ctx.tick_index - last_mark) * SimConsts.DT >= SPACED \
				and absf(ctx.ball.pos.x) < ctx.pitch.half_length / 3.0:
			_write_bookmark(opts, ctx.tick_index)
			var f := ToolBoard.snapshot(ctx, ctx.ball.intended_target)
			f["dir"] = ctx.pitch.attack_dir(held_by)
			f["no_trail"] = true
			frames.append(f)
			last_mark = ctx.tick_index
			marked += 1
		if ctx.tick_index % every != 0 or not ctx.in_play or ctx.possession_team < 0:
			continue
		var att := ctx.possession_team
		if settled and (ctx.shape_phase_of(att) < 0.99 or ctx.shape_phase_of(SimConsts.other_team(att)) > 0.01):
			continue
		var b := ctx.pitch.orient(att, ctx.ball.pos)
		var hl := ctx.pitch.half_length
		var third := "own third" if b.x < -hl / 3.0 else ("middle third" if b.x < hl / 3.0 else "final third")
		var key := "%s, %s" % [third, "ball wide" if absf(b.z) > WIDE_Z else "ball central"]
		if not bins.has(key):
			bins[key] = PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
		var row: PackedFloat64Array = bins[key]
		row[0] += 1.0
		if not role_bins.has(key):
			role_bins[key] = [{}, {}]
		for side in 2:
			var team := att if side == 0 else SimConsts.other_team(att)
			var lo := INF
			var hi := -INF
			var zl := INF
			var zh := -INF
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper or p.team != team:
					continue
				var at := p.pos
				if of == "station":
					at = SimShape.shape_position(ctx, p)
				elif of == "target":
					at = p.move_target
				var q := ctx.pitch.orient(team, at)
				var rn := SimRole.name_of(p.role)
				if rn + ("" if side == 0 else ":off") == errand_role:
					if not errand_bins.has(key):
						errand_bins[key] = {}
					var en: String = SimMovement.ERRAND_NAMES[p.errand]
					if not errand_bins[key].has(en):
						errand_bins[key][en] = PackedFloat64Array([0, 0, 0, 0])
					var ea: PackedFloat64Array = errand_bins[key][en]
					ea[0] += 1.0
					ea[1] += ctx.pitch.orient(team, p.pos).x + ctx.pitch.half_length
					ea[2] += ctx.pitch.orient(team, p.move_target).x + ctx.pitch.half_length
					ea[3] += ctx.pitch.orient(team, SimShape.shape_position(ctx, p)).x + ctx.pitch.half_length
					errand_bins[key][en] = ea
				var rb: Dictionary = role_bins[key][side]
				if not rb.has(rn):
					rb[rn] = PackedFloat64Array([0, 0, 0])
				var ra: PackedFloat64Array = rb[rn]
				ra[0] += 1.0
				ra[1] += q.x + ctx.pitch.half_length
				ra[2] += absf(q.z)
				rb[rn] = ra
				lo = minf(lo, q.x)
				hi = maxf(hi, q.x)
				zl = minf(zl, q.z)
				zh = maxf(zh, q.z)
			row[1 + side * 4] += hi - lo
			row[2 + side * 4] += zh - zl
			row[3 + side * 4] += lo + hl
			row[4 + side * 4] += hi + hl
		bins[key] = row
		# Team 0's frame. A wide bin keeps only the ball on its right
		# (negative z): mirrored, a man and the one opposite him would average
		# into the middle.
		if draw_path != "" and att == 0 and not (key.ends_with("wide") and b.z > 0.0):
			var flip := 1.0
			if not means.has(key):
				var zero := PackedVector3Array()
				zero.resize(ctx.players.size())
				means[key] = [0, zero, Vector3.ZERO]
			var mk: Array = means[key]
			mk[0] += 1
			var sums: PackedVector3Array = mk[1]
			for p in ctx.players:
				var q := ctx.pitch.orient(0, p.pos)
				sums[p.id] += Vector3(q.x, 0.0, q.z * flip)
			mk[1] = sums
			mk[2] += Vector3(b.x, 0.0, b.z * flip)
	if draw_path != "":
		var panels := []
		for third in ["own third", "middle third", "final third"]:
			for side in ["ball central", "ball wide"]:
				var key := "%s, %s" % [third, side]
				if not means.has(key):
					continue
				var mk: Array = means[key]
				var n := float(mk[0])
				var pos := PackedVector3Array()
				for v in mk[1]:
					pos.append(v / n)
				var ball: Vector3 = mk[2] / n
				panels.append({"tick": 0, "pos": pos, "ball": ball + Vector3(0, 0.11, 0), "target": -1,
					"holder": -1, "dir": 1.0, "no_trail": true})
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + draw_path.get_base_dir()))
		ToolBoard.sheet(ctx, panels, ProjectSettings.globalize_path("res://" + draw_path))
		print("drew %d mean shapes: %s" % [panels.size(), ProjectSettings.globalize_path("res://" + draw_path)])
	if not frames.is_empty():
		if out == "":
			out = "runs/sheets/shape_seed%d.png" % opts.seed_value
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
		ToolBoard.sheet(ctx, frames, ProjectSettings.globalize_path("res://" + out))
		print("drew %d frames: %s" % [frames.size(), ProjectSettings.globalize_path("res://" + out)])
	print("open play, a sample every %.1f s (seed %d, %.0f minutes, of %s); metres, from each side's own goal line" % [SAMPLE, opts.seed_value, opts.minutes, of])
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
			if errand_bins.has(key):
				var tot := 0.0
				for en in errand_bins[key]:
					tot += errand_bins[key][en][0]
				for en in errand_bins[key]:
					var ea: PackedFloat64Array = errand_bins[key][en]
					print("    %s %-9s %3.0f%%  him %4.0f  target %4.0f  station %4.0f" % [errand_role, en,
						100.0 * ea[0] / tot, ea[1] / ea[0], ea[2] / ea[0], ea[3] / ea[0]])
			if roles:
				for sd in 2:
					var line := "    %s:" % ("on the ball" if sd == 0 else "out of it  ")
					for rn in SimRole.NAMES:
						if role_bins[key][sd].has(rn):
							var ra: PackedFloat64Array = role_bins[key][sd][rn]
							line += "  %s %.0f/%.0f" % [rn, ra[1] / ra[0], ra[2] / ra[0]]
					print(line)
	quit()


func _write_bookmark(opts: SimRunner.Options, tick: int) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://bookmarks/reel"))
	var f := FileAccess.open("res://bookmarks/reel/seed%d-t%d.md" % [opts.seed_value, tick], FileAccess.WRITE)
	f.store_string("# seed %d, tick %d: a side settled on the ball in the middle third\n\n    ./run.sh replay --seed %d --tick %d --around 6 --clock-rate %s --minutes %s\n" % [
		opts.seed_value, tick, opts.seed_value, tick, str(opts.clock_rate), str(opts.minutes)])
	print("bookmark seed%d-t%d" % [opts.seed_value, tick])
