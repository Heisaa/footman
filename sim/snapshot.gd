class_name SimSnapshot
extends RefCounted
## A flat, read-only view of the simulation for the presentation layer.
##
## Presentation reads snapshots and never writes back (PLAN.md §2.3). The sim
## runs on its own fixed clock; Godot interpolates between the last two
## snapshots for smooth display, whether the sim is being stepped 60 times a
## second or as fast as the machine can manage.

var tick := 0
var clock := 0.0
var period := SimConsts.Period.FIRST_HALF
var phase := SimConsts.Phase.KICKOFF

var ball_pos := Vector3.ZERO
var ball_vel := Vector3.ZERO
var ball_spin := Vector3.ZERO

var player_count := 0
var player_id := PackedInt32Array()
var player_team := PackedInt32Array()
var player_shirt := PackedInt32Array()
var player_pos := PackedVector3Array()
var player_vel := PackedVector3Array()
var player_facing := PackedFloat32Array()
## The simulation has released its held look and committed the hips to the run.
var player_body_slaved := PackedByteArray()
## Intended receiver's near ground-ball arrival, not a promised touch.
var player_receive_tick := PackedInt32Array()
var player_receive_pos := PackedVector3Array()
var player_receive_in := PackedVector3Array()
var player_receive_foot := PackedInt32Array()
## A ball his run meets at chest or head height soon (`SimMatch._write_aerial_forecast`).
var player_aerial_tick := PackedInt32Array()
var player_aerial_pos := PackedVector3Array()
var player_stamina := PackedFloat32Array()
var player_anim := PackedInt32Array()
## The foot the last footed touch was struck with (`SimAttributes.FOOT_*`), so
## a kick and a hold are posed on the foot that played them.
var player_foot := PackedInt32Array()
## 1 while he is holding a man off the ball (`SimPlayer.shielding`): an arm
## goes out behind him over whatever gait he is in.
var player_shielding := PackedInt32Array()
var player_on_pitch := PackedInt32Array()
## The tick his strike goes, or went: `SimPlayer.strike_at` while he is
## winding up, his last footed strike's tick otherwise. The view phases the
## kick on it -- the backswing up to it, the follow-through after.
var player_strike := PackedInt32Array()
## The last supporting step and the forecast/actual contact of this strike.
## -1/INF means there was no planned plant (including first-time touches).
var player_plant := PackedInt32Array()
var player_contact := PackedVector3Array()
var player_strike_line := PackedVector3Array()
var player_sidefoot := PackedByteArray()
## What his arms are saying, from what the sim knows (`SimMatch._gesture_of`):
## the run in behind calling for it, the back line stepping up for offside,
## the wall covering up, the set-piece taker's signal, the keeper placing his
## wall.
enum Gesture { NONE, CALL, TRAP, WALL, TAKER, ORGANISE }
var player_gesture := PackedInt32Array()
## Where the keeper's dive meets the ball (`SimPlayer.anim_dive_at`).
var player_dive_at := PackedVector3Array()
## Off his feet, in ticks (`SimPlayer`, the committed move): `player_air` left
## in the air, `player_down` until he is stood, and `player_rise` the getting
## up at the end of that. The view poses a keeper's dive on them.
var player_air := PackedInt32Array()
var player_down := PackedInt32Array()
var player_rise := PackedInt32Array()
## The last body contact (`SimPlayer.anim_bump_*`).
var player_bump_tick := PackedInt32Array()
var player_bump_from := PackedVector3Array()
## `SimTouch.StrikeStyle` of the queued or last strike.
var player_strike_style := PackedInt32Array()
## Actual touch observations, separate from a queued kick's forecast contact.
var player_touch_kind := PackedInt32Array()
var player_touch_tick := PackedInt32Array()
var player_touch_pos := PackedVector3Array()
var player_touch_in := PackedVector3Array()
var player_touch_out := PackedVector3Array()
## His last look over the shoulder (`SimPlayer.scan_tick`, `scan_dir`): the
## tick it was taken and where it looked, an angle like `player_facing`.
var player_scan_tick := PackedInt32Array()
var player_scan_dir := PackedFloat32Array()

var score := PackedInt32Array([0, 0])
## Which way each team is attacking, so the presentation can label the ends.
var attack_x := PackedFloat32Array([1.0, -1.0])
var half_length := SimConsts.HALF_LENGTH
var half_width := SimConsts.HALF_WIDTH

## Set when the ball is out of play or the whistle has gone, so the presentation
## can show a restart marker without asking the sim any further questions.
var in_play := true
## The side in possession, or -1. With `in_play`, what `SimScenario.live` reads.
var possession_team := -1
## Index into SimTelemetry.Ev of the most recent notable event, or -1.
var last_event := -1


