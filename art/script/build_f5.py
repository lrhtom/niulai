# -*- coding: utf-8 -*-
"""
build_f5.py —— 5F 员工宿舍的 21 个点位，3D 建模 + 全景渲染

    D:/blender.exe -b --python art/script/headless.py -- f5
    D:/blender.exe -b --python art/script/headless.py -- f5 dream cine
    D:/blender.exe -b --python art/script/headless.py -- f5 preview      低采样小图，只看结构

几何唯一来源是 `floor5f_geom.py`。**一个尺寸都不许自己拍** —— 平面图、
手机地图、这批渲染三处必须是同一份数据，对不上就是三处打架。

## 跟 4F 那批的三点不同

### 1. 这一层是**亮的**

用户令 2026-09-04：「参考 2 楼点击式漫游」。2F 就是亮着的 —— 屋里有顶灯、
玩家靠画面本身认路，不靠手电筒。所以这里的灯回到**天花板上**，
每间屋自己有光；`build_f4` 那套"手电筒挂相机上、方向性交给 Godot 遮罩"
在这一层用不上，也不该用（宿舍楼晚上不会全黑，走廊灯是通宵的）。

曝光跟着回到 0：4F 压到 -0.55 是为了让"近亮远黑"落进 AgX 的趾部，
亮场再压就成了灰蒙蒙一片。

### 2. 门是**真的洞**（这条跟 4F 一样，跟 2F 不一样）

2F 的 `room_shell` 建四面实墙，门只是挂上去的门框 + 门扇。
点击式移动下**门就是按钮**，必须在画面里是个能看进去的洞，
"这儿能走"才能靠画面说，不用靠箭头说。所以墙照 4F 那样 `wall_run()` 分段砌：
洞两侧砌墩子、洞上头砌过梁，洞后面补一个 `blind()` 闷盒。

门洞净高降到 **2.10**（4F 是 2.45）—— 宿舍不是车间，过的是人不是料车。

### 3. 窗户是有的，外面是**路灯橙**

2F 那条「走廊外面全黑」的用户令针对的是**东走廊那面落地玻璃**：
二楼临街的玻璃透出街景，读起来像站在一楼。宿舍不一样 ——
寝室、梦境室、晾晒间、活动室都在外墙上，**开窗是这类房间的定义**，
封死之后它们就成了没有窗的仓库。

所以这一层分两路（`black_outside` 的 `skip` 参数）：

    通道 / 楼梯厅的外墙   照旧挡黑（长廊尽头透出街景一样出戏）
    住人的房间           留窗，外面架一盏 `street_light` 斜着打进来

冷白顶灯 + 应急绿 + 路灯橙，正好是本作的三光（memory/art-style-night-campus）。

## 相机

跟 2F/4F 完全一致：站在房间正中、眼高 1.62、等距柱状 2880x960、
水平 360 度 / 垂直 120 度。朝向（heading）由 `best_heading()` 挑，
挑完**必须锁进 HEADING_LOCK**，理由见那儿。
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

import floor5f_geom as G    # noqa: E402
importlib.reload(G)

# 宿舍比车间干净，比办公楼旧。B1/2F 用 1.0，4F 给到 1.35，这儿取中。
_kit.DIRTY = 1.15

# ---------------------------------------------------------------- 层高
## 结构层高是**一个数**（3.5 m），各房间的差别全是吊顶做出来的 ——
## 这跟 4F 那种"厂房本来就有高有低"不是一回事，别照抄理由。
H_SLAB = 3.5
H_ROOM = 2.8        # 寝室 / 盥洗 / 晾晒 / 茶水：住人的标准吊顶
H_COR = 2.6         # 通道：压低一档，长廊才有纵深
H_HEAD = 3.0        # 北带（洗衣房 / 宿管台 / 活动室）：公共空间抬高一点
H_CINE = 3.4        # 影厅：**吊顶被拆了**，露到接近结构底
H_DREAM = 3.1       # 梦境测试房：吊顶开了个洞给吊臂和线束
H_STAIR = 3.6       # 楼梯厅：本来就通到结构层高
H_ELE = 2.8

## 门洞净高。**宿舍门不是车间门**（4F 是 2.45）。
DOOR_H = 2.10
## 洞两侧的门套让出多少（米）。做门框用。
REVEAL = 0.055

_WROT = {"N": 0.0, "S": 180.0, "E": -90.0, "W": 90.0}


# ================================================================ 几何换算
def kind_of(rid):
    """这间屋归哪一类 —— 决定层高、地面、灯、往里塞什么。"""
    if rid.startswith("corn_") or rid.startswith("corm_"):
        return "corr"
    if rid in ("d01", "d02", "d03", "d04"):
        return "dorm"
    if rid in ("stw", "ste"):
        return "stair"
    return {"wash": "wash", "ele": "ele", "lobby": "lobby", "mess": "mess",
            "rec": "rec", "dream": "dream", "cine": "cine", "bath": "bath",
            "dry": "dry"}[rid]


HEIGHTS = {"corr": H_COR, "dorm": H_ROOM, "stair": H_STAIR, "wash": H_HEAD,
           "ele": H_ELE, "lobby": H_HEAD, "mess": H_ROOM, "rec": H_HEAD,
           "dream": H_DREAM, "cine": H_CINE, "bath": H_ROOM, "dry": H_ROOM}


def room_box(rid, h=None):
    """一间屋的 (W, D, H)，单位米。房间以自身中心为原点建。

    **平面图 y 轴向下、Blender y 轴向上**，进深取差的绝对值就行。
    """
    x0, y0, x1, y1 = G.rect(rid)
    if h is None:
        h = HEIGHTS[kind_of(rid)]
    return (round(x1 - x0, 3), round(y1 - y0, 3), h)


def doors_of(rid):
    """这间屋的每扇门，换算到**房间局部坐标**。跟 build_f2/build_f4 同一套。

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


def exterior_spans(rid):
    """这间屋的哪些墙段是**外墙**（另一侧没有别的房间）。

    返回 [(wall, lo, hi)]，lo..hi 是沿墙方向的**局部坐标**，跟 `doors_of()`
    的 `at` 同一套。抄 `build_f2.exterior_spans`，一个字没改 ——
    5F 的轮廓有两个天井凹口，手写外墙表必然漏掉它们。
    """
    x0, y0, x1, y1 = G.rect(rid)
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    eps = 1e-6
    walls = {
        "N": (y0, (x0, x1), lambda t: t - cx),
        "S": (y1, (x0, x1), lambda t: t - cx),
        "W": (x0, (y0, y1), lambda t: -(t - cy)),
        "E": (x1, (y0, y1), lambda t: -(t - cy)),
    }
    out = []
    for wall, (fixed, (lo, hi), to_local) in walls.items():
        covered = []
        for other in G.ROOMS:
            if other == rid:
                continue
            ox0, oy0, ox1, oy1 = G.rect(other)
            if wall == "N" and abs(oy1 - fixed) < eps:
                a, b = max(lo, ox0), min(hi, ox1)
            elif wall == "S" and abs(oy0 - fixed) < eps:
                a, b = max(lo, ox0), min(hi, ox1)
            elif wall == "W" and abs(ox1 - fixed) < eps:
                a, b = max(lo, oy0), min(hi, oy1)
            elif wall == "E" and abs(ox0 - fixed) < eps:
                a, b = max(lo, oy0), min(hi, oy1)
            else:
                continue
            if b - a > eps:
                covered.append((a, b))
        covered.sort()
        t = lo
        for a, b in covered:
            if a - t > 0.05:
                out.append((wall, to_local(t), to_local(a)))
            t = max(t, b)
        if hi - t > 0.05:
            out.append((wall, to_local(t), to_local(hi)))
    return [(w, min(a, b), max(a, b)) for w, a, b in out]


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


