class_name SimMatchConfig
extends RefCounted
## Everything a match needs to be reproducible from a seed.

enum Fidelity {
	FULL,     ## The player's match. Everything in PLAN.md §3 and §4.
	REDUCED,  ## Fast-forwarding the player's own match: same logic, coarser cadence.
}

var seed_value := 1
var home: SimTeam = null
var away: SimTeam = null
var pitch: SimPitch = SimPitch.regulation()
var env: SimEnv = SimEnv.new()
var fidelity := Fidelity.FULL

## Match length in minutes of match clock.
var minutes := 90.0

## Match-clock seconds per simulated second.
##
## At 1.0 the clock is real time and a 90-minute match takes 90 minutes to
## watch. Above 1.0 the clock runs fast: the scoreboard still reads 0-90 and
## the referee still adds the same stoppage time, but the whole thing is played
## out in `minutes / clock_rate` minutes of football. Nothing else in the sim
## changes — players run at human speeds, the ball obeys the same physics, and
## the tick is still 1/60 s — so a compressed match is not a sped-up one. What
## it is instead is a match containing proportionally fewer events.
##
## Defaults to 10.0, the standard nine-minute match, everywhere — the owner
## never runs real-time games, so every instrument measures the match the
## player gets (DECISIONS.md, sixth amendment). `--clock-rate 1` recovers the
## patient engine for measurement; the fit knobs below are no-ops there, and
## `test_clock` guards that property.
var clock_rate := 10.0

## How hard the football itself plays for a goal, from 0 at real time to 1 at
## 30x, where the fit was made. The 3D view now opens at 10x — a nine-minute
## match — which lands at about 0.68; the anchor stays at 30 until the
## tuning-freeze refit (owner's call, DECISIONS.md sixth amendment).
##
## `docs/INVARIANTS.md` asks for exactly this and says why: a match holds
## `5400 / clock_rate` seconds of football, so goals per match is goals per second
## of football times that, and holding goals per match steady across match lengths
## needs goals per second to scale with `clock_rate`. Fatigue is the model to
## copy -- drain scaled by `clock_rate` over a match `1 / clock_rate` as long
## cancels exactly. This is the same idea for the scoring side, and it is the
## reason a constant that affects scoring has to be reachable from one place.
##
## It is not a fiddle to hit a number, it is the football of the format. A side
## playing three minutes of football plays like a side chasing a game in the
## ninety-fourth minute, because that is what it is: there is no next possession
## to build toward and a ball kept is a ball wasted. Every constant that reads
## this keeps its measured, patient value at `clock_rate` 1, so the bands, the
## goldens and every measurement describe the same engine they always did.
##
## Logarithmic rather than linear because what it feeds saturates: past a point a
## side cannot play any more directly than it already is, and the difference
## between 30x and 60x is not twice the urgency.
func urgency() -> float:
	if urgency_override >= 0.0:
		return clampf(urgency_override, 0.0, 1.0)
	if _urgency < 0.0:
		_urgency = 0.0 if clock_rate <= 1.0 else clampf(log(clock_rate) / log(30.0), 0.0, 1.0)
	return _urgency

var _urgency := -1.0

## Forces the value above, for measurement. Below zero it derives from the clock
## as it should.
##
## It exists to look at the fit in isolation. With the clock defaulting to 10
## everything measures the fit already; what cannot otherwise be seen is the
## fit *without* the shortened match — `./run.sh diagnose --minutes 90
## --clock-rate 1 --urgency 0.68` is the standard match's scoring pressure over
## a full ninety of football, which gives `diagnose`'s shot table a population
## the nine-minute match cannot. `--urgency 1` is the 30x anchor the fit was
## made at.
var urgency_override := -1.0


