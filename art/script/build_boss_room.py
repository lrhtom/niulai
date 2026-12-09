# -*- coding: utf-8 -*-
"""
build_boss_room.py —— agent 牛来 boss 战的两种屋：**扭曲的代码空间**

    python art/script/gen_codespace_tex.py                        # 先出字块贴图
    D:/blender.exe -b --python art/script/headless.py -- boss              # 值班室 + 72 间屋
    D:/blender.exe -b --python art/script/headless.py -- boss preview      # 小图试构图
    D:/blender.exe -b --python art/script/headless.py -- boss office       # 只渲值班室
    D:/blender.exe -b --python art/script/headless.py -- boss rooms        # 只渲 120 间屋
    D:/blender.exe -b --python art/script/headless.py -- boss rooms 3 5    # 只渲第 3、5 号人格那 20 间
    D:/blender.exe -b --python art/script/headless.py -- boss rooms new    # 只渲还没渲过的（加间数之后补图用）
    D:/blender.exe -b --python art/script/headless.py -- boss variant 3 7  # 只渲第 3 号人格的第 7 间
    D:/blender.exe -b --python art/script/headless.py -- boss sheet        # 72 间各一张小图（看有没有撞样）
    python art/script/post_boss.py                                # 搬进 2d/boss/

    -> art/render/boss/office.png              2560x1600 值班室（两扇门 + 中间一条空走廊）
    -> art/render/boss/rooms/p<k>_<vv>.png     1280x720  第 k 号人格的第 vv 间（k 1..6，vv 01..20）

用户令 2026-09-11：「保安室是扭曲的代码空间 并且有 2 个门和中间一个空走廊」「场景使用 blender3d 渲染」。

## 这一屋不是房间，是一条数据大厅

四面没有墙，只有**一块一块悬着的字块板**（`gen_codespace_tex.py` 出的伪字形贴图，自发光）排成
两道"墙"、一片地、一层顶。**扭曲**落在三处：
  · 每块板的位置 / 朝向按种子随机抖（`JIT_*`），越远抖得越狠 —— 近处还像个走廊，远处散成碎片
  · 板子沿进深**一路歪下去**（`LEAN`），整条大厅像被拧过
  · 越远的板越暗（`_emit_by_depth`），尽头黑掉 —— 空间没有边界
两扇门是**门洞**：边缘发琥珀光的框，里面一条往里收的黑通道。走廊是正中一条**没有门**的方管，
尽头一块人格色的光板 —— agent 就在那头。

## 72 间屋（用户令 2026-09-11「渲染40张房间图片」「如果不够就渲染更多」）

地图是每一局随机生成的（`code/boss/boss_world.gd`），一个人格 10 到 12 间，
5 点六张图融合 = 全部房间的总和，最多 72 间 —— 40 张不够，所以**一间屋一张图，渲满 72 张**：
第 k 号人格的第 i 间屋永远用 `p<k>_<i>.png`，融合之后 72 间也一张不重样。

每一间的**结构是自己掷骰子掷出来的**（种子 = 人格号 x 间号，重渲结果不变）：
五种屋型（盒子 / 隧道 / 大厅 / 虚空 / 堆栈）、长宽高、板的大小和排数、乱度、有没有顶、
地板是整片还是缺块还是一座座浮岛、立柱几根、碎板几块、机位偏多少、焦距多少，全随机。
**颜色跟人格走**（`p1..p6` 那组点色），一眼看得出是几号人格的地盘。

## 脚本会打印热区矩形

值班室里两扇门和走廊口在 2560x1600 上的像素矩形（`_lib.rect_px`），
`code/boss/boss_office.gd` 的 `DOOR_L / DOOR_R / CORR_*` 直接抄。**别用眼睛在截图上量。**
"""

import importlib
import math
import os
import random
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402
import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402

TEX = os.path.join(RENDER, "boss", "_tex")
OUT = "boss"

## 六个人格的点色，**跟 code/boss/boss_world.gd 的 PERSONA[].hue 同一组数**
HUES = {
    1: (0.910, 0.659, 0.361), 2: (0.40, 0.70, 1.00), 3: (0.816, 0.376, 0.290),
    4: (0.72, 0.52, 0.95), 5: (0.95, 0.85, 0.35), 6: (0.95, 0.45, 0.62),
}
INK = (0.502, 0.941, 0.847)
AMBER = (0.910, 0.659, 0.361)

