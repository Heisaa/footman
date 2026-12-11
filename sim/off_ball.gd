class_name SimOffBall
extends RefCounted
## How a player without the ball offers himself to receive it (PLAN.md §4.3).
##
## Before this, a teammate's availability was one undifferentiated thing: hold
## the formation's station, slide with the ball, and settle onto a twelve-metre
## ring if play came near. Every option a carrier had was therefore the same
## option, and the only thing telling two of them apart was distance. A team
## like that has nobody coming to meet the ball, nobody driving off a marker,
## and no runner to hit -- so the through ball is generated as a candidate and
## then never scores, because there is never anybody actually going anywhere.
##
## A footballer makes himself available in several different ways, and which one
## he picks is a decision:
##
##   show    -- come and meet the man on the ball, short and angled off the
##              nearest marker. Worth most when the carrier is under pressure,
##              which is the moment somebody has to give him an out.
##   space   -- move off into a pocket, valued by control of the space *and* by
##              whether a ball could actually get there. The plain value ascent
##              in SimMovement cannot see the second half of that: it will climb
##              happily into a pocket with two men standing in the passing lane.
##   behind  -- set off past the last defender for a ball played in front of
##              him. Timed rather than positional: he starts from onside and is
##              offside if the pass comes late, which is what makes the timing
##              of the release matter to both players.
##   box     -- attack the cross. The three targets are the three points
##              `SimPassOptions.add_crosses` aims at, and the trigger is that
##              function's own test on the ball, because a run to meet a ball
##              nobody is going to play is worse than holding shape.
##   drop    -- a defender level with the ball or behind it, who would be met
##              as a pass to him arrived, drops off to where he would have
##              time on it. He is the way round, and only if the ball can come
##              to him (`SimOfferPoints.drop_point`).
##
## The four are scored in the same units as everything else in the engine --
## pitch control times expected threat -- picked by softmax rather than argmax,
## held for a commitment window so nobody flickers between two ideas, and
## rationed by a quota per team so that ten men do not all come short at once.
##
## That quota is the same anti-swarm reasoning as SimChase.assign_chasers,
## applied to the attacking half of the problem. It is *not* a second chase
## mechanism and it does not touch that one: no intent here ever targets the
## ball, and the shortest of them stops a good ten metres off it.
##
## Every option is measured against the player's *station* rather than against
## where he happens to be standing, and the movement layer applies the result on
## top of the shape rather than instead of it. That is not a detail. The first
## cut of this module handed back an absolute point and returned early, so a man
## with an idea stopped sliding up the pitch with play and stopped taking the
## shoulder of the last defender -- five of the ten simply fell out of the
## shape. Measured on one seed it moved touches in the final third from 26% to
## 15%, the ball in the box from 55 to 19, and distance covered *down* by four
## hundred metres a man: the whole team standing around midfield offering for a
## ball nobody could do anything with. Contributions, per PLAN.md §4.3, not
## replacements.
##
## Where each kind of offer goes is `SimOfferPoints`, in `sim/off_ball/`.

enum { NONE, SHOW, SPACE, BEHIND, BOX, DECOY, SECOND, WIDE, DROP }
## For the instruments: called with (ctx, player, scores, weights, kind) at
## every off-ball choice. Unset in a match.
static var choice_probe := Callable()
## Retention share carried by a run in behind, matching the drift and station.
const BEHIND_RETAIN := 0.5
## Experiment switch: with nobody wide to cross it (`SimOfferPoints
## .cross_coming`), the box run is scored as the run in behind is -- the race
## to the point and the lane to it -- not as the threat there and his header.
## Off, a striker on the line with the ball 35 m out centrally took the box run
## 37 times in 42, scored 0.138 against the run in behind's 0.078, and the box
## run is held six metres short until the ball is his (`BOX_EASE`): on the line
## (`tools/_attack.gd`, `block`). False is the header's price.
static var box_by_delivery := false
## Experiment switch (Gap 2 Step 3): timed BOX runs and wide-ball handshake.
## - Gates central non-wide BOX runs with `box_by_delivery` so attackers do not
##   burn 7 s rest cooldowns before the ball goes wide.
## - Fires `SimOfferPoints.cross_coming` the instant a pass or switch is agreed
##   wide into the final third, wakes `SimOffBall.update` & `SimMovement.update`
##   on that tick, and lets the far winger abandon `WIDE` to attack the far post.
## - Applies Law 11 (behind the ball is onside) to deep BOX runs and guarantees
##   BOX runners a slot in `SimPassOptions.shortlist`.
## False is bit-identical to `05a6b65`.
static var box_handshake := true

## How many men show follows how many ways out the man on the ball has (`ways_out`, `shows_for`): two with one or none, three when he
## is shut in as well, one with two, nobody with three or more, and a show
## under way stands down once he is seen to have them. A new man on the ball
## is taken to have none until he is seen to have more (`read_ways`). A second
## or third comes from level with the ball or behind it and from another way
## (`extra_show_fits`). Who answers is a skill (`show_need_for`): awareness
## reads the need a beat early, work rate answers it, and positioning finds
## the angle (`SimOfferPoints.show_point`); a man the need is strong in comes
## from further and from nearer (`SimOfferPoints.SHOW_MIN_TIGHT`).


## Widening cone for `lane_open`: starts at `LANE_CONE_BASE` near the passer
## (where a fast ball passes before a wide defender can react), widens per metre
## along the lane up to `LANE_CONE_MAX`, and leads opponents along their velocity
## by `LANE_LEAD` seconds.
const LANE_CONE_BASE := 1.4
const LANE_CONE_GROW := 0.16
const LANE_CONE_MAX := 5.0
const LANE_LEAD := 0.25

## What dropping off is wanted by, over the same worth read at his station:
## the offer is made only when he is short of time there and the drop buys
## some, so given that it mostly wins.
const DROP_WANTED := 1.6

const KIND_NAMES := ["none", "show", "space", "behind", "box", "decoy", "second", "wide", "drop"]

## Assignment cadence, in ticks. This is built out of the value field, which is
## a 5 Hz quantity (PLAN.md §2.5), so it is refreshed at the same rate.
const ASSIGN_TICKS := 12

## How many of each kind a team may have running at once. Six of the ten
## outfielders at the very most, and in practice fewer, because a run has to
## beat standing still by a margin before it is taken at all.
##
## Space was two, and two is not a team moving. With one man allowed to come
## short and two to go past the last defender, a side in possession had at most
## three of its ten offering anything and the other seven stood on their
## stations -- which is what a carrier with nothing on is looking at, whatever
## the scoring says. It is raised here and not in the quota for showing, because
## moving into space is the one kind that cannot swarm: no intent in this file
## ever targets the ball and the nearest of them stops ten metres off it, so the
## guard in `SimChase.assign_chasers` has nothing to say about it.
##
## Box was two and is three, because `SimOfferPoints.box_point` authors exactly three targets --
## near post, the penalty spot, far post -- and rationing them to two men is an
## inconsistency inside one mechanic rather than a judgement about eagerness. It
## only started to bite once the box run had a trigger that fired: with the old
## one it was a candidate on 0.1% of decisions and the ration never came up, and
## `and which idea he was allowed to have` now reads 18 blocked against 34 won.
## **Both rations are now measured** (2026-08-15, twenty seeds each), which they
## never had been -- `and which idea he was allowed to have` showed 88% of space
## picks and 86% of show picks winning their softmax and being dropped here, and
## nobody had asked whether that was right.
##
##   show:          not rationed here: the count is the man on the ball's
##                  (`shows_for`). A fixed second man coming short was the
##                  midfield collapse the owner watched; a second that comes only
##                  when the ball is shut in, from behind it and from another way,
##                  is not.
##   space 3 -> 4:  shots 5.28 to 5.84, goals unchanged. Kept, on the same argument
##                  the constant was raised from two on -- more of the side moving
##                  is more of the side available -- and because the cost of being
##                  wrong is a man drifting rather than a man abandoning his post.
const QUOTA := [0, 0, 4, 2, 3, 1, 1, 2, 2]
## And the ration while the side is settling (`SimTempo.SETTLE`): one man in
## behind and one in the box, where a probing or attacking side sends two and
## three. The runs are the errand the tempo names, and a side keeping the ball
## at the back is not throwing men past the last defender. First values.
const SETTLE_QUOTA := [0, 0, 4, 1, 1, 1, 1, 2, 2]

## Nobody further than this from the ball is offering to receive it. He is
## holding shape, which at that distance is the right thing to be doing.
const RANGE := 40.0
## Radius of the shared local set used for every control evaluation in one
## assignment pass. Everyone outside it is too far away to win a race for any
## point being considered.
const LOCAL_RADIUS := 45.0


## How fast the value of a point decays with how long it takes to get to it. See
## `value_of`.
const PROMPTNESS_DECAY := 0.22

## How far past the last defender the run in behind is aimed.
const BEHIND_DEPTH := 9.0
const BEHIND_RANGE := 34.0
## Assumed pace of the ball that would be played, for judging the race.
const BEHIND_PASS_SPEED := 16.0

## Commitment window per kind, in seconds. Long enough that a run is a run --
## and for a move into space that now means long enough to finish the far probe,
## which at the pace below is a little over three seconds. A window that expires
## as he arrives is a man who never arrives.
const HOLD_SECONDS := [0.0, 3.0, 4.5, 4.0, 3.5, 3.0, 2.5, 4.0, 2.5]
## And the rest afterwards, before the same player will do it again. The sprint
## in behind is the expensive one and carries much the longest cooldown; without
## it a front three covers eighteen kilometres between them.
const REST_SECONDS := [0.0, 4.5, 4.0, 10.0, 7.0, 6.0, 3.0, 2.0, 1.0]

