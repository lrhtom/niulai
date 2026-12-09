"""
build_office.py —— 办公室主场景（2d/office/*.png，2048x720）

基调：memory/art-style-night-campus.md「夜里的新式大学」。
这间屋子是**夜班保安值班室**（Security Lodge, B1.001）：
玩家坐在接待台后面，左右各有一条通向楼里的走廊，
走廊尽头是落地玻璃，路灯的橙光从那儿斜着照进来。
门是电动铝百叶卷帘 —— 按按钮把两侧封死，这是游戏的核心机制。

从这一个 .blend 靠 Collection 开关渲出 7 张：
    room / blackout / door.left_closed / door.right_closed / light.left / light.right

**用等距柱状全景投影渲**（Cycles）：这张图在 Godot 里是被相机横向平移着看的。
普通直线透视平移起来像推一张平面照片；全景投影下横向像素 ∝ 水平角度，
平移就等于转头。尺寸是从"门要落在第几度"反推的：
    HFOV 150° / 相机 (0, -1.20, 1.15) 平视 +Y
    → 左门洞 ≈ 屏幕 x 40..396, y 120..634（右门镜像）

在 Blender 里跑：
    exec(open(r"D:/godot/project/exp/art/script/build_office.py", encoding="utf-8").read())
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
import detail_niulai
importlib.reload(detail_niulai)
from detail_niulai import *   # noqa: F403

# ================================================================ 尺寸表
# 这些数字是全景投影下从门洞的目标屏幕位置反推的，**别随手改** ——
# 改了 2d/manifest.json 的 office_layout 和门的叠加层就都对不上了。
HFOV = 150.0
HX = 3.00          # 侧墙 |x|
Y_BACK = 3.60      # 后墙
Y_FRONT = -2.40    # 玩家背后
CEIL = 2.78        # 层高
WALL_T = 0.16

DOOR_Y0, DOOR_Y1 = -0.23, 1.70   # 门洞在侧墙上的 y 范围
DOOR_H = 2.15
JAMB = 0.10

HALL_X = 6.20      # 走廊尽头（那面是落地玻璃）
HALL_Y0, HALL_Y1 = -0.60, 2.10

DESK_Y0, DESK_Y1 = -1.50, 0.60   # 接待台
DESK_HX = 1.40
DESK_Z = 0.75
LAMP_EMIT = 3.2     # 台灯灯管自发光强度（见 materials / lamp_emit）
DESK_TOP = 0.93                  # 前沿高挡板顶（接待台比普通桌高一截）

CAM_LOC = (0.0, -1.20, 1.15)


# ================================================================ 材质
def materials():
    """主体来自 _kit.mats_all()，再补几个值班室专用的。"""
    M = mats_all()
    # 台面：哑光。光泽面在这个掠射角下会整片反射天花灯带，比墙还亮，抢戏。
    M["solid"] = mat("mat_worktop", (0.042, 0.045, 0.048), rough=0.74,
                     spec=0.20)
    M["shutter"] = mat_brushed_alu("mat_shutter", base=(0.185, 0.192, 0.200),
                                   rough=0.38)        # 铝百叶卷帘
    M["monitor"] = mat("mat_mon_off", (0.013, 0.016, 0.018), rough=0.22,
                       spec=0.75)
    M["mon_on"] = mat_emit("mat_mon_on", (0.16, 0.32, 0.46), 0.85,
                           base=(0.02, 0.03, 0.04))
    M["keycab"] = mat("mat_keycab", (0.175, 0.180, 0.185), rough=0.40,
                      metal=0.6)
    M["cork"] = mat("mat_cork", (0.230, 0.160, 0.086), rough=0.94)
    M["fire"] = mat("mat_fire_panel", (0.400, 0.090, 0.055), rough=0.42)
    # 台灯灯罩里那条管。**这是全场唯一一个玩家看得见"它自己在亮"的灯具** ——
    # 天花灯带在画幅顶上、大半在视野外，走廊灯在门后面，所以"灯在闪"这件事
    # 只能靠它和桌面的光斑来说。闪灯时它跟台灯那一路一起明灭（LAMP_MATS）。
    # 强度压到 3.2、颜色反而加饱和：AgX 会把很亮的自发光**洗成白色**
    # （5.5 那一版实测 RGB 0.892/0.868/0.838，橙色全没了，就是一根白管）。
    # 亮度让给房间，饱和度留给它自己，才是一根暖黄的灯管。
    # 底色要**暗**：这块板子"灭"的时候不该还是一条浅色亮带。第一版底色给了
    # (0.92,0.72,0.52)，结果灯灭了它被顶灯照着照样有 0.405 的亮度，跟亮着时
    # 的 0.518 差不了多少 —— 闪起来看着像在换色不像在开关。压到 0.14 之后
    # "灭"就是灯罩里一条暗线，该看不见就看不见。
    M["lamp_on"] = mat_emit("mat_lamp_on", (1.00, 0.56, 0.22), LAMP_EMIT,
                            base=(0.14, 0.13, 0.12))
    return M


def lamp_emit(k):
    """台灯灯罩那条发光管的亮度倍率。

    灯罩是 room 这个 collection 里的 mesh，**不跟 room_lights 一起开关** ——
    所以 show(lights, False) 那种"全屋灯灭"的渲染（blackout / power_out）
    必须单独把它按下去，不然断电了桌上还杵着一根亮着的灯管。
    """
    m = bpy.data.materials.get("mat_lamp_on")
    b = bsdf_of(m) if m is not None else None
    if b is not None:
        b.inputs["Emission Strength"].default_value = LAMP_EMIT * k


# ================================================================ 房间外壳
def shell(M, g):
    hx, hy = HX + 3.6, (Y_BACK - Y_FRONT) / 2 + 0.3
    cy = (Y_BACK + Y_FRONT) / 2
    box("floor", (hx, hy, 0.06), loc=(0, cy, -0.06),
        material=M["floor_rubber"], collection=g)
    box("ceiling", (hx, hy, 0.06), loc=(0, cy, CEIL + 0.06),
        material=M["perf"], collection=g)
    # 吊顶上方压一层实体楼板，免得穿孔板后面透出黑
    box("slab", (hx, hy, 0.10), loc=(0, cy, CEIL + 0.26),
        material=M["concrete"], collection=g)

    box("wall_back", (HX + 0.1, WALL_T / 2, CEIL / 2),
        loc=(0, Y_BACK + WALL_T / 2, CEIL / 2), material=M["concrete"],
        collection=g)
    box("wall_front", (HX + 0.1, WALL_T / 2, CEIL / 2),
        loc=(0, Y_FRONT - WALL_T / 2, CEIL / 2), material=M["concrete"],
        collection=g)

    # 侧墙：门洞用三段拼，不做布尔
    for side, sx in (("L", -1), ("R", 1)):
        x = sx * HX
        for tag, y0, y1 in (("front", Y_FRONT, DOOR_Y0),
                            ("back", DOOR_Y1, Y_BACK)):
            box("wall_%s_%s" % (side, tag),
                (WALL_T / 2, (y1 - y0) / 2, CEIL / 2),
                loc=(x + sx * WALL_T / 2, (y0 + y1) / 2, CEIL / 2),
                material=M["concrete"], collection=g)
        box("wall_%s_top" % side,
            (WALL_T / 2, (DOOR_Y1 - DOOR_Y0) / 2, (CEIL - DOOR_H) / 2),
            loc=(x + sx * WALL_T / 2, (DOOR_Y0 + DOOR_Y1) / 2,
                 DOOR_H + (CEIL - DOOR_H) / 2),
            material=M["concrete"], collection=g)
        # 门洞铝框 + 卷帘箱
        for yy in (DOOR_Y0, DOOR_Y1):
            box("jamb_%s_%d" % (side, int(yy * 100)),
                (JAMB / 2 + 0.03, 0.055, DOOR_H / 2),
                loc=(x - sx * (JAMB / 2 - 0.02), yy, DOOR_H / 2),
                material=M["alu"], collection=g)
        box("shutterbox_%s" % side,
            (0.11, (DOOR_Y1 - DOOR_Y0) / 2 + 0.05, 0.13),
            loc=(x - sx * 0.09, (DOOR_Y0 + DOOR_Y1) / 2, DOOR_H + 0.13),
            material=M["alu_dark"], collection=g)


def hallway(M, g):
    """门外的走廊。尽头是落地玻璃 —— 窗外路灯的橙光就是从这两条缝里进来的，
    门洞也就不至于是两个纯黑的洞。"""
    for side, sx in (("L", -1), ("R", 1)):
        cx = sx * (HX + HALL_X) / 2
        hw = (HALL_X - HX) / 2
        cy = (HALL_Y0 + HALL_Y1) / 2
        hd = (HALL_Y1 - HALL_Y0) / 2
        box("hall_%s_floor" % side, (hw, hd, 0.06), loc=(cx, cy, -0.06),
            material=M["floor_rubber"], collection=g)
        box("hall_%s_ceil" % side, (hw, hd, 0.06), loc=(cx, cy, CEIL + 0.06),
            material=M["perf"], collection=g)
        box("hall_%s_slab" % side, (hw, hd, 0.10), loc=(cx, cy, CEIL + 0.26),
            material=M["concrete"], collection=g)
        # 尽头 = 落地玻璃
        glazing(g, M, sx * HALL_X, HALL_Y0, HALL_Y1, 0.0, CEIL - 0.30,
                axis="y", mull=1.3)
        # 走廊两侧：靠里一侧混凝土，靠外一侧木饰面
        for yy, tag in ((HALL_Y0 - WALL_T / 2, "a"), (HALL_Y1 + WALL_T / 2, "b")):
            box("hall_%s_side_%s" % (side, tag), (hw, WALL_T / 2, CEIL / 2),
                loc=(cx, yy, CEIL / 2), material=M["concrete"], collection=g)
        ply_panels(g, M, HALL_Y1 - 0.02,
                   min(sx * HX, sx * HALL_X) + 0.30,
                   max(sx * HX, sx * HALL_X) - 0.30,
                   0.0, CEIL - 0.55, axis="y", n=6)
        # 走廊里的东西
        door_set(g, M, (sx * (HX + 1.55), HALL_Y0 + 0.10, 0), w=0.95, h=2.10)
        extinguisher(g, M, (sx * (HX + 2.75), HALL_Y1 - 0.32, 0))
        signage(g, M, (sx * (HX + 2.25), HALL_Y0 + 0.14, 2.08))


# ================================================================ 接待台 + 道具
def desk(M, g):
    cy, dy = (DESK_Y0 + DESK_Y1) / 2, (DESK_Y1 - DESK_Y0) / 2
    box("desk_top", (DESK_HX, dy, 0.022), loc=(0, cy, DESK_Z),
        material=M["solid"], collection=g, bevel=0.008)
    # 面向来访者的高挡板：木饰面外皮 + 人造石压顶
    box("desk_front", (DESK_HX + 0.04, 0.05, DESK_TOP / 2),
        loc=(0, DESK_Y1 + 0.05, DESK_TOP / 2), material=M["ply"],
        collection=g)
    box("desk_capping", (DESK_HX + 0.06, 0.09, 0.020),
        loc=(0, DESK_Y1 + 0.05, DESK_TOP), material=M["solid"],
        collection=g, bevel=0.006)
    for sx in (-1, 1):
        box("desk_end%d" % sx, (0.03, dy, DESK_Z / 2),
            loc=(sx * DESK_HX, cy, DESK_Z / 2), material=M["ply"],
            collection=g)
    box("desk_kick", (DESK_HX - 0.06, dy - 0.04, 0.055), loc=(0, cy, 0.055),
        material=M["alu_dark"], collection=g)
    # 桌下线槽 —— 新式办公桌一定有
    box("cable_tray", (DESK_HX - 0.30, 0.07, 0.045), loc=(0, cy + 0.30, 0.58),
        material=M["steel"], collection=g)


def workstation(M, g):
    """值班台上的东西：双屏 + 键盘 + 对讲机 + 台灯 + 纸和杯子。"""
    y = 0.24
    for i, (x, on, ry) in enumerate([(-0.60, True, 17), (0.42, True, -15)]):
        box("mon%d" % i, (0.255, 0.016, 0.150), loc=(x, y + 0.10, 1.00),
            rot=(0, 0, ry), material=M["monitor"], collection=g)
        box("mon%d_face" % i, (0.238, 0.006, 0.133), loc=(x, y + 0.085, 1.00),
            rot=(0, 0, ry), material=M["mon_on"] if on else M["monitor"],
            collection=g)
        box("mon%d_neck" % i, (0.022, 0.022, 0.10), loc=(x, y + 0.13, 0.85),
            rot=(0, 0, ry), material=M["alu_dark"], collection=g)
        box("mon%d_foot" % i, (0.10, 0.075, 0.010), loc=(x, y + 0.13, 0.78),
            rot=(0, 0, ry), material=M["alu_dark"], collection=g)
    box("keyboard", (0.20, 0.075, 0.010), loc=(-0.10, -0.02, 0.79),
        rot=(0, 0, 4), material=M["black"], collection=g, bevel=0.004)
    box("mouse", (0.033, 0.052, 0.014), loc=(0.20, -0.02, 0.79),
        material=M["black"], collection=g, bevel=0.010)
    # 对讲机充电座
    box("radio_dock", (0.055, 0.045, 0.018), loc=(0.72, 0.10, 0.79),
        material=M["black"], collection=g)
    box("radio", (0.032, 0.026, 0.075), loc=(0.72, 0.10, 0.87),
        material=M["black"], collection=g, bevel=0.006)
    cyl("radio_ant", r=0.005, h=0.11, loc=(0.72, 0.10, 0.99),
        material=M["black"], collection=g, verts=8)
    box("radio_led", (0.008, 0.004, 0.006), loc=(0.72, 0.075, 0.92),
        material=M["accent2"], collection=g)
    # 台灯 —— 全场唯一的暖色近光源，让玩家手边有点温度
    cyl("lamp_base", r=0.070, h=0.020, loc=(-1.05, 0.16, 0.78),
        material=M["alu_dark"], collection=g, verts=18)
    cyl("lamp_stem", r=0.010, h=0.34, loc=(-1.05, 0.16, 0.95),
        material=M["alu_dark"], collection=g, verts=10)
    box("lamp_head", (0.13, 0.045, 0.020), loc=(-0.96, 0.16, 1.11),
        rot=(0, -32, 0), material=M["alu_dark"], collection=g)
    # 灯罩底面的发光管。底面法线是 (sin32, 0, -cos32) = 朝下偏 +X，而相机在
    # 灯的 +X 侧（相机 x=0，灯 x=-0.95），所以**擦着能看到一条亮边**。
    # 灯头从 -18 度仰到 -32 度就是为了把这条边多转向相机一点：
    # -18 度时视线与底面夹角只有 8 度，基本看不见；-32 度有 17 度，能看到。
    box("lamp_glow", (0.105, 0.030, 0.003), loc=(-0.9489, 0.16, 1.0922),
        rot=(0, -32, 0), material=M["lamp_on"], collection=g)
    # 纸 / 夹板 / 马克杯 / 门禁卡
    for i, (x, yy, rz) in enumerate([(-0.86, -0.20, 9), (-0.74, -0.26, -13)]):
        box("paper%d" % i, (0.098, 0.128, 0.0014),
            loc=(x, yy, 0.775 + i * 0.004), rot=(0, 0, rz),
            material=M["paper"], collection=g)
    box("clip_board", (0.100, 0.140, 0.004), loc=(0.98, -0.16, 0.776),
        rot=(0, 0, 14), material=M["steel"], collection=g)
    box("clip_sheet", (0.092, 0.128, 0.0016), loc=(0.98, -0.18, 0.782),
        rot=(0, 0, 14), material=M["paper"], collection=g)
    cyl("mug", r=0.038, h=0.095, loc=(0.50, -0.10, 0.822),
        material=M["white"], collection=g, verts=20)
    torus("mug_handle", R=0.029, r=0.006, loc=(0.545, -0.10, 0.826),
          rot=(90, 0, 0), material=M["white"], collection=g)
    box("lanyard", (0.028, 0.042, 0.002), loc=(-0.30, -0.30, 0.774),
        rot=(0, 0, 26), material=M["accent"], collection=g)
    # 门/灯控制面板 —— 玩家真正在按的那块
    box("panel_body", (0.19, 0.115, 0.020), loc=(0.02, 0.42, 0.772),
        rot=(-8, 0, 0), material=M["alu"], collection=g, bevel=0.005)
    for i in range(4):
        cyl("panel_btn%d" % i, r=0.024, h=0.014,
            loc=(-0.10 + i * 0.075, 0.42, 0.794), rot=(-8, 0, 0),
            material=M["accent2"] if i % 2 else M["accent"], collection=g)


def wall_dressing(M, g):
    """后墙：疏散平面图、消防报警盘、钥匙柜、软木公告板、挂钟、导视。
    值班室的墙就该贴满这些东西 —— 这是这间屋子"是大学"的主要证据。"""
    yb = Y_BACK - 0.03
    # 下半截胶合板、上半截混凝土
    ply_panels(g, M, yb - 0.02, -2.55, 2.55, 0.0, 1.28, axis="y", n=9)

    # 大幅疏散平面图（画面正中）
    box("plan_frame", (0.62, 0.02, 0.44), loc=(-0.10, yb, 1.92),
        material=M["alu"], collection=g)
    box("plan_face", (0.585, 0.008, 0.405), loc=(-0.10, yb - 0.018, 1.92),
        material=M["white"], collection=g)
    box("plan_you", (0.030, 0.004, 0.030), loc=(0.02, yb - 0.026, 1.80),
        material=M["accent2"], collection=g)

    # 消防报警主机
    box("fire_panel", (0.20, 0.055, 0.26), loc=(1.28, yb - 0.02, 1.62),
        material=M["fire"], collection=g, bevel=0.01)
    box("fire_screen", (0.13, 0.008, 0.045), loc=(1.28, yb - 0.078, 1.72),
        material=M["mon_on"], collection=g)
    for i in range(3):
        cyl("fire_led%d" % i, r=0.008, h=0.006,
            loc=(1.14 + i * 0.055, yb - 0.078, 1.52), rot=(90, 0, 0),
            material=[M["accent2"], M["exit"], M["accent"]][i], collection=g)

    # 钥匙柜
    box("keycab", (0.24, 0.055, 0.30), loc=(-1.62, yb - 0.02, 1.66),
        material=M["keycab"], collection=g, bevel=0.008)
    cyl("keycab_lock", r=0.014, h=0.012, loc=(-1.44, yb - 0.078, 1.66),
        rot=(90, 0, 0), material=M["steel"], collection=g, verts=12)

    # 软木公告板 + 几张纸
    box("cork", (0.52, 0.016, 0.34), loc=(2.16, yb - 0.01, 1.78),
        material=M["cork"], collection=g)
    for i, (dx, dz, r) in enumerate([(-0.28, 0.10, 4), (0.02, 0.02, -6),
                                     (0.28, 0.12, 9), (-0.10, -0.16, -3)]):
        box("note%d" % i, (0.075, 0.004, 0.098),
            loc=(2.16 + dx, yb - 0.022, 1.78 + dz), rot=(0, r, 0),
            material=M["paper"], collection=g)

    # 挂钟
    cyl("clock_bez", r=0.125, h=0.022, loc=(-2.30, yb - 0.012, 1.92),
        rot=(90, 0, 0), material=M["alu_dark"], collection=g, verts=28)
    cyl("clock", r=0.112, h=0.030, loc=(-2.30, yb - 0.022, 1.92),
        rot=(90, 0, 0), material=M["white"], collection=g, verts=28)
    for a, ln in ((104, 0.070), (28, 0.096)):
        box("clock_h%d" % a, (0.005, 0.004, ln / 2),
            loc=(-2.30 - math.sin(math.radians(a)) * ln / 2, yb - 0.038,
                 1.92 + math.cos(math.radians(a)) * ln / 2),
            rot=(0, a, 0), material=M["black"], collection=g)

    # 门牌 + 导视
    signage(g, M, (2.72, yb - 0.02, 2.16))
    signage(g, M, (-2.72, yb - 0.02, 2.16), accent=False)

    # 天花：两侧裸露管线
    ceiling_services(g, M, -2.2, Y_BACK - 0.3, x=-2.30, z=CEIL - 0.14, side=-1)
    ceiling_services(g, M, -2.2, Y_BACK - 0.3, x=2.30, z=CEIL - 0.14, side=1)

    # 地上的东西
    bins(g, M, (-2.62, 2.30, 0), n=2)
    import_model("steel_frame_shelves_01", loc=(2.62, 2.55, 0), rot=(0, 0, -90),
                 target_size=1.85, collection=g)
    import_model("potted_plant_02", loc=(-2.05, 2.92, 0), target_size=0.95,
                 collection=g)


# ================================================================ 灯 + 门
def niulai_dressing(M, g):
    """牛来主题那一层（用户令 2026-08-30）。

    **贴在原有装潢之上，不动原来的东西** —— 疏散图、消防盘、钥匙柜那些
    照旧；这一层加的是"这个场子是干什么的"：两张海报、一串三角旗、
    墙上一个吉祥物浮雕，和桌上那只玩偶。

    位置全部避开画面正中那块（疏散图在 x=-0.10，消防盘在 1.28，钥匙柜在
    -1.62），塞在它们中间的空当里。
    """
    nl_mats(M)
    yb = Y_BACK - 0.03
    # 后墙左右各一张海报，夹着正中那张疏散图。
    # 贴的是**电影的官方海报**（用户令 2026-08-30）—— 两张都是水墨那一套，
    # 长宽比 0.71，跟 0.40x0.56 的画框正好对上，不用压不用拉。
    nl_poster(g, M, (-0.98, yb - 0.012, 1.92), w=0.40, h=0.56,
              img="poster_maoyan", name="nl_p1")
    nl_poster(g, M, (0.72, yb - 0.012, 1.92), w=0.40, h=0.56,
              img="still_maoyan_05", name="nl_p2")
    # 胶合板墙裙上方那道横线上挂一串三角旗
    nl_bunting(g, M, -2.10, 2.10, yb - 0.05, 2.46, n=13, sag=0.13)
    # 侧墙（玩家左手边）一个大一点的吉祥物浮雕。**转 90 度贴到 x 面上**
    #
    # 两处都是第一版踩过的坑：
    # · 转角是 **+90 不是 -90**。浮雕自身朝 -Y，绕 Z 转 +90 才把 -Y 掰到
    #   +X（= 从左墙朝屋里）；-90 是朝 -X，等于脸冲着墙外。
    # · y 要落在 **1.70~3.60 那段实墙**里。门洞占了 -0.23~1.70，原来写的
    #   y=1.70 正好压在门框边线上，半张脸挂在门洞外面。
    nl_bull(g, M, (-HX + 0.018, 2.45, 1.72), rot=(0, 0, 90), s=0.30,
            name="nl_wall")


def lights_room(g, g_emg, M):
    """三光对撞：冷白 LED / 应急绿 / 路灯橙。

    **灯带不许架在玩家桌子正上方** —— 那样等于给桌面打顶光，
    桌子会比墙还亮，把整张图的重心压到下面去。
    玩家面前这块只靠**自己的台灯和屏幕**照亮，是这类游戏该有的关系：
    你坐在暗处，看着远处被灯带照亮的地方。
    """
    # 主照明都在后半场（后墙、接待台上方），玩家头顶是暗的
    led_linear(g, M, (0.0, 2.55, CEIL - 0.16), length=3.6, axis="x",
               energy=300, on=True, lights_collection=g)
    led_linear(g, M, (0.0, 0.75, CEIL - 0.16), length=3.2, axis="x",
               energy=120, on=True, lights_collection=g)
    # 台灯：玩家手边唯一的暖光。
    #
    # **rot 是解出来的，不是估的。** 老值 (30, 0, 16) 让光束朝 (0, +0.50, -0.87)
    # 打 —— 也就是朝房间里、桌子后半截、显示器脚下，全在视野外；配上 22 的功率，
    # 渲出来桌上一点暖色都没有，灯罩是块死灰的盒子。
    # 现在是反解出来的：从灯口 (-0.95, 0.16, 1.08) 照到玩家面前那摞纸
    # (-0.80, -0.12, 0.775)，spot 朝 -Z、Blender 用 XYZ 欧拉，于是
    #     rx = asin(dy)              ry = asin(-dx / cos(rx))
    # 解得 (-39.5, -26.2, 0)。改灯位或改照哪儿，照这两行重解，别手调。
    #
    # 功率从 22 提到 165：顶灯是 300+120，22 在 AgX 下连 1% 的抬升都没有
    # （量过：8 倍功率也只抬 4%）。165 才够在桌面上压出一块看得出来的暖斑。
    spot("lamp_desk", (-0.95, 0.16, 1.08), rot=(-39.5, -26.2, 0), energy=165,
         color=(1.00, 0.76, 0.48), angle=64, blend=0.62, collection=g)
    # 屏幕的冷蓝反光 —— 打在玩家面前的桌面上
    for sx, e in ((-0.60, 7), (0.42, 6)):
        area("lamp_screen%d" % int(sx * 100), (sx, 0.02, 0.98), rot=(72, 0, 0),
             size=(0.55, 0.30), energy=e, color=(0.32, 0.56, 0.84),
             collection=g)
    # 走廊夜间微光（常亮那一档）
    for sx in (-1, 1):
        led_linear(g, M, (sx * (HX + 1.6), (HALL_Y0 + HALL_Y1) / 2,
                          CEIL - 0.16), length=2.2, axis="y",
                   energy=210, on=True, lights_collection=g)

    # ---- 应急照明：断电后唯一还亮的东西
    for sx in (-1, 1):
        exit_sign(g_emg, M, (sx * (HX + 0.55), HALL_Y1 - 0.06, 2.32),
                  energy=54, lights_collection=g_emg)
    area("emg_wash", (0.0, Y_BACK - 0.5, CEIL - 0.35), size=(2.4, 1.4),
         energy=10, color=P["exit"], collection=g_emg)


def street(g):
    """窗外路灯 —— 从两条走廊尽头的落地玻璃斜着打进来。"""
    for sx in (-1, 1):
        street_light(g, (sx * (HALL_X + 3.2),
                         (HALL_Y0 + HALL_Y1) / 2 + 0.6, 3.1),
                     energy=1500, size=(5.0, 4.2), rot=(0, -sx * 58, 0),
                     collection=g)


def doors(M):
    """电动铝百叶卷帘。各自一个 Collection，渲染时开关。"""
    out = {}
    for side, sx in (("left", -1), ("right", 1)):
        g = group("door_%s_closed" % side)
        x = sx * (HX - 0.06)
        hy = (DOOR_Y1 - DOOR_Y0) / 2 - 0.012
        cy = (DOOR_Y0 + DOOR_Y1) / 2
        box("shutter_%s" % side, (0.020, hy, DOOR_H / 2 - 0.008),
            loc=(x, cy, DOOR_H / 2), material=M["shutter"], collection=g)
        # 一条条横向百叶片 —— 卷帘门就是靠这个认出来的
        n = 22
        for i in range(n):
            z = 0.06 + i * (DOOR_H - 0.14) / (n - 1)
            box("slat_%s_%d" % (side, i), (0.011, hy - 0.004, 0.0135),
                loc=(x - sx * 0.026, cy, z), material=M["alu"], collection=g)
        box("shutter_%s_seal" % side, (0.026, hy, 0.022), loc=(x, cy, 0.030),
            material=M["rubber"], collection=g)
        # 齐眼高的三条观察缝
        for k in range(3):
            box("slit_%s_%d" % (side, k), (0.008, 0.13, 0.010),
                loc=(x - sx * 0.030, cy - 0.42 + k * 0.42, 1.42),
                material=M["glass_dark"], collection=g)
        out[side] = g
    return out


def hall_lights(M):
    """走廊主照明。默认关，玩家按灯键才开 —— 这就是 light.left/right 两张叠加层。"""
    out = {}
    for side, sx in (("left", -1), ("right", 1)):
        g = group("hall_light_%s" % side)
        cy = (HALL_Y0 + HALL_Y1) / 2
        for xoff in (0.9, 2.4, 4.0):
            led_linear(g, M, (sx * (HX + xoff), cy, CEIL - 0.16), length=1.9,
                       axis="y", energy=300, on=True, lights_collection=g)
        point("hallspill_%s" % side, (sx * (HX + 0.45), cy, 1.5), energy=90,
              color=P["led"], radius=0.5, collection=g)
        out[side] = g
    return out


# ================================================================ 组装
# ---------------------------------------------------------------- 桌面风扇
## 值班台右边那台小风扇 —— 这屋里**唯一会动的实物**。
##
## 拆成两半是有意的：
##   · 底座 / 脖子 / 护罩 进 g_room，跟着房间一起渲。这样它有正确的接触
##     阴影、正确的环境光，看着是"放在桌上"而不是贴上去的。
##   · 三片扇叶挂在一个空物体 (fan_rotor) 上、单独一个 collection。渲亮度
##     梯子的时候把它藏掉，另外单渲一小段旋转序列当叠加层。
##     不这么拆的话，8 档亮度 x N 个角度会变成几十帧的组合爆炸。
##
## 三片叶子 = **120 度就是一个完整循环**。所以旋转序列只要覆盖 0…120 度，
## 首尾天然接得上，不用凑帧数。
FAN_LOC = (1.05, 0.16, DESK_Z + 0.025)      # 跟左边那盏台灯左右对称
FAN_R = 0.105                                # 护罩半径
FAN_BLADES = 3


def desk_fan(M, g_room, g_rotor):
    x, y, z = FAN_LOC
    cyl("fan_base", r=0.072, h=0.018, loc=(x, y, z + 0.009),
        material=M["alu_dark"] if "alu_dark" in M else M["black"],
        collection=g_room, verts=24)
    cyl("fan_stem", r=0.011, h=0.135, loc=(x, y, z + 0.085),
        material=M["black"], collection=g_room, verts=12)
    # 电机壳。风扇正对玩家（-Y），所以转轴是 Y 轴，圆柱要绕 X 转 90 度立起来
    cyl("fan_hub", r=0.032, h=0.062, loc=(x, y + 0.020, z + 0.175),
        rot=(90, 0, 0), material=M["black"], collection=g_room, verts=20)

    # 护罩：两道圈 + 一圈辐条。辐条用细长盒子绕一圈摆，比建网格便宜
    for ry, rr in ((-0.042, FAN_R), (0.030, FAN_R * 0.93)):
        torus("fan_ring%d" % int(ry * 1000), R=rr, r=0.0045,
              loc=(x, y + ry, z + 0.175), rot=(90, 0, 0),
              material=M["alu"] if "alu" in M else M["black"],
              collection=g_room)
    # 辐条要**薄**。第一版 y 半展给了 0.036（= 72mm 厚），渲出来那一圈粗黑条
    # 看着就像扇叶本身，真正的叶片全被它挡在后面 —— 护罩是铁丝笼子，不是叶片。
    for i in range(8):
        a = math.radians(i * 45.0)
        box("fan_spoke%d" % i, (0.0035, 0.004, FAN_R / 2),
            loc=(x + math.sin(a) * FAN_R / 2, y - 0.006,
                 z + 0.175 + math.cos(a) * FAN_R / 2),
            rot=(0, math.degrees(a), 0),
            material=M["alu"] if "alu" in M else M["black"],
            collection=g_room)

    # ---- 扇叶：挂在空物体上，转空物体就等于转整组叶片
    rotor = bpy.data.objects.new("fan_rotor", None)
    rotor.empty_display_size = 0.05
    g_rotor.objects.link(rotor)
    rotor.location = (x, y - 0.010, z + 0.175)

    for i in range(FAN_BLADES):
        a = 360.0 / FAN_BLADES * i
        b = box("fan_blade%d" % i, (0.034, 0.004, 0.045),
                loc=(0, 0, 0), material=M["black"], collection=g_rotor)
        # 先摆到半径上、再给一点桨距角（绕自身长轴拧），才像叶片不像纸片
        b.rotation_euler = Euler((math.radians(22), math.radians(a), 0), "XYZ")
        r = FAN_R * 0.58
        b.location = (math.sin(math.radians(a)) * r, 0.0,
                      math.cos(math.radians(a)) * r)
        # **不要设 matrix_parent_inverse。** 那一句是"子物体已经摆在世界坐标上、
        # 认爹时别动它"用的；这里 b.location 给的是**相对转子**的偏移，
        # 设了逆矩阵等于把父变换抵消掉，三片叶子会跑到世界原点
        # （房间正中的地板上）去，转子一转就满屋乱飞 —— 第一版就是这样，
        # 6 帧里 3 帧被桌子挡成空图。
        b.parent = rotor
    return rotor


def build():
    reset()
    setup("office", samples=72, engine="CYCLES", exposure=-1.05)
    world_hdri("modern_evening_street", strength=0.10)

    M = materials()
    g_room = group("room")
    shell(M, g_room)
    hallway(M, g_room)
    desk(M, g_room)
    # 值班台右手边摆一只牛来玩偶（用户令 2026-08-30）。
    # x=+0.95 是台灯（-0.95）的镜像位；那一带桌面本来是空的，
    # 而且正好在台灯的光锥边上，晚上看得见轮廓。
    # 桌上那只玩偶。**别放台灯的镜像位** —— 那儿是桌面风扇（FAN_LOC
    # 1.05, 0.16，护罩半径 0.105），第二版摆在 0.95/0.10 正好糊在护罩前面。
    # 挪到台面右前方那块真空地：夹板在 y>-0.32、马克杯在 x=0.50，都躲开了，
    # 而且离相机 1.2 米，玩家一眼就看得见。
    # z 必须是**台面**（DESK_Z + 桌板半厚 0.022），第一版少算了半厚，
    # 玩偶脚底陷进桌子 11mm。朝向：模型自身朝 -Y、相机也朝 +Y 看，
    # 所以 0 就是正对玩家，转一点点别像证件照（见 nl_plush 注释）。
    nl_plush(g_room, loc=(0.86, -0.45, DESK_Z + 0.022), rot=(0, 0, -40))
    workstation(M, g_room)
    wall_dressing(M, g_room)

    g_light = group("room_lights")
    g_emg = group("emergency_lights")
    lights_room(g_light, g_emg, M)
    street(g_light)

    # 桌面风扇：机身进房间，扇叶单独一组（渲亮度梯子时藏掉，见 build_office_flicker）
    g_rotor = group("fan_rotor")
    niulai_dressing(M, g_room)
    rotor = desk_fan(M, g_room, g_rotor)

    D = doors(M)
    H = hall_lights(M)

    cam = cam_pano(loc=CAM_LOC, hfov=HFOV)

    for g in list(D.values()) + list(H.values()):
        show(g, False)

    return dict(room=g_room, lights=g_light, emergency=g_emg,
                doors=D, halls=H, cam=cam, rotor=g_rotor, rotor_obj=rotor)


def door_rects():
    """两个门洞在 2048x720 上的实际像素矩形，用来核对/回写 manifest。"""
    out = {}
    for side, sx in (("left", -1), ("right", 1)):
        pts = [(sx * HX, y, z) for y in (DOOR_Y0, DOOR_Y1)
               for z in (0.0, DOOR_H)]
        out[side] = rect_px_pano(pts)
    return out


if __name__ == "__main__" or True:
    S = build()
    print("[office] built:", info())
    print("[office] door rects:", door_rects())
