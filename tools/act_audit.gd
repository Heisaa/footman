class_name ActAudit
extends RefCounted
## `./run.sh act-audit` — every act checked against the body that played it.
##
## The sim's `pose-audit`. That one checks the drawn figure; this one checks
## the man the figure is drawn from, where no picture is needed to see a
## fault: a header sent 140 degrees behind the man who played it went
## unnoticed until a probe asked (`SimAerial.NECK_ARC`), and nothing in the
## engine or its instruments compared an act with a body. Five questions, each
## a count, a distribution and the worst case, which `--bookmarks` writes for
## `view3d --from-bookmark`:
##
## - **reach**: how far the ball was from him when he touched it, per touch
##   kind. Feet and head kinds have a reach in the engine's own constants and
##   are flagged past it; the lunging kinds are reported, not judged.
## - **direction**: the angle between where the ball went and where he faced
##   the tick before, for the kinds that send it somewhere.
## - **where the ball was**: the angle between his facing and the ball at a
##   footed touch, flagged outside the reach arc (`SimDuel.REACH_ARC`).
## - **turn**: the body turned further in a tick than his turn rate allows at
##   his pace, split by whether he touched the ball that tick.
## - **speed**: over his top speed while not in a committed move.
##
## A flagged moment is a place to look, not a verdict (`docs/DIAGNOSTICS.md`):
## a backheel is meant to go behind him. Read the worst case first.

## Reach of the kinds that have one, past which a touch is flagged. The feet
## reach `CONTROL_RANGE`; a header and a chest-down `AERIAL_RANGE`; each with
## a fifth of slack for the step into it.
const REACH_SLACK := 1.2
const FOOT_KINDS := [
	SimTelemetry.Touch.DRIBBLE, SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS,
	SimTelemetry.Touch.THROUGH_BALL, SimTelemetry.Touch.CROSS, SimTelemetry.Touch.SHOT,
	SimTelemetry.Touch.FIRST_TOUCH, SimTelemetry.Touch.CLEARANCE,
]
const AIR_KINDS := [SimTelemetry.Touch.HEADER, SimTelemetry.Touch.CHEST]
## The kinds that send the ball somewhere on purpose, whose direction is read
## against the body.
const AIMED_KINDS := [
	SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.THROUGH_BALL,
	SimTelemetry.Touch.CROSS, SimTelemetry.Touch.SHOT, SimTelemetry.Touch.CLEARANCE,
	SimTelemetry.Touch.HEADER,
]
## Behind the body: a ball sent this far off his facing is flagged.
const BEHIND_DEG := 120.0
## Across the hips: a footed ball sent this far off his facing is pushed, not
## swung through (`SimStrikeModel.swing_reach`), and its pace is listed.
const ACROSS_DEG := 70.0
## Turn and speed are flagged past their limit by this share, so the
## integration's rounding is not a finding.
const LIMIT_SLACK := 1.05


