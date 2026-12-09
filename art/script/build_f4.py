# -*- coding: utf-8 -*-
"""
build_f4.py —— 4F 玩偶总装车间的 21 个点位，3D 建模 + 全景渲染

    D:/blender.exe -b --python art/script/headless.py -- f4
    D:/blender.exe -b --python art/script/headless.py -- f4 rack2 cell3
    D:/blender.exe -b --python art/script/headless.py -- f4 preview        低采样小图，只看结构

几何唯一来源是 `floor4f_geom.py`。**一个尺寸都不许自己拍** —— 平面图、
手机地图、这批渲染三处必须是同一份数据，对不上就是三处打架。

## 跟 2F 那批的三点不同

### 1. 门是**真的洞**，不是贴在墙上的门扇

2F 的 `room_shell` 建四面实墙，门只是挂上去的门框 + 门扇（`f2_west.door_on`）。
4F 不行：用户令「图片要符合结构设计，就像 f2 里面有些地方添加门一样」——
这一夜是**点击式移动**，玩家点的就是门，门必须在画面里是个**能看进去的洞**，
否则"这儿能走"这件事只能靠箭头说，不能靠画面说。

所以这里的墙是 `wall_run()` **分段砌**的：洞两侧砌墩子、洞上头砌过梁，
洞后面补一个 `blind()` 闷盒（暗的邻室）。28 扇门全部由 `doors_of()` 驱动，
位置和净宽直接来自平面图。

### 2. 灯在**相机上**，不在天花板上

整层是黑的（用户令），玩家靠手电筒看东西。等距柱状全景没法只照一个方向 ——
所以这里的做法是：**手电筒挂在相机位置**，360 度都照，衰减很快；
方向性交给 Godot 那边的屏幕遮罩去做（灯罩贴图钉在屏幕正中）。

物理上是作弊，视觉上分不出来 —— 因为玩家**永远看不到遮罩以外的部分**。
好处是一间屋只渲一遍，而且"越远越黑"是真的按平方反比衰减出来的。

手电筒**偏离眼位 0.26 m**（右手拿着），不然光心和视点重合，画面里一条影子
都没有，看起来像开了全局光。

### 3. 层高分四档

工厂不是办公楼。生产线 4.6 m（要过吊挂输送线），通道 3.6 m，
设备间 4.0 m，烘道只有 2.5 m —— 烘道低是**功能决定的**（腔体越小越省热），
顺带给了南半边一种钻管子的压迫感。
"""

import importlib
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403

import floor4f_geom as G    # noqa: E402
importlib.reload(G)

# 大面积材质做旧。工厂比办公楼脏 —— B1/2F 用 1.0，这儿给足。
_kit.DIRTY = 1.35

# ---------------------------------------------------------------- 层高
H_LINE = 4.6        # 总装线：要过吊挂输送线
H_COR = 3.6         # 通道
H_PLANT = 4.0       # 设备间（制氮 / 充填 / 报废笼）
H_OVEN = 2.5        # 烘道：腔体越小越省热，钻进去很压抑
H_STAIR = 3.6

## 门洞净高。工厂门比办公室门高（要过料车），但过梁还留得住。
DOOR_H = 2.45
## 洞两侧的门套让出多少（米）。做门框用。
REVEAL = 0.06

_WROT = {"N": 0.0, "S": 180.0, "E": -90.0, "W": 90.0}


# ================================================================ 几何换算
def kind_of(rid):
    """这间屋归哪一类 —— 决定层高、地面、灯、往里塞什么。"""
    if rid in ("rack1", "rack2", "rack3", "rack4"):
        return "line"
    if rid.startswith("corn_") or rid.startswith("corm_"):
        return "corr"
    if rid in ("cell1", "cell2", "cell3", "cell4"):
        return "oven"
    if rid in ("stw", "ste"):
        return "stair"
    return {"air": "air", "hypo": "hypo", "stage": "stage",
            "lobby": "lobby", "ele": "ele"}[rid]


HEIGHTS = {"line": H_LINE, "corr": H_COR, "oven": H_OVEN, "stair": H_STAIR,
           "air": H_PLANT, "hypo": H_PLANT, "stage": H_PLANT,
           "lobby": H_COR, "ele": 2.8}


