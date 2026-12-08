class_name SimPassModel
extends RefCounted
## How a pass is aimed and struck, and whether it arrives: the lead, the pace, success, the lane.


## Pace a ground pass should arrive at, in m/s. A short ball is rolled in; a
## long one has to be driven or the defence gets there first.
##
## The slope was 0.35 off a floor of 3.5, which puts an ordinary fourteen-metre
## ball into a man's feet at 9.2 m/s. That is not a pass, it is a drive, and it
## was the single biggest reason the ball read as running away from people:
## measured over two seeds, every ground pass in the match arrived at 8.7 m/s,
## and the `Taking it down` block then showed the ball arriving at 9.5 and
## leaving at 4.2 -- a first touch failing at a ball nobody should have hit that
## hard.
##
## It is also the one thing rolling resistance cannot reach.
## `SimBallistics.ground_pass_speed` solves the launch speed *against*
## `roll_decel` to hit the pace asked for here, so a grabbier pitch strikes the
## ball harder and it still arrives at 8.7. Arrival pace is invariant to friction
## by construction, and this function is the only place it is decided.
##
## The new curve is a footballer's: about 3.5 m/s at five metres, 4.7 at ten,
## 5.6 at fourteen, 7 at twenty, and just under 10 at the length where a ground
## pass stops being offered at all. The docstring's original point survives in
## the slope -- a long ball is still driven -- it is the intercept that was
## wrong.
##
## What it costs is on the books rather than hidden: a slower ball is longer in
## flight, `pass_success` prices interception off exactly that, and the softmax
## will stop choosing the long ground passes that can now be cut out. A slow pass
## being easier both to control and to intercept is the trade football makes.
static func arrival_pace(ctx: SimContext, distance: float, team: int) -> float:
	# The curve came down a tenth (2.2 + d*0.21 capped at 12) with the player
	# speeds going up, one feel change in two halves: the owner watched the
	# ball outrunning the men. The interception trade is priced as the comment
	# above says, and the launch solver keeps arrival exact against any pitch.
	#
	# **And the intercept went back up, 2026-08-23, because it had taken the
	# short pass with it** (owner: *slow short passes that are easy to intercept,
	# and the receiver needs to turn and run back to the ball*). At 2.0 a
	# ten-metre ball arrived at 4.3 m/s and spent **1.57 s** on the grass; at
	# five metres it was 3.2 m/s and a second. That is a ball rolled, not passed,
	# and a second and a half is time for anybody to step in front of it. The
	# slope is what the earlier change was about -- a long ball outrunning the men
	# -- so the slope stays where it was put and the floor under it moves:
	# 4.2 + 0.19 d puts ten metres at 6.1 m/s and about a second, twenty at 8.0.
	return clampf(4.2 + distance * 0.19, 4.2, 12.0) * lerpf(0.9, 1.2, SimTempo.tempo_of(ctx, team))


## What share of the receiver's top speed a ball in behind should still be doing
## when it reaches the spot it was aimed at.
##
## The old reasoning held this under 1.0 -- a ball arriving at his own pace is
## one he draws level with and never catches -- and that is true of a ball he
## chases from behind. It is not true since `behind_aim` solves the meeting
## point: ball and man arrive at the aim *together*, the catch is geometry, and
## the arrival pace is only the character of the ball -- at 0.9 it spent its
## last third barely outpacing a sprinting man and the owner read it as a
## normal pass, not a through ball. At his full pace the strike is firmer and
## the meeting point deeper, which is the ball hit through the line. Still the
## eye's tuning constant -- `PLAN.md` §11.1.1.
const BEHIND_ARRIVE := 1.0


## How comfortably the ball in behind must beat the goalkeeper to its aim
## before the aim stops retreating from him.
const KEEPER_BEAT := 0.25


## The length term the ball in behind did not have.
##
## The ground pass has carried `1/(1 + d·0.21)` since it was written, and its own
## note says why: football's pass-length distribution is heavily short, and without
## it the engine plays a Hollywood ball every time. The through ball carried no
## length term at all, so a 12 m ball slipped between two centre backs and a 30 m
## raking one were priced alike on length while `xt_at` paid the longer one more
## for finishing further up the pitch. On bias alone it was worth about five times
## a ground pass of the same length, and 8.5% of through balls were being played
## over thirty metres.
##
## **It is not the ground pass's law reused.** That law starts falling at the boot,
## and a ball in behind lives at fifteen to twenty-five metres — applied here it
## would not shape the pass, it would delete it. So length costs nothing up to
## `BEHIND_FREE`, the range the pass exists at, and falls away past it, where what
## is being played is a raking sixty-yarder wearing a through ball's name.
##
## Three constants answering two questions, kept apart because they move different
## things. `BEHIND_FREE` and `BEHIND_LENGTH` are the shape: where the term starts
## biting and how hard. `BEHIND_WORTH` is the level -- what a ball in behind is
## worth against a ball to feet of the same length -- and it is the one that would
## change how *often* the pass is played rather than how long it is.
##
## **The level was tried below 1.0 and it bought nothing.** At 0.75, over three
## ten-minute seeds, through balls fell from 207 to 161 and the through ball's
## share of all passes went from 14.3% to 14.1% -- because the whole passing game
## shrank with it, from 479 passes a run (both teams) to 383. It cost a fifth of
## the football to buy two tenths of a percentage point. So the level stays at 1.0 and the
## frequency, which is still high, is not a length problem.
##
## All three are tuning constants -- `PLAN.md` §11.1.1.
const BEHIND_FREE := 24.0
const BEHIND_LENGTH := 0.16
const BEHIND_WORTH := 1.0


## Experiment switch: the length of a pass priced by the plan alone. Its
## risk is in the price -- the lane, the strike's error growing with distance
## (`SimStrikeModel.aim_sigma`), the receiver's time -- and the generic curve
## on top was football's distribution of pass lengths applied as a cost, the
## same for every side: a 20 m ball kept a fifth of its positional gain
## before anything was asked of it. With it, `plan_length` is the plan's lean
## (`SimTactics.length_tax`), neutral for a neutral plan. On since
## 2026-10-22: press v block (eight matches) passes a spell 1.86 v 2.28 (1.71
## v 2.13 with the curve), forward per pass 6.4 v 2.6 m (5.1 v 2.6), balls
## of 30 m+ 10% v 7%; at 0.03 a metre the plans converged (2.0 v 2.1). Ten
## matches 1.7 goals a side, 9.2 shots. False is the curve.
static var length_plan_only := true
## How strongly the plan's lean bends a pass's gain, per metre.
const PLAN_LENGTH := 0.06


## The plan's lean on a pass of `distance` (`length_plan_only`): above one
## for a direct plan's long ball, below for a patient plan's.
static func plan_length(distance: float, tax: float) -> float:
	return exp(-(tax - 1.0) * distance * PLAN_LENGTH)


static func behind_length_bias(distance: float, tax: float = 1.0) -> float:
	if length_plan_only:
		return BEHIND_WORTH * plan_length(distance, tax)
	return BEHIND_WORTH / (1.0 + maxf(distance - BEHIND_FREE, 0.0) * BEHIND_LENGTH * tax)


## How firmly to strike a ball in behind.
##
## A ball in behind is the one pass that is not aimed at a man: he runs onto it,
## so its weight is a fact about how fast *he* runs and not about how far it has
## to go. `arrival_pace` answers the other question -- how hard to hit a ball at
## somebody's feet, where longer means firmer so it is not cut out -- and asked
## here it produced a 25 m ball arriving at 10.3 m/s at a striker who tops out at
## 9.1. Measured over ten minutes of seed 7, 68% of through balls arrived faster
## than the man they were for could travel, 41% went straight to an opponent, and
## 35% reached the runner at all. That is not a ball being cut out; it is a ball
## nobody was ever going to reach.
##
## What it costs is on the books rather than hidden, and it is the same trade
## `arrival_pace` names: a slower ball is longer on the grass, `pass_success`
## prices interception off exactly that, and the softmax will stop choosing the
## ones a covering defender can now get across to.
static func behind_pace(ctx: SimContext, distance: float, mate: SimPlayer) -> float:
	return minf(arrival_pace(ctx, distance, mate.team), mate.max_speed() * BEHIND_ARRIVE)


## Where to aim a ball in behind: as far along the line he is going as he can get
## while the ball travels, and no further.
##
## Both branches of the candidate needed this and only one had it. The committed
## run measured the flight to the far end and cut the aim back to what that flight
## buys; the projection went to a flat 7 to 16 m in front of him and asked nothing
## at all. The projection is the branch that fires for the man who has *not*
## committed -- a striker drifting onto the shoulder -- which is exactly the man
## least able to chase a ball rolled past him, and measured it aimed 12.6 m ahead
## whatever the distance was and whatever he was doing.
##
## One correction, the same one the ground pass makes in `lead_point`: the flight
## is measured to the far end, the aim is cut back to what that flight buys, and
## the candidate's terms are then recomputed off the aim that came out -- so the
## ball that is scored is the ball that is struck.
static func behind_aim(ctx: SimContext, player: SimPlayer, mate: SimPlayer, from: Vector3,
		believed: Vector3, going: Vector3, tactics: SimTactics, first_time: bool = false) -> Vector3:
	var to_run := SimConsts.horizontal(going - believed)
	var span := to_run.length()
	if span < 0.5:
		return keep_in_play(ctx, going)
	var dir := to_run / span
	# The meeting point, not the destination. The lead was capped at `span` --
	# where his run was going to *stop* -- and every ball whose flight outlasts
	# the run was under-led by the difference: the bench read `ahead` 11.5-14.1 m
	# against `he covers` 14.8-29.0, so the runner beat the ball to the spot by
	# metres, stood on it, and was hit in the back by his own pass (owner,
	# 2026-09-01). A man played in behind does not stop at his run point, he
	# runs on. So the aim is where his flat-out run and the ball's flight meet:
	# two rounds of the loop settle it, `reach_in` is the flat-out run because
	# chasing a ball rolled past you is one, and `pass_success` still prices
	# everyone else who can get there.
	#
	# He runs through the wind-up as well. The ball leaves the boot that much
	# after the decision and he is already going, so the meeting is solved over
	# the wind-up and the flight together; solved over the flight alone, the
	# runner met a ball arriving at nine metres a second a median 1.7 m to the
	# side of where he was, outside his reach (24).
	var aim := going
	for _i in 2:
		var d := SimConsts.horizontal_length(aim - from)
		var travel := ctx.ballistics.ground_travel_time(d,
			ctx.ballistics.ground_pass_speed(d, behind_pace(ctx, d, mate), ctx.env), ctx.env) \
			+ SimExecution.plant_wait(ctx, player, from, aim,
				SimTouch.windup_for(SimTelemetry.Touch.THROUGH_BALL, d, 0.0, first_time))
		aim = believed + dir * SimValueField.reach_in(mate, to_run, travel)
	# And short of the goalkeeper's collect. The meeting point of a deep run
	# lands happily where the keeper arrives first -- probed, the aim sat
	# 12.3 m from goal with the keeper there in 1.97 s against the ball's 2.30,
	# and `space` was right to halve the ball for it. The room a ball in behind
	# has ends at the goalkeeper, not at the paint: the carry learned it in
	# `keeper_room`, and this is the pass's copy of the same rule. Stepped back
	# toward the runner until the ball beats him by a beat, bounded rounds.
	var keeper: SimPlayer = ctx.teams[SimConsts.other_team(mate.team)].keeper()
	if keeper != null and keeper.on_pitch:
		for _k in 4:
			var kd := SimConsts.horizontal_length(aim - from)
			var kt := ctx.ballistics.ground_travel_time(kd,
				ctx.ballistics.ground_pass_speed(kd, behind_pace(ctx, kd, mate), ctx.env), ctx.env)
			if SimValueField.time_to_arrive(keeper, aim, SimValueField.reaction_of(keeper)) \
					> kt + KEEPER_BEAT:
				break
			aim = believed + (aim - believed) * 0.8
	# And no deeper than the passer can strike. A meeting point past his reach
	# is not a reason to have no ball at all -- struck as deep as he can, the
	# ball arrives first and rolls on ahead of the runner, which is a ball into
	# the channel and not one into his back. Under the range gate's own cap so
	# the clamped ball is still offered.
	aim = SimStrikeModel.clamp_to_reach(player, from, aim, (SimDecision.MAX_GROUND_PASS + 6.0) * 0.97)
	return keep_in_play(ctx, aim)


## Pulls a target point far enough inside the pitch that a ball played to it has
## somewhere to be received. Passes aimed at the touchline are how a match ends
## up with twenty corners and forty throw-ins.
static func keep_in_play(ctx: SimContext, point: Vector3) -> Vector3:
	return ctx.pitch.clamp_to_pitch(point, 3.0)


## Where to aim a ball that will take `travel` seconds to reach a teammate.
##
## The old answer was `believed + vel * travel * 0.6`, dead reckoning on the
## velocity he happens to have right now, and it fails in the one case that
## matters. A player who has just committed to a run has not accelerated into it
## yet, so his velocity is small and the ball is played to his feet -- which
## means the through ball is mispriced precisely when it is worth playing,
## because the runner is still turning at the moment it should be struck. The
## `0.6` then under-leads even the runs it can see, so the ball arrives behind a
## man who is still going.
##
## Both are fixed by asking the receiver where he is going instead of guessing
## from where he is pointing. He is aimed at as far along his own committed run
## as he can physically get in the time the ball is in flight, and no further --
## `pass_success` still has to be convinced he beats everyone else there, so an
## optimistic lead is priced rather than believed.
##
## `runs_on` is for a man running in behind: he does not stop at his run point,
## so the lead is not capped there -- `behind_aim`'s rule. Capped, a ball over
## the top whose flight outlasted the run was dropped where the run ended and
## he arrived there first. A ball to feet keeps the cap.
##
## A ground pass to a man who can see the `passer` is aimed at the receive
## (`SimReceiving`): he knows it at the plant and goes for it at whatever
## pace gets him there `SimReceiving.MARGIN` early, so the lead is as far
## along his run as he can be by then -- not as far as his offer's own pace,
## which the eases hold short until the ball is his, would have him.
static func lead_point(ctx: SimContext, mate: SimPlayer, believed: Vector3, travel: float,
		runs_on: bool = false, passer: SimPlayer = null, windup: float = 0.0) -> Vector3:
	var dest := SimOffBall.destination_for(ctx, mate)
	if is_inf(dest.x):
		return believed + mate.vel * travel * 0.6
	var to_dest := SimConsts.horizontal(dest - believed)
	var span := to_dest.length()
	if span < 0.5:
		return believed + mate.vel * travel * 0.6
	var reach := _run_reach(ctx, mate, to_dest, travel)
	if passer != null and not runs_on and not SimOffBall.is_running_in_behind(ctx, mate) \
			and SimReceiving.warned_by(ctx, mate, passer, windup):
		reach = SimValueField.reach_in(mate, to_dest, maxf(travel - SimReceiving.MARGIN, 0.0))
	return believed + to_dest / span * (reach if runs_on else minf(span, reach))


## Where a long ball in the air is dropped for its man: at his feet, halfway
## along his run, or as far along it as he can reach -- whichever grass is most
## his when it lands. The run's full length is right for a ball in behind and
## wrong for a switch: aimed there, a ball to a free winger 38 m away came down
## 19.5 m in front of him with a defender 6.8 m nearer it, and was priced at
## 0.15. A long ball goes where he wins it, not where he could get to.
const LOFTED_LEADS := [0.0, 0.5, 1.0]


static func lofted_lead(ctx: SimContext, mate: SimPlayer, believed: Vector3, travel: float) -> Vector3:
	var far := lead_point(ctx, mate, believed, travel, SimOffBall.is_running_in_behind(ctx, mate))
	var best := Vector3.INF
	var best_own := -1.0
	for share in LOFTED_LEADS:
		var at := keep_in_play(ctx, believed.lerp(far, share))
		at.y = 0.0
		var own := ctx.value.control_at_pass(ctx, at, mate.team, travel, mate.id, -1, true)
		if own > best_own + 1e-4:
			best_own = own
			best = at
	return best


## As far along a run as the receiver can actually be when the ball arrives.
##
## Two things, and the engine had neither. `reach_in` starts him from the pace he
## is going rather than from his top speed, which is what a lead of `pace x
## travel` assumed; and the pace he is aiming for is the one his intent is being
## run at, which for a drift into a pocket is well under a sprint.
static func _run_reach(ctx: SimContext, mate: SimPlayer, dir: Vector3, travel: float) -> float:
	var capped: float = mate.max_speed() * maxf(SimOffBall.pace_for(ctx, mate), 0.2) * travel
	return minf(SimValueField.reach_in(mate, dir, travel), capped)


