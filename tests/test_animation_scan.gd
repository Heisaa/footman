extends SceneTree
## Presentation only: attention turns the head to the ball; a scan turns it
## toward where the sim looked, on the side it looked, and back; it turns, it
## does not tip.

const Study = preload("res://presentation/animation_study.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var figure := Node3D.new()
	root.add_child(figure)
	var spine := Node3D.new()
	spine.name = "Spine"
	spine.position.y = 0.9
	figure.add_child(spine)
	var neck := Node3D.new()
	neck.name = "Neck"
	neck.position.y = 0.6
	spine.add_child(neck)
	var head := Node3D.new()
	head.name = "Head"
	head.position.y = 0.15
	neck.add_child(head)

	var peak := SimMatchView3D.SCAN_TURN_SECONDS + SimMatchView3D.SCAN_HOLD_SECONDS * 0.5
	var over := SimMatchView3D.SCAN_TURN_SECONDS + SimMatchView3D.SCAN_HOLD_SECONDS + SimMatchView3D.SCAN_BACK_SECONDS
	for facing in [0.0, 1.1, -2.5]:
		for side in [1.0, -1.0]:
			var turn: float = side * SimPerception.SCAN_TURN
			var looked := _look(figure, facing, peak, turn)
			var off := angle_difference(facing, looked)
			_check(signf(off) == side, "facing %.1f side %+.0f: head turned the wrong way (%.2f)" % [facing, side, off])
			_check(absf(off) > 1.5, "facing %.1f side %+.0f: head turned %.2f rad, not over the shoulder" % [facing, side, off])
			_check(head.global_basis.y.dot(Vector3.UP) > 0.97, "facing %.1f side %+.0f: head tipped over, not turned" % [facing, side])
			_check(absf(angle_difference(facing, _look(figure, facing, -0.05, turn))) < 0.01, "no turn before the look")
			_check(absf(angle_difference(facing, _look(figure, facing, over + 0.01, turn))) < 0.01, "head back after the look")

	# Attention turns the head to the ball, on its side, and a scan takes over.
	for side in [1.0, -1.0]:
		figure.rotation = Vector3(0.0, PI * 0.5, 0.0)
		SimMatchView3D.pose_gait(figure, 2.0, 0.3, 0.0)
		SimMatchView3D.pose_look(figure, side * 0.8, 0.0, 1.0, -1.0, 0.0)
		var nose: Vector3 = head.global_basis.z
		var off := angle_difference(0.0, atan2(nose.z, nose.x))
		_check(absf(off - side * 0.8) < 0.05, "attention on the ball: turned %.2f for %.2f" % [off, side * 0.8])
		SimMatchView3D.pose_gait(figure, 2.0, 0.3, 0.0)
		SimMatchView3D.pose_look(figure, side * 0.8, 0.0, 1.0, peak, -side * SimPerception.SCAN_TURN)
		nose = head.global_basis.z
		_check(signf(angle_difference(0.0, atan2(nose.z, nose.x))) == -side, "a scan overrides attention")

	# The study's looks alternate shoulders, as the sim's do.
	var snapshot := SimSnapshot.new()
	snapshot.resize(2)
	Study.sample(snapshot, 10, int(0.5 / SimConsts.DT))
	var first := angle_difference(snapshot.player_facing[0], snapshot.player_scan_dir[0])
	Study.sample(snapshot, 10, int(1.3 / SimConsts.DT))
	var second := angle_difference(snapshot.player_facing[0], snapshot.player_scan_dir[0])
	_check(signf(first) == -signf(second), "study looks alternate shoulders")
	figure.free()
	print("Animation scan: ", failures, " failures")
	quit(1 if failures else 0)


## The world angle the head faces after a gait pose and a scan `age` seconds old.
func _look(figure: Node3D, facing: float, age: float, turn: float) -> float:
	figure.rotation = Vector3(0.0, -facing + PI * 0.5, 0.0)
	SimMatchView3D.pose_gait(figure, 2.0, 0.3, 0.0)
	SimMatchView3D.pose_scan(figure, age, turn)
	var nose: Vector3 = (figure.find_child("Head", true, false) as Node3D).global_basis.z
	return atan2(nose.z, nose.x)
