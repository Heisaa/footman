extends SceneTree
## The take-down a long ball priced it for (`SimStrikeModel.swing_reach`): on a
## ball still arriving, a long ball past his first-time reach and inside the
## reach the touch turns him to is the take-down's alone
## (`SimPassOptions._after_touch_only`). Read in matches: how often one is on
## the list, how often it is the take-down's continuation and the take-down is
## played, and then what he does with the ball down -- that ball, kept or not,
## against the price it was given, or something else.
##
##   godot --headless --script res://tools/_after_touch_probe.gd -- [--seeds 1,2] [--minutes 90]
##       [--exp Class.var=v,...]


var _last := -1
## The take-down being followed: [stage, passer, team, mate, price, tick];
## stage 1 waits for his next decision, stage 2 for the one after his ball.
var _follow: Array = []
var _arriving := 0
var _with_after := 0
var _as_cont := 0
var _taken := 0
## [price, outcome]: "kept", "lost", "other <action>", "before"
var _rows: Array = []
var _detail: PackedStringArray = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var minutes := 90.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = []
				for s in v.split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	SimDecision.probe = _probe
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		_last = -1
		_follow = []
		while not m.finished:
			m.tick()
	SimDecision.probe = Callable()
	_report()
	quit()


func _probe(ctx: SimContext, player: SimPlayer) -> void:
	if _last >= 0:
		_read_last(ctx)
	if not _follow.is_empty():
		var stage := int(_follow[0])
		if stage == 1:
			if player.id != int(_follow[1]):
				_rows.append([_follow[4], "before, " + ("ours" if player.team == int(_follow[2]) else "theirs")])
				_follow = []
		else:
			_rows.append([_follow[4], "kept" if player.team == int(_follow[2]) else "lost"])
			_follow = []
	_last = player.id


## The decision just made, read off `SimDecision` before the next one.
func _read_last(ctx: SimContext) -> void:
	var pid := _last
	_last = -1
	var idx := SimDecision._last_pick
	if idx < 0 or idx >= SimDecision.candidates.size():
		return
	var picked: Dictionary = SimDecision.candidates[idx]
	var action := int(picked["action"])
	if not _follow.is_empty() and int(_follow[0]) == 1 and pid == int(_follow[1]):
		# That ball on his list now, its best price, and his hips off it.
		var p := ctx.players[pid]
		var mate := ctx.players[int(_follow[3])]
		var line := SimConsts.horizontal(mate.pos - ctx.ball.pos)
		var off := rad_to_deg(p.heading_dir().angle_to(line)) if line.length() > 0.1 else 0.0
		var best := -1.0
		for c in SimDecision.candidates:
			if SimDecision.is_pass(int(c["action"])) and int(c.get("target", -1)) == int(_follow[3]):
				best = maxf(best, float(c["success"]))
		var dt := float(ctx.tick_index - int(_follow[5])) * SimConsts.DT
		_detail.append("t%d #%d to #%d %.0f m: priced %.2f, hips %.0f deg off; %.2f s on, hips %.0f deg off, on the list %s, picked %s" % [
			int(_follow[5]), pid, int(_follow[3]), line.length(), float(_follow[4]), float(_follow[6]), dt, off,
			"no" if best < 0.0 else "at %.2f" % best, SimDecision.Action.keys()[action].to_lower()])
		if SimDecision.is_pass(action) and int(picked.get("target", -1)) == int(_follow[3]):
			_follow[0] = 2
		else:
			_rows.append([_follow[4], "other " + SimDecision.Action.keys()[action].to_lower()])
			_follow = []
		return
	if not SimDecision._uncontrolled:
		return
	_arriving += 1
	var after_pass := false
	for d in SimDecision._after_touch:
		if SimDecision.is_pass(int(d["action"])):
			after_pass = true
	if not after_pass:
		return
	_with_after += 1
	var cont: Dictionary = SimDecision._continuation
	if cont.is_empty() or not SimDecision.is_pass(int(cont["action"])):
		return
	_as_cont += 1
	if action != SimDecision.Action.HOLD:
		return
	_taken += 1
	var mate0 := ctx.players[int(cont.get("target", pid))]
	var line0 := SimConsts.horizontal(mate0.pos - ctx.ball.pos)
	_follow = [1, pid, ctx.players[pid].team, int(cont.get("target", -1)), float(cont["success"]), ctx.tick_index,
		rad_to_deg(ctx.players[pid].heading_dir().angle_to(line0)) if line0.length() > 0.1 else 0.0]


func _report() -> void:
	for d in _detail:
		print(d)
	print("decisions on an arriving ball %d; with a long ball only the touch buys %d; it the take-down's continuation %d; take-down played %d" % [
		_arriving, _with_after, _as_cont, _taken])
	var by := {}
	var priced := 0.0
	for r in _rows:
		var k: String = r[1]
		by[k] = int(by.get(k, 0)) + 1
		priced += float(r[0])
	for k in by:
		print("  %-24s %d" % [k, by[k]])
	var played: Array = _rows.filter(func(r: Array) -> bool: return r[1] == "kept" or r[1] == "lost")
	var said := 0.0
	var kept := 0
	for r in played:
		said += float(r[0])
		kept += 1 if r[1] == "kept" else 0
	if not played.is_empty():
		print("that ball played %d of %d: priced %.2f, kept %.2f" % [played.size(), _rows.size(),
			said / played.size(), float(kept) / played.size()])
	if not _rows.is_empty():
		print("all followed: priced %.2f" % (priced / _rows.size()))
