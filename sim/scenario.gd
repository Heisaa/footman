class_name SimScenario
extends RefCounted
## One named football situation, set rather than waited for, run forward and
## scored.
##
## The problem this exists for is that a match is a slow and noisy way to ask a
## question about a mechanic. The situation you want to look at happens a
## handful of times an hour -- the engine reaches the box about seven times a
## match -- so a change to it is measured against a count small enough that
## nothing separates a real effect from the next seed. And watching for it is
## worse: you sit through nine minutes for four glimpses of the thing you came
## to see.
##
## A scenario puts the players on the exact grass the question is about, runs a
## few seconds of real football from there, and says how it ended. Twenty of
## them cost less than one match and answer with a rate rather than an anecdote.
##
## **The same definition is watched and counted**, which is the point of putting
## it in `sim/` rather than in a bench. `./run.sh scenario` runs it many times
## and prints the table; `./run.sh view3d --scenario NAME` puts one on screen,
## repeatedly, from the same starting position. So the numbers and the eye are
## looking at the identical situation and can disagree about it usefully.
##
## What it is not: `./run.sh box` asks the decision layer what a striker would
## *choose* in a set geometry and never ticks the clock. This asks what actually
## happens. The two answer different halves of the same question and neither
## replaces the other -- a change that alters what he picks and not how it ends
## is a real result, and only the pair of them can see it.

## How a trial ended, most decisive first. One list for every scenario on
## purpose: the value of a fixed vocabulary is that you learn to read the shape
## of a row, and a per-scenario outcome set would be a new table every time.
enum {
	GOAL,
	SAVED,
	OFF,
	BLOCKED,
	LOST,
	NONE,
}
const RESOLUTIONS := ["goal", "saved", "off", "blocked", "lost", "none"]

## Identifier, for `--only` and `--scenario`.
var name := ""
## One line a human reads before looking at it.
var title := ""
## What is supposed to happen, in one line of football the eye can check.
## Required of every row; `SimScenarios` says how to write one.
var expect := ""
## How long the trial is given, in simulated seconds, before it is called
## unresolved. Long enough for the situation to play out and no longer: a
## scenario that runs on becomes an ordinary match with a strange kick-off.
var seconds := 6.0
## The side the scenario is about. Every outcome is written from its point of
## view.
var attacking_team := SimConsts.TEAM_HOME
## Places the bodies and the ball: `func(scenario, ctx) -> void`. Called after
## the match is built and instead of its kick-off.
var place := Callable()

## The canonical x, in the attacking direction, past which the situation has
## succeeded and is over. `INF` for every row that has no such line, which is
## most of them.
##
## It exists for the two rows that read backwards -- `build-up` and `goal-kick`,
## where `none` is the good outcome and `lost` the bad one. Without it those two
## run the full clock over the whole pitch, so a side that plays out through the
## press, six passes and sixty metres, and is then tackled on the halfway line is
## scored `lost` on the row whose entire question is whether it can play out.
## Measured: `goal-kick` trial 1 did exactly that at 10.5 s and came back `lost`.
##
## The line is the top of the defending third, because that is where playing out
## is done. Past it with the ball still ours the trial stops and the verdict is
## `NONE`, which on these two rows is what success is called.
var escape_x := INF

## Seconds to play on after a trial the defence won (`lost` or `blocked`), for
## what the defence then did with the ball (`Result.after`). The verdict and
## every check are settled before it, so no other number moves. Zero for the
## rows it is not asked of; `SimScenarios.PLAY_ON` names the ones it is.
var play_on := 0.0


## A row that starts with the ball *theirs* and asks whether ours wins it back:
## the counter-press. It runs until the ball is ours or the clock is out, and
## reads `none` for won back and `lost` for not -- the same backwards reading as
## `build-up`.
var defending := false


## How soon after a defending touch the ball has to be ours again to count as
## given back, in simulated seconds. Long enough to cover a rebound picked up,
## short enough that a defence winning it and losing it again in open play is a
## different thing.
const GIVE_BACK := 1.0

