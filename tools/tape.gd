class_name ToolTape
extends RefCounted
## Canonical Match Tape recorder (`./run.sh record`).
##
## Runs a match tick-by-tick without altering `SimTelemetry.events`, `ctx.rng`,
## or golden hashes, and writes one self-contained `.tape.json` carrying:
##   - match metadata, squads, pitch geometry, and enum name tables
##   - enriched events with `attack_dir`, canonical `spell_id`, `decision_id`,
##     dual shot quality (`xg` + urgency-0 `xg_base`), and shot goal-plane
##     crossing (`frame_miss_m`, `woodwork_dist`)
##   - compact on-ball decisions (`--with-decisions`, on by default): chosen +
##     top alternatives, `cand_parts`, softmax weights, safe exit counts and
##     angular exit sectors, and active box/behind runners
##   - tracking frames at `--hz` (default 5 Hz, matching DFL tracking) with ball
##     kinematics, player positions/velocities/facings/looks/anims/errands/
##     off-ball intents/marking/chase/stamina/burst/stations/targets/belief err
##   - lightweight `act_audit` and `belief_audit` summaries collected in-flight
##
## One-way: nothing here writes to sim state (urgency-0 xG temporarily flips
## `urgency_override` and restores it immediately, never touching `ctx.rng`).

const VERSION := 1
const TOP_OPTIONS := 6
const REACH_SLACK := 1.2
const BEHIND_DEG := 120.0
const ACROSS_DEG := 70.0
const LIMIT_SLACK := 1.05

const FOOT_KINDS := [
	SimTelemetry.Touch.DRIBBLE, SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS,
	SimTelemetry.Touch.THROUGH_BALL, SimTelemetry.Touch.CROSS, SimTelemetry.Touch.SHOT,
	SimTelemetry.Touch.FIRST_TOUCH, SimTelemetry.Touch.CLEARANCE,
]
const AIR_KINDS := [SimTelemetry.Touch.HEADER, SimTelemetry.Touch.CHEST]
const AIMED_KINDS := [
	SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.THROUGH_BALL,
	SimTelemetry.Touch.CROSS, SimTelemetry.Touch.SHOT, SimTelemetry.Touch.CLEARANCE,
	SimTelemetry.Touch.HEADER,
]