## Pace of each kind as a fraction of the player's maximum, and how close counts
## as arrived. A run in behind has to be made to the metre; drifting into space
## does not.
##
## Space was 0.45 of maximum, and that was the option scored one way and played
## another. `promptness` prices the point off `time_to_arrive`, which knows only
## the player's real acceleration and top speed -- so the layer scored a man
## arriving in two seconds and then sent him at a stroll that took four and a
## half. The far probe cannot survive that and neither could the near one: three
## per cent of moves into space ever had the ball played to them. He goes at the
## pace he was scored at, near enough, and what is left of the gap is the
## difference between a footballer's cruise and his sprint.
const PACE := [0.0, 0.62, 0.75, 0.97, 0.95, 0.9, 0.85, 0.8, 0.75]
const DEADBAND := [0.0, 1.5, 1.8, 1.0, 1.2, 1.5, 1.6, 1.5, 1.2]

## How much better than standing still an idea has to look before it is worth
## the legs. The same hysteresis as SimMovement.PROBE_MARGIN and for the same
## reason: without it players chase a flickering optimum all match.
const HOLD_MARGIN := 1.35
## The margin by `teamwork`, from a man who moves only for himself to one who
## moves for the passer: the attribute is the willingness to go and be an option
## when standing still would do for him. Neutral at 0.5 is `HOLD_MARGIN`.
const HOLD_MARGIN_SELFISH := 1.55
const HOLD_MARGIN_GIVING := 1.15


static func hold_margin(p: SimPlayer) -> float:
	return lerpf(HOLD_MARGIN_SELFISH, HOLD_MARGIN_GIVING, p.attrs.teamwork)


## How hard an open lane counts in choosing where to stand, by `positioning`.
## A man who reads the game sees that the ball cannot reach him where he is and
## moves until it can; a poor one stands on grass that is free and unreachable.
## Neutral at 0.5 is `SPACE_LANE_POWER`.
static func lane_power(p: SimPlayer) -> float:
	return SPACE_LANE_POWER * lerpf(0.4, 1.6, p.attrs.positioning)

## Softmax temperature bounds, as a fraction of the spread of the option scores.
## Same construction as SimDecision: a fixed temperature over scores that often
## span less than a hundredth is either argmax or noise.
const TEMP_POOR := 0.35
const TEMP_GOOD := 0.10

## Width of the corridor an opponent has to be inside before he counts as
## standing in the passing lane.
const LANE_WIDTH := 3.0
## How hard an open lane counts when the player is choosing a pocket rather than
## coming to meet the ball. See `value_of`.
const SPACE_LANE_POWER := 0.5

## Check away and come back: how close a marker has to be for the check to be
## worth making, how far the wrong way it goes, how long it lasts, and the pace
## it is made at -- a walk-and-a-half, so the burst back reads as one.
const CHECK_MARKED := 4.5
const CHECK_AWAY := 3.0
const CHECK_SECONDS := 0.8
const CHECK_PACE := 0.5

## Timing the arrival at a cross: how far short of the spot a box runner holds
## until the ball is up, and the pace he holds there at.
const BOX_EASE := 6.0
## And how far short he holds once a man is wide on the ball with his head up.
## Near enough that the flight of the cross is the rest of his run.
const BOX_EASE_CROSS := 2.0
const BOX_EASE_PACE := 0.8

## Arriving as the ball does, for the other two offers: how far short of his
## point a man showing or drifting holds until the ball is struck to him, and
## the pace he meets it at once it is. Box runners and runs in behind already
## timed the arrival; a show and a drift stopped on their spot and stood
## (`docs/THE_FOOTBALL.md`, "arrive as the ball does").
const MEET_EASE := 2.2
const MEET_PACE := 0.9


## Scratch for one assignment pass, reused so the path allocates nothing.
static var _pick_ids := PackedInt32Array()
static var _pick_kinds := PackedInt32Array()
static var _pick_gains := PackedFloat32Array()
static var _pick_points := PackedVector3Array()
static var _scores := PackedFloat32Array()
static var _points := PackedVector3Array()
static var _weights := PackedFloat32Array()


# --- The layer --------------------------------------------------------------


## A block changes whose throw it would be immediately. It takes a beat
## longer to see who has the second ball. A deliberate play settles it at
## once, even when the new carrier is under pressure or passes first time.
static var runs_through_rebound := true
const REBOUND_SECONDS := 0.6


static func loose_touch(kind: int) -> bool:
	return kind in [SimTelemetry.Touch.DEFLECTION,
		SimTelemetry.Touch.BLOCK, SimTelemetry.Touch.POKE, SimTelemetry.Touch.KEEPER_PARRY]


static func end_rebound(ctx: SimContext) -> void:
	if ctx.rebound_until >= 0:
		ctx.rebound_until = -1
		for i in ctx.offer_intent.size():
			_retire(ctx, i)


static func _rebound(ctx: SimContext, flipped: bool) -> bool:
	var loose := loose_touch(ctx.ball.last_touch_kind)
	if flipped and loose and ctx.rebound_until < 0:
		ctx.rebound_until = ctx.tick_index + int(REBOUND_SECONDS * SimConsts.TICK_HZ)
	# Another ricochet cannot keep extending the original window.
	return loose and ctx.tick_index < ctx.rebound_until


## Called once per tick from the movement layer, before anyone's target is
## recomputed.
static func update(ctx: SimContext) -> void:
	var n := ctx.players.size()
	if ctx.offer_intent.size() != n:
		_resize(ctx, n)
	var stride := ctx.config.decision_stride()
	var flipped := ctx.possession_team >= 0 and ctx.possession_ticks == 0
	if runs_through_rebound and (flipped or ctx.rebound_until >= 0):
		if _rebound(ctx, flipped):
			expire(ctx)
			return
		if ctx.rebound_until >= 0:
			# The same defender may have brought the ball under control.
			# Wake the assignment even without a second change of sides.
			ctx.rebound_until = -1
			flipped = true
	var wide_wake := false
	if box_handshake and ctx.possession_team >= 0:
		var tm := ctx.possession_team
		var was_coming := ctx.tick_index <= int(ctx.cross_until[tm])
		var now_coming := SimOfferPoints.cross_coming(ctx, tm)
		if now_coming:
			if not was_coming:
				wide_wake = true
			else:
				var fresh_wide := ctx.receive_planted == ctx.tick_index - 1 \
					or (ctx.ball.last_touch_tick == ctx.tick_index - 1 \
						and ctx.ball.last_touch_kind == SimTelemetry.Touch.LOFTED_PASS)
				if fresh_wide and not is_inf((SimOfferPoints.wide_pass_target(ctx, tm)[0] as Vector3).x):
					var box_live := 0
					for pid in ctx.team_players[tm]:
						if int(ctx.offer_intent[pid]) == BOX:
							box_live += 1
					var q_arr: Array = SETTLE_QUOTA if SimTempo.phase_of(ctx, tm) == SimTempo.SETTLE else QUOTA
					if box_live < int(q_arr[BOX]) + SimGameState.extra_runners(ctx, tm, BOX):
						wide_wake = true
	if not flipped and not wide_wake and ctx.tick_index % (ASSIGN_TICKS * stride) != 0:
		return
	var team := ctx.possession_team
	# Somebody has to be about to play the pass. A contested ball has no carrier
	# to show for, but the man who last touched it is still the one everyone is
	# arranging themselves around.
	var carrier := ball_man(ctx, team) if team >= 0 else -1
	# A pass on its way to him is arranged round where he will take it.
	var at := Vector3.INF
	if carrier >= 0 and ctx.possession_player < 0 and carrier == ctx.ball.intended_target:
		at = ctx.receive_point if ctx.receive_for == carrier and ctx.receive_point.is_finite() \
			else ctx.players[carrier].pos
	if carrier >= 0:
		var point := ctx.ball.ground_pos() if not at.is_finite() else Vector3(at.x, 0.0, at.z)
		read_ways(ctx, team, carrier, point)
		_open_team = team if mini(ctx.show_known_ways[team],
			ways_out(ctx, ctx.players[carrier], point, SHOW_READ_AHEAD)) >= SHOWS_BY_WAYS.size() else -1
	expire(ctx)
	_open_team = -1
	if carrier < 0:
		return
	assign(ctx, team, carrier, at)


## The man `team` arranges itself round: the man on the ball; with nobody on
## it, the man a pass on its way is for (arranged round the passer, the
## side would send its show to the man who had just let the ball go);
## failing that, the last to touch it -- a contested ball has no carrier to
## show for, and the man who last touched it is still the one everyone is
## arranging themselves around. -1 if it is not one of `team`'s.
static func ball_man(ctx: SimContext, team: int) -> int:
	var n := ctx.players.size()
	var carrier := ctx.possession_player
	if carrier < 0:
		carrier = ctx.ball.last_touch_player
		var r := ctx.ball.intended_target
		if r >= 0 and r < n and ctx.players[r].team == team \
				and ctx.players[r].on_pitch and not ctx.players[r].is_keeper:
			carrier = r
	if carrier < 0 or carrier >= n or ctx.players[carrier].team != team:
		return -1
	return carrier


## Which way this player is currently offering himself, or NONE.
##
## Intents are retired on the assignment cadence, so the window and the state of
## possession are re-tested here rather than trusted: a run that ends the instant
## the ball is lost must end on that tick and not up to a fifth of a second
## later.
static func intent_of(ctx: SimContext, p: SimPlayer) -> int:
	if p.id >= ctx.offer_intent.size() or ctx.offer_intent[p.id] == NONE:
		return NONE
	if ctx.tick_index >= ctx.offer_until[p.id]:
		return NONE
	if ctx.possession_team != p.team and ctx.tick_index >= ctx.rebound_until:
		return NONE
	return ctx.offer_intent[p.id]


