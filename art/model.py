"""Writes a figure out as `presentation/models/body_<type>.glb`.

    ./art/model.sh --body standard
    ./art/model.sh --seed 41 --shot /tmp/a.png

The other export, `art/export.py`, cuts the distance-field figure into joints
and thins it to a budget. This one does not thin anything: `art/toy/` builds the
same man to a triangle count in the first place, so a hem is a hem, a sock hoop
is a band of the sock, and no seam has two copies of one surface to fight over.
About six thousand triangles drawn -- a body of 4,300 and one head of hair --
against that one's twenty, and it is the better looking of the two. The file
itself is several times that because it carries every cut in
`toy_hair.LIBRARY` and the game shows one.

`docs/THE_MODELS.md` is the contract and this answers all of it: the axes, the
1.78 m reference, materials named for their slot, the joints the animation poses
by name, hair variants, and the `Face` surface the atlas is drawn on.
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

from figure import cast, rig, studio  # noqa: E402
from figure.palette import Color  # noqa: E402
from toy import figure as toy  # noqa: E402
from toy import hair as toy_hair  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_OUT = os.path.abspath(os.path.join(HERE, os.pardir, "presentation", "models"))

REFERENCE_HEIGHT = 1.78

# Placeholders only: every one is overwritten at run time from the club's kit
# and the man's skin. `face` is not in the game's slot table on purpose -- the
# atlas owns that surface and `_paint` must leave it alone.
PLACEHOLDER = {
    "shirt": Color("c8202b"), "shorts": Color("f4f2ee"), "trim": Color("f4f2ee"),
    "skin": Color("e8bd95"), "hair": Color("4a2f1e"), "boot": Color("1a1a1c"),
    # Outside the game's slot table on purpose, like `face`: an eye is black in
    # every kit. The game swaps in a glossy version of this, because the gloss
    # is the whole point and a glTF material cannot carry Godot's clear coat.
    "eye": Color("eeece6"),
    "pupil": Color("101014"),
    # The face placeholder is the skin, so a render shows the head and not a
# white plate. In the game the atlas replaces it and carries its own alpha.
    "face": Color("e8bd95"),
    # Stubble is painted between skin and hair by the game; here, a guess.
    "stubble": Color("b89478"),
}

# The five bodies. Only `build` separates them and that is all the owner asked
# for: a giant is a tall man with a bigger body, and the game already makes him
# tall by scaling the model by his own height over 1.78.
BODIES = {"standard": 0.50, "giant": 0.72, "sprite": 0.40,
          "heavy": 0.90, "lean": 0.16}

## The hair's shade, baked into a colour attribute of this name and multiplied
## into the hair colour (`SimCharacterBuilder.hair_material`).
##
## **One matte colour is a hat.** A head of hair has a top that catches the sky
## and an underneath that does not -- the hem, the inside of a long cut, the
## roots where it meets the skin, the creases between curls -- and at match
## distance that difference is the volume. The match's SSAO darkens some of it,
## but only in renderers that have it, and it is the first switch to go for
## frame time; baked into the vertices it survives both.
##
## Two things, multiplied. How much of the space round a point is open: rays
## over its hemisphere, out to `SHADE_REACH`, against the skull, the ears, the
## neck and the shirt and the cut itself -- fully closed in keeps `SHADE_FLOOR`.
## And which way it faces: straight up keeps everything, straight down
## `SHADE_BELOW`, so the top of a head is lighter than its sides whatever is
## near it.
SHADE = "shade"
SHADE_RAYS = 32
SHADE_REACH = 0.20
SHADE_FLOOR = 0.40
SHADE_BELOW = 0.62
## How far off its surface a ray starts, so a point never shades itself.
SHADE_LIFT = 0.002


def parse_args(argv):
    p = argparse.ArgumentParser(prog="model.sh", description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--body", default="standard", choices=list(BODIES))
    p.add_argument("--seed", type=int, default=0,
                   help="build this player instead of a body type")
    p.add_argument("--quality", type=float, default=1.0,
                   help="segments round a part; the triangle count scales with it")
    p.add_argument("--out", default=DEFAULT_OUT)
    p.add_argument("--name", default="")
    p.add_argument("--extra", type=int, default=-1,
                   help="0 puts the headband on a --shot or a --sheet, -1 leaves it off")
    p.add_argument("--tache", type=int, default=0,
                   help="which moustache a --shot wears: 0-2, or -1 for none")
    p.add_argument("--beard", type=int, default=-1,
                   help="which beard a --shot wears: 0-2, or -1 for none")
    p.add_argument("--hair", type=int, default=7,
                   help="which cut a --shot shows; the file always holds them all")
    p.add_argument("--nose", type=int, default=0,
                   help="which nose a --shot shows; the file always holds them all")
    p.add_argument("--shot", default="", help="render the figure as well")
    p.add_argument("--yaw", type=float, default=0.0,
                   help="turn the camera round the man: 90 is his profile")
    p.add_argument("--head", action="store_true",
                   help="frame a --shot on the head instead of the figure")
    p.add_argument("--sheet", default="",
                   help="render every hair cut side by side instead of a figure")
    p.add_argument("--blend", default="")
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    return p.parse_args(argv)


def clear():
    for collection in (bpy.data.objects, bpy.data.meshes, bpy.data.materials):
        for item in list(collection):
            collection.remove(item)


def materials():
    out = {}
    for name, colour in PLACEHOLDER.items():
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = colour.linear()
        bsdf.inputs["Roughness"].default_value = 0.45
        bsdf.inputs["Metallic"].default_value = 0.0
        if name == "hair":
            _shaded(mat, colour)
        out[name] = mat
    return out


def _shaded(mat, colour):
    """The hair material multiplies in `SHADE`, so a render shows what the game
    will. Only where there is one: a mesh without it -- a brow, a moustache --
    reads black from the attribute, and multiplied in it went black. A shade is
    never under a quarter, so anything above nothing is a shade."""
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    attr = nodes.new("ShaderNodeAttribute")
    attr.attribute_name = SHADE
    there = nodes.new("ShaderNodeMath")
    there.operation = "GREATER_THAN"
    there.inputs[1].default_value = 0.01
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"

    def socket(sockets, identifier):
        return next(s for s in sockets if s.identifier == identifier)

    socket(mix.inputs, "A_Color").default_value = colour.linear()
    links.new(attr.outputs["Fac"], there.inputs[0])
    links.new(there.outputs[0], socket(mix.inputs, "Factor_Float"))
    links.new(attr.outputs["Color"], socket(mix.inputs, "B_Color"))
    links.new(socket(mix.outputs, "Result_Color"),
              nodes["Principled BSDF"].inputs["Base Color"])


def _occluders(parts):
    """`(verts, polygons)` of several meshes in one list, for a `BVHTree`."""
    verts, polys = [], []
    for part in parts:
        base = len(verts)
        verts.extend(part.verts)
        polys.extend([[base + i for i in face] for face, _m, _s in part.faces])
    return verts, polys


def _normals(part):
    """Area-weighted vertex normals. Every part is wound outwards by
    construction (`toy.mesh.tube`), so these need no solver."""
    pts = np.asarray(part.verts, dtype=np.float64)
    out = np.zeros_like(pts)
    for face, _m, _s in part.faces:
        poly = pts[face]
        # Newell's: the polygon's normal times twice its area, any side count.
        out[face] += np.cross(poly, np.roll(poly, -1, axis=0)).sum(axis=0)
    length = np.linalg.norm(out, axis=1)
    length[length < 1e-12] = 1.0
    return out / length[:, None]


def _sky(count):
    """`count` directions over the hemisphere about +Z, cosine-weighted: a
    Fibonacci spiral on the unit disc, lifted onto the hemisphere."""
    golden = math.pi * (3.0 - math.sqrt(5.0))
    out = []
    for i in range(count):
        r = math.sqrt((i + 0.5) / count)
        out.append(Vector((r * math.cos(golden * i), r * math.sin(golden * i),
                           math.sqrt(max(0.0, 1.0 - r * r)))))
    return out


def bake_shade(part, others):
    """Sets `part.shade`: `SHADE`'s argument, against `part` and `others`."""
    verts, polys = _occluders([part] + list(others))
    tree = BVHTree.FromPolygons(verts, polys)
    sky = _sky(SHADE_RAYS)
    up = Vector((0.0, 0.0, 1.0))
    shade = []
    for p, n in zip(part.verts, _normals(part)):
        n = Vector(n)
        turn = up.rotation_difference(n)
        start = Vector(p) + n * SHADE_LIFT
        open_ = sum(1 for d in sky
                    if tree.ray_cast(start, turn @ d, SHADE_REACH)[0] is None)
        room = SHADE_FLOOR + (1.0 - SHADE_FLOOR) * open_ / len(sky)
        facing = SHADE_BELOW + (1.0 - SHADE_BELOW) * (0.5 + 0.5 * n.z)
        shade.append(room * facing)
    part.shade = shade
    return part