static func record(m: SimMatch, opts: SimRunner.Options, home_plan: String, away_plan: String,
		out_path: String, hz: int = 5, with_decisions: bool = true) -> Dictionary:
	var ctx := m.ctx
	var n := ctx.players.size()
	var frame_stride := maxi(int(round(float(SimConsts.TICK_HZ) / float(maxi(hz, 1)))), 1)
	var actual_hz := float(SimConsts.TICK_HZ) / float(frame_stride)

	var prev_facing := PackedFloat32Array()
	var prev_speed := PackedFloat32Array()
	var prev_planted := PackedByteArray()
	prev_facing.resize(n)
	prev_speed.resize(n)
	prev_planted.resize(n)

	var events_out: Array = []
	var decisions_out: Array = []
	var frames_out: Array = []

	# Canonical spell tracking: an unbroken controlled spell for one team.
	# Unlike raw `poss`, a pass/cross in flight stays in the same spell, and a
	# defensive deflection does not open a new opponent spell.
	var spell_id := 0
	var spell_team := -1
	var spell_origin := "kickoff"
	var next_origin := "kickoff"

	# Linkage between decisions, windups, touches, passes, and shots.
	var active_dec := {}         # player_id -> decision_id
	var pending_pass := {}       # passer_id -> [decision_id, attempt_event_idx]
	var open_shots: Array = []   # [{raw, out, team, prev_ball, crossed, cross_y, cross_z}]
	var dec_open := {}           # team -> decision_dict (settled at next decision/turnover)

	# Lightweight act-audit and perception-audit accumulators.
	var act_reach_n := 0
	var act_reach_flag := 0
	var act_dir_n := 0
	var act_dir_flag := 0
	var act_across_n := 0
	var act_bearing_n := 0
	var act_bearing_flag := 0
	var act_turn_flag := 0
	var act_speed_flag := 0

	var belief_vis_errs := PackedFloat32Array()
	var belief_offside_errs := PackedFloat32Array()

	# Capture outfield decisions via the existing zero-cost SimDecision.probe.
	var deciding: Array = [null]
	var prev_probe := SimDecision.probe
	if with_decisions:
		SimDecision.probe = func(_c: SimContext, p: SimPlayer) -> void:
			deciding[0] = p

	var raw_events := ctx.telemetry.events
	var seen := 0
	var limit := ctx.config.total_ticks() + SimConsts.TICK_HZ * 600
	var steps := 0
	var prev_ball_pos := ctx.ball.pos

	while not m.finished and steps < limit:
		for p in ctx.players:
			prev_facing[p.id] = p.facing
			prev_speed[p.id] = SimConsts.horizontal(p.vel).length()
			prev_planted[p.id] = 1 if p.commit_planted else 0
		prev_ball_pos = ctx.ball.pos
		deciding[0] = null
		if with_decisions:
			SimDecision._last_pick = -1

		var tick_now := ctx.tick_index
		var dirs := [ctx.pitch.attack_dir(0), ctx.pitch.attack_dir(1)]
		m.tick()
		steps += 1

		# 1. Capture outfield decision taken on this tick (if any).
		if with_decisions and deciding[0] != null:
			var dp: SimPlayer = deciding[0]
			if not dp.is_keeper and SimDecision._last_pick >= 0 \
					and SimDecision._last_pick < SimDecision.candidates.size():
				# Any previous open decision by this team survived to our next decision.
				_settle_dec(dec_open, dp.team, 1)
				var drec := _capture_decision(ctx, dp, tick_now, spell_id, decisions_out.size())
				decisions_out.append(drec)
				active_dec[dp.id] = int(drec["id"])
				dec_open[dp.team] = drec

		# 2. Enrich all newly logged telemetry events without mutating them.
		var touched_this_tick := {}
		while seen < raw_events.size():
			var raw: Dictionary = raw_events[seen]
			seen += 1
			var ev_kind := int(raw["ev"])

			# Update canonical spell id before stamping the event.
			match ev_kind:
				SimTelemetry.Ev.SET_PIECE:
					spell_team = -1
					next_origin = "set_piece:" + SimSetPiece.kind_name(int(raw.get("kind", -1)))
					_settle_dec(dec_open, 0, -1)
					_settle_dec(dec_open, 1, -1)
				SimTelemetry.Ev.KICKOFF:
					spell_team = -1
					next_origin = "set_piece:kickoff"
				SimTelemetry.Ev.FOUL:
					var fouled := SimConsts.other_team(int(raw.get("team", 0)))
					_settle_dec(dec_open, fouled, 1)
					_settle_dec(dec_open, int(raw.get("team", 0)), 0)
				SimTelemetry.Ev.TOUCH:
					var tt := int(raw.get("team", -1))
					var tk := int(raw.get("kind", -1))
					var pid := int(raw.get("p", -1))
					touched_this_tick[pid] = tk
					if tt >= 0:
						_settle_dec(dec_open, SimConsts.other_team(tt), 0)
					if SimTelemetry.is_defensive_kind(tk):
						if tt != spell_team:
							spell_team = -1
							next_origin = "defensive:" + SimTelemetry.touch_name(tk)
					elif tk != SimTelemetry.Touch.DEFLECTION:
						if tt != spell_team:
							spell_id += 1
							spell_team = tt
							spell_origin = next_origin
							next_origin = "regain"

			var rec := _serialize_event(raw, events_out.size(), ctx, dirs, spell_id, spell_origin)

			# Decision / pass / shot enrichment.
			match ev_kind:
				SimTelemetry.Ev.WINDUP:
					var wp := int(raw.get("p", -1))
					rec["dec_id"] = int(active_dec.get(wp, -1))
				SimTelemetry.Ev.TOUCH:
					var tp := int(raw.get("p", -1))
					var tk := int(raw.get("kind", -1))
					rec["dec_id"] = int(active_dec.get(tp, -1))
					if tp >= 0 and tp < n:
						var pl := ctx.players[tp]
						_add_context_fields(ctx, pl, prev_facing[tp], rec)
						# Lightweight act-audit checks.
						var reach := SimConsts.horizontal_length((raw["from"] as Vector3) - (raw["at"] as Vector3))
						var top := _reach_limit(tk)
						if top > 0.0:
							act_reach_n += 1
							if reach > top:
								act_reach_flag += 1
						var to_ball := SimConsts.horizontal((raw["from"] as Vector3) - (raw["at"] as Vector3))
						if FOOT_KINDS.has(tk) and to_ball.length() > 0.2 and not pl.is_keeper:
							act_bearing_n += 1
							var fvec := Vector3(cos(prev_facing[tp]), 0.0, sin(prev_facing[tp]))
							if rad_to_deg(fvec.angle_to(to_ball)) > rad_to_deg(SimDuel.REACH_ARC):
								act_bearing_flag += 1
						var v := SimConsts.horizontal(raw["vel"] as Vector3)
						if AIMED_KINDS.has(tk) and v.length() > 1.0:
							var fvec := Vector3(cos(prev_facing[tp]), 0.0, sin(prev_facing[tp]))
							var ang := rad_to_deg(fvec.angle_to(v))
							act_dir_n += 1
							if ang > BEHIND_DEG:
								act_dir_flag += 1
							if FOOT_KINDS.has(tk) and not pl.is_keeper and ang > ACROSS_DEG:
								act_across_n += 1
						# A touch that is not a wind-up clears the pending decision once struck.
						if not SimTelemetry.is_pass_kind(tk) and tk != SimTelemetry.Touch.SHOT:
							active_dec.erase(tp)
				SimTelemetry.Ev.PASS_ATTEMPT:
					var pp := int(raw.get("p", -1))
					var did := int(active_dec.get(pp, -1))
					rec["dec_id"] = did
					pending_pass[pp] = [did, int(rec["idx"])]
					active_dec.erase(pp)
				SimTelemetry.Ev.PASS_OUTCOME:
					var pp := int(raw.get("p", -1))
					if pending_pass.has(pp):
						var link: Array = pending_pass[pp]
						rec["dec_id"] = int(link[0])
						rec["attempt_idx"] = int(link[1])
						pending_pass.erase(pp)
					else:
						rec["dec_id"] = -1
						rec["attempt_idx"] = -1
				SimTelemetry.Ev.SHOT:
					var sp := int(raw.get("p", -1))
					rec["dec_id"] = int(active_dec.get(sp, -1))
					active_dec.erase(sp)
					if sp >= 0 and sp < n:
						var shooter := ctx.players[sp]
						rec["xg_base"] = _r4(_urgency_zero_xg(ctx, shooter, raw))
						# Initial forecast goal-plane crossing as fallback if blocked/saved early.
						var fc := _forecast_goal_crossing(ctx, int(raw["team"]))
						if fc[0]:
							rec["fc_cross_y"] = _r3(fc[1])
							rec["fc_cross_z"] = _r3(fc[2])
					open_shots.append({
						"raw": raw,
						"out": rec,
						"team": int(raw["team"]),
						"crossed": false,
						"cross_y": NAN,
						"cross_z": NAN,
						"age": 0,
					})
			events_out.append(rec)

		# 3. Track live ball crossing the goal plane for active shots.
		for s in open_shots:
			s["age"] = int(s["age"]) + 1
			if not bool(s["crossed"]):
				var goal := ctx.pitch.target_goal(int(s["team"]))
				var side := signf(goal.x)
				var b0 := (prev_ball_pos.x - goal.x) * side
				var b1 := (ctx.ball.pos.x - goal.x) * side
				if b0 < 0.0 and b1 >= 0.0:
					var denom := ctx.ball.pos.x - prev_ball_pos.x
					var f := 0.0 if absf(denom) < 1e-6 else clampf((goal.x - prev_ball_pos.x) / denom, 0.0, 1.0)
					var cross := prev_ball_pos.lerp(ctx.ball.pos, f)
					s["crossed"] = true
					s["cross_y"] = cross.y
					s["cross_z"] = cross.z

		# 4. Act-audit turn-rate & speed checks in play.
		if ctx.in_play:
			for p in ctx.players:
				if not p.on_pitch or p.commit_ticks > 0 or p.recovery_ticks > 0:
					continue
				var now_spd := SimConsts.horizontal(p.vel).length()
				var allowed := p.turn_rate(minf(prev_speed[p.id], now_spd)) * SimConsts.DT
				var turned := absf(angle_difference(prev_facing[p.id], p.facing))
				if turned > allowed * LIMIT_SLACK + 1e-4:
					act_turn_flag += 1
				if not p.is_keeper and now_spd > p.max_speed() * LIMIT_SLACK:
					act_speed_flag += 1

		# 5. Sample tracking frame at requested Hz.
		if tick_now % frame_stride == 0:
			frames_out.append(_capture_frame(ctx, tick_now, dirs, spell_id, belief_vis_errs, belief_offside_errs))

	# Restore SimDecision.probe cleanly.
	SimDecision.probe = prev_probe

	# Finalize shot fields mutated in place by SimReferee/SimKeeper/SimMatch after Ev.SHOT was logged.
	for s in open_shots:
		var raw: Dictionary = s["raw"]
		var rec: Dictionary = s["out"]
		rec["on_target"] = bool(raw.get("on_target", false))
		rec["goal"] = bool(raw.get("goal", false))
		rec["blocked"] = bool(raw.get("blocked", false))
		if raw.has("fate"):
			rec["fate"] = str(raw["fate"])
		for k in ["sigma", "k_off", "k_margin", "k_reach", "k_misread"]:
			if raw.has(k):
				rec[k] = _r4(float(raw[k]))
		for k in ["k_reached", "k_saved"]:
			if raw.has(k):
				rec[k] = bool(raw[k])
		# Goal-plane miss margin: prefer actual ball crossing, fall back to strike forecast.
		var cy := float(s["cross_y"]) if bool(s["crossed"]) else float(rec.get("fc_cross_y", NAN))
		var cz := float(s["cross_z"]) if bool(s["crossed"]) else float(rec.get("fc_cross_z", NAN))
		if not is_nan(cy) and not is_nan(cz):
			rec["cross_y"] = _r3(cy)
			rec["cross_z"] = _r3(cz)
			var dz := maxf(0.0, absf(cz) - ctx.pitch.goal_half_width)
			var dy := maxf(0.0, cy - ctx.pitch.goal_height)
			rec["frame_miss_m"] = _r3(sqrt(dz * dz + dy * dy))
			rec["woodwork_dist"] = _r3(_woodwork_dist(cy, cz, ctx.pitch.goal_half_width, ctx.pitch.goal_height))

	var stats := SimMatchStats.collect(m)
	var tape := {
		"version": VERSION,
		"meta": _build_meta(ctx, opts, home_plan, away_plan, actual_hz, stats),
		"enums": {
			"ev": Array(SimTelemetry.EV_NAMES),
			"touch": Array(SimTelemetry.TOUCH_NAMES),
			"errand": Array(SimMovement.ERRAND_NAMES),
			"off_ball": Array(SimOffBall.KIND_NAMES),
			"anim": Array(SimConsts.Anim.keys()),
			"action": Array(SimDecision.Action.keys()),
			"phase": Array(SimConsts.Phase.keys()),
			"set_piece": Array(SimSetPiece.KIND_NAMES),
		},
		"audits": {
			"act": {
				"reach_n": act_reach_n, "reach_flagged": act_reach_flag,
				"dir_n": act_dir_n, "dir_flagged": act_dir_flag,
				"across_n": act_across_n,
				"bearing_n": act_bearing_n, "bearing_flagged": act_bearing_flag,
				"turn_flagged": act_turn_flag,
				"speed_flagged": act_speed_flag,
			},
			"belief": {
				"visible": _err_summary(belief_vis_errs),
				"offside": _err_summary(belief_offside_errs),
			},
		},
		"events": events_out,
		"decisions": decisions_out,
		"frames": frames_out,
	}

	if out_path != "":
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f == null:
			push_error("ToolTape: could not open %s for writing" % out_path)
		else:
			f.store_string(JSON.stringify(tape))
			f.close()
	return tape