## Where a man who has gone somewhere specific is going, or Vector3.INF.
##
## Only the two intents that genuinely relocate him: coming to meet the ball,
## and going past the last defender. Moving into space is not one of those -- it
## is a few metres off a station he is still holding -- and it comes back as an
## offset instead, from `drift_for`.
##
## The distinction is not cosmetic. Handed back as an absolute point, a drift
## took the front line off the shoulder of the last defender for three seconds
## at a time -- it was the shape for the duration, rather than a nudge to it, so
## everything the shape was doing for those three seconds simply stopped.
static func point_for(ctx: SimContext, p: SimPlayer) -> Vector3:
	var kind := intent_of(ctx, p)
	if kind == NONE or kind == SPACE:
		return Vector3.INF
	# Check away and come back: for the first beat of a marked show, the point
	# is the check -- a few metres the wrong way, taking the marker with it --
	# and only then the ball. See `_commit`.
	if kind == SHOW and ctx.tick_index < ctx.offer_check_until[p.id]:
		return ctx.offer_check_point[p.id]
	# Arriving as the ball does: he holds a stride short of the show point and
	# meets the ball moving, instead of standing on the spot waiting for it.
	# Released when the pass is his (`SimReceiving.announced`): the plant, if
	# he saw it, which is when the passer committed.
	if kind == SHOW:
		if not SimReceiving.announced(ctx, p):
			ctx.tallies.off_ball.meet_ease[0] += 1
			return ctx.offer_hold_point[p.id]
		ctx.tallies.off_ball.meet_ease[1] += 1
	# Timing the run in behind: the run itself goes at full depth -- a pass is
	# priced off a man already moving, and holding him at the line until the
	# ball was struck deadlocked the pair completely (measured: through balls
	# offered in 59% of runner decisions and played in none). What changes is
	# what he does when the ball has *not* come by the time he is over the
	# line: he checks back onside instead of standing beyond it waiting to be
	# flagged, and the next query sends him again. That is the arrival timed,
	# and it is also fewer offsides.
	# The same rule for the man attacking the box. `BOX_EASE` below already times
	# his *arrival*, and that is a different question from whether he is onside:
	# he can ease short of the six-yard box and still be a stride beyond the last
	# defender, which is the flag. Measured at n=20, offsides were running at 13.3
	# a team per football-90 against a §11 ceiling of 12, and the two runs that
	# were given triggers this week are the two that go past the line.
	#
	# The two are applied in that order and not as alternatives. Written as an
	# early return for the onside case, this branch answered for every box runner
	# who was not the man the ball in flight was for -- which is all of them, most
	# ticks -- and `BOX_EASE` below was never reached at all. Probed: nought ticks
	# of either arm over three matches. A dead mechanic reads as a live one in
	# every diagnostic, because a run to a point is a run to a point.
	var point := ctx.offer_point[p.id]
	# Timing the arrival at a cross: until the ball is up, he holds short of the
	# spot -- arriving as the ball does, not standing on the six-yard line
	# waiting for it. A ground ball agreed with him releases it as a cross
	# does: the passer aimed at the full point (`destination_for`).
	if kind == BOX and ctx.ball.grounded and not SimReceiving.announced(ctx, p):
		var d2 := ctx.pitch.attack_dir(p.team)
		# Unless the man wide has the ball and is about to hit it, in which case
		# the run is already late: measured, the man a cross was aimed at was 8 to
		# 16 m off it when it came down, and six of those metres were this line.
		var coming := SimOfferPoints.cross_coming(ctx, p.team)
		ctx.tallies.off_ball.box_ease[1 if coming else 0] += 1
		var ease: float = BOX_EASE_CROSS if coming else BOX_EASE
		point -= Vector3(d2 * ease, 0.0, 0.0)
	if (kind == BEHIND or kind == BOX or kind == WIDE) and not SimReceiving.announced(ctx, p):
		var dir := ctx.pitch.attack_dir(p.team)
		var line: float = SimReferee.believed_offside_line(ctx, p) * dir
		if box_handshake and kind == BOX:
			line = maxf(line, ctx.ball.pos.x * dir)
		if p.pos.x * dir > line - SimOfferPoints.ONSIDE_MARGIN:
			return Vector3((line - SimOfferPoints.ONSIDE_MARGIN) * dir, 0.0, point.z)
	return point


## The committed drift off his station, or Vector3.ZERO. Added to whatever the
## shape decided, so everything the shape does -- sliding with play, hanging off
## the defensive line, taking the shoulder -- still happens underneath it.
static func drift_for(ctx: SimContext, p: SimPlayer) -> Vector3:
	if intent_of(ctx, p) != SPACE:
		return Vector3.ZERO
	var d: Vector3 = ctx.offer_point[p.id]
	# The same arrival timed for the drift: the last stride is kept in hand
	# until the ball is his (`SimReceiving.announced`), so he is still moving
	# when it comes. The passer aims at the finished drift (`destination_for`
	# is unchanged).
	var span := d.length()
	if not SimReceiving.announced(ctx, p) and span > MEET_EASE:
		ctx.tallies.off_ball.meet_ease[0] += 1
		return d * ((span - MEET_EASE) / span)
	return d


## Where this player is going, whatever kind of offer he has made, or
## Vector3.INF if he has made none.
##
## `point_for` deliberately answers only for the two intents that relocate a
## man, because the movement layer needs a drift to stay a drift. The passer
## needs a different question answered: not "has he gone somewhere" but "where
## will he be", and for that a pocket three metres off his station is as real a
## destination as a run past the last defender. This resolves all three into the
## one absolute point that a ball can be played to.
##
## This is the receiver's half of a conversation the engine was not having. The
## man on the ball was aiming at where a teammate *is*, extrapolated by his
## current velocity, which cannot see the run that has been decided on and not
## yet begun -- and that run is exactly the one worth passing to.
static func destination_for(ctx: SimContext, p: SimPlayer) -> Vector3:
	# A man a pattern is running is a man with a destination, and this did not
	# know it. `assign` skips anyone `SimPatterns.movement_override` has an
	# opinion about, so his intent stays `NONE`, so this returned `INF`, so
	# `SimPassOptions.shortlist` ranked him on the grass he was leaving and `SimPassModel.lead_point` aimed
	# at dead reckoning off the velocity he happened to have. The pattern sent him
	# somewhere and then hid where from the only man who could find him.
	#
	# Measured on the third man, which is the pattern that shows it worst: 71
	# firings across both sides in a match, the ball it wants on the list 29.8% of
	# the time — a better rate than the run in behind manages — and **not one
	# success**. The move is generated, offered and aimed at the wrong yard.
	#
	# It goes first because it outranks the off-ball layer by construction: the
	# override is why he has no intent to read.
	var override := SimPatterns.movement_override(ctx, p)
	if not is_inf(override.x):
		return override
	match intent_of(ctx, p):
		SHOW, BEHIND, BOX, SECOND, WIDE, DROP:
			return ctx.offer_point[p.id]
		SPACE:
			return SimShape.shape_position(ctx, p) + ctx.offer_point[p.id]
		_:
			# A decoy is the one run not made to receive, so it is not a
			# destination the passer is offered.
			return Vector3.INF


static func pace_for(ctx: SimContext, p: SimPlayer) -> float:
	var kind := intent_of(ctx, p)
	# The check is made at a walk-and-a-half; the come-back is the sprint. A
	# box runner eases until the ball is up, then attacks it.
	if kind == SHOW and ctx.tick_index < ctx.offer_check_until[p.id]:
		return CHECK_PACE
	if kind == SHOW and SimReceiving.announced(ctx, p):
		return MEET_PACE
	if kind == BOX and ctx.ball.grounded and not SimOfferPoints.cross_coming(ctx, p.team) \
			and not SimReceiving.announced(ctx, p):
		return BOX_EASE_PACE
	return PACE[kind]


static func deadband_for(ctx: SimContext, p: SimPlayer) -> float:
	return DEADBAND[intent_of(ctx, p)]


## True while this player is making a timed run in behind. The decision layer
## reads it through `SimPlayer.making_run`: a through ball is only a through
## ball if somebody is running onto it, and before this the only players who
## could be were the ones whose *role* happened to be attacking.
static func is_running_in_behind(ctx: SimContext, p: SimPlayer) -> bool:
	return intent_of(ctx, p) == BEHIND


## How much a run is worth to the man who has just passed, at the instant he
## plays it, decaying to nothing across the same window the decision layer
## prices his return ball over.
const GIVE_AND_GO_RUN := 1.5

## The same idea for the break, and stronger, because it is the whole side
## rather than one man and because it lasts two seconds rather than a window.
## `SimPossessionValue.break_bias` is the pass half; this is the run half, and neither
## does anything without the other -- lifting the pass alone moved through balls
## from 39 to 40 on seed 7, because a through ball is only generated for a mate
## already moving in behind and two seconds after a regain nobody was.
##
## Since measured, in `The two seconds after a regain`: a man in the window takes a
## run three times as often per assignment pass as he does in settled play, so this
## lift is reaching the pick. It cannot change *which* run he takes, because it
## multiplies BEHIND and SPACE by the same number, and space is what he mostly
## takes -- 385 to 15 on seed 7.
const BREAK_RUN := 3.0
## The lift on attacking the box while a cross is coming (`SimOfferPoints.cross_coming`).
const BOX_CROSS_RUN := 2.5


