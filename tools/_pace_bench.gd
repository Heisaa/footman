extends SceneTree
## Launch speed, arrival pace and flight time of a ground pass by length, at
## the neutral tempo: what `SimPassModel.arrival_pace` asks of the ball.
##   godot --headless --script res://tools/_pace_bench.gd
func _init() -> void:
	var opts := SimRunner.Options.new()
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	print("  len   arrive  launch  flight  mean m/s")
	for d in [5.0, 8.0, 10.0, 12.0, 15.0, 20.0, 25.0, 30.0]:
		var pace := clampf(4.2 + d * 0.19, 4.2, 12.0)
		var v0 := ctx.ballistics.ground_pass_speed(d, pace, ctx.env)
		var t := ctx.ballistics.ground_travel_time(d, v0, ctx.env)
		print("  %4.0f   %5.1f   %5.1f   %5.2f   %5.1f" % [d, pace, v0, t, d / t])
	quit()
