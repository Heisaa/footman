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
## - **the part that played it**: where his head or his chest had to be for a
##   header or a chest-down, against where a man standing there holds them.
## - **the part's speed**: how fast the boot, the head or the chest had to be
##   moving against his own body to turn the ball that came into the ball
##   that left, a boot against the fastest his own leg swings.
## - **spin**: a whipped ball against the hips and the run-up it was struck
##   from.
## - **moved without his legs**: ground a man covered that his own velocity
##   does not account for, the body's travel over a planted foot, and how far
##   a body on the floor went.
##
## A flagged moment is a place to look, not a verdict (`docs/DIAGNOSTICS.md`):
## a backheel is meant to go behind him. Read the worst case first.

## Reach of the kinds that have one, past which a touch is flagged. The feet
## and a chest-down reach `CONTROL_RANGE`; a header `HEAD_RANGE`; each with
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

## A body, for the parts the engine gives no reach of their own: the sim's man
## is a point with a height, and a chest-down is taken anywhere inside a
## radius of it. These are where a man of that height can hold his head and
## his chest, so a touch can be read against a body. The head's are the
## sim's own (`SimAerial`, *The head on the ball*), and so are what a boot
## gives a ball and how fast a leg swings it (`SimStrikeModel.boot_speed`); the
## rest are yardsticks of this audit, by judgement, and nothing in `sim/`
## reads them.
##
## A head's radius. The head is that far, and the ball's own radius, behind
## the ball along the push it gave.
const HEAD_RADIUS := SimAerial.HEAD_RADIUS
## How far ahead of his feet a man leaning into a header has his head. Past
## it he is diving, and no outfielder dives.
const HEAD_LEAN := SimAerial.HEAD_LEAN
## A header's push comes off his forehead, within `SimAerial.NECK_ARC` of
## the way he faced; the error in his aim may take it this far past, degrees.
const FOREHEAD_SLACK := 10.0
## The same for his chest: its own depth and a lean.
const CHEST_LEAN := 0.45
## What a chest or a thigh covers, as shares of his height: knee to shoulder.
const BODY_LOW := 0.28
const BODY_HIGH := 0.82

## Which part plays each kind.
const BOOT := "boot"
const HEAD := "head"
const BODY := "chest"
## What a part gives a ball: the pace a still ball leaves at over the pace the
## part met it at, `(1 + e) M / (M + m)` for a part of effective mass M and a
## ball of mass m. A boot swung through a ball sends it at about 1.2 times the
## boot's pace; a braced head is heavier and about as lively; a chest is soft.
const GIVES := {BOOT: SimStrikeModel.BOOT_GIVES, HEAD: SimAerial.HEAD_GIVES, BODY: 1.3}
## The fastest each part moves against the body it belongs to, m/s: the neck
## and trunk thrown at a header by the best header of a ball there is
## (`SimAerial.neck_speed`), a chest pushed out. A boot is read against the
## leg of the man who swung it (`SimStrikeModel.boot_speed`).
const PART_SPEED := {HEAD: SimAerial.HEAD_SPEED_HIGH * 1.1, BODY: 2.5}
## A change of the ball's velocity under this, m/s, has no direction worth
## reading: the push is not asked where it came from.
const PUSH_MIN := 1.0
## A ball arriving slower than this against him has no way it was going.
const ARRIVING := 2.0

## Sidespin past this, rad/s, is a ball whipped on purpose: two and a half
## turns a second. Under it is the shape every strike carries.
const WHIP := 15.0
## A whipped ball leaves the boot on the side it will bend to, against the
## swing: the boot crosses the back of the ball away from the bend. One that
## left within this of square to his hips, or on the other side, was whipped
## by nothing his body did.
const SQUARE_DEG := 10.0
## A ball this far from him is at the end of his leg.
const STRETCH := 0.75

