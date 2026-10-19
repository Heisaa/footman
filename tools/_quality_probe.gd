extends SceneTree
## What separates a good side from a poor one on the ball: per side, passes by
## kind and how many were ours next, passes a spell, how spells end, shots and
## goals, and how many passes the scoring spell held.
##
##   godot --headless --script res://tools/_quality_probe.gd -- --seeds 1,2,3 [--minutes 30] [--home 1.0] [--away 0.6]
##
## The home side is swapped to away on even seeds, so ends and kick-off even out;
## rows are by quality, not by end.

var _home_q := 1.0
var _away_q := 0.6
## [side][kind] -> [attempts, ok]
var _by_kind := [{}, {}]
var _spells := [[], []]
## Passes in spells where the side took the ball under control at least once.
var _controlled := [[], []]
## Seconds of those spells.
var _controlled_s := [0.0, 0.0]
var _shots := [0, 0]
var _goals := [0, 0]
var _goal_passes := [[], []]
var _ends := [{}, {}]
var _nutmegs := 0
## [side] last act of the side before a spell it lost: touch kind, or "duel".
var _last_act := [{}, {}]
## [side][bucket] -> [passes, ok]: the price the passer saw, by fifths.
var _price := [{}, {}]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [1]
	var minutes := 30.0
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				seeds = []
				for s in args[i + 1].split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
			"--home": _home_q = float(args[i + 1])
			"--away": _away_q = float(args[i + 1])
			"--noise": SimStrikeModel.noise_scale = float(args[i + 1])
			"--value": SimPossessionValue.value_scale = float(args[i + 1])
			"--through": SimDecision.through_scale = float(args[i + 1])
			"--damp": SimDecision.DAMP_PASSES = args[i + 1] != "off"
			"--groundfail": SimDecision.ground_fail_scale = float(args[i + 1])
	for sd in seeds:
		_run(int(sd), minutes)
	_report(seeds.size(), minutes)
	quit()


