# -*- coding: utf-8 -*-
"""
build_boss_office.py —— 老板结局后半：**6F CEO 办公室的清晨**，桌上一块写着你名字的铭牌

    D:/blender.exe -b --python art/script/headless.py -- bossoffice preview
    D:/blender.exe -b --python art/script/headless.py -- bossoffice
    python art/script/post_boss_end.py

用户令 2026-09-10：

    「A+B 当字幕点到一半后是 ceo 的办公室 并且有一个 ceo 的牌子写玩家的名字」
    「ceo 的办公室切换使用两场景的同时淡入淡出」

## 屋子就是游戏里那一间

`build_f6` 那台机器原样建 `ceo`（木饰面、书柜墙、规划沙盒、大桌背对南窗），
**一件家具都不挪** —— 玩家在 6F 走进过这间屋，结局里看到的必须是同一间。
只改三样：

    窗外        游戏里是 6.5 米外"对面那栋楼"（build_f5.facade，那是 5F 宿舍的做法）。
                这一镜要的是**天亮了**：拆掉对面楼，换成一片清晨的天 + 远处的城市剪影。
                6F 在街面上 20 米，窗朝南对着马路 —— 本来就该看得见天。
    机位        不是全景。一台 30mm 的普通相机站在屋子西北角，斜着看桌子：
                桌面、空椅子、椅子背后的窗，三样叠在一条线上
    铭牌        桌子靠访客那一侧的边上，一块黄铜牌子。**牌子上不烤字** ——
                名字是玩家起的，运行时才知道，Godot 按导出的四个角把字贴上去

## 两张：灯灭 / 灯亮

第五句「06:00，班和往常一样下了。**灯亮起来。**」—— 所以先是只有天光的一屋子冷蓝，
过一会儿顶灯、台灯、落地灯一起亮起来。两张图，Godot 交叉淡入。
"""

import importlib
import json
import math
import os
import random
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402
from mathutils import Euler, Vector             # noqa: E402

import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402
import build_f6 as F6                           # noqa: E402
importlib.reload(F6)

OUT = "boss_end"
W_OUT, H_OUT = 2880, 1800
SAMPLES = 128
## 机位：桌子西北、站着的人略低一点的眼高，斜着往东南看桌子。
##
## **第一版站在西北角 (-4.3, 1.3) 往桌子正中看**：铭牌只有 256 像素宽，
## 而且老 CEO 那台显示器（背面朝访客）正好挡在窗户中间。
## 现在铭牌挪到桌子**东头**、相机往东挪一截：从这儿看过去
##
##     铭牌  -57°      正前方
##     窗     -80°..-38°  铭牌正后面，整片都在
##     显示器 -82°      画面右边缘，只压住窗的最右一小截
##
## 32mm 横向 ±29°，这三样一张图里全装得下；铭牌离相机 2.5 米、投影出来 350 像素宽。
CAM_LOC = (-3.60, 0.90, 1.15)
CAM_AIM = (-2.05, -2.65, 1.06)
CAM_FOCAL = 32.0
## 两张都亮一档：这一镜要看得清桌上那块牌子，不是要"黑"。
EXPOSURE = 0.55
## 灯亮那一张屋里的灯开到原来的几倍。游戏里这间屋是"人刚走、只剩一支顶灯"
## 的暗调子（f6_props.f6_ceo），照原样亮起来跟灯灭那张几乎分不出 ——
## 第五句要的是「灯亮起来」这一下。
LIT_GAIN = 3.2

## 铭牌：桌面**东头**靠访客那一侧（桌子 x 从 -4.25 到 -1.95、y 从 -2.05 到 -1.05，
## 访客在北边 +y）。往相机那边转 20 度、往后仰 14 度 —— 真人放铭牌也不会拿尺子对。
PLATE_AT = (-2.30, -1.19)
PLATE_HW, PLATE_HH = 0.18, 0.042       # 牌面半宽 / 半高（米）
PLATE_TILT, PLATE_TURN = 14.0, 20.0
DESK_TOP = 0.785

## 窗外的天：清晨 06:00，窗朝南。离窗 150 米的一块大板，自发光。
SKY_D = 150.0
SKY_E = 2.2
## 6F 的地板离街面多高（米）。窗外的城市剪影按这个往下摆。
STREET_BELOW = 20.0


