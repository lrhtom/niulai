# -*- coding: utf-8 -*-
"""
f2_west.py —— 2F **西翼** 4 个点位（offw / mgr / corw / stw）

    D:/blender.exe -b --python art/script/headless.py -- f2 offw mgr corw stw

规范在 art/plan/2F_BUILD_SPEC.md，风格照 art/script/build_cam.py 那 11 间。
这一支的三条硬线：

  1. **几何只从 build_f2 来**。尺寸走 `room_box(rid)`，门位走 `doors_of(rid)`，
     一个数都不自己拍 —— 平面图、监控地图、建模三处必须是同一份数据。
  2. **西翼 = 冷白 LED 为主，灯带全开**（规范第 1 节的分区配光）。整层左右
     接近镜像，玩家只能靠光色分辨自己在哪一半：东翼应急绿、中轴路灯橙、
     西翼就必须一眼是冷白。所以这四间的 leds 全部 `on=True`，绿只留出口牌
     那一点，橙只从窗外和东头的中轴口渗进来。
  3. **道具优先用 art/lib/model/ 里的 CC0 模型**，box/cyl 只用来搭建筑本体
     （楼梯、隔断、灯槽）和模型库里没有的东西（工位挡板、灭掉的屏幕）。
"""

import importlib
import math
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403

# build_cam 模块级只打印一行 + 把 _kit.DIRTY 设成 1.0，import 是安全的。
import build_cam            # noqa: E402
from build_cam import cctv, three_light, finish   # noqa: F401,E402


def _f2():
    """**延迟** import build_f2。

    build_f2 在模块级 import 本文件（注册表那段循环），本文件要是也在模块级
    import build_f2 就会撞上半初始化的模块；放到函数里取，两边谁先被 import
    都不会炸。
    """
    import build_f2
    return build_f2


# ================================================================ 墙面工具
#
# 约定：**u 沿墙、n 往屋里、z 竖直**。`at` 就是 doors_of() 给的沿墙偏移。
# N 墙 (+Y) 和 S 墙 (-Y) 的 u 是 +X；E 墙 (+X) 和 W 墙 (-X) 的 u 是 +Y。
_WROT = {"N": 0.0, "S": 180.0, "E": -90.0, "W": 90.0}


def _wp(wall, W, D, at=0.0, u=0.0, n=0.0, z=0.0):
    """墙面局部坐标 -> 房间坐标。"""
    if wall == "N":
        return (at + u, D / 2.0 - n, z)
    if wall == "S":
        return (at + u, -D / 2.0 + n, z)
    if wall == "E":
        return (W / 2.0 - n, at + u, z)
    return (-W / 2.0 + n, at + u, z)                 # "W"


def _wbox(name, g, M, wall, W, D, size, at=0.0, u=0.0, n=0.0, z=0.0,
          key="alu", bevel=0.0):
    """贴在墙上的方块。size 按「N 墙视角」给 (沿墙, 厚, 高)，
    绕 Z 转一下就自动适配另外三面墙。"""
    return box(name, size, loc=_wp(wall, W, D, at, u, n, z),
               rot=(0, 0, _WROT[wall]), material=M[key], collection=g,
               bevel=bevel)


def door_on(g, M, d, W, D, h=2.10, glazed=True, push_bar=False,
            leaf_key="white", reveal=0.075, name=None):
    """按 doors_of() 给的那条记录，把门摆到该在的位置上。

    **没有直接用 _kit.door_set**：它内部的竖梃 / 把手 / 门禁位置是写死沿 X 偏移的，
    只有 Y 法线的墙对得上；东西墙用它门框会散到墙外面去（B1 走廊那几扇就是这么
    歪的）。这里换成 u/n 坐标，四面墙一视同仁。
    """
    wall, at, w = d["wall"], d["at"], d["w"]
    nm = name or ("dr_" + d["other"])
    rz = _WROT[wall]
    two = w > 1.15                                    # 净宽超过 1.15 就是双扇

    def wb(sub, size, u=0.0, n=0.0, z=0.0, key="alu", bevel=0.0):
        return _wbox(nm + sub, g, M, wall, W, D, size, at=at, u=u, n=n, z=z,
                     key=key, bevel=bevel)

    wb("_head", (w / 2 + reveal, 0.055, 0.05), z=h + 0.05, n=0.055)
    for sx in (-1, 1):
        wb("_jamb%d" % sx, (0.05, 0.055, h / 2 + 0.05),
           u=sx * (w / 2 + reveal - 0.05), z=h / 2, n=0.055)

    us = (-w / 4.0, w / 4.0) if two else (0.0,)
    lw = (w / 4.0 - 0.010) if two else (w / 2.0 - 0.010)
    for i, u0 in enumerate(us):
        wb("_leaf%d" % i, (lw, 0.022, h / 2 - 0.012), u=u0, z=h / 2, n=0.078,
           key=leaf_key)
        wb("_kick%d" % i, (lw - 0.02, 0.026, 0.09), u=u0, z=0.17, n=0.098,
           key="alu_dark")
        if glazed:                                    # 竖长观察窗
            wb("_vis%d" % i, (0.085, 0.030, 0.40), u=u0, z=1.46, n=0.078,
               key="alu_dark")
            wb("_visg%d" % i, (0.068, 0.034, 0.383), u=u0, z=1.46, n=0.078,
               key="glass_dark")

    if push_bar:
        # 消防门的横推杆。cyl 的轴是 +Z：杆沿 u 走，托架沿 n 走，
        # N/S 墙的 u 是 X、n 是 Y，E/W 墙正好反过来
        rot_bar = (0, 90, 0) if wall in ("N", "S") else (90, 0, 0)
        rot_brk = (90, 0, 0) if wall in ("N", "S") else (0, 90, 0)
        cyl(nm + "_bar", r=0.019, h=w - 0.14,
            loc=_wp(wall, W, D, at, 0.0, 0.115, 1.03), rot=rot_bar,
            material=M["alu"], collection=g, verts=12)
        for sx in (-1, 1):
            cyl(nm + "_barb%d" % sx, r=0.014, h=0.09,
                loc=_wp(wall, W, D, at, sx * (w / 2 - 0.14), 0.100, 1.03),
                rot=rot_brk, material=M["alu"], collection=g, verts=8)
    else:
        cyl(nm + "_handle", r=0.013, h=0.24,
            loc=_wp(wall, W, D, at, (w / 2 - 0.13) * (1 if two else -1),
                    0.115, 1.05),
            rot=(0, 0, rz), material=M["steel"], collection=g, verts=10)

    # 门禁读卡器 + 门牌：一眼认出这是「上了班的楼」，不是废楼
    wb("_reader", (0.032, 0.016, 0.050), u=w / 2 + reveal + 0.11, z=1.16,
       n=0.055, key="accent")
    wb("_plate", (0.115, 0.008, 0.042), u=w / 2 + reveal + 0.11, z=1.92,
       n=0.048, key="accent")
    return nm


