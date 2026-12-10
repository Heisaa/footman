# The football

What a footballer does, whether the engine does it, and where. Read it before
watching a match, so an absence is recognised as one: a cross nobody attacks is
a missing run, not a bug in crossing.

**built** — the engine does it. **partial** — some of it; the rest is named.
**absent** — a footballer does it and this engine does not.

When a row changes, change it here; what it cost is in the commit. What is next
is `docs/BACKLOG.md`. The old long entries, with every measurement up to
2026-09-05, are `git show 931380d:docs/THE_FOOTBALL.md`.

*Built* on an attacking row means judged against the defence of the day. The
defensive pass ends with a re-watch of the attack.

## With the ball at his feet

| Behaviour | | Where |
|---|---|---|
| Pass to feet, aimed a step to the free side of the marker | built | `SimPassOptions.add_passes`, `FREE_SIDE_STEP` |
| Find the free man, at a weight he can take | built — the receiver's touch is priced at the pace the ball meets him and the time he will have once it arrives; a poor touch costs little in open grass and all of it on a man about to be closed. The roller and the driven ball are the two weights | `SimPassModel.receiver_touch`, `receiver_time`, `SimReceive.touch_difficulty` |
| Through ball in behind | built | `SimPassOptions.add_passes`, `SimPassModel.behind_aim` |
| Shot, with a chosen placement | built | `SimShotOptions.add_shot`, `SimShotOptions.pick_shot_aim` |
| A shot later is priced against the defence then | built — the shot a carry or a setting touch leads to is scored with the blockers and the pressure that will have closed by the time it is struck, so the chance on offer is taken rather than carried into two men | `SimShotOptions.expected_goals` (`delay`), `_pressure_after` |
| Clearance | built — along the line his body allows: upfield and wide, else the touchline, else behind wide of the post; priced along the same line | `SimHoldOptions.add_clear`, `SimTouch.clear_line`, `FOOT_ARC` |
| Carry, eight probed directions | built — its room ends at the goalkeeper, not the paint; priced as a man with the ball at his feet, charged for the body along his run rather than his hips alone | `SimCarryOptions.add_dribbles`, `keeper_room`, `SimExecution.carry_facing` |
| Knock past a man, and race him | built — at any pace, past either shoulder, sized by the run he can make; he runs onto it at its pace, and the man it goes past is priced with his leg as it goes by | `_add_burst`, `stride_run`, `_meet_ball`, `SimMovement.run_onto`, `SimCarryOptions.met_at_touch` |
| Hold — the settling touch | built | `SimHoldOptions.add_hold`, `SimExecution.play_hold` |
| The dwell — a free man keeps it a beat and looks again | built | `SimDecision.scan_gain` |
| Time on the ball, read as time | built — how soon the first opponent he knows of can reach him, beside the man on him now; the take-down, the dwell, the cost of a wait and the run worth waiting for read it. A man he has not looked for is late in his reckoning | `SimContext.time_free`, `closed_on` |
| Orient before the act | built — a price, and a gate | `readiness`, `_apply_set_damp`, `SET_STRIKE_FLOOR` |
| First touch, and the turn | built | `SimReceive.first_touch` |
| Receive on the half-turn | built — the hips opened while the ball travels | `SimMovement.orient_receiver`, `SimPlayer.look_target` |
| The layoff | built | `SimTouch.redirect_share` |
| A setting touch before the long ball or the shot | built | `SimHoldOptions.add_set_touch` |
| The planted foot (53) | built — shots, lofted balls, crosses, passes to feet and kicked restarts wind up and strike later (about 0.45 s long, 0.15 s rolled, none first-time); he runs to the spot, turns his hips and plants beside the ball; a challenge inside it rushes or takes the strike | `SimExecution.wind_up`, `fire`, `SimPlayer.strike_at`, `SimTouch.windup_for` |
| Body facing priced into the strike | built | `SimStrikeModel.facing_penalty`, `strike_scale` |
| A stronger foot, and a ball shown onto the weaker one | built | `SimStrikeModel.foot_cost`, `foot_choice` |
| Bend, meant | built — the driven pass and the through ball price a bend round a defender, trivela as fallback; a meant bend is lifted, since a flat skimmer cannot bend enough to beat a leg. The shot is struck three ways (laces straight, inside bent and slower, outside at full pace for control) and takes the best against the bodies and the keeper; the finisher picks the corner his foot bends away from the keeper | `SimStrikeModel.curl_for`, `SimBallistics.curl_bow`, `SimPassOptions._bend`, `SimKeeper.beaten_chance` |
| A bend a viewer can see | built — sidespin's sideways force doubled (`MAGNUS_CURL_GAIN`); a trail behind a ball in the air | `SimConsts.MAGNUS_CURL_GAIN`, `SimMatchView3D._update_trail` |
| The bend and the dip, misread | built — every man reads a curling or dipping ball off its line now and anticipates part of the swerve by `awareness`; the read corrects as the ball bends. A keeper dives at the ball he read: bent away from him he loses the whole gap, bent into his dive only the part off its line | `SimTrajectory.seen`, `bend_read`, `SimKeeper._misread_cost` |
| The free kick over the wall | built — whipped with the foot's bend and dipped, so it is up at the wall's heads and down under the bar | `SimSetPiece._plan_free_kick`, `SimStrikeModel.FK_DIP` |
| The clipped ball that checks | absent — lofted balls carry no backspin (`LOFT_BACKSPIN`) and run on | `SimTouch.LOFT_RUNON_SHARE` |
| Shielding | built — the hips turned away, worth the body actually between | `SimExecution.play_hold`, `SimMovement`, `SimDuel.shielded` |
| Backheel, dummy, first-time pass | built — the aim error grows with the turn and the pace of the ball against the man; passes and shots alike, and the shot prices it as the share of the frame the strike still finds, volleys included | `SimTouch.first_time_aim`, `SimStrikeModel.on_target`, `SimHoldOptions.add_dummy` |
| Control it when there is time | built — taking an arriving ball down is priced against the ball he would play once it is under control (no first-time error, the wind-up), less what the wait costs under pressure | `SimDecision.hold_score`, `as_controlled` |
| Chip the keeper, round him, square it across | built | `SimShotOptions.add_chip`, `_round_the_keeper`, `SQUARE_CONVERT` |
| Firm pass driven low | built | `DRIVEN_LANE`, `SimBallistics.ground_launch` |
| Lofted pass, cross | built — landed short so the hops carry the rest; the cross has two flights and picks one | `SimPassOptions.add_passes`, `LOFT_RUNON_SHARE` |
| Give-and-go, and the executed one-two | built | `SimPatterns._try_one_two` |
| Beating a man — the knock, the cut, the feint | built | `SimCarryOptions.try_beat`, `SimCarryOptions.add_feint` |
| Drawing a foul | built | `SimDuel.INVITE_CONTACT` |
| Time on the ball, two to three seconds | partial — about one (28) | `SimDecision`, `SimTouch` |
| Two tempos — settle, probe, attack | built — caused by the ball and the man free between the lines; the attack is carries more than quick passes | `SimTempo` |

