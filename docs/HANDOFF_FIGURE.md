# Handoff: the figure

Where the player figure's look and motion can go next, ordered by what each
item buys on screen. Each says what is wrong, where it lives and how to tell it
is fixed. None of it touches `sim/`.

## Where things stand

- **The players in a match are the Blender `.glb` files**,
  `presentation/models/body_*.glb`, built by `./art/model.sh` from `art/toy/`.
  `SimCharacterModel.build` loads them; `SimCharacterBuilder`'s primitives are
  only the fallback.
- **The head has depth.** `SimCharacterModel._shape_head` scales depth by the
  head's size alone, and `head_width` and `head_height` vary width and height.
  `art/toy/figure.py:deepen` carries everything behind the ear plane back by
  `REAR` (0.16): the skull is 0.617 m deep against 0.577 m tall at 1.78 m.
  Every part that reaches behind the ears goes through `deepen`, and a new one
  has to as well or it is left inside or outside the skull.
- **A change in `art/toy/` means re-exporting all five bodies**, then
  re-importing:

      for b in standard heavy lean giant sprite; do ./art/model.sh --body $b; done
      ./run.sh check

  Blender 5.2.2 wrote the current files. `--shot` writes a `.glb` as well, into
  `presentation/models/` unless `--out` says otherwise.