## 1 while the ball is on its way to the man he gave it to, then decaying to 0
## across the window.
##
## The run half of the one-two, and it holds rather than decaying during the
## flight for the same reason the pass half now starts at the arrival: a window
## measured from the strike is mostly spent by the time there is anybody to give
## it back to, and both halves were reaching that moment at nothing. He plays it
## and he goes; the clock on the pair starts when the ball gets there.
static func just_passed(ctx: SimContext, p: SimPlayer) -> float:
	if ctx.last_pass_from != p.id:
		return 0.0
	if ctx.last_pass_arrival_tick < ctx.last_pass_tick:
		# Still travelling. Worth the full run until somebody other than the man
		# it was played to touches it, which is the ball being cut out.
		return 1.0 if ctx.ball.last_touch_player == p.id else 0.0
	var elapsed := float(ctx.tick_index - ctx.last_pass_arrival_tick) / float(SimConsts.TICK_HZ)
	if elapsed < 0.0 or elapsed > SimPossessionValue.GIVE_AND_GO_WINDOW:
		return 0.0
	return 1.0 - elapsed / SimPossessionValue.GIVE_AND_GO_WINDOW


# --- Assignment -------------------------------------------------------------


static func assign(ctx: SimContext, team: int, carrier: int, at := Vector3.INF) -> void:
	var ball := ctx.ball.ground_pos() if not at.is_finite() else Vector3(at.x, 0.0, at.z)
	var carrier_p := ctx.players[carrier]
	var urgency := ctx.pressure_on(carrier_p)
	var closed := ctx.closed_on(carrier_p)
	# The same window the pass half of the counter is priced in, read off the same
	# function, so the two halves cannot disagree about when it is open.
	var in_window := SimPossessionValue.regain_urgency(ctx, ctx.players[carrier]) > 0.0
	_sample_regain(ctx, team, carrier, ball, 1 if in_window else 0)
	# One gather for the whole pass: every point considered below is within a
	# few metres of somebody in this set, so the same handful of players decides
	# all of them.
	ctx.value.begin_local(ctx, ball, LOCAL_RADIUS)

	# Runs already under way consume the quota before anyone new is considered.
	# Sized from the kinds rather than by hand: written out as four zeroes, adding
	# a fifth intent left this one behind and every assignment pass threw an
	# out-of-bounds error to stderr, so the new run was scored, won its softmax
	# six times over, and was never once committed.
	var used := PackedInt32Array()
	used.resize(KIND_NAMES.size())
	for pid in ctx.team_players[team]:
		var live: int = ctx.offer_intent[pid]
		if live != NONE:
			used[live] += 1

	_pick_ids.clear()
	_pick_kinds.clear()
	_pick_gains.clear()
	_pick_points.clear()
	# How badly he needs men to come, read once for everyone below.
	if ctx.show_ball_man[team] != carrier:
		read_ways(ctx, team, carrier, ball)
	var known := ctx.show_known_ways[team]
	var soon := mini(known, ways_out(ctx, carrier_p, ball, SHOW_READ_AHEAD))
	_shows = shows_for(soon, closed)
	_show_need = _need_of(known)
	_show_need_soon = _need_of(soon)
	# With the cross on, the box is the attack: one show at most, and
	# nobody pulled out of it to come.
	if SimOfferPoints.cross_coming(ctx, team):
		_shows = mini(_shows, 1)
		_show_need = 0.0
		_show_need_soon = 0.0
	var wide_tid := int(SimOfferPoints.wide_pass_target(ctx, team)[1]) if box_handshake else -1
	var wide_coming := SimOfferPoints.cross_coming(ctx, team) if box_handshake else false
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if pid == carrier or pid == wide_tid or p.is_keeper or not p.on_pitch:
			continue
		# **A commitment is not a blindfold, and it was.** A man already offering
		# something was never reconsidered until his window ran out, so a drift
		# into space -- 4.5 s of it -- blindfolded him to everything that
		# happened in between. Measured over ten match-minutes: at the 104 ticks
		# where a man of ours was wide on the ball with a cross on, the box run
		# was offered to **nobody at all**, and `SimOfferPoints.box_point` was reached five
		# times in the whole window because eight of ten men were mid-drift. The
		# run into the box is offered four to six times a *match* for the same
		# reason.
		#
		# So a drift can be abandoned and a run cannot: `SPACE` is a few metres
		# off a station he is still holding, and the two things worth abandoning
		# it for are the two runs that are about a moment rather than a position.
		# `_consider` enforces which, and the rest below is untouched -- a man
		# recovering from a sprint stays recovering. Under `box_handshake`, the
		# far winger holding `WIDE` can also abandon width to attack the box
		# when `cross_coming` fires on the opposite flank.
		var live: int = ctx.offer_intent[pid]
		var wide_to_box := wide_coming and live == WIDE \
			and (SimRole.is_attacking(p.role) or p.role == SimRole.CM)
		if live != NONE and live != SPACE and not wide_to_box:
			continue
		# Resting after a run, he starts no new one -- except the run into the
		# box with the cross on, and coming short from behind the ball to a man
		# with one way out or none (`shows_for`): each is about this moment,
		# and his legs, not a timer, say what he has left for it
		# (`SimPlayer.burst`). A man up the pitch of it who has just run rests.
		var resting := ctx.tick_index < ctx.offer_ready[pid]
		var short_wanted := show_need_for(p) >= 0.5 and behind_ball(ctx, p, ball)
		if resting and not wide_coming and not short_wanted:
			continue
		# Far from the ball and far from their goal, he is holding shape. Far
		# from the ball and near their goal, he is the far-side runner a cross
		# is for, and `SimOfferPoints.box_point` is the one option that asks about him.
		if p.dist_to(ball) > RANGE \
				and SimConsts.horizontal_length(p.pos - ctx.pitch.target_goal(team)) > SimOfferPoints.BOX_RANGE:
			continue
		# A pattern already has this man running somewhere specific. Two ideas
		# about where one player should be is one too many.
		if SimPatterns.movement_override(ctx, p) != Vector3.INF:
			continue
		_consider(ctx, p, team, carrier, ball, urgency, live, closed,
			resting and wide_coming, resting and short_wanted)

	# The quota goes to whoever gains most by running, not to whoever the loop
	# reached first.
	var quota: Array = SETTLE_QUOTA if SimTempo.phase_of(ctx, team) == SimTempo.SETTLE else QUOTA
	var shows := _shows
	_show_need = 0.0
	_show_need_soon = 0.0
	for i in _pick_ids.size():
		var kind: int = _pick_kinds[i]
		var pid: int = _pick_ids[i]
		var extra := SimGameState.extra_runners(ctx, team, kind)
		if kind == BEHIND:
			extra += ctx.tactics(team).extra_behind()
		var cap := shows if kind == SHOW else int(quota[kind]) + extra
		# A drift re-pointed after a pass is already counted against its kind.
		var own := 1 if ctx.offer_intent[pid] == kind else 0
		if used[kind] - own >= cap or (kind == SHOW and used[SHOW] - own >= 1
				and not extra_show_fits(ctx, ctx.players[pid], ball, _pick_points[i])):
			ctx.tallies.off_ball.chose_blocked[kind] += 1
			continue
		# He was drifting and is now running. The drift is retired properly so
		# every tally it feeds is closed the way a lapsed one is, and without the
		# rest a finished run earns: he is not stopping, he is going somewhere
		# better.
		if ctx.offer_intent[pid] != NONE:
			var old_live: int = ctx.offer_intent[pid]
			ctx.tallies.off_ball.switched[old_live] += 1
			_retire(ctx, pid, false)
			used[old_live] = maxi(used[old_live] - 1, 0)
		used[kind] += 1
		_commit(ctx, pid, kind, _pick_points[i], in_window, carrier)


## A teammate is a way out for the man on the ball when this good a pass
## (`SimDecision.outlet_lane` x `outlet_free` x `outlet_reach`): nobody within
## about two metres of the line or of him, with time to take it, in range.
const WAY_OUT_GOOD := 0.5
## Men wanted showing by his ways out: none, one, two; three or more, nobody.
const SHOWS_BY_WAYS := [2, 2, 1]
## With no way out and the man on him (`SimContext.closed_on`), one more.
const SHOWS_SHUT := 0.6
## How far ahead the sharpest reader sees the ways out closing: the
## opponents where they will be at their pace now (`awareness` 1; 0 reads
## only what is).
const SHOW_READ_AHEAD := 0.8
## How strongly a man answers the need, by `work_rate`: the laziest at this
## share of it, the keenest past the whole.
const SHOW_WILL_LAZY := 0.5
const SHOW_WILL_KEEN := 1.2
## A second or third man showing is level with the ball or behind it, by
## this much at most (`behind_ball`), and comes from a way the others are not.
const EXTRA_SHOW_AHEAD := 2.0
const SHOW_APART := PI / 4.0


## How many of his teammates the man on the ball could find now, not counting
## the men already coming to him: the free options a show would add to.
static func ways_out(ctx: SimContext, holder: SimPlayer, point: Vector3, lead := 0.0) -> int:
	var opp := ctx.opponent_ids(holder.team)
	var n := 0
	for mid in ctx.team_players[holder.team]:
		var m := ctx.players[mid]
		if mid == holder.id or m.is_keeper or not m.on_pitch or ctx.offer_intent[mid] == SHOW:
			continue
		var d := SimConsts.horizontal_length(m.pos - point)
		if d < SimDecision.OUTLET_NEAR or d > SimDecision.OUTLET_FAR:
			continue
		var tf: float = ctx.time_free[mid] if mid < ctx.time_free.size() else INF
		if SimDecision.outlet_lane(ctx, point, m.pos, opp, lead) * SimDecision.outlet_free(tf) \
				* SimDecision.outlet_reach(d) >= WAY_OUT_GOOD:
			n += 1
	return n


