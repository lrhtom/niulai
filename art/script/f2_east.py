# -*- coding: utf-8 -*-
"""
f2_east.py —— 2F **东翼**四个点位

    fix   楼层维修室        4.80 x 7.00 x 3.20
    offe  集团员工办公室·东  7.60 x 7.00 x 3.20
    core  走廊·东            12.40 x 2.40 x 2.80
    ste   东楼梯厅           3.60 x 4.60 x 3.20

规范：art/plan/2F_BUILD_SPEC.md。跑：

    D:/blender.exe -b --python art/script/headless.py -- f2 fix offe core ste

## 这四间为什么长这样

**东翼 = 应急绿**（规范第 1 节）。整层左右布局接近镜像，点击式漫游里玩家
唯一能立刻分辨"我在哪一半"的线索就是光色：西翼冷白、东翼绿、中轴橙。
所以这里的 `led_linear` **绝大多数传 on=False / e=0**，读图靠三样东西凑：

  1. 出口牌的绿（能量给到 45~70，比 B1 那 11 间的 26~30 高一档 —— 在东翼它
     不是点缀，它是主光）
  2. 外墙玻璃透进来的路灯橙（offe / core / ste 都贴着外墙，fix 是内区没有）
  3. 设备自带的指示灯（配电柜那排绿红点、烟感、门禁）

亮度必须够读出家具轮廓 —— "暗"是氛围，"全黑"是渲砸了。

## 几何只有一个来源

房间尺寸走 `build_f2.room_box(rid)`，门位走 `build_f2.doors_of(rid)`，
一个数字都不许在这儿硬写。平面图、监控地图、建模三处同源才不会打架。
"""

import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib                       # noqa: E402
from _lib import *                # noqa: F403,E402
import _kit                       # noqa: E402,F401
from _kit import *                # noqa: F403,E402

# **绝对不能 reload build_f2**：我们是被它 import 进来的，此刻它自己还没执行完，
# reload 会让它整个再跑一遍、然后又转回来 import 我们。属性访问放到函数里做，
# 拿到的一定是完全初始化好的模块。
import build_f2                   # noqa: E402
from build_cam import cctv, three_light, finish   # noqa: E402


# ================================================================ 墙 / 洞
# doors_of() 给的是 (wall, at, w)：wall 是 N/S/E/W，at 是沿墙偏移（房间中心为
# 0），两者都已经换算成 Blender 局部坐标。下面这一套小工具把"沿墙 u + 往外 n"
# 这个局部说法翻成世界坐标，四面墙共用一份代码。

_AX = {"N": "x", "S": "x", "E": "y", "W": "y"}      # 这面墙沿哪个轴铺开
_OPEN = {"N": "back", "S": "front", "W": "left", "E": "right"}   # room_shell 的叫法
_INTO = {"N": (0.0, -1.0), "S": (0.0, 1.0),        # 从这面墙看，"屋里"是哪边
         "E": (-1.0, 0.0), "W": (1.0, 0.0)}


def _wpt(wall, W, D, u, n=0.0, z=0.0):
    """墙上一点。u = 沿墙偏移（跟 doors_of 的 at 同一套），
    n = 离墙**内表面**多远，往屋外为正（所以 n<0 就是伸进屋里）。"""
    if wall == "N":
        return (u, D / 2.0 + n, z)
    if wall == "S":
        return (u, -(D / 2.0 + n), z)
    if wall == "E":
        return (W / 2.0 + n, u, z)
    return (-(W / 2.0 + n), u, z)


def _blk(g, M, wall, W, D, u0, u1, n0, n1, z0, z1, key, name):
    """墙系里的一块方料：沿墙 u0..u1、进深 n0..n1、竖向 z0..z1。"""
    if u1 - u0 < 1e-4 or n1 - n0 < 1e-4 or z1 - z0 < 1e-4:
        return None
    loc = _wpt(wall, W, D, (u0 + u1) / 2.0, (n0 + n1) / 2.0, (z0 + z1) / 2.0)
    du, dn, dz = (u1 - u0) / 2.0, (n1 - n0) / 2.0, (z1 - z0) / 2.0
    sz = (du, dn, dz) if _AX[wall] == "x" else (dn, du, dz)
    return box(name, sz, loc=loc, material=M[key], collection=g)


def pierced_wall(g, M, W, D, H, wall, doors, key="concrete", t=0.12,
                 head=2.20, heads=None):
    """按 doors_of() 的门位在一面墙上开洞，再把墙砌回来。

    `room_shell` 只会砌整面实墙，而门位是 floor2f_geom 定死的、不许自己挑，
    所以有门的那几面必须 `open_sides` 掉、由这里按"洞两侧各一段 + 洞顶过梁"
    重砌。heads 可以按邻室 id 单独指定门楣高（通往中央路口那种 2.2 米宽的
    敞口就得比普通门高一点，不然过梁压得像个狗洞）。
    """
    heads = heads or {}
    half = (W / 2.0 + t) if _AX[wall] == "x" else (D / 2.0 + t)
    cur = -half
    for i, d in enumerate(sorted(doors, key=lambda x: x["at"])):
        a, b = d["at"] - d["w"] / 2.0, d["at"] + d["w"] / 2.0
        hd = heads.get(d["other"], head)
        _blk(g, M, wall, W, D, cur, a, 0.0, t, 0.0, H, key, "pier_%s%d" % (wall, i))
        _blk(g, M, wall, W, D, a, b, 0.0, t, hd, H, key, "lint_%s%d" % (wall, i))
        cur = b
    _blk(g, M, wall, W, D, cur, half, 0.0, t, 0.0, H, key, "pier_%s9" % wall)


def doorway(g, M, W, D, wall, at, w, h=2.20, t=0.12, depth=1.30,
            key="concrete", name="dw"):
    """门洞收口：铝门套 + 洞后面一小段暗腔。

    暗腔不是装饰。洞后面那间屋**根本没建**，不堵上的话稍微斜一点看就直接
    穿到世界背景（HDRI）—— 一间伸手不见五指的黑屋子中间开一块天光，一眼假。
    做成一小段有地有顶有侧墙的暗腔，读起来就是"隔壁那间没开灯"。
    """
    ax = _AX[wall]
    # 门套：比洞略往屋里凸 8 毫米，压出一圈阴影缝
    for k, du in (("l", -1.0), ("r", 1.0)):
        loc = _wpt(wall, W, D, at + du * (w / 2.0 + 0.035), t / 2.0, h / 2.0)
        sz = ((0.035, t / 2.0 + 0.008, h / 2.0) if ax == "x"
              else (t / 2.0 + 0.008, 0.035, h / 2.0))
        box(name + "_j" + k, sz, loc=loc, material=M["alu"], collection=g)
    loc = _wpt(wall, W, D, at, t / 2.0, h + 0.035)
    sz = ((w / 2.0 + 0.07, t / 2.0 + 0.008, 0.035) if ax == "x"
          else (t / 2.0 + 0.008, w / 2.0 + 0.07, 0.035))
    box(name + "_hd", sz, loc=loc, material=M["alu"], collection=g)

    # 暗腔：地 + 顶 + 两侧 + 尽头。
    # **u 必须加上 at** —— 第一版忘了加，暗腔全建在房间正中，门位不在 0 的
    # 房间（走廊那两扇 -3.80 / +2.40）就等于根本没堵：渲出来门洞里是一块
    # 亮的 HDRI 天光，看着像走廊侧面开了扇窗。
    n0, n1 = t, t + depth
    lo, hi = at - w / 2.0 - 0.07, at + w / 2.0 + 0.07
    _blk(g, M, wall, W, D, lo, hi, n0, n1, -0.07, 0.0, "floor", name + "_f")
    _blk(g, M, wall, W, D, lo, hi, n0, n1, h, h + 0.10, key, name + "_c")
    _blk(g, M, wall, W, D, lo, lo + 0.07, n0, n1, 0.0, h, key, name + "_sl")
    _blk(g, M, wall, W, D, hi - 0.07, hi, n0, n1, 0.0, h, key, name + "_sr")
    _blk(g, M, wall, W, D, lo, hi, n1, n1 + 0.10, 0.0, h + 0.10, key,
         name + "_b")


