class_name SimTouch
extends RefCounted
## All ball contact (PLAN.md §3.3).
##
## There is no possession flag and the ball is never glued to a foot. Every
## action below is the same primitive -- an impulse plus a spin -- with
## different parameters and different error distributions. A bad first touch
## leaving the ball loose is a feature: 50/50 balls, deflections and scrambles
## come out of it for free.
##
## Beside it in `sim/touch/`: `SimStrikeModel`, how far a struck ball goes from
## where it was aimed, and `SimReceive`, the first touch.

# How fast a dribbled ball pulls away from the man running alongside it is
# `SimEnv.roll_decel` and nothing else, which is why there is no constant for it
# here any more.
#
# There was one, at 1.25, and it was the same physics carrying a different
# number. A carrier holding his pace *is* a stationary frame for the ball, so the
# rate the gap closes at is the rate the ball slows at -- the rolling resistance
# of the grass, which the engine already knows. Two numbers for one quantity is a
# thing that drifts, and this one had:
#
#   - The touch never opened the gap it was struck to open. `dribble` picks the
#     strike speed from the constant and the grass then does the arithmetic, so
#     at 1.25 against a real 1.6 a touch played to sit 4.5 m in front actually
#     sat 3.5 m in front -- 78% of it, and the same 78% at every size. Every term
#     the decision layer read off `ahead` was describing a touch that did not
#     happen.
#   - Pitch conditions never reached the carry at all. `roll_decel` is set by
#     grass length and wetness; a constant is set by nothing. On long grass the
#     ball was known to be slow everywhere in the engine except at the feet of
#     the man carrying it, where the same touch opened barely half the gap.
#
# Sharing the one value fixes both, and makes `SimCarryModel.carry_room` and
# `carry_travel` exact inverses of each other rather than nearly so.


## Base aim error for a dribble touch, in radians before skill, pressure and
## the rest are applied. Named because the decision layer has to ask the same
## question the execution will answer.
const DRIBBLE_AIM_BASE := 0.085

## Base aim error for a shot, in radians before skill, pressure and the rest.
##
## It was 0.28, which is five times the ground pass's 0.055 and made a shot the
## least accurate act in the game — in an engine where the same function also
## covers a clearance and a diving header. Shooting is the most rehearsed thing
## a footballer does; it belongs beside the pass, a little wider for the power.
##
## What 0.28 actually meant: an average player standing unpressured eleven
## metres out struck with a yaw sigma of about 0.35 rad, twenty degrees. One
## standard deviation put the ball 4.1 m off centre against a post at 3.66 m,
## and the 1.6 elevation weighting in `shot` made the vertical miss five metres
## against a 2.44 m bar. Measured over three seeds, twelve shots from the
## penalty spot produced two on target, against a real two-thirds.
##
## The damage was not confined to the finishing. `SimShotOptions.expected_goals` is
## calibrated against real shot data — 0.26 from the penalty spot, and it says so
## — and never reads this number, so the decision layer priced every shot as a
## footballer's while the execution layer struck it like nobody's. That is the
## whole of the gap between the engine's expected goals and its actual ones:
## summed xG ran at three times the goals scored. Two models of the same event
## disagreeing, which is the failure `docs/INVARIANTS.md` calls pricing every
## path to the same outcome.
const SHOT_AIM_BASE := 0.08
## How far ahead a dribble touch places the ball, in metres.
##
## The minimum has to clear `SimConsts.CONTROL_RANGE`, or the ball never leaves
## the dribbler's own reach: they stay a contender in `SimDuel.resolve_contacts`
## and the next touch fires the moment the cooldown expires, re-aiming the ball
## four to six times
## a second. That is not gluing in mechanism — every touch is a real impulse —
## but it is gluing in effect, and it is what makes the ball appear to swing
## round with a turning player. It also makes PLAN.md §10's Phase 1 exit
## criterion, "touches sometimes get away from them", impossible by
## construction. A touch has to be something the player then has to run onto.
const DRIBBLE_AHEAD_MIN := 1.8
const DRIBBLE_AHEAD_MAX := 4.2
## The smallest touch there is: the ball kept at the edge of his own reach.
##
## It was `CONTROL_RANGE * 1.2` -- deliberately *past* his reach, so that a touch
## is always something he has to run onto and the ball is never glued to him
## (`PLAN.md` §10). That reasoning holds; the twenty per cent did not, because a
## gap is not a distance over the grass. A ball a fifth of a metre beyond his
## reach is a ball he cannot play again until friction has brought the whole gap
## back inside, and at nine metres a second that is **seven metres of pitch**.
##
## So the engine's *smallest* forward touch was a seven-metre ball, and a striker
## bearing down on a goalkeeper had no way to keep it close: his choices were a
## knock the keeper collected or a shot from twenty-five metres, which is both of
## the things the owner watched. At the edge of his reach instead, the same man
## plays it again a third of a second later having covered three metres -- close
## control at a sprint, which is the act that was missing.
##
## It is still not glued. He has to run onto every touch; what has changed is
## that the run is a stride rather than a chase.
const DRIBBLE_AHEAD_FLOOR := SimConsts.CONTROL_RANGE
## Sidespin on a driven pass, in rad/s of yaw, scaled by technique. Zero-mean:
## one man wraps it round with the inside, the next steers it with the outside,
## and the bend is a property of the strike rather than an aim the model owes.
## Sized against the bench's sideways column, which has to stay inside `said`.
const PASS_CURL_SIGMA := 1.6
const PASS_CURL_CLAMP := 1.4
## The bend on a driven pass, in rad/s of yaw before technique scales it --
## the cross's own whip, because it is the same act of the boot. Every driven
## ball carries it as shape, signed by the foot (`pass_shape_curl`): about
## 0.2 m of bow over twenty metres, because a skimming drive is only in the
## air for half its journey. When the decision layer prices a bent lane worth
## having (`SimDecision`, the curled driven ball) the same spin is *meant*,
## and a meant bend is also a *lifted* ball (`BEND_LIFT`): the
## first cut of this mechanic set 25 rad/s on an ordinary drive and measured
## 0.18 m of bow against a defender's 0.9 m of free reach, so the bent lane
## never opened -- the spin was saturating (`MAGNUS_S_HALF`) and the ball was
## on the grass for half its journey. Clipped up at the cross's spin, the bow
## comes out near half a metre over twenty. Starting value, unturned.
const PASS_CURL := 40.0


## The bend every driven pass along `dir` carries as shape: `PASS_CURL` signed
## by the striking foot and scaled by technique. The decision layer prices the
## driven lane with the bow this gives, so the ball the model sees is the ball
## that is struck.
static func pass_shape_curl(player: SimPlayer, dir: Vector3) -> float:
	var sign: float = 1.0 if SimStrikeModel.striking_foot(player, dir) == SimAttributes.FOOT_RIGHT else -1.0
	return sign * PASS_CURL * clampf(player.attrs.technique, 0.0, 1.0)
## The outside of the boot. A trivela bends the ball the *other* way -- the way
## the striking foot cannot -- and costs control: this multiplies the aim error
## at the strike, and `SimDecision.TRIVELA_CONTROL` taxes the success it was
## priced at. Deliberately no attribute gate: technique already scales the curl
## and the two taxes price the rest. The owner's claim that the outside of the
## boot is *power* is recorded as an open question in `docs/THE_FOOTBALL.md` --
## no inside-curl pace cost exists yet for the trivela to be exempt from, so
## there is nothing to refund without asserting a direction nobody has decided.
const TRIVELA_SIGMA := 1.35
## A lofted ball carries sidespin and nothing else, and that is deliberate.
##
## Backspin was tried here, because a ball struck underneath really does come off
## the boot turning backwards. It was measured out again: backspin on a ball in
## the air is lift, and lift is hang. At a fifth of the rolling rate — 50 rad/s
## on a firmly struck ball, which is ordinary — the Magnus force very nearly
## cancels gravity and a long pass floats like a balloon. Correct, and the exact
## opposite of what a long ball needs to look like. It also stops the flight
## solver converging, since a floating flat trajectory and a proper arc can share
## a flight time.
const LOFT_BACKSPIN := false


## What striking a moving ball first-time costs in aim error, from the easiest
## first-time ball there is to the hardest.
##
## The two ends are different acts. A ball helped back the way it came -- the
## layoff -- is played with the ball's own pace: the foot is a wall angled at the
## man it returns to, and there is almost nothing to get wrong. A ball forced
## square or on, off a ball still moving across the body, is the hardest strike
## in the game. `redirect_share` says where between those a given line sits, and
## the decision layer reads the same function so the ball it prices is the ball
## that gets hit.
##
## And how hard the turn is depends on the pace being turned. A ball rolling at
## walking pace is nearly a dead ball, whatever the angle; a driven ball forced
## square is the hardest strike there is. `FIRST_TIME_HARD` is the square ball at
## `FIRST_TIME_PACE`; slower costs less, faster costs more, up to
## `FIRST_TIME_PACE_CAP` times the turn. The pace is the ball's relative to the
## man: a through ball he runs onto is coming at him slowly, however fast it
## was played.
const FIRST_TIME_EASY := 1.08
const FIRST_TIME_HARD := 1.65
## The redirect angle past which a first-time ball keeps the whole penalty, in
## radians off straight-back-where-it-came-from. About a hundred degrees: within
## the cone the incoming pace is doing the work, beyond it the foot is.
const REDIRECT_ARC := 1.75
## The pace, m/s relative to the striker, at which a turn costs what
## `FIRST_TIME_HARD` says: a firm twenty-metre pass (`SimPassModel.arrival_pace`).
const FIRST_TIME_PACE := 8.0
## The most the pace can multiply the cost of the turn by: a ball at twice
## `FIRST_TIME_PACE` or more, a driven cross or a shot to be redirected.
const FIRST_TIME_PACE_CAP := 2.0


## Kinds struck with a foot, which are the only ones a foot model applies to.
## How the boot meets the ball, for the view (`SimSnapshot.player_strike_style`):
## through it on the laces, under and up, wrapped across the body, stabbed
## under it, or swung through it anyhow. An observation only; nothing in the
## sim reads it.
enum StrikeStyle { DRIVE, LOFT, CROSS, CHIP, CLEAR }


static func strike_style(kind: int, c: Dictionary) -> int:
	if bool(c.get("chip", false)):
		return StrikeStyle.CHIP
	match kind:
		SimTelemetry.Touch.CROSS:
			return StrikeStyle.CROSS
		SimTelemetry.Touch.CLEARANCE:
			return StrikeStyle.CLEAR
		SimTelemetry.Touch.LOFTED_PASS:
			return StrikeStyle.DRIVE if bool(c.get("driven", false)) else StrikeStyle.LOFT
	return StrikeStyle.DRIVE


