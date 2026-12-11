class_name SimContext
extends RefCounted
## Everything the simulation modules share.
##
## Modules take a context rather than a reference to the match, so no module
## depends on the orchestrator and there are no reference cycles. Nothing here
## touches the scene tree, a viewport, or a frame delta.

var config: SimMatchConfig
var rng: SimRng
var env: SimEnv
var pitch: SimPitch
var ball: SimBall
## Never read this directly -- call trajectory_now(). The forecast is expensive
## and only a handful of agents consult it on any given tick, so it is computed
## lazily and then shared by everyone who asks in the same tick.
var trajectory: SimTrajectory
var _trajectory_dirty := true
var telemetry: SimTelemetry
## What the engine counts about itself, for `diagnose`. Nothing in the football
## reads it.
var tallies := SimTallies.new()
var ballistics: SimBallistics
var value: SimValueField

## Where the shape thinks the ball is: the ball's position, followed at a walk.
##
## The formation's stations slide with the ball (`SimShape.BALL_PULL_X`), and
## reading the live ball meant every station in the side moved at the ball's own
## speed times the pull. Measured off `diagnose`'s `Holding the shape`, the point
## a man was running at moved at 4 to 7 m/s while he was allowed 1.9 to hold
## shape, and the station of a man doing nothing else moved at 2.6. Nobody can
## occupy a shape that moves faster than he does, so nobody did: every outfielder
## sat a permanent eight to nine metres behind his own point, all lagging the same
## way, which is ten men trailing the ball in a bunch. That is the clump the owner
## watches, and it is not a spacing constant -- it is a shape being defined faster
## than a footballer can run.
##
## A block shifts with the phase of play, not with the ball's velocity. Chasing,
## pressing, marking and every decision still read the real ball: those are about
## this pass. Only the shape reads this one.
var shape_ball := Vector3.ZERO

## How fast it may follow, in metres per second, and how far behind it will ever
## be allowed to fall.
##
## The speed is what caps the station's own motion: at `BALL_PULL_X` of 0.36 a
## station moves at about a third of this, comfortably inside the pace a man
## holds shape at. The leash is what stops a side being left in its own half by
## a long ball -- past it the shape moves with the ball again, which is the one
## time a block really does have to sprint.
const SHAPE_BALL_SPEED := 3.0
## How fast the shape's ball moved over the last tick.
var shape_ball_vel := Vector3.ZERO
const SHAPE_BALL_LEASH := 22.0

## How much each side is playing as the side in possession: 0 defending, 1 with
## the ball, per team.
##
## The shape has an attacking form and a defending form, and it used to switch
## between them on `possession_team == p.team`, which is a boolean and changes in
## one tick. Four things read it — `ball_pull_shift`'s hold for the midfield,
## `_build_up_width`, `lateral_pull` and the phase shift — and they are worth up
## to fifteen metres between them, so a centre-half's station crossed fifteen
## metres of pitch in a sixtieth of a second every time the ball changed hands.
## It is `shape_ball` one layer up: a shape that arrives faster than a footballer
## has no occupants, and this one arrived instantly.
##
## A side does not become its attacking self in one frame. It transitions, and a
## transition is the one moment men really do sprint — which is why this is eased
## rather than crawled: `SHAPE_PHASE_SECONDS` puts the largest of those swings at
## about 5 m/s, a hard run, against the tick's infinity.
var shape_phase := PackedFloat32Array([0.0, 0.0])

## How long a side takes to change between its two shapes, in seconds.
const SHAPE_PHASE_SECONDS := 2.5


func shape_phase_of(team: int) -> float:
	return shape_phase[team] if team >= 0 and team < shape_phase.size() else 0.0