def room_box(rid, h=None):
    """一间屋的 (W, D, H)，单位米。房间以自身中心为原点建。

    **平面图 y 轴向下、Blender y 轴向上**，进深取差的绝对值就行。
    """
    x0, y0, x1, y1 = G.rect(rid)
    if h is None:
        h = HEIGHTS[kind_of(rid)]
    return (round(x1 - x0, 3), round(y1 - y0, 3), h)


def doors_of(rid):
    """这间屋的每扇门，换算到**房间局部坐标**。跟 build_f2.doors_of 同一套。

    返回 [dict(other, wall, at, w)]：
        wall = "N"/"S"/"E"/"W"（北 = Blender +Y = 平面图 y 小的那侧）
        at   = 沿墙方向的偏移，房间中心为 0
        w    = 门净宽（米）
    """
    x0, y0, x1, y1 = G.rect(rid)
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    out = []
    for a, b, kind, fixed, center, w, _tag in G.doors_resolved():
        if rid not in (a, b):
            continue
        other = b if a == rid else a
        if kind == "h":                      # 横墙：y 固定
            wall = "N" if abs(fixed - y0) < 1e-6 else "S"
            at = round(center - cx, 3)
        else:                                # 竖墙：x 固定
            wall = "W" if abs(fixed - x0) < 1e-6 else "E"
            # 平面图 y 向下 -> Blender y 向上，沿墙方向要取反
            at = round(-(center - cy), 3)
        out.append(dict(other=other, wall=wall, at=at, w=round(w, 3)))
    return out


def _wp(wall, W, D, at=0.0, u=0.0, n=0.0, z=0.0):
    """墙面局部坐标 -> 房间坐标。u 沿墙、n 往屋里、z 竖直。"""
    if wall == "N":
        return (at + u, D / 2.0 - n, z)
    if wall == "S":
        return (at + u, -D / 2.0 + n, z)
    if wall == "E":
        return (W / 2.0 - n, at + u, z)
    return (-W / 2.0 + n, at + u, z)                 # "W"


def _wbox(name, g, M, wall, W, D, size, at=0.0, u=0.0, n=0.0, z=0.0,
          key="steel", bevel=0.0):
    """贴在墙上的方块。size 按「N 墙视角」给 (沿墙, 厚, 高)。"""
    return box(name, size, loc=_wp(wall, W, D, at, u, n, z),
               rot=(0, 0, _WROT[wall]), material=M[key], collection=g,
               bevel=bevel)


# ================================================================ 外壳
def _span(wall, W, D):
    """这面墙沿 u 方向的跨度（局部坐标，房间中心为 0）。"""
    L = W if wall in ("N", "S") else D
    return (-L / 2.0, L / 2.0)


def wall_run(g, M, wall, W, D, H, holes, key="concrete", t=0.14):
    """砌一面**带洞**的墙。

    holes = [(中心 u, 净宽)]。洞之间砌墩子、洞上头砌过梁，洞本身留空。

    **不用布尔挖洞**：布尔在 21 间屋 x 28 扇门上跑，一次失败就是一面墙消失，
    而且失败不报错（Blender 的 BOOLEAN 修改器求解失败时会静默输出原网格）。
    分段砌是纯加法，砌出来什么样一眼就能验 —— 而且 `verify_openings()`
    真的会打射线去验。
    """
    lo, hi = _span(wall, W, D)
    hs = sorted((c - w / 2.0 - REVEAL, c + w / 2.0 + REVEAL) for c, w in holes)
    # ---- 墩子：洞和洞之间
    segs = []
    t0 = lo
    for a, b in hs:
        if a - t0 > 0.02:
            segs.append((t0, a))
        t0 = max(t0, b)
    if hi - t0 > 0.02:
        segs.append((t0, hi))
    n = 0
    for a, b in segs:
        _wbox("w%s_p%d" % (wall, n), g, M, wall, W, D,
              ((b - a) / 2.0, t / 2.0, H / 2.0),
              at=(a + b) / 2.0, n=-t / 2.0, z=H / 2.0, key=key)
        n += 1
    # ---- 过梁：洞上头
    for i, (a, b) in enumerate(hs):
        top = min(DOOR_H, H - 0.10)
        if H - top > 0.02:
            _wbox("w%s_l%d" % (wall, i), g, M, wall, W, D,
                  ((b - a) / 2.0, t / 2.0, (H - top) / 2.0),
                  at=(a + b) / 2.0, n=-t / 2.0, z=(H + top) / 2.0, key=key)
    return len(segs)


