class_name SimPoseAudit
extends RefCounted
## `./run.sh pose-audit`: the 3D view played headless, every drawn frame of
## every figure checked for the faults an eye catches first.
##
## None of these say a pose looks good. They say it cannot be right: a boot
## through the grass, a planted foot sliding, a figure upside down, a kick that
## never reached the ball. Each category keeps its worst moments and writes the
## worst one as a bookmark, so the owner watches a second of it rather than a
## match.

## A sole this far under the turf is through it, not on it.
const THROUGH := 0.04
## A foot within this of the turf is on it.
const ON_GRASS := 0.03
## A planted foot moving faster than this is sliding, or has been re-planted
## somewhere else in one frame. The roll off the toe moves the ankle a little.
const SKATE := 1.0
## How many frames before a strike tick the boot-to-ball gap is remembered: the
## drawn frame lags the snapshot, so contact is often drawn just before the
## strike tick arrives.
const STRIKE_BEFORE := 8
## Standing or walking with both soles this far off the grass is floating.
const FLOAT := 0.12
## At the strike the nearest boot point should be this close to the drawn ball's
## surface, somewhere inside `STRIKE_WINDOW` of the strike tick.
const STRIKE_GAP := 0.25
const STRIKE_WINDOW := 6
## A hand, a boot or the head moving this far in one frame against the man's
## own position has jumped rather than moved: 21 m/s, past anything a body does
## except a boot at the strike.
const SNAP := 0.35

const FOOTED := [
	SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS,
	SimTelemetry.Touch.THROUGH_BALL, SimTelemetry.Touch.CROSS,
	SimTelemetry.Touch.SHOT, SimTelemetry.Touch.CLEARANCE,
]
const UPRIGHT := [
	SimConsts.Anim.IDLE, SimConsts.Anim.JOG, SimConsts.Anim.RUN,
	SimConsts.Anim.SPRINT, SimConsts.Anim.TURN, SimConsts.Anim.SHUFFLE,
]
const STILL := [SimConsts.Anim.IDLE, SimConsts.Anim.TURN, SimConsts.Anim.SHUFFLE]

## What each category is, for the report, and how many occurrences fail it.
## Zero for the ones that cannot happen in a correct pose; a share of the
## samples for the ones a solver trades against reach.
const CATEGORIES := {
	"non-finite joint": ["a joint with a NaN or infinite rotation", 0.0],
	"upside down": ["head below the hips in a running or standing pose", 0.0],
	"through the grass": ["a sole more than 4 cm under the turf", 0.01],
	"floating": ["standing or walking with both feet off the grass", 0.01],
	"planted foot moves": ["a foot the gait has planted moving faster than 1 m/s: a slide or a pop", 0.01],
	"kick missed the ball": ["no boot within 25 cm of the ball around a footed strike", 0.10],
	"snap": ["a hand, a boot or the head 35 cm from where it was a frame before: a pose that jumped", 0.001],
}
## Advisory readability & camera legibility checks (PLAN.md §9.2, §9.5):
## reported alongside pose faults, never altering the pose pass/fail exit code.
const READABILITY := {
	"ball off-screen": "live-play frames with the ball outside the viewport",
	"ball near edge": "live-play frames with the ball in the outer 6% viewport margin",
	"camera whip-pan": "live-play frames where camera pan rate exceeds 60 deg/s",
	"receiver off-screen": "passes whose intended receiver is off-screen at the strike",
	"anim flicker": "figure-frames with 4+ discrete pose switches inside 0.5 s",
}
const EDGE_MARGIN := 0.06
const WHIP_PAN_DEG_S := 60.0
const FLICKER_WINDOW := 30
const FLICKER_MIN := 4

var seconds := 60.0
var frames := 0
var samples := 0
var counts := {}
var denominators := {}
var worst := {}
var read_counts := {}
var read_denoms := {}
var read_worst := {}
var _last_sole := {}
var _strikes := {}
var _recent_gap := {}
var _last_root := {}
var _last_reach := {}
var _last_cam_fwd := Vector3.ZERO
var _last_anim := {}
var _anim_flips := {}
var _seen_pass_tick := -1