def wall_run(g, M, wall, W, D, H, holes, key="concrete", t=0.13, win=None):
    """砌一面**带洞**的墙。holes = [(中心 u, 净宽)]；`win` = (lo, hi) 是窗洞。

    **不用布尔挖洞**：布尔求解失败时 Blender 会静默输出原网格 ——
    表现是"某面墙上的门消失了"，而且不报错。分段砌是纯加法，
    砌出来什么样一眼就能验，射线自检也真的会去验。

    ## 窗也是真洞（2026-09-05 补的）

    在这之前窗户**根本没在墙上开口** —— `window()` 只是把一片玻璃贴在
    实心墙的内表面上。渲出来是"一块挂在瓷砖墙前面的大玻璃"，透过它看见的
    还是瓷砖（洗衣房那张全尺寸图上一眼看出来），而窗外那盏 420 W 的路灯
    一个光子也进不来。

    窗洞跟门洞一样先整段留空，再补两条带：窗台以下砌一条、窗楣以上砌一条。
    """
    lo, hi = _span(wall, W, D)
    hs = sorted((c - w / 2.0 - REVEAL, c + w / 2.0 + REVEAL) for c, w in holes)
    ws = [(win[0], win[1])] if win else []
    segs = []
    t0 = lo
    for a, b in sorted(hs + ws):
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
    for i, (a, b) in enumerate(hs):
        top = min(DOOR_H, H - 0.10)
        if H - top > 0.02:
            _wbox("w%s_l%d" % (wall, i), g, M, wall, W, D,
                  ((b - a) / 2.0, t / 2.0, (H - top) / 2.0),
                  at=(a + b) / 2.0, n=-t / 2.0, z=(H + top) / 2.0, key=key)
    for i, (a, b) in enumerate(ws):
        _wbox("w%s_ws%d" % (wall, i), g, M, wall, W, D,
              ((b - a) / 2.0, t / 2.0, SILL / 2.0),
              at=(a + b) / 2.0, n=-t / 2.0, z=SILL / 2.0, key=key)
        if H - HEAD > 0.02:
            _wbox("w%s_wh%d" % (wall, i), g, M, wall, W, D,
                  ((b - a) / 2.0, t / 2.0, (H - HEAD) / 2.0),
                  at=(a + b) / 2.0, n=-t / 2.0, z=(H + HEAD) / 2.0, key=key)
    return len(segs)


def door_frame(g, M, d, W, D, key="alu_dark"):
    """门套 + 地上那道门槛条。

    **宿舍门套不是工厂的安全黄**（4F 用 accent2）：这一层是亮的，
    不需要靠荧光色在黑里找门。深色阳极氧化铝的门套配白墙，
    对比度本来就够，而且那才是宿舍楼该有的样子。
    """
    wall, at, w = d["wall"], d["at"], d["w"]
    nm = "dr_" + d["other"]
    h = DOOR_H
    for sx in (-1, 1):
        _wbox(nm + "_j%d" % sx, g, M, wall, W, D, (0.040, 0.070, h / 2.0),
              at=at, u=sx * (w / 2.0 + REVEAL - 0.040), n=0.02, z=h / 2.0,
              key=key)
    _wbox(nm + "_head", g, M, wall, W, D,
          (w / 2.0 + REVEAL, 0.070, 0.040), at=at, n=0.02, z=h - 0.040,
          key=key)
    _wbox(nm + "_sill", g, M, wall, W, D,
          (w / 2.0 + REVEAL, 0.085, 0.005), at=at, n=0.02, z=0.005,
          key="alu")
    return nm


def blind(g, M, d, W, D, depth=3.0, key="black", lit=0.0, gl=None,
          floor_key="floor", wall_key=None):
    """门洞后面那间**闷盒**。

    不补的话洞里透出的是世界背景（一片死平的环境色），读作"墙上有块布"。
    补一个暗盒子之后洞里是**有深度的黑**，这正是"隔壁还有屋子"该有的样子。

    ## `lit` 是 2026-09-05 加的，起因是用户说图太空

    原来所有闷盒一律纯黑。**门关着的时候无所谓**（根本看不见），但只要门是
    开着的 —— 走廊之间那几个 2.6 米的敞口、半开的房门、防火门上那块观察窗
    —— 洞里就是一块纯黑的方，整条走廊读起来像一排挖穿的洞，不像一栋楼。

    `lit > 0` 时闷盒改成「隔壁那间亮着灯」：侧墙用白墙材、地用本屋的地材，
    盒子里丢两盏点光源。光会顺着洞漏进本屋 —— **这是要的**，
    对面亮着的走廊本来就该在门口的地上洒一滩。
    """
    wall, at, w = d["wall"], d["at"], d["w"]
    nm = "bl_" + d["other"]
    hw = w / 2.0 + 0.5
    hh = DOOR_H / 2.0 + 0.4
    side = wall_key or key
    for sx in (-1, 1):
        _wbox(nm + "_s%d" % sx, g, M, wall, W, D, (0.06, depth / 2.0, hh),
              at=at, u=sx * hw, n=-depth / 2.0 - 0.13, z=hh, key=side)
    _wbox(nm + "_t", g, M, wall, W, D, (hw, depth / 2.0, 0.06),
          at=at, n=-depth / 2.0 - 0.13, z=hh * 2, key=side)
    _wbox(nm + "_b", g, M, wall, W, D, (hw, depth / 2.0, 0.06),
          at=at, n=-depth / 2.0 - 0.13, z=-0.06, key=floor_key)
    _wbox(nm + "_e", g, M, wall, W, D, (hw, 0.06, hh),
          at=at, n=-depth - 0.13, z=hh, key=key)
    if lit > 0.0 and gl is not None:
        # 灯藏在洞口**里面**：从屋里看不见灯具本身，只看见被照亮的地和侧墙。
        # 摆在洞口平面上的话，全景图上就是一颗刺眼的白点。
        for k, dd in enumerate((0.9, min(depth - 0.4, 2.4))):
            if dd < 0.5:
                continue
            point("%s_lt%d" % (nm, k),
                  _wp(wall, W, D, at, n=-0.13 - dd, z=DOOR_H - 0.35),
                  energy=lit * (1.0 if k == 0 else 0.7),
                  color=(0.92, 0.95, 1.00), radius=0.16, collection=gl)
    return nm


# ================================================================ 门扇
## 用户令 2026-09-05：「有门框的地方要有门」。
##
## 在这之前，这一层每个门洞都只有门套 + 后面一个黑盒子 —— 渲出来一条走廊上
## 四个黑方块，读起来是**没盖完的毛坯楼**，不是有人住的宿舍。
##
## 门扇厚 / 门扇比洞窄多少 / 超过多宽做对开。
## **1.15 这个门槛全楼一致**（`f2_west.door_on`、`f2_east.door_fill` 都是它）：
## 同一栋楼里 1.4 米的洞在二楼是对开双扇、在五楼却是一扇 1.34 的巨门，那是穿帮。
LEAF_T = 0.042
LEAF_GAP = 0.050
DOUBLE_MIN = 1.15
## 门扇在墙厚里的位置（`_wp` 的 n，正数朝屋里）。墙占 n 属于 [-0.13, 0]，
## -0.060 = 门扇缩在门套后面 6 厘米，正好留出一圈门套的阴影。
LEAF_N = -0.060
## 常开防火门被吸住时开多大。**不取 90 度** —— 90 度的门扇正好垂直于墙，
## 在等距柱状全景上是一条没有厚度的竖线；78 度还看得见门扇的正面，读得出是门。
HOLD = 78.0

_INTO = {"N": (0.0, -1.0), "S": (0.0, 1.0), "E": (-1.0, 0.0), "W": (1.0, 0.0)}