## The furthest a body travels over a foot it has planted, metres: from
## behind the foot to over it. Further and the foot has slid or been lifted.
const PLANT_TRAVEL := 0.8
## Ground a man covered in a tick that his velocity does not account for,
## past this, metres: 0.3 m/s of it.
const UNLEGGED := 0.005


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
	var parts := {}       # row name -> Array of [value, tick, player]
	var pushes := {}      # kind -> Array of [part speed, tick, player, pace in, pace out, turn or -1, part, reach, the part's limit]
	var whips := {}       # kind -> Array of [rad/s, tick, player, spin ratio, off hips, off run-up or NAN, first time, stretched]
	var struck := {}      # kind -> footed strikes, whipped or not
	var plant_from := {}  # player -> where he was when the foot went down
	var plant_travel: Array = []   # [metres, tick, player]
	var floor_open := {}  # player -> [metres, tick he went down, pace then, anim]
	var floors := {}      # what put him there -> Array of [metres, tick, player, pace]
	var floor_gain: Array = []     # [m/s gained in a tick, tick, player]
	var unlegged := {}    # his state -> Array of [metres, tick, player]
	var was := PackedVector3Array()
	var was_vel := PackedVector3Array()
	var was_down := PackedByteArray()
	was.resize(n)
	was_vel.resize(n)
	was_down.resize(n)
	var live_ticks := 0
	var ticks := 0
	var seen := ctx.telemetry.events.size()
	var limit := ctx.config.total_ticks() + SimConsts.TICK_HZ * 600
	while not m.finished and ticks < limit:
		for p in ctx.players:
			facing[p.id] = p.facing
			speed[p.id] = SimConsts.horizontal(p.vel).length()
			planted[p.id] = 1 if p.commit_planted else 0
			was[p.id] = p.pos
			was_vel[p.id] = p.vel
			was_down[p.id] = 1 if p.down else 0
		var was_live := ctx.in_play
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
			var who: SimPlayer = ctx.players[pid]
			# The ball as it reached him, stamped by `SimTouch.apply` beside
			# the event. Without it the push cannot be read.
			if who.anim_touch_tick == tick and not who.is_keeper:
				_read_push(e, who, tick, d, facing[pid], parts, pushes)
			if FOOT_KINDS.has(kind) and AIMED_KINDS.has(kind):
				struck[kind] = int(struck.get(kind, 0)) + 1
				_read_spin(e, who, tick, d, facing[pid], was_vel[pid], whips)
				if plant_from.has(pid):
					plant_travel.append([SimConsts.horizontal_length(
						(e["at"] as Vector3) - (plant_from[pid] as Vector3)), tick, pid])
					plant_from.erase(pid)
		for p in ctx.players:
			if not p.on_pitch:
				continue
			# The body over the foot he strikes off: from the tick the last
			# step lands (`SimExecution.wind_up`'s `plant_tick`) to the strike.
			if p.commit_planted and p.strike_at >= 0 and p.anim_plant_tick == tick:
				plant_from[p.id] = p.pos
			elif not p.commit_planted:
				plant_from.erase(p.id)
			var stepped := SimConsts.horizontal(p.pos - was[p.id])
			var now_pace := SimConsts.horizontal_length(p.vel)
			# A body on the floor: how far it goes from the tick it is down to
			# the tick it is up, and whether anything gives it pace there.
			if p.down and was_down[p.id] == 0:
				floor_open[p.id] = [0.0, tick, now_pace, p.anim]
			if floor_open.has(p.id):
				var open: Array = floor_open[p.id]
				if stepped.length() > 1.0 or not ctx.in_play:
					# A cut put him somewhere else: not a slide.
					floor_open.erase(p.id)
				elif not p.down:
					var why := "keeper, " if p.is_keeper else ""
					_add(floors, why + String(SimConsts.Anim.keys()[int(open[3])]).to_lower(),
						[float(open[0]), int(open[1]), p.id, float(open[2])])
					floor_open.erase(p.id)
				else:
					open[0] = float(open[0]) + stepped.length()
					if was_down[p.id] == 1 and now_pace > speed[p.id] + 0.05:
						floor_gain.append([now_pace - speed[p.id], tick, p.id])
			# Ground covered that neither the velocity he came into the tick
			# with nor the one he left it with accounts for: he was put there.
			if was_live and ctx.in_play:
				var owed := minf((stepped - SimConsts.horizontal(p.vel) * SimConsts.DT).length(),
					(stepped - SimConsts.horizontal(was_vel[p.id]) * SimConsts.DT).length())
				if owed > UNLEGGED:
					var state := "running"
					if p.down:
						state = "on the floor"
					elif p.commit_planted:
						state = "planted to strike"
					elif p.commit_ticks > 0:
						state = "thrown"
					elif now_pace < 0.5:
						state = "standing"
					_add(unlegged, state, [owed, tick, p.id])
		if was_live and ctx.in_play:
			live_ticks += 1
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
	print("  %-26s %6s %6s %6s %6s %8s" % ["", "n", "p50", "p95", "max", "flagged"])
	for kind in aimed.keys():
		var rows: Array = aimed[kind]
		var name: String = kind if kind is String else SimTelemetry.touch_name(kind)
		# A header is judged by its push, below: a ball flicked on goes
		# behind him off his forehead (`SimAerial.off_the_forehead`).
		var by_push: bool = name.begins_with("header")
		var flagged := 0 if by_push else rows.filter(func(r: Array) -> bool: return float(r[0]) > BEHIND_DEG).size()
		print("  %-26s %6d %6.0f %6.0f %6.0f %8s" % [name, rows.size(),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0), "by push" if by_push else str(flagged)])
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

	print("\nThe part that played it: where it had to be, against a man standing where he stood")
	print("  %-36s %6s %6s %6s %6s %8s" % ["", "n", "p50", "p95", "max", "flagged"])
	for row in PART_ROWS:
		if not parts.has(row[0]):
			continue
		var rows: Array = parts[row[0]]
		var low: float = row[1]
		var high: float = row[2]
		var flagged := rows.filter(func(r: Array) -> bool: return float(r[0]) > high or float(r[0]) < low).size()
		print("  %-36s %6d %6.2f %6.2f %6.2f %8d" % [row[0], rows.size(),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0), flagged])
		if flagged > 0:
			marks.append(["%s %.2f" % [row[0], _pct(rows, 1.0)], _worst(rows)])
	print("\nThe part's speed: m/s the boot, head or chest had to move at, against his body, to turn the ball in into the ball out")
	print("  (in: the ball's pace against him; out: its pace off him; turn: degrees between its way in and its way out)")
	print("  %-26s %6s %6s %6s %6s %6s %6s %6s %6s %8s" % ["", "n", "in", "out", "turn", "p50", "p95", "max", "limit", "flagged"])
	for kind in pushes.keys():
		var rows: Array = pushes[kind]
		var part: String = rows[0][6]
		var top: float = _pct_of(rows, 8, 0.5)
		var turned: Array = rows.filter(func(r: Array) -> bool: return float(r[5]) >= 0.0)
		var flagged := rows.filter(func(r: Array) -> bool: return float(r[0]) > float(r[8]) * LIMIT_SLACK).size()
		print("  %-26s %6d %6.1f %6.1f %6s %6.1f %6.1f %6.1f %6.1f %8d" % [kind, rows.size(),
			_pct_of(rows, 3, 0.5), _pct_of(rows, 4, 0.5),
			"-" if turned.is_empty() else "%.0f" % _pct_of(turned, 5, 0.5),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0), top, flagged])
		if flagged > 0:
			var w: Array = _worst(rows.filter(func(r: Array) -> bool: return float(r[0]) > float(r[8]) * LIMIT_SLACK))
			marks.append(["%s: the %s at %.1f m/s, against his %.1f, to send a ball arriving at %.1f away at %.1f" % [
				kind, part, float(w[0]), float(w[8]), float(w[3]), float(w[4])], w])
	print("\nSpin: footed balls whipped at %.0f rad/s or more, against the body that struck them" % WHIP)
	print("  (ratio: spin x radius over pace; off hips, off run-up: degrees the ball left toward its bend, + as a whip wants;")
	print("   square: left within %.0f degrees of his hips or the other way; first time: no wind-up; stretched: %.2f m or more away)" % [SQUARE_DEG, STRETCH])
	print("  %-13s %6s %7s %6s %6s %6s %9s %10s %7s %10s %9s" % ["", "struck", "whipped", "p50", "max", "ratio", "off hips", "off run-up", "square", "first time", "stretched"])
	for kind in _sorted_keys(struck):
		var rows: Array = whips.get(kind, [])
		if rows.is_empty():
			print("  %-13s %6d %7d" % [SimTelemetry.touch_name(kind), int(struck[kind]), 0])
			continue
		var square: Array = rows.filter(func(r: Array) -> bool: return float(r[4]) < SQUARE_DEG)
		var ran: Array = rows.filter(func(r: Array) -> bool: return not is_nan(float(r[5])))
		print("  %-13s %6d %7d %6.0f %6.0f %6.2f %9.0f %10s %7d %10d %9d" % [SimTelemetry.touch_name(kind),
			int(struck[kind]), rows.size(), _pct(rows, 0.5), _pct(rows, 1.0), _pct_of(rows, 3, 1.0),
			_pct_of(rows, 4, 0.5), "-" if ran.is_empty() else "%.0f" % _pct_of(ran, 5, 0.5), square.size(),
			rows.filter(func(r: Array) -> bool: return int(r[6]) == 1).size(),
			rows.filter(func(r: Array) -> bool: return int(r[7]) == 1).size()])
		if not square.is_empty():
			var w: Array = _worst(square)
			marks.append(["%s whipped at %.0f rad/s, leaving %.0f degrees off his hips" % [
				SimTelemetry.touch_name(kind), float(w[0]), float(w[4])], w])
	print("\nOver a planted foot: metres his body travelled from the last step landing to the strike  (flagged past %.1f)" % PLANT_TRAVEL)
	if plant_travel.is_empty():
		print("  none")
	else:
		var flagged := plant_travel.filter(func(r: Array) -> bool: return float(r[0]) > PLANT_TRAVEL).size()
		print("  %6d strikes, p50 %.2f, p95 %.2f, max %.2f, flagged %d" % [plant_travel.size(),
			_pct(plant_travel, 0.5), _pct(plant_travel, 0.95), _pct(plant_travel, 1.0), flagged])
		if flagged > 0:
			marks.append(["travelled %.2f m over his planted foot" % _pct(plant_travel, 1.0), _worst(plant_travel)])
	print("\nOn the floor: metres a body went from down to up, by what he was doing  (pace: m/s when he went down)")
	print("  %-22s %6s %6s %6s %6s %6s" % ["", "n", "p50", "p95", "max", "pace"])
	for why in _sorted_keys(floors):
		var rows: Array = floors[why]
		print("  %-22s %6d %6.2f %6.2f %6.2f %6.1f" % [why, rows.size(),
			_pct(rows, 0.5), _pct(rows, 0.95), _pct(rows, 1.0), _pct_of(rows, 3, 0.5)])
		marks.append(["%s: %.2f m along the floor" % [why, _pct(rows, 1.0)], _worst(rows)])
	if floors.is_empty():
		print("  nobody went down")
	if floor_gain.is_empty():
		print("  gaining pace on the floor: none")
	else:
		print("  gaining pace on the floor: %d ticks, worst +%.2f m/s in a tick" % [floor_gain.size(), _pct(floor_gain, 1.0)])
		marks.append(["gained %.2f m/s lying on the floor" % _pct(floor_gain, 1.0), _worst(floor_gain)])
	print("\nMoved without his legs: ground in a tick that his velocity does not account for, in play  (past %.0f mm)" % (UNLEGGED * 1000.0))
	print("  %-22s %8s %12s %8s" % ["", "ticks", "m a minute", "worst m"])
	var minutes := maxf(float(live_ticks) / float(SimConsts.TICK_HZ) / 60.0, 1e-3)
	for state in _sorted_keys(unlegged):
		var rows: Array = unlegged[state]
		var total := 0.0
		for r in rows:
			total += float(r[0])
		print("  %-22s %8d %12.2f %8.2f" % [state, rows.size(), total / minutes, _pct(rows, 1.0)])
		marks.append(["%s, moved %.2f m in a tick without his legs" % [state, _pct(rows, 1.0)], _worst(rows)])
	if unlegged.is_empty():
		print("  none")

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


