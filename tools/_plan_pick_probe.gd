extends SceneTree
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0]) if args.size() > 0 else 3
	var minutes := float(args[1]) if args.size() > 1 else 20.0
	var plans: Array[SimTactics] = [SimTactics.high_press_direct(), SimTactics.deep_block_patient()]
	var t := Time.get_ticks_msec()
	var r := SimPlanPick.sample(sd, minutes, plans)
	print(r.report(), "  (%d ms)" % (Time.get_ticks_msec() - t))
	quit()
