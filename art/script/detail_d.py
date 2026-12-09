"""detail_d.py —— 细节层：cam05 后厨 / cam10 储藏室


## 这个文件是干什么的

2026-08-29 用户令：「给 11 个监控房间加细节、纹理优化，**但不要改变大致
布局**」。于是划了一条线：

    build_cam.py   = 布局。房间尺寸、相机位、角色槽位、灯带节奏、大件家具。
    detail_*.py    = 细节。插座、告示板、烟感、喷淋、踢脚线、地上的纸……

build_cam.py 每间屋在 three_light() 之前会调一次
`detail("<房间名>", g, gl, M, W=..., D=..., H=...)`，转发到本文件 HOOKS
里的同名函数。想回到没细节的版本，把 build_cam.DETAIL_MODULES 清空即可。

## 硬约束（会真的影响玩法，不是美术洁癖）

build_char.py 是拿 `build_cam.ROOMS[name]()` **重建同一个场景**、再把角色
摆进去渲的（build_char.SCENES）。所以往房间里加东西 = 真的可能把角色埋进
柜子里、或者挡在角色和摄像头之间。加完必须跑回归：

    D:/blender.exe -b --python art/script/_slotguard.py -- d cam05_kitchen cam10_storage
    python art/script/_slotguard.py baseline d

判据是「没有哪个槽位比 baseline 更糟」。**cam05 的 baseline 是全清的**
（两个槽位既没被占位也没被遮挡），所以这间屋一点余量都没有：任何新物件
只要碰到相机→落位点那几条射线就是回归失败。cam10 相反，三个落位本来就被
货架挡着（储藏室就该能藏人），只要别挡得更多就行。

## 这两间屋子的取景（2026-08-29 用探针实测，别再靠猜坐标）

cam05 后厨，相机 (3.5,-2.9,2.95) → (-1.6,2.0,0.9)，18mm：
    左墙 x=-4      → 画面 px 0..590，py 140..515
    后墙 y=3.25    → 画面 px 590..1280，py 150..604
    抽油烟罩       → px 515..820, py 210..320（挡住后墙左半截）
    冷藏柜         → px 1120..1250（已经在暗角里了，别在它上面下重本）
    **后墙 x 0.2~2.8 那一段是全画面最大的一片空白瓷砖** —— 洗涤池摆这儿。
    两个角色落位 (-1.0,1.0)/(1.4,1.2) 的净空都在 y<1.8，
    所以贴着后墙 (y>2.5) 放东西天然安全。

cam10 储藏室，相机 (-3.2,-4.0,3.05) → (1.6,2.6,0.9)，17mm：
    后墙 y=4.5     → px 113..675，但 z<2.1 全被货架挡死，只有上面那条
                     ~py 165..270 的带子看得见 —— 所以墙上的东西必须挂高。
    近排货架 y=-1.6 的**正面 (y=-1.875) 横跨 px 30..1046**，是这间屋
                     可视面积最大的一个面，标签/挡杆/纸箱贴纸全往这儿放。
    远排货架 y=+1.6 基本被近排挡住，只在 x∈(-1.45,-0.95)/(0.95,1.45)
                     两条竖缝和货架顶上露出来。
    顶层层板 z=2.33 现在是空的，而且从 3.05 米高的机位看下去一览无余
                     —— 单位面积收益最高的地方。

## 可用的构件

见 art/script/_kit.py 末尾「细节层构件」那一段：
    skirting / socket_plate / fire_alarm / sanitiser / wall_clock /
    emergency_light / smoke_detector / sprinkler / ac_diffuser /
    ceiling_speaker / dome_cam / cable_drop / notice_board / poster /
    wall_vent / radiator / floor_tape / paper_scatter / chair_stack /
    mop_set / wall_pipe
外加原有的 signage / extinguisher / bins / whiteboard / import_model …

本文件自己的私有构件（下划线开头）一律**只在这里**用：_kit.py 别人在同时
改，往里加东西会撞车。
"""

import math
import random

import _kit
from _kit import *          # noqa: F403

# _kit 里这几个工具是下划线开头的，`import *` 带不过来，手动接一下。
_wall = _kit._wall
_aim = _kit._aim


# ================================================================ 私有构件
# 尺寸约定：本段所有函数的 w/d/h 都是**全尺寸**（米），内部自己除 2 再喂给
# box()。跟 _kit 的半尺寸约定不一样是故意的 —— 这里描述的是"一个 1.8 米长
# 的水槽"，写全尺寸不容易错。

def _plate(g, M, loc, rot=(0, 0, 0), w=0.20, h=0.14, key="paper", t=0.003,
           out=0.004, name="plate"):
    """贴在墙/柜门/纸箱上的一张平板：记录表、标签、贴纸。
    t 给 3 毫米而不是 1 毫米 —— 1 毫米的板在 EEVEE 里会跟底面打架闪烁。"""
    box(name, (w / 2, t, h / 2), loc=_wall(loc, rot, 0.0, out=out), rot=rot,
        material=M[key], collection=g)


def _wall_shelf(g, M, loc, rot=(0, 0, 0), w=1.40, d=0.28, name="wsh"):
    """壁挂不锈钢层板 + 两个托架。
    比"墙上一根挂杆"值钱得多：挂杆 30 毫米在 1280x720 上只有 2~3 像素，
    抗锯齿会把它糊成一道脏痕；层板是个面，怎么看都还在。"""
    box(name, (w / 2, d / 2, 0.010), loc=_wall(loc, rot, 0.0, out=d / 2),
        rot=rot, material=M["steel"], collection=g)
    for i, du in enumerate((-w / 2 + 0.12, w / 2 - 0.12)):
        box("%s_br%d" % (name, i), (0.014, d / 2 - 0.02, 0.055),
            loc=_wall(loc, rot, du, out=d / 2 - 0.02, v=-0.062), rot=rot,
            material=M["steel"], collection=g)


def _tray_stack(g, M, loc, n=5, w=0.44, d=0.32, rot=0.0, key="alu",
                name="trays"):
    """一摞托盘/烤盘。每层错开一点点，摞得太齐就像一块实心板。"""
    x, y, z = loc
    for i in range(n):
        box("%s%d" % (name, i), (w / 2, d / 2, 0.009),
            loc=(x + i * 0.006, y - i * 0.004, z + 0.010 + i * 0.020),
            rot=(0, 0, rot + i * 1.4), material=M[key], collection=g)