## Touch kinds that leave the ball under someone's control. Everything else --
## a pass, a shot, a clearance, a parry -- puts it in flight, and the time it
## spends there is not a gap in anybody's carry.
const CONTROL_TOUCHES := [
	SimTelemetry.Touch.DRIBBLE,
	SimTelemetry.Touch.FIRST_TOUCH,
	SimTelemetry.Touch.CHEST,
	SimTelemetry.Touch.TACKLE,
	SimTelemetry.Touch.KEEPER_CATCH,
]

## The height a dropping ball is called arrived at, for `Result.drop_gap`.
## `SimStrikeModel.CROSS_ARRIVE` is what a cross is solved to come down on, so the
## measurement is taken where the delivery was aimed.
const DROP_HEIGHT := 2.2


## One thing the football in a scenario should contain, checked every trial.
##
## `expect` says it for the eye; a check says it in code, so a scenario can fail
## without anybody watching. A check asks whether something happened at least
## once in the trial -- or, with `forbid`, never. Keep it to the mechanism the
## row is about, not a number downstream of it.
##
## `wanted` marks a behaviour the engine is known not to have yet
## (`docs/BACKLOG.md`): reported beside the others and never failed on, so the
## day it starts firing shows up without anybody looking for it.
class Check extends RefCounted:
	var label := ""
	var wanted := false
	var forbid := false
	## `func(sc: SimScenario, ctx: SimContext, e: Dictionary, st: Dictionary) -> bool`,
	## on every event of the trial. `st` is this check's own scratch for the trial.
	var on_event := Callable()
	## `func(sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool`, every tick.
	var on_tick := Callable()
	## `func(sc: SimScenario, ctx: SimContext, r: Result) -> bool`, once, at the end.
	## For what is only known when the trial is over: whether a shot was on target.
	var at_end := Callable()
	## Where the chain broke, for a trial the check did not fire in. `acts` are
	## the decision layer's (`SimDecision.Action`): how often each was on the
	## scenario side's list and how often played, read off
	## `SimDecisionTally.kind_listed`. `rares` the same off `RARE_ACTS`. `why`,
	## every tick until it fires, `func(sc, ctx, st) -> String`: the gate that
	## refused the mechanism this tick, or "" when the tick is not its business.
	## A 0% then says which link broke, not only that one did.
	var acts: Array[int] = []
	var rares: Array[int] = []
	var why := Callable()
	## The gates `why` can name, in the order the mechanism applies them. The
	## bench reports, per trial, the furthest one it got to: where that trial's
	## chain broke, which the tick shares blur -- every tick of the approach is
	## an early gate.
	var gates: Array = []

	## Whether the trial passes this check, given whether it fired.
	func passes(fired: bool) -> bool:
		return fired != forbid


## The mechanism checks for this row. `SimScenarios.checks_for` fills them.
var checks: Array[Check] = []


