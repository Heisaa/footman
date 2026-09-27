class_name SimTallies
extends RefCounted
## What the engine counts about itself over one match, for `diagnose` and the
## probes. One per context, so it starts at zero with the match and needs no
## reset.
##
## One-way: nothing in the football reads a tally back, and recording one never
## touches `ctx.rng`, so a match runs identically whether or not anyone looks.
## Each module's counts are their own class, beside the module they count.

var touch := SimTouchTally.new()
var duel := SimDuelTally.new()
var patterns := SimPatternsTally.new()
var movement := SimMovementTally.new()
var off_ball := SimOffBallTally.new()
var decision := SimDecisionTally.new()
