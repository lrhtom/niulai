# -*- coding: utf-8 -*-
"""
build_b2.py —— B2 顶级研发部：**一间很大的屋子**

    D:/blender.exe -b --python art/script/headless.py -- b2
    D:/blender.exe -b --python art/script/headless.py -- b2 preview

    -> art/render/b2/room.png    2560x1600 满屏底图

渲完跑 `python art/script/post_b2.py` 搬进 `2d/b2/`。

用户令 2026-09-09：

    「B2 是一个很大的场景 但是只有 1 个房间 并且角色在房间中间
     然后旁边有一个录音机」

## 「很大」是这一屋唯一的主语

全作别的屋子都是 3~8 米见方、层高 2.6~3.2。这一间是 **26 x 17 x 5.6** ——
横着是值班室的四倍，层高是两倍。为什么要这么夸张：B2 在电梯面板上挂了
一路都点不亮的「顶级研发部」，玩家对它的想象是"这栋楼最深、最贵的地方"。
真进来之后如果是一间普通办公室，那句想象就塌了。

**而且它几乎是空的。** 空比满更能说明大：家具只贴着两侧墙根摆，
中间留出一大片空地，人站在正中央，四周什么都没有。

## 三光对撞在这一屋怎么落

（memory/art-style-night-campus）

    冷白    正中央一盏，只照那一小块地 —— 屋子唯一的光源中心
    应急绿  门口的安全出口牌 + 两盏应急灯
    琥珀    两侧机柜上的指示灯阵列

**顶灯只开中间那一盏**。两边靠机柜自己的灯，越往深处越黑，
尽头看不清墙 —— 这是"很大"能不能读出来的关键：看得到四面墙的屋子
再大也有边界，看不到边的才叫大。

## 角色

`niulai-adult-v1.glb`（成年牛来）站在正中央，脸朝相机。

**yaw=90**：这只是图生 3D 出来的，脸朝 -X（同 `build_cast.CAST` 那份表；
`build_char.CHARS` 里记的 yaw0=270 是另一套公式，别照抄数字）。

`drop=("棱角球","Icosphere","Sphere")` 一个都不能少 —— 库里那几个 glb
除了角色还躺着一颗低模参考球，不扔掉的话 `target_size` 归一化的是
"球+角色"的包围盒，渲出来是一颗占满画面的白球（build_cast 踩过这一跤）。

## 录音机是搭出来的

库里没有录音机类的模型。好在它的特征很少而且很硬
（memory/props-must-be-recognizable）：

    一个扁盒 + 两个磁带盘 + 一排琴键式按钮 + 一片话筒栅 + 一颗红灯

五样齐了就认得出是台录音机。摆在角色右手边一张矮钢桌上，
桌子**故意只有这一张** —— 屋里唯一一件家具在屋子正中，它就是主语。

## 这个脚本会打印录音机的**屏幕像素矩形**

Godot 那边的点击热区直接抄它（`_lib.rect_px`）。别用眼睛在截图上量：
相机一动就全错，而且错的方式是"点不到"，很难查。
"""

import importlib
import json
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402
import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402
import _kit                                     # noqa: E402
importlib.reload(_kit)
from _kit import *                              # noqa: F403,E402

# ---------------------------------------------------------------- 尺寸
HALL_W = 26.0          # X
HALL_D = 17.0          # Y
HALL_H = 5.60

## 相机：站在门口（-Y 那头）平视屋子正中。眼高 1.55 跟全作一致。
CAM_Y = -7.60
CAM_Z = 1.55
CAM_FOCAL = 22.0       # 广角 —— 要把 26 米宽塞进画面，也才显得空

## 角色和录音机的落位。**录音机在角色右手边**（画面上的右边 = +X）。
CHAR_AT = (0.0, 0.6, 0.0)
CHAR_H = 2.20
## 桌子**故意拉到很靠近相机**（y=-3.6，离镜头 4 米）。
## 第一版跟角色并排摆在 y=-0.15，录音机在 2560 宽的图上只有 92px ——
## 一坨认不出是什么的小东西，而它偏偏是这一屋唯一能点的东西
## （memory/props-must-be-recognizable）。拉近之后 ~150px，
## 两个磁带盘和那排琴键都看得清。
TABLE_AT = (1.90, -3.60)
TABLE_TOP = 0.76
REC_AT = (1.90, -3.60, TABLE_TOP)
## 录音机整体放大系数。基准尺寸是照真机按米写的，
## 画面上还是偏小，统一乘一档 —— 比逐个改 20 个数安全。
REC_K = 1.30