def door_frame(g, M, d, W, D, key="accent2"):
    """门套 + 地上那道门槛条。

    **安全黄的门套是这一层最重要的一条视觉线索**：整层全黑，玩家靠手电筒
    一格一格扫，门框那两条黄边是"这儿能出去"唯一稳定的信号 ——
    工厂本来就用黄黑漆标出入口，不是为了好看编的。
    """
    wall, at, w = d["wall"], d["at"], d["w"]
    nm = "dr_" + d["other"]
    h = DOOR_H
    for sx in (-1, 1):
        _wbox(nm + "_j%d" % sx, g, M, wall, W, D, (0.045, 0.075, h / 2.0),
              at=at, u=sx * (w / 2.0 + REVEAL - 0.045), n=0.02, z=h / 2.0,
              key=key)
    _wbox(nm + "_head", g, M, wall, W, D,
          (w / 2.0 + REVEAL, 0.075, 0.045), at=at, n=0.02, z=h - 0.045,
          key=key)
    _wbox(nm + "_sill", g, M, wall, W, D,
          (w / 2.0 + REVEAL, 0.09, 0.006), at=at, n=0.02, z=0.006,
          key="accent2")
    return nm


def blind(g, M, d, W, D, depth=3.2, key="black"):
    """门洞后面那间**闷盒**。

    不补的话洞里透出的是世界背景（一片死平的环境色），读作"墙上有块蓝布"。
    补一个暗盒子之后，洞里是**有深度的黑** —— 手电筒照进去还能看见一小截
    地面和侧壁，这正是"隔壁还有屋子"该有的样子。

    盒子比门洞大一圈（洞外看不见的部分），进深 3.2 m 足够让光衰减掉。
    """
    wall, at, w = d["wall"], d["at"], d["w"]
    nm = "bl_" + d["other"]
    hw = w / 2.0 + 0.5
    hh = DOOR_H / 2.0 + 0.4
    # 侧壁 / 顶 / 底 / 尽头，五个面围成一个盒子，开口对着房间
    for sx in (-1, 1):
        _wbox(nm + "_s%d" % sx, g, M, wall, W, D, (0.06, depth / 2.0, hh),
              at=at, u=sx * hw, n=-depth / 2.0 - 0.14, z=hh, key=key)
    _wbox(nm + "_t", g, M, wall, W, D, (hw, depth / 2.0, 0.06),
          at=at, n=-depth / 2.0 - 0.14, z=hh * 2, key=key)
    _wbox(nm + "_b", g, M, wall, W, D, (hw, depth / 2.0, 0.06),
          at=at, n=-depth / 2.0 - 0.14, z=-0.06, key="floor")
    _wbox(nm + "_e", g, M, wall, W, D, (hw, 0.06, hh),
          at=at, n=-depth - 0.14, z=hh, key=key)
    return nm


def shell(g, M, rid, floor="floor", wall="concrete", ceil="concrete2"):
    """一间屋的完整外壳：地 + 顶 + 四面带洞的墙 + 每个洞后面的闷盒 + 门套。"""
    W, D, H = room_box(rid)
    t = 0.14
    box("floor", (W / 2 + t, D / 2 + t, t / 2), loc=(0, 0, -t / 2),
        material=M[floor], collection=g)
    box("ceiling", (W / 2 + t, D / 2 + t, t / 2), loc=(0, 0, H + t / 2),
        material=M[ceil], collection=g)
    ds = doors_of(rid)
    for w4 in ("N", "S", "E", "W"):
        holes = [(d["at"], d["w"]) for d in ds if d["wall"] == w4]
        wall_run(g, M, w4, W, D, H, holes, key=wall, t=t)
    for d in ds:
        blind(g, M, d, W, D)
        door_frame(g, M, d, W, D)
    return ds


