extends SceneTree
## What a man with the ball at his feet and nobody of theirs within `FREE`
## does, decision by decision: the act picked, and the softmax's share for
## each kind of act (pass, carry, hold), the best price of each, and the
## seconds to his next decision.
##
##   godot --headless --script res://tools/_free_pick_probe.gd -- [--seeds 1,2]
##       [--world 4] [--exp Class.var=v,...]

const FREE := 5.0

var _last := -1
var _last_free := false
## kind -> [n picked, share summed, best price summed, best score summed]
var _by := {}
var _n := 0
var _gap := 0.0
var _gaps := 0
## Per man, the tick of his last decision read here.
var _prev := {}
var _read_tick := 0
var _cands := 0.0
## His previous pick this spell, and next picks by it: {prev: {kind: n}};
## and the best scores of hold and pass by it: {prev: [n, hold, pass, carry]}
var _prev_kind := {}
var _after := {}
var _after_scores := {}
var _passes := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var world := 4
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(s): return int(s))
			"--world": world = int(v)
			"--exp": ToolExperiments.apply(v)
	SimDecision.probe = _probe
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		var m := SimRunner.build(opts)
		_last = -1
		_prev = {}
		while not m.finished:
			m.tick()
	SimDecision.probe = Callable()
	print("free at his feet: %d decisions, his next %.2f s on (%d within 3 s); candidates a decision %.1f, passes %.1f" % [
		_n, _gap / maxf(_gaps, 1), _gaps, _cands / maxf(_n, 1), _passes / maxf(_n, 1)])
	for k in ["pass", "carry", "hold", "other"]:
		if not _by.has(k):
			continue
		var r: Array = _by[k]
		print("  %-6s picked %4.0f%%  share %.2f  best price %.2f  best score %.4f" % [k, 100.0 * r[0] / maxf(_n, 1),
			r[1] / maxf(_n, 1), r[2] / maxf(_n, 1), r[3] / maxf(_n, 1)])
	for prev in _after:
		var by: Dictionary = _after[prev]
		var sc: Array = _after_scores[prev]
		var nn := maxf(sc[0], 1)
		var parts := PackedStringArray()
		for k in ["pass", "carry", "hold", "other"]:
			if by.has(k):
				parts.append("%s %.0f%%" % [k, 100.0 * int(by[k]) / nn])
		print("  after %-6s n %3d: %s; best scores hold %.4f pass %.4f carry %.4f" % [prev, sc[0], ", ".join(parts),
			sc[1] / nn, sc[2] / nn, sc[3] / nn])
	quit()


static func _kind(action: int) -> String:
	if SimDecision.is_pass(action):
		return "pass"
	if action == SimDecision.Action.DRIBBLE:
		return "carry"
	if action == SimDecision.Action.HOLD or action == SimDecision.Action.SET:
		return "hold"
	return "other"


func _probe(ctx: SimContext, player: SimPlayer) -> void:
	if _last >= 0:
		_read(ctx)
	_last = player.id
	_read_tick = ctx.tick_index
	var o := ctx.nearest_to(player.pos, SimConsts.other_team(player.team))
	_last_free = (o == null or o.dist_to(player.pos) >= FREE) \
		and ctx.ball.vel.length() <= 5.0 and SimMovement.at_his_feet(ctx, player)


func _read(ctx: SimContext) -> void:
	var pid := _last
	_last = -1
	if not _last_free:
		return
	var idx := SimDecision._last_pick
	var n := SimDecision.candidates.size()
	if idx < 0 or idx >= n or SimDecision._weights.size() != n:
		return
	_n += 1
	_cands += n
	for c in SimDecision.candidates:
		_passes += 1 if SimDecision.is_pass(int(c["action"])) else 0
	var total := 0.0
	for w in SimDecision._weights:
		total += w
	var share := {}
	var price := {}
	var score := {}
	for i in n:
		var k := _kind(int(SimDecision.candidates[i]["action"]))
		share[k] = float(share.get(k, 0.0)) + SimDecision._weights[i] / maxf(total, 1e-9)
		price[k] = maxf(float(price.get(k, 0.0)), float(SimDecision.candidates[i]["success"]))
		score[k] = maxf(float(score.get(k, -INF)), SimDecision._scores[i])
	for k in share:
		if not _by.has(k):
			_by[k] = [0, 0.0, 0.0, 0.0]
		_by[k][1] += share[k]
		_by[k][2] += price[k]
		_by[k][3] += score[k]
	var picked := _kind(int(SimDecision.candidates[idx]["action"]))
	var prev := "first"
	if _prev.has(pid) and _read_tick - int(_prev[pid]) < SimConsts.TICK_HZ and _prev_kind.has(pid):
		prev = str(_prev_kind[pid])
	if not _after.has(prev):
		_after[prev] = {}
		_after_scores[prev] = [0, 0.0, 0.0, 0.0]
	_after[prev][picked] = int(_after[prev].get(picked, 0)) + 1
	_after_scores[prev][0] += 1
	_after_scores[prev][1] += float(score.get("hold", 0.0))
	_after_scores[prev][2] += float(score.get("pass", 0.0))
	_after_scores[prev][3] += float(score.get("carry", 0.0))
	_prev_kind[pid] = picked
	if not _by.has(picked):
		_by[picked] = [0, 0.0, 0.0, 0.0]
	_by[picked][0] += 1
	# Since his own last decision here, if it was this spell on the ball.
	if _prev.has(pid) and _read_tick - int(_prev[pid]) < SimConsts.TICK_HZ * 3:
		_gap += float(_read_tick - int(_prev[pid])) * SimConsts.DT
		_gaps += 1
	_prev[pid] = _read_tick