## Without it, attacking

| Behaviour | | Where |
|---|---|---|
| Come and meet it, move into space, run in behind | built | `SimOffBall` SHOW / SPACE / BEHIND |
| Check away and come back | built | `SimOffBall._commit` |
| Drop into the pocket between the lines | built | `SimOfferPoints.pocket_point` |
| Drop off the back to be free for the ball back | built | `SimOfferPoints.drop_point` |
| Decoy run | built | `SimOfferPoints.decoy_point` |
| Anticipate the second ball | built | `SimOfferPoints.second_ball_point` |
| Stay onside | built | `SimReferee.believed_offside_line` |
| Hold shape, slide with play | built — the shape follows an eased ball (`ctx.shape_ball`) and eases between attacking and defending forms | `SimShape.shape_position`, `SimContext.shape_phase` |
| Split the back line to build out | built | `SimShape._build_up_width` |
| Hold width on the touchline | built | `SimOfferPoints.wide_point` |
| Overlap, underlap, third man, switch | built | `SimPatterns` |
| Break on the counter | built | `SimPossessionValue.break_on`, `SimOffBall` |
| Attack a cross — near post, far post, the pull-back | partial — three claimed points, the cross aimed at the man; the winger now goes down the line and cuts it back, and the man it reaches holds it instead of striking (the time step) | `SimOfferPoints._box_claims`, `SimPassOptions.add_pullback`, `SHOT_PASS_LENGTH` |
| Arrive as the ball does | built | `SimOffBall.MEET_EASE` |
| Agree the pass before it is struck — show for it, meet it, be set | built — the man it is for learns it at the plant if he can see the passer, stops the wrong run, meets the ball on its path a beat early (in front of his marker when marked), and contests it with his first touch | `SimReceiving` (`docs/PROPOSAL_RECEIVE.md`) |
| Link the defence to the strikers | built — the playmaker and half of each central midfielder stand between the lines in possession (30 has the rest) | `SimShape.link_station` |
| Be served when the run is made | partial — the run in behind is served; the box run rarely (33) | `SimOffBall`, `SimPassOptions.add_passes` |
| Attack the box while a cross is coming | built — the box run is lifted while a man of ours is wide on the ball in the final third, the man on the ball never claims a box point, and a far-side runner is judged by his distance from goal, not from the ball | `SimOffBall.BOX_CROSS_RUN`, `_box_claims` |