# ---------------------------------------------------------------- 值班室尺寸（米）
HALL_HW = 5.2          # 两道板墙离中线多远
HALL_LEN = 34.0        # 往里多深
HALL_H = 3.6
PANEL_W, PANEL_H = 1.0, 2.4
CAM = dict(loc=(0.0, -3.2, 1.55), look=(0.0, 6.0, 1.30), focal=20.0)
## 门洞：x 偏移、y、宽、高、通道多深
## **x / y 是按投影反推的**：20 mm 镜头在 y=1.6（离机 4.8 m）横向只看得到 ±4.3 m，
## 第一版 x=3.55 / y=1.25 把左门裁出了画面（DOOR_L x=-28）。现在两扇门落在 176..636 / 1924..2384。
DOOR_X, DOOR_Y, DOOR_W, DOOR_H, DOOR_DEPTH = 2.95, 1.60, 1.55, 2.55, 7.0
## 走廊口：y、宽、高、多深
CORR_Y, CORR_W, CORR_H, CORR_DEPTH = 3.0, 2.7, 2.9, 26.0
## 抖动：近处 / 远处（按进深线性插）
JIT_NEAR, JIT_FAR = 0.06, 0.55
ROT_NEAR, ROT_FAR = 3.0, 28.0
LEAN = 9.0             # 整条大厅往一边歪多少度（到尽头）


## **value 必须是 1.0**：`mat_picture` 的 value 是乘在贴图颜色上的，而自发光颜色接的也是乘过的那一路 ——
## 第一版给 0.10，等于把自发光也压到十分之一，整条大厅黑成一片（预览里板子几乎看不见）。亮度只用 emit 调。
def _pic(name, key, k, emit, value=1.0):
    return mat_picture(name, os.path.join(TEX, "panel_%s_%d.png" % (key, k)), rough=0.5,
                       value=value, emit=emit)


def _floor_mat(name, key, emit, value=1.0):
    return mat_picture(name, os.path.join(TEX, "floor_%s.png" % key), rough=0.35,
                       value=value, emit=emit)


## 贴图最亮的格子约 0.94，乘 emit 就是它的发光强度。近处 1.8 刚好让 bloom 晕一圈、远处 0.12 沉进黑里
def _emit_by_depth(y, y0, y1, near=1.8, far=0.12):
    k = max(0.0, min(1.0, (y - y0) / float(y1 - y0)))
    return near * (1.0 - k) ** 1.6 + far * k


class Panels:
    """按进深分档建材质，同一档共用一个（材质太多 EEVEE 编译慢）。

    `variants` = 每种颜色从几张板贴图里挑。值班室用 3（重渲时摆法不变），72 间屋用 6。
    """

    def __init__(self, g, key, rng, y0, y1, near=1.8, far=0.12, variants=3):
        self.g, self.key, self.rng, self.y0, self.y1 = g, key, rng, y0, y1
        self.near, self.far = near, far
        self.variants = variants
        self.n = 0

    def mat(self, key, y, amber=False):
        band = int(max(0.0, min(1.0, (y - self.y0) / float(self.y1 - self.y0))) * 6.0)
        k = self.rng.randrange(self.variants)
        emit = _emit_by_depth(y, self.y0, self.y1, self.near, self.far)
        kk = "amber" if amber else key
        return _pic("cs_%s_%d_%d" % (kk, band, k), kk, k, emit)

    def put(self, loc, rot, key=None, amber=False, size=(PANEL_W / 2.0, PANEL_H / 2.0), jit=1.0):
        x, y, z = loc
        d = max(0.0, min(1.0, (y - self.y0) / float(self.y1 - self.y0)))
        j = (JIT_NEAR + (JIT_FAR - JIT_NEAR) * d) * jit
        r = (ROT_NEAR + (ROT_FAR - ROT_NEAR) * d) * jit
        rng = self.rng
        loc2 = (x + rng.uniform(-j, j), y + rng.uniform(-j, j) * 0.6, z + rng.uniform(-j, j) * 0.5)
        rot2 = tuple(rot[i] + rng.uniform(-r, r) * (0.35 if i != 2 else 1.0) for i in range(3))
        self.n += 1
        # 少数板子是坏的（暗板）
        kk = key or self.key
        if not amber and rng.random() < 0.10:
            kk = "dark"
        plane("cs_p%d" % self.n, size, loc=loc2, rot=rot2,
              material=self.mat(kk, y, amber=amber), collection=self.g)