## The man attacking the cross, and the largest of them, because his run is the
## most specific claim on the pitch: he is not offering to receive it somewhere,
## he is going to one of the three places the ball is already being aimed at.
const CALL_BOX := 1.6


## How much a teammate's committed offer bids up the pass that serves it.
##
## The receiver's half of the decision. An off-ball run is currently a thing a
## player does *at* the ball rather than a thing he asks for: he commits, he
## runs, and the man on the ball weighs him exactly as he would weigh anybody
## standing in the same place. So a run that is ignored costs nothing and
## teaches nobody anything, which is the same complaint PLAN.md §5.3 makes about
## a pattern that fires and never resolves.
##
## Sized by how much of a claim each offer is. Coming to meet the ball is an
## invitation; going past the last defender is a demand, and it is the one that
## expires -- he is either found or he is offside, back onside, or blown.
##
## Moving into space used to be third of the three at 1.08, on the reasoning that
## it is barely more than standing well. It was, when it was a six-metre shuffle.
## It is now a nine-metre run gaining seven up the pitch, and 1.08 against the
## length bias -- which is `1 / (1 + distance x 0.21)`, so 0.19 at twenty metres
## against 0.32 at ten -- charged him for the running. Measured, a committed offer
## of any kind held about 7% of the softmax weight, against the 6% an option
## nobody favours gets on a list of seventeen: the whole receiver's half of the
## decision was worth one percentage point.
##
## These are priors on a value the decision layer was going to use anyway
## (PLAN.md §5.1), not a rule that the ball goes to whoever shouted.
const CALL_SHOW := 1.15
const CALL_SPACE := 1.3
const CALL_BEHIND := 1.5


## What a teammate's committed offer is worth as a claim on the ball.
static func call_bias(ctx: SimContext, mate: SimPlayer) -> float:
	var kind := SimOffBall.intent_of(ctx, mate)
	if kind == SimOffBall.BOX:
		return CALL_BOX
	if kind == SimOffBall.BEHIND:
		return CALL_BEHIND
	if kind == SimOffBall.SHOW:
		return CALL_SHOW
	if kind == SimOffBall.SPACE:
		return CALL_SPACE
	return 1.0


## The return ball, decaying across `GIVE_AND_GO_WINDOW` from the moment the ball
## reached him. Not from the moment it was struck: `SimContext.last_pass_arrival_tick`
## has what that cost, and it was most of the mechanic.
static func give_and_go_bias(ctx: SimContext, player: SimPlayer, mate_id: int) -> float:
	if ctx.last_pass_to != player.id or ctx.last_pass_from != mate_id:
		return 1.0
	# Still on its way, so he is not the man deciding what to do with it.
	if ctx.last_pass_arrival_tick < ctx.last_pass_tick:
		return 1.0
	var elapsed := float(ctx.tick_index - ctx.last_pass_arrival_tick) / float(SimConsts.TICK_HZ)
	if elapsed < 0.0 or elapsed > SimPossessionValue.GIVE_AND_GO_WINDOW:
		return 1.0
	return lerpf(SimPossessionValue.GIVE_AND_GO_BIAS, 1.0, elapsed / SimPossessionValue.GIVE_AND_GO_WINDOW)


## And how long he gets when there is nobody in front of him at all.
##
## The short window was charged to every arrival alike, which made it the wrong
## number twice over: generous for a man taking it in a crowded pocket, and absurd
## for a man through on goal, who is going to run at it until somebody makes him
## stop. Measured before this went in, a through ball's `gain` was 0.038 against
## 0.097 for the option that beat it — **the most dangerous ball in football
## scored below the average of what it lost to**, because the grass it lands on
## looks like any other grass that far out.
##
## Two and a half seconds is the honest length of an unopposed run at the ball's
## pace, and it is bounded by the distance to goal, so nothing here can price a
## carry through the net. `CLEAR_BODY` is what one man in the way is worth: two
## defenders between him and the goal and the window is back to about where it
## started.
const CLEAR_CARRY_SECONDS := 2.6
const CLEAR_BODY := 0.55


## Seconds of the receiver's onward carry that a pass is credited with.
##
## Expected threat is a single-step model: it answers what the grass under the
## ball is worth and cannot answer what the man arriving on it is about to do
## with it. Those differ most for exactly the pass worth playing -- a ball in
## behind is priced as a patch of turf near the corner of the box when what it
## actually is is a striker running at an unset defence with the goal in front
## of him. `SimPassModel.arrival_gain` gives him this long to carry it before anyone gets
## near, and credits the pass with the threat he builds, discounted by whether
## his side will still own the ball when he gets there.
##
## It is a second step and not a solution: a real answer needs the defence's
## orientation, which the engine does not model. Kept short for that reason.
const RECEIVER_CARRY_SECONDS := 0.9


## What the receiver does with the ball once it reaches him, as threat over and
## above the grass it stops on. See `RECEIVER_CARRY_SECONDS`.
##
## Only a man arriving *towards* goal earns any of it, which is the distinction
## expected threat cannot draw: the same ball to the same spot is worth one
## thing to a striker running onto it and another to one checking back to feet
## with his back to the play. Discounted by whether his side still holds the
## ball where the carry ends, so a run into a crowd earns nothing.
static func arrival_gain(ctx: SimContext, team: int, point: Vector3, believed: Vector3,
		receiver: SimPlayer, travel: float) -> float:
	var goal := ctx.pitch.target_goal(team)
	var to_goal := SimConsts.horizontal(goal - point)
	var gl := to_goal.length()
	if gl < 2.0:
		return 0.0
	to_goal /= gl
	var run := SimConsts.horizontal(point - believed)
	var onto := 0.0
	if run.length() > 0.5:
		onto = clampf(run.normalized().dot(to_goal), 0.0, 1.0)
	else:
		# The body he has opened while the ball travelled (`SimMovement.orient_receiver`),
		# not the way his last run left him.
		onto = clampf(receiver.heading_dir().dot(to_goal), 0.0, 1.0)
	if onto <= 0.01:
		return 0.0
	# How long he carries it on for, and it is not the same second for a man
	# receiving in a crowd and a man arriving past the last defender. See
	# `CLEAR_CARRY_SECONDS`.
	var seconds: float = lerpf(RECEIVER_CARRY_SECONDS, CLEAR_CARRY_SECONDS,
		_clear_ahead(ctx, team, point, goal))
	var carry: float = minf(receiver.max_speed() * seconds * onto, gl - 1.0)
	if carry <= 0.5:
		return 0.0
	var ahead := keep_in_play(ctx, point + to_goal * carry)
	var step := ctx.value.xt_at(team, ahead, ctx.pitch) - ctx.value.xt_at(team, point, ctx.pitch)
	if step <= 0.0:
		return 0.0
	return step * ctx.value.control_at_time(ctx, ahead, team, travel + seconds)


## Width of the corridor a man running at goal is judged to be running in. The
## same figure the shape uses for a channel, and wider than the shot-blocking
## lane on purpose: a defender two metres off the line of his run is in front of
## him, whatever the geometry says about the ball.
const CLEAR_LANE := 6.0


## How much of the way to goal is actually open from the point the ball is going
## to, as 1 for nobody in front of him and falling away as bodies fill the lane.
##
## This is the half of `8b` that does not need a new value field. Expected threat
## is a map of the grass: the same twenty-five metres out is worth the same
## whether the back four is in front of him or behind him, so a ball played in
## behind was priced as its landing spot and the ball into the crowded pocket
## beside it scored the same. Counting who is between him and the goal is not the
## defence's orientation — that is still not modelled — but it is the half of it
## that decides what the man does next, and it is the half a viewer sees.
static func _clear_ahead(ctx: SimContext, team: int, point: Vector3, goal: Vector3) -> float:
	var in_the_way := 0
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		if SimExecution.near_segment(o.pos, point, goal, CLEAR_LANE):
			in_the_way += 1
	return pow(CLEAR_BODY, float(in_the_way))


## `windup` is the strike's wind-up (`SimTouch.windup_for`): the ball lands
## that much later, and every man in the lane has it as a head start.
## `aim_scale` multiplies the strike's aim error: a first-time ball's
## (`SimTouch.first_time_aim`), 1 for a ball he has under control.
static func pass_success(ctx: SimContext, player: SimPlayer, from: Vector3, to: Vector3, travel: float, receiver: SimPlayer, into_space: bool = false, driven: bool = false, bow: float = 0.0, windup: float = 0.0, runs_on: bool = true, aim_scale: float = 1.0) -> float:
	# Three separate questions, and conflating them is how an engine talks
	# itself into forty-metre passes: who owns that space, can this particular
	# receiver be there when the ball is, and does the ball survive the journey.
	#
	# The first question is asked of the moment the ball lands, not of now.
	# Nobody owns the grass behind a defensive line at the moment a through
	# ball is played -- that is what makes it space -- so a snapshot answers
	# "the defence, always" and prices every ball forward as a giveaway. And
	# it is asked as an *aimed* contest rather than a neutral race
	# (`control_at_pass`): the receiver knew where the ball was going before
	# it was struck and the defender is reacting to the flight, which is the
	# asymmetry backlog 24 measured as the model saying 0.46 on contested
	# balls that arrived 72% of the time. The snapshot the to-feet branch
	# used to take conflated "is that grass contested now" with "who touches
	# the arriving ball first", and the engine's own resolution rule
	# (`SimDuel._act`) answers only the second.
	#
	# A ball to feet is contested where he meets it, not at its point
	# (`meeting`). He comes to it: the chase sends him to the first grass on
	# its path he can reach (`SimChase.intercept_at`), and in matches he took
	# it a median fifth of the pass short of the point. Asked at the point, he
	# waited there for the whole flight while his marker was not floored at
	# all, so on a long ball any marker who could reach the spot first won it
	# outright: explored balls to feet priced 0.02 by this term arrived 52%,
	# 0.17 48%, 0.79 40%, 0.99 72% -- a term that knew nothing below the top.
	# Asked where he meets it, explored balls to feet scored Brier 0.215 ->
	# 0.202 (`tools/_pass_explore_probe.gd`, 25 matches) -- as well as with no
	# contest at all -- and a man standing where the ball is met still takes
	# it: priced 0.04-0.63 now, 17-30% of them arrived.
	# And he goes for it when he knows it is his: at the plant if he can see the
	# passer, at the strike if he cannot (`SimReceiving.announce`), so the man
	# with his back to the passer is charged the wind-up on top.
	var late := 0.0 if SimReceiving.warned_by(ctx, receiver, player, windup) else windup
	if space_met and into_space and runs_on:
		# Met on its road well short of its point, it is the ball to feet he
		# meets there, and the grass past him is nobody's question.
		var met := meeting(ctx, from, to, travel, windup, receiver, late)
		if SimConsts.horizontal_length(to - Vector3(met.x, 0.0, met.z)) > SPACE_MET_SHORT:
			return pass_success(ctx, player, from, to, travel, receiver, false, driven, bow, windup, false, aim_scale)
	var space: float
	# The through ball as one contest a defender: his best chance anywhere on
	# its road or at its point (`_cut_by_intercept`), where he has until the
	# receiver is there -- not the road and then the point again (`space`),
	# which charged the same centre-backs twice.
	var contest := one_contest and into_space and not runs_on
	# Where a through ball to feet is met (`feet_priced`), and where any ball to
	# feet is met for his race alone (`feet_time_at_meet`).
	var met_at := Vector4(INF, 0.0, INF, 0.0)
	var time_at := Vector4(INF, 0.0, INF, 0.0)
	if contest:
		space = 1.0
		_point_time = maxf(SimValueField.time_to_arrive(receiver, to, receiver.reaction + late) - windup, 0.0)
		_receiver = receiver
		_receiver_from = receiver.pos + SimConsts.horizontal(receiver.vel) * windup
		_receiver_to = to
	elif into_space:
		space = ctx.value.control_at_pass(
			ctx, to, player.team, travel + windup, receiver.id, player.id, true)
	else:
		var met := meeting(ctx, from, to, travel, windup, receiver, late)
		space = ctx.value.control_at_pass(ctx, Vector3(met.x, 0.0, met.z), player.team,
			met.w, receiver.id, player.id, false)
		if not runs_on:
			met_at = met
		elif feet_time_at_meet:
			time_at = met
	# The man marking the receiver of a ball into space is not at the point the
	# line above asks about. He is priced where the ball passes him: a ball led
	# along the run goes by the receiver's marker, and `lane_survival` charges
	# him there (`./run.sh control` block D, where `space` reads 0.95-1.00 and
	# the whole pass tracks the cut-outs). A second contest at the receiver's
	# feet charged him again, on the ball's flight capped at 1.8 s: in matches
	# it priced a ball at 0.02 whenever an opponent stood within a few metres
	# of a man about to run, and those balls arrived 57% of the time -- the
	# nearest opponent's distance barely moves what arrives (inside 1.5 m
	# 55-67%, beyond 5 m 61-81%).
	var at_point := space
	_dbg_meet = -1.0
	_dbg_beyond = -1.0
	if into_space and runs_on:
		space = run_on(ctx, player, from, to, travel + windup, receiver, space, late)
	if SimDecisionTally.calib_logging:
		debug_space = PackedFloat32Array([at_point, _dbg_meet, _dbg_beyond,
			1.0 if into_space else 0.0, travel + windup])
	# Whether the receiver is there when it is -- and only for a ball to feet.
	#
	# For a ball into space the two lines above and this one are the same question
	# asked twice about the same man. `control_at_time` floors every arrival at the
	# ball's journey and then weighs everyone who could be there against everyone
	# else; the receiver is on the passing side, so his own race is already inside
	# it, and a receiver who cannot get there is weighed at `exp(-(his time - the
	# ball's) / 0.42)`, which is nothing. Multiplying `in_time` on top squares a
	# term that is well under one for every ball worth playing in behind.
	#
	# It is the same mistake the through-ball branch found once before and fixed by
	# deleting the *other* copy of it -- the note is still up there in
	# `SimPassOptions.add_passes` -- and this is the half that survived. Measured on the losing
	# candidates: a through ball came back at 0.05 with `space` 0.47 and `in_time`
	# 0.59, while the ones the engine did play completed two times in three.
	#
	# A ball to feet keeps it, at the margin of a man already at or beside the
	# point, where the logistic reads near one. `space` now knows when the ball
	# turns up for both branches, so most of what this term said is inside it;
	# what it still owns is the receiver adjusting the last stride onto a lead
	# point, which the share-of-weights form cannot state about him alone.
	var in_time := 1.0
	var raced := met_at if not is_inf(met_at.x) else time_at
	if not into_space and not is_inf(raced.x):
		var at := Vector3(raced.x, 0.0, raced.z)
		if time_leg_reach:
			# He takes it with a leg, not standing on its line: his race is to
			# the edge of his reach of it, as the lane times the defender's.
			var toward := SimConsts.horizontal(receiver.pos - at)
			if toward.length() > 1e-3:
				at += toward / toward.length() * minf(SimConsts.CONTROL_RANGE, toward.length())
		in_time = _in_time(raced.w + 0.3 - SimValueField.time_to_arrive(receiver, at, receiver.reaction + late),
			SimConsts.horizontal_length(at - receiver.pos))
		if feet_time_either and (is_inf(met_at.x) or met_either) and in_time < 0.999 and space > 1e-3:
			# A stride late to the meeting, he takes it at its point -- if he is
			# in time there and nobody beats him to it. `space` above is the
			# meeting's; the share is folded into `in_time` so the product reads
			# space_meet * in_meet + (1 - in_meet) * space_point * in_point.
			var point_race := _in_time(travel + windup + 0.3
				- SimValueField.time_to_arrive(receiver, to, receiver.reaction + late),
				SimConsts.horizontal_length(to - receiver.pos))
			var point_space := ctx.value.control_at_pass(ctx, to, player.team, travel + windup,
				receiver.id, player.id, false)
			in_time = minf(in_time + (1.0 - in_time) * point_race * point_space / space, 1.0)
	elif not into_space:
		var receiver_time := SimValueField.time_to_arrive(receiver, to, receiver.reaction + late)
		in_time = _in_time(travel + windup + 0.3 - receiver_time,
			SimConsts.horizontal_length(to - receiver.pos))
	var distance := SimConsts.horizontal_length(to - from)
	var faced := SimStrikeModel.faced_line(player, to - from, windup)
	# The tail is left to `space`, which the one contest has not got: there
	# the lane runs the whole road, or the last six metres go unpriced.
	# A through ball to feet's lane stops where he meets it.
	var tail := 0.0 if contest else LANE_TAIL if into_space else FEET_TAIL
	if not is_inf(met_at.x):
		tail += SimConsts.horizontal_length(to - Vector3(met_at.x, 0.0, met_at.z))
	lane_for = receiver.id if receiver != null and not into_space else -1
	var lane := lane_survival(ctx, player, from, to, travel, tail, -1, bow,
		ctx.ballistics.ground_speed_for_time(distance, travel, ctx.env),
		SimStrikeModel.aim_sigma(ctx, player, player.attrs.passing, distance,
			SimStrikeModel.GROUND_AIM_BASE * aim_scale, faced), windup)
	lane_for = -1
	_point_time = -1.0
	_receiver = null
	# The driven ball is airborne over the middle of its journey, and that is the
	# whole football reason for hitting one (`docs/THE_FOOTBALL.md` 26). A leg put
	# in the lane takes a rolled ball and misses a driven one, so the interception
	# term is the one that has to know -- not the success as a whole, which is what
	# a scale factor on the outside would have done.
	#
	# It is a share of the way to a clear lane rather than a clear lane, because
	# the ball is only up for the middle of the flight: it leaves the floor and
	# sits back down onto it, and a man standing right in front of the striker or
	# right on the receiver can still take it.
	if driven and not (driven_by_road and SimChase.one_reach):
		lane = lerpf(lane, 1.0, SimDecision.DRIVEN_LANE)
	# The line is handed to the accuracy estimate, not just its length, so the ball
	# the passer would have to hit blind off his back foot is priced as the harder
	# ball it is. Without it the engine happily selects a pass it then scuffs, and
	# the facing model shows up only as passes going astray -- never as a player
	# choosing to turn, or to give it to the man he can see instead.
	var tolerance := pass_tolerance(distance) * (SPACE_TOLERANCE if into_space else 1.0)
	# A ball to feet a little off its line is a ball he steps across to: he
	# meets the struck road, not the aimed one (`SimReceiving.forecast_path`).
	if struck_reach and not into_space and distance > 1.0:
		var line := SimConsts.horizontal(to - from) / distance
		var across := Vector3(-line.z, 0.0, line.x)
		tolerance = maxf(tolerance, SimConsts.CONTROL_RANGE
			+ SimValueField.reach_in(receiver, across, travel + windup - receiver.reaction - late))
	# A ball into space is aimed at grass and a ball to feet is aimed at a man, so
	# only the first of them can be the wrong *length*. See `SimStrikeModel.LONG_NONE`.
	# On the body the wind-up leaves him with, not the one he has now
	# (`SimStrikeModel.faced_line`): the run-up turns him onto the line.
	var met_on_road := into_space and through_struck and not runs_on
	var struck := SimStrikeModel.execution_accuracy(ctx, player, player.attrs.passing, distance,
		SimStrikeModel.GROUND_AIM_BASE * aim_scale, tolerance, faced,
		SimStrikeModel.LONG_GROUND if into_space and not met_on_road else SimStrikeModel.LONG_NONE)
	# A ball along the floor has no `control` term. See `receiver_touch`: whether
	# the man takes it cleanly is not whether the ball reaches him, and it is
	# priced on what the pass is worth instead.
	# A ball into space that misses its mark is not a lost ball: it is a ball on
	# other grass, and it is priced there, over the scatter the strike has --
	# across the line as well as along it (`landed`, the lofted ball's rule).
	# Along it alone, with the miss across counted against a tolerance of 1.8
	# times a ball to feet's, six metres at twenty-three, a through ball the
	# runner met a stride to the side of at nine metres a second read as
	# delivered: said 0.6-0.9, arrived 38-52% (`tools/_pass_explore_probe.gd`,
	# 24). Charged as lost outright, it said 0.48 over six matches and arrived
	# 64%. To feet the miss is the ball running past a standing man, and the
	# pass to feet was already calibrated, so it stays as it was.
	var delivered := struck
	if feet_miss and not into_space and struck < 0.999 and distance > 1.0:
		# Missed, it is a ball on other grass: his, unless one of theirs gets
		# there first -- the race for a ball into space, where it lands.
		var sig := SimStrikeModel.aim_sigma(ctx, player, player.attrs.passing, distance,
			SimStrikeModel.GROUND_AIM_BASE * aim_scale, faced) * distance
		var line := SimConsts.horizontal(to - from) / distance
		var across := Vector3(-line.z, 0.0, line.x) * sig * SQRT3
		var kept := 0.0
		for v in [across, -across]:
			var at: Vector3 = to + v
			if ctx.pitch.in_bounds(at):
				kept += 0.5 * ctx.value.control_at_pass(ctx, keep_in_play(ctx, at), player.team,
					travel + windup, receiver.id, player.id, true)
		delivered = struck + (1.0 - struck) * kept
	elif into_space and space > 1e-4 and not met_on_road:
		delivered = clampf(landed(ctx, player, to, travel + windup, space,
			SimStrikeModel.aim_sigma(ctx, player, player.attrs.passing, distance,
				SimStrikeModel.GROUND_AIM_BASE * aim_scale, faced) * distance,
			SimStrikeModel.long_sigma(player, player.attrs.passing, distance,
				SimStrikeModel.LONG_GROUND)) / space, 0.0, 1.0)
	SimDecision.note_parts(space, in_time, lane, 1.0, delivered)
	return clampf(space * in_time * lane * delivered, 0.0, 0.99)


