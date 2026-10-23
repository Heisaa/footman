class_name TestBend
extends SimTestCase
## The bend as the keeper meets it (`SimKeeper.beaten_chance`, the save
## model's own numbers read before the strike): a ball bent away from him
## beats him more often than the same ball struck straight, one bent into
## his dive costs him little, and a keeper who reads the swerve is beaten by
## it less than one who reads the ball off its line.


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var k: SimPlayer = ctx.teams[SimConsts.TEAM_AWAY].keeper()
	var goal := ctx.pitch.own_goal(k.team)
	var out := -signf(goal.x)
	k.pos = Vector3(goal.x + out * 1.5, 0.0, 0.0)
	k.recovery_ticks = 0
	var from := Vector3(goal.x + out * 22.0, SimConsts.BALL_RADIUS, 0.0)
	var aim := Vector3(goal.x, 1.2, 2.0)
	var along := SimConsts.horizontal(aim - from).normalized()
	# The sign whose swerve carries the ball toward +z, away from him.
	var away_sign := signf(Vector3.UP.cross(along).z)
	# Quick enough that he has no time to go and claim it (`SimKeeper._claims`).
	var speed := 28.0
	var curl := 40.0
	k.attrs.awareness = 0.2
	var straight := SimKeeper.beaten_chance(ctx, k, from, aim, speed, 0.0, 0.2, 0.0)
	var away := SimKeeper.beaten_chance(ctx, k, from, aim, speed, curl * away_sign, 0.2, 0.0)
	var into := SimKeeper.beaten_chance(ctx, k, from, aim, speed, -curl * away_sign, 0.2, 0.0)
	# Awareness reads the plant as well (`SimKeeper.reaction_for`); with no
	# wind-up there is no plant to read, and only the bend is left to it.
	var unread := SimKeeper.beaten_chance(ctx, k, from, aim, speed, 0.0, 0.0, 0.0)
	check_greater(away, straight + 0.02, "bent away from the keeper beats him more than the straight ball")
	check_greater(away, into + 0.02, "bent away beats him more than bent into his dive")
	k.attrs.awareness = 1.0
	var read_well := SimKeeper.beaten_chance(ctx, k, from, aim, speed, curl * away_sign, 0.2, 0.0)
	check_less(read_well, away - 0.01, "a keeper who reads the swerve is beaten by it less")
	check_near(SimKeeper.beaten_chance(ctx, k, from, aim, speed, 0.0, 0.0, 0.0), unread, 1e-6,
		"reading has nothing to read on a straight ball")