## The rows of the part table: name, and the band outside which one is
## flagged.
const PART_ROWS := [
	["header: head from his feet, m", 0.0, HEAD_LEAN],
	["chest: chest from his feet, m", 0.0, CHEST_LEAN],
	["chest: ball's height, of his own", BODY_LOW, BODY_HIGH],
	["header: the push off his facing, deg", 0.0, rad_to_deg(SimAerial.NECK_ARC) + FOREHEAD_SLACK],
]


static func part_of(kind: int) -> String:
	if kind == SimTelemetry.Touch.HEADER:
		return HEAD
	if kind == SimTelemetry.Touch.CHEST:
		return BODY
	if FOOT_KINDS.has(kind) or kind == SimTelemetry.Touch.TACKLE or kind == SimTelemetry.Touch.POKE:
		return BOOT
	return ""


## One touch against the body: where the part had to be, and how fast.
##
## The ball's velocity changed by `out - in`, and the part pushed it along
## that line, from behind the ball on it. A part that gives a still ball
## `GIVES` times its own pace turns a ball arriving at `in` into `out` by
## moving at `in + (out - in) / GIVES` along the push; against his own body,
## less his velocity. Negative is a part giving way: a cushion.
static func _read_push(e: Dictionary, who: SimPlayer, tick: int, reach: float, hips: float,
		parts: Dictionary, pushes: Dictionary) -> void:
	var kind := int(e["kind"])
	var part := part_of(kind)
	if part == "":
		return
	var ball: Vector3 = e["from"]
	var at: Vector3 = e["at"]
	var v_in: Vector3 = who.anim_touch_in
	var v_out: Vector3 = e["vel"]
	var body := SimConsts.horizontal(who.vel)
	var change := v_out - v_in
	var push := change.normalized() if change.length() > PUSH_MIN else Vector3.ZERO
	if part == HEAD:
		# His head is behind the ball along the push. With no push to read,
		# the nearest it could be is straight between him and the ball.
		var back := push if push != Vector3.ZERO else SimConsts.horizontal(ball - at).normalized()
		var head := ball - back * (SimConsts.BALL_RADIUS + HEAD_RADIUS)
		_add(parts, PART_ROWS[0][0], [SimConsts.horizontal_length(head - at), tick, who.id])
		# And the push came off his forehead, or off the back of his head.
		if push != Vector3.ZERO:
			_add(parts, PART_ROWS[3][0], [rad_to_deg(push.angle_to(Vector3(cos(hips), 0.0, sin(hips)))), tick, who.id])
	elif part == BODY:
		var back := push if push != Vector3.ZERO else SimConsts.horizontal(ball - at).normalized()
		var chest := ball - back * SimConsts.BALL_RADIUS
		_add(parts, PART_ROWS[1][0], [SimConsts.horizontal_length(chest - at), tick, who.id])
		_add(parts, PART_ROWS[2][0], [ball.y / maxf(who.body_height(), 1.0), tick, who.id])
	if push == Vector3.ZERO:
		return
	var need := part_speed(v_in, v_out, body, part)
	var closing := (v_in - body).length()
	var turn := -1.0
	if SimConsts.horizontal_length(v_in) > ARRIVING and SimConsts.horizontal_length(v_out) > ARRIVING:
		turn = rad_to_deg(SimConsts.horizontal(v_in).angle_to(SimConsts.horizontal(v_out)))
	var key := SimTelemetry.touch_name(kind)
	if kind == SimTelemetry.Touch.HEADER:
		key = "header " + SimAerial.INTENT_NAMES[clampi(int(e.get("head", 0)), 0, SimAerial.INTENT_NAMES.size() - 1)]
	var limit: float = SimStrikeModel.boot_speed(who) if part == BOOT else float(PART_SPEED[part])
	_add(pushes, key, [need, tick, who.id, closing, v_out.length(), turn, part, reach, limit])


