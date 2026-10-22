class_name ToolBookmark
extends RefCounted
## A bookmark as data: the `.json` the view writes beside the `.md` when a
## moment is marked, read back by whatever opens it -- `replay`, `branch --at`,
## `view3d --from-bookmark`, `sheet`.
##
## It carries the whole of what makes the match that match: every option it
## was built from, the experiment switches moved (`ToolExperiments.changed`),
## and the tick. The `.md`'s replay line names the commonest of those; this
## names all of them, so a match watched with a plan or a switch is the match
## reopened. With the owner's note, which is the part nothing else records.

const DIR := "res://bookmarks"


## The bookmark `name` (`seed1-t24469`, the file, or a path to it), or empty
## when it has no `.json` -- marked before they were written.
static func read(name: String) -> Dictionary:
	var path := path_of(name, ".json")
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


static func path_of(name: String, ext: String) -> String:
	var stem := name.get_basename() if name.ends_with(".md") or name.ends_with(".json") else name
	if not stem.contains("/"):
		stem = DIR.path_join(stem)
	return stem + ext


## The options the marked match was built from.
static func options(b: Dictionary) -> SimRunner.Options:
	var o := SimRunner.Options.new()
	var given: Dictionary = b.get("options", {})
	o.seed_value = int(given.get("seed_value", b.get("seed", 1)))
	o.world_seed = int(given.get("world_seed", -1))
	o.home_club = int(given.get("home_club", 0))
	o.away_club = int(given.get("away_club", 1))
	o.minutes = float(given.get("minutes", 90.0))
	o.clock_rate = float(given.get("clock_rate", 10.0))
	o.small_sided = bool(given.get("small_sided", false))
	o.pitch_scale = float(given.get("pitch_scale", 1.0))
	o.home_quality = float(given.get("home_quality", 0.6))
	o.away_quality = float(given.get("away_quality", 0.6))
	if str(given.get("scenario", "")) != "":
		o.scenario = SimScenarios.by_name(given["scenario"])
	if str(given.get("home_plan", "")) != "":
		o.home_tactics = SimTactics.by_name(given["home_plan"])
	if str(given.get("away_plan", "")) != "":
		o.away_tactics = SimTactics.by_name(given["away_plan"])
	return o


## What `options` reads back, from the options a match was built with and the
## plans' names (a plan is built from its name and does not keep it).
static func options_data(o: SimRunner.Options, home_plan: String, away_plan: String) -> Dictionary:
	return {
		"seed_value": o.seed_value, "world_seed": o.world_seed,
		"home_club": o.home_club, "away_club": o.away_club,
		"minutes": o.minutes, "clock_rate": o.clock_rate,
		"small_sided": o.small_sided, "pitch_scale": o.pitch_scale,
		"home_quality": o.home_quality, "away_quality": o.away_quality,
		"scenario": o.scenario.name if o.scenario != null else "",
		"home_plan": home_plan, "away_plan": away_plan,
	}


## Moves the switches the match was marked under, before it is built.
static func apply_switches(b: Dictionary) -> void:
	ToolExperiments.apply(str(b.get("exp", "")))