## Follows the ball and the phase of play for the shape. Called once a tick from
## `SimMatch`, before anything reads a station.
func advance_shape(dt: float) -> void:
	var live := ball.ground_pos()
	shape_ball.y = 0.0
	var was := shape_ball
	shape_ball = shape_ball.move_toward(live, SHAPE_BALL_SPEED * dt)
	var behind := live - shape_ball
	var d := behind.length()
	if d > SHAPE_BALL_LEASH:
		shape_ball = live - behind / d * SHAPE_BALL_LEASH
	shape_ball_vel = (shape_ball - was) / dt if dt > 0.0 else Vector3.ZERO
	# A loose ball reorganises nobody. Both sides hold the shape they had until
	# somebody actually has it -- otherwise every fifty-fifty starts both teams
	# easing toward their defensive form and the transition runs backwards.
	if possession_team < 0:
		return
	var step := dt / SHAPE_PHASE_SECONDS
	for team in shape_phase.size():
		shape_phase[team] = move_toward(shape_phase[team], 1.0 if possession_team == team else 0.0, step)
	_advance_man_phase(dt)


## Each man's own way between his side's two shapes, and how far apart his two
## stations are, refreshed every `MAN_SPAN_TICKS`.
var man_phase := PackedFloat32Array()
var man_span := PackedFloat32Array()
const MAN_SPAN_TICKS := 15


func man_phase_of(p: SimPlayer) -> float:
	return man_phase[p.id] if p.id < man_phase.size() else shape_phase_of(p.team)


## Every man to his side's phase now, as at a kick-off or a restart.
func sync_man_phase() -> void:
	man_phase.resize(players.size())
	man_span.resize(players.size())
	for p in players:
		man_phase[p.id] = shape_phase_of(p.team)
		man_span[p.id] = 0.0


func _advance_man_phase(dt: float) -> void:
	if man_phase.size() != players.size():
		sync_man_phase()
	var refresh := tick_index % MAN_SPAN_TICKS == 0
	for p in players:
		if not p.on_pitch:
			continue
		if refresh or man_span[p.id] <= 0.0:
			man_span[p.id] = SimShape.transition_span(self, p)
		# At his pace over his span, and never quicker than half the side's own.
		var rate: float = SimShape.TRANSITION_PACE / maxf(man_span[p.id], SimShape.TRANSITION_PACE * SHAPE_PHASE_SECONDS * 0.5)
		man_phase[p.id] = move_toward(man_phase[p.id], 1.0 if possession_team == p.team else 0.0, rate * dt)

## Both sides, indexed by SimConsts.TEAM_HOME / TEAM_AWAY.
var teams: Array[SimTeam] = []
## Every player on the pitch, in fixed id order. players[i].id == i always.
var players: Array[SimPlayer] = []
## Player ids per team, in fixed order.
var team_players: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]

var tick_index := 0
## The match clock as the scoreboard shows it. Reset to 45:00 at the interval,
## because first-half added time is not carried into the second half.
var clock := 0.0
## Match-clock seconds since kick-off, never reset. `clock` is the wrong thing
## to normalise a count by for exactly that reason: events during first-half
## added time happened, and a denominator that forgets them inflates every rate.
var elapsed_clock := 0.0
var period := SimConsts.Period.FIRST_HALF
var phase := SimConsts.Phase.KICKOFF
var score := [0, 0]
## Ticks of added time to play in the current period.
var added_time_ticks := 0
## Ticks lost to stoppages this period; the referee turns these into added time.
var stoppage_ticks := 0

## The telemetry entry for the shot currently in flight, held by reference so
## the referee can fill in whether it was on target once the ball has told us.
var active_shot := {}
var active_shot_tick := -1

## Who played the last pass, to whom, and when. Three integers, so that a player
## receiving the ball knows who gave it to him.
##
## That is the whole state a give-and-go needs. The man who has just laid it off
## is, for the next second or so, both the most likely person to be free -- he
## has a defender following the ball rather than him -- and the one most likely
## to be ignored, because nothing in a positional model makes the ball come back
## the way it came. Two priors are hung off this: the passer prefers a run over
## holding shape, and the receiver prices the return ball above its map value.
var last_pass_from := -1
var last_pass_to := -1
var last_pass_tick := -100000
## And when it got there, which is the tick both priors are actually measured
## from. Measured on the losing candidates, the return-ball bias was applied to
## a third of the decisions in the match at a mean of 1.11 against a constant of
## 1.45, and flipped 0.4% of them: the window ran from the strike, so the flight
## and the receiver's first touch spent three quarters of it before he ever
## looked up. The passer's run half had the same clock, so both halves had
## decayed to nothing by the moment they were meant to meet.
##
## Behind `last_pass_tick` means the ball is still on its way.
var last_pass_arrival_tick := -100000