func _run(sd: int, minutes: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = minutes
	var swapped := sd % 2 == 0
	opts.home_quality = _away_q if swapped else _home_q
	opts.away_quality = _home_q if swapped else _away_q
	var m := SimRunner.build(opts)
	# Side 0 is the `--home` quality, whichever end it played.
	var side := func(team: int) -> int: return team if not swapped else 1 - team
	var ev: Array[Dictionary] = m.ctx.telemetry.events
	var said := {}
	var flying := {}
	while not m.finished:
		var before := ev.size()
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.WINDUP:
					var wp := m.ctx.players[int(e["p"])]
					if wp.strike_act.has("c"):
						said[wp.id] = float(wp.strike_act["c"].get("success", -1.0))
				SimTelemetry.Ev.PASS_ATTEMPT:
					var pid := int(e["p"])
					var price := -1.0
					if said.has(pid):
						price = said[pid]
						said.erase(pid)
					elif SimDecision._last_pick >= 0 and SimDecision._last_pick < SimDecision.candidates.size():
						var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
						if SimDecision.is_pass(int(c["action"])):
							price = float(c.get("success", -1.0))
					flying = {"side": side.call(int(e["team"])), "price": price,
						"g": int(e.get("kind", -1)) == SimTelemetry.Touch.GROUND_PASS}
				SimTelemetry.Ev.PASS_OUTCOME:
					if not flying.is_empty():
						_note_price(flying, bool(e.get("ok", false)))
						flying = {}
				SimTelemetry.Ev.POSSESSION_END, SimTelemetry.Ev.OUT_OF_PLAY:
					if not flying.is_empty():
						_note_price(flying, false)
						flying = {}
	_count_nutmegs(m.ctx)
	var passes_in := {}
	var last_end := {}
	var last_act := {}
	var controlled := {}
	for e in m.ctx.telemetry.events:
		var poss := int(e.get("poss", -1))
		match int(e["ev"]):
			SimTelemetry.Ev.TOUCH:
				var tteam := int(e.get("team", -1))
				var acts: Dictionary = last_act.get(poss, {})
				if acts.has("lost_to"):
					pass
				elif acts.has("team") and int(acts["team"]) != tteam:
					acts["lost_to"] = SimTelemetry.touch_name(int(e.get("kind", -1)))
				else:
					acts["team"] = tteam
					acts["ours"] = SimTelemetry.touch_name(int(e.get("kind", -1)))
				last_act[poss] = acts
				match int(e.get("kind", -1)):
					SimTelemetry.Touch.FIRST_TOUCH, SimTelemetry.Touch.DRIBBLE, SimTelemetry.Touch.CHEST, \
					SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.THROUGH_BALL, \
					SimTelemetry.Touch.KEEPER_THROW, SimTelemetry.Touch.THROW_IN:
						controlled[poss] = true
			SimTelemetry.Ev.DUEL:
				var da: Dictionary = last_act.get(poss, {})
				da["duel"] = true
				last_act[poss] = da
			SimTelemetry.Ev.PASS_ATTEMPT:
				var s: int = side.call(int(e["team"]))
				var k: String = SimTelemetry.TOUCH_NAMES[int(e.get("kind", 0))]
				var row: Array = _by_kind[s].get(k, [0, 0])
				row[0] += 1
				_by_kind[s][k] = row
				passes_in[poss] = int(passes_in.get(poss, 0)) + 1
			SimTelemetry.Ev.PASS_OUTCOME:
				if bool(e.get("ok", false)):
					var s: int = side.call(int(e["team"]))
					var k: String = SimTelemetry.TOUCH_NAMES[int(e.get("kind", 0))]
					var row: Array = _by_kind[s].get(k, [0, 0])
					row[1] += 1
					_by_kind[s][k] = row
			SimTelemetry.Ev.SHOT:
				_shots[side.call(int(e["team"]))] += 1
				last_end[poss] = "shot"
			SimTelemetry.Ev.GOAL:
				var s: int = side.call(int(e["team"]))
				_goals[s] += 1
				_goal_passes[s].append(int(passes_in.get(poss, 0)))
				last_end[poss] = "goal"
			SimTelemetry.Ev.OUT_OF_PLAY:
				if not last_end.has(poss):
					last_end[poss] = "out"
			SimTelemetry.Ev.FOUL:
				if not last_end.has(poss):
					last_end[poss] = "foul"
			SimTelemetry.Ev.POSSESSION_END:
				var s: int = side.call(int(e["team"]))
				var n := int(passes_in.get(poss, 0))
				_spells[s].append(n)
				if controlled.has(poss):
					_controlled[s].append(n)
					_controlled_s[s] += float(e.get("ticks", 0)) * SimConsts.DT
				var how: String = last_end.get(poss, "lost")
				_ends[s][how] = int(_ends[s].get(how, 0)) + 1
				if how == "lost":
					var la: Dictionary = last_act.get(poss, {})
					var act: String = "%s > %s%s" % [la.get("ours", "-"), la.get("lost_to", "-"), " (duel)" if la.get("duel", false) else ""]
					_last_act[s][act] = int(_last_act[s].get(act, 0)) + 1


func _count_nutmegs(ctx: SimContext) -> void:
	_nutmegs += ctx.tallies.touch.nutmegs


func _note_price(f: Dictionary, ok: bool) -> void:
	var p: float = f["price"]
	var b := "?" if p < 0.0 else "%.1f" % (minf(floorf(p * 5.0), 4.0) / 5.0)
	b = ("g" if f["g"] else "o") + b
	var row: Array = _price[f["side"]].get(b, [0, 0])
	row[0] += 1
	row[1] += 1 if ok else 0
	_price[f["side"]][b] = row


func _report(n: int, minutes: float) -> void:
	var scale := 90.0 / (minutes * n)
	if _nutmegs > 0:
		print("nutmegs %.1f a match" % (_nutmegs * scale))
	for s in 2:
		var q := _home_q if s == 0 else _away_q
		var att := 0
		var ok := 0
		var line := ""
		var kinds: Array = _by_kind[s].keys()
		kinds.sort()
		for k in kinds:
			var row: Array = _by_kind[s][k]
			att += row[0]
			ok += row[1]
			line += "  %s %d/%d %.0f%%" % [k, row[1], row[0], 100.0 * row[1] / maxf(row[0], 1)]
		var sp: Array = _spells[s]
		var tot := 0
		var five := 0
		var longest := 0
		for v in sp:
			tot += v
			if v >= 5:
				five += 1
			longest = maxi(longest, v)
		print("q %.2f  passes/90 %.0f  completed %.1f%%  shots/90 %.1f  goals/90 %.2f" % [q, att * scale, 100.0 * ok / maxf(att, 1), _shots[s] * scale, _goals[s] * scale])
		print("   by kind:%s" % line)
		print("   spells %d, passes a spell %.2f, 5+ passes %.1f%%, longest %d; ends %s" % [sp.size(), float(tot) / maxf(sp.size(), 1), 100.0 * five / maxf(sp.size(), 1), longest, str(_ends[s])])
		var cs: Array = _controlled[s]
		var ct := 0
		var c5 := 0
		var c3 := 0
		for v in cs:
			ct += v
			c5 += 1 if v >= 5 else 0
			c3 += 1 if v >= 3 else 0
		print("   controlled spells %d, passes a spell %.2f, %.1f s a spell, 3+ passes %.1f%%, 5+ passes %.1f%%" % [cs.size(), float(ct) / maxf(cs.size(), 1), _controlled_s[s] / maxf(cs.size(), 1), 100.0 * c3 / maxf(cs.size(), 1), 100.0 * c5 / maxf(cs.size(), 1)])
		print("   passes in the scoring spell %s" % str(_goal_passes[s]))
		var acts: Array = _last_act[s].keys()
		acts.sort_custom(func(a, b): return _last_act[s][a] > _last_act[s][b])
		var al := ""
		for a in acts:
			al += " %s %d," % [a, _last_act[s][a]]
		print("   lost after:%s" % al)
		var pl := ""
		var bs: Array = _price[s].keys()
		bs.sort()
		var tot_p := 0
		for b in bs:
			tot_p += _price[s][b][0]
		for b in bs:
			var row: Array = _price[s][b]
			pl += "  %s: %.0f%% of passes, %.0f%% ok" % [b, 100.0 * row[0] / maxf(tot_p, 1), 100.0 * row[1] / maxf(row[0], 1)]
		print("   priced at:%s" % pl)
