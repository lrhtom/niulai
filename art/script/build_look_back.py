"""
build_look_back.py —— 回头看的那半间屋子（art/render/look_back/*.png，2048x720）

值班室背后那半间：后勤堆物间。玩家转过身看到的是一面大横窗 + 一堆杂物。
基调仍是 memory/art-style-night-campus.md「夜里的新式大学」。

**跟 build_office 的关系**：同一栋楼、同一套材质，但**是另一个 .blend**。
没有并进 build_office.py 是因为那边正在迭代闪烁 / 断电的梯子图，
两边共用一个 scene 会互相踩；尺寸常数在这里重抄了一遍（下面尺寸表有对照）。

**朝向**：cam_pano 建的全景相机固定朝 +Y，所以这间屋子是「照着背后的样子、
建在相机前面」的 —— 世界坐标里的 +Y 就是游戏里的「身后」。别照着办公室那张图
去脑补方位，这里的左右跟 office 是镜像的。

**渲出两张，因为游戏里它们是两个图层**：
    look_back/room.png     房间 + 杂物 + 窗洞（窗洞里是空的、黑的）  RGB
    look_back/window.png   只有中间那块发白的窗玻璃                  RGBA

分层的理由：游戏里 look_back 上面压了一张 100% 黑的图层（手电筒），
点一下才在中间开个透明洞。窗户本身是光源，**没手电筒也该看得见**，
所以它得画在黑图层**上面**。而窗前那堆杂物的剪影要留在窗户这一层里 ——
window 那一遍把房间设成 holdout，杂物就自动从亮面里被咬掉了。

在 Blender 里跑（或走 headless.py）：
    D:/blender.exe -b --python art/script/headless.py -- look_back
"""

import importlib
import math
import os
import random
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403


# ================================================================ 尺寸表
# HFOV / HX / CEIL / WALL_T / CAM_LOC 跟 build_office.py 保持一致 ——
# 同一个玩家、同一只眼睛、同一间屋子，换个方向看而已。
# 只有进深不同：办公室背后那面墙在 y=-2.40，这里把它拆开延伸成一间 4.5m 深的
# 堆物间，不然回头就是一堵 1.2m 外的墙，150° 广角下会糊成一片。
HFOV = 150.0
HX = 3.00           # 侧墙 |x|
CEIL = 2.78         # 层高
WALL_T = 0.16
CAM_LOC = (0.0, -1.20, 1.15)

Y_FAR = 3.30        # 远墙（窗在这上面）—— 离相机 4.50 m
Y_NEAR = -2.40      # 相机背后那面墙，基本看不到，只为封光

# 窗洞。这四个数是从**目标屏幕矩形**反推的，别随手改：
#   屏幕上要落在 2048x720 的 x 742..1306 / y 255..405，
#   即相机看过去 ±20.7° 水平、+7.7°..-3.3° 垂直。
#   lon = atan(X / 4.50)，lat = atan((Z - 1.15) / 4.50)
# 改完用 win_rect() 复核，别靠眼睛估。
WIN_HX = 1.70
WIN_Z0, WIN_Z1 = 0.89, 1.76
WIN_FRAME = 0.055   # 窗洞内圈的铝框宽度

RNG = random.Random(7)      # 定死，重跑要出一模一样的图


