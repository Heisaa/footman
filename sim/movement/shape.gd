class_name SimShape
extends RefCounted
## Where a man stands in his side's shape: his station, pulled by the ball and the phase of play.


## The link players (`docs/THE_FOOTBALL.md` 30). The formation's midfield
## stations sit where the formation put them, slid with play, and the pocket
## between the opponents' midfield and their back line was only ever an
## *offer* (`SimOfferPoints.pocket_point`, a lift on a space probe) -- taken or
## not by the softmax, and mostly not: 73% of touches in the middle third.
## This is the station itself. In possession, the link roles stand between
## their lines: the playmaker fully, the central midfielders by half, so one
## of them is always level with the ball and one is ahead of it. The pocket
## is read off where their men are, which moves at the pace of a line rather
## than a pass, and blended on the possession phase so it never teleports.
## Width is the formation's own: keep structure and width, said the owner,
## and make the midfield a link.
const LINK_AM := 1.0
const LINK_CM := 0.5
## The pocket has to be this far ahead of the shape's ball to be a link and
## not a striker, and no further than this from it to be a pass.
const LINK_AHEAD_MIN := 3.0
const LINK_AHEAD_MAX := 26.0
## And a stride onside of their line.
const LINK_ONSIDE := 2.5
## The three adjustments made to a station with the ball that are on or off
## by a condition: the shoulder run (`SimMovement._run_in_behind`), the link
## (`link_station`) and the support step (`SimMovement._support_adjust`).
enum Gate { SHOULDER, LINK, SUPPORT }
## The pace a gate's point moves at as it comes on or goes off, in m/s: a
## sprint, so the point is not taken away from the man sent to it faster
## than he can follow, and no slower, so he is not held back from a place
## the rule goes on wanting him in. Over a second and a half whatever its
## length, first, a link of three metres came on at 2 m/s and the side lost
## the ball more.
const GATE_PACE := 8.0
## Not asked for this long, it is whatever its conditions say: he has been on
## another errand or his side has been without the ball, and the point he
## comes back to is a new one either way. Started from off instead, the
## shoulder run added two fifths of what it had: a forward is seldom on his
## station for long between a ball to him and the next.
const GATE_STALE := 0.5


## How far on `which` is for this man, 0 to 1: toward on while its conditions
## hold and toward off while they do not, the point moving at `GATE_PACE`.
## `length` is how far the whole adjustment moves it.
##
## Each condition as a line moved a man's point up to nine metres in one
## recompute, and half the time back again inside four seconds. The
## conditions stay what they were, read off what they were read off. A
## band in place of each line, first, moved where the rule applies: the
## shoulder run is longest with the ball deepest, so a band about its line
## added the run on three times the recomputes and twice the metres.
static func gate(ctx: SimContext, p: SimPlayer, which: int, want: bool, length: float) -> float:
	var since := float(ctx.tick_index - p.gate_tick[which]) * SimConsts.DT
	p.gate_tick[which] = ctx.tick_index
	if since > GATE_STALE:
		p.gate_on[which] = 1.0 if want else 0.0
	else:
		var whole := maxf(length, 0.01) / GATE_PACE
		p.gate_on[which] = move_toward(p.gate_on[which], 1.0 if want else 0.0, since / whole)
	return p.gate_on[which]


## His station as far toward the pocket as the link is on (`gate`). The gap
## between their lines and how far the pocket is ahead of the ball, each as a
## line, took him there or back in one recompute.
static func link_station(ctx: SimContext, p: SimPlayer, shape: Vector3) -> Vector3:
	var weight: float
	if p.role == SimRole.AM:
		weight = LINK_AM
	elif p.role == SimRole.CM:
		weight = LINK_CM
	else:
		return shape
	weight *= ctx.shape_phase_of(p.team)
	if weight <= 0.0:
		return shape
	var dir := ctx.pitch.attack_dir(p.team)
	var line: float = SimReferee.offside_line(ctx, p.team) * dir
	var mid_sum := 0.0
	var n := 0
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		if o.role == SimRole.DM or o.role == SimRole.CM or o.role == SimRole.AM:
			mid_sum += o.pos.x * dir
			n += 1
	if n == 0:
		return shape
	var mid_line := mid_sum / float(n)
	ctx.tallies.movement.link_asked += 1
	var pocket: float = minf((line + mid_line) * 0.5, line - LINK_ONSIDE)
	var ball_x: float = ctx.shape_ball.x * dir
	var ahead := pocket - ball_x
	var want := true
	if line - mid_line < SimOfferPoints.POCKET_GAP:
		ctx.tallies.movement.link_no_gap += 1
		want = false
	elif ahead < LINK_AHEAD_MIN or ahead > LINK_AHEAD_MAX:
		ctx.tallies.movement.link_no_ahead += 1
		want = false
	var on := gate(ctx, p, Gate.LINK, want, absf(pocket - shape.x * dir) * weight)
	if on <= 0.0:
		return shape
	var x: float = lerpf(shape.x * dir, pocket, weight * on)
	if want:
		ctx.tallies.movement.link_moved += absf(x - shape.x * dir)
		ctx.tallies.movement.link_stood += p.pos.x * dir - ball_x
		ctx.tallies.movement.link_applied += 1
	return Vector3(x * dir, shape.y, shape.z)