def joints(skeleton):
    """The posed nodes, nested, each square to the world.

    Square because `match_view_3d._rotate` assigns `rotation` outright: a rest
    angle here is wiped the instant a man moves, so the arms hang out and the
    feet turn out in the geometry instead.
    """
    root = bpy.data.objects.new("Player", None)
    root.empty_display_size = 0.08
    bpy.context.collection.objects.link(root)
    nodes = {"Player": root}
    pivots = {"Player": (0.0, 0.0, 0.0)}
    for joint in skeleton:
        node = bpy.data.objects.new(joint.name, None)
        node.empty_display_size = 0.03
        bpy.context.collection.objects.link(node)
        node.parent = nodes[joint.parent]
        parent = pivots[joint.parent]
        node.location = (joint.pivot[0] - parent[0], joint.pivot[1] - parent[1],
                         joint.pivot[2] - parent[2])
        nodes[joint.name] = node
        pivots[joint.name] = tuple(joint.pivot)
    return nodes, pivots


def cuffs(nodes, pivots):
    """`CuffL` and `CuffR`: a node at each hip pivot, off `Player` and not off
    the hip, for `toy.figure`'s cuffs -- the game turns each half way between
    the seat and the leg. Not in `figure.rig`, because nothing the
    distance-field route builds hangs on one."""
    for tag in ("L", "R"):
        node = bpy.data.objects.new("Cuff" + tag, None)
        node.empty_display_size = 0.03
        bpy.context.collection.objects.link(node)
        node.parent = nodes["Player"]
        node.location = pivots["Hip" + tag]
        nodes["Cuff" + tag] = node
        pivots["Cuff" + tag] = pivots["Hip" + tag]