def _lean(y, y0, y1):
    """进深越深整条大厅越往一边歪（绕 Y 轴）—— "扭曲"的骨架"""
    k = max(0.0, min(1.0, (y - y0) / float(y1 - y0)))
    return LEAN * k * k


def _hall(g, rng, key="ink"):
    y0, y1 = -2.0, HALL_LEN
    P = Panels(g, key, rng, y0, y1)
    # 两道板墙：两排高
    n = int((y1 - y0) / (PANEL_W + 0.10))
    for side in (-1, 1):
        for i in range(n):
            y = y0 + i * (PANEL_W + 0.10)
            for row in range(2):
                z = PANEL_H / 2.0 + row * (PANEL_H + 0.08)
                x = side * (HALL_HW + 0.35 * row)
                rot = (0.0, _lean(y, y0, y1) * side, side * 90.0)   # 板面朝中线
                P.put((x, y, z), rot)
    # 地：一格一块板，平躺，微微起伏
    F = {}
    for i in range(int((y1 - y0) / 1.6)):
        for j in range(-4, 5):
            y = y0 + i * 1.6 + 0.8
            x = j * 1.55
            band = int(max(0.0, min(1.0, (y - y0) / float(y1 - y0))) * 6.0)
            m = F.get(band)
            if m is None:
                m = _floor_mat("cs_floor_%s_%d" % (key, band), key, _emit_by_depth(y, y0, y1, 1.0, 0.10))
                F[band] = m
            d = max(0.0, min(1.0, (y - y0) / float(y1 - y0)))
            j2 = 0.02 + 0.30 * d
            plane("cs_f_%d_%d" % (i, j), (0.76, 0.76),
                  loc=(x + rng.uniform(-j2, j2), y + rng.uniform(-j2, j2), rng.uniform(-j2, j2) * 0.5),
                  rot=(rng.uniform(-9, 9) * d, rng.uniform(-9, 9) * d, 0.0), material=m, collection=g)
    # 顶：稀疏几条横板，暗一档
    for i in range(0, n, 3):
        y = y0 + i * (PANEL_W + 0.10) + 0.5
        P.put((rng.uniform(-3.0, 3.0), y, HALL_H + 0.4), (90.0, 0.0, rng.uniform(-40, 40)),
              key="dark", size=(1.4, 0.5), jit=1.4)


def _portal(g, rng, x, y, w, h, depth, key_frame="amber", inner="dark"):
    """一个门洞：发光框 + 往里收的黑通道。返回洞口四角（世界坐标），给投影用。"""
    hw, hh = w / 2.0, h / 2.0
    # 框的亮度 3.0：预览里 9.0 直接白掉，读不出是琥珀
    mf = mat("cs_frame_" + key_frame, base=(0.02, 0.02, 0.02), rough=0.4,
             emit=AMBER if key_frame == "amber" else INK, emit_str=2.2)
    t = 0.10
    # 门框四条
    box("pf_l_%d" % int(x * 10), (t / 2, t / 2, hh + t), loc=(x - hw - t / 2, y, hh), material=mf, collection=g)
    box("pf_r_%d" % int(x * 10), (t / 2, t / 2, hh + t), loc=(x + hw + t / 2, y, hh), material=mf, collection=g)
    box("pf_t_%d" % int(x * 10), (hw + t, t / 2, t / 2), loc=(x, y, h + t / 2), material=mf, collection=g)
    # 通道：四面暗板往里排，越里越暗、越歪
    P = Panels(g, inner, rng, y, y + depth, near=1.0, far=0.08)
    n = int(depth / 1.1)
    for i in range(n):
        yy = y + 0.55 + i * 1.1
        P.put((x - hw, yy, hh), (0.0, 0.0, 90.0), key=inner, size=(0.55, hh), jit=0.6)
        P.put((x + hw, yy, hh), (0.0, 0.0, -90.0), key=inner, size=(0.55, hh), jit=0.6)
        P.put((x, yy, h), (180.0, 0.0, 0.0), key=inner, size=(hw, 0.55), jit=0.6)
        P.put((x, yy, 0.0), (0.0, 0.0, 0.0), key=inner, size=(hw, 0.55), jit=0.6)
    # 洞里全黑的底（免得透到后面的大厅板）
    box("pf_void_%d" % int(x * 10), (hw, 0.02, hh), loc=(x, y + depth + 0.3, hh),
        material=mat("cs_black", base=(0.0, 0.0, 0.0), rough=1.0, spec=0.0), collection=g)
    return [(x - hw, y, 0.0), (x + hw, y, 0.0), (x - hw, y, h), (x + hw, y, h)]


