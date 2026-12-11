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

## Anything on the turf moving faster than this without being lifted is
## sliding: half a centimetre a frame.
const SLIDE := 0.3
## Ticks either side of a strike, after a touch and before a pass arrives
## that the foot playing the ball is left out of the slide: half a second.
const AT_THE_BALL := 30
## Ticks at the start of a match or a trial left out of the slides.
const SETTLE_TICKS := 6
## A body is down when its hips are under this share of where a straight leg
## holds them and some of its trunk or a thigh is this near the turf.
const BODY_DOWN := 0.75
const BODY_ON_GRASS := 0.05

const FOOTED := [
	SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS,
	SimTelemetry.Touch.THROUGH_BALL, SimTelemetry.Touch.CROSS,
	SimTelemetry.Touch.SHOT, SimTelemetry.Touch.CLEARANCE,
]
## The joints a figure is built on. Each carries its own meshes, so a part is
## a list of them.
const JOINTS := ["Spine", "Neck", "Head", "ShoulderL", "ShoulderR", "ElbowL", "ElbowR",
	"HandL", "HandR", "HipL", "HipR", "KneeL", "KneeR", "AnkleL", "AnkleR"]
const PARTS := {
	"boot": ["AnkleL", "AnkleR"],
	"head": ["Head"],
	"trunk": ["Spine", "HipL", "HipR"],
	"hands": ["ElbowL", "ElbowR", "HandL", "HandR"],
	"any": JOINTS,
}
## The part each touch is played with and the category it is judged in.
## A footed strike is the boot's, as it always was; a dribble, a first touch
## and a tackle are the boot's too; a header the head's; a ball taken down
## the trunk's or a thigh's; a catch and a throw the hands'; and a block, a
## parry or a ball that ran into him any part of him.
const TOUCH_PART := {
	SimTelemetry.Touch.GROUND_PASS: ["boot", "kick missed the ball"],
	SimTelemetry.Touch.LOFTED_PASS: ["boot", "kick missed the ball"],
	SimTelemetry.Touch.THROUGH_BALL: ["boot", "kick missed the ball"],
	SimTelemetry.Touch.CROSS: ["boot", "kick missed the ball"],
	SimTelemetry.Touch.SHOT: ["boot", "kick missed the ball"],
	SimTelemetry.Touch.CLEARANCE: ["boot", "kick missed the ball"],
	SimTelemetry.Touch.DRIBBLE: ["boot", "touch missed the ball"],
	SimTelemetry.Touch.FIRST_TOUCH: ["boot", "touch missed the ball"],
	SimTelemetry.Touch.TACKLE: ["boot", "touch missed the ball"],
	SimTelemetry.Touch.POKE: ["boot", "touch missed the ball"],
	SimTelemetry.Touch.HEADER: ["head", "header missed the ball"],
	SimTelemetry.Touch.CHEST: ["trunk", "chest missed the ball"],
	SimTelemetry.Touch.KEEPER_CATCH: ["hands", "hands missed the ball"],
	SimTelemetry.Touch.KEEPER_THROW: ["hands", "hands missed the ball"],
	SimTelemetry.Touch.THROW_IN: ["hands", "hands missed the ball"],
	SimTelemetry.Touch.KEEPER_PARRY: ["any", "body missed the ball"],
	SimTelemetry.Touch.BLOCK: ["any", "body missed the ball"],
	SimTelemetry.Touch.DEFLECTION: ["any", "body missed the ball"],
}
## Poses that go along the grass on purpose: a slide, a dive, a keeper spread
## at a man's feet. What slides in them is carried by the pace he went down
## with (`./run.sh act-audit`, *On the floor*, says how far).
const ALONG_THE_GRASS := [
	SimConsts.Anim.SLIDE, SimConsts.Anim.DIVE_LEFT, SimConsts.Anim.DIVE_RIGHT,
	SimConsts.Anim.KEEPER_SPREAD, SimConsts.Anim.CELEBRATE,
]
const UPRIGHT := [
	SimConsts.Anim.IDLE, SimConsts.Anim.JOG, SimConsts.Anim.RUN,
	SimConsts.Anim.SPRINT, SimConsts.Anim.TURN, SimConsts.Anim.SHUFFLE,
]
const STILL := [SimConsts.Anim.IDLE, SimConsts.Anim.TURN, SimConsts.Anim.SHUFFLE]