func _init(audit_seconds: float) -> void:
	seconds = audit_seconds
	for c in CATEGORIES:
		counts[c] = 0
		denominators[c] = 0
		worst[c] = []
	for c in READABILITY:
		read_counts[c] = 0
		read_denoms[c] = 0
		read_worst[c] = []


## Checks the frame just drawn. Returns true once the audit has run its length.
func observe(view: SimMatchView3D) -> bool:
	frames += 1
	var snap := view._curr
	var ball: Vector3 = view._ball.global_position
	for i in mini(view._players.size(), snap.player_count):
		if snap.player_on_pitch[i] == 0:
			continue
		var node: Node3D = view._players[i]
		samples += 1
		# A restart puts a man on his spot in one tick. His feet go with him,
		# and that is not a pose fault.
		var root := node.global_position
		if _last_root.has(i) and SimConsts.horizontal_length(root - (_last_root[i] as Vector3)) > 1.0:
			_last_sole.erase("%dL" % i)
			_last_sole.erase("%dR" % i)
			_last_reach.erase(i)
		_last_root[i] = root
		_joints(view, node, i)
		_snap(view, node, i, root)
		_feet(view, node, i)
		_strike(view, node, i, ball)
		_anim_flicker(view, i)
	_readability(view, ball)
	return float(frames) / float(SimConsts.TICK_HZ) >= seconds or view._match.finished


func _count_read(category: String, hit: bool, value: float, view: SimMatchView3D, index: int) -> void:
	read_denoms[category] += 1
	if not hit:
		return
	read_counts[category] += 1
	var list: Array = read_worst[category]
	list.append([value, view._curr.tick, index])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if list.size() > 3:
		list.resize(3)


func _anim_flicker(view: SimMatchView3D, index: int) -> void:
	var raw: int = view._curr.player_anim[index]
	# Continuous locomotion gaits (`UPRIGHT`) all flow through `_pose_run`
	# without visual pops; collapse them into one mode so flicker reports
	# discrete pose transitions (one-shots / `EXHAUSTED` / etc.).
	var state: int = -1 if UPRIGHT.has(raw) else raw
	var tick: int = view._curr.tick
	var flips: Array = _anim_flips.get(index, [])
	if _last_anim.has(index) and int(_last_anim[index]) != state:
		flips.append(tick)
	_last_anim[index] = state
	while not flips.is_empty() and tick - int(flips[0]) > FLICKER_WINDOW:
		flips.pop_front()
	_anim_flips[index] = flips
	_count_read("anim flicker", flips.size() >= FLICKER_MIN, float(flips.size()), view, index)


func _readability(view: SimMatchView3D, ball: Vector3) -> void:
	var snap := view._curr
	if not snap.in_play or view._camera == null:
		_last_cam_fwd = Vector3.ZERO
		return
	var vp := view.get_viewport()
	if vp == null:
		return
	var sz := vp.get_visible_rect().size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var cam: Camera3D = view._camera
	# 1. Ball framing
	var behind := cam.is_position_behind(ball)
	var uv := cam.unproject_position(ball) / sz if not behind else Vector2(-1.0, -1.0)
	var off := behind or uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0
	var edge := (not off) and (uv.x < EDGE_MARGIN or uv.x > 1.0 - EDGE_MARGIN \
		or uv.y < EDGE_MARGIN or uv.y > 1.0 - EDGE_MARGIN)
	var edge_pen := 0.0 if not edge else maxf(
		maxf(EDGE_MARGIN - uv.x, uv.x - (1.0 - EDGE_MARGIN)),
		maxf(EDGE_MARGIN - uv.y, uv.y - (1.0 - EDGE_MARGIN)))
	_count_read("ball off-screen", off, 1.0, view, -1)
	_count_read("ball near edge", edge, edge_pen, view, -1)
	# 2. Camera whip-pan angular velocity
	var fwd := -cam.global_transform.basis.z.normalized()
	if _last_cam_fwd.length_squared() > 0.5:
		var deg_s := rad_to_deg(fwd.angle_to(_last_cam_fwd)) * float(SimConsts.TICK_HZ)
		_count_read("camera whip-pan", deg_s > WHIP_PAN_DEG_S, deg_s, view, -1)
	_last_cam_fwd = fwd
	# 3. Intended pass receiver visible at strike
	var ctx: SimContext = view._match.ctx
	var lt := ctx.ball.last_touch_tick
	if lt != _seen_pass_tick and lt >= 0 and snap.tick - lt <= 2 \
			and SimTelemetry.is_pass_kind(ctx.ball.last_touch_kind) \
			and ctx.ball.intended_target >= 0 and ctx.ball.intended_target < view._players.size():
		_seen_pass_tick = lt
		var tid := ctx.ball.intended_target
		var tpos: Vector3 = view._players[tid].global_position
		var tbehind := cam.is_position_behind(tpos)
		var tuv := cam.unproject_position(tpos) / sz if not tbehind else Vector2(-1.0, -1.0)
		var toff := tbehind or tuv.x < 0.0 or tuv.x > 1.0 or tuv.y < 0.0 or tuv.y > 1.0
		_count_read("receiver off-screen", toff, 1.0, view, tid)