def wall_kit(g, M, wall, W, D, at, items):
    """一次挂一串墙面小件（插座 / 报警器 / 洗手液 / 应急灯 …）。
    items = [(函数, 沿墙偏移, 高度)]，函数签名跟 _kit 那批壁挂件一致。"""
    for fn, u, z in items:
        fn(g, M, _wp(wall, W, D, at, u, 0.02, z), rot=(0, 0, _WROT[wall]))


def ceiling_kit(g, M, H, spots, cams=(), speakers=()):
    """天花板上的那一套：烟感 / 喷淋 / 送风口 / 广播 / 半球监控。
    夜里天花板是一整片黑，这几颗红针尖是最有性价比的恐怖细节。"""
    for i, (x, y) in enumerate(spots.get("smoke", ())):
        smoke_detector(g, M, (x, y, H), name="smk%d" % i)
    for i, (x, y) in enumerate(spots.get("sprk", ())):
        sprinkler(g, M, (x, y, H), name="spk%d" % i)
    for i, (x, y) in enumerate(spots.get("diff", ())):
        ac_diffuser(g, M, (x, y, H), size=(0.36, 0.36), name="dif%d" % i)
    for i, (x, y) in enumerate(speakers):
        ceiling_speaker(g, M, (x, y, H), name="csp%d" % i)
    for i, (x, y) in enumerate(cams):
        dome_cam(g, M, (x, y, H), name="dom%d" % i)


def _skirt_box(g, M, W, D, key="alu_dark", inset=0.005):
    """沿四面墙走一圈踢脚线。墙和地之间那条线是「这是个真房间」最便宜的信号。"""
    hw, hd = W / 2 - inset, D / 2 - inset
    for i, (p0, p1) in enumerate((((-hw, hd), (hw, hd)), ((-hw, -hd), (hw, -hd)),
                                  ((-hw, -hd), (-hw, hd)), ((hw, -hd), (hw, hd)))):
        skirting(g, M, p0, p1, mat_key=key, name="skirt%d" % i)