def _leaf(g, M, wall, W, D, at, w, h=None, ajar=0.0, hinge=-1, key="white",
          n=LEAF_N, style="swing", vision=False, bar=False, louvre=False,
          plate=False, closer=False, name="lf"):
    """一扇门扇（能半开）。

    `ajar` 正数 = 往**屋里**开，负数 = 往门洞那边开。负数是给「同一扇门在
    隔壁那间屋里」用的：门物理上只往一边开，渲哪一侧都得是同一个开法，
    不然玩家从走廊看是开的、走进去看却是关的。
    `hinge` -1 铰在 -u 那侧、+1 铰在 +u 那侧。
    """
    h = DOOR_H if h is None else h
    s = 1.0 if hinge < 0 else -1.0
    ph = math.radians(ajar)
    uh = at - s * w / 2.0                       # 铰链在墙上的位置
    uc = uh + s * (w / 2.0) * math.cos(ph)      # 门扇中心沿墙走多远
    nc = n + (w / 2.0) * math.sin(ph)           # 门扇中心离墙面多远（+ 朝屋里）
    du, dn = s * math.cos(ph), math.sin(ph)
    if wall == "N":
        dx, dy = du, -dn
    elif wall == "S":
        dx, dy = du, dn
    elif wall == "E":
        dx, dy = -dn, du
    else:                                       # "W"
        dx, dy = dn, du
    rz = math.degrees(math.atan2(dy, dx))
    cx, cy, _z = _wp(wall, W, D, uc, n=nc)
    R = (0.0, 0.0, rz)

    # 门扇自己的两个方向：沿门扇 (ax, ay)、门扇正面法线 (fx, fy)。
    # **法线不能只由 rz 推**：N 墙和 S 墙关着的时候 rz 都是 0，但「屋里」
    # 在相反的两边。所以先取垂线，再按这面墙的朝里方向定符号。
    ax, ay = dx, dy
    fx, fy = dy, -dx
    ix, iy = _INTO[wall]
    if fx * ix + fy * iy < 0.0:
        fx, fy = -fx, -fy

    def P(u=0.0, f=0.0, z=0.0):
        """门扇局部坐标 -> 世界。u 沿门扇、f 沿正面法线、z 竖直。"""
        return (cx + ax * u + fx * f, cy + ay * u + fy * f, z)

    box(name, (w / 2.0, LEAF_T / 2.0, h / 2.0 - 0.008), loc=P(0, 0, h / 2.0),
        rot=R, material=M[key], collection=g, bevel=0.004)
    # 踢脚护板：门下半截被鞋踢了十年，宿舍门一定有
    box(name + "_k", (w / 2.0 - 0.02, LEAF_T / 2.0 + 0.005, 0.10),
        loc=P(0, 0, 0.175), rot=R, material=M["alu_dark"], collection=g)
    # 合页：三片，铰的那一侧
    for hz in (0.30, h * 0.5, h - 0.30):
        cyl(name + "_hg%d" % int(hz * 100), r=0.017, h=0.095,
            loc=P(s * (w / 2.0 - 0.012), -LEAF_T * 0.5, hz),
            material=M["steel"], collection=g, verts=8)

    if style == "fire":
        # 观察窗：一条竖的长方窗。防火门上这块玻璃是它跟房门最大的区别。
        if vision:
            box(name + "_vf", (0.105, LEAF_T / 2.0 + 0.006, 0.34),
                loc=P(w * 0.16, 0, 1.50), rot=R, material=M["alu_dark"],
                collection=g)
            box(name + "_v", (0.082, LEAF_T / 2.0 + 0.012, 0.315),
                loc=P(w * 0.16, 0, 1.50), rot=R, material=M["glass_dark"],
                collection=g)
        if bar:                                  # 推杆
            cyl(name + "_bar", r=0.019, h=w * 0.78, rot=(0, 90, rz),
                loc=P(0, 0.052, 1.04), material=M["alu"], collection=g,
                verts=10)
            for sb in (-1, 1):
                box(name + "_bb%d" % sb, (0.035, 0.052, 0.045),
                    loc=P(sb * w * 0.36, 0.026, 1.04), rot=R,
                    material=M["alu_dark"], collection=g)
        else:
            cyl(name + "_h", r=0.014, h=0.22, rot=(90, 0, rz),
                loc=P(-s * (w / 2.0 - 0.11), 0.048, 1.04),
                material=M["steel"], collection=g, verts=10)
        # 那块红色的「常闭」圆牌。**不刻字**（memory/ui-text-label-i18n），
        # 一块红圆片在白门上已经把意思说完了。
        cyl(name + "_sg", r=0.055, h=0.004, rot=(90, 0, rz),
            loc=P(0, 0.028, 1.82), material=M["red"], collection=g, verts=18)
    else:
        # ---- 房门：两块凸线脚拼板 + 执手 + 门牌 + 猫眼
        for k, (z0, z1) in enumerate(((0.42, 1.02), (1.16, 1.86))):
            zc, zh = (z0 + z1) / 2.0, (z1 - z0) / 2.0
            uw = w / 2.0 - 0.10
            if uw < 0.08:
                continue
            for sb in (-1, 1):                   # 竖线脚
                box("%s_m%dv%d" % (name, k, sb), (0.022, 0.008, zh),
                    loc=P(sb * uw, LEAF_T / 2.0 + 0.006, zc), rot=R,
                    material=M[key], collection=g, bevel=0.003)
            for sb in (-1, 1):                   # 横线脚
                box("%s_m%dh%d" % (name, k, sb), (uw, 0.008, 0.022),
                    loc=P(0, LEAF_T / 2.0 + 0.006, zc + sb * zh), rot=R,
                    material=M[key], collection=g, bevel=0.003)
        # 执手 + 面板
        hu = -s * (w / 2.0 - 0.085)
        box(name + "_esc", (0.032, 0.010, 0.075),
            loc=P(hu, LEAF_T / 2.0, 1.04), rot=R, material=M["alu_dark"],
            collection=g, bevel=0.006)
        cyl(name + "_hs", r=0.016, h=0.045, rot=(90, 0, rz),
            loc=P(hu, 0.040, 1.04), material=M["alu_dark"], collection=g,
            verts=10)
        cyl(name + "_h", r=0.011, h=0.115, rot=(0, 90, rz),
            loc=P(hu + s * 0.050, 0.060, 1.04), material=M["alu_dark"],
            collection=g, verts=10)
        if plate:                                # 门牌（**不刻字**，见上）
            box(name + "_pl", (0.075, 0.006, 0.048),
                loc=P(0, LEAF_T / 2.0, 1.72), rot=R, material=M["alu"],
                collection=g, bevel=0.004)
            box(name + "_pl2", (0.058, 0.004, 0.032),
                loc=P(0, LEAF_T / 2.0 + 0.005, 1.72), rot=R,
                material=M["alu_dark"], collection=g)
            cyl(name + "_pe", r=0.010, h=0.012, rot=(90, 0, rz),
                loc=P(0, LEAF_T / 2.0, 1.50), material=M["brass"],
                collection=g, verts=10)          # 猫眼
    if louvre:                                   # 门下百叶（盥洗 / 晾晒）
        for i in range(4):
            box("%s_lv%d" % (name, i), (w / 2.0 - 0.12, 0.012, 0.020),
                loc=P(0, LEAF_T / 2.0 - 0.004, 0.36 + i * 0.055),
                rot=(24, 0, rz), material=M["alu_dark"], collection=g)
    if closer:                                   # 闭门器：一个盒子 + 一根臂
        box(name + "_cl", (0.11, 0.038, 0.032),
            loc=P(s * (w / 2.0 - 0.20), 0.055, h - 0.12), rot=R,
            material=M["alu_dark"], collection=g, bevel=0.006)
        box(name + "_cla", (0.16, 0.014, 0.012),
            loc=P(s * (w / 2.0 - 0.38), 0.070, h - 0.08), rot=R,
            material=M["alu_dark"], collection=g)
    return name