## What one trial produced.
class Result extends RefCounted:
	var resolution := NONE
	## Simulated seconds from the start to the first shot, or -1 for no shot.
	var to_shot := -1.0
	## Where the shot was struck from, in metres from goal. -1 for no shot.
	var shot_from := -1.0
	## Simulated seconds the attacking side held the ball inside the box before
	## it resolved. Seconds and not touches: it is sampled every tick, and
	## calling that a touch count would be a name that lies about its unit.
	var box_seconds := 0.0
	## Passes the attacking side attempted before it resolved.
	var passes := 0
	## Crosses the attacking side struck, and how far the nearest of ours was
	## from the ball when the first of them came down through heading height
	## (-1 if none did).
	##
	## Two columns rather than one because they separate the two ways a cross
	## fails, and `docs/THE_FOOTBALL.md` 29 is the second of them: a scenario
	## that ends with no shot is either a ball nobody put in, or a ball nobody
	## attacked, and those are fixed in different files.
	var crosses := 0
	var drop_gap := -1.0
	## Touches by the attacking side before it resolved, of any kind.
	var touches := 0
	## The longest stretch, in simulated seconds, that the ball went untouched by
	## anybody while nobody had struck it -- a ball rolling on with no pass and
	## no shot in it, which is a ball that has got away from the man who was
	## meant to have it.
	##
	## The "nobody had struck it" half is what keeps it honest: a cross hanging
	## for a second and a half is untouched too, and is football. Only the gaps
	## in a carry are counted.
	var carry_gap := 0.0
	## And how far the ball got from the man whose it was while that ran, in
	## metres.
	##
	## `carry_gap` counts seconds and cannot tell the two apart: a man running
	## alongside his own ball for half a second without touching it is football,
	## and a man standing still while it rolls two metres off him is the thing
	## the owner keeps seeing. Same seconds, different pictures, and only the
	## distance separates them -- which is what the eye is reading from the
	## stand.
	var carry_drift := 0.0
	## The defending side touched the ball and the attacking side had it again
	## within `GIVE_BACK`.
	##
	## A blocked shot rebounding to the striker is one of these and is real
	## football; a keeper catching it and the ball being back at the striker's
	## feet is one too and is not. The column does not tell them apart and is not
	## meant to -- it says how much of what this scenario produced came *through*
	## the defence rather than past it, and a row where that is a third of the
	## goals is a row to go and watch.
	var given_back := false
	## Touches by the attacking side before it resolved, counted by kind, and the
	## duels, offsides and fouls in the trial.
	##
	## The outcome columns say how it ended and the columns beside them say
	## whether the football was real; this says *what was played*, which is the
	## only one of the three that can tell an act that is never chosen from an
	## act that is chosen and fails. `--acts` prints it.
	var acts := PackedInt32Array()
	var duels := 0
	var offsides := 0
	var fouls := 0
	## Bodies sold without the ball, by the attacking side. No touch, so not in
	## `acts`; its own count for the same table.
	var feints := 0
	## Filled only when the scenario is `traced`.
	var log: Array = []
	## Per check in `SimScenario.checks`, whether it fired in this trial.
	var fired := PackedByteArray()
	## Per check, the ticks each refusing gate was named by `Check.why`.
	var why: Array[Dictionary] = []
	## Per check, per act in `Check.acts` then `Check.rares`:
	## `[decisions, listed, played, lost success, played success]` for the
	## side, this trial. `decisions` is every decision the side made.
	var chain: Array = []
	## For a trial that ended `lost`: the first event that took the ball off
	## the side, and the side's last touch before it. "" otherwise.
	var lost_how := ""
	## After a trial the defence won, what it did with the ball in the
	## `SimScenario.play_on` seconds that followed. "" when not played on.
	var after := ""
	## This trial's rare-act tally, both sides, for the bench's canary.
	var rare_offered := PackedInt32Array()
	var rare_played := PackedInt32Array()

	func _init() -> void:
		acts.resize(SimTelemetry.TOUCH_NAMES.size())


