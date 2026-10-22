extends SceneTree
## What a plan looks like from the stand: the two plans against each other in
## the same match, and per side the things a watcher would name a press or a
## block by -- where the back line stands, how long and wide the side is, how
## close it gets to the man on the ball, where it wins the ball, how long its
## passes are and how many it strings together.
##
## Both plans in one match, ends swapped on alternate seeds, so the side
## difference is the plan and nothing else: same squads (the quality is the same
## both ends), same pitch, same referee, the same ninety minutes.
##
## Pressure and pass length are also split by where the ball is (thirds of the
## pitch from the side's own goal), because a side that wins the ball deep
## plays longer from there whatever its plan says. Split, a plan's own pass
## length is compared at the same depth.
##
## One `SIDE {json}` line per side per match; `tools/_plan_fingerprint_report.py`
## reads them.
##
##   godot --headless --script res://tools/_plan_fingerprint_probe.gd -- \
##       --seeds 1-8 [--minutes M] [--a press] [--b block] [--q Q] [--exp Class.var=v,...]

const SAMPLE_EVERY := 5
const PRESSED_WITHIN := 10.0
const LONG_PASS := 30.0
const SHORT_PASS := 10.0
const DECISION_SPACING := 6
## Pass kinds among the candidates.
const PASS_ACTIONS := [SimDecision.Action.GROUND_PASS, SimDecision.Action.LOFTED_PASS,
	SimDecision.Action.THROUGH_BALL, SimDecision.Action.CROSS]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var first := 1
	var last := 4
	var minutes := 90.0
	var plan_a := "press"
	var plan_b := "block"
	var q := 0.8
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				var r: PackedStringArray = args[i + 1].split("-")
				first = int(r[0])
				last = int(r[r.size() - 1])
			"--minutes": minutes = float(args[i + 1])
			"--a": plan_a = args[i + 1]
			"--b": plan_b = args[i + 1]
			"--q": q = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
	for sd in range(first, last + 1):
		# Odd seeds the first plan is at home, even seeds away.
		var names := [plan_a, plan_b] if sd % 2 == 1 else [plan_b, plan_a]
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		opts.minutes = minutes
		opts.home_quality = q
		opts.away_quality = q
		opts.home_tactics = SimTactics.by_name(names[0])
		opts.away_tactics = SimTactics.by_name(names[1])
		var m := SimRunner.build(opts)
		var sides := [_side(), _side()]
		# On the ball: what the engine itself thinks his best pass completes at.
		# At most one decision every `DECISION_SPACING` ticks, and the rng put
		# back after, as `SimPlanPick` does.
		var last_decision := [-100000]
		SimDecision.probe = func(ctx: SimContext, p: SimPlayer) -> void:
			if ctx.tick_index - int(last_decision[0]) < DECISION_SPACING:
				return
			last_decision[0] = ctx.tick_index
			_on_ball(ctx, p, sides[p.team])
		var ev: Array[Dictionary] = m.ctx.telemetry.events
		var poss_team := {}
		while not m.finished:
			var before := ev.size()
			m.tick()
			var ctx := m.ctx
			for k in range(before, ev.size()):
				_event(ctx, ev[k], sides, poss_team)
			if ctx.tick_index % SAMPLE_EVERY == 0 and ctx.in_play and ctx.possession_team >= 0:
				for t in 2:
					_shape(ctx, t, sides[t])
		SimDecision.probe = Callable()
		var stats := SimMatchStats.collect(m)
		for t in 2:
			var s: Dictionary = sides[t]
			s["seed"] = sd
			s["team"] = t
			s["plan"] = names[t]
			s["against"] = names[1 - t]
			s["goals"] = stats.goals[t]
			s["shots"] = stats.shots[t]
			s["possession"] = stats.possession[t]
			s["completion"] = stats.pass_completion(t)
			s["shot_distance"] = stats.mean_shot_distance[t]
			s["distance_km"] = stats.distance[t] / 1000.0
			print("SIDE " + JSON.stringify(s))
	quit()