func _count(category: String, hit: bool, value: float, view: SimMatchView3D, index: int) -> void:
	denominators[category] += 1
	if not hit:
		return
	counts[category] += 1
	var list: Array = worst[category]
	list.append([value, view._curr.tick, index, view._curr.player_anim[index]])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if list.size() > 3:
		list.resize(3)


func _joints(view: SimMatchView3D, node: Node3D, index: int) -> void:
	var bad := false
	for name in ["HipL", "HipR", "KneeL", "KneeR", "AnkleL", "AnkleR", "Head"]:
		var joint := SimMatchView3D._joint(node, name)
		if joint != null and not joint.global_transform.is_finite():
			bad = true
	_count("non-finite joint", bad, 1.0, view, index)
	if not UPRIGHT.has(view._curr.player_anim[index]):
		return
	var head := SimMatchView3D._joint(node, "Head")
	var hip_l := SimMatchView3D._joint(node, "HipL")
	var hip_r := SimMatchView3D._joint(node, "HipR")
	if head == null or hip_l == null or hip_r == null:
		return
	var hips := (hip_l.global_position.y + hip_r.global_position.y) * 0.5
	var below := hips - head.global_position.y
	_count("upside down", below > 0.0, below, view, index)


## The extremities against the man's own position, frame to frame: the head,
## each hand -- a quarter of a metre down the forearm from the elbow -- and each
## ankle. What the eye sees snap is one of these jumping.
func _snap(view: SimMatchView3D, node: Node3D, index: int, root: Vector3) -> void:
	var now := PackedVector3Array()
	for name in ["Head", "ElbowL", "ElbowR", "AnkleL", "AnkleR"]:
		var joint := SimMatchView3D._joint(node, name)
		if joint == null:
			now.append(Vector3.ZERO)
		elif name.begins_with("Elbow"):
			now.append(joint.global_transform * Vector3(0.0, -0.25, 0.0) - root)
		else:
			now.append(joint.global_position - root)
	if _last_reach.has(index):
		var before: PackedVector3Array = _last_reach[index]
		var most := 0.0
		for k in now.size():
			most = maxf(most, now[k].distance_to(before[k]))
		_count("snap", most > SNAP, most, view, index)
	_last_reach[index] = now