## Defending

| Behaviour | | Where |
|---|---|---|
| Who leaves shape for the ball | built | `SimChase.assign_chasers` |
| Press harder or sit deeper, from the plan | built | `SimTactics` |
| Press as a unit | built — up the pitch with cover behind, the presser goes for the ball at pace instead of standing off, and each support presser stands in the passing lane to a different dangerous outlet | `SimDefending.press_on_weight`, `_press_lane_point` |
| Mark a man — tight near the ball, zonal away from it | built | `SimPlayer.marking_target`, `SimMovement.mark_tightness` |
| Recovery run | built | `SimMovement` |
| Intercept, tackle, poke | built — the man their pass rolls past gets a leg to it: the chase counts a leg's reach off a pass's line, and up to two men a side go into its lane on top of the chaser when they meet it before its receiver | `SimDuel`, `SimTouch.poke`, `SimChase.leg_point`, `_add_lane_legs` |
| React to the strike only once it is news | built | `SimDuel.ball_news_age` |
| Hold a line, offside off it | built | `SimReferee.offside_line` |
| Block a shot | built — a body in front throws itself on the backlift | `SimDuel.commit_blocks`, `block_chance` |
| A committed move does not steer | built — slide, dive, leap and fall | `SimPlayer.commit_move` |
| Cover a beaten teammate | built | `SimDefending.pick_cover`, `Errand.COVER` |
| Jockey, show him wide | built | `SimDefending.jockey_point`, `Errand.JOCKEY` |
| Step in on a carrier who runs at him | built | `step_in_weight`, `SimDuel.STEP_IN_COMMIT` |
| Escort a dying ball over the line | built | `SimDefending.escort_wanted` |
| Put it out under pressure | built — near his own line with a man on him, a defender plays it over the goal line for a corner or the touchline for a throw, priced at what the restart is worth to them | `SimHoldOptions._add_put_out` |
| Block a cross | built — the man closing the crosser reads the backlift and throws himself at it, as at a shot | `SimDuel.commit_blocks` |
| Spring an offside trap | built — deters the through ball, catches nobody | `SimDefending.consider_trap` |
| The deliberate foul | built — rare, because breaks are rare | `SimDuel._cynical` |
| Defend the penalty area | built — presser from goal-side, second man on the shot line, the clearing header; a defender beaten to their ball closes the man who wins it, goal-side and at a sprint, and their man on the ball is closed by whoever reaches him, not down his touch's roll | `SimDefending.LANE_STANDOFF`, `close_receiver`, `box_carrier_weight` |

## In the air