# ================================================================ offw
def f2_offw():
    """集团员工办公室·西：大开间工位阵列，屏幕全灭，冷白灯带全开。

    这屋要卖的是「一整排该有人的位置，一个人都没有」—— 所以工位排得整齐、
    椅子有的推出来有的没有，屏幕一块都不亮，而灯却全开着。
    """
    F2 = _f2()
    F2.describe("offw")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = F2.room_box("offw")
    DR = {d["other"]: d for d in F2.doors_of("offw")}

    # 北面是外墙 -> 开成落地玻璃，路灯橙从这儿进来
    room_shell(g, M, W, D, H, floor="floor_rubber", wall="white",
               ceil_perf=True, open_sides=("back",))
    glazing(g, M, D / 2 - 0.06, -W / 2, W / 2, 0.0, H - 0.34, axis="y",
            mull=1.60)
    box("glz_head", (W / 2 + 0.12, 0.06, 0.17), loc=(0, D / 2 + 0.06, H - 0.17),
        material=M["concrete"], collection=g)
    ply_panels(g, M, -W / 2 + 0.05, -3.2, 3.2, 0.0, H - 0.55, axis="x", n=9)
    _skirt_box(g, M, W, D)

    door_on(g, M, DR["corw"], W, D, h=2.15, glazed=True)
    door_on(g, M, DR["mgr"], W, D, h=2.10, glazed=True)

    # ---- 工位阵列。两排朝北（朝窗），每排 3 组
    XS = (-4.30, -2.20, -0.10)
    for r, ry in enumerate((1.95, -0.55)):
        # 排后面的毛毡挡板 —— 开间办公室的形状全靠它
        box("scr%d" % r, (3.20, 0.026, 0.225), loc=(-2.20, ry + 0.47, 0.955),
            material=M["felt"], collection=g)
        box("scr%d_cap" % r, (3.20, 0.036, 0.016), loc=(-2.20, ry + 0.47, 1.19),
            material=M["alu"], collection=g)
        for c, x in enumerate(XS):
            import_model("metal_office_desk", loc=(x, ry, 0), rot=(0, 0, 180),
                         scale=0.92, collection=g, name="desk%d%d" % (r, c))
            # 灭掉的屏幕 + 键盘。**一块都不亮** —— 这是这屋的题眼
            box("mon%d%d" % (r, c), (0.28, 0.022, 0.185),
                loc=(x + 0.06, ry + 0.30, 1.05), rot=(0, 0, 6 - 4 * c),
                material=M["black"], collection=g, bevel=0.006)
            box("mon%d%d_st" % (r, c), (0.075, 0.085, 0.055),
                loc=(x + 0.06, ry + 0.28, 0.885), material=M["alu_dark"],
                collection=g)
            box("kbd%d%d" % (r, c), (0.21, 0.075, 0.010),
                loc=(x + 0.04, ry - 0.02, 0.735), rot=(0, 0, -3 + 5 * c),
                material=M["plastic_d"], collection=g)
            # 椅子。第 2 排最右那把故意推出去、转过来 —— 有人刚走开
            ang = (14, -8, 26, -32, 10, 62)[r * 3 + c]
            dy = (0.0, 0.0, 0.0, 0.0, 0.0, 0.28)[r * 3 + c]
            import_model("SchoolChair_01", loc=(x + 0.10, ry - 0.86 - dy, 0),
                         rot=(0, 0, 180 + ang), target_size=0.98, collection=g,
                         name="chair%d%d" % (r, c))

    # 桌上的零碎：库里现成的模型，比自己搭的方块可信得多
    import_model("classic_laptop", loc=(-4.20, 1.72, 0.735), rot=(0, 0, 196),
                 target_size=0.40, collection=g)
    import_model("classic_laptop", loc=(-2.05, -0.78, 0.735), rot=(0, 0, 158),
                 target_size=0.40, collection=g)
    import_model("office_notepads", loc=(-0.30, -0.72, 0.737), rot=(0, 0, 12),
                 target_size=0.42, collection=g)
    import_model("stationery_supplies", loc=(-2.55, 1.70, 0.737), rot=(0, 0, -24),
                 target_size=0.26, collection=g)
    import_model("binder_notebook", loc=(0.25, 1.74, 0.737), rot=(0, 0, 34),
                 target_size=0.36, collection=g)
    import_model("clipboard", loc=(-3.75, -0.80, 0.737), rot=(0, 0, -52),
                 target_size=0.30, collection=g)

    # ---- 东半边：文件柜、打印区、绿植。门在这边，留出通行宽度
    import_model("drawer_cabinet", loc=(W / 2 - 0.30, 2.45, 0), rot=(0, 0, 90),
                 target_size=1.80, collection=g, name="cab_a")
    import_model("drawer_cabinet", loc=(W / 2 - 0.30, 1.20, 0), rot=(0, 0, 90),
                 target_size=1.80, collection=g, name="cab_b")
    # 书架挪到两排工位中间那段西墙上 —— 原来放西南角，正好压在机位上
    import_model("Shelf_01", loc=(-W / 2 + 0.22, 1.10, 0), rot=(0, 0, 90),
                 target_size=2.05, collection=g)
    # 打印机（库里没有，这个只能自己搭）
    box("prn_body", (0.34, 0.28, 0.24), loc=(3.55, -2.85, 0.24),
        material=M["plastic"], collection=g, bevel=0.02)
    box("prn_top", (0.34, 0.28, 0.03), loc=(3.55, -2.85, 0.50),
        material=M["plastic_d"], collection=g, bevel=0.01)
    box("prn_tray", (0.30, 0.10, 0.012), loc=(3.55, -2.53, 0.44),
        rot=(9, 0, 0), material=M["paper"], collection=g)
    box("prn_stand", (0.36, 0.30, 0.30), loc=(3.55, -2.85, 0.30),
        material=M["alu_dark"], collection=g)
    paper_scatter(g, M, (3.10, -2.20), n=3, r=0.45, seed=11)

    bins(g, M, (2.35, -3.05, 0), n=3)
    import_model("potted_plant_01", loc=(4.95, -2.60, 0), scale=1.15,
                 collection=g)
    import_model("potted_plant_02", loc=(-5.10, 2.85, 0), scale=1.10,
                 collection=g)
    import_model("WetFloorSign_01", loc=(1.55, -2.35, 0), rot=(0, 0, 34),
                 target_size=0.62, collection=g)
    import_model("wall_clock", loc=(W / 2 - 0.10, 1.65, 2.32), rot=(0, 0, -90),
                 target_size=0.32, collection=g)
    import_model("security_camera_01", loc=(W / 2 - 0.16, -3.05, 2.72),
                 rot=(0, 0, -132), target_size=0.40, collection=g)
    whiteboard(g, M, (-W / 2 + 0.14, -1.90, 1.68), w=1.8, h=1.10,
               rot=(0, 0, 90))

    # ---- 墙面 / 天花的细节层
    wall_kit(g, M, "S", W, D, 0.0, [
        (socket_plate, -4.60, 0.30), (socket_plate, -1.20, 0.30),
        (fire_alarm, -3.20, 1.35), (sanitiser, 3.05, 1.30)])
    wall_kit(g, M, "W", W, D, 0.0, [
        (socket_plate, 2.10, 0.30), (socket_plate, -1.60, 0.30)])
    notice_board(g, M, (-1.05, -D / 2 + 0.10, 1.62), w=1.35, h=0.95,
                 rot=(0, 0, 180), n=8, seed=17)
    poster(g, M, (4.10, -D / 2 + 0.10, 1.55), rot=(0, 0, 180), key="accent")
    poster(g, M, (W / 2 - 0.10, -1.15, 1.72), rot=(0, 0, -90), key="accent2",
           name="pst_e")
    ceiling_services(g, M, -3.0, 3.0, x=4.70, z=H - 0.20, n_pipe=3, side=1)
    ceiling_kit(g, M, H,
                dict(smoke=[(-3.4, 2.6), (2.4, -1.4)],
                     sprk=[(-4.6, 0.7), (-1.2, 0.7), (2.6, 0.7), (4.6, -2.4)],
                     diff=[(-3.0, -2.4), (1.4, 2.6)]),
                cams=[(4.2, -2.6)], speakers=[(0.4, -1.2)])

    # ---- 光：西翼 = 冷白 LED **全开**（规范第 1 节，这条不许省）
    three_light(
        g, M, gl,
        leds=[dict(loc=(-0.4, 2.55, H - 0.18), len=9.4, axis="x", e=250),
              dict(loc=(-0.4, 0.55, H - 0.18), len=9.4, axis="x", e=230),
              dict(loc=(-0.4, -1.75, H - 0.18), len=9.4, axis="x", e=250)],
        exits=[dict(loc=(4.20, D / 2 - 0.22, 2.66), e=26)],
        street=dict(loc=(0.6, D / 2 + 4.2, 3.1), rot=(-64, 0, 0),
                    size=(9.0, 5.0), e=560))

    # 机位压到灯带下面 0.2 m —— 跟灯带平齐的话只看得见灯具的黑壳，
    # 发光的那一面在底下，读不出「灯全开着」
    cctv((-W / 2 + 0.45, -D / 2 + 0.35, 2.80), (1.9, 1.5, 0.92), focal=15.0)
    return finish("offw", [(3.40, 1.80, 0), (2.60, -2.30, 0),
                           (-1.60, -2.50, 0), (4.90, -0.40, 0)],
                  hdri_str=0.26)