func resize(n: int) -> void:
	if player_count == n:
		return
	player_count = n
	player_id.resize(n)
	player_team.resize(n)
	player_shirt.resize(n)
	player_pos.resize(n)
	player_vel.resize(n)
	player_facing.resize(n)
	player_body_slaved.resize(n)
	player_receive_tick.resize(n)
	player_receive_tick.fill(-1)
	player_receive_pos.resize(n)
	player_receive_pos.fill(Vector3.INF)
	player_receive_in.resize(n)
	player_receive_foot.resize(n)
	player_aerial_tick.resize(n)
	player_aerial_tick.fill(-1)
	player_aerial_pos.resize(n)
	player_aerial_pos.fill(Vector3.INF)
	player_stamina.resize(n)
	player_anim.resize(n)
	player_foot.resize(n)
	player_shielding.resize(n)
	player_on_pitch.resize(n)
	player_strike.resize(n)
	player_plant.resize(n)
	player_plant.fill(-1)
	player_contact.resize(n)
	player_contact.fill(Vector3.INF)
	player_strike_line.resize(n)
	player_sidefoot.resize(n)
	player_strike_style.resize(n)
	player_bump_tick.resize(n)
	player_dive_at.resize(n)
	player_air.resize(n)
	player_down.resize(n)
	player_rise.resize(n)
	player_gesture.resize(n)
	player_dive_at.fill(Vector3.INF)
	player_bump_tick.fill(-1000)
	player_bump_from.resize(n)
	player_touch_kind.resize(n)
	player_touch_kind.fill(-1)
	player_touch_tick.resize(n)
	player_touch_tick.fill(-1)
	player_touch_pos.resize(n)
	player_touch_pos.fill(Vector3.INF)
	player_touch_in.resize(n)
	player_touch_out.resize(n)
	player_scan_tick.resize(n)
	player_scan_tick.fill(-1000)
	player_scan_dir.resize(n)


func copy_from(other: SimSnapshot) -> void:
	resize(other.player_count)
	tick = other.tick
	clock = other.clock
	period = other.period
	phase = other.phase
	ball_pos = other.ball_pos
	ball_vel = other.ball_vel
	ball_spin = other.ball_spin
	player_id = other.player_id.duplicate()
	player_team = other.player_team.duplicate()
	player_shirt = other.player_shirt.duplicate()
	player_pos = other.player_pos.duplicate()
	player_vel = other.player_vel.duplicate()
	player_facing = other.player_facing.duplicate()
	player_body_slaved = other.player_body_slaved.duplicate()
	player_receive_tick = other.player_receive_tick.duplicate()
	player_receive_pos = other.player_receive_pos.duplicate()
	player_receive_in = other.player_receive_in.duplicate()
	player_receive_foot = other.player_receive_foot.duplicate()
	player_aerial_tick = other.player_aerial_tick.duplicate()
	player_aerial_pos = other.player_aerial_pos.duplicate()
	player_stamina = other.player_stamina.duplicate()
	player_anim = other.player_anim.duplicate()
	player_foot = other.player_foot.duplicate()
	player_shielding = other.player_shielding.duplicate()
	player_on_pitch = other.player_on_pitch.duplicate()
	player_strike = other.player_strike.duplicate()
	player_plant = other.player_plant.duplicate()
	player_contact = other.player_contact.duplicate()
	player_strike_line = other.player_strike_line.duplicate()
	player_sidefoot = other.player_sidefoot.duplicate()
	player_strike_style = other.player_strike_style.duplicate()
	player_bump_tick = other.player_bump_tick.duplicate()
	player_dive_at = other.player_dive_at.duplicate()
	player_air = other.player_air.duplicate()
	player_down = other.player_down.duplicate()
	player_rise = other.player_rise.duplicate()
	player_gesture = other.player_gesture.duplicate()
	player_bump_from = other.player_bump_from.duplicate()
	player_touch_kind = other.player_touch_kind.duplicate()
	player_touch_tick = other.player_touch_tick.duplicate()
	player_touch_pos = other.player_touch_pos.duplicate()
	player_touch_in = other.player_touch_in.duplicate()
	player_touch_out = other.player_touch_out.duplicate()
	player_scan_tick = other.player_scan_tick.duplicate()
	player_scan_dir = other.player_scan_dir.duplicate()
	score = other.score.duplicate()
	attack_x = other.attack_x.duplicate()
	half_length = other.half_length
	half_width = other.half_width
	in_play = other.in_play
	possession_team = other.possession_team
	last_event = other.last_event
