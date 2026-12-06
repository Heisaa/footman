extends SceneTree
## `SimPlanPick` over one match: whether the plan changes the ball played.
##
##   godot --headless --script res://tools/_plan_pick_probe.gd -- [SEED] [MINUTES] [--exp Class.var=v,...]
func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var at := args.find("--exp")
	if at >= 0 and at + 1 < args.size():
		ToolExperiments.apply(args[at + 1])
		args.remove_at(at + 1)
		args.remove_at(at)
	var sd := int(args[0]) if args.size() > 0 else 3
	var minutes := float(args[1]) if args.size() > 1 else 20.0
	var plans: Array[SimTactics] = [SimTactics.high_press_direct(), SimTactics.deep_block_patient()]
	var t := Time.get_ticks_msec()
	var r := SimPlanPick.sample(sd, minutes, plans)
	print("seed %d: " % sd, r.report(), "  (%d ms)" % (Time.get_ticks_msec() - t))
	quit()