## How many men should be coming to the man on the ball with `ways` out:
## nobody when he has enough, more the fewer he has, most when he has none
## and a man on him (`closed`, `SimContext.closed_on`).
static func shows_for(ways: int, closed: float) -> int:
	if ways >= SHOWS_BY_WAYS.size():
		return 0
	var n: int = SHOWS_BY_WAYS[ways]
	if ways == 0 and closed >= SHOWS_SHUT:
		n += 1
	return n


## `assign`'s read of the man on the ball for `_consider`: the shows wanted,
## and how badly, 1 with no way out to 0 with two, now and a beat on.
static var _shows := 0
static var _show_need := 0.0
static var _show_need_soon := 0.0


static func _need_of(ways: int) -> float:
	return clampf(1.0 - float(ways) / float(SHOWS_BY_WAYS.size() - 1), 0.0, 1.0)


## How badly `p` sees the man on the ball needing him to come, 0 to 1: the
## need as his awareness reads it (now, or a beat on), as his work rate
## answers it.
static func show_need_for(p: SimPlayer) -> float:
	var read := lerpf(_show_need, _show_need_soon, p.attrs.awareness)
	return clampf(read * lerpf(SHOW_WILL_LAZY, SHOW_WILL_KEEN, p.attrs.work_rate), 0.0, 1.0)


## How long a more open count of ways out must hold before the side believes
## it and stands its men down (`read_ways`).
const SHOW_KNOWN_OPEN := 0.6
## `update`'s read for `expire`: the side whose man on the ball is known to
## have ways enough, now and a beat on, or -1.
static var _open_team := -1


## Updates `team`'s read of its man on the ball's ways out from `point`: a new
## man is assumed to have none until he is seen to have more; fewer are
## believed at once, more only once they have lasted `SHOW_KNOWN_OPEN`.
static func read_ways(ctx: SimContext, team: int, carrier: int, point: Vector3) -> void:
	var w := ways_out(ctx, ctx.players[carrier], point)
	if carrier != ctx.show_ball_man[team]:
		ctx.show_ball_man[team] = carrier
		ctx.show_known_ways[team] = 0
		ctx.show_rise_min[team] = w
		ctx.show_rise_tick[team] = ctx.tick_index
	elif w <= ctx.show_known_ways[team]:
		ctx.show_known_ways[team] = w
		ctx.show_rise_min[team] = RISE_NONE
		ctx.show_rise_tick[team] = ctx.tick_index
	else:
		ctx.show_rise_min[team] = mini(ctx.show_rise_min[team], w)
		if ctx.tick_index - ctx.show_rise_tick[team] >= int(SHOW_KNOWN_OPEN * SimConsts.TICK_HZ):
			ctx.show_known_ways[team] = ctx.show_rise_min[team]
			ctx.show_rise_min[team] = RISE_NONE
			ctx.show_rise_tick[team] = ctx.tick_index

const RISE_NONE := 99


## Whether `p` is level with the ball or behind it, by `EXTRA_SHOW_AHEAD` at
## most: no further up the pitch, and no nearer the goal they attack. The
## second is the men in the box with the ball at the byline, who are not
## up the pitch of it and are the attack.
static func behind_ball(ctx: SimContext, p: SimPlayer, ball: Vector3) -> bool:
	if (p.pos.x - ball.x) * ctx.pitch.attack_dir(p.team) > EXTRA_SHOW_AHEAD:
		return false
	var goal := ctx.pitch.target_goal(p.team)
	return SimConsts.horizontal_length(p.pos - goal) >= SimConsts.horizontal_length(ball - goal) - EXTRA_SHOW_AHEAD


## Whether `p` can be a second or third man showing, to `point`: not from
## ahead of the ball, where his run forward is the side's, and not the way
## another man is already coming, where two arrive on one spot.
static func extra_show_fits(ctx: SimContext, p: SimPlayer, ball: Vector3, point: Vector3) -> bool:
	if not behind_ball(ctx, p, ball):
		return false
	var mine := SimConsts.horizontal(point - ball)
	for q in ctx.team_players[p.team]:
		if q == p.id or ctx.offer_intent[q] != SHOW:
			continue
		var theirs := SimConsts.horizontal(ctx.offer_point[q] - ball)
		if mine.length() > 0.1 and theirs.length() > 0.1 and mine.angle_to(theirs) < SHOW_APART:
			return false
	return true


## Who on the winning side could have offered anything, in the seconds after the
## regain. See `regain_passes`.
##
## The tests are the eligibility gate of the loop below, in the gate's own order,
## and each man is counted against the first one he fails. Reading the raw
## `_intent` rather than `intent_of` is deliberate: `expire` has just run on this
## tick, so the raw array is what the gate itself sees.
static func _sample_regain(ctx: SimContext, team: int, carrier: int, ball: Vector3, w: int) -> void:
	var kinds := KIND_NAMES.size()
	ctx.tallies.off_ball.regain_passes[w] += 1
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if pid == carrier or p.is_keeper or not p.on_pitch:
			continue
		ctx.tallies.off_ball.regain_men[w] += 1
		if ctx.offer_intent[pid] != NONE:
			ctx.tallies.off_ball.regain_live[w * kinds + ctx.offer_intent[pid]] += 1
		elif ctx.tick_index < ctx.offer_ready[pid]:
			ctx.tallies.off_ball.regain_resting[w * kinds + ctx.tallies.off_ball.rest_kind[pid]] += 1
			ctx.tallies.off_ball.regain_rest_left[w] += float(ctx.offer_ready[pid] - ctx.tick_index) / float(SimConsts.TICK_HZ)
		elif p.dist_to(ball) > RANGE:
			ctx.tallies.off_ball.regain_far[w] += 1
		elif SimPatterns.movement_override(ctx, p) != Vector3.INF:
			ctx.tallies.off_ball.regain_held[w] += 1
		else:
			ctx.tallies.off_ball.regain_considered[w] += 1


## The decoy run. How close the marker must be for there to be anybody to
## drag, and what dragging him is worth against the runs made to receive.
const DECOY_MARKED := 3.5
const DECOY_WORTH := 0.6


## Opponents inside this radius of the ball are the crowd the outlet beats.
const WIDE_CROWD_RADIUS := 12.0
const WIDE_CROWD_FULL := 4.0
const WIDE_WANTED_QUIET := 0.9
const WIDE_WANTED_CROWDED := 1.6