## The ball does not wait. A ball into space reaches its point rolling, and if
## he is not there it runs on, and whoever reaches it further along has it.
##
## `control_at_pass` could not see that. It is a share between the sides, so a
## man half a second late to grass nobody else is near still owned it -- his
## weight was small and theirs smaller -- while the defender five metres past
## the point, where the ball actually went, was pruned from the question as too
## far from it. Measured over twenty matches (`tools/_ground_forensic_probe.gd`):
## ground balls into space said 0.84 and arrived 73.5%, and a receiver late by
## half a second or more lost 32% of them against 2% for one a second early, on
## a `space` that moved 0.86 to 0.91 across the whole range. 377 of the 401
## balls lost at the arrival were never within reach of the man they were for;
## they were taken a median 40% of the pass's length beyond its point.
##
## So the arrival is two outcomes: he meets it at the point, priced as the race
## `_in_time` already runs for a ball to feet, or it runs on for `RUN_ON`
## seconds and whoever wins the grass it has got to by then has it. Nobody near
## the extension and he catches it up, which is what a late runner on an empty
## flank does; somebody there and it is his.
##
## That second contest is the neutral race (`control_at_time`), not the aimed
## one. The aimed contest gives the receiver the ball's destination for free
## because he knew it before it was struck; a ball that has beaten him to its
## point is loose, and he is reacting to it like everyone else. Asked as aimed,
## the grass past the point read 0.76 for the passing side on the balls he was
## late to, which arrived 66% of the time.
##
## His race to the point pays his reaction, unlike the aimed contest: the ball
## is led to where his run is going, and he adjusts to it once it is struck.
## Without the reaction the lateness stopped ordering the price at all.
##
## Not for the through ball (`runs_on` false). It is struck at his own pace
## along his line to a solved meeting point (`behind_aim`), so a stride late to
## its point is a ball he runs onto, which its aimed contest already prices.
## With the run-on it said 0.45 on balls that arrived 61%, from 0.59 and 63%.
static func run_on(ctx: SimContext, player: SimPlayer, from: Vector3, to: Vector3,
		ball_time: float, receiver: SimPlayer, at_point: float, late: float = 0.0) -> float:
	var meet := _in_time(ball_time - SimValueField.time_to_arrive(receiver, to, receiver.reaction + late),
		SimConsts.horizontal_length(to - receiver.pos))
	var line := SimConsts.horizontal(to - from)
	if meet >= 0.999 or line.length_squared() < 1e-6:
		return at_point
	var rolling := arrival_pace(ctx, line.length(), player.team)
	var past := keep_in_play(ctx, to + line.normalized() * rolling * RUN_ON)
	# Past it, the same race for the same ball (`SimValueField.space_race`):
	# the man it was played for knows it is coming.
	var beyond := ctx.value.control_at_pass(ctx, past, player.team, ball_time + RUN_ON, receiver.id, player.id, true) \
		if SimValueField.space_race else ctx.value.control_at_time(ctx, past, player.team, ball_time + RUN_ON, player.id)
	_dbg_meet = meet
	_dbg_beyond = beyond
	return lerpf(beyond, at_point, meet)


## Where and when the receiver of a ball to feet meets it, as the point in
## `xyz` and the ball's time in `w`: `SimReceiving.meet` on the line it is
## struck along, the function his legs run (`SimReceiving.steer`). Set if he
## can be, come in front of a man who could be there with it, and the point
## he is least late to when he cannot make any of it.
##
## Standing on the path, not a leg off it as the chase runs it
## (`SimChase.leg_point`): the contest asked there races his body to the same
## grass, and a meeting a leg early would hand him a race he then loses.
## `late` is the reaction he is charged beyond the decision.
static func meeting(ctx: SimContext, from: Vector3, to: Vector3, travel: float,
		windup: float, receiver: SimPlayer, late: float = 0.0) -> Vector4:
	var length := SimConsts.horizontal_length(to - from)
	if length < 1.0:
		return Vector4(to.x, 0.0, to.z, travel + windup)
	var speed := ctx.ballistics.ground_speed_for_time(length, travel, ctx.env)
	return SimReceiving.meet_line(ctx, receiver, from, to, speed, windup, late)


## Instrument scratch, read only when `SimDecisionTally.calib_logging` is on:
## `pass_success`'s arrival contest before the run-on, `run_on`'s `meet` and
## `beyond` (-1 when it did not run), whether the ball was into space, and the
## ball's time. `tools/_pass_explore_probe.gd` reads it off the candidate.
static var debug_space := PackedFloat32Array()
static var _dbg_meet := -1.0
static var _dbg_beyond := -1.0


## How long past its point a ball into space is followed: about a reaction and
## a stride, the lateness the arrival race is uncertain over.
const RUN_ON := 0.5


## How sure the receiver is of being where the ball is going. `margin` is the
## ball's journey less his own; `run` is how far he has to travel for it.
##
## The width was a flat 0.45 s, and a flat width is what made this a constant. A
## man standing on the spot the ball is rolled to has a margin of a second and a
## half, and a logistic never reaches one, so he was charged four per cent for a
## race he is not running -- on every pass in the match, in a term that could
## therefore never explain one.
##
## Measured over 358 played balls that resolved, `in time` came back at 0.96 on
## the ones that arrived and 0.99 on the ones that did not: a term that knew
## nothing, and leaned very slightly the wrong way. That is the signature of a
## constant, and `docs/DIAGNOSTICS.md` now names it as one.
##
## The width is the running instead. A race over no ground has no uncertainty in
## it; a race over twenty metres has most of a second, because a slip, a marker
## picking him up, or a stride misread is what the uncertainty in a race *is*, and
## none of it happens to a man who is already standing there.
static func _in_time(margin: float, run: float) -> float:
	var width: float = IN_TIME_WIDTH_FLOOR + run * IN_TIME_WIDTH_PER_M
	return clampf(1.0 / (1.0 + exp(-margin / width)), 0.0, 1.0)

const IN_TIME_WIDTH_FLOOR := 0.12
const IN_TIME_WIDTH_PER_M := 0.05



## How much of the far end of a lane belongs to the arrival rather than to the
## journey, for a ball played to feet.
##
## `LANE_TAIL` says the last defender is charged twice when the two halves of the
## pass model are divided exactly at the target -- he stands by it, so `space`
## counts him, and the last stride of the lane runs past him, so `lane_survival`
## counts him again. That was found and fixed for the ball into space and left at
## zero here, on the reasoning that nothing else had priced the man marking him.
## `control_at` is what prices him, and always was.
##
## It is shorter than `LANE_TAIL` because it is the range over which `control_at`
## actually has an opinion, and that is not the same range. A defender six metres
## off a target the receiver is standing on arrives a second and a half behind him
## and is weighed at `exp(-1.5 / 0.42)`, which is two per cent; at two metres he is
## weighed at a fifth, which is a real charge. Two metres is where the double count
## lives.
const FEET_TAIL := 2.0


## The shape of the interception along a lane: how sharp the line between a
## defender who gets a leg to it and one who does not, and how late he can be and
## still take it half the time.
##
## Read off `./run.sh control`, block B — one defender standing on the line,
## halfway along a 12 m pass, `l` metres to the side of it. The engine takes the
## ball 95% at half a metre, 82% at one, 55% at one and a half, 20% at two, 10%
## at three and never past four and a half. All three constants come off those
## rows, and they go stale when the engine's defender does: the previous fit
## (0.29 late, 0.125 wide) was made against an engine that cut 98% at one and a
## half and 82% at two, and once the engine stopped doing that the model was
## calling every threaded ball a certainty the other way — probed on
## `through-ball`, `lane` read 0.000-0.005 on every ball in behind, so the act
## was generated, priced at succ 0.01, and never once won. Too harsh is the same
## bug as too generous: the model saying something the engine does not do.
##
## `LANE_TAU` is the width the transition actually has. `LANE_LATE` is the
## centre — a defender level with the ball no longer takes it far more often
## than half the time, so the lateness credit is gone.
##
## Fitted 2026-08-25, the seven rows read 0.07, 0.18, 0.51, 0.72, 0.91, 0.98,
## 0.99 against a ball kept 0.05, 0.18, 0.45, 0.80, 0.90, 1.00, 1.00.
##
## Refitted 2026-10-22 (0.16 wide, 0.0 late before): the engine's defender had
## sharpened -- block B cut 100% at half a metre and one, 68% at one and a
## half, 28% at two and never from three -- and the old width priced 0.24,
## 0.34, 0.56, 0.72, 0.87, so a defender three metres off a line still cost a
## pass a tenth, and several such men compounded into the matches' cheap
## passes arriving two times in three. Now 0.03, 0.11, 0.40, 0.73, 0.97, 0.99.
## Over ten matches ground passes said 0.80 -> 0.82 against 0.89 arrived.
##
## `AIMED_STEP_IN` in `SimValueField` is the same measurement one factor along,
## and the two say opposite-looking things for one reason: at the *end* of a pass
## the receiver is standing on the ball and a defender has to beat him to it,
## while *along* it there is nobody in the way and a defender only has to reach
## it. The same bench measures both, and it should be re-read when the defensive
## pass lands.
const LANE_TAU := 0.06
const LANE_LATE := 0.08
## Experiment knobs for the refit `LANE_TAU`'s note asks for when the engine's
## defender changes: the width and centre the lane is read at. The constants
## by default.
static var lane_tau := LANE_TAU
static var lane_late := LANE_LATE
## And what being well placed is worth, as time rather than as odds: the gap
## in effective arrival between a defender who reads it and one who does not.
## No act reads it; with `SimDuel.position_read` the lane reads the act's
## instead (`SimDuel.read_head`), and with `SimMovement.position_station` the
## man where his positioning has him; either way this is not charged.
const LANE_POSITION := 0.08


static func _lane_position(o: SimPlayer) -> float:
	if SimDuel.position_read or SimDuel.read_windup or SimMovement.position_station:
		return 0.0
	return lerpf(-LANE_POSITION, LANE_POSITION, o.attrs.positioning)
## A leg on the ball before it has left the striker's reach (`foot_cut`): the
## lane model's cap, since the contact rule gives it to him.
const FOOT_CUT := 0.995


## What the receiver's first touch is worth, as a discount on the ball rather than
## on its arrival.
##
## This was the `control` factor of `pass_success`, `lerpf(0.72, 0.99, ...)`, and
## it was in the wrong model. A pass in this engine completes when a teammate
## reaches the ball, whatever he then does with it -- `SimDuel._resolve_pass_outcome`
## is the whole rule -- so a first touch cannot decide whether the pass arrives,
## and the term was a flat fourteen per cent charged against an event the match
## never produces. The instrument said so plainly: 0.86 on the balls that arrived
## and 0.85 on the ones that did not, a spread of one point.
##
## What it prices is real and stays, one model along. A man who cannot take it
## cleanly is worth less to give it to, because less of the position he is put in
## survives his first touch -- and *that* the engine does simulate, in
## `SimReceive.first_touch`. So it is a bias on the value of the ball, where it
## changes which man gets picked without claiming the pass will not get there.
##
## The aerial branch keeps its own version and should: `lofted_success`'s
## `aerial` term is whether he wins the header, and losing a header is the other
## side heading it, which is exactly the pass failing to arrive.
##
## It was `lerpf(0.72, 0.99, first_touch)`: the man's skill and nothing about
## the ball or the moment. Now it is the touch the reception will take
## (`SimReceive.touch_quality` at `touch_difficulty`), at the pace the ball
## arrives against him and with the time he will have once it does
## (`receiver_time`), and what a poor touch costs is charged by that time: in
## open grass a heavy touch runs a metre further and he collects it, so only
## `SimDecision.CARRY_SKILL_FLOOR` of the loss is charged -- the carry's own
## rule -- and on a man about to be closed down all of it is. So the free man
## is the one worth finding, a firm ball is dearer to give to a poor receiver,
## and the driven ball pays for its pace here rather than through a flat tax.
## The most a touch can take off the ball's worth: `TOUCH_LOSS` at a quality of
## zero on a man shut down, the old floor of 0.72.
const TOUCH_LOSS := 0.28
## Past this an opponent cannot be the first to the receiver inside
## `SimContext.TIME_OPEN` of the arrival.
const RECEIVER_TIME_RANGE := 30.0


