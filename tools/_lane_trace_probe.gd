extends SceneTree
## One man through one pass, tick by tick: where the ball is, where he is and
## how far off its line, his errand, his chase role and time, the news clock,
## and the receiver's chase role and time beside it. For a row of
## `_pass_explore_probe.gd` (plain runs, `--explore 0`, replay exactly):
##
##   godot --headless --script res://tools/_lane_trace_probe.gd -- SEED TICK MAN RECEIVER
##
## TICK is the row's `tick`, MAN its `ld`, RECEIVER its `target`.
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0]); var t0 := int(args[1]); var ld := int(args[2]); var rec := int(args[3])
	var o := SimRunner.Options.new()
	o.seed_value = sd
	var m := SimRunner.build(o)
	var ctx := m.ctx
	while ctx.tick_index < t0 - 1:
		m.tick()
	var names := ["none", "primary", "support"]
	for i in 110:
		m.tick()
		var p := ctx.players[ld]
		var b := ctx.ball
		var r := ctx.players[rec]
		# distance from him to the ball's current line of travel
		var bv := SimConsts.horizontal(b.vel)
		var lat := -1.0
		if bv.length() > 0.3:
			var rel := SimConsts.horizontal(p.pos - b.pos)
			var d := bv.normalized()
			lat = absf(rel.x * -d.z + rel.z * d.x)
			if rel.dot(d) < 0.0:
				lat = -lat  # ball already past him
		if i % 3 == 0 or i < 30:
			print("t%d ball (%.1f,%.1f) v %.1f last %d kind %d | ld pos (%.1f,%.1f) v %.1f errand %s role %s ct %.2f news %.2f to-line %.2f d-ball %.2f target (%.1f,%.1f) | rec role %s ct %.2f" % [
				ctx.tick_index, b.pos.x, b.pos.z, bv.length(), b.last_touch_player, b.last_touch_kind,
				p.pos.x, p.pos.z, SimConsts.horizontal(p.vel).length(), SimMovement.ERRAND_NAMES[p.errand],
				names[ctx.chase_role[ld]], ctx.chase_time[ld], SimDuel.ball_news_age(ctx, p), lat,
				p.dist_to(b.pos), p.move_target.x, p.move_target.z,
				names[ctx.chase_role[rec]], ctx.chase_time[rec]])
	quit()