def _shell(M, g):
    room_shell(g, M, HALL_W, HALL_D, HALL_H, floor="floor", wall="concrete",
               ceil_perf=False)
    # 地面上一圈黄黑警戒带围出中央那块试验区。**只画一个方框**，
    # 里头什么都不填 —— 空地本身就是内容。
    r = 3.6
    for p0, p1 in (((-r, -r), (r, -r)), ((r, -r), (r, r)),
                   ((r, r), (-r, r)), ((-r, r), (-r, -r))):
        floor_tape(g, M, (p0[0], p0[1], 0.0), (p1[0], p1[1], 0.0), w=0.07)
    # 结构柱：两排，把进深读出来。**贴着机柜排**，不挡中央。
    for x in (-5.1, 5.1):
        for y in (-2.2, 3.4, 7.4):
            column(g, M, (x, y, 0.0), r=0.26, h=HALL_H, square=True)


def _racks(M, g):
    """两侧墙根的机柜阵列 —— 「公司的资源」就是这些。"""
    # **x 是量出来的不是拍的**：22mm 镜头在角色那个进深（8m）只覆盖
    # ±6.5m，摆到墙根（±12.25）整排都在画框外 —— 第一版就是这么渲成
    # 一间空黑屋的。摆在 ±6.4 刚好贴着画面左右边缘往里排。
    for side in (-1, 1):
        x = side * 6.40
        for i in range(7):
            y = -4.0 + i * 2.05
            box("rack_%d_%d" % (side, i), (0.42, 0.90, 1.05),
                loc=(x, y, 1.05), material=M["alu_dark"], collection=g)
            # 面板：一排琥珀指示灯。**很小**，只是一排针尖。
            for k in range(6):
                box("rk_led_%d_%d_%d" % (side, i, k), (0.012, 0.030, 0.012),
                    loc=(x - side * 0.43, y - 0.55 + k * 0.22, 1.55),
                    material=M["led_red"] if k == 2 else M["accent"],
                    collection=g)
            box("rk_vent_%d_%d" % (side, i), (0.010, 0.74, 0.34),
                loc=(x - side * 0.43, y, 0.72), material=M["black"],
                collection=g)
    # 桥架：两条沿墙走的电缆桥架，把两排机柜串起来
    for side in (-1, 1):
        box("tray_%d" % side, (0.22, HALL_D / 2.0 - 0.6, 0.05),
            loc=(side * 5.6, 1.2, 3.30), material=M["steel"],
            collection=g)


def _recorder(M, g):
    """录音机。扁盒 + 两盘 + 一排琴键 + 话筒栅 + 红灯，五样缺一不可。

    **零件全部摆在顶面上。** 相机是从左前方、略微俯视看这张桌子的，
    侧面几乎看不见 —— 第一版把琴键做在前脸上，结果既被机身前沿挡住、
    又整片埋进机身里（`box()` 的 size 是**半长**，y-0.125 还在半深 0.16
    的里面）。顶面是这个机位唯一读得到细节的那一面。

    `box()` 的 size 是半长，这里每个数都按半长写。
    """
    x, y, z = REC_AT
    k = REC_K
    hw, hd, hh = 0.185 * k, 0.125 * k, 0.075 * k     # 机身半长
    top = z + hh * 2                                  # 顶面高度
    box("rec_body", (hw, hd, hh), loc=(x, y, z + hh),
        material=M["plastic_d"], collection=g)
    # 顶面盖板：比机身**亮一档**，细节才有底衬托；直接用机身色的话
    # 盘和键全糊在一起。
    box("rec_top", (hw * 0.96, hd * 0.96, 0.004),
        loc=(x, y, top + 0.004), material=M["alu_dark"], collection=g)

    # ---- 磁带舱：顶面后半，两个盘 + 一块深色窗
    cy = y + hd * 0.36
    box("rec_win", (hw * 0.62, hd * 0.40, 0.003),
        loc=(x, cy, top + 0.010), material=M["glass_dark"], collection=g)
    for sgn, nm in ((-1, "l"), (1, "r")):
        cyl("rec_reel_" + nm, r=0.052 * k, h=0.012,
            loc=(x + sgn * 0.072 * k, cy, top + 0.016),
            material=M["alu"], collection=g)
        cyl("rec_hub_" + nm, r=0.017 * k, h=0.018,
            loc=(x + sgn * 0.072 * k, cy, top + 0.020),
            material=M["black"], collection=g)

    # ---- 琴键：顶面前半，**凸出来**一小截才看得出是键
    ky = y - hd * 0.52
    for i in range(5):
        box("rec_key_%d" % i, (0.017 * k, 0.030 * k, 0.007),
            loc=(x + (-0.088 + i * 0.044) * k, ky, top + 0.011),
            material=M["red"] if i == 4 else M["plastic"], collection=g)

    # ---- 话筒栅：顶面左前角，几道细条
    for i in range(4):
        box("rec_mic_%d" % i, (0.030 * k, 0.004 * k, 0.003),
            loc=(x - hw * 0.66, y - hd * 0.02 + (i - 1.5) * 0.014 * k,
                 top + 0.008),
            material=M["black"], collection=g)

    # ---- REC 红灯。**这一颗要看得见** —— 它是"这台机器还能放"的全部提示。
    sphere("rec_led", r=0.011 * k,
           loc=(x + hw * 0.72, y - hd * 0.50, top + 0.012),
           material=M["led_red"], collection=g)
    point("rec_glow", (x + hw * 0.72, y - hd * 0.50, top + 0.16),
          energy=1.1, color=(1.0, 0.24, 0.16), radius=0.05, collection=g)