static func _build_meta(ctx: SimContext, opts: SimRunner.Options, home_plan: String, away_plan: String,
		actual_hz: float, stats: SimMatchStats) -> Dictionary:
	var teams_out := []
	for t in 2:
		var tm := ctx.teams[t]
		var kit_hex := []
		for col in tm.kit:
			kit_hex.append("#" + col.to_html(false))
		var plan_name := (home_plan if t == 0 else away_plan)
		if plan_name == "" and tm.tactics != null:
			plan_name = tm.tactics.display_name.to_lower()
		teams_out.append({
			"id": t,
			"name": tm.club_name,
			"short": tm.short_name,
			"rating": _r3(tm.rating()),
			"plan": plan_name,
			"formation": opts.home_formation if t == 0 else opts.away_formation,
			"kit": kit_hex,
		})
	var players_out := []
	for p in ctx.players:
		players_out.append({
			"id": p.id,
			"team": p.team,
			"slot": p.slot,
			"shirt": p.shirt,
			"name": p.player_name,
			"role": SimRole.name_of(p.role),
			"keeper": p.is_keeper,
			"height": _r2(p.height),
			"pace": _r2(p.attrs.pace),
			"passing": _r2(p.attrs.passing),
			"dribbling": _r2(p.attrs.dribbling),
			"finishing": _r2(p.attrs.finishing),
			"tackling": _r2(p.attrs.tackling),
			"decisions": _r2(p.attrs.decisions),
			"awareness": _r2(p.attrs.awareness),
			"distance_m": _r1(p.distance_run),
			"final_stamina": _r3(p.stamina),
		})
	return {
		"seed": opts.seed_value,
		"world_seed": opts.world_seed,
		"minutes": opts.minutes,
		"clock_rate": opts.clock_rate,
		"urgency": _r3(ctx.config.urgency()),
		"pitch_scale": opts.pitch_scale,
		"small_sided": opts.small_sided,
		"wet": opts.wet,
		"home_quality": _r3(opts.home_quality),
		"away_quality": _r3(opts.away_quality),
		"exp": ToolExperiments.changed(),
		"digest": ctx.telemetry.digest(),
		"ticks": ctx.tick_index,
		"elapsed_clock": _r2(ctx.elapsed_clock),
		"trace_hz": _r2(actual_hz),
		"score": ctx.score.duplicate(),
		"possession": [_r1(stats.possession[0]), _r1(stats.possession[1])],
		"pitch": {
			"half_length": _r2(ctx.pitch.half_length),
			"half_width": _r2(ctx.pitch.half_width),
			"goal_half_width": _r2(ctx.pitch.goal_half_width),
			"goal_height": _r2(ctx.pitch.goal_height),
			"penalty_depth": _r2(SimConsts.PENALTY_AREA_DEPTH),
			"penalty_half_width": _r2(SimConsts.PENALTY_AREA_HALF_WIDTH),
		},
		"teams": teams_out,
		"players": players_out,
	}


