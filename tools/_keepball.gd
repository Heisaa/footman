extends SceneTree
## Keep-ball drills: a few of ours on the ball against fewer of theirs, nobody
## else on the pitch but the keepers, run until they lose it or the clock
## runs out. The skill lab: what a good side does with the ball in a small,
## set situation, many trials at a time.
##
##   godot --headless --script res://tools/_keepball.gd -- [--drill rondo|4v2|3v1|3v2|all] [--trials 40]
##       [--att 1.0] [--def 0.6] [--seconds 12] [--exp Class.var=v,...] [--trace N]
##       [--set first_touch=0.4,...]: those attributes of ours, after `--att`
##       [--def-set positioning=0.3,...]: theirs, the keeper's apart, after `--def`
##       [--acts on]: every decision of ours priced against whether we had the
##       ball at our next decision (`_report_acts`), by action and the press on it
##       [--dump on]: every pass as `PASS {json}`, its price's parts and, from the
##       wind-up, the press on it (`_press_at`), and how it was lost
##
## Per drill: the share of trials kept to the clock, mean seconds kept,
## passes completed a trial, pass completion, and how the lost ones went --
## our last act and their winning one.

var _trace := -1
var _draw := -1
var _list := false
## Every pass the attackers played, all drills: [price, arrived].
var _calib: Array = []
var _dump := false
## `--acts`: every decision of ours, [action, success, press metres, closing,
## challenge, kept], and the one still open, and who is deciding this tick.
var _acts_on := false
var _acts: Array = []
var _act_open: Array = []
var _deciding: SimPlayer = null


var _sets := {}
var _def_sets := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var drill := "all"
	var trials := 40
	var att := 1.0
	var def := 0.6
	var seconds := 12.0
	for i in args.size() - 1:
		match args[i]:
			"--drill": drill = args[i + 1]
			"--trials": trials = int(args[i + 1])
			"--att": att = float(args[i + 1])
			"--def": def = float(args[i + 1])
			"--seconds": seconds = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
			"--trace": _trace = int(args[i + 1])
			"--draw": _draw = int(args[i + 1])
			"--list": _list = args[i + 1] != "off"
			"--dump": _dump = args[i + 1] != "off"
			"--acts": _acts_on = args[i + 1] != "off"
			"--set":
				for kv in args[i + 1].split(","):
					var pair: PackedStringArray = kv.split("=")
					_sets[pair[0]] = float(pair[1])
			"--def-set":
				for kv in args[i + 1].split(","):
					var pair: PackedStringArray = kv.split("=")
					_def_sets[pair[0]] = float(pair[1])
	var names := ["rondo", "4v2", "3v1", "3v2"] if drill == "all" else [drill]
	print("keep-ball, %d trials, ours %.2f v theirs %.2f, %.0f s" % [trials, att, def, seconds])
	print("  drill    kept   secs  passes  compl   lost by (ours > theirs)")
	if _acts_on:
		SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _deciding = p
		SimCarryOptions.debug_parts = true
	for n in names:
		_drill(n, trials, att, def, seconds)
	_report_calib()
	_report_acts()
	quit()


static func make(name: String) -> SimScenario:
	match name:
		"rondo":
			return SimScenarios.rondo()
		"4v2":
			return _open(name, 4, 2, 9.0)
		"3v1":
			return _open(name, 3, 1, 8.0)
		"3v2":
			return _open(name, 3, 2, 10.0)
	return null


