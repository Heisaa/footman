class_name MatchGoalReplay
extends RefCounted
## The goal again: the seconds before it, recorded off the snapshots the view
## draws, played back slower once the ball has sat in the net a moment.
##
## A recording, as the step-back is: the match is not rewound, only held while
## the replay plays (`SimMatchView3D` stops taking ticks), so the football
## after it is the football it would have been without it.

## Seconds of play before the goal the replay starts, and after it it stops.
const BEFORE := 6.0
const AFTER := 1.5
## Seconds of the match played live after the goal before the replay cuts in:
## the ball in the net and the scorer away, as a broadcast holds it.
const LINGER := 2.0
## The replay's pace, a share of the match's.
const SPEED := 0.5
## Every tick of the last few seconds, by tick: enough for the replay's run-up
## and the linger, with room for a frame that overshoots it at 8x.
const CAPACITY := int((BEFORE + LINGER + 2.0) * SimConsts.TICK_HZ)

var _ring: Array[SimSnapshot] = []
## The goals the recording has seen, and whether it has seen a snapshot yet:
## the first one sets the count rather than reading as a goal, so a match
## joined late by a seek does not replay what it skipped.
var _goals := 0
var _primed := false
var _newest := -1
## The tick of the goal waiting to be replayed, and the end it went in at.
var goal_tick := -1
var goal_end := 1.0
var playing := false
var _cursor := 0.0
var _end := 0


func _init() -> void:
	_ring.resize(CAPACITY)


func reset() -> void:
	for i in CAPACITY:
		_ring[i] = null
	_goals = 0
	_primed = false
	_newest = -1
	goal_tick = -1
	playing = false


## One tick that reached the picture.
func record(snap: SimSnapshot) -> void:
	var slot := snap.tick % CAPACITY
	if _ring[slot] == null:
		_ring[slot] = SimSnapshot.new()
	_ring[slot].copy_from(snap)
	_newest = snap.tick
	var goals := snap.score[0] + snap.score[1]
	if _primed and goals > _goals:
		goal_tick = snap.tick
		goal_end = signf(snap.ball_pos.x) if snap.ball_pos.x != 0.0 else 1.0
	_goals = goals
	_primed = true


## Whether the goal waiting has lingered long enough to be replayed.
func due(tick: int) -> bool:
	return goal_tick >= 0 and not playing \
		and tick >= goal_tick + int(LINGER * SimConsts.TICK_HZ)


func start() -> void:
	var first := maxi(goal_tick - int(BEFORE * SimConsts.TICK_HZ), _newest - CAPACITY + 1)
	while first < _newest and _at(first) == null:
		first += 1
	_cursor = float(first)
	_end = mini(goal_tick + int(AFTER * SimConsts.TICK_HZ), _newest)
	goal_tick = -1
	playing = true


func stop() -> void:
	playing = false


## Moves the replay on by `delta` seconds of the view; false once it is over.
func advance(delta: float) -> bool:
	_cursor += delta * SPEED * SimConsts.TICK_HZ
	return _cursor < float(_end)


## Puts the replay's moment in `prev` and `curr` and returns how far between
## them it is.
func show(prev: SimSnapshot, curr: SimSnapshot) -> float:
	var i := mini(int(floorf(_cursor)), _end)
	var a := _at(i)
	var b := _at(mini(i + 1, _end))
	if a == null:
		return 1.0
	prev.copy_from(a)
	curr.copy_from(b if b != null else a)
	return clampf(_cursor - float(i), 0.0, 1.0)


func _at(tick: int) -> SimSnapshot:
	if tick < 0:
		return null
	var s := _ring[tick % CAPACITY]
	return s if s != null and s.tick == tick else null