def door_fill(g, M, wall, W, D, at, w, h=None, ajar=0.0, key="white",
              style="swing", vision=False, bar=False, louvre=False,
              plate=False, closer=False, name="lf"):
    """**把一个门洞填满**。净宽超过 `DOUBLE_MIN` 做对开双扇，否则单扇。

    对开时**两扇一起开**（各自铰在自己那边的门套上），不是 `f2_east.door_fill`
    那种「只开一扇」—— 走廊上的常开防火门就是两扇都被吸开、贴着两侧站着。
    """
    ww = w - LEAF_GAP
    kw = dict(h=h, key=key, style=style, vision=vision, bar=bar,
              louvre=louvre, plate=plate, closer=closer)
    if ww > DOUBLE_MIN:
        half = ww / 2.0 - 0.008
        _leaf(g, M, wall, W, D, at - half / 2.0 - 0.008, half, ajar=ajar,
              hinge=-1, name=name + "_a", **kw)
        _leaf(g, M, wall, W, D, at + half / 2.0 + 0.008, half, ajar=ajar,
              hinge=1, name=name + "_b", **kw)
        return 2
    _leaf(g, M, wall, W, D, at, ww, ajar=ajar, hinge=-1, name=name, **kw)
    return 1


# ---------------------------------------------------------------- 电梯门
## 电梯洞口是 1.6 米（跟 2F/3F/4F 同一份几何），但**真的轿门只有 1.10**。
## 差出来的 0.25 x 2 做成不锈钢门套 —— 电梯口本来就是这么收边的，
## 而且门套一上，那个洞立刻从「墙上一个方口」变成「这儿是电梯」。
LIFT_W = 1.10
LIFT_H = 2.02


def lift_doors(g, gl, M, d, W, D, side="hall"):
    """电梯门（用户令 2026-09-05：「电梯有电梯门」）。

    `side="hall"` 是从宿管台看过去的**厅门**：门套 + 两扇对开滑门 + 呼梯按钮
    + 门头那块楼层显示。`side="car"` 是**轿门**，从轿厢里看，多一条门机导轨。

    ## 为什么不做成开着的

    做成开着 = 一个亮着的方洞，跟原来那个黑洞在读法上是一回事（「这儿是空的」）。
    关着的不锈钢门 + 一颗亮着的呼梯灯才是**能按的东西** —— 而它在 Godot 那边
    正好是「离开这一层」那颗按钮，门扇本身就是按钮的底板。
    """
    wall, at, w = d["wall"], d["at"], d["w"]
    nm = "dr_" + d["other"] + "_lift"
    sidew = max(0.06, (w - LIFT_W) / 2.0)
    # ---- 不锈钢门套：两侧 + 门头，往屋里凸 2 厘米压出一道阴影
    for sx in (-1, 1):
        _wbox(nm + "_j%d" % sx, g, M, wall, W, D,
              (sidew / 2.0, 0.035, LIFT_H / 2.0 + 0.06),
              at=at, u=sx * (LIFT_W + sidew) / 2.0, n=0.018,
              z=LIFT_H / 2.0 + 0.06, key="alu", bevel=0.006)
    _wbox(nm + "_hd", g, M, wall, W, D, (w / 2.0, 0.035, 0.09),
          at=at, n=0.018, z=LIFT_H + 0.09, key="alu", bevel=0.006)
    # 门头以上补一块深色板，一直顶到门洞过梁 —— 不补就露出后面的闷盒
    top = DOOR_H - (LIFT_H + 0.18)
    if top > 0.02:
        _wbox(nm + "_up", g, M, wall, W, D, (w / 2.0, 0.020, top / 2.0),
              at=at, n=0.010, z=LIFT_H + 0.18 + top / 2.0, key="alu_dark")
    # ---- 两扇滑门：中间留一条缝，缝里是黑的（井道）
    for sx in (-1, 1):
        _wbox(nm + "_lf%d" % sx, g, M, wall, W, D,
              (LIFT_W / 4.0 - 0.005, 0.022, LIFT_H / 2.0),
              at=at, u=sx * (LIFT_W / 4.0 + 0.005), n=-0.048,
              z=LIFT_H / 2.0, key="alu", bevel=0.003)
        # 门扇上那道竖向压筋，不锈钢门一眼认出来靠它
        _wbox(nm + "_rb%d" % sx, g, M, wall, W, D,
              (0.008, 0.026, LIFT_H / 2.0 - 0.10),
              at=at, u=sx * LIFT_W * 0.36, n=-0.048, z=LIFT_H / 2.0,
              key="alu_dark")
    _wbox(nm + "_gap", g, M, wall, W, D, (0.006, 0.014, LIFT_H / 2.0),
          at=at, n=-0.052, z=LIFT_H / 2.0, key="black")
    # ---- 地坎 + 滑槽
    _wbox(nm + "_sill", g, M, wall, W, D, (LIFT_W / 2.0 + 0.02, 0.075, 0.008),
          at=at, n=-0.055, z=0.008, key="alu")
    for k, dnn in enumerate((-0.028, 0.028)):
        _wbox(nm + "_gr%d" % k, g, M, wall, W, D,
              (LIFT_W / 2.0 + 0.01, 0.008, 0.006),
              at=at, n=-0.055 + dnn, z=0.016, key="black")
    if side == "hall":
        # 呼梯盒：一块竖的不锈钢面板 + 上下两颗按钮，**上行那颗是亮的**
        cu = w / 2.0 + 0.24
        _wbox(nm + "_cp", g, M, wall, W, D, (0.055, 0.010, 0.105),
              at=at, u=cu, n=0.014, z=1.16, key="alu", bevel=0.006)
        for k, (dz, lit) in enumerate(((0.036, True), (-0.036, False))):
            _wbox(nm + "_cb%d" % k, g, M, wall, W, D, (0.020, 0.006, 0.020),
                  at=at, u=cu, n=0.024, z=1.16 + dz,
                  key="amber" if lit else "plastic_d", bevel=0.004)
        point(nm + "_cglow", _wp(wall, W, D, at, u=cu, n=0.10, z=1.20),
              energy=1.6, color=(1.00, 0.66, 0.24), radius=0.05,
              collection=gl)
        # 门头楼层显示：深底 + 一段红色数码管的光
        _wbox(nm + "_ind", g, M, wall, W, D, (0.22, 0.020, 0.095),
              at=at, n=0.020, z=LIFT_H + 0.30, key="alu_dark", bevel=0.006)
        _wbox(nm + "_seg", g, M, wall, W, D, (0.155, 0.006, 0.055),
              at=at, n=0.032, z=LIFT_H + 0.30, key="led_red")
        # 到站灯：门头一侧一颗小圆片
        _wbox(nm + "_lan", g, M, wall, W, D, (0.030, 0.008, 0.030),
              at=at, u=-w / 2.0 + 0.10, n=0.024, z=LIFT_H + 0.30,
              key="plastic_d")
    else:
        # 轿门：门机导轨 + 门扇前缘的胶条（关门时夹人的那条）
        _wbox(nm + "_trk", g, M, wall, W, D,
              (LIFT_W / 2.0 + 0.16, 0.055, 0.045),
              at=at, n=-0.045, z=LIFT_H + 0.09, key="alu_dark")
        for sx in (-1, 1):
            _wbox(nm + "_sf%d" % sx, g, M, wall, W, D,
                  (0.012, 0.026, LIFT_H / 2.0 - 0.02),
                  at=at, u=sx * 0.014, n=-0.048, z=LIFT_H / 2.0,
                  key="plastic_d")
    return nm


# ---------------------------------------------------------------- 每扇门长什么样
## 手动指定某几扇门是**半开**的（度数 = 往那间屋里开多少）。
##
## 全关着的一层楼太整齐了 —— 宿舍楼晚上一定有几扇门是虚掩的。
## 半开的门还有一个用处：透出对面屋里的光，走廊上就多一块亮斑。
##
## key 是 `(a, b)` 的**有序对**：门往 a 那间屋里开。
AJAR = {
    ("dry", "corm_e"): 30.0,        # 晾晒间：屋里太潮，门常年被顶着
    ("bath", "corm_e"): 16.0,       # 盥洗室
    ("d03", "corn_e"): 22.0,        # 503：人没回来，门虚掩着
    ("rec", "mess"): 34.0,          # 活动室和茶水间之间那扇小门
}


