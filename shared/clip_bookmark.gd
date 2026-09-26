class_name ClipBookmark
extends RefCounted
## A moment an instrument flagged for watching, written as a bookmark the view
## opens: `./run.sh view3d --from-bookmark seedN-tT` fast-forwards to five
## seconds before the tick and pauses on it.
##
## The file is the same shape the view's own `M` writes -- a heading and the
## replay command, whose flags the view reads back -- so a flagged moment and a
## marked one are opened the same way. The reason goes in the heading, because
## the point is to know what to look at before pressing play.

const FOLDER := "res://bookmarks"


## Writes `bookmarks/seed<seed>-t<tick>.md` and returns its stem. `flags` are
## the replay flags the match was played under (`--clock-rate 10` at least).
static func write(seed_value: int, tick: int, reason: String, flags: String,
		detail: PackedStringArray = PackedStringArray()) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	var stem := "seed%d-t%d" % [seed_value, tick]
	var file := FileAccess.open("%s/%s.md" % [FOLDER, stem], FileAccess.WRITE)
	if file == null:
		printerr("could not write a bookmark into %s" % ProjectSettings.globalize_path(FOLDER))
		return ""
	var out := PackedStringArray()
	out.append("# seed %d, tick %d: %s" % [seed_value, tick, reason])
	out.append("")
	out.append("    ./run.sh replay --seed %d --tick %d --around 6 %s" % [seed_value, tick, flags])
	out.append("    ./run.sh view3d --from-bookmark %s" % stem)
	if not detail.is_empty():
		out.append("")
		out.append_array(detail)
	file.store_string("\n".join(out) + "\n")
	file.close()
	return stem
