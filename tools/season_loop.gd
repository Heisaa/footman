extends SceneTree
## A season you can play, as thin as it can be and still ask whether it is fun
## (`docs/IDEAS.md`, "try the season loop early on the abstract model").
##
##   ./run.sh season [--world N] [--club K] [--weeks W] [--reduced] [--auto]
##
## The division is `WorldGen.league` at the world seed, the fixtures and the table
## are `WorldSeason`, and each week is one choice: the plan, then watch or skim.
## Your fixture is the match engine, the same match `view3d` shows; every other
## fixture is `abstract_score`, a two-line model of the engine's results.
##
## Each other club has a plan of its own, drawn once and shown before you meet
## them, so there is something to read and answer. The abstract model ignores
## plans, because the engine has not yet been shown to reward one
## (`./run.sh tactics`), and inventing an effect here would make the loop lie
## about the game.
##
## Nothing is saved. A season is sixteen matches; `--weeks` stops early.

const PLANS := ["balanced", "press", "block"]
const PLAN_TITLES := {"balanced": "Balanced", "press": "High press, direct", "block": "Deep block, patient"}
## How often an opponent is each plan, in the order of `PLANS`.
const PLAN_ODDS := [0.4, 0.3, 0.3]

## The abstract model: each side's goals are Poisson, the mean `BASE` at equal
## quality, moved by `exp(SLOPE * difference)`, and `BASE` rising with the
## quality of the two. Fitted by hand to the engine at `clock_rate` 10, forty
## full matches a cell (critique of 2026-10-17): 0.6 v 0.6 scored 3.1 a match,
## 1.0 v 1.0 4.5, and 1.0 v 0.6 4.3 with the better side winning 90%; 0.75 v
## 0.6 won 65%. This gives 3.1, 4.5, 4.3 and 85%, 55%. Rough, as the step asked;
## `PLAN.md` §2.5 wants it fitted over a grid, and that is a later pass.
const BASE := 1.55
const BASE_SLOPE := 1.75
const SLOPE := 2.1

var world_seed := 7
var mine := -1
var weeks := -1
var auto := false
var reduced := false

var clubs: Array[WorldClub] = []
var season: WorldSeason
var rng: SimRng
## Club id -> plan name, for every club but yours.
var their_plan := {}
var my_plan := "balanced"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var next := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--world": world_seed = int(next)
			"--club": mine = int(next)
			"--weeks": weeks = int(next)
			"--auto": auto = true
			"--reduced": reduced = true
	clubs = WorldGen.league(SimRng.new(world_seed), WorldSeason.DEFAULT_CLUBS)
	rng = SimRng.new(world_seed * 7919 + 13)
	var ids := PackedInt32Array()
	for c in clubs:
		ids.append(c.id)
	season = WorldSeason.create(rng, ids)
	for c in clubs:
		their_plan[c.id] = PLANS[rng.weighted_index(PackedFloat32Array(PLAN_ODDS))]

	if mine < 0 or mine >= clubs.size():
		mine = _pick_club()
	their_plan.erase(mine)
	print("\nYou are the manager of %s. %d games, %d weeks.\n" % [
		clubs[mine].name, season.games_per_club(), season.round_count()])

	var played := 0
	while not season.is_over() and (weeks < 0 or played < weeks):
		if not _play_week():
			break
		played += 1
	print("\n%s\n" % ("Final table" if season.is_over() else "The table as you left it"))
	_print_table({})
	print("\n%s %s %s." % [clubs[mine].name, "finished" if season.is_over() else "sit",
		_ordinal(season.position_of(mine))])
	quit()


# --- A week ---------------------------------------------------------------