- **Looking at it:**

      ./run.sh parade --seed 7 --man 4 --plain --hair N --still --turn 90
      ./art/model.sh --sheet /tmp/cuts.png --yaw 90

  The first puts cut N and the next three on one man (`--turn 160` for the
  backs, `--elevation 40` for the match's angle); the second is every cut at
  once, in profile.

## 1. The long haircuts

Cuts 9 collar length, 10 long, 14 mullet, 26 centre parting with curtains and
28 side parting long, and to a degree 20 ponytail and 24 shaggy
(`art/toy/hair.py:LIBRARY`).

Every cut is one shell, the skull lifted and grown, whose bottom ring is the
hairline. A long cut holds the back of that shell at the occiput's depth, ends
it in locks and hangs the part below the occiput on a node of its own.

1. ~~**The underside is one polygon.**~~ Done: `M.tube`'s `hem` steps the rim
   in by `HEM` (1.8 cm), an inner wall climbs back up inside the shell, and a
   fan closes it inside the skull.
2. ~~**Long hair falls; this hair sticks out.**~~ Done: `hang` holds the back
   at the occiput's depth down to the hem; `flick` turns the mullet's end out.
3. ~~**The hem is one hard edge.**~~ Done: `locks` breaks it into four to six
   tongues round the back, seeded by the cut (`hair.py:_Locks`), on 48
   segments crowded to the back.
4. ~~**The mass is a slab.**~~ Done: a shallow groove runs up the hanging hair
   from each notch between two locks (`GROOVE`, `GROOVE_TOP`).
5. ~~**It is rigid on the head.**~~ Done: a long cut's fall and the ponytail
   hang on `TailNN`, which `SimMatchView3D.pose_tail` swings on an
   under-damped spring, softly clamped at 0.45 rad.
6. ~~**The ponytail is a twig.**~~ Done: tied at the occiput, full below the
   band, five strands, tapering to a round end (`hair.py:_pony`).
7. ~~**Length does not read from behind on 26 and 28.**~~ Done: their backs end
   at 0.595 and 0.585 of height, below 25 and 27.
8. ~~**One flat colour.**~~ Done: `art/model.py:bake_shade` bakes each cut's
   shade into a colour attribute, `shade` (`COLOR_0` in the file), and
   `SimCharacterBuilder.hair_material` multiplies it in. Ambient occlusion
   against the skull, the ears, the neck, the shirt and the cut itself, times
   which way the surface faces, so the crown is lightest and the hem, the
   inside of a long cut, the roots at the hairline and the creases between
   curls are darkest. A long cut's two parts are shaded as the one cut they
   are at rest (`hair.py:whole`), or the seam between them shows.

## 2. The model

1. ~~**The headband shows through the hair in yellow fragments.**~~ Done: one
   band per cut, `BandNN` numbered as the cut, fitted over the finished skull
   and shell at every angle (`hair.py:band`), so it lies on the skin across the
   forehead and over the hair everywhere else. `SimCharacterModel.build` shows
   the one for the man's cut when he draws a headband. `Accessory0` is gone.
2. ~~**The shorts open at big hip angles.**~~ Done: `CuffL` and `CuffR` at the
   hip pivots, off `Player`, each carrying a ring of the shorts hidden in the
   seat at rest. `SimMatchView3D.pose_cuffs` turns them half way between the
   spine and the hip, in angle and in place, every frame. On the way,
   `_shape_body` widens the leg of the shorts with the thigh, which it had
   never done: the name was cut at its first underscore.
3. ~~**The eye whites stand proud of the face in profile.**~~ Done: the pole
   stood 6-9 mm past the face's profile and now stands -1.5 to 3.5. Flattening (`EYE_DEPTH` 0.90 to 0.80) is the smaller part: the brow
   is in front of the top of every bead, so a flatter dome shows less of it and
   at 0.42 every man scowled. The larger is `SimCharacterModel.EYE_TURN`: the
   model's face is flatter than the sphere the beads are posed on, so each turns
   0.7 as far, about a point towards its outer edge (`EYE_PIVOT`), and the nose
   side that stood out in profile comes back. `tools/_eye_probe.gd` measures it.
4. ~~**Nobody can find the keeper.**~~ Done: `SimAppearance.keeper_kits` dresses
   each keeper in the first of `SimPalette.KEEPER_COLOURS` that clashes with
   neither side nor the other keeper, shirt, shorts and socks, and
   `SimCharacterModel.dress_keeper` gives him gloves, his hands and thumbs in
   `SimPalette.GLOVES` and a size up. In the match and the parade. He still has
   the outfield man's short sleeves; the reference's keeper wears long ones.

## 3. Animation

Every pose is computed from scratch each frame (`match_view_3d.gd:_pose`);
nothing carries over from one frame to the next but a few metas.

1. ~~**Cross-fade on a change of state.**~~ Done: `_fade`, before the contact
   solvers, eases the last frame's pose out over 0.15 s as an offset on the new
   one. A change of state is the anim, a named pose, leaving the grass, the ball
   going dead, an aerial forecast coming and going, and the gait restarting its
   cycle for a cut or a first stride. `pose-audit` counts what is left as
   "snap", a hand, a boot or the head 35 cm from where it was a frame before:
   230 on seed 1's minute without the fade, 34 with it, and planted feet still
   0. Measuring it found a scan looking straight behind flipping from one
   shoulder to the other as the man turned; a look now keeps the side it
   started on.
2. ~~**The torso does not counter-rotate.**~~ Done: `pose_gait` twists the spine
   with the arm swing, about 7 degrees each way flat out and 3-4 at a jog
   (`GAIT_TWIST`), and the neck turns back by as much so the face keeps the
   line of the run.
3. ~~**Blinks.**~~ Done: `SimMatchView3D.blink`, every 2-6 s on each man's own
   schedule and on a bump, a header, a tackle or going down, squashes the beads
   after the expression has set them.
4. ~~**The pupils do not look.**~~ Done: `pose_gaze` turns each pupil about its
   bead's middle toward the ball, or the way he is scanning, up to 0.45 rad
   across and 0.3 up or down.
5. ~~**Squash and stretch.**~~ Done: `_pose_squash`, 5% down and half that out
   on `Spine` for 0.1 s as a header lands, a hard kick's plant foot goes in and
   a tackle meets the ball.

## Left

- **The strike solver pops the kicking boot to the ball**, up to 0.78 m in a
  frame: most of what `pose-audit`'s "snap" still finds, with the stumble's
  contacts. It runs after the fade, as it has to.
- **Seed 11 fails "kick missed the ball"**, 3 strikes of 19 (tick 758, #10
  `KICK_HARD`, 0.44 m), with this work's scripts and without them.
  `docs/STATUS.md` says the audit passes on 3, 7 and 11.

## 4. Tooling

- ~~`./run.sh poses` comes out at 1280x1024.~~ Done: a 1920x1080 screen and an
  orthographic camera on four rows.
- ~~`./art/model.sh --sheet` puts the fifth row under the floor.~~ Done: the
  grid is lifted by the rows below the middle. `--extra 0` puts each cut's
  headband on it.
- Without a GPU Godot falls back to `opengl3`, which has no SSAO, so a
  screenshot taken that way has none of the crease shading and is flatter than
  the game. The hair's baked shade is the same in both.
