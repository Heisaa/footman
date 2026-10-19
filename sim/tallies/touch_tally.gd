class_name SimTouchTally
extends RefCounted
## Whole-match tallies of the touch module. See `SimTallies`.

## First-time balls actually struck, and how many of them were layoffs -- helped
## back inside the easy half of the cone. Counted rather than logged.
var ft_played := 0
var ft_layoff := 0

## Whether the foot reaches the strike at all.
##
## The first thing to know about a body term added after the fact, and the one
## this project keeps being caught not asking: a factor that never varies cannot
## be the cause of anything, whatever it is worth. `lateral_of` is zero for a man
## playing the ball straight down the line he is facing, and if a carrier always
## faces where he is about to play it then the whole of `foot_cost` is dead code
## with a comment on it. These say otherwise or they do not.
##
## Boots only -- headers, chests and the keeper's hands are struck with things
## that have no handedness here.
## Balls that ran into a body that did not choose to play them
## (`SimTouch.body_contact`).
var deflections := 0
## Balls through a man's legs (`SimLegs`, an experiment).
var nutmegs := 0
var foot_strikes := 0
var foot_off_foot := 0
var foot_cost_sum := 0.0
var foot_across_sum := 0.0

## Chips actually struck. Counted, not logged.
var chips_played := 0

## Driven ground passes struck -- the ball the bent lane rides inside, so a bend
## count reads against this and not against every pass.
var driven_played := 0

## Shots struck off a ball more than about a quarter of a metre off the grass.
var volleys_struck := 0