def _trolley(g, M, loc, rot=0.0, w=0.92, d=0.56, name="trly"):
    """两层不锈钢餐车 / 平板推车。
    立柱做 44 毫米：再细在 1280x720 上就只剩一条脏痕。"""
    x, y, z = loc
    for i, zz in enumerate((0.30, 0.86)):
        box("%s_t%d" % (name, i), (w / 2, d / 2, 0.011),
            loc=(x, y, z + zz), rot=(0, 0, rot), material=M["steel"],
            collection=g)
    posts = ((-w / 2 + 0.05, -d / 2 + 0.05), (w / 2 - 0.05, -d / 2 + 0.05),
             (-w / 2 + 0.05, d / 2 - 0.05), (w / 2 - 0.05, d / 2 - 0.05))
    for i, (u, v) in enumerate(posts):
        du, dv = _kit._rot2(u, v, rot)
        cyl("%s_p%d" % (name, i), r=0.022, h=0.90,
            loc=(x + du, y + dv, z + 0.47), material=M["steel"],
            collection=g, verts=10)
        cyl("%s_c%d" % (name, i), r=0.040, h=0.030, rot=(90, 0, rot),
            loc=(x + du, y + dv, z + 0.032), material=M["plastic_d"],
            collection=g, verts=10)
    # 推手：一根横杆，车尾那头
    du, dv = _kit._rot2(0.0, -d / 2 + 0.05, rot)
    cyl(name + "_h", r=0.020, h=w - 0.10, rot=(0, 90, rot),
        loc=(x + du, y + dv, z + 1.00), material=M["steel"], collection=g,
        verts=10)


def _pedal_bin(g, M, loc, r=0.19, h=0.62, rot=0.0, name="pbin"):
    """带脚踏的不锈钢厨余桶。踏板那一小块是它和普通垃圾桶唯一的区别。"""
    x, y, z = loc
    cyl(name, r=r, h=h, loc=(x, y, z + h / 2), material=M["steel"],
        collection=g, verts=18)
    cyl(name + "_lid", r=r + 0.012, h=0.035, loc=(x, y, z + h + 0.018),
        material=M["steel"], collection=g, verts=18)
    du, dv = _kit._rot2(0.0, -r - 0.03, rot)
    box(name + "_pd", (0.11, 0.045, 0.014), loc=(x + du, y + dv, z + 0.055),
        rot=(0, 0, rot), material=M["alu_dark"], collection=g)
    box(name + "_pl", (0.020, 0.020, 0.055), loc=(x + du * 0.4, y + dv * 0.4,
                                                  z + 0.055),
        rot=(0, 0, rot), material=M["alu_dark"], collection=g)


def _sink(g, M, cx, y_wall, w=1.75, d=0.70, h=0.90, name="sink"):
    """双槽洗涤池，靠 +Y 墙。

    台面**不做整块板再挖洞**（EEVEE 里没法布尔，挖不动），而是拆成
    前后左右四条边框 + 中间一条隔断，中间的空洞里各放一个下沉 2 厘米的
    深色槽体 —— 边框和槽体不相交，天生没有 z-fighting，远看就是两个池子。
    """
    cy = y_wall - d / 2
    rim, wall_t = 0.075, 0.055                      # 边框宽 / 侧边宽
    ztop = h
    # 四边框 + 中隔断
    box(name + "_rf", (w / 2, rim / 2, 0.020), loc=(cx, cy - d / 2 + rim / 2,
                                                    ztop - 0.020),
        material=M["steel"], collection=g)
    box(name + "_rb", (w / 2, rim / 2, 0.020), loc=(cx, cy + d / 2 - rim / 2,
                                                    ztop - 0.020),
        material=M["steel"], collection=g)
    for sx in (-1, 1):
        box(name + "_re%d" % sx, (wall_t / 2, d / 2, 0.020),
            loc=(cx + sx * (w / 2 - wall_t / 2), cy, ztop - 0.020),
            material=M["steel"], collection=g)
    box(name + "_rm", (0.040, d / 2, 0.020), loc=(cx, cy, ztop - 0.020),
        material=M["steel"], collection=g)
    # 两个槽体：顶面比边框低 25 毫米
    bw = (w - 2 * wall_t - 0.08) / 2.0
    for i, sx in enumerate((-1, 1)):
        bxx = cx + sx * (0.04 + bw / 2)
        box("%s_bowl%d" % (name, i), (bw / 2 - 0.006, d / 2 - rim - 0.006,
                                      0.105),
            loc=(bxx, cy, ztop - 0.150), material=M["alu_dark"], collection=g)
    # 挡水板：厨房水槽后面必须有，而且它是块竖着的不锈钢，能把灯带反射出来
    box(name + "_sb", (w / 2, 0.012, 0.115), loc=(cx, y_wall - 0.014,
                                                  ztop + 0.095),
        material=M["steel"], collection=g)
    # 柜体：四条腿 + 一层下层板（下层板上再堆点东西，才不像个模型）
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("%s_lg%d%d" % (name, sx, sy), (0.026, 0.026, (h - 0.04) / 2),
                loc=(cx + sx * (w / 2 - 0.07), cy + sy * (d / 2 - 0.07),
                     (h - 0.04) / 2), material=M["steel"], collection=g)
    box(name + "_us", (w / 2 - 0.05, d / 2 - 0.05, 0.010), loc=(cx, cy, 0.26),
        material=M["steel"], collection=g)
    # 混合龙头：立管 + 鹅颈 + 手柄。管径 48 毫米（后墙那一带 ~105 px/米，
    # 再细就不到 4 像素了）
    tx, ty = cx - 0.02, y_wall - 0.13
    cyl(name + "_tp", r=0.024, h=0.34, loc=(tx, ty, ztop + 0.19),
        material=M["steel"], collection=g, verts=12)
    cyl(name + "_ta", r=0.021, h=0.30, rot=(90, 0, 0),
        loc=(tx, ty - 0.15, ztop + 0.355), material=M["steel"], collection=g,
        verts=12)
    cyl(name + "_ts", r=0.021, h=0.07, loc=(tx, ty - 0.29, ztop + 0.325),
        material=M["steel"], collection=g, verts=12)
    box(name + "_th", (0.018, 0.075, 0.016), loc=(tx + 0.06, ty - 0.03,
                                                  ztop + 0.30),
        rot=(0, 0, -18), material=M["steel"], collection=g)


