"""Listener-07 motion for build_robot_monster_2b.py (Blender, +Y forward, Z up).

Rotations below are in character space, in degrees from the bind pose. Solving
before export keeps the asymmetric bone rolls out of the choreography and the
two-link IK, ground constraints and secondary motion off the mobile CPU.
"""
from math import acos, atan2, cos, pi, radians, sin, sqrt, tau

import bpy
from mathutils import Quaternion, Vector

FPS = 60
SIDES = ((-1, "L"), (1, "R"))
# Cycle frames, travel (m), loaded fractions R/L, swing heights R/L, urgency.
# Right plant at 0, damaged left at 54%. See MonsterDirector.GAITS.
GAITS = {
    "Walk":  (54, 1.82, (0.54, 0.46), (0.150, 0.045), 0.0),
    "Stalk": (39, 2.28, (0.42, 0.37), (0.180, 0.100), 0.52),
    "Run":   (36, 2.72, (0.34, 0.31), (0.238, 0.170), 1.0),
}


def rot(pitch=0, roll=0, yaw=0):
    return (Quaternion((0, 0, 1), radians(yaw)) @ Quaternion((0, 1, 0), radians(roll))
            @ Quaternion((1, 0, 0), radians(pitch)))


def curve(t, *keys):
    """Monotone Hermite between (time, value) keys. Repeated values hold still."""
    if t <= keys[0][0]:
        return keys[0][1]

    def slope(i):
        if i == 0 or i == len(keys) - 1:
            return 0
        x, y = keys[i]
        a = (y - keys[i-1][1]) / (x - keys[i-1][0])
        b = (keys[i+1][1] - y) / (keys[i+1][0] - x)
        return 2 * a * b / (a + b) if a * b > 0 else 0

    for i, (x, y) in enumerate(keys[1:]):
        if t <= x:
            dx = x - keys[i][0]
            u = (t - keys[i][0]) / dx
            return (keys[i][1] + (y - keys[i][1]) * u*u*(3 - 2*u)
                    + dx * u * (1-u) * ((1-u) * slope(i) - u * slope(i+1)))
    return keys[-1][1]


def pulse(t, center, width):
    return 0.5 + 0.5 * cos(pi * min(1, abs(t-center) / width))