# --- The compressed match's scoring fit --------------------------------------
#
# Three knobs, and deliberately only three, all of them here rather than beside
# the mechanics they scale. `docs/INVARIANTS.md`: "a constant that affects
# scoring wants to be reachable from one place rather than buried in an
# expression", and this is that place. Every one of them is 1.0 — a no-op — at
# `clock_rate` 1, so the ninety-minute engine the goldens and the §11 bands
# describe is exactly the engine it was.
#
# This is a fit to a format, not a football finding. The owner's call, made with
# the arithmetic in front of them: a three-minute match holds 180 seconds of
# football, 2.7 goals in 180 seconds is 81 goals per ninety minutes of play, and
# nothing that reads as football produces that. So the compressed match is tuned
# to the scoreline and the real-time match is left alone.
#
# **These values are on in every measurement, and that is correct.** `clock_rate`
# 10 is the default everywhere and the match the player gets, so it is what the
# engine is built around and judged by; a figure taken at `clock_rate` 1
# describes a match nobody plays. What the fit touches -- how often a sight of
# goal is taken, how straight it is struck, what the keeper keeps out -- is
# therefore part of every shooting number the instruments print. `--urgency U`
# separates the fit from the shortened match when the fit itself is the question.
#
# Why these three. Goals are shots times conversion, so a fit needs one knob on
# each and a third to keep the shape from going somewhere silly. Appetite decides
# how often a sight of goal is taken rather than worked; the aim scale decides how
# many of those are on target; the keeper scale decides how many on target go in.
# Nothing here touches where players run, what a pass is worth or how the ball
# behaves, so the football between the shots is the football that was built.

## What a shot is worth over and above the goal it might be, multiplied. The
## engine's own comment beside `SimShotOptions.add_shot`'s bias says this is not the knob for
## how often it shoots. In a football-first engine that is right. This is the
## format admitting it is using it as one anyway.
##
## Unsettled, and the only one of the four that is. It sits at 8 because forty
## compressed matches said it did nothing -- shots per team 2.29 to 2.40 across
## 1 to 8 -- and a knob that does nothing costs nothing to leave alone. Three
## seeds during the re-fit suggested it now moves shots by a fifth, but three
## seeds cannot see a shot count at all: the same seed swung 14 to 32 between
## configurations that never touched shooting. Forty matches beat three seeds, so
## it stays until a batch says otherwise.
const SHOT_APPETITE_URGENT := 8.0
## Multiplier on `SimTouch.SHOT_AIM_BASE`, so below one is a straighter shot.
##
## Load-bearing, and it is what lets the two below stay near one. The fit reduces
## to a single curve: conversion is the goal-bound share times one minus the save
## rate, which predicted all eight measured configurations inside a tenth, and
## the compressed match needs about 0.57 of it. At this value the goal-bound
## share is about 0.78, which leaves room for a keeper saving a third. Left alone
## the share is about 0.50 and the equation has no solution at *any* keeper
## strength -- measured, the aim knob alone reached 1.80 goals against the old
## fit's 4.10 on the same instrument. That is the reason the format's unrealism
## is placed on the shooting rather than on the goalkeeper.
## Where that appetite is paid in full, in expected goals.
##
## A flat multiplier does not only make a side shoot more -- it moves the point
## at which shooting beats everything else, and it moves it furthest out exactly
## where the shot is worst. Measured on `1v1-clear`, twenty-seven metres from
## goal with nobody near him: a **three per cent** shot scored 0.137 against the
## best carry's 0.091 and took 98% of the softmax. A striker through on goal shot
## from range because the fit had made hitting and hoping the best thing on his
## list -- the owner's "long shots should be an option, but not the default,
## especially in 1v1 situations".
##
## The fit's job is goals per second, and goals come from the chances a side
## has, not from shots taken from anywhere: its own note above records forty
## matches in which moving the appetite from 1 to 8 changed shots per team by
## 2.29 to 2.40, which is nothing. It was never buying shots. It was buying them
## from the wrong places. Paid in full on a chance worth this much and in
## proportion below it, a compressed match makes a side keener to *take* its
## chances instead.
##
## A no-op at `clock_rate` 1 like the rest of the block: the appetite is 1.0
## there and a share of nothing is nothing.
const SHOT_APPETITE_KNEE := 0.10
const SHOT_SIGMA_URGENT := 0.15
## Multiplier on the keeper's save chance. He still dives, still reads it, still
## has his attributes -- he just keeps out fewer of them.
const KEEPER_SAVE_URGENT := 0.7
## Multiplier on how far he can get to a ball, which is the larger half of him.
## Measured: halving the save roll alone moved conversion by a seventh, because
## most shots never reach the roll -- a keeper whose reach covers the shot has
## already gathered it. Below one the corners of the goal come back into play.
##
## Both keeper knobs were 0.15 and 0.35, fitted against a keeper who was quietly
## compensating with `SimKeeper._try_gather`. With the gather gone they left him
## saving 2% of what he faced -- one save in thirty minutes of football -- which
## is the single most visible thing on the screen, because the viewer is watching
## him during every shot. At 0.7 and 0.75 he saves about a third, against the
## 46% the same keeper manages at `clock_rate` 1, and the scoreline is unchanged.
const KEEPER_REACH_URGENT := 0.75