## Sentinel for `shape_position`: build the shape around wherever the ball
## actually is. A real ball position always has y at or above zero.
const SHAPE_BALL_LIVE := Vector3(0.0, -1.0, 0.0)


## The formation's home position, slid with play and shifted by the tactical
## plan. Expressed in world coordinates.
##
## `ball_at` overrides where the shape thinks the ball is. Only the restart code
## passes it, and only to say "build the shape around the ball we are about to
## play, not the dead one on the goal line" -- see `SimSetPiece._restart_shape`.
static func shape_position(ctx: SimContext, p: SimPlayer, ball_at: Vector3 = SHAPE_BALL_LIVE, phase_at := -1.0) -> Vector3:
	var team: SimTeam = ctx.teams[p.team]
	var slot: int = clampi(p.slot, 0, team.formation.size() - 1)
	var tactics := team.ensure_tactics()
	var pitch := ctx.pitch

	# Work in the canonical frame where this team attacks +X.
	var home := pitch.scale_point(team.formation.homes[slot])
	# `ctx.shape_ball`, not the live ball: the shape follows play rather than the
	# pass. A restart overrides it outright, because a side lining up for a free
	# kick is standing where that ball is going to be struck from and nowhere else.
	var ball_c := pitch.orient(p.team, ctx.shape_ball if ball_at.y < 0.0 else ball_at)

	# How much this side is the side in possession, eased over a couple of seconds
	# rather than switched in a tick. Four things below read it and they are worth
	# fifteen metres of station between them; see `SimContext.shape_phase`.
	var phase := phase_at if phase_at >= 0.0 else ctx.man_phase_of(p)

	# The shape slides with play rather than being pinned to the formation, and
	# the front of it does not trail back with a ball played behind it.
	var x := home.x + ball_pull_shift(p.role, ball_c.x, phase)
	var z := home.z * tactics.width_scale() * _build_up_width(ctx, p, ball_c.x, phase) \
		+ ball_c.z * lateral_pull(ctx, p, ball_c.x, phase)
	if block and not p.is_keeper and phase < 1.0:
		var b := block_station(ctx, team, home, ball_c, tactics)
		x = lerpf(x, b.x, 1.0 - phase)
		z = lerpf(z, b.z, 1.0 - phase)
	if not p.is_keeper and phase > 0.0:
		var poss_home := home
		if team.formation.roles[slot] == SimRole.FB:
			poss_home.x = minf(team.formation.midfield_depth(), home.x + FULLBACK_PUSH_MOST) - FULLBACK_BEHIND_MID
			poss_home.x = pitch.scale_point(Vector3(poss_home.x, 0.0, 0.0)).x
			poss_home.x = maxf(poss_home.x, home.x)
		x = lerpf(x, possession_x(ctx, team, poss_home, ball_c), phase)

	# Defensive line height. Only the back line and the pivot are anchored to
	# it; the front line hangs off the shape ahead of them.
	var line_shift := tactics.line_x(pitch) - default_line_x(ctx, team, pitch)
	var anchor: float = 1.0 if SimRole.is_defensive(p.role) else lerpf(0.65, 0.2, float(SimRole.is_attacking(p.role)))
	# A block moves as one: out of possession the whole side takes the line.
	if not p.is_keeper:
		anchor = lerpf(1.0, anchor, phase)
	x += line_shift * anchor

	# The press steps up onto them: see `press_step_up`.
	if not p.is_keeper:
		x += press_step_up(tactics, pitch, ball_c.x, phase)

	# Phase of play: push up in possession, drop off out of it.
	#
	# In possession a side squeezes, and it squeezes from the back. The push is
	# largest for the line that has grass behind it to give up and smallest for
	# the man already standing on the last defender, who has nowhere to go.
	#
	# It used to be the other way round -- 1.4 for the attackers and 1.0 for
	# everyone else -- so the engine *stretched* at the moment it should have been
	# closing up. Measured off the trace, the side was 46 to 53 m from its own back
	# line to its furthest man against a real team's 30 to 40, and worst with the
	# ball in its own third: a defensive line on 19 m and the highest man on 68,
	# forty-nine metres of pitch with ten players spread over it. That is a team
	# with no bands, and it is the shape behind a carrier who has nothing on but a
	# square pass -- every option is a long way away, so every lane is long.
	#
	# Both halves are computed and crossfaded on `phase`. Branched, this was the
	# largest jump of the four -- a centre-half's push is +11 m with the ball and
	# -2.5 without it, so his station crossed thirteen metres of pitch in one
	# sixtieth of a second at every change of hands, and did it again on the way
	# back. The magnitudes are unchanged; only the arrival is.
	var squeeze: float = 0.7
	if SimRole.is_defensive(p.role):
		squeeze = 1.6
	elif not SimRole.is_attacking(p.role):
		squeeze = 1.0
	var phase_shift := lerpf(
		-lerpf(4.5, 0.5, tactics.press_intensity),
		lerpf(3.0, 9.0, tactics.tempo) * squeeze,
		phase)
	x += phase_shift
	# The score and the clock: a side chasing the game goes up, one protecting
	# a lead sits in (`SimGameState`, 34).
	if not p.is_keeper:
		x += SimGameState.push(ctx, p.team, phase)

	# A defender never positions behind their own goal line.
	x = clampf(x, -pitch.half_length + 4.0, pitch.half_length - 1.0)
	# Nor does anyone stand on the touchline unless the plan is that wide.
	var station := Vector3(x, 0.0, z)
	if not p.is_keeper:
		station = in_from_touchline(pitch, station, margin_at(pitch, tactics, build_out(ctx, p, ball_c.x, phase)))
	return pitch.orient(p.team, station)


