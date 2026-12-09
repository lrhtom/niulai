# -*- coding: utf-8 -*-
"""
f4_props.py —— 4F 玩偶总装车间**往屋里塞什么**

`build_f4.py` 管外壳、灯、相机、渲染参数；这个文件管内容。
一个 `kind` 一个函数，`fill()` 分发。21 间屋归 9 类：

    line    总装线 A-D    骨架 / 填充 / 缝合 / 装眼，四道工序各不一样
    corr    北/中通道     六段，只有地面漆线和头顶管线，是"空"的那一半
    oven    喷涂烘道      喷涂间 / 烘道前后段 / 冷却段，层高只有 2.5
    air     氧气充填站    整层唯一的满瓶点
    hypo    制氮机房      整层缺氧的原因就摆在这儿
    stage   成品暂存区    下线的玩偶码在托盘上等发货
    lobby   交接班室      玩家的落点
    stair   楼梯间        死胡同 + 挂壁应急氧气
    ele     货梯          从 3F 上来的那台

## 一条硬规矩：**别挡住门**

这一夜是点击式移动，门就是按钮。任何家具挡在门和相机之间，
`build_f4.shoot()` 的射线自检就会报「门 X 被 Y 挡住」——
所以大件一律沿墙摆或者摆在房间中轴上，门前 1.2 m 留空。

`aisle_clear()` 把这条规矩写成了函数：给一个点，它告诉你这点离最近的门有多远。

## 第二条：**每间屋至少一颗自己会亮的灯**

手电筒照不到的地方是全黑的。一间屋要是一颗常亮的灯都没有，
玩家转过去看到的就是纯黑一片，读作"图没加载"。所以每间屋都留了
指示灯 / 出口牌 / 屏幕微光 —— 它们同时也是**地标**：在黑里看见三颗红点
就知道那是制氮机房。这不是装饰，是这一层唯一的方向感来源。
"""

import importlib
import math
import random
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
## 工厂不是办公楼：地面全是环氧自流平（`floor`），墙是清水混凝土或者
## 涂装钢板，天花**不做吊顶**（`concrete2` = 裸露楼板）—— 车间就是这样，
## 而且裸楼板让头顶的管线和吊挂线有地方挂。
##
## 烘道是例外：内壁是不锈钢板（`tile_wall` 的白瓷砖最接近抛光内衬），
## 地面也换成瓷砖 —— 喷涂区要能冲洗。
FINISH = {
    "line":  ("floor", "concrete", "concrete2"),
    "corr":  ("floor", "concrete", "concrete2"),
    "oven":  ("floor_tile", "panel", "panel"),
    "air":   ("floor", "concrete", "concrete2"),
    "hypo":  ("floor", "concrete", "concrete2"),
    "stage": ("floor", "concrete", "concrete2"),
    "lobby": ("floor", "white", "concrete2"),
    "stair": ("floor", "concrete", "concrete2"),
    "ele":   ("floor", "alu_dark", "alu_dark"),
    # 注：货梯只有 3.0 x 3.2 m，四面墙离相机不到 1.6 m。手电筒是平方反比的，
    # 这么近**必然**过曝 —— 所以这间屋的材质要比别处再暗一档，见 f4_ele()。
}

## 门前留空的半径（米）。大件不许摆进这个圈。
DOOR_KEEP = 1.25

## 吊在头顶那批半成品玩偶的毛毡色。**照电影里那五只配的**
## （见项目根的 NIULAI.md）：牛来的白、豹拉的土黄、狼的灰、蛇的墨绿、
## 牛妈妈的暖黄。全用同一种灰的话，吊了一排也读不出"这是玩偶厂"。
##
## 值都压得很暗（0.10~0.20）：它们只被手电筒扫到，亮一点就变成一排灯笼。
DOLL_COLS = [
    (0.190, 0.180, 0.168),      # 牛来 · 脏白
    (0.200, 0.132, 0.052),      # 豹拉 · 土黄
    (0.098, 0.100, 0.108),      # 狼 · 灰
    (0.052, 0.098, 0.070),      # 蛇 · 墨绿
    (0.215, 0.150, 0.048),      # 牛妈妈 · 暖黄
]


def extra_mats(M):
    """工厂专用、`_kit.mats_all()` 里没有的几种。**幂等** —— 每间屋都会调一次。"""
    if "panel" not in M:
        # 涂装夹芯板：喷涂/烘道的内壁。第一版用了 `tile_wall`（白瓷砖），
        # 渲出来整条烘道白得发亮，"整层是黑的"这条就废了。
        # 0.165 不是 0.255：上一版渲出来整条烘道还是浅灰的，
        # 压到 0.165 之后手电筒扫过才有"从黑里捞出一段管子"的感觉。
        M["panel"] = mat("mat_f4_panel", (0.165, 0.163, 0.152), rough=0.55,
                         spec=0.30)
    if "rust" not in M:
        M["rust"] = mat("mat_f4_rust", (0.115, 0.062, 0.036), rough=0.92)
    if "hazard" not in M:
        # 黄黑斜纹：机器周围的警戒地漆
        M["hazard"] = mat_stripe("mat_f4_hazard", c1=(0.32, 0.24, 0.03),
                                 c2=(0.035, 0.035, 0.035), scale=26.0)
    for i, c in enumerate(DOLL_COLS):
        k = "doll%d" % i
        if k not in M:
            M[k] = mat("mat_f4_" + k, c, rough=0.94, spec=0.10)
    return M


# ================================================================ 通用
def exit_lamp(g, gl, M, loc, rot=(0, 0, 0)):
    """出口牌的转发。**参数顺序跟 build_f4 那个不一样**（这边是 g, gl, M）——
    这个文件里所有房间函数的签名都是 (g, gl, M, ...)，保持一致比省一层包装重要。

    延迟 import：build_f4 在模块级 import 本文件的兄弟（f4_props 由它 reload），
    模块级反向 import 会撞上半初始化的模块。
    """
    from build_f4 import exit_lamp as _el
    _el(g, M, gl, loc, rot=rot)


def door_pts(W, D, ds):
    """每扇门在房间局部坐标里的位置（只要 x/y）。"""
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
    """这点离最近的门有多远（米）。"""
    if not dps:
        return 99.0
    return min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in dps)


def ok_here(p, dps, keep=DOOR_KEEP):
    return aisle_clear(p, dps) >= keep


def los_clear(p, dps, r=0.55):
    """这点是不是**不挡在"相机 -> 门"那条线上**。

    ## 为什么光有 ok_here 不够

    第一版只查"离门够不够远"。结果 14 扇门被挡住 —— 挡它们的东西大多
    离门好几米，但**正好蹲在视线中间**：走廊柱子离东头那扇门 6.8 m，
    可它就杵在相机和门的连线上，一样什么都看不见。

    "离门远"和"不挡门"是两回事。这个函数查的是后者：点到线段
    (相机原点 -> 门口) 的垂距。r 给这件家具的横向半径。
    """
    for q in dps:
        L2 = q[0] * q[0] + q[1] * q[1]
        if L2 < 1e-9:
            continue
        t = max(0.0, min(1.0, (p[0] * q[0] + p[1] * q[1]) / L2))
        dx, dy = p[0] - q[0] * t, p[1] - q[1] * t
        if math.hypot(dx, dy) < r:
            return False
    return True


def free(p, dps, keep=DOOR_KEEP, r=0.55):
    """摆大件之前一律问这一句：既不堵门口，也不挡视线。"""
    return ok_here(p, dps, keep) and los_clear(p, dps, r)