class Pose:
    def __init__(self, bones):
        self.bones = bones
        self.aperture = 1.0
        self.offset = Vector()
        self.orientation = {"Root": Quaternion()}
        self.origin = {"Root": Vector()}

    def segment(self, name):
        b = self.bones[name]
        return b.tail_local - b.head_local

    def pivot(self, name):
        b = self.bones[name]
        parent = b.parent.name
        return self.origin[parent] + self.orientation[parent] @ (b.head_local - b.parent.head_local)

    def set(self, name, orientation):
        self.origin[name] = self.pivot(name) if name != "Pelvis" else self.bones[name].head_local + self.offset
        self.orientation[name] = orientation

    def legs(self, shift, hip_turn, feet):
        """Lower the chassis only as far as necessary to reach both ankles."""
        pelvis = rot(-3, 0, hip_turn)
        self.offset = Vector(shift)
        self.set("Pelvis", pelvis)
        for side, s in SIDES:
            hip = self.pivot("Thigh." + s)
            d = hip - feet[s][0]
            reach = self.bones["Thigh." + s].length + self.bones["Shin." + s].length - 0.006
            self.offset.z = min(self.offset.z, shift[2] - d.z + sqrt(reach**2 - d.x**2 - d.y**2))
        self.set("Pelvis", pelvis)

        for side, s in SIDES:
            ankle, pitch = feet[s]
            thigh, shin = "Thigh." + s, "Shin." + s
            hip = self.pivot(thigh)
            upper, lower = self.segment(thigh), self.segment(shin)
            axis = (ankle - hip).normalized()
            forward = Vector((side * 0.17, 1, 0))
            pole = (forward - axis * forward.dot(axis)).normalized()
            length = (hip - ankle).length
            along = (upper.length_squared + length**2 - lower.length_squared) / (2 * length)
            knee = hip + axis * along + pole * sqrt(max(0, upper.length_squared - along**2))
            self.set(thigh, upper.rotation_difference(knee - hip))
            self.set(shin, lower.rotation_difference(ankle - knee))
            self.set("Foot." + s, rot(pitch, 0, -side * 5))
            assert (self.origin["Foot." + s] - ankle).length < 1e-4, "unreachable boot"

    def body(self, lean, turn, bank, head, jaw=0, split=0):
        # The lens stays level independently of the weight moving through the ribs.
        self.set("SpineLow", rot(-lean * 0.54, bank * 0.38, turn * 0.32))
        self.set("SpineMid", rot(-lean * 0.92, bank * 0.84, turn * 0.85))
        self.set("SpineUpper", rot(-lean, bank, turn))
        pitch, yaw, cant = head
        self.set("Neck", rot(-lean * 0.68 + pitch * 0.32, cant * 0.4, yaw * 0.52 + turn * 0.48))
        self.set("Head", rot(pitch, cant, yaw))
        for side, s in SIDES:
            self.set("Mask." + s, self.orientation["Head"] @ rot(0, -side*7*split, -side*18*split))
        self.set("Iris", self.orientation["Mask.L"])
        self.set("Jaw", self.orientation["Head"] @ rot(-jaw))

    def arm(self, side, swing, elbow, wrist, grip, spread=0, sweep=0, shrug=0, drag=0):
        """Swing and forearm pitch measured from vertical. Positive sweep hooks in."""
        s = "R" if side == 1 else "L"
        self.set("Shoulder." + s, self.orientation["SpineUpper"] @ rot(0, -side * shrug, side * 3))
        self.set("UpperArm." + s, rot(swing + 5, -side * spread, -side * spread * 0.5))
        self.set("Forearm." + s, rot(elbow - 16, side * 3, side * sweep))
        hand = rot(wrist - 24, side * 7, side * (sweep + 8))
        self.set("Hand." + s, hand)
        for i in range(3):
            curl = max(-0.1, min(1, grip * 1.12 - i * 0.06))
            self.set(f"Hook{i}.{s}", hand @ rot(8 - 31 * curl, side * (24 * curl - 10 + (1-i)*7)))
        self.set("Thumb." + s, hand @ rot(23 * grip, side * (14 - 36 * grip)))
        # Shackles hang in gravity space. The last three links trail the cuff.
        self.set("Chain0." + s, rot(drag + 6, -side * 8, side * drag * 0.35))
        self.set("Chain1." + s, rot(drag * 1.42 + 5, -side * 11, side * drag * 0.7))

    def vines(self, phase, strength):
        for i, name in enumerate(("VineA", "VineB", "VineC")):
            root = self.pivot(name + "1")
            v = self.segment(name + "1")
            # Keep the elbow of each trailing root on its own floor plane even
            # when the knees buckle. The ripple travels outwards after a stomp.
            p = phase + i * 2.09
            target_z = self.bones[name + "2"].head_local.z + 0.011
            angle = atan2(-v.y, -v.z) - acos((root.z - target_z) / sqrt(v.y**2 + v.z**2))
            self.set(name + "1", rot(angle * 180/pi, 0, strength * 4 * sin(p)))
            self.set(name + "2", rot(-0.65, 0, strength * 9 * sin(p - 0.9)))
            self.set(name + "3", rot(0.8, 0, strength * 17 * sin(p - 1.9)))


def boot(side, y, lift=0, pitch=0, width=0.20):
    # Rock around the heel/toe without pushing the sole through the tile.
    z = 0.105 + lift + (0.13 if pitch > 0 else 0.26) * abs(sin(radians(pitch)))
    return Vector((side * width, y, z)), pitch


def step(side, phase, gait):
    _, distance, stance, height, speed = gait
    leg = 0 if side > 0 else 1
    t = (phase - leg * 0.54) % 1
    planted = stance[leg]
    u = max(0, (t - planted) / (1 - planted))
    # In world space the loaded sole is stationary. Swing velocity matches
    # the floor again at impact, avoiding a reverse skid at the loop seam.
    y = distance * (planted * 0.5 - t + u*u*(3 - 2*u))
    lift = height[leg] * sin(pi * u)**2
    pitch = curve(u, (0, 0), (0.3, -12-speed*18), (0.61, -6), (0.85, 8), (1, 0))
    if leg == 1:
        pitch *= 0.3 + speed * 0.5
    return boot(side, y, lift, pitch, 0.196 + 0.035 * sin(pi * u)**2)


