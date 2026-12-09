# -*- coding: utf-8 -*-
"""
build_ending.py —— 结局那几屏要的三样美术

    D:/blender.exe -b --python art/script/headless.py -- ending
    D:/blender.exe -b --python art/script/headless.py -- ending preview
    D:/blender.exe -b --python art/script/headless.py -- ending cell
    D:/blender.exe -b --python art/script/headless.py -- ending tnt laptop
    D:/blender.exe -b --python art/script/headless.py -- ending anim         <- 牢房的动态图层
    D:/blender.exe -b --python art/script/headless.py -- ending anim preview

    -> art/render/ending/cell.png       监狱牢房，2560x1600（**满屏底图**）
    -> art/render/ending/tnt.png        炸药，512x512 透明底
    -> art/render/ending/laptop.png     笔记本电脑，512x512 透明底
    -> art/render/ending/cell_notube.png / _noexit.png / _nomoon.png   差分各版
    -> art/render/ending/cell_pass/f000..f019.png                      走廊过人的逐帧
    -> art/render/ending/_cell_anim.json                               坐标清单

渲完跑 `python art/script/post_ending.py` 搬进 `2d/ending/`，
动态图层那一套跑 `python art/script/post_cell_anim.py`。

## 牢房为什么要动（用户令 2026-09-12「全加」）

这一屏**不是过场**：自爆过的存档从此只剩它，玩家每次从主菜单选到那个号
都会再看一遍（见 `code/ending/prison.gd` 文件头）。一张完全不动的图
看第二次就读成"卡住了"。

动的四样，三样靠**差分**、一样靠 Godot 自己画：

    走廊灯管    cell_notube  底板 - 关灯管版 = 灯管的贡献（**含地上那排条影**）
                            -> 偶尔啪一下、平时很轻微地随市电起伏
    安全出口牌  cell_noexit  底板 - 关牌子版 = 那点应急绿 -> 慢脉动
    高窗月光    cell_nomoon  底板 - 关月光版 = 窗口那块冷蓝 -> 云过去一样的慢漂
    灰尘        （不渲）     光柱那一片里飘的微粒，Godot 的粒子画，见 prison_anim.gd

外加**走廊里过个人**：一段逐帧（`cell_pass/`），一个警卫的剪影从门口走过，
条影跟着断一下。这一段**不是关掉什么**，是**多出一个人**，所以差分的规矩反过来 ——
见下面 `_walker()`。

## 差分为什么能减

三个"关掉一样"的版本跟底板**必须是同一次构图、同一台相机、同一个随机种子**，
否则减出来的不是"那盏灯的贡献"，是"两张不一样的图"。所以它们共用 `_cell_scene()`
搭出来的同一个场景，只在渲之前把某一盏的 energy 和某个材质的自发光按到 0。

EEVEE 没有 Cycles 那种采样噪点，这一条比 home 那套好办（`post_home_anim.py`
为了减干净把 `cycles.seed` 钉死了）。

用户令 2026-09-09：
    「渲染监狱 3d 场景」
    「值班室的桌子上面会多一个炸药」
    「一个 3d 笔记本电脑(不需要文字提示)」

## 牢房那一张的构图

第一人称站在牢房里，**看着栅栏门**。走廊那盏冷白灯在门外，
光穿过栅栏在地上打出一排竖条影子 —— 这一条是整张图的主语，
没有它就只是"一间水泥小屋"。左边下铺、右边不锈钢一体盥洗、
后面高处一扇小窗漏进冷蓝的月光，墙上有一串划痕。

灯还是全作那三光（memory/art-style-night-campus）：

    冷白    走廊那盏日光灯（穿栅栏）
    应急绿  走廊尽头的安全出口牌
    冷蓝    高窗外的月光（这一屏没有路灯橙 —— 这里不在校园里了）

## 两件小道具为什么用透明底

它们要**盖在别的画面上**：炸药盖在值班室那张 `2d/office/room.png` 上，
笔记本盖在 5F 影厅的全景上。所以 `setup(transparent=True)`，
而且**不打地面**（打了就会连地板一起抠进来）—— 阴影靠道具自己底下
一小片压暗的椭圆假装，那一片是画在 Godot 那边的（`modulate` 压暗），
这里只出物体本身。

## 炸药是**搭出来的**，库里没有

`art/lib/model/` 95 个模型里没有炸药类的（查过：tnt / dynamite /
bomb / explosive 一个都没有）。好在它的特征很少而且很硬：
**一捆红色圆柱 + 缠一圈胶带 + 一个数字定时器 + 两根线**。
四样齐了就认得出来（memory/props-must-be-recognizable），
所以拿基本体搭比再下一个包省事。
"""

import importlib
import json
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403


# ================================================================ 牢房
## 牢房尺寸（米）。**2.2 x 3.4 是真的小** —— 单人重刑犯房就是这个量级，
## 摆宽敞了就读成宿舍。层高 2.7 跟这栋楼别处一致。
CELL_W = 2.20
CELL_D = 3.40
CELL_H = 2.70
WALL_T = 0.12

HX = CELL_W / 2.0
Y_BARS = -CELL_D / 2.0        ## -Y 是栅栏门那面
Y_WIN = CELL_D / 2.0          ## +Y 是开高窗那面

## 相机：站在靠后墙一点的位置平视栅栏。**眼高 1.55** 跟全作一致
## （_lib.cam_1pt 的默认值就是它）。
CAM_Y = 1.48
CAM_Z = 1.55