## Experiment switch: a man not on a run stands `SimTactics.touchline_margin`
## in from the touchline at the nearest: his station, the outlet he holds
## wide (`SimOfferPoints.wide_point`), and the point he drifts or climbs to
## (`SimMovement._attacking_adjust`). Off, nothing bounded a station across
## the pitch, so with the ball on his flank a winger's and his full-back's
## were on the line or past it one sample in ten; the outlet was four metres
## in whatever the plan; and with the ball on his flank a winger stood inside
## five metres of the line on 40% of samples (`tools/_touchline_probe.gd`,
## eight matches). How wide a side stood was not the plan's to say.
static var touchline_margin := true


## What the margin comes down to for a man of the back line building out of
## his own half: a full-back takes the touchline there, because a pitch is
## only as big as a side makes it (`BUILD_UP_WIDTH`).
const BUILD_OUT_MARGIN := 3.0


## How much a man is building out, 0 to 1: the back line, by how deep in its
## own half the ball is and how much the side is the one in possession, as
## `_build_up_width` reads it. `ball_x` is the ball in his canonical frame.
static func build_out(ctx: SimContext, p: SimPlayer, ball_x: float, phase: float) -> float:
	if p.role != SimRole.CB and p.role != SimRole.FB:
		return 0.0
	return clampf(-ball_x / maxf(ctx.pitch.half_length * BUILD_UP_DEPTH, 1.0), 0.0, 1.0) * phase


## The plan's margin in from the touchline on this pitch, in metres, let down
## to `BUILD_OUT_MARGIN` as far as a man is building out.
static func margin_at(pitch: SimPitch, tactics: SimTactics, building: float) -> float:
	var margin := tactics.touchline_margin()
	return lerpf(margin, minf(margin, BUILD_OUT_MARGIN), building) * pitch.half_width / SimConsts.HALF_WIDTH


## The same for a man as play stands.
static func margin_of(ctx: SimContext, p: SimPlayer) -> float:
	return margin_at(ctx.pitch, ctx.tactics(p.team),
		build_out(ctx, p, ctx.pitch.orient(p.team, ctx.shape_ball).x, ctx.man_phase_of(p)))