def _floor_gully(g, M, x0, x1, y, w=0.16, name="gully"):
    """地面排水沟：深色沟槽 + 两条不锈钢边框 + 横向格栅条。
    后厨没有地漏是最露馅的一件事，而且这条亮边能在地砖上拉出一道横线，
    正好把空荡荡的地面切开。"""
    L = x1 - x0
    cxx = (x0 + x1) / 2.0
    box(name + "_pit", (L / 2, w / 2 - 0.028, 0.006), loc=(cxx, y, 0.004),
        material=M["alu_dark"], collection=g)
    for sy in (-1, 1):
        box("%s_e%d" % (name, sy), (L / 2, 0.028, 0.008),
            loc=(cxx, y + sy * (w / 2 - 0.028), 0.008), material=M["steel"],
            collection=g)
    n = max(2, int(L / 0.13))
    for i in range(n):
        box("%s_b%d" % (name, i), (0.022, w / 2 - 0.030, 0.007),
            loc=(x0 + (i + 0.5) * (L / n), y, 0.008), material=M["steel"],
            collection=g)


def _floor_mat(g, M, loc, w=2.2, d=0.65, rot=0.0, name="mat"):
    """防滑地垫。厚 16 毫米、带一圈斜边 —— 平贴的一块黑板在 CCTV 图上
    会被当成影子，有厚度才像个物件。"""
    x, y = loc[0], loc[1]
    box(name, (w / 2, d / 2, 0.008), loc=(x, y, 0.008), rot=(0, 0, rot),
        material=M["rubber"], collection=g, bevel=0.010)


def _jar(g, M, loc, r=0.042, h=0.13, key="glass_dark", name="jar"):
    """调料罐：罐体 + 深色盖。"""
    x, y, z = loc
    cyl(name, r=r, h=h, loc=(x, y, z + h / 2), material=M[key], collection=g,
        verts=12)
    cyl(name + "_c", r=r + 0.004, h=0.022, loc=(x, y, z + h + 0.008),
        material=M["plastic_d"], collection=g, verts=12)


def _fire_blanket(g, M, loc, rot=(0, 0, 0), name="fbl"):
    """消防毯。整面白瓷砖墙上唯一的一块红 —— 后厨必须有，而且它值这个位置。"""
    box(name, (0.105, 0.045, 0.145), loc=loc, rot=rot, material=M["red"],
        collection=g, bevel=0.010)
    _plate(g, M, loc, rot, w=0.13, h=0.075, key="white", out=0.048,
           name=name + "_lb")
    box(name + "_tab", (0.030, 0.010, 0.055),
        loc=_wall(loc, rot, 0.0, out=0.040, v=-0.175), rot=rot,
        material=M["white"], collection=g)


def _fly_killer(g, M, loc, rot=(0, 0, 0), name="flk"):
    """灭蝇灯。**不点亮** —— 它本来该是一片紫蓝色的光，
    在这间屋里加一盏新光源等于把美术定的三光对撞改成四光。
    熄着的灯管 + 穿孔栅格照样一眼认得出是什么。"""
    box(name, (0.235, 0.055, 0.115), loc=loc, rot=rot, material=M["alu"],
        collection=g, bevel=0.008)
    box(name + "_gr", (0.205, 0.012, 0.090), loc=_wall(loc, rot, 0, out=0.062),
        rot=rot, material=M["perf"], collection=g)
    for dv in (-0.035, 0.035):
        cyl("%s_t%d" % (name, int(dv * 1000)), r=0.016, h=0.36,
            rot=(0, 90, rot[2]), loc=_wall(loc, rot, 0.0, out=0.035, v=dv),
            material=M["white"], collection=g, verts=10)


def _roll(g, M, loc, r=0.105, L=1.85, rot=0.0, lean=15.0, key="felt",
          name="roll"):
    """卷起来靠着的地毯/横幅。储藏室的角落没有这个就不像储藏室。"""
    x, y, z = loc
    a = math.radians(lean)
    cyl(name, r=r, h=L, rot=(math.degrees(a), 0, rot),
        loc=(x + math.sin(a) * L / 2 * math.sin(math.radians(rot)),
             y - math.sin(a) * L / 2 * math.cos(math.radians(rot)),
             z + math.cos(a) * L / 2), material=M[key], collection=g, verts=14)
    cyl(name + "_b", r=r * 0.55, h=L * 0.98, rot=(math.degrees(a), 0, rot),
        loc=(x + math.sin(a) * L / 2 * math.sin(math.radians(rot)),
             y - math.sin(a) * L / 2 * math.cos(math.radians(rot)),
             z + math.cos(a) * L / 2), material=M["plastic_d"], collection=g,
        verts=10)


def _dust_sheet(g, M, cx, cy, z, w=1.90, d=0.55, drop=0.34, seed=9,
                name="sheet"):
    """罩在货架顶层上的防尘布。

    两件事是刻意的：
    1) 裙边拆成 7 段、每段落差和倾角都不同 —— 布的**下沿必须是波浪线**。
       整整齐齐一条直边在 CCTV 图上就是"一块板"，那还不如不罩。
    2) 颜色试过三档，最后落在自建的 mat_d_canvas(0.26)：
       white(0.62) / paper(0.44) 都不行 —— 这块布正好在唯一亮着的那条
       灯带 (x=0) 正下方，是全屋最亮的位置，过一遍 post_cam 的
       gain=1.18 之后直接烧成一团白斑；felt(0.13) 又反过来糊进背景没影了。

    ## 试过但否掉的：整幅垂到底的防尘布
    一度想用一块从层板垂下来、罩住整格货位的布去打断"白格子墙"。渲出来
    不行：**平行于镜头的一大片布，无论调成什么亮度都读成一块板**，
    深色像货架塌了个洞、中灰像立了扇柜门，而且它还把原本有层次的
    货架结构整片吃掉。要打断白格子得靠**小而多的非矩形剪影**
    （敞口纸箱的翻盖、抽出来一半的箱子、压在箱子上的零碎），
    不是靠盖一块布。布只在"搭在顶上、有厚度、看得见起伏"时才成立。
    """
    rng = random.Random(seed)
    canvas = mat("mat_d_canvas", (0.258, 0.266, 0.250), rough=0.90)
    box(name, (w / 2, d / 2, 0.008), loc=(cx, cy, z + 0.032),
        material=canvas, collection=g)
    n = 7
    seg = w / n
    for i in range(n):
        u = -w / 2 + (i + 0.5) * seg
        dp = drop * rng.uniform(0.45, 1.0)
        box("%s_f%d" % (name, i), (seg / 2 + 0.006, 0.014, dp / 2),
            loc=(cx + u, cy - d / 2 - 0.004 + rng.uniform(-0.01, 0.01),
                 z + 0.030 - dp / 2),
            rot=(rng.uniform(-7, -1), rng.uniform(-3, 3), 0),
            material=canvas, collection=g)
    # 两头也垂一点，不然侧面看是切齐的
    for sx in (-1, 1):
        dp = drop * rng.uniform(0.35, 0.6)
        box("%s_e%d" % (name, sx), (0.012, d / 2 - 0.02, dp / 2),
            loc=(cx + sx * (w / 2 + 0.004), cy, z + 0.030 - dp / 2),
            rot=(0, sx * rng.uniform(1, 5), 0), material=canvas,
            collection=g)