def _is_corr(rid):
    return rid.startswith("corn_") or rid.startswith("corm_")


def _swing_into(a, b):
    """常开门的门扇物理上待在哪一间。**按面积挑大的那间**，同面积按 id。

    要一条定死的规则，不能两边各按各的：门扇是真的占地方的，走廊这头看是
    开的、走过去看却是关的，一眼假。挑大的那间是因为门扇开到 78 度会伸进屋里
    将近一个门宽 —— 摆进窄的那间会怼到相机脸上（实测：宿管台那扇 2.4 米的门
    甩进 3.2 米深的北通道，门扇尖离相机只剩 0.4 米，在全景上糊掉整整三分之一
    画幅）。
    """
    def area(r):
        x0, y0, x1, y1 = G.rect(r)
        return (x1 - x0) * (y1 - y0)
    if abs(area(a) - area(b)) < 1e-6:
        return min(a, b)
    return a if area(a) > area(b) else b


def door_style(rid, other, w):
    """从 `rid` 这间屋看过去，通往 `other` 的这扇门该怎么建。

    返回 dict(kind, ajar, ...)。`kind`:
        "lift"  电梯门        "fire"  防火门        "swing" 房门
    """
    a, b = rid, other
    if "ele" in (a, b):
        return dict(kind="lift")
    stair = {"stw", "ste"}
    # **常开防火门**：只在**走廊与走廊之间**那几个 2.6 米的敞口。
    # 真实的宿舍楼一定装，而且一定是被人拿灭火器顶开的。
    #
    # **不含宿管台到走廊那扇**（2026-09-05 实测退回来的）：那扇门开在走廊的
    # 长边墙上，门扇甩出来是横着拦在 3.2 米宽的走廊里；走廊之间那几扇开在
    # 横墙上，门扇是**顺着**走廊站的，正好贴到两侧墙根，那才是真实的样子。
    if _is_corr(a) and _is_corr(b):
        into = _swing_into(a, b)
        return dict(kind="fire", ajar=(HOLD if into == a else -HOLD),
                    key="white", vision=True, bar=False, closer=True)
    if {a, b} == {"lobby", "corn_c"}:
        return dict(kind="fire", ajar=0.0, key="white", vision=True,
                    bar=True, closer=True)
    if (a in stair) or (b in stair):
        return dict(kind="fire", ajar=0.0, key="white", vision=True,
                    bar=True, closer=True)
    st = dict(kind="swing", ajar=0.0, key="oak", plate=True,
              closer=_is_corr(a) or _is_corr(b))
    if a in ("bath", "dry") or b in ("bath", "dry"):
        st["key"] = "white"
        st["louvre"] = True
    if a == "cine" or b == "cine":
        st["key"] = "alu_dark"           # 影厅：跟屋里的黑一套
    if a == "dream" or b == "dream":
        st["key"] = "clean"              # 梦境测试房：医疗级的白
    for (ra, rb), deg in AJAR.items():
        if {ra, rb} == {a, b}:
            st["ajar"] = deg if ra == a else -deg
    return st


def hang_doors(g, gl, M, rid, W, D, ds):
    """把这间屋每个门洞该有的门装上。**一个洞都不许空着**。"""
    n = 0
    for d in ds:
        st = door_style(rid, d["other"], d["w"])
        nm = "dr_%s_lf" % d["other"]
        if st["kind"] == "lift":
            lift_doors(g, gl, M, d, W, D,
                       side=("car" if rid == "ele" else "hall"))
        else:
            door_fill(g, M, d["wall"], W, D, d["at"], d["w"],
                      ajar=st.get("ajar", 0.0), key=st.get("key", "white"),
                      style=("fire" if st["kind"] == "fire" else "swing"),
                      vision=st.get("vision", False), bar=st.get("bar", False),
                      louvre=st.get("louvre", False),
                      plate=st.get("plate", False),
                      closer=st.get("closer", False), name=nm)
        n += 1
    return n


def shell(g, M, rid, floor="floor", wall="white", ceil="perf", gl=None):
    """一间屋的完整外壳：地 + 顶 + 四面带洞的墙 + 闷盒 + 门套 + **门扇**。"""
    W, D, H = room_box(rid)
    t = 0.13
    box("floor", (W / 2 + t, D / 2 + t, t / 2), loc=(0, 0, -t / 2),
        material=M[floor], collection=g)
    box("ceiling", (W / 2 + t, D / 2 + t, t / 2), loc=(0, 0, H + t / 2),
        material=M[ceil], collection=g)
    ds = doors_of(rid)
    wspan = window_span(rid)
    for w4 in ("N", "S", "E", "W"):
        holes = [(d["at"], d["w"]) for d in ds if d["wall"] == w4]
        win = (wspan[1], wspan[2]) if (wspan and wspan[0] == w4) else None
        wall_run(g, M, w4, W, D, H, holes, key=wall, t=t, win=win)
    for d in ds:
        st = door_style(rid, d["other"], d["w"])
        # 闷盒亮不亮，看这扇门**看不看得进去**：全关的门后面点灯是白费，
        # 常开 / 半开 / 带观察窗的才需要「对面亮着」。
        see = (abs(st.get("ajar", 0.0)) > 4.0 or st.get("vision", False))
        blind(g, M, d, W, D,
              depth=(6.4 if abs(st.get("ajar", 0.0)) > 40.0 else 3.2),
              lit=(22.0 if see and st["kind"] != "lift" else 0.0), gl=gl,
              key=("black" if st["kind"] == "lift" else "concrete"),
              wall_key="white", floor_key=floor)
        door_frame(g, M, d, W, D)
    hang_doors(g, gl, M, rid, W, D, ds)
    return ds


# ================================================================ 窗和外面
## 哪几类房间**开窗**。理由见文件头第 3 条。
GLAZED_KINDS = {"dorm", "dream", "dry", "rec", "wash", "mess"}
## 窗台高 / 窗顶高（米）。宿舍窗台 0.9，是人靠着看外面的高度。
SILL, HEAD = 0.90, 2.25


def black_outside(g, M, rid, gap=0.45, thick=0.30, over=3.0, skip=()):
    """把这间屋**外墙以外**挡成纯黑。`skip` 里的墙（"N"/"S"/"E"/"W"）不挡。

    抄 `build_f2.black_outside`，多了 `skip` —— 开窗的那面墙不能挡，
    挡了路灯就照不进来，窗外是一块死黑，读作"窗户是画上去的"。
    """
    if "f5_void" not in M:
        M["f5_void"] = mat("f5_void", base=(0.0, 0.0, 0.0), rough=1.0,
                           spec=0.0)
    W, D, H = room_box(rid)
    n = 0
    for wall, lo, hi in exterior_spans(rid):
        if wall in skip:
            continue
        half = (hi - lo) / 2.0 + over
        mid = (lo + hi) / 2.0
        if wall in ("N", "S"):
            y = (D / 2.0 + gap) * (1 if wall == "N" else -1)
            box("void_%s_%d" % (wall, n), (half, thick, H / 2.0 + over),
                loc=(mid, y, H / 2.0), material=M["f5_void"], collection=g)
        else:
            x = (W / 2.0 + gap) * (1 if wall == "E" else -1)
            box("void_%s_%d" % (wall, n), (thick, half, H / 2.0 + over),
                loc=(x, mid, H / 2.0), material=M["f5_void"], collection=g)
        n += 1
    return n


def best_window_wall(rid):
    """挑一段最长的外墙开窗，返回 (wall, lo, hi)；没有外墙就返回 None。

    **只挑一面**：宿舍每间屋朝外的墙本来就只有一面，
    两面都开的话屋里会亮得像玻璃盒子，夜里的压迫感就没了。
    """
    spans = exterior_spans(rid)
    if not spans:
        return None
    best = max(spans, key=lambda s: s[2] - s[1])
    return best if best[2] - best[1] > 1.6 else None