# ================================================================ mgr
def f2_mgr():
    """经理办公室：大桌、书柜、**朝走廊的玻璃隔断**。

    机位放在东北角朝西南打 —— 这样一整面玻璃隔断和隔断外那截走廊都在画里。
    「玻璃后面的走廊」是这屋唯一的看点：门关着也挡不住外面走过去的东西。
    """
    F2 = _f2()
    F2.describe("mgr")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = F2.room_box("mgr")
    DR = {d["other"]: d for d in F2.doors_of("mgr")}

    # 南面整面是玻璃隔断、北面西半截是外墙 -> 两面都得自己搭
    room_shell(g, M, W, D, H, floor="floor_wood", wall="white",
               ceil_perf=False, open_sides=("back", "front"))

    # ---- 北墙：西半截外窗（路灯橙），东半截贴着前台，是实墙
    NX = 0.05                                   # 外墙/内墙的分界（平面图上前台的边）
    glazing(g, M, D / 2 - 0.06, -W / 2, NX, 0.0, H - 0.34, axis="y", mull=1.55)
    box("n_head", ((NX + W / 2) / 2, 0.06, 0.17),
        loc=((NX - W / 2) / 2, D / 2 + 0.06, H - 0.17), material=M["concrete"],
        collection=g)
    box("n_solid", ((W / 2 - NX) / 2, 0.06, H / 2),
        loc=((W / 2 + NX) / 2, D / 2 + 0.06, H / 2), material=M["white"],
        collection=g)

    # ---- 南墙：玻璃隔断 + 门。门位照 doors_of 来，两侧各一块通高玻璃
    dw = DR["corw"]["w"]
    for i, (a, b) in enumerate(((-W / 2, -dw / 2 - 0.06), (dw / 2 + 0.06, W / 2))):
        glazing(g, M, -D / 2 + 0.06, a, b, 0.0, H - 0.34, axis="y", mull=1.30,
                dark=True)
    box("s_head", (W / 2 + 0.12, 0.06, 0.17),
        loc=(0, -D / 2 - 0.06, H - 0.17), material=M["concrete"], collection=g)
    door_on(g, M, DR["corw"], W, D, h=2.10, glazed=True)
    door_on(g, M, DR["offw"], W, D, h=2.10, glazed=True)
    _skirt_box(g, M, W, D)

    # ---- 隔断外那截走廊（进深就是 corw 的 2.4 m）。
    # 没有它的话玻璃后面是一片 HDRI 的天，整面隔断就废了。
    by0, by1 = -D / 2 - 2.40, -D / 2
    box("cor_floor", (W / 2 + 0.3, 1.20, 0.06), loc=(0, (by0 + by1) / 2, -0.03),
        material=M["floor_rubber"], collection=g)
    box("cor_ceil", (W / 2 + 0.3, 1.20, 0.06), loc=(0, (by0 + by1) / 2, 2.83),
        material=M["perf"], collection=g)
    box("cor_back", (W / 2 + 0.3, 0.06, 1.45), loc=(0, by0, 1.45),
        material=M["concrete"], collection=g)
    for sx in (-1, 1):
        box("cor_side%d" % sx, (0.06, 1.20, 1.45),
            loc=(sx * (W / 2 + 0.24), (by0 + by1) / 2, 1.45),
            material=M["concrete"], collection=g)
    # 走廊那头也是冷白（西翼），不能是绿的 —— 光色就是玩家的方向感
    area("cor_led", (0.2, by0 + 1.15, 2.66), size=(2.2, 0.10), energy=110,
         color=P["led"], collection=gl)

    # ---- 家具：一张大桌 + 老板椅 + 两把客椅 + 书柜 + 文件柜
    import_model("metal_office_desk", loc=(0.05, 1.30, 0), rot=(0, 0, 0),
                 scale=1.05, collection=g, name="mgr_desk")
    TOP = 0.788 * 1.05                         # 桌面高，桌上的东西都摞在这上面
    import_model("modern_arm_chair_01", loc=(0.05, 2.40, 0), rot=(0, 0, 186),
                 target_size=1.00, collection=g)
    # 谈话角：地毯 + 两把客椅，把桌子和隔断之间那片空地占住
    box("rug", (0.98, 0.74, 0.005), loc=(0.05, -0.55, 0.005),
        material=M["felt"], collection=g)
    import_model("dining_chair_02", loc=(-0.72, -0.10, 0), rot=(0, 0, 16),
                 target_size=0.98, collection=g, name="guest_a")
    import_model("dining_chair_02", loc=(0.86, -0.20, 0), rot=(0, 0, -26),
                 target_size=0.98, collection=g, name="guest_b")
    # 书柜 / 文件柜全靠西墙。**别靠东墙** —— 机位就在东北角，
    # 一个 2 米高的白书柜摆在东墙上会整个糊在镜头前（第一版就是这样）
    import_model("Shelf_01", loc=(-W / 2 + 0.16, -1.55, 0), rot=(0, 0, 90),
                 target_size=2.05, collection=g)
    import_model("book_encyclopedia_set_01", loc=(-W / 2 + 0.20, -1.55, 1.28),
                 rot=(0, 0, 90), target_size=0.52, collection=g)
    import_model("book_encyclopedia_set_01", loc=(-W / 2 + 0.20, -1.42, 0.82),
                 rot=(0, 0, 90), target_size=0.48, collection=g,
                 name="books_b")
    import_model("drawer_cabinet", loc=(-W / 2 + 0.30, -2.85, 0), rot=(0, 0, 90),
                 target_size=1.78, collection=g)

    # 桌上：合着的笔记本电脑（屏幕灭的）+ 台灯（**唯一的暖光**，道具自带）
    import_model("classic_laptop", loc=(0.42, 1.10, TOP), rot=(0, 0, 172),
                 target_size=0.42, collection=g)
    import_model("desk_lamp_arm_01", loc=(-0.72, 1.62, TOP), rot=(0, 0, -128),
                 target_size=0.55, collection=g)
    import_model("office_notepads", loc=(-0.25, 0.98, TOP + 0.002),
                 rot=(0, 0, 8), target_size=0.40, collection=g)
    import_model("binder_notebook", loc=(0.70, 1.62, TOP + 0.002),
                 rot=(0, 0, -26), target_size=0.36, collection=g)
    point("lamp_warm", (-0.55, 1.30, 1.12), energy=18,
          color=(1.00, 0.72, 0.42), radius=0.10, collection=gl)

    import_model("potted_plant_01", loc=(W / 2 - 0.45, -2.55, 0), scale=1.10,
                 collection=g)
    import_model("wall_clock", loc=(W / 2 - 0.10, -0.55, 2.20), rot=(0, 0, -90),
                 target_size=0.30, collection=g)
    import_model("korean_fire_extinguisher_01", loc=(W / 2 - 0.28, -2.95, 0),
                 rot=(0, 0, -22), target_size=0.66, collection=g)

    # ---- 墙面细节
    wall_kit(g, M, "W", W, D, 0.0, [
        (socket_plate, 2.05, 0.30), (socket_plate, -2.20, 0.30),
        (emergency_light, 1.35, 2.50)])
    wall_kit(g, M, "E", W, D, 0.0, [(socket_plate, 2.40, 0.30)])
    notice_board(g, M, (-W / 2 + 0.10, 1.05, 1.68), w=0.95, h=0.75,
                 rot=(0, 0, 90), n=5, seed=23)
    ceiling_kit(g, M, H,
                dict(smoke=[(-1.35, 1.95)], sprk=[(-0.9, 0.4), (0.9, -1.8)],
                     diff=[(1.15, 0.35)]),
                cams=[(-1.05, -0.75)])

    # ---- 光：冷白灯带全开；绿只有隔断上那块出口牌；橙从北窗进
    three_light(
        g, M, gl,
        leds=[dict(loc=(0.0, 1.90, H - 0.18), len=3.4, axis="x", e=190),
              dict(loc=(0.0, -1.30, H - 0.18), len=3.4, axis="x", e=175)],
        # 出口牌往屋里挪 0.85 m：贴着隔断挂的话那摊绿全落在走廊那头，
        # 西翼的走廊就变成绿的了 —— 光色是玩家唯一的方向感，不能串
        exits=[dict(loc=(-1.30, -D / 2 + 0.85, 2.62), e=22)],
        street=dict(loc=(-1.2, D / 2 + 3.6, 3.0), rot=(-62, 0, 0),
                    size=(4.0, 4.0), e=340))

    cctv((W / 2 - 0.42, D / 2 - 0.52, 2.90), (-0.55, -2.30, 1.05), focal=15.0)
    return finish("mgr", [(-1.20, -1.50, 0), (0.90, -2.10, 0),
                          (1.50, 0.55, 0)], hdri_str=0.30)


