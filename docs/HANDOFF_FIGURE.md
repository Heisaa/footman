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
hairline. A long cut is that same shell with the back of its bottom ring
dragged down by `nape` and shaped by `point`. So the long rows read as a hood,
a cape or a tongue rather than as hair, and the fixes below are about giving
the hair a fall, an underside and an end.

1. **The underside is one polygon.** `M.tube` closes a shell's first ring with
   a single 32-sided cap (`mesh.faces[0]`). On a short cut that is a lid hidden
   inside the skull. On the first five cuts listed, the rim runs from the
   hairline down to the nape, so the cap is 7-10 cm out of flat and hangs
   4-16 cm below the chin: the flat, darker facet between cut 10 and the neck
   in profile, with a hard diagonal edge along its top. Close the shell with a
   hem instead: a band stepping in from the rim by the hair's thickness,
   1.5-2 cm, and from that inner ring a fan to a point inside the skull. The
   hem then has a thickness of its own, and a visible thickness is most of what
   makes the end of a lock read as hair.

   Check: no cut's `faces[0]` reaches below `SKULL[0][0]`, and the patch is gone
   at `--turn 90`.

2. **Long hair falls; this hair sticks out.** Below the occiput the shell still
   follows the skull in toward the neck, and the nape rim is pulled down and
   back to a point. In profile the mullet is a spike behind the neck and collar
   length a duck tail. Hair hangs from the widest point of the back of the head:
   for rings below the occiput (about 0.80 of height, where `deepen` peaks),
   hold the back half at the occiput's depth instead of following the skull in,
   so the profile drops straight down with a shadow between hair and neck. Then
   turn the last ring in a little, or out for the mullet's flick. A `hang`
   value per row, 0 on every short one, leaves the rest of the library alone.

3. **The hem is one hard edge**, a V or a straight cut, smooth all the way
   round. Break it into locks: four to seven tongues across the back, of
   staggered length, jogged by the cut's own seed the way `_curls` jogs the
   perm's lobes. Either scallop the rim (an angular term in `M._across`; it
   needs more than 32 segments round the head to show, and only one cut is ever
   drawn, so `HAIR_SEGMENTS` can rise for these rows) or hang lock meshes off
   the rim: short tapered tubes of three or four rings following the shell
   down. The perm already shows that separate lobes read in this register.

4. **The mass is a slab.** Below the occiput a long cut is one smooth surface
   with the shared clay bump on it. Three to six shallow vertical grooves, the
   parting groove in `_back_shape` turned on its side, make it read as combed
   hair. A normal map with vertical streaks on the hair material alone would do
   the same without geometry.

5. **It is rigid on the head.** A scan turns the neck up to `SCAN_NECK_MAX`
   (1.3 rad, about 75 degrees, `match_view_3d.gd`), and a cut hanging below the
   collar swings straight through the shoulder. Put the part below the occiput
   on its own node that lags the head on a damped spring and is clamped clear of
   the shoulders; long hair then has weight when a man stops or turns. The
   ponytail wants the same, and can bounce with the gait's bob.

   **Name the node with care.** `SimCharacterModel._choose_variant` collects
   every node matching `Hair*`, recursively, and if any of them is not `Hair`
   plus a number it falls back to sorting by position, which puts most of the
   squad in the wrong cut. `Tail10`, not `Hair10Tail`.

6. **The ponytail is a twig.** From behind it is a thin stalk under a small
   knob (`pony` and `tie` in `hair.py:one`, the stalk a sixth of a head wide).
   Fatter at the tie and tapering to the end, hanging from the occiput rather
   than standing off it, it reads as a tail of hair, and it is the cut that
   gains most from the swing in 5.

7. **Length does not read from behind on 26 and 28.** They are long at the
   sides and the front and end at the nape like 25 and 27. Some length at the
   back (`nape`) is what tells them apart from behind.

