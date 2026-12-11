extends SceneTree
## The test suite, run through the headless entry point:
##
##   godot --headless --script res://tests/run_tests.gd
##   godot --headless --script res://tests/run_tests.gd -- --only TestBall
##   godot --headless --script res://tests/run_tests.gd -- --bands
##   godot --headless --script res://tests/run_tests.gd -- --shard 2/5
##
## `--shard i/n` runs the i-th of n shares of the cases, dealt longest first by
## what each took last time (`runs/test_times/`), so `./run.sh test` can run n
## at once and finish in about the time of the slowest case. A case that splits
## (`SimTestCase.pieces`) is dealt piece by piece. A shard ends with
## a `SHARD checks failures failing-cases` line for whoever merges them.
##
## PLAN.md §11 asks for three suites: golden replays, the statistical bands, and
## determinism. All three live here; the statistical bands are a slow suite and
## are only run with `--bands`, because they simulate matches by the dozen.
##
## `--bands` was documented here and never implemented, so every statistical
## check ran on every pass. `SimTestCase.bands` is the flag, and a case asks it
## before simulating a sample rather than a match: `test_tactics` alone was 112
## match-minutes, more than the whole of the rest of the suite.
##
## **What the suite is for** (CLAUDE.md): it is the check that has to be cheap enough to run on any change.
## Breadth across seeds is what `smoke` and `gate` are for, and a rate measured
## over many matches is what `accept` is for. Nothing here should simulate a
## match longer than the shortest one that can fail.