## A boot's own vertices in the ankle's frame, cached on first use: `all`, a
## sample of the whole boot for the kick, and `sole`, the ones within 5 cm of
## its underside for the grass. Measured off the drawn meshes rather than the
## pose code's cached rest points, so the audit checks what is drawn.
func _boot(node: Node3D, tag: String) -> Dictionary:
	var key := "audit_boot_" + tag
	if node.has_meta(key):
		return node.get_meta(key)
	var ankle := SimMatchView3D._joint(node, "Ankle" + tag)
	var out := {"all": PackedVector3Array(), "sole": PackedVector3Array()}
	if ankle != null:
		var to_ankle := ankle.global_transform.affine_inverse()
		var points := PackedVector3Array()
		for m in ankle.find_children("*", "MeshInstance3D", true, false):
			var mesh := m as MeshInstance3D
			if mesh.mesh == null:
				continue
			var faces := mesh.mesh.get_faces()
			var into := to_ankle * mesh.global_transform
			for v in faces:
				points.append(into * v)
		# Faces repeat every shared vertex; a dictionary keyed on the point
		# keeps one of each.
		var unique := {}
		for p in points:
			unique[p.snappedf(0.005)] = true
		var distinct: Array = unique.keys()
		var low := INF
		for p in distinct:
			low = minf(low, (p as Vector3).y)
		var sole: Array = distinct.filter(func(p: Vector3) -> bool: return p.y <= low + 0.05)
		for i in distinct.size():
			if i % maxi(1, distinct.size() / 60) == 0:
				out["all"].append(distinct[i])
		for i in sole.size():
			if i % maxi(1, sole.size() / 24) == 0:
				out["sole"].append(sole[i])
	node.set_meta(key, out)
	return out


func _boot_low(node: Node3D, tag: String) -> float:
	var ankle := SimMatchView3D._joint(node, "Ankle" + tag)
	if ankle == null:
		return INF
	var xf := ankle.global_transform
	var low := INF
	for p in _boot(node, tag)["sole"]:
		low = minf(low, (xf * (p as Vector3)).y)
	return low


func _feet(view: SimMatchView3D, node: Node3D, index: int) -> void:
	var anim: int = view._curr.player_anim[index]
	var lowest := INF
	var through := 0.0
	for tag in ["L", "R"]:
		var low := _boot_low(node, tag)
		if is_inf(low):
			continue
		var ankle := SimMatchView3D._joint(node, "Ankle" + tag).global_position
		var height := low - view._turf(ankle.x, ankle.z)
		lowest = minf(lowest, height)
		through = maxf(through, -height)
		# Planted is the pose code's own word for it: a foot the gait has
		# anchored to the grass. It should not move at all until released.
		var key := "%d%s" % [index, tag]
		# Fully planted: the gait holds it at full weight and is not taking a
		# settling step. Fading in or out it is meant to move. Measured at the
		# toe, which is the point the roll off the foot keeps still.
		var contact: Dictionary = (node.get_meta("gait_contacts", {}) as Dictionary).get(tag, {})
		var planted: bool = float(contact.get("weight", 0.0)) >= 0.99 and not contact.has("settle_clock")
		var feet: Dictionary = node.get_meta("feet_rest", {})
		var toe := ankle
		if feet.has(tag):
			toe = SimMatchView3D._joint(node, "Ankle" + tag).global_transform * (feet[tag]["sole_tip"] as Vector3)
		if planted and _last_sole.has(key):
			var before: Vector3 = _last_sole[key]
			var speed := SimConsts.horizontal_length(toe - before) * float(SimConsts.TICK_HZ)
			_count("planted foot moves", speed > SKATE, speed, view, index)
		if planted:
			_last_sole[key] = toe
		else:
			_last_sole.erase(key)
	if is_inf(lowest):
		return
	_count("through the grass", through > THROUGH, through, view, index)
	if STILL.has(anim) and view._curr.player_vel[index].length() < 2.0:
		_count("floating", lowest > FLOAT, lowest, view, index)