# ================================================================ corw
def f2_corw():
    """走廊·西：长廊 + 公告栏，冷白灯带一路全开。

    东头是通中轴的敞口，那边是**路灯橙**；这条廊自己是冷白。一条走廊里同时
    看得见两种光色，玩家才知道「往东走会离开西翼」。
    """
    F2 = _f2()
    F2.describe("corw")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = F2.room_box("corw")
    DR = {d["other"]: d for d in F2.doors_of("corw")}

    # 东头是 2.2 m 敞口（floor2f_geom 里写明「不是门」）-> 右面墙整面开掉
    room_shell(g, M, W, D, H, floor="floor_rubber", wall="concrete",
               ceil_perf=True, open_sides=("right",))
    _skirt_box(g, M, W, D)

    # 敞口的过梁 + 两侧窄垛
    ow = DR["hub"]["w"]
    box("hub_head", (0.13, D / 2 + 0.12, (H - 2.35) / 2),
        loc=(W / 2 + 0.06, 0, (H + 2.35) / 2), material=M["concrete"],
        collection=g)
    for sy in (-1, 1):
        box("hub_pier%d" % sy, (0.13, (D - ow) / 4, 1.175),
            loc=(W / 2 + 0.06, sy * (D + ow) / 4, 1.175),
            material=M["concrete"], collection=g)

    # 敞口外面那截中轴（hub）。**只做一小片**，够挡住 HDRI、够放一盏橙灯就行
    hx0, hx1 = W / 2, W / 2 + 3.40
    box("hub_floor", (1.70, 1.55, 0.06), loc=((hx0 + hx1) / 2, 0.35, -0.03),
        material=M["floor_tile"], collection=g)
    box("hub_ceil", (1.70, 1.55, 0.06), loc=((hx0 + hx1) / 2, 0.35, H + 0.03),
        material=M["perf"], collection=g)
    box("hub_back", (0.08, 1.55, H / 2), loc=(hx1, 0.35, H / 2),
        material=M["concrete2"], collection=g)
    box("hub_side", (1.70, 0.08, H / 2), loc=((hx0 + hx1) / 2, -1.20, H / 2),
        material=M["concrete2"], collection=g)
    ply_panels(g, M, hx1 - 0.10, -1.05, 1.70, 0.0, 2.35, axis="x", n=5)
    # 中轴的路灯橙。走廊尽头那团暖光就是玩家的方向标
    area("hub_glow", ((hx0 + hx1) / 2 + 0.4, 0.45, H - 0.16), size=(1.5, 1.7),
         energy=95, color=P["street"], collection=gl)

    # ---- 四扇门：北墙通 offw / 通 mgr，西头通 stw（消防门，双扇带推杆），
    # 东头通 hub（用户令 2026-09-02 补：原来这个 2.2 米敞口是空的，
    # 从走廊往东看就是"门套里嵌着一面墙"）。
    # h=2.25：door_on 的门头占 h..h+0.10，正好顶到上面那道 2.35 的过梁。
    door_on(g, M, DR["hub"], W, D, h=2.25, glazed=True)
    door_on(g, M, DR["offw"], W, D, h=2.15, glazed=True)
    door_on(g, M, DR["mgr"], W, D, h=2.10, glazed=True)
    door_on(g, M, DR["stw"], W, D, h=2.15, glazed=True, push_bar=True,
            leaf_key="alu_dark")

    # 经理室那一段的「借光」玻璃：从走廊看得见隔断，是这条廊的辨识点
    mat_ = DR["mgr"]["at"]
    for sx in (-1, 1):
        a = mat_ + sx * (DR["mgr"]["w"] / 2 + 0.10)
        b = a + sx * 1.05
        box("mgrglz%d" % sx, (abs(b - a) / 2, 0.020, 0.70),
            loc=((a + b) / 2, D / 2 - 0.05, 1.62), material=M["glass_dark"],
            collection=g)
        box("mgrfr%d" % sx, (abs(b - a) / 2 + 0.03, 0.026, 0.735),
            loc=((a + b) / 2, D / 2 - 0.035, 1.62), material=M["alu"],
            collection=g)

    # ---- 南墙：公告栏 + 海报 + 服务柜。走廊只有 2.4 m 深，凸出来的东西要克制
    notice_board(g, M, (-3.35, -D / 2 + 0.10, 1.58), w=1.55, h=1.00,
                 rot=(0, 0, 180), n=10, seed=29)
    notice_board(g, M, (1.35, -D / 2 + 0.10, 1.58), w=1.10, h=0.80,
                 rot=(0, 0, 180), n=6, seed=31, key="cork")
    for i, (x, k) in enumerate(((-1.30, "accent"), (-0.55, "paper"),
                                (3.20, "accent2"), (3.95, "paper"))):
        poster(g, M, (x, -D / 2 + 0.10, 1.62), rot=(0, 0, 180), key=k,
               tilt=(-3, 2, -2, 4)[i], name="pst%d" % i)
    wall_kit(g, M, "S", W, D, 0.0, [
        (socket_plate, -4.70, 0.30), (socket_plate, 0.90, 0.30),
        (fire_alarm, -2.05, 1.35), (sanitiser, 5.05, 1.30),
        (emergency_light, -4.30, 2.42), (wall_vent, 2.20, 2.30)])
    wall_kit(g, M, "N", W, D, 0.0, [(socket_plate, -0.20, 0.30)])

    import_model("utility_box_01", loc=(0.35, -D / 2 + 0.28, 0), rot=(0, 0, 180),
                 target_size=1.12, collection=g)
    import_model("korean_fire_extinguisher_01", loc=(-0.75, -D / 2 + 0.24, 0),
                 rot=(0, 0, 168), target_size=0.66, collection=g)
    import_model("potted_plant_02", loc=(4.85, D / 2 - 0.42, 0), scale=1.05,
                 collection=g)
    import_model("WetFloorSign_01", loc=(-2.05, -0.15, 0), rot=(0, 0, 52),
                 target_size=0.62, collection=g)
    import_model("power_box_01", loc=(0.40, D / 2 - 0.20, 1.60),
                 rot=(0, 0, 180), target_size=0.50, collection=g)
    import_model("security_camera_02", loc=(5.55, D / 2 - 0.14, 2.55),
                 rot=(0, 0, 208), target_size=0.36, collection=g)
    bins(g, M, (2.05, -D / 2 + 0.30, 0), n=2)
    paper_scatter(g, M, (-1.60, -0.55), n=3, r=0.5, seed=41)

    # 明装管线沿南墙高处走 —— 走廊压到 2.8 m，管子必须贴墙，不然会怼镜头
    wall_pipe(g, M, (-5.85, -D / 2 + 0.12, H - 0.22),
              (5.90, -D / 2 + 0.12, H - 0.22), r=0.028, clips=7)
    ceiling_kit(g, M, H,
                dict(smoke=[(-4.2, 0.0), (0.6, 0.0), (5.0, 0.0)],
                     sprk=[(-5.0, -0.3), (-2.4, -0.3), (0.4, -0.3),
                           (3.2, -0.3), (5.4, -0.3)],
                     diff=[(-3.3, 0.45), (2.6, 0.45)]),
                cams=[(4.6, -0.55)], speakers=[(-1.4, 0.4)])

    # ---- **南面外墙以外全黑**（用户令 2026-08-31）。
    # 西廊现在没开外窗，所以这一句看不出区别 —— 但它是**保险**：
    # 以后谁在这面墙上开个窗、或者把墙改薄了漏出 HDRI，不用回头再想起这件事。
    # exterior_spans() 是现算的，改尺寸也跟得上。
    _f2().black_outside(g, M, "corw")

    # ---- 光：冷白灯带**一盏不灭**（西翼），东头透进中轴的橙
    three_light(
        g, M, gl,
        leds=[dict(loc=(x, 0.0, H - 0.10), len=2.2, axis="x", e=e)
              for x, e in ((-4.20, 180), (-1.55, 165), (1.10, 175),
                           (3.75, 160))],
        # 出口牌的绿面朝 -Y（_kit.exit_sign 的朝向是写死的），所以摆在北墙上，
        # 机位贴南墙看过去正好看得见那一片绿
        exits=[dict(loc=(-2.60, D / 2 - 0.10, 2.44), e=24),
               dict(loc=(5.05, D / 2 - 0.10, 2.44), e=22)])

    cctv((-W / 2 + 0.63, -0.52, 2.30), (5.40, 0.30, 0.95), focal=15.0)
    return finish("corw", [(-3.00, 0.05, 0), (0.20, -0.10, 0),
                           (3.20, 0.10, 0), (5.30, 0.00, 0)], hdri_str=0.16)