## 一段窗最长多少米。**必须封顶**：`best_window_wall` 挑的是最长的一段外墙，
## 洗衣房那面北墙有 10.5 m，不封顶就是一条 9.8 米长的玻璃带 ——
## 宿舍楼不会这么开窗，而且那面墙从此再也放不下别的东西（2026-09-05 收的）。
WIN_MAX = 5.4


def window_span(rid):
    """这间屋的窗**最终**落在哪一段墙上（已含两头让开和 WIN_MAX 封顶）。

    `shell()` 拿它开洞、`window()` 拿它装玻璃 —— **必须是同一段**。
    各算各的迟早出现"玻璃比洞宽"或者"洞在东头、玻璃在西头"。
    """
    if kind_of(rid) not in GLAZED_KINDS:
        return None
    span = best_window_wall(rid)
    if span is None:
        return None
    wall, lo, hi = span
    lo, hi = lo + 0.35, hi - 0.35            # 两头各让开一点，别贴着转角
    if hi - lo > WIN_MAX:                    # 太长就取中间一段
        mid = (lo + hi) / 2.0
        lo, hi = mid - WIN_MAX / 2.0, mid + WIN_MAX / 2.0
    if hi - lo < 1.2:
        return None
    return (wall, lo, hi)


def window(g, gl, M, rid, span, n_bay=None, lamp=True):
    """一段窗：玻璃 + 竖挺 + 窗套 + 窗台板，外面架一盏路灯斜着照进来。

    `span` 由 `window_span()` 给，**这儿不再做任何收缩** —— 墙上的洞是照
    同一段开的，再缩一次玻璃就比洞小一圈，四周露出墙芯的断面。
    """
    W, D, _H = room_box(rid)
    wall, lo, hi = span
    axis = "x" if wall in ("E", "W") else "y"
    sgn = 1.0 if wall in ("N", "E") else -1.0
    # **玻璃装在墙厚正中**，不是贴内表面：墙现在真的开了洞（`wall_run` 的
    # `win`），玻璃贴在洞口内沿的话洞两侧的墙芯会露出来，看着像玻璃是后补的。
    fixed = ((W / 2.0 if wall == "E" else -W / 2.0) if wall in ("E", "W") else
             (D / 2.0 if wall == "N" else -D / 2.0)) + sgn * 0.065
    # glazing 的 axis="x" 表示"窗在 x=fixed 的竖直面上、沿 y 展开"
    if wall in ("E", "W"):
        glazing(g, M, fixed, lo, hi, SILL, HEAD, axis="x",
                mull=(hi - lo) / max(1, n_bay or 3), dark=True)
        box("sill", (0.10, (hi - lo) / 2, 0.03),
            loc=(fixed - 0.10 * (1 if wall == "E" else -1), (lo + hi) / 2,
                 SILL - 0.03), material=M["ply"], collection=g)
    else:
        glazing(g, M, fixed, lo, hi, SILL, HEAD, axis="y",
                mull=(hi - lo) / max(1, n_bay or 3), dark=True)
        box("sill", ((hi - lo) / 2, 0.10, 0.03),
            loc=((lo + hi) / 2, fixed - 0.10 * (1 if wall == "N" else -1),
                 SILL - 0.03), material=M["ply"], collection=g)
    # 窗套：洞口四边收一圈深色铝，跟门套是同一套语言
    for zz in (SILL, HEAD):
        if wall in ("E", "W"):
            box("wfr_h%d" % int(zz * 100), (0.075, (hi - lo) / 2 + 0.05, 0.028),
                loc=(fixed, (lo + hi) / 2, zz), material=M["alu_dark"],
                collection=g)
        else:
            box("wfr_h%d" % int(zz * 100), ((hi - lo) / 2 + 0.05, 0.075, 0.028),
                loc=((lo + hi) / 2, fixed, zz), material=M["alu_dark"],
                collection=g)
    for uu in (lo, hi):
        if wall in ("E", "W"):
            box("wfr_v%d" % int(uu * 100), (0.075, 0.028, (HEAD - SILL) / 2),
                loc=(fixed, uu, (SILL + HEAD) / 2), material=M["alu_dark"],
                collection=g)
        else:
            box("wfr_v%d" % int(uu * 100), (0.028, 0.075, (HEAD - SILL) / 2),
                loc=(uu, fixed, (SILL + HEAD) / 2), material=M["alu_dark"],
                collection=g)
    facade(g, M, wall, W, D, lo, hi)
    if lamp:
        # 路灯在窗外**斜上方**：正对着照进来是一块均匀的亮斑，
        # 斜着才有窗框在地上的长影 —— 那道影子才是"外面有灯"的证据。
        out = 2.6
        if wall in ("E", "W"):
            p = (fixed + out * (1 if wall == "E" else -1),
                 (lo + hi) / 2 + 1.4, 2.6)
            r = (0, 62 * (1 if wall == "E" else -1), 0)
        else:
            p = ((lo + hi) / 2 + 1.4,
                 fixed + out * (1 if wall == "N" else -1), 2.6)
            r = (62 * (-1 if wall == "N" else 1), 0, 0)
        street_light(g, p, energy=STREET_E, size=(2.4, 2.4), rot=r,
                     collection=gl)
        # **别让灯本身入镜**：窗开成真洞之后，那盏 2.4x2.4 的面光就直接挂在
        # 窗外 2.6 米处 —— 不关掉就是窗户里悬着一块惨白的方板。关掉之后照
        # 进来的光一点没少，只是看不见光源了（同 memory/char-cutout-full-body
        # 里家具那条：用 visible_camera，不用 holdout）。
        lt = bpy.data.objects.get("streetlight")
        if lt is not None:
            lt.visible_camera = False
    return True


## 对面那栋楼离窗多远（米）。
OPP_D = 6.5


def facade(g, M, wall, W, D, lo, hi, at_out=OPP_D):
    """窗外**对面那栋楼**的立面：一大片混凝土 + 一排窗洞，两扇还亮着。

    ## 为什么非有不可

    窗户改成真洞（2026-09-05）之后，洞外面**什么都没有** —— 摄像机穿过去
    直接看到世界背景，窗户在图上就是一个纯黑的方块。原来那种"玻璃贴在实心
    墙上"至少还有瓷砖，改成真洞反而更假。

    路灯也一样：它是一盏悬在半空的面光，没有东西可照。把对面楼摆上之后，
    那 420 W 才终于落到一个表面上 —— 窗外有了一块被斜照亮的墙、几扇黑窗、
    两扇亮着的黄窗。那才是"外面还有一栋楼，楼里还有人没睡"。

    立面要**足够大**：窗宽 5.4 米、人站在屋里 3 米开外看出去，6.5 米处的
    视锥已经张到十几米。做小了边缘会露出背景的黑边，比没有还糟。
    """
    mid = (lo + hi) / 2.0
    half = max(9.0, (hi - lo) / 2.0 + 7.0)
    if wall in ("E", "W"):
        sgn = 1.0 if wall == "E" else -1.0
        loc = (W / 2.0 * sgn + at_out * sgn, mid, 3.0)
        size = (0.35, half, 7.0)
    else:
        sgn = 1.0 if wall == "N" else -1.0
        loc = (mid, D / 2.0 * sgn + at_out * sgn, 3.0)
        size = (half, 0.35, 7.0)
    box("opp_wall", size, loc=loc, material=M["concrete2"], collection=g)
    # 对面楼的窗：两排各五扇，**只有两扇亮着**（其余是黑的）。
    # 亮的那两扇给一点暖光，跟屋里的冷白顶灯正好是本作那对光。
    if "opp_lit" not in M:
        M["opp_lit"] = mat_emit("mat_f5_opplit", (1.00, 0.74, 0.42), 1.5,
                                base=(0.14, 0.09, 0.04))
    for r_i, z in enumerate((1.30, 3.30)):
        for c_i in range(5):
            u = mid + (c_i - 2) * 2.35
            lit = (r_i, c_i) in ((0, 3), (1, 1))
            key = "opp_lit" if lit else "black"
            if wall in ("E", "W"):
                sgn = 1.0 if wall == "E" else -1.0
                p = (W / 2.0 * sgn + (at_out - 0.36) * sgn, u, z)
                sz = (0.03, 0.62, 0.55)
            else:
                sgn = 1.0 if wall == "N" else -1.0
                p = (u, D / 2.0 * sgn + (at_out - 0.36) * sgn, z)
                sz = (0.62, 0.03, 0.55)
            box("opp_w%d%d" % (r_i, c_i), sz, loc=p, material=M[key],
                collection=g)
    return "opp_wall"