static func _side() -> Dictionary:
	var s := {}
	for key in ["ip", "oop"]:
		for f in ["n", "line", "front", "length", "width", "centroid"]:
			s["%s_%s" % [key, f]] = 0.0
	for band in 3:
		s["press_n_%d" % band] = 0.0
		s["press_near_%d" % band] = 0.0
		s["press_count_%d" % band] = 0.0
		s["step_up_%d" % band] = 0.0
		s["phase_%d" % band] = 0.0
		for f in ["at", "station", "to_ball", "n"]:
			s["front3_%s_%d" % [f, band]] = 0.0
		s["pass_n_%d" % band] = 0.0
		s["pass_len_%d" % band] = 0.0
		s["pass_fwd_%d" % band] = 0.0
		s["pass_long_%d" % band] = 0.0
	for f in ["passes", "pass_len", "pass_fwd", "pass_long", "pass_short", "lofted", "through", "cross",
			"spells", "spell_ticks", "spell_start", "spell_gained", "won_high", "won_own_third",
			"spell_passes", "spells_3plus", "shot_spells", "opp_passes_high", "def_actions_high",
			"challenges"]:
		s[f] = 0.0
	for b in 3:
		s["dec_n_%d" % b] = 0.0
		s["dec_best_%d" % b] = 0.0
		s["dec_safe2_%d" % b] = 0.0
		s["dec_none_%d" % b] = 0.0
		s["dec_fwd_%d" % b] = 0.0
	for cause in END_CAUSES:
		s["end_" + cause] = 0.0
	return s


## How a spell ended, read off the last thing of note inside it.
const END_CAUSES := ["shot", "pass_lost", "pass_loose", "duel_lost", "out", "foul", "other"]


## Depth of a point from this side's own goal, 0 at its goal line.
static func _depth(ctx: SimContext, team: int, at: Vector3) -> float:
	return at.x * ctx.pitch.attack_dir(team) + ctx.pitch.half_length


static func _band(ctx: SimContext, depth: float) -> int:
	return clampi(int(depth / (ctx.pitch.half_length * 2.0) * 3.0), 0, 2)


static func _shape(ctx: SimContext, t: int, s: Dictionary) -> void:
	var depths := PackedFloat32Array()
	var lo_z := INF
	var hi_z := -INF
	for pid in ctx.team_players[t]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		depths.append(_depth(ctx, t, p.pos))
		lo_z = minf(lo_z, p.pos.z)
		hi_z = maxf(hi_z, p.pos.z)
	if depths.size() < 6:
		return
	depths.sort()
	var line := (depths[0] + depths[1] + depths[2] + depths[3]) / 4.0
	var total := 0.0
	for d in depths:
		total += d
	var key := "ip" if ctx.possession_team == t else "oop"
	s[key + "_n"] += 1.0
	s[key + "_line"] += line
	s[key + "_front"] += depths[depths.size() - 1]
	s[key + "_length"] += depths[depths.size() - 1] - line
	s[key + "_width"] += hi_z - lo_z
	s[key + "_centroid"] += total / float(depths.size())
	# Pressure on their man on the ball, by where he is on our pitch.
	if ctx.possession_team == t or ctx.possession_player < 0:
		return
	var carrier := ctx.players[ctx.possession_player]
	# A keeper with the ball in his hands is not pressed, he is waited for.
	if carrier.is_keeper:
		return
	var band := _band(ctx, _depth(ctx, t, carrier.pos))
	# Our front three, where they are and where the shape asked them to be.
	var fronts: Array[SimPlayer] = []
	for pid in ctx.team_players[t]:
		var p := ctx.players[pid]
		if p.on_pitch and not p.is_keeper:
			fronts.append(p)
	fronts.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool: return _depth(ctx, t, a.pos) > _depth(ctx, t, b.pos))
	for i in mini(3, fronts.size()):
		s["front3_at_%d" % band] += _depth(ctx, t, fronts[i].pos)
		s["front3_station_%d" % band] += _depth(ctx, t, SimShape.shape_position(ctx, fronts[i]))
		s["front3_to_ball_%d" % band] += fronts[i].dist_to(carrier.pos)
	s["front3_n_%d" % band] += float(mini(3, fronts.size()))
	# The press's own step-up at this moment, and how much the side is still
	# the side that had the ball (`SimContext.shape_phase`).
	var ball_c := ctx.pitch.orient(t, ctx.shape_ball)
	var phase := ctx.shape_phase_of(t)
	s["step_up_%d" % band] += SimShape.press_step_up(ctx.tactics(t), ctx.pitch, ball_c.x, phase)
	s["phase_%d" % band] += phase
	var nearest := INF
	var count := 0
	for pid in ctx.team_players[t]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		var d := p.dist_to(carrier.pos)
		nearest = minf(nearest, d)
		if d <= PRESSED_WITHIN:
			count += 1
	s["press_n_%d" % band] += 1.0
	s["press_near_%d" % band] += nearest
	s["press_count_%d" % band] += float(count)