static func receiver_touch(ctx: SimContext, passer: SimPlayer, receiver: SimPlayer, point: Vector3,
		arrive: float, pace: float) -> float:
	var closed := SimContext.closed_by_time(receiver_time(ctx, passer, point, arrive))
	var skill: float = receiver.attrs.first_touch * lerpf(0.75, 1.0, receiver.attrs.technique)
	var quality := SimReceive.touch_quality(skill, SimReceive.touch_difficulty(pace, 0.0, 0.0, closed))
	return 1.0 - TOUCH_LOSS * (1.0 - quality) * lerpf(SimDecision.CARRY_SKILL_FLOOR, 1.0, closed)


## The time the receiver will have once the ball reaches `point`, `arrive`
## seconds after the decision: the first opponent the passer knows of who can
## be on him there, less the ball's journey. `SimContext.time_free`'s question,
## asked of the arrival.
static func receiver_time(ctx: SimContext, passer: SimPlayer, point: Vector3, arrive: float) -> float:
	var soonest := INF
	for oid in ctx.opponent_ids(passer.team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		var seen := SimPerception.believed_pos(ctx, passer, o)
		if SimConsts.horizontal_length(seen - point) > RECEIVER_TIME_RANGE:
			continue
		soonest = minf(soonest, SimValueField.time_to_arrive_from(o, seen, point, o.reaction))
	return soonest - arrive


## The pace the ball meets him at: a man running onto a ball in space takes it
## at the difference between the two.
static func meeting_pace(receiver: SimPlayer, pace: float, into_space: bool) -> float:
	if not into_space:
		return pace
	return absf(pace - SimConsts.horizontal_length(receiver.vel))


## How far off a pass can land and still be a pass. A longer ball gives the
## receiver more time to adjust to a poor one.
static func pass_tolerance(distance: float) -> float:
	return 2.0 + distance * 0.06


## How much more room a ball played into space has to land in than one to feet.
##
## The same mistake `AERIAL_TOLERANCE` names, in the other branch of the same
## function, and found the same way. `execution_accuracy` asks whether the ball
## lands inside a tolerance, and the tolerance was a standing receiver's for
## both. A ball played in behind is not aimed at a boot: it is aimed at grass a
## man is already running onto at six or seven metres a second, and two metres
## long is a better through ball rather than a failed one.
##
## Measured on the balls the engine actually played, seed 7 at ten minutes, the
## through ball's `struck` came back at 0.72 against 0.90 for a pass to feet --
## and the model priced those same balls at 0.29 while 65% of them arrived. Every
## other kind sits at 1.3 to 1.5 times its own claim; the through ball sat at
## 2.2. `said` against `completed` in the diagnose block is that measurement.
##
## The number is `AERIAL_TOLERANCE`'s, and for the same reason rather than by
## borrowing it: a receiver at a sprint covers about three metres in the time he
## has to adjust, which on a twenty-five metre ball is the 3.5 m tolerance again.
const SPACE_TOLERANCE := 1.8


## How much more room a ball in the air has to land in than one along the floor.
##
## No longer read by the model, which prices the air over where the ball lands
## (`landed`) rather than inside a tolerance; `tools/strike_bench.gd` still
## prints the in-tolerance rate with it. The history below is why it existed.
##
## `execution_accuracy` asks whether the ball lands inside a tolerance, and the
## tolerance was a rolled ball's for both. It is not the same question. A ball
## rolled at a man's feet either arrives at his feet or runs past him; a ball
## dropped near him hangs long enough to be walked onto, and he can attack it from
## a good deal further away than he can reach with a foot. Nobody heads a ball
## from exactly where they were standing when it was struck.
##
## Measured, the model was pricing the difference the wrong way round. The `struck`
## term for a lofted ball came back at 0.35 and for a cross at 0.34, against 0.82
## for a ground pass -- and lofted balls were the best rejected option 403 times in
## ten minutes while the ones that got played completed at 50 to 59%. The larger
## aim error a lofted ball is struck with is real and stays; what was wrong was
## measuring it against a target the size of a man's boot.
const AERIAL_TOLERANCE := 1.8


## `windup` is the strike's wind-up: the ball comes down that much later.
## `aim_scale` as `pass_success`'s. `onto` is the ball flighted onto its man
## (`SimTouch.loft_onto`): down at `to` after `flight`, not short of it.
static func lofted_success(ctx: SimContext, player: SimPlayer, to: Vector3, flight: float, receiver: SimPlayer, kind: int = SimDecision.Action.LOFTED_PASS, windup: float = 0.0, aim_scale: float = 1.0, onto: bool = false) -> float:
	# A ball in the air cannot be cut out along the ground, but it is harder to
	# control and easier to attack in the air.
	# The ball is aimed at a man, so the contest at the drop is the one an aimed
	# ball is priced with: another body takes it only by getting in front of it
	# (`control_at_pass`), not by drawing level in a neutral race to the grass.
	# The race is what the ground pass stopped using and was calibrated by;
	# kept for the air it read 0.62 on the lofted balls that arrived and 0.58 on
	# the ones that did not, and 0.39 against 0.38 for the cross.
	var arrival := ctx.value.control_at_pass(ctx, to, player.team, flight + windup,
		receiver.id, player.id, true, onto and hung_arrival)
	var aerial: float = lerpf(0.55, 0.95, (receiver.attrs.heading + receiver.attrs.jumping) * 0.5)
	var distance := SimConsts.horizontal_length(to - ctx.ball.pos)
	# The skill the ball is *struck* with. `SimTouch.lofted_pass` hits a cross with
	# `crossing` and this priced every one of them with `passing`, so a winger who
	# can cross and cannot pass was talked out of the ball he is in the side for,
	# and a passer who cannot cross was talked into it. Link 1 of the chain: an
	# attribute that never reaches the ball it belongs to.
	var skill: float = player.attrs.crossing if kind == SimDecision.Action.CROSS else player.attrs.passing
	# How flat this particular ball is, so a hung cross is not charged the whipped
	# one's scatter. A lofted pass has one flight and asks for the default.
	var whip := SimStrikeModel.cross_whip_share(distance, flight) if kind == SimDecision.Action.CROSS else 1.0
	# Where the ball comes down, which is not where it was aimed. It was priced
	# as a hit or a miss against a tolerance -- inside 1.8 times a ground ball's,
	# seven metres at thirty, counted as delivered at the aim point -- with only
	# the miss along the line priced where it landed. The ball lands a median
	# 4.9 m off its aim at thirty-odd metres, either side, and the man it is for
	# has to go and win it there like anyone else: at the drop he was a median
	# 7.6 m from it and an opponent nearer in most of the balls lost, while the
	# model said 0.86 for balls that arrived 69% (`tools/_pass_explore_probe.gd`,
	# 24). So who wins it is averaged over the scatter the strike has
	# (`aim_sigma` across the line, `long_sigma` along it), the lane's rule for
	# the ball on the floor (`lane_survival`): the aimed contest where it was
	# meant to land, the neutral race where it does not.
	var faced := SimStrikeModel.faced_line(player, to - ctx.ball.pos, windup)
	var axis := SimStrikeModel.LONG_AIR_CROSS if kind == SimDecision.Action.CROSS else SimStrikeModel.LONG_AIR
	if onto:
		axis = SimStrikeModel.LONG_AIR_ONTO
	var aim_error: float = SimStrikeModel.aim_sigma(ctx, player, skill, distance, SimStrikeModel.AIR_MODEL_AIM_BASE * aim_scale, faced)
	var sig_lat: float = aim_error * distance
	var sig_long := SimStrikeModel.long_sigma(player, skill, distance, axis, whip)
	if SimStrikeModel.long_reads_aim:
		# What the moment adds to his aim it adds to the launch angle, and
		# that is length: to where this flight touches down.
		var down := distance
		var down_flight := flight
		if kind == SimDecision.Action.LOFTED_PASS and not onto:
			down = distance * (1.0 - SimTouch.LOFT_RUNON_SHARE)
			down_flight = SimStrikeModel.lofted_flight(down)
		sig_long = SimStrikeModel.with_aim_length(sig_long, aim_error,
			SimStrikeModel.calm_sigma(player, skill, distance, SimStrikeModel.AIR_MODEL_AIM_BASE), distance, down, down_flight,
			SimStrikeModel.CROSS_ELEVATION_SCALE if kind == SimDecision.Action.CROSS else 1.0)
	# A hung ball's way down is asked where it comes down (`drop_where_lands`).
	var hung_down := onto and drop_where_lands and rising_scatter and lofted_drop
	var lands := 0.0
	var far_end := 0.0
	if hung_down:
		var both := _landed_down(ctx, player, to, flight, windup, arrival, sig_lat, sig_long, receiver)
		lands = both.x
		far_end = both.y
	else:
		lands = landed(ctx, player, to, flight + windup, arrival, sig_lat, sig_long)
	# Reported as the share of the aim point's worth that survives the scatter, so
	# the `struck` column still says how well the ball was hit and the five factors
	# still multiply out to the number the softmax was handed.
	var delivered: float = clampf(lands / maxf(arrival, 1e-4), 0.0, 1.0)
	# The two terms a ground ball has and this one does not come back as 1.0
	# rather than as a gap. The receiver's head only matters where somebody else goes up with him:
	# the share of the drop he does not already own. Charged on every ball it
	# was a constant -- 0.77 on the lofted balls that arrived and 0.76 on the
	# ones that did not, over six matches -- and with the passer's skill charged
	# a second time on top of the strike's own scatter, which already reads it, the
	# model said 0.36 for balls that arrived 65% of the time.
	var contested := aerial_contest(arrival, aerial)
	var rising := 1.0
	# The flight the strike actually makes: a lofted pass touches down short
	# of its aim and runs on (`SimTouch.LOFT_RUNON_SHARE`), lower and flatter
	# than a ball landed on it.
	var air_to := to
	var air_flight := flight
	if kind == SimDecision.Action.LOFTED_PASS and not onto and (lofted_body or lofted_drop):
		var whole := SimConsts.horizontal(to - ctx.ball.pos)
		air_to = ctx.ball.pos + whole * (1.0 - SimTouch.LOFT_RUNON_SHARE)
		air_flight = SimStrikeModel.lofted_flight(whole.length() * (1.0 - SimTouch.LOFT_RUNON_SHARE))
	if hung_down:
		# The way up over the scatter of its climb, as below; the way down
		# where it lands, as a share of who wins it there.
		var up := 1.0
		if lofted_body:
			var pitch := SimStrikeModel.aim_sigma(ctx, player, skill, distance,
				SimStrikeModel.AIR_MODEL_AIM_BASE * aim_scale, faced) * SimStrikeModel.ELEVATION_SHARE
			var spread := sqrt(pow(SimStrikeModel.weight_sigma(player, skill) * SimTouch.LOFT_WEIGHT_SCALE, 2.0)
				+ pow(pitch * 2.0 * distance / (9.81 * flight * flight), 2.0))
			up = 0.0
			for node in SCATTER_NODES:
				up += node.y * _rising_survival(ctx, player, to,
					flight * maxf(1.0 + node.x * spread, RISING_SCATTER_FLOOR), windup)
		rising = up * far_end / maxf(lands, 1e-4)
	elif rising_scatter and (lofted_body or lofted_drop):
		# Over the strike's own scatter of the ball's climb, as `landed` is
		# over where it comes down: the weight and the elevation error, as a
		# share of the vertical speed the solved flight has.
		var air_d := SimConsts.horizontal_length(air_to - ctx.ball.pos)
		var pitch := SimStrikeModel.aim_sigma(ctx, player, skill, distance,
			SimStrikeModel.AIR_MODEL_AIM_BASE * aim_scale, faced) * SimStrikeModel.ELEVATION_SHARE
		var spread := sqrt(pow(SimStrikeModel.weight_sigma(player, skill) * SimTouch.LOFT_WEIGHT_SCALE, 2.0)
			+ pow(pitch * 2.0 * air_d / (9.81 * air_flight * air_flight), 2.0))
		rising = 0.0
		for node in SCATTER_NODES:
			var f := air_flight * maxf(1.0 + node.x * spread, RISING_SCATTER_FLOOR)
			rising += node.y * _flight_survival(ctx, player, air_to, f, windup, receiver)
	else:
		if lofted_body:
			rising = _rising_survival(ctx, player, air_to, air_flight, windup)
		if lofted_drop:
			rising *= _drop_survival(ctx, player, air_to, air_flight, windup, receiver)
	SimDecision.note_parts(arrival, 1.0, rising, contested, delivered)
	return clampf(arrival * contested * delivered * rising, 0.0, 0.97)


## Experiment switch: a ball in the air is still low for its first metres, and
## a body standing there takes it (`body_block`, the ground lane's own), over
## the stretch before it climbs past `RISING_CLEAR`. The keep-ball drills lose
## a lofted ball priced 0.91 four times in ten, a quarter of them off a body
## at the boot. On since 2026-10-19; false is the engine before it.
static var lofted_body := true
## A ball still under a leaping head is still his, and a head reaches across
## the line as a leg does: for the man it takes his reaction to get to
## (`SimDuel.head_reacts`). Nearer the boot than that it is his only where it
## runs into his body, the line's own width and no higher than he stands
## (`RISING_BODY`).
const RISING_CLEAR := 2.6
const RISING_WIDTH := 0.9
const RISING_BODY := 1.8
## Experiment switch: the drop is contested along the ball's way down, not
## only at its spot. Over the stretch where it falls through `DROP_REACH` (a
## header with a leap), each opponent's best margin to be under it before it
## passes (`SimChase.intercept_time`'s question), shared by heading with the
## man it is for where he can be there too. The drills lose a fifth of lofted
## balls to an opponent's header. On since 2026-10-19; false is the engine before it.
static var lofted_drop := true
const DROP_REACH := 2.6
const DROP_TAU := 0.12
const DROP_STATIONS := 8


## Experiment switch: a lofted ball's flight past the bodies under it
## (`lofted_body`, `lofted_drop`) is averaged over the strike's own scatter
## of its climb -- `SimStrikeModel.perturb`'s weight and elevation error --
## rather than asked of the solved flight alone. A thirty-metre ball touches
## down at about twenty-two after 1.56 s, which peaks at about 3.0 m, so a
## strike one sigma low never clears a jumping head. Off, the receive drill's
## lofted balls from 30 m read 0.97-1.00 through their flight and were taken
## in it 30% of the time, peaking 1.1-2.5 m where the ones kept peaked
## 2.6-7 m. On since 2026-10-26; false is the engine before it.
static var rising_scatter := true
## Three-point Gauss-Hermite: (node in sigmas, weight).
const SCATTER_NODES: Array[Vector2] = [Vector2(-SQRT3, 1.0 / 6.0), Vector2(0.0, 2.0 / 3.0), Vector2(SQRT3, 1.0 / 6.0)]
## The shortest flight, as a share of the solved one, the scatter is asked at.
const RISING_SCATTER_FLOOR := 0.4


## The bodies under a lofted ball on its way up and down, as `lofted_body`
## and `lofted_drop` ask them.
static func _flight_survival(ctx: SimContext, player: SimPlayer, to: Vector3, flight: float, windup: float,
		receiver: SimPlayer) -> float:
	var out := 1.0
	if lofted_body:
		out = _rising_survival(ctx, player, to, flight, windup)
	if lofted_drop:
		out *= _drop_survival(ctx, player, to, flight, windup, receiver)
	return out


## Experiment switch: a hung ball's way down (`_drop_survival`) is asked
## where the ball comes down, over the strike's scatter, as who wins it is
## (`landed`), not at its aim alone. The duel under the aim was charged to
## every ball: a 47 m ball to a man with one of theirs 14 m off read 0.5 on
## its way down and 0.42 in all, and was kept 0.61, because a 0.6 passer lands
## it a median 9 m from the aim and there is no duel there; struck with no
## error it was kept 0.46 (`tools/_flank_drill.gd --force far --press 8`).
## On since 2026-12-06; false is the engine before it.
static var drop_where_lands := true


## `landed` for a hung ball, with the way down asked at each point it may
## come down: x is who wins it over the scatter, y the same with each point's
## share times the ball getting down to it.
##
## Nine points, by where the ball does land: a quarter of them inside
## three-quarters of a sigma of the aim, and that is the aim's share; the ring
## out to a sigma and a half at `HUNG_NEAR` on each axis; the rest at
## `HUNG_FAR` on the diagonals. `landed`'s five give the aim half, which is
## right where the ground round it is all one thing and wrong for an aim
## picked as the one good spot among bodies: a ball hung from halfway onto a
## run into the box read 0.68 and was kept 0.27, a median 12 m from its aim
## (`tools/_flank_drill.gd`, 1200 unforced, the 120 it picked).
const HUNG_AIM := 0.25
const HUNG_NEAR := 1.1
const HUNG_NEAR_SHARE := 0.1075
const HUNG_FAR := 1.52
const HUNG_FAR_SHARE := 0.08


static func _landed_down(ctx: SimContext, player: SimPlayer, to: Vector3, flight: float, windup: float,
		arrival: float, sig_lat: float, sig_long: float, receiver: SimPlayer) -> Vector2:
	var line := SimConsts.horizontal(to - ctx.ball.pos)
	var down := _drop_survival(ctx, player, to, flight, windup, receiver) \
		* (1.0 - _keeper_claims(ctx, player, to, flight))
	if line.length_squared() < 1e-6:
		return Vector2(arrival, arrival * down)
	var along := line.normalized() * sig_long
	var across := Vector3(-line.z, 0.0, line.x).normalized() * sig_lat
	var won := HUNG_AIM * arrival
	var got := HUNG_AIM * arrival * down
	for k in 8:
		var at := to
		var share := HUNG_NEAR_SHARE
		if k < 4:
			at += (along if k < 2 else across) * (HUNG_NEAR if k % 2 == 0 else -HUNG_NEAR)
		else:
			share = HUNG_FAR_SHARE
			at += along * (HUNG_FAR if k % 2 == 0 else -HUNG_FAR) + across * (HUNG_FAR if k < 6 else -HUNG_FAR)
		# Over a line it is their restart (`landed`).
		if not ctx.pitch.in_bounds(at):
			continue
		at = keep_in_play(ctx, at)
		var his := ctx.value.control_at_time(ctx, at, player.team, flight + windup, player.id)
		won += share * his
		got += share * his * _drop_survival(ctx, player, at, flight, windup, receiver) \
			* (1.0 - _keeper_claims(ctx, player, at, flight))
	return Vector2(won, got)


## Their goalkeeper's claim of a ball hung to come down at `at`
## (`SimKeeper._claim_target`'s first half): inside his area, and there before
## it drops into his hands, it is his whoever else is under it. The arrival
## contest asked this as a step in front, which a hung ball does not have
## (`hung_arrival`).
static func _keeper_claims(ctx: SimContext, player: SimPlayer, at: Vector3, flight: float) -> float:
	var keeper: SimPlayer = ctx.teams[SimConsts.other_team(player.team)].keeper()
	if keeper == null or not keeper.on_pitch or not ctx.pitch.in_own_penalty_area(keeper.team, at):
		return 0.0
	# When it is down to his hands, from the strike.
	var vy := 9.81 * flight * 0.5
	var high := SimKeeper.CLAIM_HEIGHT * lerpf(0.8, 1.2, keeper.attrs.command)
	var disc := vy * vy - 2.0 * 9.81 * high
	var t := flight * 0.5 + (sqrt(disc) / 9.81 if disc > 0.0 else 0.0)
	var his := SimValueField.time_to_arrive(keeper, Vector3(at.x, 0.0, at.z), SimValueField.reaction_of(keeper) * 0.6)
	return 1.0 / (1.0 + exp(-(t - his) / DROP_TAU))


## Experiment switch: a ball hung onto its man (`SimTouch.loft_onto`) is not
## one an opponent steps in front of where it lands. The arrival contest gave
## the landing outright to any of theirs who could be there `SimValueField
## .AIMED_STEP_IN` before the ball, which under 2.8 s of flight is every man
## within fifteen metres, and the way down (`_drop_survival`) then charged the
## same man again for the header: the far ball forced in `tools/_flank_drill
## .gd` was priced 0.21 and kept 0.61, its space 0.44 with the nearest of
## theirs 14 m off. On, he is no earlier there than the ball, and what he does
## under it is the drop's to price. False is the engine before it.
static var hung_arrival := true


## Experiment switch: the men under a lofted ball's drop run from its strike.
## A ball in the air is news to nobody before it is struck (`SimReceiving
## .announce` tells of a ground pass alone), and the price gave each of them
## the wind-up as well: under a 47 m ball hung for 2.9 s after a 0.45 s
## wind-up, one of theirs 15.9 m from the drop read as under it 0.37 s early,
## and with theirs 12-16 m from where it came down our man took 78% of first
## touches, 58% on his chest (`tools/_flank_drill.gd --force far --press 8`,
## 600). False is the engine before it.
static var drop_from_strike := true
## Scratch: its man's lateness at each station of the drop.
static var _drop_late := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])