## 窗外那盏路灯的功率（瓦）。**很高但离得远**（2.6 m 外 + 斜 62 度），
## 落到窗台上大约 40 Lux —— 比屋里的顶灯暗一档，读作"外面的光",
## 不会喧宾夺主。调低到 200 以下就基本看不出窗外有灯了。
STREET_E = 420.0


# ================================================================ 灯
## 顶灯的色温和功率。冷白 LED —— 本作三光里的第一光。
CEIL_COL = (0.90, 0.95, 1.00)
## 一支 2.4 m 灯管给多少瓦。宿舍走廊是通宵亮的，但灯管老、罩子黄，
## 所以给得不高：够看清路，不够看清角落。
CEIL_E = 165.0


def ceiling_lights(g, gl, M, W, D, H, rows=None, energy=None, axis="x",
                   on_pattern=None):
    """天花板上的一排灯管。`on_pattern` 里为 False 的那支**只有灯具没有光**。

    坏一两支是这一层的基本调子：宿舍楼的走廊永远有一支在闪或者干脆不亮。
    """
    if rows is None:
        rows = [0.0]
    e = CEIL_E if energy is None else energy
    for i, at in enumerate(rows):
        on = True if on_pattern is None else bool(on_pattern[i % len(on_pattern)])
        length = (W if axis == "x" else D) * 0.55
        loc = (0.0, at, H - 0.10) if axis == "x" else (at, 0.0, H - 0.10)
        led_linear(g, M, loc, length=length, axis=axis,
                   energy=e, on=on, lights_collection=gl)


# ================================================================ 房间内容
## ## 这台机器是**楼层无关**的（2026-09-07 抽出来的）
##
## 墙体分段、门框、闷盒、开关门、窗、顶灯、朝向解算、门可见性射线 ——
## 整套都只认 `G`（几何模块）和 `_props_module()`（家具模块）这两个入口，
## 别的地方没有一个字是 5F 专有的。所以 6F 直接复用这一份，不抄第二遍：
##
##     import build_f5 as B
##     B.G = floor6f_geom
##     B.PROPS = "f6_props"
##     B.TAG = "f6"
##     B.HEADING_LOCK = {...}
##
## 见 `build_f6.py`。**改这个文件的时候要想着两层都在用它。**

## 家具模块名。换楼层时连同 `G` / `TAG` 一起换。
PROPS = "f5_props"

## 出图和日志的前缀：`art/render/<TAG>/<房间>.png`、`[<TAG>] ...`。
## **原来这两处是硬写的 "f5"**，抽出来只是为了 6F 能复用，行为不变。
TAG = "f5"


def _props_module():
    mod = importlib.import_module(PROPS)
    importlib.reload(mod)
    return mod


def build_one(rid, samples=None, res=None):
    """把一间屋建出来（不渲染）。返回 dict(id, kind, size, doors)。"""
    if rid not in G.ROOMS:
        raise SystemExit("[" + TAG + "] 没有 %s 这间屋" % rid)
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    kind = kind_of(rid)
    W, D, H = room_box(rid)

    P = _props_module()
    P.extra_mats(M)
    floor, wallmat, ceil = P.FINISH.get(kind, ("floor", "white", "perf"))
    ds = shell(g, M, rid, floor=floor, wall=wallmat, ceil=ceil, gl=gl)

    # ---- 窗：住人的房间开一面，通道/楼梯厅一律挡黑
    skip = ()
    span = window_span(rid)
    if span is not None and window(g, gl, M, rid, span):
        skip = (span[0],)
    black_outside(g, M, rid, skip=skip)

    P.fill(rid, kind, g, gl, M, W, D, H, ds)

    # 环境光留一点点。**不是 0**：这一层是亮的，全靠灯具的话灯照不到的
    # 墙角会死黑，读作"渲染没跑完"。0.05 只够勾出个轮廓。
    world(color=(0.030, 0.036, 0.046), strength=0.085)
    return dict(id=rid, kind=kind, size=[W, D, H],
                doors=[dict(d) for d in ds])


# ================================================================ 出图
PANO_W, PANO_H = 2880, 960      # 3:1 = 360:120 度，每度 8 px（跟 2F/4F 同档）
HFOV, VFOV = 360.0, 120.0
SAMPLES = 96
## 曝光 0 —— 亮场不用压（4F 压到 -0.55 是为手电筒的衰减服务的）。
EXPOSURE = 0.0
PREVIEW_DIV = 4
DOOR_Z = 1.05                   # 门心高度，射线打这儿
EYE = 1.62                      # 眼高（米）—— 是眼高不是身高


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
## 单门房间把接缝甩到门旁边多少度（见 `best_heading` 里那段）。
## 20 度 = 门在图上落到 ±160，离接缝还有 20 度余量，相机转到头取得全。
SINGLE_PAD = 20.0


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
## 2F 就这么翻过一次车（2026-09-02 给门加门扇之后，六间屋的 heading 全反了，
## 25 个走位箭头全废）。**这张表是先跑一遍空表、把 build_all 打印的那行抄回来的。**
##
## 什么时候该改：只有**真的移动了门或墙**、导致 `build_all` 报
## 「门 X 被接缝切开」时，才把对应那一间从表里删掉让它重算，
## 然后**必须**重渲那间屋 + 重跑 export_f5_meta.py。
HEADING_LOCK = {
    # 梦境测试房：**画面正中对着门**，跟别的单门房间反着来（见 best_heading
    # 里那条单门规则）。这间屋是特例，因为它的两件主角**正好一左一右**：
    # 牛牛妈在西墙（方位 -90）、床在东墙（+90），中间那条线束从头顶横过去。
    # 正对着北墙那扇门站，两头就对称地落在画面左右三分处，往左转看见她、
    # 往右转看见床，中间那条线一直在头顶 —— 这正是这间屋要说的事。
    # 代价是南墙那扇窗被接缝切成两半，但那儿只有一块拉下来的遮光帘。
    "dream": 0.00,
    # 洗衣房：**两扇门都开在南墙上**，于是"最大空白"整个落在北半边 ——
    # 而那正好是一排洗衣机 + 折衣台 + 窗户所在的墙。算出来的 171 度把接缝
    # 甩到正北，实测渲出来一排洗衣机左半在图最左、右半在图最右，中间是空地。
    #
    # 改成把接缝塞进**两扇门之间**那道 43 度的窄缝（南墙上门与门之间那截墙），
    # 画面正中就转到北墙上：洗衣机一字排开、完整。两扇门落在图上 ±140 度，
    # 离接缝还有 28 度余量，相机转到头取得全。
    #
    # 这是 best_heading「挑最大空白」那条规则不适用的情况 ——
    # 它假设"没有门的那一大片墙"是空的，而这间屋恰恰相反。
    "wash": -9.00,
    # **影厅是手挑的，不是算出来的**（best_heading 给的是 -25.11）。
    #
    # 这间屋只有一扇门，空白足足 334 度 —— 算法把接缝甩到门的正对面，
    # 于是画面正中是门、银幕被推到左边 115 度，而**南半边那四排座席
    # 正好骑在接缝上**，左右各半排。
    #
    # 90 度让画面正中对着银幕，好看 —— 但**进屋第一眼看不见出口**：
    # 门落在图上 +115 度，而屏幕一次只看到 ±80 度，得先往右转到头才找得到。
    # 这一间又偏偏是全层唯一一扇锁着的门，玩家进来多半是特意来看的，
    # 让他先在黑屋子里转一圈找出口，读起来像卡住了。
    #
    # 改成 40 度：银幕落在图上 -50、门落在 +65，**两个都在第一屏里**
    # （半视野 80 度）。银幕不再正中，但它自己会发光，仍然是第一眼看见的东西。
    # 座席在 -140..-95 完整；接缝甩到东南角，那儿只有一台冷柜。
    "cine": 40.00,
}