def _mats():
    M = {}
    # 混凝土：**不是灰色，是带绿的灰**。纯灰在 AgX 下会读成塑料。
    M["wall"] = mat_plaster("m_cell_wall", base=(0.170, 0.178, 0.170),
                            rough=0.94, peel=0.22)
    M["floor"] = mat("m_cell_floor", (0.115, 0.120, 0.118), rough=0.72,
                     spec=0.28)
    M["ceil"] = mat("m_cell_ceil", (0.135, 0.140, 0.138), rough=0.95)
    # 栅栏和床架：老漆的钢，**不能太亮** —— 金属度拉满会把走廊那盏灯
    # 整个反在栏杆上，栏杆比灯还亮。
    M["steel"] = mat("m_cell_steel", (0.088, 0.092, 0.095), rough=0.52,
                     metal=0.72, spec=0.5)
    # 不锈钢一体盥洗：这一件才是亮的，它是新换的
    M["inox"] = mat("m_cell_inox", (0.360, 0.372, 0.380), rough=0.28,
                    metal=0.92, spec=0.6)
    M["mat"] = mat("m_cell_mat", (0.155, 0.130, 0.108), rough=0.96)
    M["blanket"] = mat("m_cell_blanket", (0.128, 0.140, 0.150), rough=0.98)
    M["paper"] = mat("m_cell_paper", (0.62, 0.60, 0.55), rough=0.90)
    # 走廊尽头那块安全出口牌 —— 应急绿，自发光
    M["exit"] = mat("m_cell_exit", (0.10, 0.55, 0.24), rough=0.4,
                    emit=(0.10, 0.95, 0.38), emit_str=6.0)
    # 灯管本体的自发光**只是让它自己看得亮**，屋里的光是那两盏 area 打的。
    # 第一版给到 9.0，那块面片本身就把走廊糊成一片死白了。
    M["tube"] = mat("m_cell_tube", (0.9, 0.93, 0.96), rough=0.35,
                    emit=(0.86, 0.92, 1.0), emit_str=2.2)
    # 划痕：浅色的一道道，直接当薄片贴在墙上
    M["tally"] = mat("m_cell_tally", (0.52, 0.53, 0.50), rough=0.95)
    return M


def _shell(M, g):
    """四面墙 + 地 + 顶。**栅栏那面墙是个门洞**，所以拆成左右两段 + 上梁。"""
    plane("cell_floor", (HX, CELL_D / 2.0), loc=(0, 0, 0), material=M["floor"],
          collection=g)
    plane("cell_ceil", (HX, CELL_D / 2.0), loc=(0, 0, CELL_H), rot=(180, 0, 0),
          material=M["ceil"], collection=g)
    box("cell_w_left", (WALL_T / 2, CELL_D / 2, CELL_H / 2),
        loc=(-HX - WALL_T / 2, 0, CELL_H / 2), material=M["wall"], collection=g)
    box("cell_w_right", (WALL_T / 2, CELL_D / 2, CELL_H / 2),
        loc=(HX + WALL_T / 2, 0, CELL_H / 2), material=M["wall"], collection=g)
    box("cell_w_back", (HX + WALL_T, WALL_T / 2, CELL_H / 2),
        loc=(0, Y_WIN + WALL_T / 2, CELL_H / 2), material=M["wall"],
        collection=g)

    # ---- 栅栏那面：门洞宽 1.0、高 2.05，两边各留一段实墙 + 上面一条梁
    op_w, op_h = 1.02, 2.05
    side = (CELL_W - op_w) / 2.0
    for sx in (-1, 1):
        box("cell_w_bars_%d" % sx, (side / 2, WALL_T / 2, CELL_H / 2),
            loc=(sx * (op_w / 2 + side / 2), Y_BARS - WALL_T / 2, CELL_H / 2),
            material=M["wall"], collection=g)
    box("cell_w_bars_top", (op_w / 2, WALL_T / 2, (CELL_H - op_h) / 2),
        loc=(0, Y_BARS - WALL_T / 2, op_h + (CELL_H - op_h) / 2),
        material=M["wall"], collection=g)

    # ---- 栅栏：**竖杆 11 根**。根数是有讲究的 —— 太少像围栏，
    # 太密就挡住走廊那盏灯，地上的条影会糊成一片。
    yb = Y_BARS - WALL_T / 2
    n = 11
    for i in range(n):
        x = -op_w / 2 + op_w * (i + 0.5) / n
        cyl("cell_bar_%02d" % i, r=0.017, h=op_h, loc=(x, yb, op_h / 2),
            material=M["steel"], collection=g, verts=12)
    for z in (0.42, 1.42):
        box("cell_bar_h_%d" % int(z * 100), (op_w / 2, 0.016, 0.016),
            loc=(0, yb, z), material=M["steel"], collection=g)
    box("cell_jamb_top", (op_w / 2 + 0.05, 0.035, 0.035),
        loc=(0, yb, op_h), material=M["steel"], collection=g)
    # 锁盒 —— 有它才是"锁着的门"，没有它是"一排栏杆"
    box("cell_lock", (0.075, 0.055, 0.10), loc=(op_w / 2 - 0.10, yb, 1.05),
        material=M["steel"], collection=g, bevel=0.01)