def door_leaf(g, M, wall, W, D, at, w, h=2.10, ajar=0.0, hinge=-1,
              key="white", t=0.048, n0=0.06, bar=False, vision=True,
              name="leaf"):
    """一扇能半开的门扇。

    `_kit.door_set` 只在"墙在 +Y、屋在 -Y"那一种朝向下是对的（它的把手、
    门禁、观察窗偏移全是写死的世界坐标），所以 N 墙以外的门必须走这里。
    hinge=-1 铰在 -u 那侧、+1 铰在 +u 那侧；ajar 是往**屋里**开的角度。
    """
    s = 1.0 if hinge < 0 else -1.0
    ph = math.radians(ajar)
    uh = at - s * w / 2.0
    uc = uh + s * (w / 2.0) * math.cos(ph)
    nc = n0 - (w / 2.0) * math.sin(ph)
    du, dn = s * math.cos(ph), -math.sin(ph)
    if wall == "N":
        dx, dy = du, dn
    elif wall == "S":
        dx, dy = du, -dn
    elif wall == "E":
        dx, dy = dn, du
    else:
        dx, dy = -dn, du
    rz = math.degrees(math.atan2(dy, dx))
    loc = _wpt(wall, W, D, uc, nc, h / 2.0)
    box(name, (w / 2.0, t / 2.0, h / 2.0 - 0.01), loc=loc, rot=(0, 0, rz),
        material=M[key], collection=g, bevel=0.006)
    box(name + "_k", (w / 2.0 - 0.02, t / 2.0 + 0.006, 0.09),
        loc=(loc[0], loc[1], 0.17), rot=(0, 0, rz), material=M["alu_dark"],
        collection=g)
    ix, iy = _INTO[wall]
    if vision:
        vx = loc[0] + s * math.cos(math.radians(rz)) * (w * 0.22)
        vy = loc[1] + s * math.sin(math.radians(rz)) * (w * 0.22)
        box(name + "_vf", (0.105, t / 2.0 + 0.004, 0.30),
            loc=(vx, vy, 1.52), rot=(0, 0, rz), material=M["alu_dark"],
            collection=g)
        box(name + "_v", (0.085, t / 2.0 + 0.010, 0.28),
            loc=(vx, vy, 1.52), rot=(0, 0, rz), material=M["glass_dark"],
            collection=g)
    if bar:                                   # 消防门的推杆
        cyl(name + "_bar", r=0.020, h=w * 0.80, rot=(0, 90, rz),
            loc=(loc[0] + ix * 0.055, loc[1] + iy * 0.055, 1.05),
            material=M["alu"], collection=g, verts=10)
    else:
        cyl(name + "_h", r=0.014, h=0.24, rot=(90, 0, rz),
            loc=(loc[0] - s * math.cos(math.radians(rz)) * (w / 2.0 - 0.10)
                 + ix * 0.05,
                 loc[1] - s * math.sin(math.radians(rz)) * (w / 2.0 - 0.10)
                 + iy * 0.05, 1.05),
            material=M["steel"], collection=g, verts=10)


def door_fill(g, M, wall, W, D, at, w, h=2.10, key="white", ajar=0.0,
              gap=0.06, bar=False, vision=True, name="leaf"):
    """**把一个门洞填满** —— 净宽超过 1.5 米做对开双扇，否则单扇（用户令 2026-09-02）。

    ## 为什么每个门洞都得有门扇

    每间屋是各建各的，门洞后面只有一截 `doorway()` 补的闷盒子。没有门扇的话，
    玩家在漫游图里看到的就是"一个装了铝门套的洞，洞里是一面墙" ——
    而地图上这两间明明是通的。有门扇就对了：**门是关着的，不是路被堵死了**。

    `gap` 是门扇比洞窄多少（两边各留一条缝，不然门扇边和门套是共面的，
    渲出来糊成一块）。`ajar` 传非 0 就是半开，能看进去一小截黑 ——
    想强调"这两边是通的"时才用，默认关着。
    """
    # **1.15 这个门槛是抄 f2_west.door_on 的**，不是随手定的：同一栋楼里
    # 1.40 米的洞在西翼是对开双扇、在东翼却是一扇 1.34 的巨门，那是穿帮。
    # 真门单扇通常 0.9 米宽，1.15 往上就该对开。
    ww = w - gap
    if ww > 1.15:                      # 双扇。半开只开靠 +u 那一扇
        half = ww / 2.0 - 0.01
        door_leaf(g, M, wall, W, D, at - half / 2.0 - 0.01, half, h=h,
                  ajar=0.0, hinge=-1, key=key, bar=bar, vision=vision,
                  name=name + "_a")
        door_leaf(g, M, wall, W, D, at + half / 2.0 + 0.01, half, h=h,
                  ajar=ajar, hinge=1, key=key, bar=bar, vision=vision,
                  name=name + "_b")
    else:
        door_leaf(g, M, wall, W, D, at, ww, h=h, ajar=ajar, key=key,
                  bar=bar, vision=vision, name=name)


# 面光源沿自己的 -Z 发射，要它横着往屋里打就得先把 -Z 转过去
_GLOW_ROT = {"N": (-90.0, 0.0, 0.0), "S": (90.0, 0.0, 0.0),
             "E": (0.0, 90.0, 0.0), "W": (0.0, -90.0, 0.0)}


_OPP = {"N": "S", "S": "N", "E": "W", "W": "E"}


def door_glow(gl, wall, W, D, at, w, h=2.20, e=45.0, color=None, t=0.12,
              depth=0.42, wash=0.0, name="dglow"):
    """门洞里往屋里漏的一点光。

    洞后面那间屋没建，但它在设定上是**亮着应急灯的走廊**：门口该有一滩绿。
    这是东翼把绿铺开最自然的手段 —— 光源藏在洞里，屋里看到的是被照亮的
    门套和地上一条光带，比在墙上多挂两块牌子自然得多。

    `wash` 再补一盏朝**里**打的，把暗腔尽头那面墙照亮。走廊尽头那个 2.2 米
    敞口正好落在灭点上，只往外打的话尽头是一块死黑，读不出"那边还有路"。
    """
    area(name, _wpt(wall, W, D, at, t + depth, h * 0.5), rot=_GLOW_ROT[wall],
         size=(w * 0.85, h * 0.75), energy=e, color=color or P["exit"],
         collection=gl)
    if wash > 0:
        area(name + "_w", _wpt(wall, W, D, at, t + 0.16, h * 0.45),
             rot=_GLOW_ROT[_OPP[wall]], size=(w * 0.8, h * 0.6), energy=wash,
             color=color or P["exit"], collection=gl)


def hung_exit(g, M, gl, loc, e=70.0, drop=0.34, name="hexit"):
    """吊装出口牌（下面带指向箭头的那种）。

    大开间办公室的出口牌不挂墙上、吊在天花中间 —— 而且这正好把东翼的绿
    放进画面正中：靠墙的牌子在广角 CCTV 里经常被家具挡掉。
    """
    x, y, z = loc
    for du in (-0.14, 0.14):
        cyl(name + "_r%d" % int(du * 100), r=0.006, h=drop,
            loc=(x + du, y, z + drop / 2), material=M["steel"], collection=g,
            verts=6)
    exit_sign(g, M, loc, energy=e, lights_collection=gl)
    box(name + "_bk", (0.170, 0.006, 0.070), loc=(x, y + 0.034, z),
        material=M["exit"], collection=g)


def green_face(g, M, loc, wall, name="exit_face2"):
    """给出口牌补一块**朝着屋里**的绿面。

    `_kit.exit_sign` 的发光面写死在 -Y 侧（B1 那 11 间的相机全在 -Y 往 +Y 看，
    正好读得到）。2F 的门朝哪面墙是几何定死的，牌子难免装在 S/E/W 上，
    那样绿面就冲着墙里、画面上只剩一坨绿光没有牌。真出口牌本来就是双面的，
    这里把另一面补上。
    """
    ix, iy = _INTO[wall]
    box(name, (0.170, 0.006, 0.070),
        loc=(loc[0] + ix * 0.034, loc[1] + iy * 0.034, loc[2]),
        rot=(0, 0, 90.0 if wall in ("E", "W") else 0.0),
        material=M["exit"], collection=g)


def _doors(dr, wall):
    return [d for d in dr if d["wall"] == wall]


def _door(dr, other):
    for d in dr:
        if d["other"] == other:
            return d
    raise KeyError("这间屋没有通往 %s 的门" % other)