def lane(g, M, W, D, dps, axis="x", offs=(0.0,), key="accent2"):
    """地面上的**通道漆线**。工厂地面永远有这几条黄线，而且它们
    正好是黑暗里最容易被手电筒扫到的东西 —— 一照就知道路往哪儿走。"""
    for i, o in enumerate(offs):
        if axis == "x":
            floor_tape(g, M, (-W / 2 + 0.3, o), (W / 2 - 0.3, o), w=0.07,
                       key=key, name="lane%d" % i)
        else:
            floor_tape(g, M, (o, -D / 2 + 0.3), (o, D / 2 - 0.3), w=0.07,
                       key=key, name="lane%d" % i)


def roof_run(g, M, W, D, H, axis="x", at=0.0, n_pipe=3):
    """头顶的桥架 + 管线。`ceiling_services` 只会沿 Y 排，这里包一层转轴。"""
    if axis == "y":
        ceiling_services(g, M, -D / 2 + 0.2, D / 2 - 0.2, x=at, z=H - 0.42,
                         n_pipe=n_pipe, side=1)
        return
    # 沿 X：自己摆，别转整组（转组会把吊杆也转倒）
    box("tray_x", ((W - 0.4) / 2, 0.16, 0.035), loc=(0, at, H - 0.42),
        material=M["steel"], collection=g)
    for i in range(n_pipe):
        cyl("pipe_x%d" % i, r=0.045, h=W - 0.4, rot=(0, 90, 0),
            loc=(0, at + 0.30 + i * 0.13, H - 0.48),
            material=M["steel"], collection=g, verts=12)
    for i in range(int((W - 0.4) / 1.8) + 1):
        box("hang_x%d" % i, (0.012, 0.012, 0.10),
            loc=(-W / 2 + 0.2 + i * 1.8, at, H - 0.29),
            material=M["steel"], collection=g)


def girders(g, M, W, D, H, n=3):
    """裸露的钢梁。车间抬头就是这个 —— 顺带把 4.6 m 的层高说清楚。"""
    for i in range(n):
        y = -D / 2 + (i + 0.5) * D / n
        box("gird%d" % i, (W / 2, 0.09, 0.22), loc=(0, y, H - 0.24),
            material=M["steel"], collection=g)
        for sx in (-1, 1):
            box("gbrc%d%d" % (i, sx), (0.30, 0.06, 0.06),
                loc=(sx * (W / 2 - 0.32), y, H - 0.52),
                material=M["steel"], collection=g, rot=(0, sx * 22, 0))


def conveyor(g, M, x0, x1, y, z=0.86, w=0.62, name="cv"):
    """带式输送机。一条黑皮带 + 两根侧梁 + 几条腿。"""
    L = abs(x1 - x0)
    cx = (x0 + x1) / 2.0
    box(name + "_belt", (L / 2, w / 2, 0.014), loc=(cx, y, z),
        material=M["rubber"], collection=g)
    for sy in (-1, 1):
        box(name + "_rail%d" % sy, (L / 2, 0.035, 0.055),
            loc=(cx, y + sy * (w / 2 + 0.04), z + 0.02),
            material=M["alu"], collection=g)
    n = max(2, int(L / 1.8))
    for i in range(n + 1):
        xx = x0 + (x1 - x0) * i / float(n)
        for sy in (-1, 1):
            box(name + "_leg%d%d" % (i, sy), (0.03, 0.03, z / 2),
                loc=(xx, y + sy * (w / 2 - 0.02), z / 2),
                material=M["steel"], collection=g)
    # 头尾滚筒
    for xx in (x0, x1):
        cyl(name + "_drum", r=0.075, h=w, rot=(90, 0, 0), loc=(xx, y, z - 0.06),
            material=M["steel"], collection=g, verts=14)


def hang_line(g, M, x0, x1, y, z, n_hook=6, name="hl", drop=0.55,
              carry=True, seed=3, dps=None, keep_r=0.62):
    """**吊挂输送线**：一根工字轨 + 一串挂钩，钩上吊着半成品玩偶。

    这是这一层最有辨识度的一件东西 —— 手电筒往上一照，一排玩偶壳子
    悬在头顶轻轻晃。它同时解释了 4.6 m 的层高为什么必要。
    """
    rng = random.Random(seed)
    L = abs(x1 - x0)
    cx = (x0 + x1) / 2.0
    box(name + "_rail", (L / 2, 0.045, 0.075), loc=(cx, y, z),
        material=M["steel"], collection=g)
    for i in range(int(L / 2.2) + 1):
        box(name + "_hang%d" % i, (0.015, 0.015, 0.16),
            loc=(x0 + i * 2.2, y, z + 0.23), material=M["steel"], collection=g)
    for k in range(n_hook):
        xx = x0 + (x1 - x0) * (k + 0.5) / n_hook
        # **挂钩自己让开门**：吊在头顶的半成品是全屋唯一会横穿视线的东西
        # （轨在墙边，可玩偶吊下来正好落在门的高度上）。落在"相机->门"
        # 那条线上的这一只干脆不挂 —— 少一只没人数得出来，挡住一扇门是
        # 这一夜走不下去。
        if dps is not None and not los_clear((xx, y), dps, keep_r):
            continue
        cyl(name + "_tro%d" % k, r=0.038, h=0.05, rot=(90, 0, 0),
            loc=(xx, y, z - 0.05), material=M["steel"], collection=g, verts=10)
        cyl(name + "_wire%d" % k, r=0.006, h=drop, loc=(xx, y, z - 0.05 - drop / 2),
            material=M["steel"], collection=g, verts=6)
        if not carry:
            continue
        # 半成品：一个椭球身子 + 一颗头。**不导模型** —— 21 间屋要是每间都
        # 拉一次 7 MB 的 GLB，建场景比渲染还慢，而且吊在头顶只有一个剪影。
        zz = z - 0.05 - drop
        sc = 0.75 + rng.random() * 0.5
        # **一钩一色**：五只角色的毛毡轮着来（DOLL_COLS）。同色的一排
        # 在手电筒下是一串一样的白团，读不出是玩偶；换了色就一眼看懂
        # "这是流水线上还没做完的它们"。
        mk = M.get("doll%d" % (k % len(DOLL_COLS)), M["felt"])
        sphere(name + "_b%d" % k, r=0.17 * sc, loc=(xx, y, zz - 0.18 * sc),
               scale=(1.0, 0.85, 1.25), material=mk, collection=g,
               segments=16, rings=10)
        sphere(name + "_h%d" % k, r=0.115 * sc, loc=(xx, y, zz + 0.02 * sc),
               material=mk, collection=g, segments=16, rings=10)
        for se in (-1, 1):        # 两只耳朵 —— 有耳朵才是玩偶，不是球
            sphere(name + "_e%d_%d" % (k, se), r=0.045 * sc,
                   loc=(xx + se * 0.085 * sc, y, zz + 0.105 * sc),
                   material=mk, collection=g, segments=10, rings=6)


def cab(g, M, loc, w=0.9, d=0.5, h=1.9, key="accent", leds=None, name="cab"):
    """电控柜 / 机台。leds 收集指示灯的世界坐标，交给 build_f4.standby 点亮。"""
    x, y, z = loc
    box(name, (w / 2, d / 2, h / 2), loc=(x, y, z + h / 2), material=M[key],
        collection=g, bevel=0.008)
    box(name + "_pl", (w / 2 - 0.06, 0.012, h / 2 - 0.22),
        loc=(x, y - d / 2 - 0.012, z + h / 2), material=M["alu_dark"],
        collection=g)
    box(name + "_scr", (0.13, 0.010, 0.09), loc=(x, y - d / 2 - 0.022, z + 1.42),
        material=M["screen"], collection=g)
    if leds is not None:
        for i in range(3):
            leds.append((x - 0.22 + i * 0.22, y - d / 2 - 0.03, z + 1.62))
    return name