## Puts every player on the station his own shape gives him for a ball at
## `ball_at`, and hands the ball to `holder`.
##
## The shape is asked rather than authored because a scenario with nine men
## parked on the touchline is not the situation it claims to be -- the value
## field reads the whole pitch, so the grass behind the play is part of what the
## striker is deciding about. `SimShape.shape_position` is the engine's own
## answer to "where does this side stand when the ball is there", so a scenario
## only has to say what is *different* about the moment.
## **Whose ball it is is settled before anybody is placed**, because
## `shape_position` reads `SimContext.shape_phase` and a side in possession
## stands fifteen metres up the pitch from the same side out of it. Placing first
## laid every scenario out in the phase the kick-off it replaced had left behind
## -- the attacking side dropped off, in its own shape, on a row about its own
## attack. Measured on `fk-shot`, a free kick twenty-one metres from goal: when
## the ball was delivered the nearest of ours was **35.8 m from that goal**,
## fifteen metres *behind* the ball, and `drop m` read 20.8 in a box with nobody
## in it.
func settle(ctx: SimContext, ball_at: Vector3, holder: SimPlayer) -> void:
	for p in ctx.players:
		p.on_pitch = true
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		p.touch_cooldown = 0.0
		p.marking_target = -1
		# The orientation clock, cleared rather than inherited from the kick-off
		# this scenario replaced. `SimDecision.readiness` reads it to decide
		# whether a man is set over the ball, so a leftover value is a striker
		# who has been standing on it for a minute and can strike it at once.
		p.spell_start_tick = -1
		p.spell_prep_seconds = 0.0
		# And the body: a restart is a fact, not a tick, so a look from the
		# play this replaced does not survive it.
		p.look_target = Vector3.INF
		p.body_slaved = true

	ctx.ball.reset(Vector3(ball_at.x, SimConsts.BALL_RADIUS, ball_at.z))
	ctx.ball.last_touch_player = holder.id
	ctx.ball.last_touch_team = holder.team
	ctx.ball.last_touch_tick = ctx.tick_index
	# He has this instant come by the ball, which is the state a man in a set
	# situation is actually in -- not a man who has had it and looked up.
	holder.spell_start_tick = ctx.tick_index
	holder.spell_prep_seconds = 0.0
	ctx.in_play = true
	ctx.phase = SimConsts.Phase.ATTACK
	# The shape's ball starts on the real one rather than walking out to it over
	# the first seconds, which is `SimMatch.setup`'s own reasoning at kick-off.
	ctx.shape_ball = ctx.ball.ground_pos()
	ctx.shape_phase = PackedFloat32Array([
		1.0 if holder.team == SimConsts.TEAM_HOME else 0.0,
		1.0 if holder.team == SimConsts.TEAM_AWAY else 0.0,
	])
	ctx.sync_man_phase()
	ctx.update_possession()
	# The possession's phase, set from the situation rather than inherited.
	SimTempo.reset(ctx)
	SimTempo.advance(ctx)

	# And only now the bodies, on a shape that knows all of it.
	for p in ctx.players:
		p.pos = SimShape.shape_position(ctx, p, ball_at)
		# A keeper where a keeper stands (`SimKeeper.station`), not on a
		# formation slot: `cross-pullback` began with him four metres out and
		# outside his near post, and the cut-back was struck before he was back.
		if p.is_keeper:
			p.pos = SimKeeper.station(ctx, p, ball_at)
		var toward := SimConsts.horizontal(ctx.pitch.target_goal(p.team) - p.pos)
		if toward.length() > 1e-3:
			p.facing = atan2(toward.z, toward.x)


## Whether the situation is still live: the ball in play, and nobody else's.
##
## Its own function because both halves have to stop at the same moment.
## `view3d` played on to a fixed clock, so a keeper collecting the ball at three
## seconds was scored `lost` by the table while the screen carried on and showed
## a goal a second later -- the eye and the row disagreeing about nothing, which
## is the one thing this pair exists not to do (owner, 2026-08-23).
## `started` is whether the ball has ever been in play in this trial. A set piece
## begins dead, and without that flag every corner and every free kick would be
## scored as over before the taker had reached the ball.
func live(ctx: SimContext, started: bool) -> bool:
	return live_at(ctx.in_play, ctx.possession_team, started)


## The same rule on the two things it reads, so the view can ask it of a
## snapshot while the match runs on another thread.
func live_at(in_play: bool, possession_team: int, started: bool) -> bool:
	if not in_play:
		return not started
	if defending:
		return possession_team != attacking_team
	return possession_team < 0 or possession_team == attacking_team


## Every event of one trial, as `[seconds, event]`, when `traced` is on.
##
## The table says how often; this says what happened, in order, in one of them.
## Kept on the result rather than printed from inside the loop so the caller
## decides what is worth reading.
var traced := false

## Whether the ball is already in the air when the trial starts, struck as a
## cross by somebody the situation does not bother to animate.
##
## `run` needs telling, because everything it measures about a cross hangs off
## seeing the touch that struck one -- the `cross` count, and `drop m`, which is
## the answer to "was anybody there". A ball placed in flight logs no touch.
var starts_in_flight := false


