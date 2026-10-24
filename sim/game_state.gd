class_name SimGameState
extends RefCounted
## The score and the clock, read (`docs/THE_FOOTBALL.md` 34).
##
## A side behind late pushes men past the ball, goes longer and sooner, and
## squeezes up; a side ahead late sits in and keeps it. Every dial that does
## this already exists on the plan, so this is only the reader: one number per
## side, `chase`, from +1 (must score now) to -1 (protecting a lead), moving
## the plan's own dials about the values the manager set. Tactics stay priors
## (`PLAN.md` §5.1); nothing here is a switch.
##
## The plan's own dials are kept on `SimTeam.plan` the first time this runs and
## the live `SimTeam.tactics` is written from them, so the shift never
## compounds and a plan changed mid-match is the new centre.

## From this share of the match on, the score starts to matter, and it has its
## whole weight by `LATE`.
const EARLY := 0.5
const LATE := 0.92
## A deficit or lead of this many goals is the whole of it.
const GOALS := 2.0

## How far each dial moves at `chase` +-1.
const DIRECTNESS := 0.35
const RISK := 0.35
const TEMPO := 0.2
const LINE := 0.2
const PRESS := 0.25
const WIDTH := 0.1


## +1 behind by `GOALS` at the end, -1 ahead by as many, 0 level or early.
static func chase(ctx: SimContext, team: int) -> float:
	var length := ctx.config.minutes * 60.0
	if length <= 0.0:
		return 0.0
	var late := smoothstep(EARLY, LATE, ctx.clock / length)
	var diff := float(ctx.score[SimConsts.other_team(team)] - ctx.score[team])
	return clampf(diff / GOALS, -1.0, 1.0) * late


## Writes both sides' live dials from their plans and the game state.
static func apply(ctx: SimContext) -> void:
	# One plan object handed to both sides would have each side's shift
	# written onto the other.
	if ctx.teams[0].tactics != null and ctx.teams[0].tactics == ctx.teams[1].tactics:
		ctx.teams[1].tactics = ctx.teams[0].tactics.clone()
	for team in 2:
		var side: SimTeam = ctx.teams[team]
		var live := side.ensure_tactics()
		if side.plan == null:
			side.plan = live.clone()
		var plan := side.plan
		var c := chase(ctx, team)
		live.directness = clampf(plan.directness + DIRECTNESS * c, 0.0, 1.0)
		live.risk = clampf(plan.risk + RISK * c, 0.0, 1.0)
		live.tempo = clampf(plan.tempo + TEMPO * c, 0.0, 1.0)
		live.line_height = clampf(plan.line_height + LINE * c, 0.0, 1.0)
		live.press_intensity = clampf(plan.press_intensity + PRESS * c, 0.0, 1.0)
		live.marking = clampf(plan.marking + PRESS * c, 0.0, 1.0)
		live.press_line = clampf(plan.press_line + LINE * c, 0.0, 1.0)
		live.width = clampf(plan.width + WIDTH * c, 0.0, 1.0)


## How many more men of `kind` (`SimOffBall` intents) the side sends: one more
## in behind and in the box when chasing, one fewer when protecting.
static func extra_runners(ctx: SimContext, team: int, kind: int) -> int:
	if kind != SimOffBall.BEHIND and kind != SimOffBall.BOX:
		return 0
	return int(round(chase(ctx, team)))


## Metres the whole shape moves up the pitch at `chase` +1: a side chasing the
## game squeezes up with the ball and presses higher without it; a side
## protecting a lead drops by as much. Read by `SimShape.shape_position`.
## `chase` moves only with the clock, smoothly, and at a goal, which is a dead
## ball, so the station never jumps in play.
const PUSH_WITH := 10.0
const PUSH_WITHOUT := 4.0


static func push(ctx: SimContext, team: int, phase: float) -> float:
	return chase(ctx, team) * lerpf(PUSH_WITHOUT, PUSH_WITH, phase)