static func _capture_decision(ctx: SimContext, p: SimPlayer, tick_now: int,
		spell_id: int, dec_id: int) -> Dictionary:
	var cands := SimDecision.candidates
	var weights := SimDecision._weights
	var pick := SimDecision._last_pick
	var total_w := 0.0
	for i in mini(weights.size(), cands.size()):
		total_w += weights[i]

	var dir := ctx.pitch.attack_dir(p.team)
	var safe85 := {}
	var safe70 := {}
	var exit_mask := 0
	var order: Array[int] = []
	for i in cands.size():
		order.append(i)
		var c: Dictionary = cands[i]
		if SimDecision.is_pass(int(c["action"])):
			var ok := float(c.get("success", 0.0))
			var tg := int(c.get("target", -1))
			if tg >= 0:
				if ok >= 0.85:
					safe85[tg] = true
				if ok >= 0.70:
					safe70[tg] = true
				if ok >= 0.75:
					var pt: Vector3 = c.get("point", ctx.players[tg].pos)
					var d := pt - p.pos
					if SimConsts.horizontal_length(d) > 0.5:
						var fwd := d.x * dir
						var right := d.z * dir
						var sec := int(roundf(atan2(right, fwd) / (PI / 4.0))) & 7
						exit_mask |= (1 << sec)
	order.sort_custom(func(a: int, b: int) -> bool:
		return float(cands[a].get("score", -INF)) > float(cands[b].get("score", -INF)))

	var options_out: Array = []
	var chosen_pos := -1
	for idx in order:
		if options_out.size() >= TOP_OPTIONS and idx != pick:
			continue
		if idx == pick:
			chosen_pos = options_out.size()
		var c: Dictionary = cands[idx]
		var act := int(c["action"])
		var w := weights[idx] / total_w if (idx < weights.size() and total_w > 0.0) else 0.0
		var pt: Vector3 = c.get("point", c.get("aim", p.pos))
		if not is_finite(pt.x) or not is_finite(pt.z):
			pt = p.pos
		var opt := {
			"a": act,
			"tg": int(c.get("target", -1)),
			"pt": [_r2(pt.x), _r2(pt.z)],
			"sc": _r4(float(c.get("score", 0.0))),
			"ok": _r3(float(c.get("success", 0.0))),
			"gn": _r4(float(c.get("gain", 0.0))),
			"ls": _r4(float(c.get("loss", 0.0))),
			"w": _r3(w),
		}
		if bool(c.get("first_time", false)):
			opt["ft"] = true
		if c.has("push"):
			opt["burst"] = true
		if SimDecision.is_pass(act):
			var base := idx * SimDecision.PARTS
			if base + SimDecision.PARTS <= SimDecision.cand_parts.size():
				opt["parts"] = [
					_r3(SimDecision.cand_parts[base + SimDecision.PART_SPACE]),
					_r3(SimDecision.cand_parts[base + SimDecision.PART_IN_TIME]),
					_r3(SimDecision.cand_parts[base + SimDecision.PART_LANE]),
					_r3(SimDecision.cand_parts[base + SimDecision.PART_CONTROL]),
					_r3(SimDecision.cand_parts[base + SimDecision.PART_STRUCK]),
				]
		options_out.append(opt)

	var o := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(p.team))
	var opp_d := 99.0
	var opp_close := 0.0
	if o != null:
		var tb := SimConsts.horizontal(ctx.ball.pos - o.pos)
		opp_d = tb.length()
		opp_close = SimConsts.horizontal(o.vel).dot(tb / maxf(opp_d, 1e-3))

	var box_runners := 0
	var behind_runners := 0
	for mid in ctx.teammate_ids(p.team):
		if mid == p.id or mid >= ctx.offer_intent.size():
			continue
		var intent := ctx.offer_intent[mid]
		if intent == SimOffBall.BOX:
			box_runners += 1
		elif intent == SimOffBall.BEHIND:
			behind_runners += 1

	var tf := ctx.time_free[p.id] if p.id < ctx.time_free.size() else 9.0
	return {
		"id": dec_id,
		"t": tick_now,
		"clock": _r2(ctx.clock),
		"p": p.id,
		"team": p.team,
		"dir": dir,
		"poss": ctx.possession_id,
		"spell": spell_id,
		"pos": [_r2(p.pos.x), _r2(p.pos.z)],
		"facing": _r3(p.facing),
		"press": _r2(ctx.pressure_on(p)),
		"time_free": _r2(minf(tf, 9.99)),
		"opp_d": _r2(minf(opp_d, 99.0)),
		"opp_close": _r2(opp_close),
		"chosen": chosen_pos,
		"n_cands": cands.size(),
		"temp": _r4(SimDecision._last_temp),
		"spread": _r4(SimDecision._last_spread),
		"n_safe85": safe85.size(),
		"n_safe70": safe70.size(),
		"exit_mask": exit_mask,
		"box_runners": box_runners,
		"behind_runners": behind_runners,
		"kept": -1,
		"options": options_out,
	}


