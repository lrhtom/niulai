# -*- coding: utf-8 -*-
"""
build_cop.py —— 老板结局里**在黑暗中随机踱步的警察**：一个人，八个朝向，走 + 站

    D:/blender.exe -b --python art/script/headless.py -- cop preview   # 一张八个朝向的对照图
    D:/blender.exe -b --python art/script/headless.py -- cop           # 全部帧（两遍光）
    python art/script/post_boss_end.py                                  # 拼成图集

用户令 2026-09-10：「警车停在楼下 并且添加警戒条 + 在黑暗中随机踱步的警察」。

## 为什么是 2D 精灵，不是把人渲进整图

「随机踱步」—— 走到哪儿、停多久、往哪儿看，都是运行时抽签的。烤进整图就只能
放一段固定的录像。所以跟门口那张图分开：Blender 只出**一个人在原地走**的
八个朝向，Godot 按世界坐标挪他、按远近缩放、按深度图让系缆桩挡住他
（`build_boss_end.depth`）。

## 为什么是自己搭的人

项目里没有人类模型（art/lib/model 全是道具，五只玩偶是用户给的）。
这个人在画面上**只有一百五十像素高、站在黑地里**，读得出来靠三样：

    荧光黄绿的反光背心 + 两道银色反光条   警灯一扫，全场最亮的就是它
    大檐帽的剪影                          「这是警察」而不是「这是保安」
    手里一支亮着的手电                     在暗处晃的那一点光

所以人本身是一套**圆柱/椭球拼的关节人偶**，衣服穿对了就够。
关节是空物体层级（骨盆 -> 大腿 -> 小腿 -> 脚），走路就是转这些空物体 ——
不绑骨骼、不刷权重，headless 也稳。

## 相机跟门口那台对得上

门口相机在 2.8 米高、警察离它 20~30 米：视线往下压 **4.5 度**。
这里用正交相机、同样压 4.5 度 —— 人离得那么远，透视在一个人身上可以忽略，
但俯仰角不对的话脚底的椭圆和帽檐的角度会跟整张图不是一个视角。

## 两遍光（Godot 那边一加一乘）

    amb   夜里的底：很弱的冷天光 + 左上方路灯那一点橙 + 手电自己亮着
    key   只有一盏白光，从镜头这一侧、偏右、1.6 米高打过来 —— 就是警车那排灯的方向

Godot：`颜色 = amb + key x 当前警灯颜色 x 离车远近的衰减`。
红闪一下，背心就被照红一下；人走远了，被照得就弱。
"""

import importlib
import json
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402
from mathutils import Euler, Vector             # noqa: E402

import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402

OUT = "boss_end/cop"
## 一帧多大（渲染像素）。后期缩一半进图集。
FW, FH = 208, 448
## 正交相机竖向框多少米。448 像素 / 2.30 米 = 每米 195 像素。
ORTHO = 2.30
PITCH = 4.5
## 相机瞄的高度：画面中心。脚底落在它下面 0.95 米。
AIM_Z = 0.95
DIRS = 8
WALK_N = 16
SAMPLES = 32

## 身体尺寸（米）。1.76 米的成年男人：肩 1.44、胯 0.93、膝 0.49、踝 0.06。
HIP_Z = 0.93
THIGH = 0.44
SHIN = 0.43
UPPER_ARM = 0.29
FORE_ARM = 0.26
SHOULDER_Z = 1.42
SHOULDER_Y = 0.20
HIP_Y = 0.095


# ================================================================ 材质
def mats():
    M = {}
    M["navy"] = mat("mat_cop_navy", (0.020, 0.026, 0.048), rough=0.82)
    M["navy2"] = mat("mat_cop_navy2", (0.030, 0.036, 0.062), rough=0.75)
    # 荧光黄绿：**base 给得很亮**。夜里它是被照亮的那一件，AgX 会把它压回去
    M["vest"] = mat("mat_cop_vest", (0.62, 0.86, 0.05), rough=0.62)
    M["strip"] = mat("mat_cop_strip", (0.86, 0.88, 0.92), rough=0.22,
                     metal=0.35, spec=0.8)
    M["skin"] = mat("mat_cop_skin", (0.42, 0.30, 0.23), rough=0.6)
    M["black"] = mat("mat_cop_black", (0.012, 0.012, 0.014), rough=0.35)
    M["badge"] = mat("mat_cop_badge", (0.75, 0.55, 0.12), rough=0.3, metal=0.9)
    M["lens"] = mat("mat_cop_lens", (1.0, 0.95, 0.85), rough=0.2,
                    emit=(1.0, 0.94, 0.82), emit_str=40.0)
    return M