func shot_appetite(distance: float = NAN) -> float:
	return lerpf(1.0, SHOT_APPETITE_URGENT, _fit(distance))


## The appetite a shot of this quality earns. `quality` is expected goals, on the
## scale `SimShotOptions.expected_goals` returns. Everything that prices a strike --
## the shot, the chip, the square ball to a man facing goal, and the carry toward
## a shot -- asks this rather than the flat one, so the fit stays one object and
## the football decides which shot gets taken.
## Experiment switch: no appetite. The ramp lifted a shot the fitted
## `expected_goals` under-priced; priced off the act
## (`SimShotOptions.shot_from_act`) the same shot already reads what the fit's
## straighter strike and weaker keeper make of it, and the appetite counts it
## twice. On since 2026-10-22; false is the appetite.
static var appetite_off := true


func shot_appetite_at(quality: float, distance: float = NAN) -> float:
	if appetite_off:
		return 1.0
	# Squared, because the ramp scales both sides of the question. The shot he
	# could take now and the shot he is carrying toward both ask this, so a
	# gentle ramp lifts them together and decides nothing; what tells them apart
	# is how fast it rises between the two. Measured on `1v1-clear`, a linear
	# ramp moved the shot in by a metre and moving the knee out made it worse.
	var share := clampf(quality / SHOT_APPETITE_KNEE, 0.0, 1.0)
	return lerpf(1.0, shot_appetite(distance), share * share)


## Experiment switch: the fit by range. Flat, the straighter strike and the
## weaker keeper are paid on every shot, so a strike from thirty metres is
## worth what the format meant a chance in the box to be worth, and priced
## off the act (`SimShotOptions.shot_from_act`) the long shot is taken; the
## appetite then pays it again, in full on anything over its knee. On, all
## four are paid in full on a shot struck from `fit_near` or closer, in
## proportion out to `fit_far`, and not at all beyond: the format's goals
## come from its chances, and a strike from distance is the real-time
## engine's. `distance` is from where the ball is struck to the goal; NAN
## (a caller that does not know it) pays the fit in full, as before. On since
## 2026-10-19; false is the flat fit.
static var fit_by_range := true
static var fit_near := 16.0
static var fit_far := 30.0


func _fit(distance: float) -> float:
	if not fit_by_range or is_nan(distance):
		return urgency()
	return urgency() * clampf((fit_far - distance) / maxf(fit_far - fit_near, 0.01), 0.0, 1.0)


## Experiment switch: the format's fit on the strike. Off, the strike is the
## real-time model's whatever the clock: the straighter strike scales every
## finisher's error alike toward nothing, and inside the box a 0.5 and a 1.0
## striker were on target 0.91 and 0.97 (0.73 and 0.94 without it,
## `tools/_keeper_drill.gd`). Honest prices, step 5; which knobs carry the
## format is step 6's, the owner's: off since 2026-10-22, goals a side held
## in the format's band without it (1.95 -> 1.65 over ten matches, on target
## 56% -> 44% of shots). True is the fit on the strike.
static var strike_fit := false


func shot_sigma_scale(distance: float = NAN) -> float:
	if not strike_fit:
		return 1.0
	return lerpf(1.0, SHOT_SIGMA_URGENT, _fit(distance))


func keeper_save_scale(distance: float = NAN) -> float:
	return lerpf(1.0, KEEPER_SAVE_URGENT, _fit(distance))


func keeper_reach_scale(distance: float = NAN) -> float:
	return lerpf(1.0, KEEPER_REACH_URGENT, _fit(distance))


## Recording the positional trace costs memory and time; batch runs turn it off.
var trace_enabled := false
var events_enabled := true

## Multiplies every decision cadence in the engine: off-ball targets, chase
## assignment, perception refresh, the value-field ascent and the pressure map.
## Reduced fidelity halves them all (PLAN.md §2.5). The physical layer — ball
## integration, locomotion, separation, contact — is never strided, because
## that is where the behaviour a coarse run is meant to check actually lives.
func decision_stride() -> int:
	return 2 if fidelity == Fidelity.REDUCED else 1


## Ticks of simulation a match of this length takes. The clock rate divides it:
## the match clock still runs to `minutes`, but it gets there in fewer ticks.
func total_ticks() -> int:
	return int(round(minutes * 60.0 / maxf(clock_rate, 0.001) * float(SimConsts.TICK_HZ)))