static func _settle_dec(dec_open: Dictionary, team: int, kept: int) -> void:
	if not dec_open.has(team):
		return
	var d: Dictionary = dec_open[team]
	dec_open.erase(team)
	if kept >= 0:
		d["kept"] = kept


static func _capture_frame(ctx: SimContext, tick_now: int, dirs: Array, spell_id: int,
		vis_errs: PackedFloat32Array, offside_errs: PackedFloat32Array) -> Dictionary:
	var b := ctx.ball
	var n := ctx.players.size()
	var plist := []
	var true_off := [SimReferee.offside_line(ctx, 0), SimReferee.offside_line(ctx, 1)]
	for i in n:
		var p := ctx.players[i]
		if not p.on_pitch:
			plist.append(null)
			continue
		var st := SimShape.shape_position(ctx, p)
		var lx := p.look_target.x if not is_inf(p.look_target.x) else NAN
		var lz := p.look_target.z if not is_inf(p.look_target.z) else NAN
		var intent := ctx.offer_intent[i] if i < ctx.offer_intent.size() else 0
		var chase := SimMovement.chase_role_of(ctx, i)
		# Perception sanity: max belief error over visible players, and offside line error.
		var max_berr := 0.0
		if ctx.in_play and not p.is_keeper:
			for j in n:
				if j == i:
					continue
				var other := ctx.players[j]
				if not other.on_pitch or not SimPerception.can_see(ctx, p, other):
					continue
				var bpos := SimPerception.believed_pos(ctx, p, other)
				var err := SimConsts.horizontal_length(bpos - other.pos)
				vis_errs.append(err)
				if err > max_berr:
					max_berr = err
			var boff := SimReferee.believed_offside_line(ctx, p)
			offside_errs.append(absf(boff - float(true_off[p.team])))
		plist.append([
			_r2(p.pos.x), _r2(p.pos.z),
			_r2(p.vel.x), _r2(p.vel.z),
			_r3(p.facing),
			null if is_nan(lx) else _r2(lx),
			null if is_nan(lz) else _r2(lz),
			p.anim,
			p.errand,
			intent,
			p.marking_target,
			chase,
			_r2(p.stamina),
			_r2(p.burst),
			_r2(st.x), _r2(st.z),
			_r2(p.move_target.x), _r2(p.move_target.z),
			_r2(max_berr),
		])
	return {
		"t": tick_now,
		"clock": _r2(ctx.clock),
		"period": ctx.period,
		"phase": ctx.phase,
		"in_play": ctx.in_play,
		"poss_team": ctx.possession_team,
		"poss_player": ctx.possession_player,
		"spell": spell_id,
		"dirs": dirs,
		"ball": [
			_r2(b.pos.x), _r2(b.pos.y), _r2(b.pos.z),
			_r2(b.vel.x), _r2(b.vel.y), _r2(b.vel.z),
			_r2(b.spin.x), _r2(b.spin.y), _r2(b.spin.z),
		],
		"p": plist,
	}