# ================================================================ 形体
def _pivot(name, parent, loc):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.parent = parent
    e.location = loc
    e.rotation_mode = "XYZ"
    return e


def _capsule(name, parent, r, length, material, r2=None, loc=(0, 0, 0)):
    """从 `loc` 往**下**长 `length` 的一段圆柱 + 两头半球。挂在关节空物体上。

    `r2` 给了就是上粗下细（大腿 / 小臂）。
    """
    r2 = r if r2 is None else r2
    c = cyl(name, r=(r + r2) / 2.0, h=length, loc=(loc[0], loc[1], loc[2] - length / 2.0),
            material=material, verts=14)
    # 上粗下细：缩下面那圈顶点
    if abs(r - r2) > 1e-4:
        for v in c.data.vertices:
            k = r2 / ((r + r2) / 2.0) if v.co.z < 0 else r / ((r + r2) / 2.0)
            v.co.x *= k
            v.co.y *= k
    c.parent = parent
    for z, rr in ((0.0, r), (-length, r2)):
        s = sphere(name + ("_a" if z == 0.0 else "_b"), r=rr,
                   loc=(loc[0], loc[1], loc[2] + z), material=material,
                   segments=14, rings=8)
        s.parent = parent
    return c


def _ellip(name, parent, loc, radii, material):
    s = sphere(name, r=1.0, loc=loc, material=material, segments=18, rings=10,
               scale=radii)
    s.parent = parent
    return s