## Runs one trial of this scenario on an already-built match and scores it.
##
## Stops at the first resolution rather than at the whistle. A trial that ran on
## past a goal would restart at the halfway line and start producing a second
## situation, which is the one thing a scenario must not do.
func run(m: SimMatch) -> Result:
	var ctx := m.ctx
	var r := Result.new()
	var goal_at := ctx.pitch.target_goal(attacking_team)
	var seen := ctx.telemetry.events.size()
	var limit := int(seconds / SimConsts.DT)
	var shot: Dictionary = {}
	var shot_tick := -1
	var conceded := false
	# Whether the ball ended up in their net, by whichever shot. `_verdict` reads
	# the *first* shot of the trial for everything else, which is right -- the
	# row is about the chance the situation produced -- and wrong for the one
	# outcome that is not a property of a shot at all. Measured on `cross-open`:
	# a header saved off the line and a second header put in 0.07 s later scored
	# the trial `saved`, in a scenario with no goalkeeper in it.
	var scored := false
	var cross_up := starts_in_flight
	if starts_in_flight:
		r.crosses += 1
	# The carry clock: when the ball was last under somebody's control, and
	# whether it is in flight from a struck ball right now.
	var touched_at := 0.0
	var in_flight := starts_in_flight
	# Whether anybody has actually controlled the ball yet. `in_flight` cannot
	# stand in for it: a scenario that starts the ball moving does not log a
	# touch, so before the first one the ball has a nominal owner who is thirty
	# metres away and has never been near it -- measured, `aerial` read a drift
	# of 59 m, which is the placement and not a carry.
	var controlled := false
	# Whether the ball has been in play yet, for `live`.
	var started := false
	# When the defending side last had a touch, for `given_back`.
	var theirs_at := -100.0
	# How many ticks the trial actually ran. Not `limit`: the loop stops at the
	# first resolution, and the closing carry gap below is measured to the end of
	# the football rather than to the end of the clock it was given. Measured on
	# `fk-shot`, whose trial resolved on a keeper's catch at 2.3 s of a 12 s
	# trial and was scored a 9.4 s gap in a carry nobody was making.
	var ran := 0
	# The first event that took the ball off the side, for `Result.lost_how`,
	# and the side's last touch kind before it.
	var how := ""
	var last_ours := -1
	r.fired.resize(checks.size())
	for c in checks:
		r.why.append({})
	var states: Array[Dictionary] = []
	for c in checks:
		states.append({})

	for i in limit:
		ran = i + 1
		m.tick()
		if not started:
			started = ctx.in_play
			# The wait over a dead ball is not a gap in anybody's carry.
			touched_at = float(i) * SimConsts.DT
		# New events only. The trace is append-only, so an index is the whole of
		# the bookkeeping.
		while seen < ctx.telemetry.events.size():
			var e: Dictionary = ctx.telemetry.events[seen]
			seen += 1
			var kind: int = e["ev"]
			if traced:
				r.log.append([float(i) * SimConsts.DT, e])
			if how == "" and not defending:
				how = _how_lost(ctx, e, last_ours)
			if kind == SimTelemetry.Ev.TOUCH and int(e.get("team", -1)) == attacking_team:
				last_ours = int(e.get("kind", -1))
			for k in checks.size():
				if r.fired[k] == 0 and checks[k].on_event.is_valid() \
						and checks[k].on_event.call(self, ctx, e, states[k]):
					r.fired[k] = 1
			if kind == SimTelemetry.Ev.SHOT and int(e.get("team", -1)) == attacking_team \
					and shot.is_empty():
				# Held by reference: `on_target`, `goal` and `blocked` are filled
				# in on this same dictionary when the ball gets where it is going,
				# so the verdict is read at the end and not here.
				shot = e
				shot_tick = i
				r.to_shot = float(i) * SimConsts.DT
				r.shot_from = SimConsts.horizontal_length(
					goal_at - (e.get("from", Vector3.ZERO) as Vector3))
			elif kind == SimTelemetry.Ev.PASS_ATTEMPT and int(e.get("team", -1)) == attacking_team:
				r.passes += 1
			elif kind == SimTelemetry.Ev.TOUCH:
				var now := float(i) * SimConsts.DT
				var touch: int = int(e.get("kind", -1))
				var by: int = int(e.get("team", -1))
				if not in_flight:
					r.carry_gap = maxf(r.carry_gap, now - touched_at)
				touched_at = now
				in_flight = not CONTROL_TOUCHES.has(touch)
				controlled = controlled or not in_flight
				if by == attacking_team:
					r.touches += 1
					if touch >= 0 and touch < r.acts.size():
						r.acts[touch] += 1
					if now - theirs_at <= GIVE_BACK:
						r.given_back = true
					if touch == SimTelemetry.Touch.CROSS:
						r.crosses += 1
						cross_up = true
				else:
					theirs_at = now
			elif kind == SimTelemetry.Ev.DUEL:
				r.duels += 1
			elif kind == SimTelemetry.Ev.OFFSIDE and int(e.get("team", -1)) == attacking_team:
				r.offsides += 1
			elif kind == SimTelemetry.Ev.FOUL:
				r.fouls += 1
			elif kind == SimTelemetry.Ev.FEINT and int(e.get("team", -1)) == attacking_team:
				r.feints += 1
			elif kind == SimTelemetry.Ev.GOAL:
				if int(e.get("team", -1)) == attacking_team:
					scored = true
				else:
					conceded = true

		for k in checks.size():
			if r.fired[k] == 0 and checks[k].on_tick.is_valid() \
					and checks[k].on_tick.call(self, ctx, states[k]):
				r.fired[k] = 1
			if r.fired[k] == 0 and checks[k].why.is_valid():
				var gate: String = checks[k].why.call(self, ctx, states[k])
				if gate != "":
					r.why[k][gate] = int(r.why[k].get(gate, 0)) + 1

		# The ball on its way down through the height it was aimed to arrive at,
		# which is the moment the question "was anybody there" has an answer.
		if cross_up and ctx.ball.vel.y < 0.0 and ctx.ball.pos.y <= DROP_HEIGHT:
			cross_up = false
			if r.drop_gap < 0.0:
				r.drop_gap = _nearest_of_ours(ctx, ctx.ball.ground_pos())

		if ctx.possession_team == attacking_team \
				and ctx.pitch.in_opponent_penalty_area(attacking_team, ctx.ball.ground_pos()):
			r.box_seconds += SimConsts.DT

		# How far the ball has got from the man it belongs to, while nobody has
		# struck it. The distance half of `carry_gap`; see `Result.carry_drift`.
		if controlled and not in_flight and ctx.ball.last_touch_player >= 0:
			var owner: SimPlayer = ctx.players[ctx.ball.last_touch_player]
			if owner.team == attacking_team and not owner.is_keeper:
				r.carry_drift = maxf(r.carry_drift,
					SimConsts.horizontal_length(ctx.ball.ground_pos() - owner.pos))

		# A struck ball is given time to arrive before its record is believed;
		# past that the situation is over however it ended.
		if not shot.is_empty():
			if not ctx.in_play or i - shot_tick > int(2.0 / SimConsts.DT):
				break
			continue
		# Or, on a row that has one, when the ball is out: past the line with
		# possession still ours is this situation succeeding, and playing on
		# from there is an ordinary match with a strange kick-off. See
		# `escape_x`.
		if started and not is_inf(escape_x) and ctx.possession_team == attacking_team \
				and ctx.pitch.orient(attacking_team, ctx.ball.ground_pos()).x >= escape_x:
			break
		# Before a shot, the situation ends when the ball does, or when it is
		# somebody else's.
		if conceded or not live(ctx, started):
			break

	# The last stretch counts too: a striker who never touches it again and lets
	# the clock run out is the loudest version of this, and a gap only closed by
	# a touch would score him a zero.
	if not in_flight:
		r.carry_gap = maxf(r.carry_gap, float(ran) * SimConsts.DT - touched_at)

	r.resolution = _verdict(ctx, shot, conceded, scored)
	if r.resolution == LOST:
		r.lost_how = how if how != "" else "no event: the clock or the escape line"
	if play_on > 0.0 and (r.resolution == LOST or r.resolution == BLOCKED) and not defending:
		r.after = _play_on(m)
	for k in checks.size():
		if r.fired[k] == 0 and checks[k].at_end.is_valid() and checks[k].at_end.call(self, ctx, r):
			r.fired[k] = 1
		r.chain.append(_chain(ctx, checks[k]))
	r.rare_offered = ctx.tallies.decision.rare_offered.duplicate()
	r.rare_played = ctx.tallies.decision.rare_played.duplicate()
	return r