def _corridor(M, g):
    """门外那条走廊。只做**看得见的那一小段**：一面对面的墙、一盏灯、
    一块安全出口牌。整条走廊建出来纯属浪费。"""
    y0 = Y_BARS - 2.30
    box("cor_wall", (2.6, WALL_T / 2, CELL_H / 2), loc=(0, y0, CELL_H / 2),
        material=M["wall"], collection=g)
    plane("cor_floor", (2.6, 1.2), loc=(0, y0 + 1.2, 0.002),
          material=M["floor"], collection=g)
    # 日光灯管：**横着挂在走廊顶上**，正对门洞
    box("cor_tube", (0.62, 0.045, 0.028), loc=(0.0, y0 + 1.05, CELL_H - 0.18),
        material=M["tube"], collection=g)
    # 安全出口牌，偏右一点，别跟灯管叠在一起
    # **摆在门洞正对着的地方**：这块牌子是整张图里唯一的彩色
    # （应急绿，memory/art-style-night-campus 那三光之一）。
    # 摆到侧面去的话从牢房里根本看不见，整张图就只剩灰。
    box("cor_exit", (0.19, 0.012, 0.085), loc=(-0.62, y0 + 0.08, 2.05),
        material=M["exit"], collection=g)


def _furniture(M, g):
    """下铺 / 盥洗 / 墙上那串划痕。"""
    # ---- 左墙的下铺。**只做下铺** —— 上铺会横在画面中间，
    # 把栅栏门和地上的条影切成两半。
    # y 中心 -0.15：**往门口挪了半米**。第一版摆在 0.35，而相机贴着后墙
    # 站在 1.48 —— 床头正好顶在镜头前 30 厘米，画面右下角整块被褥子占掉。
    bx = -HX + 0.46
    by = -0.15
    box("bunk_plate", (0.42, 0.86, 0.025), loc=(bx, by, 0.46),
        material=M["steel"], collection=g)
    for sy in (-1, 1):
        for sx in (-1, 1):
            cyl("bunk_leg_%d%d" % (sx, sy), r=0.021, h=0.46,
                loc=(bx + sx * 0.36, by + sy * 0.78, 0.23),
                material=M["steel"], collection=g, verts=10)
    box("bunk_mat", (0.40, 0.84, 0.045), loc=(bx, by, 0.53),
        material=M["mat"], collection=g, bevel=0.02)
    box("bunk_blanket", (0.41, 0.46, 0.035), loc=(bx, by + 0.36, 0.60),
        material=M["blanket"], collection=g, bevel=0.02)

    # ---- 右墙的不锈钢一体盥洗（马桶 + 洗手池连在一起，监狱里就是这一件）
    tx = HX - 0.30
    ty = 0.30
    box("wc_body", (0.24, 0.22, 0.20), loc=(tx, ty, 0.20),
        material=M["inox"], collection=g, bevel=0.03)
    cyl("wc_bowl", r=0.17, h=0.16, loc=(tx, ty, 0.44),
        material=M["inox"], collection=g)
    box("wc_tank", (0.23, 0.11, 0.26), loc=(tx, ty + 0.33, 0.62),
        material=M["inox"], collection=g, bevel=0.02)
    box("wc_sink", (0.22, 0.11, 0.06), loc=(tx, ty + 0.33, 0.92),
        material=M["inox"], collection=g, bevel=0.02)
    cyl("wc_tap", r=0.012, h=0.14, loc=(tx, ty + 0.41, 1.02),
        material=M["inox"], collection=g, verts=10)

    # ---- 墙上那串划痕：**五道一组，四竖一斜**。这是"数日子"的通用画法，
    # 一堆随机竖线读不出来。摆在下铺上方，人躺着够得着的地方。
    tw, th = 0.008, 0.075
    x0 = -HX + 0.02
    for grp in range(7):
        gy = -0.75 + grp * 0.22
        for i in range(4):
            box("tally_%d_%d" % (grp, i), (0.002, tw, th),
                loc=(x0, gy + i * 0.028, 1.34), material=M["tally"],
                collection=g)
        box("tally_%d_x" % grp, (0.002, tw, th * 1.15),
            loc=(x0, gy + 0.042, 1.34), rot=(38, 0, 0), material=M["tally"],
            collection=g)
    # 最后一组只划了两道 —— 还在数
    for i in range(2):
        box("tally_now_%d" % i, (0.002, tw, th),
            loc=(x0, 0.87 + i * 0.028, 1.34), material=M["tally"],
            collection=g)


def _window(M, g):
    """后墙高处那扇小窗。**只做窗洞里那块发亮的面片 + 三根栏杆** ——
    真开洞要布尔运算，为一块巴掌大的亮斑不值得。"""
    w, h = 0.46, 0.30
    z = 2.02
    y = Y_WIN - 0.005
    sky = mat("m_cell_sky", (0.30, 0.42, 0.62), rough=0.6,
              emit=(0.32, 0.48, 0.78), emit_str=5.0)
    box("win_glow", (w / 2, 0.02, h / 2), loc=(0, y, z), material=sky,
        collection=g)
    box("win_frame", (w / 2 + 0.035, 0.03, h / 2 + 0.035), loc=(0, y + 0.03, z),
        material=M["steel"], collection=g)
    for i in range(3):
        cyl("win_bar_%d" % i, r=0.010, h=h,
            loc=(-w / 2 + w * (i + 0.5) / 3.0, y - 0.02, z),
            rot=(90, 0, 0), material=M["steel"], collection=g, verts=8)


