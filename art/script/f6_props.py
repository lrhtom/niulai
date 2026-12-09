# -*- coding: utf-8 -*-
"""
f6_props.py —— 6F 高层工作室**往屋里塞什么**

`build_f5.py` 那台机器（`build_f6.py` 把它换成 6F 的数据）管外壳、窗、灯、
相机、渲染参数；这个文件管内容。一个 `kind` 一个函数，`fill()` 分发。
13 间屋归 10 类：

    lobby    前台 / 秘书区    玩家的落点
    tea      茶水吧台
    board    董事会议室
    corr     走廊 西/中/东    三段
    stair    东/西楼梯厅      两间
    ele      电梯             跟 5F 是**同一台**，直接借那边的函数
    ceo      CEO 办公室       规划沙盒在这儿（**先不做**，只是家具）
    chief    首席研究员办公室  TG STUDIO，整间另一套配色
    founder  创始人办公室     真人大小玻璃展柜里那只**普通体**牛来
    arch     法务档案室

## 两条硬规矩（跟 4F/5F 一字不差）

### 1. 别挡住门

点击式移动下门就是按钮。任何家具挡在相机和门之间，`build_f5.shoot()` 的
射线自检就会报「门 X 被 Y 挡住」。大件一律沿墙摆，门前 1.2 m 留空 ——
`free()` 把这条写成了函数，摆之前问一句。

### 2. 房间中心必须是空的

全景相机站在**房间正中**、眼高 1.62。摆在原点的东西会把镜头埋进去，
渲出来是一张糊脸的贴图。所以每一间的正中都是通道或者空地。

## 这一层的光跟 5F 不是一回事

5F 是宿舍：通宵的冷白顶灯 + 应急绿 + 窗外路灯橙。
这一层是**下班之后的高层办公楼面** —— 顶灯大部分是关的，光来自：

    桌面台灯 / 显示器      每间屋一两点暖光或冷光，其余是暗的
    窗外的路灯橙            斜着打进来（build_f5.window）
    应急绿                  走廊和楼梯厅
    首席研究员那间的青色霓虹  整间屋唯一的光源，见 f6_chief

**别把顶灯全打开。** 一整层灯火通明的办公楼读作"白天"，
这一层的整个气氛建立在"人都走了，只剩几盏没关的灯"上。

## 2026-09-07 重建：摆位走账台，别再拍脑袋算 (x, y)

用户看第一版渲染图，一句话点出两处：「前台的沙发和柱子位置异常」。
顺着查下去是**一整类**错，而且**全景渲染图天生看不见**：

    茶水吧台   3.2 m 的台子横穿东墙伸到屋外，连冰箱一起（探出 2.12 m）
    董事会议室 长桌盖在相机上，南排椅子罩住镜头
    前台      接待台压在南门口；两张沙发飘在屋子正中；
              玻璃矮几只剩四条腿立在地上（用户说的"柱子"）
    CEO/创始人 书柜探出东墙 0.7 m
    档案室    货架横着摆，两头各插进墙里 0.30 m
    走廊三段  家具占地率 1.9% / 3.5% / 3.6%，三条空白管子

根子有两条：

1. **`_kit` 里的家具只会沿 X 长**（`counter` / `soft_seating` / `shelving`
   都没有 `rot`）。挑中东西墙就等于横穿墙壁 —— 而错误发生在墙外面，
   被 `black_outside` 的盒子吃掉了，全景图上只看见"那面墙空着"。
2. **没人检查**。每间屋自己算 (x, y)，算错了要等渲完盯图找。

所以加了两层，都在这个文件里：

    Wall / along()   先在原点沿 X 建，再整体转到墙的方向、挪到位；
                     台面上的零碎用同一个 `Wall.p(沿墙 a, 离墙 o)` 定位
    Site             摆位台账：出界 / 挡门 / 压相机 / 撞家具当场拒绝并打印

配套的体检在 `qa_f6.py` + `qa_plan.py`（建但不渲，量 AABB，出平面图）：

    D:/blender.exe -b --python art/script/headless.py -- f6qa
    python art/script/qa_plan.py

判据跟 `Site` 是同一套 —— 两处对不上的话体检报告就成了摆设。
**改完家具先跑这一对，再开渲染**：建一间屋 3 秒，渲一间屋 90 秒。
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


## 每一类的 (地面, 墙, 天花) 材质。
##
## 高层办公楼面：地面是地毯或者木地板（不是宿舍那种塑胶），墙是白涂料或者
## 木饰面，天花是矿棉板吊顶。
##
## `chief` 那一行是**整间黑**（用户令「风格也往 logo 这方向靠」）：
## 地墙顶全用深色，屋里唯一的颜色是墙上那块青色的 TG STUDIO 标。
FINISH = {
    "lobby":   ("floor_tile", "white", "perf"),
    "tea":     ("floor_tile", "white", "perf"),
    "board":   ("carpet6", "walnut", "perf"),
    "corr":    ("carpet6", "white", "perf"),
    "stair":   ("floor", "concrete", "concrete2"),
    "ele":     ("floor_tile", "alu", "white"),
    "ceo":     ("floor_wood", "walnut", "perf"),
    # 首席研究员：**整间黑**，见文件头
    "chief":   ("darkfloor", "darkwall", "darkwall"),
    "founder": ("floor_wood", "walnut", "perf"),
    "arch":    ("floor_rubber", "white", "concrete2"),
}

## 门前留空的半径（米）。大件不许摆进这个圈。
DOOR_KEEP = 1.20

## TG STUDIO 的标。**用项目里那张原件**，不另存一份到 art/tex ——
## 它同时还是游戏里在用的资源（`logo/logo_new.png`），两份迟早走偏。
LOGO_PNG = r"D:/godot/project/exp/logo/logo_new.png"

## 普通体牛来的模型。**是普通体不是升级体**（用户令 2026-09-07
## 「创始人房间也放个牛来(普通体)」）—— 升级体那只是 `niulai-adult-v1.glb`，
## 别拿错。
NIULAI_GLB = "niulai-front-reference-v1-v7.glb"
NIULAI_H = 1.95                 # 跟 build_char / build_jumpscare 同一档

## glb 里夹带的那颗 2 米多面球，不扔掉 `target_size` 会拿它当基准
## （渲出来是一颗白球，见 memory/character-models-niulai）。
##
## **不能 `import build_char` 去拿它的 DROP** ——
## 那个模块连锁 import build_cam / build_vent，那几个**在模块级就建场景**，
## 会把这里刚建好的 collection 整个清掉。抄一份名字过来，三个字符串而已。
DROP = ("棱角球", "Icosphere", "Sphere")


def extra_mats(M):
    """6F 专用、`_kit.mats_all()` 里没有的几种。**幂等** —— 每间屋都会调一次。"""
    if "carpet6" not in M:
        # 办公楼地毯：深灰蓝的方块地毯。**不是 5F 影厅那种酒红** ——
        # 那是影院，这是办公层，地毯要压得住、不抢眼。
        M["carpet6"] = mat("mat_f6_carpet", (0.072, 0.078, 0.090), rough=0.95,
                           spec=0.08)
    if "walnut" not in M:
        # 胡桃木饰面：高层办公室的墙。暖、深、有反光 ——
        # 跟首席研究员那间的黑是**对撞**（一条走廊上两种世界）。
        M["walnut"] = mat("mat_f6_walnut", (0.098, 0.058, 0.036), rough=0.42,
                          spec=0.45)
    if "darkwall" not in M:
        # 首席研究员那间的墙和顶：近黑的哑光。**不能用纯黑**——
        # 纯黑在 AgX 下是一整片死区，霓虹一亮就成了"漂浮的线"。
        M["darkwall"] = mat("mat_f6_darkwall", (0.030, 0.032, 0.038),
                            rough=0.94, spec=0.06)
    if "darkfloor" not in M:
        M["darkfloor"] = mat("mat_f6_darkfloor", (0.045, 0.048, 0.056),
                             rough=0.30, spec=0.50)
    if "neon" not in M:
        # TG STUDIO 那个青。**色值取自 logo_new.png 的线条**（约 #0FB8F0）。
        M["neon"] = mat_emit("mat_f6_neon", (0.06, 0.72, 0.94), 9.0,
                             base=(0.02, 0.10, 0.14))
    if "deskled" not in M:
        M["deskled"] = mat_emit("mat_f6_deskled", (1.00, 0.86, 0.62), 3.2,
                                base=(0.30, 0.26, 0.20))
    if "glass6" not in M:
        # 展柜玻璃：比外窗更清透（室内展柜没有 Low-E 镀膜）
        M["glass6"] = mat_glazing("mat_f6_case", tint=(0.88, 0.94, 0.96),
                                  rough=0.02, alpha=0.10)
    if "felt" not in M:
        M["felt"] = mat("mat_f6_felt", (0.055, 0.052, 0.060), rough=0.98,
                        spec=0.05)
    if "plant" not in M:
        # 绿植的叶子。**得是真绿的** —— 退回 accent（琥珀）的话那盆东西
        # 读作"一丛橙色的棍子"，不是植物（memory/props-must-be-recognizable）。
        M["plant"] = mat("mat_f6_plant", (0.055, 0.145, 0.055), rough=0.78,
                         spec=0.24)
    if "amber" not in M:
        # **这一条不是 6F 自己要的，是那台机器要的**：
        # `build_f5.lift_doors()` 画电梯层站指示灯时用 `key="amber"`，
        # 而那个材质本来定义在 `f5_props.extra_mats` 里 —— 6F 换了家具模块，
        # 它就没了，表现是**前台那一间整个渲不出来**（KeyError: 'amber'）。
        # 定义抄 f5_props 那一份，两层的电梯指示灯该是同一个颜色。
        M["amber"] = mat_emit("mat_f6_amber", (1.00, 0.62, 0.18), 1.6,
                              base=(0.30, 0.20, 0.06))


def _logo_mat(M):
    """TG STUDIO 那块标 —— 贴图直接接到**自发光**上。

    那张 PNG 是**黑底 + 青线**，所以接到自发光之后黑底自然不发光、
    只有线条亮 —— 不用另外抠一张 alpha。同一张图也接到基础色上，
    免得关灯时它是一块纯黑的板。

    贴图**加载不到就退回纯色发光板**：一间屋不该因为少一张图就整个渲不出来。
    """
    if "tg_logo" in M:
        return M["tg_logo"]
    m = mat("mat_f6_tglogo", base=(0.020, 0.022, 0.026), rough=0.45,
            emit=(0.06, 0.72, 0.94), emit_str=5.0)
    img = _kit._img(LOGO_PNG)
    if img is not None:
        nt, b = m.node_tree, bsdf_of(m)
        if b is not None:
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            tex.location = (b.location.x - 380, b.location.y - 160)
            for k in ("Emission Color", "Emission"):
                if k in b.inputs:
                    nt.links.new(tex.outputs["Color"], b.inputs[k])
                    break
            if "Base Color" in b.inputs:
                nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    else:
        print("[f6_props] !! 找不到 %s，那块标退回纯色发光板" % LOGO_PNG)
    M["tg_logo"] = m
    return m


# ---------------------------------------------------------------- 摆位帮手
def door_pts(W, D, ds):
    """每扇门在房间局部坐标里的位置（只要 x/y）。跟 f5_props 同一份写法。"""
    out = []
    for d in ds:
        wall, at = d["wall"], d["at"]
        if wall == "N":
            out.append((at, D / 2.0))
        elif wall == "S":
            out.append((at, -D / 2.0))
        elif wall == "W":
            out.append((-W / 2.0, at))
        else:
            out.append((W / 2.0, at))
    return out


def aisle_clear(p, dps):
    """离最近那扇门有多远。"""
    if not dps:
        return 99.0
    return min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in dps)


def los_clear(p, dps, r=0.55):
    """相机（房间正中）到每扇门的连线，会不会被半径 r 的这件东西挡住。

    点到线段的距离，跟 f5_props 是同一条判据 —— 判据不一样的话，
    这一层会渲出 5F 从来不会有的"门被挡住"。
    """
    for q in dps:
        vx, vy = q[0], q[1]
        L2 = vx * vx + vy * vy
        if L2 < 1e-9:
            continue
        t = max(0.0, min(1.0, (p[0] * vx + p[1] * vy) / L2))
        dx, dy = p[0] - vx * t, p[1] - vy * t
        if math.hypot(dx, dy) < r:
            return False
    return True


def free(p, dps, keep=DOOR_KEEP, r=0.55):
    """摆大件之前一律问这一句：既不堵门口，也不挡视线。"""
    return aisle_clear(p, dps) >= keep and los_clear(p, dps, r)


def _wall_of(ds, name):
    """这间屋有没有朝某个方向的门。"""
    return any(d["wall"] == name for d in ds)


def _free_wall(ds, prefer=("S", "W", "E", "N"), rid=None):
    """挑一面**没有门、也没有窗**的墙，按 prefer 的顺序。

    ## `rid` 给了就连窗户一起躲开（2026-09-07 加）

    第一版只躲门。结果这一层几乎每间大办公室的门都开在朝走廊那一面，
    于是 `_free_wall` 一律挑中**对面那面外墙** —— 而外墙正是
    `build_f5.window_span()` 要开窗的地方。表现：首席研究员那块 TG STUDIO
    的标、茶水吧台、会议室的屏，全都**盖在窗户上**。

    窗在哪由那台机器说了算（`window_span` 已经把 `GLAZED_KINDS`、
    最长外墙、`WIN_MAX` 封顶那几条算进去了），所以直接问它，别自己再推一遍。

    全都占着就退回 prefer[0] —— 宁可压一点，也不要没有。
    """
    walls = {d["wall"] for d in ds}
    if rid:
        w = _win_wall(rid)
        if w:
            walls.add(w)
    for w in prefer:
        if w not in walls:
            return w
    return prefer[0]


def _win_wall(rid):
    """这间屋的窗开在哪面墙上；不开窗就是空串。

    问的是**那台机器自己的** `window_span()`，不是另推一遍 ——
    两处各算各的话，迟早出现"这边以为窗在南、那边把窗开在东"。
    """
    try:
        import build_f5 as B
        span = B.window_span(rid)
        return span[0] if span else ""
    except Exception:
        return ""


def _wall_frame(wall, W, D, out=0.06):
    """某面墙的 (中心 x, 中心 y, 沿墙的单位向量, 朝屋里的法线, 绕 Z 的角度)。

    墙上挂东西全走这一个函数，别在每个房间里各推一遍三角 ——
    推错一次就是"画框贴在墙外面"，而那在渲染图上看着只是"这面墙空着"。
    """
    if wall == "N":
        return (0.0, D / 2.0 - out, (1.0, 0.0), (0.0, -1.0), 0.0)
    if wall == "S":
        return (0.0, -D / 2.0 + out, (1.0, 0.0), (0.0, 1.0), 0.0)
    if wall == "W":
        return (-W / 2.0 + out, 0.0, (0.0, 1.0), (1.0, 0.0), 90.0)
    return (W / 2.0 - out, 0.0, (0.0, 1.0), (-1.0, 0.0), 90.0)


def _on_wall(wall, W, D, at=0.0, out=0.06):
    """墙上某一点（沿墙偏移 at）的 (x, y)。"""
    cx, cy, u, _n, _r = _wall_frame(wall, W, D, out)
    return (cx + u[0] * at, cy + u[1] * at)


# ---------------------------------------------------------------- 沿墙摆位
## ## 为什么要这一层（2026-09-07 重建）
##
## 第一版是"算一个 (x, y) 出来，然后调 `_kit` 的函数"。翻车翻在两处：
##
## **1. `_kit` 里那些家具只会沿 X 长。** `counter()` / `soft_seating()` /
## `shelving()` 都没有 `rot` 参数，`w` 永远是 X 方向。于是把吧台摆到东墙上，
## 它是**横穿墙壁伸到屋外**去的 —— 渲染图里那一整面墙什么都没有，
## 因为吧台在墙外面被挡黑的盒子吃掉了。体检报告里 tea 那间
## 「fridge 探出墙面 2.12 m」就是这个。
##
## **2. 台面上的东西各算各的。** 吧台转了 90 度，台面上的开水器、杯子
## 还按 `bx ± 1.15` 沿 X 排 —— 一半在墙里，一半飘在空中。
##
## 现在统一：**先在原点沿 X 建，再整体转到墙的方向、挪到位**。
## `Wall` 是那面墙的局部坐标系（沿墙 a、离墙 o），
## `along()` 负责"建完再转"，台面上的零碎用同一个 `Wall.p()` 定位，
## 于是转多少度它们都跟着走。
##
## `Site` 是**摆位台账**：每摆一件大件登记一次足迹，
## 撞墙 / 挡门 / 压相机 / 跟别的家具重叠都当场拒绝并打印原因。
## 这一层的错误全部是"位置不对"，账台是唯一能让它不再悄悄回来的东西。


class Wall(object):
    """一面墙的局部坐标系。

        a  沿墙走多远（0 = 墙心，正方向见下表）
        o  离墙多远（往屋里为正）

    约定：家具**在原点沿 X 建、背在 +Y**，`along()` 把它转到这面墙上。
    转角 `rz` 就是"把 +Y 转到墙的外法线"要转多少度。

        墙   外法线   rz     沿墙 u      朝屋里 n
        N    +Y        0     (+1,  0)   ( 0, -1)
        S    -Y      180     (-1,  0)   ( 0, +1)
        E    +X      270     ( 0, -1)   (-1,  0)
        W    -X       90     ( 0, +1)   (+1,  0)
    """

    def __init__(self, name, W, D):
        self.name = name
        self.W, self.D = W, D
        if name == "N":
            self.c, self.u, self.n, self.rz = (0.0, D / 2), (1.0, 0.0), (0.0, -1.0), 0.0
            self.half = W / 2
        elif name == "S":
            self.c, self.u, self.n, self.rz = (0.0, -D / 2), (-1.0, 0.0), (0.0, 1.0), 180.0
            self.half = W / 2
        elif name == "E":
            self.c, self.u, self.n, self.rz = (W / 2, 0.0), (0.0, -1.0), (-1.0, 0.0), 270.0
            self.half = D / 2
        else:
            self.c, self.u, self.n, self.rz = (-W / 2, 0.0), (0.0, 1.0), (1.0, 0.0), 90.0
            self.half = D / 2

    def p(self, a=0.0, o=0.0, z=None):
        """墙上 (沿墙 a, 离墙 o) 那一点。给了 z 就返回三元组。"""
        x = self.c[0] + self.u[0] * a + self.n[0] * o
        y = self.c[1] + self.u[1] * a + self.n[1] * o
        return (x, y) if z is None else (x, y, z)

    def face(self):
        """挂在这面墙上的东西该绕 Z 转多少度（板面平行于墙）。"""
        return 0.0 if self.name in ("N", "S") else 90.0

    def size(self, w, t, h):
        """墙上一块板的半尺寸：沿墙 w、厚 t、高 h（都是全尺寸）。"""
        return (w / 2, t / 2, h / 2) if self.name in ("N", "S") \
            else (t / 2, w / 2, h / 2)


def walls_of(W, D):
    return dict((k, Wall(k, W, D)) for k in ("N", "S", "E", "W"))


def _spawned(fn, *a, **kw):
    """跑 fn，返回它**新建出来的**那些物体。

    `_kit` 里的家具函数不返回自己造的东西，所以只能前后比对一次
    `bpy.data.objects`。这是 `build_jumpscare.pre_yaw` 用过的同一招。
    """
    before = set(bpy.data.objects.keys())
    fn(*a, **kw)
    return [ob for ob in bpy.data.objects if ob.name not in before]


def _spin_move(objs, deg, dxy):
    """把这些物体绕世界 Z 轴转 deg 度，再平移 dxy。

    **转和挪合成一个矩阵一次乘完**：分两步写的话中间要把 `matrix_world`
    读回来，而刚赋过值的 `matrix_world` 在 Blender 里是要过一次分解的，
    读回来的东西不保证是你刚写进去的。
    """
    from mathutils import Matrix
    T = Matrix.Translation((dxy[0], dxy[1], 0.0))
    Mx = T @ Matrix.Rotation(math.radians(deg), 4, "Z")
    for ob in objs:
        ob.matrix_world = Mx @ ob.matrix_world
    return objs


def along(wl, a, o, build, **kw):
    """把一件**只会沿 X 建**的家具摆到 `wl` 这面墙上。

        along(w_e, 0.0, 0.36, lambda loc: counter(g, M, loc, w=3.6, d=0.62))

    `build` 收一个 loc（一定是 (0,0,0)），在原点沿 X 建就行；
    这里负责转到墙的方向、挪到 (a, o) 上。返回新建的物体。
    """
    objs = _spawned(build, (0.0, 0.0, 0.0), **kw)
    return _spin_move(objs, wl.rz, wl.p(a, o))


def gaps(wl, ds, margin=0.25, edge=0.30):
    """这面墙上**门与门之间**还空着的那几段，返回 [(a0, a1), ...]（沿墙坐标）。

    走廊那三段就是靠这个救回来的：`_free_wall()` 对 corc 返回不了东西
    （四面都有门），但每面墙上门与门之间**还剩好几米**，
    挂画、长凳、饮水机全摆在那儿。
    """
    L = wl.half
    cuts = []
    for d in ds:
        if d["wall"] != wl.name:
            continue
        # 门的 `at` 是**几何模块的沿墙坐标**（N/S 沿 +x，E/W 沿 +y），
        # 这里的 u 在 S/E 上是反的，换算一次。
        a = d["at"] * (1.0 if wl.name in ("N", "W") else -1.0)
        cuts.append((a - d["w"] / 2 - margin, a + d["w"] / 2 + margin))
    cuts.sort()
    out, x = [], -L + edge
    for c0, c1 in cuts:
        if c0 - x > 0.35:
            out.append((x, c0))
        x = max(x, c1)
    if L - edge - x > 0.35:
        out.append((x, L - edge))
    return out


def biggest_gap(wl, ds, **kw):
    """这面墙上最长的一段空墙，返回 (中点, 长度)；没有就 (0.0, 0.0)。"""
    gs = gaps(wl, ds, **kw)
    if not gs:
        return (0.0, 0.0)
    a0, a1 = max(gs, key=lambda t: t[1] - t[0])
    return ((a0 + a1) / 2.0, a1 - a0)


class Site(object):
    """一间屋的**摆位台账**。大件摆之前问一句 `ok()`，摆完 `take()` 登记。

    拒绝的四条理由（跟 `qa_plan.py` 的判据是**同一套**，
    两处对不上的话体检报告就成了摆设）：

        出界   探出墙面
        挡门   压住门口那块净空
        撞相机 盖住原点那一圈（玩家站在那儿）
        撞家具 跟已经登记的东西重叠

    `note()` 里攒下的话在 `audit()` 里一次打完 —— 渲染日志里一眼看见
    "这间屋有 3 件东西没摆上"，比渲完盯图找强得多。
    """

    CAM_R = 0.40            # 玩家自己占的那一圈（比体检那边的 0.34 宽一点）
    DOOR_D = 0.95           # 门口往屋里留多深

    def __init__(self, rid, W, D, H, ds):
        self.rid, self.W, self.D, self.H = rid, W, D, H
        self.ds = ds
        self.taken = []
        self.msgs = []
        self.doors = []
        for d in ds:
            w, at, k = d["w"] / 2.0, d["at"], self.DOOR_D
            if d["wall"] == "N":
                self.doors.append((at - w, D / 2 - k, at + w, D / 2))
            elif d["wall"] == "S":
                self.doors.append((at - w, -D / 2, at + w, -D / 2 + k))
            elif d["wall"] == "W":
                self.doors.append((-W / 2, at - w, -W / 2 + k, at + w))
            else:
                self.doors.append((W / 2 - k, at - w, W / 2, at + w))

    # ---- 足迹
    def rect(self, at, w, d, rot=0.0):
        """中心 at、沿 X 宽 w、沿 Y 深 d、绕 Z 转 rot 度 的**外接**矩形。"""
        c, s = abs(math.cos(math.radians(rot))), abs(math.sin(math.radians(rot)))
        hw = (w * c + d * s) / 2.0
        hd = (w * s + d * c) / 2.0
        return (at[0] - hw, at[1] - hd, at[0] + hw, at[1] + hd)

    @staticmethod
    def _ov(a, b):
        return not (a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1])

    def ok(self, at, w, d, rot=0.0, cam=True, slack=0.02, soft=False):
        """能不能摆。返回空串 = 能；否则是拒绝的理由。

        `soft=True` 只查墙 / 门 / 相机，**不查跟别的家具重叠** ——
        塞在桌子底下的椅子、压在地毯上的矮几本来就是重叠的，
        一律拒绝的话满屋子的椅子会一把都摆不上。
        """
        r = self.rect(at, w, d, rot)
        out = max(-self.W / 2 - r[0], -self.D / 2 - r[1],
                  r[2] - self.W / 2, r[3] - self.D / 2)
        if out > slack:
            return "出界 %.2f m" % out
        if cam and self._ov(r, (-self.CAM_R, -self.CAM_R,
                                self.CAM_R, self.CAM_R)):
            return "压住相机"
        for k, dc in enumerate(self.doors):
            if self._ov(r, dc):
                return "挡住 %s 墙那扇门" % self.ds[k]["wall"]
        if not soft:
            for nm, q in self.taken:
                if self._ov(r, q):
                    return "跟 %s 重叠" % nm
        return ""

    def take(self, name, at, w, d, rot=0.0, cam=True, slack=0.02, soft=False):
        """登记一件大件。摆得下返回 True，摆不下打一句话并返回 False。"""
        why = self.ok(at, w, d, rot, cam, slack, soft)
        if why:
            self.msgs.append("%-14s 摆不下：%s" % (name, why))
            return False
        self.taken.append((name, self.rect(at, w, d, rot)))
        return True

    def take_on(self, wl, name, a, o, w, d, **kw):
        """**沿墙那件东西**：`w` 是沿墙的长度、`d` 是离墙的进深。

        直接调 `take()` 的话，w/d 到底哪个配 X 哪个配 Y 要看这是哪面墙 ——
        南北墙沿 X、东西墙沿 Y。走廊那一版就是这么写错的：
        一条 1.7 m 的长凳摆到东墙上，登记的却是「X 方向 0.46、Y 方向 1.7」，
        账台以为它贴着墙，实际它横在过道上。这里换一次就再也不会记反。
        """
        if wl.name in ("N", "S"):
            return self.take(name, wl.p(a, o), w, d, **kw)
        return self.take(name, wl.p(a, o), d, w, **kw)

    def fit_on(self, wl, name, a0, a1, o, w, d, tries=9):
        """在 `[a0, a1]` 这段空墙里**挪着试**，返回摆得下的沿墙坐标；都不行返回 None。

        走廊是这个函数存在的理由：corc 四面都有门，门的净空是往屋里 0.95 m，
        而廊宽只有 3.2 m —— 一条长凳按段中点摆，屁股正好探进**垂直那面墙**
        那扇门的净空里。第一版的做法是直接放弃（那三段于是空着），
        现在往两头各挪几档，绝大多数时候能找到位置。
        """
        if a1 - a0 < w:
            return None
        lo, hi = a0 + w / 2.0, a1 - w / 2.0
        mid = (lo + hi) / 2.0
        cand = [mid]
        for k in range(1, tries):
            t = k / float(tries - 1)
            cand += [mid + (hi - mid) * t, mid - (mid - lo) * t]
        for a in cand:
            if wl.name in ("N", "S"):
                why = self.ok(wl.p(a, o), w, d)
            else:
                why = self.ok(wl.p(a, o), d, w)
            if not why:
                self.take_on(wl, name, a, o, w, d)
                return a
        self.msgs.append("%-14s 这段墙上挪遍了都摆不下（%.1f m 长）"
                         % (name, a1 - a0))
        return None

    def hold_on(self, wl, name, a, o, w, d):
        """同上，但只占坑不检查。"""
        if wl.name in ("N", "S"):
            return self.hold(name, wl.p(a, o), w, d)
        return self.hold(name, wl.p(a, o), d, w)

    def hold(self, name, at, w, d, rot=0.0):
        """**只登记不检查** —— 给那些位置已经定死的东西占个坑，
        免得后面的家具摆到它身上。"""
        self.taken.append((name, self.rect(at, w, d, rot)))

    def audit(self):
        if self.msgs:
            print("[f6_props] %s 摆位台账：" % self.rid)
            for m in self.msgs:
                print("[f6_props]   - %s" % m)


# ---------------------------------------------------------------- 分发
def fill(rid, kind, g, gl, M, W, D, H, ds):
    """往这间屋里塞东西。"""
    dps = door_pts(W, D, ds)
    fn = globals().get("f6_" + kind)
    if fn is None:
        print("[f6_props] !! 没有 %s 这一类的填充函数" % kind)
        return
    _CUR[0] = rid
    S = Site(rid, W, D, H, ds)
    fn(g, gl, M, W, D, H, ds, dps, S)
    _ceiling_bits(g, M, W, D, H, ds)
    S.audit()


_CUR = [""]


def _ceiling_bits(g, M, W, D, H, ds):
    """烟感 / 喷淋 / 风口。摆在四分点上，跟灯错开。跟 5F 同一套。"""
    nx = max(1, int(W / 4.2))
    ny = max(1, int(D / 4.2))
    for i in range(nx):
        for j in range(ny):
            x = -W / 2 + (i + 0.5) * (W / nx)
            y = -D / 2 + (j + 0.5) * (D / ny)
            smoke_detector(g, M, (x + 0.6, y - 0.5, H), name="sm%d%d" % (i, j))
            sprinkler(g, M, (x - 0.7, y + 0.4, H), name="sp%d%d" % (i, j))
    ac_diffuser(g, M, (W / 2 - 0.9, -D / 2 + 0.9, H - 0.01), name="dif")


# ---------------------------------------------------------------- 通用家具
## 这一批**全是沿墙版**：收一个 `Wall` 和沿墙坐标 a，自己转到墙的方向。
## `_kit` 里那几个（counter / soft_seating / shelving）只会沿 X 长，
## 直接摆到东西墙上就是横穿墙壁 —— 那是这一层第一版最大的一类错。

def _panel(g, M, wl, a, w, h, z, key="ply", t=0.024, name=None):
    """墙上一块板（名牌 / 屏 / 上柜 / 标）。厚度朝屋里长。"""
    x, y = wl.p(a, t / 2.0)
    return box(name or ("pn_%s_%d" % (wl.name, int(a * 100))),
               wl.size(w, t, h), loc=(x, y, z), material=M[key],
               collection=g, bevel=0.004)


def _cabinet(g, M, wl, a, w, d=0.45, h=0.75, key="walnut", top="oak",
             name="cab", kick=True):
    """沿墙的矮柜 / 边柜。台面比柜体探出一点，才有台面的样子。"""
    x, y = wl.p(a, d / 2.0)
    box(name + "_b", wl.size(w, d, h - 0.08), loc=(x, y, 0.04 + (h - 0.08) / 2),
        material=M[key], collection=g, bevel=0.008)
    box(name + "_t", wl.size(w + 0.04, d + 0.04, 0.036), loc=(x, y, h),
        material=M[top], collection=g, bevel=0.008)
    if kick:
        px, py = wl.p(a, d / 2.0 - 0.03)
        box(name + "_k", wl.size(w - 0.08, d - 0.06, 0.04), loc=(px, py, 0.02),
            material=M["black"], collection=g)
    n = max(1, int(w / 0.62))
    for i in range(n):
        aa = a - w / 2 + (i + 0.5) * (w / n)
        # **拉手要压进门面里**：搁在门外 1.2 cm 的话它跟柜体在三维上不挨着，
        # 渲出来是一小截浮在门前的铝条（体检报告一路报"悬空"就是这个）。
        hx, hy = wl.p(aa, d - 0.004)
        box(name + "_h%d" % i, wl.size(0.10, 0.030, 0.018),
            loc=(hx, hy, h * 0.55), material=M["alu"], collection=g)
    return (x, y)


def _bookcase(g, M, wl, a, w, h=2.05, d=0.34, tiers=5, name="bk", seed=7):
    """沿墙的书柜。**不是 `_kit.shelving`** —— 那个装的是纸箱，
    办公室里该是**书脊**：一格一格颜色深浅不一的竖条，一眼认得出是书。"""
    import random
    rng = random.Random(seed)
    x, y = wl.p(a, d / 2.0)
    box(name + "_c", wl.size(w, d, h), loc=(x, y, h / 2),
        material=M["walnut"], collection=g, bevel=0.008)
    inner = d - 0.06
    KEYS = ["paper", "red", "accent2", "felt", "cork", "ply", "black", "oak"]
    for t in range(tiers):
        zz = 0.14 + t * (h - 0.28) / (tiers - 1)
        sx, sy = wl.p(a, inner / 2.0 + 0.02)
        box(name + "_s%d" % t, wl.size(w - 0.06, inner, 0.020),
            loc=(sx, sy, zz), material=M["walnut"], collection=g)
        if t == tiers - 1:
            continue
        gap = (h - 0.28) / (tiers - 1) - 0.05
        aa = -w / 2 + 0.06
        while aa < w / 2 - 0.10:
            if rng.random() < 0.10:
                aa += rng.uniform(0.10, 0.26)
                continue
            bw = rng.uniform(0.028, 0.062)
            bh = gap * rng.uniform(0.62, 0.94)
            bx, by = wl.p(a + aa + bw / 2, inner / 2.0 + 0.02)
            box(name + "_b%d_%d" % (t, int(aa * 100)),
                wl.size(bw, inner * rng.uniform(0.62, 0.86), bh),
                loc=(bx, by, zz + 0.012 + bh / 2),
                material=M[KEYS[rng.randrange(len(KEYS))]], collection=g)
            aa += bw + 0.004
    return (x, y)


def _sofa(g, M, wl, a, w=2.0, d=0.86, key="fabric", name="sf"):
    """沿墙的沙发：坐垫 + 靠背 + 两个扶手 + 四条短腿。

    `_kit.soft_seating` 是一块方垫加一块背，在办公层读作一块海绵；
    这里多的扶手和腿就是「它是一张沙发」和「它是一块方块」的差别。
    """
    key = key if key in M else "plastic"
    x, y = wl.p(a, d / 2.0)
    box(name + "_u", wl.size(w - 0.30, d - 0.16, 0.12), loc=(x, y, 0.22),
        material=M[key], collection=g, bevel=0.03)
    box(name + "_s", wl.size(w - 0.30, d - 0.16, 0.16), loc=(x, y, 0.40),
        material=M[key], collection=g, bevel=0.05)
    bx, by = wl.p(a, d - 0.13)
    box(name + "_b", wl.size(w, 0.20, 0.52), loc=(bx, by, 0.58),
        material=M[key], collection=g, bevel=0.05)
    for s in (-1, 1):
        ax, ay = wl.p(a + s * (w / 2 - 0.10), d / 2.0)
        box(name + "_a%d" % s, wl.size(0.18, d - 0.10, 0.30),
            loc=(ax, ay, 0.42), material=M[key], collection=g, bevel=0.05)
    for sa in (-1, 1):
        for so in (-1, 1):
            lx, ly = wl.p(a + sa * (w / 2 - 0.16),
                          d / 2.0 + so * (d / 2 - 0.14))
            cyl(name + "_l%d%d" % (sa, so), r=0.026, h=0.16,
                loc=(lx, ly, 0.08), material=M["alu_dark"], collection=g,
                verts=8)
    return (x, y)


def _armchair(g, M, at, yaw=0.0, key="fabric", name="ac"):
    """一把单人扶手椅。`yaw` 是**椅子面朝的方向**（0 = 面朝 +x）。"""
    key = key if key in M else "plastic"
    x, y = at
    ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))

    def P(fwd, side, z):
        return (x + ca * fwd - sa * side, y + sa * fwd + ca * side, z)

    box(name + "_s", (0.30, 0.30, 0.09), loc=P(0, 0, 0.40), rot=(0, 0, yaw),
        material=M[key], collection=g, bevel=0.04)
    box(name + "_b", (0.09, 0.30, 0.26), loc=P(-0.28, 0, 0.62), rot=(0, 0, yaw),
        material=M[key], collection=g, bevel=0.04)
    for s in (-1, 1):
        box(name + "_a%d" % s, (0.28, 0.07, 0.07), loc=P(0.0, s * 0.30, 0.56),
            rot=(0, 0, yaw), material=M[key], collection=g, bevel=0.03)
    for fs in (-1, 1):
        for ss in (-1, 1):
            cyl(name + "_l%d%d" % (fs, ss), r=0.024, h=0.32,
                loc=P(fs * 0.24, ss * 0.24, 0.16), material=M["alu_dark"],
                collection=g, verts=8)
    return at


def _low_table(g, M, at, w=1.05, d=0.60, h=0.42, key="oak", name="lt"):
    """一张矮几。**桌面不许用玻璃**（2026-09-07 用户指出）——
    玻璃在这套暗光里几乎看不见，剩下四条细腿立在地上，读作「四根柱子」。
    实木桌面 + 一圈围板 + 四条粗腿，先让它是一张桌子。"""
    x, y = at
    box(name + "_t", (w / 2, d / 2, 0.022), loc=(x, y, h), material=M[key],
        collection=g, bevel=0.008)
    box(name + "_ap", (w / 2 - 0.09, d / 2 - 0.07, 0.035),
        loc=(x, y, h - 0.06),
        material=M["walnut"] if "walnut" in M else M[key],
        collection=g, bevel=0.006)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(name + "_l%d%d" % (sx, sy), (0.030, 0.030, (h - 0.03) / 2),
                loc=(x + sx * (w / 2 - 0.07), y + sy * (d / 2 - 0.06),
                     (h - 0.03) / 2), material=M["alu_dark"], collection=g,
                bevel=0.004)
    return at


def _rug(g, M, at, w, d, key="carpet6", name="rug"):
    """一块地毯。厚 2 cm —— 再厚就成了台阶。"""
    return box(name, (w / 2, d / 2, 0.010), loc=(at[0], at[1], 0.010),
               material=M[key] if key in M else M["felt"], collection=g,
               bevel=0.004)


def _frames(g, M, wl, a0, a1, n=3, z=1.72, key="paper", stagger=0.0,
            w=0.42, h=0.56):
    """墙上一排**装了框的**画。`stagger` 不为 0 时上下错开，走廊里更耐看。

    **不用 `_kit.poster`**：那是一块 2 mm 的纯色薄片，贴在走廊墙上读作
    "一张彩色贴纸"，不是画（memory/props-must-be-recognizable）。
    这里三层：外框（深色、探出 2.5 cm）、卡纸（白，比画面大一圈）、
    画面本身。三层加起来才有"挂在墙上的一幅画"那个厚度。
    """
    if n < 1 or a1 - a0 < 0.35:
        return
    for i in range(n):
        a = a0 + (i + 0.5) * (a1 - a0) / n
        zz = z + (i % 2) * stagger
        tall = (i % 3 != 1)                      # 三张里混一张横的
        fw, fh = (w, h) if tall else (h, w)
        fx, fy = wl.p(a, 0.014)
        box("fr_%s_%d_o" % (wl.name, int(a * 100)),
            wl.size(fw + 0.05, 0.028, fh + 0.05), loc=(fx, fy, zz),
            material=M["alu_dark"] if i % 2 else M["walnut"], collection=g,
            bevel=0.005)
        mx, my = wl.p(a, 0.030)
        box("fr_%s_%d_m" % (wl.name, int(a * 100)),
            wl.size(fw, 0.006, fh), loc=(mx, my, zz), material=M["white"],
            collection=g)
        ix, iy = wl.p(a, 0.035)
        box("fr_%s_%d_i" % (wl.name, int(a * 100)),
            wl.size(fw - 0.09, 0.004, fh - 0.09), loc=(ix, iy, zz),
            material=M[key], collection=g)


def _planter(g, M, at, w=1.10, d=0.36, yaw=0.0, name="pltr"):
    """一条长花槽 + 三丛叶子。走廊里最划算的一件东西。"""
    x, y = at
    box(name + "_b", (w / 2, d / 2, 0.19), loc=(x, y, 0.19), rot=(0, 0, yaw),
        material=M["plastic_d"], collection=g, bevel=0.014)
    box(name + "_s", (w / 2 - 0.03, d / 2 - 0.03, 0.02), loc=(x, y, 0.39),
        rot=(0, 0, yaw), material=M["black"], collection=g)
    ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    for k in range(3):
        t = (k - 1) * (w / 3.2)
        px, py = x + ca * t, y + sa * t
        for i in range(5):
            a = math.tau * i / 5.0 + k
            lean = 15 + (i % 3) * 10
            box(name + "_lf%d%d" % (k, i), (0.040, 0.011, 0.30),
                loc=(px + math.cos(a) * 0.07, py + math.sin(a) * 0.07, 0.70),
                rot=(math.sin(a) * lean, -math.cos(a) * lean, math.degrees(a)),
                material=M["plant"] if "plant" in M else M["accent"],
                collection=g, bevel=0.005)


def _cooler(g, M, wl, a, name="wc"):
    """饮水机。走廊 / 茶水间的标配，体积小、辨识度高。"""
    x, y = wl.p(a, 0.20)
    box(name + "_b", wl.size(0.34, 0.34, 1.00), loc=(x, y, 0.50),
        material=M["white"], collection=g, bevel=0.012)
    box(name + "_t", wl.size(0.30, 0.30, 0.42), loc=(x, y, 1.21),
        material=M["glass"], collection=g, bevel=0.02)
    tx, ty = wl.p(a, 0.38)
    box(name + "_tap", wl.size(0.05, 0.06, 0.05), loc=(tx, ty, 0.78),
        material=M["alu_dark"], collection=g)
    return (x, y)


def _pendant(g, gl, M, at, w=3.0, z=2.25, energy=42.0,
             color=(1.00, 0.90, 0.74), name="pd", axis="x"):
    """长条吊灯：两根吊杆 + 一条灯体 + 一盏面光。会议桌 / 沙盒上面挂这个。"""
    x, y = at
    hw = w / 2.0
    for s in (-1, 1):
        cyl(name + "_w%d" % s, r=0.006, h=0.60,
            loc=(x + (s * (hw - 0.25) if axis == "x" else 0.0),
                 y + (0.0 if axis == "x" else s * (hw - 0.25)), z + 0.30),
            material=M["alu_dark"], collection=g, verts=6)
    box(name + "_b", (hw, 0.07, 0.05) if axis == "x" else (0.07, hw, 0.05),
        loc=(x, y, z), material=M["alu_dark"], collection=g, bevel=0.010)
    box(name + "_d", (hw - 0.03, 0.055, 0.010) if axis == "x"
        else (0.055, hw - 0.03, 0.010), loc=(x, y, z - 0.045),
        material=M["led"], collection=g)
    area(name + "_lit", loc=(x, y, z - 0.10),
         size=(w * 0.9, 0.35) if axis == "x" else (0.35, w * 0.9),
         energy=energy, color=color, collection=gl)


def _floor_lamp(g, gl, M, at, name="fl", h=1.62,
                color=(1.00, 0.84, 0.60), energy=16.0):
    """一盏落地灯。角落里的暗处全靠它，而且它自己就是一件认得出的家具。"""
    x, y = at
    cyl(name + "_b", r=0.16, h=0.03, loc=(x, y, 0.015), material=M["alu_dark"],
        collection=g, verts=18)
    cyl(name + "_p", r=0.016, h=h - 0.30, loc=(x, y, (h - 0.30) / 2 + 0.03),
        material=M["alu_dark"], collection=g, verts=8)
    cone(name + "_s", r1=0.20, r2=0.14, h=0.26, loc=(x, y, h - 0.10),
         material=M["white"], collection=g)
    cyl(name + "_l", r=0.13, h=0.008, loc=(x, y, h - 0.23),
        material=M["deskled"], collection=g, verts=18)
    area(name + "_lit", loc=(x, y, h - 0.28), size=(0.30, 0.30),
         energy=energy, color=color, collection=gl)


def _desk(g, M, at, w=2.20, d=0.90, h=0.75, yaw=0.0, key="walnut",
          name="dk", ped=1):
    """一张办公桌。`yaw` = **坐的人面朝哪**（0 = 面朝 +x）。

    桌面 + 围板 + 一侧抽屉柜 + 另一侧板腿。**别只做一块板** ——
    悬空的一块板在平面图上没问题，在渲染图里读作「漂着的木板」。
    """
    x, y = at
    ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))

    def P(fwd, side, z):
        return (x + ca * fwd - sa * side, y + sa * fwd + ca * side, z)

    box(name + "_t", (d / 2, w / 2, 0.035), loc=P(0, 0, h), rot=(0, 0, yaw),
        material=M[key], collection=g, bevel=0.010)
    box(name + "_m", (d / 2 - 0.06, w / 2 - 0.10, 0.14), loc=P(0, 0, h - 0.15),
        rot=(0, 0, yaw), material=M[key], collection=g, bevel=0.006)
    box(name + "_pd", (d / 2 - 0.06, 0.17, (h - 0.10) / 2),
        loc=P(0, ped * (w / 2 - 0.22), (h - 0.10) / 2), rot=(0, 0, yaw),
        material=M["ply"], collection=g, bevel=0.008)
    for k in range(3):
        box(name + "_dr%d" % k, (0.012, 0.14, 0.015),
            loc=P(-(d / 2 - 0.05), ped * (w / 2 - 0.22), 0.22 + k * 0.20),
            rot=(0, 0, yaw), material=M["alu"], collection=g)
    box(name + "_lg", (d / 2 - 0.08, 0.030, (h - 0.06) / 2),
        loc=P(0, -ped * (w / 2 - 0.10), (h - 0.06) / 2), rot=(0, 0, yaw),
        material=M["alu_dark"], collection=g)
    return at


def _monitor(g, gl, M, at, z=0.78, w=0.62, h=0.38, yaw=0.0, name="mon",
             energy=11.0, color=(0.66, 0.78, 1.00)):
    """一台**还开着**的显示器（含底座 + 屏幕的面光）。`yaw` = 屏幕朝哪。"""
    x, y = at
    ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    cyl(name + "_b", r=0.10, h=0.016, loc=(x, y, z + 0.008),
        material=M["alu_dark"], collection=g, verts=16)
    box(name + "_n", (0.05, 0.03, 0.09), loc=(x, y, z + 0.10),
        rot=(0, 0, yaw), material=M["alu_dark"], collection=g)
    box(name + "_p", (0.022, w / 2, h / 2), loc=(x, y, z + 0.20 + h / 2),
        rot=(0, 0, yaw), material=M["black"], collection=g, bevel=0.006)
    box(name + "_s", (0.008, w / 2 - 0.018, h / 2 - 0.018),
        loc=(x + ca * 0.022, y + sa * 0.022, z + 0.20 + h / 2),
        rot=(0, 0, yaw), material=M["screen"], collection=g)
    area(name + "_lit", loc=(x + ca * 0.28, y + sa * 0.28, z + 0.20 + h / 2),
         size=(w, h), energy=energy, color=color, collection=gl)


# ---------------------------------------------------------------- 借 5F 的
def f6_ele(g, gl, M, W, D, H, ds, dps, S):
    """电梯轿厢。**跟 5F 是同一台**（同一个井、同一个轿厢），直接借那边的。

    抄一份过来的话，以后调轿厢的灯要调两处 —— 而它物理上就是一台电梯。
    """
    import f5_props
    importlib.reload(f5_props)
    f5_props.extra_mats(M)
    f5_props.f5_ele(g, gl, M, W, D, H, ds, dps)


def f6_stair(g, gl, M, W, D, H, ds, dps, S):
    """楼梯厅。同上 —— 楼梯厅就是楼梯厅，5F 那间已经调好了。"""
    import f5_props
    importlib.reload(f5_props)
    f5_props.extra_mats(M)
    f5_props.f5_stair(g, gl, M, W, D, H, ds, dps)


# ---------------------------------------------------------------- 前台 / 秘书区
def f6_lobby(g, gl, M, W, D, H, ds, dps, S):
    """玩家的落点。电梯门一开就是这儿 —— 这一层的「正常」基准。

    先看见一个再普通不过的前台，往里走才是 CEO / 创始人 / 那间黑屋子。

    ## 2026-09-07 重建（用户：前台的沙发和柱子位置异常）

    第一版三处错，都在这儿修了：

    1. **接待台压在南门上**。台子按「东墙往里 2.4 m」算，而南门正好在那儿，
       门读作打不开。现在改成沿**北墙**，用 `Site` 登记，压到门就直接拒绝。
    2. **两张沙发飘在屋子中间**。原来只给了一个点、没给朝向，
       `soft_seating` 又只会沿 X 长 —— 两块方海绵并排浮在地上。
       现在是**沿东墙**的一张带扶手的沙发 + 两把面朝它的单椅。
    3. **四根柱子**。那其实是玻璃矮几的四条腿：桌面是 `M["glass"]`，
       在这套暗光里几乎透明，只剩四根 1.8 cm 的杆立在地上。
       现在换 `_low_table`（实木面 + 围板 + 粗腿）。
    """
    wN, wS, wE, wW = Wall("N", W, D), Wall("S", W, D), Wall("E", W, D), Wall("W", W, D)

    # ---- 接待台：沿北墙，台后留出站人的地方（1.25 m 是柜台里侧的净宽）
    ca, co, cw, cd = 1.5, 1.25, 3.4, 0.75
    if S.take_on(wN, "接待台", ca, co, cw, cd):
        along(wN, ca, co, lambda loc: counter(g, M, loc, w=cw, d=cd, h=1.10,
                                              steel_top=False))
        # 台面上：一台没关的屏、登记簿、一只杯子、一台座机
        _monitor(g, gl, M, wN.p(ca - 0.75, co + 0.05), z=1.12, w=0.46, h=0.30,
                 yaw=-90.0, name="rc_mon", energy=9.0)
        bx, by = wN.p(ca + 0.55, co - 0.10)
        box("rc_book", (0.21, 0.15, 0.012), loc=(bx, by, 1.12), rot=(0, 0, -9),
            material=M["paper"], collection=g)
        mx, my = wN.p(ca + 1.05, co - 0.16)
        mug(g, M, (mx, my, 1.12), key="white", name="rc_mug")
        px, py = wN.p(ca + 0.05, co - 0.22)
        box("rc_tel", (0.11, 0.09, 0.035), loc=(px, py, 1.14),
            material=M["black"], collection=g, bevel=0.010)
        box("rc_telh", (0.10, 0.035, 0.028), loc=(px, py, 1.19),
            material=M["plastic_d"], collection=g, bevel=0.008)
        # 台后那把椅子（人刚走，椅子还斜着）
        sx, sy = wN.p(ca, co + 0.95)
        _armchair(g, M, (sx, sy), yaw=-104.0, key="plastic", name="rc_ch")

    # ---- 背景墙：公司名牌那一面（**不写字**，界面文字一律 Label，
    #      见 memory/ui-text-label-i18n；这里只做一块拉丝板 + 一条洗墙灯）
    _panel(g, M, wN, ca, 3.0, 1.15, 1.85, key="alu", t=0.05, name="rc_bkd")
    lx, ly = wN.p(ca, 0.30)
    led_linear(g, M, (lx, ly, 2.62), length=3.0, axis="x", energy=30.0,
               on=True, lights_collection=gl)
    wcx, wcy = wN.p(-2.6, 0.04)
    wall_clock(g, M, (wcx, wcy, 2.15), rot=(0, 0, 0))

    # ---- 等候区：东墙一张沙发 + 两把单椅 + 一张实木矮几，底下一块地毯
    _rug(g, M, (2.55, 0.0), 2.6, 2.6, name="lb_rug")
    if S.take_on(wE, "沙发", 0.0, 0.52, 2.0, 0.86):
        _sofa(g, M, wE, 0.0, w=2.0, d=0.86, name="lb_sf")
        for i, cy in enumerate((0.85, -0.85)):
            if S.take("单椅%d" % i, (1.75, cy), 0.72, 0.72):
                _armchair(g, M, (1.75, cy), yaw=0.0, name="lb_ac%d" % i)
    if S.take("矮几", (2.45, 0.0), 1.05, 0.60):
        _low_table(g, M, (2.45, 0.0), w=1.05, d=0.60, name="lb_lt")
        box("lb_mag", (0.13, 0.09, 0.008), loc=(2.30, 0.10, 0.434),
            rot=(0, 0, 12), material=M["paper"], collection=g)
        box("lb_mag2", (0.13, 0.09, 0.008), loc=(2.62, -0.06, 0.434),
            rot=(0, 0, -7), material=M["accent2"], collection=g)

    # ---- 西墙（电梯那面）：门下方那一段空墙 -> 一条边柜 + 一盏落地灯
    a, span = biggest_gap(wW, ds)
    if span > 1.6 and S.take_on(wW, "边柜", a, 0.21, min(2.0, span - 0.4), 0.42):
        _cabinet(g, M, wW, a, min(2.0, span - 0.4), d=0.42, h=0.76,
                 name="lb_cab")
        px, py = wW.p(a, 0.30)
        box("lb_pile", (0.12, 0.16, 0.05), loc=(px, py, 0.81), rot=(0, 0, 6),
            material=M["paper"], collection=g)
        _frames(g, M, wW, a - 0.7, a + 0.7, n=2, z=1.62, key="accent2")

    # ---- 南墙：门两侧。西侧放消防栓 + 植物，东侧放告示板 + 垃圾桶
    for a0, a1 in gaps(wS, ds):
        if a1 - a0 < 0.9:
            continue
        am = (a0 + a1) / 2.0
        if am > 0:                                   # 沿墙 +a = 屋子的 -x
            fx, fy = wS.p(am + 0.5, 0.10)
            extinguisher(g, M, (fx, fy, 0.0))
            _plant(g, M, wS.p(am - 0.6, 0.45), h=1.30)
        else:
            nx, ny = wS.p(am, 0.04)
            notice_board(g, M, (nx, ny, 1.62), w=1.10, h=0.80,
                         rot=(0, 0, wS.face()))
            bins(g, M, wS.p(am + 0.9, 0.36) + (0.0,), n=2)

    # ---- 角落两盆绿植 + 顶上的东西
    _plant(g, M, (W / 2 - 0.55, D / 2 - 0.55), h=1.45, name="lb_p1")
    _plant(g, M, (W / 2 - 0.55, -D / 2 + 0.60), h=1.20, name="lb_p2")
    dome_cam(g, M, (1.5, 1.1, H - 0.02), name="lb_dome")
    ceiling_speaker(g, M, (-1.4, 0.9, H - 0.01), name="lb_spk")
    # 一支没关的顶灯 + 一支关着的。**别全开**，见文件头
    led_linear(g, M, (-0.6, D / 2 - 1.5, H - 0.04), length=2.8, axis="x",
               energy=52.0, on=True, lights_collection=gl)
    led_linear(g, M, (-0.6, -D / 2 + 1.5, H - 0.04), length=2.8, axis="x",
               energy=0.0, on=False)
    exit_sign(g, M, (0.0, -D / 2 + 0.14, H - 0.35), rot=(0, 0, 180),
              lights_collection=gl)


def _wallboard(g, M, wall, W, D, at, w, h, z, key="ply", t=0.022):
    """**旧接口**，只剩 `f6_arch` 在用。新代码一律走 `_panel(wl, ...)`。"""
    cx, cy, u, n, rz = _wall_frame(wall, W, D, out=0.0)
    x = cx + u[0] * at + n[0] * t
    y = cy + u[1] * at + n[1] * t
    size = (w / 2, t, h / 2) if wall in ("N", "S") else (t, w / 2, h / 2)
    return box("wb_%s_%.0f" % (wall, at * 100), size, loc=(x, y, z),
               material=M[key], collection=g, bevel=0.004)


def mug(g, M, loc, key="white", name="mug"):
    """搪瓷缸子。**`_kit` 里没有这个**，f5_props 里那份也是它自己的局部
    函数 —— 六行的东西，抄一份比为它 import 整个 f5_props 干净。"""
    x, y, z = loc
    cyl(name, r=0.042, h=0.095, loc=(x, y, z + 0.048), material=M[key],
        collection=g, verts=14)
    torus(name + "_h", R=0.030, r=0.006, rot=(0, 90, 0),
          loc=(x + 0.050, y, z + 0.055), material=M[key], collection=g)


def _plant(g, M, xy, h=1.15, name=None):
    """一盆高的绿植。盆 + 一丛叶子 —— 办公楼面每一间都该有一盆。"""
    nm = name or ("pl%.0f%.0f" % (xy[0] * 10, xy[1] * 10))
    cyl(nm + "_pot", r=0.24, h=0.34, loc=(xy[0], xy[1], 0.17),
        material=M["plastic_d"], collection=g, verts=16)
    cyl(nm + "_soil", r=0.21, h=0.03, loc=(xy[0], xy[1], 0.345),
        material=M["black"], collection=g, verts=12)
    for i in range(7):
        a = math.tau * i / 7.0
        lean = 16 + (i % 3) * 9
        box(nm + "_lf%d" % i, (0.045, 0.012, h / 2),
            loc=(xy[0] + math.cos(a) * 0.10, xy[1] + math.sin(a) * 0.10,
                 0.36 + h / 2),
            rot=(math.sin(a) * lean, -math.cos(a) * lean,
                 math.degrees(a)),
            material=M["plant"] if "plant" in M else M["accent"],
            collection=g, bevel=0.006)


# ---------------------------------------------------------------- 茶水吧台
def f6_tea(g, gl, M, W, D, H, ds, dps, S):
    """茶水吧台。整层唯一「还有人味」的地方 —— 台面上留着没洗的杯子。

    ## 2026-09-07 重建

    第一版这间屋**根本没有吧台**：`_free_wall` 挑中东墙，而 `_kit.counter`
    只会沿 X 长，于是 3.2 m 的台子横穿东墙伸到屋外，
    连同上面的开水器、杯子、冰箱（探出墙面 2.12 m）一起被挡黑的盒子吃掉。
    渲染图里那面墙干干净净什么都没有 —— 而错误在墙外面，全景里看不见。

    现在整条吧台走 `along(wE, ...)`：先在原点沿 X 建、再转到东墙上；
    台面上的每一件都用 `wE.p(沿墙 a, 离墙 o)` 定位，转多少度它们都跟着走。
    """
    wN, wS, wE, wW = Wall("N", W, D), Wall("S", W, D), Wall("E", W, D), Wall("W", W, D)

    # ---- 吧台：沿东墙（这间屋唯一一面既没门也没窗的墙）
    co, cw, cd = 0.36, 3.6, 0.64
    if S.take_on(wE, "吧台", 0.0, co, cw, cd):
        along(wE, 0.0, co, lambda loc: counter(g, M, loc, w=cw, d=cd, h=0.94,
                                               steel_top=True))
        # 上柜：**离墙 0.17 才不会跟台面打架**（上柜比台面浅）
        _panel(g, M, wE, 0.0, 3.2, 0.66, 1.78, key="ply", t=0.34,
               name="tea_upper")
        ux, uy = wE.p(0.0, 0.36)
        led_linear(g, M, (ux, uy, 1.42), length=3.0, axis="y", energy=16.0,
                   on=True, lights_collection=gl)
        # 水槽：台面上挖一块（深色内胆 + 龙头）
        sx, sy = wE.p(1.05, co)
        box("tea_sink", (0.20, 0.24, 0.07), loc=(sx, sy, 0.90),
            material=M["steel"], collection=g, bevel=0.014)
        box("tea_sinkin", (0.17, 0.21, 0.06), loc=(sx, sy, 0.92),
            material=M["black"], collection=g, bevel=0.010)
        tx, ty = wE.p(1.05, co + 0.24)
        cyl("tea_tap", r=0.014, h=0.24, loc=(tx, ty, 1.08),
            material=M["steel"], collection=g, verts=10)
        cyl("tea_tap2", r=0.012, h=0.16, rot=(0, 90, 0),
            loc=(tx - 0.07, ty, 1.19), material=M["steel"], collection=g,
            verts=10)
        # 开水器 / 咖啡机 / 微波炉 / 一排杯子 / 一只没洗的
        bx, by = wE.p(-1.35, co)
        box("tea_boiler", (0.15, 0.14, 0.24), loc=(bx, by, 1.19),
            material=M["steel"], collection=g, bevel=0.012)
        box("tea_boilertap", (0.03, 0.02, 0.05), loc=(bx - 0.16, by, 1.08),
            material=M["alu_dark"], collection=g)
        cx2, cy2 = wE.p(-0.62, co)
        box("tea_coffee", (0.16, 0.14, 0.19), loc=(cx2, cy2, 1.14),
            material=M["plastic_d"], collection=g, bevel=0.010)
        box("tea_coffee_l", (0.02, 0.06, 0.012), loc=(cx2 - 0.17, cy2, 1.10),
            material=M["red"], collection=g)
        mx2, my2 = wE.p(-2.05, co - 0.02)
        box("tea_micro", (0.24, 0.20, 0.14), loc=(mx2, my2, 1.09),
            material=M["alu"], collection=g, bevel=0.012)
        box("tea_micro_d", (0.02, 0.15, 0.10), loc=(mx2 - 0.25, my2, 1.09),
            material=M["glass_dark"] if "glass_dark" in M else M["black"],
            collection=g)
        for i in range(5):
            px, py = wE.p(0.05 + i * 0.16, co + 0.16)
            mug(g, M, (px, py, 0.96), key="white", name="tea_m%d" % i)
        dx2, dy2 = wE.p(1.55, co - 0.14)
        mug(g, M, (dx2, dy2, 0.96), key="white", name="tea_dirty")

    # ---- 冰箱：吧台南头，同样沿东墙
    fa, fo = 2.62, 0.34
    if S.take_on(wE, "冰箱", fa, fo, 0.66, 0.64):
        fx, fy = wE.p(fa, fo)
        box("tea_fridge", wE.size(0.66, 0.64, 1.80), loc=(fx, fy, 0.90),
            material=M["alu"], collection=g, bevel=0.014)
        hx, hy = wE.p(fa - 0.30, fo + 0.33)
        box("tea_fridge_h", wE.size(0.03, 0.03, 0.34), loc=(hx, hy, 1.20),
            material=M["alu_dark"], collection=g)
        box("tea_fridge_s", wE.size(0.62, 0.02, 0.02), loc=(fx, fy, 1.02),
            material=M["black"], collection=g)

    # ---- 靠窗那张高桌 + 两把高凳（**不在正中**，相机站那儿）
    ht = (0.95, 1.30)
    if S.take("高桌", ht, 0.90, 0.90):
        cyl("tea_hi_t", r=0.45, h=0.04, loc=(ht[0], ht[1], 1.02),
            material=M["walnut"] if "walnut" in M else M["ply"],
            collection=g, verts=28)
        cyl("tea_hi_l", r=0.05, h=1.00, loc=(ht[0], ht[1], 0.50),
            material=M["alu_dark"], collection=g, verts=10)
        cyl("tea_hi_b", r=0.32, h=0.03, loc=(ht[0], ht[1], 0.015),
            material=M["alu_dark"], collection=g, verts=22)
        mug(g, M, (ht[0] - 0.14, ht[1] + 0.10, 1.04), key="white",
            name="tea_hm")
        for i, a in enumerate((0.35, 3.5)):
            sx3 = ht[0] + math.cos(a) * 0.86
            sy3 = ht[1] + math.sin(a) * 0.86
            if not S.take("高凳%d" % i, (sx3, sy3), 0.34, 0.34, soft=True):
                continue
            cyl("tea_st%d_s" % i, r=0.17, h=0.05, loc=(sx3, sy3, 0.68),
                material=M["plastic"], collection=g, verts=18)
            cyl("tea_st%d_l" % i, r=0.035, h=0.66, loc=(sx3, sy3, 0.33),
                material=M["alu_dark"], collection=g, verts=8)
            cyl("tea_st%d_b" % i, r=0.19, h=0.025, loc=(sx3, sy3, 0.012),
                material=M["alu_dark"], collection=g, verts=18)
            torus("tea_st%d_f" % i, R=0.15, r=0.012, loc=(sx3, sy3, 0.22),
                  material=M["alu_dark"], collection=g)

    # ---- 一张圆桌 + 三把椅子（西北角，窗底下）
    rt = (-1.60, 1.40)
    if S.take("圆桌", rt, 1.10, 1.10):
        cyl("tea_rt", r=0.55, h=0.04, loc=(rt[0], rt[1], 0.74),
            material=M["oak"], collection=g, verts=30)
        cyl("tea_rl", r=0.055, h=0.72, loc=(rt[0], rt[1], 0.36),
            material=M["alu_dark"], collection=g, verts=10)
        cyl("tea_rb", r=0.34, h=0.03, loc=(rt[0], rt[1], 0.015),
            material=M["alu_dark"], collection=g, verts=22)
        for i, a in enumerate((0.9, 2.6, 4.6)):
            cx3 = rt[0] + math.cos(a) * 0.92
            cy3 = rt[1] + math.sin(a) * 0.92
            if S.take("圆桌椅%d" % i, (cx3, cy3), 0.62, 0.62, soft=True):
                _armchair(g, M, (cx3, cy3), yaw=math.degrees(a) + 180.0,
                          key="plastic", name="tea_rc%d" % i)

    # ---- 西墙门下方那一段：一条长凳
    for a0, a1 in gaps(wW, ds):
        if a1 - a0 < 1.2:
            continue
        am, bw = (a0 + a1) / 2.0, min(1.6, a1 - a0 - 0.3)
        if not S.take_on(wW, "长凳", am, 0.24, bw, 0.44):
            continue
        bx3, by3 = wW.p(am, 0.24)
        box("tea_bench", wW.size(bw, 0.44, 0.06), loc=(bx3, by3, 0.44),
            material=M["walnut"] if "walnut" in M else M["ply"], collection=g,
            bevel=0.010)
        for s in (-1, 1):
            lx3, ly3 = wW.p(am + s * (bw / 2 - 0.12), 0.24)
            box("tea_bl%d" % s, wW.size(0.05, 0.36, 0.42), loc=(lx3, ly3, 0.21),
                material=M["alu_dark"], collection=g)
        break

    # ---- 南墙：门两侧 —— 一台自动售货机 + 告示板 + 垃圾桶
    for a0, a1 in gaps(wS, ds):
        am = (a0 + a1) / 2.0
        if a1 - a0 >= 1.3 and am < 0 and S.take_on(wS, "售货机", am, 0.40, 0.95, 0.78):
            vx, vy = wS.p(am, 0.40)
            box("tea_vend", wS.size(0.95, 0.78, 1.90), loc=(vx, vy, 0.95),
                material=M["plastic_d"], collection=g, bevel=0.016)
            gx, gy = wS.p(am - 0.12, 0.40 + 0.40)
            box("tea_vend_g", wS.size(0.60, 0.03, 1.10), loc=(gx, gy, 1.12),
                material=M["glass"], collection=g)
            box("tea_vend_l", wS.size(0.66, 0.05, 0.16), loc=(gx, gy, 1.78),
                material=M["led"], collection=g)
            area("tea_vend_lit", loc=(gx, gy, 1.20), size=(0.70, 1.10),
                 energy=6.0, color=(0.72, 0.86, 1.00), collection=gl)
        elif a1 - a0 >= 1.0 and am > 0:
            nx, ny = wS.p(am, 0.04)
            notice_board(g, M, (nx, ny, 1.60), w=1.05, h=0.78,
                         rot=(0, 0, wS.face()))
            bins(g, M, wS.p(am + 0.85, 0.34) + (0.0,), n=2)

    _plant(g, M, (W / 2 - 2.30, D / 2 - 0.60), h=1.35, name="tea_p1")
    ceiling_speaker(g, M, (-1.6, -1.4, H - 0.01), name="tea_spk")
    # 灯：吧台上那一条开着，屋子中间那一条关着
    ax, ay = wE.p(0.0, 1.10)
    led_linear(g, M, (ax, ay, H - 0.04), length=3.0, axis="y", energy=44.0,
               on=True, lights_collection=gl)
    led_linear(g, M, (-1.4, 0.0, H - 0.04), length=2.6, axis="x", energy=0.0,
               on=False)
    exit_sign(g, M, (0.0, -D / 2 + 0.14, H - 0.30), rot=(0, 0, 180),
              lights_collection=gl)


# ---------------------------------------------------------------- 董事会议室
def f6_board(g, gl, M, W, D, H, ds, dps, S):
    """董事会议室。一张长桌 + 一圈椅子 + 一块屏。

    ## 桌子和椅子都得**躲开相机**（2026-09-07 重建）

    相机站在房间正中、眼高 1.62。第一版把桌子只往北偏了 0.9 m，
    桌沿正好压在原点上 —— 渲出来是**桌板铺满下半屏**，像趴在桌子上。
    南侧那一排椅子更糟：椅面 0.44 高，直接罩在镜头上。

    现在：桌子整体推到北侧（`OFF`），南排**中间那把椅子空着** ——
    既解决了压镜头，读起来也对：你就站在那个空位上。
    """
    wN, wS, wE, wW = Wall("N", W, D), Wall("S", W, D), Wall("E", W, D), Wall("W", W, D)
    OFF, TW, TD = 1.50, min(W - 3.4, 6.4), 1.40

    # ---- 长桌
    S.hold("长桌", (0.0, OFF), TW, TD)
    box("bd_top", (TW / 2, TD / 2, 0.035), loc=(0.0, OFF, 0.745),
        material=M["walnut"], collection=g, bevel=0.010)
    box("bd_ap", (TW / 2 - 0.10, TD / 2 - 0.08, 0.06), loc=(0.0, OFF, 0.665),
        material=M["walnut"], collection=g, bevel=0.008)
    for sx in (-1, 1):
        box("bd_leg%d" % sx, (0.07, TD / 2 - 0.16, 0.30),
            loc=(sx * (TW / 2 - 0.55), OFF, 0.30), material=M["alu_dark"],
            collection=g, bevel=0.010)
        box("bd_foot%d" % sx, (0.09, TD / 2 - 0.05, 0.020),
            loc=(sx * (TW / 2 - 0.55), OFF, 0.02), material=M["alu_dark"],
            collection=g)

    # ---- 一圈椅子。**南排 |x| < 0.60 的那把不摆** —— 那是你站的位置
    n_side = max(2, int(TW / 0.92))
    for i in range(n_side):
        x = -TW / 2 + (i + 0.5) * (TW / n_side)
        for sy in (-1, 1):
            y = OFF + sy * (TD / 2 + 0.38)
            if sy < 0 and abs(x) < 0.60:
                continue
            if not S.take("会议椅%d%d" % (i, sy > 0), (x, y), 0.62, 0.62, soft=True):
                continue
            _armchair(g, M, (x, y), yaw=(90.0 if sy < 0 else -90.0),
                      key="plastic", name="bc%d%d" % (i, sy > 0))
    for sx in (-1, 1):                              # 两个主位
        x = sx * (TW / 2 + 0.46)
        if S.take("主位%d" % sx, (x, OFF), 0.62, 0.62, soft=True):
            _armchair(g, M, (x, OFF), yaw=(0.0 if sx < 0 else 180.0),
                      key="fabric", name="bch%d" % sx)

    # ---- 桌上：册子 / 水杯 / 一只壶 / 中间那台会议话机 / 两台合上的本子
    for i in range(6):
        x = -TW / 2 + 0.75 + i * (TW - 1.5) / 5.0
        for sy in (-1, 1):
            if sy < 0 and abs(x) < 0.60:
                continue
            box("bd_pad%d%d" % (i, sy > 0), (0.15, 0.11, 0.006),
                loc=(x, OFF + sy * 0.44, 0.782),
                rot=(0, 0, (i * 37) % 22 - 11), material=M["paper"],
                collection=g)
            cyl("bd_gl%d%d" % (i, sy > 0), r=0.033, h=0.10,
                loc=(x + 0.22, OFF + sy * 0.40, 0.83), material=M["glass"],
                collection=g, verts=14)
    cyl("bd_jug", r=0.080, h=0.26, loc=(TW / 4, OFF, 0.90),
        material=M["glass"], collection=g, verts=18)
    cyl("bd_jug_n", r=0.030, h=0.06, loc=(TW / 4, OFF, 1.05),
        material=M["steel"], collection=g, verts=12)
    cyl("bd_conf", r=0.11, h=0.035, loc=(0.0, OFF, 0.78),
        material=M["plastic_d"], collection=g, verts=20)
    cyl("bd_conf_l", r=0.045, h=0.006, loc=(0.0, OFF, 0.80),
        material=M["led_grn"] if "led_grn" in M else M["led"], collection=g,
        verts=14)
    for i, (lx, ly, la) in enumerate(((-1.85, OFF + 0.45, 8),
                                      (2.10, OFF - 0.45, -172))):
        box("bd_lap%d" % i, (0.17, 0.12, 0.010), loc=(lx, ly, 0.785),
            rot=(0, 0, la), material=M["alu_dark"], collection=g, bevel=0.004)
        box("bd_lap%d_s" % i, (0.17, 0.11, 0.008), loc=(lx, ly - 0.10, 0.83),
            rot=(-64, 0, la), material=M["screen"], collection=g)

    # ---- 西墙（这间屋唯一一面既没门也没窗的）：大屏 + 屏下边柜 + 白板
    _panel(g, M, wW, 0.0, 2.60, 1.50, 1.90, key="screen", t=0.06,
           name="bd_screen")
    _panel(g, M, wW, 0.0, 2.74, 0.06, 2.68, key="alu_dark", t=0.09,
           name="bd_scr_f")
    px, py = wW.p(0.0, 0.12)
    area("bd_scr_glow", loc=(px, py, 1.90), size=(2.3, 1.3), energy=10.0,
         color=(0.60, 0.72, 0.98), collection=gl)
    if S.take_on(wW, "屏下柜", 0.0, 0.24, 2.4, 0.48):
        _cabinet(g, M, wW, 0.0, 2.4, d=0.48, h=0.78, name="bd_cab")
        cx, cy = wW.p(-0.80, 0.30)
        box("bd_proj", (0.13, 0.16, 0.05), loc=(cx, cy, 0.82),
            material=M["black"], collection=g, bevel=0.008)
    wbx, wby = wW.p(2.05, 0.03)
    whiteboard(g, M, (wbx, wby, 1.60), w=1.7, h=1.05, rot=(0, 0, wW.face()))
    if S.take("翻页架", (-W / 2 + 0.80, -D / 2 + 1.20), 0.70, 0.70):
        fx, fy = -W / 2 + 0.80, -D / 2 + 1.20
        for s in (-1, 1):
            box("bd_fl%d" % s, (0.025, 0.025, 0.72),
                loc=(fx + s * 0.28, fy + 0.10, 0.72), rot=(0, 5 * s, 0),
                material=M["alu"], collection=g)
        box("bd_flp", (0.34, 0.02, 0.46), loc=(fx, fy + 0.10, 1.62),
            rot=(-6, 0, 0), material=M["whiteboard"], collection=g)

    # ---- 东墙门两侧：茶点边柜 + 一盆绿植
    for a0, a1 in gaps(wE, ds):
        am = (a0 + a1) / 2.0
        if a1 - a0 >= 1.4 and S.take_on(wE, "茶点柜", am, 0.24, min(1.6, a1 - a0 - 0.3), 0.48):
            _cabinet(g, M, wE, am, min(1.6, a1 - a0 - 0.3), d=0.48, h=0.80,
                     name="bd_svc")
            tx, ty = wE.p(am - 0.30, 0.30)
            cyl("bd_urn", r=0.09, h=0.28, loc=(tx, ty, 0.94),
                material=M["steel"], collection=g, verts=16)
            for k in range(4):
                kx, ky = wE.p(am + 0.15 + k * 0.13, 0.28)
                cyl("bd_cup%d" % k, r=0.032, h=0.075, loc=(kx, ky, 0.838),
                    material=M["white"], collection=g, verts=12)
        elif a1 - a0 >= 0.8:
            _plant(g, M, wE.p(am, 0.45), h=1.40, name="bd_p%d" % int(am * 10))

    # ---- 南墙门两侧：叠椅 + 告示板
    for a0, a1 in gaps(wS, ds):
        am = (a0 + a1) / 2.0
        if a1 - a0 >= 1.4 and am > 0 \
                and S.take_on(wS, "叠椅", am, 0.42, 0.66, 0.66):
            chair_stack(g, M, wS.p(am, 0.42) + (0.0,), n=5,
                        rot=(0, 0, wS.face()), name="bd_cs")
        elif a1 - a0 >= 1.0 and am < 0:
            nx, ny = wS.p(am, 0.04)
            notice_board(g, M, (nx, ny, 1.62), w=1.10, h=0.80,
                         rot=(0, 0, wS.face()))
    _plant(g, M, (W / 2 - 0.60, -D / 2 + 0.65), h=1.45, name="bd_p2")

    # ---- 灯：长桌上一盏吊灯（屋里的主光），顶灯只留一支很弱的
    _pendant(g, gl, M, (0.0, OFF), w=min(TW - 1.2, 4.6), z=2.28, energy=46.0,
             name="bd_pd")
    led_linear(g, M, (0.0, -D / 2 + 1.6, H - 0.04), length=3.0, axis="x",
               energy=9.0, on=True, lights_collection=gl)
    ceiling_speaker(g, M, (-2.6, OFF, H - 0.01), name="bd_spk")
    exit_sign(g, M, (0.0, -D / 2 + 0.14, H - 0.30), rot=(0, 0, 180),
              lights_collection=gl)


def _chair(g, M, xy, face=1, name="ch", key="plastic"):
    """一把办公椅。face = 椅背朝 +y(1) 还是 -y(-1)。**旧接口**，
    新代码用 `_armchair(at, yaw)` —— 那个有扶手、认得出是椅子。"""
    x, y = xy
    box(name + "_s", (0.24, 0.24, 0.025), loc=(x, y, 0.44),
        material=M[key], collection=g, bevel=0.012)
    box(name + "_b", (0.24, 0.03, 0.24), loc=(x, y + face * 0.22, 0.70),
        rot=(face * -8, 0, 0), material=M[key], collection=g, bevel=0.012)
    cyl(name + "_p", r=0.035, h=0.42, loc=(x, y, 0.21),
        material=M["alu_dark"], collection=g, verts=8)
    for i in range(5):
        a = math.tau * i / 5.0
        box(name + "_f%d" % i, (0.015, 0.13, 0.012),
            loc=(x + math.cos(a) * 0.13, y + math.sin(a) * 0.13, 0.03),
            rot=(0, 0, math.degrees(a)), material=M["alu_dark"], collection=g)


# ---------------------------------------------------------------- 走廊
def f6_corr(g, gl, M, W, D, H, ds, dps, S):
    """走廊三段。

    ## 2026-09-07 重建：不再是三条空白管子

    体检报告里这三段的家具占地率是 **1.9% / 3.5% / 3.6%** ——
    墙上只有门牌，地上只有一张长凳（`_free_wall` 对中段还返回不了墙，
    因为它四面都有门，于是中段连长凳都没有）。走廊是这一层**被看得最多**
    的地方（每次移动都路过），空成这样整层就垮了。

    现在按**门与门之间的空墙段**（`gaps()`）摆：够长的段轮流放长凳 /
    花槽 / 饮水机 / 边柜，每一段上方都挂画；地上一条长地毯，
    顶上一条桥架 + 应急灯 + 广播 + 半球摄像头。
    """
    wN, wS, wE, wW = Wall("N", W, D), Wall("S", W, D), Wall("E", W, D), Wall("W", W, D)
    along_x = W >= D

    # ---- 地上一条长地毯（**贴地 2 cm**，不算挡路也不压镜头）
    if along_x:
        _rug(g, M, (0.0, 0.0), W - 1.1, min(D - 1.5, 1.8), name="cr_rug")
    else:
        _rug(g, M, (0.0, 0.0), min(W - 1.5, 1.8), D - 1.1, name="cr_rug")

    # ---- 灯：沿长边一排，**有一支是灭的**
    n = max(2, int(max(W, D) / 3.2))
    for i in range(n):
        t = -((W if along_x else D) / 2) + (i + 0.5) * ((W if along_x else D) / n)
        loc = (t, 0.0, H - 0.04) if along_x else (0.0, t, H - 0.04)
        on = (i != n // 2)
        led_linear(g, M, loc, length=2.2, axis="x" if along_x else "y",
                   energy=40.0 if on else 0.0, on=on,
                   lights_collection=gl if on else None)

    # ---- 每扇门旁边一块门牌
    for d in ds:
        wall, at = d["wall"], d["at"]
        side = 0.5 * d["w"] + 0.22
        for s in (1, -1):
            px, py = _on_wall(wall, W, D, at + s * side, out=0.05)
            if abs(px) < W / 2 - 0.15 and abs(py) < D / 2 - 0.15:
                signage(g, M, (px, py, 1.62))
                break

    # ---- 空墙段：轮流摆一件地上的 + 一排墙上的
    kinds = ["bench", "planter", "cooler", "cabinet"]
    k = 0
    for wl in (wN, wS, wW, wE):
        for a0, a1 in gaps(wl, ds, margin=0.30):
            span = a1 - a0
            if span < 0.9:
                continue
            am = (a0 + a1) / 2.0
            _frames(g, M, wl, a0 + 0.15, a1 - 0.15,
                    n=max(1, min(3, int(span / 1.1))), z=1.68,
                    key="accent2" if k % 2 else "accent", stagger=0.16)
            if span < 1.25:
                continue
            kind = kinds[k % len(kinds)]
            k += 1
            if kind == "bench":
                bw = min(1.7, span - 0.35)
                am = S.fit_on(wl, "长凳", a0, a1, 0.26, bw, 0.46)
                if am is None:
                    continue
                bx, by = wl.p(am, 0.26)
                box("cr_bench", wl.size(bw, 0.46, 0.06), loc=(bx, by, 0.44),
                    material=M["walnut"] if "walnut" in M else M["ply"],
                    collection=g, bevel=0.010)
                for s in (-1, 1):
                    lx, ly = wl.p(am + s * (bw / 2 - 0.13), 0.26)
                    box("cr_bl%d_%d" % (int(am * 10), s),
                        wl.size(0.05, 0.38, 0.42), loc=(lx, ly, 0.21),
                        material=M["alu_dark"], collection=g)
            elif kind == "planter":
                pw = min(1.3, span - 0.35)
                am = S.fit_on(wl, "花槽", a0, a1, 0.24, pw, 0.38)
                if am is None:
                    continue
                _planter(g, M, wl.p(am, 0.24), w=pw, d=0.36,
                         yaw=wl.face(), name="cr_pl%d" % int(am * 10))
            elif kind == "cooler":
                am = S.fit_on(wl, "饮水机", a0, a1, 0.20, 0.36, 0.36)
                if am is None:
                    continue
                _cooler(g, M, wl, am, name="cr_wc%d" % int(am * 10))
                cx, cy = wl.p(am + 0.42, 0.22)
                bins(g, M, (cx, cy, 0.0), n=2)
            else:
                cw = min(1.5, span - 0.35)
                am = S.fit_on(wl, "边柜", a0, a1, 0.22, cw, 0.44)
                if am is None:
                    continue
                _cabinet(g, M, wl, am, cw, d=0.44, h=0.78,
                         name="cr_cb%d" % int(am * 10))
                lx, ly = wl.p(am - cw / 4, 0.26)
                _plant(g, M, (lx, ly), h=0.55, name="cr_cp%d" % int(am * 10))

    # ---- 消防栓 / 灭火器：挑最长那一段的一头
    best, bl, bw2 = None, None, 0.0
    for wl in (wN, wS, wW, wE):
        for a0, a1 in gaps(wl, ds, margin=0.30):
            if a1 - a0 > bw2:
                best, bl, bw2 = wl, (a0, a1), a1 - a0
    if best is not None and bw2 > 0.7:
        fx, fy = best.p(bl[1] - 0.28, 0.10)
        extinguisher(g, M, (fx, fy, 0.0))

    # ---- 顶上：桥架 + 广播 + 半球摄像头 + 应急灯
    if along_x:
        wall_pipe(g, M, (-W / 2 + 0.4, D / 2 - 0.45, H - 0.16),
                  (W / 2 - 0.4, D / 2 - 0.45, H - 0.16), r=0.030,
                  mat_key="alu_dark", clips=max(3, int(W / 2.4)),
                  name="cr_tray")
    else:
        wall_pipe(g, M, (W / 2 - 0.45, -D / 2 + 0.4, H - 0.16),
                  (W / 2 - 0.45, D / 2 - 0.4, H - 0.16), r=0.030,
                  mat_key="alu_dark", clips=max(3, int(D / 2.4)),
                  name="cr_tray")
    ceiling_speaker(g, M, (W / 4, 0.0, H - 0.01), name="cr_spk")
    dome_cam(g, M, (-W / 4, 0.0, H - 0.02), name="cr_dome")
    ex, ey = (wN if along_x else wE).p(0.0, 0.10)
    emergency_light(g, M, (ex, ey, H - 0.42),
                    rot=(0, 0, (wN if along_x else wE).face()), name="cr_em")
    exit_sign(g, M, (0.0, D / 2 - 0.12, H - 0.30), rot=(0, 0, 0),
              lights_collection=gl)


# ---------------------------------------------------------------- CEO 办公室
def f6_ceo(g, gl, M, W, D, H, ds, dps, S):
    """CEO 办公室。**规划沙盒在这儿**（用户令：先不做，只当家具）。

    沙盒是一张大台子，台面上是一片被玻璃罩住的城市模型 —— 以后那台
    「制作引擎」就长在这儿。现在它不发光、不可交互，只是屋里最大的一件东西。

    ## 2026-09-07 重建

    第一版这间屋只有沙盒 + 一张挤在东墙角的小桌，中间是一大片空木地板；
    书柜还因为 `_kit.shelving` 只会沿 X 长而**探出东墙 0.7 m**。
    现在分成三块：**西边办公**（大桌 + 书柜墙 + 地毯）、
    **东边沙盒**（吊灯打下来）、**北边会客**（沙发 + 单椅 + 矮几）。
    """
    wN, wS, wE, wW = Wall("N", W, D), Wall("S", W, D), Wall("E", W, D), Wall("W", W, D)

    # ---- 规划沙盒：东半边，玻璃罩 + 顶上一盏吊灯
    SX, SY, SW, SD = 2.55, -1.15, 4.20, 2.60
    S.hold("规划沙盒", (SX, SY), SW, SD)
    box("sb_top", (SW / 2, SD / 2, 0.05), loc=(SX, SY, 0.90),
        material=M["felt"], collection=g, bevel=0.010)
    box("sb_body", (SW / 2 - 0.06, SD / 2 - 0.06, 0.43), loc=(SX, SY, 0.43),
        material=M["walnut"], collection=g, bevel=0.014)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("sb_ft%d%d" % (sx, sy), (0.06, 0.06, 0.05),
                loc=(SX + sx * (SW / 2 - 0.18), SY + sy * (SD / 2 - 0.18),
                     0.025), material=M["alu_dark"], collection=g)
    nx_, ny_ = 11, 7
    for i in range(nx_):
        for j in range(ny_):
            if (i * 5 + j * 3) % 8 == 0:
                continue                        # 空地：留几块没盖的
            hx = -SW / 2 + 0.30 + i * (SW - 0.60) / (nx_ - 1)
            hy = -SD / 2 + 0.30 + j * (SD - 0.60) / (ny_ - 1)
            hh = 0.03 + ((i * 7 + j * 13) % 11) * 0.026
            box("sb_b%d%d" % (i, j), (0.115, 0.105, hh / 2),
                loc=(SX + hx, SY + hy, 0.95 + hh / 2),
                rot=(0, 0, ((i + j) % 3 - 1) * 2.0),
                material=M["plastic"] if (i + j) % 4 else M["alu"],
                collection=g, bevel=0.004)
    for k, (rx0, rx1, ry) in enumerate(((-SW / 2 + 0.2, SW / 2 - 0.2, -0.05),)):
        box("sb_road%d" % k, ((rx1 - rx0) / 2, 0.055, 0.002),
            loc=(SX + (rx0 + rx1) / 2, SY + ry, 0.952), material=M["black"],
            collection=g)
    box("sb_glass", (SW / 2 + 0.02, SD / 2 + 0.02, 0.002),
        loc=(SX, SY, 1.36), material=M["glass6"], collection=g)
    for gx in (-1, 1):
        for gy in (-1, 1):
            # 底端**踩在台面顶上**（台面 z 顶 0.95），不是悬在台面里
            box("sb_p%d%d" % (gx, gy), (0.016, 0.016, 0.21),
                loc=(SX + gx * (SW / 2 - 0.04), SY + gy * (SD / 2 - 0.04),
                     1.16), material=M["alu_dark"], collection=g)
    area("sb_glow", loc=(SX, SY, 1.32), size=(SW * 0.9, SD * 0.9), energy=4.0,
         color=(0.66, 0.78, 0.96), collection=gl)
    _pendant(g, gl, M, (SX, SY), w=3.2, z=2.30, energy=34.0,
             color=(0.94, 0.92, 0.86), name="sb_pd")

    # ---- 办公区：大桌背对南窗、面朝北门；桌下一块地毯
    DX, DY = -3.10, -1.55
    _rug(g, M, (DX, DY - 0.35), 3.4, 3.0, name="ceo_rug")
    if S.take("办公桌", (DX, DY), 1.00, 2.30):
        _desk(g, M, (DX, DY), w=2.30, d=1.00, yaw=90.0, name="ceo_dk", ped=-1)
        _monitor(g, gl, M, (DX - 0.20, DY + 0.22), z=0.79, w=0.66, h=0.40,
                 yaw=-100.0, name="ceo_mon", energy=12.0)
        _desk_lamp(g, gl, M, (DX + 0.72, DY - 0.10), name="ceo_lamp")
        for i in range(3):
            box("ceo_pp%d" % i, (0.18, 0.13, 0.008),
                loc=(DX + 0.42 - i * 0.05, DY - 0.30 + i * 0.04,
                     0.79 + i * 0.008), rot=(0, 0, 8 - i * 7),
                material=M["paper"], collection=g)
        mug(g, M, (DX - 0.62, DY - 0.26, 0.785), key="white", name="ceo_mug")
    if S.take("办公椅", (DX, DY - 1.05), 0.66, 0.66, soft=True):
        _armchair(g, M, (DX, DY - 1.05), yaw=90.0, key="fabric",
                  name="ceo_ch")

    # ---- 西墙一整面书柜 + 上方挂画
    if S.take_on(wW, "书柜", 0.0, 0.18, 3.4, 0.36):
        _bookcase(g, M, wW, 0.0, 3.4, h=2.10, d=0.36, tiers=5, name="ceo_bk",
                  seed=21)
    _frames(g, M, wW, 2.15, 3.55, n=2, z=1.70, key="accent2")
    _frames(g, M, wW, -3.55, -2.15, n=2, z=1.70, key="paper")

    # ---- 东墙边柜：地球仪 + 几件摆件 + 一盏灯
    ea = -2.35
    if S.take_on(wE, "东边柜", ea, 0.24, 2.2, 0.48):
        _cabinet(g, M, wE, ea, 2.2, d=0.48, h=0.78, name="ceo_cab")
        gx2, gy2 = wE.p(ea - 0.70, 0.30)
        sphere("ceo_globe", r=0.16, loc=(gx2, gy2, 1.00), material=M["accent2"],
               collection=g, segments=24)
        cyl("ceo_globe_s", r=0.06, h=0.06, loc=(gx2, gy2, 0.81),
            material=M["brass"] if "brass" in M else M["alu"], collection=g,
            verts=14)
        for k in range(3):
            tx2, ty2 = wE.p(ea + 0.25 + k * 0.28, 0.28)
            box("ceo_tr%d" % k, (0.05, 0.05, 0.10 + k * 0.02),
                loc=(tx2, ty2, 0.88 + k * 0.02),
                material=M["brass"] if "brass" in M else M["alu"],
                collection=g, bevel=0.008)
        _frames(g, M, wE, ea - 1.0, ea + 1.0, n=3, z=1.66, key="paper")

    # ---- 北边会客区：沙发 + 单椅 + 矮几 + 地毯
    _rug(g, M, (3.05, 2.45), 3.2, 2.5, name="ceo_rug2")
    if S.take_on(wN, "会客沙发", 3.0, 0.52, 2.2, 0.88):
        _sofa(g, M, wN, 3.0, w=2.2, d=0.88, name="ceo_sf")
    if S.take("会客矮几", (3.0, 2.20), 1.15, 0.62):
        _low_table(g, M, (3.0, 2.20), w=1.15, d=0.62, name="ceo_lt")
        box("ceo_tray", (0.13, 0.10, 0.012), loc=(3.0, 2.20, 0.448),
            material=M["brass"] if "brass" in M else M["alu"], collection=g)
        for k in range(2):
            mug(g, M, (2.86 + k * 0.26, 2.12, 0.442), key="white",
                name="ceo_cup%d" % k)
    if S.take("会客单椅", (4.28, 2.20), 0.68, 0.68):
        _armchair(g, M, (4.28, 2.20), yaw=180.0, key="fabric", name="ceo_ac")
    _floor_lamp(g, gl, M, (4.70, 3.35), name="ceo_fl", energy=14.0)

    # ---- 角落绿植 + 顶上的东西
    _plant(g, M, (-W / 2 + 0.62, D / 2 - 0.62), h=1.55, name="ceo_p1")
    _plant(g, M, (W / 2 - 0.62, -D / 2 + 0.68), h=1.30, name="ceo_p2")
    ceiling_speaker(g, M, (-1.8, 2.4, H - 0.01), name="ceo_spk")
    # 顶灯只开一支，而且是暖的 —— 这屋是「人刚走」，不是「没人来过」
    led_linear(g, M, (-2.6, D / 2 - 2.0, H - 0.04), length=2.8, axis="x",
               energy=24.0, on=True, lights_collection=gl)
    led_linear(g, M, (-2.6, -D / 2 + 2.2, H - 0.04), length=2.8, axis="x",
               energy=0.0, on=False)


def _desk_lamp(g, gl, M, xy, name="lamp", z=0.76):
    """一盏还亮着的桌面台灯。**这一层大部分光来自这种灯**，见文件头。"""
    x, y = xy
    cyl(name + "_b", r=0.09, h=0.02, loc=(x, y, z + 0.01),
        material=M["alu_dark"], collection=g, verts=16)
    cyl(name + "_a", r=0.012, h=0.34, rot=(14, 0, 0), loc=(x, y, z + 0.18),
        material=M["alu_dark"], collection=g, verts=8)
    box(name + "_h", (0.10, 0.05, 0.02), loc=(x, y - 0.09, z + 0.36),
        rot=(24, 0, 0), material=M["alu_dark"], collection=g, bevel=0.008)
    box(name + "_l", (0.085, 0.04, 0.004), loc=(x, y - 0.10, z + 0.335),
        rot=(24, 0, 0), material=M["deskled"], collection=g)
    area(name + "_lit", loc=(x, y - 0.16, z + 0.30), size=(0.22, 0.16),
         energy=7.0, color=(1.00, 0.86, 0.64), collection=gl)


def _rack(g, gl, M, wl, a, name="rk", h=2.00, w=0.62, d=0.95, seed=3):
    """一台机柜：黑箱体 + 前面板一格格的设备 + 一串指示灯。

    首席研究员那间的骨架就是这一排 —— 它同时解决两件事：
    **屋子不空**（每台占 0.6 m^2）、**有东西是亮的**（那串灯是冷调的点光源，
    不会破坏「整间只有青色」的设定）。
    """
    import random
    rng = random.Random(seed)
    x, y = wl.p(a, d / 2.0)
    box(name + "_c", wl.size(w, d, h), loc=(x, y, h / 2), material=M["black"],
        collection=g, bevel=0.010)
    box(name + "_f", wl.size(w - 0.04, 0.02, h - 0.06), loc=wl.p(a, d - 0.01)
        + (h / 2,), material=M["alu_dark"], collection=g)
    n = 9
    for i in range(n):
        zz = 0.14 + i * (h - 0.30) / (n - 1)
        if rng.random() < 0.18:
            continue
        ux, uy = wl.p(a, d + 0.012)
        box(name + "_u%d" % i, wl.size(w - 0.10, 0.03, (h - 0.30) / n * 0.72),
            loc=(ux, uy, zz), material=M["alu_dark"] if i % 3 else M["black"],
            collection=g, bevel=0.004)
        for k in range(rng.randrange(2, 5)):
            lx, ly = wl.p(a - w / 2 + 0.08 + k * 0.055, d + 0.030)
            box(name + "_l%d_%d" % (i, k), wl.size(0.014, 0.010, 0.010),
                loc=(lx, ly, zz), material=M["neon"] if k % 2 else M["led_grn"],
                collection=g)
    gx, gy = wl.p(a, d + 0.30)
    area(name + "_glow", loc=(gx, gy, h * 0.55), size=(w, h * 0.7),
         energy=2.4, color=(0.34, 0.80, 1.00), collection=gl)
    return (x, y)


# ---------------------------------------------------------------- 首席研究员
def f6_chief(g, gl, M, W, D, H, ds, dps, S):
    """首席研究员办公室 —— **TG STUDIO**（用户令 2026-09-07）。

    「首席研究员办公室贴一个 logo_new.png，风格也往这方向靠」。
    那张标是**黑底 + 青色霓虹线条 + 同心几何**，所以整间屋照它来：

        地墙顶  全黑哑光（FINISH 里那一行）
        光      **只有青色**：墙上那块标 + 同心霓虹环 + 屏幕 + 机柜指示灯
        家具    深色、方正 —— 这间屋是给那块标当背景的

    跟隔壁 CEO 那间的胡桃木暖光是对撞的：一条走廊，两个世界。

    ## 2026-09-07 重建：黑不等于空

    第一版家具占地率 **4.5%**（全层倒数第一，走廊都比它多），
    屋里只有一张桌、一块标、一个矮柜 —— 转过身去是一整片死黑，
    读作「这张图没加载出来」，不是「这间屋是黑的」。

    加进来的都是**自己会亮一点**、又符合这套设定的东西：
    东墙一排机柜、北墙一条实验台（含 3D 打印机）、地上一条青色导流带、
    天花一条冷槽灯。屋子还是黑的，但每个方向都有东西。
    """
    wN, wS, wE, wW = Wall("N", W, D), Wall("S", W, D), Wall("E", W, D), Wall("W", W, D)

    # ---- 西墙那块标：这间屋的主角，**尽量大**
    #      高度先卡死（离地 0.55、离顶 0.45），宽度按原图 1088x960 反推
    LH = min(2.20, H - 1.00)
    LW = LH * 1088.0 / 960.0
    lz = 0.55 + LH / 2
    # ## 画面必须是 `plane` 不能是 `box`（2026-09-07 查出来的）
    #
    # Blender 默认立方体的 UV 是**十字展开**：每个面只分到 0.25 x 0.25 的
    # 一小块（+X 面拿的是 u 0.375..0.625 / v 0.5..0.75）。所以把一张图贴到
    # `box()` 上，看见的是**原图正中偏左那 1/16**放大四倍 ——
    # 这块标第一版渲出来是"一个长方形框加一道弧"，那就是 TG STUDIO 那个标
    # 被裁掉之后剩下的一角。`plane()` 的 UV 才是整张 0..1。
    #
    # `rot=(90, 0, rz)`：plane 法线朝 +Z，绕 X 转 90 度扳到 -Y，
    # 再绕 Z 转 rz 贴到这面墙上（euler 是 XYZ 序，先扳后转正是要的顺序）。
    # rz 由墙的朝屋里法线解出来，跟展柜里那只牛来是同一个公式。
    #
    # **画面要在衬板前面。** 衬板 `tg_logo_f` 是一块 6 cm 厚的板，
    # 中心在离墙 0.03 处 -> 它占掉离墙 0..0.06 这一段；
    # 画面要是落在 0.045，就整个埋在那块不透明的铝板里，
    # 渲出来是一块什么都没有的暗板（第一次改完就是这样）。
    lrz = math.degrees(math.atan2(wW.n[0], -wW.n[1]))
    lx, ly = wW.p(0.0, 0.075)
    plane("tg_logo", (LW / 2, LH / 2), loc=(lx, ly, lz), rot=(90, 0, lrz),
          material=_logo_mat(M), collection=g)
    box("tg_logo_f", wW.size(LW + 0.10, 0.06, LH + 0.10), loc=wW.p(0.0, 0.03)
        + (lz,), material=M["alu_dark"], collection=g)
    # 标本身也是**光源**：贴图只是画面，真正照亮屋子的是这盏面光
    ax, ay = wW.p(0.0, 0.42)
    area("tg_glow", loc=(ax, ay, lz), size=(LW * 0.95, LH * 0.95), energy=30.0,
         color=(0.30, 0.80, 1.00), collection=gl)

    # ---- 同心霓虹环：挪到**北墙门西边**那一段空墙上（标占了西墙）
    ra, rspan = 0.0, 0.0
    for a0, a1 in gaps(wN, ds, margin=0.35):
        if a1 - a0 > rspan:
            ra, rspan = (a0 + a1) / 2.0, a1 - a0
    if rspan > 2.0:
        for k, r in enumerate((0.34, 0.60, 0.86)):
            n_seg = 26
            for i in range(n_seg):
                if (i + k) % 9 == 0:            # 每道环缺一小段（同心 + 断口）
                    continue
                a = math.tau * i / n_seg
                px, py = wN.p(ra + math.cos(a) * r, 0.05)
                box("nr%d_%d" % (k, i), wN.size(0.016, 0.016, 0.11),
                    loc=(px, py, 1.95 + math.sin(a) * r),
                    rot=(0, 0, math.degrees(a) + wN.face()),
                    material=M["neon"], collection=g)
        nx, ny = wN.p(ra, 0.45)
        area("nr_glow", loc=(nx, ny, 1.95), size=(2.0, 2.0), energy=15.0,
             color=(0.24, 0.78, 1.00), collection=gl)

    # ---- 工作台：贴南窗，三块屏朝屋里（屏是第二个光源）
    DX, DY = -1.20, -D / 2 + 1.05
    if S.take("工作台", (DX, DY), 2.80, 0.90):
        box("ch_top", (1.40, 0.45, 0.03), loc=(DX, DY, 0.75),
            material=M["darkfloor"], collection=g, bevel=0.008)
        box("ch_ap", (1.32, 0.38, 0.05), loc=(DX, DY, 0.68),
            material=M["darkfloor"], collection=g, bevel=0.006)
        for s in (-1, 1):
            box("ch_leg%d" % s, (0.035, 0.40, 0.36), loc=(DX + s * 1.30, DY,
                                                          0.36),
                material=M["alu_dark"], collection=g)
        for i, (ox, ang) in enumerate(((-0.58, 104), (0.0, 90), (0.58, 76))):
            _monitor(g, gl, M, (DX + ox, DY + 0.24), z=0.78, w=0.52, h=0.33,
                     yaw=ang, name="ch_mon%d" % i, energy=9.0,
                     color=(0.40, 0.80, 1.00))
        box("ch_kb", (0.24, 0.09, 0.010), loc=(DX, DY - 0.14, 0.775),
            material=M["black"], collection=g, bevel=0.004)
        box("ch_pc", (0.13, 0.26, 0.24), loc=(DX + 1.02, DY - 0.02, 0.24),
            material=M["black"], collection=g, bevel=0.008)
        for k in range(3):
            box("ch_pcl%d" % k, (0.008, 0.020, 0.008),
                loc=(DX + 0.89, DY - 0.10 + k * 0.06, 0.32 + k * 0.03),
                material=M["neon"], collection=g)
    if S.take("工作椅", (DX, DY + 0.95), 0.66, 0.66, soft=True):
        _armchair(g, M, (DX, DY + 0.95), yaw=-90.0, key="plastic",
                  name="ch_ch")

    # ---- 东墙一排机柜（**屋子不空**靠这个）
    for i, a in enumerate((-2.20, -0.90, 0.40, 1.70)):
        if S.take_on(wE, "机柜%d" % i, a, 0.48, 0.62, 0.95):
            _rack(g, gl, M, wE, a, name="ch_rk%d" % i, seed=11 + i * 5)

    # ---- 北墙门西边那一段：实验台 + 3D 打印机 + 零碎
    ba, bspan = 0.0, 0.0
    for a0, a1 in gaps(wN, ds, margin=0.30):
        if a1 - a0 > bspan:
            ba, bspan = (a0 + a1) / 2.0, a1 - a0
    bw = min(3.0, bspan - 0.5)
    if bw > 1.2 and S.take_on(wN, "实验台", ba, 0.36, bw, 0.66):
        along(wN, ba, 0.36, lambda loc: counter(g, M, loc, w=bw, d=0.66,
                                                h=0.90, steel_top=True))
        # 3D 打印机：方框机身 + 里面一条青光（**认得出**比像更重要）
        px, py = wN.p(ba - bw / 2 + 0.55, 0.36)
        box("ch_pr", wN.size(0.52, 0.50, 0.54), loc=(px, py, 1.20),
            material=M["darkfloor"], collection=g, bevel=0.012)
        box("ch_pr_w", wN.size(0.40, 0.02, 0.36), loc=wN.p(
            ba - bw / 2 + 0.55, 0.36 + 0.26) + (1.20,),
            material=M["glass"], collection=g)
        box("ch_pr_b", wN.size(0.30, 0.24, 0.012), loc=(px, py, 1.02),
            material=M["alu"], collection=g)
        area("ch_pr_lit", loc=(px, py, 1.16), size=(0.36, 0.30), energy=3.0,
             color=(0.30, 0.82, 1.00), collection=gl)
        for k in range(3):                       # 线材盘
            sx, sy = wN.p(ba + 0.20 + k * 0.26, 0.36 + 0.12)
            cyl("ch_sp%d" % k, r=0.10, h=0.06, rot=(0, 90, 0),
                loc=(sx, sy, 1.02), material=M["plastic_d"], collection=g,
                verts=16)
        tx, ty = wN.p(ba + bw / 2 - 0.40, 0.36)
        box("ch_tbox", wN.size(0.40, 0.26, 0.20), loc=(tx, ty, 1.03),
            material=M["red"], collection=g, bevel=0.010)

    # ---- 北墙门东边：钉板 + 打印出来的一叠图
    for a0, a1 in gaps(wN, ds, margin=0.30):
        if a1 - a0 < 1.1 or (a0 + a1) / 2.0 <= ba:
            continue
        am = (a0 + a1) / 2.0
        nx2, ny2 = wN.p(am, 0.04)
        notice_board(g, M, (nx2, ny2, 1.70), w=1.20, h=0.90,
                     rot=(0, 0, wN.face()), key="darkfloor")
        _frames(g, M, wN, am - 0.9, am + 0.9, n=2, z=2.45, key="accent2")

    # ---- 一张小圆桌 + 两把椅（东南角，机柜前面那块空地）
    rt = (2.30, -2.10)
    if S.take("小圆桌", rt, 1.10, 1.10):
        cyl("ch_rt", r=0.55, h=0.04, loc=(rt[0], rt[1], 0.73),
            material=M["darkfloor"], collection=g, verts=28)
        cyl("ch_rl", r=0.055, h=0.71, loc=(rt[0], rt[1], 0.355),
            material=M["alu_dark"], collection=g, verts=10)
        cyl("ch_rb", r=0.34, h=0.03, loc=(rt[0], rt[1], 0.015),
            material=M["alu_dark"], collection=g, verts=22)
        for i, a in enumerate((1.2, 4.3)):
            cx3 = rt[0] + math.cos(a) * 0.90
            cy3 = rt[1] + math.sin(a) * 0.90
            if S.take("小圆桌椅%d" % i, (cx3, cy3), 0.62, 0.62, soft=True):
                _armchair(g, M, (cx3, cy3), yaw=math.degrees(a) + 180.0,
                          key="plastic", name="ch_rc%d" % i)
        box("ch_rp", (0.13, 0.18, 0.008), loc=(rt[0] - 0.10, rt[1] + 0.08,
                                               0.756),
            rot=(0, 0, 14), material=M["paper"], collection=g)

    # ---- 地上一条青色导流带：门口 -> 工作台。**这一层唯一一条**，
    #      既是灯又是路标，而且在纯黑地面上一眼看得见
    dax, day = wN.p(1.50, 0.55)          # 门在北墙 at=+1.5，见几何模块
    for k in range(9):
        t = k / 8.0
        px = dax + (DX - dax) * t
        py = day + (DY + 0.95 - day) * t
        box("ch_str%d" % k, (0.05, 0.26, 0.006), loc=(px, py, 0.006),
            rot=(0, 0, math.degrees(math.atan2(DY + 0.95 - day, DX - dax))),
            material=M["neon"], collection=g)
    area("ch_str_lit", loc=((dax + DX) / 2, (day + DY) / 2, 0.30),
         size=(3.0, 3.0), energy=2.2, color=(0.20, 0.70, 1.00), collection=gl)

    # ---- 天花：一条冷槽灯（**不是白顶灯**）+ 桥架
    box("ch_cove", (W / 2 - 1.2, 0.05, 0.02), loc=(0.0, D / 2 - 0.55,
                                                   H - 0.10),
        material=M["neon"], collection=g)
    area("ch_cove_lit", loc=(0.0, D / 2 - 0.75, H - 0.20),
         size=(W * 0.7, 0.5), energy=6.0, color=(0.22, 0.66, 0.92),
         collection=gl)
    wall_pipe(g, M, (-W / 2 + 0.6, 1.30, H - 0.18), (W / 2 - 0.6, 1.30,
                                                     H - 0.18),
              r=0.032, mat_key="alu_dark", clips=5, name="ch_tray")
    dome_cam(g, M, (0.0, 1.9, H - 0.02), name="ch_dome")

    # **一支白顶灯都不开**，见函数头。但**要给一层很弱的底光** ——
    # 全靠那块标的话，转到没有标的那半边就是一整片死黑，
    # 玩家会以为图没加载出来（实测第一版进游戏就是这样）。
    area("ch_amb", loc=(0.0, 0.0, H - 0.10), size=(W * 0.8, D * 0.8),
         energy=1.6, color=(0.30, 0.62, 0.82), collection=gl)
    led_linear(g, M, (0.0, 0.0, H - 0.04), length=2.6, axis="x",
               energy=0.0, on=False)


# ---------------------------------------------------------------- 创始人办公室
def f6_founder(g, gl, M, W, D, H, ds, dps, S):
    """创始人办公室。**真人大小玻璃展柜里那只普通体牛来**（用户令 2026-09-07）。

    展柜是这间屋的主角：一只 1.95 m 的牛来站在射灯下的玻璃柜里，
    像企业门厅那种初代吉祥物展示。桌子、书柜、老照片都是配角 ——
    它们的作用是让那只柜子读作「被供起来的」，而不是「随便摆着的」。

    **是普通体不是升级体**（NIULAI_GLB）。

    ## 2026-09-07 重建

    书柜原来用 `_kit.shelving`（只会沿 X 长），摆到东墙上**探出去 0.7 m**；
    屋子中间一大片空地。现在书柜走 `_bookcase(wE, ...)`，
    东北角补一组沙发 + 矮几，西墙展柜两侧加奖杯架，北墙一整面老照片。
    """
    wN, wS, wE, wW = Wall("N", W, D), Wall("S", W, D), Wall("E", W, D), Wall("W", W, D)

    # ---- 展柜：西墙正中，朝屋里（+x）
    CA, CO = 0.0, 0.90                       # 沿墙位置 / 离墙多远（柜心）
    CW, CD = 1.34, 1.16                      # 沿墙宽 / 进深
    px, py = wW.p(CA, CO)
    S.hold_on(wW, "展柜", CA, CO, CW, CD)
    box("case_base", wW.size(CW, CD, 0.36), loc=(px, py, 0.18),
        material=M["darkfloor"] if "darkfloor" in M else M["black"],
        collection=g, bevel=0.012)
    box("case_step", wW.size(CW + 0.14, CD + 0.14, 0.06), loc=(px, py, 0.03),
        material=M["darkfloor"] if "darkfloor" in M else M["black"],
        collection=g, bevel=0.010)
    gh = 2.30                                # 柜内净高：1.95 的牛还有余量
    for s in (-1, 1):
        ax, ay = wW.p(CA + s * CW / 2, CO)
        box("case_ga%d" % s, wW.size(0.004, CD, gh), loc=(ax, ay,
                                                          0.36 + gh / 2),
            material=M["glass6"], collection=g)
        bx, by = wW.p(CA, CO + s * CD / 2)
        box("case_gb%d" % s, wW.size(CW, 0.004, gh), loc=(bx, by,
                                                          0.36 + gh / 2),
            material=M["glass6"], collection=g)
    box("case_top", wW.size(CW + 0.06, CD + 0.06, 0.06), loc=(px, py,
                                                              0.36 + gh + 0.03),
        material=M["alu_dark"], collection=g, bevel=0.008)
    for sa in (-1, 1):
        for so in (-1, 1):
            cx4, cy4 = wW.p(CA + sa * CW / 2, CO + so * CD / 2)
            box("case_p%d%d" % (sa, so), (0.024, 0.024, gh / 2),
                loc=(cx4, cy4, 0.36 + gh / 2), material=M["alu_dark"],
                collection=g)
    # ---- 柜里那只牛来
    #
    # **朝向**：模型自身面朝 -Y。绕 Z 转 θ 之后 -Y 变成 (sinθ, -cosθ)，
    # 要让它面向屋里（法线 n）就是 θ = atan2(n.x, -n.y)。
    # 摆错就是一只背对玩家的牛 —— 而那正是这间屋唯一要看的东西。
    yaw = math.degrees(math.atan2(wW.n[0], -wW.n[1]))
    e = import_model("niulai", loc=(px, py, 0.36), rot=(0, 0, yaw),
                     target_size=NIULAI_H, collection=g, name="founder_niulai",
                     file=NIULAI_GLB, drop=DROP)
    if e is None:
        print("[f6_props] !! 牛来模型没导进来，展柜里是空的")
    # 柜顶射灯。**用 area 不用 spot**：`_lib.spot()` 是按 `rot` 转的、
    # 不是按目标点瞄的，而这盏灯就在牛正上方 20 cm，往下打就行。
    area("case_spot", loc=(px, py, 0.36 + gh - 0.10), size=(0.60, 0.60),
         energy=46.0, color=(1.00, 0.93, 0.80), collection=gl)
    # 柜前一块说明牌（**不写字**，界面文字一律 Label，见 memory）
    qx, qy = wW.p(CA, CO - CD / 2 - 0.22)
    box("case_plq", wW.size(0.22, 0.14, 0.014), loc=(qx, qy, 0.20),
        rot=(0, 0, 0), material=M["brass"] if "brass" in M else M["alu"],
        collection=g, bevel=0.004)
    _rug(g, M, (px + 1.55, py), 1.9, 2.4, name="case_rug")

    # ---- 展柜两侧：两组奖杯架（把西墙填满，也让展柜读作「中间那一件」）
    for s in (-1, 1):
        aa = CA + s * 2.60
        if not S.take_on(wW, "奖杯架%d" % s, aa, 0.18, 1.1, 0.36):
            continue
        _cabinet(g, M, wW, aa, 1.1, d=0.36, h=0.92, name="fd_tc%d" % s)
        for k in range(3):
            tx3, ty3 = wW.p(aa - 0.34 + k * 0.34, 0.22)
            cyl("fd_tr%d_%d" % (s, k), r=0.045, h=0.05, loc=(tx3, ty3, 0.955),
                material=M["brass"] if "brass" in M else M["alu"],
                collection=g, verts=14)
            box("fd_tr%d_%db" % (s, k), (0.030, 0.030, 0.07 + k * 0.015),
                loc=(tx3, ty3, 1.05 + k * 0.015),
                material=M["brass"] if "brass" in M else M["alu"],
                collection=g, bevel=0.006)
        _frames(g, M, wW, aa - 0.6, aa + 0.6, n=2, z=1.72, key="paper")

    # ---- 办公桌：东南，背对南窗、面朝北门
    DX, DY = 1.70, -2.15
    _rug(g, M, (DX, DY - 0.20), 3.6, 2.8, name="fd_rug")
    if S.take("办公桌", (DX, DY), 1.05, 2.40):
        _desk(g, M, (DX, DY), w=2.40, d=1.05, yaw=90.0, name="fd_dk", ped=1)
        _desk_lamp(g, gl, M, (DX + 0.72, DY - 0.16), name="fd_lamp")
        box("fd_cal", (0.10, 0.14, 0.075), loc=(DX - 0.30, DY + 0.30, 0.825),
            rot=(0, 0, -14), material=M["paper"], collection=g, bevel=0.006)
        for i in range(4):
            box("fd_pp%d" % i, (0.18, 0.13, 0.007),
                loc=(DX + 0.36, DY - 0.34 + i * 0.03, 0.79 + i * 0.007),
                rot=(0, 0, 6 - i * 5), material=M["paper"], collection=g)
        cyl("fd_pen", r=0.038, h=0.10, loc=(DX - 0.66, DY + 0.16, 0.80),
            material=M["alu_dark"], collection=g, verts=12)
        mug(g, M, (DX - 0.62, DY - 0.24, 0.785), key="white", name="fd_mug")
        _monitor(g, gl, M, (DX - 0.10, DY + 0.26), z=0.79, w=0.58, h=0.36,
                 yaw=-96.0, name="fd_mon", energy=8.0)
    if S.take("办公椅", (DX, DY - 1.05), 0.66, 0.66, soft=True):
        _armchair(g, M, (DX, DY - 1.05), yaw=90.0, key="fabric", name="fd_ch")

    # ---- 东墙一整面书柜
    if S.take_on(wE, "书柜", 0.0, 0.18, 2.8, 0.36):
        _bookcase(g, M, wE, 0.0, 2.8, h=2.05, d=0.36, tiers=5, name="fd_bk",
                  seed=33)

    # ---- 东北角会客：沙发 + 矮几 + 单椅
    if S.take_on(wE, "会客沙发", -2.65, 0.50, 1.9, 0.86):
        _sofa(g, M, wE, -2.65, w=1.9, d=0.86, name="fd_sf")
    if S.take("会客矮几", (3.35, 2.65), 1.05, 0.60):
        _low_table(g, M, (3.35, 2.65), w=1.05, d=0.60, name="fd_lt")
        for k in range(2):
            mug(g, M, (3.22 + k * 0.26, 2.58, 0.442), key="white",
                name="fd_cup%d" % k)
    if S.take("会客单椅", (2.45, 3.35), 0.68, 0.68):
        _armchair(g, M, (2.45, 3.35), yaw=0.0, key="fabric", name="fd_ac")
    _floor_lamp(g, gl, M, (W / 2 - 0.62, D / 2 - 0.62), name="fd_fl",
                energy=15.0)

    # ---- 北墙：老照片墙 + 酒柜
    for a0, a1 in gaps(wN, ds, margin=0.35):
        if a1 - a0 < 0.9:
            continue
        am = (a0 + a1) / 2.0
        _frames(g, M, wN, a0 + 0.2, a1 - 0.2,
                n=max(2, min(4, int((a1 - a0) / 0.95))), z=1.66, key="paper",
                stagger=0.42)
        if am < 0 and a1 - a0 >= 1.3 \
                and S.take_on(wN, "酒柜", am, 0.28, 1.30, 0.50):
            _cabinet(g, M, wN, am, 1.30, d=0.50, h=1.05, name="fd_bar")
            for k in range(3):
                bx3, by3 = wN.p(am - 0.34 + k * 0.30, 0.32)
                cyl("fd_dec%d" % k, r=0.055, h=0.20 + k * 0.03,
                    loc=(bx3, by3, 1.16 + k * 0.015),
                    material=M["glass"], collection=g, verts=14)
            for k in range(3):
                gx3, gy3 = wN.p(am + 0.28 + k * 0.11, 0.24)
                cyl("fd_gls%d" % k, r=0.030, h=0.10, loc=(gx3, gy3, 1.11),
                    material=M["glass"], collection=g, verts=12)

    _plant(g, M, (-W / 2 + 0.62, -D / 2 + 0.70), h=1.45, name="fd_p1")
    _plant(g, M, (-W / 2 + 0.62, D / 2 - 0.62), h=1.30, name="fd_p2")
    ceiling_speaker(g, M, (-1.4, 1.6, H - 0.01), name="fd_spk")
    # 顶灯只留一支很弱的暖光：主角是展柜那盏射灯
    led_linear(g, M, (1.2, D / 2 - 2.2, H - 0.04), length=2.6, axis="x",
               energy=16.0, on=True, lights_collection=gl)
    led_linear(g, M, (1.2, -D / 2 + 2.4, H - 0.04), length=2.6, axis="x",
               energy=0.0, on=False)


# ---------------------------------------------------------------- 法务档案室
def f6_arch(g, gl, M, W, D, H, ds, dps, S):
    """法务档案室。两排密集架 + 纸箱 + 一把折梯。这一层唯一不开窗的房间。

    **架子沿墙摆、中间留过道** —— 既是真实做法，也是「别挡门、中心留空」
    那两条规矩的自然结果。这间屋体检下来占地率 95%，是全层最满的一间，
    重建只补了一张理货台和几件小东西。
    """
    # ## 2026-09-07：货架**转了 90 度**
    #
    # 原来直接调 `shelving(loc=(±1.25, y))` —— 而它只会**沿 X 长**，
    # 一组 1.7 m 的架子横在一间只有 3.6 m 宽的屋里，
    # 两头各探进墙里 0.30 m（体检报告里 arch 那 56 条全是这个）。
    # 这间屋是**南北长**的，架子当然该顺着南北排。
    wW, wE = Wall("W", W, D), Wall("E", W, D)
    for k, wl in enumerate((wW, wE)):
        for j, a in enumerate((-3.0, -1.1, 0.8, 2.7)):
            if not S.take_on(wl, "货架%d%d" % (k, j), a, 0.24, 1.70, 0.45):
                continue
            along(wl, a, 0.24,
                  lambda loc, sd=k * 41 + j * 7: shelving(
                      g, M, loc, w=1.70, d=0.45, h=2.10, tiers=6,
                      filled=True, seed=1000 + sd))
    # 地上几摞纸箱
    for i, (bx, by) in enumerate(((-0.9, D / 2 - 1.4), (0.8, -D / 2 + 1.3))):
        if not free((bx, by), dps, r=0.5):
            continue
        for k in range(2 + i):
            box("ar_bx%d%d" % (i, k), (0.24, 0.18, 0.14),
                loc=(bx + k * 0.03, by, 0.14 + k * 0.28),
                rot=(0, 0, (k * 11) % 14 - 7), material=M["ply"],
                collection=g, bevel=0.006)
    # 北墙门两侧：一张理货台 + 一台四斗文件柜
    wN = Wall("N", W, D)
    for a0, a1 in gaps(wN, ds, margin=0.30):
        am = (a0 + a1) / 2.0
        if a1 - a0 < 0.8:
            continue
        if am < 0 and S.take_on(wN, "理货台", am, 0.32, min(1.2, a1 - a0 - 0.2),
                                0.55):
            _cabinet(g, M, wN, am, min(1.2, a1 - a0 - 0.2), d=0.55, h=0.90,
                     key="ply", top="steel", name="ar_bench")
            bx, by = wN.p(am, 0.36)
            for k in range(3):
                box("ar_bp%d" % k, (0.13, 0.18, 0.010),
                    loc=(bx + 0.02 * k, by - 0.04 * k, 0.92 + k * 0.010),
                    rot=(0, 0, 7 - k * 6), material=M["paper"], collection=g)
        elif am > 0 and S.take_on(wN, "文件柜", am, 0.30, 0.50, 0.60):
            fx2, fy2 = wN.p(am, 0.30)
            box("ar_fc", wN.size(0.50, 0.60, 1.32), loc=(fx2, fy2, 0.66),
                material=M["alu_dark"], collection=g, bevel=0.010)
            for k in range(4):
                dx2, dy2 = wN.p(am, 0.30 + 0.31)
                box("ar_fd%d" % k, wN.size(0.44, 0.02, 0.28),
                    loc=(dx2, dy2, 0.20 + k * 0.32), material=M["alu"],
                    collection=g, bevel=0.006)
                box("ar_fh%d" % k, wN.size(0.12, 0.03, 0.020),
                    loc=(dx2, dy2, 0.20 + k * 0.32), material=M["black"],
                    collection=g)
    # 折梯靠墙
    lx, ly = _on_wall(_free_wall(ds, ("S", "N", "W", "E")), W, D, 1.4, out=0.18)
    for s in (-1, 1):
        box("ar_ld%d" % s, (0.03, 0.03, 0.85), loc=(lx + s * 0.16, ly, 0.85),
            rot=(6 * s, 0, 0), material=M["alu"], collection=g)
    for k in range(4):
        box("ar_lr%d" % k, (0.17, 0.02, 0.012), loc=(lx, ly, 0.32 + k * 0.36),
            material=M["alu"], collection=g)
    # 冷白顶灯两支，一支灭
    for i, on in enumerate((True, False)):
        led_linear(g, M, (0.0, -D / 4 + i * D / 2, H - 0.04), length=2.4,
                   axis="x", energy=42.0 if on else 0.0, on=on,
                   lights_collection=gl if on else None)