def locomotion(p, t, name):
    gait = GAITS[name]
    rush = gait[-1]
    a = tau * t
    reach = cos(a - 0.18)
    load = sin(a + 0.24)
    # Slow compression on the iron boot, a deeper buckle on the damaged side.
    impact = curve(t, (0, 0.25), (0.085, 0.90), (0.34, 0), (0.54, 0.29),
                   (0.61, 1.26), (0.69, 0.85), (0.87, 0), (1, 0.25))
    p.legs(((0.064 - rush*0.027)*load, -0.018, -0.074 - rush*0.013 - impact*0.085),
           (10 + 5*rush)*reach, {s: step(side, t, gait) for side, s in SIDES})
    # The patrol scan subsides into a steady stare as pursuit takes over.
    scan = curve(t, (0, -4), (0.24, -4), (0.36, 10), (0.65, 10), (0.84, -4), (1, -4))
    p.body(18 + 20*rush + impact*5, -(10+3*rush)*reach, -3 + load*(3 + 2*rush),
           (-9 + rush*10 - impact*2, scan*(1-rush), -10 + 5*rush + 3*sin(a-0.8)),
           4 + 8*impact)
    for side, _ in SIDES:
        drive = -side * cos(a - 0.48)
        lead = 0.5 + 0.5 * drive
        damaged = side < 0
        p.arm(side, -13 + (15+33*rush)*drive + 20*rush,
              (13 if damaged else 32) + 16*drive + (36+22*lead)*rush,
              (10 if damaged else 20) + 14*drive + rush*(24+43*lead),
              0.6 - 0.41*lead + impact*0.19, spread=6+6*rush, sweep=4+lead*8,
              shrug=(-7 if damaged else 3) + drive*6, drag=-(13+19*rush)*side*sin(a-0.36))
    p.aperture = 1.02 - .30*rush
    p.vines(a, 0.7 + 0.55*rush)


def brace(p, depth=0, shift=0, lean=0, twist=0):
    p.legs((shift, lean, -0.047 - depth), twist,
           {"L": boot(-1, -0.146, width=0.238), "R": boot(1, 0.158, width=0.226)})


def idle(p, t):
    # Load leaks out of the left side. Only the lens wakes at first. The
    # chassis follows a beat later, then holds long enough to feel watched.
    sag = curve(t, (0, .15), (1.7, 1), (2.21, 1), (2.54, .22), (3.4, .06),
                (4.7, .06), (5.7, .32), (6.4, .15))
    lock = curve(t, (0, 0), (2.05, 0), (2.17, 1.08), (2.24, 1), (4.68, 1),
                 (4.82, .6), (4.99, .64), (5.76, 0))
    curl = pulse(t, 1.4, .52) + pulse(t, 2.38, .19) + pulse(t, 5.05, .14)
    p.aperture = .95 - .73*sag*(1-lock) + .23*pulse(t, 2.17, .21)
    brace(p, sag*.046, -.017 - sag*.042)
    p.body(15 + 14*sag, -6 - 6*lock, -3 - 5*sag,
           (-7 - sag*22*(1-lock), -4 - 32*lock, -9 - sag*8 + 21*lock), 6 + 12*curl)
    p.arm(-1, -4, 8 + 5*curl, -2 + 19*curl, .12 + curl*.76, 4, 4, -7, 4*sag)
    p.arm(1, -17 + lock*6, 38 + lock*14, 14 + 12*lock, .54 - lock*.44,
          1, 9, 3 + 3*lock, -8*pulse(t, 2.55, .29))
    p.vines(tau*t/6.4, .48)


def listen(p, t):
    # A silent, low-amplitude search. Long rests between hard stops.
    yaw = curve(t, (0, 0), (.16, 24), (.55, 24), (.97, -29), (1.35, -29), (1.6, 0))
    tilt = curve(t, (0, -6), (.3, -23), (.63, -23), (.78, 14), (1.3, 14), (1.6, -6))
    brace(p, .043, -.018)
    p.body(22, yaw*.28, -4, (-10, yaw, tilt), 6)
    p.arm(-1, -7, 16, 13, .25, 4, 8, -7)
    p.arm(1, -3, 48, 29, .53 + yaw*.011, 3, 13, 5)
    p.vines(tau*t/1.6, .42)