8. **One flat colour.** Every cut is a single matte colour. A darker underside
   and roots, written as a colour attribute at export and multiplied in by
   `SimCharacterBuilder.matte_material` (`vertex_color_use_as_albedo`), give a
   head of hair a top and an underneath, which reads as volume at match
   distance. The match does darken creases already
   (`SimCharacterBuilder.add_crease_shading`, SSAO), but only in renderers that
   have it, and it is the first thing its own comment says to switch off for
   frame time; a baked gradient survives both.

## 2. The model

1. **The headband shows through the hair in yellow fragments** on most cuts
   (`parade --seed 7`, men 1 and 3). `figure.py:extras` sizes it to the skull,
   1.04-1.06, under shells that stand at 1.05-1.36. Either build one band per
   cut off that cut's shell at 0.84 of height, or show it only with the short
   cuts and bald. The second can be decided in `SimCharacterModel.build` from
   the man's cut, so no draw moves and nobody's face changes.

2. **The shorts open at big hip angles.** In a hard kick or a full sprint the
   leg of the shorts (on `HipL`/`HipR`) swings out of the seat (on `Spine`) and
   skin shows between them. A cuff at each hip pivot carrying a short ring of
   shorts, turned by half the hip's rotation every frame, covers the seam; it is
   the usual fix for rigid parts. It adds a node to the contract in
   `docs/THE_MODELS.md` and a line to the poser.

3. **The eye whites stand proud of the face in profile.** Flatten the bead's
   depth in `SimCharacterBuilder._pose_eyes` rather than sinking it further:
   `art/README.md` records that a sunk bead becomes a sliver.

4. **Nobody can find the keeper.** He wears the outfield kit and has no
   gloves, and at the match camera a man is about 50 px tall. A keeper colour
   and gloves (paint `hand` and `thumb`) belong in
   `match_view_3d.gd:_build_players`, where `p.is_keeper` is known.

## 3. Animation

Every pose is computed from scratch each frame (`match_view_3d.gd:_pose`);
nothing carries over from one frame to the next but a few metas.

1. **Cross-fade on a change of state.** When `anim` changes, the body jumps to
   the new pose's first frame unless that pose fades itself in. One pass at the
   end of `_pose`: on a change, keep the last frame's joint rotations and blend
   from them to the computed pose over about 0.15 s, or decay the difference on
   a critically damped curve. Leave the legs to the contact solvers while they
   hold a foot. It softens every snap between states whatever its cause; the
   backlog's snapping touches are put down to what the sim publishes, so for
   those it hides rather than fixes. Check: `./run.sh pose-audit` keeps
   "planted foot moves" at 0, and the animation study by eye.

2. **The torso does not counter-rotate.** `pose_gait` gives `_lean` no twist.
   Shoulders turning against the legs, 6-8 degrees at a sprint, is the most
   visible missing piece of a run at the match camera, where a limb is a few
   pixels and a pair of shoulders is not.

3. **Blinks.** `_pose_eyes` writes each bead's scale for the expression;
   squash it vertically for a tenth of a second every two to six, seeded per man
   (the `variant` meta), and on an impact. Close-ups only, and cheap.

4. **The pupils do not look.** They are children of the eye beads, and
   `pose_look` already knows where the head is attending. Moving each pupil
   within its bead toward that gives a close-up intent.

5. **Squash and stretch** suits the vinyl register: about 5% on `Spine` for a
   tenth of a second on a header's landing, the plant of a hard kick and a
   tackle's contact. `_lean` writes only rotation, so a scale on `Spine`
   survives it.

## 4. Tooling

- `./run.sh poses` comes out at 1280x1024 with figures too small to judge: it
  does not size the virtual screen, and `parade` and `shot` pass
  `-s "-screen 0 1920x1080x24"` to `xvfb-run` for exactly this. The sheet's
  camera could stand closer as well.
- `./art/model.sh --sheet` lays the heads out around their own height, five
  rows for the 28 cuts, and the fifth row (24-28) sits half under the studio
  floor. Lifting the grid by the rows below the middle shows it.
- Without a GPU Godot falls back to `opengl3`, which has no SSAO, so a
  screenshot taken that way has none of the crease shading and is flatter than
  the game.