# ================================================================ 东翼专用构件
def switchgear(g, M, loc, w=0.90, d=0.34, h=1.92, rz=90.0, name="sg",
               leds=(1, 0, 1, 1, 0, 1)):
    """配电柜。

    "这屋是能干预建筑的地方"这句话得靠它落地 —— 所以不能是个灰盒子，要有
    **设备的语法**：对开柜门 + 门缝 + 铰链 + 三点锁把手 + 黄色警示牌 +
    一条指示灯窗。那条指示灯窗顺便是这间屋 LED 全灭时唯一的自发光。

    rz 是柜面朝向（默认 90 = 面朝 +X，贴在西墙上）。
    """
    a = math.radians(rz)
    ca, sa = math.cos(a), math.sin(a)

    def put(nm, sz, u, v, z, key, bevel=0.0):
        # 局部 (u 沿柜宽, v 柜深, -v 是柜面朝向) -> 世界
        box(nm, sz, loc=(loc[0] + u * ca - v * sa, loc[1] + u * sa + v * ca,
                         loc[2] + z),
            rot=(0, 0, rz), material=M[key], collection=g, bevel=bevel)

    put(name, (w / 2, d / 2, h / 2), 0, 0, h / 2, "alu_dark")
    for k, du in (("l", -1), ("r", 1)):        # 对开门扇，中间留一条缝
        put(name + "_d" + k, (w / 4 - 0.012, 0.010, h / 2 - 0.045),
            du * w / 4, -d / 2 - 0.010, h / 2, "steel", bevel=0.004)
        for i in range(3):                     # 铰链
            put(name + "_hg%s%d" % (k, i), (0.016, 0.016, 0.038),
                du * (w / 2 - 0.02), -d / 2 - 0.012, 0.30 + i * 0.62, "alu")
    cyl(name + "_lock", r=0.013, h=0.30, rot=(0, 0, 0),
        loc=(loc[0] + (w / 4 - 0.05) * ca - (-d / 2 - 0.035) * sa,
             loc[1] + (w / 4 - 0.05) * sa + (-d / 2 - 0.035) * ca,
             loc[2] + h * 0.52),
        material=M["steel"], collection=g, verts=10)
    put(name + "_warn", (0.075, 0.004, 0.075), -w / 4, -d / 2 - 0.024,
        h - 0.26, "accent2")
    put(name + "_lab", (w / 4, 0.004, 0.035), w / 5, -d / 2 - 0.024,
        h - 0.26, "white")
    # 指示灯窗：一条黑底，上面几颗针尖大的绿红点
    put(name + "_win", (w / 3, 0.006, 0.055), 0, -d / 2 - 0.022, h - 0.58,
        "black")
    for i, on in enumerate(leds):
        put(name + "_l%d" % i, (0.013, 0.005, 0.013),
            (i - (len(leds) - 1) / 2.0) * 0.062, -d / 2 - 0.030, h - 0.58,
            "led_grn" if on else "led_red")