# ================================================================ 灯
## 手电筒的功率（瓦）。**这是整层唯一的主光源**，改它等于改整层的亮度。
##
## 60 W 点光源在 2 m 处约 1.2 kLux、6 m 处掉到 130 Lux、12 m 处只剩 33 ——
## 也就是"两三米内看得清，十米外只剩个轮廓"。这正是手电筒该有的曲线，
## 而且它是**真的按平方反比算出来的**，不是手调的假衰减。
TORCH_W = 62.0
## 手电筒的色温：LED 手电偏冷偏蓝，跟这栋楼的应急绿/指示红拉得开。
TORCH_COL = (0.86, 0.92, 1.00)
## 光心偏离眼位多少（米）。右手拿着 —— 完全重合的话画面里一条影子都没有。
TORCH_OFF = (0.26, -0.10, -0.18)

EYE = 1.62                  # 眼高（米）—— 是眼高不是身高


def torch(gl, loc=(0.0, 0.0, EYE)):
    """玩家手里那支。挂在相机位置上，360 度都照，方向性交给 Godot 的遮罩。"""
    p = (loc[0] + TORCH_OFF[0], loc[1] + TORCH_OFF[1], loc[2] + TORCH_OFF[2])
    o = point("torch", p, energy=TORCH_W, color=TORCH_COL, radius=0.035,
              collection=gl)
    # 手电筒不该被自己照亮的灰尘糊住 —— 关掉体积散射的贡献没有直接开关，
    # 这里靠 world 的 strength 压到近乎 0 来保证（见 build_one）。
    return o


def standby(g, M, gl, spots, color="led_red", energy=0.35):
    """机器上的待机指示灯：一颗针尖 + 一点点光晕。

    **它们是这一层的地标**。手电筒照不到的地方全黑，但这些灯自己会亮 ——
    玩家在黑里看见远处三颗红点，就知道那边是制氮机房。没有它们，
    整层除了脚下什么都没有，读作"贴图没加载"，不读作"很黑"。
    """
    for i, p in enumerate(spots):
        box("sb%d" % i, (0.012, 0.012, 0.012), loc=p, material=M[color],
            collection=g)
        point("sbl%d" % i, p, energy=energy,
              color=(1.0, 0.16, 0.10) if color == "led_red" else
                    (0.22, 1.0, 0.40), radius=0.02, collection=gl)


def exit_lamp(g, M, gl, loc, rot=(0, 0, 0)):
    """应急出口牌。绿是这栋楼的三光之一，全楼层通用。"""
    exit_sign(g, M, loc, rot=rot, energy=9.0, lights_collection=gl)


# ================================================================ 房间内容
## 真正往屋里塞东西的函数分在 `f4_props.py`（一个 kind 一个函数）。
## 这里只做**分发**：外壳、灯、相机、渲染参数是共用的，内容是分开的。
def _props_module():
    import f4_props
    importlib.reload(f4_props)
    return f4_props


def build_one(rid, samples=None, res=None):
    """把一间屋建出来（不渲染）。返回 dict(id, kind, size, doors)。"""
    if rid not in G.ROOMS:
        raise SystemExit("[f4] 没有 %s 这间屋" % rid)
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    kind = kind_of(rid)
    W, D, H = room_box(rid)

    P = _props_module()
    P.extra_mats(M)                # 工厂专用的几种：夹芯板 / 玩偶毛毡 / 黄黑漆
    floor, wallmat, ceil = P.FINISH.get(kind, ("floor", "concrete", "concrete2"))
    ds = shell(g, M, rid, floor=floor, wall=wallmat, ceil=ceil)
    P.fill(rid, kind, g, gl, M, W, D, H, ds)

    torch(gl)
    # 环境光压到近乎 0：这一层"黑"必须是真的黑，不能靠调色调出来。
    # 留一丁点（0.006）是为了让远处的墙还有个能被 AgX 拉出来的极暗轮廓 ——
    # 纯 0 的话手电筒照不到的地方是死黑，读作"图没渲完"。
    world(color=(0.020, 0.026, 0.034), strength=0.006)
    return dict(id=rid, kind=kind, size=[W, D, H],
                doors=[dict(d) for d in ds])