## `Result.chain` for one check, off this trial's tallies. Each trial is its
## own match, so the whole-match tally is the trial's.
func _chain(ctx: SimContext, c: Check) -> Array:
	var t := ctx.tallies.decision
	var kinds := SimDecision.Action.size()
	var side := attacking_team * kinds
	var decisions := 0
	for k in kinds:
		decisions += t.kind_played[side + k]
	var out := []
	for a in c.acts:
		out.append([decisions, t.kind_listed[side + a], t.kind_played[side + a],
			t.kind_lost_success[side + a], t.kind_won_success[side + a]])
	for a in c.rares:
		var offered := t.rare_offered[a] if t.rare_offered.size() > a else 0
		var played := t.rare_played[a] if t.rare_played.size() > a else 0
		out.append([decisions, offered, played, 0.0, 0.0])
	return out


## What the defence did with the ball it won: the first restart or goal in
## the window, or, if play ran on, whose it was at the end and where.
func _play_on(m: SimMatch) -> String:
	var ctx := m.ctx
	var dfn := SimConsts.other_team(attacking_team)
	var seen := ctx.telemetry.events.size()
	for i in int(play_on / SimConsts.DT):
		if m.finished:
			break
		m.tick()
		while seen < ctx.telemetry.events.size():
			var e: Dictionary = ctx.telemetry.events[seen]
			seen += 1
			var kind: int = e["ev"]
			if kind == SimTelemetry.Ev.GOAL:
				return "conceded a goal" if int(e.get("team", -1)) == attacking_team else "scored"
			if kind == SimTelemetry.Ev.SET_PIECE:
				var to := "to them" if int(e.get("team", -1)) == attacking_team else "to us"
				return "out: %s %s" % [SimSetPiece.kind_name(int(e.get("kind", -1))), to]
	if ctx.possession_team == attacking_team:
		return "back to them"
	if ctx.possession_team != dfn:
		return "loose"
	var x := ctx.pitch.orient(dfn, ctx.ball.ground_pos()).x
	return "kept, out of our third" if x > -ctx.pitch.half_length / 3.0 else "kept, in our third"