Below `SimConsts.FOOT_REACH_HEIGHT` it is feet; above `SimAerial.HEADER_FROM` a
header; between, the chest.

| Behaviour | | Where |
|---|---|---|
| Height decides who can play it | built | `SimTouch.playable_height` |
| Head it — clear, shoot, flick on, nod down for himself | built | `SimAerial.play`, `_head_down` |
| The ball is at his head | built — a header is met within a lean of his feet (0.8 m), and he goes to where the ball comes into his head's reach, a lean short of under it, not to where it would reach his chest; the leap adds height | `SimAerial.head_range`, `leap_reach`, `SimMovement.intercept_at`, `SimChase.leg_point` |
| A header comes off his forehead | built — whatever it is for, the push is within a neck's turn of the way he faces: a ball coming at his face goes back or across him, one crossing him is turned or flicked on, and one from behind his ear is only glanced. The man going to a ball in the air watches it in, opened upfield against theirs and a little to goal on his own side's; his clearing header takes the first of upfield and wide, the touchline, and behind wide of the post that his forehead can send | `SimAerial.off_the_forehead`, `NECK_ARC`, `_glance`, `SimMovement.orient_under_ball`, `orient_receiver` |
| A header's pace is his neck's | built — his head thrown at the ball on top of his own run: a ball turned across him keeps its pace, one sent back the way it came loses most of it, a man running onto it heads it harder than one standing; the error in it only costs. At goal it is thrown; cleared or nodded to a man it is placed, at 0.72 of that. The header on the end of a cross is priced for a man standing under it, which is how they are met | `SimAerial.header_pace`, `neck_speed`, `NOT_AT_GOAL_POWER`, `cross_arriving` |
| Chest it down | built | `SimReceive.chest` |
| Let a dropping ball come | built | `SimAerial.lets_it_drop` |
| Contest it in the air | built — heading for the timing, and whoever gets his head highest: his height and his leap | `SimDuel`, `SimAerial.leap_reach` |
| Height | built — the body, head reach and the leap, a keeper's reach, the figure | `SimPlayer.height` |
| A ball off a body nobody meant it to hit | built — off a shin, a back, a thigh, bouncing soft; his touch for the restart, not a play for offside; not the keeper's, whose body is his save model's | `SimTouch.body_contact` |
| Volley on purpose | built | `SimTouch.VOLLEY_FULL` |
| Attack a corner, head it at goal | partial — headed attempts are rare (29) | `SimSetPiece._corner_choose` |

## The goalkeeper

| Behaviour | | Where |
|---|---|---|
| Shot stopping, dive, parry, catch | built — a ball at him is saved behind it, held or spilled, with no dive; one he reaches for is a dive that lands short when it does not save it; his body is a body when he has not reacted or is down | `SimKeeper`, `_body_save`, `MISS_SHORT` |
| Where a parry goes | built — a full hand round the post, a fingertip in front | `SimKeeper._take_the_save` |
| Starting position, sweeping, smothering | built | `SimKeeper` |
| Narrow the angle | built | `SimKeeper._narrowed_station` |
| Claim a cross | built | `_claim_target`, `_try_gather` |
| Distribution, short or long | built | `decide_with_ball` |
| Shooting at pace and on empty legs, priced | built | `SimShotOptions.SHOT_AT_PACE` |

## Set pieces, and the laws

| Behaviour | | Where |
|---|---|---|
| Kick-off, throw-in, goal kick, corner, free kick, penalty | built | `SimSetPiece` |
| Wait for the signal, the run-up | built | `SIGNAL_DELAY`, `RUN_UP` |
| A wall | built | `SimSetPiece._wall_spots` |
| A restart the side reorganises around | partial — one corner routine; delivery lands off the post (29); the goal kick goes nowhere (43) | `SimSetPiece._corner_choose` |
| Offside at the moment of the pass | built | `SimReferee` |
| The back-pass law | built — a ball his side kicked or threw to him the keeper plays with his feet, and goes to rather than dives at | `SimKeeper.is_back_pass` |
| Fouls, cards, a red that removes a man | built | `SimReferee` |
| Added time | built | `SimReferee.add_stoppage` |
| Advantage | absent — `SimReferee`'s header claims it | |
| Substitutions, injuries | absent | |