def build_cop(M):
    """一个警察，站在原点、面朝 +x。返回关节表。"""
    root = bpy.data.objects.new("cop_root", None)
    bpy.context.scene.collection.objects.link(root)
    root.rotation_mode = "XYZ"
    J = {"root": root}
    pel = _pivot("pelvis", root, (0.0, 0.0, HIP_Z + 0.02))
    J["pelvis"] = pel
    # ---- 躯干（绕骨盆扭）
    tor = _pivot("torso", pel, (0.0, 0.0, 0.0))
    J["torso"] = tor
    # 腰臀：深蓝裤子的上沿
    _ellip("hips", tor, (0.0, 0.0, 0.02), (0.13, 0.17, 0.11), M["navy"])
    # 上身：荧光背心就是躯干本身（背心下沿压在腰带上）
    _ellip("chest", tor, (0.0, 0.0, 0.30), (0.135, 0.205, 0.24), M["vest"])
    _ellip("belly", tor, (0.0, 0.0, 0.13), (0.125, 0.18, 0.13), M["vest"])
    # 两道反光条 + 肩带（竖的那两条）
    for k, z in enumerate((0.19, 0.31)):
        o = cyl("strip%d" % k, r=1.0, h=0.035, loc=(0.0, 0.0, z),
                material=M["strip"], verts=24)
        o.scale = (0.146 if z > 0.25 else 0.132, 0.216 if z > 0.25 else 0.190, 1.0)
        o.parent = tor
    for s in (1, -1):
        o = box("brace%d" % s, (0.015, 0.018, 0.14), loc=(0.125, s * 0.10, 0.36),
                material=M["strip"])
        o.parent = tor
        o = box("braceb%d" % s, (0.015, 0.018, 0.14), loc=(-0.125, s * 0.10, 0.36),
                material=M["strip"])
        o.parent = tor
    # 腰带 + 对讲机（左肩）
    o = cyl("belt", r=1.0, h=0.045, loc=(0.0, 0.0, 0.03), material=M["black"],
            verts=24)
    o.scale = (0.135, 0.178, 1.0)
    o.parent = tor
    o = box("radio", (0.03, 0.02, 0.05), loc=(0.09, 0.12, 0.44), material=M["black"])
    o.parent = tor
    # ---- 脖子 + 头 + 大檐帽
    neck = _pivot("neck", tor, (0.0, 0.0, 0.50))
    J["neck"] = neck
    cyl("neck_m", r=0.048, h=0.09, loc=(0.0, 0.0, 0.03), material=M["skin"],
        verts=12).parent = neck
    _ellip("head", neck, (0.01, 0.0, 0.15), (0.098, 0.088, 0.115), M["skin"])
    # 帽：帽墙（下窄上宽的一圈）+ 帽顶 + 帽檐 + 帽徽
    o = cyl("cap_band", r=0.100, h=0.045, loc=(0.0, 0.0, 0.225),
            material=M["black"], verts=20)
    o.parent = neck
    o = cone("cap_crown", r1=0.102, r2=0.128, h=0.050, loc=(0.0, 0.0, 0.270),
             material=M["navy2"])
    o.parent = neck
    o = cyl("cap_top", r=0.130, h=0.018, loc=(0.0, 0.0, 0.300),
            material=M["navy2"], verts=20)
    o.parent = neck
    o = box("cap_visor", (0.055, 0.085, 0.006), loc=(0.125, 0.0, 0.205),
            rot=(0, 18, 0), material=M["black"])
    o.parent = neck
    o = sphere("cap_badge", r=0.016, loc=(0.108, 0.0, 0.262),
               material=M["badge"], segments=10, rings=6)
    o.parent = neck
    # ---- 两条胳膊
    for side, nm in ((1, "l"), (-1, "r")):
        sh = _pivot("sh_" + nm, tor, (0.0, side * SHOULDER_Y, SHOULDER_Z - HIP_Z - 0.02))
        J["sh_" + nm] = sh
        # 肩头是**制服**不是背心：反光背心没有袖子，肩头涂成荧光色第一版
        # 看着像两团垫肩（2026-09-10 预览）
        _ellip("shoulder_" + nm, sh, (0.0, -side * 0.02, 0.0), (0.066, 0.066, 0.058),
               M["navy"])
        _capsule("uarm_" + nm, sh, 0.050, UPPER_ARM, M["navy"], r2=0.044)
        el = _pivot("el_" + nm, sh, (0.0, 0.0, -UPPER_ARM))
        J["el_" + nm] = el
        _capsule("farm_" + nm, el, 0.043, FORE_ARM, M["navy"], r2=0.036)
        _ellip("hand_" + nm, el, (0.0, 0.0, -FORE_ARM - 0.045), (0.045, 0.035, 0.055),
               M["skin"])
    # 手电：握在右手里，**顺着小臂往前伸**（小臂局部 -z 是"朝手指"那头）。
    # 拳握手电，光就是沿着小臂的延长线出去的 —— 小臂端平往下压 20 度，
    # 光就落在身前三四米的地上。
    el = J["el_r"]
    o = cyl("torch", r=0.020, h=0.20, loc=(0.0, 0.0, -FORE_ARM - 0.10),
            material=M["black"], verts=12)
    o.parent = el
    o = cyl("torch_head", r=0.028, h=0.05, loc=(0.0, 0.0, -FORE_ARM - 0.215),
            material=M["black"], verts=12)
    o.parent = el
    o = cyl("torch_lens", r=0.025, h=0.006, loc=(0.0, 0.0, -FORE_ARM - 0.242),
            material=M["lens"], verts=12)
    o.parent = el
    J["tip"] = _pivot("torch_tip", el, (0.0, 0.0, -FORE_ARM - 0.25))
    # ---- 两条腿
    for side, nm in ((1, "l"), (-1, "r")):
        hp = _pivot("hip_" + nm, pel, (0.0, side * HIP_Y, -0.02))
        J["hip_" + nm] = hp
        _capsule("thigh_" + nm, hp, 0.072, THIGH, M["navy"], r2=0.055)
        kn = _pivot("knee_" + nm, hp, (0.0, 0.0, -THIGH))
        J["knee_" + nm] = kn
        _capsule("shin_" + nm, kn, 0.054, SHIN, M["navy"], r2=0.043)
        an = _pivot("ankle_" + nm, kn, (0.0, 0.0, -SHIN))
        J["ankle_" + nm] = an
        o = box("shoe_" + nm, (0.13, 0.048, 0.035), loc=(0.045, 0.0, -0.025),
                material=M["black"], bevel=0.02)
        o.parent = an
    return J