static func is_footed(kind: int) -> bool:
	return not is_thrown(kind) \
		and kind != SimTelemetry.Touch.HEADER \
		and kind != SimTelemetry.Touch.CHEST \
		and kind != SimTelemetry.Touch.KEEPER_CATCH \
		and kind != SimTelemetry.Touch.KEEPER_PARRY \
		and kind != SimTelemetry.Touch.DEFLECTION


## What striking the ball arriving with `ball_vel` first-time along `dir`
## multiplies aim error by; `ball_vel` is relative to the striker
## (`first_time_incoming`). The strike pays it and the decision layer prices it
## (`SimPassModel.pass_success`'s `aim_scale`, the shot's keeper read), so the
## two read one number.
static func first_time_aim(ball_vel: Vector3, dir: Vector3) -> float:
	var pace := clampf(SimConsts.horizontal_length(ball_vel) / FIRST_TIME_PACE, 0.0, FIRST_TIME_PACE_CAP)
	return FIRST_TIME_EASY + (FIRST_TIME_HARD - FIRST_TIME_EASY) * redirect_share(ball_vel, dir) * pace


## The ball as a first-time striker meets it: its velocity less his own. One
## running onto it meets a slow ball; one stepping into its path, a fast one.
static func first_time_incoming(ctx: SimContext, player: SimPlayer) -> Vector3:
	return ctx.ball.vel - player.vel


## How much of the first-time penalty a ball played along `dir` keeps, given the
## ball arriving with `ball_vel`: 0 for one eased straight back up its own line,
## 1 for one forced square or beyond. The pace is `first_time_aim`'s to charge.
static func redirect_share(ball_vel: Vector3, dir: Vector3) -> float:
	var line := SimConsts.horizontal(ball_vel)
	var d := SimConsts.horizontal(dir)
	if line.length() < 1.0 or d.length() < 1e-4:
		return 1.0
	var back: float = clampf((-line.normalized()).dot(d.normalized()), -1.0, 1.0)
	return clampf(acos(back) / REDIRECT_ARC, 0.0, 1.0)


## True if `player` can physically contact the ball this tick with `kind`.
## Height band a player can play the ball at without jumping.
static func playable_height(player: SimPlayer, ball_y: float) -> bool:
	return ball_y <= SimAerial.leap_reach(player)


# --- The primitive ----------------------------------------------------------


## How much of the beat the flight of an incoming ball can pay for. It used to
## pay all of it -- any ordinary flight banked the whole `PREPARE_SECONDS`, so
## the moment a receiver's controlled touch landed he was fully set to strike,
## and the reception was touch-pass with nothing between. The flight buys the
## scan; it cannot buy the body over the next ball, and that half starts at his
## first touch. Below `PREPARE_SECONDS` on purpose: every reception now carries
## a short visible beat -- touch, set, play -- which is the composed look the
## owner asked for (2026-08-25) in place of the machine-gun release. Above
## `SET_STRIKE_FLOOR`, also on purpose: a first-time strike at the end of a
## flight is a different act and keeps its full readiness through the other
## branch of `readiness`.
const FLIGHT_PREP_CAP := 0.1


## Applies an impulse and a spin, stamps provenance, and logs the touch. Every
## action funnels through here.
static func apply(ctx: SimContext, player: SimPlayer, kind: int, vel: Vector3, spin: Vector3, target_id: int = -1, extra: Dictionary = {}) -> void:
	var before := ctx.ball.pos
	player.anim_touch_kind = kind
	player.anim_touch_tick = ctx.tick_index
	player.anim_touch_pos = before
	player.anim_touch_in = ctx.ball.vel
	player.anim_touch_out = vel
	# The pass has arrived. Read here, before the ball's own memory below is
	# overwritten, because "it came straight from the passer" is the whole test:
	# the man it was played to is touching it and nobody has touched it since it
	# left. A deflection, an interception or a scramble fails that and leaves the
	# arrival unstamped, so a ball won back three seconds later is not a one-two.
	if player.id == ctx.last_pass_to and ctx.ball.last_touch_player == ctx.last_pass_from \
			and ctx.last_pass_arrival_tick < ctx.last_pass_tick:
		ctx.last_pass_arrival_tick = ctx.tick_index
		if not SimOffBall.loose_touch(kind):
			SimPatterns.note_overlap_arrival(ctx, player)
	# The first touch of a spell starts his orientation clock, and the flight he
	# watched before it counts toward it. Read before the ball's memory is
	# overwritten; `SimDecision.readiness` is the consumer.
	if ctx.ball.last_touch_player != player.id:
		player.spell_start_tick = ctx.tick_index
		player.spell_prep_seconds = 0.0
		if ctx.ball.last_touch_tick >= 0:
			# Capped: the flight pays for the scan, not for the body over the
			# next strike. See `FLIGHT_PREP_CAP`.
			player.spell_prep_seconds = minf(
				float(ctx.tick_index - ctx.ball.last_touch_tick) * SimConsts.DT,
				FLIGHT_PREP_CAP)
	# Counted before the launch, because it is a fact about the man striking it.
	if is_footed(kind):
		var line := SimConsts.horizontal(vel)
		player.anim_sidefoot = kind in [SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.THROUGH_BALL]
		player.anim_strike_style = strike_style(kind, player.strike_act.get("c", {}))
		# The strike's tick and the wind-up he swung before it, for the view's
		# kick phase and the keeper. `SimExecution.fire` leaves `strike_act` set
		# through the strike so the swing can be read here; an instant strike
		# has none.
		player.struck_tick = ctx.tick_index
		player.anim_contact = ctx.ball.pos
		player.anim_strike_line = line.normalized()
		if player.strike_at < 0:
			player.anim_plant_tick = -1
		player.struck_windup = 0.0
		if player.strike_at >= 0:
			player.struck_windup = float(player.strike_act.get("seconds", 0.0)) * (1.0 - player.rushed)
		ctx.tallies.touch.foot_strikes += 1
		ctx.tallies.touch.foot_cost_sum += SimStrikeModel.foot_cost(player, line)
		ctx.tallies.touch.foot_across_sum += absf(SimStrikeModel.lateral_of(player, line))
		player.anim_foot = SimStrikeModel.striking_foot(player, line)
		if player.anim_foot != player.attrs.foot:
			ctx.tallies.touch.foot_off_foot += 1
	ctx.ball.launch(vel, spin)
	ctx.ball.last_touch_player = player.id
	ctx.ball.last_touch_team = player.team
	ctx.ball.last_touch_tick = ctx.tick_index
	ctx.ball.last_touch_kind = kind
	ctx.ball.last_touch_pos = before
	ctx.ball.intended_target = target_id
	player.touch_cooldown = player.touch_cooldown_length()
	player.touches += 1
	player.spend_action(1.0 if kind == SimTelemetry.Touch.DRIBBLE else 2.0)
	# A throw-in's pose is already half over by the time the ball leaves -- the
	# wind-up ran while he stood there holding it -- so it needs longer on the
	# clock than a kick or the follow-through is cut off at the release.
	# The other two that outlast their own contact. A header is a man in the air
	# and he is still coming down; a chest is a ball still dropping to his feet.
	# Cut to two tenths, both of them snap back to a run mid-act -- which for the
	# header is a figure that rises off the grass and is put back on it before it
	# has landed, and no viewer reads that as a leap.
	# A tackle too: a lunge or a slide is a shape held, not a follow-through.
	var thrown: bool = kind == SimTelemetry.Touch.THROW_IN or kind == SimTelemetry.Touch.KEEPER_THROW
	var slow: bool = thrown or kind == SimTelemetry.Touch.CHEST \
		or kind == SimTelemetry.Touch.HEADER or kind == SimTelemetry.Touch.TACKLE \
		or kind == SimTelemetry.Touch.BLOCK
	var anim := _anim_for(player, kind, vel.length(), before.y)
	if anim >= 0:
		var hold := 0.2
		if slow:
			hold = 0.45
		elif kind == SimTelemetry.Touch.FIRST_TOUCH:
			# A cushion is the foot set down, not a follow-through.
			hold = 0.35
		elif anim == SimConsts.Anim.KICK_LIGHT or anim == SimConsts.Anim.KICK_HARD:
			# The follow-through is the view's whole span (`ANIM_SECONDS`) and
			# it fades into the run on over the end of it; cut at two tenths
			# the leg was still up when the gait took over.
			hold = 0.4
		player.play_anim(anim, hold)

	var data := {
		"p": player.id,
		"team": player.team,
		"kind": kind,
		"from": before,
		# Where the player was standing when they made contact. Without it the
		# log cannot answer how far away a player was when they played the ball,
		# which is the only way to tell a plausible touch from a magnetic one.
		"at": player.pos,
		"vel": vel,
		"spin": spin,
		"press": ctx.pressure_on(player),
		# What the carrier was being asked to deal with when he chose this. The
		# only way to answer "does he still stay in the challenge every time" is
		# to bucket his touches by how imminent the challenge was, and pressure
		# cannot stand in for it -- it rates the man on his back at nearly zero.
		"chal": ctx.challenge_on(player),
	}
	if target_id >= 0:
		data["target"] = target_id
	if player.rushed > 0.0:
		data["rushed"] = player.rushed
	for key in extra:
		data[key] = extra[key]
	ctx.log_event(SimTelemetry.Ev.TOUCH, data)


## Above this pace a tackle is a slide; below it the man is standing and lunges.
## The sim does not model the difference, so the view is told by the speed he
## arrived at: a jog is a stretch of the leg, a run is a body on the grass.
const SLIDE_SPEED := 4.5
## A ball struck above this off the grass is a volley: the leg comes up to it.
const VOLLEY_HEIGHT := 0.45


## The pose for a touch, or -1 to leave the one already playing. `height` is
## the ball's when it was struck.
static func _anim_for(player: SimPlayer, kind: int, speed: float, height: float) -> int:
	match kind:
		SimTelemetry.Touch.HEADER:
			return SimConsts.Anim.HEADER
		SimTelemetry.Touch.CHEST:
			return SimConsts.Anim.CHEST
		SimTelemetry.Touch.FIRST_TOUCH:
			return SimConsts.Anim.TRAP
		SimTelemetry.Touch.TACKLE:
			return SimConsts.Anim.SLIDE if player.speed() > SLIDE_SPEED else SimConsts.Anim.TACKLE
		SimTelemetry.Touch.KEEPER_CATCH:
			return SimConsts.Anim.KEEPER_CATCH
		SimTelemetry.Touch.BLOCK:
			# A ball struck at him that he got in the way of: a body turned
			# from it, not a kick.
			return SimConsts.Anim.BLOCK
		SimTelemetry.Touch.DEFLECTION:
			# Nobody played it: the ball met a body, and the body does what it
			# was doing.
			return -1
		SimTelemetry.Touch.KEEPER_PARRY:
			# He is mid-dive: `SimKeeper` played it before the ball reached him,
			# and a pose named here would cut it off in the air.
			return -1
		SimTelemetry.Touch.THROW_IN, SimTelemetry.Touch.KEEPER_THROW:
			# The wind-up is already running -- `SimSetPiece.update` starts it when
			# the thrower picks the ball up -- and naming the same anim again here
			# leaves its phase alone, so the release lands in the middle of the
			# arc rather than restarting it.
			return SimConsts.Anim.THROW
		_:
			if height > VOLLEY_HEIGHT and kind != SimTelemetry.Touch.DRIBBLE:
				return SimConsts.Anim.VOLLEY
			return SimConsts.Anim.KICK_HARD if speed > 14.0 else SimConsts.Anim.KICK_LIGHT


