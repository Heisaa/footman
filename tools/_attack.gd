extends SceneTree
## The final third, set: attacking situations run until a shot, a loss or the
## clock, many trials each. Scored on what a good attack is judged on --
## not whether a shot came, but whether it came at the moment:
##
## - how it ended: goal, saved, missed, blocked, lost, nothing;
## - the chance taken: the engine's own price of the shot struck (`success` on
##   the SHOOT candidate, a goal probability), against the best shot it had
##   been offered in the move -- `let go` is a move that ended without a shot
##   after one priced at `LET_GO` or more was on, `late` a shot taken at under
##   `LATE` of the best one seen;
## - the keeper at the strike: metres off his line, and whether he was already
##   committed (diving) when the ball was struck, and when his dive began.
##
##   godot --headless --script res://tools/_attack.gd -- [--rows 2v1,3v2,...|all] [--trials 40]
##       [--att 1.0] [--def 0.6] [--exp Class.var=v,...] [--trace N --row NAME]

const LET_GO := 0.25
const LATE := 0.6
const ROWS := ["2v1", "3v2", "4v3", "1v1-clear", "1v1-chased", "shot-edge", "pocket", "through-ball", "cross-pullback"]

var _att := 1.0
var _def := 0.6
var _trace := -1
var _pending: SimPlayer = null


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
			"--def": _def = float(v)
			"--exp": ToolExperiments.apply(v)
			"--trace": _trace = int(v)
			"--row": trace_row = v
	if trace_row != "":
		rows = [trace_row]
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _pending = p
	print("attack, %d trials, ours %.2f v theirs %.2f" % [trials, _att, _def])
	print("  row             goal saved missed block  lost  none | shots priced scored best  let-go late | keeper off-line  committed  dive-strike")
	var tot := {"goal": 0, "n": 0}
	for r in rows:
		var res := _row(String(r), trials)
		tot["goal"] += res["goal"]
		tot["n"] += trials
	print("  all: goals %.0f%%" % [100.0 * tot["goal"] / maxf(tot["n"], 1)])
	quit()


static func make(name: String) -> SimScenario:
	if name == "4v3":
		return _four_v_three()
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


func _row(name: String, trials: int) -> Dictionary:
	var ends := {"goal": 0, "saved": 0, "missed": 0, "blocked": 0, "lost": 0, "none": 0}
	var shots := 0
	var taken_sum := 0.0
	var best_sum := 0.0
	var let_go := 0
	var late := 0
	var k_off := 0.0
	var k_committed := 0
	var k_dive_sum := 0.0
	var k_dive_n := 0
	for t in trials:
		var r := _trial(name, t)
		ends[r["end"]] += 1
		if r["shot"]:
			shots += 1
			taken_sum += r["taken"]
			best_sum += r["best"]
			if r["taken"] < LATE * r["best"]:
				late += 1
			k_off += r["k_off"]
			k_committed += 1 if r["k_committed"] else 0
			if r.has("k_dive"):
				k_dive_sum += r["k_dive"]
				k_dive_n += 1
		elif r["best"] >= LET_GO:
			let_go += 1
	var pct := func(k: String) -> String: return "%4.0f%%" % (100.0 * ends[k] / trials)
	print("  %-14s %s %s %s %s %s %s | %4d   %.2f  %.2f  %.2f  %3d  %3d  |   %.1f m      %3d%%     %+.2f s" % [name,
		pct.call("goal"), pct.call("saved"), pct.call("missed"), pct.call("blocked"), pct.call("lost"), pct.call("none"),
		shots, taken_sum / maxf(shots, 1), float(ends["goal"]) / maxf(shots, 1), best_sum / maxf(shots, 1), let_go, late,
		k_off / maxf(shots, 1), int(100.0 * k_committed / maxf(shots, 1)), k_dive_sum / maxf(k_dive_n, 1)])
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
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var best := 0.0
	var res := {"end": "none", "shot": false, "taken": 0.0, "best": 0.0}
	var shot_tick := -1
	var said := -1.0
	var limit := int(maxf(sc.seconds, 8.0) / SimConsts.DT)
	while ctx.tick_index - start < limit:
		_pending = null
		var before := ev.size()
		m.tick()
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
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			var kind := int(e["ev"])
			if t == _trace and kind == SimTelemetry.Ev.TOUCH:
				print("    t%.2f #%d %s %s" % [(ctx.tick_index - start) * SimConsts.DT, int(e["p"]),
					"ours" if ctx.players[int(e["p"])].team == team else "THEIRS", SimTelemetry.touch_name(int(e.get("kind", -1)))])
			match kind:
				SimTelemetry.Ev.WINDUP:
					var wp := ctx.players[int(e["p"])]
					if wp.team == team and wp.strike_act.has("c") and int(wp.strike_act["c"]["action"]) == SimDecision.Action.SHOOT:
						said = float(wp.strike_act["c"].get("success", 0.0))
				SimTelemetry.Ev.SHOT:
					if int(e["team"]) == team and shot_tick < 0:
						shot_tick = ctx.tick_index
						res["shot"] = true
						res["taken"] = maxf(said, 0.0)
						best = maxf(best, res["taken"])
						var gx := ctx.pitch.target_goal(team).x
						res["k_off"] = absf(keeper.pos.x - gx)
						res["k_committed"] = keeper.commit_ticks > 0 and keeper.commit_airborne
						if res["k_committed"]:
							res["k_dive"] = 0.0
				SimTelemetry.Ev.GOAL:
					done = "goal" if int(e["team"]) == team else "lost"
				SimTelemetry.Ev.SAVE:
					if shot_tick >= 0 and done == "":
						done = "saved"
				SimTelemetry.Ev.OUT_OF_PLAY:
					if done == "":
						done = "missed" if shot_tick >= 0 else "lost"
				SimTelemetry.Ev.TOUCH:
					var by := ctx.players[int(e["p"])]
					if by.team != team and done == "":
						if shot_tick >= 0:
							done = "saved" if by.is_keeper else "blocked"
						else:
							done = "lost"
		if t == _trace:
			for rec in SimDebug.between(ctx.tick_index - 1, ctx.tick_index):
				print("    t%.2f decision" % ((ctx.tick_index - start) * SimConsts.DT))
				for line in SimDebug.describe(rec).slice(0, 8):
					print("      " + line)
		if done != "":
			res["end"] = done
			break
	SimDebug.enabled = false
	res["best"] = best
	return res