## A pass has been played to a player who was offside when it was struck.
## Offside is evaluated at the moment of the passing impulse, which is trivially
## available here because passes are discrete events (PLAN.md §3.5).
var offside_pending := -1
var offside_pos := Vector3.ZERO
## Whether the law is being applied at all.
##
## True in every match. A scenario can take a whole side off the pitch (`cross-
## open`), and with nobody to hold a line the second-last opponent is nobody:
## the referee's own fallback puts the line on halfway, so every man in the
## opposition half is offside and the situation the scenario was set up to show
## cannot happen. Off, the line is the goal line and nothing is held back.
var offside_on := true
## The tick the flag went up. The pass itself is a touch, so without this the
## referee sees "someone other than the flagged player has played the ball" on
## the very tick the flag is raised, and clears it every single time.
var offside_tick := -1

## True while normal play is running. Set pieces and dead-ball periods clear it.
var in_play := true

# --- Restart state, owned by the set-piece module ---------------------------

var restart_kind := -1
var restart_team := -1
var restart_pos := Vector3.ZERO
var restart_ticks := 0
var restart_taker := -1
## Ticks the taker has been standing over the ball, which is not the same as
## ticks since the whistle: he has to walk there first. A throw-in needs it to
## hold the ball over his head for long enough that the throw is a throw.
var restart_hold := 0
## Positions players are walking to for the restart, keyed by player id.
var restart_spots := {}
## The men standing in a free kick's wall.
var restart_wall := PackedInt32Array()
## The restart tick on which every man was first on his spot, or -1.
var restart_set_since := -1
## Whether the taker has been sent from his run-up to the ball.
var restart_run_up := false
## Whether everyone has been put on his restart spot (`SimSetPiece.cut`).
var restart_cut := false
## The corner routine: the post the delivery is aimed at, the other one, the
## two men sent to them, and whether they have been sent yet.
var corner_target := Vector3.INF
var corner_other := Vector3.INF
var corner_runners := PackedInt32Array()
var corner_planted := false

# --- Offers for the ball, owned by the off-ball module ------------------------

## Live intent per player id, and where it is going. Flat arrays rather than
## dictionaries because the movement layer reads them for every player, every
## tick.
var offer_intent := PackedInt32Array()
## While a rebound is undecided, existing runs continue but neither team
## starts offers for the player the ball glanced off.
var rebound_until := -1
var offer_point := PackedVector3Array()
var offer_until := PackedInt32Array()
var offer_ready := PackedInt32Array()
var offer_since := PackedInt32Array()
## The man on the ball each offer was made for (`SimOffBall.ball_man` when it
## was committed), -1 for one a scenario planted.
var offer_for := PackedInt32Array()
## Each side's read of its man on the ball's ways out (`SimOffBall.read_ways`):
## a new man is believed to have none, a tighter count is
## believed at once, a more open one only once it has lasted. The man it is
## of, the count believed, and the evidence for a higher one: its least and
## the tick it began.
var show_ball_man := PackedInt32Array([-1, -1])
var show_known_ways := PackedInt32Array([0, 0])
var show_rise_min := PackedInt32Array([0, 0])
var show_rise_tick := PackedInt32Array([0, 0])
## The check phase of a show: the point it goes to, and the tick it runs until.
var offer_check_point := PackedVector3Array()
var offer_check_until := PackedInt32Array()
## Where a show holds, a stride short of its point, until the ball is coming.
var offer_hold_point := PackedVector3Array()
## Whether a cross is coming, per side: the tick it was last asked and the tick
## the answer holds until. See `SimOfferPoints.cross_coming`.
var cross_tick := [-1, -1]
var cross_until := [-1, -1]
## Who takes which of the three box points, per side, held for the tick it was
## computed on, because every man on the side asks the same question of the
## same positions and the answer cannot differ between them.
var box_claim_tick := [-1, -1]
var box_claims := [{}, {}]

# --- Owned by the decision module --------------------------------------------

## How exposed each side is to a turnover, and the tick it was measured on. See
## `SimPossessionValue.turnover_exposure`.
var exposure := PackedFloat32Array([1.0, 1.0])
var exposure_tick := -1

