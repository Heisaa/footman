extends SceneTree
## Where goals come from, link by link, per team per match: the chain real
## football is read by (`docs/THE_FORMAT.md`). Possession spells, the share
## that touch the ball in their box, shots and where from, on target, blocked,
## the price at the strike and the headers' share of it, goals; and how much
## of the match the ball is in play.
##
## With `TOUCHES=1`, one `FT {json}` line a first touch: its quality, the
## press on him, the pace it left on the ball, whether his side touched next.
##
## With `SHOTS=1` in the environment, one `SHOTREC {json}` line a shot: its
## price, its parts as chosen (with `--exp SimShotOptions.keep_parts=true`),
## the strike's own aim error, where the keeper stood, and what it did.
##
## A spell is an unbroken run of one side's touches; a tackle, block or poke
## by the other side ends it and starts none. One `CHAIN {json}` line per
## match.
##
##   godot --headless --script res://tools/_goal_chain_probe.gd -- \
##       --seeds 1-4 [--minutes 90] [--home 0.8] [--away 0.8] [--exp Class.var=v,...]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var first := 1
	var last := 4
	var minutes := 90.0
	var q := [0.8, 0.8]
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				var r: PackedStringArray = args[i + 1].split("-")
				first = int(r[0])
				last = int(r[r.size() - 1])
			"--minutes": minutes = float(args[i + 1])
			"--home": q[0] = float(args[i + 1])
			"--away": q[1] = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
	for sd in range(first, last + 1):
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		opts.minutes = minutes
		opts.home_quality = q[0]
		opts.away_quality = q[1]
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var ev: Array[Dictionary] = ctx.telemetry.events
		var out := {"seed": sd, "minutes": minutes, "q": q, "ticks": 0, "live": 0}
		var side := []
		for t in 2:
			side.append({"spells": 0, "box_spells": 0, "shots": 0, "box_shots": 0, "headers": 0,
				"on_target": 0, "blocked": 0, "goals": 0, "box_goals": 0, "price": 0.0,
				"priced": 0, "goal_price": 0.0, "header_price": 0.0, "header_goals": 0})
		var spell_team := -1
		var spell_in_box := false
		var shots: Array[Dictionary] = []
		var seen := 0
		var planned := {}
		while not m.finished:
			if OS.has_environment("SHOTS"):
				for pl in ctx.players:
					if pl.strike_act.has("c") and int(pl.strike_act["c"]["action"]) == SimDecision.Action.SHOOT:
						planned[pl.id] = pl.strike_act["c"].get("parts", {})
			m.tick()
			out["ticks"] += 1
			if ctx.phase != SimConsts.Phase.SET_PIECE and ctx.phase != SimConsts.Phase.DEAD_BALL \
					and ctx.phase != SimConsts.Phase.KICKOFF:
				out["live"] += 1
			for k in range(seen, ev.size()):
				var e: Dictionary = ev[k]
				match int(e["ev"]):
					SimTelemetry.Ev.TOUCH:
						var t := int(e["team"])
						var kind := int(e["kind"])
						if SimTelemetry.is_defensive_kind(kind):
							spell_team = -1
							continue
						if t != spell_team:
							spell_team = t
							spell_in_box = false
							side[t]["spells"] += 1
						if not spell_in_box and ctx.pitch.in_opponent_penalty_area(t, e["from"]):
							spell_in_box = true
							side[t]["box_spells"] += 1
						if kind == SimTelemetry.Touch.HEADER:
							e["_header"] = true
					SimTelemetry.Ev.SHOT:
						if OS.has_environment("SHOTS"):
							e["_parts"] = planned.get(int(e["p"]), {})
						# Filled in by the referee as the ball resolves: read at the end.
						e["_box"] = ctx.pitch.in_opponent_penalty_area(int(e["team"]), e["from"])
						shots.append(e)
					SimTelemetry.Ev.SET_PIECE:
						spell_team = -1
			seen = ev.size()
		# A header at goal is logged as a header touch on the same tick.
		var headed := {}
		for e in ev:
			if bool(e.get("_header", false)):
				headed["%d:%d" % [int(e["t"]), int(e["p"])]] = true
		for s in shots:
			var d: Dictionary = side[int(s["team"])]
			var box := bool(s["_box"])
			d["shots"] += 1
			d["box_shots"] += 1 if box else 0
			var header := headed.has("%d:%d" % [int(s["t"]), int(s["p"])])
			d["headers"] += 1 if header else 0
			d["on_target"] += 1 if bool(s.get("on_target", false)) else 0
			d["blocked"] += 1 if bool(s.get("blocked", false)) else 0
			var price := float(s.get("quality", 0.0))
			if OS.has_environment("SHOTS"):
				print("SHOTREC " + JSON.stringify({"q": price, "goal": bool(s.get("goal", false)),
					"ft": bool(s.get("first_time", false)), "header": header, "dist": float(s.get("dist", 0.0)),
					"on": bool(s.get("on_target", false)), "blocked": bool(s.get("blocked", false)),
					"sigma": float(s.get("sigma", -1.0)), "koff": float(s.get("k_off", -1.0)), "parts": s.get("_parts", {})}))
			if price > 0.0:
				d["price"] += price
				d["priced"] += 1
				d["header_price"] += price if header else 0.0
			if bool(s.get("goal", false)):
				d["goals"] += 1
				d["box_goals"] += 1 if box else 0
				d["goal_price"] += price
				d["header_goals"] += 1 if header else 0
		if OS.has_environment("TOUCHES"):
			# Every first touch: its quality, the press on him, the pace it left
			# on the ball, and whether the next touch was his side's.
			for i in ev.size():
				var e: Dictionary = ev[i]
				if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e.get("kind", -1)) != SimTelemetry.Touch.FIRST_TOUCH:
					continue
				var kept := -1
				for j in range(i + 1, mini(i + 40, ev.size())):
					if int(ev[j]["ev"]) == SimTelemetry.Ev.TOUCH:
						kept = 1 if int(ev[j]["team"]) == int(e["team"]) else 0
						break
				print("FT " + JSON.stringify({"q": float(e.get("quality", -1.0)), "press": float(e.get("press", -1.0)),
					"res": float(e.get("pace", 0.0)), "kept": kept}))
		out["sides"] = side
		print("CHAIN " + JSON.stringify(out))
	quit()