def bottle(g, M, loc, r=0.115, h=1.45, key="accent2", name="btl"):
    """气瓶。工业气瓶是这一层的图腾 —— 玩家背的那一瓶就长这样。"""
    x, y, z = loc
    cyl(name, r=r, h=h - 0.16, loc=(x, y, z + (h - 0.16) / 2),
        material=M[key], collection=g, verts=18)
    cyl(name + "_sh", r=r * 0.72, h=0.10, loc=(x, y, z + h - 0.11),
        material=M[key], collection=g, verts=14)
    cyl(name + "_nk", r=0.028, h=0.10, loc=(x, y, z + h - 0.03),
        material=M["brass"], collection=g, verts=10)
    cyl(name + "_hw", r=0.055, h=0.016, loc=(x, y, z + h + 0.01),
        material=M["red"], collection=g, verts=12)


def cyl_tank(g, M, loc, r=0.55, h=3.1, key="alu", name="tank"):
    """立式罐 / 吸附塔。制氮机房那两根。"""
    x, y, z = loc
    cyl(name, r=r, h=h, loc=(x, y, z + h / 2), material=M[key], collection=g,
        verts=28)
    for zz in (0.35, h - 0.35):
        cyl(name + "_b%d" % int(zz * 10), r=r + 0.035, h=0.055,
            loc=(x, y, z + zz), material=M["steel"], collection=g, verts=28)
    cyl(name + "_cap", r=r * 0.98, h=0.12, loc=(x, y, z + h + 0.06),
        material=M["steel"], collection=g, verts=28)


def pallet(g, M, loc, rot=0.0, stack=3, name="plt"):
    """托盘 + 几层箱子。工厂地面最常见的一坨。"""
    x, y, z = loc
    box(name, (0.60, 0.50, 0.06), loc=(x, y, z + 0.06), rot=(0, 0, rot),
        material=M["ply"], collection=g)
    for i in range(stack):
        box(name + "_c%d" % i, (0.52, 0.42, 0.16),
            loc=(x, y, z + 0.12 + 0.16 + i * 0.33), rot=(0, 0, rot + i * 3.0),
            material=M["paper"], collection=g)


def cage_mesh(g, M, x0, x1, y0, y1, h=2.4, pitch=0.34, name="cg"):
    """铁丝网围栏。用竖杆 + 横杆装出网感 —— 真做网面在这个距离上看不出来，
    而面数会炸（一格 2 个三角 x 上千格 x 21 间屋）。"""
    for i in range(int((x1 - x0) / pitch) + 1):
        xx = x0 + i * pitch
        for yy in (y0, y1):
            box(name + "_vx%d_%d" % (i, int(yy * 10)), (0.008, 0.008, h / 2),
                loc=(xx, yy, h / 2), material=M["steel"], collection=g)
    for j in range(int((y1 - y0) / pitch) + 1):
        yy = y0 + j * pitch
        for xx in (x0, x1):
            box(name + "_vy%d_%d" % (j, int(xx * 10)), (0.008, 0.008, h / 2),
                loc=(xx, yy, h / 2), material=M["steel"], collection=g)
    for zz in (0.35, h * 0.55, h - 0.06):
        box(name + "_h0%d" % int(zz * 10), ((x1 - x0) / 2, 0.010, 0.010),
            loc=((x0 + x1) / 2, y0, zz), material=M["steel"], collection=g)
        box(name + "_h1%d" % int(zz * 10), ((x1 - x0) / 2, 0.010, 0.010),
            loc=((x0 + x1) / 2, y1, zz), material=M["steel"], collection=g)
        box(name + "_h2%d" % int(zz * 10), (0.010, (y1 - y0) / 2, 0.010),
            loc=(x0, (y0 + y1) / 2, zz), material=M["steel"], collection=g)
        box(name + "_h3%d" % int(zz * 10), (0.010, (y1 - y0) / 2, 0.010),
            loc=(x1, (y0 + y1) / 2, zz), material=M["steel"], collection=g)


def o2_cabinet(g, M, W, D, wall, at, leds, name="o2c"):
    """挂壁应急氧气箱。**楼梯间那两个补气点就是它**（geom 的 O2）。

    做成一个亮橙色的箱子 + 一颗绿灯 —— 在全黑的楼梯间里，那颗绿灯是
    玩家唯一能远远看见的东西，等于"这儿有气"这条信息被画面自己说出来了。
    """
    from build_f4 import _wp, _WROT
    p = _wp(wall, W, D, at, 0.0, 0.14, 1.35)
    box(name, (0.34, 0.14, 0.42), loc=p, rot=(0, 0, _WROT[wall]),
        material=M["accent2"], collection=g, bevel=0.012)
    # 观察窗贴在**箱面上**（n=0.285）。第一版给的 n=0.02 在墙皮上，
    # 而箱子占 n 0~0.28 —— 窗户整块埋在箱子里面，等于没画。
    p2 = _wp(wall, W, D, at, 0.0, 0.285, 1.35)
    box(name + "_gl", (0.26, 0.010, 0.30), loc=p2, rot=(0, 0, _WROT[wall]),
        material=M["glass_dark"], collection=g)
    # 绿灯贴在箱子**正面外沿**（n=0.29 = 箱厚 0.28 再往外一点点）：
    # 第一版给的是 n=0.02，灯埋在箱子里面，全黑的楼梯间里什么都看不见 ——
    # 而"远远看见一颗绿灯"正是这两间屋存在的意义。
    leds.append(_wp(wall, W, D, at, 0.24, 0.30, 1.62))
    # 箱面上那个白十字，跟手机地图上的补给标记是同一个符号
    for a, b in (((0.20, 0.030), 0), ((0.030, 0.20), 1)):
        box(name + "_x%d" % b, (a[0], 0.008, a[1]),
            loc=_wp(wall, W, D, at, 0.0, 0.302, 1.35),
            rot=(0, 0, _WROT[wall]), material=M["white"], collection=g)
    return p