## What each category is, for the report, how many occurrences fail it, and
## whether it is held. Zero for the ones that cannot happen in a correct pose;
## a share of the samples for the ones a solver trades against reach. A
## category that is not held is wanted: football the figure does not reliably
## do yet, printed with its share and its worst moments and never failed
## (`./run.sh scenario --checks` has the same two words). When the mechanic
## lands, flip it to held.
const CATEGORIES := {
	"non-finite joint": ["a joint with a NaN or infinite rotation", 0.0, true],
	"upside down": ["head below the hips in a running or standing pose", 0.0, true],
	"through the grass": ["a sole more than 4 cm under the turf", 0.01, true],
	"floating": ["standing or walking with both feet off the grass", 0.01, true],
	"planted foot moves": ["a foot the gait has planted moving faster than 1 m/s: a slide or a pop", 0.01, true],
	"kick missed the ball": ["no boot within 25 cm of the ball around a footed strike", 0.10, true],
	"snap": ["a hand, a boot or the head 35 cm from where it was a frame before: a pose that jumped", 0.001, true],
	"foot slides": ["a sole on the grass moving faster than 0.3 m/s, whatever the pose, the body up", 0.01, false],
	"hand slides": ["a hand on the grass moving faster than 0.3 m/s", 0.01, false],
	"body slides": ["a body down on the turf, not in a slide or a dive, moving faster than 0.3 m/s", 0.01, false],
	"touch missed the ball": ["no boot within 25 cm of the ball at a dribble, a first touch, a tackle or a poke", 0.10, false],
	"header missed the ball": ["no part of the head within 25 cm of the ball at a header", 0.10, true],
	"chest missed the ball": ["no part of the trunk or the thighs within 25 cm of the ball taken down", 0.10, false],
	"hands missed the ball": ["no hand or forearm within 25 cm of the ball at a catch or a throw", 0.10, false],
	"body missed the ball": ["no part of him within 25 cm of the ball at a block, a parry or a deflection", 0.10, false],
	"heads meet": ["two heads (skull and hair) more than 3 cm into each other, of pairs of men within 1.2 m", 0.001, true],
}
## Two heads this far into each other are through each other, not touching.
const HEADS_MEET := 0.03
## Pairs further apart than this at the feet are not checked: no pose reaches.
const HEADS_NEAR := 1.2
## The categories that are a gap to the ball, for the contact table.
const CONTACTS := ["kick missed the ball", "touch missed the ball", "header missed the ball",
	"chest missed the ball", "hands missed the ball", "body missed the ball"]
## And the ones that are a slide, for the metres.
const SLIDES := ["foot slides", "hand slides", "body slides"]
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
var _recent := {}
var _gaps := {}
var _slid := {}
var _last_soles := {}
var _last_hand := {}
var _last_root := {}
var _last_reach := {}
var _last_cam_fwd := Vector3.ZERO
var _last_anim := {}
var _anim_flips := {}
var _seen_pass_tick := -1
## The heads that met, by the two poses they were in.
var _head_poses := {}
## The men put on a spot this frame, whose feet the heads check leaves alone.
var _placed := {}


func _init(audit_seconds: float) -> void:
	seconds = audit_seconds
	for c in CATEGORIES:
		counts[c] = 0
		denominators[c] = 0
		worst[c] = []
	for c in CONTACTS:
		_gaps[c] = []
	for c in SLIDES:
		_slid[c] = 0.0
	for c in READABILITY:
		read_counts[c] = 0
		read_denoms[c] = 0
		read_worst[c] = []