# ================================================================ 材质
def materials():
    M = mats_all()
    # 地坪比办公室脏一档：这是后勤区，不是给人看的
    M["floor_lb"] = mat_noise("mat_floor_lb", (0.128, 0.133, 0.140),
                              rough=0.88, scale=26.0, contrast=0.30)
    M["cardboard"] = mat_noise("mat_cardboard", (0.255, 0.170, 0.098),
                               rough=0.93, scale=42.0, contrast=0.22)
    M["chair"] = mat("mat_chair_pp", (0.048, 0.120, 0.142), rough=0.40,
                     spec=0.55)                      # 深青塑料叠椅
    M["crate"] = mat("mat_crate_pp", (0.075, 0.175, 0.200), rough=0.52,
                     spec=0.45)                      # 周转箱
    M["tarp"] = mat("mat_tarp", (0.062, 0.080, 0.095), rough=0.62, spec=0.30)
    M["bag"] = mat("mat_binbag", (0.026, 0.028, 0.031), rough=0.26, spec=0.70)
    M["cone"] = mat("mat_cone", (0.300, 0.118, 0.045), rough=0.62)
    # 窗玻璃：直接给一块过曝的自发光面。参考图里窗户是纯白的，
    # 强度要调到 AgX 之后削平成 1.0，不然剪影的对比出不来。
    M["pane"] = mat_emit("mat_win_pane", (0.88, 0.935, 1.00), 26.0)
    return M


# ================================================================ 房间外壳
def shell(M, g):
    """地、顶、四面墙。远墙分四段绕开窗洞，不做布尔（跟 build_office 一个做法）。"""
    hy = (Y_FAR - Y_NEAR) / 2.0
    cy = (Y_FAR + Y_NEAR) / 2.0

    box("floor", (HX + 0.4, hy + 0.3, 0.06), loc=(0, cy, -0.06),
        material=M["floor_lb"], collection=g)
    box("ceiling", (HX + 0.4, hy + 0.3, 0.06), loc=(0, cy, CEIL + 0.06),
        material=M["perf"], collection=g)
    box("slab", (HX + 0.4, hy + 0.3, 0.10), loc=(0, cy, CEIL + 0.26),
        material=M["concrete"], collection=g)

    for side, sx in (("L", -1), ("R", 1)):
        box("wall_%s" % side, (WALL_T / 2, hy + 0.3, CEIL / 2),
            loc=(sx * (HX + WALL_T / 2), cy, CEIL / 2),
            material=M["concrete"], collection=g)
    box("wall_near", (HX + 0.4, WALL_T / 2, CEIL / 2),
        loc=(0, Y_NEAR - WALL_T / 2, CEIL / 2), material=M["concrete"],
        collection=g)

    # 远墙 = 窗洞四周的四段
    yw = Y_FAR + WALL_T / 2
    for tag, x0, x1 in (("L", -(HX + 0.2), -WIN_HX), ("R", WIN_HX, HX + 0.2)):
        box("wall_far_%s" % tag, ((x1 - x0) / 2, WALL_T / 2, CEIL / 2),
            loc=((x0 + x1) / 2, yw, CEIL / 2), material=M["concrete"],
            collection=g)
    box("wall_far_sill", (WIN_HX, WALL_T / 2, WIN_Z0 / 2),
        loc=(0, yw, WIN_Z0 / 2), material=M["concrete"], collection=g)
    box("wall_far_head", (WIN_HX, WALL_T / 2, (CEIL - WIN_Z1) / 2),
        loc=(0, yw, WIN_Z1 + (CEIL - WIN_Z1) / 2), material=M["concrete"],
        collection=g)


def window_frame(M, g):
    """窗洞内圈：铝框一圈 + 两道竖中挺 + 窗台板。
    **这些属于「窗户口」，进 room 层** —— 跟中间那块发白的玻璃是两回事。"""
    yc = Y_FAR + WALL_T / 2
    f = WIN_FRAME
    for z in (WIN_Z0 + f / 2, WIN_Z1 - f / 2):
        box("winf_h%d" % int(z * 100), (WIN_HX, WALL_T / 2 + 0.004, f / 2),
            loc=(0, yc, z), material=M["alu_dark"], collection=g)
    for sx in (-1, 1):
        box("winf_v%d" % sx, (f / 2, WALL_T / 2 + 0.004,
                              (WIN_Z1 - WIN_Z0) / 2),
            loc=(sx * (WIN_HX - f / 2), yc, (WIN_Z0 + WIN_Z1) / 2),
            material=M["alu_dark"], collection=g)
    # 两道竖中挺，把大窗切成三格 —— 剪影里这两条竖线很关键，
    # 没有的话那块白就是一个死板的长方形
    for sx in (-1, 1):
        box("winf_mull%d" % sx, (0.028, WALL_T / 2 + 0.002,
                                 (WIN_Z1 - WIN_Z0) / 2 - f),
            loc=(sx * WIN_HX / 3.0, yc, (WIN_Z0 + WIN_Z1) / 2),
            material=M["alu_dark"], collection=g)
    # 室内一侧的窗台板
    box("win_sill", (WIN_HX + 0.06, 0.09, 0.022),
        loc=(0, Y_FAR - 0.06, WIN_Z0 - 0.012), material=M["alu"],
        collection=g, bevel=0.006)


