class_name ToolCheckpoints
extends RefCounted
## A match reached at a tick without being played from the kick-off.
##
## Whatever plays a match forward through here saves it every `EVERY` ticks
## (`SimClone.to_bytes`, about 100 KB), and whatever wants it at a tick starts
## from the newest saved at or before it. A late bookmark, a replay or a rewind
## then costs the stretch since the last save rather than the match so far.
##
## Kept under `runs/checkpoints/`, one folder per match: the sources of
## everything that builds and plays it, the options it was built from and the
## experiment switches moved (`ToolExperiments.changed`). Any change to any of
## them is another folder, so a saved state is only ever read by the build
## that wrote it. The oldest folders go once there are more than `KEEP`.
##
## Not for an instrument that counts in a static from the kick-off
## (`SimAblation`, `SimChoices`, the `SimDebug` sink): those start empty
## wherever the match is started from.

const EVERY := SimConsts.TICK_HZ * 30
const DIR := "res://runs/checkpoints"
const KEEP := 40
const SOURCES := ["res://sim", "res://shared", "res://world", "res://tools/sim_runner.gd"]

## `--no-checkpoints`: every match from the kick-off, nothing saved.
static var enabled := true
static var _sources := ""


## The match `opts` builds, at `tick` or full time, saving on the way.
static func reach(opts: SimRunner.Options, tick: int) -> SimMatch:
	var m := start(opts, tick)
	while not m.finished and m.ctx.tick_index < tick:
		step(m, opts)
	return m


## The newest saved state at or before `tick`, or the match from the kick-off.
static func start(opts: SimRunner.Options, tick: int) -> SimMatch:
	var at := nearest(opts, tick)
	return read(opts, at) if at >= 0 else SimRunner.build(opts)


## The tick of the newest saved state at or before `tick`, or -1.
static func nearest(opts: SimRunner.Options, tick: int) -> int:
	var dir := _dir(opts)
	var best := -1
	if enabled and DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			if f.begins_with("t") and f.ends_with(".bin"):
				var at := int(f.trim_prefix("t").trim_suffix(".bin"))
				if at <= tick and at > best:
					best = at
	return best


static func read(opts: SimRunner.Options, at: int) -> SimMatch:
	return SimClone.from_bytes(FileAccess.get_file_as_bytes("%s/t%d.bin" % [_dir(opts), at]))


## One tick, saved if it lands on a multiple of `EVERY` not saved already.
static func step(m: SimMatch, opts: SimRunner.Options) -> void:
	m.tick()
	if enabled and m.ctx.tick_index % EVERY == 0:
		save(m, opts)


static func save(m: SimMatch, opts: SimRunner.Options) -> void:
	if not enabled:
		return
	var dir := _dir(opts)
	var path := "%s/t%d.bin" % [dir, m.ctx.tick_index]
	if FileAccess.file_exists(path):
		return
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
		_prune()
	# Written aside and moved into place: parallel workers reaching the same
	# tick must not read one half written.
	var aside := "%s.%d" % [path, OS.get_process_id()]
	var f := FileAccess.open(aside, FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer(SimClone.to_bytes(m))
	f.close()
	DirAccess.rename_absolute(aside, path)


static func _dir(opts: SimRunner.Options) -> String:
	if _sources == "":
		var texts := PackedStringArray()
		for root in SOURCES:
			_gather(root, texts)
		_sources = "".join(texts).sha256_text()
	var key := "%s|%s|%s" % [_sources, SimClone.fingerprint(opts), ToolExperiments.changed()]
	return "%s/%s" % [DIR, key.sha256_text().substr(0, 16)]


static func _gather(path: String, into: PackedStringArray) -> void:
	if path.ends_with(".gd"):
		into.append(path)
		into.append(FileAccess.get_file_as_string(path))
		return
	var files := DirAccess.get_files_at(path)
	files.sort()
	for f in files:
		if f.ends_with(".gd"):
			_gather("%s/%s" % [path, f], into)
	var dirs := DirAccess.get_directories_at(path)
	dirs.sort()
	for d in dirs:
		_gather("%s/%s" % [path, d], into)


static func _prune() -> void:
	var dirs := DirAccess.get_directories_at(DIR)
	if dirs.size() <= KEEP:
		return
	var aged: Array = []
	for d in dirs:
		aged.append([FileAccess.get_modified_time("%s/%s" % [DIR, d]), d])
	aged.sort()
	for i in aged.size() - KEEP:
		var gone: String = "%s/%s" % [DIR, aged[i][1]]
		for f in DirAccess.get_files_at(gone):
			DirAccess.remove_absolute("%s/%s" % [gone, f])
		DirAccess.remove_absolute(gone)