## Whether this event took the ball off the side, and how, named with the
## side's last touch before it. "" when it did not.
func _how_lost(ctx: SimContext, e: Dictionary, last_ours: int) -> String:
	var kind: int = e["ev"]
	var ours := int(e.get("team", -1)) == attacking_team
	var after := " after a " + SimTelemetry.touch_name(last_ours) if last_ours >= 0 else ""
	match kind:
		SimTelemetry.Ev.OFFSIDE:
			return "offside" if ours else ""
		SimTelemetry.Ev.DUEL:
			# A contest for the ball the carrier had, won by them: a challenge
			# when they went in on him, a race to a loose ball when nobody did.
			if ours or int(e.get("loser", -1)) < 0 \
					or ctx.players[int(e["loser"])].team != attacking_team:
				return ""
			return ("duel: challenged" if bool(e.get("challenge", false)) else "duel: a race to it") + after
		SimTelemetry.Ev.FOUL:
			return "our foul" if ours else ""
		SimTelemetry.Ev.PASS_OUTCOME:
			if ours and not bool(e.get("ok", false)):
				return "pass lost (%s)" % SimTelemetry.touch_name(int(e.get("kind", -1)))
		SimTelemetry.Ev.SET_PIECE:
			if not ours:
				return "out: their %s%s" % [SimSetPiece.kind_name(int(e.get("kind", -1))), after]
		SimTelemetry.Ev.TOUCH:
			if ours:
				return ""
			var touch := int(e.get("kind", -1))
			var by := int(e.get("p", -1))
			if by >= 0 and ctx.players[by].is_keeper:
				return "their keeper" + after
			if SimTelemetry.is_defensive_kind(touch):
				return SimTelemetry.touch_name(touch) + after
			# No contest logged: they played a ball ours had last touched,
			# usually a carrier's knock taken off his toe.
			return "taken with their %s%s" % [SimTelemetry.touch_name(touch), after]
	return ""


## Distance from `at` to the nearest attacking outfielder who is not the man who
## struck the ball -- a crosser standing near his own delivery is not somebody
## attacking it.
func _nearest_of_ours(ctx: SimContext, at: Vector3) -> float:
	var best := INF
	for p in ctx.players:
		if p.team != attacking_team or p.is_keeper or p.id == ctx.ball.last_touch_player:
			continue
		best = minf(best, p.dist_to(at))
	return -1.0 if is_inf(best) else best