# --- Chasing, pressing and the line, owned by the movement module ------------

## Chase role per player id (`SimMovement.CHASE_*`). A flat array rather than a
## dictionary of lists, because this is read for every player every tick.
var chase_role := PackedInt32Array()
## Raw time-to-the-ball for every player the assignment actually weighed up,
## INF for everyone else. Kept because it is already computed: knowing that the
## man opposite can be there in the same second is what turns a chase into a
## race, and recomputing it for that would be walking the forecast twice.
var chase_time := PackedFloat32Array()
## Whether this player is currently in a race, latched. See
## `SimMovement.contest_pace`.
var contest_latch := PackedInt32Array()
## Which side of the ball each support presser chose to close, latched for the
## length of his press and zero when he is not pressing. See
## `SimDefending.support_press_point`, which is the only reader and the only
## writer.
var press_side := PackedFloat32Array()
## The man whose passing lane each support presser is standing in, latched for
## the press as `press_side` is; -1 for none.
var press_lane := PackedInt32Array()
## The ground pass being received: agreed at the plant, owned by
## `SimReceiving`, which also says whether it is still the pass in play. One
## ball, so one pass. `receive_for` is -1 when there is none; `receive_struck`
## is -1 until the strike. `receive_news[pid]` is the tick the pass became news
## to that man before the strike -- the receiver who saw the passer plant, and
## any defender reading the wind-up (`SimReceiving.DEFENCE_READ`) -- and -1 for
## a man who learns it at the strike.
var receive_for := -1
var receive_from := -1
var receive_planted := -1
var receive_struck := -1
var receive_point := Vector3.INF
var receive_speed := 0.0
var receive_through := Vector3.ZERO
## The pass being received is met on the run through its point (a through ball
## not struck to feet).
var receive_led := false
## When the receiver, steering for it, means to meet the ball: seconds of the
## ball's forecast from the tick it was asked (`SimReceiving.steer`), and the
## tick. INF when nobody is.
var receive_meet_in := INF
var receive_meet_tick := -1
var receive_news := PackedInt32Array()
## The tick each side last sprang its offside trap.
var trap_tick := PackedInt32Array([-100000, -100000])
## World x at the call. Re-reading the moving line would add another
## step every time the defenders got there.
var trap_line := PackedFloat32Array([INF, INF])
## Who is covering, per team; -1 for nobody.
var cover := PackedInt32Array([-1, -1])
## Each side's formation back line, keyed by formation and pitch.
var line_x_cache := {}

## Per-keeper shot-response state, keyed by player id. Owned by the keeper
## module.
var keeper_state := {}
## The tick a keeper last let the ball go from his hands, thrown or punted; -1
## before the first. Read by `SimKeeper.releasing`.
var hands_release_tick := -1

## Named tactical patterns currently mid-flight, owned by the pattern module.
## Each entry is judged when its window closes, so every firing gets an outcome.
var pattern_runs: Array[Dictionary] = []

# --- Perception -------------------------------------------------------------

## Believed position of every player, from every player's point of view.
## Flat, indexed [observer * n + target]. Slightly stale and slightly noisy.
var beliefs := PackedVector3Array()
## Tick at which each observer last refreshed each belief.
var belief_ticks := PackedInt32Array()
## Tick at which each target was last inside each observer's arc of vision. The
## refresh above happens whichever way a man is facing; this is the narrower
## fact, and it is what `SimPerception.can_see` reads.
var seen_ticks := PackedInt32Array()
## Each observer's misreading of each target, in units of the noise his scan
## has: it drifts from scan to scan rather than being drawn afresh. y is unused.
var belief_err := PackedVector3Array()