def alert(p, t):
    # Sound bearing is applied by the game. Take up slack, freeze, preload.
    load = curve(t, (0, .3), (.10, 0), (.26, .14), (.47, 1), (.55, 1))
    p.aperture = 1.30 - .62*load
    brace(p, .086*load, -.034*load, load*.04)
    p.body(13 + load*19, 2, -4, (-5 + load*6, 0, -16 + load*11), 17 - load*13)
    p.arm(-1, -7 - load*14, 28, 14, load*.62, 8, 4, -7)
    p.arm(1, 2 + 6*load, 49 + 18*load, 26 + load*29, .52 - load*.44, 5, 12, 7)
    p.vines(5*t, .66)


def echolocate(p, t):
    # Four mechanical clicks in echolocate_click.wav, then wait for the return.
    click = sum(pulse(t, k+.024, .037) for k in (0, .085, .160, .245))
    rise = curve(t, (0, 0), (.28, 1), (.68, 1), (.96, .32), (1.4, .32), (1.75, 0))
    yaw = curve(t, (0, 0), (.26, -32), (.72, -32), (.86, 37), (.94, 33),
                (1.41, 33), (1.55, -4), (1.75, 0))
    tilt = curve(t, (0, -7), (.31, -39), (.72, -39), (.91, 28), (1.42, 28), (1.69, -7))
    p.aperture = .86 + .51*click
    brace(p, .061 - .05*rise, -yaw*.001)
    p.body(24 - 16*rise, yaw*.34, tilt*.18, (-8 + 16*rise + click*3, yaw, tilt), 7 + click*31)
    p.arm(-1, -6, 22 + 25*rise, 13 + 12*rise, .33 - .3*rise, 8, 5, -4, 5*rise)
    p.arm(1, -14, 61 + 15*rise, 21 + 16*rise, .12 + .33*click, 5, 11, 4, -7*rise)
    p.vines(4*t, .43)


def inspect(p, t):
    # Loom over the grille, rake it once and hang absolutely still at ear height.
    lean = curve(t, (0, 0), (.41, .8), (.88, 1), (1.74, 1), (2.05, .85), (2.6, 0))
    claw = curve(t, (0, 0), (.48, .93), (.76, 1), (1.34, .78), (1.88, .78), (2.6, 0))
    hook = curve(t, (0, 0), (.73, 0), (.81, .88), (1.88, .88), (2.33, 0))
    cant = curve(t, (0, -8), (.5, 12), (.71, 12), (.86, 41), (1.83, 41), (2.23, 2), (2.6, -8))
    p.aperture = 1.0 - .56*hook
    brace(p, .219*lean, .07*lean, -.022*lean)
    p.body(19 + 20*lean, 9*lean, 7*lean, (-8 + 5*lean, -17*lean, cant), 4 + 9*hook)
    p.arm(-1, -9 + lean*8, 22 + lean*13, 6, .3, 6, 9, -4)
    p.arm(1, -14 + claw*44, 34 + claw*84, 16 + claw*101, hook, 2, 15, 6*lean,
          -22*pulse(t, .43, .32) + 13*pulse(t, .92, .42))
    p.vines(3*t, .52)


def stunned(p, t):
    # A single recoil and brownout, not a repeating hit. The eye restarts
    # before the load-bearing hydraulics come back online.
    kick = pulse(t, .16, .21)
    sag = curve(t, (0, 0), (.19, 0), (.72, 1), (.95, .83), (1.43, 1),
                (3.89, 1), (4.21, .88), (4.46, .91), (5.36, .06), (5.5, .12))
    spark = sum(pulse(t, c, w) for c, w in ((.39, .09), (1.1, .07), (1.27, .06),
                                            (2.91, .1), (4.05, .09), (4.28, .13)))
    wake = curve(t, (0, 0), (4.34, 0), (4.49, 1), (4.88, 1), (5.36, 0))
    guard = curve(t, (0, 0), (.28, .97), (.72, 1), (1.08, 1), (1.64, .16), (2.5, 0))
    p.aperture = .94 - .89*sag*(1-wake) + .35*spark
    brace(p, .203*sag, -.089*sag, -.077*kick, 6*kick)
    p.body(17 - kick*36 + sag*29 - 6*spark, 15*kick - 12*sag, -5 - 11*sag,
           (-10 + 38*kick - 43*sag + 12*spark + 51*wake, -21*kick + 18*sag, -9 - 20*sag + 8*spark),
           8 + 20*kick + 14*spark)
    p.arm(-1, -7 + 12*kick, 17 + 28*kick + 12*spark + 21*sag, 5 + 24*kick, .25 + .7*spark,
          6 + 15*kick + 6*sag, 5, -7, 24*(kick - pulse(t, .6, .28)))
    p.arm(1, -12 + guard*48, 37 + guard*119, 14 + guard*139, .5 - guard*.46,
          6 + 9*sag, 9 + 16*guard, 4+7*guard, -29*kick + 11*guard)
    p.vines(5*t, .41 + .65*kick + .25*spark)


