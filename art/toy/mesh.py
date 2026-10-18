"""Meshes built to a triangle count instead of thinned down to one.

The distance-field sandbox next door makes the figure the owner judges by, and
it makes it at three quarters of a million triangles. Getting that into a game
means decimation, and decimation is where the whole thing came apart: hems
chewed off, trims fighting the garments under them, and every seam between two
posed parts tearing open because both sides carried the same stretch of skin.

None of those are triangle-count problems and none of them get better with a
bigger budget. They are all the same problem -- a surface that was authored at
one density being rewritten at another by an algorithm with no idea what a hem
is. So this builds the figure at the density it ships at. An edge loop is put
where an edge loop belongs, a hem is a real ring of vertices, and a sock hoop is
**the sock's own surface with a different material on it**, which can never
fight what it is drawn on because it is not drawn on anything.

Everything is a tube. A torso, a thigh, a sock, a sleeve, a boot and a head are
all a stack of rings with a cross-section that is an ellipse pushed towards a
rectangle -- `power` 2 is an ellipse, 4 is a rounded box, and the references'
head is nearer the second. That one primitive is most of a footballer.

Pure Python: nothing here imports `bpy`, so a shape can be measured, tested and
argued about without launching Blender.
"""

import math

import numpy as np


class Mesh:
    """Vertices, faces, and which material and shading each face wants.

    A face carries its own material so that one surface can change colour
    without a second surface being laid over it -- the sock hoops and the boot
    stripes are bands of the thing they are on, not bands stuck to it.
    """

    def __init__(self, name="part"):
        self.name = name
        self.verts = []
        self.faces = []          # (indices, material, smooth)
        self.uvs = None          # only the face patch has any
        # A multiplier on the colour, per vertex, or None for none. Only hair
        # has one: `art/model.py:bake_shade` has the argument.
        self.shade = None

    def add(self, verts, faces, material, smooth=True):
        base = len(self.verts)
        self.verts.extend(verts)
        if self.shade is not None:
            self.shade.extend([1.0] * len(verts))
        for face in faces:
            self.faces.append(([base + i for i in face], material, smooth))
        return self

    def merge(self, other):
        base = len(self.verts)
        if self.shade is not None or other.shade is not None:
            self.shade = (list(self.shade) if self.shade is not None else [1.0] * base) \
                + (list(other.shade) if other.shade is not None else [1.0] * len(other.verts))
        self.verts.extend(other.verts)
        for face, material, smooth in other.faces:
            self.faces.append(([base + i for i in face], material, smooth))
        return self

    def transform(self, matrix):
        if not self.verts:
            return self
        pts = np.asarray(self.verts, dtype=np.float64)
        pts = np.column_stack([pts, np.ones(len(pts))]) @ np.asarray(matrix).T
        self.verts = [tuple(p) for p in pts[:, :3]]
        return self

    def translate(self, offset):
        return self.transform(translation(offset))

    def tris(self):
        return sum(len(face) - 2 for face, _m, _s in self.faces)

    def bounds(self):
        pts = np.asarray(self.verts, dtype=np.float64)
        return pts.min(axis=0), pts.max(axis=0)


# --- Transforms --------------------------------------------------------------

def translation(offset):
    m = np.eye(4)
    m[:3, 3] = offset
    return m


def scaling(factors):
    m = np.eye(4)
    m[0, 0], m[1, 1], m[2, 2] = factors
    return m


def rotation_x(angle):
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[1, 0, 0, 0], [0, c, -s, 0], [0, s, c, 0], [0, 0, 0, 1.0]])


def rotation_y(angle):
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[c, 0, s, 0], [0, 1, 0, 0], [-s, 0, c, 0], [0, 0, 0, 1.0]])


def rotation_z(angle):
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[c, -s, 0, 0], [s, c, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1.0]])


def roughen(mesh, amount, centre, seed=0.0, scale=16.0):
    """Thumbs a surface: pushes every vertex in or out along its own radius.

    A machined shell and a rolled one differ in exactly one way -- the rolled
    one is not true anywhere. A normal map fakes that at the pixel and it is
    most of what sells clay, but it cannot bend a silhouette, and hair is all
    silhouette. This moves the vertices instead, so the outline goes lumpy too.

    Radial, from a centre the caller names, because that keeps the shape: every
    vertex moves along the line it already sits on, so a shell stays a shell and
    a hairline stays where it was drawn.

    The noise is three sines of incommensurable frequency multiplied together,
    plus a finer copy. Not a real noise field, and it does not need to be: it is
    smooth, it is deterministic from the seed, and its zero crossings are far
    enough apart at this scale to read as thumbs rather than as sandpaper.
    """
    cx, cy, cz = centre
    for i, (x, y, z) in enumerate(mesh.verts):
        dx, dy, dz = x - cx, y - cy, z - cz
        k = 1.0 + amount * _lumps(x, y, z, seed, scale)
        mesh.verts[i] = (cx + dx * k, cy + dy * k, cz + dz * k)
    return mesh


