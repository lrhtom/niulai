# -*- coding: utf-8 -*-
"""
build_boss_end.py —— 老板结局**门口那一场**：警车停在楼下 / 警戒带 / 警灯打在楼上

    python art/script/gen_boss_tex.py                                    # 先出两张贴图
    D:/blender.exe -b --python art/script/headless.py -- bossend preview # 1/4 尺寸合成预览（看摆位）
    D:/blender.exe -b --python art/script/headless.py -- bossend layout  # 只出 layout.json（不渲）
    D:/blender.exe -b --python art/script/headless.py -- bossend plates  # 四张整图：警灯/车灯打在楼上
    D:/blender.exe -b --python art/script/headless.py -- bossend car     # 警车开进来的逐帧（只渲车）
    D:/blender.exe -b --python art/script/headless.py -- bossend tape    # 警戒带四张（只渲带子）
    D:/blender.exe -b --python art/script/headless.py -- bossend depth   # 遮挡用的深度图
    python art/script/post_boss_end.py                                   # -> 2d/ending/boss/

用户令 2026-09-10：

    「警车停在楼下 并且添加警戒条 + 在黑暗中随机踱步的警察」
    「A+B 当字幕点到一半后是 ceo 的办公室 并且有一个 ceo 的牌子写玩家的名字」
    「这几个我给的指示全部都要」
    「ceo 的办公室切换使用两场景的同时淡入淡出」

这个文件管**门口那一半**（楼 / 车 / 带子 / 光）。警察是 `build_cop.py`，
CEO 办公室是 `build_boss_office.py`。

## 还是主菜单那张图的路子，不是实时 3D

同一个 `build_gate` 场景（断电那一版 `dark`，自爆结局也是从它起的），
机位一个像素都不动 —— 玩家看了一整局的那栋楼，在这儿被警车停到了楼下。
**实时 3D 那条路自爆结局试过、被用户否了**（memory/boom-ending-pipeline），
所以画面仍然全是 Cycles 渲的，Godot 只负责叠。

## 四样东西，四种渲法

    警灯 / 车灯打在楼上    整图渲四张：off / beam / red / blue
                            后期 `X - off` = 那一盏灯单独照出来的光（加法图层）
                            Godot 按警灯的双闪节奏调这两层的亮度 ——
                            **混凝土和玻璃上是真的红蓝在闪**，不是两团渐变贴在屏上
    警车开进来              只渲车（别的全是 holdout，地面是 shadow catcher），
                            每帧只渲车那一小块，带 alpha
    警戒带                  同上，只渲带子 + 桩，四张（同样 off/beam/red/blue）
    深度图                  警察是 2D 精灵，要被系缆桩 / 长椅 / 带子挡住 ——
                            给 Godot 一张「这个像素上最近的遮挡物多远」

### 为什么车和带子要单独渲、不能跟楼一起相减

车是**开进来的**，带子是**后来才拉上的**（第三句「他们先搬走了账本」那一跳）。
烤进整图就没法让它们不在场。而且车灯照到的那片地如果按"相减 + alpha"切，
alpha≈1 的那一块会把后来拉上的警戒带**整条盖掉**（它是一块不透明的"亮地面"）。
所以车身走 holdout（只有车），车灯打在地上的光走加法图层（beam），两件事分开。

## 楼下那片地在画面上**只有最底下 250 像素**

相机在 2.8 米高、离楼 36 米，广场从画框底边（楼前 20.6 米）到楼脚一共只占
六度仰角 —— 成图上是 1554..1800 那一条。车、带子、警察全挤在这一条里，
而且**离镜头远近几乎不改变它们在画面上的高度**（1 米高的带子摆在 -16 还是 -8，
屏幕 y 只差 56 像素）。摆东西的时候按世界坐标想，别按画面想。
"""

import importlib
import json
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402
from mathutils import Euler, Matrix, Vector     # noqa: E402

import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402
import _kit                                     # noqa: E402
importlib.reload(_kit)
from _kit import *                              # noqa: F403,E402
import build_gate as BG                         # noqa: E402
importlib.reload(BG)

OUT = "boss_end"
TEX = os.path.join(RENDER, "boss_end", "tex")
W_FULL, H_FULL = BG.OUT_W, BG.OUT_H

# ================================================================ 警车
## 停车位（世界坐标，米 / 度）。yaw 0 = 车头朝 +X。
##
## **车头斜着拱向路缘 15 度**：警车赶到现场是这么停的，而且车灯因此
## 打进广场里（照亮警戒带和门口），不是顺着马路照空。
## y=-18.90：右前角刚好压在路缘线上（-17.46，路缘 -17.5），左后角 -20.34
## 还在画框底边（-20.6）以里。再往路中间挪，车屁股就出画了。
## x=3.60：车落在画面 68% 宽的地方 —— 字幕是居中的，「点击继续」钉在底边正中，
## 车摆正中的话那行字正好压在车身上。
PARK = (3.60, -18.90, 165.0)
## 从哪儿开进来：右边画外，顺着车道往左。x=15.8 时整车都在画框右边外面。
ENTER = (15.80, -19.60, 180.0)
## 进画时的车速（米/秒）。**匀减速刹停**：v(t) = V0 (1 - t/T)，T = 2L/V0。
V0 = 9.0
FPS = 24
## 刹停之后车身往前一点、再弹回来 —— 这几帧不渲的话车像是撞在墙上停住的。
SETTLE_FRAMES = 12
DIVE_DEG = 0.9                   # 刹车时车头往下沉多少度
## 车身尺寸（跟 build_gate.car 一样的那辆三厢车）
CAR_L, CAR_W = BG.CAR_L, BG.CAR_W