static func _serialize_event(raw: Dictionary, idx: int, ctx: SimContext, dirs: Array,
		spell_id: int, spell_origin: String) -> Dictionary:
	var out := {
		"idx": idx,
		"clock": _r2(ctx.clock),
		"dirs": dirs,
		"spell": spell_id,
		"spell_origin": spell_origin,
	}
	for k in raw:
		var v: Variant = raw[k]
		match typeof(v):
			TYPE_VECTOR3:
				var vec: Vector3 = v
				out[k] = [_r2(vec.x), _r2(vec.y), _r2(vec.z)]
			TYPE_VECTOR2:
				var v2: Vector2 = v
				out[k] = [_r2(v2.x), _r2(v2.y)]
			TYPE_FLOAT:
				out[k] = _r4(float(v))
			_:
				out[k] = v
	return out


static func _add_context_fields(ctx: SimContext, pl: SimPlayer, prev_face: float, rec: Dictionary) -> void:
	rec["facing"] = _r3(prev_face)
	rec["press"] = _r2(ctx.pressure_on(pl))
	var tf := ctx.time_free[pl.id] if pl.id < ctx.time_free.size() else 9.0
	rec["time_free"] = _r2(minf(tf, 9.99))
	var o := ctx.nearest_to(pl.pos, SimConsts.other_team(pl.team))
	if o != null:
		var tb := SimConsts.horizontal(pl.pos - o.pos)
		var d := tb.length()
		rec["opp_d"] = _r2(d)
		rec["opp_close"] = _r2(SimConsts.horizontal(o.vel).dot(tb / maxf(d, 1e-3)))
	var near_mates := 0
	for mid in ctx.teammate_ids(pl.team):
		if mid != pl.id and ctx.players[mid].on_pitch and ctx.players[mid].dist_to(pl.pos) <= 15.0:
			near_mates += 1
	rec["mates_15m"] = near_mates