def upload(part, parent, pivot, slots, recalc=True):
    """One `toy.Mesh` into the scene, measured from its joint's pivot."""
    mesh = bpy.data.meshes.new(part.name)
    verts = [(v[0] - pivot[0], v[1] - pivot[1], v[2] - pivot[2]) for v in part.verts]
    mesh.from_pydata(verts, [], [face for face, _m, _s in part.faces])
    mesh.update()

    used = []
    for _face, material, _smooth in part.faces:
        if material not in used:
            used.append(material)
    for material in used:
        mesh.materials.append(slots[material])
    for poly, (_face, material, smooth) in zip(mesh.polygons, part.faces):
        poly.material_index = used.index(material)
        poly.use_smooth = smooth

    if part.uvs is not None:
        layer = mesh.uv_layers.new(name="UVMap")
        for loop in mesh.loops:
            layer.data[loop.index].uv = part.uvs[loop.vertex_index]

    if recalc:
        # Every part here is closed, which is what makes this safe: an open
        # shell has no inside for the solver to find and can come out inverted.
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()

    if part.shade is not None:
        shade = list(part.shade) + [1.0] * (len(part.verts) - len(part.shade))
        layer = mesh.color_attributes.new(SHADE, "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", [c for s in shade for c in (s, s, s, 1.0)])

    obj = bpy.data.objects.new(part.name, mesh)
    bpy.context.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def brows(head, head_r, depth, stand, slots, pivot, head_pivot):
    """`Brows`, and the two bars the game poses on it.

    `SimCharacterBuilder._pose_brows` sets the position, roll and scale of two
    children called `BrowL` and `BrowR`, treating each as a unit sphere of
    `head_r * FACE_QUAD / 32`. All this has to do is put them there.
    """
    node = bpy.data.objects.new("Brows", None)
    node.empty_display_size = 0.02
    bpy.context.collection.objects.link(node)
    node.parent = head
    # The sphere the poser works on, centred so **its front sits on the face**.
    # Centred on the eye row instead, the sphere's front lands on the middle of
    # the skull and both brows are posed inside the man's head.
    # Forward by `toy.brow_stand`, which is the whole of what makes a brow a
    # ridge -- the fixed sphere-against-a-box part plus whatever the face's own
    # swell is worth at the brow's height on this figure.
    # The game poses these on a sphere and this head is a rounded box, flatter
    # across the face than any sphere through the same points -- so a shell that
    # touches at the nose is *inside* the skull by the time it has climbed to
    # the brow, and the squad has no eyebrows. Standing the sphere off the face
    # fixes that without making it bigger, which would only put the brows back
    # up in the hairline.
    node.location = (0.0, head_r * toy.FACE_SHELL - depth - stand,
                     pivot[2] - head_pivot[2])
    unit = head_r * toy.FACE_QUAD / 32.0
    from toy import mesh as M
    for side in ("L", "R"):
        # A **slab**, not a blob, and `M.strip` has the argument: a blob's
        # widest section exists at one depth only, so the ends of a long one
        # taper to an edge and read as pointed however square the section is.
        # Raising `power` to 8 did nothing about it, which is what said the
        # shape was wrong rather than the number.
        bar = M.strip((0.0, 0.0, 0.0), (unit, unit, unit), 20, "hair",
                      power=8.0, name="Brow" + side)
        upload(bar, node, (0.0, 0.0, 0.0), slots)
    return node