# --- The planted foot -------------------------------------------------------


## How long the wind-up before a strike is, in seconds, by act and power
## (`docs/THE_FOOTBALL.md` 53). A plant and a leg drawn back: about half a
## second for a long ball or a hard shot, a sixth for a ball rolled to feet.
## None for a first-time strike -- its backlift was the flight he watched,
## and `SimDecision.readiness` already counts it. The price
## (`SimPassOptions.add_passes`, `expected_goals`) and the act
## (`SimExecution.wind_up`) read this one function.
const WINDUP_ROLLED := 0.15
const WINDUP_DRIVEN := 0.3
const WINDUP_LONG := 0.45
const WINDUP_SHOT_SOFT := 0.25
const WINDUP_SHOT_HARD := 0.45
## A ground pass is rolled under this and driven beyond twice it.
const WINDUP_GROUND_FROM := 8.0
const WINDUP_GROUND_TO := 32.0
## A lofted ball is a clip under this and a long ball beyond it.
const WINDUP_AIR_FROM := 15.0
const WINDUP_AIR_TO := 45.0


## `power` is the shot's 0..1, or 1.0 for a driven ground pass and 0 otherwise.
static func windup_for(kind: int, distance: float, power: float, first_time: bool) -> float:
	if first_time:
		return 0.0
	return _windup_raw(kind, distance, power)


static func _windup_raw(kind: int, distance: float, power: float) -> float:
	match kind:
		SimTelemetry.Touch.SHOT:
			return lerpf(WINDUP_SHOT_SOFT, WINDUP_SHOT_HARD, clampf(power, 0.0, 1.0))
		SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.CROSS:
			return lerpf(WINDUP_DRIVEN, WINDUP_LONG,
				clampf((distance - WINDUP_AIR_FROM) / (WINDUP_AIR_TO - WINDUP_AIR_FROM), 0.0, 1.0))
		SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.THROUGH_BALL:
			var hard: float = maxf(clampf((distance - WINDUP_GROUND_FROM)
				/ (WINDUP_GROUND_TO - WINDUP_GROUND_FROM), 0.0, 1.0), clampf(power, 0.0, 1.0))
			return lerpf(WINDUP_ROLLED, WINDUP_DRIVEN, hard)
	return 0.0


## The kick the wind-up is posed as, chosen before the ball's speed is known:
## the same split `_anim_for` makes after it, read off the act instead.
static func windup_anim(kind: int, distance: float, power: float) -> int:
	match kind:
		SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.THROUGH_BALL:
			return SimConsts.Anim.KICK_HARD if distance > 18.0 or power > 0.5 else SimConsts.Anim.KICK_LIGHT
	return SimConsts.Anim.KICK_HARD


# --- Actions ----------------------------------------------------------------


## Pushes the ball ahead, matched to stride. `space` is 0..1: how much clear
## room the dribbler has, which decides how big a touch they take.
##
## `push` overrides that distance outright, for the one touch that is not a
## carry: the knock past a challenger that turns the situation into a foot race.
## It is deliberately allowed past DRIBBLE_AHEAD_MAX -- the whole point of it is
## that the ball goes further than the man on your back can reach -- and it does
## not shrink under pressure, because it is chosen *because of* the pressure.
## The pressure shrink here survived an attempt to replace it with something
## better, and the attempt is worth recording because it is the obvious one. A
## scalar of how pressed a man is cannot tell the direction he is turning away
## from his marker into from the one he is knocking it into, so the replacement
## asked the question properly, in the decision layer where the direction is
## known: the touch puts the ball on a spot `s` in front of him, so try the sizes
## from the top and take the largest he beats every opponent to.
##
## It changed nothing. Measured on two seeds at ten minutes, the mean carry under
## challenge moved 2.09 m to 1.98 m on one and 1.96 m to 2.17 m on the other,
## against interceptions and balls out of play flat -- noise, twice. The reason
## is selection: a direction with a defender standing in it is a direction the
## softmax was never going to pick, because `_escape_value` and `control_at` have
## already priced him, so the race test only ever pruned touches nobody was going
## to play. The blunt instrument keeps working because it is measuring something
## the sharp one was not -- not whether this touch beats that man, but that a man
## with company does not let the ball leave his feet at all.
##
## `away` is which way this touch is played relative to the man closing on the
## carrier: 1 straight away from him, 0 across him, -1 into him, and 0 when
## nobody is challenging. It changes nothing about the touch and is carried only
## so the log can tell turning away from a challenger apart from taking another
## touch into him -- from outside, the two are the same event.
## `settle` is the frame `ahead` is measured in, and it is the difference between
## a carry and a hold. A carry is struck to sit `ahead` metres in front of a man
## who *keeps running*, so his own pace goes into the strike and the ball's
## journey over the grass is two or three times `ahead` -- which is right, and is
## what `carry_room` and `carry_travel` price. A settling touch is the same
## distance measured against the pitch: the ball ends up `ahead` metres from
## where it was struck, whoever struck it and however fast he was going.
##
## Without this a hold was the one and the other at once. `SimHoldOptions.add_hold`
## reads its gain and its loss at the player's own position -- a pitch-frame
## claim, "the ball stays here" -- and the touch was then struck at his own speed
## plus the 2.3 m/s that opens a metre of daylight. Measured on seed 2 at
## 1.0 v 1.0, that closes a loop: the man is chase-primary for his own touch, so
## he runs to catch a ball he struck harder than he meant to, arrives quicker,
## and strikes the next one harder still. Four holds in a row took #7 from 1.1 to
## 7.6 m/s without a single decision to run anywhere, and the last "settling
## touch" left his foot at 10.7 m/s and ran eleven metres into nobody.
## How far in front of himself this touch puts the ball, in metres of relative
## gap. Split out of `dribble` so it can be asked *before* the touch is played.
##
## The debug overlay needs it to say where the carrier expects to meet the ball
## again, and working that out from a copy of these four lines is how the drawn
## number and the played touch drift apart -- the failure `first_touch_drift`
## exists to prevent on the other primitive. One function, asked by both.
static func dribble_ahead(ctx: SimContext, player: SimPlayer, space: float, push: float = 0.0, max_ahead: float = INF) -> float:
	var press := ctx.pressure_on(player)
	var ahead: float = lerpf(DRIBBLE_AHEAD_MIN, DRIBBLE_AHEAD_MAX, clampf(space, 0.0, 1.0))
	ahead = maxf(ahead * clampf(1.0 - 0.28 * press, 0.45, 1.0), DRIBBLE_AHEAD_FLOOR)
	if push > 0.0:
		ahead = push
	# The decision layer scored this touch on the room it found for it, and a
	# touch played bigger than the one that was scored is the engine lying to
	# itself about its own option.
	return minf(ahead, max_ahead)


## How much of `ahead` this touch still has to open up.
##
## `ahead` is where the touch leaves the ball *relative to him* -- that is what
## `dribble_ahead` documents, what the debug overlay draws as the place he will
## meet it again, and what `SimDecision` prices the carry on. The strike below
## was sizing itself to open a further `ahead` on top of wherever the ball
## already was, and a carrier's ball is never at his feet: it lies most of a
## metre in front of him, because that is where his last touch put it.
##
## So a man asking for the ball 1.7 m in front of him got it 2.6 m in front,
## struck at 9.0 m/s while he ran at 5.3, and it stayed outside his 0.9 m reach
## for **1.15 seconds and nine metres of pitch** with his cooldown reading zero
## the whole way -- ready to play it and unable to reach it. The owner's words
## watching `1v1-clear` trials 4 and 7: *a carry forward becomes much longer than
## the player intended*.
##
## Zero when the ball is already further ahead than he wants it. There is nothing
## to open then, and the touch is the gentlest one he has.
##
## A settling touch is not in this frame at all -- `settle` measures against the
## grass -- so it does not ask.
static func dribble_opening(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float) -> float:
	var d := SimConsts.horizontal(dir)
	if d.length_squared() < 1e-6:
		return maxf(ahead, 0.0)
	var gap := SimConsts.horizontal(ctx.ball.ground_pos() - player.pos).dot(d.normalized())
	return clampf(ahead - maxf(gap, 0.0), 0.0, maxf(ahead, 0.0))


## The pace over his own `along` a knock is struck at to open `opening` metres
## on a man who holds `along` beside it, before the ball has slowed back to
## his pace; for a man standing, to stop `opening` on. Read off the ball as it
## rolls (`SimBallistics.roll_curve`): the air takes more of a knock struck
## from a sprint than of one from a walk, so the same gap wants more on it.
## The one place the strike and every model of it (`SimCarryModel`,
## `SimCarryOptions.met_at_touch`) get the number from.
static func knock_delta(ctx: SimContext, opening: float, along: float) -> float:
	if not SimBall.ground_drag:
		return sqrt(2.0 * maxf(ctx.env.roll_decel, 0.1) * opening)
	return SimBallistics.roll_curve(ctx.env).launch_for_gap(opening, along) - along