## Pure urgency-0 xG alongside the match-format shot price (`docs/THE_FORMAT.md`).
## Scales the shot's logged `quality` by the exact ratio of `expected_goals` at
## urgency 0 vs current urgency at the same instant, isolating only the format's
## urgency/keeper fit without wind-up or header confounds. Never touches `ctx.rng`.
static func _urgency_zero_xg(ctx: SimContext, shooter: SimPlayer, raw: Dictionary) -> float:
	if not raw.has("from") or not raw.has("aim"):
		return 0.0
	var from: Vector3 = raw["from"] as Vector3
	var aim: Vector3 = raw["aim"] as Vector3
	var ft := bool(raw.get("first_time", false))
	var xg_cur := SimShotOptions.expected_goals(ctx, shooter, from, aim, ft)
	var prev_override := ctx.config.urgency_override
	ctx.config.urgency_override = 0.0
	var xg_zero := SimShotOptions.expected_goals(ctx, shooter, from, aim, ft)
	ctx.config.urgency_override = prev_override
	var logged_q := float(raw.get("quality", 0.0))
	if logged_q > 0.0 and xg_cur > 1e-4:
		return clampf(logged_q * (xg_zero / xg_cur), 0.001, 0.95)
	return xg_zero


static func _forecast_goal_crossing(ctx: SimContext, team: int) -> Array:
	var goal := ctx.pitch.target_goal(team)
	var side := signf(goal.x)
	if ctx.ball.vel.x * side <= 0.5:
		return [false, NAN, NAN]
	var traj := ctx.trajectory_now()
	var prev := ctx.ball.pos
	for i in traj.count:
		var pt := traj.points[i]
		if (pt.x - goal.x) * side >= 0.0:
			var span := pt.x - prev.x
			var f := 0.0 if absf(span) < 1e-5 else clampf((goal.x - prev.x) / span, 0.0, 1.0)
			var c := prev.lerp(pt, f)
			return [true, c.y, c.z]
		prev = pt
	return [false, NAN, NAN]


