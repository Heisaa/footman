class_name TestHeight
extends SimTestCase
## Height (`SimPlayer.height`) on the pitch: a taller man heads a higher ball
## and his leap reaches higher (`SimAerial.leap_reach`), and a keeper's reach
## scales with him (`reach_scale`).


func run() -> void:
	var short := make_player()
	var tall := make_player()
	short.height = 1.70
	tall.height = 1.95
	check_greater(tall.head_reach() - short.head_reach(), 0.24, "25 cm taller heads a ball 25 cm higher")
	check_greater(SimAerial.leap_reach(tall), SimAerial.leap_reach(short), "and leaps to a higher one at the same spring")
	var ball_y := SimAerial.leap_reach(short) + 0.1
	check(SimTouch.playable_height(tall, ball_y) and not SimTouch.playable_height(short, ball_y),
		"a ball over the short man's leap is still the tall man's")
	var edge: float = exp((SimAerial.leap_reach(tall) - SimAerial.leap_reach(short)) / SimAerial.LEAP_EDGE)
	check_greater(edge, 4.0, "and he weighs several times the short man in the contest for it")
	check_greater(tall.reach_scale(), short.reach_scale(), "a taller keeper reaches further")
	check_near(short.body_height(), 1.70, 1e-6, "the body a ball runs into is his height")