## Plays one round. False if the manager walked out.
func _play_week() -> bool:
	var round_index := season.week
	var before := _positions()
	print("\n" + "=".repeat(64))
	print("Week %d of %d" % [round_index + 1, season.round_count()])
	print("=".repeat(64))
	var fixtures := season.fixtures_in_round(round_index)
	var ours := {}
	for f in fixtures:
		if int(f["home"]) == mine or int(f["away"]) == mine:
			ours = f
	if ours.is_empty():
		print("No game for %s this week." % clubs[mine].short_name)
	else:
		if not _play_ours(ours, round_index):
			return false
	print("\nAround the division")
	for f in fixtures:
		if is_same(f, ours):
			continue
		var home := clubs[int(f["home"])]
		var away := clubs[int(f["away"])]
		var score := abstract_score(rng, home.true_rating(), away.true_rating())
		season.record_result(f, score.x, score.y)
		print("  %-22s %d - %d  %s" % [home.name, score.x, score.y, away.name])
	season.advance_week()
	print("")
	_print_table(before)
	return true


func _play_ours(f: Dictionary, round_index: int) -> bool:
	var at_home := int(f["home"]) == mine
	var them := clubs[int(f["away"]) if at_home else int(f["home"])]
	print("\n%s v %s, at %s" % [clubs[int(f["home"])].name, clubs[int(f["away"])].name,
		clubs[int(f["home"])].ground])
	print("  They play: %s." % PLAN_TITLES[their_plan[them.id]])
	print("  Their form: %s   Yours: %s" % [_form(them.id), _form(mine)])
	if season.week > 0:
		print("  They sit %s, you %s." % [_ordinal(season.position_of(them.id)), _ordinal(season.position_of(mine))])

	if not auto:
		var answer := _ask("\nYour plan?  [1] Balanced  [2] High press, direct  [3] Deep block, patient   (enter: %s)" % PLAN_TITLES[my_plan])
		match answer:
			"1": my_plan = "balanced"
			"2": my_plan = "press"
			"3": my_plan = "block"
			"q": return false

	var opts := SimRunner.Options.new()
	opts.world_seed = world_seed
	opts.seed_value = world_seed * 1000 + round_index * 10 + 1
	opts.home_club = int(f["home"])
	opts.away_club = int(f["away"])
	opts.home_tactics = SimTactics.by_name(my_plan if at_home else their_plan[them.id])
	opts.away_tactics = SimTactics.by_name(their_plan[them.id] if at_home else my_plan)

	if not auto:
		var how := _ask("[s] skim it   [w] watch it   [q] leave   (enter: skim)")
		if how == "q":
			return false
		if how == "w":
			_watch(opts, at_home, them)

	if reduced:
		opts.fidelity = SimMatchConfig.Fidelity.REDUCED
	print("\nPlaying %s v %s..." % [clubs[opts.home_club].short_name, clubs[opts.away_club].short_name])
	var m := SimRunner.build(opts)
	m.run_to_completion()
	var s := SimMatchStats.collect(m)
	season.record_result(f, s.score[0], s.score[1])
	_print_story(m, s)
	return true


## Opens the 3D view on this exact match and waits for the window to close. The
## result is then taken from the engine headless: the view plays the match
## `SimRunner` describes (`docs/INVARIANTS.md`, double precision), so it is the
## one that was watched.
func _watch(opts: SimRunner.Options, at_home: bool, them: WorldClub) -> void:
	var args := PackedStringArray([
		"--path", ProjectSettings.globalize_path("res://"),
		"res://presentation/match_3d.tscn", "--",
		"--world", str(opts.world_seed), "--seed", str(opts.seed_value),
		"--home-club", str(opts.home_club), "--away-club", str(opts.away_club),
		"--plan", my_plan if at_home else their_plan[them.id],
		"--away-plan", their_plan[them.id] if at_home else my_plan,
	])
	print("Opening the match. Close the window when you have seen enough.")
	OS.execute(OS.get_executable_path(), args)