static func _event(ctx: SimContext, e: Dictionary, sides: Array, poss_team: Dictionary) -> void:
	var kind: int = e["ev"]
	var poss: int = int(e.get("poss", -1))
	match kind:
		SimTelemetry.Ev.SHOT:
			_last(poss_team, poss, "shot")
		SimTelemetry.Ev.PASS_ATTEMPT:
			_last(poss_team, poss, "pass_loose")
		SimTelemetry.Ev.PASS_OUTCOME:
			_last(poss_team, poss, "other" if bool(e.get("ok", false)) else "pass_lost", true)
		SimTelemetry.Ev.DUEL:
			_last(poss_team, poss, "duel_lost")
		SimTelemetry.Ev.OUT_OF_PLAY:
			_last(poss_team, poss, "out")
		SimTelemetry.Ev.FOUL:
			_last(poss_team, poss, "foul")
		SimTelemetry.Ev.TOUCH:
			_last(poss_team, poss, "other")
	match kind:
		SimTelemetry.Ev.PASS_ATTEMPT:
			var t: int = e["team"]
			var s: Dictionary = sides[t]
			var from: Vector3 = e["from"]
			var to: Vector3 = e["to"]
			var length := Vector2(to.x - from.x, to.z - from.z).length()
			var fwd := (to.x - from.x) * ctx.pitch.attack_dir(t)
			var band := _band(ctx, _depth(ctx, t, from))
			var long := 1.0 if length >= LONG_PASS else 0.0
			s["passes"] += 1.0
			s["pass_len"] += length
			s["pass_fwd"] += fwd
			s["pass_long"] += long
			s["pass_short"] += 1.0 if length < SHORT_PASS else 0.0
			s["pass_n_%d" % band] += 1.0
			s["pass_len_%d" % band] += length
			s["pass_fwd_%d" % band] += fwd
			s["pass_long_%d" % band] += long
			match int(e.get("kind", -1)):
				SimTelemetry.Touch.LOFTED_PASS: s["lofted"] += 1.0
				SimTelemetry.Touch.THROUGH_BALL: s["through"] += 1.0
				SimTelemetry.Touch.CROSS: s["cross"] += 1.0
			var pid: int = int(e.get("poss", -1))
			poss_team[pid] = [t, int(poss_team.get(pid, [t, 0, 0])[1]) + 1, int(poss_team.get(pid, [t, 0, 0])[2])]
			# PPDA's numerator: their passes in the 60% of the pitch nearest
			# their own goal, which is where a press is meant to stop them.
			if _depth(ctx, t, from) < ctx.pitch.half_length * 2.0 * 0.6:
				sides[1 - t]["opp_passes_high"] += 1.0
		SimTelemetry.Ev.SHOT:
			var pid: int = int(e.get("poss", -1))
			var t: int = e["team"]
			var cur: Array = poss_team.get(pid, [t, 0, 0])
			poss_team[pid] = [t, cur[1], 1]
		SimTelemetry.Ev.DUEL:
			if not bool(e.get("challenge", false)):
				return
			var winner: int = e["team"]
			var challenger := winner if bool(e.get("challenger_won", false)) else 1 - winner
			var at: Vector3 = e["pos"]
			sides[challenger]["challenges"] += 1.0
			# PPDA's denominator: our challenges in their 60%.
			if _depth(ctx, 1 - challenger, at) < ctx.pitch.half_length * 2.0 * 0.6:
				sides[challenger]["def_actions_high"] += 1.0
		SimTelemetry.Ev.TOUCH:
			var tk: int = int(e.get("kind", -1))
			if SimTelemetry.is_defensive_kind(tk):
				var t: int = e["team"]
				var at: Vector3 = e["from"]
				if _depth(ctx, 1 - t, at) < ctx.pitch.half_length * 2.0 * 0.6:
					sides[t]["def_actions_high"] += 1.0
		SimTelemetry.Ev.POSSESSION_END:
			var t: int = e["team"]
			var s: Dictionary = sides[t]
			var from: Vector3 = e["from"]
			var dir: float = e["dir"]
			var start := from.x * dir + ctx.pitch.half_length
			var pid: int = int(e.get("poss", -1))
			var info: Array = poss_team.get(pid, [t, 0, 0])
			s["spells"] += 1.0
			s["spell_ticks"] += float(e["ticks"])
			s["spell_start"] += start
			s["spell_gained"] += float(e["gained"])
			s["spell_passes"] += float(info[1])
			if int(info[1]) >= 3:
				s["spells_3plus"] += 1.0
			if int(info[2]) > 0:
				s["shot_spells"] += 1.0
			if start > ctx.pitch.half_length * 2.0 * 2.0 / 3.0:
				s["won_high"] += 1.0
			elif start < ctx.pitch.half_length * 2.0 / 3.0:
				s["won_own_third"] += 1.0
			var cause: String = poss_team.get(-pid - 2, "other")
			if cause == "pass_loose" and int(info[1]) == 0:
				cause = "other"
			s["end_" + cause] += 1.0
			poss_team.erase(pid)
			poss_team.erase(-pid - 2)