## The body, the man, and what he knows

| Behaviour | | Where |
|---|---|---|
| Stamina, fatigue, sharpness | built — the match's pool, and a short-term store a sprint spends in seconds and a walk refills in a minute and a half | `SimPlayer.stamina`, `burst` |
| Every attribute does something | built | `SimOffBall`, `SimKeeper`, `SimRole._WEIGHTS` |
| A player different, not only better | absent (38, 44) | |
| Wet pitch, uneven surface | built | `SimEnv` |
| Believed positions, stale and noisy | built | `SimPerception`, `ctx.beliefs` |
| Options gated by what he can see | built | `SimPerception.can_see` |
| The body as its own state — side-step, backpedal | built | `SimPlayer.look_target` |
| The scan — a look over the shoulder | built in the sim — refreshes and stamps the arc behind him, as often as `awareness` and the plan's patience say, never with the ball arriving; the drawn head still turns with the hips | `SimPerception._consider_scan`, `SimPlayer.scan_dir`; `SimMatchView3D.pose_gait` |
| Morale | absent — written on a goal, read by nothing | `SimMatch` |
| Reading the score and the clock | built — behind late, the plan's dials go more direct, riskier and higher, the shape squeezes up to 10 m and one more man goes in behind and into the box; ahead late, the reverse | `SimGameState` |

## Proposal numbers

Cited from code comments as `docs/THE_FOOTBALL.md N`. Open ones are in
`docs/BACKLOG.md`.

| # | Subject | State |
|---|---|---|
| 2 | The shot model blind to pace and empty legs | built, `SHOT_AT_PACE` |
| 3 | Where a parry goes | built |
| 4 | An observation wanting the owner's seed | struck |
| 5 | Blocks, the box defended, the keeper narrowing | mostly built; rest open |
| 8b | The value map, multi-step | built |
| 12 | A pass gated by what he can see | built |
| 14 | `teamwork` and `distribution` doing something | built |
| 15 | `decisions` in the FB, W and ST weights | built |
| 19 | Paired-run contrast | built, `./run.sh branch` |
| 23 | The lofted ball sits down for its man | built, `LOFT_RUNON_SHARE` |
| 24 | Pass model calibration | built where balls are played: the lane and the ball into space priced over the struck ball, the ball in the air over where it lands; the driven ball and the rarely-chosen bottom open |
| 26 | The driven pass | built |
| 27 | The direct plan and the longer ball | open |
| 28 | Touch rate | open |
| 29 | The box, the cross, the corner | cross built; corner open |
| 30 | Link players, positional play | link built; rest open |
| 31 | The one-two | built |
| 32 | Inviting contact, the feint at a standstill | built |
| 33 | The runner ahead of the ball | generated and served; rate open |
| 34 | The score and the clock | built, `SimGameState` |
| 35 | The stronger foot | built |
| 36 | Bend by the foot | built |
| 37 | The two tempos | built |
| 38 | Style, not only quality | open |
| 39 | The carry in the one-on-one | built |
| 40 | The keeper in the one-on-one | built |
| 41 | The orientation beat, enforced | built |
| 42 | The aerial duel, and nodding it down | built |
| 43 | The goal kick | open |
| 44 | A centre-back as fast as a striker | race fixed, and the unseen defender no longer brakes; the draw open |
| 45 | The take-on | built |
| 46 | Where the shot is taken from, the settling touch | built |
| 47 | The ball running away from its carrier | built |
| 48 | The carry's run-out | built |
| 49 | The shot appetite | taken out; how often a side shoots is the shot's own price (`docs/PROPOSAL_HONEST_PRICES.md`) |
| 50 | Corners | put-outs and cross blocks built; about 1.6 a team a match |
| 51 | The byline | open |
| 52 | The committed move | built |
| 53 | The planted foot | built |