## `n` of ours spread round the ball in midfield at `spread` metres, `m` of
## theirs between them and goal, closing. Midfielders first, then whoever.
static func _open(name: String, n: int, m: int, spread: float) -> SimScenario:
	var sc := SimScenario.new()
	sc.name = name
	sc.title = "%d of ours keeping it from %d" % [n, m]
	sc.attacking_team = SimConsts.TEAM_HOME
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var at := Vector3(-4.0 * dir, 0.0, 0.0)
		var ours := (SimScenarios._of_role(ctx, team, SimRole.CM) + SimScenarios._of_role(ctx, team, SimRole.DM)
			+ SimScenarios._of_role(ctx, team, SimRole.AM) + SimScenarios._of_role(ctx, team, SimRole.FB)
			+ SimScenarios._of_role(ctx, team, SimRole.CB)).slice(0, n)
		s.settle(ctx, at, ours[0])
		ours[0].pos = at - Vector3(dir * 0.6, 0.0, 0.0)
		SimScenarios._face(ours[0], at + Vector3(dir * 5.0, 0.0, 0.0))
		for i in range(1, ours.size()):
			# Fanned ahead of and beside the ball, never behind it in a line.
			var angle := lerpf(-1.35, 1.35, float(i - 1) / maxf(ours.size() - 2, 1))
			var p: SimPlayer = ours[i]
			p.pos = at + Vector3(cos(angle) * dir, 0.0, sin(angle)) * spread
			SimScenarios._face(p, at)
		var opp := SimConsts.other_team(team)
		var theirs := (SimScenarios._of_role(ctx, opp, SimRole.CM) + SimScenarios._of_role(ctx, opp, SimRole.ST)
			+ SimScenarios._of_role(ctx, opp, SimRole.AM)).slice(0, m)
		for i in theirs.size():
			var q: SimPlayer = theirs[i]
			q.pos = at + Vector3(dir * 5.0, 0.0, -2.5 + 5.0 * float(i) / maxf(m - 1, 1) if m > 1 else 0.0)
			SimScenarios._face(q, at)
		SimScenarios._only(ctx, ours + theirs)
		ctx.offside_on = false
		ctx.update_possession()
	return sc