# ================================================================ 出图
PANO_W, PANO_H = 2880, 960      # 3:1 = 360:120 度，每度 8 px（跟 2F 同档）
HFOV, VFOV = 360.0, 120.0
SAMPLES = 96                    # 暗场比亮场吃采样，比 2F 的 64 高一档
## 曝光。**负的** —— 第一版给 +0.30，AgX 把远处也提亮了，整间屋一片均匀的灰，
## 手电筒的"近亮远黑"完全读不出来。压到 -0.55 之后远景掉进 AgX 的趾部，
## 那一段曲线很陡，同样的亮度差被拉开成看得见的明暗。
EXPOSURE = -0.55
PREVIEW_DIV = 4
DOOR_Z = 1.10                   # 门心高度，射线打这儿


def door_points(rid):
    """这间屋每扇门的**世界坐标**（房间以自身中心为原点建的）。"""
    W, D, _H = room_box(rid)
    out = []
    for d in doors_of(rid):
        wall, at = d["wall"], d["at"]
        if wall == "N":
            p = (at, D / 2.0, DOOR_Z)
        elif wall == "S":
            p = (at, -D / 2.0, DOOR_Z)
        elif wall == "W":
            p = (-W / 2.0, at, DOOR_Z)
        else:                       # E
            p = (W / 2.0, at, DOOR_Z)
        out.append(dict(other=d["other"], wall=wall, w=d["w"], p=p))
    return out


## 每扇门两侧额外让出的安全角（度）—— 挑接缝位置时用。
DOOR_MARGIN = 7.0


def door_bearings(rid):
    """每扇门相对房间中心的方位角和角宽（度）。0 = 正北(+Y)，向右为正。"""
    out = []
    for d in door_points(rid):
        px0, py0, _pz = d["p"]
        yaw = math.degrees(math.atan2(px0, py0))
        dist = math.hypot(px0, py0)
        half = math.degrees(math.atan2(d["w"] / 2.0, max(dist, 0.3)))
        out.append(dict(other=d["other"], yaw=yaw, half=half, dist=dist))
    return out


## 每间屋的朝向锁。**渲一版之后必须锁住**，理由见 2F 的
## `render_f2_eye.HEADING_LOCK`：房间是方的、门开在墙正中，
## `best_heading` 的"最大空白"经常有两段一样大、互为镜像的，
## 浮点噪声就足以让它选中另一段、heading 当场变成相反数 ——
## 表现是全景整体转了个向，而 Godot 那边按像素摆的门按钮全部对不上。
##
## 下面这一组是 2026-09-04 第一次全量算出来的值，**已锁**。
## 什么时候该改：只有**真的移动了门或墙**、导致 `build_all` 报
## 「门 X 被接缝切开」时，才把对应那一间从表里删掉让它重算，
## 然后**必须**重渲那间屋 + 重跑 export_f4_meta.py，否则门按钮会飘在墙上。
HEADING_LOCK = {
    "air": -180.00, "ele": -90.00, "lobby": 136.61, "hypo": -135.92,
    "stage": 139.70, "corn_w": 153.18, "corn_c": 51.89, "corn_e": -173.75,
    "rack1": -73.61, "rack2": -36.68, "rack3": 45.45, "rack4": 74.45,
    "corm_w": 23.72, "corm_c": 0.00, "corm_e": -11.89,
    "stw": -68.75, "ste": 68.75,
    "cell1": -44.62, "cell2": 0.00, "cell3": 0.00, "cell4": 47.66,
}