# ================================================================ 杂物件
def _jit(a=6.0):
    return RNG.uniform(-a, a)


def _box_stack(g, M, x, y, n=3, w=0.30, d=0.24, hs=(0.24, 0.20, 0.16)):
    """纸箱堆。每层随机偏一点 —— 码得太齐就不像堆了。"""
    z = 0.0
    for i in range(n):
        h = hs[i % len(hs)]
        box("cb_%d_%d" % (int(x * 100), i),
            (w + RNG.uniform(-0.03, 0.03), d + RNG.uniform(-0.03, 0.03),
             h / 2),
            loc=(x + RNG.uniform(-0.05, 0.05), y + RNG.uniform(-0.05, 0.05),
                 z + h / 2),
            rot=(0, 0, _jit(9)), material=M["cardboard"], collection=g,
            bevel=0.008)
        z += h


def _chair_stack(g, M, x, y, n=6, yaw=0.0):
    """塑料叠椅。只有最下面那把有腿，上面的都插在下面那把里。"""
    tag = int(x * 100) + 500
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("chleg_%d_%d%d" % (tag, sx + 2, sy + 2), r=0.011, h=0.44,
                loc=(x + sx * 0.175, y + sy * 0.165, 0.22),
                material=M["steel"], collection=g, verts=8)
    for i in range(n):
        z = 0.44 + i * 0.112
        yy = y + i * 0.032
        box("chseat_%d_%d" % (tag, i), (0.215, 0.205, 0.017),
            loc=(x, yy, z), rot=(0, 0, yaw + _jit(3)),
            material=M["chair"], collection=g, bevel=0.012)
        box("chback_%d_%d" % (tag, i), (0.205, 0.016, 0.195),
            loc=(x, yy + 0.20, z + 0.20), rot=(-9, 0, yaw + _jit(3)),
            material=M["chair"], collection=g, bevel=0.012)


def _crate_stack(g, M, x, y, n=4, yaw=0.0):
    """周转箱：四面墙 + 底，空心的，边缘能透光，比实心方块耐看。"""
    tag = int(x * 100) + 900
    w, d, h = 0.185, 0.135, 0.112
    for i in range(n):
        z = i * (h * 2 - 0.020)
        yy = yaw + _jit(5)
        box("crb_%d_%d" % (tag, i), (w - 0.012, d - 0.012, 0.008),
            loc=(x, y, z + 0.008), rot=(0, 0, yy), material=M["crate"],
            collection=g)
        for k, (sx, sy) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
            box("crw_%d_%d_%d" % (tag, i, k),
                (0.010 if sx else w, d if sx else 0.010, h),
                loc=(x + sx * w, y + sy * d, z + h),
                rot=(0, 0, yy), material=M["crate"], collection=g)