def _corridor(g, rng, hue):
    """正中那条**没有门**的走廊：方管一路往里，尽头一块人格色光板。"""
    hw, hh = CORR_W / 2.0, CORR_H / 2.0
    P = Panels(g, "ink", rng, CORR_Y, CORR_Y + CORR_DEPTH)
    n = int(CORR_DEPTH / 1.1)
    for i in range(n):
        y = CORR_Y + 0.55 + i * 1.1
        lean = _lean(y, CORR_Y, CORR_Y + CORR_DEPTH)
        P.put((-hw, y, hh), (0.0, lean, 90.0), size=(0.55, hh), jit=0.8)
        P.put((hw, y, hh), (0.0, lean, -90.0), size=(0.55, hh), jit=0.8)
        P.put((0.0, y, CORR_H), (180.0, 0.0, lean), key="dark", size=(hw, 0.55), jit=0.8)
        P.put((0.0, y, 0.0), (0.0, 0.0, lean), size=(hw, 0.55), jit=0.5)
    # 尽头：人格色的光板 + 一盏同色的灯往回打
    me = mat("cs_end_light", base=(0.02, 0.02, 0.02), rough=0.4, emit=hue, emit_str=4.5)
    plane("cs_end", (hw * 0.9, hh * 0.9), loc=(0.0, CORR_Y + CORR_DEPTH, hh), rot=(90.0, 0.0, 0.0),
          material=me, collection=g)
    area("corr_end", (0.0, CORR_Y + CORR_DEPTH - 1.0, hh), rot=(-90.0, 0.0, 0.0), size=(2.4, 2.4),
         energy=380.0, color=hue, collection=g)
    # 口沿：一圈细的青绿框，读作"这是个口"（跟门框区分：青 vs 琥珀、细 vs 粗）
    mf = mat("cs_frame_ink", base=(0.02, 0.02, 0.02), rough=0.4, emit=INK, emit_str=2.2)
    t = 0.05
    box("cr_l", (t / 2, t / 2, hh), loc=(-hw - t / 2, CORR_Y, hh), material=mf, collection=g)
    box("cr_r", (t / 2, t / 2, hh), loc=(hw + t / 2, CORR_Y, hh), material=mf, collection=g)
    box("cr_t", (hw + t, t / 2, t / 2), loc=(0.0, CORR_Y, CORR_H + t / 2), material=mf, collection=g)
    return [(-hw, CORR_Y, 0.0), (hw, CORR_Y, 0.0), (-hw, CORR_Y, CORR_H), (hw, CORR_Y, CORR_H)]


def _office_lights(g, hue):
    world((0.004, 0.006, 0.008), 0.05)
    # 头顶一盏冷白：照亮近处的地和门框，远处留给板子自己发的光
    area("key_top", (0.0, 0.2, HALL_H - 0.2), size=(5.0, 4.0), energy=260.0,
         color=(0.80, 0.92, 1.00), collection=g)
    # 两扇门口各一小盏琥珀
    for side in (-1, 1):
        area("door_amb_%d" % side, (side * DOOR_X, DOOR_Y - 0.3, DOOR_H + 0.2), rot=(0, 0, 0),
             size=(1.4, 0.6), energy=90.0, color=AMBER, collection=g)
    # 地面上一点青绿的反打，让脚下那片格子亮起来
    area("floor_ink", (0.0, 1.0, 0.25), rot=(180.0, 0.0, 0.0), size=(6.0, 3.0), energy=40.0,
         color=INK, collection=g)


def _rects(sc, pts_l, pts_r, pts_c):
    out = {}
    for nm, pts in (("DOOR_L", pts_l), ("DOOR_R", pts_r), ("CORR", pts_c)):
        r = rect_px(pts, sc)
        out[nm] = r
        print("[boss] %-6s x=%d y=%d w=%d h=%d  @%dx%d" % (nm, r["x"], r["y"], r["w"], r["h"],
              sc.render.resolution_x, sc.render.resolution_y))
    # 走廊口的**上沿**和**下沿**分别投影（画梯形要用）
    top = rect_px([pts_c[2], pts_c[3]], sc)
    bot = rect_px([pts_c[0], pts_c[1]], sc)
    print("[boss] CORR_TOP x=%d y=%d w=%d   CORR_BOT x=%d y=%d w=%d" % (top["x"], top["y"], top["w"],
          bot["x"], bot["y"], bot["w"]))
    return out