def _open_flaps(g, M, cx, cy, ztop, w=0.50, d=0.44, rz=0.0, seed=3,
                name="flap"):
    """把一只纸箱的四片翻盖支起来。

    整面白格子墙上，"开着口的箱子"是最便宜的一个非矩形剪影：四片板各歪
    各的，从这个俯视机位一眼就看得出那只箱子是敞着的、有人翻过。
    """
    rng = random.Random(seed)
    for i, (su, sv) in enumerate(((0, 1), (0, -1), (1, 0), (-1, 0))):
        long_x = su == 0
        hw = (w / 2 if long_x else 0.008)
        hd = (0.008 if long_x else d / 2)
        hh = (d if long_x else w) * 0.24
        du, dv = _kit._rot2(su * (w / 2 - 0.01), sv * (d / 2 - 0.01), rz)
        lean = rng.uniform(14, 30)
        box("%s%d" % (name, i), (hw, hd, hh),
            loc=(cx + du, cy + dv, ztop + hh * 0.92),
            rot=(-sv * lean if long_x else 0.0,
                 su * lean if not long_x else 0.0, rz),
            material=M["paper"], collection=g)


def _carton_mat():
    """比 _kit 那只 mat_paper 更旧更暗的纸箱色。

    **不能去改 mat_paper 本身** —— 它是 mats_all() 里的公共材质，
    别的房间（还有别人正在改的 detail_*）也在用，改了会连锁污染。
    自己起一个新名字最安全。"""
    return mat("mat_d_carton", (0.255, 0.215, 0.170), rough=0.95)


def _shelf_cartons(x0, y0, w=1.9, d=0.55, h=2.4, tiers=5):
    """复算 _kit.shelving() 里那些纸箱的中心 —— 我要往它们正面贴胶带和标签，
    但不能改 _kit（别人在同时用），只能按同一套公式重算一遍。
    返回 (cx, cy, cz, hx, hy, hz)。公式跟 _kit.shelving 一字不差，
    它改了这里就得跟着改。"""
    out = []
    for t in range(tiers - 1):
        zz = 0.12 + t * (h - 0.2) / (tiers - 1)
        for k in range(3):
            bx = x0 - w / 2 + (k + 0.5) * (w / 3.0)
            out.append((bx, y0, zz + 0.12, w / 7.5, d / 2 - 0.05, 0.11))
    return out


def _bay_label(g, M, loc, rot=(0, 0, 0), w=0.17, key="accent", name="bay"):
    """货架层板前沿的分区标签：白底卡片 + 一条彩色色条。
    仓库里每个货位都有一张，是"这是个在用的仓库"最便宜的证据。"""
    _plate(g, M, loc, rot, w=w, h=0.052, key="white", out=0.006,
           name=name)
    _plate(g, M, (loc[0], loc[1], loc[2] + 0.018), rot, w=w - 0.02, h=0.014,
           key=key, out=0.009, name=name + "_c")