def eyes(head, head_r, depth, stand, look, h, slots, pivot, head_pivot):
    """`Eyes`, and the two beads the game poses on it.

    The same shape as `brows` above and for the same reason: the game owns where
    a feature goes, because it is the game that knows the man's eye style and
    what has just happened to him. All this writes is two unit spheres in a node
    at the right place, and `SimCharacterBuilder._pose_eyes` does the rest.

    They wear a material named `eye`, which is **not** in the game's slot table
    on purpose -- an eye is black in every kit, and a name outside the table
    keeps the colour it was authored in.
    """
    node = bpy.data.objects.new("Eyes", None)
    node.empty_display_size = 0.02
    bpy.context.collection.objects.link(node)
    node.parent = head
    # **Leaned to the face, not just stood off it.** The game aims each bead
    # along a radius of a shell centred on the eye row, and the face is leaning
    # back as it climbs to the brow -- so the top of a bead's rim stood outside
    # the skull while its bottom was buried, which reads as daylight over an
    # eye. `toy.eye_node` has the argument and the numbers; the offsets put the
    # beads back where the lean would otherwise have swung them.
    tilt, dy, dz = toy.eye_node(look, h)
    node.rotation_euler = (tilt, 0.0, 0.0)
    node.location = (0.0, head_r * toy.FACE_SHELL - depth - stand + dy,
                     pivot[2] - head_pivot[2] + dz)
    unit = head_r * toy.FACE_QUAD / 32.0
    from toy import mesh as M
    for side in ("L", "R"):
        bead = M.blob((0.0, 0.0, 0.0), (unit, unit, unit), 12, 8, "eye",
                      name="Eye" + side)
        obj = upload(bead, node, (0.0, 0.0, 0.0), slots)
        # The pupil is a child of the white, not a sibling, so it goes wherever
        # the game poses the eye and squashes with it. `PUPIL_SIZE` and the
        # offset are `SimCharacterBuilder`'s, because that file poses both.
        # In towards the nose. Blender +X is the game's +X and Blender -Y is its
        # +Z, so this is `SimCharacterBuilder`'s offset written the other way up.
        # `PUPIL_IN` there is 0.17 and this is the copy of it.
        at = unit * (1.0 - 0.46 * 0.55)
        sign = -1.0 if side == "L" else 1.0
        pupil = M.blob((-sign * unit * 0.17, -at, 0.0), (unit * 0.46,) * 3,
                       10, 6, "pupil", name="Pupil" + side)
        upload(pupil, obj, (0.0, 0.0, 0.0), slots)
    return node