def best_heading(rid):
    """挑一个相机朝向，**让接缝落在没有门的那段墙上**。

    ## 为什么必须挑

    等距柱状全景的左右两条边是同一个地方（正后方）。看图的相机不循环
    （2F 的 floor2_player.gd 就是转到头就停），所以正后方那一条永远拼不起来。
    门要是正好在那儿，就被切成两半 —— 而这一夜**门就是按钮**，
    半扇门 = 半个按钮，点不了。

    第一版把 heading 全锁 0，图渲出来 `air` / `lobby` / `stage` 那几扇南墙门
    正好落在 180 度上，整整齐齐被接缝劈开。不是巧合，是必然：
    房间是方的，门开在墙中间，正对面那扇就恰好是 180 度。

    ## 怎么挑

    把每扇门占的角度区间（方位 ± 角宽 ± 安全角）在圆上合并，
    找**最大的一段空白**，把接缝放在它正中间。
    """
    if rid in HEADING_LOCK:
        return HEADING_LOCK[rid]
    ds = door_bearings(rid)
    if not ds:
        return 0.0
    seg = []
    for d in ds:
        w = d["half"] + DOOR_MARGIN
        a, b = (d["yaw"] - w) % 360.0, (d["yaw"] + w) % 360.0
        if a <= b:
            seg.append((a, b))
        else:
            seg.append((a, 360.0))
            seg.append((0.0, b))
    seg.sort()
    merged = []
    for a, b in seg:
        if merged and a <= merged[-1][1] + 1e-9:
            merged[-1] = (merged[-1][0], max(merged[-1][1], b))
        else:
            merged.append((a, b))
    best_gap, best_mid = -1.0, 0.0
    for i in range(len(merged)):
        end = merged[i][1]
        start = merged[(i + 1) % len(merged)][0]
        gap = (start - end) % 360.0
        if len(merged) == 1:
            gap = 360.0 - (merged[0][1] - merged[0][0])
        if gap > best_gap:
            best_gap, best_mid = gap, (end + gap / 2.0) % 360.0
    # 图上角度 = 世界方位 + heading；接缝在图上的 ±180，
    # 想把接缝放到世界方位 best_mid，就是 heading = 180 - best_mid。
    # （符号是 2F 那边实测出来的，别自己推。）
    return round((180.0 - best_mid + 180.0) % 360.0 - 180.0, 2)


def _visible(cam_loc, target):
    """门在画面里看得见吗。返回 (看得见, 到门心距离, 挡住它的物体, 命中距离)。"""
    import mathutils
    d = mathutils.Vector(target) - mathutils.Vector(cam_loc)
    dist = d.length
    if dist < 1e-6:
        return True, dist, None, dist
    d.normalize()
    deps = bpy.context.evaluated_depsgraph_get()
    hit, loc, _n, _i, obj, _m = bpy.context.scene.ray_cast(
        deps, mathutils.Vector(cam_loc), d)
    if not hit:
        return True, dist, None, dist
    hd = (loc - mathutils.Vector(cam_loc)).length
    if hd >= dist - 0.12:
        return True, dist, None, hd
    # 门套本身不算挡住（射线打在黄色门框上 = 那扇门好端端地在画面里）
    if obj.name.startswith("dr_"):
        return True, dist, "frame:" + obj.name, hd
    return False, dist, obj.name, hd


## 补给点那台设备上**哪个面**挂「补充氧气 / 充电」按钮（用户令 2026-09-10：
## 「当玩家到达氧气室的时候场景会出现补充氧气的按钮 …… 充电也一样」）。
##
## 挂的是**真的设备**，不是屏幕上随便一个位置：
##   air  门右手边铁笼里那一群**没涂色的钢瓶**（f4_air 的 `ebtl0..5`，笼子是 `cgE`）。
##        用户令 2026-09-10「补充氧气的按钮应该在那一群氧气罐子上面」
##        「就是没有颜色的氧气罐子上面」—— 第一版挂在旁边那台青色控制台上，改了。
##        北墙那两排橙 / 红的是充填排上正在灌的瓶，不是这颗按钮的位置
##   ste  北墙三台充电柜中间那台的柜门玻璃（f4_stair 的 power_cabinet -> `pwc1_gl`）
##
## 每一条：(目标物体名前缀, 算"碰到的是它自己"的前缀, 高度取几成)
##   目标  前缀匹配的**一群**物体合起来的包围盒
##   高度  None = 包围盒正中；0.8 = 从底往上八成（按钮压在瓶肩那一截，读作"在罐子上"）
##
## 位置 = 从屋子正中（相机）朝那一点看过去，**视线第一下碰到设备的那一点**。
## 不直接用包围盒里的点：设备前面常有别的部件（钢瓶前面隔着一层笼子铁条，
## 控制台那块前面板朝的是南墙、背对着玩家）—— 拿里面的点投影，视线先撞上外壳，
## 第一版就是这么被判成"被 cab 挡住"的。碰到的是这台设备自己的哪一块都算看得见。
FILL_OBJ = {"air": (("ebtl",), ("ebtl", "cgE"), 0.8),
            "ste": (("pwc1_gl",), ("pwc",), None)}