## Checks the frame just drawn. Returns true once the audit has run its length.
func observe(view: SimMatchView3D) -> bool:
	frames += 1
	var snap := view._curr
	_placed.clear()
	var ball: Vector3 = view._ball.global_position
	for i in mini(view._players.size(), snap.player_count):
		if snap.player_on_pitch[i] == 0:
			continue
		var node: Node3D = view._players[i]
		samples += 1
		# A restart puts a man on his spot in one tick. His feet go with him,
		# and that is not a pose fault.
		var root := node.global_position
		var went := SimConsts.horizontal_length(root - (_last_root[i] as Vector3)) if _last_root.has(i) else 0.0
		if went > 1.0:
			_placed[i] = true
			for tag in ["L", "R"]:
				_last_sole.erase("%d%s" % [i, tag])
				_last_soles.erase("%d%s" % [i, tag])
				_last_hand.erase("%d%s" % [i, tag])
			_last_reach.erase(i)
			went = 0.0
		_last_root[i] = root
		_joints(view, node, i)
		_snap(view, node, i, root)
		_feet(view, node, i)
		# The first ticks stand everyone where the match or a scenario's
		# trial starts them; nothing has moved yet to have slid.
		if snap.tick > SETTLE_TICKS:
			_slides(view, node, i, went * float(SimConsts.TICK_HZ))
		else:
			for tag in ["L", "R"]:
				_last_soles.erase("%d%s" % [i, tag])
				_last_hand.erase("%d%s" % [i, tag])
		_contact(view, node, i, ball)
		_anim_flicker(view, i)
	_heads(view)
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


## Every pair of men standing near each other, their heads as balls
## (`SimMatchView3D.head_ball`, the skull and its hair), as drawn this frame. A
## man put on his spot for a restart this frame is left out: the sim's spacing
## has not had a tick to push him off a man already there.
func _heads(view: SimMatchView3D) -> void:
	var snap := view._curr
	var n := mini(view._players.size(), snap.player_count)
	for a in n:
		if snap.player_on_pitch[a] == 0 or _placed.has(a):
			continue
		var na: Node3D = view._players[a]
		for b in range(a + 1, n):
			if snap.player_on_pitch[b] == 0 or _placed.has(b):
				continue
			var nb: Node3D = view._players[b]
			if SimConsts.horizontal_length(na.global_position - nb.global_position) > HEADS_NEAR:
				continue
			var into := -SimMatchView3D.heads_apart(na, nb)
			if is_inf(into):
				continue
			if into > HEADS_MEET:
				var names := [SimConsts.Anim.keys()[snap.player_anim[a]], SimConsts.Anim.keys()[snap.player_anim[b]]]
				names.sort()
				var key := "%s + %s" % names
				_head_poses[key] = int(_head_poses.get(key, 0)) + 1
			_count("heads meet", into > HEADS_MEET, into, view, a)
			# The other man, so the report names both.
			for w in worst["heads meet"]:
				if w.size() == 4 and int(w[1]) == snap.tick and int(w[2]) == a and is_equal_approx(float(w[0]), into):
					w.append(b)
					w.append(snap.player_anim[b])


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
	# A man going up for a header, or coming down from one that went to
	# someone else, is in the air on purpose (`SimMatchView3D._pose_aerial`).
	if STILL.has(anim) and view._curr.player_vel[index].length() < 2.0 \
			and float(node.get_meta("air_y", 0.0)) <= 0.0:
		_count("floating", lowest > FLOAT, lowest, view, index)