def _pallets(g, M, x, y, n=4, yaw=0.0):
    """木托盘堆。三根横档 + 五块面板。"""
    tag = int(x * 100) + 1300
    for i in range(n):
        z = i * 0.145
        for k in range(3):
            box("plb_%d_%d_%d" % (tag, i, k), (0.55, 0.055, 0.035),
                loc=(x, y - 0.44 + k * 0.44, z + 0.035), rot=(0, 0, yaw),
                material=M["ply"], collection=g)
        for k in range(5):
            box("plt_%d_%d_%d" % (tag, i, k), (0.55, 0.055, 0.010),
                loc=(x, y - 0.44 + k * 0.22, z + 0.080), rot=(0, 0, yaw),
                material=M["ply"], collection=g)


def _ladder(g, M, x, y, lean=16.0, h=2.05, yaw=0.0):
    """人字梯折起来靠墙。lean 是往墙上倒的角度。"""
    tag = int(x * 100) + 1700
    s, c = math.sin(math.radians(lean)), math.cos(math.radians(lean))
    for sx in (-1, 1):
        box("ldr_%d_%d" % (tag, sx + 2), (0.022, 0.020, h / 2),
            loc=(x + sx * 0.20, y + s * h / 2, c * h / 2),
            rot=(-lean, 0, yaw), material=M["alu"], collection=g)
    for k in range(6):
        t = 0.16 + k * 0.32
        box("ldrg_%d_%d" % (tag, k), (0.20, 0.035, 0.008),
            loc=(x, y + s * t, c * t),
            rot=(-lean, 0, yaw), material=M["alu"], collection=g)


def _drum(g, M, x, y, r=0.40, w=0.30):
    """电缆盘，侧躺着。轴朝 X，所以圆盘正对相机 —— 剪影里是个大圆。"""
    tag = int(x * 100) + 2100
    for sx in (-1, 1):
        cyl("drmd_%d_%d" % (tag, sx + 2), r=r, h=0.032, rot=(0, 90, 0),
            loc=(x + sx * w, y, r), material=M["ply"], collection=g, verts=28)
    cyl("drmh_%d" % tag, r=r * 0.42, h=w * 2 - 0.03, rot=(0, 90, 0),
        loc=(x, y, r), material=M["black"], collection=g, verts=20)


def _roll(g, M, x, y, ln=2.0, lean=13.0, r=0.135, yaw=0.0):
    """卷起来的地毯/防尘布靠墙立着。会从窗户上切过去，剪影很好使。"""
    s, c = math.sin(math.radians(lean)), math.cos(math.radians(lean))
    cyl("roll_%d" % int(x * 100), r=r, h=ln,
        loc=(x, y + s * ln / 2, c * ln / 2),
        rot=(-lean, 0, yaw), material=M["tarp"], collection=g, verts=14)


def _broom(g, M, x, y, ln=1.60, lean=12.0, yaw=0.0):
    """扫帚靠墙。就是一根细杆 + 一撮毛，专门在窗户那块白上划一条竖线。"""
    s_, c_ = math.sin(math.radians(lean)), math.cos(math.radians(lean))
    tag = int(x * 100) + 4100
    cyl("brm_%d" % tag, r=0.016, h=ln, loc=(x, y + s_ * ln / 2, c_ * ln / 2),
        rot=(-lean, 0, yaw), material=M["ply"], collection=g, verts=8)
    box("brmh_%d" % tag, (0.135, 0.035, 0.045), loc=(x, y + 0.02, 0.045),
        rot=(-lean, 0, yaw), material=M["bag"], collection=g)


def _sheet(g, M, x, y, w=0.72, h=1.85, lean=11.0, yaw=0.0, n=3):
    """几张胶合板叠着靠墙。"""
    tag = int(x * 100) + 2500
    s, c = math.sin(math.radians(lean)), math.cos(math.radians(lean))
    for i in range(n):
        box("sht_%d_%d" % (tag, i), (w / 2, 0.009, h / 2),
            loc=(x + i * 0.012, y + s * h / 2 + i * 0.030, c * h / 2),
            rot=(-lean, 0, yaw), material=M["ply"], collection=g)


