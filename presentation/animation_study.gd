extends RefCounted
## Controlled snapshots for inspecting the match poser, not football outcomes.

const TITLES := ["Movement", "Ball control", "Player contact", "Landing and getting up", "Catches and volleys", "Cuts and curves", "Starts and chases", "Sole and chest control", "Pokes, lunges and slides", "Stumble recovery", "Scans", "Standing and tired", "Throw, punch, celebrate", "Protest, thigh, volleys", "Kicks", "Falls, challenge, block", "Keeper", "Gestures and reactions", "Keeper: claim, punch, spread"]
const SECONDS := 8.0


static func movement(t: float) -> Vector3:
	if t < 2.0:
		return Vector3(lerpf(-4.0, 4.0, smoothstep(0.0, 2.0, t)), 0.0, 0.0)
	if t < 3.0:
		return Vector3(4.0, 0.0, 0.0)
	if t < 5.0:
		return Vector3(lerpf(4.0, -2.0, smoothstep(3.0, 5.0, t)), 0.0, 0.0)
	return Vector3(-2.0, 0.0, lerpf(0.0, 2.0, smoothstep(6.0, 7.5, t)))


static func sample(s: SimSnapshot, group: int, tick: int) -> String:
	var t := float(tick) * SimConsts.DT
	var clip := mini(int(t / 2.0), 3)
	var u := t - float(clip) * 2.0
	s.tick = tick
	s.clock = t
	s.in_play = true
	s.player_on_pitch.fill(0)
	s.player_on_pitch[0] = 1
	s.player_on_pitch[1] = 1 if group == 2 else 0
	s.player_anim.fill(SimConsts.Anim.IDLE)
	s.player_vel.fill(Vector3.ZERO)
	s.player_facing.fill(0.0)
	s.player_body_slaved.fill(0)
	s.player_receive_tick.fill(-1)
	s.player_receive_pos.fill(Vector3.INF)
	s.player_receive_in.fill(Vector3.ZERO)
	s.player_receive_foot.fill(-1)
	s.player_shielding.fill(0)
	s.player_strike.fill(-1)
	s.player_plant.fill(-1)
	s.player_contact.fill(Vector3.INF)
	s.player_sidefoot.fill(0)
	s.player_strike_style.fill(SimTouch.StrikeStyle.LOFT)
	s.player_touch_kind.fill(-1)
	s.player_touch_tick.fill(-1)
	s.player_touch_pos.fill(Vector3.INF)
	s.player_touch_in.fill(Vector3.ZERO)
	s.player_touch_out.fill(Vector3.ZERO)
	s.player_scan_tick.fill(-1000)
	s.player_bump_tick.fill(-1000)
	s.player_dive_at.fill(Vector3.INF)
	s.player_air.fill(0)
	s.player_down.fill(0)
	s.player_rise.fill(0)
	s.player_gesture.fill(SimSnapshot.Gesture.NONE)
	s.player_bump_from.fill(Vector3.ZERO)
	s.player_aerial_tick.fill(-1)
	s.player_aerial_pos.fill(Vector3.INF)
	s.player_scan_dir.fill(0.0)
	s.player_stamina.fill(1.0)
	s.player_team[0] = 0
	s.player_team[1] = 1
	s.player_pos[0] = Vector3.ZERO
	s.player_pos[1] = Vector3(1.2, 0.0, 0.0)
	s.player_foot[0] = SimAttributes.FOOT_LEFT if clip % 2 == 0 else SimAttributes.FOOT_RIGHT
	s.ball_pos = Vector3(0.5, SimConsts.BALL_RADIUS, 0.0)
	s.ball_vel = Vector3.ZERO
	s.ball_spin = Vector3.ZERO
	var contact := Vector3(0.45, SimConsts.BALL_RADIUS, 0.0)
	var age := u - 0.5
	var at := int(round((float(clip) * 2.0 + 0.5) / SimConsts.DT))
	match group:
		17:
			s.player_facing[0] = PI * 0.5
			s.player_facing[1] = PI * 0.5
			match clip:
				0:
					s.player_pos[0].x = 2.4 * (u - 1.0)
					s.player_vel[0].x = 2.4
					s.player_anim[0] = SimConsts.Anim.RUN
					s.player_facing[0] = 0.0
					if u > 0.4:
						s.player_gesture[0] = SimSnapshot.Gesture.CALL
					return "Running in behind: an arm up for it"
				1:
					s.in_play = false
					s.player_on_pitch[1] = 1
					s.player_pos[0] = Vector3(-0.5, 0.0, 0.0)
					s.player_pos[1] = Vector3(0.5, 0.0, 0.0)
					s.player_team[1] = 0
					s.player_gesture[0] = SimSnapshot.Gesture.WALL
					s.player_gesture[1] = SimSnapshot.Gesture.WALL
					s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, 9.0)
					return "The wall covering up"
				2:
					s.in_play = u < 1.0
					var shot := int(round((float(clip) * 2.0 + 0.3) / SimConsts.DT))
					if u >= 0.3:
						_touch(s, shot, SimTelemetry.Touch.SHOT, contact, Vector3.ZERO, Vector3(20.0, 2.0, 0.0))
					s.ball_pos = Vector3(8.0, SimConsts.BALL_RADIUS, -4.0)
					s.player_on_pitch[1] = 1
					s.player_pos[1] = Vector3(1.6, 0.0, 0.0)
					s.player_gesture[1] = SimSnapshot.Gesture.TAKER if u < 1.0 else SimSnapshot.Gesture.NONE
					return "His shot wide: disbelief (and a taker's arm up beside him)"
			s.player_on_pitch[1] = 1
			s.player_team[1] = 0
			s.player_pos[1] = Vector3(2.0, 0.0, 1.0)
			if u >= 0.3 and u < 1.5:
				s.player_anim[1] = SimConsts.Anim.FALL
				s.player_bump_tick[1] = int(round((float(clip) * 2.0 + 0.3) / SimConsts.DT))
				s.player_bump_from[1] = Vector3(0.0, 0.0, -1.0)
			return "A teammate fouled: the appeal"
		18:
			# Facing +z, toward a ball coming from in front of him.
			s.player_facing[0] = PI * 0.5
			var k_meet := 0.9
			var tick_meet := int(round((float(clip) * 2.0 + k_meet) / SimConsts.DT))
			match clip:
				0, 1:
					# A ball dropping on him from a cross: the claim k_at 2.7 m, two
					# hands over his head; the same ball punched.
					var k_at := Vector3(0.2, 2.7, 0.3)
					var k_arr := u - k_meet
					s.ball_pos = k_at + Vector3(0.0, -k_arr * 2.0, 6.0 * -k_arr) if k_arr < 0.0 else \
						(k_at if clip == 0 else k_at + Vector3(-k_arr * 6.0, k_arr * 2.0, k_arr * 8.0))
					if k_arr >= 0.0:
						var kind := SimTelemetry.Touch.KEEPER_CATCH if clip == 0 else SimTelemetry.Touch.KEEPER_PARRY
						_touch(s, tick_meet, kind, k_at, Vector3(0.0, -2.0, -6.0), Vector3.ZERO)
						s.player_anim[0] = (SimConsts.Anim.KEEPER_CATCH if k_arr < 0.6 else SimConsts.Anim.KEEPER_HOLD) \
							if clip == 0 else SimConsts.Anim.PUNCH
						if clip == 0:
							s.ball_pos = s.player_pos[0] + Vector3(0.0, lerpf(2.7, 1.15, smoothstep(0.0, 0.5, k_arr)), 0.3)
					return ["High claim, two hands over his head", "Punched clear"][clip]
				2:
					# A man through on him from three metres: the spread.
					var k_arr := u - k_meet
					s.ball_pos = Vector3(0.2, SimConsts.BALL_RADIUS, 3.0 + 12.0 * minf(k_arr, 0.0)) if k_arr < 0.0 \
						else Vector3(0.6, SimConsts.BALL_RADIUS, 0.3)
					if u >= 0.5 and u < 1.2:
						s.player_anim[0] = SimConsts.Anim.KEEPER_SPREAD
					return "The spread at a man's feet"
			# A ball rolled at his feet, scooped up.
			var k_at := Vector3(0.0, SimConsts.BALL_RADIUS, 0.3)
			var k_arr := u - k_meet
			s.ball_pos = k_at + Vector3(0.0, 0.0, -k_arr * 12.0) if k_arr < 0.0 else \
				s.player_pos[0] + Vector3(0.0, lerpf(SimConsts.BALL_RADIUS, 1.15, smoothstep(0.0, 0.4, k_arr)), 0.3)
			if k_arr >= 0.0:
				_touch(s, tick_meet, SimTelemetry.Touch.KEEPER_CATCH, k_at, Vector3(0.0, 0.0, -12.0), Vector3.ZERO)
				s.player_anim[0] = SimConsts.Anim.KEEPER_CATCH if k_arr < 0.6 else SimConsts.Anim.KEEPER_HOLD
			return "Scooped up off the grass"
		16:
			s.player_facing[0] = PI * 0.5
			if clip == 0:
				# The ball comes toward him from 40 m: he sets.
				s.ball_pos = Vector3(lerpf(-6.0, 2.0, u / 2.0), SimConsts.BALL_RADIUS, lerpf(40.0, 8.0, u / 2.0))
				return "Keeper sets as the ball comes"
			# Dives to his right across the camera (world -x), low, high, and
			# held; the sim carries him across and the view lays him down.
			var heights := [0.3, 1.9, 1.0]
			var point := Vector3(-1.8, heights[clip - 1], 0.3)
			var dive := clampf((u - 0.5) / 0.4, 0.0, 1.0)
			s.player_pos[0] = Vector3(-1.6 * smoothstep(0.0, 1.0, dive), 0.0, 0.0)
			s.player_dive_at[0] = point
			var arrive := u - 0.9
			s.ball_pos = point + Vector3(0.0, 0.0, 1.0) * -arrive * 14.0 if arrive < 0.0 else point + Vector3(0.0, 0.0, -1.0) * arrive * 14.0
			# In the air 0.4 s, on the floor 0.3 s, up in 0.6 s.
			if u >= 0.5 and u < 1.8:
				s.player_anim[0] = SimConsts.Anim.DIVE_RIGHT
				s.player_air[0] = maxi(int(ceil((0.9 - u) / SimConsts.DT)), 0)
				s.player_down[0] = int(ceil((1.8 - u) / SimConsts.DT))
				s.player_rise[0] = int(round(0.6 / SimConsts.DT))
			if clip == 3 and arrive >= 0.0:
				s.ball_pos = s.player_pos[0] + Vector3(0.0, 0.3, 0.0)
				_touch(s, int(round((float(clip) * 2.0 + 0.9) / SimConsts.DT)), SimTelemetry.Touch.KEEPER_CATCH, point, Vector3(0.0, 0.0, -14.0), Vector3.ZERO)
				s.player_anim[0] = SimConsts.Anim.KEEPER_CATCH if arrive < 0.6 else SimConsts.Anim.KEEPER_HOLD
			return ["", "Low dive, beaten, and up", "High dive at the corner, and up", "Diving catch, and up with it"][clip]
		15:
			var clip_tick := int(round(float(clip) * 2.0 / SimConsts.DT))
			s.player_facing[0] = PI * 0.5
			s.ball_pos = Vector3(3.0, SimConsts.BALL_RADIUS, 3.0)
			if clip < 3:
				# Fouled from behind, from in front, from his left.
				var froms := [Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0)]
				s.player_bump_tick[0] = clip_tick
				s.player_bump_from[0] = froms[clip]
				if u < 1.2:
					s.player_anim[0] = SimConsts.Anim.FALL
				elif u < 1.8:
					s.player_anim[0] = SimConsts.Anim.GET_UP
				return ["Fouled from behind: down on his front", "From in front: onto his back", "From the side: onto his side"][clip] + ", and up"
			# A contest on the ground: he wins it and braces into the man he beat,
			# who is knocked off it; then a shot blocked.
			if u < 1.0:
				s.player_on_pitch[1] = 1
				s.player_pos[1] = Vector3(0.75, 0.0, 0.0)
				s.player_facing[1] = PI
				if u >= 0.5:
					var bump := int(round((float(clip) * 2.0 + 0.5) / SimConsts.DT))
					s.player_bump_tick[0] = bump
					s.player_bump_from[0] = Vector3(1.0, 0.0, 0.0)
					s.player_bump_tick[1] = bump
					s.player_bump_from[1] = Vector3(-1.0, 0.0, 0.0)
					if u < 0.95:
						s.player_anim[1] = SimConsts.Anim.STUMBLE
				return "Shoulder to shoulder: he braces, the other is knocked off"
			contact = Vector3(0.3, 0.8, 0.0)
			var t2 := u - 1.4
			s.ball_pos = contact + (Vector3(-18.0, 0.0, 0.0) if t2 < 0.0 else Vector3(3.0, 2.0, 2.0)) * t2
			if t2 >= 0.0:
				_touch(s, int(round((float(clip) * 2.0 + 1.4) / SimConsts.DT)), SimTelemetry.Touch.BLOCK, contact, Vector3(-18.0, 0.0, 0.0), Vector3(3.0, 2.0, 2.0))
				if t2 < 0.45:
					s.player_anim[0] = SimConsts.Anim.BLOCK
			return "A shot blocked: turned away from it"
		14:
			var styles := [SimTouch.StrikeStyle.DRIVE, SimTouch.StrikeStyle.LOFT, SimTouch.StrikeStyle.CROSS, SimTouch.StrikeStyle.CHIP]
			var outs := [Vector3(22.0, 1.5, 0.0), Vector3(15.0, 9.0, 0.0), Vector3(14.0, 6.0, 5.0), Vector3(7.0, 9.0, 0.0)]
			var outgoing: Vector3 = outs[clip]
			s.player_strike_style[0] = styles[clip]
			# He runs up to it at a jog and strikes it on the run.
			var run := minf(age, 0.0) + maxf(age, 0.0) * 0.4
			s.player_pos[0].x = 0.45 - 0.6 + 2.2 * run
			s.player_vel[0].x = 2.2 if age < 0.0 else 0.9
			s.ball_pos = contact if age < 0.0 else contact + outgoing * age + Vector3(0.0, -4.9, 0.0) * age * age
			s.ball_pos.y = maxf(s.ball_pos.y, SimConsts.BALL_RADIUS)
			s.player_strike[0] = at
			s.player_contact[0] = contact
			s.player_strike_line[0] = SimConsts.horizontal(outgoing).normalized()
			s.player_anim[0] = SimConsts.Anim.RUN
			if age >= 0.0:
				_touch(s, at, SimTelemetry.Touch.SHOT, contact, Vector3.ZERO, outgoing)
				if age < 0.4:
					s.player_anim[0] = SimConsts.Anim.KICK_HARD
			return ["Drive: over it, on the laces", "Lofted: under it and up", "Cross: wrapped across the body", "Chip: a short stab under it"][clip] + _foot_name(s)
		12:
			match clip:
				0:
					if u >= 0.5 and u < 1.4:
						s.player_anim[0] = SimConsts.Anim.THROW
					s.ball_pos = Vector3(SimKeeper.HOLD_REACH, SimKeeper.HOLD_HEIGHT, 0.0)
					return "Keeper's overarm throw"
				1:
					var side := -0.5 if u < 1.0 else 0.5
					var at2 := int(round((float(clip) * 2.0 + (0.5 if u < 1.0 else 1.5)) / SimConsts.DT))
					var age2 := u - (0.5 if u < 1.0 else 1.5)
					var contact2 := Vector3(0.3, 2.3, side)
					s.ball_pos = contact2 + Vector3(-4.0, 0.0, 0.0) * minf(age2, 0.0) + Vector3(5.0, 1.0, side) * maxf(age2, 0.0)
					if age2 >= 0.0:
						_touch(s, at2, SimTelemetry.Touch.KEEPER_PARRY, contact2, Vector3(-4.0, 0.0, 0.0), Vector3(5.0, 1.0, side))
						if age2 < 0.45:
							s.player_anim[0] = SimConsts.Anim.PUNCH
					return "Punch with the fist on the ball's side"
			s.player_anim[0] = SimConsts.Anim.CELEBRATE if clip == 2 else SimConsts.Anim.DEJECTED
			s.player_on_pitch[1] = 1
			s.player_pos[0] = Vector3(-0.9, 0.0, 0.0)
			s.player_pos[1] = Vector3(0.9, 0.0, 0.0)
			s.player_facing[0] = PI * 0.5
			s.player_facing[1] = PI * 0.5
			s.player_anim[1] = s.player_anim[0]
			s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, -6.0)
			return "Two men celebrating" if clip == 2 else "Two men dejected"
		13:
			match clip:
				0:
					if u >= 0.5:
						s.player_anim[0] = SimConsts.Anim.PROTEST
					return "Protest: shaking his head"
				1:
					contact = Vector3(0.35, 0.7, 0.0)
					var incoming := Vector3(-1.0, -4.0, 0.0)
					var outgoing := Vector3(0.3, -1.5, 0.0)
					s.ball_pos = contact + (incoming if age < 0.0 else outgoing) * age
					s.ball_pos.y = maxf(SimConsts.BALL_RADIUS, s.ball_pos.y)
					if age >= 0.0:
						_touch(s, at, SimTelemetry.Touch.FIRST_TOUCH, contact, incoming, outgoing)
						if age < 0.35:
							s.player_anim[0] = SimConsts.Anim.TRAP
					return "Thigh control"
			contact = Vector3(0.45, 0.35 if clip == 2 else 1.0, 0.0)
			var incoming := Vector3(-3.0, 0.0, 0.0)
			var outgoing := Vector3(6.0, 1.0, 0.0)
			s.ball_pos = contact + (incoming if age < 0.0 else outgoing) * age
			if age >= 0.0:
				_touch(s, at, SimTelemetry.Touch.SHOT, contact, incoming, outgoing)
				if age < 0.4:
					s.player_anim[0] = SimConsts.Anim.VOLLEY
			return ("Low volley" if clip == 2 else "Side volley at the hip") + _foot_name(s)
		11:
			match clip:
				0:
					var angle := lerpf(-1.5, 1.5, smoothstep(0.2, 1.8, u))
					s.ball_pos = Vector3(8.0 * cos(angle), SimConsts.BALL_RADIUS, 8.0 * sin(angle))
					return "Watching the ball go round him"
				1:
					s.ball_pos = Vector3(lerpf(20.0, 3.5, smoothstep(0.0, 1.6, u)), SimConsts.BALL_RADIUS, 1.0)
					return "Setting as the ball comes near"
				2:
					s.in_play = false
					s.player_facing[0] = PI * 0.5
					s.ball_pos = Vector3(6.0, SimConsts.BALL_RADIUS, 4.0)
					return "Hands on hips at a stoppage"
			s.player_stamina[0] = 0.1
			s.player_pos[0].x = 3.2 * (u - 1.0)
			s.player_vel[0].x = 3.2
			s.player_anim[0] = SimConsts.Anim.RUN
			s.ball_pos = Vector3(25.0, SimConsts.BALL_RADIUS, 0.0)
			return "Tired: stamina 0.1"
		10:
			# Two looks a sample, one over each shoulder, as `_consider_scan`
			# alternates them.
			var looks := [0.4, 1.2]
			for i in looks.size():
				if u >= looks[i]:
					s.player_scan_tick[0] = int(round((float(clip) * 2.0 + looks[i]) / SimConsts.DT))
					s.player_scan_dir[0] = s.player_facing[0] + (1.0 if i == 0 else -1.0) * SimPerception.SCAN_TURN
			s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, -3.0)
			if clip == 0:
				return "Scan standing"
			if clip == 3:
				s.ball_pos = contact
				s.player_anim[0] = SimConsts.Anim.HOLD
				return "Scan with his foot on the ball" + _foot_name(s)
			var speed := 2.0 if clip == 1 else 4.5
			s.player_pos[0].x = speed * (u - 1.0)
			s.player_vel[0].x = speed
			s.player_anim[0] = SimConsts.Anim.JOG if clip == 1 else SimConsts.Anim.SPRINT
			return "Scan jogging" if clip == 1 else "Scan sprinting"
		9:
			var directions := [Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0)]
			var travel: Vector3 = directions[clip]
			var elapsed := clampf(age, 0.0, 0.45)
			s.player_pos[0] = travel * (0.65 * elapsed - 0.45 * elapsed * elapsed)
			s.player_vel[0] = travel * (0.65 - 0.9 * elapsed) if age >= 0.0 and age < 0.45 else Vector3.ZERO
			if age >= 0.0 and age < 0.45:
				s.player_anim[0] = SimConsts.Anim.STUMBLE
			s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, -3.0)
			return "Stumble: catch the step, load the knee and recover — " + ["left", "right", "forward", "backward"][clip]
		7:
			if clip < 2:
				var roll := clampf(age, 0.0, 0.8)
				s.ball_pos = contact + Vector3(roll * 0.75, 0.0, 0.12 if clip == 0 else -0.12)
				s.ball_vel = Vector3(0.75 if age >= 0.0 and age < 0.8 else 0.0, 0.0, 0.0)
				if age >= 0.0:
					_touch(s, at, SimTelemetry.Touch.DRIBBLE, contact, Vector3.ZERO, Vector3(0.75, 0.0, 0.0))
					s.player_anim[0] = SimConsts.Anim.HOLD if age < 1.3 else SimConsts.Anim.IDLE
				return "Sole contact, roll and release" + _foot_name(s)
			contact = Vector3(0.2, 1.2 if clip == 2 else 1.45, 0.0)
			_aerial(s, at, contact, age)
			var incoming := Vector3(-3.0, -0.6, 0.0)
			var outgoing := Vector3(0.45, -2.2, 0.0)
			s.ball_pos = contact + (incoming if age < 0.0 else outgoing) * age
			s.ball_pos.y = maxf(SimConsts.BALL_RADIUS, s.ball_pos.y)
			s.ball_vel = incoming if age < 0.0 else outgoing
			if age >= 0.0:
				_touch(s, at, SimTelemetry.Touch.CHEST, contact, incoming, outgoing)
				if age < 0.5:
					s.player_anim[0] = SimConsts.Anim.CHEST
			return "Chest: meet, absorb and step after the drop"
		8:
			var sliding := clip >= 2
			contact.x = 0.35 if clip == 0 else 0.85
			if sliding:
				var travel := clampf(age, 0.0, 0.65)
				s.player_pos[0].x = 2.0 * travel - 1.5 * travel * travel
				s.player_vel[0].x = maxf(0.0, 2.0 - 3.0 * travel) if age >= 0.0 and age < 0.65 else 0.0
			s.ball_pos = contact + Vector3(maxf(age, 0.0) * 1.5, 0.0, 0.0)
			if age >= 0.0:
				_touch(s, at, SimTelemetry.Touch.TACKLE, contact, Vector3(-1.0, 0.0, 0.0), Vector3(1.5, 0.0, 0.0))
				if age < (0.7 if sliding else 0.45):
					s.player_anim[0] = SimConsts.Anim.SLIDE if sliding else SimConsts.Anim.TACKLE
			return ("Slide, trailing knee and seated recovery" if sliding else ("Compact poke" if clip == 0 else "Stretching lunge")) + _foot_name(s)
		0:
			s.player_pos[0] = movement(t)
			s.player_vel[0] = (movement(t + 0.001) - movement(maxf(t - 0.001, 0.0))) / 0.002
			s.player_facing[0] = PI * smoothstep(5.0, 6.0, t)
			s.player_anim[0] = SimConsts.Anim.RUN if s.player_vel[0].length() > 0.1 else SimConsts.Anim.IDLE
			s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, -3.0)
			return "Accelerate and brake" if t < 3.0 else ("Backpedal" if t < 5.0 else ("Turn in place" if t < 6.0 else "Side steps"))
		6:
			var direction := 1.0 if clip % 2 == 0 else -1.0
			if clip < 2:
				var run := maxf(u - 0.35, 0.0)
				s.player_pos[0].x = direction * (-2.0 + 1.6 * run * run)
				s.player_vel[0].x = direction * 3.2 * run
				s.player_facing[0] = 0.0 if direction > 0.0 else PI
			else:
				var run := maxf(u - 0.55, 0.0)
				s.player_pos[0].z = direction * (-2.0 + u + 1.4 * run * run)
				s.player_vel[0].z = direction * (1.0 + 2.8 * run)
				s.player_facing[0] = direction * PI * 0.5 * smoothstep(0.65, 1.65, u)
			s.player_body_slaved[0] = 1 if clip < 2 or u > 0.65 else 0
			s.player_anim[0] = SimConsts.Anim.RUN if s.player_vel[0].length() > 0.1 else SimConsts.Anim.IDLE
			s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, -3.0)
			return ("First driving steps" if clip < 2 else "Jockey, open hips and chase") + (" — left" if direction > 0.0 else " — right")
		5:
			var direction := 1.0 if clip % 2 == 0 else -1.0
			var rate := (PI / 0.55 * 0.5 if clip < 2 else 0.45) * direction
			var bending := clampf(u - 0.5, 0.0, 0.55 if clip < 2 else 1.5)
			var angle := rate * bending
			var speed := 2.6
			var travel := Vector3(cos(angle), 0.0, sin(angle))
			s.player_pos[0] = Vector3(-2.0 + speed * minf(u, 0.5), 0.0, 0.0) \
				+ Vector3(sin(angle), 0.0, 1.0 - cos(angle)) * speed / rate \
				+ travel * speed * maxf(u - 0.5 - bending, 0.0)
			s.player_vel[0] = travel * speed
			s.player_facing[0] = angle
			s.player_anim[0] = SimConsts.Anim.RUN
			s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, -3.0)
			return ("Sharp cut" if clip < 2 else "Running curve") + (" — left" if direction > 0.0 else " — right")
		1:
			var trap := clip < 2
			var incoming := Vector3(4.0, 0.0, 0.0) if trap else Vector3.ZERO
			var outgoing := Vector3(0.4 if trap else 1.6, 0.0, 0.0)
			if trap:
				contact.x = -0.45
				s.player_facing[0] = PI
			else:
				s.player_pos[0].x = age * 0.8
				s.player_vel[0].x = 0.8
				s.player_anim[0] = SimConsts.Anim.JOG
			s.ball_pos = contact + (incoming if age < 0.0 else outgoing) * age
			s.ball_vel = incoming if age < 0.0 else outgoing
			if trap and age < 0.0 and age >= -0.4:
				s.player_receive_tick[0] = at
				s.player_receive_pos[0] = contact
				s.player_receive_in[0] = incoming
				s.player_receive_foot[0] = s.player_foot[0]
			if age >= 0.0:
				_touch(s, at, SimTelemetry.Touch.FIRST_TOUCH if trap else SimTelemetry.Touch.DRIBBLE, contact, incoming, outgoing)
				if age < (0.35 if trap else 0.4):
					s.player_anim[0] = SimConsts.Anim.TRAP if trap else SimConsts.Anim.KICK_LIGHT
			return ("Cushion a pass" if trap else "Nudge while moving") + _foot_name(s)
		2:
			if clip < 2:
				s.player_shielding[0] = 1 if u >= 0.25 and u < 1.35 else 0
				var travel := maxf(u - 1.4, 0.0)
				s.player_pos[0].x = travel * travel * 2.0
				s.player_vel[0].x = travel * 4.0
				s.player_anim[0] = SimConsts.Anim.JOG if travel > 0.0 else SimConsts.Anim.IDLE
				s.player_pos[1] = Vector3(-0.3, 0.0, -0.65 if clip == 0 else 0.65)
				return "Shield: widen, brace and step away — pressure on the " + ("right" if clip == 0 else "left")
			s.player_facing[1] = PI
			s.ball_pos = contact + Vector3(maxf(age, 0.0) * 1.5, 0.0, 0.0)
			if age >= 0.0:
				_touch(s, at, SimTelemetry.Touch.TACKLE, contact, Vector3(-1.0, 0.0, 0.0), Vector3(1.5, 0.0, 0.0))
				if age < 0.45:
					s.player_anim[0] = SimConsts.Anim.TACKLE
			return "Standing tackle" + _foot_name(s)
		3:
			if clip < 2:
				contact = Vector3(0.0, 2.0, 0.0)
				s.ball_pos = contact + Vector3(age * 2.0, -age * 0.3, 0.0)
				_aerial(s, at, contact, age)
				if age >= 0.0:
					_touch(s, at, SimTelemetry.Touch.HEADER, contact, Vector3(2.0, -0.3, 0.0), Vector3(2.0, 0.0, 0.0))
					if age < 0.45:
						s.player_anim[0] = SimConsts.Anim.HEADER if clip == 0 else SimConsts.Anim.JUMP
				return "Header and landing" if clip == 0 else "Jump and landing"
			s.ball_pos = Vector3(0.0, SimConsts.BALL_RADIUS, -3.0)
			if u < 1.2:
				s.player_anim[0] = SimConsts.Anim.FALL
			elif u < 1.8:
				s.player_anim[0] = SimConsts.Anim.GET_UP
			return "Fall, brace, kneel and stand"
		4:
			var catching := clip < 2
			contact = Vector3(0.4, (0.45 if clip == 0 else 1.8) if catching else 0.65, 0.0)
			var incoming := Vector3(-3.0, 0.0, 0.0)
			var outgoing := Vector3.ZERO if catching else Vector3(4.0, 1.0, 0.0)
			s.ball_pos = contact + incoming * age if age < 0.0 else contact + outgoing * age
			if age >= 0.0:
				_touch(s, at, SimTelemetry.Touch.KEEPER_CATCH if catching else SimTelemetry.Touch.SHOT, contact, incoming, outgoing)
				if catching:
					s.ball_pos = contact.lerp(Vector3(SimKeeper.HOLD_REACH, SimKeeper.HOLD_HEIGHT, 0.0), smoothstep(0.0, 0.5, age))
					s.player_anim[0] = SimConsts.Anim.KEEPER_CATCH if age < 0.6 else SimConsts.Anim.KEEPER_HOLD
				elif age < 0.4:
					s.player_anim[0] = SimConsts.Anim.VOLLEY
			return ("Low catch" if clip == 0 else "High catch") if catching else "Volley" + _foot_name(s)
	return ""


## The sim's forecast of a ball in the air reaching him (`SimMatch.AERIAL_LEAD`).
static func _aerial(s: SimSnapshot, tick: int, at: Vector3, age: float) -> void:
	if age < 0.0 and age >= -SimMatch.AERIAL_LEAD:
		s.player_aerial_tick[0] = tick
		s.player_aerial_pos[0] = at


static func _foot_name(s: SimSnapshot) -> String:
	return " — left foot" if s.player_foot[0] == SimAttributes.FOOT_LEFT else " — right foot"


static func _touch(s: SimSnapshot, tick: int, kind: int, at: Vector3, incoming: Vector3, outgoing: Vector3) -> void:
	s.player_touch_tick[0] = tick
	s.player_touch_kind[0] = kind
	s.player_touch_pos[0] = at
	s.player_touch_in[0] = incoming
	s.player_touch_out[0] = outgoing
	if SimTouch.is_footed(kind):
		s.player_strike[0] = tick
		s.player_contact[0] = at
		s.player_strike_line[0] = SimConsts.horizontal(outgoing).normalized()