## Opens a window at every footed strike and closes it once the ball has had
## time to leave, judged on the nearest the boot came to the ball inside it.
func _strike(view: SimMatchView3D, node: Node3D, index: int, ball: Vector3) -> void:
	var snap := view._curr
	var gap := INF
	if node.global_position.distance_to(ball) <= 2.5:
		gap = _boot_gap(node, ball)
	var recent: Array = _recent_gap.get(index, [])
	recent.append(gap)
	if recent.size() > STRIKE_BEFORE:
		recent.pop_front()
	_recent_gap[index] = recent
	var tick: int = snap.player_touch_tick[index]
	var kind: int = snap.player_touch_kind[index]
	if FOOTED.has(kind) and tick >= 0 and not _strikes.has(index) \
			and snap.tick - tick <= STRIKE_WINDOW and int(node.get_meta("audited_strike", -1)) != tick:
		node.set_meta("audited_strike", tick)
		var best := INF
		for g in recent:
			best = minf(best, g)
		_strikes[index] = {"tick": tick, "best": best}
	if not _strikes.has(index):
		return
	var open: Dictionary = _strikes[index]
	open["best"] = minf(float(open["best"]), gap)
	if snap.tick - int(open["tick"]) >= STRIKE_WINDOW:
		_strikes.erase(index)
		var best: float = open["best"]
		_count("kick missed the ball", best > STRIKE_GAP, best, view, index)


## The nearest any part of either boot comes to the drawn ball's surface.
func _boot_gap(node: Node3D, ball: Vector3) -> float:
	var best := INF
	for tag in ["L", "R"]:
		var ankle := SimMatchView3D._joint(node, "Ankle" + tag)
		if ankle == null:
			continue
		var xf := ankle.global_transform
		for p in _boot(node, tag)["all"]:
			best = minf(best, (xf * (p as Vector3)).distance_to(ball) - SimMatchView3D.BALL_DRAW_RADIUS)
	return best


## Prints the table, writes a bookmark for the worst moment of every failing
## category, and returns the process exit code.
func finish(view: SimMatchView3D) -> int:
	print("Pose audit: seed %d, %d frames, %d figure-frames" % [view.match_seed, frames, samples])
	print("  %-22s %8s %8s %8s  %s" % ["", "count", "of", "share", "limit"])
	var failed := 0
	for c in CATEGORIES:
		var n: int = denominators[c]
		var share := float(counts[c]) / float(maxi(n, 1))
		var limit: float = CATEGORIES[c][1]
		var bad: bool = share > limit if limit > 0.0 else int(counts[c]) > 0
		var shown: bool = bad or int(counts[c]) > 0
		if bad:
			failed += 1
		print("  %-22s %8d %8d %7.2f%%  %s%s" % [c, counts[c], n, 100.0 * share,
			("%.1f%%" if limit < 0.01 else "%.0f%%") % (100.0 * limit) if limit > 0.0 else "none",
			"   FAIL" if bad else ""])
		print("  %-22s %s" % ["", CATEGORIES[c][0]])
		for w in (worst[c] if shown else []):
			var p: SimPlayer = view._match.ctx.players[int(w[2])]
			print("  %-22s   %.2f  tick %d  #%d %s  %s" % ["", w[0], w[1], p.shirt,
				SimRole.name_of(p.role), SimConsts.Anim.keys()[int(w[3])]])
		if bad and not worst[c].is_empty():
			var top: Array = worst[c][0]
			var flags: String = view._replay_command(int(top[1])).split("--around 6")[1].strip_edges()
			var stem := ClipBookmark.write(view.match_seed, int(top[1]),
				"pose: %s (%.2f), player %d" % [c, top[0], int(top[2])], flags)
			print("  %-22s   watch: ./run.sh view3d --from-bookmark %s" % ["", stem])
	print("%d categories over their limit" % failed)
	print("\nReadability & camera  (advisory; does not fail pose-audit)")
	print("  %-22s %8s %8s %8s" % ["", "count", "of", "share"])
	for c in READABILITY:
		var rn: int = read_denoms[c]
		var rshare := float(read_counts[c]) / float(maxi(rn, 1))
		print("  %-22s %8d %8d %7.2f%%   %s" % [c, read_counts[c], rn, 100.0 * rshare, READABILITY[c]])
		for w in read_worst[c]:
			var pid := int(w[2])
			var who := ""
			if pid >= 0 and pid < view._match.ctx.players.size():
				var p: SimPlayer = view._match.ctx.players[pid]
				who = "  #%d %s" % [p.shirt, SimRole.name_of(p.role)]
			print("  %-22s   %.2f  tick %d%s" % ["", w[0], w[1], who])
	return 1 if failed > 0 else 0