def build_office(preview=False, hue=None):
    reset()
    sc = setup((640, 400) if preview else (2560, 1600), samples=16 if preview else 96,
               engine="EEVEE", exposure=0.15)
    rng = random.Random(20260911)
    g = group("boss_office")
    hue = hue or HUES[1]
    _hall(g, rng)
    # 门洞里用青绿字板（inner="ink"）：暗板在预览里是一团黑，读不出"通道"
    pl = _portal(g, rng, -DOOR_X, DOOR_Y, DOOR_W, DOOR_H, DOOR_DEPTH, inner="ink")
    pr = _portal(g, rng, DOOR_X, DOOR_Y, DOOR_W, DOOR_H, DOOR_DEPTH, inner="ink")
    pc = _corridor(g, rng, hue)
    _office_lights(g, hue)
    camera(loc=CAM["loc"], look_at=CAM["look"], focal=CAM["focal"])
    bpy.context.view_layer.update()
    _rects(sc, pl, pr, pc)
    return render(OUT + ("/office_preview" if preview else "/office"))


# ---------------------------------------------------------------- 72 间屋
## 每个人格渲几间 = code/boss/boss_world.gd 的 ROOMS_MAX（地图一个人格最多 12 间）
## 一个人格几间屋的图：用户令 2026-09-11 夜「房间数量扩大到16-20」-> 12 改 20（6 x 20 = 120 张）
VARIANTS = 20
KINDS = ("box", "tunnel", "hall", "void", "stack")


def _room_rng(k, v):
    return random.Random(7000 + k * 131 + v * 17)


def _dims(kind, rng):
    """屋型 -> 宽 / 深 / 高（米）"""
    if kind == "tunnel":
        return rng.uniform(3.6, 5.2), rng.uniform(14.0, 22.0), rng.uniform(2.6, 3.4)
    if kind == "hall":
        return rng.uniform(10.0, 14.0), rng.uniform(10.0, 16.0), rng.uniform(4.0, 5.6)
    if kind == "void":
        return rng.uniform(9.0, 13.0), rng.uniform(9.0, 14.0), rng.uniform(3.5, 5.5)
    if kind == "stack":
        return rng.uniform(7.0, 10.0), rng.uniform(7.0, 11.0), rng.uniform(3.6, 5.0)
    return rng.uniform(6.0, 10.0), rng.uniform(6.0, 11.0), rng.uniform(2.8, 4.2)


def _wall_run(P, x0, x1, fixed, axis, rows, pw, ph, gap, rot, mess, keymix, rng):
    """沿一条线排一面板墙。axis="x"：沿 x 排、y=fixed；axis="y"：沿 y 排、x=fixed"""
    step = pw + gap
    n = max(1, int(abs(x1 - x0) / step))
    for i in range(n):
        u = x0 + (i + 0.5) * step * (1 if x1 >= x0 else -1)
        for row in range(rows):
            if rng.random() < 0.08:
                continue                          # 缺一块：墙是数据拼的，不是砌的
            z = ph / 2.0 + row * (ph + gap * 0.6)
            loc = (u, fixed, z) if axis == "x" else (fixed, u, z)
            key = "ink" if rng.random() < keymix else None
            P.put(loc, rot, key=key, size=(pw / 2.0, ph / 2.0), jit=mess)