func _print_story(m: SimMatch, s: SimMatchStats) -> void:
	var ctx := m.ctx
	print("\n  %s %d - %d %s" % [ctx.teams[0].club_name, s.score[0], s.score[1], ctx.teams[1].club_name])
	for e in ctx.telemetry.events:
		if int(e["ev"]) != SimTelemetry.Ev.GOAL:
			continue
		var p := ctx.players[int(e["p"])]
		var side := ctx.teams[int(e["team"])].short_name
		print("    %2d'  %s  %s%s" % [int(ceil(float(e.get("minute", 0.0)))), side, p.player_name,
			" (own goal)" if bool(e.get("own_goal", false)) else ""])
	print("  shots %d - %d, on target %d - %d, possession %.0f%% - %.0f%%" % [
		s.shots[0], s.shots[1], s.shots_on_target[0], s.shots_on_target[1], s.possession[0], s.possession[1]])


# --- The abstract model ---------------------------------------------------


## A scoreline for two sides of these qualities. See `BASE`.
static func abstract_score(r: SimRng, home_q: float, away_q: float) -> Vector2i:
	var d := home_q - away_q
	var base := maxf(BASE + ((home_q + away_q) * 0.5 - 0.6) * BASE_SLOPE, 0.4)
	return Vector2i(_poisson(r, base * exp(SLOPE * d)), _poisson(r, base * exp(-SLOPE * d)))


static func _poisson(r: SimRng, mean: float) -> int:
	var limit := exp(-mean)
	var k := 0
	var p := r.unit_float()
	while p > limit and k < 20:
		k += 1
		p *= r.unit_float()
	return k


# --- Reading --------------------------------------------------------------


func _pick_club() -> int:
	var order := range(clubs.size())
	order.sort_custom(func(a, b): return clubs[a].reputation > clubs[b].reputation)
	print("\nThe division, %d clubs. Pick yours.\n" % clubs.size())
	for rank in order.size():
		var c := clubs[order[rank]]
		var tag := "fancied" if rank < 3 else ("expected to struggle" if rank >= order.size() - 3 else "")
		print("  [%d] %-24s %-18s %s" % [c.id, c.name, c.ground, tag])
	var middle: int = order[order.size() / 2]
	if auto:
		return middle
	var answer := _ask("\nWhich club?  (enter: %s)" % clubs[middle].name)
	if answer.is_valid_int() and int(answer) >= 0 and int(answer) < clubs.size():
		return int(answer)
	return middle


func _print_table(before: Dictionary) -> void:
	var rows := season.table()
	print("     %-24s  P  W  D  L   F   A   GD  Pts" % "")
	for i in rows.size():
		var r: Dictionary = rows[i]
		var id := int(r["club"])
		var move := ""
		if before.has(id) and season.week > 1:
			var was: int = before[id]
			move = "^" if was > i + 1 else ("v" if was < i + 1 else " ")
		var you := "  <" if id == mine else ""
		print("  %2d %s %-24s %2d %2d %2d %2d  %2d  %2d  %+3d  %3d%s" % [
			i + 1, move if move != "" else " ", clubs[id].name, r["played"], r["won"], r["drawn"], r["lost"],
			r["for"], r["against"], r["difference"], r["points"], you])


func _positions() -> Dictionary:
	var out := {}
	var rows := season.table()
	for i in rows.size():
		out[int(rows[i]["club"])] = i + 1
	return out


## The last five results, oldest first: W, D or L.
func _form(id: int) -> String:
	var out := PackedStringArray()
	for f in season.fixtures:
		if not bool(f["played"]) or (int(f["home"]) != id and int(f["away"]) != id):
			continue
		var mine_goals := int(f["home_goals"]) if int(f["home"]) == id else int(f["away_goals"])
		var theirs := int(f["away_goals"]) if int(f["home"]) == id else int(f["home_goals"])
		out.append("W" if mine_goals > theirs else ("L" if mine_goals < theirs else "D"))
	if out.is_empty():
		return "-"
	return "".join(out.slice(maxi(out.size() - 5, 0)))


static func _ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]


func _ask(prompt: String) -> String:
	print(prompt)
	return OS.read_string_from_stdin(1024).strip_edges().to_lower()