def _lights(g):
    """三光。**走廊那盏是主光** —— 它穿过栅栏在地上打条影，
    那一排条影就是这张图。"""
    world(color=(0.020, 0.023, 0.028), strength=0.10)
    # 走廊日光灯：面光，横着，朝下打。
    #
    # **必须摆在灯管盒子下面**（`cor_tube` 的下沿再低 6 厘米）。
    # 第一版把光心跟那个发光盒子摆在同一个点上，于是光被自己的
    # 灯管壳整个挡住 —— 渲出来是一张纯黑，只有安全出口那点绿透进来。
    # 这个坑不看渲染图发现不了：Blender 里灯是可见的，挡它的盒子也是。
    # **这一盏是整张图的主语**：它在走廊顶上、斜着往牢房里照，
    # 光穿过 11 根竖杆，在牢房地板上打出一排条影。
    #
    # 三个数缺一不可：
    #   · 高（z 2.42）—— 平着照的话条影落在后墙上，地板还是黑的
    #   · 大（1.9 x 0.5）—— 点状光源的条影边缘太硬，像贴上去的贴纸
    #   · 斜（rot x = 28 度）—— 正下方照只能照亮走廊自己
    area("l_corridor", loc=(0.0, Y_BARS - 1.05, 2.42),
         rot=(28, 0, 0), size=(0.85, 0.22), energy=300.0,
         color=(0.86, 0.92, 1.00), spread=130.0, collection=g)
    # 再补一盏**朝牢房里打**的，专门管"光穿过栅栏"这件事。
    # 只靠上面那盏朝下的话，进屋的光全是二次反弹，条影几乎看不见。
    # 走廊自己也要看得见 —— 门外一片死黑的话，栅栏读成"贴在墙上的画"。
    # 这一盏只照走廊地面和对面墙，**不往牢房里打**（朝下）。
    area("l_corridor_in", loc=(0.0, Y_BARS - 1.95, 2.35),
         rot=(0, 0, 0), size=(1.6, 1.4), energy=120.0,
         color=(0.84, 0.90, 1.00), spread=140.0, collection=g)
    # 走廊尽头的绿 —— 只是个色斑，能量给很小
    point("l_exit", loc=(-0.62, Y_BARS - 2.14, 2.00), energy=16.0,
          color=(0.16, 1.0, 0.44), radius=0.18, collection=g)
    # 高窗的月光：从后墙往屋里斜着打
    spot("l_moon", loc=(0.0, Y_WIN - 0.10, 2.05), rot=(118, 0, 0),
         energy=60.0, color=(0.42, 0.58, 0.92), angle=76.0, blend=0.6,
         radius=0.25, collection=g)
    # 牢房自己那盏顶灯**是关着的**（夜里熄灯）。留一点点填充免得
    # 角落全黑 —— 全黑的角落在 AgX 下会糊成一块没有信息的纯黑。
    point("l_fill", loc=(0.0, 0.35, 2.30), energy=26.0,
          color=(0.55, 0.60, 0.70), radius=0.5, collection=g)


def _cell_scene(preview=False):
    """把牢房整个搭起来（**不渲染**）。返回 (M, g, sc)。

    `build_cell` 和差分各版、逐帧各版共用这一个函数 —— 差分的前提是
    **同一次构图、同一台相机**，两边各搭一遍迟早会分叉（改了一边忘了另一边，
    减出来就是一张乱七八糟的重影，而且看不出是哪儿错了）。"""
    reset()
    sc = setup((640, 400) if preview else (2560, 1600),
               samples=24 if preview else 128, engine="EEVEE",
               exposure=0.0)
    M = _mats()
    g = group("cell")
    _shell(M, g)
    _corridor(M, g)
    _furniture(M, g)
    _window(M, g)
    _lights(g)
    # 18mm + 贴着后墙站：**要同时装下门、地上的条影、左边的床、
    # 右边的盥洗**。24mm 从屋子中间拍的话画面里只剩一扇门（第一版就是），
    # 那张图看不出是牢房还是电梯。
    #
    # look_at 压到 0.95：视线往下压，地板占的比例大起来 ——
    # 那排条影才是这张图的主语。
    # 站在**后墙靠盥洗那一侧的角上**斜着看：床在对面（画面右侧）
    # 能看见整张，地上的条影在正中间，门在偏左。正中间站的话
    # 床就在脚底下，只能拍到一块褥子（第二版就是）。
    cam = camera(loc=(0.62, CAM_Y, CAM_Z), look_at=(-0.18, Y_BARS - 0.25, 0.88),
                 focal=18.0)
    return M, g, sc, cam


def build_cell(preview=False):
    M, g, sc, cam = _cell_scene(preview)
    render("ending/cell_preview" if preview else "ending/cell")
    if not preview:
        save_blend("ending_cell")


# ================================================================ 牢房的动态图层
## 逐帧：走廊里过一个人。**36 帧撑 3.6 秒 = 10 fps**，Godot 那边帧间交叉淡化
## （同 home 那阵风的做法：40 帧撑 3.2 秒）。20 帧 4 fps 试过，人是一跳一跳挪过去的。
CELL_PASS_N = 36
CELL_PASS_SEC = 3.6
## 走的那条线：x 从 -X 到 +X。
##
## **1.6 是算出来的，不是试出来的**：门洞宽 1.02 在 y=-1.70，人走在 y=-2.48，
## 从相机 (0.62, 1.48) 透过门洞两条边射到人那个深度，看得见的 x 窗口是
## [-0.79, +0.48]（宽 1.27 米）。人自己半宽 0.28，所以 |x| > 1.07 就彻底出画了。
## 给到 1.6 留一截余量，让影子也走干净 —— 首尾两帧必须跟底板一模一样，
## 否则循环播的时候会看见他从右边"啪"地跳回左边（post_cell_anim 那道自检就管这个）。
PASS_X = 1.6
PASS_Y = Y_BARS - 0.78
## 一步迈多大（腿前后摆的幅度，米）。20 帧里走 STEPS 步
PASS_STEPS = 4.0
PASS_STRIDE = 0.30

