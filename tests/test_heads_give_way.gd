extends SceneTree
## Presentation only: two drawn heads do not go through each other
## (`SimMatchView3D._give_way`). Two men 0.7 m apart, the sim's spacing,
## leaning into each other: both straighten just far enough that the heads
## touch, and still lean. A man whose lean is the point keeps it, and the
## other leans away from his head until they touch.
##
##     godot --headless --script res://tests/test_heads_give_way.gd

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	_both_give()
	_one_keeps()
	if failures > 0:
		quit(1)
		return
	print("PASS: heads that cross touch instead; a man heading it keeps his lean")
	quit(0)


func _both_give() -> void:
	var a := _figure(Vector3.ZERO, 0.0)
	var b := _figure(Vector3(0.0, 0.0, 0.7), PI)
	SimMatchView3D._lean(a, 0.35)
	SimMatchView3D._lean(b, 0.35)
	var before := SimMatchView3D.heads_apart(a, b)
	_check(before < -0.1, "two men leaning in meet head through head (%.2f m)" % before)
	SimMatchView3D._give_way([a, b] as Array[Node3D], a, b)
	var after := SimMatchView3D.heads_apart(a, b)
	_check(after >= -0.005, "having given, they do not cross (%.3f m)" % after)
	_check(after < 0.02, "and touch: they gave no more than it took (%.3f m)" % after)
	for man in [a, b]:
		var lean := SimMatchView3D._joint(man, "Spine").rotation.x
		_check(lean > 0.05 and lean < 0.35, "each still leans in, less (%.2f)" % lean)
	a.free()
	b.free()


func _one_keeps() -> void:
	var a := _figure(Vector3.ZERO, 0.0)
	var b := _figure(Vector3(0.0, 0.0, 0.7), PI)
	SimMatchView3D._lean(a, 0.5)
	SimMatchView3D._lean(b, 0.1)
	SimMatchView3D._give_way([b] as Array[Node3D], a, b)
	_check(is_equal_approx(SimMatchView3D._joint(a, "Spine").rotation.x, 0.5), "the man heading it keeps his lean")
	var after := SimMatchView3D.heads_apart(a, b)
	_check(after >= -0.005 and after < 0.02, "the other's head touches his, not through it (%.3f m)" % after)
	var away := SimMatchView3D._joint(b, "Spine").rotation.x
	_check(away < 0.0 and away >= -SimMatchView3D.HEAD_GIVE_AWAY,
		"facing him, he leans back away from that head (%.2f)" % away)
	a.free()
	b.free()


## A spine, a neck and a head with a ball for a skull, the shape the match's
## figures are read by, at `at` facing `yaw`.
func _figure(at: Vector3, yaw: float) -> Node3D:
	var figure := Node3D.new()
	root.add_child(figure)
	figure.position = at
	figure.rotation.y = yaw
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
	skull.name = "skull"
	var ball := SphereMesh.new()
	ball.radius = 0.28
	ball.height = 0.56
	skull.mesh = ball
	skull.position.y = 0.28
	head.add_child(skull)
	return figure