def power_cabinet(g, M, W, D, wall, at, leds, n=3, name="pwc"):
    """挂壁**充电柜**。冷却段那个充电点就是它（geom 的 POWER）。

    跟 `o2_cabinet` 是**一对**，故意做成同一个语法、不同的词：

        氧气箱   亮橙色 + 白十字 + 一颗**绿**灯 —— "这儿有气"
        充电柜   琥珀色 + 白闪电 + 一排**绿**灯 —— "这儿有电"

    区别不靠颜色靠**符号和数量**：一个箱子 vs 一排柜子。整层是黑的、
    只有闪光灯那一下能看清，颜色在爆闪的高光下会被冲淡，形状不会。

    做成一排（默认 3 格）而不是一个大箱子：一排充电位是"工具在这儿充电"
    最没有歧义的画法 —— 真车间的电动工具就是这么一格一格插着的。
    """
    from build_f4 import _wp, _WROT
    rot = (0, 0, _WROT[wall])
    for i in range(n):
        u = (i - (n - 1) / 2.0) * 0.66
        # 柜体
        box(name + "%d" % i, (0.29, 0.17, 0.40),
            loc=_wp(wall, W, D, at, u, 0.17, 1.30), rot=rot,
            material=M["alu_dark"], collection=g, bevel=0.010)
        # 柜门上的玻璃窗（看得见里面插着的电池）
        box(name + "%d_gl" % i, (0.22, 0.010, 0.28),
            loc=_wp(wall, W, D, at, u, 0.345, 1.30), rot=rot,
            material=M["glass_dark"], collection=g)
        # 里面那块电池 + 插在下面的连接头
        box(name + "%d_bt" % i, (0.10, 0.06, 0.16),
            loc=_wp(wall, W, D, at, u, 0.24, 1.26), rot=rot,
            material=M["alu_dark"], collection=g, bevel=0.008)
        # **每格一颗绿灯**：全黑的冷却段里，这一排绿灯就是"这儿能充电"
        # 这条信息 —— 跟氧气箱那颗灯同一个道理，让画面自己说出来。
        leds.append(_wp(wall, W, D, at, u, 0.36, 1.54))
    # 底下那条走线槽 —— 一排柜子共用一根，读起来才是"一套设备"不是"三个箱子"
    box(name + "_tr", (0.33 * n + 0.10, 0.07, 0.05),
        loc=_wp(wall, W, D, at, 0.0, 0.09, 0.98), rot=rot,
        material=M["alu_dark"], collection=g)
    # 柜子上方一块**琥珀标牌**，上面一个白闪电 —— 跟平板地图上的充电标记
    # 是同一个符号，也是全屋唯一的琥珀色（跟界面上"电力 = 琥珀"对得上）。
    #
    # **不贴在柜门上**：柜门中间是观察窗，闪电压上去就把里面的电池挡了。
    # 做成上方的标牌之后，闪光灯照到的第一眼就读得出来 ——
    # 真车间的设备标识本来也是钉在设备上方的。
    zb = 1.96
    box(name + "_sg", (0.30, 0.032, 0.20),
        loc=_wp(wall, W, D, at, 0.0, 0.06, zb), rot=rot,
        material=M["accent2"], collection=g, bevel=0.008)
    # 闪电 = 上斜 + 中横 + 下斜三段。
    #
    # **斜是绕 Y 转的**：Blender 的欧拉是 XYZ 序，先 Y 后 Z。片子本身躺在
    # XZ 平面（朝 ±y），绕 Y 转就是**在墙面内**斜过去，再由 Z 转到这面墙上 ——
    # 顺序反了片子会翻出墙外。第一版飘在柜子上方的那三块白片是**位置**
    # 给到了柜子顶上（z=1.74 > 柜顶 1.70），不是转的问题。
    for i, (du, dz, sx, sz, ry) in enumerate((
            (0.048, 0.088, 0.028, 0.078, 26.0),
            (0.0, 0.0, 0.072, 0.021, 0.0),
            (-0.048, -0.088, 0.028, 0.078, 26.0))):
        box(name + "_z%d" % i, (sx, 0.009, sz),
            loc=_wp(wall, W, D, at, du, 0.095, zb + dz),
            rot=(0.0, ry, _WROT[wall]), material=M["white"], collection=g)
    return _wp(wall, W, D, at, 0.0, 0.0, 0.0)


def _clear_x_on_wall(W, dps, wall_y, half=0.9, margin=0.55):
    """在这面墙上找一个**没有门**的横向位置钉东西（白板 / 告示板）。

    从几个候选位里挑离所有门最远的那个；全都太挤就返回 None ——
    **宁可不钉**。钉在门上的白板会被射线自检当成"门被挡住"，
    而且看着就是一块板糊在门洞上。
    """
    best, bx = -1.0, None
    for k in range(9):
        x = -W / 2 + 1.0 + k * (W - 2.0) / 8.0
        d = min([abs(x - q[0]) for q in dps
                 if abs(q[1] - wall_y) < 0.05] or [99.0])
        if d > best:
            best, bx = d, x
    return bx if best >= half + margin else None


# ================================================================ 分发
def fill(rid, kind, g, gl, M, W, D, H, ds):
    """往这间屋里塞东西。`leds` 收集自己会亮的指示灯，最后统一点亮。"""
    from build_f4 import standby, exit_lamp
    set_current(rid)               # 几个函数要知道自己是哪一间，见 _CUR
    dps = door_pts(W, D, ds)
    leds_r, leds_g = [], []
    fn = globals().get("f4_" + kind)
    if fn is None:
        print("[f4_props] !! 没有 %s 这一类的填充函数" % kind)
        return
    fn(g, gl, M, W, D, H, ds, dps, leds_r, leds_g)
    standby(g, M, gl, leds_r, color="led_red", energy=0.30)
    standby(g, M, gl, leds_g, color="led_grn", energy=0.26)


# ---------------------------------------------------------------- 总装线
## 四条线各是一道工序。**必须长得不一样** —— 点击式移动下玩家一眼看到的
## 就是这张图，四张一模一样的话，人会以为自己没动。
LINE_JOB = {
    "rack1": "frame", "rack2": "stuff", "rack3": "sew", "rack4": "eyes",
}