# ================================================================ 姿势
def _swing(o, deg):
    """绕局部 y 轴转 —— **正数 = 往前摆**（+x 方向）。

    一根朝下的肢体 (0,0,-1) 绕 +y 转 θ 得 (-sinθ, 0, -cosθ)，往前摆要 θ 取负。
    """
    o.rotation_euler = (o.rotation_euler[0], -math.radians(deg), o.rotation_euler[2])


def pose_walk(J, ph):
    """走路的一个相位 `ph`（0..2π = 两步）。

    左腿 `sin(ph)` 往前摆，右腿反相；膝盖在摆动相（大腿往前走的那半圈）弯得最多；
    胳膊跟对侧腿同向。骨盆一步落一次（`cos 2ph`），躯干跟骨盆反着扭一点。
    **拿手电的右臂不摆**：人拿着手电照路是端着的，只跟着身体晃。
    """
    A = 23.0
    for nm, sg in (("l", 1.0), ("r", -1.0)):
        p = ph if sg > 0 else ph + math.pi
        th = A * math.sin(p)
        # 膝：摆动相中段最弯（~55 度），落地前伸直，支撑中段微屈
        kn = 6.0 + 50.0 * max(0.0, math.cos(p - 0.25)) ** 2 + 8.0 * max(0.0, -math.sin(p))
        _swing(J["hip_" + nm], th)
        _swing(J["knee_" + nm], -kn)
        # 脚掌：大致放平（抵掉大腿和小腿的角度），摆动中段脚尖抬一点
        _swing(J["ankle_" + nm], -(th - kn) * 0.85 + 6.0 * max(0.0, math.cos(p)))
        J["hip_" + nm].rotation_euler[0] = math.radians(1.0 * sg)
    J["pelvis"].location.z = HIP_Z + 0.02 + 0.018 * math.cos(2.0 * ph)
    J["pelvis"].location.y = 0.014 * math.sin(ph)
    # 绕 +y 转正角 = 往前倾（R_y(θ) 把 +z 转向 +x）
    J["torso"].rotation_euler = (0.0, math.radians(2.5), math.radians(4.0 * math.sin(ph)))
    J["neck"].rotation_euler = (0.0, math.radians(2.0), math.radians(-3.5 * math.sin(ph)))
    # 左臂自由摆（跟右腿同向 = 跟左腿反向）
    _swing(J["sh_l"], -17.0 * math.sin(ph))
    _swing(J["el_l"], 14.0 + 8.0 * max(0.0, -math.sin(ph)))
    # 绕 x 转正角：朝下的胳膊往 +y 张（左臂往外）
    J["sh_l"].rotation_euler[0] = math.radians(5.0)
    # 右臂端着手电：大臂往前 16 度、小臂再抬 54 度 = 小臂压下 20 度，照身前的地
    _swing(J["sh_r"], 16.0 + 2.5 * math.sin(2.0 * ph))
    _swing(J["el_r"], 54.0)
    J["sh_r"].rotation_euler[0] = math.radians(6.0)


def pose_idle(J):
    for nm in ("l", "r"):
        _swing(J["hip_" + nm], 0.0)
        _swing(J["knee_" + nm], -3.0)
        _swing(J["ankle_" + nm], 2.5)
    J["hip_l"].rotation_euler[0] = math.radians(2.5)
    J["hip_r"].rotation_euler[0] = math.radians(-2.5)
    J["pelvis"].location.z = HIP_Z + 0.02
    J["pelvis"].location.y = 0.0
    J["torso"].rotation_euler = (0.0, math.radians(1.0), 0.0)
    J["neck"].rotation_euler = (0.0, math.radians(4.0), 0.0)
    _swing(J["sh_l"], -2.0)
    _swing(J["el_l"], 10.0)
    J["sh_l"].rotation_euler[0] = math.radians(4.0)
    _swing(J["sh_r"], 18.0)
    _swing(J["el_r"], 52.0)
    J["sh_r"].rotation_euler[0] = math.radians(6.0)