def _bags(g, M, x, y, n=3):
    """垃圾袋。压扁的球，随手扔的。"""
    tag = int(x * 100) + 2900
    for i in range(n):
        sphere("bag_%d_%d" % (tag, i), r=0.26,
               loc=(x + RNG.uniform(-0.30, 0.30),
                    y + RNG.uniform(-0.26, 0.26), 0.19),
               scale=(1.0, 0.92, 0.74), material=M["bag"], collection=g,
               segments=18, rings=10)


def _traffic_cone(g, M, x, y):
    tag = int(x * 100) + 3300
    box("cnb_%d" % tag, (0.16, 0.16, 0.015), loc=(x, y, 0.015),
        material=M["cone"], collection=g)
    cone("cn_%d" % tag, r1=0.135, r2=0.028, h=0.52, loc=(x, y, 0.29),
         material=M["cone"], collection=g)


def _mop_bucket(g, M, x, y):
    tag = int(x * 100) + 3700
    cyl("bkt_%d" % tag, r=0.19, h=0.30, loc=(x, y, 0.15),
        material=M["crate"], collection=g, verts=18)
    cyl("bktr_%d" % tag, r=0.20, h=0.02, loc=(x, y, 0.30),
        material=M["black"], collection=g, verts=18)
    cyl("mop_%d" % tag, r=0.016, h=1.32, rot=(-14, 0, 20),
        loc=(x + 0.06, y + 0.16, 0.64), material=M["alu"], collection=g,
        verts=8)


def clutter(M, g):
    """一堆杂物。

    **铁律：窗户上不许有任何遮挡**（2026-08-27 用户令）。参考图里那块白是干净的，
    杂物一旦切进去，剪影会把"看不清外面"这件事变成"看得见轮廓"，恐怖感就散了。

    所以摆位只有两个合法区：
      · 侧区 —— 投影落在窗洞左右两侧（离相机越近，需要的 |x| 越小，
        窗边界在世界坐标里是 |x| = 0.377 * (y + 1.20)）
      · 中区 —— 投影落在窗台线以下，即 z < 1.15 - 0.0575 * (y + 1.20)
    别靠眼睛估，摆完跑 check_clear() 让它自己算。
    """
    # ---- 左区：高的东西全堆这边
    shelving(g, dict(M, paper=M["cardboard"]),
             (-2.35, 2.90, 0.0), w=1.20, d=0.42, h=2.05, tiers=5)
    # 胶合板靠在货架前面。原来摆在 x=-1.95 宽 0.78，右边缘投影到 748，
    # 正好戳进窗洞左沿（741）—— check_clear 抓到的就是这两块。
    _sheet(g, M, -2.30, 2.42, w=0.60, h=1.90, lean=11)
    _broom(g, M, -1.88, 2.32, ln=1.62, lean=12)
    _chair_stack(g, M, -2.20, 1.75, n=6, yaw=-7)
    _ladder(g, M, -2.70, 1.05, lean=15, h=2.05, yaw=4)
    _traffic_cone(g, M, -1.62, 0.55)
    bins(g, M, (-2.78, -0.15, 0.0), n=3)

    # ---- 右区
    lockers(g, M, 2.82, 1.30, 2.90, axis="x", h=1.85, mat_key="alu_dark")
    _chair_stack(g, M, 2.05, 2.30, n=5, yaw=5)
    _roll(g, M, 2.55, 2.35, ln=2.05, lean=13)
    _drum(g, M, 1.90, 2.05)
    _pallets(g, M, 1.98, 1.28, n=4, yaw=8)
    _mop_bucket(g, M, 1.52, 0.28)
    _bags(g, M, 2.58, 0.55, n=3)
    extinguisher(g, M, (2.86, -0.55, 0.0))

    # ---- 中区：一律压在窗台线以下，最高的那摞周转箱 0.82，线在 0.91
    _box_stack(g, M, -0.44, 2.98, n=3)
    _crate_stack(g, M, 0.55, 2.90, n=4, yaw=-9)
    _crate_stack(g, M, -0.95, 2.86, n=3, yaw=6)
    _box_stack(g, M, 1.05, 2.58, n=2, w=0.26, d=0.22)
    _crate_stack(g, M, -0.15, 1.15, n=2, yaw=14)
    _bags(g, M, 1.15, 1.75, n=2)
    # 近处这两件是给画面下沿收边用的，别堆高 —— 越靠近相机，
    # 窗台线换算成世界高度反而越高，但堆高了会显得比整间屋子还大
    _box_stack(g, M, 0.62, 0.80, n=1, w=0.30, d=0.26)
    _traffic_cone(g, M, -0.34, 0.24)

    # ---- 地上的零碎：几块摊平的纸板，让地面别那么干净
    for i in range(5):
        box("flat%d" % i,
            (RNG.uniform(0.22, 0.40), RNG.uniform(0.16, 0.30), 0.006),
            loc=(RNG.uniform(-2.3, 2.3), RNG.uniform(0.2, 2.6), 0.006),
            rot=(0, 0, RNG.uniform(0, 180)), material=M["cardboard"],
            collection=g)

    # ---- 顶上的裸管线：把画面上边压住，不然天花板是一片空白。
    # 它在窗户上沿之上（投影 y≈122，窗顶 261），不算遮挡。
    ceiling_services(g, M, y0=-0.6, y1=3.1, x=-1.05, z=2.56, n_pipe=3, side=1)