def f4_line(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """总装线 A-D：一条主输送 + 头顶吊挂线 + 沿墙的工位和电控柜。"""
    job = LINE_JOB.get(_CUR[0], "frame")
    girders(g, M, W, D, H, n=max(2, int(D / 3.2)))
    roof_run(g, M, W, D, H, axis="x", at=-D / 2 + 1.1, n_pipe=3)
    lane(g, M, W, D, dps, axis="x", offs=(-D / 2 + 0.75, D / 2 - 0.75))

    # ---- 这间屋按**四条带**分（南 -> 北）：
    #
    #     y = -D/2+0.45   工序机器（填充机 / 缝纫台 / 料架 …）贴南墙
    #     y = -D/2+1.55   主输送线，头顶就是吊挂线
    #     y ≈ 0           **空的**：东西两头的门在这条线上，必须让开
    #     y = +D/2-1.0    工位台，贴北墙
    #
    # 第一版把输送线摆在 y=-0.35，离中轴只有 0.35 m —— 结果吊在上面的
    # 半成品**整排**被 `los_clear` 剔掉了（东西门的视线正好沿中轴走），
    # 渲出来头顶空空如也，白建了一条线。带宽拉开之后才留得住。
    y_belt = -D / 2 + 1.55
    conveyor(g, M, -W / 2 + 0.9, W / 2 - 0.9, y_belt, z=0.86, w=0.62)
    # ---- 吊挂线：在输送线正上方，工序不同挂的东西不同
    # 轨高 3.0 m、吊下来 0.70 —— 半成品的底缘落在 2.2 m 上下，**刚好在
    # 头顶上方**。第一版挂在 3.55 m，手电筒的平方反比衰减到那儿只剩一点点，
    # 渲出来一片黑，等于白建。放低之后你是**从它们底下走过去**的。
    hang_line(g, M, -W / 2 + 1.2, W / 2 - 1.2, y_belt + 0.02, 3.0, drop=0.70,
              keep_r=0.50,
              n_hook=max(4, int(W / 1.9)), carry=(job != "frame"), dps=dps,
              seed=hash(job) & 0xffff if False else {"frame": 3, "stuff": 7,
                                                     "sew": 11, "eyes": 17}[job])

    # ---- 工位：沿北墙一排台子
    n = max(2, int((W - 2.4) / 2.3))
    for i in range(n):
        x = -W / 2 + 1.2 + (i + 0.5) * (W - 2.4) / n
        p = (x, D / 2 - 1.0)
        if not free(p, dps, DOOR_KEEP, 0.85):
            continue
        counter(g, M, (p[0], p[1], 0.0), w=1.5, d=0.62, h=0.90)
        # 工位上的零件盒
        for k in (-1, 1):
            box("bin%d%d" % (i, k), (0.15, 0.11, 0.075),
                loc=(p[0] + k * 0.42, p[1] - 0.06, 0.98),
                material=M["accent"], collection=g, bevel=0.01)
        leds_g.append((p[0] + 0.62, p[1] - 0.30, 1.34))

    # ---- 电控柜：西头
    for i in range(2):
        p = (-W / 2 + 0.55, -D / 2 + 0.9 + i * 1.15)
        if free(p, dps, 1.0, 0.55):
            cab(g, M, (p[0], p[1], 0.0), w=0.62, d=0.75, h=1.95,
                key="accent", leds=leds_r, name="cab%d" % i)

    # ---- 每道工序自己的东西
    if job == "frame":                       # 骨架：料架上一排塑料骨
        for i in range(3):
            p = (-W / 2 + 2.4 + i * 2.6, -D / 2 + 0.42)
            if free(p, dps, DOOR_KEEP, 0.95):
                shelving(g, M, (p[0], p[1], 0.0), w=1.7, d=0.52, h=2.1, tiers=4)
    elif job == "stuff":                     # 填充：两台鼓风填充机 + 棉包
        for i in range(2):
            p = (-W / 2 + 2.8 + i * 3.4, -D / 2 + 0.52)
            if not free(p, dps, DOOR_KEEP, 0.95):
                continue
            box("blow%d" % i, (0.55, 0.45, 0.72), loc=(p[0], p[1], 0.72),
                material=M["alu"], collection=g, bevel=0.02)
            cyl("hose%d" % i, r=0.055, h=1.5, rot=(28, 0, 0),
                loc=(p[0], p[1] + 0.42, 1.25), material=M["rubber"],
                collection=g, verts=10)
            leds_r.append((p[0] + 0.3, p[1] - 0.56, 1.32))
        for i in range(4):
            p = (-W / 2 + 1.4 + i * 1.5, D / 2 - 2.45)
            if free(p, dps, DOOR_KEEP, 0.8):
                box("bale%d" % i, (0.55, 0.42, 0.40), loc=(p[0], p[1], 0.40),
                    rot=(0, 0, (i * 37) % 15 - 7), material=M["white"],
                    collection=g, bevel=0.03)
    elif job == "sew":                       # 缝合：一排缝纫台，台灯全灭
        for i in range(4):
            p = (-W / 2 + 1.5 + i * 1.55, -D / 2 + 0.48)
            if not free(p, dps, DOOR_KEEP, 0.75):
                continue
            counter(g, M, (p[0], p[1], 0.0), w=1.0, d=0.58, h=0.78)
            box("mach%d" % i, (0.22, 0.11, 0.13), loc=(p[0], p[1], 0.92),
                material=M["alu_dark"], collection=g, bevel=0.012)
            cyl("arm%d" % i, r=0.012, h=0.42, rot=(20, 0, 0),
                loc=(p[0] - 0.32, p[1] - 0.06, 1.0), material=M["steel"],
                collection=g, verts=8)
    else:                                    # 装眼：眼珠盒 + 检验台 + 一面镜
        for i in range(3):
            p = (-W / 2 + 2.2 + i * 2.4, -D / 2 + 0.52)
            if not free(p, dps, DOOR_KEEP, 0.85):
                continue
            counter(g, M, (p[0], p[1], 0.0), w=1.3, d=0.6, h=0.90)
            for k in range(6):               # 眼珠：小球，一格一格排着
                sphere("eye%d_%d" % (i, k), r=0.026,
                       loc=(p[0] - 0.5 + k * 0.2, p[1] + 0.12, 0.955),
                       material=M["whiteboard"], collection=g,
                       segments=12, rings=8)
        wx = _clear_x_on_wall(W, dps, D / 2, half=0.95)
        if wx is not None:
            whiteboard(g, M, (wx, D / 2 - 0.16, 1.55), w=1.6, h=0.9)

    # ---- 输送线两侧的黄黑警戒漆：工厂地面必有，而且它是黑暗里
    # 最容易被手电筒扫到的一条线 —— 顺着它走就能摸到整条线的两头。
    for sy in (-1, 1):
        floor_tape(g, M, (-W / 2 + 0.9, y_belt + sy * 0.62),
                   (W / 2 - 0.9, y_belt + sy * 0.62), w=0.10, key="hazard",
                   name="hz%d" % sy)
    # ---- 天花垂下来的电缆卷：让 4.6 m 的层高里不是一片空
    for i in range(max(1, int(W / 3.6))):
        cable_drop(g, M, (-W / 2 + 1.8 + i * 3.6, D / 2 - 2.1, H - 0.12),
                   h=0.55, n=2, name="cd%d" % i)
    # ---- 地上散的东西 + 应急出口
    paper_scatter(g, M, (W / 2 - 2.0, D / 2 - 2.2), n=5, r=0.9, seed=7)
    exit_lamp(g, gl, M, (W / 2 - 0.28, D / 2 - 0.22, 2.55), rot=(0, 0, -90))


# ---------------------------------------------------------------- 通道
def f4_corr(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """通道：**故意是空的**。六段通道是这一层的"呼吸"，塞满就没法跑了。

    只有三样东西：地上的黄漆线、头顶的桥架管线、沿墙的消防件。
    """
    lane(g, M, W, D, dps, axis="x", offs=(-D / 2 + 0.62, D / 2 - 0.62))
    roof_run(g, M, W, D, H, axis="x", at=0.0, n_pipe=4)
    # 柱子：塔楼的结构柱，每 7 米一根。**摆在门之间**，不许挡门
    for i in range(int(W / 7.0) + 1):
        p = (-W / 2 + 1.0 + i * 7.0, 0.0)
        # **柱子最容易挡门**：它在走廊正中，而走廊两头的门也在正中。
        # r=0.75 = 柱子 0.4 见方再加半个人的余量。挡了就干脆不立 ——
        # 少一根柱子没人看得出来，挡住一扇门是这一夜走不下去。
        if abs(p[0]) < W / 2 - 0.8 and free(p, dps, 1.6, 0.75):
            column(g, M, (p[0], p[1], 0.0), r=0.20, h=H, square=True)
            for sx in (-1, 1):               # 柱子上的黄黑防撞
                box("cbmp%d%d" % (i, sx), (0.21, 0.21, 0.13),
                    loc=(p[0], p[1], 0.13), material=M["accent2"],
                    collection=g)
    # 沿墙：灭火器 + 消防箱 + 应急灯
    for sy, wall in ((1, "N"), (-1, "S")):
        for i in range(max(1, int(W / 9.0))):
            x = -W / 2 + 2.5 + i * 9.0
            if not ok_here((x, sy * (D / 2 - 0.3)), dps, 1.0):
                continue
            extinguisher(g, M, (x, sy * (D / 2 - 0.22), 0.0))
            leds_r.append((x + 0.55, sy * (D / 2 - 0.14), 1.55))
    # 靠墙的托盘：让通道看起来是**在用的**，同时不占中间
    for i in range(max(1, int(W / 8.0))):
        p = (-W / 2 + 4.2 + i * 8.0, D / 2 - 0.85)
        if ok_here(p, dps, 1.4):
            pallet(g, M, (p[0], p[1], 0.0), rot=(i * 23) % 14 - 7, stack=2)
    exit_lamp(g, gl, M, (0.0, D / 2 - 0.20, H - 0.55))
    exit_lamp(g, gl, M, (0.0, -D / 2 + 0.20, H - 0.55), rot=(0, 0, 180))


# ---------------------------------------------------------------- 喷涂烘道
OVEN_JOB = {"cell1": "spray", "cell2": "heat", "cell3": "heat", "cell4": "cool"}


def f4_oven(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """喷涂线：一条从西往东的直筒。层高只有 2.5，抬头就是设备。"""
    job = OVEN_JOB.get(_CUR[0], "heat")
    # 贯穿全段的吊挂轨 —— 四段接得上，才读得出"这是一条线"。
    #
    # **靠北侧走，中间留空**：烘道四段串联，门全在东西两头的正中；
    # 轨挂在正中的话，每一段的两扇门都被吊着的玩偶挡死（第一版 8 扇全挂）。
    # 真车间也是这么排的 —— 输送线贴一侧，另一侧留人走的检修道。
    y_line = D / 2 - 1.45
    hang_line(g, M, -W / 2 + 0.3, W / 2 - 0.3, y_line, H - 0.42,
              n_hook=max(3, int(W / 1.6)), drop=0.34, dps=dps,
              seed={"spray": 5, "heat": 9, "cool": 13}[job])
    lane(g, M, W, D, dps, axis="x", offs=(-D / 2 + 0.55,), key="accent")

    if job == "spray":                       # 喷涂间：过滤墙 + 喷枪架 + 漆桶
        for i in range(int(D / 0.62)):       # 后墙一整面过滤棉格
            y = -D / 2 + 0.35 + i * 0.62
            if y > D / 2 - 0.35:
                break
            box("filt%d" % i, (0.05, 0.28, 0.75), loc=(-W / 2 + 0.12, y, 1.15),
                material=M["paper"], collection=g)
            box("filtf%d" % i, (0.03, 0.30, 0.78), loc=(-W / 2 + 0.07, y, 1.15),
                material=M["alu"], collection=g)
        for i in range(2):
            x = -W / 2 + 1.6 + i * 1.5
            cyl("gunp%d" % i, r=0.035, h=H - 0.9, loc=(x, D / 2 - 0.7, (H - 0.9) / 2),
                material=M["steel"], collection=g, verts=10)
            box("gun%d" % i, (0.09, 0.05, 0.14), loc=(x, D / 2 - 0.62, 1.35),
                material=M["alu_dark"], collection=g, bevel=0.012)
            cyl("gunh%d" % i, r=0.018, h=0.9, rot=(0, 0, 0),
                loc=(x, D / 2 - 0.62, 0.85), material=M["rubber"],
                collection=g, verts=8)
        for i in range(4):
            p = (W / 2 - 1.2 - i * 0.62, -D / 2 + 0.6)
            if ok_here(p, dps, 0.9):
                cyl("paint%d" % i, r=0.145, h=0.36, loc=(p[0], p[1], 0.18),
                    material=M["accent"], collection=g, verts=16)
        leds_r.append((-W / 2 + 0.35, D / 2 - 0.4, 1.95))
    elif job == "heat":                      # 烘道：两侧红外加热排
        for sy in (-1, 1):
            for i in range(int(W / 1.15)):
                x = -W / 2 + 0.7 + i * 1.15
                if x > W / 2 - 0.5:
                    break
                box("ir%d%d" % (sy, i), (0.42, 0.06, 0.30),
                    loc=(x, sy * (D / 2 - 0.14), 1.30),
                    material=M["alu"], collection=g)
                box("irg%d%d" % (sy, i), (0.36, 0.02, 0.24),
                    loc=(x, sy * (D / 2 - 0.22), 1.30),
                    material=M["red"], collection=g)
        # 顶上的循环风管
        cyl("duct", r=0.20, h=W - 0.4, rot=(0, 90, 0), loc=(0, D / 2 - 0.55, H - 0.28),
            material=M["alu"], collection=g, verts=16)
        for i in range(int(W / 2.4)):
            box("dsl%d" % i, (0.10, 0.14, 0.03),
                loc=(-W / 2 + 1.0 + i * 2.4, D / 2 - 0.75, H - 0.30),
                material=M["alu_dark"], collection=g)
        leds_r.append((W / 2 - 0.3, -D / 2 + 0.25, 1.9))
    else:                                    # 冷却段：轴流风机 + 出料台
        for i in range(3):
            x = -W / 2 + 1.1 + i * 1.5
            cyl("fanr%d" % i, r=0.30, h=0.10, rot=(90, 0, 0),
                loc=(x, D / 2 - 0.18, 1.55), material=M["alu"], collection=g,
                verts=20)
            for k in range(4):
                box("fanb%d%d" % (i, k), (0.24, 0.012, 0.06),
                    loc=(x, D / 2 - 0.22, 1.55), rot=(0, 45 * k, 0),
                    material=M["alu_dark"], collection=g)
            leds_g.append((x, D / 2 - 0.30, 1.86))
        counter(g, M, (W / 2 - 1.4, -D / 2 + 0.55, 0.0), w=1.8, d=0.6, h=0.85)
    exit_lamp(g, gl, M, (W / 2 - 0.25, D / 2 - 0.18, H - 0.35), rot=(0, 0, -90))


# ---------------------------------------------------------------- 氧气充填站
def f4_air(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """整层唯一的满瓶点。一屋子气瓶 —— **数量本身就是信息**：
    玩家一眼看出"这儿的气管够"，于是愿意为了它跑穿整层。"""
    girders(g, M, W, D, H, n=2)
    roof_run(g, M, W, D, H, axis="x", at=D / 2 - 1.2, n_pipe=4)
    lane(g, M, W, D, dps, axis="x", offs=(-D / 2 + 0.8,))

    # ---- 充填排：一排气瓶靠着北墙，用链子拴着
    n = int((W - 2.6) / 0.30)
    for i in range(n):
        x = -W / 2 + 1.3 + i * 0.30
        bottle(g, M, (x, D / 2 - 0.55, 0.0), key="accent2" if i % 5 else "red")
    box("chain", ((W - 2.6) / 2, 0.02, 0.02), loc=(0, D / 2 - 0.42, 1.05),
        material=M["steel"], collection=g)
    # 充填汇流排（一根横管 + 一串软管接头）
    cyl("manif", r=0.05, h=W - 2.6, rot=(0, 90, 0), loc=(0, D / 2 - 0.30, 1.62),
        material=M["brass"], collection=g, verts=14)
    for i in range(0, n, 3):
        x = -W / 2 + 1.3 + i * 0.30
        cyl("mh%d" % i, r=0.014, h=0.42, rot=(24, 0, 0),
            loc=(x, D / 2 - 0.42, 1.44), material=M["rubber"], collection=g,
            verts=6)

    # ---- 空瓶笼 + 满瓶笼：两个铁笼，一眼分得出哪边是满的
    cage_mesh(g, M, -W / 2 + 1.2, -W / 2 + 3.4, -D / 2 + 0.9, -D / 2 + 2.7,
              h=1.6, name="cgE")
    for i in range(6):
        bottle(g, M, (-W / 2 + 1.6 + (i % 3) * 0.42,
                      -D / 2 + 1.3 + (i // 3) * 0.5, 0.0), key="steel",
               name="ebtl%d" % i)
    # ---- 控制台
    p = (W / 2 - 2.2, -D / 2 + 1.1)
    if ok_here(p, dps, 1.0):
        cab(g, M, (p[0], p[1], 0.0), w=1.1, d=0.55, h=2.0, key="accent",
            leds=leds_g)
    for i in range(2):
        pl = (W / 2 - 4.6 + i * 1.6, -D / 2 + 1.0)
        if ok_here(pl, dps, 1.2):
            pallet(g, M, (pl[0], pl[1], 0.0), rot=(i * 31) % 12 - 6, stack=2)
    exit_lamp(g, gl, M, (W / 2 - 0.24, D / 2 - 0.20, 2.5), rot=(0, 0, -90))
    leds_g.append((W / 2 - 2.2, -D / 2 + 0.75, 2.08))


# ---------------------------------------------------------------- 制氮机房
def f4_hypo(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """整层缺氧的**原因**就摆在这儿：两根 PSA 吸附塔 + 压缩机 + 缓冲罐。

    这间屋是全层指示灯最多的一间 —— 它是黑暗里最好认的地标。
    """
    girders(g, M, W, D, H, n=2)
    # ---- 吸附塔：**贴北墙**，不许摆在屋子中间
    #
    # 第一版摆在 y=0.55、x=-1.5 和 -0.15 —— 相机就站在 (0,0)，第二根塔的
    # 表面离镜头只有 0.57 m，渲出来是**半张图一根青柱子**，整间屋什么都看不见。
    # 塔是这层最大的一件设备，最该往墙上贴。
    #
    # 材质也换了：`accent` 是导视用的高饱和青，压力容器不会漆成那个颜色。
    # 现在是拉丝铝的壳 + 一圈青色的色环（工业上真的用色环标气体种类）。
    ty = D / 2 - 1.5
    for i in range(2):
        x = -W / 2 + 1.6 + i * 1.35
        cyl_tank(g, M, (x, ty, 0.0), r=0.40, h=H - 0.75, key="alu")
        cyl("band%d" % i, r=0.415, h=0.16, loc=(x, ty, 1.55),
            material=M["accent"], collection=g, verts=28)
        leds_g.append((x, ty - 0.44, 1.85))
    # 塔间连管
    cyl("xlink", r=0.06, h=1.35, rot=(0, 90, 0),
        loc=(-W / 2 + 2.27, ty, H - 0.95), material=M["steel"], collection=g,
        verts=12)
    # 压缩机撬块
    p = (W / 2 - 2.0, D / 2 - 2.0)
    box("comp", (0.85, 0.55, 0.62), loc=(p[0], p[1], 0.62), material=M["alu_dark"],
        collection=g, bevel=0.02)
    cyl("compm", r=0.26, h=0.70, rot=(0, 90, 0), loc=(p[0] - 0.30, p[1], 0.95),
        material=M["steel"], collection=g, verts=18)
    leds_r.append((p[0] + 0.5, p[1] - 0.57, 1.30))
    # 缓冲罐：横躺一根，**贴西墙沿 Y 放**（横在南墙前会挡住去北通道的那扇门）
    cyl("buf", r=0.40, h=2.6, rot=(90, 0, 0), loc=(-W / 2 + 0.75, -0.2, 0.72),
        material=M["alu"], collection=g, verts=24)
    for sy in (-1, 1):
        box("bufs%d" % sy, (0.40, 0.10, 0.34),
            loc=(-W / 2 + 0.75, -0.2 + sy * 1.1, 0.18),
            material=M["steel"], collection=g)
    # 控制柜 + 一面仪表板
    pc = (-W / 2 + 0.85, -D / 2 + 1.4)
    if ok_here(pc, dps, 1.0):
        cab(g, M, (pc[0], pc[1], 0.0), w=0.7, d=0.6, h=2.0, key="accent",
            leds=leds_r)
    for i in range(4):                        # 仪表：小圆盘，玻璃反光
        cyl("gau%d" % i, r=0.07, h=0.035, rot=(90, 0, 0),
            loc=(-W / 2 + 4.2 + i * 0.30, D / 2 - 0.16, 1.55),
            material=M["alu"], collection=g, verts=16)
    signage(g, M, (W / 2 - 1.2, D / 2 - 0.14, 2.15), w=0.9, h=0.24, accent=True)
    exit_lamp(g, gl, M, (W / 2 - 0.24, D / 2 - 0.20, 2.5), rot=(0, 0, -90))


# ---------------------------------------------------------------- 报废笼
def f4_stage(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """成品暂存区：下线的玩偶码在托盘上，等着发货。

    **原来这儿是「报废笼」**（一个真的铁笼子，通关之后把豹拉锁进去）。
    用户令 2026-09-04 把通关改成"平板上按交付"，又说「报废笼不需要」——
    笼子整个拆了，屋子的矩形和两扇门一点没动。

    换上的东西是它的反面：报废笼里是一堆**碎的**玩偶零件，这儿是一排排
    **完好的**成品。在一间全黑的屋里被闪光灯照到的那一瞬，
    整整齐齐几十只玩偶朝着你，比一堆碎零件更不对劲 —— 而且它解释了
    豹拉为什么在这一层：它本来就是从这条线上下来的其中一只。
    """
    girders(g, M, W, D, H, n=2)
    # 摆放区**沿用笼子当年那块安全范围**：x 从 +0.9 起（相机左边留 0.9 m），
    # y 占满南北。这间屋的门在 S 墙 (0,-3) 和 W 墙 (-3.9,0)，
    # 两条视线都在 x<=0 那半边 —— 换了内容，那条约束一个字都没变。
    zx0, zx1 = 0.9, W / 2 - 0.4
    zy0, zy1 = -D / 2 + 0.6, D / 2 - 0.6
    rng = random.Random(23)
    cols = max(2, int((zx1 - zx0) / 1.35))
    rows = max(2, int((zy1 - zy0) / 1.25))
    for i in range(cols):
        for j in range(rows):
            x = zx0 + 0.62 + i * 1.35
            y = zy0 + 0.58 + j * 1.25
            if x > zx1 - 0.4 or y > zy1 - 0.4:
                continue
            # 托盘 + 一摞纸箱。**转一点点角度**：码得完全正会读成贴图，
            # 差几度才像是人手推上去的。
            pallet(g, M, (x, y, 0.0), rot=rng.uniform(-6.0, 6.0),
                   stack=rng.randrange(1, 4), name="pl%d%d" % (i, j))
            # 顶上坐两三只**完好的**玩偶 —— 用五只角色的毛毡色，
            # 一眼认得出是"这条线做的东西"
            for k in range(rng.randrange(2, 4)):
                mk = M.get("doll%d" % rng.randrange(len(DOLL_COLS)), M["felt"])
                sphere("dl%d%d%d" % (i, j, k), r=rng.uniform(0.13, 0.19),
                       loc=(x + rng.uniform(-0.34, 0.34),
                            y + rng.uniform(-0.28, 0.28),
                            0.72 + rng.uniform(0.0, 0.10)),
                       scale=(1.0, rng.uniform(0.85, 1.1),
                              rng.uniform(0.9, 1.15)),
                       material=mk, collection=g, segments=16, rings=10)
    # 沿墙：空箱斗 + 一张发货登记台
    bins(g, M, (-W / 2 + 0.9, D / 2 - 0.9, 0.0), n=3)
    p = (-W / 2 + 2.2, -D / 2 + 0.9)
    if free(p, dps, 1.0, 0.85):
        counter(g, M, (p[0], p[1], 0.0), w=1.4, d=0.6, h=0.9)
        notice_board(g, M, (p[0], -D / 2 + 0.14, 1.65), w=1.0, h=0.75)
    leds_g.append((zx0 + 0.05, zy0 + 0.05, 2.35))
    exit_lamp(g, gl, M, (-W / 2 + 0.26, D / 2 - 0.20, 2.5), rot=(0, 0, 90))


# ---------------------------------------------------------------- 交接班室
def f4_lobby(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """玩家的落点。**全层唯一有"人味"的一间** —— 更衣柜、班次白板、
    打卡钟、一排挂着的工装。它是黑暗开始之前的最后一个正常房间。"""
    # **注意 lockers(axis="y") 的参数含义**：第 3 个参数是 y 坐标，
    # 后两个是 x 的起止 —— 跟 axis="x" 时正好反过来。第一版按 x 理解，
    # 整排柜子横在了南墙那扇门前面。
    lockers(g, M, D / 2 - 0.32, -W / 2 + 0.8, -0.7, axis="y", h=1.9)
    whiteboard(g, M, (W / 2 - 1.6, D / 2 - 0.16, 1.55), w=2.0, h=1.1)
    notice_board(g, M, (W / 2 - 3.4, D / 2 - 0.14, 1.55), w=1.1, h=0.8)
    # 长凳
    box("bench", (1.5, 0.20, 0.045), loc=(0.2, -D / 2 + 1.25, 0.45),
        material=M["ply"], collection=g, bevel=0.012)
    for sx in (-1, 1):
        box("benl%d" % sx, (0.05, 0.18, 0.22), loc=(0.2 + sx * 1.3, -D / 2 + 1.25, 0.22),
            material=M["steel"], collection=g)
    # 打卡钟 + 挂钟：这两样一起出现，"上班"这件事就说清楚了
    box("clockin", (0.14, 0.07, 0.20), loc=(W / 2 - 0.22, D / 2 - 1.6, 1.45),
        rot=(0, 0, -90), material=M["alu"], collection=g, bevel=0.012)
    leds_g.append((W / 2 - 0.28, D / 2 - 1.6, 1.60))
    wall_clock(g, M, (W / 2 - 0.16, 0.4, 2.15), rot=(0, 0, -90), r=0.17)
    # 挂着的工装
    cyl("rail", r=0.016, h=1.9, rot=(0, 90, 0), loc=(1.9, -D / 2 + 0.55, 1.85),
        material=M["steel"], collection=g, verts=10)
    # 工装：**留缝、长短不一**。等宽等高地排一排，渲出来是一块橙色的板
    # （第一版就是），看不出是挂着的衣服。
    for i in range(5):
        hh = 0.36 + ((i * 7) % 5) * 0.035
        box("coat%d" % i, (0.135, 0.075, hh),
            loc=(1.15 + i * 0.38, -D / 2 + 0.55, 1.80 - hh),
            rot=(0, 0, (i * 29) % 14 - 7), material=M["accent2"], collection=g)
        cyl("hook%d" % i, r=0.008, h=0.13,
            loc=(1.15 + i * 0.38, -D / 2 + 0.55, 1.85), material=M["steel"],
            collection=g, verts=6)
    chair_stack(g, M, (-W / 2 + 2.4, -D / 2 + 1.0, 0.0), n=4)
    exit_lamp(g, gl, M, (W / 2 - 0.24, D / 2 - 0.20, 2.4), rot=(0, 0, -90))
    # 这一间**留一盏还亮着的顶灯**：玩家刚出电梯，得先看清自己在哪儿，
    # 再走进黑里。整层就这一盏 —— 它同时是"回头能看见的光"。
    led_linear(g, M, (0.0, 0.0, H - 0.14), length=2.6, axis="x", energy=115.0,
               on=True, lights_collection=gl)


# ---------------------------------------------------------------- 楼梯间
def f4_stair(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """死胡同。东边那间是**充电室**（geom 的 POWER），西边那间什么都没有。

    一跑楼梯往下、一段平台。楼梯是**封着的**（防火门锁死）——
    这一夜不许跑楼梯逃跑，那会把整夜的压力泄掉。所以梯段尽头砌死，
    只留栏杆的形状告诉玩家"这儿本来是楼梯"。
    """
    # 梯段：一级一级堆上去（往南下行）
    steps, rise, tread = 9, 0.175, 0.28
    for i in range(steps):
        box("stp%d" % i, (W / 2 - 0.35, tread / 2, rise / 2),
            loc=(0.0, D / 2 - 1.2 - i * tread, rise / 2 + i * rise),
            material=M["concrete"], collection=g)
    box("landing", (W / 2 - 0.35, 0.55, 0.08),
        loc=(0.0, D / 2 - 1.2 - steps * tread - 0.5, steps * rise + 0.08),
        material=M["concrete"], collection=g)
    # 栏杆
    for sx in (-1, 1):
        cyl("rail%d" % sx, r=0.022, h=steps * tread + 1.1, rot=(90, 0, 0),
            loc=(sx * (W / 2 - 0.45), D / 2 - 1.6 - steps * tread / 2, 1.05),
            material=M["steel"], collection=g, verts=10)
        for i in range(0, steps, 3):
            cyl("balu%d%d" % (sx, i), r=0.014, h=1.0,
                loc=(sx * (W / 2 - 0.45), D / 2 - 1.2 - i * tread,
                     0.5 + i * rise), material=M["steel"], collection=g,
                verts=8)
    # **东楼梯间 = 充电室**（用户令 2026-09-04：「充电室就是充电室要写清楚」）。
    # 西楼梯间什么都不放 —— 它现在是**纯死胡同**，进去就是白跑一趟，
    # 而"这层有一间白跑的屋"本身就是信息：地图上没标记的角落别去。
    import floor4f_geom as _G            # 补给点是几何的事实，不在这儿硬编
    if _CUR[0] in _G.POWER:
        # **钉在 N 墙**（局部 +y），不是 E 墙。
        #
        # 全景的正中对着哪儿由 `HEADING_LOCK` 定（挑的是"门不会被接缝切开"
        # 的那个朝向），充电室是 68.75 度。换算过来：
        #
        #     W 墙（门）  全景 -21 度   N 墙  +69 度   E 墙  +159 度
        #
        # 相机只能左右转 ±99 度、一眼看 160 度，所以 E 墙上的东西要几乎
        # 转到头才瞄得到 —— 第一版就钉在那儿，整屋唯一要紧的设备藏在身后。
        # N 墙 +69 度，站着不转头就能看见半个。
        power_cabinet(g, M, W, D, "N", 0.0, leds_g, n=3)
    signage(g, M, (0.0, -D / 2 + 0.14, 2.05), w=0.6, h=0.2,
            accent=_CUR[0] in _G.POWER)
    extinguisher(g, M, (W / 2 - 0.5, -D / 2 + 0.22, 0.0))
    exit_lamp(g, gl, M, (0.0, -D / 2 + 0.20, 2.35), rot=(0, 0, 180))


# ---------------------------------------------------------------- 货梯
def f4_ele(g, gl, M, W, D, H, ds, dps, leds_r, leds_g):
    """货梯轿厢。**跟 2F/3F 是同一台** —— 墙上钉着防撞棉被、地面全是划痕。"""
    # 门在哪面墙、占哪一段 —— 软包要**让开门洞**。
    # 第一版没让：货梯只有一扇门（E 墙正中），而三块软包正好有一块也在正中，
    # 渲出来门洞里糊着一块棉被，读作"这台电梯没有门"。
    hole = {}
    for dd in ds:
        hole.setdefault(dd["wall"], []).append((dd["at"], dd["w"] * 0.5 + 0.12))
    for wall, at, L in (("W", 0.0, D), ("E", 0.0, D), ("N", 0.0, W)):
        n = max(2, int(L / 0.85))
        half = L / n / 2.0
        for i in range(n):
            u = -L / 2 + (i + 0.5) * L / n
            if any(abs(u - c) < half + hw for c, hw in hole.get(wall, [])):
                continue
            from build_f4 import _wbox
            # **不用 felt**：那是深蓝灰的吸音毡（0.12/0.15/0.18），在别处刚好，
            # 但这间屋墙离镜头 1.5 m —— 同样的反照率被平方反比一放大就成了
            # 整片惨白的浅蓝，是全层最亮的一间屋。换成 rubber（0.055）之后
            # 亮度掉到四分之一，才像一台停在黑楼里的货梯。
            _wbox("quilt_%s%d" % (wall, i), g, M, wall, W, D,
                  (L / n / 2 - 0.02, 0.035, 0.85), at=at, u=u, n=0.04, z=1.15,
                  key="rubber")
    # 操作盘
    from build_f4 import _wbox as _wb
    _wb("panel", g, M, "E", W, D, (0.11, 0.03, 0.32), at=-D / 2 + 0.9, n=0.03,
        z=1.30, key="alu")
    leds_g.append((W / 2 - 0.10, -D / 2 + 0.9, 1.55))
    box("scuff", (W / 2 - 0.1, D / 2 - 0.1, 0.002), loc=(0, 0, 0.004),
        material=M["alu_dark"], collection=g)
    led_linear(g, M, (0.0, 0.0, H - 0.10), length=1.6, axis="y", energy=12.0,
               on=True, lights_collection=gl)


# ================================================================ 当前房间
## `fill()` 之前由 build_f4 设进来 —— 有几个函数（总装线的工序、烘道的段、
## 楼梯间的左右）要知道自己是哪一间。**用一个单元素列表当可变全局**，
## 因为模块每次 reload 都会重建，写成普通变量在 reload 之后会丢。
_CUR = [""]


def set_current(rid):
    _CUR[0] = rid


print("[f4_props] 已载入。9 类填充函数：" +
      ", ".join(sorted(k[3:] for k in globals() if k.startswith("f4_"))))