## A whipped ball against the hips and the run-up it left. Spin about the
## vertical bends the ball toward `UP.cross(vel)`, his left for spin up; the
## back of the ball then moves to his right, so the boot crossed it that way
## and the ball left to the left of the swing. Read off his hips the tick
## before and, where he was running, off his run.
static func _read_spin(e: Dictionary, who: SimPlayer, tick: int, reach: float,
		hips: float, run: Vector3, whips: Dictionary) -> void:
	var spin: Vector3 = e["spin"]
	var v := SimConsts.horizontal(e["vel"] as Vector3)
	if absf(spin.y) < WHIP or v.length() < 1.0:
		return
	var line := v.normalized()
	var off_hips := toward_bend(Vector3(cos(hips), 0.0, sin(hips)), line, spin.y)
	var off_run := NAN
	var flat := SimConsts.horizontal(run)
	if flat.length() > 1.5:
		off_run = toward_bend(flat.normalized(), line, spin.y)
	_add(whips, int(e["kind"]), [absf(spin.y), tick, who.id,
		absf(spin.y) * SimConsts.BALL_RADIUS / maxf((e["vel"] as Vector3).length(), 1.0),
		off_hips, off_run, 1 if who.struck_windup <= 0.0 else 0, 1 if reach >= STRETCH else 0])