# ================================================================ stw
def f2_stw():
    """西楼梯厅：梯段 + 消防门 + 应急灯。

    梯段贴着西面那道竖窗爬 —— 路灯橙从背后打过来，踏面一级一级切出剪影，
    这是四间里唯一有「高度」的构图。上跑的斜板压在头顶，让人知道楼还有上面。
    """
    F2 = _f2()
    F2.describe("stw")
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = F2.room_box("stw")
    DR = {d["other"]: d for d in F2.doors_of("stw")}

    # 西面是外墙 -> 开一条通高竖窗
    room_shell(g, M, W, D, H, floor="floor", wall="concrete", ceil_perf=False,
               open_sides=("left",))
    GZ0, GZ1, GY = 0.70, 2.45, 1.55
    glazing(g, M, -W / 2 + 0.06, -GY, GY, GZ0, GZ1, axis="x", mull=1.45)
    for z0, z1 in ((0.0, GZ0), (GZ1, H)):
        box("wfill%d" % int(z0 * 100), (0.06, D / 2 + 0.12, (z1 - z0) / 2),
            loc=(-W / 2 - 0.06, 0, (z0 + z1) / 2), material=M["concrete"],
            collection=g)
    for sy in (-1, 1):
        box("wend%d" % sy, (0.06, (D / 2 - GY) / 2 + 0.06,
                            (GZ1 - GZ0) / 2),
            loc=(-W / 2 - 0.06, sy * (D / 2 + GY) / 2, (GZ0 + GZ1) / 2),
            material=M["concrete"], collection=g)
    _skirt_box(g, M, W, D)

    door_on(g, M, DR["corw"], W, D, h=2.15, glazed=True, push_bar=True,
            leaf_key="alu_dark")

    # ---- 梯段。**朝 -Y 爬**，半平台落在南头
    RISE, RUN, N_ST = 0.175, 0.29, 9
    SX, SHW = -0.95, 0.75                       # 梯段中心 x / 半宽
    Y0 = 1.75
    for i in range(N_ST):
        box("st%d" % i, (SHW, RUN / 2, (i + 1) * RISE / 2),
            loc=(SX, Y0 - i * RUN, (i + 1) * RISE / 2),
            material=M["concrete"], collection=g)
    TOP = N_ST * RISE                           # 半平台标高 1.575
    YT = Y0 - (N_ST - 1) * RUN - RUN / 2        # 末级踏面的南边缘
    box("landing", (W / 2 - 0.08, (YT + D / 2) / 2, 0.09),
        loc=(0, (YT - D / 2) / 2, TOP - 0.09), material=M["concrete"],
        collection=g)
    box("land_beam", (W / 2 - 0.08, 0.07, 0.11), loc=(0, YT, TOP - 0.20),
        material=M["concrete"], collection=g)
    cyl("land_col", r=0.075, h=TOP - 0.18, loc=(1.56, YT + 0.10, (TOP - 0.18) / 2),
        material=M["steel"], collection=g, verts=12)

    # 上跑的斜板：从半平台起、往 +Y 爬，顶到天花就收 —— 只看得见底面，
    # 所以只做板不做踏步（站在下面本来也只看得见板底）
    ANG = math.degrees(math.atan2(RISE, RUN))   # 31.1 度
    # 斜板收在 y=0.55 就用一道竖井盖封掉、接到天花。**别让它一路顶到北墙** ——
    # 板越往北伸、离机位越近，在 1280x720 上就是左上角一大块纯黑的楔子，
    # 白占四分之一画面（第一版实测 28%）。
    SX2, U_Y0, U_Y1 = 0.65, -1.75, 0.30
    zt = lambda y: TOP + (y - U_Y0) * RISE / RUN            # noqa: E731
    yc = (U_Y0 + U_Y1) / 2.0
    L2 = math.hypot(U_Y1 - U_Y0, zt(U_Y1) - zt(U_Y0))
    # 板底用浅一号的混凝土：这一面永远背光，用 concrete 会在成图里变成
    # 一块纯黑，只剩个轮廓
    ZC = zt(U_Y1)
    box("up_slab", (SHW, L2 / 2, 0.09), loc=(SX2, yc, zt(yc) - 0.105),
        rot=(ANG, 0, 0), material=M["concrete2"], collection=g)
    box("up_cap", (SHW, 0.07, (H - ZC + 0.06) / 2),
        loc=(SX2, U_Y1 + 0.06, (ZC - 0.06 + H) / 2),
        material=M["concrete2"], collection=g)
    box("up_beam", (SHW + 0.06, 0.09, 0.16), loc=(SX2, U_Y0 + 0.02, TOP + 0.10),
        material=M["concrete2"], collection=g)

    # ---- 栏板 + 扶手，跟着 31.1 度的坡走。
    # cyl 的轴是 +Z：绕 X 转 +φ 得到 (0, -sinφ, cosφ)，正好是沿 -Y 爬升，
    # 跟这段梯的方向一致，所以这里是 **+(90-ANG)**（build_cam 那段是 -，
    # 因为它的梯是朝 +Y 爬的）。
    XR = SX + SHW + 0.05                        # 临空那一侧
    LB = math.hypot(N_ST * RUN, N_ST * RISE)
    ymid = (Y0 + RUN / 2 + YT) / 2.0
    box("balus", (0.012, LB / 2, 0.45), loc=(XR, ymid, TOP / 2 + 0.47),
        rot=(-ANG, 0, 0), material=M["glass"], collection=g)
    for hh, rr in ((0.95, 0.024), (0.10, 0.016)):
        cyl("rail%d" % int(hh * 100), r=rr, h=LB, rot=(90 - ANG, 0, 0),
            loc=(XR, ymid, TOP / 2 + hh), material=M["alu"], collection=g,
            verts=12)
    for f in (0.0, 0.25, 0.5, 0.75, 1.0):
        cyl("post%d" % int(f * 100), r=0.018, h=0.95,
            loc=(XR, Y0 + RUN / 2 - f * N_ST * RUN, f * TOP + 0.475),
            material=M["alu"], collection=g, verts=10)
    # 半平台临空边的栏板
    box("balus_l", (0.60, 0.012, 0.45), loc=(SX2, YT - 0.02, TOP + 0.47),
        material=M["glass"], collection=g)

    # ---- 消防 / 应急那一套
    # 北墙的小件全部往西半边排 —— 机位就贴在东北角，摆在它鼻子底下的
    # 插座面板会变成半张脸那么大
    wall_kit(g, M, "N", W, D, 0.0, [
        (fire_alarm, 0.45, 1.40), (emergency_light, -0.65, 2.48),
        (socket_plate, -1.45, 0.30)])
    wall_kit(g, M, "E", W, D, 0.0, [(emergency_light, -1.85, 2.46)])
    import_model("korean_fire_extinguisher_01", loc=(1.38, 0.55, 0),
                 rot=(0, 0, -100), target_size=0.66, collection=g)
    # 强电竖井柜塞到半平台底下 —— 楼梯厅里那点净空本来就是这么用的，
    # 摆在东墙上会正好压在机位脚下
    import_model("utility_box_01", loc=(1.00, -1.95, 0), rot=(0, 0, -90),
                 target_size=1.12, collection=g)
    import_model("security_camera_01", loc=(-1.35, D / 2 - 0.16, 2.72),
                 rot=(0, 0, -66), target_size=0.40, collection=g)
    # 楼梯底下那点「有人来过」：一只箱子 + 一袋垃圾
    import_model("cardboard_box_01", loc=(-1.05, -1.75, 0), rot=(0, 0, 16),
                 target_size=0.52, collection=g)
    import_model("trashbag", loc=(-0.35, -2.00, 0), rot=(0, 0, -40),
                 target_size=0.58, collection=g)
    signage(g, M, (-0.30, D / 2 - 0.10, 2.28))
    poster(g, M, (0.62, D / 2 - 0.10, 1.60), w=0.30, h=0.42, key="accent2")
    ceiling_kit(g, M, H, dict(smoke=[(-0.35, 1.95)], sprk=[(-1.30, 1.55)]),
                cams=[(0.95, -1.60)])

    # ---- 光：冷白灯带全开 + 出口绿 + 西窗透进来的路灯橙
    three_light(
        g, M, gl,
        leds=[dict(loc=(-1.05, 0.15, H - 0.18), len=3.6, axis="y", e=300),
              dict(loc=(0.85, -2.02, H - 0.15), len=1.7, axis="x", e=150)],
        # 绿压到 18：这屋只有一面墙吃得到出口牌的光，给足了整间会偏绿，
        # 玩家会以为自己在东翼
        exits=[dict(loc=(-1.15, D / 2 - 0.12, 2.54), e=18)],
        street=dict(loc=(-W / 2 - 2.8, 0.20, 2.20), rot=(0, -64, 0),
                    size=(2.6, 3.0), e=230))

    # 机位压低 + 多俯一点：楼梯厅只有 3.6x4.6，抬头拍的话上跑的斜板
    # 会把左上角整块吃掉，看着像一片没意义的黑楔子
    cctv((W / 2 - 0.38, 1.90, 2.58), (-1.30, -0.40, 1.05), focal=15.0)
    return finish("stw", [(0.75, 0.55, 0), (0.25, 1.70, 0),
                          (SX, Y0 - 4 * RUN, 5 * RISE)], hdri_str=0.17)


# ================================================================ 注册表
ROOMS = {"offw": f2_offw, "mgr": f2_mgr, "corw": f2_corw, "stw": f2_stw}

print("[f2_west] 已载入：offw / mgr / corw / stw（西翼，冷白 LED 为主）")
