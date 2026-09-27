class_name TestBurst
extends SimTestCase
## The short-term store (`SimPlayer.burst`): a long sprint spends it and costs
## top speed, a short one does not, and a walk gives it back.


func run() -> void:
	var p := make_player(0.7, 0.7, 0.6)
	p.refresh_caps()
	var fresh := p.max_speed()
	var dt := SimConsts.DT
	# Four seconds flat out: inside the free part of the store.
	for i in int(4.0 / dt):
		p._update_stamina(dt, p.nominal_max_speed())
	p.refresh_caps()
	check_near(p.max_speed(), fresh, 1e-4, "a four-second sprint costs no pace")
	# Eight more: the store is below its knee.
	for i in int(8.0 / dt):
		p._update_stamina(dt, p.nominal_max_speed())
	p.refresh_caps()
	check_less(p.max_speed(), fresh * 0.95, "twelve seconds flat out costs top speed")
	check_greater(p.max_speed(), fresh * (SimPlayer.BURST_FLOOR_SPEED - 0.01), "no more than the floor")
	var spent := p.burst
	# A jog neither spends nor refills; a walk refills.
	for i in int(10.0 / dt):
		p._update_stamina(dt, p.nominal_max_speed() * 0.6)
	check_near(p.burst, spent, 1e-4, "a jog holds the store")
	for i in int(SimPlayer.BURST_REFILL_SECONDS / dt):
		p._update_stamina(dt, 1.0)
	p.refresh_caps()
	check_near(p.max_speed(), fresh, 1e-3, "and a walk gives it back")
