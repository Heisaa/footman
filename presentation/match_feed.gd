class_name MatchFeed
extends RefCounted
## The match played on a thread of its own, ahead of the picture.
##
## An on-ball decision costs tens of milliseconds, more than a frame, and on the
## main thread every one of them was a dropped frame. Here the sim ticks into a
## ring of snapshots while the view draws the ones already made, so a slow tick
## is absorbed by the ticks queued before it. The view only waits if the whole
## ring has been drawn, which is the sim falling behind on average rather than
## one decision.
##
## While it runs, the thread owns the match: nothing else may tick it, read its
## context or flip a `sim/` static. `stop` hands it back. The snapshots already
## made survive a stop and are drawn first, so the picture never skips or
## repeats a tick across the hand-over — but the context is then ahead of the
## picture by however many were queued.

## The most it may run ahead: half a second of the picture at 8x. How far it
## does is the view's (`set_ahead`); nothing on screen depends on it, since
## pause and step act on the picture.
const CAPACITY := SimConsts.TICK_HZ * 4

var _match: SimMatch
## Copies out the debug overlay's reading beside each snapshot while it is
## open, or null. Set only while the thread is stopped.
var tap: MatchDebugTap = null
## Told what each tick cost, or null. Set only while the thread is stopped.
var perf: MatchPerf = null
## What the match was built from, to save its state under every
## `ToolCheckpoints.EVERY` ticks as it plays, or null. So a moment marked while
## watching has a saved state within half a minute before it.
var opts: SimRunner.Options = null
## Switches the thread turns on (`ToolExperiments`) when the match reaches
## `late_tick`, for the view's `--exp-late`; from then on nothing is saved,
## the history being the build's and the switches not. Set only while the
## thread is stopped.
var late_exp := ""
var late_tick := -1
var _ring: Array[SimSnapshot] = []
## The tap's frame for each slot, or null.
var _frames: Array[MatchDebugFrame] = []
## Written by the thread alone.
var _head := 0
## Read by the main thread alone.
var _tail := 0
## Guarded by `_mutex`, with `_quit` and `_done`.
var _count := 0
var _quit := false
var _ahead := SimConsts.TICK_HZ
## The thread has left its loop, which while it is running means full time.
var _done := false
var _mutex := Mutex.new()
## One post for every free slot in the ring.
var _space := Semaphore.new()
var _thread: Thread = null


## Turns `late_exp` on if the match has reached `late_tick`: before each
## tick, on the thread or, stopped, by the view.
func apply_late() -> void:
	if late_tick >= 0 and _match.ctx.tick_index >= late_tick:
		ToolExperiments.apply(late_exp)
		late_tick = -1
		opts = null


func _init(match_: SimMatch) -> void:
	_match = match_
	for i in CAPACITY:
		_ring.append(SimSnapshot.new())
		_frames.append(null)
		_space.post()


## How many ticks the thread may queue past the picture, up to `CAPACITY`.
func set_ahead(ticks: int) -> void:
	_mutex.lock()
	_ahead = clampi(ticks, 1, CAPACITY)
	_mutex.unlock()


func running() -> bool:
	return _thread != null


func start() -> void:
	if _thread != null:
		return
	_quit = false
	_done = false
	_thread = Thread.new()
	_thread.start(_run)


## Joins the thread. It finishes the tick it is on, which is at most one
## decision.
func stop() -> void:
	if _thread == null:
		return
	_mutex.lock()
	_quit = true
	_mutex.unlock()
	_space.post()
	_thread.wait_to_finish()
	_thread = null
	_space.try_wait()


func buffered() -> int:
	_mutex.lock()
	var n := _count
	_mutex.unlock()
	return n


## The thread is running, has reached full time and every tick it made has been
## taken.
func drained() -> bool:
	_mutex.lock()
	var out := _done and _count == 0
	_mutex.unlock()
	return out


## Blocks until a tick is queued. False when there is none to come: full time,
## or the thread stopped with the ring drawn.
func wait() -> bool:
	while true:
		_mutex.lock()
		var n := _count
		var done := _done or _thread == null
		_mutex.unlock()
		if n > 0:
			return true
		if done:
			return false
		OS.delay_usec(200)
	return false


## The oldest queued tick into `into`, and the tap's frame for it if there was a
## tap when it was made. Only after `wait` or `buffered` has said there is one.
func take(into: SimSnapshot) -> MatchDebugFrame:
	into.copy_from(_ring[_tail])
	var frame := _frames[_tail]
	_frames[_tail] = null
	_tail = (_tail + 1) % CAPACITY
	_mutex.lock()
	_count -= 1
	_mutex.unlock()
	_space.post()
	return frame


func _run() -> void:
	while true:
		_space.wait()
		var quit := false
		while true:
			_mutex.lock()
			quit = _quit
			var full := _count >= _ahead
			_mutex.unlock()
			if quit or not full:
				break
			OS.delay_usec(1000)
		if quit or _match.finished:
			# The slot was not used, so it goes back, and `stop` takes back the
			# post it woke the thread with: the count stays one per free slot.
			_space.post()
			break
		apply_late()
		var t := Time.get_ticks_usec()
		_match.tick()
		if perf != null:
			perf.note_tick(Time.get_ticks_usec() - t)
		_match.write_snapshot(_ring[_head])
		_frames[_head] = tap.take(_match.ctx) if tap != null else null
		if opts != null and _match.ctx.tick_index % ToolCheckpoints.EVERY == 0:
			ToolCheckpoints.save(_match, opts)
		_head = (_head + 1) % CAPACITY
		_mutex.lock()
		_count += 1
		_mutex.unlock()
	_mutex.lock()
	_done = true
	_mutex.unlock()