func _drill(name: String, trials: int, att: float, def: float, seconds: float) -> void:
	var kept := 0
	var secs := 0.0
	var passes := 0
	var attempts := 0
	var how := {}
	var lost_trials := []
	var nutmegs := 0
	for t in trials:
		var sc := make(name)
		var opts := SimRunner.Options.new()
		opts.seed_value = 7001 + t
		opts.minutes = 90.0
		opts.home_quality = att
		opts.away_quality = def
		opts.scenario = sc
		if t == _trace:
			SimDebug.enabled = true
			SimDebug.reset()
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var team := sc.attacking_team
		# One attribute of ours moved, everything else as `--att` drew it.
		for p in ctx.players:
			if p.team == team:
				for a in _sets:
					p.attrs.set(a, _sets[a])
			elif not p.is_keeper and not _def_sets.is_empty():
				for a in _def_sets:
					p.attrs.set(a, _def_sets[a])
				p.refresh_caps()
		var ev: Array[Dictionary] = ctx.telemetry.events
		var start := ctx.tick_index
		var ours := "-"
		var lost := ""
		var end_ticks := int(seconds / SimConsts.DT)
		var frames := []
		var target := -1
		var said := {}
		var said_parts := {}
		var flying := -1.0
		var flying_parts: Array = []
		var pass_tick := 0
		var flying_aim := Vector3.ZERO
		_act_open = []
		_deciding = null
		while ctx.tick_index - start < end_ticks and lost == "":
			var before := ev.size()
			m.tick()
			if _acts_on and _deciding != null:
				if _deciding.team == team and SimDecision._last_pick >= 0 \
						and SimDecision._last_pick < SimDecision.candidates.size():
					_close_act(1.0)
					var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
					var press := _press_on(ctx, _deciding)
					_act_open = [int(c["action"]), float(c.get("success", -1.0)), press[0], press[1],
						ctx.challenge_on(_deciding), c.get("parts", {}), SimDecision.onward_loss(ctx, _deciding, c),
						"%s/%d" % [name, t], _deciding.id]
				_deciding = null
			if t == _draw and (ctx.tick_index - start) % 15 == 0:
				frames.append(ToolBoard.snapshot(ctx, target))
			if t == _trace and ctx.ball.intended_target < 0 and (ctx.tick_index - start) % 4 == 0 \
					and ctx.ball.last_touch_player >= 0:
				var hp := ctx.players[ctx.ball.last_touch_player]
				var opp := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(hp.team))
				var hb := SimConsts.horizontal(ctx.ball.pos - hp.pos)
				print("      ball %.1f m/s, %.2f m from #%d (%s, %.1f m/s, ball %3.0f deg off his facing), nearest of theirs #%d %.2f m from it, %.2f m from him" % [
					SimConsts.horizontal_length(ctx.ball.vel), hb.length(), hp.id, SimMovement.ERRAND_NAMES[hp.errand],
					SimConsts.horizontal_length(hp.vel), rad_to_deg(SimConsts.horizontal(hp.heading_dir()).angle_to(hb)) if hb.length() > 0.05 else 0.0,
					opp.id if opp != null else -1, opp.dist_to(ctx.ball.pos) if opp != null else 99.0,
					opp.dist_to(hp.pos) if opp != null else 99.0])
			if t == _trace and ctx.ball.intended_target >= 0 and (ctx.tick_index - start) % 6 == 0:
				var r := ctx.players[ctx.ball.intended_target]
				var b := ctx.ball
				var to_b := SimConsts.horizontal(b.pos - r.pos)
				print("      rec #%d d %.2f ball %.1f m/s  him %.1f m/s  off-facing %3.0f deg  arc %d ready %d height %d  errand %s" % [
					r.id, to_b.length(), SimConsts.horizontal_length(b.vel), SimConsts.horizontal_length(r.vel),
					rad_to_deg(SimConsts.horizontal(r.heading_dir()).angle_to(to_b)) if to_b.length() > 0.05 else 0.0,
					int(SimDuel.in_reach_arc(r, b.pos)), int(SimDuel._ready_for(ctx, r)),
					int(SimTouch.playable_height(r, b.pos.y)), SimMovement.ERRAND_NAMES[r.errand]])
				var mt := SimConsts.horizontal(r.move_target)
				var bdir := SimConsts.horizontal(b.vel).normalized()
				var rel := mt - SimConsts.horizontal(b.pos)
				print("        target %.1f m from him, %.2f m off the ball's line, %.1f m along it; cap %.1f; for %d; led %s; point %.1f m off line" % [
					SimConsts.horizontal_length(mt - r.pos), (rel - bdir * rel.dot(bdir)).length(), rel.dot(bdir),
					r.move_speed_cap, ctx.receive_for, str(ctx.receive_through != Vector3.ZERO),
					((ctx.receive_point - SimConsts.horizontal(b.pos)) - bdir * (ctx.receive_point - SimConsts.horizontal(b.pos)).dot(bdir)).length()])
			if t == _trace:
				for rec in SimDebug.between(ctx.tick_index - 1, ctx.tick_index):
					print("    t%.2f decision" % ((ctx.tick_index - start) * SimConsts.DT))
					for line in SimDebug.describe(rec).slice(0, 8):
						print("      " + line)
			for k in range(before, ev.size()):
				var e: Dictionary = ev[k]
				match int(e["ev"]):
					SimTelemetry.Ev.TOUCH:
						var kind := SimTelemetry.touch_name(int(e.get("kind", -1)))
						if flying >= 0.0 and int(e["p"]) != ctx.ball.last_touch_player or (flying >= 0.0 and int(e["t"]) > 0 and false):
							pass
						if flying >= 0.0 and ctx.players[int(e["p"])].team != team:
							_calib.append([flying, 0.0])
							if _dump and not flying_parts.is_empty():
								var rcv := ctx.players[ctx.ball.intended_target] if ctx.ball.intended_target >= 0 else null
								print("PASS " + JSON.stringify({"p": flying, "y": 0, "parts": flying_parts, "how": kind, "drill": name, "trial": t,
									"ball_y": ctx.ball.pos.y, "rec_d": rcv.dist_to(ctx.ball.pos) if rcv != null else -1.0,
									"aim_d": SimConsts.horizontal_length(ctx.ball.pos - flying_aim),
									"at": SimConsts.horizontal_length(ctx.ball.pos - ctx.ball.last_touch_pos), "secs": float(ctx.tick_index - pass_tick) * SimConsts.DT}))
							flying = -1.0
						elif flying >= 0.0 and int(e.get("kind", -1)) != SimTelemetry.Touch.GROUND_PASS \
								and int(e.get("kind", -1)) != SimTelemetry.Touch.THROUGH_BALL \
								and int(e.get("kind", -1)) != SimTelemetry.Touch.LOFTED_PASS:
							_calib.append([flying, 1.0])
							if _dump and not flying_parts.is_empty():
								print("PASS " + JSON.stringify({"p": flying, "y": 1, "parts": flying_parts, "how": "", "drill": name,
									"at": SimConsts.horizontal_length(ctx.ball.pos - ctx.ball.last_touch_pos)}))
							flying = -1.0
						if _acts_on and ctx.players[int(e["p"])].team != team:
							_close_act(0.0)
						if ctx.players[int(e["p"])].team == team:
							ours = kind
						elif lost == "":
							lost = "%s > %s" % [ours, kind]
						if t == _trace:
							print("    t%.2f #%d %s %s" % [(ctx.tick_index - start) * SimConsts.DT, int(e["p"]),
								"ours" if ctx.players[int(e["p"])].team == team else "THEIRS", kind])
					SimTelemetry.Ev.WINDUP:
						var wp := ctx.players[int(e["p"])]
						if wp.team == team and wp.strike_act.has("c"):
							said[wp.id] = float(wp.strike_act["c"].get("success", -1.0))
							var ci := SimDecision.candidates.find(wp.strike_act["c"])
							# The keeper's priced list leaves no parts.
							if ci >= 0 and SimDecision.cand_parts.size() >= (ci + 1) * SimDecision.PARTS:
								var pp := SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
								said_parts[wp.id] = [pp[0], pp[1], pp[2], pp[3], pp[4],
									int(wp.strike_act["c"]["action"]), bool(wp.strike_act["c"].get("into_space", false)),
									bool(wp.strike_act["c"].get("driven", false)),
									SimConsts.horizontal_length(wp.strike_act["c"].get("point", wp.pos) - wp.pos)]
								said_parts[wp.id].append_array(_press_at(ctx, wp))
					SimTelemetry.Ev.PASS_ATTEMPT:
						target = int(e.get("target", -1))
						if int(e["team"]) == team:
							attempts += 1
							var pid := int(e["p"])
							flying = -1.0
							flying_parts = []
							pass_tick = ctx.tick_index
							flying_aim = e.get("to", Vector3.ZERO)
							if said.has(pid):
								flying = said[pid]
								said.erase(pid)
								flying_parts = said_parts.get(pid, [])
								said_parts.erase(pid)
							elif SimDecision._last_pick >= 0 and SimDecision._last_pick < SimDecision.candidates.size():
								var lc: Dictionary = SimDecision.candidates[SimDecision._last_pick]
								if SimDecision.is_pass(int(lc["action"])):
									flying = float(lc.get("success", -1.0))
					SimTelemetry.Ev.PASS_OUTCOME:
						if int(e["team"]) == team and bool(e.get("ok", false)):
							passes += 1
					SimTelemetry.Ev.OUT_OF_PLAY:
						if _acts_on:
							_close_act(0.0)
						if lost == "":
							lost = "%s > out" % ours
					SimTelemetry.Ev.FOUL:
						if lost == "" and int(e.get("team", -1)) == team:
							lost = "%s > foul" % ours
		SimDebug.enabled = false
		if t == _draw:
			frames.append(ToolBoard.snapshot(ctx, target))
			ToolBoard.view_center = Vector2(-4.0, 0.0)
			ToolBoard.view_half = Vector2(25.0, 17.0)
			ToolBoard.px = 14.0
			var path := "res://runs/story/keepball_%s_t%d.png" % [name, t]
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://runs/story"))
			ToolBoard.sheet(ctx, frames, path)
			print("    drew %s (%s)" % [ProjectSettings.globalize_path(path), lost])
		nutmegs += ctx.tallies.touch.nutmegs
		var held := float(ctx.tick_index - start) * SimConsts.DT
		secs += held
		if lost == "":
			kept += 1
		else:
			how[lost] = int(how.get(lost, 0)) + 1
			lost_trials.append("%d:%s@%.1f" % [t, lost, held])
	var keys := how.keys()
	keys.sort_custom(func(a, b): return how[a] > how[b])
	var hl := ""
	for k in keys.slice(0, 5):
		hl += " %s %d," % [k, how[k]]
	print("  %-6s  %3.0f%%  %5.1f  %5.1f  %4.0f%%  %s" % [name, 100.0 * kept / trials, secs / trials,
		float(passes) / trials, 100.0 * passes / maxf(attempts, 1), hl])
	if nutmegs > 0:
		print("          nutmegs %d" % nutmegs)
	if _list:
		print("          lost: %s" % ", ".join(lost_trials))