## Which team the sim currently considers to be in possession, derived from the
## last touch and contest range. There is no possession flag on the ball
## (PLAN.md §3.3) -- this is a cached derivation, refreshed each tick.
var possession_team := -1
var possession_player := -1
## A monotonic id for the spell of possession running now, stamped onto every
## event by `log_event`.
##
## Links 4 and 5 of the chain -- `docs/DIAGNOSTICS.md`, "The chain". It exists to
## make "and what became of it" a filter rather than a guess. Every
## instrument in `tools/diagnostics.gd` used to pair a touch with its consequence
## by looking a few seconds up the log, which desynchronises at the first attempt
## that never resolves -- one such pairing reported 20% against an actual 78%.
## With an id on both ends there is nothing to desynchronise.
##
## A spell is a run of one team being the side in possession. It ends when the
## other team takes over and it ends at every dead ball, because a restart sets
## `ball.last_touch_player` to -1 and drives this to -1 with it. That second rule
## is what makes a free kick to the side that already had the ball a boundary: it
## would otherwise be a possession that swallowed the foul that interrupted it,
## and the foul is the outcome worth counting.
##
## Nothing in `sim/` reads it back. It is derived, like `possession_team` above.
var possession_id := -1
var possession_start_tick := 0
var possession_start_pos := Vector3.ZERO
## The last place the ball was while this spell was live and the ball was in
## play. Not the same as where it is when the spell ends, and the difference is
## not small: a spell that ends at a dead ball ends one tick after the restart has
## already teleported the ball to the throw-in spot or the centre circle, so
## reading the position then measured the restart rather than the football. Every
## possession that ended in a goal came back at forty-four metres *lost*, which is
## the distance from a goalmouth to a kick-off.
var possession_last_pos := Vector3.ZERO
## Which way this team was attacking when the spell started.
##
## Kept rather than read at the end, because `SimPitch` only ever knows where the
## ends are pointing *now* and they swap at the interval. A spell straddling that
## swap would have its ground gain measured against the wrong goal and come back
## with the sign reversed -- the same trap `docs/DIAGNOSTICS.md` records for
## anything reading a position out of the log, priced in advance here so nothing
## downstream has to know about it.
var possession_attack_dir := 1.0
## Ticks the current possession has lasted, used for phase-of-play transitions.
var possession_ticks := 0
## The possession's phase per side -- settle, probe, attack -- the tick it was
## entered and the spell it was set for. `SimTempo` owns all three; nothing
## else writes them, and no station reads them.
var tempo_phase := PackedInt32Array([1, 1])
var tempo_since := PackedInt32Array([0, 0])
var tempo_spell := PackedInt32Array([-1, -1])
## Per-team tick counts, for the possession statistic.
var possession_count := [0, 0]

## Per-player pressure, recomputed each tick: a 0..1-ish measure of how closely
## opponents are breathing down their neck.
var pressure := PackedFloat32Array()
## Per-player imminence of a challenge, recomputed alongside pressure.
##
## Deliberately a *second* field rather than a term folded into `pressure`, and
## the two are not the same question. Pressure asks "how much of what I want to
## do is being taken away", so it rates an opponent in front of the player at
## three times one at his back, and it is right to. Challenge threat asks "am I
## about to be tackled", which is a question about closing distance and nothing
## to do with which way the carrier happens to be facing -- the man arriving on
## his blind side is the one who takes it off him.
##
## Folding them together would have made pressure lie about the thing it is
## already used for: the shot model, the touch error model and the marking
## assignment all read it and all mean the first question.
var challenge := PackedFloat32Array()
## Expected threat of each player's current position, from their own team's
## point of view. Refreshed with pressure; read by the marking assignment.
var player_threat := PackedFloat32Array()
## Per-player time on the ball: the seconds before the first opponent he knows
## of can reach where he stands. Refreshed with pressure; read through
## `closed_on`.
##
## A third question beside the other two, and the one a decision about time
## asks. `pressure` and `challenge` stop at six metres, so a man sprinting in
## from eight, who is on him in a second, read as nobody: of the passes that
## arrived with an opponent 0.8-1.2 s away, 37% found the receiver rated
## wholly free (seeds 1-12, 2026-10-05). And it is read off what he has seen
## (`SimPerception.believed_pos`), so the man at his back he has not looked
## for is late in his reckoning and early on the pitch -- the "man on" a
## scan exists to hear.
var time_free := PackedFloat32Array()


## The shared forward prediction of the ball's flight, computed at most once per
## tick however many agents ask for it. This is the rule from PLAN.md §2.5:
## never let each agent run its own trajectory prediction.
func trajectory_now() -> SimTrajectory:
	if _trajectory_dirty:
		trajectory.recompute(ball, env, pitch)
		_trajectory_dirty = false
	return trajectory