func _verdict(ctx: SimContext, shot: Dictionary, conceded: bool, scored := false) -> int:
	if defending and shot.is_empty() and not scored:
		return NONE if ctx.possession_team == attacking_team and not conceded else LOST
	if scored:
		return GOAL
	if shot.is_empty():
		if conceded or (ctx.possession_team >= 0 and ctx.possession_team != attacking_team):
			return LOST
		return NONE
	if bool(shot.get("goal", false)):
		return GOAL
	if bool(shot.get("blocked", false)):
		return BLOCKED
	if bool(shot.get("on_target", false)):
		return SAVED
	return OFF


# --- Building checks --------------------------------------------------------


static func _check(label: String, wanted: bool) -> Check:
	var c := Check.new()
	c.label = label
	c.wanted = wanted
	return c


## Fires on an event that `fn` accepts: `func(sc, ctx, e, st) -> bool`.
static func on_event(label: String, fn: Callable, wanted := false) -> Check:
	var c := _check(label, wanted)
	c.on_event = fn
	return c


## Fires on a tick that `fn` accepts: `func(sc, ctx, st) -> bool`.
static func on_tick(label: String, fn: Callable, wanted := false) -> Check:
	var c := _check(label, wanted)
	c.on_tick = fn
	return c


## Fires if `fn` accepts the finished trial: `func(sc, ctx, r) -> bool`.
static func at_end(label: String, fn: Callable, wanted := false) -> Check:
	var c := _check(label, wanted)
	c.at_end = fn
	return c


## A touch of one of `kinds` (`SimTelemetry.Touch`) by the scenario's side, or
## by the other side when `ours` is false.
static func touched(label: String, kinds: Array, ours := true, wanted := false) -> Check:
	var c := on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return int(e["ev"]) == SimTelemetry.Ev.TOUCH and kinds.has(int(e.get("kind", -1))) \
			and (int(e.get("team", -1)) == sc.attacking_team) == ours, wanted)
	if ours:
		for kind in kinds:
			if ACT_OF_TOUCH.has(kind):
				c.acts.append(ACT_OF_TOUCH[kind])
	return c


## The decision act a touch kind is chosen as, for `Check.acts`.
const ACT_OF_TOUCH := {
	SimTelemetry.Touch.SHOT: SimDecision.Action.SHOOT,
	SimTelemetry.Touch.CROSS: SimDecision.Action.CROSS,
	SimTelemetry.Touch.THROUGH_BALL: SimDecision.Action.THROUGH_BALL,
	SimTelemetry.Touch.LOFTED_PASS: SimDecision.Action.LOFTED_PASS,
	SimTelemetry.Touch.GROUND_PASS: SimDecision.Action.GROUND_PASS,
	SimTelemetry.Touch.CLEARANCE: SimDecision.Action.CLEAR,
}


## An event of `kind` (`SimTelemetry.Ev`) by the scenario's side, or by the other
## side when `ours` is false.
static func happened(label: String, kind: int, ours := true, wanted := false) -> Check:
	return on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return int(e["ev"]) == kind and (int(e.get("team", -1)) == sc.attacking_team) == ours, wanted)


## One of the rare acts `acts` (`SimDecisionTally.RARE_ACTS`) played during the
## trial. Read off the decision layer's own tally, because a chip or a feint
## leaves no touch kind of its own.
static func played_rare(label: String, acts: Array, wanted := false) -> Check:
	var which: Array[int] = []
	for act in acts:
		var i := SimDecisionTally.RARE_ACTS.find(act)
		assert(i >= 0, "no rare act named " + str(act))
		which.append(i)
	var c := on_tick(label, func(_sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
		var now := 0
		for i in which:
			if ctx.tallies.decision.rare_played.size() > i:
				now += ctx.tallies.decision.rare_played[i]
		if not st.has("base"):
			st["base"] = now
		return now > int(st["base"]), wanted)
	c.rares = which
	return c


## The trial ended in one of `resolutions`.
static func ended(label: String, resolutions: Array, wanted := false) -> Check:
	return at_end(label, func(_sc: SimScenario, _ctx: SimContext, r: Result) -> bool:
		return resolutions.has(r.resolution), wanted)


## The same check, turned round: passes only if it never fires.
static func never(c: Check) -> Check:
	c.forbid = true
	return c