## 三个"关掉一样"的版本：名字 -> (要按到 0 的灯, 要灭掉自发光的材质)
CELL_OFF = {
    "notube": (["l_corridor", "l_corridor_in"], ["m_cell_tube"]),
    "noexit": (["l_exit"], ["m_cell_exit"]),
    "nomoon": (["l_moon"], ["m_cell_sky"]),
}


def _kill(lights, mats):
    """把几盏灯的能量和几个材质的自发光按到 0 —— 差分各版全靠这一下。

    **灯和自发光要一起按**：只关 area 的话，灯管那块面片自己还亮着，
    减出来就少了光源本身那一块，图层贴回去会在灯管的位置留一个洞。"""
    for n in lights:
        o = bpy.data.objects.get(n)
        if o is not None and o.type == "LIGHT":
            o.data.energy = 0.0
    for n in mats:
        m = bpy.data.materials.get(n)
        if m is None:
            continue
        b = bsdf_of(m)
        if b is not None and "Emission Strength" in b.inputs:
            b.inputs["Emission Strength"].default_value = 0.0


def _walker(M, g, t, parts=None):
    """走廊里那个人，`t` 0..1 是走到哪儿了。**搭一个剪影就够**。

    `parts` 给了就**只挪不建**（返回同一批物体）。这一条是渲 36 帧的关键：
    每帧重搭一遍场景的话，EEVEE 每帧都要把所有材质重新编译一次 ——
    实测一帧 2 分半，36 帧要一个半小时；搭一次只挪人是**一帧 20 秒**。

    它逆着光站（走廊灯在它头顶偏后），所以镜头里主要是个暗轮廓 ——
    五官、衣服、脸一概看不见，不值得做。但**腿必须交替**：
    一个躯干平移过去读作"一块板子滑过去"，腿一迈就立刻读成人在走
    （memory/props-must-be-recognizable：认得出才算做完）。

    整个人挂在自己的 collection 里，渲完直接整个删掉，不影响下一帧。"""
    x = -PASS_X + 2.0 * PASS_X * t
    # 走路的相位：一个来回 = 两步
    ph = math.sin(t * PASS_STEPS * 2.0 * math.pi)
    y = PASS_Y
    # 这一帧每一块该在哪：名字 -> (位置, 绕 X 转几度)
    pose = {
        "pass_torso": ((x, y, 1.18), 0.0),
        "pass_hip": ((x, y, 0.83), 0.0),
        "pass_head": ((x, y, 1.56), 0.0),
        "pass_cap": ((x, y - 0.03, 1.63), 0.0),
    }
    for sx in (-1, 1):
        sw = ph * sx
        pose["pass_arm_%d" % sx] = ((x + sx * 0.235,
                                     y + sw * PASS_STRIDE * 0.55, 1.14),
                                    sw * 26.0)
        pose["pass_leg_%d" % sx] = ((x + sx * 0.085, y - sw * PASS_STRIDE,
                                     0.38), -sw * 30.0)

    if parts is None:
        body = mat("m_cell_guard", (0.055, 0.060, 0.068), rough=0.92)
        parts = {}
        # 躯干：上宽下窄一点，肩线才出得来
        parts["pass_torso"] = box("pass_torso", (0.20, 0.115, 0.27),
                                  material=body, collection=g)
        parts["pass_hip"] = box("pass_hip", (0.155, 0.105, 0.12),
                                material=body, collection=g)
        parts["pass_head"] = sphere("pass_head", r=0.105, material=body,
                                    collection=g, segments=14, rings=8)
        # 帽檐：一片薄板，让它读成"警卫"不是"路人"
        parts["pass_cap"] = box("pass_cap", (0.115, 0.12, 0.018),
                                material=body, collection=g)
        for sx in (-1, 1):
            parts["pass_arm_%d" % sx] = cyl("pass_arm_%d" % sx, r=0.045,
                                            h=0.52, material=body,
                                            collection=g, verts=8)
            parts["pass_leg_%d" % sx] = cyl("pass_leg_%d" % sx, r=0.062,
                                            h=0.80, material=body,
                                            collection=g, verts=8)
    for n, (loc, rx) in pose.items():
        o = parts[n]
        o.location = loc
        o.rotation_euler = Euler([math.radians(rx), 0.0, 0.0], "XYZ")
    bpy.context.view_layer.update()
    return parts


def _cell_anim_meta(sc, cam):
    """写 `_cell_anim.json`：几处坐标是**投影算出来的**，不是在截图上量的。

    量出来的数一改相机就全错，而错的表现是"灰尘飘在墙里面"
    （memory/room-qa-before-render 同一个道理）。"""
    op_w, op_h = 1.02, 2.05
    yb = Y_BARS - 0.02
    out = {"size": [sc.render.resolution_x, sc.render.resolution_y]}
    # 门洞（栅栏那一片）：条影从这儿射进来
    out["bars"] = rect_px([(sx * op_w / 2, yb, z) for sx in (-1, 1)
                           for z in (0.0, op_h)], sc)
    # 光柱落在地上的那一片：门洞往屋里推 1.6 米
    out["shaft"] = rect_px([(sx * op_w / 2 * 1.5, yy, 0.0) for sx in (-1, 1)
                            for yy in (yb, yb + 1.6)], sc)
    # 灯管 / 出口牌 / 高窗，各给一个点或一块
    out["tube"] = rect_px([(sx * 0.62, Y_BARS - 2.30 + 1.05, CELL_H - 0.18)
                           for sx in (-1, 1)], sc)
    out["exit"] = rect_px([(-0.62 + sx * 0.19, Y_BARS - 2.30 + 0.08,
                            2.05 + sz * 0.085)
                           for sx in (-1, 1) for sz in (-1, 1)], sc)
    # 高窗**不导出**：这一屏是站在后墙边上朝栅栏门看的，窗子在**相机背后**，
    # 投影出来是一串废数（x 到负几万）。月光那一层照样有用 —— 它画的是光
    # 落在屋里的那一片，不是窗子本身。
    out["pass"] = {"frames": CELL_PASS_N, "dur": CELL_PASS_SEC}
    p = os.path.join(RENDER, "ending", "_cell_anim.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[cell_anim] ->", p)
    return out