def check_clear(g_clutter, pad=4):
    """把每个杂物的包围盒八个角投到屏幕上，看有没有戳进窗洞矩形。

    包围盒是**外接**的，所以这个检查偏保守 —— 报出来的不一定真挡着，
    但没报出来的一定不挡。摆完杂物必跑，别靠眼睛看渲染图。
    返回 [(物体名, 侵入矩形), ...]，空列表 = 干净。
    """
    win = win_rect()
    x0, x1 = win["x"] + pad, win["right"] - pad
    y0, y1 = win["y"] + pad, win["bot"] - pad
    bad = []
    for o in g_clutter.all_objects:
        if o.type != "MESH":
            continue
        pts = [project_px_pano(o.matrix_world @ Vector(c)) for c in o.bound_box]
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        if max(xs) > x0 and min(xs) < x1 and max(ys) > y0 and min(ys) < y1:
            bad.append((o.name, (round(min(xs)), round(min(ys)),
                                 round(max(xs)), round(max(ys)))))
    return bad


# ================================================================ 灯光 / 玻璃
def pane(M, g):
    """中间那块发白的玻璃 —— 单独一个 collection，它就是「窗户」图层。"""
    plane("win_pane", (WIN_HX - WIN_FRAME, (WIN_Z1 - WIN_Z0) / 2 - WIN_FRAME),
          loc=(0, Y_FAR + WALL_T - 0.012, (WIN_Z0 + WIN_Z1) / 2),
          rot=(90, 0, 0), material=M["pane"], collection=g)


def lights(M, g):
    """三种光都要在场（见 art-style-night-campus）：
    窗外冷白 = 主光兼背光，路灯橙 = 窗台下沿一点溢色，应急绿 = 唯一的室内灯。"""
    area("win_key", loc=(0, Y_FAR + 0.55, (WIN_Z0 + WIN_Z1) / 2),
         rot=(90, 0, 0), size=(WIN_HX * 2, WIN_Z1 - WIN_Z0),
         energy=340.0, color=(0.86, 0.92, 1.00), spread=140.0, collection=g)
    area("win_fill", loc=(0, Y_FAR + 1.30, 2.30), rot=(74, 0, 0),
         size=(5.0, 2.0), energy=90.0, color=(0.80, 0.88, 1.00),
         spread=170.0, collection=g)
    area("street_spill", loc=(-1.40, Y_FAR + 0.90, 0.35), rot=(96, 0, -22),
         size=(2.4, 0.8), energy=48.0, color=P["street"], spread=120.0,
         collection=g)
    exit_sign(g, M, loc=(2.86, 1.30, 2.24), rot=(0, 0, 90), energy=11.0,
              lights_collection=g)