## Whether the figure is down on the turf: its hips under where a straight
## leg holds them, read off the leg's own drawn lengths so a leap does not
## raise the mark, and some of its trunk or a thigh on the grass. Hips low
## alone is a crouch or a lunge.
func _down(view: SimMatchView3D, node: Node3D) -> bool:
	var hip_l := SimMatchView3D._joint(node, "HipL")
	var hip_r := SimMatchView3D._joint(node, "HipR")
	if hip_l == null or hip_r == null:
		return false
	if not node.has_meta("audit_leg"):
		var knee := SimMatchView3D._joint(node, "KneeL")
		var ankle := SimMatchView3D._joint(node, "AnkleL")
		var leg := 0.0
		if knee != null and ankle != null:
			var under := 0.0
			for p in _boot(node, "L")["sole"]:
				under = maxf(under, -(p as Vector3).y)
			leg = hip_l.global_position.distance_to(knee.global_position) \
				+ knee.global_position.distance_to(ankle.global_position) + under
		node.set_meta("audit_leg", leg)
	var mid := (hip_l.global_position + hip_r.global_position) * 0.5
	var turf := view._turf(mid.x, mid.z)
	if mid.y - turf >= float(node.get_meta("audit_leg")) * BODY_DOWN:
		return false
	for name in PARTS["trunk"]:
		var joint := SimMatchView3D._joint(node, name)
		if joint == null:
			continue
		var xf := joint.global_transform
		for p in _own(node, name):
			if (xf * (p as Vector3)).y - turf <= BODY_ON_GRASS:
				return true
	return false


## Anything on the grass that moves along it without being lifted, in any
## pose: a sole, a hand, a body lying there. "Planted foot moves" asks the
## gait about the feet it has planted; this asks the drawn figure about
## whatever is touching the turf. A sole is judged on the stillest of its
## points that were on the grass both frames, so a foot turning on the ball of
## itself is not a slide and a foot carried along is. `root_speed` is the
## figure's own over the grass.
func _slides(view: SimMatchView3D, node: Node3D, index: int, root_speed: float) -> void:
	var anim: int = view._curr.player_anim[index]
	var along := ALONG_THE_GRASS.has(anim)
	var down := _down(view, node)
	if down and not along:
		_count("body slides", root_speed > SLIDE, root_speed, view, index)
		if root_speed > SLIDE:
			_slid["body slides"] += root_speed / float(SimConsts.TICK_HZ)
	var playing := _playing_foot(view, index)
	for tag in ["L", "R"]:
		var key := "%d%s" % [index, tag]
		var ankle := SimMatchView3D._joint(node, "Ankle" + tag)
		if ankle != null:
			var xf := ankle.global_transform
			var turf := view._turf(xf.origin.x, xf.origin.z)
			var now := PackedVector3Array()
			var on := PackedByteArray()
			for p in _boot(node, tag)["sole"]:
				var at := xf * (p as Vector3)
				now.append(at)
				on.append(1 if at.y - turf <= ON_GRASS else 0)
			if _last_soles.has(key) and not down and not along and tag != playing:
				var before: Array = _last_soles[key]
				var stillest := INF
				for k in mini(now.size(), (before[0] as PackedVector3Array).size()):
					if on[k] == 1 and (before[1] as PackedByteArray)[k] == 1:
						stillest = minf(stillest, SimConsts.horizontal_length(now[k] - (before[0] as PackedVector3Array)[k]))
				if not is_inf(stillest):
					var speed := stillest * float(SimConsts.TICK_HZ)
					_count("foot slides", speed > SLIDE, speed, view, index)
					if speed > SLIDE:
						_slid["foot slides"] += stillest
			_last_soles[key] = [now, on]
		var hand := SimMatchView3D._joint(node, "Hand" + tag)
		if hand == null:
			continue
		var hxf := hand.global_transform
		var lowest := hxf.origin.y
		for p in _own(node, "Hand" + tag):
			lowest = minf(lowest, (hxf * (p as Vector3)).y)
		var on_grass := lowest - view._turf(hxf.origin.x, hxf.origin.z) <= ON_GRASS
		if on_grass and _last_hand.has(key) and not along:
			var moved := SimConsts.horizontal_length(hxf.origin - (_last_hand[key] as Vector3))
			var speed := moved * float(SimConsts.TICK_HZ)
			_count("hand slides", speed > SLIDE, speed, view, index)
			if speed > SLIDE:
				_slid["hand slides"] += moved
		if on_grass:
			_last_hand[key] = hxf.origin
		else:
			_last_hand.erase(key)