static func _drop_survival(ctx: SimContext, player: SimPlayer, to: Vector3, flight: float, windup: float,
		receiver: SimPlayer) -> float:
	var from := ctx.ball.pos
	var line := SimConsts.horizontal(to - from)
	var d := line.length()
	if d < 4.0 or flight <= 0.0:
		return 1.0
	var dir := line / d
	var vx := d / flight
	var g := 9.81
	var vy := g * flight * 0.5
	# Where it comes back down through the reach of a leap.
	var disc := vy * vy - 2.0 * g * DROP_REACH
	var start := 0.0
	if disc > 0.0:
		start = vx * (vy + sqrt(disc)) / g
	var lead := 0.0 if drop_from_strike else windup
	var r_time := SimValueField.time_to_arrive(receiver, Vector3(to.x, 0.0, to.z), 0.0)
	var r_margin := flight + lead - r_time
	var r_air: float = (receiver.attrs.heading + receiver.attrs.jumping) * 0.5
	# How late its man would be at each station on the way down.
	var second := SimDefending.close_second and r_margin > 0.0
	if second:
		for k in DROP_STATIONS:
			var x := lerpf(start, d, (float(k) + 0.5) / float(DROP_STATIONS))
			var at := from + dir * x
			_drop_late[k] = SimValueField.time_to_arrive(receiver, Vector3(at.x, 0.0, at.z), 0.0) - (x / vx + lead)
	var survival := 1.0
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		if o.dist_to(to) > d + 10.0:
			continue
		var best := -INF
		# The same short of the man it is for: a ball this one meets on its
		# way, where its man cannot be to meet it too. Where both can, it is
		# the one ball (`SimDefending.SECOND_SAME_SPOT`).
		var short := -INF
		for k in DROP_STATIONS:
			var x := lerpf(start, d, (float(k) + 0.5) / float(DROP_STATIONS))
			var at := from + dir * x
			var t := x / vx + lead
			var margin := t - SimValueField.time_to_arrive(o, Vector3(at.x, 0.0, at.z), SimValueField.reaction_of(o))
			best = maxf(best, margin)
			if second:
				short = maxf(short, minf(margin, _drop_late[k]))
		var there := 1.0 / (1.0 + exp(-best / DROP_TAU))
		if there < 0.02:
			continue
		var o_air: float = (o.attrs.heading + o.attrs.jumping) * 0.5
		# Under it first wins it outright; under it together, the leap decides.
		var first := 1.0 / (1.0 + exp(-(best - r_margin) / DROP_TAU))
		var duel: float = o_air / maxf(o_air + r_air, 0.01)
		var taken := there * lerpf(duel, 1.0, first)
		# Clearly second under it where it lands, and not there to meet it
		# short of the man, he closes him and does not go up
		# (`SimDefending.close_second`, the act's own margins).
		if second and SimDefending.box_lane_weight(ctx, o.team, to) < 1.0:
			var spare := flight + lead \
				- SimValueField.time_to_arrive(o, Vector3(to.x, 0.0, to.z), SimValueField.reaction_of(o))
			taken *= 1.0 - SimDefending.second_by(r_margin - spare, spare) \
				* (1.0 - SimDefending.box_lane_weight(ctx, o.team, to)) \
				* (1.0 - 1.0 / (1.0 + exp(-short / DROP_TAU)))
		survival *= 1.0 - taken
	return survival


static func _rising_survival(ctx: SimContext, player: SimPlayer, to: Vector3, flight: float, windup: float) -> float:
	var from := ctx.ball.pos
	var line := SimConsts.horizontal(to - from)
	var d := line.length()
	if d < 1.0 or flight <= 0.0:
		return 1.0
	var dir := line / d
	var vx := d / flight
	var g := 9.81
	var vy := g * flight * 0.5
	var low := d
	var disc := vy * vy - 2.0 * g * RISING_CLEAR
	if disc > 0.0:
		low = minf(vx * (vy - sqrt(disc)) / g, d)
	var body := d
	disc = vy * vy - 2.0 * g * RISING_BODY
	if disc > 0.0:
		body = minf(vx * (vy - sqrt(disc)) / g, d)
	var survival := 1.0
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		var taken := 0.0
		if SimDuel.head_reacts:
			# Into his body with no reaction asked, or under his head once
			# his reaction from the strike has run.
			taken = maxf(body_block(ctx, o, from, dir, body, 0.0, windup, BODY_LINE, vx),
				body_block(ctx, o, from, dir, low, 0.0, windup, RISING_WIDTH, vx, SimValueField.reaction_of(o)))
		else:
			taken = body_block(ctx, o, from, dir, low, 0.0, windup, RISING_WIDTH, vx)
		# And the man on the boot during the wind-up, as a ball on the floor
		# is charged (`foot_cut`): a lofted ball's backlift is the longest.
		taken = maxf(taken,
			foot_cut(o, carried(o, windup), from, dir, foot_takes(ctx, player, o)))
		if press_windup and windup > 0.0:
			taken = maxf(taken, press_cut(o, from, windup, press_takes(ctx, player, o), ctx, player))
		survival *= 1.0 - taken
	return survival


## The aerial ability's share of a lofted ball's success: nothing where the drop
## is his, all of `aerial` where it is at best an even contest.
static func aerial_contest(arrival: float, aerial: float) -> float:
	return lerpf(1.0, aerial, clampf(2.0 * (1.0 - arrival), 0.0, 1.0))


## Who wins a ball in the air, averaged over where it comes down: `arrival` at
## the aim with half the weight, the neutral race (`control_at_time`) at
## `SQRT3` sigmas either side of it across the line and along it with an
## eighth each -- the two-dimensional three-point Gauss-Hermite with its
## corners folded into the centre, five queries rather than nine.
##
## Along the line the two misses are not the same miss: a ball hit short drops
## among the bodies it was aimed at, one hit long clears them and runs on,
## which for a cross is the keeper's or the byline's. Both are asked.
static func landed(ctx: SimContext, player: SimPlayer, to: Vector3, flight: float, arrival: float,
		sig_lat: float, sig_long: float) -> float:
	var line := SimConsts.horizontal(to - ctx.ball.pos)
	if line.length_squared() < 1e-6:
		return arrival
	var along := line.normalized()
	var across := Vector3(-along.z, 0.0, along.x)
	var off := 0.0
	for v in [along * sig_long, -along * sig_long, across * sig_lat, -across * sig_lat]:
		# A miss over a line is their restart, not grass nearer the middle:
		# clamped back in, it was priced as a contest it never is
		# (`docs/INVARIANTS.md`, clamping a point hides that it was outside).
		var at: Vector3 = to + v * SQRT3
		if not ctx.pitch.in_bounds(at):
			continue
		off += ctx.value.control_at_time(ctx, keep_in_play(ctx, at), player.team, flight, player.id)
	return 0.5 * arrival + 0.125 * off


const SQRT3 := 1.7320508


## How much of the far end of a lane belongs to the destination rather than to
## the journey, for a ball played into space.
##
## The two halves of a pass model divide at the target: `control_at_time` prices
## who owns the place it is going, `lane_survival` prices getting there. Drawing
## that line exactly at the target charges the last defender twice -- he is stood
## by the target, so he counts in the first, and the last stride of the lane runs
## past him, so he counts again in the second. Six metres is about what
## `CONTROL_TAU` is already weighing at the far end.
const LANE_TAIL := 6.0


## Probability no opponent intercepts along the line. Only opponents actually
## near the line are considered, which keeps this cheap.
##
## `tail` is how much of the far end to leave to the destination model:
## `LANE_TAIL` for a ball into space, `FEET_TAIL` for one to feet. Neither is zero,
## and the note that said a ball to feet had nothing else pricing the man marking
## him was wrong -- `control_at` prices him, and always did.
## `ignore_id` is the man the act is *about*, and there is exactly one caller
## that has one: the knock past a defender. He is priced twice otherwise, once
## as the race in `_escape_value` and once as a leg in the lane here, and the
## two are the same man in the same act -- the whole point of a take-on is that
## he is in the way. `control_at_time` already takes him as its `ignore_id` for
## this reason; this term was the one that missed the convention.
##
## Measured before it did (`./run.sh replay --scenario take-on --seed 4001
## --tick 1`): the knock up the line came back `succ 0.02` against a settling
## touch's 0.40, with the full-back 2.2 m in front of the ball and 0.8 m off its
## line -- charged at almost a certainty here, so the take-on could not be worth
## anything however the rest of it was priced. 84% of trials ended `lost` and
## none in a goal (`docs/THE_FOOTBALL.md` 45).
## `bow` is the mid-chord offset of a curled ball's path in metres, signed
## positive toward the passer's left -- `SimBallistics.curl_bow`'s convention.
## Zero is the straight ball every caller priced before the bend existed.
## `speed` is the launch speed of a struck ball, and each man is raced against
## the time it takes to roll to him (`SimBallistics.ground_travel_time`); zero
## is a touch timed evenly along its journey, for the carries. The wind-up is
## not his: nothing sends a man to the lane before the ball is struck, and his
## reaction runs from the strike (`SimDuel.ball_news_age`), so the wind-up
## delays his start exactly as much as the ball's.
##
## `sigma` is the strike's own aim error in radians (`SimStrikeModel.aim_sigma`),
## and with it the lane is priced over the ball that is struck rather than the
## line that is aimed: the survival along each of three struck lines, weighted
## as a normal draw of the error (Gauss-Hermite). Every defender is judged
## against the same line, which is the point. Priced on the aimed line alone, a
## defender 1.2 m off it was charged as a near-certain leg (`cut_chance` 0.96)
## and took the ball 55% of the time it reached him, because the struck ball
## misses the aimed one by about a metre there, toward him or away; and three
## defenders at a half each multiplied to an eighth as if the ball could go
## past all three at once and be cut out by each independently. Balls priced
## under 0.05 on the lane arrived half the time
## (`tools/_pass_explore_probe.gd`, 24). Zero is the aimed line, for the carries,
## whose error is a touch's and not a strike's.
static func lane_survival(ctx: SimContext, player: SimPlayer, from: Vector3, to: Vector3, travel: float, tail: float = 0.0, ignore_id: int = -1, bow: float = 0.0, speed: float = 0.0, sigma: float = 0.0, windup: float = 0.0) -> float:
	if debug_lane:
		lane_kinds = PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
		_lane_first = true
	var seg := SimConsts.horizontal(to - from)
	var length: float = maxf(seg.length(), 0.1)
	var dir := seg / length
	var journey: float = maxf(length - tail, length * 0.5)
	if debug_cuts:
		cut_log.append({"to": to, "speed": speed, "windup": windup, "sigma": sigma, "journey": journey, "men": {},
			"kinds": [1.0, 1.0, 1.0, 1.0]})
	if sigma <= 1e-4:
		return _lane_along(ctx, player, from, dir, length, journey, travel, ignore_id, bow, speed, windup)
	var survival := 0.0
	for k in STRUCK_NODES.size():
		var line := dir.rotated(Vector3.UP, sigma * float(STRUCK_NODES[k]))
		survival += float(STRUCK_WEIGHTS[k]) * _lane_along(ctx, player, from, line, length, journey,
			travel, ignore_id, bow, speed, windup, k)
	return clampf(survival, 0.0, 1.0)