def _table(M, g):
    x, y = TABLE_AT
    counter(g, M, (x, y, 0.0), w=0.95, d=0.60, h=TABLE_TOP, steel_top=True)


def _char(g):
    o = import_model("niulai", loc=CHAR_AT, target_size=CHAR_H,
                     collection=g, name="who", file="niulai-adult-v1.glb",
                     drop=("棱角球", "Icosphere", "Sphere"))
    if o is not None:
        o.rotation_euler[2] = math.radians(90.0)
    return o


def _lights(M, g):
    world((0.012, 0.014, 0.019), 0.11)
    # 中央那一盏冷白。**只照中间** —— 面积收窄，能量给足。
    area("key_mid", (0.0, 0.4, HALL_H - 0.35), size=(4.2, 4.2),
         energy=420.0, color=(0.86, 0.92, 1.00), collection=g)
    # 桌面上一点点补光，不然录音机是一团黑
    area("key_desk", (TABLE_AT[0] + 0.4, TABLE_AT[1] - 0.7, 1.75),
         size=(1.4, 1.4), energy=62.0, color=(0.90, 0.94, 1.00), collection=g)
    # 安全出口牌挂**远墙**，不是门口那面 —— 相机是背对门口拍的，
    # 挂在身后等于那一档应急绿一点都没进画面（第一版的错）。
    exit_sign(g, M, (-4.6, HALL_D / 2.0 - 0.14, 2.55), rot=(0, 0, 180),
              energy=20.0)
    for x in (-7.4, 7.4):
        emergency_light(g, M, (x, HALL_D / 2.0 - 0.16, 2.70), rot=(0, 0, 180))
    # 远处两条很暗的顶灯。**只为把进深拉出来** —— 一间看不到尽头的屋子
    # 读作"黑"，看得到尽头才读作"大"。
    for y in (4.6, 7.6):
        led_linear(g, M, (0.0, y, HALL_H - 0.30), length=6.0, axis="x",
                   energy=26.0)
    # 机柜那两排给一点很弱的琥珀，让侧墙不至于全黑
    for side in (-1, 1):
        area("amb_%d" % side, (side * 7.6, 1.0, 1.9), size=(1.2, 9.0),
             energy=42.0, color=(1.00, 0.72, 0.38), collection=g)