def attack(p, t):
    # In 51 frames the grip lands, the grille springs apart, then the
    # chassis pulls back against the locked wrists for the final strike.
    thrust = curve(t, (0, .20), (.11, 0), (.15, 0), (.25, 1), (.34, .76),
                   (.51, .76), (.60, .63), (.70, 1.08), (.76, 1.01), (.85, 1.15))
    grab = curve(t, (0, 0), (.184, 0), (.256, 1), (.55, .79), (.65, 1))
    split = curve(t, (0, 0), (.172, 0), (.216, .14), (.283, 1), (.35, .79),
                  (.49, .76), (.532, .38), (.62, 1.12), (.755, 1.06), (.85, .58))
    cant = curve(t, (0, -17), (.125, -25), (.25, 6), (.33, 3), (.475, 3),
                 (.543, 24), (.61, 21), (.70, -6), (.85, -9))
    p.aperture = curve(t, (0, .72), (.108, .26), (.157, .26), (.205, 1.45),
                       (.30, .48), (.46, .48), (.541, .14), (.67, 1.18), (.83, .32))
    brace(p, .074 - .051*thrust, 0, -.055 + .145*thrust)
    p.body(13 + 18*thrust, 0, 0, (-11 + 9*thrust, 0, cant), 5 + 29*split, split)
    for side, _ in SIDES:
        hit = curve(t - side*.018, (0, .21), (.12, 0), (.223, 1), (.34, .93), (.62, 1))
        p.arm(side, 22 + 9*hit, 148 - 9*hit, 134 + 10*hit - 11*grab, grab,
              7 - 2*hit, 21 + 2*hit + 2*grab, 9, -35*hit + 39*grab)
    p.vines(t*7, .89)


def bake_actions(rig):
    bpy.context.scene.render.fps = FPS
    bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"
    rig.animation_data_create()
    bones = rig.data.bones
    rest = {b.name: b.matrix_local.to_quaternion() for b in bones}
    clips = [("Idle", 384, idle), ("Listen", 96, listen), ("Alert", 33, alert),
             ("Echolocate", 105, echolocate), ("Inspect", 156, inspect),
             ("Stunned", 330, stunned), ("Attack", 51, attack)]
    clips.extend((name, gait[0], None) for name, gait in GAITS.items())
    for name, duration, gesture in clips:
        action = bpy.data.actions.new(name)
        rig.animation_data.action = action
        for frame in range(duration + 1):
            pose = Pose(bones)
            if gesture:
                gesture(pose, frame / FPS)
            else:
                locomotion(pose, frame / duration, name)
            iris = rig.pose.bones["Iris"]
            iris.scale = (pose.aperture, 1, pose.aperture)
            iris.keyframe_insert(data_path="scale", frame=frame)
            pelvis = rig.pose.bones["Pelvis"]
            pelvis.location = rest["Pelvis"].inverted() @ pose.offset
            pelvis.keyframe_insert(data_path="location", frame=frame)
            for b in rig.pose.bones:
                if not b.parent:
                    continue
                parent = pose.orientation[b.parent.name]
                # Transform the desired armature-space rotation into the bone's
                # rolled rest frame, cancelling all inherited rotations once.
                q = rest[b.name].inverted() @ parent.inverted() @ pose.orientation[b.name] @ rest[b.name]
                if q.dot(b.rotation_quaternion) < 0:
                    q.negate()
                b.rotation_quaternion = q
                b.keyframe_insert(data_path="rotation_quaternion", frame=frame)
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action)
        rig.animation_data.action = None