## Called once at the top of every tick.
func invalidate_trajectory() -> void:
	_trajectory_dirty = true


func player_count() -> int:
	return players.size()


func opponent_ids(team: int) -> PackedInt32Array:
	return team_players[SimConsts.other_team(team)]


func teammate_ids(team: int) -> PackedInt32Array:
	return team_players[team]


func tactics(team: int) -> SimTactics:
	return teams[team].ensure_tactics()


## How far out a closing opponent starts to register as an imminent challenge.
##
## Wider than `SimDuel.CHALLENGE_RADIUS` on purpose. A carrier who only notices
## the man on his back at the instant he is inside tackling range has no time
## left to do anything about it, so his only remaining option is to stay in the
## challenge -- which is precisely the behaviour this field exists to break. At
## 5.5 m and a closing speed of 4 m/s he has most of a second: enough for one
## more touch, taken somewhere else.
const CHALLENGE_SIGHT := 5.5
## The share of his pressure an opponent exerts by standing near, and the
## closing speed at which he exerts all of it. Read by `update_pressure`.
const PRESS_STANDING := 0.4
const PRESS_CLOSING := 5.0
## Time on the ball, in seconds, at which a man is shut (no time to do anything
## but play it or shield it) and at which he is wholly open. Half a second is a
## touch and nothing after it; two seconds is a controlled touch, a look and a
## set strike with room to spare.
const TIME_SHUT := 0.5
const TIME_OPEN := 2.0
## Past this an opponent cannot be the first to reach him inside `TIME_OPEN`.
const TIME_FREE_RANGE := 22.0


## Recomputes the per-player pressure and challenge fields. Pressure is what
## makes a player rush: it widens every error distribution in the touch model.
## Challenge threat is what makes him do something about it.
func update_pressure() -> void:
	if pressure.size() != players.size():
		pressure.resize(players.size())
	if challenge.size() != players.size():
		challenge.resize(players.size())
	if player_threat.size() != players.size():
		player_threat.resize(players.size())
	if time_free.size() != players.size():
		time_free.resize(players.size())
	for i in players.size():
		var p := players[i]
		if not p.on_pitch:
			pressure[i] = 0.0
			challenge[i] = 0.0
			player_threat[i] = 0.0
			time_free[i] = INF
			continue
		player_threat[i] = value.xt_at(p.team, p.pos, pitch)
		var total := 0.0
		var closing_in := 0.0
		var soonest := INF
		for j in opponent_ids(p.team):
			var o := players[j]
			if not o.on_pitch:
				continue
			var seen := SimPerception.believed_pos(self, p, o)
			if SimConsts.horizontal_length(seen - p.pos) < TIME_FREE_RANGE:
				soonest = minf(soonest, SimValueField.time_to_arrive_from(o, seen, p.pos, o.reaction))
			var pc := press_and_challenge(p.pos, p.vel, p.heading_dir(), o.pos, o.vel, o.attrs.tackling)
			total += pc[0]
			closing_in += pc[1]
		pressure[i] = clampf(total, 0.0, 2.5)
		challenge[i] = clampf(closing_in, 0.0, 2.0)
		time_free[i] = soonest


