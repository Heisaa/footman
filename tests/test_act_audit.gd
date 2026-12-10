class_name TestActAudit
extends SimTestCase
## The act audit's own arithmetic (`tools/act_audit.gd`): the yardsticks a
## touch is read against, not what a match scores on them.
##
## - The part's speed is the push the ball got, read back through what the
##   part gives: a still ball sent away needs the boot at the ball's pace over
##   `GIVES`, a ball sent back the way it came needs more than one sent on,
##   and a ball killed needs a part giving way.
## - A body moving with the push pays for part of it.
## - A whipped ball reads + where it left toward the side it bends to against
##   the swing, and - on the other side, whichever way it spins.
## - The ball itself agrees about which side that is.


func run() -> void:
	_the_parts_speed_is_the_push_read_back()
	_a_whip_reads_toward_its_bend()


func _the_parts_speed_is_the_push_read_back() -> void:
	var still := Vector3.ZERO
	var away := Vector3(12.0, 0.0, 0.0)
	var boot: float = ActAudit.GIVES[ActAudit.BOOT]
	check_near(ActAudit.part_speed(still, away, still, ActAudit.BOOT), 12.0 / boot, 1e-4,
		"a still ball sent at 12 m/s needs the boot at 12 over what a boot gives")
	var arriving := Vector3(-10.0, 0.0, 0.0)
	var back := ActAudit.part_speed(arriving, Vector3(10.0, 0.0, 0.0), still, ActAudit.HEAD)
	var on := ActAudit.part_speed(arriving, Vector3(-10.0, 0.0, 3.0), still, ActAudit.HEAD)
	check_near(back, -10.0 + 20.0 / float(ActAudit.GIVES[ActAudit.HEAD]), 1e-4,
		"a ball headed straight back is the pace it came at, given back and then some")
	check_greater(back, on, "and asks more of the head than the same ball glanced on")
	check_less(ActAudit.part_speed(arriving, still, still, ActAudit.BODY), 0.0,
		"a ball killed dead is a part giving way, not pushing")
	var running := Vector3(4.0, 0.0, 0.0)
	check_near(ActAudit.part_speed(still, away, running, ActAudit.BOOT), 12.0 / boot - 4.0, 1e-4,
		"a man running with the push has that much of it in his legs already")


func _a_whip_reads_toward_its_bend() -> void:
	var swing := Vector3(1.0, 0.0, 0.0)
	# +Z is the right of a man facing +X (`SimStrikeModel.lateral_of`).
	var to_the_left := Vector3(1.0, 0.0, -0.4).normalized()
	var to_the_right := Vector3(1.0, 0.0, 0.4).normalized()
	check_greater(ActAudit.toward_bend(swing, to_the_left, 30.0), 15.0,
		"spin up bends it left: a ball leaving to the left of the swing is toward its bend")
	check_less(ActAudit.toward_bend(swing, to_the_right, 30.0), -15.0,
		"and one leaving to the right is away from it")
	check_greater(ActAudit.toward_bend(swing, to_the_right, -30.0), 15.0,
		"spin down bends it right, and the sides change with it")
	# The ball's own word for which way spin up bends it.
	var ball := launch_ball(Vector3(20.0, 6.0, 0.0), Vector3.UP * 40.0, Vector3(0.0, 1.0, 0.0))
	advance(ball, dry_env(), 0.6)
	check_less(ball.pos.z, -0.05, "the ball agrees: spin up carries it to the left of its line")