## How fast `part` had to be moving, against a body moving at `body`, to turn
## a ball arriving at `v_in` into one leaving at `v_out`, m/s along the push.
static func part_speed(v_in: Vector3, v_out: Vector3, body: Vector3, part: String) -> float:
	var change := v_out - v_in
	if change.length() < 1e-6:
		return 0.0
	return (v_in - body).dot(change.normalized()) + change.length() / float(GIVES[part])


## Degrees a ball along `line` left to the side it bends to, against a swing
## along `swing` (both flat and unit), for sidespin `spin_y` about the
## vertical: + as a whip wants, - on the other side.
static func toward_bend(swing: Vector3, line: Vector3, spin_y: float) -> float:
	# Spin up bends it left, so a ball that bends right has spin down.
	return rad_to_deg(_right_of(swing, line)) * -signf(spin_y)


## The angle `to` lies to the right of `from`, radians, both flat and unit:
## +Z is the right of a man facing +X (`SimStrikeModel.lateral_of`).
static func _right_of(from: Vector3, to: Vector3) -> float:
	return atan2(from.cross(Vector3.UP).dot(to), from.dot(to))


static func _add(d: Dictionary, kind: Variant, row: Array) -> void:
	if not d.has(kind):
		d[kind] = []
	d[kind].append(row)


static func _limit_of(kind: int) -> float:
	if FOOT_KINDS.has(kind):
		return SimConsts.CONTROL_RANGE * REACH_SLACK
	# A ball taken down is reached as a foot reaches (`SimAerial`'s reach is
	# `HEAD_RANGE` over `HEADER_FROM` and `CONTROL_RANGE` under it).
	if kind == SimTelemetry.Touch.CHEST:
		return SimConsts.CONTROL_RANGE * REACH_SLACK
	if AIR_KINDS.has(kind):
		return SimAerial.HEAD_RANGE * REACH_SLACK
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


## The same of column `col`.
static func _pct_of(rows: Array, col: int, q: float) -> float:
	var vals: Array = rows.map(func(r: Array) -> float: return float(r[col]))
	vals.sort()
	return vals[clampi(int(ceil(q * float(vals.size()))) - 1, 0, vals.size() - 1)]


static func _worst(rows: Array) -> Array:
	var best: Array = rows[0]
	for r in rows:
		if float(r[0]) > float(best[0]):
			best = r
	return best
