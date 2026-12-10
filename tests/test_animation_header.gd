extends SceneTree
## Presentation-only regression: the lean a header is given puts the drawn head
## on the drawn ball (`SimMatchView3D.head_lean_to`), for a ball out in front
## of him, to a side, close in and over him, on a short man and a tall one.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := 0
	for scale in [0.9, 1.0, 1.1]:
		var figure := _figure(scale)
		var radius := SimMatchView3D._head_radius(figure)
		var head := SimMatchView3D._head_height(figure)
		var centre := figure.find_child("Skull", true, false) as Node3D
		if absf(centre.global_position.y - head) > 0.02:
			printerr("FAIL: the head's centre is read at %.2f m and drawn at %.2f, scale %.1f"
				% [head, centre.global_position.y, scale])
			failed += 1
		# In his own frame: x across him, y off the grass, z the way he faces.
		for reach in [Vector3(0.0, head + 0.5, 0.7), Vector3(0.5, head + 0.4, 0.4), Vector3(-0.6, head + 0.5, 0.1),
				Vector3(0.0, head + 0.5, 0.2), Vector3(0.1, head + 0.9, 0.3), Vector3(0.0, head + 0.3, 0.75)]:
			var lift := clampf(reach.y - head, 0.0, SimMatchView3D.HEADER_LIFT_MAX)
			var lean := SimMatchView3D.head_lean_to(figure, reach, lift)
			figure.position = Vector3(0.0, lift, 0.0)
			SimMatchView3D._lean(figure, lean.x, lean.y)
			var gap := centre.global_position.distance_to(reach) - radius - SimMatchView3D.BALL_DRAW_RADIUS
			# On the ball: not short of it, and no deeper in it than it is aimed.
			if gap > 0.03 or gap < -SimMatchView3D.HEAD_PRESS - 0.05:
				printerr("FAIL: the head is %.2f m from the ball at %s, scale %.1f, lean %s" % [gap, str(reach), scale, str(lean)])
				failed += 1
		figure.free()
	if failed > 0:
		quit(1)
		return
	print("PASS: a header's lean puts the head on the ball, 18 balls on three sizes of man")
	quit(0)


## A spine, a neck and a head with a ball for a skull, the shape the match's
## figures are read by: the head's pivot at the chin, its centre over that.
func _figure(scale: float) -> Node3D:
	var figure := Node3D.new()
	root.add_child(figure)
	figure.scale = Vector3.ONE * scale
	var spine := Node3D.new()
	spine.name = "Spine"
	spine.position.y = 0.6
	figure.add_child(spine)
	var neck := Node3D.new()
	neck.name = "Neck"
	neck.position.y = 0.45
	spine.add_child(neck)
	var head := Node3D.new()
	head.name = "Head"
	head.position.y = 0.07
	neck.add_child(head)
	var skull := MeshInstance3D.new()
	skull.name = "Skull"
	var ball := SphereMesh.new()
	ball.radius = 0.33
	ball.height = 0.66
	skull.mesh = ball
	skull.position.y = 0.28
	head.add_child(skull)
	return figure