def build_variant(k, v, preview=False):
    """第 k 号人格（1..6）的第 v 间屋（1..12）。结构全部由 (k, v) 的种子掷出来。"""
    reset()
    setup((640, 360) if preview else "cam", samples=16 if preview else 64,
          engine="EEVEE", exposure=0.10)
    rng = _room_rng(k, v)
    g = group("boss_room_%d_%02d" % (k, v))
    key = "p%d" % k
    hue = HUES[k]
    kind = KINDS[rng.randrange(len(KINDS))]
    rw, rd, rh = _dims(kind, rng)
    mess = rng.uniform(0.25, 2.0)
    rows = rng.choice((1, 2, 2, 3))
    pw = rng.uniform(0.7, 1.35)
    ph = rng.uniform(1.5, 2.6)
    gap = rng.uniform(0.03, 0.40)
    keymix = rng.uniform(0.0, 0.25)           # 混进几成青绿板（别的人格串过来的数据）
    hw, hd = rw / 2.0, rd / 2.0
    P = Panels(g, key, rng, -hd - 2.0, hd + 6.0, near=rng.uniform(1.8, 2.8),
               far=rng.uniform(0.5, 1.2), variants=6)

    # ---- 墙：虚空型没有墙，其余三面（隧道只有两侧 + 尽头）
    if kind != "void":
        _wall_run(P, -hw, hw, hd, "x", rows, pw, ph, gap, (0.0, 0.0, 0.0), mess, keymix, rng)
        for side in (-1, 1):
            if kind == "hall" and rng.random() < 0.3:
                continue                          # 大厅偶尔少一面侧墙，黑洞洞地通到外面
            _wall_run(P, -hd, hd, side * hw, "y", rows, pw, ph, gap,
                      (0.0, 0.0, side * -90.0), mess, keymix, rng)

    # ---- 顶：隧道 / 盒子多半有，大厅一半，虚空没有
    has_ceil = {"tunnel": 0.9, "box": 0.6, "hall": 0.5, "stack": 0.4, "void": 0.0}[kind] > rng.random()
    if has_ceil:
        for i in range(int(rw / 1.5) + 1):
            for j in range(int(rd / 1.5) + 1):
                if rng.random() < 0.35:
                    continue
                P.put((-hw + 0.75 + i * 1.5, -hd + 0.75 + j * 1.5, rh),
                      (180.0, 0.0, rng.uniform(-8, 8)), key="dark", size=(0.7, 0.7), jit=mess * 0.8)

    # ---- 地：整片 / 缺块 / 浮岛
    floor_style = "islands" if kind == "void" else rng.choice(("full", "full", "holes"))
    fm = _floor_mat("cs_floor_room_%s" % key, key, rng.uniform(0.8, 1.4))
    tile = rng.uniform(1.1, 1.6)
    nx, ny = int(rw / tile) + 1, int(rd / tile) + 1
    for i in range(nx):
        for j in range(ny):
            x = -hw + tile * 0.5 + i * tile
            y = -hd + tile * 0.5 + j * tile
            if floor_style == "holes" and rng.random() < 0.18:
                continue
            if floor_style == "islands" and rng.random() < 0.55:
                continue
            dz = rng.uniform(-0.04, 0.04) * mess
            if floor_style == "islands":
                dz = rng.uniform(-0.6, 0.3)
            plane("rf_%d_%d" % (i, j), (tile * 0.48, tile * 0.48),
                  loc=(x + rng.uniform(-0.05, 0.05) * mess, y + rng.uniform(-0.05, 0.05) * mess, dz),
                  rot=(rng.uniform(-6, 6) * mess, rng.uniform(-6, 6) * mess, 0.0), material=fm,
                  collection=g)

    # ---- 立柱：一摞一摞竖着的板
    n_pillar = {"hall": rng.randint(2, 6), "stack": rng.randint(3, 7)}.get(kind, rng.randint(0, 2))
    for i in range(n_pillar):
        px = rng.uniform(-hw + 1.0, hw - 1.0)
        py = rng.uniform(-hd * 0.2, hd - 0.8)
        for lvl in range(rng.randint(2, 5)):
            z = 0.6 + lvl * 1.15
            if z > rh + 1.0:
                break
            face = rng.choice((0.0, 90.0))
            P.put((px, py, z), (0.0, 0.0, face + rng.uniform(-10, 10)), size=(0.45, 0.55), jit=mess * 0.5)

    # ---- 堆栈型：一组台阶似的横板往里爬
    if kind == "stack":
        sx = rng.uniform(-hw * 0.5, hw * 0.5)
        for i in range(rng.randint(5, 9)):
            P.put((sx + rng.uniform(-0.3, 0.3), -hd * 0.2 + i * 0.7, 0.25 + i * 0.35),
                  (0.0, 0.0, rng.uniform(-6, 6)), size=(1.2, 0.3), jit=mess * 0.4)

    # ---- 碎板：悬空乱转
    for i in range(rng.randint(2, 14) + (8 if kind == "void" else 0)):
        P.put((rng.uniform(-hw + 0.5, hw - 0.5), rng.uniform(-hd * 0.3, hd - 0.3), rng.uniform(0.8, rh + 0.6)),
              (rng.uniform(-70, 70), rng.uniform(-70, 70), rng.uniform(0, 360)),
              size=(rng.uniform(0.2, 0.5), rng.uniform(0.3, 0.8)), jit=2.0)

    # ---- 人格色光带：大多数屋有，位置随机（后墙顶 / 地面一条 / 顶上一圈）
    ms = mat("cs_strip_%s" % key, base=(0.02, 0.02, 0.02), rough=0.4, emit=hue, emit_str=3.5)
    strip = rng.choice(("back", "back", "floor", "none"))
    if strip == "back" and kind != "void":
        plane("rstrip", (hw * rng.uniform(0.4, 0.9), 0.08), loc=(0.0, hd - 0.03, min(rh, ph * rows) - 0.25),
              rot=(90.0, 0.0, 0.0), material=ms, collection=g)
    elif strip == "floor":
        plane("rstrip", (0.06, hd * 0.8), loc=(rng.uniform(-hw * 0.5, hw * 0.5), 0.0, 0.02),
              material=ms, collection=g)

    # ---- 光
    world((0.004, 0.006, 0.008), 0.05)
    area("room_key", (rng.uniform(-1.5, 1.5), rng.uniform(-1.0, 2.0), rh - 0.2),
         size=(rng.uniform(2.5, 5.0), rng.uniform(2.5, 5.0)), energy=rng.uniform(140.0, 320.0),
         color=hue, collection=g)
    area("room_fill", (0.0, -hd + 0.5, 1.6), rot=(-90.0, 0.0, 0.0), size=(3.0, 1.5),
         energy=rng.uniform(15.0, 60.0), color=INK, collection=g)
    if rng.random() < 0.4:
        point("room_acc", (rng.uniform(-hw, hw) * 0.7, rng.uniform(0.0, hd * 0.8), rng.uniform(0.3, 2.0)),
              energy=rng.uniform(20.0, 80.0), color=AMBER, collection=g)

    # ---- 机位：门口往里看，偏一点、俯仰一点
    cam_y = -hd - rng.uniform(0.6, 2.0)
    camera(loc=(rng.uniform(-hw * 0.3, hw * 0.3), cam_y, rng.uniform(1.2, 2.3)),
           look_at=(rng.uniform(-1.8, 1.8), rng.uniform(0.3, hd * 0.6), rng.uniform(0.8, 1.9)),
           focal=rng.uniform(17.0, 28.0))
    bpy.context.view_layer.update()
    print("[boss] room p%d_%02d  %-6s %.1fx%.1fx%.1f  rows=%d mess=%.2f" % (k, v, kind, rw, rd, rh, rows, mess))
    name = "rooms/p%d_%02d%s" % (k, v, "_preview" if preview else "")
    return render(OUT + "/" + name)


