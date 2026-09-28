class_name SimMovementTally
extends RefCounted
## Whole-match tallies of the movement module. See `SimTallies`.

## Tallies for `diagnose`: how often the link station was asked for by a
## link role in possession, refused for no gap between their lines, refused
## for the pocket being behind the ball or too far ahead, applied, and the
## metres it moved the station when it was.
var link_asked := 0
var link_no_gap := 0
var link_no_ahead := 0
var link_applied := 0
var link_moved := 0.0
var link_stood := 0.0

## Traps sprung, whole match, and the refreshes on which the trigger held.
## Read by `diagnose`.
var traps_sprung := 0
var trap_triggers := 0

## How many times an escort was taken up, whole match. Read by `diagnose`.
var escorts := 0

## Cadences a man spent stepping in. `diagnose` prints it beside the escorts.
var step_ins := 0
## Cadences a man spent closing the man their ball is going to, in front of
## goal (`SimDefending.close_receiver`).
var closes := 0
## Looks over the shoulder (`SimPerception._consider_scan`).
var scans := 0

## How many times a cover was taken up, whole match. Read by `diagnose`.
var covers_taken := 0
