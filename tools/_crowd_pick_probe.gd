extends SceneTree
## Whether the pass chosen goes into a crowd of his own side: at every pass
## picked, his teammates within `NEAR` of the man it is for, against the same
## count for every other man on the list (one per man, the best ball to him),
## and the price's `space` part for each.
##
##   godot --headless --script res://tools/_crowd_pick_probe.gd -- [--seeds 1,2] [--exp Class.var=v,...]

const NEAR := 5.0

var _last := -1
## [picked: n, crowd, space], [others: n, crowd, space]
var _t := [[0, 0.0, 0.0], [0, 0.0, 0.0]]
## Picked by crowd size 0 / 1 / 2+: [n picked, n listed]
var _by := [[0, 0], [0, 0], [0, 0]]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = []
				for s in v.split(","):
					seeds.append(int(s))
			"--exp": ToolExperiments.apply(v)
	SimDecision.probe = _probe
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		var m := SimRunner.build(opts)
		_last = -1
		while not m.finished:
			m.tick()
		if _last >= 0:
			_read(m.ctx)
	SimDecision.probe = Callable()
	for k in 2:
		var r: Array = _t[k]
		print("%-7s n %5d: his own side within %.0f m of the man %.2f, space %.2f" % [
			"picked" if k == 0 else "others", r[0], NEAR, r[1] / maxf(r[0], 1), r[2] / maxf(r[0], 1)])
	for c in 3:
		print("  men with %s of their own near: %d picked of %d listed (%.1f%%)" % [
			["none", "one", "two or more"][c], _by[c][0], _by[c][1], 100.0 * _by[c][0] / maxf(_by[c][1], 1)])
	quit()


func _probe(ctx: SimContext, player: SimPlayer) -> void:
	if _last >= 0:
		_read(ctx)
	_last = player.id


func _crowd(ctx: SimContext, mate: SimPlayer, passer: int) -> int:
	var n := 0
	for q in ctx.players:
		if q.team == mate.team and q != mate and q.id != passer and q.on_pitch \
				and SimConsts.horizontal_length(q.pos - mate.pos) < NEAR:
			n += 1
	return n


func _read(ctx: SimContext) -> void:
	var pid := _last
	_last = -1
	var idx := SimDecision._last_pick
	if idx < 0 or idx >= SimDecision.candidates.size():
		return
	var picked: Dictionary = SimDecision.candidates[idx]
	if not SimDecision.is_pass(int(picked["action"])):
		return
	var best := {}
	for i in SimDecision.candidates.size():
		var c: Dictionary = SimDecision.candidates[i]
		var t := int(c.get("target", -1))
		if t < 0 or not SimDecision.is_pass(int(c["action"])):
			continue
		if not best.has(t) or float(c["success"]) > float(SimDecision.candidates[best[t]]["success"]):
			best[t] = i
	var pt := int(picked.get("target", -1))
	for t in best:
		var i: int = best[t]
		var crowd := _crowd(ctx, ctx.players[t], pid)
		var space := SimDecision.cand_parts[i * SimDecision.PARTS + SimDecision.PART_SPACE] \
			if SimDecision.cand_parts.size() >= (i + 1) * SimDecision.PARTS else 0.0
		var k := 0 if t == pt else 1
		_t[k][0] += 1
		_t[k][1] += crowd
		_t[k][2] += space
		_by[mini(crowd, 2)][1] += 1
		_by[mini(crowd, 2)][0] += 1 if t == pt else 0