def roughen_axis(mesh, amount, seed=0.0, scale=60.0):
    """The same thumbing, but radial about the **local Z axis**.

    A limb is a tube built up its own axis and stood where it belongs
    afterwards, so it has to be worked before it is stood: pushed out from a
    single point instead, one end of an arm swells and the other pinches.
    Called on the tube in its own space, this pushes each vertex away from the
    axis it was turned on, which is what a thumb does to a rolled sausage.
    """
    for i, (x, y, z) in enumerate(mesh.verts):
        k = 1.0 + amount * _lumps(x, y, z, seed, scale)
        mesh.verts[i] = (x * k, y * k, z)
    return mesh


def _lumps(x, y, z, seed, scale):
    """Smooth deterministic noise in [-1, 1], give or take.

    `scale` is in **radians per metre**, so a lump is about `tau / scale`
    across -- 60 is a thumbprint every ten centimetres on a figure built in
    metres. Getting that wrong is silent: at a scale of 2 the whole man sits
    inside one lobe of the noise and the surface comes out perfectly smooth,
    which is exactly what the first pass of this shipped.
    """
    u, v, w = x * scale + seed, y * scale + seed * 1.7, z * scale + seed * 2.3
    return 0.7 * (math.sin(u * 1.00) * math.sin(v * 0.87) * math.sin(w * 0.73)
                  + 0.45 * math.sin(u * 2.13) * math.sin(v * 1.91)
                  * math.sin(w * 2.37))


