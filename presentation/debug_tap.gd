class_name MatchDebugTap
extends RefCounted
## What the debug overlay reads off the match, copied out right after a tick by
## whichever thread ticked it: the frame, the ticker's lines for the events the
## tick logged, the decisions it took, and the pitch-control grid while that
## layer is on.
##
## While the match runs on its own thread (`MatchFeed`) the context and the
## `SimDebug` sink are the thread's, and the main thread may not read either.
## It reads these copies instead, and each arrives with the snapshot it was
## taken beside, so the panels describe the tick on screen.

## How often the grid is worked out: it is a couple of hundred pitch-control
## evaluations, and the sim never asks for one.
const GRID_EVERY := 30

## Whether to refresh the grid. Set by the view, read by the tick.
var grid := false
var _events := 0
var _newest: Dictionary = {}


## Opened mid-match the event log already holds the match so far, and a line
## is stamped with the clock it is shown at, so the backlog would print as
## eighty events all at once. The ticker starts from here instead.
func _init(ctx: SimContext) -> void:
	_events = ctx.telemetry.events.size()
	_newest = SimDebug.newest()


func take(ctx: SimContext) -> MatchDebugFrame:
	if grid and ctx.tick_index % GRID_EVERY == 0:
		ctx.value.refresh_debug_grid(ctx)
	var frame := MatchDebugFrame.new()
	frame.capture(ctx)
	var events := ctx.telemetry.events
	if _events > events.size():
		_events = 0
	while _events < events.size():
		var e := events[_events]
		_events += 1
		# `SimDebug.event_text` owns which kinds a live readout carries.
		var text := SimDebug.event_text(ctx, e)
		if text != "":
			frame.lines.append({"tick": int(e.get("t", -1)), "text": text, "team": int(e.get("team", -1))})
	frame.decisions = SimDebug.after(_newest)
	if not frame.decisions.is_empty():
		_newest = frame.decisions.back()
	return frame