static func dribble(ctx: SimContext, player: SimPlayer, dir: Vector3, space: float, push: float = 0.0, away: float = 0.0, max_ahead: float = INF, settle: bool = false) -> void:
	var d := SimConsts.horizontal(dir)
	if d.length_squared() < 1e-6:
		d = player.heading_dir()
	d = d.normalized()
	var ahead := dribble_ahead(ctx, player, space, push, max_ahead)
	# The body goes where the ball is pushed.
	player.look_target = player.pos + d * 4.0
	# Relative speed that puts the ball `ahead` metres in front before friction
	# hands it back to the runner -- and, for a settling touch, the whole of the
	# strike, because there the runner is not going anywhere with it.
	# Only the part of `ahead` the ball has not already got. See
	# `dribble_opening`; a settling touch is measured against the grass and is
	# the whole strike either way.
	var opening: float = ahead if settle else dribble_opening(ctx, player, d, ahead)
	var along: float = 0.0 if settle else maxf(player.vel.dot(d), 0.0)
	var delta := knock_delta(ctx, opening, along)

	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.dribbling, ahead, DRIBBLE_AIM_BASE, d)
	# The weight error belongs to the part of the strike he is choosing, and for
	# a carry that is `delta` alone.
	#
	# `SimStrikeModel.perturb` scales the whole velocity, which everywhere else is the right
	# thing: a pass, a shot and a clearance are struck from nothing, so all of
	# the speed is his. A carry is not -- most of the ball's speed is the
	# momentum it already shares with a running man, and that is in the ball
	# whether he strikes it well or badly. Scaling it made the mis-hit bigger
	# than the intent: at 8.8 m/s the gap he wants is worth **0.93 m/s** of
	# relative speed and a twenty per cent error on the total is **1.95**, so the
	# size of a carry was decided by the draw and not by the decision. The ball
	# then ran metres past where he meant it to be -- `1v1-clear` trials 4 and 7,
	# and the owner's words: *a carry forward becomes much longer than the player
	# intended*.
	var weight: float = clampf(1.0 + ctx.rng.gauss_clamped(
		0.0, SimStrikeModel.weight_sigma(player, player.attrs.dribbling) * 1.25, 2.5), 0.3, 2.0)
	var struck: float = clampf(along + delta * weight, 1.2, 16.0)
	var vel := (d * struck).rotated(Vector3.UP, ctx.rng.gauss_clamped(0.0, sigma, 2.8))
	vel.y = 0.0
	# Slight topspin so the touch runs on rather than sitting up. Positive
	# up-cross-direction is topspin; negative is backspin.
	var spin := Vector3.UP.cross(vel.normalized()) * (vel.length() / SimConsts.BALL_RADIUS * 1.15)
	apply(ctx, player, SimTelemetry.Touch.DRIBBLE, vel, spin, -1, {"ahead": ahead, "away": away})


## How long the foot stays on the ball. A touch cooldown is 0.17 to 0.27 s, so a
## man holding it repeatedly renews this before it lapses and the shape reads as
## one continuous act rather than a stutter of them.
const HOLD_ANIM_SECONDS := 0.35


## A settling touch: the ball comes to rest `ahead` metres away *on the pitch*,
## whatever pace the man playing it is going. `dribble`'s `settle` says why that
## is a different act from a carry rather than a smaller one.
##
## It is still a `dribble` touch in the log, which `docs/INVARIANTS.md` warns about
## and nothing here changes: a hold is an action, not a touch kind.
##
## The anim is named here rather than in `_anim_for`, and for the same reason:
## `apply` picks a pose from the touch *kind*, and a settling touch and a carry
## share one. A carry is struck, so `apply` gives it a kick; a hold is a foot
## laid on the ball, and looks nothing like one. Naming it after the touch
## overwrites the kick `apply` just played, which is a tick old and has not been
## drawn. Longer on the clock than a kick because the pose is a held shape rather
## than a follow-through -- see `ANIM_SECONDS` in `presentation/match_view_3d.gd`,
## which times the arc itself.
static func settle(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float) -> void:
	dribble(ctx, player, dir, 0.0, 0.0, 0.0, ahead, true)
	player.play_anim(SimConsts.Anim.HOLD, HOLD_ANIM_SECONDS)


## How far a footballer can play the ball with his body behind it: along the
## grass, and through the air. These are what `strike_scale` is a fraction of.
##
## Each is the longest ball `SimDecision` offers of its kind -- the through
## ball's 38 m (`SimDecision.MAX_GROUND_PASS` and six) and the lofted pass's
## 55 (`SimPassOptions.MAX_LOFTED_PASS`) -- so the act reaches what its option
## was gated on, at every angle of the body: both read `strike_range`, and
## the clamp bites only on a body that has turned since or a lead past the man.
const GROUND_RANGE := 38.0
const AIR_RANGE := 55.0
## Experiment switch: the act reaches as far as its option was offered. Off,
## the act's ranges were 34 and 48 m under options gated on 38 and 55, so a
## ball over seven eighths of what the decision thought his body could reach
## was priced where it was asked and struck short of it: in the flank drill
## the lofted balls asked over 48 m came down a mean 16 m short, and 11 with
## it (what is left is the strike's own error, most of them met first time).
static func ground_range() -> float:
	return GROUND_RANGE


static func air_range() -> float:
	return AIR_RANGE


## Whether this kind leaves the hands rather than the boot. A throw is made with
## the body squared to wherever it is going, so nothing about the feet's facing
## applies to it.
static func is_thrown(kind: int) -> bool:
	return kind == SimTelemetry.Touch.THROW_IN or kind == SimTelemetry.Touch.KEEPER_THROW


## Ground pass toward a point, arriving at roughly `arrive_pace` m/s.
## `first_time` is a ball struck while it is still moving, priced by how far it
## has to be redirected -- see `FIRST_TIME_EASY`.
static func ground_pass(ctx: SimContext, player: SimPlayer, target: Vector3, arrive_pace: float, target_id: int, kind: int = SimTelemetry.Touch.GROUND_PASS, expected_value: float = 0.0, first_time: bool = false, curl_mean: float = NAN, trivela: bool = false) -> void:
	if not is_thrown(kind):
		target = SimStrikeModel.clamp_to_reach(player, ctx.ball.pos, target, ground_range())
	var delta := SimConsts.horizontal(target - ctx.ball.pos)
	var distance: float = maxf(delta.length(), 0.6)
	var dir := delta / distance
	# The whole shape of the strike — speed, skim and the backspin that matches —
	# comes from one place, `SimBallistics.ground_launch`, so the ball that is
	# solved is the ball that is struck. A throw is always rolled out flat.
	var speed: float
	var drive := 0.0
	var curl := 0.0
	var lift := 0.0
	var launch_yaw := 0.0
	if is_thrown(kind):
		speed = ctx.ballistics.ground_pass_speed(distance, arrive_pace, ctx.env)
	else:
		# The curl on a driven ball, drawn *before* the solve so the launch is
		# solved with the spin in hand and comes back with the yaw that answers
		# it -- the ball bends and still arrives. Every driven ball carries the
		# bend its foot gives it (`curl_for`'s sign: the inside of the right boot
		# turns it left), at `PASS_CURL` and scaled by technique, as *shape*;
		# it was zero-mean noise until the solver could put a signed bend back
		# on its target, and now nothing keeps it so. A *meant* bend replaces
		# the shape with `curl_mean` -- the decision's signed, technique-scaled
		# whip, flipped for the trivela -- and lifts the ball so the same spin
		# has the air to work in. The noise is scaled here and the mean is not:
		# one charge, not two. The draw happens whether or not a bend was
		# meant, so the stream reads the same either way. Whether the ball is
		# driven is read off the closed-form speed, the same test
		# `ground_launch` opens with, so the draw happens exactly when the
		# solver can use it.
		if SimBallistics.drive_loft(
				ctx.ballistics.ground_pass_speed(distance, arrive_pace, ctx.env)) > 0.0:
			curl = ctx.rng.gauss_clamped(0.0, PASS_CURL_SIGMA, PASS_CURL_CLAMP) \
				* player.attrs.technique
			if is_nan(curl_mean):
				curl += pass_shape_curl(player, dir)
			else:
				curl += curl_mean
				# A meant bend is a lifted ball -- see `BEND_LIFT`.
				lift = SimBallistics.BEND_LIFT
		var launch := ctx.ballistics.ground_launch(distance, arrive_pace, ctx.env, curl, lift)
		speed = launch["speed"]
		launch_yaw = launch["yaw"]

	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.passing, distance, SimStrikeModel.GROUND_AIM_BASE, dir)
	if trivela:
		sigma *= TRIVELA_SIGMA
	# Struck first-time, the error grows with how far the moving ball has to be
	# redirected. Read off the ball as it arrives, before `apply` replaces it.
	if first_time:
		var incoming := first_time_incoming(ctx, player)
		sigma *= first_time_aim(incoming, dir)
		ctx.tallies.touch.ft_played += 1
		if redirect_share(incoming, dir) < 0.45:
			ctx.tallies.touch.ft_layoff += 1
	# The launch leaves the boot along the solved yaw -- off the line of the
	# aim, so the bend brings it back on -- while the aim error above was read
	# off the line he *means*, which is the ball he is charged for.
	var vel := SimStrikeModel.perturb(ctx, dir.rotated(Vector3.UP, launch_yaw) * speed, sigma,
		SimStrikeModel.weight_sigma(player, player.attrs.passing), 0.0)
	vel.y = 0.0
	# No harder than his leg sends it (`SimStrikeModel`, *The leg on the ball*).
	if not is_thrown(kind):
		vel = SimStrikeModel.struck(player, ctx.ball.vel, vel)
	# The skim and the backspin are re-read off the *perturbed* speed, so an
	# overhit ball is driven a little harder and flatter, the way it came off
	# the boot, rather than wearing the intended strike's shape.
	if not is_thrown(kind):
		drive = SimBallistics.drive_loft(vel.length())
		if drive > 0.0:
			ctx.tallies.touch.driven_played += 1
	vel.y = drive + lift
	var roll_rate := SimConsts.horizontal_length(vel) / SimConsts.BALL_RADIUS
	var spin := -Vector3.UP.cross(SimConsts.horizontal(vel).normalized()) \
		* (roll_rate * SimBallistics.drive_backspin(drive)) + Vector3.UP * curl

	apply(ctx, player, kind, vel, spin, target_id, {"dist": distance, "ft": first_time})
	player.anim_sidefoot = player.anim_sidefoot and not trivela
	_log_pass_attempt(ctx, player, kind, target, target_id, expected_value, distance, vel.length())


## What share of a lofted pass's distance the ball covers *after* touchdown.
##
## The flight the solver lands wherever it is asked — verified to inside 2% —
## but it arrives with twelve to fifteen metres a second of horizontal pace and
## no backspin (backspin floats; see `LOFT_BACKSPIN`), so it skips on in hops
## for about two-fifths of the distance it flew. Measured on the bench with the
## noise off: +8.3, +12.3 and +16.2 m of deterministic run-on at 20, 30 and
## 40 m, a constant share. The owner watched it: "lofted balls go way too far."
##
## So the lofted pass is aimed to *finish* at the target rather than to land on
## it: touchdown is pulled short by this share, the hops carry the rest, and
## the man it was played to meets a ball that has sat down — which is also what
## `docs/THE_FOOTBALL.md` 23 asks of the ball over the top. A cross is exempt: it is
## attacked in the air at the point it drops, so it keeps landing on its aim.
const LOFT_RUNON_SHARE := 0.28
## Experiment switch: a lofted pass of `LOFT_ONTO_FROM` or more can be
## flighted onto its man -- hung for its whole distance and brought down on
## its aim, as a cross is -- when the decision asks for it (`onto`: each long
## ball takes the flight its own price prefers, `SimPassOptions.add_passes`).
## The ball that touches down short and runs on is a low one: asked for 40 m
## it peaks at 4.6 m and comes down at 29 m (`tools/_loft_bench.gd`), under
## the head of any man of theirs between, so a switch to a free man on the
## far side read 0.02 through its flight and was never played
## (`tools/_flank_drill.gd`, `docs/PLAN_MATCH.md` gap 1). On, the `switch`
## scenario's diagonal reaches the far side 19 of 60 (was 4), the far ball
## forced in the flank drill gets out 39% (was 23%), and in matches
## (`branch`, 296 pairs) the side on the ball loses it 0.446 against 0.493;
## scenario checks unmoved. On since 2026-12-06; false is the engine before
## The shortest ball flighted onto its man. Under it the run-on is a few
## metres and the ball that sits down for him is the right one.
const LOFT_ONTO_FROM := 30.0