## Instruments only: the last lane's survival of each kind of charge alone
## on its central line -- the intercept, the leg at the boot, the body, the
## presser in the wind-up -- in `lane_kinds` (`tools/_after_touch_probe.gd`).
static var debug_lane := false
static var lane_kinds := PackedFloat32Array()
static var _lane_first := false
## Instruments only: with `debug_cuts`, every lane priced leaves its aim and,
## on each struck line, the margin of every man who has one (seconds he is at
## the ball's road before the ball, his best over the road) in `cut_log`
## (`tools/_flank_drill.gd --trace`). The reader empties it.
static var debug_cuts := false
static var cut_log: Array[Dictionary] = []
static var _cut_margin := -INF


## Three-point Gauss-Hermite for a standard normal: nodes at 0 and plus or
## minus the square root of three, weights two-thirds and a sixth each.
const STRUCK_NODES := [0.0, -1.7320508, 1.7320508]
const STRUCK_WEIGHTS := [0.6666667, 0.1666667, 0.1666667]
## Experiment switch: the man marking the man a ball to feet is for pays no
## reaction in its lane. The man it is for is told at the plant and comes to
## the ball; his marker goes with him, so he is moving toward the ball's road
## when it is struck. Off, he was read standing through a reaction: a 22 m
## ball infield off the touchline to a man marked from 5 m to the side of
## its road read 0.96 on him and he took it one time in four
## (`tools/_flank_drill.gd --rows`). On since 2026-12-06; false is the engine
## before it.
static var marker_follows := true
## The man the lane being priced is for, or -1 (`pass_success` sets it).
static var lane_for := -1


static func _lane_along(ctx: SimContext, player: SimPlayer, from: Vector3, dir: Vector3, length: float,
		journey: float, travel: float, ignore_id: int, bow: float, speed: float, windup: float = 0.0,
		node: int = 0) -> float:
	var survival := 1.0
	var keep := debug_lane and _lane_first
	_lane_first = false
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.id == ignore_id:
			continue
		var at := o.pos if not lane_drift else carried(o, windup)
		_cut_margin = -INF
		var head := SimReceiving.defence_head(ctx, player, o, windup)
		if marker_follows and lane_for >= 0 and o.errand == SimMovement.Errand.MARK \
				and o.marking_target == lane_for:
			# The man marking the man it is for goes with him as he comes to
			# the ball: he is moving when it is struck, and pays no reaction.
			head = maxf(head, SimValueField.reaction_of(o))
		var cut := cut_chance(ctx, player, o, at, from, dir, length, journey, travel, bow, speed, head,
			windup if lane_drift else 0.0)
		if debug_cuts and _cut_margin > -0.9 and not cut_log.is_empty():
			var men: Dictionary = cut_log[-1]["men"]
			if not men.has(o.id):
				men[o.id] = {}
			men[o.id][node] = [cut, _cut_margin]
		var foot := foot_cut(o, carried(o, windup), from, dir, foot_takes(ctx, player, o))
		var taken := maxf(cut, foot)
		var body := 0.0
		if lane_body:
			body = body_block(ctx, o, from, dir, journey, speed, windup)
			taken = maxf(taken, body)
		var press := 0.0
		if press_windup and windup > 0.0:
			press = press_cut(o, from, windup, press_takes(ctx, player, o), ctx, player)
			taken = maxf(taken, press)
		if keep:
			lane_kinds[0] *= 1.0 - cut
			lane_kinds[1] *= 1.0 - foot
			lane_kinds[2] *= 1.0 - body
			lane_kinds[3] *= 1.0 - press
		if debug_cuts and node == 0 and not cut_log.is_empty():
			var kinds: Array = cut_log[-1]["kinds"]
			kinds[0] *= 1.0 - cut
			kinds[1] *= 1.0 - foot
			kinds[2] *= 1.0 - body
			kinds[3] *= 1.0 - press
		survival *= 1.0 - taken
	return clampf(survival, 0.0, 1.0)


## The presser's race to the ball while it is wound up: his chance of being
## within reach of it before the strike, from where he is and the pace he has.
## A man already closing on it pays no reaction -- he is pressing, not reading
## the wind-up, times `takes`, what reaching it is worth. `press_windup`.
static func press_cut(o: SimPlayer, ball: Vector3, windup: float, takes := PRESS_TAKES,
		ctx: SimContext = null, passer: SimPlayer = null) -> float:
	if not o.on_pitch:
		return 0.0
	# Off his feet or getting up, he starts when he is up -- inside a wind-up
	# of half a second, as often as not.
	var up := float(maxi(o.recovery_ticks, o.commit_ticks if o.down or o.commit_airborne else 0)) * SimConsts.DT
	var to_ball := SimConsts.horizontal(ball - o.pos)
	var d := to_ball.length()
	var closing := SimConsts.horizontal(o.vel).dot(to_ball / maxf(d, 1e-3))
	var re := 0.0 if closing > PRESS_CLOSING else SimValueField.reaction_of(o)
	var t := up + SimValueField.time_to_reach(o, Vector3(ball.x, 0.0, ball.z), re)
	if press_carried and closing > PRESS_CLOSING:
		# He comes at the pace he is closing at, as every other man in the
		# lane is carried on his velocity: a man closing a passer down does
		# not sprint through him.
		t = up + maxf(d - SimConsts.CONTROL_RANGE, 0.0) / closing
	var direct := takes / (1.0 + exp(-(windup - t) / PRESS_WIDTH))
	if press_carried and ctx != null and passer != null:
		# And the challenge on the man while he winds up, by the contact
		# rules' own law.
		return 1.0 - (1.0 - direct) * (1.0 - SimDuel.take_chance(ctx, passer, o, windup))
	return direct


## The ball's first stretch, still inside the striker's reach: a man with a
## leg on it plays it at once.
##
## The contact rule waives the reaction while the ball is within
## `CONTROL_RANGE` of the man who struck it (`SimDuel._ready_for`: a ball at a
## carrier's feet is a challenge, not a flight), and `cut_chance` charged the
## presser standing there his reaction and his turn, and nobody inside half a
## metre along at all. So a pass through the man a metre in front of the passer
## read as a chance of a tenth to a third, and was taken off the boot: 4.5% of
## ground passes to a man, priced 0.66 (`tools/_chargedown_probe.gd`). He is
## read where the wind-up will have brought him, at the pace he is going --
## the pressers in those balls closed 0.5 to 1.7 m while it was swung.
static func foot_cut(o: SimPlayer, at: Vector3, from: Vector3, dir: Vector3, takes := FOOT_CUT) -> float:
	if o.recovery_ticks > 0:
		return 0.0
	var rel := SimConsts.horizontal(at - from)
	var along: float = clampf(rel.dot(dir), 0.0, SimConsts.CONTROL_RANGE)
	var closest := from + dir * along
	if SimConsts.horizontal_length(at - closest) > SimConsts.CONTROL_RANGE * SimLegs.reach(o, closest):
		return 0.0
	var face := SimConsts.horizontal(o.heading_dir())
	if face.length_squared() > 1e-6 and not _bearing_in_arc(face, at, closest):
		return 0.0
	return takes


## One opponent's chance of cutting the ball out, standing at `at` -- which is
## his position now for every caller but `SimCarryOptions.add_opening`, which asks about where
## he will be after the carrier has moved him.
## `speed` as `lane_survival`'s. `head` is the reaction he has spent reading
## the wind-up before the strike (`SimReceiving.defence_head`).
static func cut_chance(ctx: SimContext, passer: SimPlayer, o: SimPlayer, at: Vector3, from: Vector3, dir: Vector3,
		length: float, journey: float, travel: float, bow: float = 0.0, speed: float = 0.0,
		head: float = 0.0, spent: float = 0.0) -> float:
	# Read sooner by a good reader of the game, as the act reads him
	# (`SimDuel.reaction_now`).
	head += SimDuel.read_head(o)
	var drift := 0.0
	var vel := SimConsts.horizontal(o.vel)
	if lane_drift:
		# He does not stand still while he reacts: the run he is on carries
		# him through it, into the lane or out of it.
		drift = maxf(SimValueField.reaction_of(o) - head, 0.0)
		if lane_steered and not lane_unseen:
			# `at` already holds `spent` seconds of that run; the reaction is
			# the next stretch of the same one.
			var was := carried(o, spent)
			at = at + (carried(o, spent + drift) - was)
			vel = _carry_vel
		else:
			at = at + vel * drift
	if lane_intercept:
		return _cut_by_intercept(ctx, passer, o, at, from, dir, length, journey, bow, speed, head, drift, travel,
			vel)
	var rel := SimConsts.horizontal(at - from)
	var along: float = rel.dot(dir)
	if along <= 0.5 or along >= journey:
		return 0.0
	# A curled ball is priced where the ball actually goes: a bend of `bow` at
	# mid-chord offsets the path by 4*bow*u*(1-u) at each station, positive
	# toward the passer's left. The station stays the chord projection and the
	# local direction stays the chord's -- both a few degrees off on a real
	# bend, accepted here -- but the metres of offset are what move a leg in
	# or out of reach, and those are real.
	var side: float = rel.x * -dir.z + rel.z * dir.x
	var u := along / length
	# `side` is positive to the right of travel, so a left bow sits negative.
	var path_side := -4.0 * bow * u * (1.0 - u)
	var lateral: float = absf(side - path_side)
	if lateral > 12.0:
		return 0.0
	var lat_dir := Vector3(-dir.z, 0.0, dir.x)
	var point := from + dir * along + lat_dir * path_side
	# A ball coming from behind him is not his until it is round to where his leg
	# reaches -- `SimDuel.in_reach_arc`, the contact rule's own gate -- so the
	# meeting is not at the foot of the perpendicular but further along the lane,
	# where the bearing first enters the arc. Bisected along the remaining lane;
	# no such point means he never gets a leg to it.
	var face := SimConsts.horizontal(o.heading_dir())
	if face.length_squared() > 1e-6 and not _bearing_in_arc(face, at, point):
		var lo := 0.0
		var hi: float = journey - along
		if not _bearing_in_arc(face, at, from + dir * journey):
			return 0.0
		for _i in 6:
			var mid := (lo + hi) * 0.5
			if _bearing_in_arc(face, at, point + dir * mid):
				hi = mid
			else:
				lo = mid
		along += hi
		u = along / length
		path_side = -4.0 * bow * u * (1.0 - u)
		point = from + dir * along + lat_dir * path_side
	# A rolled ball slows as it goes, so it reaches the middle of its journey
	# well before half its travel time: timed evenly, a man mid-lane was given
	# a tenth of a second the ball never gave him.
	var ball_time := travel * (along / length)
	if speed > 0.0:
		ball_time = ctx.ballistics.ground_travel_time(along, speed, ctx.env)
	# When does the ball get there, and when could they?
	#
	# "Could they" is not "could they stand on that spot". A defender a metre
	# off the line does not run to it, he sticks a leg out, and the first
	# CONTROL_RANGE of the gap between him and the ball's path costs him
	# nothing but his reaction. Charging him the full locomotion cost for it
	# is what made this model kind to a pass threaded straight past somebody:
	# measured across three ten-minute seeds, a quarter of all passes were
	# played with an opponent inside a metre and a half of the line, and they
	# completed at about 40% -- the engine was choosing them, watching them
	# get cut out, and choosing them again.
	var toward := SimConsts.horizontal(at - point)
	var gap := toward.length()
	var meet := point
	if gap > 1e-3:
		meet = point + toward / gap * minf(SimConsts.CONTROL_RANGE * SimLegs.reach(o, point, ball_time), gap)
	var opp_time := SimValueField.time_to_arrive_from(o, at, meet,
		maxf(SimValueField.reaction_of(o) - head, 0.0)) if not lane_drift \
		else drift + _arrive_on_the_move(o, at, meet, vel)
	opp_time += facing_cost(ctx, passer, o, at, meet)
	# A man on the floor or off balance plays nothing until he is up: the
	# contact rule skips him while `recovery_ticks` runs (`SimDuel.resolve_contacts`),
	# and the lane charged him as if he were standing.
	opp_time += float(o.recovery_ticks) * SimConsts.DT
	# Positioning is a head start, not a discount on the chance. Read as a
	# multiplier on `p_cut` it put a floor under every lane in the match --
	# `1 - 0.97 * 0.75` at worst -- so a defender standing half a metre off
	# the line came back at 0.17 survival while the engine took that ball
	# 100 times out of 100. Read as time it says the same thing about the
	# man without saying anything about a ball that has no chance.
	var margin := ball_time - opp_time + _lane_position(o)
	if margin <= -0.9:
		return 0.0
	return clampf(1.0 / (1.0 + exp(-(margin + lane_late) / lane_tau)), 0.0, 0.995)


## Experiment switch: the man in the lane carried on his own velocity through
## his reaction (`cut_chance`), and from there to the ball without a turn
## charged for pace that is taking him the same way. On since 2026-10-19; false is the engine before it.
static var lane_drift := true
## Experiment switch: the man in the lane is carried on the run he is steering
## and not on the velocity he has (`carried`): through the wind-up and his
## reaction his velocity comes round to the one he is asking for, as his body
## lets it. A man chasing the ball runs at it, so he closes on the lane's own
## start from wherever he is, and the velocity he has at the pick is often
## still the one he had before he turned for it. In the flank drill a quarter
## of the ground passes lost (32 of 123) were taken within 7 m of the boot
## inside 1.3 s, half of them priced 0.9 and over: a presser 6-11 m up the
## ball's road and 1-2.5 m off it, running along it or slightly away, was read
## 2.7 m off it when he could first go for it and was 1.4 m off it with the
## ball going by (`tools/_flank_drill.gd --trace`, margin -0.6 s). A man
## settling onto his spot stops on it, too, where his velocity carried him
## past. False is his velocity.
static var lane_steered := true
## The forecast's step and how far it runs; past it he goes on as he is then.
const CARRY_STEP := 0.05
const CARRY_STEPS := 20
## Within this of what he is asking for, the steering at his target is what
## asks it (m/s).
const CARRY_SAME := 0.5
## The velocity he has where `carried` last put a man.
static var _carry_vel := Vector3.ZERO
## Each man's forecast, by id, with the state it was made from.
static var _carry_of := {}


## Where a man is `seconds` on, on the run he is making, and in `_carry_vel`
## the velocity he has there. He is steered as `SimMovement.update` steers him
## -- at his target, easing onto it (`SimPlayer.steer_to`) -- or, asked for a
## velocity by anything else, held to that; and his body follows as
## `SimPlayer.locomote` has it: the turn at the rate his pace and the ground
## give him, the hairpin's ceiling, no drive out of a turn not yet made, his
## acceleration and his brakes. A man off his feet or thrown into a move, and
## a keeper, are on the velocity they have. `lane_steered`.
static func carried(o: SimPlayer, seconds: float) -> Vector3:
	var v := SimConsts.horizontal(o.vel)
	_carry_vel = v
	if seconds <= 0.0:
		return o.pos
	if not lane_steered or o.is_keeper or o.commit_ticks > 0 or o.recovery_ticks > 0 or o.down \
			or o.follow_through_ticks > 0:
		return o.pos + v * seconds
	var f: Array = _carry_of.get(o.id, [])
	if f.is_empty() or f[0] != o.pos or f[1] != o.vel or f[2] != o.desired_vel or f[3] != o.move_target \
			or f[4] != o.facing or f[5] != o.max_speed() or f[6] != o.move_speed_cap or f[7] != o.move_arrive \
			or f[8] != o.move_target_vel or f[9] != o.body_slaved or f[10] != o.move_deadband:
		f = _forecast(o)
		_carry_of[o.id] = f
	var on: PackedVector3Array = f[11]
	var vels: PackedVector3Array = f[12]
	var x := seconds / CARRY_STEP
	var i := int(x)
	if i >= CARRY_STEPS:
		_carry_vel = vels[CARRY_STEPS]
		return on[CARRY_STEPS] + vels[CARRY_STEPS] * (seconds - CARRY_STEP * float(CARRY_STEPS))
	var part := x - float(i)
	_carry_vel = vels[i].lerp(vels[i + 1], part)
	return on[i].lerp(on[i + 1], part)


