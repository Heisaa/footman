extends SceneTree
## The generated world beside real squads: age, height and foot by role, who
## stands in the flank slots of each club's eleven, and how a man's rating for
## his role moves with age. The same tables `tools/reference/tm_world.py` reads
## off the Transfermarkt data; `docs/reference/world_reference.md` sets the two
## side by side.
##
##   godot --headless --script res://tools/_world_reference_probe.gd -- [--seeds 40]
##       [--exp Class.var=v,...]

const ORDER := [SimRole.GK, SimRole.CB, SimRole.FB, SimRole.DM, SimRole.CM, SimRole.AM, SimRole.WIDE, SimRole.ST]


func _initialize() -> void:
	var seeds := 40
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = int(v)
			"--exp": ToolExperiments.apply(v)
	var by := {}
	for r in ORDER:
		by[r] = []
	# slot side -> [men, left-footed], for the eleven's full-back and wide slots
	var flank := {"FB left": [0, 0], "FB right": [0, 0], "W left": [0, 0], "W right": [0, 0]}
	for s in seeds:
		for club in WorldGen.league(SimRng.new(s), WorldSeason.DEFAULT_CLUBS):
			for p in club.squad:
				by[p.role].append(p)
			var shape := club.ensure_formation()
			var eleven := club.best_eleven(shape)
			for slot in eleven.size():
				var role: int = shape.roles[slot]
				if role != SimRole.FB and role != SimRole.WIDE:
					continue
				var key := "%s %s" % ["FB" if role == SimRole.FB else "W", "left" if shape.homes[slot].z < 0.0 else "right"]
				flank[key][0] += 1
				if eleven[slot].attrs.foot == SimAttributes.FOOT_LEFT:
					flank[key][1] += 1
	var total := 0
	for r in ORDER:
		total += by[r].size()
	print("%d leagues, %d players" % [seeds, total])
	print("\nAge by role: median, 10th-90th, share 30+, share 33+, per thousand 35+")
	for r in ORDER:
		var a := PackedFloat32Array()
		for p in by[r]:
			a.append(p.age)
		a.sort()
		print("  %-3s n %4d   %4.1f %2d-%2d %3.0f%% %3.0f%%  %3.0f" % [SimRole.name_of(r), a.size(), _q(a, 0.5),
			_q(a, 0.1), _q(a, 0.9), 100.0 * _share(a, 30), 100.0 * _share(a, 33), 1000.0 * _share(a, 35)])
	print("\nHeight by role, cm: mean, sd, 10th-90th, share 190+, share under 175")
	for r in ORDER:
		var h := PackedFloat32Array()
		for p in by[r]:
			h.append(p.height * 100.0)
		h.sort()
		var mean := 0.0
		for x in h:
			mean += x
		mean /= h.size()
		var sd := 0.0
		for x in h:
			sd += (x - mean) * (x - mean)
		sd = sqrt(sd / h.size())
		var tall := 0
		var short := 0
		for x in h:
			if x >= 190.0:
				tall += 1
			if x < 175.0:
				short += 1
		print("  %-3s %5.1f %4.1f  %d-%d  %3.0f%%  %3.0f%%" % [SimRole.name_of(r), mean, sd, int(_q(h, 0.1)), int(_q(h, 0.9)),
			100.0 * tall / h.size(), 100.0 * short / h.size()])
	print("\nLeft-footed by role")
	var all_left := 0
	var line := PackedStringArray()
	for r in ORDER:
		var n := 0
		for p in by[r]:
			if p.attrs.foot == SimAttributes.FOOT_LEFT:
				n += 1
		all_left += n
		line.append("%s %.0f%%" % [SimRole.name_of(r), 100.0 * n / by[r].size()])
	print("  " + "  ".join(line) + "   all %.0f%%" % (100.0 * all_left / total))
	print("\nLeft-footed in the eleven's flank slots")
	for k in flank:
		print("  %-9s %3.0f%% of %d" % [k, 100.0 * flank[k][1] / maxf(flank[k][0], 1.0), flank[k][0]])
	print("\nRating for his role by age (mean), and the best two-year band")
	var ages := range(17, 38, 2)
	var head := "  age "
	for a in ages:
		head += " %5d" % a
	print(head + "   peak")
	for r in ORDER:
		var row := "  %-3s " % SimRole.name_of(r)
		var best := [0, -1.0]
		for a in ages:
			var sum := 0.0
			var n := 0
			for p in by[r]:
				if p.age >= a and p.age <= a + 1:
					sum += p.attrs.role_rating(r)
					n += 1
			if n >= 8:
				row += " %5.3f" % (sum / n)
				if sum / n > best[1]:
					best = [a, sum / n]
			else:
				row += "     -"
		print(row + "   %d-%d" % [best[0], best[0] + 1])
	quit()


static func _q(xs: PackedFloat32Array, q: float) -> float:
	return xs[mini(xs.size() - 1, int(q * xs.size()))]


static func _share(xs: PackedFloat32Array, at: int) -> float:
	var n := 0
	for x in xs:
		if x >= at:
			n += 1
	return float(n) / xs.size()
