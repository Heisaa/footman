extends SceneTree
## Presentation only: travel selects the outside foot; curves do not replant.

const Study = preload("res://presentation/animation_study.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	_starts_and_chases()
	var snapshot := SimSnapshot.new()
	snapshot.resize(2)
	for clip in 4:
		var figure := Node3D.new()
		root.add_child(figure)
		var starts := 0
		var old_start := -1.0
		for frame in int(2.0 / SimConsts.DT):
			var tick := int(float(clip) * 2.0 / SimConsts.DT) + frame
			Study.sample(snapshot, 5, tick)
			var clock := float(tick) * SimConsts.DT
			figure.rotation.y = PI * 0.5 - snapshot.player_facing[0]
			var velocity := snapshot.player_vel[0]
			var acceleration := SimMatchView3D._gait_acceleration(figure, velocity, clock)
			var cut := SimMatchView3D._gait_cut(figure, velocity, acceleration, clock, true)
			var start: float = figure.get_meta("gait_cut_start", -1.0)
			if start >= 0.0 and start != old_start:
				starts += 1
				_check(cut.x == (1.0 if clip % 2 == 0 else -1.0), "outside boot in sample %d" % clip)
				old_start = start
		_check(starts == (1 if clip < 2 else 0), "one plant per sharp cut, none on a curve: sample %d, got %d" % [clip, starts])
		var end := float(clip + 1) * 2.0
		SimMatchView3D._gait_cut(figure, Vector3.FORWARD * 2.0, Vector3.RIGHT * 6.0, end, false)
		_check(float(figure.get_meta("gait_cut_start")) < 0.0, "named action releases cut")
		SimMatchView3D._gait_cut(figure, Vector3.FORWARD * 2.0, Vector3.RIGHT * 6.0, end + 0.02, true)
		SimMatchView3D._gait_cut(figure, Vector3.FORWARD * 2.0, Vector3.RIGHT * 6.0, end - 0.1, true)
		_check(float(figure.get_meta("gait_cut_start")) < 0.0, "rewind releases cut")
		figure.free()
	print("Animation cuts: ", failures, " failures")
	quit(1 if failures else 0)


func _starts_and_chases() -> void:
	var figure := Node3D.new()
	root.add_child(figure)
	SimMatchView3D._gait_launch(figure, 0.0, 0.0, true)
	SimMatchView3D._gait_launch(figure, 0.3, 0.1, true)
	_check(SimMatchView3D._gait_launch(figure, 0.6, 0.2, true) > 0.0, "rest to motion starts a driving stride")
	SimMatchView3D._gait_launch(figure, 0.8, 0.25, false)
	_check(float(figure.get_meta("gait_launch_start")) < 0.0, "an action cancels the driving stride")
	_check(SimMatchView3D._gait_launch(figure, 4.0, 2.0, true) == 0.0, "seeking into a run does not invent a start")
	SimMatchView3D._gait_chase(figure, Vector3(0.0, 0.0, 4.0), 0.0, 0.0, false)
	_check(SimMatchView3D._gait_chase(figure, Vector3(0.0, 0.0, 4.0), 0.0, 0.1, false) == 0.0,
		"held jockeying look does not trigger a chase")
	var turn := SimMatchView3D._gait_chase(figure, Vector3(0.0, 0.0, 4.0), 0.0, 0.2, true)
	_check(turn > 0.0 and turn <= 0.3 + 0.0001, "released hips turn toward travel at a bounded rate")
	_check(SimMatchView3D._gait_chase(figure, Vector3(0.0, 0.0, 4.0), 0.0, 0.05, true) == 0.0,
		"rewind clears chase orientation")
	figure.free()