## 警灯（车顶灯排）的光：每一色**一盏聚光 + 一盏小点光**。
##
## 只用点光是不行的（2026-09-10 第一版试拍）：灯排离地 1.6 米、离楼 19 米，
## 平方反比下车边两米那块地拿到的光是楼面的**九十倍** —— 楼面几乎不变色，
## 车周围先烧成一个红圈。真的灯排也不是全向灯，它的 LED 是**横着打**的。
## 所以主光改成聚光，从灯排瞄向楼面（`BAR_AIM`），锥角 90 度罩住整个立面中段；
## 点光只留很小一盏，照车顶和脚边那一圈。
BAR_SPOT_E = 16000.0
BAR_SPOT_ANGLE = 92.0
BAR_PT_E = 380.0
## 聚光瞄哪儿：门厅上方、二三层之间 —— 楼面被照亮的中心
BAR_AIM = (1.5, 0.0, 8.0)
C_RED = (1.00, 0.06, 0.05)
C_BLUE = (0.10, 0.28, 1.00)
## 蓝的亮度感只有红的一半多一点（人眼对蓝不敏感），同功率试拍出来楼面上蓝的那一下
## 明显弱一截。给蓝多 40%，两色扫到楼上才一样认得出。
BLUE_GAIN = 1.4

# ================================================================ 警戒带
## 桩的位置（世界坐标）。**正面那一条压在 y=-15.3**：路缘 -17.5 往里 2.2 米，
## 留一条人行道给站在车边的那个警察；两翼往楼里收到 -4.6（台阶前沿 -3.9）。
##
## 左翼 x=-14、右翼 x=12.4 是**画框能容下的最宽**：-15.3 那一排离相机 20.7 米，
## 画面左右边缘在那个深度是 x=-15.5 / +13.3（build_gate 那条「越近画框越窄」）。
POSTS = {
    "l2": (-14.00, -4.60), "l1": (-14.00, -10.00),
    "f0": (-14.00, -15.30), "f1": (-9.60, -15.30), "f2": (-5.20, -15.30),
    "f3": (-0.80, -15.30), "f4": (3.60, -15.30), "f5": (8.00, -15.30),
    "f6": (12.40, -15.30),
    "r1": (12.40, -10.00), "r2": (12.40, -4.60),
}
RUN = ["l2", "l1", "f0", "f1", "f2", "f3", "f4", "f5", "f6", "r1", "r2"]
TAPE_Z = 0.98                    # 系在桩顶
## 带宽。真警戒带 7.5 厘米，**这里给 10 厘米**：20 米外 7.5 厘米在成图上只有
## 三四个像素，第一版试拍读作一根细绳（2026-09-10 探针截图）。
TAPE_W = 0.10
## 带子自己"亮"多少（自发光，颜色取贴图本身）。反光带在夜里就算只有远处路灯
## 也是亮黄的一条；不给这一档，第一版在断电的广场上是一根**深棕色的绳子**。
## 四张（off/beam/red/blue）都带同样的自发光，相减的时候抵掉，不影响三张光。
TAPE_GLOW = 0.55
TAPE_SAG = 0.022                 # 每米跨度往下垂多少（4.4 米一跨 ≈ 10 厘米）
## 一个贴图单元在带子上多长：带宽 x 图的宽高比（tape.png 388x40）
TAPE_REP = TAPE_W * 388.0 / 40.0

# ================================================================ 其他
PLATE_SAMPLES = 96
CAR_SAMPLES = 48
TAPE_SAMPLES = 64
## 深度图：0..DEPTH_MAX 米压进 0..1（16 位 PNG），后期再压成 8 位。
DEPTH_MAX = 64.0
## 警察能出现的那一条（整图像素行）。深度图只存这一段。
DEPTH_ROWS = (1200, 1800)