# ================================================================ 光 / 相机
def lights(which):
    """`which` = "amb" / "key"。每次调用先删掉上一遍的灯。"""
    for o in list(bpy.data.objects):
        if o.type == "LIGHT":
            bpy.data.objects.remove(o, do_unlink=True)
    lens = bpy.data.materials.get("mat_cop_lens")
    b = bsdf_of(lens) if lens else None
    if which == "amb":
        world(color=(0.030, 0.040, 0.062), strength=1.0)
        # 左上方那盏路灯的橙 —— 门口那张图上它就在画面左边
        area("amb_lamp", (-5.0, -4.0, 6.0), size=(2.0, 2.0), energy=260.0,
             color=(1.0, 0.72, 0.42))
        aim(bpy.data.objects["amb_lamp"], (0.0, 0.0, 1.0))
        if b is not None:
            b.inputs["Emission Strength"].default_value = 40.0
    else:
        world(color=(0.0, 0.0, 0.0), strength=0.0)
        area("key_car", (2.8, -7.5, 1.6), size=(1.2, 0.5), energy=420.0,
             color=(1.0, 1.0, 1.0))
        aim(bpy.data.objects["key_car"], (0.0, 0.0, 1.0))
        if b is not None:
            b.inputs["Emission Strength"].default_value = 0.0


def cam():
    cd = bpy.data.cameras.new("CopCam")
    cd.type = "ORTHO"
    cd.ortho_scale = ORTHO
    o = bpy.data.objects.new("CopCam", cd)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.scene.camera = o
    d = 20.0
    o.location = (0.0, -d * math.cos(math.radians(PITCH)),
                  AIM_Z + d * math.sin(math.radians(PITCH)))
    aim(o, (0.0, 0.0, AIM_Z))
    return o


def _px(c, p):
    from bpy_extras.object_utils import world_to_camera_view
    co = world_to_camera_view(bpy.context.scene, c, Vector(p))
    return [round(co.x * FW, 2), round((1.0 - co.y) * FH, 2)]


# ================================================================ 出图
def main(preview=False):
    reset()
    M = mats()
    J = build_cop(M)
    sc = setup((FW, FH), samples=(12 if preview else SAMPLES), engine="CYCLES",
               transparent=True, exposure=-1.15)
    sc.cycles.max_bounces = 4
    sc.render.use_persistent_data = True
    c = cam()
    bpy.context.view_layer.update()
    meta = {"size": [FW, FH], "dirs": DIRS, "walk": WALK_N, "ortho": ORTHO,
            "px_per_m": FH / ORTHO, "anchor": _px(c, (0, 0, 0)),
            "head": _px(c, (0, 0, 1.80)), "tip": {}}
    print("[cop] 脚底锚点 %s  头顶 %s" % (meta["anchor"], meta["head"]))
    frames = [("w%02d" % i, i) for i in range(WALK_N)] + [("idle", -1)]
    if preview:
        frames = [("w04", 4), ("idle", -1)]
    tag = "_preview" if preview else ""
    for pas in ("amb", "key"):
        lights(pas)
        for k in range(DIRS):
            # 朝向：0 = 往画面右边走（+x），2 = 背对镜头（+y），4 = 往左，6 = 朝镜头
            J["root"].rotation_euler = (0.0, 0.0, math.radians(45.0 * k))
            for nm, i in frames:
                if i >= 0:
                    pose_walk(J, 2.0 * math.pi * i / WALK_N)
                else:
                    pose_idle(J)
                bpy.context.view_layer.update()
                if pas == "amb":
                    meta["tip"]["%d_%s" % (k, nm)] = _px(
                        c, J["tip"].matrix_world.translation)
                render("%s%s/%s_d%d_%s" % (OUT, tag, pas, k, nm))
    p = os.path.join(RENDER, OUT + tag, "meta.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("[cop] -> %s" % p)


print("[build_cop] 已载入。main() / main(preview=True)")