## `--acts`: settles the decision still open as kept (1) or lost (0).
func _close_act(kept: float) -> void:
	if _act_open.is_empty():
		return
	var r: Array = _act_open.slice(0, 5) + [kept]
	if _dump:
		print("ACT " + JSON.stringify({"a": SimDecision.Action.keys()[int(r[0])], "p": r[1], "d": r[2], "close": r[3],
			"chal": r[4], "y": kept, "parts": _act_open[5], "onward": _act_open[6], "trial": _act_open[7], "who": _act_open[8]}))
	_acts.append(r)
	_act_open = []


## The nearest opponent to the ball: his distance from it and his pace toward it.
static func _press_on(ctx: SimContext, p: SimPlayer) -> Array:
	var o := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(p.team))
	if o == null:
		return [99.0, 0.0]
	var to_ball := SimConsts.horizontal(ctx.ball.pos - o.pos)
	return [to_ball.length(), SimConsts.horizontal(o.vel).dot(to_ball / maxf(to_ball.length(), 1e-3))]


## `--acts`: price against the ball being ours at our next decision, by action
## and by the press on him when he chose it.
func _report_acts() -> void:
	if _acts.is_empty():
		return
	print("  every decision of ours: price against having the ball at our next decision")
	var bands := [["no press", 4.0, 99.0, -99.0], ["press 2-4 m", 2.0, 4.0, -99.0],
		["press <2 m", 0.0, 2.0, -99.0], ["<4 m closing 3+", 0.0, 4.0, 3.0]]
	for act in [SimDecision.Action.HOLD, SimDecision.Action.DRIBBLE, SimDecision.Action.SET,
			SimDecision.Action.GROUND_PASS, SimDecision.Action.LOFTED_PASS]:
		var line := "    %-12s" % SimDecision.Action.keys()[act].to_lower()
		for b in bands:
			var n := 0
			var said := 0.0
			var got := 0.0
			for r in _acts:
				if int(r[0]) == act and float(r[1]) >= 0.0 and float(r[2]) >= float(b[1]) \
						and float(r[2]) < float(b[2]) and float(r[3]) >= float(b[3]):
					n += 1
					said += float(r[1])
					got += float(r[5])
			line += " | %s n %4d %s" % [b[0], n, "said %.2f got %.2f" % [said / n, got / n] if n > 0 else "        -        "]
		print(line)