def duct_run(g, M, y0, y1, x=0.0, z=2.72, w=0.44, hh=0.30, ribs=6,
             open_at=None):
    """天花下的矩形风管（沿 Y 跑）。

    `open_at` 给一个 y 值就在那儿留一段**被拆掉的检修板**：管子断开、里面
    露黑、拆下来的板斜靠在下面。整层的风管系统跟 B1 那四个风管机位
    （cam12..15）在设定上是同一套 —— 维修室是它唯一能被人打开的地方。
    """
    # 管身**必须是低金属度的哑面**。库里的 alu / alu_dark / steel 金属度都在
    # 0.9 上下，管子侧面正对着灯带时会整根镜面反射过去 —— 实测渲出来是墙上
    # 一排过曝白板，比灯本身还抢眼，完全读不出是风管。
    duct_m = mat("mat_f2_duct", (0.112, 0.120, 0.126), rough=0.70, metal=0.22,
                 spec=0.30)
    void_m = mat("mat_f2_void", (0.005, 0.005, 0.006), rough=0.96, spec=0.02)
    segs = [(y0, y1)]
    if open_at is not None:
        segs = [(y0, open_at - 0.34), (open_at + 0.34, y1)]
        box("duct_void", (w / 2 - 0.03, 0.34, hh / 2 - 0.03),
            loc=(x, open_at, z), material=void_m, collection=g)
        # 拆下来的检修板**平摊在地上**。斜靠着的版本没有支点，渲出来是一块
        # 悬在半空的灰片
        box("duct_panel", (w / 2, 0.30, 0.010),
            loc=(x - 0.55, open_at - 0.45, 0.012), rot=(0, 0, 24),
            material=duct_m, collection=g)
    for i, (a, b) in enumerate(segs):
        if b - a < 0.05:
            continue
        box("duct%d" % i, (w / 2, (b - a) / 2, hh / 2), loc=(x, (a + b) / 2, z),
            material=duct_m, collection=g)
    for i in range(ribs):                       # 法兰
        yy = y0 + (i + 0.5) * (y1 - y0) / ribs
        box("duct_rib%d" % i, (w / 2 + 0.022, 0.014, hh / 2 + 0.022),
            loc=(x, yy, z), material=M["alu_dark"], collection=g)
    for i in range(max(2, ribs // 2)):          # 吊杆（别顶穿天花，留 0.18）
        yy = y0 + (i + 0.5) * (y1 - y0) / max(2, ribs // 2)
        for du in (-w / 2 - 0.02, w / 2 + 0.02):
            cyl("duct_hg%d%d" % (i, int(du * 10)), r=0.008, h=0.18,
                loc=(x + du, yy, z + hh / 2 + 0.09), material=M["steel"],
                collection=g, verts=6)


def tray_x(g, M, x0, x1, y=0.0, z=2.60, n_pipe=2, side=1):
    """沿 **X** 跑的桥架 + 管线。

    `_kit.ceiling_services` 只会沿 Y 跑，东走廊是横着的 12.4 米，用不了它。
    side 决定管子往桥架哪一侧排 —— 一律往墙那边，别挂在镜头正前方。
    """
    box("tray", ((x1 - x0) / 2, 0.15, 0.035), loc=((x0 + x1) / 2, y, z),
        material=M["steel"], collection=g)
    for i in range(n_pipe):
        cyl("pipe%d" % i, r=0.042, h=(x1 - x0), rot=(0, 90, 0),
            loc=((x0 + x1) / 2, y + side * (0.28 + i * 0.12), z - 0.06),
            material=M["steel"], collection=g, verts=12)
    for i in range(int((x1 - x0) / 2.0) + 1):
        box("hanger%d" % i, (0.012, 0.012, 0.10),
            loc=(x0 + i * 2.0, y, z + 0.13), material=M["steel"], collection=g)


def stair_flight(g, M, x, y_top, steps=9, rise=0.175, run=0.29, hw=0.85,
                 rail_u=-1, nosing=True):
    """一跑楼梯（沿 -Y 往上爬）+ 玻璃栏板 + 铝扶手。

    坡度、扶手转角、立柱这三件在 B1 的 `_stair_lobby` 里踩过坑（扶手只斜了
    12 度、还捅穿了侧墙），这里沿用它修好之后的算法：扶手绕 X 转
    **+(90-ang)** 才是沿 -Y 爬升，偏移必须是**竖直**的、不能沿坡面法线偏。
    踏面前缘贴一条黄，暗光下楼梯全靠这条线读出来。
    """
    ang = math.degrees(math.atan2(rise, run))
    for i in range(steps):
        yy = y_top - i * run
        box("st%d" % i, (hw, run / 2, (i + 1) * rise / 2),
            loc=(x, yy, (i + 1) * rise / 2), material=M["concrete"],
            collection=g)
        if nosing:
            # 踏面前缘朝 **+Y**（人是从 +Y 那头上来的），贴到背面就被下一级
            # 盖住、白贴一条
            box("st%d_n" % i, (hw - 0.02, 0.022, 0.006),
                loc=(x, yy + run / 2 - 0.024, (i + 1) * rise + 0.004),
                material=M["accent2"], collection=g)
    TOP = steps * rise
    L = math.hypot(steps * run, steps * rise)
    my = y_top + run / 2 - steps * run / 2.0          # 坡线中点
    XR = x + rail_u * (hw + 0.02)
    HR = 0.95
    box("balus", (0.012, L / 2, 0.44), loc=(XR, my, TOP / 2 + 0.46),
        rot=(-ang, 0, 0), material=M["glass"], collection=g)
    for hh, rr in ((HR, 0.024), (0.10, 0.016)):
        cyl("rail%d" % int(hh * 100), r=rr, h=L, rot=(90 - ang, 0, 0),
            loc=(XR, my, TOP / 2 + hh), material=M["alu"], collection=g,
            verts=12)
    for f in (0.0, 0.25, 0.5, 0.75, 1.0):
        cyl("post%d" % int(f * 100), r=0.018, h=HR,
            loc=(XR, y_top + run / 2 - f * steps * run,
                 (1.0 - f) * 0.0 + f * TOP + HR / 2),
            material=M["alu"], collection=g, verts=10)
    # 靠墙那侧一根壁挂扶手
    cyl("rail_w", r=0.022, h=L, rot=(90 - ang, 0, 0),
        loc=(x - rail_u * (hw - 0.06), my, TOP / 2 + HR),
        material=M["alu"], collection=g, verts=12)
    return TOP


def ceiling_kit(g, M, pts, z, cam=None):
    """天花上的常规件：烟感 / 喷淋 / 送风口 / 半球摄像头。
    夜里天花是一整片黑，几颗红针尖是这批图性价比最高的恐怖细节。"""
    for kind, x, y in pts:
        if kind == "smoke":
            smoke_detector(g, M, (x, y, z))
        elif kind == "sprk":
            sprinkler(g, M, (x, y, z))
        elif kind == "diff":
            ac_diffuser(g, M, (x, y, z), size=(0.36, 0.36))
        elif kind == "spk":
            ceiling_speaker(g, M, (x, y, z))
        elif kind == "dome":
            dome_cam(g, M, (x, y, z))


def desk_pc(g, M, loc, rz, deck_z, name="pc", on=True, tower_side=0.40):
    """一台桌面电脑：显示器 + 支架 + 键盘鼠标 + 机箱。**屏幕朝 -Y**（rz=0 时）。

    ## 为什么单独写一个，不用 build_office.workstation

    那边那个是**值班台整桌**（双屏 + 对讲机 + 台灯 + 纸杯夹板），
    而且尺寸全是照着那张桌子写死的。这儿只要一台机器，摆在一台推车顶上。

    ## rz 怎么给

    屏幕的法线在 rz=0 时是 (0,-1)，也就是方位 180。转 rz 之后是 **180 - rz**。
    要让屏幕正对某个机位，就令 180 - rz = 从电脑指向机位的方位角。

    `deck_z` 是**台面高度**，所有零件从这儿往上摞 —— 换一张桌子只改这一个数。
    """
    import math as _m
    a = _m.radians(rz)
    n = (_m.sin(a), -_m.cos(a))            # 屏幕朝向（水平面上的单位向量）
    t = (_m.cos(a), _m.sin(a))             # 屏幕左右方向
    x, y = loc

    def at(fwd=0.0, side=0.0):
        return (x + n[0] * fwd + t[0] * side, y + n[1] * fwd + t[1] * side)

    # ---- 底座 / 支架 / 屏
    fx, fy = at()
    box(name + "_foot", (0.100, 0.072, 0.008), loc=(fx, fy, deck_z + 0.008),
        rot=(0, 0, rz), material=M["alu_dark"], collection=g, bevel=0.004)
    box(name + "_neck", (0.020, 0.020, 0.075), loc=(fx, fy, deck_z + 0.088),
        rot=(0, 0, rz), material=M["alu_dark"], collection=g)
    box(name + "_body", (0.210, 0.017, 0.130), loc=(fx, fy, deck_z + 0.300),
        rot=(0, 0, rz), material=M["black"], collection=g, bevel=0.006)
    # 屏面往前挪 14mm，才不会跟机身 z-fighting
    sx, sy = at(fwd=0.014)
    box(name + "_face", (0.194, 0.005, 0.114), loc=(sx, sy, deck_z + 0.300),
        rot=(0, 0, rz), material=M["mon_on"] if on else M["screen"],
        collection=g)

    # ---- 键盘 / 鼠标：摆在屏幕前面
    kx, ky = at(fwd=0.26, side=-0.03)
    box(name + "_kbd", (0.180, 0.068, 0.009), loc=(kx, ky, deck_z + 0.009),
        rot=(0, 0, rz), material=M["black"], collection=g, bevel=0.004)
    mx, my = at(fwd=0.25, side=0.24)
    box(name + "_mouse", (0.031, 0.048, 0.013), loc=(mx, my, deck_z + 0.013),
        rot=(0, 0, rz), material=M["black"], collection=g, bevel=0.009)

    # ---- 机箱：搁在屏幕侧后方，立着。
    # `tower_side` 决定往哪一侧摆 —— 桌子不一定两边都够地方，摆错一侧
    # 机箱就悬在半空（正视图里看不出来，侧一点的机位一眼就穿帮）。
    tx, ty = at(fwd=-0.06, side=tower_side)
    box(name + "_tower", (0.085, 0.180, 0.190), loc=(tx, ty, deck_z + 0.190),
        rot=(0, 0, rz), material=M["alu_dark"], collection=g, bevel=0.006)
    px, py = at(fwd=-0.06 + 0.182, side=tower_side)
    cyl(name + "_pwr", r=0.006, h=0.004, rot=(90, 0, rz),
        loc=(px, py, deck_z + 0.310), material=M["accent"], collection=g,
        verts=12)


# ================================================================ fix 维修室
def f2_fix():
    """楼层维修室：一整面配电柜 + 工具车 + 被拆开的天花风管。

    全层唯一"能干预建筑"的房间 —— 所以它必须一眼是**设备间**而不是杂物间。
    这屋是东翼四间里唯一没有外墙的（北边一半贴前台、一半是外墙服务井，
    平面图上没有窗），所以路灯橙进不来：LED 只留检修位上方一条，其余全灭，
    剩下的光就是柜面那排指示灯和门口的出口绿。
    """
    build_f2.describe("fix")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = build_f2.room_box("fix")
    dr = build_f2.doors_of("fix")
    d_core, d_offe = _door(dr, "core"), _door(dr, "offe")

    room_shell(g, M, W, D, H, floor="floor", wall="concrete", ceil_perf=False,
               open_sides=(_OPEN["S"], _OPEN["E"]))
    pierced_wall(g, M, W, D, H, "S", _doors(dr, "S"))
    pierced_wall(g, M, W, D, H, "E", _doors(dr, "E"))
    doorway(g, M, W, D, "S", d_core["at"], d_core["w"], depth=1.40)
    doorway(g, M, W, D, "E", d_offe["at"], d_offe["w"], depth=1.10)
    # 通办公室那扇留一条缝 —— 这是东翼那个"环"，玩家该看得出两边是通的
    door_fill(g, M, "E", W, D, d_offe["at"], d_offe["w"], ajar=14.0,
              key="ply", name="dr_offe")
    # 通中控走廊那扇（用户令 2026-09-02 补）。原来这个洞是空的，
    # 从屋里看过去就是"门套里嵌着一面墙"。
    # 12 度跟 f2_core 里那扇是同一个数 —— 同一扇门，两边得一样开着。
    door_fill(g, M, "S", W, D, d_core["at"], d_core["w"], ajar=12.0,
              name="dr_core")

    # ---- 西墙：配电柜阵列。这面墙就是这间屋的全部理由
    for i, y in enumerate((-1.35, -0.35, 0.85)):
        switchgear(g, M, (-W / 2 + 0.18, y, 0.0), rz=90.0, name="sg%d" % i,
                   leds=[(1, 0, 1, 1, 0, 1), (1, 1, 0, 1, 1, 1),
                         (0, 1, 1, 0, 1, 0)][i])
    for i in range(3):                          # 柜顶到桥架的进线
        wall_pipe(g, M, (-W / 2 + 0.22, -1.35 + i * 1.10, 1.95),
                  (-W / 2 + 0.22, -1.35 + i * 1.10, H - 0.32),
                  r=0.026, mat_key="alu", clips=2, name="riser%d" % i)
    box("wtray", (0.14, 2.2, 0.03), loc=(-W / 2 + 0.28, -0.25, H - 0.30),
        material=M["steel"], collection=g)
    floor_tape(g, M, (-1.62, -2.10), (-1.62, 1.70), w=0.06)
    floor_tape(g, M, (-1.62, -2.10), (-W / 2 + 0.10, -2.10), w=0.06)
    floor_tape(g, M, (-1.62, 1.70), (-W / 2 + 0.10, 1.70), w=0.06)

    # ---- 北墙：小配电箱 + 回风格栅 + 消防
    # 贴墙的模型 y 要退进来**半个自身进深** —— import_model 把 XY 中心放在 loc，
    # 直接贴着墙面写会有一半埋进墙里
    import_model("power_box_01", loc=(-1.30, D / 2 - 0.21, 1.52),
                 rot=(0, 0, 0), scale=1.0, collection=g)
    import_model("utility_box_01", loc=(-1.95, D / 2 - 0.24, 0.0),
                 rot=(0, 0, 180), scale=1.0, collection=g)
    wall_vent(g, M, (0.55, D / 2 - 0.02, 2.34), w=0.52, h=0.32, louvres=6)
    fire_alarm(g, M, (1.62, D / 2 - 0.02, 1.42))
    socket_plate(g, M, (-0.55, D / 2 - 0.02, 0.36), kind="power")
    socket_plate(g, M, (1.20, D / 2 - 0.02, 1.28), kind="switch")

    # ---- 屋子中间：作业面
    import_model("tool_cart", loc=(0.55, 0.55, 0.0), rot=(0, 0, -18),
                 scale=1.0, collection=g)
    import_model("industrial_storage_cart", loc=(1.45, -1.75, 0.0),
                 rot=(0, 0, 104), scale=0.88, collection=g)
    import_model("metal_toolbox", loc=(-0.42, -0.92, 0.0), rot=(0, 0, 26),
                 scale=1.0, collection=g)
    # **这里原来撒了一地小零件**（用户 2026-09-01 指出来的"奇怪的东西"）。
    #
    # `modular_electric_cables` 不是一件道具，是**一排零件目录**：50 个小件
    # 并排铺开、横跨 2.35 米，外加一颗 2x2x2 米的参考 Cube。整包
    # `target_size=1.05` 归一化 = 把整张目录缩到一米，每件只剩四厘米，
    # 渲出来就是地上一把说不清是什么的小玩意儿。
    #
    # 改法：用新加的 `keep=` 只取一件线盒，按它自己的真实尺寸摆到**墙上**
    # —— 这套件本来就是壁装线槽件，摆地上本身就不对。
    # 摆在 power_box_01 旁边，读作"从配电箱引出去的一路线"。
    import_model("modular_electric_cables", loc=(-0.72, D / 2 - 0.06, 1.46),
                 rot=(0, 0, 0), target_size=0.22, collection=g,
                 keep=("cable_box_4way",))
    import_model("steel_frame_shelves_02", loc=(1.92, 2.45, 0.0),
                 rot=(0, 0, -90), target_size=2.14, collection=g)
    import_model("worn_metal_rack", loc=(0.45, 3.05, 0.0), rot=(0, 0, 180),
                 scale=1.0, collection=g)
    import_model("ladder_sectioned_01", loc=(W / 2 - 0.24, 2.05, 0.0),
                 rot=(0, 0, -90), scale=1.0, collection=g)
    import_model("plastic_crate_02", loc=(1.02, 1.62, 0.0), rot=(0, 0, 12),
                 scale=1.0, collection=g)
    import_model("plastic_crate_03", loc=(1.02, 1.62, 0.255), rot=(0, 0, -22),
                 scale=1.0, collection=g)
    import_model("korean_fire_extinguisher_01", loc=(-2.02, -2.72, 0.0),
                 rot=(0, 0, 90), target_size=0.66, collection=g)
    # 这个资产是**一组**桶（原始包围盒 1.85 米宽），归一化到 1.5 米单只才
    # 有 0.75 米高；按单只 0.8 米归一化会缩成一排小玩具
    import_model("metal_trash_can", loc=(2.02, -0.55, 0.0), rot=(0, 0, -24),
                 target_size=1.50, collection=g)
    shelving(g, M, (-1.55, 2.85, 0), w=1.5, d=0.42, h=1.85, tiers=4)

    # ---- 天花：风管（那个被拆过的检修口）+ 桥架
    # 风管走屋子中轴偏西：相机在东南角，管子摆到东半边的话最外侧那条视线
    # 会在 0.5 米处怼进管壁（clearance 直接报警）
    duct_run(g, M, -3.30, 3.30, x=-0.60, z=H - 0.42, open_at=-0.55)
    ceiling_services(g, M, -3.0, 3.0, x=1.30, z=H - 0.22, n_pipe=2, side=1)
    ceiling_kit(g, M, [("smoke", -1.6, -2.2), ("smoke", 1.4, 1.9),
                       ("sprk", -1.3, 0.4), ("sprk", 0.2, -2.4),
                       ("dome", 2.05, -3.10)], H)
    # ---- 推车顶上那台电脑（用户令 2026-09-01：屏幕正对玩家）
    #
    # 摆在 industrial_storage_cart 的台面上（实测台面 z=1.21，x 0.81..2.09、
    # y -2.55..-0.95）。**四件零件全部落在台面矩形里**才算摆稳：
    # 显示器 (1.30,-1.55)、键盘 (1.14,-1.75)、鼠标 (1.37,-1.89)、机箱 (1.67,-1.71)。
    #
    # **rz = -32 不是随手转的**：fix_room 那张图的机位在 (-0.10,-3.80)，
    # 从电脑指过去是方位 212 度；屏幕法线 = 180 - rz，所以 rz = -32 时
    # 屏幕**正好垂直于视线**，一点不斜。全景那张（相机在屋心）看它就是侧的，
    # 这是必然的 —— 一块平面不可能同时正对两个机位。
    #
    # 第一版摆在 (1.55,-1.60)/rz=-37，方位 +37 度，几乎顶到画面右边缘、
    # 还跟那扇木门叠在一起；往画面中间挪到 +32 度就松开了。
    M["mon_on"] = mat_emit("fix_mon_on", (0.16, 0.32, 0.46), 0.85)
    desk_pc(g, M, (1.30, -1.55), rz=-32.0, deck_z=1.21, name="fix_pc")

    signage(g, M, (-1.05, -D / 2 + 0.02, 2.34))
    skirting(g, M, (-W / 2 + 0.02, -D / 2 + 0.06), (-W / 2 + 0.02, D / 2 - 0.06))
    paper_scatter(g, M, (0.2, -1.9), n=3, r=0.5, seed=11)

    # ---- 光：只剩检修位上方一条冷白，其余全灭；主色是绿
    # 出口牌在东翼不是点缀而是**主光**，所以能量给到 B1 那批（26~30）的三四倍。
    # 北墙那块是给镜头看的（相机在东南角，牌面朝 -Y 正对镜头）；南墙那块在
    # 镜头背后，负责把门口地面洗成一滩绿。
    ex_n = (-0.60, D / 2 - 0.06, 2.45)
    ex_s = (0.55, -D / 2 + 0.14, 2.36)
    ex_e = (W / 2 - 0.16, 1.55, 2.36)
    three_light(g, M, gl,
                leds=[dict(loc=(0.95, 0.30, H - 0.16), len=3.0, axis="y",
                           e=78),
                      dict(loc=(-1.30, 0.30, H - 0.16), len=3.0, axis="y",
                           e=0, on=False),
                      dict(loc=(2.00, 0.30, H - 0.16), len=2.2, axis="y",
                           e=0, on=False)],
                exits=[dict(loc=ex_n, e=96),
                       dict(loc=ex_s, e=110),
                       dict(loc=ex_e, rot=(0, 0, 90), e=46)])
    green_face(g, M, ex_s, "S")
    green_face(g, M, ex_e, "E", name="exit_face_e")
    door_glow(gl, "S", W, D, d_core["at"], d_core["w"], e=52)
    emergency_light(g, M, (-1.95, D / 2 - 0.02, 2.55))

    # 相机换到东南角朝西北 —— 配电柜墙是这屋的全部理由，必须是主体，
    # 原来的西南机位把它压在画面最左边一条，等于白建
    cctv((1.90, -2.85, 2.66), (-1.65, 1.85, 1.05), focal=17.0)
    return finish("fix", [(-0.30, -1.10, 0), (0.60, 1.75, 0),
                          (-1.55, 0.45, 0)],
                  hdri_str=0.08, exposure=-0.05)


# ================================================================ offe 办公室东
def f2_offe():
    """集团员工办公室·东：跟西边同一套大开间，但**灯几乎全灭**。

    北面和东面都是外墙（平面图上这一块伸出去，没有邻室），所以这屋唯一的
    体量光是玻璃外那盏路灯 —— 冷白灯带只剩最里面一条还亮着，屏幕全黑，
    加班那张桌上的台灯没关。这是东西两间办公室最该被一眼分辨出来的差别。
    """
    build_f2.describe("offe")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = build_f2.room_box("offe")
    dr = build_f2.doors_of("offe")
    d_core, d_fix = _door(dr, "core"), _door(dr, "fix")

    room_shell(g, M, W, D, H, floor="floor_rubber", wall="concrete",
               ceil_perf=True,
               open_sides=(_OPEN["S"], _OPEN["W"], _OPEN["N"], _OPEN["E"]))
    pierced_wall(g, M, W, D, H, "S", _doors(dr, "S"))
    pierced_wall(g, M, W, D, H, "W", _doors(dr, "W"))
    doorway(g, M, W, D, "S", d_core["at"], d_core["w"], depth=1.30)
    doorway(g, M, W, D, "W", d_fix["at"], d_fix["w"], depth=1.10)
    # **开合角度必须跟对面那间对上**：两间屋是各渲各的，同一扇门在这边半开、
    # 在那边关死的话，玩家来回走会看见它自己开关（用户令 2026-09-02）。
    #   通中控走廊那扇 -> 两边都关着（f2_core 的 dr_offe 也是 0）
    #   通维修室那扇   -> 两边都开 14 度（f2_fix 的 dr_offe 也是 14）
    door_fill(g, M, "S", W, D, d_core["at"], d_core["w"], ajar=0.0,
              key="white", name="dr_core")
    door_fill(g, M, "W", W, D, d_fix["at"], d_fix["w"], ajar=14.0,
              key="ply", name="dr_fix")

    # ---- 两面落地玻璃（北、东都是外墙）+ 上面的混凝土过梁
    SILL, HEADB = 0.06, H - 0.34
    glazing(g, M, D / 2, -W / 2, W / 2, SILL, HEADB, axis="y", mull=1.55)
    glazing(g, M, W / 2, -D / 2, D / 2, SILL, HEADB, axis="x", mull=1.55)
    box("beam_n", (W / 2 + 0.12, 0.11, (H - HEADB) / 2),
        loc=(0, D / 2 + 0.05, (H + HEADB) / 2), material=M["concrete2"],
        collection=g)
    box("beam_e", (0.11, D / 2 + 0.12, (H - HEADB) / 2),
        loc=(W / 2 + 0.05, 0, (H + HEADB) / 2), material=M["concrete2"],
        collection=g)
    box("sill_n", (W / 2, 0.09, SILL / 2), loc=(0, D / 2 - 0.05, SILL / 2),
        material=M["alu_dark"], collection=g)
    box("sill_e", (0.09, D / 2, SILL / 2), loc=(W / 2 - 0.05, 0, SILL / 2),
        material=M["alu_dark"], collection=g)

    # ---- 工位阵列：两组背靠背，中间一道毡屏风
    def station(cx, cy, tag):
        import_model("metal_office_desk", loc=(cx, cy + 0.52, 0.0),
                     rot=(0, 0, 180), scale=1.0, collection=g,
                     name="desk%sA" % tag)
        import_model("metal_office_desk", loc=(cx, cy - 0.52, 0.0),
                     rot=(0, 0, 0), scale=1.0, collection=g,
                     name="desk%sB" % tag)
        box("scr" + tag, (1.02, 0.022, 0.31), loc=(cx, cy, 1.06),
            material=M["felt"], collection=g)
        box("scr%s_t" % tag, (1.03, 0.035, 0.018), loc=(cx, cy, 1.375),
            material=M["alu"], collection=g)
        for dy, rz in ((1.42, 0), (-1.42, 180)):
            import_model("GreenChair_01", loc=(cx - 0.35, cy + dy, 0.0),
                         rot=(0, 0, rz + 22), scale=1.0, collection=g,
                         name="ch%s%d" % (tag, int(dy)))

    station(-1.85, 0.55, "A")
    station(1.75, 0.55, "B")

    # 显示器全黑 —— 西边那间也是这个规矩，东边只是更暗
    for i, (mx, my, mr) in enumerate(((-2.45, 0.34, 0), (-1.25, 0.34, 0),
                                      (1.15, 0.34, 0), (2.35, 0.34, 0),
                                      (-2.45, 0.76, 180), (1.15, 0.76, 180))):
        box("mon%d" % i, (0.29, 0.026, 0.19), loc=(mx, my, 1.06),
            rot=(0, 0, mr), material=M["black"], collection=g, bevel=0.006)
        box("mon%d_s" % i, (0.06, 0.07, 0.012), loc=(mx, my, 0.80),
            material=M["alu_dark"], collection=g)
        cyl("mon%d_p" % i, r=0.022, h=0.20, loc=(mx, my, 0.89),
            material=M["alu_dark"], collection=g, verts=8)

    import_model("classic_laptop", loc=(2.30, 0.98, 0.79), rot=(0, 0, 168),
                 target_size=0.40, collection=g)
    import_model("office_notepads", loc=(-1.35, 0.92, 0.79), rot=(0, 0, 12),
                 target_size=0.46, collection=g)
    import_model("stationery_supplies", loc=(-2.62, 0.90, 0.79),
                 rot=(0, 0, -24), scale=1.0, collection=g)
    import_model("binder_notebook", loc=(1.42, 0.14, 0.79), rot=(0, 0, 8),
                 scale=1.0, collection=g)
    import_model("clipboard", loc=(-1.95, 0.12, 0.79), rot=(0, 0, -34),
                 scale=1.0, collection=g)
    import_model("desk_lamp_arm_01", loc=(0.98, 0.88, 0.79), rot=(0, 0, -140),
                 target_size=0.56, collection=g)
    import_model("drawer_cabinet", loc=(-W / 2 + 0.30, 2.60, 0.0),
                 rot=(0, 0, 90), scale=1.0, collection=g)
    import_model("drawer_cabinet", loc=(-3.15, -D / 2 + 0.26, 0.0),
                 rot=(0, 0, 0), scale=1.0, collection=g, name="cab2")
    import_model("metal_trash_can", loc=(-0.05, -1.35, 0.0), rot=(0, 0, 40),
                 target_size=0.95, collection=g)
    import_model("potted_plant_01", loc=(W / 2 - 0.62, -2.55, 0.0), scale=1.0,
                 collection=g)
    import_model("potted_plant_02", loc=(-2.95, D / 2 - 0.55, 0.0), scale=1.1,
                 collection=g)
    import_model("Shelf_01", loc=(-W / 2 + 0.24, -2.35, 0.0), rot=(0, 0, 90),
                 scale=1.0, collection=g)
    import_model("plastic_monobloc_chair_01", loc=(2.95, -2.05, 0.0),
                 rot=(0, 0, -58), scale=1.0, collection=g)

    # ---- 墙面的人味
    notice_board(g, M, (-1.62, -D / 2 + 0.02, 1.72), w=1.30, h=0.92,
                 rot=(0, 0, 180), n=8, seed=7)
    wall_clock(g, M, (2.55, -D / 2 + 0.02, 2.34), rot=(0, 0, 180), r=0.16)
    poster(g, M, (-W / 2 + 0.02, -1.05, 1.62), w=0.42, h=0.59,
           rot=(0, 0, 90), key="accent")
    signage(g, M, (0.95, -D / 2 + 0.02, 2.34))
    socket_plate(g, M, (-1.10, -D / 2 + 0.02, 0.34), rot=(0, 0, 180))
    socket_plate(g, M, (-1.32, -D / 2 + 0.02, 0.34), rot=(0, 0, 180),
                 kind="data", name="sock_data1")
    sanitiser(g, M, (1.85, -D / 2 + 0.02, 1.40), rot=(0, 0, 180))
    skirting(g, M, (-W / 2 + 0.02, -D / 2 + 0.06), (-W / 2 + 0.02, D / 2 - 0.06))
    skirting(g, M, (-W / 2 + 0.06, -D / 2 + 0.02), (W / 2 - 0.06, -D / 2 + 0.02))
    paper_scatter(g, M, (0.35, -1.85), n=4, r=0.8, seed=4)
    # 吸顶件离镜头远点：烟感盘直径 12 厘米，摆在相机正前方 1 米就是一坨
    # 占满画面顶部的大白饼（第一版实测）
    ceiling_kit(g, M, [("smoke", -1.10, -2.55), ("smoke", 2.2, 2.2),
                       ("sprk", -1.6, 1.2), ("sprk", 1.8, -1.4),
                       ("diff", -2.6, 1.9), ("diff", 2.4, -0.5),
                       ("spk", 0.2, 2.4), ("dome", -3.48, -3.18)], H)

    # ---- 光：灯带只剩最里面一条，其余全灭；主光是窗外路灯 + 出口绿
    ex_s = (0.92, -D / 2 + 0.14, 2.42)
    ex_w = (-W / 2 + 0.16, 1.05, 2.42)
    three_light(g, M, gl,
                leds=[dict(loc=(-2.55, 0.4, H - 0.16), len=5.0, axis="y",
                           e=0, on=False),
                      dict(loc=(-0.35, 0.4, H - 0.16), len=5.0, axis="y",
                           e=0, on=False),
                      dict(loc=(1.85, 0.4, H - 0.16), len=5.0, axis="y",
                           e=0, on=False),
                      dict(loc=(3.15, 0.4, H - 0.16), len=5.0, axis="y",
                           e=48)],
                exits=[dict(loc=ex_s, e=76),
                       dict(loc=ex_w, rot=(0, 0, 90), e=66)],
                street=dict(loc=(1.2, D / 2 + 3.2, 3.5), rot=(-62, 0, 0),
                            size=(7.0, 4.0), e=210))
    green_face(g, M, ex_s, "S")
    green_face(g, M, ex_w, "W")
    street_light(g, (W / 2 + 3.0, -0.8, 3.4), energy=170, size=(4.0, 6.0),
                 rot=(0, 62, 0), collection=gl)
    # 靠墙的出口牌在广角 CCTV 里会被家具挡掉，大开间要在天花中间再吊一块 ——
    # 这是这屋把"东翼是绿的"送进画面正中的唯一办法（两面外墙都是玻璃，
    # 没有第三面墙可挂）
    hung_exit(g, M, gl, (0.75, 1.15, 2.58), e=120)
    door_glow(gl, "S", W, D, d_core["at"], d_core["w"], e=72, wash=40)
    door_glow(gl, "W", W, D, d_fix["at"], d_fix["w"], e=22)
    # 没关的那盏台灯 —— 道具自带的光，规范允许，也是这屋唯一的暖色近光
    point("desklamp", (0.98, 1.04, 1.22), energy=11, color=(1.0, 0.86, 0.66),
          radius=0.10, collection=gl)
    emergency_light(g, M, (-3.05, D / 2 - 0.02, 2.62))

    cctv((-3.25, -2.95, 2.92), (1.90, 2.35, 0.95), focal=16.0)
    return finish("offe", [(-0.55, -1.60, 0), (0.15, 1.85, 0),
                           (2.75, -0.45, 0)],
                  hdri_str=0.14, exposure=-0.05)


# ================================================================ core 走廊东
def f2_core():
    """走廊·东：12.4 米横向长廊，四个开口（中央路口 / 维修室 / 办公室 / 楼梯厅）。

    跟西廊同一套语言（木饰面 + 一排门 + 桥架），但灯带只剩两头各一条，
    中段全灭；尽头南墙那一段是外墙玻璃，路灯橙在最远处积成一小滩暖光 ——
    整条廊子的纵深就靠"近处绿、远处橙"这一次色温落差撑起来。
    """
    build_f2.describe("core")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = build_f2.room_box("core")
    dr = build_f2.doors_of("core")
    d_hub, d_ste = _door(dr, "hub"), _door(dr, "ste")
    d_fix, d_offe = _door(dr, "fix"), _door(dr, "offe")

    room_shell(g, M, W, D, H, floor="floor_rubber", wall="concrete",
               ceil_perf=True,
               open_sides=(_OPEN["N"], _OPEN["S"], _OPEN["W"], _OPEN["E"]))
    pierced_wall(g, M, W, D, H, "N", _doors(dr, "N"))
    pierced_wall(g, M, W, D, H, "W", _doors(dr, "W"), heads={"hub": 2.40})
    pierced_wall(g, M, W, D, H, "E", _doors(dr, "E"))
    for d, hh, dp in ((d_fix, 2.20, 1.10), (d_offe, 2.20, 1.10)):
        doorway(g, M, W, D, "N", d["at"], d["w"], h=hh, depth=dp)
    doorway(g, M, W, D, "W", d_hub["at"], d_hub["w"], h=2.40, depth=1.60)
    doorway(g, M, W, D, "E", d_ste["at"], d_ste["w"], depth=1.30)

    # 通办公室那扇。原来走 _kit.door_set —— 那是**单扇 + 自带门框**，
    # 而 1.40 的洞在西翼是对开双扇、门框又已经由 doorway() 出过一圈，
    # 于是这一扇既比别处宽、门套还厚了一层（用户令 2026-09-02 统一）。
    door_fill(g, M, "N", W, D, d_offe["at"], d_offe["w"], name="dr_offe")
    # 其余三个洞原来是空的，从走廊看过去全是"门套里嵌着一面墙"
    # （用户令 2026-09-02 补）。通维修室那扇留 12 度的缝，
    # 保留原来"能看进去一小截黑"的意思，但现在是**门缝**不是空洞。
    door_fill(g, M, "N", W, D, d_fix["at"], d_fix["w"], ajar=12.0,
              name="dr_fix")
    door_fill(g, M, "W", W, D, d_hub["at"], d_hub["w"], h=2.30,
              name="dr_hub")
    # 26 度跟 f2_ste 里那扇是同一个数 —— 同一扇消防门，两边得一样开着。
    door_fill(g, M, "E", W, D, d_ste["at"], d_ste["w"], key="ply", bar=True,
              ajar=26.0, name="dr_ste")

    # ---- 南墙：西段实墙 + 东段外窗。外墙从哪儿开始是几何算出来的：
    # 休息室只顶到平面图 x=26.45，再往东就没有邻室了。
    import floor2f_geom as G
    x0, _y0, _x1, _y1 = G.rect("core")
    cx = x0 + W / 2.0
    GL0 = max(-W / 2 + 0.4, (G.AXIS_CX + G.REST_W / 2.0) - cx)   # 外墙起点
    GL1 = W / 2 - 0.15
    _blk(g, M, "S", W, D, -(W / 2 + 0.12), GL0, 0.0, 0.12, 0.0, H,
         "concrete", "s_solid")
    _blk(g, M, "S", W, D, GL1, W / 2 + 0.12, 0.0, 0.12, 0.0, H,
         "concrete", "s_cap")
    _blk(g, M, "S", W, D, GL0, GL1, 0.0, 0.12, H - 0.30, H,
         "concrete2", "s_beam")
    glazing(g, M, -D / 2, GL0, GL1, 0.06, H - 0.30, axis="y", mull=1.5)
    box("s_sill", ((GL1 - GL0) / 2, 0.10, 0.03),
        loc=((GL0 + GL1) / 2, -D / 2 + 0.06, 0.03), material=M["alu_dark"],
        collection=g)

    # ---- 廊子的两个长面
    ply_panels(g, M, D / 2 - 0.03, -3.05, 1.65, 0.0, H - 0.42, axis="y", n=9)
    ply_panels(g, M, D / 2 - 0.03, 3.15, W / 2 - 0.10, 0.0, H - 0.42,
               axis="y", n=5)
    # 南墙只剩西端那不到 3 米是实墙（往东全是外窗），能挂东西的地方就这么多
    notice_board(g, M, (-5.30, -D / 2 + 0.02, 1.68), w=1.35, h=0.95,
                 rot=(0, 0, 180), n=9, seed=13)
    notice_board(g, M, (-4.05, -D / 2 + 0.02, 1.68), w=0.95, h=0.80,
                 rot=(0, 0, 180), n=6, seed=21, key="cork")
    poster(g, M, (-0.75, D / 2 - 0.02, 1.70), w=0.42, h=0.59,
           key="accent2", tilt=1.5)
    for x in (d_fix["at"] + 0.95, d_offe["at"] + 0.95):
        signage(g, M, (x, D / 2 - 0.02, 2.32))
    signage(g, M, (W / 2 - 1.05, D / 2 - 0.02, 2.32))
    wall_clock(g, M, (0.35, D / 2 - 0.02, 2.30), r=0.15)
    fire_alarm(g, M, (5.10, D / 2 - 0.02, 1.40))
    sanitiser(g, M, (-5.20, D / 2 - 0.02, 1.36))
    socket_plate(g, M, (-2.05, D / 2 - 0.02, 0.32))
    skirting(g, M, (-W / 2 + 0.06, D / 2 - 0.02), (W / 2 - 0.06, D / 2 - 0.02))
    skirting(g, M, (-W / 2 + 0.06, -D / 2 + 0.02), (GL0, -D / 2 + 0.02))

    # ---- 地面 / 家具
    import_model("korean_fire_extinguisher_01", loc=(-5.55, D / 2 - 0.26, 0.0),
                 target_size=0.66, collection=g)
    import_model("WetFloorSign_01", loc=(-2.05, -0.28, 0.0), rot=(0, 0, 44),
                 scale=1.0, collection=g)
    import_model("potted_plant_02", loc=(3.45, -0.72, 0.0), scale=1.2,
                 collection=g)
    import_model("metal_trash_can", loc=(1.05, 0.62, 0.0), rot=(0, 0, 16),
                 target_size=1.50, collection=g)
    bins(g, M, (-1.95, 0.80, 0), n=2)
    paper_scatter(g, M, (0.9, -0.35), n=3, r=0.6, seed=9)

    # ---- 天花：横着跑的桥架（ceiling_services 只会竖着跑，用不了）
    tray_x(g, M, -W / 2 + 0.3, W / 2 - 0.3, y=D / 2 - 0.52, z=H - 0.16,
           n_pipe=2, side=1)
    ceiling_kit(g, M, [("smoke", -4.6, 0.0), ("smoke", -0.2, 0.1),
                       ("smoke", 4.4, 0.0), ("sprk", -2.6, -0.35),
                       ("sprk", 2.4, -0.35), ("spk", -1.2, 0.35),
                       ("diff", 3.2, 0.3), ("dome", -5.55, -0.85)], H)

    # ---- 光：只剩最西那一条冷白，其余全灭。远端那点白 + 近端的绿 = 纵深
    ex_w = (-5.35, D / 2 - 0.22, 2.52)
    ex_e = (5.35, D / 2 - 0.22, 2.48)
    leds = []
    # 最近那条**必须灭**：它离镜头只有 1.8 米，一亮左上角就是一条过曝白杠，
    # 整条廊子的绿全被它压掉
    for x, e in ((-5.0, 130), (-2.6, 0), (-0.2, 55), (2.2, 0), (4.0, 0)):
        leds.append(dict(loc=(x, 0.06, H - 0.14), len=2.0, axis="x",
                         e=e, on=e > 0))
    # ---- **南面那整面玻璃外面全黑**（用户令 2026-08-31）。
    #
    # 原本这里透出去是 HDRI 的街景 —— 马路、楼、人行道。
    # 这是**二楼**，看出去却是地面的路，本来就不对。
    # 挡黑之后那面玻璃就是"夜里，外面什么都没有"，
    # 比一堵实墙更压人。
    #
    # 跟着把路灯也拆了：外面都黑了，还摆一盏街灯往里打是矛盾的。
    # 少了那盏灯之后南半边会暗下去 —— 本来就该暗，
    # 这是条内部走廊，不是临街店面。
    build_f2.black_outside(g, M, "core")
    three_light(g, M, gl, leds=leds,
                exits=[dict(loc=ex_w, e=90), dict(loc=ex_e, e=84)])
    # 三个开口各漏一点绿：中央路口那个 2.2 米的敞口在灭点上，是整条廊子
    # 最亮的一块绿，玩家一眼知道"往那边是路口"
    door_glow(gl, "W", W, D, d_hub["at"], d_hub["w"], h=2.40, e=64, wash=95)
    door_glow(gl, "E", W, D, d_ste["at"], d_ste["w"], e=52)
    door_glow(gl, "N", W, D, d_fix["at"], d_fix["w"], e=26,
              color=(0.55, 0.72, 1.0))
    emergency_light(g, M, (-4.20, D / 2 - 0.02, 2.55))

    # 从东头（楼梯厅门口）往中央路口看：12.4 米全在画面里，灭点上是那块
    # 亮着绿的敞口。原来的西头机位把最近那条灯带摆在镜头前 0.8 米，
    # 左上角直接过曝成一条白杠
    cctv((W / 2 - 0.40, -0.45, 2.42), (-W / 2 + 1.0, 0.12, 0.95), focal=15.5)
    return finish("core", [(3.60, 0.05, 0), (0.10, -0.15, 0),
                           (-3.80, 0.10, 0)],
                  hdri_str=0.13, exposure=-0.05)


# ================================================================ ste 东楼梯厅
def f2_ste():
    """东楼梯厅：一跑混凝土梯段贴着落地玻璃，一对消防门通走廊。

    三面都是外墙，所以这是东翼四间里最亮的一间 —— 但亮的是**窗外的橙**，
    屋里的灯带照样是灭的。梯段踏面前缘那条黄是暗光下唯一能读出"这是楼梯"
    的线索，去掉它整块就是一堆灰台阶。
    """
    build_f2.describe("ste")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = build_f2.room_box("ste")
    dr = build_f2.doors_of("ste")
    d_core = _door(dr, "core")

    room_shell(g, M, W, D, H, floor="floor", wall="concrete", ceil_perf=False,
               open_sides=(_OPEN["W"], _OPEN["E"]))
    pierced_wall(g, M, W, D, H, "W", _doors(dr, "W"))
    doorway(g, M, W, D, "W", d_core["at"], d_core["w"], depth=1.40)
    # 双扇消防门，一扇半开 —— 有人刚从这儿上来
    half = (d_core["w"] - 0.08) / 2.0
    door_leaf(g, M, "W", W, D, d_core["at"] - half / 2.0 - 0.01, half,
              ajar=0.0, hinge=-1, key="ply", bar=True, name="fd_a")
    door_leaf(g, M, "W", W, D, d_core["at"] + half / 2.0 + 0.01, half,
              ajar=26.0, hinge=1, key="ply", bar=True, name="fd_b")

    # ---- 东面外墙：整面玻璃，梯段就在它前面剪影
    SILL, HEADB = 0.06, H - 0.32
    # 必须铺满 -D/2..D/2：留边的话玻璃和南北墙之间会露出一条 12 厘米的缝，
    # 缝后面什么都没有 —— 黑屋子里冒出两条天光
    glazing(g, M, W / 2, -D / 2, D / 2, SILL, HEADB, axis="x", mull=1.35)
    box("beam_e", (0.11, D / 2 + 0.12, (H - HEADB) / 2),
        loc=(W / 2 + 0.05, 0, (H + HEADB) / 2), material=M["concrete2"],
        collection=g)
    box("sill_e", (0.10, D / 2 - 0.10, SILL / 2), loc=(W / 2 - 0.06, 0,
                                                      SILL / 2),
        material=M["alu_dark"], collection=g)

    # ---- 梯段：从门口那侧往南爬，靠着玻璃
    TOP = stair_flight(g, M, 0.82, 0.60, steps=9, hw=0.84, rail_u=-1)
    box("landing", (0.84, 0.26, TOP / 2), loc=(0.82, -2.02, TOP / 2),
        material=M["concrete"], collection=g)
    box("landing_n", (0.82, 0.022, 0.006), loc=(0.82, -1.79, TOP + 0.004),
        material=M["accent2"], collection=g)
    # 上一跑的斜底板：楼梯厅最好认的那道对角线，也是"这儿真的通楼上"的唯一证据。
    # 从 (y=-1.9, z=1.85) 拉到 (y=+1.0, z=3.15)，坡 24.1 度、沿坡长 3.18
    box("soffit", (0.86, 1.59, 0.06), loc=(-0.85, -0.45, 2.50),
        rot=(24.1, 0, 0), material=M["concrete2"], collection=g)
    box("soffit_beam", (0.90, 0.10, 0.16), loc=(-0.85, -2.02, 1.78),
        material=M["concrete2"], collection=g)
    box("void", (0.84, 0.62, 0.02), loc=(-0.85, 1.63, H - 0.03),
        material=M["black"], collection=g)

    # ---- 收口 / 道具
    ply_panels(g, M, -D / 2 + 0.03, -W / 2 + 0.15, W / 2 - 0.15, 0.0, 2.35,
               axis="y", n=6)
    signage(g, M, (-0.95, D / 2 - 0.02, 2.30))
    box("floornum", (0.13, 0.008, 0.19), loc=(-1.30, D / 2 - 0.02, 1.95),
        material=M["accent"], collection=g)
    notice_board(g, M, (0.30, D / 2 - 0.02, 1.62), w=0.85, h=0.62,
                 rot=(0, 0, 0), n=4, seed=17)
    import_model("korean_fire_extinguisher_01", loc=(-1.45, -1.85, 0.0),
                 rot=(0, 0, 20), target_size=0.66, collection=g)
    import_model("metal_trash_can", loc=(-1.42, 1.05, 0.0), rot=(0, 0, -30),
                 target_size=0.62, collection=g)
    import_model("WetFloorSign_01", loc=(-0.55, 1.55, 0.0), rot=(0, 0, -34),
                 scale=1.0, collection=g)
    import_model("potted_plant_02", loc=(1.42, 1.85, 0.0), scale=1.0,
                 collection=g)
    fire_alarm(g, M, (-1.30, D / 2 - 0.02, 1.42))
    socket_plate(g, M, (-0.30, D / 2 - 0.02, 0.34), kind="switch")
    skirting(g, M, (-W / 2 + 0.06, D / 2 - 0.02), (W / 2 - 0.20, D / 2 - 0.02))
    wall_pipe(g, M, (-W / 2 + 0.16, -D / 2 + 0.22, 0.10),
              (-W / 2 + 0.16, -D / 2 + 0.22, H - 0.10), r=0.030,
              mat_key="red", clips=3, name="riser_fire")
    ceiling_kit(g, M, [("smoke", -1.15, -1.55), ("sprk", 0.45, -0.85),
                       ("spk", -0.30, 1.55), ("dome", -1.42, 1.90)], H)

    # ---- 光：灯带全灭，靠出口绿 + 窗外路灯
    ex = (-W / 2 + 0.18, d_core["at"] - 1.10, 2.46)
    three_light(g, M, gl,
                leds=[dict(loc=(-0.85, 0.60, H - 0.16), len=2.6, axis="y",
                           e=0, on=False),
                      dict(loc=(0.85, 0.60, H - 0.16), len=2.6, axis="y",
                           e=62)],
                exits=[dict(loc=ex, rot=(0, 0, 90), e=150),
                       dict(loc=(0.35, D / 2 - 0.20, 2.44), e=88)],
                street=dict(loc=(W / 2 + 3.4, -0.3, 3.2), rot=(0, 62, 0),
                            size=(4.0, 5.0), e=140))
    green_face(g, M, ex, "W")
    door_glow(gl, "W", W, D, d_core["at"], d_core["w"], e=60)
    emergency_light(g, M, (-1.05, D / 2 - 0.02, 2.62))

    cctv((-1.46, 1.92, 2.88), (0.88, -1.25, 0.88), focal=16.0)
    # 三面外墙让这间天然是东翼最亮的一间，HDRI 必须往下压到 0.10 ——
    # 0.45 那版渲出来是阴天下午，不是夜里
    return finish("ste", [(-0.95, 0.55, 0), (-0.85, -1.35, 0),
                          (0.82, -0.55, 0.52)],
                  hdri_str=0.10, exposure=-0.05)


# ================================================================ 注册表
ROOMS = {
    "fix": f2_fix,
    "offe": f2_offe,
    "core": f2_core,
    "ste": f2_ste,
}

print("[f2_east] 东翼 4 间已注册：fix / offe / core / ste")