# ================================================================ 牢门打开
## 用户令 2026-09-12：「出狱的时候有监狱门打开动画 + 声音」（贿赂看守之后）。
##
## ## 为什么必须是真渲，不能 2D 假做
##
## 这张图的**主语是地上那排栅栏条影**（见 `_lights` 的注释）。门一开，那排条影
## 就得跟着散开、走廊的光直接灌进来 —— 2D 平移一块栏杆的抠图做不到这件事，
## 影子会钉在地上不动，一眼假。真渲一遍，光影自己就对了。
##
## ## 哪些零件是门扇
##
## 11 根竖杆 + 两道横档 + 锁盒。**门套上沿 `cell_jamb_top` 和两侧墙段不动** ——
## 那是门框。铰链在门洞**左边**（x = -op_w/2）：锁盒在 `+op_w/2 - 0.10`，
## 也就是右边，所以铰链只能在左边。
##
## **往走廊那边开**（-Y，也就是**背着相机**）：牢房门就是往外开的。
## 相机在屋里，所以看到的是"栏杆让开、走廊的光糊进来"，而不是门板糊住镜头。
##
## ## 首帧必须跟底板一模一样
##
## 第 0 帧角度 0 = 门关着 = 就是 `cell.png`。`post_cell_anim` 那道自检靠它
## （首帧剩多少像素）。**末帧不用回位** —— 这是一次性的动作，不是循环，
## 所以 `cut_sequence(loop=False)`。
DOOR_N = 18
DOOR_SEC = 1.6
DOOR_DEG = 78.0            ## 开到多少度。再大门扇就转到墙里去了


def _door_leaf():
    """门扇上的零件。门框（上沿 / 两侧墙段）不在里面"""
    names = ["cell_bar_%02d" % i for i in range(11)]
    names += ["cell_bar_h_42", "cell_bar_h_142", "cell_lock"]
    return [bpy.data.objects[n] for n in names if n in bpy.data.objects]