## `point` no nearer the touchline than `margin`.
static func in_from_touchline(pitch: SimPitch, point: Vector3, margin: float) -> Vector3:
	if not touchline_margin:
		return point
	var widest: float = pitch.half_width - margin
	return Vector3(point.x, point.y, clampf(point.z, -widest, widest))


## Out of possession the side defends as a block (`docs/REFERENCE_SHAPES.md`).
## The formation as it stands is 51 m from centre-half to striker and 50 m
## wide, and the shape slid it with the ball at that size, so a side without
## the ball was as long as one with it and wider than a real one: measured,
## 38-46 m long and 46 m wide against 30-31 and 29-39 in the DFL tracking.
## Fitted on those matches, each role out of possession slides 0.52-0.64 m
## for a metre of ball, the striker stands about 25 m ahead of the centre-halves,
## and a full-back or winger stands half his formation width off the middle,
## pulled to the ball by about 0.4. On since 2026-10-24; false is the engine
## before it.
static var block := true
## The formation's depth about its own middle, and its width, as the block
## stands them.
const BLOCK_DEPTH := 0.5
const BLOCK_WIDTH := 0.6
## How far the block slides for a metre of ball, along and across.
const BLOCK_PULL_X := 0.55
const BLOCK_PULL_Z := 0.38


## Where a man stands in the block, canonical frame, before the plan's line,
## the press and the score move it (`shape_position` adds those to both).
static func block_station(ctx: SimContext, team: SimTeam, home: Vector3, ball_c: Vector3, tactics: SimTactics) -> Vector3:
	var mid := ctx.pitch.scale_point(Vector3(team.formation.mean_depth(), 0.0, 0.0)).x
	return Vector3(mid + (home.x - mid) * BLOCK_DEPTH + BLOCK_PULL_X * ball_c.x, 0.0,
		home.z * tactics.width_scale() * BLOCK_WIDTH + ball_c.z * BLOCK_PULL_Z)


## Pace each man changes between his side's two shapes at, over however far
## apart his two stations are.
const TRANSITION_PACE := 5.0


## How far apart his two stations are, here and now.
static func transition_span(ctx: SimContext, p: SimPlayer) -> float:
	var ball := ctx.shape_ball
	ball.y = 0.0
	return SimConsts.horizontal_length(shape_position(ctx, p, ball, 1.0) - shape_position(ctx, p, ball, 0.0))


## In possession a full-back stands with his midfield, `FULLBACK_BEHIND_MID`
## behind its line (`SimFormation.midfield_depth`), pushed up by at most
## `FULLBACK_PUSH_MOST`.
const FULLBACK_BEHIND_MID := 3.0
const FULLBACK_PUSH_MOST := 20.0


## The formation's depth about its own middle, the middle's place ahead of
## the formation's with the ball on halfway, and the slide for a metre of
## ball. The plan's tempo, the line and the score still move it after.
const POSS_DEPTH := 0.80
const POSS_AHEAD := 13.0
const POSS_PULL_X := 0.58


## A man's depth in his side's possession shape, canonical frame.
static func possession_x(ctx: SimContext, team: SimTeam, home: Vector3, ball_c: Vector3) -> float:
	var mid := ctx.pitch.scale_point(Vector3(team.formation.mean_depth(), 0.0, 0.0)).x
	return mid + POSS_AHEAD + (home.x - mid) * POSS_DEPTH + POSS_PULL_X * ball_c.x


## How deep the ball has to be for the whole of it, as a fraction of the half
## length. Full inside their own third, gone by the halfway line: splitting the
## back line is a thing a side does while it still has grass behind it, and a
## back four that stays split at halfway is one about to be played through.
const BUILD_UP_DEPTH := 0.55


## The midfield's share of the same split. Smaller, because a midfield spread
## to the touchlines is not a shape, but a midfield that keeps its formation
## width while the ball is worked out of the back is what stops the middle
## collapsing onto the carrier — the owner watched the collapse and the long
## ball that was the only way out of it (DECISIONS.md, "Width in build-up").
## Dialed 1.18 to 1.30 at the owner's direction after watching.
const BUILD_UP_WIDTH_MID := 1.30