def best_heading(rid):
    """挑一个相机朝向，**让接缝落在没有门的那段墙上**。

    等距柱状全景的左右两条边是同一个地方（正后方）。看图的相机不循环
    （`floor2_player.gd` 转到头就停），所以正后方那一条永远拼不起来。
    门要是正好在那儿就被切成两半 —— 而这一夜**门就是按钮**，
    半扇门 = 半个按钮，点不了。

    做法：把每扇门占的角度区间（方位 ± 角宽 ± 安全角）在圆上合并，
    找**最大的一段空白**，把接缝放在它正中间。
    """
    if rid in HEADING_LOCK:
        return HEADING_LOCK[rid]
    ds = door_bearings(rid)
    if not ds:
        return 0.0
    # ---- 只有一扇门的屋子：**别照最大空白算**（2026-09-04 实测）
    #
    # 一扇门时最大的空白就是"除了门以外的整个圆"，它的正中恰好是门的正对面
    # —— 于是接缝落在门的对面，**画面正中正好是那扇门**。
    #
    # 那是反的。这一层有 10 间死胡同（4 间寝室 + 影厅 + 梦境室 + 盥洗 +
    # 晾晒 + 洗衣 + 活动室），玩家是**从那扇门走进来的**：一进屋正对着自己
    # 刚进来的门，屋里的东西全被推到左右两边，而且往往正好骑在接缝上被劈成两半
    # （寝室 502 第一版就是：一排上下铺左半边在图最左、右半边在图最右）。
    #
    # 所以单门房间改成：接缝甩到**门旁边一点点**，画面正中就转到屋子里去。
    # 偏多少 = 门的角半宽 + SINGLE_PAD。门在图上落到 ±(180 - SINGLE_PAD)，
    # 离接缝正好还有 SINGLE_PAD 度，够相机转到头把整扇门取全。
    if len(ds) == 1:
        d0 = ds[0]
        seam = d0["yaw"] - (d0["half"] + SINGLE_PAD)
        return round((180.0 - seam + 180.0) % 360.0 - 180.0, 2)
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


def _visible(cam_loc, target, own=None):
    """门在画面里看得见吗。返回 (看得见, 到门心距离, 挡住它的物体, 命中距离)。

    `own` 是这扇门的 `other`。射线打在**它自己**的门套或门扇上不算被挡
    （那正说明这扇门好端端地在画面里），但打在**别的门**的门扇上要算 ——
    2026-09-05 给全层加门扇之后，常开防火门那两片开到 78 度的门扇是真的
    可能横在别的门前面，那时候就得报出来。
    """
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
    if own is not None and obj.name.startswith("dr_%s" % own):
        return True, dist, "self:" + obj.name, hd
    if own is None and obj.name.startswith("dr_"):
        return True, dist, "frame:" + obj.name, hd
    return False, dist, obj.name, hd


def shoot(rid, do_render=True, preview=False):
    """建屋 + 打门可见性射线 + 渲全景。返回给 export_f5_meta 用的记录。"""
    info = build_one(rid)
    W, D, H = info["size"]
    w, h = ((PANO_W // PREVIEW_DIV, PANO_H // PREVIEW_DIV) if preview
            else (PANO_W, PANO_H))
    sc = setup((w, h), samples=(24 if preview else SAMPLES), engine="CYCLES",
               exposure=EXPOSURE)
    # 亮场不压反弹次数（4F 压到 2 是为了保住"黑"）。宿舍的白墙靠互相反弹
    # 才有柔和的填充光，压到 2 会让天花和墙根一块块死掉。
    sc.cycles.max_bounces = 4
    sc.render.resolution_x, sc.render.resolution_y = w, h
    head = best_heading(rid)
    cam = cam_pano(loc=(0.0, 0.0, EYE), hfov=HFOV, vfov=VFOV, res=(w, h),
                   heading=head)
    bpy.context.view_layer.update()

    print("[" + TAG + "] %-7s %-7s %-12s %.2f x %.2f x %.2f m   %d 扇门   朝向 %+.2f°" %
          (rid, info["kind"], G.ROOMS[rid][4], W, D, H, len(info["doors"]),
           head))

    marks = []
    for d in door_points(rid):
        ok, dist, blocker, hd = _visible((0.0, 0.0, EYE), d["p"],
                                         own=d["other"])
        pxx, pyy, _ = project_px_pano(d["p"], cam=cam)
        ryaw = (pxx / w - 0.5) * HFOV
        rhalf = math.degrees(math.atan2(d["w"] / 2.0, max(dist, 0.3)))
        # 这扇门离接缝还有多少度。负数 = 被劈了，按钮就摆不成。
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
        if blocker and blocker.startswith(("frame:", "self:")):
            note = "看得见（射线打在门扇/门套上）"
        print("        门 -> %-7s %s墙  %5.2f m  方位%+7.1f°±%.0f°  x=%5.0f  %s"
              % (d["other"], d["wall"], dist, ryaw, rhalf,
                 pxx * (PANO_W / w), note))

    if do_render:
        render(("%s_preview/" % TAG if preview else "%s/" % TAG) + rid)
    return dict(id=rid, kind=info["kind"], heading=head,
                size=info["size"], marks=marks, pano=[PANO_W, PANO_H])


## 默认渲哪些屋、按什么顺序。**这一行是在模块级算的**，所以换楼层时
## `build_f6._install()` 必须把它一起换掉 —— 只换 `G` 的话，
## `build_all()` 仍然照 5F 那 21 个 id 遍历，表现是「没有 wash 这间屋」刷一屏、
## 而 6F 自己的房间一间都没渲到（2026-09-07 实测踩到）。
ORDER = list(G.ROOMS)


def build_all(only=None, do_render=True, preview=False):
    import json
    out = []
    for rid in (only or ORDER):
        if rid not in G.ROOMS:
            print("[" + TAG + "] !! 没有 %s 这间屋" % rid)
            continue
        try:
            out.append(shoot(rid, do_render=do_render, preview=preview))
        except Exception as e:                       # noqa: BLE001
            import traceback
            traceback.print_exc()
            print("[" + TAG + "] !! %s 失败: %s" % (rid, e))
    p = os.path.join(_lib.RENDER, TAG, "_doors.json")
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
    print("[" + TAG + "] 门坐标 -> %s（本轮 %d 间，累计 %d 间）"
          % (p, len(out), len(old) + len(out)))
    bad = [(r["id"], m["other"]) for r in out for m in r["marks"]
           if not m["ok"]]
    if bad:
        print("[" + TAG + "] !! 有 %d 扇门被挡住了：%s" % (len(bad), bad))
    elif out:
        print("[" + TAG + "] 本轮 %d 间屋的门全都看得见" % len(out))
    cut = [(r["id"], m["other"], m["seam"]) for r in out for m in r["marks"]
           if m.get("seam", 9) < 0]
    if cut:
        print("[" + TAG + "] !! 有 %d 扇门被接缝切开：%s" % (len(cut), cut))
    # **把这一轮算出来的朝向打出来，好抄进 HEADING_LOCK**（理由见那儿）
    print("[" + TAG + "] HEADING_LOCK = {%s}"
          % ", ".join('"%s": %.2f' % (r["id"], r["heading"]) for r in out))
    return out


print("[build_f5] 已载入。build_all() / shoot('dream') / build_one('cine')")