## Scores this player's options, picks one by softmax, and files it against the
## quota. Filing rather than committing, because how good the idea is decides
## who gets to act on it.
static func _consider(ctx: SimContext, p: SimPlayer, team: int, carrier: int, ball: Vector3, urgency: float, live: int = NONE, closed: float = -1.0, box_only := false, show_only := false) -> void:
	if closed < 0.0:
		closed = ctx.closed_on(ctx.players[carrier])
	if _scores.size() != KIND_NAMES.size():
		_scores.resize(KIND_NAMES.size())
		_points.resize(KIND_NAMES.size())
		_weights.resize(KIND_NAMES.size())
	for i in KIND_NAMES.size():
		_scores[i] = -INF
		_points[i] = Vector3.ZERO

	# Every option is measured against the station, not against the patch of
	# grass he is standing on. The station is where the shape is taking him
	# anyway -- it slides up the pitch with play and hangs off the defensive
	# line -- so scoring against his current position would price a run against
	# a stationary alternative that does not exist.
	var base := SimShape.shape_position(ctx, p)
	var lp := lane_power(p)
	if closed > 0.0:
		lp = lerpf(lp, maxf(lp, 1.0), closed * 0.6)
	# Doing nothing in particular is an option, and usually the right one.
	_scores[NONE] = value_of(ctx, p, team, ball, base, 0.5, lp) * hold_margin(p)
	_points[NONE] = base

	var show := SimOfferPoints.show_point(ctx, p, team, ball, show_need_for(p) >= 0.5)
	if show != Vector3.INF:
		var retention := ctx.tactics(team).retention_bias()
		# A carrier with a man on him needs somebody to come to him far more
		# than a carrier with time does. This is the whole reason the option
		# exists, so it is the term that decides when it is taken.
		var wanted: float = lerpf(0.85, 1.75, closed)
		# With few ways out he needs more than one, and they come from behind
		# the ball or level with it: the men ahead keep their runs forward.
		var need := show_need_for(p)
		if need > 0.0 and behind_ball(ctx, p, ball):
			wanted = lerpf(0.85, 1.75, maxf(closed, need))
		# `retain` is 1.0 here against 0.5 for space and for holding shape, and it
		# has been tried at 0.5 twice. Through the middle third `possession_value`
		# is 0.013 against an expected threat of about 0.002 -- four fifths of the
		# whole score -- so equalising it very nearly halves this option, and the
		# reasoning for doing it was that too many men come to meet the ball.
		#
		# They do, and this is not why. Seed 7, ten minutes, halving it on its own:
		# shows fell from 225 to 128 and the men who stopped showing went back to
		# *standing on their stations*, because at the time the only other thing on
		# the list was a six-metre shuffle that already lost to holding shape. The
		# carrier's list got shorter without getting better -- touches in the
		# opposition box 30 to 8, passes backward 29% to 33%.
		#
		# Tried again with the far probes in and a move into space finally worth
		# something, it still loses, and by more: 21% of passes backward at 1.0
		# against 31% at 0.5, the final third 18% against 15%, the opposition box
		# 27 touches against 21. Coming short is not what makes a side play
		# backwards. Having nowhere else to be is.
		_scores[SHOW] = value_of(ctx, p, team, ball, show, 1.0) * retention * wanted
		_points[SHOW] = show

	var space := SimOfferPoints.space_point(ctx, p, team, ball, base, lp)
	if space != Vector3.INF:
		_scores[SPACE] = value_of(ctx, p, team, ball, base + space, 0.5, lp)
		_points[SPACE] = space

	var breaking := SimOfferPoints.break_lift(ctx, team, carrier)
	var behind := SimOfferPoints.behind_point(ctx, p, team, ball, urgency, breaking)
	if behind != Vector3.INF:
		# Not scored through _value_of: pitch control asks who owns that space
		# now, and the answer for a point nine metres beyond the last defender
		# is always the defence. The question a runner is actually asking is
		# whether *he* beats them to it if he sets off this instant.
		var race := _race(ctx, p, behind)
		var lane := lane_open(ctx, ball, behind, team)
		var behind_worth := ctx.value.xt_at(team, behind, ctx.pitch) \
			+ SimPossessionValue.possession_value(ctx, team, behind) * BEHIND_RETAIN
		_scores[BEHIND] = behind_worth * race * lane \
			* ctx.tactics(team).direct_bias() * ctx.tactics(team).focus_at(behind.z, ctx.pitch)
		_points[BEHIND] = behind

	# Attacking the cross, and it is scored as neither pitch control nor a race.
	#
	# Both of those ask who beats whom to the spot, and for a point in the
	# six-yard area the answer is always the defence, because they are already
	# standing on it. Scored as a race it came back at 0.00001 and **no player
	# attacked a cross in thirty minutes of football across three seeds** -- the
	# run existed and was never once taken.
	#
	# That is the wrong question about the act. Nobody arrives at a cross first;
	# a cross is a contested ball in the air, and what decides it is being there
	# when it lands and being able to attack it when you are. Which is the same
	# pair `SimPassModel.lofted_success` prices from the other side -- arrival, then aerial
	# ability -- rather than a foot race nobody wins.
	var box := SimOfferPoints.box_point(ctx, p, team, ball)
	if box != Vector3.INF:
		var aerial: float = lerpf(0.35, 0.85, (p.attrs.heading + p.attrs.jumping) * 0.5)
		_scores[BOX] = ctx.value.xt_at(team, box, ctx.pitch) * SimOfferPoints.box_reach(p, box) * aerial \
			* ctx.tactics(team).direct_bias() * ctx.tactics(team).focus_at(box.z, ctx.pitch)
		if (box_by_delivery or box_handshake) and not SimOfferPoints.cross_coming(ctx, team):
			# Nobody wide to cross it: the ball that finds him there is one
			# played in behind, and it is priced as the run in behind is.
			var box_worth := ctx.value.xt_at(team, box, ctx.pitch) \
				+ SimPossessionValue.possession_value(ctx, team, box) * BEHIND_RETAIN
			_scores[BOX] = box_worth * _race(ctx, p, box) * lane_open(ctx, ball, box, team) \
				* ctx.tactics(team).direct_bias() * ctx.tactics(team).focus_at(box.z, ctx.pitch)
		_points[BOX] = box

	# The decoy: a run made where the ball will not go, worth exactly as much
	# as the marker it takes with it. Scored on how tightly he is marked --
	# an unmarked man dragging nobody is not a decoy, he is lost -- times the
	# threat of the ground he darts across, which is what makes his marker
	# follow. Not offered to the passer (`destination_for`), so it is the one
	# run in the layer that cannot be judged by `received`; `made` is its row.
	var decoy := SimOfferPoints.decoy_point(ctx, p, team, ball)
	if decoy != Vector3.INF:
		var marker := ctx.nearest_to(p.pos, SimConsts.other_team(team))
		if marker != null and not marker.is_keeper:
			var marked: float = clampf(1.0 - marker.dist_to(p.pos) / DECOY_MARKED, 0.0, 1.0)
			if marked > 0.0:
				# `teamwork` is what the attribute is for, and until now nothing on
				# the pitch read it (`docs/THE_FOOTBALL.md` 14). The decoy is the one
				# run in this file made entirely for somebody else — it is not
				# offered to the passer at all — so willingness to make it is
				# exactly the quantity the attribute names.
				var willing: float = lerpf(0.55, 1.35, p.attrs.teamwork)
				_scores[DECOY] = ctx.value.xt_at(team, decoy, ctx.pitch) * marked \
					* DECOY_WORTH * willing \
					* ctx.tactics(team).focus_at(decoy.z, ctx.pitch)
				_points[DECOY] = decoy

	# The second ball: with a long ball of ours in the air toward a contested
	# drop, somebody stands underneath the duel. Worth the ball itself -- most
	# knock-downs and half-clearances die a few metres short of the contest,
	# and the man already standing there owns them.
	var second := SimOfferPoints.second_ball_point(ctx, p, team)
	if second != Vector3.INF:
		_scores[SECOND] = _worth_at(ctx, team, second) * SimOfferPoints.SECOND_WORTH
		_points[SECOND] = second

	# The outlet wide. Wanted in proportion to how crowded the ball is: with
	# nobody near the carrier the middle is open and the touchline is a detour;
	# with four men round him the man on the line is the one ball that beats
	# them all. A prior on a value the layer computes anyway.
	var wide := SimOfferPoints.wide_point(ctx, p, team, ball)
	if wide != Vector3.INF:
		var crowd := 0
		for oid in ctx.opponent_ids(team):
			var o := ctx.players[oid]
			if o.on_pitch and not o.is_keeper and o.dist_to(ball) < WIDE_CROWD_RADIUS:
				crowd += 1
		var wanted: float = lerpf(WIDE_WANTED_QUIET, WIDE_WANTED_CROWDED,
			clampf(float(crowd) / WIDE_CROWD_FULL, 0.0, 1.0))
		_scores[WIDE] = value_of(ctx, p, team, ball, wide, 1.0) * wanted
		_points[WIDE] = wide

	# Dropping off: the way round, for a defender the ball could not reach
	# with time where he stands. Worth the ball there, as the show's is.
	var drop := SimOfferPoints.drop_point(ctx, p, team, ball, base)
	if drop != Vector3.INF:
		_scores[DROP] = value_of(ctx, p, team, ball, drop, 1.0) * ctx.tactics(team).retention_bias() * DROP_WANTED
		_points[DROP] = drop

	# The give-and-go, from the side that has to make the run. A man who has
	# just laid the ball off is the one player on the pitch whose marker is
	# watching something else, and nothing in a positional model knows that --
	# he has done his job, his station is where he already stands, and holding
	# it scores perfectly well. Both running options are lifted while it lasts,
	# which is a prior on a score the layer was going to compute anyway
	# (PLAN.md §5.1), and both are non-negative, so lifting them cannot make a
	# bad option look good the way a multiplier on a signed score would.
	var laid_off := just_passed(ctx, p)
	if laid_off > 0.0:
		var lift: float = lerpf(1.0, GIVE_AND_GO_RUN, laid_off)
		if not is_inf(_scores[BEHIND]):
			_scores[BEHIND] *= lift
		if not is_inf(_scores[SPACE]):
			_scores[SPACE] *= lift

	# And the cross coming: a man of ours wide in the final third with the ball
	# is the moment the box is attacked, by the men whose points they are. The
	# same shape as the two lifts above and after it, on the one run it is
	# about. `CROSS_ON` was this as a flat worth, reverted on goal cost measured
	# before the winger could reach the line (51) -- the argument the notes said
	# to re-try it on. Probed in `cross-right` before it: while the winger had
	# the ball, one man ran at the box and eight held station.
	if not is_inf(_scores[BOX]) and SimOfferPoints.cross_coming(ctx, team):
		_scores[BOX] *= BOX_CROSS_RUN

	# And the break, which is the same shape applied to the whole side. Both
	# options are non-negative here too, so the lift cannot turn a bad idea into
	# a good one -- it decides who gets the quota, not whether running is on.
	if breaking > 0.0:
		var blift: float = lerpf(1.0, BREAK_RUN, breaking)
		if not is_inf(_scores[BEHIND]):
			_scores[BEHIND] *= blift
		if not is_inf(_scores[SPACE]):
			_scores[SPACE] *= blift

	# Softmax, never argmax, and the temperature is relative to the spread of
	# the scores rather than absolute -- they are goal probabilities and often
	# span less than a hundredth.
	var best := -INF
	var worst := INF
	for i in KIND_NAMES.size():
		if is_inf(_scores[i]):
			continue
		best = maxf(best, _scores[i])
		worst = minf(worst, _scores[i])
	if is_inf(best):
		return
	var temperature: float = lerpf(TEMP_POOR, TEMP_GOOD, p.attrs.decisions) * maxf(best - worst, 1e-5)
	for i in KIND_NAMES.size():
		_weights[i] = 0.0 if is_inf(_scores[i]) else exp((_scores[i] - best) / temperature)
	var kind: int = maxi(ctx.rng.weighted_index(_weights), 0)
	if choice_probe.is_valid():
		choice_probe.call(ctx, p, _scores, _weights, kind)
	# Counted before the NONE return, because "he held still" is one of the six
	# answers and dropping it makes every share below add up against the wrong
	# denominator.
	var total := 0.0
	for i in KIND_NAMES.size():
		total += _weights[i]
	if total > 0.0:
		ctx.tallies.off_ball.note_choice(kind, total, _weights)
	if kind == NONE:
		return
	# What a man already drifting is allowed to change his mind to. Anything else
	# -- including another drift -- would let him restart his own window every
	# fifth of a second, and every tally that counts a run from `_since` would be
	# counting one run as twenty.
	#
	# Except once the ball has been passed since he chose: a drift is an answer
	# to where the ball was, and a spell on the ball is two or three seconds
	# against a drift's four and a half. Held through the pass he kept offering
	# for a carrier who no longer had it, and the next man on the ball got
	# whatever the shape left him.
	var space_blocked := live == SPACE \
		and lane_open(ctx, ball, base + ctx.offer_point[p.id], team) < 0.65
	var urgent_switch := live == SPACE and closed >= 0.45 \
		and (kind == SHOW or kind == WIDE)
	if live == WIDE and kind != BOX:
		return
	if (box_only or show_only) and not (box_only and kind == BOX) and not (show_only and kind == SHOW):
		return
	if live != NONE and kind != BOX and kind != BEHIND and kind != DROP \
			and not urgent_switch and not space_blocked \
			and not (live == SPACE and ctx.last_pass_tick > ctx.offer_since[p.id]):
		return

	# Ranked by what the run gains over standing still, so a striker with a
	# genuine ball in behind takes the quota off a midfielder shuffling two
	# metres sideways.
	var gain: float = _scores[kind] - _scores[NONE]
	var at := 0
	while at < _pick_gains.size() and _pick_gains[at] >= gain:
		at += 1
	_pick_ids.insert(at, p.id)
	_pick_kinds.insert(at, kind)
	_pick_gains.insert(at, gain)
	_pick_points.insert(at, _points[kind])