static func run(m: SimMatch, seed_value: int, replay: String, bookmarks: bool) -> void:
	var ctx := m.ctx
	var n := ctx.players.size()
	var facing := PackedFloat32Array()
	var speed := PackedFloat32Array()
	facing.resize(n)
	speed.resize(n)
	var reach := {}       # kind -> Array of [metres, tick, player]
	var aimed := {}       # kind -> Array of [degrees, tick, player]
	var bearing := {}     # kind -> Array of [degrees, tick, player]
	var across := {}      # kind -> Array of [m/s, tick, player]
	var turns := {"ending a wind-up": [], "without": []}
	var planted := PackedByteArray()
	planted.resize(n)
	var fast: Array = []
	var ticks := 0
	var seen := ctx.telemetry.events.size()
	var limit := ctx.config.total_ticks() + SimConsts.TICK_HZ * 600
	while not m.finished and ticks < limit:
		for p in ctx.players:
			facing[p.id] = p.facing
			speed[p.id] = SimConsts.horizontal(p.vel).length()
			planted[p.id] = 1 if p.commit_planted else 0
		var tick := ctx.tick_index
		m.tick()
		ticks += 1
		var touched := {}
		while seen < ctx.telemetry.events.size():
			var e: Dictionary = ctx.telemetry.events[seen]
			seen += 1
			if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
				continue
			var pid := int(e["p"])
			var kind := int(e["kind"])
			touched[pid] = kind
			var d := SimConsts.horizontal_length((e["from"] as Vector3) - (e["at"] as Vector3))
			_add(reach, kind, [d, tick, pid])
			var to_ball := SimConsts.horizontal((e["from"] as Vector3) - (e["at"] as Vector3))
			if FOOT_KINDS.has(kind) and to_ball.length() > 0.2 and not ctx.players[pid].is_keeper:
				_add(bearing, kind, [rad_to_deg(Vector3(cos(facing[pid]), 0.0, sin(facing[pid])).angle_to(to_ball)), tick, pid])
			var v := SimConsts.horizontal(e["vel"] as Vector3)
			if AIMED_KINDS.has(kind) and v.length() > 1.0:
				var face := Vector3(cos(facing[pid]), 0.0, sin(facing[pid]))
				# A header by what it was for: only the clearing one is bounded
				# by the body so far (`SimAerial.NECK_ARC`).
				var key: Variant = kind
				if ctx.players[pid].is_keeper:
					key = SimTelemetry.touch_name(kind) + " (keeper)"
				elif kind == SimTelemetry.Touch.HEADER:
					key = "header " + SimAerial.INTENT_NAMES[clampi(int(e.get("head", 0)), 0, SimAerial.INTENT_NAMES.size() - 1)]
				_add(aimed, key, [rad_to_deg(face.angle_to(v)), tick, pid])
				if FOOT_KINDS.has(kind) and not ctx.players[pid].is_keeper \
						and rad_to_deg(face.angle_to(v)) > ACROSS_DEG:
					_add(across, kind, [(e["vel"] as Vector3).length(), tick, pid, rad_to_deg(face.angle_to(v))])
		if not ctx.in_play:
			continue
		for p in ctx.players:
			if not p.on_pitch or p.commit_ticks > 0 or p.recovery_ticks > 0:
				continue
			var now := SimConsts.horizontal(p.vel).length()
			var allowed: float = p.turn_rate(minf(speed[p.id], now)) * SimConsts.DT
			var turned := absf(angle_difference(facing[p.id], p.facing))
			if turned > allowed * LIMIT_SLACK + 1e-4:
				var why := "without"
				if planted[p.id] == 1:
					why = "ending a wind-up"
				elif touched.has(p.id):
					why = "at a " + SimTelemetry.touch_name(int(touched[p.id]))
				if not turns.has(why):
					turns[why] = []
				turns[why].append(
					[rad_to_deg(turned) / maxf(rad_to_deg(allowed), 1e-3), tick, p.id])
			if not p.is_keeper and now > p.max_speed() * LIMIT_SLACK:
				fast.append([now / p.max_speed(), tick, p.id])

	print("Act audit: seed %d, %d ticks" % [seed_value, ticks])
	var marks: Array = []
	print("\nReach: metres from the ball at the touch, by kind  (flagged past the kind's reach x %.1f)" % REACH_SLACK)
	print("  %-13s %6s %6s %6s %6s %8s" % ["", "n", "p50", "p95", "max", "flagged"])
	for kind in _sorted_keys(reach):
		var rows: Array = reach[kind]
		var top := _limit_of(kind)
		var flagged := rows.filter(func(r: Array) -> bool: return float(r[0]) > top).size() if top > 0.0 else -1
		print("  %-13s %6d %6.2f %6.2f %6.2f %8s" % [SimTelemetry.touch_name(kind), rows.size(),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0), "-" if flagged < 0 else str(flagged)])
		if flagged > 0:
			marks.append(["%s touched from %.2f m" % [SimTelemetry.touch_name(kind), _pct(rows, 1.0)], _worst(rows)])
	print("\nDirection: degrees between the ball's way and his facing the tick before  (flagged past %.0f)" % BEHIND_DEG)
	print("  %-17s %6s %6s %6s %6s %8s" % ["", "n", "p50", "p95", "max", "flagged"])
	for kind in aimed.keys():
		var rows: Array = aimed[kind]
		var name: String = kind if kind is String else SimTelemetry.touch_name(kind)
		var flagged := rows.filter(func(r: Array) -> bool: return float(r[0]) > BEHIND_DEG).size()
		print("  %-17s %6d %6.0f %6.0f %6.0f %8d" % [name, rows.size(),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0), flagged])
		if flagged > 0:
			marks.append(["%s sent %.0f degrees off his facing" % [name, _pct(rows, 1.0)], _worst(rows)])
	print("\nAcross the hips: launch pace, m/s, of footed balls sent more than %.0f degrees off his facing" % ACROSS_DEG)
	print("  %-17s %6s %6s %6s %6s" % ["", "n", "p50", "p95", "max"])
	for kind in _sorted_keys(across):
		var rows: Array = across[kind]
		print("  %-17s %6d %6.1f %6.1f %6.1f" % [SimTelemetry.touch_name(kind), rows.size(),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0)])
		var w: Array = _worst(rows)
		marks.append(["%s sent %.0f degrees across the hips at %.1f m/s" % [SimTelemetry.touch_name(kind), float(w[3]), float(w[0])], w])
	print("\nWhere the ball was: degrees between his facing the tick before and the ball, footed kinds  (flagged past the reach arc, %.0f)" % rad_to_deg(SimDuel.REACH_ARC))
	print("  %-17s %6s %6s %6s %6s %8s" % ["", "n", "p50", "p95", "max", "flagged"])
	for kind in _sorted_keys(bearing):
		var rows: Array = bearing[kind]
		var flagged := rows.filter(func(r: Array) -> bool: return float(r[0]) > rad_to_deg(SimDuel.REACH_ARC)).size()
		print("  %-17s %6d %6.0f %6.0f %6.0f %8d" % [SimTelemetry.touch_name(kind), rows.size(),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0), flagged])
		if flagged > 0:
			marks.append(["%s played on a ball %.0f degrees off his facing" % [SimTelemetry.touch_name(kind), _pct(rows, 1.0)], _worst(rows)])
	print("\nTurn: ticks the body turned faster than his turn rate at his pace  (x the rate)")
	for key in turns:
		var rows: Array = turns[key]
		if rows.is_empty():
			print("  %-17s none" % key)
			continue
		print("  %-17s %6d ticks, p50 x%.1f, worst x%.1f" % [key, rows.size(), _pct(rows, 0.5), _pct(rows, 1.0)])
		marks.append(["turned x%.1f his rate, %s" % [_pct(rows, 1.0), key], _worst(rows)])
	print("\nSpeed: outfield ticks over top speed, not in a committed move")
	if fast.is_empty():
		print("  none")
	else:
		print("  %d ticks, worst x%.2f top speed" % [fast.size(), _pct(fast, 1.0)])
		marks.append(["x%.2f his top speed" % _pct(fast, 1.0), _worst(fast)])

	if marks.is_empty():
		return
	print("\nWorst of each flagged category  (a place to look, not a verdict)")
	for mk in marks:
		var w: Array = mk[1]
		var who: SimPlayer = ctx.players[int(w[2])]
		var line := "  tick %6d  %s #%-2d  %s" % [int(w[1]), ctx.teams[who.team].short_name, who.shirt, mk[0]]
		if bookmarks:
			var stem := ClipBookmark.write(seed_value, int(w[1]), String(mk[0]) + " (act-audit)", replay)
			line += "  -> view3d --from-bookmark %s" % stem
		print(line)


static func _add(d: Dictionary, kind: Variant, row: Array) -> void:
	if not d.has(kind):
		d[kind] = []
	d[kind].append(row)


static func _limit_of(kind: int) -> float:
	if FOOT_KINDS.has(kind):
		return SimConsts.CONTROL_RANGE * REACH_SLACK
	if AIR_KINDS.has(kind):
		return SimAerial.AERIAL_RANGE * REACH_SLACK
	return 0.0


static func _sorted_keys(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort()
	return keys


## The value at share `q` of the rows' first column, `q` 1.0 the largest.
static func _pct(rows: Array, q: float) -> float:
	var vals: Array = rows.map(func(r: Array) -> float: return float(r[0]))
	vals.sort()
	return vals[clampi(int(ceil(q * float(vals.size()))) - 1, 0, vals.size() - 1)]


static func _worst(rows: Array) -> Array:
	var best: Array = rows[0]
	for r in rows:
		if float(r[0]) > float(best[0]):
			best = r
	return best
