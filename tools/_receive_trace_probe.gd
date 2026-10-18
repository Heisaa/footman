extends SceneTree
## The man a pass is for, tick by tick from the strike: how far the ball is,
## whether each gate of the contact rule (`SimDuel.resolve_contacts`) lets him
## play it, his errand and pace, and the nearest opponent to the ball. For a
## row of `_pass_explore_probe.gd` (plain runs):
##
##   godot --headless --script res://tools/_receive_trace_probe.gd -- SEED TICK RECEIVER [TICKS [Q [PLANS]]]
##
## TICK is the row's `tick`, RECEIVER its `target`.
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0])
	var t0 := int(args[1])
	var rec := int(args[2])
	var span := int(args[3]) if args.size() > 3 else 150
	var o := SimRunner.Options.new()
	o.seed_value = sd
	# Optional: Q and "press,block", as `_reception_probe.gd --q --plans` ran it.
	if args.size() > 4:
		o.home_quality = float(args[4])
		o.away_quality = float(args[4])
	if args.size() > 5:
		var names := args[5].split(",")
		o.home_tactics = SimTactics.by_name(names[0] if sd % 2 == 1 else names[1])
		o.away_tactics = SimTactics.by_name(names[1] if sd % 2 == 1 else names[0])
	var m := SimRunner.build(o)
	var ctx := m.ctx
	while ctx.tick_index < t0 - 1:
		m.tick()
	for i in span:
		m.tick()
		var r := ctx.players[rec]
		var b := ctx.ball
		var d := r.dist_to(b.pos)
		var near: SimPlayer = ctx.nearest_to(b.pos, SimConsts.other_team(r.team))
		var bv := SimConsts.horizontal(b.vel)
		var lat := 0.0
		if bv.length() > 0.3:
			var rel := SimConsts.horizontal(r.pos - b.pos)
			var u := bv.normalized()
			lat = rel.x * -u.z + rel.z * u.x
		var seen := r.ball_seen_tick
		var ready := SimDuel._ready_for(ctx, r)
		r.ball_seen_tick = seen
		if i % 2 == 0 or d < 1.5:
			print("t%d ball v%.1f y%.2f last %d | rec d %.2f lat %+.2f arc %d ready %d can %d errand %s v %.1f target-to-ball %.1f me-to-target %.2f cap %.1f db %.1f dv %.1f slaved %d face-vs-vel %.0f deg vel-vs-dv %.0f deg | opp %d d %.2f" % [
				ctx.tick_index, bv.length(), b.pos.y, b.last_touch_player,
				d, lat, int(SimDuel.in_reach_arc(r, b.pos)), int(ready), int(r.can_touch()),
				SimMovement.ERRAND_NAMES[r.errand], SimConsts.horizontal(r.vel).length(),
				SimConsts.horizontal(r.move_target - b.pos).length(), r.dist_to(r.move_target), r.move_speed_cap, r.move_deadband, SimConsts.horizontal(r.desired_vel).length(), int(r.body_slaved), rad_to_deg(absf(angle_difference(r.facing, atan2(r.vel.z, r.vel.x)))), rad_to_deg(SimConsts.horizontal(r.vel).angle_to(SimConsts.horizontal(r.desired_vel))),
				near.id if near != null else -1, near.dist_to(b.pos) if near != null else -1.0])
		if b.last_touch_player != -1 and b.last_touch_player != ctx.players[b.last_touch_player].id:
			break
	quit()
