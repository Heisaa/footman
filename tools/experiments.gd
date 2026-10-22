class_name ToolExperiments
extends RefCounted
## Experiment switches from the command line: `--exp Class.var=value,...` sets
## a static var on a `sim/` class before the match is built, so a probe, a
## diagnose or a replay can run with a switch flipped and nothing edited.
## Values parse as bool (`true`/`false`/`on`/`off`), else float.


static func apply(spec: String) -> void:
	_switch(spec, true)


## Sets the switches without a word and hands back the spec that puts them
## back, so one process can play the same moment under two settings
## (`tools/branch.gd`).
static func flip(spec: String) -> String:
	return _switch(spec, false)


## Every switch moved off the value the build gave it, as a spec, sorted: part
## of what a match is, for a cache of matches (`ToolCheckpoints`).
static func changed() -> String:
	var out := PackedStringArray()
	for key in _now:
		if str(_now[key]) != str(_was[key]):
			out.append("%s=%s" % [key, str(_now[key])])
	out.sort()
	return ",".join(out)


static var _was := {}
static var _now := {}


static func _switch(spec: String, loud: bool) -> String:
	var undo := PackedStringArray()
	if spec == "":
		return ""
	var paths := {}
	for g in ProjectSettings.get_global_class_list():
		paths[g["class"]] = g["path"]
	for item in spec.split(",", false):
		var eq := item.find("=")
		var dot := item.find(".")
		if eq < 0 or dot < 0 or dot > eq:
			push_error("--exp wants Class.var=value, got %s" % item)
			continue
		var cls := item.substr(0, dot)
		var key := item.substr(dot + 1, eq - dot - 1)
		var raw := item.substr(eq + 1)
		if not paths.has(cls):
			push_error("--exp: no class %s" % cls)
			continue
		var script: Script = load(paths[cls])
		var value: Variant = float(raw)
		match raw:
			"true", "on": value = true
			"false", "off": value = false
		var before: Variant = script.get(key)
		if before == null:
			push_error("--exp: %s has no static var %s" % [cls, key])
			continue
		if before is int and value is float:
			value = int(value)
		script.set(key, value)
		undo.append("%s.%s=%s" % [cls, key, str(before)])
		var name := "%s.%s" % [cls, key]
		if not _was.has(name):
			_was[name] = before
		_now[name] = script.get(key)
		if loud:
			print("exp: %s.%s = %s (was %s)" % [cls, key, str(script.get(key)), str(before)])
	return ",".join(undo)
