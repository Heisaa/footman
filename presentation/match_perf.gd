class_name MatchPerf
extends RefCounted
## What the picture and the match cost, read over half a second at a time for
## the debug overlay's performance panel.
##
## - **frame**: the frame time and rate the engine delivered, the worst frame,
##   and what the view's own `_process` took of it, waits included: the rest
##   is the engine's, drawing above all.
## - **match**: what a tick cost on whichever thread ticked it, the worst, and
##   how much of the window the ticking took. Near 100% at 8x is a match that
##   cannot keep up whatever the buffer.
## - **ahead**: how far the thread has run ahead of the picture, and how long
##   the picture waited for it. A wait is a stutter that is the sim's.
##
## Ticks are noted from the match's thread as well as the main one.

const WINDOW := 0.5

## The panel, refreshed every `WINDOW`. Empty until the first.
var lines := PackedStringArray()

var _mutex := Mutex.new()
## Guarded by `_mutex`.
var _ticks := 0
var _tick_us := 0
var _tick_worst := 0
## The main thread's own.
var _clock := 0.0
var _frames := 0
var _frame_worst := 0.0
var _waits := 0
var _waited_us := 0
var _views := 0
var _view_us := 0


## A tick that cost `usec`. Either thread.
func note_tick(usec: int) -> void:
	_mutex.lock()
	_ticks += 1
	_tick_us += usec
	_tick_worst = maxi(_tick_worst, usec)
	_mutex.unlock()


## The picture waited `usec` for the thread to make a tick.
func note_wait(usec: int) -> void:
	_waits += 1
	_waited_us += usec


## The view's `_process` took `usec`.
func note_view(usec: int) -> void:
	_views += 1
	_view_us += usec


## Once a frame. `ahead` is the ticks queued past the picture.
func frame(delta: float, ahead: int, threaded: bool) -> void:
	_clock += delta
	_frames += 1
	_frame_worst = maxf(_frame_worst, delta)
	if _clock < WINDOW:
		return
	_mutex.lock()
	var ticks := _ticks
	var tick_us := _tick_us
	var tick_worst := _tick_worst
	_ticks = 0
	_tick_us = 0
	_tick_worst = 0
	_mutex.unlock()
	lines = PackedStringArray([
		"frame   %5.1f ms  %3d fps   worst %5.1f   view %4.1f ms" % [
			1000.0 * _clock / _frames, roundi(_frames / _clock), 1000.0 * _frame_worst,
			float(_view_us) / 1000.0 / maxi(_views, 1),
		],
		"match   %5.2f ms a tick   worst %5.1f   busy %3d%%   %s" % [
			float(tick_us) / 1000.0 / maxi(ticks, 1), float(tick_worst) / 1000.0,
			roundi(100.0 * float(tick_us) / 1e6 / _clock), "own thread" if threaded else "main thread",
		],
		"ahead   %4.2f s   waited %d ms, %d times" % [
			float(ahead) / SimConsts.TICK_HZ, roundi(float(_waited_us) / 1000.0), _waits,
		],
	])
	_clock = 0.0
	_frames = 0
	_frame_worst = 0.0
	_waits = 0
	_waited_us = 0
	_views = 0
	_view_us = 0