def main():
    args = parse_args(sys.argv)
    clear()

    if args.seed:
        look = cast.from_seed(args.seed)
        stem = args.name or ("player_%d" % args.seed)
    else:
        look = cast.preset("perm")
        look.build = BODIES[args.body]
        stem = args.name or ("body_" + args.body)
    look.height = REFERENCE_HEIGHT

    if args.sheet:
        clear()
        sheet(args.sheet, look, args.quality, args.yaw, args.extra)
        return

    slots = materials()
    skeleton = rig.skeleton(look, look.height)
    nodes, pivots = joints(skeleton)
    cuffs(nodes, pivots)
    built = toy.build(look, args.quality)

    total = 0
    for name in sorted(built.parts):
        for part in built.parts[name]:
            upload(part, nodes[name], pivots[name], slots,
                   recalc=part.uvs is None)
            total += part.tris()
        print("  %-10s %5d tri  %s" % (
            name, sum(p.tris() for p in built.parts[name]),
            " ".join(p.name for p in built.parts[name])))

    # Every cut in the file, one of them shown. The game picks by index and the
    # rest are hidden, which is why they all have to be here.
    #
    # A cut with a part that swings has it as a second mesh, `TailNN`, whose
    # origin is the point it hangs from: the game turns that node and the part
    # turns about it. **Not `HairNNTail`**: `SimCharacterModel._choose_variant`
    # collects every node whose name starts `Hair`, and one that is not `Hair`
    # and a number sends it back to sorting by position.
    cuts = tails = 0
    around = shade_occluders(built)
    segs = max(10, int(round(toy.HAIR_SEGMENTS * args.quality)))
    coarse = max(6, int(round(toy.COARSE * args.quality)))
    worn = {}
    for name, part, tail in toy_hair.cuts(look, look.height, segs, coarse):
        shade_cut(name, part, tail, around, look, segs, coarse)
        worn[int(name[len("Hair"):])] = part
        node = upload(part, nodes["Head"], pivots["Head"], slots)
        node.name = name
        cuts += 1
        total += part.tris()
        if tail is not None:
            mesh, pivot, weight = tail
            node = upload(mesh, nodes["Head"], pivot, slots)
            node.location = tuple(p - q for p, q in zip(pivot, pivots["Head"]))
            node.name = "Tail" + name[len("Hair"):]
            # Where its weight hangs, for the game's spring. `hangNN`, never a
            # name starting `Tail` or `Hair`: `_choose_variant` collects those.
            hang = bpy.data.objects.new("hang" + name[len("Hair"):], None)
            bpy.context.collection.objects.link(hang)
            hang.parent = node
            hang.location = tuple(w - p for w, p in zip(weight, pivot))
            tails += 1
            total += mesh.tris()
    print("  %-10s %2d cuts, %d tails" % ("Hair", cuts, tails))

    # Every nose too, the same way.
    shapes = 0
    for name, part in toy.noses(look, look.height,
                                max(6, int(round(toy.COARSE * args.quality)))):
        node = upload(part, nodes["Head"], pivots["Head"], slots)
        node.name = name
        shapes += 1
        total += part.tris()
    print("  %-10s %2d shapes" % ("Nose", shapes))

    # Every moustache and every beard, switched by the seed like a cut.
    for name, part in toy.moustaches(look, look.height,
                                     max(6, int(round(toy.COARSE * args.quality)))):
        node = upload(part, nodes["Head"], pivots["Head"], slots)
        node.name = name
        total += part.tris()
    for name, part in toy.beards(look, look.height,
                                 max(6, int(round(toy.COARSE * args.quality)))):
        node = upload(part, nodes["Head"], pivots["Head"], slots)
        node.name = name
        total += part.tris()
    print("  %-10s 3 moustaches, 3 beards" % "face hair")

    # The headband, one per cut and fitted over it (`toy_hair.band`): `BandNN`,
    # numbered as the cut it is worn with, `Band00` the bald man's. The game
    # shows the one for his cut when the seed gives him a headband.
    skull = [p for p in built.parts["Head"] if p.name == "skull"]
    for name, part in headbands(skull, worn, look.height):
        node = upload(part, nodes["Head"], pivots["Head"], slots, recalc=False)
        node.name = name
        total += part.tris()
    print("  %-10s %2d, one per cut" % ("Band", len(toy_hair.LIBRARY)))

    eye_z = look.height * (toy.CHIN + toy.CROWN) * 0.5 \
        - look.head_h * look.height * 0.06
    brows(nodes["Head"], built.head_r, look.head_d * look.height,
          toy.brow_stand(look, look.height), slots,
          (0.0, 0.0, eye_z), pivots["Head"])
    eyes(nodes["Head"], built.head_r, look.head_d * look.height,
         toy.eye_stand(look, look.height), look, look.height, slots,
         (0.0, 0.0, eye_z), pivots["Head"])
    print("  %d triangles, head_r %.4f" % (total, built.head_r))

    if args.shot:
        # Every cut is in the file and the game shows one; a render has to do
        # the same or it is eighteen hats at once.
        for name, _part, _tail in toy_hair.cuts(look, look.height, 8, 6):
            for node in (name, "Tail" + name[len("Hair"):]):
                obj = bpy.data.objects.get(node)
                if obj is not None:
                    obj.hide_render = name != ("Hair%02d" % args.hair)
        for name, _part in toy.noses(look, look.height, 6):
            obj = bpy.data.objects.get(name)
            if obj is not None:
                obj.hide_render = name != ("Nose%02d" % args.nose)
        # And the face patch: in the game it carries the atlas and its own
        # alpha, so a render of it is a blank plate over the features.
        face = bpy.data.objects.get("Face")
        if face is not None:
            face.hide_render = True
        # The headband is worn or it is not, over the cut on show, and the
        # moustache is a coin toss.
        for i in range(len(toy_hair.LIBRARY)):
            obj = bpy.data.objects.get("Band%02d" % i)
            if obj is not None:
                obj.hide_render = args.extra != 0 or i != args.hair
        for i in range(8):
            obj = bpy.data.objects.get("Moustache%02d" % i)
            if obj is not None:
                obj.hide_render = i != args.tache
            obj = bpy.data.objects.get("Beard%02d" % i)
            if obj is not None:
                obj.hide_render = i != args.beard
        shot(args.shot, look, args.yaw, args.head)
    if args.blend:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.blend))
        print("saved " + args.blend)
        return

    os.makedirs(args.out, exist_ok=True)
    path = os.path.join(args.out, stem + ".glb")
    # `+Y up` sends Blender -Y to glTF +Z, which is the way this figure already
    # faces and the way the view expects it. Nothing is turned.
    # The hair's shade goes out as `COLOR_0`, and nothing else does: by name,
    # so a mesh without it carries no colours at all.
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=False,
        export_apply=True, export_yup=True, export_cameras=False,
        export_lights=False, export_animations=False,
        export_vertex_color="NAME", export_vertex_color_name=SHADE)
    print("wrote " + path)