## A run authored from outside the assignment loop: `SimScenarios` planting a
## situation's premise. A scenario that fakes a run with a velocity gives
## `destination_for` nothing to read, so the first off-ball retarget puts the
## man back on his station and the premise dies before the ball is struck --
## and the decision layer's "is he moving on" gate dies with it. This writes
## the state `_commit` would have, so the run is committed, held for its
## window, skipped by reassignment like any live run, and judged by the same
## tallies. Scenarios only; a match never calls it.
static func plant(ctx: SimContext, p: SimPlayer, kind: int, point: Vector3, seconds: float) -> void:
	if ctx.offer_intent.size() != ctx.players.size():
		_resize(ctx, ctx.players.size())
	ctx.offer_intent[p.id] = kind
	ctx.offer_point[p.id] = point
	ctx.tallies.off_ball.live_offered[p.id] = 0
	ctx.tallies.off_ball.live_best_weight[p.id] = 0.0
	ctx.tallies.off_ball.live_born[p.id] = 0
	ctx.offer_check_until[p.id] = 0
	ctx.offer_until[p.id] = ctx.tick_index + int(seconds * float(SimConsts.TICK_HZ))
	ctx.offer_since[p.id] = ctx.tick_index
	ctx.offer_for[p.id] = -1
	ctx.tallies.off_ball.made[kind] += 1


static func _commit(ctx: SimContext, pid: int, kind: int, point: Vector3, in_window: bool = false, carrier := -1) -> void:
	ctx.offer_intent[pid] = kind
	ctx.offer_point[pid] = point
	ctx.offer_for[pid] = carrier
	ctx.tallies.off_ball.live_offered[pid] = 0
	ctx.tallies.off_ball.live_best_weight[pid] = 0.0
	# Check away and come back. Only a marked man has anybody to lose: the
	# check drags the marker the wrong way for a beat, and the burst back to
	# the show point is what arrives free. Unmarked, he just comes.
	ctx.offer_check_until[pid] = 0
	if kind == SHOW:
		var mover := ctx.players[pid]
		var skip_check := false
		if ctx.ball.last_touch_player >= 0 and ctx.ball.last_touch_player < ctx.players.size():
			var holder := ctx.players[ctx.ball.last_touch_player]
			if holder.team == mover.team and ctx.closed_on(holder) >= 0.6:
				skip_check = true
		var marker := ctx.nearest_to(mover.pos, SimConsts.other_team(mover.team))
		if not skip_check and marker != null and not marker.is_keeper and marker.dist_to(mover.pos) < CHECK_MARKED:
			var away := SimConsts.horizontal(mover.pos - ctx.ball.ground_pos())
			if away.length() > 0.5:
				ctx.offer_check_point[pid] = ctx.pitch.clamp_to_pitch(
					mover.pos + away.normalized() * CHECK_AWAY, 1.5)
				ctx.offer_check_until[pid] = ctx.tick_index + int(CHECK_SECONDS * float(SimConsts.TICK_HZ))
		# The last stride of the show, held in hand. Latched here so the hold
		# point does not swing with the live ball.
		var short := SimConsts.horizontal(point - ctx.ball.ground_pos())
		ctx.offer_hold_point[pid] = point if short.length() < 1.0 \
			else ctx.pitch.clamp_to_pitch(point + short.normalized() * MEET_EASE, 1.5)
	ctx.tallies.off_ball.live_born[pid] = 1 if in_window else 0
	if in_window:
		ctx.tallies.off_ball.born[kind] += 1
	ctx.offer_until[pid] = ctx.tick_index + int(float(HOLD_SECONDS[kind]) * float(SimConsts.TICK_HZ))
	ctx.offer_since[pid] = ctx.tick_index
	ctx.tallies.off_ball.made[kind] += 1
	# A drift is stored as a displacement, so how far he is going to run is the
	# length of it rather than the distance to a point on the pitch.
	var dir := ctx.pitch.attack_dir(ctx.players[pid].team)
	if kind == SPACE:
		ctx.tallies.off_ball.travel[kind] += point.length()
		ctx.tallies.off_ball.forward[kind] += point.x * dir
	else:
		ctx.tallies.off_ball.travel[kind] += ctx.players[pid].dist_to(point)
		ctx.tallies.off_ball.forward[kind] += (point.x - ctx.players[pid].pos.x) * dir


## Retires every intent whose window has closed, and charges the player the rest
## that follows it. Losing the ball retires the lot: the question they were all
## answers to has gone away.
##
## **A run a turnover ended is not a run he finished**, and the rest is charged in
## proportion to how much of it he made. Losing the ball retires every intent
## instantly, so before this a man whose idea was cut off after half a second paid
## the same four to ten seconds as a man who had sprinted a full window — and
## possession here changes every few seconds. Measured over ten minutes on seed 7,
## a run a turnover ended had served 52% of its window and was charged all of
## `REST_SECONDS` for it, with two men of nine sitting out any given assignment
## pass. It is the more honest physiology as well as the thing that puts bodies
## back on the pitch: a run that was run pays for itself, a run that was called
## off does not.
##
## **A show is for the man on the ball, and goes when the ball does.** Its
## point is fixed where the carrier was when he was sent, and its window
## outlasted the carrier's spell: with one show a side, the ball passed on
## found the show still out for the man who had just passed it, 13 m from
## the ball, and the new man on it had none of his own until the window ran
## out (`tools/_show_slot_probe.gd`). The ball going to someone else ends it
## (`offer_for` against `ball_man`), and the next assignment shows for the new
## man.
static func expire(ctx: SimContext) -> void:
	for i in ctx.offer_intent.size():
		var kind: int = ctx.offer_intent[i]
		if kind == NONE:
			continue
		var p := ctx.players[i]
		if ctx.tick_index < ctx.rebound_until and p.on_pitch and ctx.tick_index < ctx.offer_until[i]:
			continue
		var passed_on := false
		if kind == SHOW and ctx.offer_for[i] >= 0:
			var now := ball_man(ctx, p.team)
			passed_on = now != ctx.offer_for[i] and now != i
			# He has ways enough, known and not closing: nobody need come.
			if p.team == _open_team and now != i:
				passed_on = true
		if ctx.possession_team == p.team and ctx.tick_index < ctx.offer_until[i] and p.on_pitch \
				and not passed_on:
			continue
		_retire(ctx, i)


## Closes one offer and files what it was worth.
##
## Split out of `expire` because an offer now ends two ways: its window runs out,
## or the man abandons it for a run (`assign`). Both have to close the same
## tallies or `received` and `cut short` start describing different populations.
## `rest` is the difference between them -- a lapsed run has been made and earns
## its recovery, and a drift given up halfway has not.
static func _retire(ctx: SimContext, i: int, rest_after := true) -> void:
	var kind: int = ctx.offer_intent[i]
	if kind == NONE:
		return
	var p := ctx.players[i]
	if true:
		# Judged as it is retired: did the ball come to the man who went to ask
		# for it. A pass that arrives is the only thing any of these are for.
		#
		# A run the team's own turnover cut off mid-stride is counted apart from
		# one that simply was not found. They fail for opposite reasons and the
		# fix for one is no use against the other.
		var served: float = clampf(float(ctx.tick_index - ctx.offer_since[i])
			/ maxf(float(HOLD_SECONDS[kind]) * float(SimConsts.TICK_HZ), 1.0), 0.0, 1.0)
		var got_it := ctx.ball.last_touch_player == i and ctx.ball.last_touch_tick >= ctx.offer_since[i]
		if got_it:
			ctx.tallies.off_ball.received[kind] += 1
		elif ctx.active_shot_tick >= ctx.offer_since[i]:
			# The possession ended in a shot while he was running. Whoever has the
			# ball now is a keeper who caught it or a defender who blocked it, and
			# counting that as the run being cut short is counting the attack
			# working as the attack failing.
			#
			# It is most of the number. `cut short` for a run past the last defender
			# read 81% and rose every time the engine got better at getting into the
			# box, which is the signature of an instrument measuring its own success.
			ctx.tallies.off_ball.shot[kind] += 1
		elif ctx.possession_team != p.team:
			ctx.tallies.off_ball.cut_short[kind] += 1
			ctx.tallies.off_ball.cut_served[kind] += served
			ctx.tallies.off_ball.cut_n[kind] += 1
		# And what the man on the ball made of it while it lasted, which is the
		# half of the judgement `received` cannot make: a run that was never on
		# anybody's list and a run that was on every list and never chosen both
		# come back as "not found".
		ctx.tallies.off_ball.offered[kind] += ctx.tallies.off_ball.live_offered[i]
		ctx.tallies.off_ball.weight[kind] += ctx.tallies.off_ball.live_best_weight[i]
		if ctx.tallies.off_ball.live_born[i] == 1:
			ctx.tallies.off_ball.born_offered[kind] += ctx.tallies.off_ball.live_offered[i]
			ctx.tallies.off_ball.born_weight[kind] += ctx.tallies.off_ball.live_best_weight[i]
			ctx.tallies.off_ball.born_received[kind] += 1 if got_it else 0
		ctx.offer_intent[i] = NONE
		ctx.tallies.off_ball.live_born[i] = 0
		if not rest_after:
			return
		var rest: float = float(REST_SECONDS[kind]) * served * lerpf(1.3, 0.7, p.attrs.work_rate)
		ctx.offer_ready[i] = ctx.tick_index + int(rest * float(SimConsts.TICK_HZ))
		ctx.tallies.off_ball.rest_kind[i] = kind


