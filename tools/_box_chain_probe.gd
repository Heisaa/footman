extends SceneTree
## The chain to a ball into the box, in matches. Every outfield decision on
## the ball, by its distance from their goal: how far out their back line
## stands, whether a mate is within 3 m of it or past it, mates in their box,
## the best ball into the box listed and its success, whether it was played,
## and (inside 30 m) what was played.
##
##   godot --headless --script res://tools/_box_chain_probe.gd -- --seeds 1,2 [--minutes 30] [--home 1.0] [--away 0.6] [--exp ...]

var _pending: SimPlayer = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [1]
	var minutes := 30.0
	var hq := 1.0
	var aq := 0.6
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				seeds = []
				for s in args[i + 1].split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(args[i + 1])
			"--home": hq = float(args[i + 1])
			"--away": aq = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _pending = p
	# Bands of distance from their goal, metres.
	var bands := [20.0, 30.0, 40.0, 55.0, 200.0]
	var acc := {}
	var spells_reach := [0, 0]
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		opts.home_quality = hq
		opts.away_quality = aq
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		while not m.finished:
			_pending = null
			m.tick()
			if _pending == null or SimDecision.candidates.is_empty() or _pending.is_keeper:
				continue
			var p := _pending
			var team := p.team
			var q := hq if team == 0 else aq
			var goal := ctx.pitch.target_goal(team)
			var d := SimConsts.horizontal_length(goal - ctx.ball.pos)
			var b := 0
			while d >= bands[b]:
				b += 1
			var key := "%.1f|%d" % [q, b]
			var a: Dictionary = acc.get(key, {"n": 0, "in_box": 0, "any_in": 0, "listed": 0, "played": 0, "picks": {}, "listed_s": 0.0, "line": 0.0, "shoulder": 0})
			a["n"] += 1
			var inb := 0
			for o in ctx.players:
				if o.on_pitch and o.team == team and o.id != p.id and ctx.pitch.in_opponent_penalty_area(team, o.pos):
					inb += 1
			a["in_box"] += inb
			var dir := ctx.pitch.attack_dir(team)
			var deepest := -INF
			for oid in ctx.opponent_ids(team):
				var o := ctx.players[oid]
				if o.on_pitch and not o.is_keeper:
					deepest = maxf(deepest, o.pos.x * dir)
			var line_out := goal.x * dir - deepest
			a["line"] += line_out
			var sh := false
			for o in ctx.players:
				if o.on_pitch and o.team == team and o.id != p.id and not o.is_keeper and o.pos.x * dir > deepest - 3.0:
					sh = true
			a["shoulder"] += 1 if sh else 0
			a["any_in"] += 1 if inb > 0 else 0
			var bi := -1
			for ci in SimDecision.candidates.size():
				var c: Dictionary = SimDecision.candidates[ci]
				if SimDecision.is_pass(int(c["action"])) and c.has("point") and ctx.pitch.in_opponent_penalty_area(team, c["point"]):
					if bi < 0 or SimDecision._weights[ci] > SimDecision._weights[bi]:
						bi = ci
			var pick := SimDecision._last_pick
			if bi >= 0:
				a["listed"] += 1
				a["listed_s"] += float(SimDecision.candidates[bi]["success"])
				if pick == bi:
					a["played"] += 1
			if pick >= 0 and pick < SimDecision.candidates.size():
				var nm: String = SimDecision.Action.keys()[int(SimDecision.candidates[pick]["action"])]
				a["picks"][nm] = int(a["picks"].get(nm, 0)) + 1
			acc[key] = a
	for q in [hq, aq]:
		print("\n== side %.1f, %d seeds of %.0f minutes (%.0f match-minutes)" % [q, seeds.size(), minutes, seeds.size() * minutes])
		print("  from goal   decisions  a 90   their line out  a mate within 3 m of it or past  mates in box  any in box   box ball listed (its success)   played")
		var lo := 0.0
		for b in bands.size():
			var key := "%.1f|%d" % [q, b]
			if not acc.has(key):
				continue
			var a: Dictionary = acc[key]
			var n := float(a["n"])
			print("  %3.0f-%3.0f m   %6d   %6.1f      %4.1f m            %3.0f%%                     %.2f        %3.0f%%          %3.0f%%  (%.2f)             %4d  %s" % [lo, minf(bands[b], 105.0), a["n"],
				n * 90.0 / (seeds.size() * minutes), a["line"] / n, 100.0 * a["shoulder"] / n, a["in_box"] / n, 100.0 * a["any_in"] / n,
				100.0 * a["listed"] / n, a["listed_s"] / maxf(a["listed"], 1), a["played"], str(a["picks"]) if b <= 1 else ""])
			lo = bands[b]
	quit()