def headbands(skull, worn, h):
    """[(name, Mesh)]: `BandNN` for every cut in the library, fitted over the
    skull and the cut -- `worn` maps a cut's number to its mesh, and bald has
    none -- or over the skull alone."""
    out = []
    for index in range(len(toy_hair.LIBRARY)):
        name = "Band%02d" % index
        over = skull + ([worn[index]] if index in worn else [])
        out.append((name, toy_hair.band(over, h, name)))
    return out


def shade_occluders(built):
    """What darkens a head of hair besides the hair: the skull and the ears,
    the neck and the shirt, at rest."""
    keep = {"Head": ("skull", "ear"), "Spine": ("shirt", "neck")}
    return [part for joint, names in keep.items()
            for part in built.parts.get(joint, []) if part.name in names]


def shade_cut(name, part, tail, around, look, segs, coarse):
    """Bakes a cut and the part of it that swings.

    A ponytail and the cut it is tied to shade each other. A long cut's two
    parts are shaded as the one cut they are at rest (`toy_hair.whole`): baked
    apart, each sees the other's edge a centimetre off at the seam and darkens
    there, or misses it and does not, and either way the seam shows.
    """
    index = int(name[len("Hair"):])
    if toy_hair.LIBRARY[index].get("hang") and tail is not None:
        one = bake_shade(toy_hair.whole(look, look.height, index, segs, coarse), around)
        fall = tail[0]
        assert len(part.verts) == len(one.verts) and len(fall.verts) <= len(one.verts), name
        part.shade = one.shade[:len(part.verts)]
        fall.shade = one.shade[:len(fall.verts)]
        return
    bake_shade(part, around + ([tail[0]] if tail is not None else []))
    if tail is not None:
        bake_shade(tail[0], around + [part])


