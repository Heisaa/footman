class_name MatchDebugLog
extends RefCounted
## The decisions and ticker lines the picture has reached, gathered from the
## frames as they are drawn: the overlay's copy of `SimDebug`'s queries, which
## it cannot ask while the match runs on its own thread. Kept to the sink's
## own bounds.

const TICKER_LINES := 8

## The newest lines last, each stamped with the clock it was shown at: a line
## read at 30x was read some way after it happened, and the clock beside it on
## screen is the one it is printed with.
var ticker: Array[Dictionary] = []
var _recent: Array[Dictionary] = []
var _by_player := {}


func reset() -> void:
	ticker.clear()
	_recent.clear()
	_by_player.clear()


func add(frame: MatchDebugFrame) -> void:
	for line in frame.lines:
		ticker.append({"clock": frame.clock, "tick": line["tick"], "text": line["text"], "team": line["team"]})
		if ticker.size() > TICKER_LINES:
			ticker.remove_at(0)
	for rec in frame.decisions:
		_recent.append(rec)
		if _recent.size() > SimDebug.RECENT:
			_recent.remove_at(0)
		var id: int = rec["id"]
		if not _by_player.has(id):
			_by_player[id] = []
		var rows: Array = _by_player[id]
		rows.append(rec)
		if rows.size() > SimDebug.PER_PLAYER:
			rows.remove_at(0)


func newest() -> Dictionary:
	return _recent[_recent.size() - 1] if not _recent.is_empty() else {}


## The most recent decision by anybody at or before a tick: the latest one
## then, for a picture stepped back.
func newest_at(tick: int) -> Dictionary:
	for i in range(_recent.size() - 1, -1, -1):
		if int(_recent[i]["tick"]) <= tick:
			return _recent[i]
	return {}


func last_for_at(id: int, tick: int) -> Dictionary:
	var rows: Array = _by_player.get(id, [])
	for i in range(rows.size() - 1, -1, -1):
		if int(rows[i]["tick"]) <= tick:
			return rows[i]
	return {}


func history_for(id: int) -> Array:
	return _by_player.get(id, [])