## What `SimPlayer.steer_to` asks of a man at `at` going at `v`, for the
## target he has.
static func _steer(o: SimPlayer, at: Vector3, v: Vector3) -> Vector3:
	var d := SimConsts.horizontal(o.move_target - at)
	var dist := d.length()
	var cap: float = minf(o.move_speed_cap, o.max_speed())
	var arrive: float = clampf(o.move_arrive, 0.0, cap)
	if dist < o.move_deadband:
		if arrive > 0.0 and v.length_squared() > 0.01:
			return v.normalized() * arrive
		return Vector3.ZERO
	var wanted: float = clampf(sqrt(arrive * arrive + 2.0 * o.max_decel() * maxf(dist - o.move_deadband, 0.0)),
		maxf(cap * 0.15, arrive), cap)
	return d / dist * wanted


## `carried`'s forecast of one man: where he is and how he is going at each
## `CARRY_STEP`, by `SimPlayer.locomote`'s law at that step.
static func _forecast(o: SimPlayer) -> Array:
	var on := PackedVector3Array()
	var vels := PackedVector3Array()
	on.resize(CARRY_STEPS + 1)
	vels.resize(CARRY_STEPS + 1)
	var at := o.pos
	var v := SimConsts.horizontal(o.vel)
	var want := SimConsts.horizontal(o.desired_vel)
	var follows := o.move_target_vel == Vector3.ZERO \
		and (_steer(o, at, v) - want).length_squared() < CARRY_SAME * CARRY_SAME
	var vmax: float = maxf(o.max_speed(), 0.1)
	var decel: float = o.max_decel()
	var cur := v.length()
	var dir := v / cur if cur > 0.05 else Vector3(cos(o.facing), 0.0, sin(o.facing))
	on[0] = at
	vels[0] = v
	for k in CARRY_STEPS:
		if follows and k > 0:
			want = _steer(o, at, v)
		var asked := want.length()
		var slaved := o.body_slaved or asked > vmax * SimPlayer.STRAFE_SHARE
		var to := want / asked if asked > 1e-4 else dir
		if cur <= 0.05 and not slaved and asked > 1e-4:
			dir = to
		var owed := atan2(dir.x * to.z - dir.z * to.x, clampf(dir.dot(to), -1.0, 1.0))
		var most: float = minf(o.turn_rate(cur), SimPlayer.TURN_GRIP / maxf(cur, 0.35)) * CARRY_STEP
		var turn := clampf(owed, -most, most)
		var ca := cos(turn)
		var sa := sin(turn)
		dir = Vector3(dir.x * ca - dir.z * sa, 0.0, dir.x * sa + dir.z * ca)
		var top := vmax
		if not slaved:
			top = minf(top, vmax * SimPlayer.STRAFE_SHARE)
		var swing := 1.0 - cos(owed)
		if swing > 1e-3:
			top = minf(top, sqrt(SimPlayer.TURN_GRIP * SimPlayer.TURN_SWING / swing))
		var target := minf(asked, top)
		if cur > SimPlayer.TURN_PIVOT and absf(owed) > SimPlayer.TURN_COMMIT:
			target = minf(target, cur)
		var planted := SimPlayer.planted_turn and absf(owed) > SimPlayer.PLANT_ANGLE and cur > SimPlayer.PLANT_SPEED
		if planted:
			target = minf(target, SimPlayer.PLANT_SPEED)
		if target > cur:
			cur = minf(target, cur + o.accel_at(cur) * CARRY_STEP)
		else:
			cur = maxf(target, cur - decel * (SimPlayer.PLANT_BRAKE if planted else 1.0) * CARRY_STEP)
		v = dir * cur
		at += v * CARRY_STEP
		on[k + 1] = at
		vels[k + 1] = v
	return [o.pos, o.vel, o.desired_vel, o.move_target, o.facing, o.max_speed(), o.move_speed_cap, o.move_arrive,
		o.move_target_vel, o.body_slaved, o.move_deadband, on, vels]


## Experiment switch: the lane has bodies. A man whose body is on the ball's
## line when it gets to him -- carried there on his own velocity through the
## wind-up and the flight, no reaction needed -- blocks it
## (`SimTouch.body_contact`). The keep-ball drills lose most of their balls
## within a few metres of the boot, a deflection a median 0.08 s after the
## strike, and the race in `cut_chance` charges those men a reaction they
## never needed. On since 2026-10-19; false is the engine before it.
static var lane_body := true
## Experiment switch: through his reaction the man in the lane goes for the
## ball at the legs' unseen pace (`SimMovement.UNSEEN_PACE`, `_arrive_unseen`)
## rather than carried on his velocity. In `block` a centre-back stood still at
## the decision was going 2.3-3.2 m/s for the lane from the strike and reached
## it 0.1-0.3 s before the price had him there. False is the drift.
static var lane_unseen := false
## Experiment switch: a presser who gets within reach of the ball while it is
## wound up takes it (`press_cut`), as one more way the lane is cut, the ground
## ball's and the lofted ball's rising stretch (`_rising_survival`) alike. Off, only
## `foot_cut` read him, at his position carried on his velocity: in keep-ball
## (`tools/_keepball.gd --dump`, 300 trials a drill) a pass with a presser
## closing at 4 m/s or more said 0.80 and arrived 72%; with it 0.75 and 74%,
## Brier 0.0956 to 0.0893, possession unchanged. In matches such a pass said
## 0.91 arrived 62% (`tools/_moments.gd --pressed`). On since 2026-10-20;
## false is `foot_cut` alone.
static var press_windup := true
## Experiment switch: the presser in the wind-up comes at the pace he is
## closing at, not flat out from it, and the challenge he puts on the man
## while he winds up is charged by the law the contact rules run
## (`SimDuel.take_chance`). Off, a man closing from 3.5 m at 3 m/s was timed
## to sprint: the ball back off the touchline, a wind-up of 0.45-0.6 s to
## come round the ball, read 0.70 on him alone and was lost before its
## strike once in 33; with the ball at his feet and the man 3-5 m off, 0.06-
## 0.10 said against 0.01 lost (`tools/_flank_drill.gd --rows`, `kinds`).
## On since 2026-12-06; false is the engine before it.
static var press_carried := true
const PRESS_CLOSING := 1.0
const PRESS_TAKES := 0.9
const PRESS_WIDTH := 0.1
## Experiment switch: a presser who reaches the ball in the wind-up takes it at
## the share the act draws (`SimDuel.ball_share`): the contest is for the ball,
## and a passer who holds him off strikes it rushed (`SimDuel._resolve_contest`).
## Off, `PRESS_TAKES`. In twelve matches the passes this charge priced at 0.37
## arrived 8 of 9 (`tools/_moments.gd --pressed`). With it, in keep-ball the
## passes played under a press went 54 -> 95 a 300-trial run, said 0.65 and
## arrived 0.77, possession unchanged. On since 2026-10-25.
static var press_contest := true


## Experiment switch: a man with a leg on the ball as it leaves the boot
## (`foot_cut`) takes it at the share the act draws (`SimDuel.ball_share`),
## as `press_contest` has the presser in the wind-up: the contact rule gives
## him a contest for the ball, not the ball. Off, `FOOT_CUT`. In the receive
## drill (`tools/_receive_drill.gd`, passes played at random from the list of
## a man pressed within 2.5 m) the balls it priced at 0.01 reached the man
## they were for first 41% of the time; it charged one in five passes struck
## straight away from the presser, and the carry, honest at 0.85 a touch, was
## chosen over a pass priced a median 0.41. On since 2026-10-27; false is
## the engine before it.
static var foot_contest := true


## What a leg on the ball off the boot is worth (`foot_cut`). `foot_contest`.
static func foot_takes(ctx: SimContext, passer: SimPlayer, o: SimPlayer) -> float:
	return SimDuel.ball_share(ctx, passer, o) if foot_contest else FOOT_CUT


## What a presser reaching the ball in `passer`'s wind-up is worth (`press_cut`).
static func press_takes(ctx: SimContext, passer: SimPlayer, o: SimPlayer) -> float:
	return SimDuel.ball_share(ctx, passer, o) if press_contest else PRESS_TAKES


## See `_rising_survival`.
## How far off the ball's line a body still takes it: the body and the ball,
## and a falloff beyond for the man still moving.
const BODY_LINE := 0.41
const BODY_FALLOFF := 0.35
## The share of balls a body on the line stops rather than lets past.
const BODY_STOPS := 0.9


## `after`: only a man the ball takes at least this long to get to, for the
## head a ball in the air is met with (`SimDuel.head_reacts`).
static func body_block(ctx: SimContext, o: SimPlayer, from: Vector3, dir: Vector3, journey: float,
		speed: float, windup: float, width: float = BODY_LINE, air_speed: float = 0.0,
		after: float = 0.0) -> float:
	if not o.on_pitch or o.down:
		return 0.0
	var v := SimConsts.horizontal(o.vel)
	var at := o.pos + v * windup
	# Where along the line he is met: his station along it, moved by his own
	# run over the time the ball takes to get there. Two passes are enough for
	# a man walking at the ball.
	var t := 0.0
	var along := 0.0
	for _i in 2:
		var p := carried(o, windup + t) if lane_steered else at + v * t
		along = SimConsts.horizontal(p - from).dot(dir)
		if along <= 0.0 or along >= journey:
			return 0.0
		if air_speed > 0.0:
			t = along / air_speed
		else:
			t = ctx.ballistics.ground_travel_time(along, speed, ctx.env) if speed > 0.0 else 0.0
	if t < after:
		return 0.0
	var p := carried(o, windup + t) if lane_steered else at + v * t
	var rel := SimConsts.horizontal(p - from)
	var lateral := absf(rel.x * -dir.z + rel.z * dir.x)
	return BODY_STOPS * clampf(1.0 - (lateral - width) / BODY_FALLOFF, 0.0, 1.0)
## Experiment switch: the through ball (`runs_on` false), met on the run at its point once
## `SimReceiving.through_met` has him run onto it: its strike charged as a
## ball to feet, the length a stride earlier or later. Off, the length error
## and the scatter round the point (`landed`) read 0.74 on balls that all
## arrived (`tools/_through_drill.gd`, lane 0.9 and over). On since
## 2026-10-19.
static var through_struck := true


## Experiment switch: the lane asks the chase's question (`SimChase.intercept_time`)
## of the planned line -- the earliest station on the ball's road his leg
## (`SimChase.leg_point`) gets to in time -- rather than the one station at the
## foot of the perpendicular. The best margin over the road goes through the
## same logistic. On since 2026-10-19; false is the engine before it.
static var lane_intercept := true
## Experiment switch: a lane asked with no pace (`cut_chance`'s `speed` 0 --
## the carry's knock-on, the burst, the shielded ball) times the ball over the
## `travel` it was given, evenly. Off, the intercept's road timed every one
## of them as a one-second journey, whatever its length: a knock-past the
## man reaches in 0.6 s gave the defender four tenths it never had. Six
## ten-minute seeds: dribbles under pressure priced 0.75 and kept 0.82
## before, 0.77 and 0.90 with it, and 126 -> 185 of them; `through-ball`
## plays its ball 58% -> 40% of 40 trials, carrying instead. On since
## 2026-10-23; false is the second.
static var lane_travel := true
## Experiment switch: the through ball priced as one contest per defender
## (`pass_success`): his best chance on the whole road and at its point,
## with no `space` term beside it. A station is his only if he is there before
## the ball and before the receiver; the point, before the receiver. Off,
## `lane` charged the centre-backs on the road and `space` again at the point:
## in the through-ball drill each alone scored Brier 0.23 and their product
## 0.29, and in `block` a through ball on the list read 0.19-0.21 and was
## played one time in twenty. False is the two terms.
static var one_contest := false
## Experiment switch: the through ball struck to the feet of a runner there
## first (`SimReceiving.early_to_feet`) priced as the ball to feet he meets it
## as: the contest, his race (`_in_time`) and the lane, each where he meets it
## (`meeting`) -- he checks back and takes it 10-15 m short of its point, in
## front of the line, and the road beyond is nobody's. The lane to the meeting
## for every ball to feet made the ordinary pass worse (`tools/_attack.gd`,
## other balls Brier 0.093 to 0.107). On since 2026-10-20; false prices it as
## the run onto it.
static var feet_priced := true
## Experiment switch: the strike of a ball to feet is charged only past what
## the receiver can step across to in its flight (`struck`): he meets the
## struck road, not the aimed one. Off, the tolerance was a standing man's
## (`pass_tolerance`): in matches 103 passes with `struck` at 0.73-0.98 and
## every other part clear all arrived. On since 2026-10-21; false is the
## standing man.
static var struck_reach := true
## Experiment switch: the receiver's race (`_in_time`) for every ball to feet
## asked where he meets it (`meeting`), as `feet_priced` asks it of the through
## ball, not at its point. The lane stays run to the point. Off, in matches
## `in_time` at 0.87-0.97 with every other part clear arrived 97-100%. On since
## 2026-10-21; false is the point.
static var feet_time_at_meet := true
## Experiment switch: with `feet_time_at_meet`, the arrival is two outcomes:
## he is in time at the meeting, or a stride late he takes it at its point, if
## he is in time there and wins it (`control_at_pass` at the point). The
## meeting comes in front of a man who could be there
## (`SimReceiving.meet_line`); in `wall-pass` the striker's read 0.12 s late,
## `in_time` 0.62-0.66 on 9 trials in 12 (0.97 at the point), and against 1.0
## defenders the ball reached him 98% of the time. The better of the two races
## alone made keep-ball's pass Brier 0.104 to 0.119: there the man the meeting
## comes in front of does reach the point. On since 2026-10-21; false is the
## meeting alone.
static var feet_time_either := true
## Experiment switch: a ball into space its man meets on its road more than
## `SPACE_MET_SHORT` short of its point (`meeting`) priced as the ball to
## feet he meets there (`pass_success`'s met-on-road branch: the contest,
## his race and the lane all stop at the meeting). Off, priced at the point:
## `cross-byline`'s cut-back, met 8 m short of a point 6.5 m past the
## striker, read 0.34-0.49 (space and lane about 0.7 each) and arrived
## 97-100%. Pass Brier in the cut-back rows 0.236 -> 0.178. On since
## 2026-10-23; false is the point.
static var space_met := true
const SPACE_MET_SHORT := 2.0
## Experiment switch: the receiver's race to where he meets a ball to feet
## (`_in_time`) run to the edge of his reach of it (`SimConsts.CONTROL_RANGE`),
## not to its line. Off, a striker 1.6 m off a cut-back's road was timed to
## stand on it: `in_time` about 0.57 where 96% arrived. With `space_met`,
## the lane drill's Brier 0.1063 -> 0.0971. On since 2026-10-23; false is
## its line.
static var time_leg_reach := true
## Experiment switch: the met-on-road branch (`space_met`, the through ball
## to feet) keeps the ball to feet's fallback (`feet_time_either`): a stride
## late to the meeting, he takes it at its point if he is in time there.
## Off, his race was to the meeting alone -- the furthest forward he can just
## reach, near even by construction: `cross-pullback`'s pull-back to a
## striker standing on its point read 0.6 and arrived nearly always. On:
## the attack drill's passes Brier 0.090 -> 0.077, the lane drill's 0.0971 ->
## 0.0958, match calibration unchanged. On since 2026-10-23; false is the
## meeting alone.
static var met_either := true
## Experiment switch: a driven ball's lane is its road's (`_ball_road`, the
## ball's height at each station off the driven flight, `SimChase.one_reach`)
## and no more. Off, `DRIVEN_LANE` lifted it a share toward clear on top,
## wherever the man stood: in the lane drill, a man on the line a quarter of
## the way out was priced 0.46-0.75 and took the ball, low, with his body.
## On since 2026-10-23; false is the share.
static var driven_by_road := true
## Experiment switch: the lane reaches a passing ball as the contact rule does
## (`SimDuel.resolve_contacts`: `CONTROL_RANGE` across the grass at any height
## under `SimAerial.HEADER_FROM`), not only under `SimChase.LEG_HEIGHT`. Off,
## a ball passing a man at thigh height had to meet him on its line: in the
## lane drill a man 0.6 m off it took a driven ball at 0.65 m with his leg
## 19 times in 20 and was priced to take it about two in five. With
## `driven_by_road`, the lane drill's Brier 0.0958 -> 0.0909 and keep-ball's
## ground passes within 0.02 of arriving under every press. On since
## 2026-10-23; false is the leg's height.
static var lane_contact_reach := true
## Experiment switch: a ball to feet struck off its man is a ball on other
## grass, his unless one of theirs wins the race to it there
## (`pass_success`). Off, lost: in keep-ball, balls clear of every other
## part priced 0.80-0.97 on the strike arrived 48 of 48. In matches ground
## passes said 0.85 and arrived 0.93, 0.88 and 0.90 with it. On since
## 2026-10-23; false is lost.
static var feet_miss := true
## When the receiver gets to a through ball's point, seconds from the strike,
## for `_cut_by_intercept` while `one_contest` prices one; -1 otherwise.
static var _point_time := -1.0
## The man a through ball priced as one contest is for, from where he is at the
## strike to its point: where he is when the ball reaches a station of its road.
static var _receiver: SimPlayer = null
static var _receiver_from := Vector3.ZERO
static var _receiver_to := Vector3.ZERO
## Experiment switch: a man with a leg's reach already on a station of the
## ball's road has no run to make to it (`station_reach`). Off, he was
## charged the run to the spot itself, so a man 0.9 m from it paid for
## 0.9 m and a man 1.1 m from it for 0.1 m: in the flank drill a presser
## running up a 16-22 m ball's road at its passer, within a leg of it as it
## passed him, read 0.99 and took it (`tools/_flank_drill.gd --rows`, the
## `cut` of a pass priced 0.95 and over). False is the run to the spot.
static var reach_stands := true
## Over this a ball is past a standing man's body (`station_reach`).
const LANE_BODY_TOP := 1.8
const LANE_STATIONS := 16


