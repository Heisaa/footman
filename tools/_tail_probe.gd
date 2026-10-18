extends SceneTree
## How a cut's `TailNN` answers the head: a scan, a turn of the body, a stop.
##
##     godot --headless --script res://tools/_tail_probe.gd -- [--hair 20]
##
## A tail is a weight on a spring (`SimMatchView3D.pose_tail`), and a spring is
## judged by its numbers before its looks: how far the tail lags, whether it
## overshoots and comes back, whether it settles, whether it ever reaches the
## clamp. Prints the swing off the head every tenth of a second through four
## set pieces: a scan of the neck's full turn and back, a quarter turn of the
## whole body, a sprint brought to a dead stop, and a jog's bob.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hair := 20
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--hair" and i + 1 < args.size():
			hair = int(args[i + 1])
	var appearance := SimCharacterModel.appearance_for(12345)
	appearance.hair_style = hair
	var kit := PackedColorArray([Color.YELLOW, Color.NAVY_BLUE, Color.BLUE])
	var root := SimCharacterModel.build(12345, appearance, kit, 9)
	get_root().add_child(root)
	await process_frame
	var tail := SimMatchView3D._tail(root)
	if tail == null:
		print("cut %d has no tail" % hair)
		quit()
		return
	print("cut %d: %s at %s, hanging %s" % [hair, tail.name, tail.position, tail.get_meta("tail_rest")])
	var neck := SimMatchView3D._joint(root, "Neck")
	var dt := 1.0 / 60.0
	var clock := 0.0
	var pieces := [
		["scan: neck to its full turn and back", 2.0],
		["turn: the whole body a quarter turn in 0.3 s", 2.0],
		["stop: 7 m/s to nothing in 0.25 s", 2.0],
		["bob: a jog's bounce, 0.03 m at 2.6 Hz", 2.0],
	]
	var worst := 0.0
	for piece in pieces:
		print("-- ", piece[0])
		var t := 0.0
		var next_print := 0.0
		var x := 0.0
		while t < float(piece[1]):
			var name: String = piece[0]
			root.position = Vector3(x, 0.0, 0.0)
			root.rotation = Vector3.ZERO
			neck.rotation = Vector3.ZERO
			if name.begins_with("scan"):
				SimMatchView3D.pose_scan(root, t - 0.2, 2.4)
			elif name.begins_with("turn"):
				root.rotation.y = PI * 0.5 * smoothstep(0.2, 0.5, t)
			elif name.begins_with("stop"):
				var v := 7.0 * (1.0 - smoothstep(0.3, 0.55, t))
				x += v * dt
				root.position = Vector3(x, 0.0, 0.0)
				root.rotation.y = PI * 0.5
			elif name.begins_with("bob"):
				root.position.y = 0.03 * sin(TAU * 2.6 * t)
			SimMatchView3D.pose_tail(root, clock)
			var angle := tail.quaternion.get_angle()
			worst = maxf(worst, angle)
			if t >= next_print:
				var bar := "#".repeat(int(angle / SimMatchView3D.TAIL_SWING_MAX * 40.0))
				print("  %4.1f s  %5.3f rad  %s" % [t, angle, bar])
				next_print += 0.1
			t += dt
			clock += dt
		# Each piece starts from rest.
		clock += 1.0
	print("largest swing %.3f rad, clamp %.3f" % [worst, SimMatchView3D.TAIL_SWING_MAX])
	quit()