def sheet(path, look, quality, yaw=0.0, extra=-1):
    """Every cut, one head each, in a grid. The only way to tune a library.

    Heads only: a rank of whole figures at this count is a row of thumbnails,
    and hair is judged at the size a face is judged at. Built as bare meshes
    side by side rather than as duplicated hierarchies -- nothing here is posed,
    so none of the rig is needed. `extra` 0 puts each cut's headband on it.
    """
    from toy import mesh as M
    h = look.height
    slots = materials()
    segs = max(10, int(round(toy.HAIR_SEGMENTS * quality)))
    coarse = max(6, int(round(toy.COARSE * quality)))
    cuts = toy_hair.cuts(look, h, segs, coarse)
    # Shaded against the whole man, as the file is, though only heads are drawn.
    around = shade_occluders(toy.build(look, quality))
    for name, cut, tail in cuts:
        shade_cut(name, cut, tail, around, look, segs, coarse)
    bands = {}
    if extra == 0:
        skull = toy.deepen(M.tube(toy.skull_rings(look, h), 20, toy.SKIN,
                                  power=toy.HEAD_POWER, name="skull"), look, h)
        worn = {int(name[len("Hair"):]): cut for name, cut, _tail in cuts}
        bands = dict(headbands([skull], worn, h))
    columns = 6
    gap_x, gap_z = look.head_w * h * 2.9, look.head_h * h * 2.5
    rows = (len(cuts) + columns) // columns
    # Every head is built at its own height, so the grid is laid out about the
    # head and the rows below the middle go down towards the studio floor: with
    # five rows the last one sat half under it. Lifted by those rows, the lowest
    # head is where a single head would be and the rest stack above it.
    lift = (rows - 1) * 0.5 * gap_z
    for i, (name, cut, tail) in enumerate([("Hair00", None, None)] + cuts):
        col, row = i % columns, i // columns
        at = ((col - (columns - 1) * 0.5) * gap_x, 0.0,
              -(row - (rows - 1) * 0.5) * gap_z + lift)
        head = M.Mesh(name)
        # Deepened like the shipped skull; the cut already is.
        head.merge(toy.deepen(M.tube(toy.skull_rings(look, h), 20, toy.SKIN,
                                     power=toy.HEAD_POWER, name="skull"), look, h))
        if cut is not None:
            head.merge(cut)
        if tail is not None:
            head.merge(tail[0])
        if "Band" + name[len("Hair"):] in bands:
            head.merge(bands["Band" + name[len("Hair"):]])
        # Each head turned on its own spot, so `--yaw 180` is a sheet of backs
        # and not a grid seen from behind.
        head.transform(M.rotation_z(-math.radians(yaw)))
        head.translate((at[0], 0.0, at[2]))
        upload(head, None, (0.0, 0.0, 0.0), slots)

    studio.cyclorama()
    # The lights go up with the grid. And the rim's spread is narrowed: it
    # stands under a metre in front of the backdrop, its hemisphere grazes the
    # wall beside it, and where the panel's own plane cuts the wall is a hard
    # line of light. A single figure never sees that patch of wall; with the
    # grid lifted it ran across the top of the sheet.
    for light in studio.lights():
        light.location.z += lift
        studio.aim(light, Vector((0.0, 0.0, 0.95 + lift)))
        if light.name == "Rim":
            light.data.spread = math.radians(90.0)
    span_x = gap_x * columns
    span_z = gap_z * rows
    target = (0.0, 0.0, h * (toy.CHIN + toy.CROWN) * 0.5 + lift)
    lens = 85.0
    width, height = 1600, 1000
    distance = studio.fit_distance(span_x * 0.5, span_z * 0.5, lens, width, height)
    studio.camera(target, distance, 0.0, 0.0, lens)
    studio.render_settings(64, width, height, "CYCLES")
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    print("sheet " + studio.render_to(os.path.abspath(path)))