static func _cut_by_intercept(ctx: SimContext, passer: SimPlayer, o: SimPlayer, at: Vector3, from: Vector3,
		dir: Vector3, length: float, journey: float, bow: float, speed: float, head: float, drift: float,
		travel := 1.0, vel := Vector3.INF) -> float:
	var rel := SimConsts.horizontal(at - from)
	var lat_dir := Vector3(-dir.z, 0.0, dir.x)
	var side: float = rel.dot(lat_dir)
	# Nobody further off the road than he could cover in the whole journey.
	if absf(side) > 14.0:
		return 0.0
	var reaction := maxf(SimValueField.reaction_of(o) - head, 0.0)
	var best := -INF
	var shift := _lane_position(o)
	var station_take := 0.0
	var contest := _point_time >= 0.0 and _receiver != null
	_ball_road(ctx, from, dir, lat_dir, length, journey, bow, speed, travel if lane_travel else 1.0)
	var priced := LANE_STATIONS
	if not contest and lane_drift and not lane_unseen:
		best = _best_lead(ctx, passer, o, at, reaction, drift, shift, vel)
		priced = 0
	for k in priced:
		var point := _road_point[k]
		var ball_time := _road_time[k]
		var lead := ball_time - station_reach(ctx, passer, o, at, point, _road_y[k], reaction, drift, vel)
		if lead > best:
			best = lead
		if contest:
			# In the one contest the station is his only if he is there before
			# the ball and before the receiver, who is wherever his run to the
			# point has him when the ball arrives: level with the ball, he needs
			# the aimed ball's `AIMED_STEP_IN` on him, as at the point.
			var ahead := _road_his[k] - (ball_time - lead)
			station_take = maxf(station_take,
				1.0 / (1.0 + exp(-(lead + shift + lane_late) / lane_tau))
				* 1.0 / (1.0 + exp(-(ahead - SimValueField.AIMED_STEP_IN) / SimValueField.AIMED_TAU)))
	var point_take := 0.0
	if _point_time >= 0.0:
		# The point itself: an aimed ball, contested as `control_at_pass`
		# contests one -- his only if he is there `AIMED_STEP_IN` before the
		# receiver is, at `AIMED_TAU`.
		var ahead := maxf(_road_end_time, _point_time) - station_reach(ctx, passer, o, at, _road_end, _road_end_y,
			reaction, drift, vel)
		point_take = 1.0 / (1.0 + exp(-(ahead - SimValueField.AIMED_STEP_IN) / SimValueField.AIMED_TAU))
		if _receiver != null:
			return clampf(maxf(station_take, point_take), 0.0, 0.995)
	var margin := best + shift
	_cut_margin = margin
	if margin <= -0.9:
		return clampf(point_take, 0.0, 0.995)
	return clampf(maxf(1.0 / (1.0 + exp(-(margin + lane_late) / lane_tau)), point_take), 0.0, 0.995)


## The ball's road for `_cut_by_intercept`: at each of `LANE_STATIONS`, where
## it is, when, how high, and when the one contest's receiver gets there; and
## the same for its end. None of it depends on the man asked about, and a
## pass is asked about every opponent on each of its struck lines, so it is
## worked out once per line and kept while the inputs are exactly the same.
## The decision's single largest cost was this, repeated eleven times.
static var _road_point := PackedVector3Array()
static var _road_time := PackedFloat64Array()
static var _road_y := PackedFloat64Array()
static var _road_his := PackedFloat64Array()
static var _road_end := Vector3.ZERO
static var _road_end_time := 0.0
static var _road_end_y := 0.0
static var _road_key := []


static func _ball_road(ctx: SimContext, from: Vector3, dir: Vector3, lat_dir: Vector3, length: float,
		journey: float, bow: float, speed: float, travel: float) -> void:
	var contest := _point_time >= 0.0 and _receiver != null
	var key := [ctx, ctx.tick_index, from, dir, length, journey, bow, speed, travel, SimChase.one_reach, _point_time,
		_receiver, _receiver_from, _receiver_to,
		_receiver.max_speed() if contest else 0.0, _receiver.max_accel() if contest else 0.0]
	if key == _road_key:
		return
	_road_key = key
	_road_point.resize(LANE_STATIONS)
	_road_time.resize(LANE_STATIONS)
	_road_y.resize(LANE_STATIONS)
	_road_his.resize(LANE_STATIONS)
	_road_bound.resize(LANE_STATIONS)
	for k in LANE_STATIONS:
		var along := lerpf(0.5, journey, (float(k) + 0.5) / float(LANE_STATIONS))
		var u := along / length
		var point := from + dir * along + lat_dir * (-4.0 * bow * u * (1.0 - u))
		var ball_time := ctx.ballistics.ground_travel_time(along, speed, ctx.env) if speed > 0.0 \
			else travel * along / maxf(length, 0.1)
		var ball_y := SimConsts.BALL_RADIUS
		if SimChase.one_reach and speed > 0.0:
			ball_y = ctx.ballistics.ground_height_at(speed, along, ctx.env, bow != 0.0)
		_road_point[k] = point
		_road_time[k] = ball_time
		_road_y[k] = ball_y
		if contest:
			var r := _receiver_from.lerp(_receiver_to, clampf(ball_time / maxf(_point_time, 1e-3), 0.0, 1.0))
			var gap := maxf(SimConsts.horizontal_length(point - r) - SimConsts.CONTROL_RANGE, 0.0)
			_road_his[k] = ball_time + SimValueField.arrive_time(gap, 0.0, maxf(_receiver.max_speed(), 1.0),
				maxf(_receiver.max_accel(), 0.5))
	_road_end = from + dir * length
	_road_end_time = ctx.ballistics.ground_travel_time(length, speed, ctx.env) if speed > 0.0 else travel
	_road_end_y = ctx.ballistics.ground_height_at(speed, length, ctx.env, bow != 0.0) \
		if SimChase.one_reach and speed > 0.0 else SimConsts.BALL_RADIUS


## The largest of the stations' leads, as pricing all sixteen would find it,
## from the few that can be it. Every station is first bounded from below on
## what he pays to get there:
##
## - the run from the edge of his reach, no quicker than `arrive_time`'s own
##   root (its Newton steps close on it from above), which is no quicker than
##   at his top speed nor than at the acceleration he has off the mark held
##   all the way (`1 - e^-x >= x - x^2/2` under the body's law), at the pace
##   along the line he cannot exceed: his speed;
## - the look, whole, when he has not seen the passer (`facing_cost`), and the
##   getting up. The turn is left out; it only adds.
##
## The station with the best bound is priced, then only those whose bound
## beats the best lead so far -- the maximum cannot come from one that does
## not. If even the best bound leaves the margin under the cut-off it is
## returned unpriced: `_cut_by_intercept` answers the same for it as for the
## true lead. The answer is the full loop's to the bit.
## Read only while the lane drifts and sees (`lane_drift`, not `lane_unseen`),
## the switches the bound is written for.
static func _best_lead(ctx: SimContext, passer: SimPlayer, o: SimPlayer, at: Vector3, reaction: float,
		drift: float, shift: float, vel := Vector3.INF) -> float:
	var vmax: float = maxf(o.max_speed(), 1.0)
	var a0: float = maxf(o.max_accel(), 0.5)
	var pace: float = minf(SimConsts.horizontal_length(o.vel if is_inf(vel.x) else vel), o.max_speed())
	# The acceleration off the mark at that pace, as `arrive_time`'s law has it.
	var lift: float = maxf(vmax - pace, 0.0) * a0 / vmax
	var paid := drift + float(o.recovery_ticks) * SimConsts.DT - BOUND_SLACK
	var face := SimConsts.horizontal(o.heading_dir())
	if face.length_squared() >= 1e-6 and not SimPerception.saw_recently(ctx, o, passer):
		paid += SimValueField.reaction_of(o)
	var top := 0
	for k in LANE_STATIONS:
		var run: float = maxf(SimConsts.horizontal_length(at - _road_point[k]) - SimConsts.CONTROL_RANGE
			- BOUND_STEP, 0.0)
		var least := run / vmax
		if lift > 0.0 and run > 0.0:
			least = maxf(least, 2.0 * run / (pace + sqrt(pace * pace + 2.0 * lift * run)))
		_road_bound[k] = _road_time[k] - paid - least
		if _road_bound[k] > _road_bound[top]:
			top = k
	if _road_bound[top] + shift <= -0.9:
		return _road_bound[top]
	var best := _road_time[top] - station_reach(ctx, passer, o, at, _road_point[top], _road_y[top], reaction, drift,
		vel)
	for k in LANE_STATIONS:
		if k != top and _road_bound[k] > best:
			var lead := _road_time[k] - station_reach(ctx, passer, o, at, _road_point[k], _road_y[k],
				reaction, drift, vel)
			if lead > best:
				best = lead
	return best


## Each station's bound on the lead, `_best_lead`'s scratch.
static var _road_bound := PackedFloat64Array()
## `_arrive_on_the_move` calls a step under this nothing, so the bound does too.
const BOUND_STEP := 0.05
## Seconds of room for single-precision rounding in the positions.
const BOUND_SLACK := 1e-3


## How long a man standing at `at` takes to get to the ball at `point`, `ball_y`
## up: his leg to it (`CONTROL_RANGE` short of the spot) under
## `SimChase.LEG_HEIGHT`, his body on the line above it, nobody over
## `LANE_BODY_TOP` (INF). Carried on his run through `drift`
## (`lane_drift`), turned (`facing_cost`), and up off the floor. The one
## answer the lane prices a pass with (`_cut_by_intercept`) and, with
## `SimChase.one_reach`, the chase sends a man into the lane on
## (`SimChase._add_lane_legs`). `ball_y` is read only with `one_reach`.
static func station_reach(ctx: SimContext, passer: SimPlayer, o: SimPlayer, at: Vector3, point: Vector3,
		ball_y: float, reaction: float, drift: float, vel := Vector3.INF) -> float:
	var unseen := lane_unseen and lane_drift and drift > 0.0
	if unseen:
		# Every caller carried him `drift` on his velocity; he steers instead.
		at = at - SimConsts.horizontal(o.vel) * drift
	var to := SimConsts.horizontal(at - point)
	var gap := to.length()
	var meet := point if gap <= SimConsts.CONTROL_RANGE else point + to / gap * SimConsts.CONTROL_RANGE
	# Within a leg of the spot he has no run to make: his reach is already
	# on it, and only the turn to it is left (`reach_stands`).
	var stands := reach_stands and gap <= SimConsts.CONTROL_RANGE and not unseen
	if SimChase.one_reach and ball_y > (SimAerial.HEADER_FROM if lane_contact_reach else SimChase.LEG_HEIGHT):
		if ball_y > LANE_BODY_TOP:
			return INF
		meet = Vector3(point.x, 0.0, point.z)
		stands = false
	var opp_time: float
	if stands:
		opp_time = drift if lane_drift else reaction
	elif unseen:
		opp_time = _arrive_unseen(o, at, meet, drift)
	elif lane_drift:
		opp_time = drift + _arrive_on_the_move(o, at, meet, vel)
	else:
		opp_time = SimValueField.time_to_arrive_from(o, at, meet, reaction)
	return opp_time + facing_cost(ctx, passer, o, at, meet) + float(o.recovery_ticks) * SimConsts.DT


## `_arrive_on_the_move` with his reaction run as the legs run it
## (`SimMovement`, `UNSEEN_PACE`): for `drift` seconds he goes for the ball no
## faster than that share of his top speed or the pace he already has, then
## flat out.
static func _arrive_unseen(o: SimPlayer, at: Vector3, meet: Vector3, drift: float) -> float:
	var d := SimConsts.horizontal(meet - at)
	var dist := d.length()
	if dist < 0.05:
		return 0.0
	var vmax := maxf(o.max_speed(), 1.0)
	var a0 := maxf(o.max_accel(), 0.5)
	var cap := minf(maxf(vmax * SimMovement.UNSEEN_PACE, SimConsts.horizontal_length(o.vel)), vmax)
	var v0 := clampf(SimConsts.horizontal(o.vel).dot(d / dist), 0.0, cap)
	var early := SimValueField.ground_in(v0, cap, a0, drift)
	if early >= dist:
		return SimValueField.arrive_time(dist, v0, cap, a0)
	var v1 := cap - (cap - v0) * exp(-drift * a0 / cap)
	return drift + SimValueField.arrive_time(dist - early, v1, vmax, a0)


static func _arrive_on_the_move(o: SimPlayer, at: Vector3, meet: Vector3, vel := Vector3.INF) -> float:
	var d := SimConsts.horizontal(meet - at)
	var dist := d.length()
	if dist < 0.05:
		return 0.0
	var v_along := clampf(SimConsts.horizontal(o.vel if is_inf(vel.x) else vel).dot(d / dist), 0.0, o.max_speed())
	return SimValueField.arrive_time(dist, v_along, maxf(o.max_speed(), 1.0), maxf(o.max_accel(), 0.5))


## `SimDuel.in_reach_arc` for a man stood at `at` facing `face`.
static func _bearing_in_arc(face: Vector3, at: Vector3, p: Vector3) -> bool:
	var to := SimConsts.horizontal(p - at)
	if to.length_squared() < 0.04:
		return true
	return face.normalized().dot(to.normalized()) >= cos(SimDuel.REACH_ARC)


## What it costs a man to play a ball that is behind him: the turn, and the look.
##
## The lane read bodies and not which way they were pointing, so a back line
## facing its own goal was charged as interceptors for a ball cut back behind it
## -- every cut-back on the floor priced at 0.15-0.21 against 1.00 for the same
## ball in the air (`tools/_pullback_probe.gd`, 25 seeds). A defender's leg is
## only in the lane once his body is, and both halves of that are already the
## engine's own models:
##
## - **The turn.** Beyond `SimDuel.REACH_ARC`, which is what the contact rule
##   gives a leg for nothing, his body swings at `turn_rate` capped by
##   `TURN_GRIP` -- exactly what `SimPlayer.integrate` lets it do -- and that
##   falls with speed, so a man running toward his own goal pays more, not less. It overlaps
##   `time_to_arrive`'s momentum term for a man moving across the line; they are
##   two views of one body and the overlap is accepted rather than fitted away.
## - **The look.** A ball struck by a man he has not had in his eyes lately
##   (`SimPerception.saw_recently`, arc plus memory) is news when it reaches
##   him, not when it is hit, so he pays his reaction a second time. `SimDuel._has_seen_it` is the
##   contact rule's half of the same fact: with the charge here alone,
##   `./run.sh control` block B said 0.44 at 1 m against 82% cut out.
static func facing_cost(ctx: SimContext, passer: SimPlayer, o: SimPlayer, at: Vector3, meet: Vector3) -> float:
	var face := SimConsts.horizontal(o.heading_dir())
	if face.length_squared() < 1e-6:
		return 0.0
	face = face.normalized()
	var cost := 0.0
	var to_meet := SimConsts.horizontal(meet - at)
	if to_meet.length_squared() > 1e-6:
		# Only the turn beyond what his leg reaches round: `SimDuel.REACH_ARC`
		# is the arc the contact rule gives him for nothing.
		var swing: float = maxf(acos(clampf(face.dot(to_meet.normalized()), -1.0, 1.0))
			- SimDuel.REACH_ARC, 0.0)
		var speed := o.speed()
		var rate: float = minf(o.turn_rate(speed), SimPlayer.TURN_GRIP / maxf(speed, 0.35))
		cost += swing / maxf(rate, 0.1)
	if not SimPerception.saw_recently(ctx, o, passer):
		cost += SimValueField.reaction_of(o)
	return cost