## One opponent's press and challenge on a man, from where each is and how
## each is moving: what the field sums (`pressure`, `challenge`), and what a
## strike priced for later reads with both carried on to then
## (`SimShotOptions.strike_closing`).
static func press_and_challenge(p_pos: Vector3, p_vel: Vector3, heading: Vector3, o_pos: Vector3,
		o_vel: Vector3, tackling: float) -> PackedFloat64Array:
	var to_opp := o_pos - p_pos
	# In doubles, component by component, as `SimPlayer.dist_sq_to`.
	var dx := p_pos.x - o_pos.x
	var dz := p_pos.z - o_pos.z
	var d2 := dx * dx + dz * dz
	if d2 > 36.0:
		return PackedFloat64Array([0.0, 0.0])
	var d := sqrt(d2)
	# An opponent closing from in front presses harder than one behind.
	# The body, not the run: a receiver opened on the half-turn rates
	# the marker at his back lower than he did square to the ball.
	var facing_factor := 1.0
	var approach := 1.0
	if d > 0.1:
		var toward := to_opp / d
		facing_factor = 0.65 + 0.35 * toward.dot(heading)
		# And whether he is coming. A man standing off at a jockey and a
		# man charging in read the same at the same distance, so a
		# carrier who had been shown wide was priced as a carrier being
		# tackled: the dwell, the take-down and the free wait all read
		# `pressure + challenge`, and a lone man standing off at two
		# metres summed to 0.8 of the 1.0 that means "no time at all".
		# The same shape as `_challenge_from`'s urgency, with the floor
		# kept because a body inside reach can still lunge, and a man
		# backing away is worth less than that.
		var closing: float = (o_vel - p_vel).dot(-toward)
		approach = PRESS_STANDING + (1.0 - PRESS_STANDING) * clampf(closing / PRESS_CLOSING, -0.5, 1.0)
	var press := facing_factor * approach * (1.0 - d / 6.0) * (1.0 - d / 6.0)
	var chal := 0.0
	if d < CHALLENGE_SIGHT and d > 0.1:
		chal = _challenge_from(p_vel, o_vel, tackling, to_opp / d, d)
	# Not a Vector2: its single precision is not the field's double.
	return PackedFloat64Array([press, chal])


## One opponent's contribution to the threat of being tackled.
##
## The speed term is *relative*: a defender running alongside at the carrier's
## own pace is not challenging him, however close he is, and a defender standing
## still as the carrier runs at him is. Closing speed is what separates a man
## coming to win the ball from a man who merely happens to be nearby, and it is
## also what the carrier can actually see coming.
static func _challenge_from(p_vel: Vector3, o_vel: Vector3, tackling: float, toward: Vector3, d: float) -> float:
	# Anchored on the radius inside which the duel model will actually let him
	# challenge, so that a reading of 1 means "he can take it off you now" and
	# not some arbitrary fraction. Between that radius and challenge sight it
	# falls off linearly: he is on his way, and the carrier has time in hand
	# proportional to the gap. Scaling it any other way makes every coefficient
	# that reads this field a number with no meaning behind it.
	var near: float = clampf((CHALLENGE_SIGHT - d) / (CHALLENGE_SIGHT - SimDuel.CHALLENGE_RADIUS), 0.0, 1.0)
	var closing: float = (o_vel - p_vel).dot(-toward)
	# A share of the threat is simply proximity: a defender already inside
	# tackling range does not have to close any further to take it.
	var urgency: float = 0.4 + 0.6 * clampf(closing / 5.0, 0.0, 1.0)
	return near * urgency * lerpf(0.75, 1.2, tackling)


func pressure_on(player: SimPlayer) -> float:
	return pressure[player.id] if player.id < pressure.size() else 0.0


## How close this player is to being tackled, 0 to 2.
func challenge_on(player: SimPlayer) -> float:
	return challenge[player.id] if player.id < challenge.size() else 0.0


## How little time he has, 0 wholly open to 1 shut: the man on him now
## (`pressure`, `challenge`) or the one who will be on him soon (`time_free`),
## whichever leaves him less. What every decision about waiting reads -- the
## take-down, the dwell, the cost of a wait, the run worth waiting for.
func closed_on(player: SimPlayer) -> float:
	var now := clampf(pressure_on(player) + challenge_on(player), 0.0, 1.0)
	var t: float = time_free[player.id] if player.id < time_free.size() else INF
	return maxf(now, closed_by_time(t))


## `closed_on`'s time half: shut at `TIME_SHUT`, open at `TIME_OPEN`.
static func closed_by_time(seconds: float) -> float:
	return clampf((TIME_OPEN - seconds) / (TIME_OPEN - TIME_SHUT), 0.0, 1.0)