# ================================================================ cam05 后厨
def cam05_kitchen(g, gl, M, W, D, H, **kw):
    """后厨 B1.126。W=8 D=6.5 H=3.2

    加东西的三条线（按画面收益排的）：
      1. 后墙右半截那片空白瓷砖 —— 双槽洗涤池 + 挡水板 + 壁挂层板。
         这也是原布局唯一说不过去的地方：一间后厨没有水槽。
      2. 地面 —— 排水沟 + 两块防滑垫 + 一台餐车，把空荡荡的地砖切开。
      3. 左墙 —— 消防毯（这面白墙上唯一的红）、灭蝇灯、清洁记录、插座。
    不锈钢是这间屋唯一的"冷"来源，所以新加的东西尽量也用不锈钢：
    水槽、挡水板、层板、餐车都会再把灯带反射一遍，反光只多不少。
    """
    rng = random.Random(1205)

    # ---------------- 后墙：洗涤池区（x 0.2~2.8 是全画面最大的一片空白）
    SX, SY = 1.55, 3.24                     # 水槽中心 x / 靠的墙面 y
    _sink(g, M, SX, SY, w=1.75, d=0.70, h=0.90)
    # 池下层板：三个形状全不一样的清洁剂瓶。这一组是"这不是渲染图"最直接的
    # 证据 —— 自己建的话只能建出三个圆柱，那还不如不放。
    for i, (mid, sz, dx) in enumerate((("plastic_bottle_gallon", 0.28, -0.62),
                                       ("all_purpose_cleaner", 0.32, -0.38),
                                       ("multi_cleaner_bottle", 0.23, -0.17))):
        import_model(mid, loc=(SX + dx, SY - 0.34, 0.272),
                     rot=(0, 0, rng.uniform(-40, 40)), target_size=sz,
                     collection=g, name="sinkbtl%d" % i)
    _tray_stack(g, M, (SX + 0.42, SY - 0.35, 0.272), n=6, w=0.40, d=0.30,
                rot=-6)
    # 池子上方的壁挂层板 + 上面的东西
    _wall_shelf(g, M, (SX, SY, 1.62), w=1.50, d=0.28, name="wsh_sink")
    import_model("long_life_food", loc=(SX - 0.42, SY - 0.16, 1.632),
                 rot=(0, 0, 6), target_size=0.50, collection=g,
                 name="shelf_food")
    for i in range(2):
        _jar(g, M, (SX + 0.16 + i * 0.17, SY - 0.15, 1.632), r=0.046,
             h=0.17 + rng.uniform(-0.02, 0.03),
             key="plastic" if i else "glass_dark", name="shj%d" % i)
    import_model("plastic_crate_01", loc=(SX + 0.52, SY - 0.16, 1.632),
                 rot=(0, 0, 84), target_size=0.40, collection=g,
                 name="shelf_crate")
    # 皂液器 / 纸巾盒 / 挂钟 / 急救箱 —— 洗手位一圈标配
    sanitiser(g, M, (SX - 1.00, SY, 1.30), name="san_k")
    box("towelbox", (0.115, 0.070, 0.140), loc=(SX + 1.01, SY - 0.072, 1.30),
        material=M["plastic"], collection=g, bevel=0.012)
    box("towelbox_s", (0.085, 0.010, 0.020), loc=(SX + 1.01, SY - 0.142, 1.19),
        material=M["white"], collection=g)
    # 急救箱：厨房法定必备，而且它那点绿正好接住"应急出口绿"这条线
    import_model("medical_box", loc=(2.62, SY + 0.005, 1.74), rot=(90, 0, 0),
                 target_size=0.52, collection=g, name="kit_med")
    # 挂钟：监控图里能看出"时间停在这儿了"
    import_model("wall_clock", loc=(0.42, SY - 0.030, 1.92), rot=(0, 0, 0),
                 target_size=0.32, collection=g, name="kit_clock")
    _plate(g, M, (0.36, SY, 1.46), w=0.22, h=0.30, key="white",
           name="rec_sheet")
    _plate(g, M, (0.36, SY, 1.575), w=0.20, h=0.032, key="accent",
           out=0.008, name="rec_hdr")

    # ---------------- 后墙：灶台后的不锈钢挡油板
    # 真后厨灶台后面一定是钢板不是瓷砖（瓷砖缝擦不干净）。顺带它是一整条
    # 竖着的镜面，会把灯带和抽油烟罩的灯再反射一次。
    box("splash", (2.10, 0.012, 0.290), loc=(-1.95, 3.228, 1.235),
        material=M["steel"], collection=g)

    # ---------------- 灶台面上的活儿（台面 y 2.2~3.0，顶面 z=0.942）
    # 灶眼占了 x -3.53~-1.41，只能往两头塞。
    CT = 0.942
    # 台面左端那 0.47 米：周转箱转 90 度才塞得下（长边顺着台子的进深走）
    import_model("plastic_crate_02", loc=(-3.74, 2.60, CT), rot=(0, 0, 92),
                 target_size=0.50, collection=g, name="ct_crate0")
    import_model("plastic_crate_03", loc=(-3.76, 2.63, CT + 0.253),
                 rot=(0, 0, 86), target_size=0.48, collection=g,
                 name="ct_crate1")
    import_model("wooden_cutting_board", loc=(-0.78, 2.55, CT), rot=(0, 0, 9),
                 target_size=0.45, collection=g, name="ct_board")
    # 铜锅：柄探出台面边缘，是这一排里唯一一个"不是矩形"的剪影
    import_model("brass_pan_01", loc=(-1.14, 2.84, CT), rot=(0, 0, -122),
                 target_size=0.46, collection=g, name="ct_pan")
    # 厨具筒：筒身 + 几根探出来的柄。柄 32 毫米单看是细了点，
    # 但它们是一簇，糊成一团反而正好是"一把厨具"该有的样子。
    cyl("crock", r=0.080, h=0.24, loc=(-0.20, 2.83, CT + 0.12),
        material=M["steel"], collection=g, verts=14)
    for i in range(5):
        aa = i * 1.257
        cyl("crock_u%d" % i, r=0.016, h=0.34,
            rot=(rng.uniform(6, 15), 0, math.degrees(aa)),
            loc=(-0.20 + math.cos(aa) * 0.035, 2.83 + math.sin(aa) * 0.035,
                 CT + 0.30), material=M["alu_dark"] if i % 2 else M["oak"],
            collection=g, verts=8)
    for i in range(4):
        _jar(g, M, (-1.42 + i * 0.115, 2.94, CT), r=0.044,
             h=0.115 + rng.uniform(0.0, 0.035),
             key="glass_dark" if i % 2 else "plastic", name="spice%d" % i)

    # ---------------- 前景操作台（x 1.1~4.1, y -0.775~-0.025）
    # 这台子占了画面右下角一大块，但它正好在相机→角色那两条射线的下方
    # 1.3 米，所以只放矮东西（<0.45 米），高的会把射线堵上。
    import_model("plastic_crate_01", loc=(1.68, -0.42, CT), rot=(0, 0, -9),
                 target_size=0.41, collection=g, name="fg_crate0")
    import_model("plastic_crate_03", loc=(1.71, -0.40, CT + 0.267),
                 rot=(0, 0, 7), target_size=0.48, collection=g,
                 name="fg_crate1")
    _tray_stack(g, M, (2.52, -0.44, CT), n=7, w=0.46, d=0.34, rot=6,
                name="fgtray")

    # ---------------- 地面
    _floor_gully(g, M, -3.95, 0.30, 1.98)
    cyl("drain_rd", r=0.075, h=0.010, loc=(2.60, 1.35, 0.006),
        material=M["steel"], collection=g, verts=16)
    _floor_mat(g, M, (-2.55, 1.42), w=2.20, d=0.62, rot=-1.5)
    _floor_mat(g, M, (SX, 2.18), w=1.30, d=0.50, rot=2.0, name="mat_sink")
    _trolley(g, M, (-2.55, -0.28, 0.0), rot=14.0)
    import_model("plastic_crate_02", loc=(-2.62, -0.30, 0.882),
                 rot=(0, 0, 20), target_size=0.50, collection=g,
                 name="trly_crate")
    _pedal_bin(g, M, (0.32, 1.72, 0.0), rot=-150.0)
    # 垃圾袋：全屋唯一一件软的东西，剪影不是直线的那种
    import_model("trashbag", loc=(0.05, 1.58, 0.0), rot=(0, 0, 34),
                 target_size=0.58, collection=g, name="kit_bag")
    # 扫把 + 簸箕靠在左墙根，夜班清洁工刚走
    import_model("plastic_broom", loc=(-3.62, -1.05, 0.0), rot=(0, 0, 96),
                 target_size=1.30, collection=g, name="kit_broom")
    import_model("dustpan", loc=(-3.30, -1.42, 0.0), rot=(0, 0, -34),
                 target_size=0.37, collection=g, name="kit_pan")
    # 画面正下方那块空地：湿地警示牌 + 一摞周转箱。
    # 这一带 (x -1.6~0.4, y -1.6~-1.1) 离两条"相机→角色"射线最近也有
    # 1.5 米以上，是这间屋里唯一还能往地上放东西又不犯规的地方。
    import_model("WetFloorSign_01", loc=(-0.35, -1.50, 0.0), rot=(0, 0, 26),
                 target_size=0.63, collection=g, name="kit_wet")
    import_model("plastic_crate_02", loc=(-1.55, -1.15, 0.0), rot=(0, 0, -14),
                 target_size=0.50, collection=g, name="fl_crate0")
    import_model("plastic_crate_01", loc=(-1.52, -1.12, 0.252), rot=(0, 0, 9),
                 target_size=0.41, collection=g, name="fl_crate1")
    paper_scatter(g, M, (-1.85, 0.35), n=3, r=0.55, seed=51, name="klitter")

    # ---------------- 左墙 x=-4（rot=(0,0,90)：贴在 -X 墙上朝 +X）
    LW, LR = -3.99, (0, 0, 90)
    _fly_killer(g, M, (LW, -1.55, 2.34), rot=LR)
    # 手动报警按钮：模型自带"FIRE ALARM"字，比自己搓的红方块强
    import_model("fire_alarm", loc=(-3.985, -0.95, 1.26), rot=(0, 0, 90),
                 target_size=0.145, collection=g, name="kit_fa")
    _plate(g, M, (LW, -0.35, 1.52), rot=LR, w=0.30, h=0.42, key="white",
           name="rota")
    _plate(g, M, (LW, -0.35, 1.685), rot=LR, w=0.27, h=0.035, key="accent2",
           out=0.008, name="rota_hdr")
    socket_plate(g, M, (LW, 0.15, 1.14), rot=LR, kind="power", name="ks1")
    socket_plate(g, M, (LW, 0.35, 1.14), rot=LR, kind="power", name="ks2")
    _fire_blanket(g, M, (LW, 0.72, 1.48), rot=LR)
    _wall_shelf(g, M, (LW, 1.45, 1.70), rot=LR, w=1.30, d=0.28,
                name="wsh_left")
    import_model("bleach_bottle", loc=(LW + 0.14, 1.02, 1.712), rot=(0, 0, 15),
                 target_size=0.29, collection=g, name="lw_btl")
    for i in range(2):
        _jar(g, M, (LW + 0.15, 1.28 + i * 0.22, 1.712), r=0.052,
             h=0.19 + rng.uniform(-0.03, 0.04),
             key="plastic" if i else "glass_dark", name="lwj%d" % i)
    import_model("plastic_crate_03", loc=(LW + 0.16, 1.83, 1.712),
                 rot=(0, 0, 92), target_size=0.44, collection=g,
                 name="lw_crate")
    # 踢脚：厨房是不锈钢护角不是木踢脚，它同时是墙和地之间那条必要的线
    skirting(g, M, (LW, -3.10), (LW, 3.10), h=0.10, mat_key="steel",
             name="ksk_l")
    skirting(g, M, (0.20, 3.228), (3.90, 3.228), h=0.10, mat_key="steel",
             name="ksk_b")

    # ---------------- 冷藏柜正面（y=1.82，在暗角里了，只放两件）
    _plate(g, M, (3.24, 1.82, 1.34), w=0.20, h=0.28, key="white",
           name="fr_rec")
    box("fr_disp", (0.058, 0.012, 0.038), loc=(3.30, 1.806, 1.86),
        material=M["plastic_d"], collection=g)
    box("fr_led", (0.006, 0.004, 0.004), loc=(3.30, 1.792, 1.86),
        material=M["led_grn"], collection=g)

    # ---------------- 天花板（z=3.2）
    # 这片天花在成图里是全黑的，所以这里唯一真正看得见的是烟感上那颗红针尖
    # —— 也正因为看不见别的，那两颗红点才格外有用。
    smoke_detector(g, M, (-1.65, 0.95, H), name="ksmk0")
    smoke_detector(g, M, (1.55, -1.15, H), name="ksmk1")
    for i, (sx, sy) in enumerate(((-1.50, 1.70), (-1.50, -0.70), (1.45, 1.05))):
        sprinkler(g, M, (sx, sy, H), name="kspr%d" % i)