# ================================================================ 窗外
def _dawn_mat():
    m = bpy.data.materials.new("mat_boss_dawn")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -STREET_BELOW
    mr.inputs["From Max"].default_value = 90.0
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    # 从下到上：街面的灰雾 -> 地平线那一道暖 -> 蓝 -> 头顶的深蓝
    cr.elements[0].position = 0.0
    cr.elements[0].color = (0.035, 0.040, 0.060, 1.0)
    cr.elements[1].position = 1.0
    cr.elements[1].color = (0.030, 0.050, 0.130, 1.0)
    for pos, col in ((0.17, (0.30, 0.22, 0.20)), (0.205, (1.00, 0.60, 0.34)),
                     (0.26, (0.62, 0.52, 0.56)), (0.40, (0.24, 0.34, 0.62)),
                     (0.70, (0.08, 0.13, 0.30))):
        e = cr.elements.new(pos)
        e.color = (*col, 1.0)
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = SKY_E
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def outside(W, D):
    """拆掉对面那栋楼和窗外那盏路灯，换成天 + 远处的楼。"""
    for o in list(bpy.data.objects):
        if o.name.startswith(("opp_wall", "opp_w")) or o.name == "streetlight":
            bpy.data.objects.remove(o, do_unlink=True)
    g = group("boss_out")
    # 天：离窗 SKY_D 米的一整块竖板，**顶点直接按世界坐标建**、物体原点留在 0 ——
    # 材质按物体坐标的 z 取色，这样 z 就是真的米数（街面 -20 / 地平线 ≈ 眼高）。
    import bmesh
    y_sky = -D / 2.0 - SKY_D
    me = bpy.data.meshes.new("boss_sky")
    bm = bmesh.new()
    vs = [bm.verts.new((-420.0, y_sky, -STREET_BELOW - 5.0)),
          bm.verts.new((420.0, y_sky, -STREET_BELOW - 5.0)),
          bm.verts.new((420.0, y_sky, 95.0)),
          bm.verts.new((-420.0, y_sky, 95.0))]
    bm.faces.new(vs)
    bm.to_mesh(me)
    bm.free()
    sky = bpy.data.objects.new("boss_sky", me)
    g.objects.link(sky)
    sky.data.materials.append(_dawn_mat())
    # 远处的楼：一排暗盒子，楼顶在地平线上下，零星几格窗还亮着
    dark = mat("mat_boss_city", (0.018, 0.022, 0.032), rough=0.9)
    lit = mat("mat_boss_citywin", (0.9, 0.62, 0.34), rough=0.5,
              emit=(1.0, 0.68, 0.38), emit_str=5.0)
    rnd = random.Random(20260910)
    for i in range(46):
        d = rnd.uniform(45.0, 145.0)
        x = rnd.uniform(-95.0, 95.0)
        wx, wy = rnd.uniform(6.0, 16.0), rnd.uniform(6.0, 14.0)
        h = rnd.uniform(8.0, 34.0) * (0.7 + 0.6 * (d / 145.0))
        z0 = -STREET_BELOW
        y = -D / 2.0 - d
        box("city%d" % i, (wx / 2, wy / 2, h / 2), loc=(x, y, z0 + h / 2),
            material=dark, collection=g)
        for k in range(rnd.randint(0, 4)):
            zz = z0 + rnd.uniform(2.0, h - 1.5)
            xx = x + rnd.uniform(-wx / 2 + 0.8, wx / 2 - 0.8)
            box("citywin%d_%d" % (i, k), (0.55, 0.02, 0.40),
                loc=(xx, y + wy / 2 + 0.03, zz), material=lit, collection=g)


def dawn_lights(W, D, gl):
    """天光从窗户进来：一块冷的面光贴在窗外朝屋里打 + 屋里一点点冷的环境光。"""
    area("boss_dawn_win", (0.0, -D / 2.0 - 0.45, 1.65), rot=(90, 0, 0),
         size=(5.4, 1.5), energy=240.0, color=(0.62, 0.72, 1.00), collection=gl)
    area("boss_dawn_sky", (0.0, -D / 2.0 - 1.5, 3.4), rot=(62, 0, 0),
         size=(6.0, 2.0), energy=160.0, color=(0.56, 0.66, 1.00), collection=gl)
    world(color=(0.070, 0.085, 0.130), strength=0.22)