## How much wider the back line stands with the ball at its own feet in its own
## half, as a multiplier on the width the formation gives it.
##
## A back four in possession splits. The centre-halves take the width of the
## penalty area between them and the full-backs go and stand on the touchline,
## because a pitch is only as big as a side makes it and building out is the one
## moment nobody is close enough to punish the space between them. The engine had
## a single width for the whole match -- `SimTactics.width_scale`, a plan-level
## number that cannot know where the ball is -- so a side playing out of its own
## box stood exactly as narrow as it does defending a cross. Every angle out of
## the back then ran through the same crowded middle, and the ball that was on
## was the square one.
##
## Applied to the formation's own z, so the proportions of the line survive and
## only its width changes: a full-back at 23 m goes to 31, a centre-half at 8 m
## to 11. It is not a tactical switch — the plan's own `width_scale` multiplies
## on top, so a narrow side still splits less than a wide one.
const BUILD_UP_WIDTH := 1.35


## The back line's extra width while this side builds out of its own half, as a
## multiplier on the formation's z. One for everybody else, and one for anybody
## at any time the ball is not his own team's and in his own half.
##
## `ball_x` is the ball in this player's canonical frame, so "his own half" is
## simply a negative number and the same expression works at either end.
static func _build_up_width(ctx: SimContext, p: SimPlayer, ball_x: float, phase: float = 0.0) -> float:
	if phase <= 0.0:
		return 1.0
	# `phase` multiplies the depth rather than gating on it. Gated, a full-back
	# standing 23 m off centre went to 31 and back in one tick at every change of
	# hands -- eight metres of station, which is the single largest of the four.
	var depth: float = clampf(-ball_x / maxf(ctx.pitch.half_length * BUILD_UP_DEPTH, 1.0), 0.0, 1.0) * phase
	if p.role == SimRole.CB or p.role == SimRole.FB:
		return lerpf(1.0, BUILD_UP_WIDTH, depth)
	if p.role == SimRole.DM or p.role == SimRole.CM or p.role == SimRole.AM:
		return lerpf(1.0, BUILD_UP_WIDTH_MID, depth)
	return 1.0


## Canonical X of the formation's own back line, used as the reference the
## tactical line height shifts away from. Constant for a match, so cached
## (`SimContext.line_x_cache`).
static func default_line_x(ctx: SimContext, team: SimTeam, pitch: SimPitch) -> float:
	var key := team.formation.display_name + "|" + str(pitch.half_length)
	if ctx.line_x_cache.has(key):
		return ctx.line_x_cache[key]
	var deepest := 0.0
	var n := 0
	for i in team.formation.roles.size():
		var role := team.formation.roles[i]
		if role == SimRole.CB or role == SimRole.FB:
			deepest += pitch.scale_point(team.formation.homes[i]).x
			n += 1
	var value: float = deepest / maxf(float(n), 1.0) if n > 0 else -pitch.half_length * 0.61
	ctx.line_x_cache[key] = value
	return value


## How hard this player's station slides sideways with the ball.
##
## Two eased conditions where there were two switched ones. `phase` is how much
## his side is the side in possession (`SimContext.shape_phase`). It used to be
## `possession_team == p.team and ball_x < 0.0`, a pair of booleans, and with the
## ball wide each was worth about seven metres of station: one jumped at every
## turnover and the other every time play crossed the halfway line.
##
## **The fade is short on purpose.** The first cut shared `_build_up_width`'s
## depth ramp, which reaches full strength only in the defensive third — and
## since four fifths of the football happens in the middle third, that quietly
## put the possessing side back near `BALL_PULL_Z` almost everywhere and undid
## the owner's 0.16-to-0.10 dial. Measured: the side closed 0.8 m further onto
## its own ball on all three seeds. `BALL_PULL_Z_BUILD` is meant to hold for the
## whole of the own half, so the fade is a band at the halfway line and nothing
## more.
const BUILD_UP_FADE := 12.0


## The lateral pull, eased while this side builds in its own half. The failed
## experiments -- support as an angle problem -- pulled the
## shape *toward* the ball and halved the attack; the owner's direction is the
## reverse — in build-up the far side holds its width, so the switch of play
## has somewhere to go and the middle does not collapse onto the carrier.
## Defending, and anywhere past halfway, the full pull stands. Dialed 0.16 to
## 0.10 at the owner's direction after watching: still too much grouping.
const BALL_PULL_Z_BUILD := 0.10