def _fill_mark(rid, cam, w, h):
    """这间屋补给按钮的全景像素（没有补给点返回 None）。"""
    import mathutils
    spec = FILL_OBJ.get(rid)
    if not spec:
        return None
    want, mine, zfrac = spec
    objs = [o for o in bpy.data.objects
            if o.type == "MESH" and o.name.startswith(want)]
    if not objs:
        print("        !! 补给设备 %s* 不在场景里（f4_props 没摆出来？）" % (want,))
        return None
    pts = [o.matrix_world @ mathutils.Vector(c) for o in objs for c in o.bound_box]
    lo = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts),
                           min(p.z for p in pts)))
    hi = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts),
                           max(p.z for p in pts)))
    c = (lo + hi) / 2.0
    if zfrac is not None:
        c.z = lo.z + (hi.z - lo.z) * zfrac
    name = objs[0].name if len(objs) == 1 else "%s x%d" % (want[0], len(objs))
    prefix = tuple(mine)
    eye = mathutils.Vector((0.0, 0.0, EYE))
    d = c - eye
    dist = d.length
    deps = bpy.context.evaluated_depsgraph_get()
    hit, loc, _n, _i, hobj, _m = bpy.context.scene.ray_cast(deps, eye, d.normalized())
    if not hit or (loc - eye).length >= dist - 0.12:
        ok, blocker = True, None               # 一路没挡，就用中心
    elif hobj.name.startswith(prefix):
        ok, blocker, c = True, None, loc       # 碰到的是设备自己：用那一点
        dist = (loc - eye).length
    else:
        ok, blocker = False, hobj.name
    pxx, pyy, _ = project_px_pano(c, cam=cam)
    kind = "o2" if rid in G.O2 else "power"
    print("        补给 %-5s %-8s %5.2f m  x=%5.0f y=%4.0f  %s"
          % (kind, name, dist, pxx * (PANO_W / w), pyy * (PANO_H / h),
             "看得见" if ok else "!! 被 %s 挡住" % blocker))
    return dict(kind=kind, obj=name, px=round(pxx * (PANO_W / w), 1),
                py=round(pyy * (PANO_H / h), 1), dist=round(dist, 2), ok=ok)