def build_cell_door(preview=False, only=None):
    """牢门打开的逐帧 -> art/render/ending/cell_door/f%03d.png

        D:/blender.exe -b --python art/script/headless.py -- ending door
        D:/blender.exe -b --python art/script/headless.py -- ending door:0-5

    渲完跑 `python art/script/post_cell_anim.py`（它会一起处理这一段）。
    跟走廊过人那一段同一个规矩：**一批一批开新进程**渲。
    """
    frames = range(DOOR_N)
    if only:
        for w in only:
            if w.startswith("door:"):
                a, _, b = w.split(":", 1)[1].partition("-")
                frames = range(int(a), int(b or a) + 1)
    _cell_scene(preview)
    op_w = 1.02
    yb = Y_BARS - WALL_T / 2
    # 铰链：门洞左边那条边上。**空物体当轴**，门扇挂上去转它就行 ——
    # 挨个算每根杆绕轴转到哪儿也行，但那要自己维护 11 根的位置和朝向，
    # 挂父子关系让 Blender 算，改门宽的时候一个数都不用动。
    hinge = empty("cell_hinge", loc=(-op_w / 2, yb, 0.0))
    # **挂父子之前必须刷一次**。刚 new 出来 link 上去的物体，`matrix_world`
    # 还是没算过的（单位矩阵），拿它求逆当 parent_inverse 等于没有补偿 ——
    # 整扇门会被平移到铰链的位置去。实测：第 0 帧（角度 0，本该跟底板一模一样）
    # 跟 cell.png 差了 166 万个像素。
    bpy.context.view_layer.update()
    for o in _door_leaf():
        o.parent = hinge
        o.matrix_parent_inverse = hinge.matrix_world.inverted()
    meta = {"frames": DOOR_N, "dur": DOOR_SEC, "deg": DOOR_DEG}
    for i in frames:
        t = i / float(DOOR_N - 1)
        # 平滑加速再减速 —— 一扇沉门就是这个手感（匀速看着像自动门）
        e = t * t * (3.0 - 2.0 * t)
        hinge.rotation_euler[2] = math.radians(-DOOR_DEG * e)
        bpy.context.view_layer.update()
        render("ending/cell_door/f%03d" % i)
    sc = bpy.context.scene
    meta["size"] = [sc.render.resolution_x, sc.render.resolution_y]
    p = os.path.join(RENDER, "ending", "_cell_door.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("[cell_door] ->", p)


def build_cell_anim(preview=False, only=None):
    """牢房的动态图层：三个差分版 + 一段逐帧 + 一份坐标清单。

    `only` 可以挑（"notube" / "noexit" / "nomoon" / "meta" / "pass"），
    省略就全出。每一版都**重新搭一遍场景** —— 上一版把灯按到 0 了，
    接着渲下一版会连着关，必须从干净的场景重来。

    ## 逐帧要**分批开新进程**渲，别在一个进程里从头渲到尾

    `pass` 后面可以跟个范围：`pass:0-5` 只渲这几帧。外面拿 shell 循环
    一批一批地开 Blender：

        for i in 0 4 8 ...; do
          D:/blender.exe -b --python art/script/headless.py -- ending anim pass:$i-$((i+3))
        done

    **为什么**：同一个 Blender 进程里连着渲，**第一帧 20 秒，之后每帧四分钟**
    （2026-09-12 实测，两种写法都这样 —— 每帧重搭场景是这样，搭一次只挪人也是这样）。
    EEVEE 在长驻进程里逐帧重渲会越拖越慢。新开一个进程连启动加建屋才十几秒，
    一帧总共三十几秒 —— 比在里面耗着快七八倍。
    """
    want = set(only or []) or {"notube", "noexit", "nomoon", "pass", "meta"}
    tag = "_preview" if preview else ""
    # pass:3-7 这种写法：挑其中几帧
    frames = range(CELL_PASS_N)
    for w in list(want):
        if w.startswith("pass:"):
            want.discard(w)
            want.add("pass")
            rng = w.split(":", 1)[1]
            a, _, b = rng.partition("-")
            frames = range(int(a), int(b or a) + 1)

    for name in ("notube", "noexit", "nomoon"):
        if name not in want:
            continue
        _cell_scene(preview)
        _kill(*CELL_OFF[name])
        render("ending/cell_%s%s" % (name, tag))

    if "meta" in want or "pass" in want:
        M, g, sc, cam = _cell_scene(preview)
        _cell_anim_meta(sc, cam)

    if "pass" in want:
        # **场景只搭一次**，逐帧只把人挪一挪（见 `_walker` 里那条注释）
        M, g, sc, cam = _cell_scene(preview)
        gp = group("cell_pass")
        parts = None
        for i in frames:
            parts = _walker(M, gp, i / float(CELL_PASS_N), parts=parts)
            render("ending/cell_pass%s/f%03d" % (tag, i))


# ================================================================ 炸药
## 一捆几根：**下面三根、上面两根**。五根是"一捆"最好认的数
## —— 四根读成方阵，六根以上开始像一箱货。
TNT_R = 0.028          ## 一根多粗（米）。真雷管管径 3~5 cm，取中间
TNT_H = 0.21           ## 多长


def build_tnt(preview=False):
    """一捆炸药：红管 + 黑胶带 + 定时器 + 两根线。四样见文件头。

    ## 第一版为什么读不出来（2026-09-09 改）

    1. **两头的纸盖用了 smooth 着色**。20 边的圆柱一 smooth 就变成一个球，
       六根管子两头十二个米色球，整件东西读成"一堆蛋"。现在盖子
       `smooth=False`，而且做成**比管身细一点、往里凹**的一小段。
    2. **胶带太亮**。灰色的盒子跟管子分不开，看着像三块砖压着几根管。
       现在压到近黑，而且比管束的截面**大一圈**，才像缠上去的。
    3. **相机对着管口拍**。看不见管子有多长，也就看不出是"棒状物"。
       现在从斜前上方 3/4 拍，五根管的长度一眼可见。
    """
    reset()
    setup((200, 200) if preview else (512, 512),
          samples=24 if preview else 128, engine="EEVEE",
          transparent=True, exposure=-0.35)
    g = group("tnt")
    red = mat("m_tnt_red", (0.315, 0.042, 0.030), rough=0.86)
    cap = mat("m_tnt_cap", (0.115, 0.070, 0.045), rough=0.92)
    tape = mat("m_tnt_tape", (0.030, 0.028, 0.026), rough=0.55)
    metal = mat("m_tnt_metal", (0.115, 0.120, 0.128), rough=0.42, metal=0.85)
    lcd = mat("m_tnt_lcd", (0.03, 0.07, 0.05), rough=0.30,
              emit=(0.20, 1.0, 0.40), emit_str=9.0)
    wire_r = mat("m_tnt_wire_r", (0.42, 0.06, 0.06), rough=0.5)
    wire_b = mat("m_tnt_wire_b", (0.08, 0.11, 0.42), rough=0.5)

    d = TNT_R * 2.02
    # 下三上二。上排嵌在下排的两个凹槽里 —— 这才是"捆"起来的样子，
    # 上下对齐的话是"码"起来的。
    rows = [(-1.0, 0), (0.0, 0), (1.0, 0), (-0.5, 1), (0.5, 1)]
    for i, (cx, cz) in enumerate(rows):
        x = cx * d
        z = TNT_R + cz * (d * 0.87)
        cyl("tnt_%d" % i, r=TNT_R, h=TNT_H, loc=(x, 0.0, z), rot=(90, 0, 0),
            material=red, collection=g, verts=24)
        # 两头往里凹一小段深色 —— 雷管就是这个样子。**不 smooth**，
        # 见 docstring 第 1 条。
        for sy in (-1, 1):
            cyl("tnt_cap_%d_%d" % (i, sy), r=TNT_R * 0.86, h=0.016,
                loc=(x, sy * (TNT_H / 2.0 - 0.004), z), rot=(90, 0, 0),
                material=cap, collection=g, verts=24, smooth=False)

    # ---- 胶带：两圈，**比管束大一圈**才像缠上去的
    for sy in (-1, 1):
        box("tnt_tape_%d" % sy, (d * 1.60, 0.011, d * 1.02),
            loc=(0.0, sy * TNT_H * 0.27, d * 0.86), material=tape,
            collection=g, bevel=0.004)

    # ---- 定时器：**骑在管束顶上**，读数朝镜头。摆在管口那一头的话，
    # 从侧面看就完全看不见了。
    tz = d * 1.74 + 0.022
    box("tnt_timer", (0.048, 0.030, 0.024), loc=(0.0, -0.028, tz),
        material=metal, collection=g, bevel=0.005)
    box("tnt_lcd", (0.032, 0.004, 0.012), loc=(0.0, -0.058, tz + 0.002),
        material=lcd, collection=g)

    # ---- 两根线，从定时器搭下来钻进管束。**一红一蓝** —— 这是"炸弹"
    # 在所有人脑子里的那张图，少了它就只是一捆红管子。
    for i, (mtl, dx) in enumerate(((wire_r, -0.030), (wire_b, 0.030))):
        cyl("tnt_wire_%d" % i, r=0.0040, h=0.10,
            loc=(dx, -0.050, tz - 0.055), rot=(72, 0, 0),
            material=mtl, collection=g, verts=8)

    # 值班室是**暗**的，这件东西摆在那张桌上。灯给足了会渲成一件
    # 打光棚里的产品照，盖上去跟周围完全不搭。
    world(color=(0.05, 0.05, 0.06), strength=0.22)
    area("l_tnt_key", loc=(-0.40, -0.46, 0.52), rot=(56, 0, -38),
         size=(0.7, 0.7), energy=11.0, color=(0.98, 0.95, 0.90),
         collection=g)
    area("l_tnt_fill", loc=(0.52, -0.34, 0.24), rot=(74, 0, 50),
         size=(0.6, 0.6), energy=3.4, color=(0.58, 0.70, 0.90),
         collection=g)
    # **从侧前方拍**，不是从管口拍。
    #
    # 管子是沿 **Y** 排的（`rot=(90,0,0)`），所以相机主要偏在 **-X**
    # 那一侧才看得见它们有多长。第一版相机在 (-0.26, -0.40) —— 偏角只有
    # 33 度，等于对着管口，渲出来是五个圆饼，谁也认不出是炸药。
    # 现在 (-0.62, -0.30)：偏角 64 度，五根管的长度全在画面里。
    camera(loc=(-0.62, -0.30, 0.34), look_at=(0.0, 0.0, d * 0.80),
           focal=58.0)
    frame_all(1.22)
    render("ending/tnt_preview" if preview else "ending/tnt")


# ================================================================ 笔记本电脑
## 模型转多少度**屏幕才朝镜头**。
##
## `classic_laptop` 的朝向没有文档，只能试出来：`ending laptop_spin`
## 会把 0/45/…/315 八个角度各渲一张并排放在
## `art/render/ending/laptop_spin_*.png`，挑一个填这儿。
## 0 是这么挑出来的：屏幕和键盘同时看得见，是「一台开着的笔记本」最好认的那个姿势。
LAPTOP_ROT = 0


def build_laptop(preview=False):
    """5F 影厅里那台。**用库里的 classic_laptop** —— 它已经在这作
    好几处出现过（2F 前台、start 那间屋），同一件家具反复出现是对的。"""
    reset()
    setup((160, 160) if preview else (512, 512),
          samples=24 if preview else 128, engine="EEVEE",
          transparent=True, exposure=0.30)
    g = group("laptop")
    o = import_model("classic_laptop", loc=(0, 0, 0), rot=(0, 0, LAPTOP_ROT),
                     target_size=0.42, collection=g)
    if o is None:
        print("[ending] classic_laptop 没导进来 —— 换个模型或者查 art/lib/model/")
        return
    world(color=(0.05, 0.055, 0.065), strength=0.60)
    area("l_lap_key", loc=(-0.45, -0.50, 0.55), rot=(56, 0, -40),
         size=(0.8, 0.8), energy=34.0, color=(0.96, 0.94, 0.90),
         collection=g)
    # 屏幕那一路的冷光：这台是**开着的**（它是证据，得看得出在亮）
    area("l_lap_scr", loc=(0.02, -0.16, 0.26), rot=(74, 0, 0),
         size=(0.30, 0.20), energy=9.0, color=(0.55, 0.78, 1.0),
         collection=g)
    camera(loc=(-0.30, -0.46, 0.30), look_at=(0, 0, 0.11), focal=54.0)
    frame_all(1.12)
    render("ending/laptop_preview" if preview else "ending/laptop")


def build_laptop_spin(preview=False):
    """八个角度各渲一张，用来定 `LAPTOP_ROT`。**只是个工具**，
    出的图不进游戏。"""
    global LAPTOP_ROT
    keep = LAPTOP_ROT
    for a in range(0, 360, 45):
        LAPTOP_ROT = a
        build_laptop(preview=True)
        src = os.path.join(RENDER, "ending", "laptop_preview.png")
        dst = os.path.join(RENDER, "ending", "laptop_spin_%03d.png" % a)
        if os.path.isfile(src):
            if os.path.isfile(dst):
                os.remove(dst)
            os.rename(src, dst)
    LAPTOP_ROT = keep


JOBS = {"cell": build_cell, "anim": build_cell_anim, "door": build_cell_door,
        "tnt": build_tnt, "laptop": build_laptop,
        "laptop_spin": build_laptop_spin}


## `ending` 不点名时跑哪几样。**`laptop_spin` 不在里面** ——
## 它是定角度用的工具，八张预览图不进游戏，跟着默认跑纯属浪费。
DEFAULT_JOBS = ["cell", "tnt", "laptop"]


def build_all(only=None, preview=False):
    names = only or DEFAULT_JOBS
    for n in names:
        fn = JOBS.get(n)
        if fn is None:
            print("[ending] 不认识的活：%s（有 %s）" % (n, "/".join(JOBS)))
            continue
        print("[ending] ==== %s ====" % n)
        fn(preview=preview)


if __name__ == "__main__":
    build_all()