# ================================================================ cam10 储藏室
def cam10_storage(g, gl, M, W, D, H, **kw):
    """储藏室 B1.150。W=7.5 D=9 H=3.4

    这间屋 90% 的可视面积就是那六组货架，所以细节全往货架身上加：
      1. 近排货架正面 (y=-1.875) 横跨画面 px 30~1046 —— 分区标签、挡杆、
         纸箱正面的胶带和贴纸都放这儿。
      2. 顶层层板 z=2.33 现在是空的，从 3.05 米的机位看下去一览无余 ——
         卷起来的横幅、周转箱、罩着的防尘布。
      3. 后墙只有 z>2.1 那条带子露得出来（下面全被货架挡死），
         所以墙上的东西必须挂高：明装线管 + 分区牌。
    货架都在 y∈±(1.33,1.88)，三个角色落位都在 y=0 或 y=3 的过道上，
    所以往货架上堆东西**永远碰不到落位圆柱**，这间屋的余量比 cam05 大得多。
    """
    rng = random.Random(1010)
    UNITS = [(x0, y0) for y0 in (-1.6, 1.6) for x0 in (-2.4, 0.0, 2.4)]
    TIER_Z = [0.12 + t * 0.55 for t in range(5)]        # 层板面高度

    # ---------------- 货架正面：分区标签 + 挡杆
    for ui, (x0, y0) in enumerate(UNITS):
        near = y0 < 0
        yf = y0 - 0.275                                 # 正面（朝 -Y）
        tiers = (0, 1, 2, 3, 4) if near else (2, 3, 4)
        for t in tiers:
            z = TIER_Z[t]
            bays = (0, 2) if near else (1,)
            for k in bays:
                bx = x0 - 0.95 + (k + 0.5) * (1.9 / 3.0)
                _bay_label(g, M, (bx - 0.22, yf, z + 0.075),
                           key=("accent", "accent2", "white")[(ui + t) % 3],
                           name="bay%d_%d_%d" % (ui, t, k))
        if near:
            for t in (1, 2, 3):
                # 挡杆：24 毫米厚、60 毫米高，近排离镜头 2.6 米，
                # 大约 6 像素 —— 再薄就被抗锯齿吃掉了
                box("rail%d_%d" % (ui, t), (0.94, 0.012, 0.030),
                    loc=(x0, yf - 0.018, TIER_Z[t] + 0.10),
                    material=M["alu"], collection=g)

    # ---------------- 纸箱正面：封箱胶带 + 贴纸 + 马克笔道子
    for ui, (x0, y0) in enumerate(UNITS):
        for ci, (cx, cy, cz, hx, hy, hz) in enumerate(_shelf_cartons(x0, y0)):
            yf = cy - hy - 0.004
            r = rng.random()
            if r < 0.62:                                # 中缝那道封箱胶带
                box("tape%d_%d" % (ui, ci), (0.026, 0.003, hz - 0.004),
                    loc=(cx + rng.uniform(-0.03, 0.03), yf, cz),
                    material=M["plastic"], collection=g)
            if r > 0.30:                                # 面单/贴纸
                key = "accent2" if rng.random() < 0.28 else "white"
                sx = cx + rng.uniform(-0.14, 0.14)
                sz = cz + rng.uniform(-0.03, 0.035)
                box("lbl%d_%d" % (ui, ci), (0.062, 0.003, 0.038),
                    loc=(sx, yf, sz), material=M[key], collection=g)
                box("lbl%d_%db" % (ui, ci), (0.048, 0.002, 0.008),
                    loc=(sx, yf - 0.004, sz - 0.008),
                    material=M["plastic_d"], collection=g)

    # ---------------- 顶层层板 z=2.33：现在完全是空的，收益最高的一块地方
    # 底下四层全是 _kit.shelving 生成的一模一样的白纸箱，这一层是唯一能让
    # 六组货架长得不一样的地方 —— 所以彩色周转箱、软的垃圾袋、瘫下来的
    # 水泥袋全往这儿堆，剪影一乱，底下那些方块也跟着不假了。
    TOP = TIER_Z[4] + 0.012
    # 远排中间：罩防尘布，一块"底下是什么看不见"的东西，正好在画面正中
    _dust_sheet(g, M, 0.0, 1.6, TOP, w=1.86, d=0.53, drop=0.34, seed=4,
                name="dsheet")
    box("dsheet_lump", (0.40, 0.19, 0.13), loc=(0.16, 1.60, TOP + 0.13),
        rot=(0, 0, 9), material=M["felt"], collection=g, bevel=0.02)
    # 远排左：彩色周转箱摞着 + 一卷横幅
    import_model("plastic_crate_02", loc=(-2.80, 1.60, TOP), rot=(0, 0, -7),
                 target_size=0.50, collection=g, name="tl_cr0")
    import_model("plastic_crate_01", loc=(-2.76, 1.62, TOP + 0.252),
                 rot=(0, 0, 12), target_size=0.41, collection=g,
                 name="tl_cr1")
    _roll(g, M, (-1.50, 1.44, TOP), r=0.095, L=0.90, rot=-90, lean=90,
          key="felt", name="toproll0")
    # 远排右：两卷横幅横躺 + 一袋瘫下来的水泥（软剪影）
    # 三个坑都是渲出来才看见的：
    #   1) 布卷别用 fabric —— cotton_jersey 那张贴图偏粉，在这间冷灰的屋里
    #      会变成一根粉色管子；
    #   2) _roll 的 loc 是**一端**不是中心，lean=90 时整根往 -X 长出去，
    #      第一版给的 x 让 1.5 米长的卷正好横跨两组货架之间那条 0.5 米的缝，
    #      渲出来像悬空的白香肠；
    #   3) 水泥袋长边默认顺 Y，跨过 0.55 米的层板进深，rot 要转到 ~84 度
    #      才是顺着货架躺。
    for i, (lx, ly, L, rr) in enumerate(((2.40, 1.48, 0.90, 0.088),
                                         (2.40, 1.63, 0.80, 0.082))):
        _roll(g, M, (lx, ly, TOP + 0.09 + i * 0.17), r=rr, L=L,
              rot=-90 + i * 3, lean=90, key="paper",
              name="toproll%d" % (i + 1))
    import_model("cement_bag", loc=(2.90, 1.62, TOP), rot=(0, 0, 84),
                 target_size=0.58, collection=g, name="tr_bag")
    # 近排：镜头看得最清楚的一层，堆得最杂
    # 塑料整理箱只给 0.62 米：它离镜头 2.5 米，按原尺寸 0.90 米放上去
    # 会横占三分之一个画幅，那就不是"细节"是"新加了件家具"了
    import_model("plastic_container", loc=(-2.55, -1.62, TOP), rot=(0, 0, 6),
                 target_size=0.62, collection=g, name="nl_tub")
    import_model("cardboard_box_01", loc=(-3.05, -1.58, TOP), rot=(0, 0, -17),
                 target_size=0.52, collection=g, name="nl_ctn")
    import_model("metal_toolbox", loc=(-1.72, -1.58, TOP), rot=(0, 0, -22),
                 target_size=0.40, collection=g, name="nl_tools")
    import_model("industrial_pastic_container",
                 loc=(-0.35, -1.60, TOP), rot=(0, 0, 94), target_size=0.63,
                 collection=g, name="nc_tub")
    # 一捆铝管：rot 绕 Y 转 90 度才是"顺着货架横躺"，
    # 绕 X 转的话它会从层板前后各戳出半米，像三根标枪插在货架上
    for i in range(3):
        box("pole%d" % i, (0.62, 0.020, 0.020),
            loc=(0.32 + i * 0.010, -1.56 + i * 0.048, TOP + 0.021),
            rot=(0, 0, 3 - i * 3), material=M["alu"], collection=g)
    import_model("trashbag", loc=(1.85, -1.58, TOP), rot=(0, 0, -18),
                 target_size=0.56, collection=g, name="nr_bag")
    import_model("plastic_crate_03", loc=(2.85, -1.60, TOP), rot=(0, 0, 9),
                 target_size=0.48, collection=g, name="nr_cr")

    # ---------------- 打散"一面白格子墙"
    # 六组货架的正面现在是一个完美的平面，那是这间屋最"渲染图"的地方。
    # 三招一起上：① 抽几只箱子出来一半 ② 换成更旧更暗的纸箱色
    # ③ 在箱子和上一层层板之间那 32 厘米的空当里再压点东西。
    CTN = _carton_mat()
    for ui, (x0, y0, t, k, out, rz) in enumerate(
            ((-2.4, -1.6, 2, 1, 0.17, -6), (0.0, -1.6, 1, 0, 0.13, 5),
             (2.4, -1.6, 2, 2, 0.15, -9), (-2.4, -1.6, 0, 2, 0.12, 7),
             (0.0, 1.6, 3, 0, 0.16, -5), (2.4, -1.6, 3, 1, 0.14, 4))):
        bx = x0 - 0.95 + (k + 0.5) * (1.9 / 3.0)
        cz = 0.24 + t * 0.55
        box("pull%d" % ui, (0.253, 0.225, 0.11),
            loc=(bx, y0 - 0.275 + 0.225 - out, cz), rot=(0, 0, rz),
            material=CTN, collection=g, bevel=0.012)
        cy = y0 - 0.275 + 0.225 - out
        if ui in (0, 3):
            # 这两只干脆是敞着的：四片翻盖立起来，白格子墙上唯一的非矩形
            _open_flaps(g, M, bx, cy, cz + 0.11, w=0.506, d=0.45, rz=rz,
                        seed=30 + ui, name="pullf%d_" % ui)
        else:
            box("pull%d_t" % ui, (0.026, 0.222, 0.003),
                loc=(bx, cy, cz + 0.112), rot=(0, 0, rz),
                material=M["plastic"], collection=g)
    # 压在纸箱上的零碎：层板间距 0.55、纸箱高 0.22，中间还剩 0.32 米空当
    for ui, (x0, y0, t, k, key, hh, rz) in enumerate(
            ((-2.4, -1.6, 1, 0, "felt", 0.09, 11), (-2.4, -1.6, 3, 2, None, 0.13, -8),
             (0.0, -1.6, 2, 1, "plastic_d", 0.10, 6), (0.0, -1.6, 0, 2, None, 0.12, -13),
             (2.4, -1.6, 1, 1, "felt", 0.11, -4), (2.4, -1.6, 3, 0, "plastic_d", 0.09, 9),
             (0.0, 1.6, 2, 2, None, 0.10, 5))):
        bx = x0 - 0.95 + (k + 0.5) * (1.9 / 3.0)
        box("stk%d" % ui, (0.20, 0.175, hh / 2),
            loc=(bx + 0.03, y0 - 0.03, 0.35 + t * 0.55 + hh / 2),
            rot=(0, 0, rz), material=CTN if key is None else M[key],
            collection=g, bevel=0.010)

    # ---------------- 货架侧面挂的东西
    # 挂在立柱上的记事夹板 —— 仓库里每排货架头上都有一块
    import_model("clipboard", loc=(0.72, -1.90, 1.62), rot=(88, 0, 8),
                 target_size=0.34, collection=g, name="s_clip")

    # ---------------- 地面：过道分区线 + 掉的纸
    # 胶带只有 1.5 毫米厚，在 _slotguard 的 SLOT_Z0=0.08 以下，
    # 所以它压根不算"占位"，可以随便横穿角色站的位置。
    for sy in (-1.22, 1.22):
        floor_tape(g, M, (-3.35, sy), (3.35, sy), w=0.055, key="accent2",
                   name="ftp%d" % int(sy * 10))
    for i in range(5):
        xx = -2.6 + i * 1.3
        floor_tape(g, M, (xx, -1.22), (xx, -0.98), w=0.050, key="accent2",
                   name="ftk%d" % i)
    paper_scatter(g, M, (0.35, -0.55), n=4, r=0.85, seed=77, name="slitter")
    paper_scatter(g, M, (-2.30, 0.30), n=3, r=0.6, seed=78, name="slitter2")

    # ---------------- 侧过道（x<-3.35 那条 0.4 米宽的缝）
    # 实测：从这个机位只有 y<0.9 那一段能从近排货架左端旁边看进去，
    # 而且是被层板切成一条条横带的，所以这儿只放**竖着的高东西** ——
    # 被切成几段照样认得出是梯子和卷起来的地毯。
    # 梯子只能倾 5 度：这条缝净宽 0.40 米，倾 11 度时 2.2 米的梯子
    # 顶端会伸出 0.42 米 —— 实测直接穿到墙外面去了
    import_model("ladder_sectioned_01", loc=(-3.44, 0.55, 0.0),
                 rot=(-5, 0, 90), target_size=2.20, collection=g,
                 name="s_ladder")
    _roll(g, M, (-3.55, -0.35, 0.0), r=0.105, L=1.90, rot=6, lean=14,
          key="felt", name="siderollA")
    _roll(g, M, (-3.52, -0.05, 0.0), r=0.090, L=1.70, rot=-4, lean=17,
          key="paper", name="siderollB")

    # ---------------- 后墙：只有 z>2.1 露得出来，所以东西全挂高
    wall_pipe(g, M, (-3.20, 4.44, 2.52), (3.20, 4.44, 2.52), r=0.035,
              mat_key="steel", clips=5, name="bwpipe")
    wall_pipe(g, M, (2.60, 4.44, 2.52), (2.60, 4.44, 3.30), r=0.030,
              mat_key="steel", clips=2, name="bwriser")
    _plate(g, M, (0.10, 4.49, 2.88), w=1.15, h=0.40, key="white",
           name="zonebd")
    _plate(g, M, (0.10, 4.49, 3.02), w=1.05, h=0.075, key="accent",
           out=0.010, name="zonebd_h")
    for i in range(3):
        _plate(g, M, (-0.30 + i * 0.34, 4.49, 2.79), w=0.20, h=0.11,
               key="paper", out=0.010, name="zonebd_p%d" % i)
    _plate(g, M, (-2.55, 4.49, 2.70), w=0.42, h=0.58, key="paper",
           name="bwnotice")
    # 后墙高处的枪机摄像头：这是个监控游戏，屋里看得见摄像头本身才对味，
    # 而且后墙那条带子正好是这间屋唯一露得出来的墙面
    import_model("security_camera_02", loc=(2.05, 4.34, 2.86),
                 rot=(0, 0, 196), target_size=0.50, collection=g,
                 name="s_cam")

    # ---------------- 天花板
    smoke_detector(g, M, (-0.80, -0.50, H), name="ssmk0")
    smoke_detector(g, M, (1.55, 2.05, H), name="ssmk1")
    cable_drop(g, M, (-2.90, -0.95, 3.10), h=0.42, n=2, name="scdrop")


HOOKS = {
    "cam05_kitchen": cam05_kitchen,
    "cam10_storage": cam10_storage,
}