# ================================================================ 铭牌
def nameplate():
    """桌上那块铭牌：一条木底座 + 一块往后仰的黄铜牌面。返回牌面四个角（世界坐标）。"""
    x, y = PLATE_AT
    wood = mat("mat_np_wood", (0.10, 0.055, 0.030), rough=0.45)
    brass = mat("mat_np_brass", (0.66, 0.48, 0.18), rough=0.30, metal=0.92)
    root = bpy.data.objects.new("np_root", None)
    bpy.context.scene.collection.objects.link(root)
    root.location = (x, y, DESK_TOP)
    root.rotation_euler = (0.0, 0.0, math.radians(PLATE_TURN))
    b = box("np_base", (PLATE_HW + 0.012, 0.038, 0.011), loc=(0.0, 0.0, 0.011),
            material=wood, bevel=0.004)
    b.parent = root
    # 牌面：先在原点建（厚 1 厘米、朝 +y），再挂到一个仰角空物体上
    tilt = bpy.data.objects.new("np_tilt", None)
    bpy.context.scene.collection.objects.link(tilt)
    tilt.parent = root
    tilt.location = (0.0, 0.004, 0.022)
    tilt.rotation_euler = (math.radians(PLATE_TILT), 0.0, 0.0)
    p = box("np_plate", (PLATE_HW, 0.005, PLATE_HH), loc=(0.0, 0.0, PLATE_HH),
            material=brass, bevel=0.003)
    p.parent = tilt
    # 黑边：牌面四周一道细框，读得出这是"一块牌子"不是一块铜片
    edge = mat("mat_np_edge", (0.02, 0.018, 0.016), rough=0.4, metal=0.5)
    for nm, sz, lc in (("t", (PLATE_HW, 0.006, 0.004), (0.0, 0.001, 2 * PLATE_HH - 0.004)),
                       ("b", (PLATE_HW, 0.006, 0.004), (0.0, 0.001, 0.004)),
                       ("l", (0.004, 0.006, PLATE_HH), (-PLATE_HW + 0.004, 0.001, PLATE_HH)),
                       ("r", (0.004, 0.006, PLATE_HH), (PLATE_HW - 0.004, 0.001, PLATE_HH))):
        e = box("np_edge_" + nm, sz, loc=lc, material=edge)
        e.parent = tilt
    bpy.context.view_layer.update()
    mw = tilt.matrix_world
    # 牌面**正面**（+y 那一面）的四个角，往里收一点当写字的区域。
    # **从 +y 那边看过去，局部 +x 在看的人的左手边**（面朝南站，东在左）——
    # 第一版按 -x 当左上算，预览里左上角跑到了右上角的右边，字是反的。
    ix, iz = PLATE_HW - 0.014, PLATE_HH - 0.010
    corners = [mw @ Vector((ix, 0.0056, PLATE_HH + iz)),      # 左上
               mw @ Vector((-ix, 0.0056, PLATE_HH + iz)),     # 右上
               mw @ Vector((-ix, 0.0056, PLATE_HH - iz)),     # 右下
               mw @ Vector((ix, 0.0056, PLATE_HH - iz))]      # 左下
    return [tuple(c) for c in corners]


# ================================================================ 灯
def _emissive_mats():
    """屋里所有"自己会亮"的材质（灯片 / 台灯 / 屏幕），记下原值好开关。

    **天和远处的窗不算**（`mat_boss_` 开头的是这个文件自己建的）。
    """
    out = {}
    for m in bpy.data.materials:
        if m.name.startswith(("mat_boss_", "mat_np_")) or not m.use_nodes:
            continue
        b = bsdf_of(m)
        if b is None or "Emission Strength" not in b.inputs:
            continue
        v = b.inputs["Emission Strength"].default_value
        if v > 0.0:
            out[m.name] = v
    return out


_BASE_E = {}


def room_lights(gl, emis, on):
    for o in gl.objects:
        if o.type != "LIGHT" or o.name.startswith("boss_dawn"):
            continue
        # 显示器那盏一直关着：老 CEO 走了，屏幕是黑的
        if "mon" in o.name:
            o.hide_render = True
            continue
        _BASE_E.setdefault(o.name, o.data.energy)
        o.data.energy = _BASE_E[o.name] * LIT_GAIN
        o.hide_render = not on
    for name, v in emis.items():
        b = bsdf_of(bpy.data.materials[name])
        keep = on and "screen" not in name
        b.inputs["Emission Strength"].default_value = v * LIT_GAIN if keep else 0.0


# ================================================================ 出图
def _px(cam, p, w, h):
    from bpy_extras.object_utils import world_to_camera_view
    co = world_to_camera_view(bpy.context.scene, cam, Vector(p))
    return [round(co.x * w, 2), round((1.0 - co.y) * h, 2)]


def main(preview=False):
    F6._install()
    info = F6.B.build_one("ceo")
    W, D, H = info["size"]
    gl = bpy.data.collections["lights"]
    outside(W, D)
    dawn_lights(W, D, gl)
    corners = nameplate()
    w, h = (W_OUT // 4, H_OUT // 4) if preview else (W_OUT, H_OUT)
    sc = setup((w, h), samples=(24 if preview else SAMPLES), engine="CYCLES",
               exposure=EXPOSURE)
    sc.cycles.max_bounces = 5
    sc.cycles.seed = 0
    cam = camera(loc=CAM_LOC, look_at=CAM_AIM, focal=CAM_FOCAL)
    bpy.context.view_layer.update()
    emis = _emissive_mats()
    tag = "_preview" if preview else ""
    meta = {"size": [w, h], "plate": [_px(cam, c, w, h) for c in corners],
            "plate_world": [list(c) for c in corners]}
    print("[boss/office] %.1f x %.1f x %.1f  铭牌四角 %s" % (W, D, H, meta["plate"]))
    for nm, on in (("dim", False), ("lit", True)):
        room_lights(gl, emis, on)
        render("%s%s/office_%s" % (OUT, tag, nm))
    p = os.path.join(RENDER, OUT + tag, "office.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("[boss/office] -> %s" % p)


print("[build_boss_office] 已载入。main() / main(preview=True)")