## Where a lofted pass aimed at `aim` first touches down: short of it by the
## run-on, or on it when it is flighted onto its man. The strike and its
## price read this and `loft_hang`, one geometry for both.
static func loft_down(from: Vector3, aim: Vector3, onto: bool) -> Vector3:
	if onto:
		return aim
	var whole := SimConsts.horizontal(aim - from)
	return from + whole * (1.0 - LOFT_RUNON_SHARE)


## The flight a lofted pass of `distance` to its aim is asked for, to where
## it touches down.
static func loft_hang(distance: float, onto: bool) -> float:
	if onto:
		return SimStrikeModel.onto_flight(distance)
	return SimStrikeModel.lofted_flight(distance * (1.0 - LOFT_RUNON_SHARE))


## How much harder a ball in the air is to weight than one on the floor, and how
## much of the aim error goes into the launch angle rather than across it. Both
## were literals inside the two strikes; they are read by the model now, so they
## cannot drift from it.
const LOFT_WEIGHT_SCALE := 1.15


## The bend a taker can put on a lofted ball from `from` to `aim` without its
## arc leaving the pitch: `curl`, or as much of it as the line allows. A solved
## bent ball leaves the boot out to one side and bends back onto its aim
## (`SimBallistics.curl_bow`), so one struck from beside a line -- a corner, a
## cross from the byline -- can be over it in the first few metres and out
## before it swings back. A footballer whips it only as much as the line lets
## him: halved until the flight stays in, and none at all when even a quarter
## would not. The flight itself is integrated, not the closed form: the ball is
## fastest off the boot, so the early swing -- the one that goes out -- is
## larger than the symmetric bow says. Once a strike, never in the decision loop.
## `miss`, radians: the flight has to stay in struck that far off either way
## too (one sigma of his aim error).
static func in_play_curl(ctx: SimContext, from: Vector3, aim: Vector3, flight_time: float, curl: float,
		miss := 0.0) -> float:
	if curl == 0.0 or flight_time <= 0.0:
		return curl
	for share: float in [1.0, 0.5, 0.25]:
		var spin := Vector3.UP * (curl * share)
		if _stays_in(ctx, from, aim, flight_time, spin, 0.0) and (miss <= 0.0
				or (_stays_in(ctx, from, aim, flight_time, spin, miss)
				and _stays_in(ctx, from, aim, flight_time, spin, -miss))):
			return curl * share
	return 0.0


## Whether a lofted ball from `from` solved onto `aim` with `spin`, struck
## `yaw` radians off, is still over the pitch all its flight.
static func _stays_in(ctx: SimContext, from: Vector3, aim: Vector3, flight_time: float, spin: Vector3,
		yaw: float) -> bool:
	_in_play_scratch.reset(from)
	var vel := ctx.ballistics.solve_lofted(from, aim, flight_time, ctx.env, spin)
	_in_play_scratch.launch(vel if yaw == 0.0 else vel.rotated(Vector3.UP, yaw), spin)
	for i in int(ceil(flight_time / SimConsts.DT)):
		_in_play_scratch.integrate(SimConsts.DT, ctx.env)
		if not ctx.pitch.in_bounds(_in_play_scratch.pos):
			return false
	return true


static var _in_play_scratch := SimBall.new()


## Experiment switch: a throw-in is thrown, not kicked. It borrowed the lofted
## pass whole: the aim error charged the thrower for his hips being off the
## line and for his weaker foot (0.09 against 0.16 rad by which touchline he
## stood on), the launch was held to a kick's upward 1 m/s, and
## `SimSetPiece.throw_flight` hurried it there in 0.45 to 1.25 s -- a 16 m
## throw left the hands flat at 16 to 19 m/s. On, the body penalties are not
## charged (`is_thrown` already says so of the reach), the ball leaves the
## hands at whatever angle the lob needs, the flight is a lob's, and the aim
## and weight errors are `THROW_HANDS` of a lofted kick's. False is the kick.
static var throw_from_hands := true

## The share of a lofted kick's aim and weight error a throw carries: two
## hands on the ball and no boot for it to come off wrong. A number by
## judgement, not measured; at 1.0 the worst passer threw a ball for a man
## eleven metres away half as hard again as he meant.
const THROW_HANDS := 0.5


## How much longer a lofted ball is hung, and how many times, where the
## ball as solved asks more than his leg has (`SimStrikeModel.boot_speed`).
const LOFT_HANG_STEP := 1.05
const LOFT_HANG_TRIES := 5


## Lofted pass or cross. `curl` is sidespin in rad/s, signed.
static func lofted_pass(ctx: SimContext, player: SimPlayer, target: Vector3, flight_time: float, target_id: int, kind: int = SimTelemetry.Touch.LOFTED_PASS, curl: float = 0.0, expected_value: float = 0.0, first_time: bool = false, onto: bool = false) -> void:
	var aim := target
	if not is_thrown(kind):
		aim = SimStrikeModel.clamp_to_reach(player, ctx.ball.pos, aim, air_range())
	aim.y = maxf(aim.y, SimConsts.BALL_RADIUS)
	# The touchdown is short of the aim and the run-on covers the rest; see
	# `LOFT_RUNON_SHARE`. The flight time shortens with the flight.
	var hung := kind == SimTelemetry.Touch.LOFTED_PASS and onto
	if hung:
		# Flighted onto its man: down on the aim, hung for the whole way.
		flight_time = loft_hang(SimConsts.horizontal_length(aim - ctx.ball.pos), true)
	elif kind == SimTelemetry.Touch.LOFTED_PASS:
		var whole := SimConsts.horizontal(aim - ctx.ball.pos)
		aim = ctx.ball.pos + whole * (1.0 - LOFT_RUNON_SHARE)
		aim.y = maxf(target.y, SimConsts.BALL_RADIUS)
		flight_time = SimStrikeModel.lofted_flight(SimConsts.horizontal_length(whole) * (1.0 - LOFT_RUNON_SHARE))
	elif kind == SimTelemetry.Touch.CROSS:
		# Arrive on the head, not on the grass. See `CROSS_ARRIVE`.
		aim.y = maxf(aim.y, SimStrikeModel.CROSS_ARRIVE)
	var skill: float = player.attrs.crossing if kind == SimTelemetry.Touch.CROSS else player.attrs.passing
	var to := SimConsts.horizontal(aim - ctx.ball.pos)
	# No flatter than his leg can strike it (`SimStrikeModel.strikable_flight`):
	# past the furthest his pace carries, the ball that carries furthest,
	# which comes down short.
	var kicked: bool = not is_thrown(kind)
	if kicked:
		var rise := aim.y - ctx.ball.pos.y
		var floor_flight := SimStrikeModel.strikable_flight(player, to.length(), flight_time, rise)
		flight_time = floor_flight if is_finite(floor_flight) else maxf(flight_time,
			SimBallistics.loft_range_flight(SimStrikeModel.top_pace(player), rise))
	# Out of the hands: no hips to be off the line of and no foot to be on.
	var hands: bool = throw_from_hands and kind == SimTelemetry.Touch.THROW_IN
	var miss := SimStrikeModel.aim_sigma(ctx, player, skill, to.length(), SimStrikeModel.AIR_AIM_BASE,
		Vector3.ZERO if hands else to) * (THROW_HANDS if hands else 1.0)
	if first_time:
		miss *= first_time_aim(first_time_incoming(ctx, player), to)
	curl = in_play_curl(ctx, ctx.ball.pos, aim, flight_time, curl, miss)
	var spin := Vector3.UP * curl
	var vel := ctx.ballistics.solve_lofted(ctx.ball.pos, aim, flight_time, ctx.env, spin)
	if kicked:
		# The flight table is flown without spin and read between its rows:
		# where the ball as solved still asks a little more than his leg has,
		# it is hung a little longer.
		for i in LOFT_HANG_TRIES:
			if SimStrikeModel.boot_speed_for(ctx.ball.vel, vel, player.vel) <= SimStrikeModel.boot_speed(player) \
					or flight_time >= 3.0:
				break
			flight_time = minf(flight_time * LOFT_HANG_STEP, 3.0)
			vel = ctx.ballistics.solve_lofted(ctx.ball.pos, aim, flight_time, ctx.env, spin)
	var line := SimConsts.horizontal(aim - ctx.ball.pos)
	var distance := line.length()

	var sigma := SimStrikeModel.aim_sigma(ctx, player, skill, distance, SimStrikeModel.AIR_AIM_BASE,
		Vector3.ZERO if hands else line) * (THROW_HANDS if hands else 1.0)
	if first_time:
		sigma *= first_time_aim(first_time_incoming(ctx, player), line)
		ctx.tallies.touch.ft_played += 1
	var elevation := SimStrikeModel.CROSS_ELEVATION_SCALE if kind == SimTelemetry.Touch.CROSS else 1.0
	var weight := SimStrikeModel.weight_sigma(player, skill) * LOFT_WEIGHT_SCALE * (THROW_HANDS if hands else 1.0)
	vel = SimStrikeModel.perturb(ctx, vel, sigma, weight, elevation)
	# The error in its weight cannot add to a leg giving all it has.
	if kicked:
		vel = SimStrikeModel.struck(player, ctx.ball.vel, vel)
	# A kicked ball leaves the grass upward. A short throw leaves head height
	# level or a little down.
	if not hands:
		vel.y = maxf(vel.y, 1.0)

	apply(ctx, player, kind, vel, spin, target_id, {"dist": distance, "ft": first_time})
	_log_pass_attempt(ctx, player, kind, aim, target_id, expected_value, distance,
		vel.length(), flight_time)
	# A cross can be blocked like a shot: the man closing the crosser gets a
	# leg to it on its way up, and it goes back off him -- over the line as
	# often as not, which is where corners come from.
	if kind == SimTelemetry.Touch.CROSS:
		var from := ctx.ball.pos
		SimDuel.commit_blocks(ctx, player, from, SimConsts.horizontal(vel).normalized(),
			SimConsts.horizontal_length(vel), from.y, vel.y, 0.0)


## How long a chip hangs, by distance. Long enough to get over a keeper off his
## line, short enough that it is a finish rather than a cross to nobody.
static func chip_flight(distance: float) -> float:
	return clampf(0.55 + distance * 0.05, 0.9, 1.6)