def flash(g):
    """相机位上的补光 —— room.png 是给手电筒那个洞照出来的，
    光就得从玩家眼睛的位置打出去，不然洞里露出来的明暗方向是错的。"""
    spot("flash_key", loc=(CAM_LOC[0], CAM_LOC[1] - 0.10, CAM_LOC[2]),
         rot=(90, 0, 0), energy=190.0, color=(0.90, 0.94, 1.00),
         angle=118.0, blend=0.75, radius=0.22, collection=g)
    point("flash_fill", loc=(0.0, CAM_LOC[1] + 0.60, 1.55), energy=16.0,
          color=(0.78, 0.86, 0.95), radius=0.9, collection=g)


# ================================================================ 组装
def build(samples=64):
    reset()
    setup("office", samples=samples, engine="CYCLES", exposure=-1.05)
    world((0.005, 0.007, 0.009), 0.06)      # 堆物间没有别的光，环境压到近黑

    M = materials()

    g_room = group("room")
    shell(M, g_room)
    window_frame(M, g_room)

    # 杂物单独一个 collection：check_clear 只该查它，
    # 墙和窗框本来就贴着窗洞边，混在一起查会一直误报。
    g_clutter = group("clutter")
    clutter(M, g_clutter)

    g_glass = group("glass")
    pane(M, g_glass)

    g_light = group("lights")
    lights(M, g_light)

    g_flash = group("flash")
    flash(g_flash)

    cam = cam_pano(loc=CAM_LOC, hfov=HFOV)
    return dict(room=g_room, clutter=g_clutter, glass=g_glass,
                lights=g_light, flash=g_flash, cam=cam, M=M)


def win_rect():
    """窗洞在 2048x720 上的实际像素矩形。改了尺寸表就跑这个复核。"""
    pts = [(x, Y_FAR, z) for x in (-WIN_HX, WIN_HX)
           for z in (WIN_Z0, WIN_Z1)]
    return rect_px_pano(pts)


# ================================================================ 渲染
def _holdout(collection, on):
    for o in collection.all_objects:
        if hasattr(o, "is_holdout"):
            o.is_holdout = on


def _alpha(on):
    sc = bpy.context.scene
    sc.render.film_transparent = on
    sc.render.image_settings.color_mode = "RGBA" if on else "RGB"


def render_all(samples=64, save=True, tag=""):
    S = build(samples=samples)
    print("[look_back] 窗洞像素矩形:", win_rect())

    # 窗户不许被挡（用户令）。摆错了在这儿就报出来，别等渲完 90 秒才发现。
    bad = check_clear(S["clutter"])
    if bad:
        print("[look_back] !! 有东西挡到窗户了:")
        for name, box_px in bad:
            print("    ", name, box_px)
    else:
        print("[look_back] 窗户干净，无遮挡")

    solids = [S["room"], S["clutter"]]

    # ---- 房间层：窗玻璃藏掉（窗洞里是空的），但**灯留着** ——
    # 那块光板才是照亮杂物的背光，藏掉玻璃只是不画那块白。
    show(S["glass"], False)
    for g in solids:
        _holdout(g, False)
    _alpha(False)
    render("look_back/room" + tag)

    # ---- 窗户层：只留玻璃，实体全设成 holdout。窗户本来就没遮挡，
    # 这一步现在只是把窗洞的边界咬干净（窗框/墙的内圈）。
    show(S["glass"], True)
    for g in solids:
        _holdout(g, True)
    _alpha(True)
    render("look_back/window" + tag)
    for g in solids:
        _holdout(g, False)

    if save:
        show(S["glass"], True)
        save_blend("office/look_back")
    return S


if __name__ == "__main__":
    render_all()