## How much harder a pressing side slides up with the ball than the shape does,
## at full press intensity, as a fraction of `BALL_PULL_X`. See `press_step_up`.
const PRESS_STEP_UP := 1.0


## Metres further up the pitch the whole side stands, out of possession, for a
## ball `ball_x` in its canonical frame.
##
## A side pressing their build-up has to be near it. The shape slides 0.36 m
## for every metre the ball goes, which is a block's slide; with the ball on
## the edge of their box a high press stood its front man about twenty metres
## off their centre-halves and its nearest man 6.5 m from the ball, no closer
## than a deep block's (`tools/_plan_fingerprint_probe.gd`). Engaged
## (`SimTactics.engagement`), a pressing side slides harder, front to back, so
## the forwards are on their back line and the back line squeezes up behind.
##
## Centred on the neutral press, so a balanced plan stands where it always
## did. Their half only: a deep block is never engaged there, so it is
## untouched, and its own depth is `line_x`.
static func press_step_up(tactics: SimTactics, pitch: SimPitch, ball_x: float, phase: float) -> float:
	if ball_x <= 0.0 or phase >= 1.0:
		return 0.0
	var from_goal := (ball_x + pitch.half_length) / (pitch.half_length * 2.0)
	var keen := (tactics.press_intensity - 0.5) * 2.0
	return BALL_PULL_X * ball_x * PRESS_STEP_UP * keen * tactics.engagement(from_goal) * (1.0 - phase)


## How far the shape slides with the ball, longitudinally and laterally.
const BALL_PULL_X := 0.36
const BALL_PULL_Z := 0.30


static func lateral_pull(_ctx: SimContext, _p: SimPlayer, ball_x: float, phase: float = 0.0) -> float:
	var behind: float = clampf(-ball_x / BUILD_UP_FADE, 0.0, 1.0)
	return lerpf(BALL_PULL_Z, BALL_PULL_Z_BUILD, phase * behind)


## What the front line drops back by when the ball goes behind it. The one
## direction the pull is not symmetric in, and the difference between a team that
## stretches and a team that follows the ball about.
##
## Applied flat, as it was at 0.36 both ways, all ten outfielders slide back
## twelve metres when the ball goes twelve metres back: the side is a blob of
## constant length centred on wherever the ball is, and a man in his own third
## has nobody thirty metres up the pitch to find. Measured, that is what it looked
## like -- 65% of touches in the middle third, 29% of passes backwards, and an
## off-ball layer probing six metres around a station that had already dropped.
##
## Only the drop is cut. A front line pushes up with play as hard as anyone --
## that is how a team gets into the final third at all, and slowing it there costs
## exactly what it sounds like: cut both ways at 0.12, final-third touches fell
## from 19% to 16% and shots halved, because the striker no longer advanced when
## the ball did. What a front line does *not* do is trail back to the halfway line
## every time a centre-half plays it square. It holds against the opponent's last
## man and waits, which is what makes the side long when the ball is deep and is
## the whole point of the change.
const BALL_PULL_X_HOLD := 0.25


## How far the station slides for a ball at `ball_x`, in the canonical attacking
## frame. Piecewise and continuous at the halfway line, where the two slopes
## meet: a striker pushes on once the ball is over it and holds his height while
## the side builds behind it.
##
## `building` is how much this player's own side has the ball
## (`SimContext.shape_phase`, 0 to 1): with it, the CM holds his height against a
## deep ball the same way the front line always has. Trailing all the way back
## onto the carrier is the midfield collapse the owner watched (DECISIONS.md,
## "Width in build-up") — the pivot still comes, because a DM dropping to offer
## for his centre-halves is build-up, but the man between the lines stays between
## the lines. Defending, everyone tracks at the full rate as before.
##
## It was a bool, and for a midfielder with the ball on his own goal line the two
## rates are six metres of station apart, arriving in one tick at the turnover.
static func ball_pull_shift(role: int, ball_x: float, building: float = 0.0) -> float:
	if ball_x >= 0.0:
		return BALL_PULL_X * ball_x
	if SimRole.is_attacking(role):
		return BALL_PULL_X_HOLD * ball_x
	if role == SimRole.CM:
		return lerpf(BALL_PULL_X, BALL_PULL_X_HOLD, building) * ball_x
	return BALL_PULL_X * ball_x
