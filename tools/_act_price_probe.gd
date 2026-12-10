extends SceneTree
## Every decision a side makes in a match, priced against whether that side
## still had the ball at its next decision -- the pass that arrives, the hold
## that is not taken off him, the carry he gets to -- by action and by the
## press on him when he chose it. What each act is played for, under the same
## outcome, so prices of different acts can be compared with each other.
##
##   godot --headless --script res://tools/_act_price_probe.gd -- [--seeds 1,2] [--minutes 30]
##       [--home 1.0] [--away 1.0] [--exp Class.var=v,...] [--dump]
##
## `--dump` writes every pass as `PASS {json}`: its price's parts
## (`SimDecision.cand_parts`), onward loss, length and metres toward goal,
## gain, loss and score, whether first time or into space, the press on the
## passer and on the receiver, and its fate.
##
## A foul ends the act: kept for the side fouled, lost for the side that
## fouled. Any other restart drops it, which says nothing about the act.
##
## The press is the nearest opponent to the ball: within `NEAR` and closing on
## it at `CLOSING` m/s or more, or within `NEAR` at all, or further.

const NEAR := 4.0
const CLOSING := 3.0
const ACTS := ["HOLD", "DRIBBLE", "SET", "GROUND_PASS", "LOFTED_PASS", "THROUGH_BALL", "CROSS", "CLEAR"]

## [action, success, metres, closing, kept, team].
var _acts: Array = []
var _open := {}
var _deciding: SimPlayer = null
var _dump := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [1]
	var minutes := 30.0
	var home := 1.0
	var away := 1.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = Array(v.split(",")).map(func(x): return int(x))
			"--minutes": minutes = float(v)
			"--home": home = float(v)
			"--away": away = float(v)
			"--exp": ToolExperiments.apply(v)
			"--dump": _dump = true
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _deciding = p
	for sd in seeds:
		_match(int(sd), minutes, home, away)
	_report(home, away)
	# The hook holds this script; left set, the engine frees it twice on the way out.
	SimDecision.probe = Callable()
	quit()


func _match(seed_value: int, minutes: float, home: float, away: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = minutes
	opts.home_quality = home
	opts.away_quality = away
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	_open = {}
	while not m.finished:
		var before := ev.size()
		_deciding = null
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.TOUCH:
					# Their touch settles our open decision as lost.
					var by := ctx.players[int(e["p"])]
					_close(SimConsts.other_team(by.team), 0.0)
				SimTelemetry.Ev.FOUL:
					# The side fouled keeps it; the side that fouled gave it away.
					_close(SimConsts.other_team(int(e["team"])), 1.0)
					_close(int(e["team"]), 0.0)
				SimTelemetry.Ev.SET_PIECE:
					_close(0, -1.0)
					_close(1, -1.0)
		if _deciding != null and SimDecision._last_pick >= 0 \
				and SimDecision._last_pick < SimDecision.candidates.size() and not _deciding.is_keeper:
			_close(_deciding.team, 1.0)
			var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
			var o := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(_deciding.team))
			var d := 99.0
			var closing := 0.0
			if o != null:
				var to_ball := SimConsts.horizontal(ctx.ball.pos - o.pos)
				d = to_ball.length()
				closing = SimConsts.horizontal(o.vel).dot(to_ball / maxf(d, 1e-3))
			var extra := {}
			if _dump and SimDecision.is_pass(int(c["action"])):
				var ci := SimDecision._last_pick
				var pp := SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
				var tid := int(c.get("target", -1))
				var rd := 99.0
				if tid >= 0:
					var ro := ctx.nearest_to(ctx.players[tid].pos, SimConsts.other_team(_deciding.team))
					rd = ro.dist_to(ctx.players[tid].pos) if ro != null else 99.0
				extra = {"a": SimDecision.Action.keys()[int(c["action"])], "p": float(c["success"]),
					"parts": Array(pp), "onward": SimDecision.onward_loss(ctx, _deciding, c),
					"len": SimConsts.horizontal_length(c.get("point", ctx.ball.pos) - ctx.ball.pos),
					"ft": bool(c.get("first_time", false)), "space": bool(c.get("into_space", false)),
					"driven": bool(c.get("driven", false)), "d": d, "close": closing, "rd": rd,
					"tick": ctx.tick_index, "seed": seed_value,
					"fwd": (c.get("point", ctx.ball.pos) - ctx.ball.pos).x * ctx.pitch.attack_dir(_deciding.team),
					"gain": float(c.get("gain", 0.0)), "loss": float(c.get("loss", 0.0)),
					"score": SimDecision.score_of(ctx, _deciding, c),
					"x": ctx.ball.pos.x * ctx.pitch.attack_dir(_deciding.team)}
			_open[_deciding.team] = [SimDecision.Action.keys()[int(c["action"])], float(c.get("success", -1.0)),
				d, closing, -1.0, _deciding.team, extra]


## Settles a side's open decision: kept (1), lost (0), or dropped (-1, a
## restart, which says nothing about the act).
func _close(team: int, kept: float) -> void:
	if not _open.has(team):
		return
	var r: Array = _open[team]
	_open.erase(team)
	if kept < 0.0:
		return
	r[4] = kept
	_acts.append(r)
	if _dump and not (r[6] as Dictionary).is_empty():
		var x: Dictionary = r[6]
		x["y"] = kept
		print("PASS " + JSON.stringify(x))


func _report(home: float, away: float) -> void:
	print("decisions priced against having the ball at the side's next decision, %.1f v %.1f, both sides" % [home, away])
	var bands := [["no press", NEAR, 99.0, -99.0], ["within %.0f m" % NEAR, 0.0, NEAR, -99.0],
		["closing", 0.0, NEAR, CLOSING]]
	for act in ACTS:
		var line := "  %-13s" % act.to_lower()
		var any := false
		for b in bands:
			var n := 0
			var said := 0.0
			var got := 0.0
			for r in _acts:
				if r[0] == act and float(r[1]) >= 0.0 and float(r[2]) >= float(b[1]) \
						and float(r[2]) < float(b[2]) and float(r[3]) >= float(b[3]):
					n += 1
					said += float(r[1])
					got += float(r[4])
			any = any or n > 0
			line += " | %s n %4d %s" % [b[0], n, "said %.2f got %.2f" % [said / n, got / n] if n > 0 else "         -         "]
		if any:
			print(line)