# ================================================================ 材质
def _decal_mat(name, path):
    """带 alpha 的一张贴图（车门上的字）。_lib.mat_picture 不管 alpha。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = bsdf_of(m)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(path, check_existing=True)
    tex.interpolation = "Closest"           # 点阵字，NEAREST（同招牌）
    nt.links.new(bsdf.inputs["Base Color"], tex.outputs["Color"])
    nt.links.new(bsdf.inputs["Alpha"], tex.outputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.35
    return m


def _tape_mat():
    name = "mat_boss_tape"
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = bsdf_of(m)
    uv = nt.nodes.new("ShaderNodeTexCoord")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(TEX, "tape.png"),
                                     check_existing=True)
    tex.extension = "REPEAT"
    tex.interpolation = "Closest"
    nt.links.new(tex.inputs["Vector"], uv.outputs["UV"])
    nt.links.new(bsdf.inputs["Base Color"], tex.outputs["Color"])
    for k in ("Emission Color", "Emission"):
        if k in bsdf.inputs:
            nt.links.new(bsdf.inputs[k], tex.outputs["Color"])
            break
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = TAPE_GLOW
    # 塑料带子：有点光泽，警灯一扫会闪一下
    bsdf.inputs["Roughness"].default_value = 0.38
    for k in ("Specular IOR Level", "Specular"):
        if k in bsdf.inputs:
            bsdf.inputs[k].default_value = 0.55
            break
    return m


def mats_police(M):
    M["pc_white"] = mat("mat_pc_white", (0.78, 0.79, 0.80), rough=0.26, spec=0.5)
    M["pc_blue"] = mat("mat_pc_blue", (0.012, 0.075, 0.30), rough=0.30, spec=0.5)
    M["pc_lblue"] = mat("mat_pc_lblue", (0.08, 0.32, 0.72), rough=0.30)
    # 灯罩：平时是有色塑料，red/blue 那两张打开自发光（`_bar_on`）
    M["pc_lens_r"] = mat("mat_pc_lens_r", (0.50, 0.03, 0.03), rough=0.18,
                         emit=C_RED, emit_str=0.0)
    M["pc_lens_b"] = mat("mat_pc_lens_b", (0.03, 0.06, 0.50), rough=0.18,
                         emit=C_BLUE, emit_str=0.0)
    M["pc_decal"] = _decal_mat("mat_pc_decal",
                               os.path.join(TEX, "police_decal.png"))
    M["post_stripe"] = mat_stripe("mat_boss_post", c1=(0.62, 0.44, 0.02),
                                  c2=(0.018, 0.018, 0.020), scale=1.6,
                                  rough=0.5, axis="Z")
    M["post_base"] = mat("mat_boss_post_base", (0.02, 0.02, 0.022), rough=0.9)
    M["tape"] = _tape_mat()
    return M


# ================================================================ 警车
def _child(o, parent):
    o.parent = parent
    return o


def police_car(g, M, gl, pose, pitch=0.0, beams=False):
    """一辆警车，摆在 `pose=(x, y, yaw)`。返回几处关键点的世界坐标。

    车身就是 `build_gate.car` 那辆三厢车的尺寸和做法，换三样东西：
    **白车身 + 蓝腰线（「警察 POLICE」印在上面）+ 车顶一条红蓝灯排**。
    夜里二十米外认警车靠的就是这三样（memory/props-must-be-recognizable）。

    车的局部坐标：+x 车头、+y 左侧、z 向上。所有零件先按局部坐标建，
    挂到 `pc_root`（落位 + 转向）底下；车身那一坨再挂一层 `pc_body`，
    刹车点头就是转它（轮子不跟着转）。
    """
    x, y, yaw = pose
    root = bpy.data.objects.new("pc_root", None)
    g.objects.link(root)
    root.location = (x, y, 0.0)
    root.rotation_euler = (0.0, 0.0, math.radians(yaw))
    body = bpy.data.objects.new("pc_body", None)
    g.objects.link(body)
    body.parent = root
    # 点头的支点：车身中心、轮心高度
    body.location = (0.0, 0.0, 0.45)
    body.rotation_euler = (0.0, math.radians(pitch), 0.0)
    hl, hw = CAR_L / 2.0, CAR_W / 2.0

    def B(name, size, loc, mat, bevel=0.0, rot=(0, 0, 0)):
        o = box(name, size, loc=(loc[0], loc[1], loc[2] - 0.45), rot=rot,
                material=M[mat], collection=g, bevel=bevel)
        return _child(o, body)

    B("pc_body_lo", (hl, hw, 0.29), (0.0, 0.0, 0.71), "pc_white", bevel=0.12)
    # 蓝腰线：两侧各一块，**贴在车身外面 5 毫米**（车身侧面在 y=±0.90）
    for s in (1, -1):
        B("pc_band%d" % s, (hl - 0.14, 0.006, 0.20), (0.0, s * 0.905, 0.60),
          "pc_blue")
        B("pc_pin%d" % s, (hl - 0.16, 0.005, 0.014), (0.0, s * 0.907, 0.835),
          "pc_lblue")
    B("pc_glass", (1.35, hw - 0.03, 0.150), (-0.10, 0.0, 1.180), "car_glass",
      bevel=0.06)
    B("pc_roof", (1.18, hw - 0.07, 0.060), (-0.10, 0.0, 1.390), "pc_white",
      bevel=0.06)
    for s in (1, -1):
        B("pc_pil%d" % s, (0.05, 0.02, 0.150), (-0.10, s * (hw - 0.02), 1.180),
          "pc_white")
    for tag, dx in (("f", hl - 0.04), ("r", -(hl - 0.04))):
        B("pc_bump_" + tag, (0.05, hw - 0.02, 0.10), (dx, 0.0, 0.52), "car_trim")
    for sy in (0.62, -0.62):
        B("pc_head_%d" % int(sy * 100), (0.05, 0.17, 0.07), (hl - 0.03, sy, 0.80),
          "car_head")
        B("pc_tail_%d" % int(sy * 100), (0.04, 0.22, 0.075),
          (-(hl - 0.03), sy + (0.05 if sy > 0 else -0.05), 0.88), "car_tail")
    B("pc_tailbar", (0.03, hw - 0.30, 0.022), (-(hl - 0.02), 0.0, 0.90),
      "car_tail")
    # ---- 车顶灯排：横跨车顶。**红在左（+y）蓝在右** —— 这台相机看到的是车的
    # 左侧（yaw 165 时车的 +y 朝向 -Y，正对镜头），红的那半在前、蓝的在后。
    B("pc_bar", (0.16, 0.64, 0.035), (-0.10, 0.0, 1.485), "alu_dark")
    B("pc_lens_r", (0.14, 0.29, 0.055), (-0.10, 0.32, 1.545), "pc_lens_r",
      bevel=0.02)
    B("pc_lens_b", (0.14, 0.29, 0.055), (-0.10, -0.32, 1.545), "pc_lens_b",
      bevel=0.02)
    B("pc_bar_mid", (0.145, 0.025, 0.056), (-0.10, 0.0, 1.545), "alu")
    # ---- 车门上的字。plane 默认朝 +Z；(90,0,0) 朝 -y、(90,0,180) 朝 +y，
    # 两个朝向贴图的 u 都落在"看的人的右手边"，字不会反。
    for s, rz in ((1, 180.0), (-1, 0.0)):
        o = plane("pc_decal%d" % s, (0.275, 0.19),
                  loc=(0.58, s * 0.913, 0.60 - 0.45), rot=(90, 0, rz),
                  material=M["pc_decal"], collection=g)
        _child(o, body)
    # ---- 轮子（挂 root，不跟车身点头）
    for sx in (1.31, -1.31):
        for sy in (hw - 0.06, -(hw - 0.06)):
            tag = "%d_%d" % (int(sx * 10), int(sy * 10))
            _child(cyl("pc_wheel_" + tag, r=0.32, h=0.22, loc=(sx, sy, 0.32),
                       rot=(90, 0, 0), material=M["car_tyre"], collection=g,
                       verts=16), root)
            _child(cyl("pc_rim_" + tag, r=0.19, h=0.24, loc=(sx, sy, 0.32),
                       rot=(90, 0, 0), material=M["car_trim"], collection=g,
                       verts=12), root)
    # ---- 两束前照灯 + 尾灯往身后铺的那点红（只在 beam 那张开，见 plates()）
    lights = []
    if beams:
        for sy in (0.62, -0.62):
            s = spot("pc_beam_%d" % int(sy * 100), (hl + 0.05, sy, 0.78 - 0.45),
                     rot=(0, -82.0, 0), energy=900.0, color=(1.00, 0.97, 0.90),
                     angle=64.0, blend=0.55, radius=0.10, collection=gl)
            lights.append(_child(s, body))
        s = spot("pc_glow", (-(hl + 0.05), 0.0, 0.72 - 0.45), rot=(0, 82.0, 0),
                 energy=90.0, color=(1.00, 0.16, 0.10), angle=88.0, blend=0.8,
                 radius=0.12, collection=gl)
        lights.append(_child(s, body))
    bpy.context.view_layer.update()
    return _car_pts(body)


def _car_pts(body):
    """车上几处关键点的世界坐标（灯排两盏 / 大灯 / 尾灯）。按 `pc_body` 现在的姿态算。"""
    hl = CAR_L / 2.0
    mw = body.matrix_world
    return {
        "bar_r": tuple(mw @ Vector((-0.10, 0.32, 1.60 - 0.45))),
        "bar_b": tuple(mw @ Vector((-0.10, -0.32, 1.60 - 0.45))),
        "head_l": tuple(mw @ Vector((hl, 0.62, 0.80 - 0.45))),
        "head_r": tuple(mw @ Vector((hl, -0.62, 0.80 - 0.45))),
        "tail_l": tuple(mw @ Vector((-hl, 0.67, 0.88 - 0.45))),
        "tail_r": tuple(mw @ Vector((-hl, -0.67, 0.88 - 0.45))),
    }


def _car_corners(pose, pitch=0.0):
    """整车（含灯排）的 8 个角的世界坐标。算每帧要渲的那块矩形用。"""
    x, y, yaw = pose
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    out = []
    for dx in (-CAR_L / 2.0 - 0.1, CAR_L / 2.0 + 0.1):
        for dy in (-CAR_W / 2.0 - 0.05, CAR_W / 2.0 + 0.05):
            for dz in (0.0, 1.64):
                out.append((x + c * dx - s * dy, y + s * dx + c * dy, dz))
    return out


def bar_lights(gl, pts, which):
    """警灯的光：`which` = "red" / "blue"。返回 [聚光, 点光] 两个物体。"""
    col = C_RED if which == "red" else C_BLUE
    p = pts["bar_r"] if which == "red" else pts["bar_b"]
    k = BLUE_GAIN if which == "blue" else 1.0
    s = spot("pc_bar_%s_s" % which, p, energy=BAR_SPOT_E * k, color=col,
             angle=BAR_SPOT_ANGLE, blend=0.85, radius=0.12, collection=gl)
    aim(s, BAR_AIM)
    q = point("pc_bar_%s_p" % which, p, energy=BAR_PT_E * k, color=col,
              radius=0.12, collection=gl)
    return [s, q]


def _bar_emit(M, which):
    """灯罩的自发光：只开点名那一色。"""
    for k, key in (("red", "pc_lens_r"), ("blue", "pc_lens_b")):
        b = bsdf_of(M[key])
        if b is not None and "Emission Strength" in b.inputs:
            b.inputs["Emission Strength"].default_value = 40.0 if which == k else 0.0


# ================================================================ 警戒带
def _post(g, M, name, xy):
    x, y = xy
    cyl(name + "_base", r=0.17, h=0.05, loc=(x, y, 0.025),
        material=M["post_base"], collection=g, verts=18)
    cyl(name + "_pole", r=0.030, h=0.96, loc=(x, y, 0.53),
        material=M["post_stripe"], collection=g, verts=12)
    sphere(name + "_cap", r=0.036, loc=(x, y, 1.02), material=M["post_base"],
           collection=g, segments=10, rings=6)


def tape(g, M):
    """桩 + 带子。带子是**一整条网格**：每跨按悬链线往下垂一点、再拧一点，
    UV 顺着带长一路铺下去（`TAPE_REP` 一个单元），字就一直接得上。

    **拧那一下不是装饰**：带子是一条平的塑料，完全不拧的话每跨都是同一个
    宽度，读作一根铁丝；拧起来宽窄交替，才读作"一条带子"。
    """
    import bmesh
    for k in RUN:
        _post(g, M, "tp_" + k, POSTS[k])
    me = bpy.data.meshes.new("tp_tape")
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    s_acc = 0.0
    N = 28
    for i in range(len(RUN) - 1):
        a = Vector((*POSTS[RUN[i]], TAPE_Z))
        b = Vector((*POSTS[RUN[i + 1]], TAPE_Z))
        L = (b - a).length
        d = (b - a).normalized()
        sag = TAPE_SAG * L
        # 每跨拧的方向交替，幅度随跨长
        tw = math.radians(18.0 + 6.0 * (i % 3)) * (1 if i % 2 == 0 else -1)
        prev = None
        for j in range(N + 1):
            t = j / float(N)
            p = a.lerp(b, t) - Vector((0, 0, sag * 4.0 * t * (1.0 - t)))
            ang = tw * math.sin(math.pi * t)
            up = Vector((0, 0, 1))
            side = d.cross(up).normalized()
            cross = up * math.cos(ang) + side * math.sin(ang)
            v0 = bm.verts.new(p + cross * (TAPE_W / 2.0))
            v1 = bm.verts.new(p - cross * (TAPE_W / 2.0))
            s = s_acc + L * t
            if prev is not None:
                f = bm.faces.new((prev[0], prev[1], v1, v0))
                for lp, uvv in zip(f.loops, ((prev[2], 1.0), (prev[2], 0.0),
                                             (s / TAPE_REP, 0.0),
                                             (s / TAPE_REP, 1.0))):
                    lp[uvl].uv = uvv
            prev = (v0, v1, s / TAPE_REP)
        s_acc += L
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("tp_tape", me)
    g.objects.link(o)
    o.data.materials.append(M["tape"])
    return o


def _is_tape(o):
    return o.name.startswith("tp_")


def _is_car(o):
    return o.name.startswith("pc_")


GROUND = ("plaza", "road", "far", "kerb")
GROUND_PRE = ("lane", "manhole", "grate", "puddle")


def _is_ground(o):
    return o.name in GROUND or o.name.startswith(GROUND_PRE)


# ================================================================ 场景
def scene(preview=False, samples=PLATE_SAMPLES, car_pose=PARK, with_car=True,
          with_tape=False, beams=False, pitch=0.0):
    """断电那栋楼 + （可选）停好的警车 + （可选）警戒带。返回 (cam, M, g, gl, pts)。"""
    w, h = ((W_FULL // BG.PREVIEW_DIV, H_FULL // BG.PREVIEW_DIV) if preview
            else (W_FULL, H_FULL))
    g, gl = BG.build("dark")
    M = BG.M_CAR_CACHE[0]
    mats_police(M)
    pts = None
    if with_car:
        pts = police_car(g, M, gl, car_pose, pitch=pitch, beams=beams)
    if with_tape:
        tape(g, M)
    sc = setup((w, h), samples=(BG.PREVIEW_SAMPLES if preview else samples),
               engine="CYCLES", exposure=BG.EXPOSURE)
    sc.cycles.max_bounces = 6
    sc.cycles.seed = 0
    # **同一个 Blender 会话里连跑几样**（tape 之后跑 depth）时，上一样设的
    # border 裁切会一直留在场景设置上 —— reset() 只清物体不清渲染设置。
    # 第一版 depth 就这么被裁成了带子那一条（87 行），一声不响。
    sc.render.use_border = False
    sc.render.use_crop_to_border = False
    sc.render.use_persistent_data = False
    _lib._set(sc.cycles, "use_animated_seed", False)
    cam = camera(loc=BG.CAM_LOC, look_at=BG.CAM_AIM, focal=BG.CAM_FOCAL)
    bpy.context.view_layer.update()
    return cam, M, g, gl, pts


def _px(cam, p, w=W_FULL, h=H_FULL):
    return BG._project(cam, p, w, h)


def _rect_of(cam, pts, pad, w=W_FULL, h=H_FULL):
    """一组世界点在画面上的像素矩形（夹在画框里）；镜头背后的点扔掉。"""
    from bpy_extras.object_utils import world_to_camera_view
    xs, ys = [], []
    for p in pts:
        co = world_to_camera_view(bpy.context.scene, cam, Vector(p))
        if co.z <= 0.0:
            continue
        xs.append(co.x * w)
        ys.append((1.0 - co.y) * h)
    if not xs:
        return None
    x0 = max(0, int(math.floor(min(xs) - pad)))
    y0 = max(0, int(math.floor(min(ys) - pad)))
    x1 = min(w, int(math.ceil(max(xs) + pad)))
    y1 = min(h, int(math.ceil(max(ys) + pad)))
    if x1 <= x0 or y1 <= y0:
        return None
    return [x0, y0, x1 - x0, y1 - y0]


def _border(sc, rect, w=W_FULL, h=H_FULL):
    x, y, rw, rh = rect
    sc.render.use_border = True
    sc.render.use_crop_to_border = True
    sc.render.border_min_x = x / float(w)
    sc.render.border_max_x = (x + rw) / float(w)
    sc.render.border_min_y = 1.0 - (y + rh) / float(h)
    sc.render.border_max_y = 1.0 - y / float(h)


def _isolate(keep, catch=True):
    """只留 `keep(o)` 为真的那些看得见；地面变 shadow catcher，其余全 holdout。

    **holdout 不是隐藏**：它对相机透明，但照样挡光、照样被照 —— 车的影子
    落在地上、楼门厅的光照在车身上，这些都还在。
    """
    for o in bpy.context.scene.objects:
        if o.type not in ("MESH", "CURVE", "FONT"):
            continue
        if keep(o):
            o.is_holdout = False
            o.is_shadow_catcher = False
        elif catch and _is_ground(o):
            o.is_holdout = False
            o.is_shadow_catcher = True
        else:
            o.is_holdout = True


# ================================================================ 路线
def _bez(p0, p1, p2, p3, t):
    u = 1.0 - t
    return (p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t)
            + p3 * (t * t * t))


def path():
    """开进来那条路：三次贝塞尔，从 ENTER 顺着车道往左，最后一段拐向路缘停在 PARK。

    返回 [(x, y, yaw, pitch), ...] 一帧一个 —— **按匀减速刹停采样**，
    不是按参数 t 均匀采（那样车会匀速撞停）。
    """
    ex, ey, eyaw = ENTER
    px_, py_, pyaw = PARK
    p0 = Vector((ex, ey))
    p3 = Vector((px_, py_))
    h0 = Vector((math.cos(math.radians(eyaw)), math.sin(math.radians(eyaw))))
    h3 = Vector((math.cos(math.radians(pyaw)), math.sin(math.radians(pyaw))))
    L0 = (p3 - p0).length
    p1 = p0 + h0 * (L0 * 0.45)
    p2 = p3 - h3 * (L0 * 0.28)
    # 弧长表
    ts = [i / 400.0 for i in range(401)]
    pts = [_bez(p0, p1, p2, p3, t) for t in ts]
    arc = [0.0]
    for i in range(1, len(pts)):
        arc.append(arc[-1] + (pts[i] - pts[i - 1]).length)
    L = arc[-1]
    T = 2.0 * L / V0
    n = int(math.ceil(T * FPS))
    out = []

    def at_s(s):
        for i in range(1, len(arc)):
            if arc[i] >= s:
                k = (s - arc[i - 1]) / max(1e-9, arc[i] - arc[i - 1])
                t = ts[i - 1] + (ts[i] - ts[i - 1]) * k
                p = _bez(p0, p1, p2, p3, t)
                q = _bez(p0, p1, p2, p3, min(1.0, t + 0.002))
                r = _bez(p0, p1, p2, p3, max(0.0, t - 0.002))
                d = q - r
                return p, math.degrees(math.atan2(d.y, d.x))
        return p3, pyaw

    for i in range(n + 1):
        t = min(T, i / float(FPS))
        s = V0 * t - V0 * t * t / (2.0 * T)
        p, yaw = at_s(min(L, s))
        # 刹车点头：头 0.3 秒压下去，一直压到停
        pitch = DIVE_DEG * min(1.0, t / 0.3)
        out.append((p.x, p.y, yaw, pitch))
    # 停住之后回弹：衰减的余弦
    for k in range(1, SETTLE_FRAMES + 1):
        t = k / float(FPS)
        pitch = DIVE_DEG * math.exp(-t / 0.16) * math.cos(2.0 * math.pi * t / 0.42)
        out.append((px_, py_, pyaw, pitch if k < SETTLE_FRAMES else 0.0))
    print("[boss/car] 路线 %.1f 米  刹停 %.2f 秒  %d 帧 + 回弹 %d 帧"
          % (L, T, n + 1, SETTLE_FRAMES))
    return out


# ================================================================ 相机矩阵
def cam_export(cam, w=W_FULL, h=H_FULL):
    """Godot 那边要把**世界坐标**（警察站在广场哪儿）投影到像素上。

    给的是针孔模型：`pc = R (p - C)`，`u = cx + f * pc.x / -pc.z`，
    `v = cy - f * pc.y / -pc.z`（像素，左上原点）。R 是世界 -> 相机的旋转。
    出之前拿 `world_to_camera_view` 对几个点核一遍，差超过半个像素就报。
    """
    from bpy_extras.object_utils import world_to_camera_view
    cd = cam.data
    f = cd.lens / cd.sensor_width * w      # 横向适配（16:10 横图）
    R = cam.matrix_world.to_3x3().transposed()
    C = cam.matrix_world.translation
    out = {"f": f, "cx": w / 2.0, "cy": h / 2.0,
           "C": [C.x, C.y, C.z],
           "R": [[R[r][c] for c in range(3)] for r in range(3)]}
    worst = 0.0
    for p in ((0, 0, 0), (-10, -12, 0), (8, -16, 1.8), (-14, -4.6, 0.98),
              PARK[:2] + (1.5,)):
        pc = R @ (Vector(p) - C)
        u = out["cx"] + f * pc.x / -pc.z
        v = out["cy"] - f * pc.y / -pc.z
        co = world_to_camera_view(bpy.context.scene, cam, Vector(p))
        du = abs(u - co.x * w)
        dv = abs(v - (1.0 - co.y) * h)
        worst = max(worst, du, dv)
    print("[boss] 相机矩阵核对：最大偏差 %.3f 像素" % worst)
    assert worst < 0.5, "相机矩阵跟 Blender 的投影对不上"
    return out


# ================================================================ 出图：四张整图
def plates(preview=False):
    """楼 + 停好的车，四张：off / beam / red / blue。

    **四张必须在同一次会话里渲**（同场景、同采样、同种子），后期拿后三张减第一张。
    差出来的只有"那一盏灯带来的光"，不会把噪点的差也当成光。
    """
    cam, M, g, gl, pts = scene(preview=preview, beams=True)
    beams = [o for o in gl.objects if o.name.startswith(("pc_beam", "pc_glow"))]
    red = bar_lights(gl, pts, "red")
    blue = bar_lights(gl, pts, "blue")
    tag = "_preview" if preview else ""
    for nm, on_beam, on_red, on_blue in (("off", False, False, False),
                                         ("beam", True, False, False),
                                         ("red", False, True, False),
                                         ("blue", False, False, True)):
        for o in beams:
            o.hide_render = not on_beam
        for o in red:
            o.hide_render = not on_red
        for o in blue:
            o.hide_render = not on_blue
        _bar_emit(M, "red" if on_red else ("blue" if on_blue else ""))
        render("%s%s/raid_%s" % (OUT, tag, nm))


# ================================================================ 出图：车
def car_frames(preview=False, only=None):
    """警车开进来 + 刹停 + 回弹，一帧一张，**只渲车**（带 alpha）。

    每帧只渲车那一块（border + crop）：整图 2 分多钟一帧，这样十几秒。
    整车都在画框外的那几帧直接跳过，但**帧号照算** —— Godot 按帧号 / FPS 排时间。
    """
    frames = path()
    w, h = ((W_FULL // BG.PREVIEW_DIV, H_FULL // BG.PREVIEW_DIV) if preview
            else (W_FULL, H_FULL))
    cam, M, g, gl, _ = scene(preview=preview, samples=CAR_SAMPLES,
                             with_car=False)
    sc = bpy.context.scene
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    meta = {"fps": FPS, "size": [w, h], "frames": [], "park": list(PARK)}
    out_dir = os.path.join(RENDER, OUT + ("_preview" if preview else ""), "car")
    os.makedirs(out_dir, exist_ok=True)
    # **车只建一次，每帧只挪它**，外加 persistent data：楼那一大堆几何和贴图
    # 留在 Cycles 里不重新同步。第一版每帧删了重建，1/4 尺寸都要 35 秒一帧 ——
    # 时间全花在同步整栋楼上，车那一小块本身几秒就渲完了。
    police_car(g, M, gl, frames[0][:3], pitch=frames[0][3])
    root = bpy.data.objects["pc_root"]
    body = bpy.data.objects["pc_body"]
    _isolate(_is_car)
    sc.render.use_persistent_data = True
    for i, (x, y, yaw, pitch) in enumerate(frames):
        rect = _rect_of(cam, _car_corners((x, y, yaw)), pad=34, w=w, h=h)
        if rect is None or rect[0] >= w - 2 or rect[0] + rect[2] <= 2:
            continue
        # 整车在画框外：矩形被夹成一条缝
        if rect[2] < 6:
            continue
        root.location = (x, y, 0.0)
        root.rotation_euler = (0.0, 0.0, math.radians(yaw))
        body.rotation_euler = (0.0, math.radians(pitch), 0.0)
        bpy.context.view_layer.update()
        pts = _car_pts(body)
        _border(sc, rect, w, h)
        rec = {"i": i, "rect": rect, "pose": [x, y, yaw, pitch],
               "bar_r": _px(cam, pts["bar_r"], w, h),
               "bar_b": _px(cam, pts["bar_b"], w, h),
               "file": "f%03d.png" % i}
        meta["frames"].append(rec)
        if only is None or i in only:
            render("%s%s/car/f%03d" % (OUT, "_preview" if preview else "", i))
    sc.render.use_persistent_data = False
    meta["last"] = len(frames) - 1
    with open(os.path.join(out_dir, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("[boss/car] %d 帧进画（共 %d 帧）-> %s"
          % (len(meta["frames"]), len(frames), out_dir))


def _drop_car():
    for o in list(bpy.context.scene.objects):
        if _is_car(o):
            bpy.data.objects.remove(o, do_unlink=True)


# ================================================================ 出图：警戒带
def tape_layers(preview=False):
    """带子 + 桩，四张（同 plates 那四种光），**只渲带子**。

    车在场、但是 holdout：它挡车灯的光、也挡住带子在它身后的那一截
    （那一截在 Godot 里本来就被车那一层盖着）。
    """
    w, h = ((W_FULL // BG.PREVIEW_DIV, H_FULL // BG.PREVIEW_DIV) if preview
            else (W_FULL, H_FULL))
    cam, M, g, gl, pts = scene(preview=preview, samples=TAPE_SAMPLES,
                               with_tape=True, beams=True)
    sc = bpy.context.scene
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    _isolate(_is_tape)
    corners = []
    for k in RUN:
        x, y = POSTS[k]
        for dz in (0.0, 1.10):
            corners += [(x - 0.2, y - 0.2, dz), (x + 0.2, y + 0.2, dz)]
    rect = _rect_of(cam, corners, pad=12, w=w, h=h)
    _border(sc, rect, w, h)
    beams = [o for o in gl.objects if o.name.startswith(("pc_beam", "pc_glow"))]
    red = bar_lights(gl, pts, "red")
    blue = bar_lights(gl, pts, "blue")
    tag = "_preview" if preview else ""
    for nm, on_beam, on_red, on_blue in (("off", False, False, False),
                                         ("beam", True, False, False),
                                         ("red", False, True, False),
                                         ("blue", False, False, True)):
        for o in beams:
            o.hide_render = not on_beam
        for o in red:
            o.hide_render = not on_red
        for o in blue:
            o.hide_render = not on_blue
        render("%s%s/tape_%s" % (OUT, tag, nm))
    with open(os.path.join(RENDER, OUT + tag, "tape_rect.json"), "w",
              encoding="utf-8") as f:
        json.dump({"rect": rect, "size": [w, h]}, f)
    print("[boss/tape] 矩形 %s" % rect)


# ================================================================ 出图：深度
def _depth_mat():
    m = bpy.data.materials.new("mat_boss_depth")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    cd = nt.nodes.new("ShaderNodeCameraData")
    dv = nt.nodes.new("ShaderNodeMath")
    dv.operation = "DIVIDE"
    dv.inputs[1].default_value = DEPTH_MAX
    nt.links.new(cd.outputs["View Distance"], dv.inputs[0])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(dv.outputs[0], em.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def _occluder(o):
    """挡得住警察的东西：落在广场那一片、高过地面、又不是地面本身。

    **按包围盒挑，不按名字挑**：系缆桩 / 长椅 / 旗杆 / 路灯杆 / 盆栽 / 垃圾桶
    名字五花八门（盆栽还是导进来的模型，子物体叫什么由 glTF 定）。
    """
    if o.type != "MESH" or _is_ground(o) or _is_car(o) or _is_tape(o):
        return False
    bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
    x0, x1 = min(v.x for v in bb), max(v.x for v in bb)
    y0, y1 = min(v.y for v in bb), max(v.y for v in bb)
    z1 = max(v.z for v in bb)
    if x1 - x0 > 20.0 or y1 - y0 > 20.0:
        return False
    return y0 < -4.0 and y1 > -17.6 and z1 > 0.12


def depth(preview=False):
    """两张：`depth_occ`（广场上的固定遮挡物）/ `depth_tape`（带子和桩）。

    材质覆盖成「自发光 = 离相机多远 / 64」，1 采样、像素滤镜压到最小 ——
    **边缘不能抗锯齿**：抗出来的半个像素是"近物和背景的平均"，
    会把一根系缆桩的轮廓变成一圈"半远不近"的假遮挡。
    16 位 PNG + Standard 视图变换，后期按 sRGB 反解回线性再乘 64。
    """
    w, h = ((W_FULL // BG.PREVIEW_DIV, H_FULL // BG.PREVIEW_DIV) if preview
            else (W_FULL, H_FULL))
    cam, M, g, gl, _ = scene(preview=preview, samples=1, with_car=False,
                             with_tape=True)
    sc = bpy.context.scene
    sc.cycles.samples = 1
    sc.cycles.use_denoising = False
    _lib._set(sc.cycles, "use_adaptive_sampling", False)
    sc.cycles.filter_width = 0.01
    sc.render.film_transparent = False
    sc.render.image_settings.color_depth = "16"
    vs = sc.view_settings
    vs.view_transform = "Standard"
    _lib._set(vs, "look", "None")
    vs.exposure = 0.0
    vs.gamma = 1.0
    world(color=(0.0, 0.0, 0.0), strength=0.0)
    sc.view_layers[0].material_override = _depth_mat()
    tag = "_preview" if preview else ""
    for nm, pick in (("occ", _occluder), ("tape", _is_tape)):
        n = 0
        for o in sc.objects:
            if o.type != "MESH":
                continue
            show = pick(o)
            o.hide_render = not show
            n += int(show)
        print("[boss/depth] %s：%d 件" % (nm, n))
        render("%s%s/depth_%s" % (OUT, tag, nm))


# ================================================================ layout
## 警察在哪一片走（世界坐标 x0, x1, y0, y1）。
##
##   front    警戒带里、系缆桩那排前面：带子正面 -15.3 往里让 1.9 米、两翼往里让 1.4 米
##   back     台阶前那一条（台阶前沿 -3.9 再让 0.9）
##   outside  带子外、路缘里的那条人行道：站在车边的那一个
ZONES = {
    # 警戒带里分前后两片：前片在系缆桩那排（y=-8）**前面**，离镜头 22~27 米，
    # 人在画面上有一百五六十像素高；后片是台阶前那一条。
    # 第一版只有一整片 -13.6..-4.8，随机走了一会儿三个人全挤到了台阶前 ——
    # 离镜头 31 米、一百二十像素，站在门厅的亮光前面几乎看不出是警察。
    # 前片再劈成左右两半、一人一半：随机走的话两个人迟早凑到一块儿去
    "front_l": [-12.6, -1.0, -13.4, -8.7],
    "front_r": [-1.0, 11.0, -13.4, -8.7],
    "back": [-9.0, 9.0, -7.3, -4.8],
    "outside": [-2.0, 10.5, -17.0, -16.0],
}
## 走路要绕开的东西（x, y, 半径）。系缆桩那一排 + 两条长椅 + 旗杆 + 盆栽 +
## 垃圾桶 + 路灯杆 + 警戒桩。**长椅按两颗圆算**，一条 1.9 米长的椅子一颗圆罩不住。
def obstacles():
    obs = []
    for i in range(9):
        obs.append([-16.0 + i * 2.75, -8.0, 0.35])
    for x, y in ((-11.0, -10.6), (-4.6, -11.4)):
        obs += [[x - 0.5, y, 0.62], [x + 0.5, y, 0.62]]
    for x in (-13.5, -10.5, -7.5):
        obs.append([x, -14.0, 0.50])
    obs += [[-10.4, -4.4, 0.55], [7.6, -4.6, 0.70], [11.5, -14.5, 0.35],
            [-16.0, -12.5, 0.35]]
    for k in RUN:
        obs.append([POSTS[k][0], POSTS[k][1], 0.35])
    return obs


def layout(preview=False):
    """不渲，只出 layout.json：相机矩阵 / 停车位 / 警灯位置 / 警察的活动区。"""
    w, h = ((W_FULL // BG.PREVIEW_DIV, H_FULL // BG.PREVIEW_DIV) if preview
            else (W_FULL, H_FULL))
    cam, M, g, gl, pts = scene(preview=preview)
    out = {"size": [w, h], "cam": cam_export(cam, w, h), "park": list(PARK),
           "bar": {"red": list(pts["bar_r"]), "blue": list(pts["bar_b"]),
                   "red_px": _px(cam, pts["bar_r"], w, h),
                   "blue_px": _px(cam, pts["bar_b"], w, h)},
           "zones": ZONES, "obstacles": obstacles(),
           "posts": dict((k, list(v)) for k, v in POSTS.items()),
           "depth_rows": list(DEPTH_ROWS), "depth_max": DEPTH_MAX,
           "fps": FPS}
    # 车门：四个警察都从车的**右侧**下（局部 -y = 背对镜头、朝广场那边），
    # 一前一后两扇门。于是他们是**从车身后面走出来的** —— 车那一层盖在
    # 警察上面，刚下车的时候本来就该被车挡着。
    x, y, yaw = PARK
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    doors = []
    for lx in (0.55, -0.60):
        ly = -(CAR_W / 2.0 + 0.45)
        doors.append([x + c * lx - s * ly, y + s * lx + c * ly])
    out["doors"] = doors
    tag = "_preview" if preview else ""
    p = os.path.join(RENDER, OUT + tag, "layout.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[boss] layout -> %s" % p)
    print("[boss] 停车位 %s  警灯 红 %s 蓝 %s" % (PARK, out["bar"]["red_px"],
                                             out["bar"]["blue_px"]))
    for k in ("f0", "f3", "f6", "l2", "r2"):
        xy = POSTS[k]
        print("[boss] 桩 %s %s -> 像素 %s" % (k, xy, _px(cam, (xy[0], xy[1], TAPE_Z), w, h)))
    return out


# ================================================================ 预览
def preview():
    """1/4 尺寸、低采样，**车 + 带子 + 红蓝灯全开**的一张合成图 —— 只看摆位。"""
    cam, M, g, gl, pts = scene(preview=True, with_tape=True, beams=True)
    bar_lights(gl, pts, "red")
    bar_lights(gl, pts, "blue")
    _bar_emit(M, "red")
    render("%s_preview/composite" % OUT)


PARTS = ("layout", "plates", "car", "tape", "depth")


def main(parts, preview_only=False, only=None):
    """`parts` 空 + preview = 只出一张合成预览；否则按点名的逐个出。"""
    if not parts:
        if preview_only:
            preview()
            return
        parts = PARTS
    for p in parts:
        if p == "layout":
            layout(preview=preview_only)
        elif p == "plates":
            plates(preview=preview_only)
        elif p == "car":
            car_frames(preview=preview_only, only=only)
        elif p == "tape":
            tape_layers(preview=preview_only)
        elif p == "depth":
            depth(preview=preview_only)


print("[build_boss_end] 已载入。main(['plates','car','tape','depth','layout'])")