## Shot at a point in the goal mouth. `power` is 0..1 over the shot speed range.
## `chip` lifts the ball over an advanced keeper instead of driving it: the
## strike is solved as a dropping arc onto the aim point, and everything else --
## the error model, the log, the referee -- treats it as the shot it is.
## The height at which a shot is a full volley rather than a half-volley off the
## bounce, and what that costs and buys. Above the knee the ball has to be met
## with the body open, which is where both numbers come from.
const VOLLEY_FULL := 0.75
const VOLLEY_SIGMA := 1.9
const VOLLEY_POWER := 1.12
## How much wider the error goes up and down than across, for a shot: the goal
## is 7.32 m wide and 2.44 m high, and most missed shots miss over the bar.
const SHOT_ELEVATION_SPREAD := 1.6


## How far toward a full volley a ball at centre height `ball_y` is: its
## underside off the grass, over `VOLLEY_FULL`. A ball at rest is 0.
static func volley_lift(ball_y: float) -> float:
	return clampf((ball_y - SimConsts.BALL_RADIUS) / VOLLEY_FULL, 0.0, 1.0)


## What meeting a ball at centre height `ball_y` multiplies a shot's aim error
## by, and its pace: an ankle-high half-volley is nearly the ordinary shot and
## one at thigh height the spectacular one. The strike pays both and the
## decision prices them (`SimShotOptions.add_shot`).
static func volley_sigma(player: SimPlayer, ball_y: float) -> float:
	var skill: float = lerpf(1.0, 0.45, player.attrs.technique)
	return lerpf(1.0, VOLLEY_SIGMA * skill + (1.0 - skill), volley_lift(ball_y))


static func volley_power(ball_y: float) -> float:
	return lerpf(1.0, VOLLEY_POWER, volley_lift(ball_y))


## The pace a shot leaves the boot at, before the error: the power over the
## shot range, and the body behind it. Nobody strikes one hard off his back
## foot -- the same reach the passes are clamped to, applied to the one number
## a shot is made of, so a man with the goal behind him gets a scuffed poke at
## it and has to turn to hit it properly. `SimShotOptions.expected_goals` prices
## the same factor, and the block thrown on the plant reads this pace.
static func shot_speed(player: SimPlayer, power: float, line: Vector3) -> float:
	var speed: float = lerpf(SimConsts.SHOT_SPEED_MIN, SimConsts.SHOT_SPEED_MAX,
		clampf(power * lerpf(0.65, 1.0, player.attrs.power), 0.0, 1.0))
	return speed * SimStrikeModel.strike_scale(player, line)


static func shot(ctx: SimContext, player: SimPlayer, aim_point: Vector3, power: float, first_time: bool, chance_quality: float, chip: bool = false, curl_mean: float = NAN, trivela: bool = false, dip: float = 0.0) -> void:
	var line := aim_point - ctx.ball.pos
	var speed := shot_speed(player, power, line)
	# Bent with the inside of the boot, the ball is wrapped rather than struck
	# through (`SHOT_BENT_PACE`); the trivela and the unmeant shape are not.
	if not is_nan(curl_mean) and not trivela and not chip:
		speed *= SimStrikeModel.SHOT_BENT_PACE
	var distance := SimConsts.horizontal_length(line)
	# The unmeant default, or the bend the decision priced. A meant mean comes
	# in technique-scaled, so only the noise is scaled here -- one charge, the
	# driven pass's contract. One draw either way; the stream cannot tell.
	var curl: float
	if is_nan(curl_mean):
		curl = SimStrikeModel.curl_for(ctx, player, line, SimStrikeModel.SHOT_CURL, SimStrikeModel.SHOT_CURL_SIGMA)
	else:
		curl = curl_mean + ctx.rng.gauss_clamped(0.0, SimStrikeModel.SHOT_CURL_SIGMA, 2.0) \
			* clampf(player.attrs.technique, 0.0, 1.0)
	var spin := Vector3.UP * curl
	# Topspin, the dip: struck over the top of the ball it pulls the flight down
	# (`spin.cross(vel)` points at the grass), so the solve launches it higher
	# to reach the same point -- over a wall -- and it comes down under the bar.
	if dip > 0.0 and not chip:
		spin += Vector3.UP.cross(SimConsts.horizontal(line).normalized()) * dip
	var vel: Vector3
	if chip:
		ctx.tallies.touch.chips_played += 1
		vel = ctx.ballistics.solve_lofted(ctx.ball.pos, aim_point, chip_flight(distance), ctx.env, spin)
	else:
		vel = ctx.ballistics.solve_direct(ctx.ball.pos, aim_point, speed, ctx.env, spin)

	# The scale is 1.0 at real time: `SimMatchConfig`, "the compressed match's
	# scoring fit".
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.finishing, distance,
		SHOT_AIM_BASE * ctx.config.shot_sigma_scale(distance), line)
	if trivela:
		sigma *= TRIVELA_SIGMA
	# Struck first-time, priced like the pass: the turn the moving ball needs to
	# be put on goal, at the pace it is coming.
	if first_time:
		sigma *= first_time_aim(first_time_incoming(ctx, player), line)
	# The volley, as its own act rather than an ordinary shot at a ball that
	# happens to be off the grass (`docs/THE_FOOTBALL.md` 29).
	#
	# Two things separate it and the engine had neither. A ball met in the air is
	# struck by a man who cannot plant his standing foot and set his body over it,
	# so it is far harder to keep down and to place -- and the elevation axis,
	# which `SHOT_ELEVATION_SPREAD` already says is the one that misses, is where
	# the error goes. And it comes off the boot faster than the same swing at a
	# dead ball, because the ball's own pace is added to the strike rather than
	# having to be generated.
	#
	# Scaled by height off the grass so an ankle-high half-volley is nearly the
	# ordinary shot and one at thigh height is the spectacular one, and by
	# `technique`, because that is the attribute the act is famous for needing.
	var lift := volley_lift(ctx.ball.pos.y)
	if lift > 0.0:
		sigma *= volley_sigma(player, ctx.ball.pos.y)
		speed *= volley_power(ctx.ball.pos.y)
		vel = ctx.ballistics.solve_direct(ctx.ball.pos, aim_point, speed, ctx.env, spin) \
			if not chip else vel
		ctx.tallies.touch.volleys_struck += 1 if lift > 0.35 else 0
	# Elevation is the harder axis: the goal is 7.32 m wide and 2.44 m high, and
	# most missed shots miss over the bar rather than round the post.
	vel = SimStrikeModel.perturb(ctx, vel, sigma, SimStrikeModel.weight_sigma(player, player.attrs.finishing), SHOT_ELEVATION_SPREAD)
	# No harder than his leg sends the ball that came (`SimStrikeModel.struck`).
	vel = SimStrikeModel.struck(player, ctx.ball.vel, vel)

	var from := ctx.ball.pos
	apply(ctx, player, SimTelemetry.Touch.SHOT, vel, spin, -1, {"first_time": first_time})
	ctx.ball.dipping = dip > 0.0 and not chip
	_log_shot(ctx, player, from, aim_point, chance_quality, first_time, distance)
	# The strike's own aim error, for the instruments that price it.
	ctx.active_shot["sigma"] = sigma


## Opens an attempt on goal in the log.
##
## Split out of `shot` because a header at goal is the same event seen from
## outside -- the same shot count, the same on-target and goal fields filled in
## by the referee, the same entry on the post-match screen -- and an attempt that
## does not go through here is an attempt nothing can see. It is not the same
## *strike*, which is why `SimAerial` heads the ball rather than calling `shot`.
static func _log_shot(ctx: SimContext, player: SimPlayer, from: Vector3, aim_point: Vector3, chance_quality: float, first_time: bool, distance: float) -> void:
	player.shots += 1
	# Held by reference: the referee fills in on_target and goal as the ball
	# resolves, so the log carries the outcome alongside the intent.
	var record := {
		"p": player.id,
		"team": player.team,
		"from": from,
		"aim": aim_point,
		"quality": chance_quality,
		"first_time": first_time,
		"dist": distance,
		"on_target": false,
		"goal": false,
		"blocked": false,
		"minute": ctx.minute(),
	}
	# Where the keeper stood when it was struck, off his line: the narrowing
	# (`SimKeeper._narrowed_station`) is read off this and nothing else.
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	if keeper != null and keeper.on_pitch:
		record["k_off"] = SimConsts.horizontal_length(keeper.pos - ctx.pitch.own_goal(keeper.team))
	ctx.log_event(SimTelemetry.Ev.SHOT, record)
	ctx.active_shot = record
	ctx.active_shot_tick = ctx.tick_index
	# And the bodies in front of it: the men thrown on the plant are re-timed
	# onto the ball as struck, and a strike with no wind-up gives the rest no
	# read at all.
	SimDuel.commit_blocks(ctx, player, from, SimConsts.horizontal(ctx.ball.vel).normalized(),
		SimConsts.horizontal_length(ctx.ball.vel), from.y, ctx.ball.vel.y, 0.0)


## The ways a clearance can go, in the order a defender wants them
## (`clear_line`), and the last resort: as near the first as his body allows.
enum { CLEAR_AWAY, CLEAR_WIDE, CLEAR_BEHIND, CLEAR_FORCED }
## How far off the way his hips face a swung leg can send it: wider than a
## neck (`SimAerial.NECK_ARC`), the hook and the slice included. Unbounded,
## the foot clearance went a median 114 degrees off his facing and 6 in 15
## past 120 (`./run.sh act-audit --seed 3`).
const FOOT_ARC := deg_to_rad(100.0)
## Behind: aimed this far outside the post on his own line.
const BEHIND_WIDE := 8.0


## Where a clearance goes, and which of the four ways that is: upfield and
## toward the nearest touchline; failing that, out toward the touchline;
## failing that, behind his own line wide of the post, for the corner; and
## failing all three, the edge of `arc` nearest the first. He takes the first
## his body can reach. The side is the nearer touchline, or, central, the side
## he already faces: the body's, not a coin's. Read by the decision layer to
## price the clear (`SimHoldOptions.add_clear`) and by the clearance to play
## it, so the price and the ball are the same line. `[dir, way]`.
static func clear_line(ctx: SimContext, player: SimPlayer, arc: float) -> Array:
	var wants := clear_wants(ctx, player)
	var wanted: Array[Vector3] = wants[0]
	var ways: Array = wants[1]
	var face := player.heading_dir()
	var dir := Vector3.ZERO
	var nearest := INF
	for i in wanted.size():
		var off := face.angle_to(wanted[i])
		if off <= arc:
			return [wanted[i], ways[i]]
		if off < nearest:
			nearest = off
			dir = _rotate_flat(face, signf(face.cross(wanted[i]).y) * arc)
	return [dir, CLEAR_FORCED]