def build_sheet():
    """72 间各渲一张 320x180 的小图，拼成一张总表（看有没有撞样）"""
    paths = []
    for k in range(1, 7):
        for v in range(1, VARIANTS + 1):
            reset()
            paths.append(build_variant(k, v, preview=True))
    return paths


def build_all(only=None, preview=False):
    os.makedirs(os.path.join(RENDER, OUT), exist_ok=True)
    if not os.path.isdir(TEX):
        raise SystemExit("[boss] 先跑 python art/script/gen_codespace_tex.py")
    only = list(only or [])
    if "preview" in only:
        only.remove("preview")
    # new = 只渲还没有的那几间（种子 = 人格号 x 间号，已有的重渲结果一样，跳过只是省时间）
    only_new = "new" in only
    if only_new:
        only.remove("new")
        if not only:
            only = ["rooms"]
    os.makedirs(os.path.join(RENDER, OUT, "rooms"), exist_ok=True)
    if only and only[0] == "sheet":
        build_sheet()
        return
    if only and only[0] == "variant":
        build_variant(int(only[1]), int(only[2]), preview=preview)
        return
    want_office = not only or only[0] == "office"
    want_rooms = not only or only[0] == "rooms"
    ks = [int(a) for a in only[1:] if a.isdigit()] if only else []
    if want_office:
        build_office(preview=preview)
    if want_rooms:
        for k in (ks or range(1, 7)):
            for v in range(1, VARIANTS + 1):
                if only_new and os.path.exists(os.path.join(RENDER, OUT, "rooms/p%d_%02d.png" % (k, v))):
                    continue
                build_variant(k, v, preview=preview)


print("[build_boss_room] 已载入。build_all()")