# --- Shared valuation -------------------------------------------------------


## What it is worth to this team to have a man on the ball at `point`.
##
## Three things multiplied: whether the team wins that space, what the space is
## worth, and whether the ball could be got there. The third is what separates
## this from the plain value field -- a pocket with two opponents standing in
## the line to it is not an option, however much space is in it.
##
## `retain` scales the value of simply keeping the ball, which is what stops
## every short option scoring zero next to anything played forward. It is the
## same term, and the same reasoning, as `SimPossessionValue.possession_value` -- and
## since that stopped being flat it also says that a man offering ahead of the
## ball is worth more than the same man offering behind it. That is the receiver's
## half of the same complaint the decision layer had: expected threat is flat in
## one's own half, so the only thing separating the pocket in front from the
## pocket behind was the open lane, and the lane behind the ball is always open.
## What arriving on a patch of grass with the ball is worth, for the one run that
## is not scored through `value_of`.
##
## **The asymmetry this documents is real and closing it made the engine worse.**
## `value_of` returns `control * lane * (threat + possession_value * retain) *
## promptness`, and in the middle third `possession_value` is about 0.013 against
## an expected threat of 0.002 — so four fifths of the value of any position is
## the possession, not the map. Holding station is scored with it. Three runs are
## scored outside that function because pitch control is the wrong question for a
## patch nobody is standing in yet, and only the second ball carried the
## possession half: the run in behind and the run into the box were competing
## against standing still on a fifth of the units.
##
## Priced the same way, the run in behind roughly doubled — its share of the
## softmax went 8.1% to 19.5% — and across twenty seeds **goals fell 3.46 to 2.33,
## shots 4.70 to 3.55 and touches in the opposition box 4.5 to 2.9**. Reverting it
## alone put all three back. The men who go beyond are the men who were linking:
## price the run past the last defender like a position and the side has nobody
## left in the middle third to give it to, which is the owner's "there have to be
## link players" arriving from the other side (`docs/THE_FOOTBALL.md` 30).
##
## So the two runs keep `xt` alone, and this is left holding the second ball and
## the argument. **The units are still inconsistent** — that part was not wrong —
## and whatever fixes it has to pay for the link players it takes away, which is
## 30's job and not a scoring knob's.
static func _worth_at(ctx: SimContext, team: int, point: Vector3) -> float:
	return ctx.value.xt_at(team, point, ctx.pitch) + SimPossessionValue.possession_value(ctx, team, point)


static func value_of(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3, point: Vector3, retain: float, lane_power: float = 1.0) -> float:
	# A man who has to turn and travel is a later option than one already there.
	var arrival: float = SimValueField.time_to_arrive(p, point, 0.0)
	# Asked at the moment he would be standing there, not at this one.
	#
	# This is the argument `SimOfferPoints.behind_point` already makes and the reason it is
	# scored outside this function: pitch control asks who owns a patch of grass
	# *now*, and the answer for any patch worth running into is the opposition,
	# because space is the stuff nobody is standing in yet. Asked as a snapshot,
	# every probe that goes anywhere came back worse than the station -- a pocket
	# ten metres up the pitch is grass he does not own, and grass he does own is
	# the grass he is standing on. Multiply that by a lane term that is always
	# open behind the ball and a promptness term that always favours the nearer
	# point, and the layer was choosing where a man is *safest* rather than where
	# he is any use, three times over.
	#
	# Floored at his own arrival, everyone who can be there by then counts and so
	# does he, which is the question a run actually asks. It is the same
	# correction the carry and the knock past a man got in `SimDecision`.
	var control := ctx.value.control_at_local(ctx, point, team, arrival)
	var threat := ctx.value.xt_at(team, point, ctx.pitch) * ctx.tactics(team).focus_at(point.z, ctx.pitch)
	# `lane_power` is what stops availability eating danger. A clear line to the
	# ball is the whole point of coming short, so there it counts at full weight;
	# for a man drifting off his station it is a tiebreak between pockets, and at
	# full weight it walks him back into the safe empty grass behind the ball
	# every time, because that is where the lanes are always open.
	var lane := pow(lane_open(ctx, ball, point, team), lane_power)
	# And a later option is still worth less to the man on the ball now.
	#
	# Softened from 0.35 once `control` started asking its question at `arrival`
	# too. The two were saying the same thing twice: a distant pocket was charged
	# for being distant in the control term -- where the defence had all that time
	# to get across -- and charged again here. Between them a fourteen-metre run
	# needed to be worth twice a two-metre shuffle before it was ever considered,
	# which no patch of midfield grass is.
	var promptness: float = 1.0 / (1.0 + arrival * PROMPTNESS_DECAY)
	return control * lane * (threat + SimPossessionValue.possession_value(ctx, team, point) * retain) * promptness


## How open the line from the ball to a point is, as a fraction. Geometric and
## deliberately cheap: this runs over every probe of every candidate, and the
## interception model proper belongs to the pass that actually gets played.
static func lane_open(ctx: SimContext, from: Vector3, to: Vector3, team: int) -> float:
	var seg := SimConsts.horizontal(to - from)
	var length: float = maxf(seg.length(), 0.1)
	var dir := seg / length
	var open := 1.0
	var min_along := 0.5
	var max_along := length - 0.5
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		var opos := o.pos + SimConsts.horizontal(o.vel) * LANE_LEAD
		var rel := SimConsts.horizontal(opos - from)
		var along: float = rel.dot(dir)
		if along <= min_along or along >= max_along:
			continue
		var lateral: float = absf(rel.x * -dir.z + rel.z * dir.x)
		var width := minf(LANE_CONE_BASE + along * LANE_CONE_GROW, LANE_CONE_MAX)
		if lateral >= width:
			continue
		open *= clampf(lateral / width, 0.15, 1.0)
	return open


## The runner's own race to a point: does he get there before the defence, given
## he sets off now and they react. The ball has to arrive too, so the defence is
## charged only with beating the later of the two.
static func _race(ctx: SimContext, p: SimPlayer, point: Vector3) -> float:
	var mine := SimValueField.time_to_arrive(p, point, 0.0)
	var ball_time: float = SimConsts.horizontal_length(point - ctx.ball.ground_pos()) / BEHIND_PASS_SPEED + 0.3
	mine = maxf(mine, ball_time)
	var theirs := INF
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		# The keeper counts. A ball rolled through to a runner the keeper reaches
		# first is a ball rolled through to the keeper.
		theirs = minf(theirs, SimValueField.time_to_arrive(o, point, SimValueField.reaction_of(o)))
	if is_inf(theirs):
		return 1.0
	return clampf(1.0 / (1.0 + exp(-(theirs - mine) / SimValueField.CONTROL_TAU)), 0.0, 1.0)


# --- State ------------------------------------------------------------------


static func _resize(ctx: SimContext, n: int) -> void:
	ctx.offer_intent.resize(n)
	ctx.offer_point.resize(n)
	ctx.offer_until.resize(n)
	ctx.offer_ready.resize(n)
	ctx.offer_since.resize(n)
	ctx.offer_for.resize(n)
	ctx.offer_check_point.resize(n)
	ctx.offer_check_until.resize(n)
	ctx.offer_hold_point.resize(n)
	ctx.tallies.off_ball.start(n)
	_clear(ctx)


## Clears the match's offers.
static func _clear(ctx: SimContext) -> void:
	ctx.rebound_until = -1
	for i in ctx.offer_intent.size():
		ctx.offer_intent[i] = NONE
		ctx.offer_point[i] = Vector3.ZERO
		ctx.offer_until[i] = 0
		ctx.offer_ready[i] = 0
		ctx.offer_since[i] = 0
		ctx.offer_for[i] = -1
		ctx.offer_check_point[i] = Vector3.ZERO
		ctx.offer_check_until[i] = 0
		ctx.offer_hold_point[i] = Vector3.ZERO
	ctx.box_claim_tick = [-1, -1]
	ctx.box_claims = [{}, {}]
	ctx.cross_tick = [-1, -1]
	ctx.cross_until = [-1, -1]
	ctx.show_ball_man = PackedInt32Array([-1, -1])
	ctx.show_known_ways = PackedInt32Array([0, 0])
	ctx.show_rise_min = PackedInt32Array([0, 0])
	ctx.show_rise_tick = PackedInt32Array([0, 0])