def shoot(rid, do_render=True, preview=False):
    """建屋 + 打门可见性射线 + 渲全景。返回给 export_f4_meta 用的记录。"""
    info = build_one(rid)
    W, D, H = info["size"]
    w, h = ((PANO_W // PREVIEW_DIV, PANO_H // PREVIEW_DIV) if preview
            else (PANO_W, PANO_H))
    sc = setup((w, h), samples=(24 if preview else SAMPLES), engine="CYCLES",
               exposure=EXPOSURE)
    # **反弹次数压到 2**：多弹一次就多一层"哪儿都不太黑"的填充光。
    # 这一层的黑必须是真的黑 —— 手电筒照不到的地方要靠衰减掉进 AgX 的趾部，
    # 6 次反弹会把整间屋垫成一片均匀的灰（第一版就是这么灰的）。
    sc.cycles.max_bounces = 2
    sc.render.resolution_x, sc.render.resolution_y = w, h
    head = best_heading(rid)
    cam = cam_pano(loc=(0.0, 0.0, EYE), hfov=HFOV, vfov=VFOV, res=(w, h),
                   heading=head)
    bpy.context.view_layer.update()

    print("[f4] %-7s %-8s %-12s %.2f x %.2f x %.2f m   %d 扇门   朝向 %+.2f°" %
          (rid, info["kind"], G.ROOMS[rid][4], W, D, H, len(info["doors"]),
           head))

    marks = []
    for d in door_points(rid):
        ok, dist, blocker, hd = _visible((0.0, 0.0, EYE), d["p"])
        pxx, pyy, _ = project_px_pano(d["p"], cam=cam)
        ryaw = (pxx / w - 0.5) * HFOV
        rhalf = math.degrees(math.atan2(d["w"] / 2.0, max(dist, 0.3)))
        # 这扇门离接缝还有多少度。**这才是真判据** —— 不是"在不在画面里"，
        # 而是"整扇门有没有被劈成两半"。负数 = 被劈了，按钮就摆不成。
        seam = 180.0 - (abs(ryaw) + rhalf)
        if seam < 0.0:
            print("        !! 门 %s 被接缝切开了 %.1f°，按钮摆不了"
                  % (d["other"], -seam))
        marks.append(dict(other=d["other"], wall=d["wall"], w=d["w"],
                          seam=round(seam, 1),
                          dist=round(dist, 2), px=round(pxx * (PANO_W / w), 1),
                          py=round(pyy * (PANO_H / h), 1),
                          yaw=round(ryaw, 1), half=round(rhalf, 1), ok=ok))
        note = "看得见" if ok else "!! 被 %s 挡住(%.2f m)" % (blocker, hd)
        if blocker and blocker.startswith("frame:"):
            note = "看得见（射线打在门套上）"
        print("        门 -> %-7s %s墙  %5.2f m  方位%+7.1f°±%.0f°  x=%5.0f  %s"
              % (d["other"], d["wall"], dist, ryaw, rhalf,
                 pxx * (PANO_W / w), note))

    fill = _fill_mark(rid, cam, w, h)

    if do_render:
        render(("f4_preview/" if preview else "f4/") + rid)
    return dict(id=rid, kind=info["kind"], heading=head,
                size=info["size"], marks=marks, pano=[PANO_W, PANO_H],
                fill=fill)


ORDER = list(G.ROOMS)


def build_all(only=None, do_render=True, preview=False):
    import json
    out = []
    for rid in (only or ORDER):
        if rid not in G.ROOMS:
            print("[f4] !! 没有 %s 这间屋" % rid)
            continue
        try:
            out.append(shoot(rid, do_render=do_render, preview=preview))
        except Exception as e:                       # noqa: BLE001
            import traceback
            traceback.print_exc()
            print("[f4] !! %s 失败: %s" % (rid, e))
    p = os.path.join(_lib.RENDER, "f4", "_doors.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    old = []
    if os.path.exists(p):
        try:
            old = [r for r in json.load(open(p, encoding="utf-8"))
                   if r["id"] not in {o["id"] for o in out}]
        except Exception:                            # noqa: BLE001
            old = []
    with open(p, "w", encoding="utf-8") as f:
        json.dump(old + out, f, ensure_ascii=False, indent=1)
    print("[f4] 门坐标 -> %s（本轮 %d 间，累计 %d 间）"
          % (p, len(out), len(old) + len(out)))
    bad = [(r["id"], m["other"]) for r in out for m in r["marks"]
           if not m["ok"]]
    if bad:
        print("[f4] !! 有 %d 扇门被挡住了：%s" % (len(bad), bad))
    elif out:
        print("[f4] 本轮 %d 间屋的门全都看得见" % len(out))
    cut = [(r["id"], m["other"], m["seam"]) for r in out for m in r["marks"]
           if m.get("seam", 9) < 0]
    if cut:
        print("[f4] !! 有 %d 扇门被接缝切开：%s" % (len(cut), cut))
    # **把这一轮算出来的朝向打出来，好抄进 HEADING_LOCK**（理由见那儿）
    print("[f4] HEADING_LOCK = {%s}"
          % ", ".join('"%s": %.2f' % (r["id"], r["heading"]) for r in out))
    return out


print("[build_f4] 已载入。build_all() / shoot('rack2') / build_one('cell1')")