## The lines a clearance wants, in the order a defender wants them, and which
## way each is: `[dirs, ways]`. `clear_line` takes the first his hips reach;
## the clearing header, the first off his forehead (`SimAerial.head_clear`).
static func clear_wants(ctx: SimContext, player: SimPlayer) -> Array:
	var away := SimConsts.horizontal(ctx.pitch.target_goal(player.team) - player.pos)
	if away.length_squared() < 1e-6:
		away = Vector3(ctx.pitch.attack_dir(player.team), 0.0, 0.0)
	away = away.normalized()
	var face := player.heading_dir()
	var side: float = signf(player.pos.z) if absf(player.pos.z) > 2.0 else (1.0 if face.z >= 0.0 else -1.0)
	var wanted: Array[Vector3] = [
		(away + Vector3(0.0, 0.0, side * 0.45)).normalized(),
		(away * 0.25 + Vector3(0.0, 0.0, side)).normalized(),
	]
	var ways := [CLEAR_AWAY, CLEAR_WIDE]
	var own_line := ctx.pitch.own_goal(player.team).x
	for s in [side, -side]:
		var post := Vector3(own_line, 0.0, s * (ctx.pitch.goal_half_width + BEHIND_WIDE))
		var behind := SimConsts.horizontal(post - player.pos)
		if behind.length_squared() > 1e-6:
			wanted.append(behind.normalized())
			ways.append(CLEAR_BEHIND)
	return [wanted, ways]


## A flat direction turned by `angle` about the vertical, in the same sense
## `Vector3.cross(...).y` measures it.
static func _rotate_flat(v: Vector3, angle: float) -> Vector3:
	var c := cos(angle)
	var s := sin(angle)
	return Vector3(v.x * c + v.z * s, 0.0, -v.x * s + v.z * c)


## The ball running into a body. Contact was only ever resolved for a man who
## chose to play the ball -- ready, facing it, not letting it drop -- so a
## ball into anybody else went through him: 17-28 times a match through an
## outfielder (`tools/_ghost_probe.gd`). Not the keeper, whose body is his
## save model's. In
## football that is the deflection: the pass off a shin, the shot off a back,
## the clearance off a thigh for a corner.
##
## Asked after `SimDuel.resolve_contacts`, on a tick nobody touched the ball,
## of the ball's path this tick rather than its position, so a fast ball
## cannot step over a body between ticks. The body is an upright cylinder
## `BODY_RADIUS` wide and his height tall (`SimPlayer.body_height`). The
## ball bounces off it: the part of its pace into him is returned at
## `BODY_RESTITUTION`, a body being soft, the part across him is kept at
## `BODY_TANGENT_KEEP`, and the line is scattered by `BODY_SCATTER`, a body
## not being a flat wall. The man who just played it is left out for
## `BODY_GRACE`: the ball leaving his own foot passes his own body.
const BODY_RADIUS := 0.3
const BODY_RESTITUTION := 0.3
const BODY_TANGENT_KEEP := 0.8
const KEEPER_TANGENT_KEEP := 0.3
## The height of a man lying on the grass.
const DOWN_HEIGHT := 0.4
const BODY_SCATTER := 0.25
const BODY_GRACE := 0.25
## Slower than this into him, relative, and it is a ball at his feet, which
## the contact rules own.
const BODY_MIN_SPEED := 1.0


static func body_contact(ctx: SimContext) -> void:
	var ball := ctx.ball
	if ball.last_touch_tick == ctx.tick_index or SimKeeper.ball_in_hands(ctx):
		return
	var step := ball.vel * SimConsts.DT
	var flat := SimConsts.horizontal(step)
	var grace := int(BODY_GRACE * float(SimConsts.TICK_HZ))
	var hit: SimPlayer = null
	var nearest := INF
	for p in ctx.players:
		if not p.on_pitch or p.block_since >= 0 or p.escorting:
			continue
		# On the floor he is still a body, a low one (`DOWN_HEIGHT`): a keeper
		# down from a dive let a ball along the ground run through him.
		var tall := p.body_height() if not p.down else DOWN_HEIGHT
		# The keeper's body is his save model's while a save is pending or he
		# is in the air (`SimKeeper`). Outside that -- a ball at him before he
		# has reacted, or one the model never took for a shot -- it hits him,
		# and he is square to it: the pace across him dies too
		# (`KEEPER_TANGENT_KEEP`), where an outfielder's glance kept four fifths
		# of it toward the goal behind him.
		if p.is_keeper and (p.commit_ticks > 0 or SimKeeper.save_pending(ctx, p)):
			continue
		if p.id == ball.last_touch_player and ctx.tick_index - ball.last_touch_tick < grace:
			continue
		# Standing in front of a keeper's release is preventing it, and nobody
		# does (`SimKeeper.releasing`).
		if SimKeeper.releasing(ctx, p):
			continue
		# The man waiting under it to take it on his chest, and the man winding
		# up to strike it, are the touch model's: his strike owns the ball
		# (`SimExecution.tick_windups`), and in `volley` the ball reaching the
		# striker a tick before his strike came off his own body to a defender
		# in half the trials. The man it was meant for is not excused: a pass
		# into a receiver who is not ready for it comes off him.
		if p.strike_at >= 0 or SimAerial.settling_a_chest(ctx, p) \
				or (ball.pos.y > SimAerial.HEADER_FROM and SimAerial.lets_it_drop(ctx, p)):
			continue
		if ball.pos.y > tall or ball.pos.y + step.y > tall:
			continue
		# The ball does not deflect off the intended receiver or a teammate a
		# carry runs into; the contact rules own both.
		if p.team == ball.last_touch_team and (p.id == ball.intended_target
				or ball.last_touch_kind == SimTelemetry.Touch.DRIBBLE):
			continue
		# The closest the ball's path this tick comes to him.
		var rel := SimConsts.horizontal(p.pos - ball.pos)
		var along := 0.0
		var len_sq := flat.length_squared()
		if len_sq > 1e-9:
			along = clampf(rel.dot(flat) / len_sq, 0.0, 1.0)
		var gap := SimConsts.horizontal_length(ball.pos + flat * along - p.pos)
		if gap > BODY_RADIUS + SimConsts.BALL_RADIUS or along > nearest:
			continue
		if p.team != ball.last_touch_team and SimLegs.through(p, ball.pos + flat * along, ball.vel):
			if p.nutmeg_until < ctx.tick_index:
				ctx.tallies.touch.nutmegs += 1
			p.nutmeg_until = ctx.tick_index + int(SimLegs.THROUGH_LOST * float(SimConsts.TICK_HZ))
			continue
		# The ball coming into him, on its own pace. A man running onto a
		# ball is chasing it, which the touch model owns: counted on the
		# relative pace, a defender catching a ball knocked past him pushed it
		# on with his body, and `race` went from his 50% to none.
		var rel_len := rel.length()
		if rel_len < 1e-4 or SimConsts.horizontal(ball.vel).dot(rel / rel_len) < BODY_MIN_SPEED:
			continue
		nearest = along
		hit = p
	if hit == null:
		return
	var at := ball.pos + flat * nearest
	var n := SimConsts.horizontal(at - hit.pos)
	if n.length_squared() < 1e-6:
		n = -SimConsts.horizontal(ball.vel)
	n = n.normalized()
	var v := SimConsts.horizontal(ball.vel - hit.vel)
	var vn := v.dot(n)
	var tangent := v - n * vn
	var out := tangent * (KEEPER_TANGENT_KEEP if hit.is_keeper else BODY_TANGENT_KEEP) - n * vn * BODY_RESTITUTION
	out = _rotate_flat(out, ctx.rng.gauss_clamped(0.0, BODY_SCATTER, 2.5))
	out += SimConsts.horizontal(hit.vel)
	ball.pos = Vector3(hit.pos.x, ball.pos.y, hit.pos.z) + n * (BODY_RADIUS + SimConsts.BALL_RADIUS)
	var vel := Vector3(out.x, ball.vel.y * BODY_RESTITUTION, out.z)
	ctx.tallies.touch.deflections += 1
	apply(ctx, hit, SimTelemetry.Touch.DEFLECTION, vel, Vector3.ZERO)


## High and away from goal, along the line his body allows (`clear_line`). A
## goalkeeper's kick or punch is not a leg swung across the hips, and neither
## is a throw-in hurled long with nobody to find (`thrown`); both keep the old
## line, upfield and wide. From the touchline the body's line is out of play
## again.
static func clearance(ctx: SimContext, player: SimPlayer, out: Vector3 = Vector3.INF, thrown := false) -> void:
	if out.is_finite():
		_put_out(ctx, player, out)
		return
	var dir: Vector3
	if player.is_keeper or thrown:
		var away := SimConsts.horizontal(ctx.pitch.target_goal(player.team) - player.pos)
		if away.length_squared() < 1e-6:
			away = Vector3(ctx.pitch.attack_dir(player.team), 0.0, 0.0)
		var side: float = signf(player.pos.z) if absf(player.pos.z) > 2.0 else (1.0 if ctx.rng.chance(0.5) else -1.0)
		dir = (away.normalized() + Vector3(0.0, 0.0, side * 0.3)).normalized()
	else:
		dir = clear_line(ctx, player, FOOT_ARC)[0]
	# A throw is an arm's pace, not a boot's, and is logged as the throw it
	# is: logged as a clearance, the `throw-in` scenario never saw it thrown.
	var speed: float = lerpf(12.0, 17.0, player.attrs.power) if thrown else lerpf(16.0, 26.0, player.attrs.power)
	speed *= ctx.rng.range_float(0.85, 1.1)
	var elevation: float = ctx.rng.range_float(0.5, 0.85)
	var vel := dir * (speed * cos(elevation)) + Vector3(0.0, speed * sin(elevation), 0.0)
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.power * 0.5 + 0.25, 20.0, 0.2)
	vel = SimStrikeModel.perturb(ctx, vel, sigma, 0.2, 1.0)
	if not thrown:
		vel = SimStrikeModel.struck(player, ctx.ball.vel, vel)
	apply(ctx, player, SimTelemetry.Touch.THROW_IN if thrown else SimTelemetry.Touch.CLEARANCE, vel, Vector3.ZERO)


## The ball played over a line on purpose: low, firm and not far, at `out`.
static func _put_out(ctx: SimContext, player: SimPlayer, out: Vector3) -> void:
	var dir := SimConsts.horizontal(out - ctx.ball.pos)
	if dir.length_squared() < 1e-6:
		dir = player.heading_dir()
	dir = dir.normalized()
	var speed: float = lerpf(10.0, 15.0, player.attrs.power) * ctx.rng.range_float(0.9, 1.1)
	var elevation := ctx.rng.range_float(0.1, 0.35)
	var vel := dir * (speed * cos(elevation)) + Vector3(0.0, speed * sin(elevation), 0.0)
	vel = SimStrikeModel.perturb(ctx, vel, SimStrikeModel.aim_sigma(ctx, player, player.attrs.technique, 8.0, 0.2), 0.1, 1.0)
	apply(ctx, player, SimTelemetry.Touch.CLEARANCE, vel, Vector3.ZERO)