## The foot that is at the ball, "" for neither: swung at a strike, set down
## on a touch, or reaching for a pass about to arrive. It goes along the grass
## because the ball is on it.
func _playing_foot(view: SimMatchView3D, index: int) -> String:
	var snap := view._curr
	var strike: int = snap.player_strike[index]
	var touch: int = snap.player_touch_tick[index]
	if (strike >= 0 and absi(snap.tick - strike) <= AT_THE_BALL) \
			or (touch >= 0 and snap.tick - touch >= 0 and snap.tick - touch <= AT_THE_BALL):
		return SimMatchView3D._side(snap.player_foot[index])
	var receive: int = snap.player_receive_tick[index]
	if receive >= 0 and receive - snap.tick >= 0 and receive - snap.tick <= AT_THE_BALL:
		return SimMatchView3D._side(snap.player_receive_foot[index])
	return ""


## A joint's own drawn vertices in its frame, cached: the meshes under it,
## down to the next joint and not into it. A boot's are `_boot`'s, so the kick
## is measured on the points it always was.
func _own(node: Node3D, joint_name: String) -> PackedVector3Array:
	if joint_name.begins_with("Ankle"):
		return _boot(node, joint_name.substr(5))["all"]
	var key := "audit_own_" + joint_name
	if node.has_meta(key):
		return node.get_meta(key)
	var out := PackedVector3Array()
	var joint := SimMatchView3D._joint(node, joint_name)
	if joint != null:
		var unique := {}
		_gather(joint, joint.global_transform.affine_inverse(), unique)
		var distinct: Array = unique.keys()
		for i in distinct.size():
			if i % maxi(1, distinct.size() / 60) == 0:
				out.append(distinct[i])
	node.set_meta(key, out)
	return out


func _gather(from: Node, to_joint: Transform3D, unique: Dictionary) -> void:
	for child in from.get_children():
		if JOINTS.has(String(child.name)):
			continue
		var mesh := child as MeshInstance3D
		if mesh != null and mesh.mesh != null and mesh.visible:
			var into := to_joint * mesh.global_transform
			for v in mesh.mesh.get_faces():
				unique[(into * v).snappedf(0.005)] = true
		_gather(child, to_joint, unique)


## Where every joint of a figure near the ball is this frame, or nothing for
## one that is not near it.
func _pose_of(node: Node3D, ball: Vector3) -> Dictionary:
	if SimConsts.horizontal_length(node.global_position - ball) > 2.5:
		return {}
	var out := {"ball": ball}
	for name in JOINTS:
		var joint := SimMatchView3D._joint(node, name)
		if joint != null:
			out[name] = joint.global_transform
	return out


## The nearest a part came to the drawn ball's surface in a remembered frame.
func _part_gap(node: Node3D, part: String, pose: Dictionary) -> float:
	if pose.is_empty():
		return INF
	var ball: Vector3 = pose["ball"]
	var best := INF
	for name in PARTS[part]:
		if not pose.has(name):
			continue
		var xf: Transform3D = pose[name]
		for p in _own(node, name):
			best = minf(best, (xf * (p as Vector3)).distance_to(ball) - SimMatchView3D.BALL_DRAW_RADIUS)
	return best