## The last thing of note in spell `poss`, under the key `-poss - 2` so it sits
## beside the spell's own entry. A pass in flight is "pass_loose" until its
## outcome; a pass that arrived hands the question back to whatever comes next.
static func _last(poss_team: Dictionary, poss: int, cause: String, completed := false) -> void:
	if poss < 0:
		return
	var key := -poss - 2
	# A touch after a pass or a duel is the play going on, or the kick itself;
	# it only overwrites a touch or nothing. A completed pass arrives as
	# "other" by way of `_event` and does overwrite.
	if cause == "other" and poss_team.has(key) and poss_team[key] != "other" and not completed:
		return
	poss_team[key] = cause


## Thresholds on the engine's own `success` for a pass candidate.
const SAFE := 0.8


static func _on_ball(ctx: SimContext, p: SimPlayer, s: Dictionary) -> void:
	if p.is_keeper or not ctx.in_play:
		return
	var state := ctx.rng.get_state()
	var options := SimDecision.options_for(ctx, p)
	ctx.rng.set_state(state)
	var band := _band(ctx, _depth(ctx, p.team, p.pos))
	var dir := ctx.pitch.attack_dir(p.team)
	var best := 0.0
	var safe := 0
	var safe_fwd := 0
	for c in options:
		if not int(c["action"]) in PASS_ACTIONS:
			continue
		var ok: float = float(c.get("success", 0.0))
		best = maxf(best, ok)
		if ok >= SAFE:
			safe += 1
			var end: Vector3 = c["end"]
			if (end.x - p.pos.x) * dir > 3.0:
				safe_fwd += 1
	s["dec_n_%d" % band] += 1.0
	s["dec_best_%d" % band] += best
	s["dec_safe2_%d" % band] += 1.0 if safe >= 2 else 0.0
	s["dec_none_%d" % band] += 1.0 if safe == 0 else 0.0
	s["dec_fwd_%d" % band] += 1.0 if safe_fwd > 0 else 0.0
	_shadows(ctx, p, s)


## The cover shadow: for each teammate a pass away, whether an opponent stands
## in the lane, who he is, what the teammate is doing about it, and how far the
## teammate would have to step sideways for the lane to open with everyone
## else where they are.
const SHADOW_MIN := 6.0
const SHADOW_MAX := 20.0
const SHADOW_LANE := 2.0
const SHADOW_STEPS := [1.0, 2.0, 3.0, 5.0]


static func _shadows(ctx: SimContext, p: SimPlayer, s: Dictionary) -> void:
	var ball := p.pos
	for mid in ctx.teammate_ids(p.team):
		var mate := ctx.players[mid]
		if mid == p.id or not mate.on_pitch or mate.is_keeper:
			continue
		var d := mate.dist_to(ball)
		if d < SHADOW_MIN or d > SHADOW_MAX:
			continue
		_add(s, "sh_in_range")
		var blocker := _blocker(ctx, p.team, ball, mate.pos)
		if blocker == null:
			_add(s, "sh_open")
			continue
		_add(s, "sh_blocked")
		_add(s, "sh_by_" + SimMovement.ERRAND_NAMES[blocker.errand].to_lower())
		# The man on the ball shadows a wide arc from a metre or two, and no
		# step by the receiver gets out of it; counted, then set aside.
		if blocker.dist_to(ball) < 4.0:
			_add(s, "sh_blocker_on_ball")
			continue
		_add(s, "sh_off_ball")
		if blocker.dist_to(mate.pos) < 4.0:
			_add(s, "sh_blocker_on_him")
		else:
			_add(s, "sh_blocker_between")
		_add(s, "sh_mate_" + SimOffBall.KIND_NAMES[SimOffBall.intent_of(ctx, mate)])
		if SimConsts.horizontal_length(mate.vel) < 1.0:
			_add(s, "sh_mate_still")
		if mate.dist_to(mate.move_target) < mate.move_deadband:
			_add(s, "sh_mate_settled")
		var lane := SimConsts.horizontal(mate.pos - ball).normalized()
		var side := Vector3(-lane.z, 0.0, lane.x)
		var found := false
		for step in SHADOW_STEPS:
			for sign in [-1.0, 1.0]:
				if not found and _blocker(ctx, p.team, ball, mate.pos + side * step * sign) == null:
					_add(s, "sh_step_%d" % int(step))
					found = true
		if not found:
			_add(s, "sh_step_more")


static func _blocker(ctx: SimContext, team: int, from: Vector3, to: Vector3) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := SHADOW_LANE
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		var ab := SimConsts.horizontal(to - from)
		var ap := SimConsts.horizontal(o.pos - from)
		var t: float = clampf(ap.dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var dd := (ap - ab * t).length()
		if dd < best_d:
			best_d = dd
			best = o
	return best


static func _add(s: Dictionary, key: String) -> void:
	s[key] = float(s.get(key, 0.0)) + 1.0
