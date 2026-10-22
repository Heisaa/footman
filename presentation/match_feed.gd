class_name MatchFeed
extends RefCounted
## The match played on a thread of its own, a second ahead of the picture.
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

## A second of football. Far more than the worst decision, and nothing on screen
## depends on how far ahead the sim is: pause and step act on the picture.
const CAPACITY := SimConsts.TICK_HZ

var _match: SimMatch
## Copies out the debug overlay's reading beside each snapshot while it is
## open, or null. Set only while the thread is stopped.
var tap: MatchDebugTap = null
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
## The thread has left its loop, which while it is running means full time.
var _done := false
var _mutex := Mutex.new()
## One post for every free slot in the ring.
var _space := Semaphore.new()
var _thread: Thread = null


func _init(match_: SimMatch) -> void:
	_match = match_
	for i in CAPACITY:
		_ring.append(SimSnapshot.new())
		_frames.append(null)
		_space.post()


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
		_mutex.lock()
		var quit := _quit
		_mutex.unlock()
		if quit or _match.finished:
			# The slot was not used, so it goes back, and `stop` takes back the
			# post it woke the thread with: the count stays one per free slot.
			_space.post()
			break
		_match.tick()
		_match.write_snapshot(_ring[_head])
		_frames[_head] = tap.take(_match.ctx) if tap != null else null
		_head = (_head + 1) % CAPACITY
		_mutex.lock()
		_count += 1
		_mutex.unlock()
	_mutex.lock()
	_done = true
	_mutex.unlock()