## Opens a window at every touch and closes it once the ball has had time to
## leave, judged on the nearest the part that played it came to the ball
## inside it. The frames before the touch are remembered as poses, since the
## part is not known until the touch says what it was.
func _contact(view: SimMatchView3D, node: Node3D, index: int, ball: Vector3) -> void:
	var snap := view._curr
	var pose := _pose_of(node, ball)
	var recent: Array = _recent.get(index, [])
	recent.append(pose)
	if recent.size() > STRIKE_BEFORE:
		recent.pop_front()
	_recent[index] = recent
	var tick: int = snap.player_touch_tick[index]
	var kind: int = snap.player_touch_kind[index]
	if TOUCH_PART.has(kind) and tick >= 0 and not _strikes.has(index) \
			and snap.tick - tick <= STRIKE_WINDOW and int(node.get_meta("audited_strike", -1)) != tick:
		node.set_meta("audited_strike", tick)
		var part: String = TOUCH_PART[kind][0]
		var best := INF
		for seen in recent:
			best = minf(best, _part_gap(node, part, seen))
		_strikes[index] = {"tick": tick, "best": best, "part": part, "category": TOUCH_PART[kind][1]}
	if not _strikes.has(index):
		return
	var open: Dictionary = _strikes[index]
	open["best"] = minf(float(open["best"]), _part_gap(node, open["part"], pose))
	if snap.tick - int(open["tick"]) >= STRIKE_WINDOW:
		_strikes.erase(index)
		var best: float = open["best"]
		_count(open["category"], best > STRIKE_GAP, best, view, index)
		if not is_inf(best):
			(_gaps[open["category"]] as Array).append(best)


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
		var held: bool = CATEGORIES[c][2]
		var bad: bool = share > limit if limit > 0.0 else int(counts[c]) > 0
		var shown: bool = bad or int(counts[c]) > 0
		if bad and held:
			failed += 1
		print("  %-22s %8d %8d %7.2f%%  %s%s%s" % [c, counts[c], n, 100.0 * share,
			("%.1f%%" if limit < 0.01 else "%.0f%%") % (100.0 * limit) if limit > 0.0 else "none",
			"" if held else "  wanted",
			("   FAIL" if held else "   over") if bad else ""])
		print("  %-22s %s" % ["", CATEGORIES[c][0]])
		for w in (worst[c] if shown else []):
			var p: SimPlayer = view._match.ctx.players[int(w[2])]
			var with := ""
			if w.size() > 5:
				var o: SimPlayer = view._match.ctx.players[int(w[4])]
				with = "  with #%d %s  %s" % [o.shirt, SimRole.name_of(o.role), SimConsts.Anim.keys()[int(w[5])]]
			print("  %-22s   %.2f  tick %d  #%d %s  %s%s" % ["", w[0], w[1], p.shirt,
				SimRole.name_of(p.role), SimConsts.Anim.keys()[int(w[3])], with])
		if bad and not worst[c].is_empty():
			var top: Array = worst[c][0]
			var flags: String = view._replay_command(int(top[1])).split("--around 6")[1].strip_edges()
			var stem := ClipBookmark.write(view.match_seed, int(top[1]),
				"pose: %s (%.2f), player %d" % [c, top[0], int(top[2])], flags)
			print("  %-22s   watch: ./run.sh view3d --from-bookmark %s" % ["", stem])
	print("%d held categories over their limit" % failed)
	print("\nContact: the nearest the part came to the drawn ball's surface around each touch, cm")
	print("  %-22s %8s %8s %8s %8s" % ["", "n", "p50", "p95", "max"])
	for c in CONTACTS:
		var gaps: Array = _gaps[c]
		if gaps.is_empty():
			continue
		gaps.sort()
		print("  %-22s %8d %8.0f %8.0f %8.0f" % [c.trim_suffix(" missed the ball"), gaps.size(),
			100.0 * float(gaps[(gaps.size() - 1) / 2]),
			100.0 * float(gaps[clampi(int(ceil(0.95 * float(gaps.size()))) - 1, 0, gaps.size() - 1)]),
			100.0 * float(gaps[gaps.size() - 1])])
	var minutes := maxf(float(samples) / float(SimConsts.TICK_HZ) / 60.0, 1e-3)
	if not _head_poses.is_empty():
		print("\nHeads that met, by the two poses")
		var keys := _head_poses.keys()
		keys.sort_custom(func(x, y) -> bool: return int(_head_poses[x]) > int(_head_poses[y]))
		for k in keys.slice(0, 10):
			print("  %-40s %6d" % [k, _head_poses[k]])
	print("\nSliding: metres slid along the grass, a man a minute")
	for c in SLIDES:
		print("  %-22s %8.2f" % [c, float(_slid[c]) / minutes])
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