## A header: his head thrown at the incoming ball, at the pace his neck gives
## it (`SimAerial.header_pace`).
##
## Deliberately not a solved strike. Everything else in this module asks the
## ballistics for the launch that lands the ball on a point; a header is a man
## getting his forehead in the way of one and choosing a direction, and how far
## it then goes is a fact about his neck and the pace of the ball rather than
## about his intent. `aim_up` is the angle he heads it at, and the distance is
## whatever that buys.
##
## `goal_aim` marks it as an attempt on goal, which is a bookkeeping matter and
## not a physical one: the strike is the same, and `_log_shot` puts it on the
## books so a headed goal is a shot like any other.
##
## `power_scale` is how much of his neck goes into it, and it is the only way
## this function can be told that a contact is a cushion rather than a nod. The
## pace is entirely about how hard a man can *send* one -- his neck, his run
## and the pace already on the ball -- so a knock-down played at full power is
## a clearance whatever direction it is aimed in.
static func header(ctx: SimContext, player: SimPlayer, dir: Vector3, aim_up: float, intent: int = -1, goal_aim: Vector3 = Vector3.INF, chance_quality: float = 0.0, power_scale: float = 1.0) -> void:
	var vel := header_velocity(ctx, player, dir, aim_up, power_scale)
	# The error in the weight of it cannot add to a neck already giving all
	# it has: it only costs.
	var top: float = vel.length() / maxf(power_scale, 1e-3)
	var erred := header_error(ctx, player, vel, top)
	# And the error leaves it on his forehead.
	if SimAerial.off_the_forehead(player, ctx.ball.vel, vel):
		erred = SimAerial.kept_on_forehead(player, ctx.ball.vel, erred)
	header_off(ctx, player, erred, intent, goal_aim, chance_quality)


## The ball a header along `dir` at `aim_up` leaves as, before the error in
## it: what `header` plays, and what `SimAerial` reads to know whether his
## forehead can play it (`SimAerial.off_the_forehead`).
static func header_velocity(ctx: SimContext, player: SimPlayer, dir: Vector3, aim_up: float,
		power_scale: float = 1.0) -> Vector3:
	var d := SimConsts.horizontal(dir)
	if d.length_squared() < 1e-6:
		d = player.heading_dir()
	d = d.normalized()
	# What his neck gives the ball that met it, and `power_scale` of that let
	# through: any pace under the most is a head that gives. A header at goal
	# is slower than a shot and not half of one: at a mean 12.8 m/s off
	# `cross-open` the owner found it too easy to save (2026-08-23), and
	# `test_distances` has the band.
	var out := d * cos(aim_up) + Vector3(0.0, sin(aim_up), 0.0)
	var most := SimAerial.header_pace(ctx.ball.vel, out, SimAerial.neck_speed(player), player.vel)
	return out * (most * power_scale)


## A header's error, in its aim and in the weight of it, on `vel`; and no
## more of `vel` than `top`.
static func header_error(ctx: SimContext, player: SimPlayer, vel: Vector3, top: float = INF) -> Vector3:
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.heading, 10.0, 0.13)
	return SimStrikeModel.perturb(ctx, vel, sigma, 0.16, 1.0).limit_length(top)


## The ball leaves his head as `vel`, error and all. Every header ends here.
static func header_off(ctx: SimContext, player: SimPlayer, vel: Vector3, intent: int = -1,
		goal_aim: Vector3 = Vector3.INF, chance_quality: float = 0.0) -> void:
	player.spend_action(2.5)
	var from := ctx.ball.pos
	# What he was trying to do with it. Nothing else in the log can tell a
	# clearing header from a knock-down: same player, same kind, same place.
	apply(ctx, player, SimTelemetry.Touch.HEADER, vel, Vector3.ZERO, -1, {"head": intent})
	if not is_inf(goal_aim.x):
		_log_shot(ctx, player, from, goal_aim, chance_quality, true,
			SimConsts.horizontal_length(goal_aim - from))


## What a body thrown at a shot does to it. Not `poke`: that is a boot hooking
## a ball off a carrier toward the far end, and a shot off a shin or a torso
## goes where the shin sent it. Most come back off him, out of the box at a
## fraction of the pace and off the floor; a share carry on, wrong-footing the
## keeper or running behind for the corner nobody could concede before this.
const BLOCK_ON := 0.3
const BLOCK_ON_SPREAD := 0.55
const BLOCK_BACK_SPREAD := 1.0


static func block(ctx: SimContext, player: SimPlayer) -> void:
	var v := ctx.ball.vel
	var inc := SimConsts.horizontal(v)
	var speed := inc.length()
	if speed < 1e-3:
		inc = player.heading_dir()
		speed = 1.0
	else:
		inc /= speed
	var dir: Vector3
	var keep: float
	if ctx.rng.chance(BLOCK_ON):
		dir = inc.rotated(Vector3.UP, ctx.rng.gauss_clamped(0.0, BLOCK_ON_SPREAD, 2.0))
		keep = ctx.rng.range_float(0.45, 0.8)
	else:
		dir = (-inc).rotated(Vector3.UP, ctx.rng.gauss_clamped(0.0, BLOCK_BACK_SPREAD, 2.0))
		keep = ctx.rng.range_float(0.2, 0.5)
	var out_speed: float = speed * keep
	var lift: float = ctx.rng.range_float(0.3, 2.5)
	player.spend_action(2.5)
	apply(ctx, player, SimTelemetry.Touch.BLOCK, dir * out_speed + Vector3(0.0, lift, 0.0), Vector3.ZERO)


## A defender's poke or block. Knocks the ball away from the carrier; where it
## ends up is deliberately not controlled.
static func poke(ctx: SimContext, player: SimPlayer, kind: int = SimTelemetry.Touch.TACKLE) -> void:
	var away := ctx.pitch.own_goal(player.team) - ctx.ball.pos
	away.y = 0.0
	var dir := (-away).normalized() if away.length_squared() > 1e-6 else player.heading_dir()
	# A tackle is a scramble; the direction is only loosely intended. Bias it
	# back toward the middle of the pitch, or a match ends up being played
	# entirely from throw-ins.
	dir = (dir + Vector3(0.0, 0.0, -signf(ctx.ball.pos.z) * 0.4)).normalized()
	dir = dir.rotated(Vector3.UP, ctx.rng.gauss_clamped(0.0, 0.45, 2.0))
	var speed: float = lerpf(4.0, 11.0, player.attrs.tackling) * ctx.rng.range_float(0.6, 1.3)
	var lift: float = ctx.rng.range_float(0.0, 0.45)
	var vel := dir * (speed * cos(lift)) + Vector3(0.0, speed * sin(lift), 0.0)
	player.spend_action(2.5)
	apply(ctx, player, kind, vel, Vector3.ZERO)


static func _log_pass_attempt(ctx: SimContext, player: SimPlayer, kind: int, target: Vector3, target_id: int, expected_value: float, distance: float, struck: float, flight := 0.0) -> void:
	player.passes_attempted += 1
	# Offside is judged at the instant of the impulse, so the referee is told
	# here rather than watching for it.
	SimReferee.on_pass(ctx, player, target_id)
	# Where the body was pointing relative to the ball's line: 1 straight ahead,
	# 0 square, -1 straight back. The only way to see the facing model from
	# outside is to bucket completions by it, and no other field can stand in --
	# a pass played square and one played over the passer's shoulder are the same
	# length, from the same place, to the same kind of target.
	var line := SimConsts.horizontal(target - player.pos)
	var body := 1.0
	if line.length() > 1e-3:
		body = player.heading_dir().dot(line.normalized())
	# Read before the memory below is overwritten: this pass is a give-and-go
	# return if the man it is going to is the man it came from.
	# Counted from the arrival, like the bias that produced it: a first-time
	# return stamps its own arrival a few lines above, in `apply`.
	var window := int(SimPossessionValue.GIVE_AND_GO_WINDOW * float(SimConsts.TICK_HZ))
	var give_and_go := target_id >= 0 and ctx.last_pass_to == player.id \
		and ctx.last_pass_from == target_id \
		and ctx.last_pass_arrival_tick >= ctx.last_pass_tick \
		and ctx.tick_index - ctx.last_pass_arrival_tick <= window
	# Which offer, if any, this ball was played to. Recorded because a pass to a
	# man standing still and a pass to the same man arriving on a run he
	# committed to are indistinguishable in every other field of this event --
	# same passer, same receiver, same length, same place.
	var call := 0
	# How far in front of the man it was aimed, and it is the only field that can
	# say a ball was played *past* him rather than to him. Every other field is
	# the same for both: same passer, same receiver, same length, same place. A
	# ball in behind is aimed ahead of the receiver on purpose, so the number is
	# only wrong against what he can cover while it travels -- which is `struck`
	# and `dist`, the two beside it.
	var lead := 0.0
	# And how fast he could run at the moment it was struck. Read here rather than
	# looked up when the log is read, because `max_speed` is fatigue-capped and
	# falls across a match: a ball hit in the first minute was being judged against
	# the legs its receiver had in the tenth, which made every early through ball
	# read as harder to catch than it was.
	var rmax := 0.0
	if target_id >= 0 and target_id < ctx.players.size():
		call = SimOffBall.intent_of(ctx, ctx.players[target_id])
		lead = SimConsts.horizontal_length(target - ctx.players[target_id].pos)
		rmax = ctx.players[target_id].max_speed()
	# The give-and-go's whole memory. Recorded here rather than in the decision
	# layer because this is where a pass becomes a fact rather than a candidate.
	ctx.last_pass_from = player.id
	ctx.last_pass_to = target_id
	ctx.last_pass_tick = ctx.tick_index
	ctx.log_event(SimTelemetry.Ev.PASS_ATTEMPT, {
		"p": player.id,
		"team": player.team,
		"kind": kind,
		"target": target_id,
		# Without the origin the log cannot say which way a pass went, which is
		# the first thing anyone wants to know about one.
		"from": player.pos,
		"to": target,
		"call": call,
		"gng": give_and_go,
		"body": body,
		# "xv" is the engine's own expected-value estimate for this choice. The
		# post-match screen uses it to explain why a pass was played.
		"xv": expected_value,
		"dist": distance,
		# The two halves of "how hard was it hit": what left the boot, and how far
		# ahead of the receiver it was aimed. Nothing else in the log has either --
		# `dist` is passer to aim point, which is the same for a ball rolled into
		# a man's path and one blasted through it.
		"struck": struck,
		# How long it was asked to be in the air, for the one ball whose flight is
		# not a function of its length: a cross is whipped or hung, and an
		# instrument that assumes the first cannot see the second.
		"flight": flight,
		"lead": lead,
		"rmax": rmax,
	})