def along(a, b):
    """A frame whose +Z runs from `a` to `b`, with the length baked in as 1.

    A limb is a tube built up its own axis and then stood where it belongs; this
    is the standing. Roll is left unspecified because every section here is
    symmetric about the axis, so it does not matter.
    """
    a = np.asarray(a, dtype=np.float64)
    b = np.asarray(b, dtype=np.float64)
    z = b - a
    length = float(np.linalg.norm(z))
    if length < 1e-9:
        return translation(a)
    z /= length
    # Any vector not parallel to z will do for the first cross product.
    up = np.array([0.0, 1.0, 0.0]) if abs(z[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
    x = np.cross(up, z)
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    m = np.eye(4)
    m[:3, 0] = x
    m[:3, 1] = y
    m[:3, 2] = z * length
    m[:3, 3] = a
    return m


# --- The one primitive -------------------------------------------------------

def section(rx, ry, segments, power=2.0, warp=0.0):
    """One ring of a tube: a superellipse, in the XY plane.

    `power` 2 is an ellipse and 4 is a rounded rectangle. The references' head is
    emphatically not a ball -- a flat-ish front to carry a face, soft corners --
    and a rounded box is the shape that says so. Torsos want a little of it too.

    `warp` crowds the points towards +Y, the back, and thins them at the front
    by the same factor: `1 - warp` of the even spacing behind and `1 + warp` in
    front. A long cut's locks are behind the head, and its hairline is in front.
    """
    out = []
    e = 2.0 / power
    for i in range(segments):
        t = math.tau * i / segments
        t += warp * math.cos(t)
        c, s = math.cos(t), math.sin(t)
        out.append((rx * math.copysign(abs(c) ** e, c),
                    ry * math.copysign(abs(s) ** e, s)))
    return out


class Ring:
    """One level of a tube.

    `hard` splits the ring in two so no normal is shared across it, which is how
    a hem stays a hem: the shirt hem, the shorts hem and the sock top are the
    three crisp edges the whole kit is made of, and they are crisp here because
    the vertices are simply not welded.

    `material` is the material of the band **below** this ring, so a sock hoop
    is two rings with the trim named on the upper one.
    """

    def __init__(self, z, rx, ry, cy=0.0, power=None, hard=False, material=None,
                 drop=0.0):
        self.z = z
        self.rx = rx
        self.ry = ry
        self.cy = cy
        # How far the ring falls at its own widest point. A ring is a closed
        # loop and a shoulder is not level: measured off the reference the shirt
        # drops about twenty degrees from the neck out to the sleeve, and that
        # slope is most of the silhouette. Without it the top of a torso is a
        # dome, and a dome on straight sides is a postbox.
        self.drop = drop
        # How far the front of the ring is pushed forward, at its middle,
        # fading to nothing at its two widest points.
        #
        # A ring is one closed section and its front is as flat as its `power`
        # says. Stack a column of them and the front of the stack is a wall --
        # which is what a face was: a plane from the brow to the chin varying by
        # a centimetre over twenty, with nothing on it but a nose. This is the
        # face's own mass, the swell a mouth and an upper lip sit on, and it is
        # the one thing a section cannot carry because it is not a section.
        #
        # It is only the front. The back of the skull, the ears and the sides
        # are where they were, so a hairline, a sideburn and an ear are not
        # asked to move for a mouth.
        self.bulge = 0.0
        # The same push, over a **quarter of the width**: the lips and the chin.
        #
        # `bulge` fades over the whole face because the mass it builds is the
        # whole face. A mouth is not: a groove cut with the broad fade is a
        # crease running from ear to ear, and a lip laid on with it is a shelf.
        # So the narrow term is a second column with its own fade, and the two
        # sum -- one carries the muzzle, the other carries what is on it.
        #
        # It goes **negative**, which is the whole point of having it: the line
        # between the lips and the dip under the lower one are grooves, and a
        # groove is the only thing in a profile that says mouth. A lip alone is
        # a swelling.
        self.lip = 0.0
        # How far the ring is carried **backwards**, in full across its front
        # half and tapering to nothing at the very back.
        #
        # This is a head of hair's push back, and the taper is the whole of it.
        # Added to `cy` the push slid the ring bodily, so burying a hairline in
        # a forehead by three tenths of a head-depth carried the *nape* the same
        # three tenths outward: nine centimetres of hair standing off the back
        # of the skull and ending in the rim's own hard edge.
        #
        # Tapered in `y` rather than faded in `x` like `bulge`, because the
        # sides have to keep the push: it is what leaves an ear standing out
        # past the cut, and an ear swallowed by its own hairline is what the
        # `x` fade cost on the first try.
        #
        # Full at the ear and gone by the nape, and steep between: at
        # `(1 - v ** 1.5)` the side-back still carried two thirds of it, and
        # once the nape ran down the skull that stood the bottom of every
        # long cut a fifth of a head behind the top -- a tail in profile.
        self.slide = 0.0
        # How far the ring rises towards the back. A hairline is not level --
        # it sits high on the forehead and low on the nape -- and one number
        # per ring says so without a second shape to align.
        self.tilt = 0.0
        # How far the **back** of the ring alone is carried down, full at the
        # nape and nothing at the widest points. `tilt` is one slope through
        # the whole ring; a hairline that runs to the nape needs the back down
        # by more than the front is up, and this is the extra.
        self.nape = 0.0
        # The shape of the nape: 1 is a V, longest in the middle, which is how
        # most hair ends; 0 is cut straight across. Only read where `nape` is.
        self.point = 1.0
        # The nape's edge broken into locks: `locks(u, v)` is added to
        # `_across`, in the same units, so a lock is a tongue of `nape` and the
        # notch between two is where it is short. None leaves the edge smooth.
        self.locks = None
        # Added to the height, per point: `lift(u, v)`. None is nothing.
        self.lift = None
        # `drop` is the widest points falling and it is read off `x` alone, so
        # it carries round to the back corners -- which on a hairline hangs
        # the corners below the middle and turns the nape into an upside-down
        # V. Set, the drop fades out over the back half.
        self.drop_front = False
        # A multiplier on the section, per point: `shape(u, v)` with `u` and
        # `v` the point in half-widths and half-depths. This is how one ring
        # is thicker at the back than the front, or on one side than the
        # other, without a second ring to align.
        self.shape = None
        self.power = power
        self.hard = hard
        self.material = material


def _loop(ring, segments, power, inset=0.0, warp=0.0):
    """One ring's vertices, `inset` metres in from its own section.

    The inset is taken off the half-axes before anything else, so an inset loop
    has the same `u` and `v` at every point as the ring it came from: the same
    drop, tilt and nape, the same shape, and so the same edge a little further
    in. That is what a hem is.
    """
    rx = max(ring.rx - inset, 1e-6)
    ry = max(ring.ry - inset, 1e-6)
    pts = section(rx, ry, segments, ring.power if ring.power is not None else power,
                  warp)
    wide = rx
    deep = ry
    # `bulge` is a function of `x` alone, and of the sign of `y`: the front
    # half moves and the back half does not, and the two meet at the ring's
    # widest points where the fade has already reached nothing. A push that
    # depended on `y` would be a scale of the front rather than a swell laid
    # on it, and it would not invert -- `_inside_skull` has to undo this to
    # find the surface, and undoing it is why the shape of the fade is in
    # `x`.
    #
    # The exponents are the two features' widths. `BROAD` is under one on
    # purpose -- the face is a rounded box and its front is meant to stay
    # broad; at a square fade the swell is a ridge down the middle of it,
    # which is a snout. `NARROW` is fitted to the drawn mouth: at four it is
    # down to half by four tenths of a half-width, and the widest mouth in
    # `SimFaceAtlas.MOUTH_STYLES` reaches a quarter.
    if ring.shape is not None:
        pts = [(x * ring.shape(x / wide, y / deep),
                y * ring.shape(x / wide, y / deep)) for x, y in pts]
    return [(x, y + ring.cy
             + ring.slide * max(0.0, 1.0 - max(0.0, y / deep)) ** 1.5
             - (_swell(ring, x / wide) if y < 0.0 else 0.0),
             ring.z - ring.drop * (abs(x) / wide) ** 2
             * (max(0.0, 1.0 - max(0.0, y / deep) ** 2)
                if ring.drop_front else 1.0)
             + ring.tilt * (y / deep)
             - ring.nape * _across(y / deep, ring.point, x / wide, ring.locks)
             + (ring.lift(x / wide, y / deep) if ring.lift is not None else 0.0))
            for x, y in pts]


def tube(rings, segments, material, power=2.0, cap_lo=True, cap_hi=True,
         name="tube", hem=0.0, wall=0, warp=0.0):
    """A stack of rings, skinned. The workhorse.

    Caps are single n-gons rather than fans: a flat hem needs no geometry in the
    middle of it, and glTF triangulates on the way out anyway.

    **`hem` closes the bottom with a thickness instead of a lid**, for a shell
    whose bottom ring is an edge that shows -- a head of hair. A cap is one
    polygon across the whole rim, and a rim that runs from the brow down to the
    nape is a long way out of flat: on the long cuts it was a facet hanging
    below the chin. Instead the rim steps in by `hem` metres, an inner wall
    climbs `wall` rings back up inside the outer one, and a fan closes that from
    the middle of its last ring. `wall` 0 is the step and the fan alone, which
    is all a shell that sits on the skull needs: the fan is inside the head.
    """
    mesh = Mesh(name)
    loops = [_loop(ring, segments, power, warp=warp) for ring in rings]

    lower = mesh_ring(mesh, loops[0])
    if hem > 0.0:
        _hem(mesh, lower, rings[:wall + 1], segments, power, hem, material, warp)
    elif cap_lo:
        mesh.faces.append((list(reversed(lower)), material, False))
    for i in range(1, len(rings)):
        band = rings[i].material or material
        if rings[i - 1].hard:
            lower = mesh_ring(mesh, loops[i - 1])
        upper = mesh_ring(mesh, loops[i])
        smooth = not rings[i].hard
        for s in range(segments):
            t = (s + 1) % segments
            mesh.faces.append(([lower[s], lower[t], upper[t], upper[s]],
                               band, smooth))
        if rings[i].hard:
            upper = mesh_ring(mesh, loops[i])
        lower = upper
    if cap_hi:
        mesh.faces.append((list(lower), rings[-1].material or material, False))
    return mesh


def _hem(mesh, rim, rings, segments, power, hem, material, warp=0.0):
    """The step in from the rim, the inner wall, and the fan that shuts it.

    The step faces down and the wall faces in, towards whatever the shell is
    worn on; the fan is from the middle of the wall's last ring, which on a
    shell built round a head is inside the head.
    """
    inner = [mesh_ring(mesh, _loop(ring, segments, power, inset=hem, warp=warp))
             for ring in rings]
    for s in range(segments):
        t = (s + 1) % segments
        mesh.faces.append(([rim[s], inner[0][s], inner[0][t], rim[t]],
                           material, True))
    for lo, hi in zip(inner, inner[1:]):
        for s in range(segments):
            t = (s + 1) % segments
            mesh.faces.append(([lo[s], hi[s], hi[t], lo[t]], material, True))
    top = inner[-1]
    apex = tuple(sum(mesh.verts[i][k] for i in top) / len(top) for k in range(3))
    _fan(mesh, top, apex, material, down=True)


BROAD = 0.7
NARROW = 4.0


def _across(v, point=1.0, u=0.0, locks=None):
    """`Ring.nape`'s profile: nothing at the widest points, full at the back.
    Level to 0.3 of the half-depth -- the stretch above the ear -- then down.
    Blunt (`point` 0) is flat from 0.65 on, a straight edge across the nape
    and not a fin behind the head; a V (`point` 1) keeps going to the middle,
    which is where most hair is longest.

    `locks`, where a ring has them, breaks that edge into tongues: see
    `Ring.locks`."""
    blunt = _ease((v - 0.3) / 0.35)
    vee = _ease((v - 0.3) / 0.7)
    out = blunt + (vee - blunt) * point
    if locks is not None:
        out += locks(u, v) * _ease((v - 0.15) / 0.35)
    return out


def _ease(u):
    u = min(1.0, max(0.0, u))
    return u * u * (3.0 - 2.0 * u)


def swell(bulge, lip, u):
    """How far forward the front of a ring moves, `u` sideways in half-widths.

    Both terms fade to nothing at `|u| = 1`, so the two sides of a ring always
    meet whatever the columns say and no `bulge` can tear a section open.
    """
    fade = max(0.0, 1.0 - u * u)
    return bulge * fade ** BROAD + lip * fade ** NARROW


def _swell(ring, u):
    return swell(ring.bulge, ring.lip, u)


def slide(back, v):
    """`Ring.slide`'s taper, for a loose piece that has to ride the same shell.

    `v` is where the piece sits front to back, in half-depths: -1 at the face,
    0 at the ear, +1 at the nape.
    """
    return back * max(0.0, 1.0 - max(0.0, v)) ** 1.5


def mesh_ring(mesh, loop):
    base = len(mesh.verts)
    mesh.verts.extend(loop)
    return list(range(base, base + len(loop)))


def strip(centre, radii, segments, material, power=8.0, name="strip"):
    """A slab: one section held through its whole depth, eased at the faces.

    `blob` cannot make this and that is the point of having both. A blob stacks
    rings with an elliptical falloff, so its widest section exists at exactly one
    depth and everything either side of that is narrower -- which means the ends
    of a long one taper to an edge and read as *pointed* however square the
    section is. A brow made of one is a lozenge no matter what `power` says.

    Here the section is held flat through the middle and only eased at the front
    and back faces, so the ends are full depth and square, and the outline the
    eye actually measures is the section itself.
    """
    rx, ry, rz = radii
    rings = [Ring(-rz, rx * 0.55, ry * 0.55, power=power),
             Ring(-rz * 0.62, rx, ry, power=power),
             Ring(rz * 0.62, rx, ry, power=power),
             Ring(rz, rx * 0.55, ry * 0.55, power=power)]
    return tube(rings, segments, material, power=power,
                name=name).translate(centre)


def blob(centre, radii, segments, stacks, material, power=2.0, name="blob"):
    """A closed superellipsoid: the same rings, shut with a fan at each end.

    Hands, ears, the nose, a curl of hair. One topology for the whole figure.
    """
    stacks = max(3, stacks)
    rings = []
    for i in range(1, stacks):
        v = math.pi * i / stacks
        rings.append(Ring(-radii[2] * math.cos(v),
                          radii[0] * math.sin(v), radii[1] * math.sin(v),
                          power=power))
    mesh = tube(rings, segments, material, power=power,
                cap_lo=False, cap_hi=False, name=name)
    count = len(mesh.verts)
    _fan(mesh, list(range(segments)), (0.0, 0.0, -radii[2]), material, down=True)
    _fan(mesh, list(range(count - segments, count)), (0.0, 0.0, radii[2]),
         material, down=False)
    return mesh.translate(centre)


def _fan(mesh, loop, tip, material, down):
    index = len(mesh.verts)
    mesh.verts.append(tip)
    for s in range(len(loop)):
        t = (s + 1) % len(loop)
        face = [loop[t], loop[s], index] if down else [loop[s], loop[t], index]
        mesh.faces.append((face, material, True))