## Shortest distance in the goal plane from (y, z) to the posts or crossbar.
static func _woodwork_dist(y: float, z: float, half_w: float, h: float) -> float:
	var az := absf(z)
	# Distance to vertical post segment: z = half_w, y in [0, h]
	var d_post := Vector2(az - half_w, y - clampf(y, 0.0, h)).length()
	# Distance to crossbar segment: y = h, z in [-half_w, half_w]
	var d_bar := Vector2(az - clampf(az, 0.0, half_w), y - h).length()
	return minf(d_post, d_bar)


static func _reach_limit(kind: int) -> float:
	if FOOT_KINDS.has(kind):
		return SimConsts.CONTROL_RANGE * REACH_SLACK
	if AIR_KINDS.has(kind):
		return SimAerial.AERIAL_RANGE * REACH_SLACK
	return 0.0


static func _err_summary(vals: PackedFloat32Array) -> Dictionary:
	if vals.is_empty():
		return {"n": 0, "p50": 0.0, "p95": 0.0, "max": 0.0, "over_5m": 0}
	var sorted := vals.duplicate()
	sorted.sort()
	var n := sorted.size()
	var over5 := 0
	for v in sorted:
		if v > 5.0:
			over5 += 1
	return {
		"n": n,
		"p50": _r3(sorted[int(floorf(0.50 * float(n - 1)))]),
		"p95": _r3(sorted[int(floorf(0.95 * float(n - 1)))]),
		"max": _r3(sorted[n - 1]),
		"over_5m": over5,
	}


static func _r1(v: float) -> float:
	return snappedf(v, 0.1) if is_finite(v) else 0.0


static func _r2(v: float) -> float:
	return snappedf(v, 0.01) if is_finite(v) else 0.0


static func _r3(v: float) -> float:
	return snappedf(v, 0.001) if is_finite(v) else 0.0


static func _r4(v: float) -> float:
	return snappedf(v, 0.0001) if is_finite(v) else 0.0