## The press on a strike being wound up, appended to `--dump`'s parts: the
## nearest opponent's distance from the ball, his pace toward it, the wind-up's
## seconds, and the ball's angle off the striker's hips.
static func _press_at(ctx: SimContext, wp: SimPlayer) -> Array:
	var o := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(wp.team))
	var d := 99.0
	var closing := 0.0
	if o != null:
		var to_ball := SimConsts.horizontal(ctx.ball.pos - o.pos)
		d = to_ball.length()
		closing = SimConsts.horizontal(o.vel).dot(to_ball / maxf(d, 1e-3))
	var hb := SimConsts.horizontal(ctx.ball.pos - wp.pos)
	return [d, closing, float(wp.strike_act.get("seconds", 0.0)),
		rad_to_deg(SimConsts.horizontal(wp.heading_dir()).angle_to(hb)) if hb.length() > 0.05 else 0.0]


## Price against arrival for every pass the attackers played: arrived is the
## next touch being ours.
func _report_calib() -> void:
	if _calib.is_empty():
		return
	var brier := 0.0
	var b := {}
	for row in _calib:
		brier += (row[0] - row[1]) * (row[0] - row[1])
		var k := mini(int(row[0] * 5.0), 4)
		var acc: Array = b.get(k, [0, 0.0, 0.0])
		acc[0] += 1
		acc[1] += row[0]
		acc[2] += row[1]
		b[k] = acc
	var line := ""
	var keys := b.keys()
	keys.sort()
	for k in keys:
		var acc: Array = b[k]
		line += "  %.1f+: n %d said %.2f got %.2f" % [k / 5.0, acc[0], acc[1] / acc[0], acc[2] / acc[0]]
	print("  passes priced: %d, Brier %.4f\n %s" % [_calib.size(), brier / _calib.size(), line])