## The opponent most likely to be the one who challenges `player`: the nearest
## inside challenge sight. Null when nobody is near enough to matter.
##
## Read by the decision layer to score a way out and by the movement layer to
## decide whether the carrier is running or jogging. Both want the same man.
func nearest_challenger(player: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_d2 := CHALLENGE_SIGHT * CHALLENGE_SIGHT
	for j in opponent_ids(player.team):
		var o := players[j]
		if not o.on_pitch or o.is_keeper:
			continue
		var d2 := player.dist_sq_to(o.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = o
	return best


## Nearest opponent to a player, or null.
func nearest_opponent(player: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_d2 := INF
	for j in opponent_ids(player.team):
		var o := players[j]
		if not o.on_pitch:
			continue
		var d2 := player.dist_sq_to(o.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = o
	return best


## Nearest player of either team to a point, optionally restricted to a team.
func nearest_to(point: Vector3, team: int = -1, exclude_id: int = -1) -> SimPlayer:
	var best: SimPlayer = null
	var best_d2 := INF
	for p in players:
		if not p.on_pitch or p.id == exclude_id:
			continue
		if team >= 0 and p.team != team:
			continue
		var d2 := p.dist_sq_to(point)
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


## Players within `radius` of a point, in id order.
func players_within(point: Vector3, radius: float, team: int = -1) -> Array[SimPlayer]:
	var out: Array[SimPlayer] = []
	var r2 := radius * radius
	for p in players:
		if not p.on_pitch:
			continue
		if team >= 0 and p.team != team:
			continue
		if p.dist_sq_to(point) <= r2:
			out.append(p)
	return out


## Derives possession: the last player to touch the ball holds it while no
## opponent is inside contest range. Cheap, so it runs every tick.
func update_possession() -> void:
	var previous := possession_team
	var holder := ball.last_touch_player
	if holder < 0 or holder >= players.size():
		possession_team = -1
		possession_player = -1
	else:
		var p := players[holder]
		var contest_range := 2.2
		var contested := false
		if p.dist_to(ball.ground_pos()) > 3.0 or ball.pos.y > p.head_reach():
			# The ball has left them; whoever is closest is contesting it. Over
			# his head it has left him too, however near its shadow is: a
			# clearing header does not belong to the man who headed it.
			contested = true
		else:
			for j in opponent_ids(p.team):
				if players[j].on_pitch and players[j].dist_to(ball.ground_pos()) < contest_range:
					contested = true
					break
		possession_team = p.team
		possession_player = -1 if contested else holder
	if possession_team == previous:
		possession_ticks += 1
	else:
		# The spell that is ending is logged before the id moves on, so the event
		# carries its own id like everything else that happened inside it.
		if previous >= 0:
			_end_possession(previous)
		if possession_team >= 0:
			possession_id += 1
			# The touch that won it, not the tick this was noticed on. Possession
			# is derived at the top of a tick and a touch is played in the middle
			# of one, so a spell always begins a tick before anything here can see
			# it -- and dated from here, a spell excluded its own first touch and
			# included the opponent's winning one.
			possession_start_tick = tick_index if ball.last_touch_tick < 0 else ball.last_touch_tick
			possession_start_pos = ball.ground_pos()
			possession_attack_dir = pitch.attack_dir(possession_team)
		possession_ticks = 0
	if possession_team >= 0 and in_play:
		possession_count[possession_team] += 1
	if in_play:
		possession_last_pos = ball.ground_pos()


## Ball position projected onto the ground plane.
func ball_ground() -> Vector3:
	return ball.ground_pos()


## What the spell was, at the moment it stopped being one.
##
## Deliberately facts and not a verdict. What ended it is derivable from the
## events already carrying this id -- a shot, a failed pass, a duel, the set piece
## awarded -- and deriving it here would put a taxonomy nothing in `sim/` uses
## inside the simulation. `tools/diagnostics.gd` owns that reading.
##
## `gained` is metres toward the goal this team was attacking, so it is signed and
## needs no half-time correction: `attack_dir` already knows which way they were
## going when the spell ran.
func _end_possession(team: int) -> void:
	var here := possession_last_pos
	log_event(SimTelemetry.Ev.POSSESSION_END, {
		"team": team,
		"ticks": tick_index - possession_start_tick,
		"from": possession_start_pos,
		"to": here,
		"gained": (here.x - possession_start_pos.x) * possession_attack_dir,
		# Which way they were going, so nothing reading this back has to work it
		# out from the half. Every instrument that has tried has got it wrong once.
		"dir": possession_attack_dir,
	})


func log_event(kind: int, data: Dictionary = {}) -> void:
	data["poss"] = possession_id
	telemetry.log_event(kind, tick_index, data)


func minute() -> float:
	return clock / 60.0