def _char_rect(sc):
    """中间那只成年牛来在画面上的像素矩形 —— 点它的热区（2026-09-10）。

    **按网格顶点投影**，不按包围盒：它是图生 3D 的扁模型，包围盒转了 90 度之后
    前后那一截是空的，框出来会比身子宽一圈。这只**没有骨架**
    （memory/character-models-niulai），网格顶点就是它渲出来的样子。
    """
    from mathutils import Vector
    who = bpy.data.objects.get("who")
    pts = []
    stack = list(who.children) if who else []
    while stack:
        o = stack.pop()
        stack.extend(o.children)
        if o.type != "MESH":
            continue
        mw = o.matrix_world
        vs = o.data.vertices
        step = max(1, len(vs) // 3000)
        for i in range(0, len(vs), step):
            pts.append(tuple(mw @ vs[i].co))
    return rect_px(pts, sc) if pts else None


# ================================================================ 那只牛来动一下
## 用户令 2026-09-12「全加」里这一条原话是「中间那只牛来偶尔抬一下头」。
##
## **抬不了头**：`niulai-adult-v1.glb` 是图生 3D 的模型，**没有骨架**
## （memory/character-models-niulai），动不了单独一个部位。
## 退而求其次让**整个身子极轻微地转一点**再转回来 —— 这一屏是
## `agent_void`（它开口说话那一段）的入口，"它刚才是不是动了"这个念头
## 正是这儿该有的。[假设] 这是我拿的主意，不喜欢删掉 seq.json 就没了。
##
## 转多少度、几帧、多久。**4 度是上限**：再多就从"是不是动了"变成
## "它转过来看我了"，那是另一回事，得用户点头才能做。
TURN_DEG = 4.0
TURN_N = 12
TURN_SEC = 2.6


def build_turn(preview=False, only=None):
    """那只牛来轻轻转一下的逐帧 -> art/render/b2/turn/f%03d.png

        D:/blender.exe -b --python art/script/headless.py -- b2 turn
        D:/blender.exe -b --python art/script/headless.py -- b2 turn:0-3

    渲完跑 `python art/script/post_b2_turn.py`。

    **一批一批开新进程渲**（跟牢房那段逐帧同一个规矩，见
    `build_ending.build_cell_anim` 的说明）：同一个 Blender 进程里连着渲，
    第一帧二十秒、之后每帧好几分钟。
    """
    frames = range(TURN_N)
    if only:
        for w in only:
            if w.startswith("turn:"):
                a, _, b = w.split(":", 1)[1].partition("-")
                frames = range(int(a), int(b or a) + 1)
    build(preview=preview, do_render=False)
    who = bpy.data.objects.get("who")
    if who is None:
        print("[b2] !! 场景里没有 who（那只牛来），转不了")
        return
    base = math.degrees(who.rotation_euler[2])
    meta = {"frames": TURN_N, "dur": TURN_SEC, "deg": TURN_DEG}
    for i in frames:
        # 0 -> 1 -> 0：一去一回。**首尾必须回到原位**，否则循环播的时候
        # 它会"啪"地扭回去（post_b2_turn 那道自检就管这个）
        t = i / float(TURN_N - 1)
        e = 0.5 - 0.5 * math.cos(t * 2.0 * math.pi)      # 平滑的一去一回
        who.rotation_euler[2] = math.radians(base + TURN_DEG * e)
        bpy.context.view_layer.update()
        render("b2/turn/f%03d" % i)
    who.rotation_euler[2] = math.radians(base)
    bpy.context.view_layer.update()
    sc = bpy.context.scene
    r = _char_rect(sc)
    if r is not None:
        meta["rect"] = [r["x"], r["y"], r["w"], r["h"]]
    meta["size"] = [sc.render.resolution_x, sc.render.resolution_y]
    p = os.path.join(RENDER, "b2", "_turn.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("[b2] -> %s" % p)


def build(preview=False, do_render=True):
    reset()
    sc = setup((640, 400) if preview else (2560, 1600),
               samples=24 if preview else 128, engine="EEVEE", exposure=0.0)
    M = mats_all()
    g = group("b2")
    _shell(M, g)
    _racks(M, g)
    _table(M, g)
    _recorder(M, g)
    _char(g)
    _lights(M, g)
    camera(loc=(0.0, CAM_Y, CAM_Z), look_at=(0.0, 0.6, 1.30), focal=CAM_FOCAL)
    bpy.context.view_layer.update()

    # 录音机的屏幕矩形 —— Godot 那边的热区直接抄这个数
    x, y, z = REC_AT
    pts = [(x + dx, y + dy, z + dz)
           for dx in (-0.20, 0.20) for dy in (-0.12, 0.12)
           for dz in (0.0, 0.20)]
    r = rect_px(pts, sc)
    print("[b2] 录音机屏幕矩形 x=%d y=%d w=%d h=%d  @%dx%d"
          % (r["x"], r["y"], r["w"], r["h"],
             sc.render.resolution_x, sc.render.resolution_y))
    c = _char_rect(sc)
    if c is not None:
        print("[b2] 牛来屏幕矩形 x=%d y=%d w=%d h=%d  @%dx%d"
              % (c["x"], c["y"], c["w"], c["h"],
                 sc.render.resolution_x, sc.render.resolution_y))
    if not do_render:
        return None
    return render("b2/room")


def build_all(only=None, preview=False):
    os.makedirs(os.path.join(RENDER, "b2"), exist_ok=True)
    if only and any(str(w).startswith("turn") for w in only):
        return build_turn(preview=preview, only=only)
    # `b2 rects`：只打印热区矩形（录音机 / 牛来），不渲 —— 底图没变的时候用
    return build(preview=preview, do_render=not (only and "rects" in only))


print("[build_b2] 已载入。build_all()")