const CASES := [
	"res://tests/test_rng.gd",
	"res://tests/test_clock.gd",
	"res://tests/test_ball.gd",
	"res://tests/test_bend.gd",
	"res://tests/test_forecast_price.gd",
	"res://tests/test_strike_closing.gd",
	"res://tests/test_carry_lottery.gd",
	"res://tests/test_touch_still_his.gd",
	"res://tests/test_station_gates.gd",
	"res://tests/test_mark_zone.gd",
	"res://tests/test_touchline_margin.gd",
	"res://tests/test_goal_side_bodies.gd",
	"res://tests/test_distances.gd",
	"res://tests/test_locomotion.gd",
	"res://tests/test_value_field.gd",
	"res://tests/test_touch.gd",
	"res://tests/test_match.gd",
	"res://tests/test_determinism.gd",
	"res://tests/test_clone.gd",
	"res://tests/test_golden.gd",
	"res://tests/test_tactics.gd",
	"res://tests/test_patterns.gd",
	"res://tests/test_tempo.gd",
	"res://tests/test_step_in.gd",
	"res://tests/test_clearing_header.gd",
	"res://tests/test_cross.gd",
	"res://tests/test_byline.gd",
	"res://tests/test_box_handshake.gd",
	"res://tests/test_harvest.gd",
	"res://tests/test_body_contact.gd",
	"res://tests/test_keeper_release.gd",
	"res://tests/test_burst.gd",
	"res://tests/test_height.gd",
	"res://tests/test_scan.gd",
	"res://tests/test_back_pass.gd",
	"res://tests/test_run_on.gd",
	"res://tests/test_receive.gd",
	"res://tests/test_beat.gd",
	"res://tests/test_windup.gd",
	"res://tests/test_pressed.gd",
	"res://tests/test_round.gd",
	"res://tests/test_knock.gd",
	"res://tests/test_carried.gd",
	"res://tests/test_world.gd",
	"res://tests/test_errands.gd",
	"res://tests/test_restarts.gd",
	"res://tests/test_body_ball.gd",
	"res://tests/test_goal_frame.gd",
	"res://tests/test_act_audit.gd",
	"res://tests/test_header.gd",
	"res://tests/test_strike_pace.gd",
	"res://tests/test_aerial_duel.gd",
	"res://tests/test_watch_play.gd",
	"res://tests/test_show_moves_on.gd",
	"res://tests/test_shows_by_need.gd",
	"res://tests/test_stays_onside.gd",
	"res://tests/test_continuity.gd",
	"res://tests/test_scenarios.gd",
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var only := ""
	var shard := -1
	var shards := 1
	for i in args.size():
		if args[i] == "--only" and i + 1 < args.size():
			only = args[i + 1]
		if args[i] == "--bands":
			SimTestCase.bands = true
		if args[i] == "--shard" and i + 1 < args.size():
			var parts: PackedStringArray = args[i + 1].split("/")
			shard = int(parts[0])
			shards = maxi(int(parts[1]), 1)
	var mine := _deal(shards)

	var total_checks := 0
	var total_failures := 0
	var failed_cases := 0
	var started := Time.get_ticks_msec()

	for unit in _units():
		var path: String = unit[0]
		if shard >= 0 and mine[_unit_key(unit)] != shard:
			continue
		var script: Script = load(path)
		if script == null:
			printerr("could not load %s" % path)
			total_failures += 1
			continue
		var case: SimTestCase = script.new()
		case.piece = unit[1] if shard >= 0 else -1
		var name: String = str(path).get_file().replace(".gd", "")
		# Run whole, a case is one unit: the first of its pieces.
		if shard < 0 and unit[1] > 0:
			continue
		# Match "TestBall", "test_ball" or "ball" alike.
		if only != "" and not name.to_lower().replace("_", "").contains(only.to_lower().replace("_", "")):
			continue
		var case_started := Time.get_ticks_msec()
		case.run()
		var elapsed := Time.get_ticks_msec() - case_started
		if shard >= 0:
			_note_time(_unit_key(unit), elapsed)
			if case.pieces() > 1:
				name = "%s %d/%d" % [name, unit[1] + 1, case.pieces()]
		total_checks += case.checks
		total_failures += case.failures.size()
		if case.failures.is_empty():
			print("  ok   %-22s %3d checks  %5d ms" % [name, case.checks, elapsed])
		else:
			failed_cases += 1
			print("  FAIL %-22s %3d checks  %5d ms" % [name, case.checks, elapsed])
			for f in case.failures:
				print("         - %s" % f)

	var elapsed := Time.get_ticks_msec() - started
	if shard >= 0:
		print("SHARD %d %d %d" % [total_checks, total_failures, failed_cases])
		quit(0 if total_failures == 0 else 1)
		return
	print("\n%d checks, %d failures, %d failing cases, %d ms" % [total_checks, total_failures, failed_cases, elapsed])
	if not SimTestCase.bands:
		print("(statistical checks skipped; --bands runs them and takes minutes)")
	if total_failures == 0:
		print("PASS")
		quit(0)
	else:
		print("FAIL")
		quit(1)


const TIMES := "res://runs/test_times"
## Where a shard leaves the times it took, for `run.sh` to move over `TIMES`
## once every shard is done. Written straight to `TIMES`, a case that ran in
## a tenth of a second changed the deal of a shard still starting up: cases
## ran twice or not at all, and the suite's count of checks came out anywhere
## from 600 to 19000.
const TIMES_NEXT := "res://runs/test_times_next"


## Which shard runs each case: longest first, each to the least loaded, by the
## time it took last (a second if never timed). Every shard deals the same.
static func _deal(shards: int) -> Dictionary:
	var timed: Array = []
	for unit in _units():
		var key := _unit_key(unit)
		var f := "%s/%s" % [TIMES, key]
		var ms := int(FileAccess.get_file_as_string(f)) if FileAccess.file_exists(f) else 1000
		timed.append([ms, key])
	timed.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var load_of: Array[int] = []
	load_of.resize(shards)
	var out := {}
	for t in timed:
		var least := 0
		for s in shards:
			if load_of[s] < load_of[least]:
				least = s
		out[t[1]] = least
		load_of[least] += t[0]
	return out


static func _note_time(name: String, ms: int) -> void:
	DirAccess.make_dir_recursive_absolute(TIMES_NEXT)
	var f := FileAccess.open("%s/%s" % [TIMES_NEXT, name], FileAccess.WRITE)
	if f != null:
		f.store_string(str(ms))


## Every case's pieces, as `[path, piece]`.
static func _units() -> Array:
	var out: Array = []
	for path in CASES:
		var script: Script = load(path)
		var n := 1
		if script != null:
			n = (script.new() as SimTestCase).pieces()
		for p in n:
			out.append([path, p])
	return out


static func _unit_key(unit: Array) -> String:
	var name: String = str(unit[0]).get_file().replace(".gd", "")
	return name if int(unit[1]) == 0 and _pieces_of(unit[0]) == 1 else "%s.%d" % [name, unit[1]]


static func _pieces_of(path: String) -> int:
	var script: Script = load(path)
	return (script.new() as SimTestCase).pieces() if script != null else 1