def shot(path, look, yaw=0.0, head=False):
    """One figure, from wherever `--yaw` puts the camera.

    **A profile is the one view the face has to be judged from.** Head-on the
    skull is a silhouette and every feature reads by its shading; turned side on
    it is the outline itself -- brow, nose, lip, chin -- and a face that is a
    flat wall in profile cannot be seen to be one from the front.
    """
    studio.cyclorama(yaw=math.radians(yaw))
    studio.lights()
    lens = 110.0
    if head:
        # **A long lens, and it is not a taste in lenses.** At 110 mm the camera
        # stands about two metres from a head half a metre deep, and at
        # `--yaw 90` the outline you get is the **near cheek**, magnified by
        # being a quarter of a metre closer -- not the face's own centre line.
        # A mouth that is plainly there in the mesh, and plainly there in the
        # game, is simply not in that picture; two hours went on believing the
        # picture. Long enough to be near-orthographic, the profile is the
        # profile.
        lens = 320.0
    if head:
        # The head's own span, not `head_h`: this figure's head runs from
        # `CHIN` to `CROWN` and `head_h` is only one of the numbers that shape
        # it, so framing on it puts the camera inside the man's ear.
        span = look.height * (toy.CROWN - toy.CHIN)
        target = (0.0, 0.0, look.height * (toy.CHIN + toy.CROWN) * 0.5)
        # Wide enough for the **profile**, which is the widest the head gets:
        # face to nape is more than the head is tall once there is a nose on
        # the front of it, and at 0.52 a `--yaw 90` shot cut the nose off at
        # the frame -- the one view it was added for.
        half_w, half_h = span * 0.62, span * 0.70
    else:
        target = (0.0, 0.0, look.height * 0.50)
        half_w, half_h = look.height * 0.30, look.height * 0.54
    distance = studio.fit_distance(half_w, half_h, lens, 760, 1040)
    studio.camera(target, distance, math.radians(yaw), math.radians(2.0), lens)
    studio.render_settings(48, 760, 1040, "CYCLES")
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    print("shot " + studio.render_to(os.path.abspath(path)))


if __name__ == "__main__":
    main()
