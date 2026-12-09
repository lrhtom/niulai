"""
build_beginning_floor.py —— 3D 场景「beginning floor」

照三张实拍参考建的**计算机学会活动室**（B1 层）。参考里有人，
按用户令 2026-08-29「不要把人算上」，**场景里一个人都不放**。

参考 vs 这里的对应：

    参考照 1（机房那半边）   浅色板式办公桌两排 + 显示器 + 蓝布转椅、
                            墙上「计算机学会」横幅、右侧矮柜上的热水壶、
                            右墙大片起皮掉漆、灰水泥地
    参考照 2（门那半边）     深棕木质双开门 + 两块蓝色公告板、
                            左侧白色金属货架 + 摞起来的白塑料椅、
                            木质抽屉柜、堆满杂物的长条桌、电表箱
    视频缩略图              同一间屋，佐证了公告板 / 饮料 / 蓝椅 / 货架

**唯一的改动：把参考照 2 那扇木门换成电梯门**（用户令）。
所以这间屋子的叙事变成「电梯出来就是活动室」—— 正好当作游戏的起点层。

## 素材来源

**全部用 art/lib/ 里已经下好的 CC0 资产**（PolyHaven），不新下：
模型见 MODELS 表，贴图走 _kit.mats_all()。库里没有的两样东西自己拿基本体搭：
**电梯**（门/框/呼梯盘/楼层指示）和**蓝布转椅**（五爪脚 + 气杆 + 座背），
因为 PolyHaven 没有对口件 —— 硬拿 dining_chair_02 顶会丢掉"办公转椅"那个味道。

## 导出到 Godot（start.tscn 用的是实时 3D）

    bpy.ops.export_scene.gltf(filepath="3d/start_room.glb", export_format='GLB',
        export_image_format='JPEG', export_jpeg_quality=82,
        export_lights=False, export_cameras=False,     # <-- 这两个必须 False
        export_apply=True, export_yup=True)

**`export_lights=False` 是硬要求**，别改回 True：
  · 面光（这里的日光灯、补光、应急灯）glTF 根本不支持，导出时全丢；
  · 唯一能过去的 spot 会被换算成**坎德拉** —— 210 W 变成 `light_energy=11413.8`、
    `spot_range=4096`，把整个场景冲白；
  · 而且它埋在模型子树里，Godot 的 room 是 **instance 引用**，
    在里面改参数/删节点**存不下来**（改了下次加载又回来）。
灯一律在 Godot 端的 `Start/lights` 下建，那才是能编辑、能留存的。

贴图先降到 1024（`im.scale()`）再导，不然 95 MB；降完 53 MB。

## 渲染

EEVEE Next（见 memory/blender-mcp-setup.md：Arc iGPU 上 Cycles 太慢，
只有英雄镜头才切）。出图到 art/render/screen/beginning_floor.png。

在 Blender 里跑：
    exec(open(r"D:/godot/project/exp/art/script/build_beginning_floor.py",
              encoding="utf-8").read())
"""

import importlib
import math
import os
import sys

import bpy
from mathutils import Euler

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403


SCENE_NAME = "beginning floor"

# ================================================================ 尺寸表
# 照参考照的观感定的：一间偏长的活动室，层高不高（B1，压抑）。
# 电梯在 +Y 那头，横幅在 -Y 那头，两排桌子夹在中间。
W = 7.20          # 宽 X
D = 11.00         # 深 Y
H = 2.72          # 层高 —— 地下室，比常规 2.9 矮一截，压得住
WALL_T = 0.14

Y_BACK = D / 2.0          # +Y 后墙（电梯那面）
Y_FRONT = -D / 2.0        # -Y 前墙（横幅那面）
HX = W / 2.0

# ---- 电梯（用户令：参考照里那扇木门改成电梯门）
ELE_X = 1.15              # 不放正中 —— 参考照里门就是偏右的，正中太对称像渲染图
ELE_W = 1.10              # 单扇门宽，两扇合起来 2.20 的洞太宽，这是中分门半宽
ELE_H = 2.20
ELE_JAMB = 0.09           # 门套厚度
ELE_GAP = 0.012           # 两扇门中缝 —— 留一条才有"门是能开的"这个读数

# ---- 桌排
DESK_TOP = 0.745          # 板式办公桌台面高
DESK_D = 0.70             # 桌深
ROW_A_X = -1.55           # 左边那排（靠窗侧）
ROW_B_X = 1.45            # 右边那排
DESK_Y0 = -3.30           # 桌排起点 y
DESK_PITCH = 1.42         # 一个工位的间距

CAM_LOC = (-0.55, -4.60, 1.62)      # 站在屋子前段，平视望向电梯
CAM_LOOK = (0.65, 2.60, 1.28)
CAM_FOCAL = 24.0                    # 广角，把两排桌子和尽头的电梯一起收进来


# ================================================================ 材质
def materials():
    """主体来自 _kit.mats_all()，再补这间屋子特有的几种。"""
    M = mats_all()

    # 墙：参考照里是**发黄的米色涂料**，不是工程默认那种冷灰混凝土。
    # 拿 white_plaster 打底往暖里调 —— 直接用 concrete 会变成另一间屋子。
    M["wall_beige"] = pbr("mat_wall_beige", "plastered_wall_04", scale=0.40,
                          rough_mul=0.95, tint=(0.90, 0.795, 0.560),
                          fallback=(0.88, 0.78, 0.55), value=0.92)
    # 起皮掉漆那一片：同一张贴图压暗 + 更粗糙，贴成薄片叠在墙上（见 wall_peel）
    M["wall_peel"] = pbr("mat_wall_peel", "plaster_grey_04", scale=0.55,
                         rough_mul=1.0, tint=(0.78, 0.690, 0.500),
                         fallback=(0.76, 0.67, 0.49), value=0.80)
    # 地：水泥自流平，参考照里是灰的、有磨痕
    M["screed"] = mat_screed("mat_screed_floor", base=(0.315, 0.320, 0.325))

    # 桌面：浅色三聚氰胺板（参考照里偏米白，不是原木色）
    M["desktop"] = pbr("mat_desktop", "white_maple_veneer", scale=0.62,
                       rough_mul=0.55, tint=(0.68, 0.645, 0.575),
                       fallback=(0.66, 0.63, 0.56), value=0.62)
    # 桌子侧板/柜体：比台面深一档
    M["desk_body"] = mat("mat_desk_body", (0.395, 0.370, 0.325), rough=0.62,
                         spec=0.30)

    # 蓝布转椅 —— 参考照里最跳的一个颜色，全屋唯一的饱和色块
    M["chair_blue"] = pbr("mat_chair_blue", "cotton_jersey", scale=2.4,
                          rough_mul=1.0, tint=(0.075, 0.125, 0.275),
                          fallback=(0.075, 0.125, 0.275))
    # 白色塑料叠放椅（参考照 2 左边摞着的那摞）
    M["plastic_w"] = mat("mat_plastic_white", (0.560, 0.560, 0.545),
                         rough=0.46, spec=0.44)

    # 电梯：拉丝不锈钢门 + 深色门套
    M["ele_door"] = mat_brushed_alu("mat_ele_door",
                                    base=(0.395, 0.410, 0.425), rough=0.26)
    M["ele_jamb"] = mat_brushed_alu("mat_ele_jamb",
                                    base=(0.145, 0.152, 0.160), rough=0.40)
    # 楼层指示那条小屏：橙红点阵，电梯里那种
    M["ele_ind"] = mat_emit("mat_ele_ind", (0.90, 0.34, 0.10), 2.6,
                            base=(0.03, 0.02, 0.015))

    # 公告板：参考照 2 门两边那两块**蓝底白字**的板
    M["board_blue"] = mat("mat_board_blue", (0.055, 0.130, 0.310), rough=0.52,
                          spec=0.35)
    # 键盘键位图（程序化生成，见 keyboard_image）
    M["kbd"] = mat_keyboard()

    # 基座。**雕像本体不套材质**（用户令「材质不要变」），所以基座得自己
    # 承担"这是个展品"的读数 —— 深色、方正、比地面亮度低一档。
    M["plinth"] = mat("mat_plinth", (0.150, 0.148, 0.142), rough=0.72, spec=0.28)

    # 横幅/投影幕：参考照 1 墙上那张白色大幕
    M["banner"] = mat("mat_banner", (0.605, 0.600, 0.580), rough=0.86)
    M["logo_blue"] = mat("mat_logo_blue", (0.180, 0.265, 0.435), rough=0.70)
    return M


# ================================================================ 房间壳
def shell(M, g):
    """四面墙 + 地 + 顶。天花不用穿孔铝板 —— 这间屋是刷白的楼板。"""
    room_shell(g, M, W, D, H, floor="screed", wall="wall_beige",
               ceil_perf=False, t=WALL_T)

    # ---- 踢脚线：一圈深色窄条。参考照里有，而且它是**判断墙地交界**的关键，
    # 没有的话墙和地会糊成一片，房间看着像纸盒子。
    for (sz, lo) in (((HX, 0.012, 0.055), (0, Y_BACK - 0.012, 0.055)),
                     ((HX, 0.012, 0.055), (0, Y_FRONT + 0.012, 0.055)),
                     ((0.012, D / 2, 0.055), (-HX + 0.012, 0, 0.055)),
                     ((0.012, D / 2, 0.055), (HX - 0.012, 0, 0.055))):
        box("skirt", sz, loc=lo, material=M["desk_body"], collection=g)

    # ---- 起皮掉漆：参考照 1 右墙那一大片。
    #
    # **第一版是错的**：四块 0.5~1.3 米的大方片贴上去，渲出来读作"墙上挂了几张
    # 灰色板"，不是掉漆。掉漆的读数在**碎、多、边界不规则**上 —— 所以改成
    # 十几块小片、尺寸随机、位置抖开，并且让它们**成簇**（沿一条中线散开），
    # 像一片漆从一个点开始起。片也压薄到 3mm，厚了会在掠射光下投出条状阴影。
    import random as _rnd
    _rnd.seed(20260829)                    # 固定种子 —— 脚本要可重跑出同一张图

    def _peel_cluster(cx, cy, n, spread, axis):
        """在 (cx, cy) 附近撒 n 块小碎片。axis='x' 贴右墙，'y' 贴前墙。"""
        for i in range(n):
            du = _rnd.uniform(-spread[0], spread[0])
            dv = _rnd.uniform(-spread[1], spread[1])
            w_ = _rnd.uniform(0.055, 0.185)
            h_ = _rnd.uniform(0.045, 0.155)
            # **每片随机转一个角**：第二版全部轴对齐，十几个正方块贴在墙上
            # 读作"便利贴"不是掉漆。转角之后边界互相交错才像剥落。
            a = _rnd.uniform(-38, 38)
            if axis == "x":
                box("peel_%s_%d" % (cy, i), (0.003, w_, h_),
                    loc=(HX - 0.006, cx + du, cy + dv), rot=(a, 0, 0),
                    material=M["wall_peel"], collection=g)
            else:
                box("peelf_%s_%d" % (cy, i), (w_, 0.003, h_),
                    loc=(cx + du, Y_FRONT + 0.006, cy + dv), rot=(0, a, 0),
                    material=M["wall_peel"], collection=g)

    # 右墙：两簇，一大一小，高度错开（参考照里掉漆是从墙裙往上蔓延的）
    _peel_cluster(0.55, 1.45, 18, (0.95, 0.50), "x")
    _peel_cluster(2.30, 1.02, 8, (0.40, 0.30), "x")
    # 前墙一小簇，别只有一面墙脏
    _peel_cluster(-1.95, 1.85, 6, (0.35, 0.22), "y")


# ================================================================ 电梯
def elevator(M, g):
    """**用户令：把参考照里那扇木质双开门改成电梯门。**

    自己搭不用库里的模型：PolyHaven 没有电梯，而电梯门的读数全在
    「两扇中分 + 中缝 + 拉丝不锈钢 + 上方楼层指示」这几个特征上，
    拿普通门改反而不像。
    """
    x0 = ELE_X
    yw = Y_BACK - WALL_T / 2          # 门贴在后墙内表面上

    # ---- 门套：三边，比门洞大一圈，深色不锈钢
    box("ele_jamb_l", (ELE_JAMB, 0.06, ELE_H / 2 + ELE_JAMB),
        loc=(x0 - ELE_W - ELE_JAMB, yw - 0.02, ELE_H / 2 + ELE_JAMB / 2),
        material=M["ele_jamb"], collection=g)
    box("ele_jamb_r", (ELE_JAMB, 0.06, ELE_H / 2 + ELE_JAMB),
        loc=(x0 + ELE_W + ELE_JAMB, yw - 0.02, ELE_H / 2 + ELE_JAMB / 2),
        material=M["ele_jamb"], collection=g)
    box("ele_jamb_t", (ELE_W + ELE_JAMB * 2, 0.06, ELE_JAMB),
        loc=(x0, yw - 0.02, ELE_H + ELE_JAMB),
        material=M["ele_jamb"], collection=g)

    # ---- 门洞底：**原来这里有一块 ele_void 黑板，2026-08-30 用户令删了。**
    # 它是塞在两扇门后面防漏光的，代价是开门时得跟着一起藏起来
    # （elevator.gd 的 _dead），不藏就是“门开了、洞里还是一整块黑”。
    # 想加回来的话要注意：它排在 index 141，加回去会把 start.tscn 里
    # 6 条 index= 覆盖块全部往后推一位（floor / statue_niulai / 四面墙）。

    # ---- 中缝暗槽：光靠两扇门之间留空气缝，在正面光下几乎看不出来（第二版实测）。
    # 缝里塞一条深色薄板，中缝才有一条实打实的暗线。
    box("ele_seam", (ELE_GAP * 1.6, 0.012, ELE_H / 2 - 0.004),
        loc=(x0, yw - 0.040, ELE_H / 2), material=M["black"], collection=g)

    # ---- 两扇中分门。中缝 ELE_GAP —— 留一条才读得出"这是能开的门"
    for sx, tag in ((-1, "l"), (1, "r")):
        half = (ELE_W - ELE_GAP) / 2.0
        box("ele_door_%s" % tag, (half, 0.028, ELE_H / 2),
            loc=(x0 + sx * (half + ELE_GAP), yw - 0.055, ELE_H / 2),
            material=M["ele_door"], collection=g, bevel=0.004)

    # ---- 楼层指示：门楣上方一条小屏 + 边框
    box("ele_ind_frame", (0.26, 0.03, 0.115),
        loc=(x0, yw - 0.075, ELE_H + ELE_JAMB * 2 + 0.13),
        material=M["ele_jamb"], collection=g)
    box("ele_ind", (0.205, 0.012, 0.075),
        loc=(x0, yw - 0.095, ELE_H + ELE_JAMB * 2 + 0.13),
        material=M["ele_ind"], collection=g)

    # ---- 呼梯盘：门右侧，一块竖长面板 + 上下两颗按钮
    px = x0 + ELE_W + ELE_JAMB * 2 + 0.19
    box("ele_call", (0.075, 0.02, 0.135), loc=(px, yw - 0.06, 1.14),
        material=M["ele_jamb"], collection=g, bevel=0.006)
    for i, dz in enumerate((0.048, -0.048)):
        cyl("ele_btn%d" % i, r=0.019, h=0.012,
            loc=(px, yw - 0.075, 1.14 + dz), rot=(90, 0, 0),
            material=M["ele_ind"] if i == 0 else M["black"], collection=g)
    return g


# ================================================================ 公告板 / 墙面装饰
def wall_dressing(M, g):
    yb = Y_BACK - WALL_T / 2 - 0.012

    # ---- 参考照 2：电梯（原木门）两边各一块蓝色公告板，上面糊满白纸
    for sx in (-1, 1):
        bx = ELE_X + sx * (ELE_W + ELE_JAMB * 2 + 0.62)
        if abs(bx) > HX - 0.55:               # 靠墙太近就跳过，别穿墙
            continue
        box("board%d" % sx, (0.44, 0.018, 0.56), loc=(bx, yb, 1.52),
            material=M["board_blue"], collection=g, bevel=0.006)
        # 板上贴的白纸：错开摆几张，别整齐 —— 整齐了像海报框不像公告板
        for j, (dx, dz, w_, h_) in enumerate(
                [(-0.20, 0.14, 0.16, 0.21), (0.16, 0.16, 0.15, 0.19),
                 (-0.10, -0.20, 0.19, 0.15)]):
            box("bpap%d_%d" % (sx, j), (w_, 0.004, h_),
                loc=(bx + dx, yb - 0.012, 1.52 + dz),
                material=M["paper"], collection=g)

    # ---- 后墙上零散的白纸通知（参考照 2 门右边那几张红字的）
    for i, (x, z, w_, h_) in enumerate([(-2.45, 1.78, 0.13, 0.18),
                                        (-2.05, 1.55, 0.11, 0.15),
                                        (2.85, 1.85, 0.12, 0.17)]):
        if abs(x) > HX - 0.25:
            continue
        box("note%d" % i, (w_, 0.004, h_), loc=(x, yb, z),
            material=M["paper"], collection=g)

    # ---- 参考照 1：前墙那张「计算机学会」横幅（投影幕）
    box("banner", (2.25, 0.02, 0.98), loc=(0.0, Y_FRONT + WALL_T / 2 + 0.02,
                                           1.78),
        material=M["banner"], collection=g)
    # logo：四条竖杠，参考照里就是这个形状（不写字 —— 字在游戏里走 Label）
    for i, (dx, hh) in enumerate(((-0.195, 0.20), (-0.065, 0.26),
                                  (0.065, 0.22), (0.195, 0.16))):
        box("logo%d" % i, (0.042, 0.006, hh),
            loc=(dx, Y_FRONT + WALL_T / 2 + 0.035, 2.06 - (0.26 - hh)),
            material=M["logo_blue"], collection=g)


# ================================================================ 桌 / 椅
def swivel_chair(M, g, loc, rot_z=0.0, tag=""):
    """蓝布办公转椅。库里没有对口的 —— PolyHaven 那几把是餐椅/吧椅/塑料椅，
    丢了"五爪脚 + 气杆"这两个特征就不是办公椅了，所以拿基本体搭。"""
    x, y = loc
    rz = math.radians(rot_z)

    def rot(dx, dy):
        """把相对椅子的偏移绕 Z 转到世界。"""
        return (x + dx * math.cos(rz) - dy * math.sin(rz),
                y + dx * math.sin(rz) + dy * math.cos(rz))

    # 五爪脚
    for i in range(5):
        a = rz + math.radians(72 * i + 18)
        L = 0.245
        px, py = x + math.cos(a) * L * 0.55, y + math.sin(a) * L * 0.55
        b = box("ch_leg%s_%d" % (tag, i), (L * 0.55, 0.020, 0.017),
                loc=(px, py, 0.046), material=M["plastic_d"], collection=g)
        b.rotation_euler = Euler((0, 0, a), "XYZ")
        cyl("ch_cast%s_%d" % (tag, i), r=0.026, h=0.022,
            loc=(x + math.cos(a) * L, y + math.sin(a) * L, 0.026),
            material=M["black"], collection=g)
    # 气杆
    cyl("ch_gas%s" % tag, r=0.032, h=0.30, loc=(x, y, 0.21),
        material=M["steel"], collection=g)
    # 座 + 靠背
    sx_, sy_ = rot(0, 0)
    seat = box("ch_seat%s" % tag, (0.235, 0.225, 0.038),
               loc=(sx_, sy_, 0.395), material=M["chair_blue"],
               collection=g, bevel=0.018)
    seat.rotation_euler = Euler((0, 0, rz), "XYZ")
    bx_, by_ = rot(0, -0.215)
    back = box("ch_back%s" % tag, (0.225, 0.035, 0.235),
               loc=(bx_, by_, 0.635), material=M["chair_blue"],
               collection=g, bevel=0.018)
    back.rotation_euler = Euler((math.radians(-8), 0, rz), "XYZ")


def desks(M, g):
    """两排板式办公桌。参考照里是**长条连排**不是独立课桌，所以整排一块台面。"""
    n = 4
    for row, (rx, face) in enumerate(((ROW_A_X, 1), (ROW_B_X, -1))):
        y0 = DESK_Y0
        y1 = DESK_Y0 + DESK_PITCH * n
        yc = (y0 + y1) / 2.0
        L = (y1 - y0) / 2.0
        # 台面
        box("dtop%d" % row, (DESK_D / 2, L, 0.019), loc=(rx, yc, DESK_TOP),
            material=M["desktop"], collection=g, bevel=0.006)
        # 前挡板（参考照里桌子朝走道那一侧有块下垂的板）
        box("dpan%d" % row, (0.012, L, 0.155),
            loc=(rx + face * (DESK_D / 2 - 0.02), yc, DESK_TOP - 0.115),
            material=M["desk_body"], collection=g)
        # 侧腿板：两端 + 中间一块
        for t in (0.0, 0.5, 1.0):
            yy = y0 + (y1 - y0) * t
            box("dleg%d_%s" % (row, t), (DESK_D / 2 - 0.02, 0.018,
                                         DESK_TOP / 2 - 0.01),
                loc=(rx, yy, (DESK_TOP - 0.02) / 2),
                material=M["desk_body"], collection=g)
        # 工位：显示器 + 椅子
        for i in range(n):
            yy = y0 + DESK_PITCH * (i + 0.5)
            monitor(M, g, (rx - face * 0.10, yy), face, tag="%d_%d" % (row, i))
            swivel_chair(M, g, (rx + face * 0.62, yy),
                         rot_z=(90 if face > 0 else -90) + (12 if i % 2 else -7),
                         tag="_%d_%d" % (row, i))


# ================================================================ 键盘贴图
## 键盘顶面的键位图。**程序化生成，不下素材** —— PolyHaven 之类的 CC0 库
## 没有"键盘俯视图"这种东西，而真按 100 多个键建模型，八套键盘就是上千个方块。
##
## 用 numpy 直接写 bpy.data.images 的像素：Blender 自带 numpy 但**没有 PIL**，
## 所以不能像 art/svg/ 那批脚本那样用 PIL 画。
##
## 尺寸按键盘实际比例来：键盘盒是 0.37 x 0.124 米（≈3:1），
## 贴图取 1024x344 正好对上，不会横竖拉伸。
KB_TEX_W, KB_TEX_H = 1024, 344

## 每行的键宽（相对单位，1.0 = 一个标准字母键）。照真键盘的排布来 ——
## 数字行和字母行的行末长键、左下角的修饰键，这些是"一眼看出是键盘"的关键，
## 排成整齐的网格反而像计算器。
KB_ROWS = [
    [1.0] * 13 + [1.9],                                   # 数字行 + Backspace
    [1.5] + [1.0] * 12 + [1.4],                           # Tab + QWERTY
    [1.8] + [1.0] * 11 + [2.1],                           # Caps + ASDF + Enter
    [2.3] + [1.0] * 10 + [2.6],                           # Shift + ZXCV + Shift
    [1.3, 1.3, 1.3, 6.2, 1.3, 1.3, 1.3, 1.3],             # 底行 + 空格
]


def keyboard_image(name="kbd_top"):
    """生成键盘顶面贴图，返回 bpy.types.Image。同名直接复用。"""
    if name in bpy.data.images:
        return bpy.data.images[name]
    import numpy as np

    W, H = KB_TEX_W, KB_TEX_H
    # **色差必须拉得很开。** 第一版 机身 0.055 / 键帽 0.145 在引擎里渲出来
    # 就是一块平板 —— 键盘在屏幕上只有约 40 像素宽，一行 14 个键平均每键 3 像素，
    # mipmap 会把这点差异直接抹平，何况它还待在房间最暗的角落。
    # 这个尺度下能读出来的**只有高对比**，不是更多细节（天花板那次是反过来的教训）。
    BODY = (0.018, 0.019, 0.021)      # 机身：压到接近全黑
    KEY = (0.330, 0.336, 0.345)       # 键帽：拉到机身的 18 倍亮度
    LIP = (0.560, 0.568, 0.580)       # 键帽上沿高光
    a = np.zeros((H, W, 3), dtype=np.float32)
    a[:, :] = BODY

    pad = int(H * 0.075)              # 机身四周留边
    gap = max(3, int(H * 0.030))      # 键与键之间的缝。**要够宽** ——
                                  # 2px 的缝缩到屏幕上就没了，键会连成一片
    n = len(KB_ROWS)
    rh = (H - pad * 2 - gap * (n - 1)) // n

    for r, row in enumerate(KB_ROWS):
        y0 = pad + r * (rh + gap)
        y1 = y0 + rh
        units = sum(row)
        usable = W - pad * 2 - gap * (len(row) - 1)
        x = float(pad)
        for w in row:
            kw = usable * (w / units)
            x0, x1 = int(round(x)), int(round(x + kw))
            if x1 > x0 + 1 and y1 > y0 + 1:
                a[y0:y1, x0:x1] = KEY
                a[y0:y0 + 2, x0:x1] = LIP        # 上沿高光
            x += kw + gap

    # Blender 的图像是**从下往上**存的，直接塞进去会上下颠倒 ——
    # 这张图有明确的上下（数字行在上、空格在下），必须翻。
    a = a[::-1]
    img = bpy.data.images.new(name, W, H, alpha=False)
    px = np.ones((H, W, 4), dtype=np.float32)
    px[:, :, :3] = a
    img.pixels.foreach_set(px.reshape(-1))
    img.pack()                        # 打包进 .blend，导出 glTF 时才带得走
    return img


def mat_keyboard(name="mat_kbd"):
    """键盘材质：上面那张键位图接到 Base Color。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = _lib.mat(name, (0.06, 0.06, 0.065), rough=0.62, spec=0.30)
    nt, bsdf = m.node_tree, bsdf_of(m)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = keyboard_image()
    tex.location = (-400, 0)
    # **直连 Base Color，中间不加 Mapping / tint 节点。**
    # 那些是程序化的，glTF 导不出去（房间墙面就是这么丢的贴图）；
    # 直连的图像纹理才会被打包进 glb。
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def kb_uv(obj):
    """给键盘盒写 UV：顶面铺满整张贴图。

    **用局部坐标不用世界坐标** —— 键盘是转过 ±90° 的，
    按世界坐标投影会让左右两排的键盘贴图横竖颠倒。
    """
    me = obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    sx, sy = max(xs) - min(xs), max(ys) - min(ys)
    x0, y0 = min(xs), min(ys)
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv[li].uv = ((co.x - x0) / sx, (co.y - y0) / sy)


def monitor(M, g, loc, face, tag=""):
    """显示器 + 键盘。屏幕**是灭的** —— 这是起点层，还没通电的读数。"""
    x, y = loc
    rz = math.radians(90 if face > 0 else -90)
    # 底座 + 立柱
    cyl("mo_base%s" % tag, r=0.085, h=0.014, loc=(x, y, DESK_TOP + 0.026),
        material=M["plastic_d"], collection=g)
    box("mo_stem%s" % tag, (0.022, 0.016, 0.075), loc=(x, y, DESK_TOP + 0.10),
        material=M["plastic_d"], collection=g)
    # 屏（16:9，24 寸 ≈ 0.53 x 0.30）
    scr = box("mo_scr%s" % tag, (0.267, 0.020, 0.158),
              loc=(x, y, DESK_TOP + 0.255), material=M["black"],
              collection=g, bevel=0.005)
    scr.rotation_euler = Euler((0, 0, rz), "XYZ")
    face_ = box("mo_face%s" % tag, (0.252, 0.004, 0.143),
                loc=(x - face * 0.021, y, DESK_TOP + 0.258),
                material=M["monitor_off"], collection=g)
    face_.rotation_euler = Euler((0, 0, rz), "XYZ")
    # 键盘
    kb = box("mo_kb%s" % tag, (0.185, 0.062, 0.010),
             loc=(x + face * 0.235, y, DESK_TOP + 0.024),
             material=M["kbd"], collection=g, bevel=0.003)
    kb.rotation_euler = Euler((0, 0, rz), "XYZ")
    kb_uv(kb)


# ================================================================ 库里的模型
# id -> (位置, 绕Z度数, 目标最大边米数)。**必须给 target_size** ——
# PolyHaven 有几个资产是按十几倍尺寸传的（steel_frame_shelves_01 实测 21.41 米），
# 不给的话进场就是一堵横在镜头前的墙，_kit.import_model 会打警告但不会拦。
MODELS = [
    # ---- 参考照 2：左墙的金属货架 + 摞起来的塑料椅 + 抽屉柜
    ("steel_frame_shelves_01", (-2.92, 3.30, 0), 0, 1.95),
    ("worn_metal_rack", (-2.95, 1.75, 0), 0, 1.80),
    ("drawer_cabinet", (2.95, 3.05, 0), -90, 0.95),
    ("cardboard_box_01", (-2.55, 4.05, 0), 22, 0.52),
    ("plastic_crate_02", (-2.35, 2.55, 0), -14, 0.48),
    ("plastic_crate_03", (-2.38, 2.55, 0.30), 8, 0.46),
    # ---- 参考照 1：右侧矮柜上的热水壶 / 水桶
    ("jug_01", (2.75, 3.42, 0.95), 15, 0.26),
    ("plastic_bottle_gallon", (2.55, 2.55, 0), 0, 0.48),
    # ---- 桌面杂物
    ("office_notepads", (-1.30, -2.35, DESK_TOP + 0.02), 12, 0.24),
    ("stationery_supplies", (1.20, -1.05, DESK_TOP + 0.02), -20, 0.22),
    ("binder_notebook", (-1.72, 0.45, DESK_TOP + 0.02), 34, 0.30),
    ("classic_laptop", (1.62, 1.85, DESK_TOP + 0.02), 168, 0.36),
    ("book_encyclopedia_set_01", (2.98, 3.05, 0.86), 90, 0.34),
    ("desk_lamp_arm_01", (-1.78, -3.05, DESK_TOP + 0.02), 130, 0.42),
    # ---- 地面
    ("metal_trash_can", (2.72, -1.35, 0), 0, 0.55),
    ("potted_plant_02", (2.88, 1.15, 0), 0, 0.62),
    ("potted_plant_01", (-2.92, -2.65, 0), 0, 0.70),
    # ---- 墙上
    ("power_box_01", (-HX + 0.10, 4.35, 1.55), 90, 0.42),
    ("wall_clock", (HX - 0.09, 3.95, 2.05), -90, 0.32),
    ("fire_alarm", (-HX + 0.09, -3.60, 1.72), 90, 0.20),
]


def props(g):
    """把库里的 CC0 模型摆进去。缺件不致命 —— import_model 会打印跳过。"""
    ok, miss = [], []
    for mid, loc, rz, size in MODELS:
        o = import_model(mid, loc=loc, rot=(0, 0, rz),
                         target_size=size, collection=g, verbose=False)
        (ok if o else miss).append(mid)
    print("[bf] 模型进场 %d 个；缺件 %d 个 %s" % (len(ok), len(miss), miss))
    return ok, miss


# ---- 牛来雕像（用户令 2026-08-29）
NIULAI_GLB = "niulai-front-reference-v1-v7.glb"
## 那个 glb 里除了牛本体还夹带一颗 2 米的"棱角球"。不扔的话
## import_model 的 target_size 会拿它当最大边归一化 —— 渲出来就是一颗白球。
## 三个名字都列上：文件里叫中文名，导入器有时会按 Icosphere/Sphere 重命名。
NIULAI_DROP = ("棱角球", "Icosphere", "Sphere")

STATUE_XY = (2.58, 0.25)      # 右侧空档：桌排最右到 x=1.80，右墙内表面 3.60
STATUE_PLINTH_H = 0.70
STATUE_H = 1.40               # 雕像本体高度。比真人小一号 —— 它是摆件不是人


def statue(M, g):
    """牛来雕像。

    **保留模型自带的材质**（用户令 2026-08-29「材质不要变」）。
    第一版把整只牛换成了石材想让它"像雕像"，用户不要 —— 所以雕像的读数
    全靠**基座**：底下垫一个台子，它就是个摆出来的展品，不是站在地上的玩偶。

    朝向：这批模型自身朝 **-Y**（build_char.YAW_OFFSET 那条注释验过），
    而相机在 y=-4.6 往 +Y 看，所以基本不用转就是面对镜头，
    只微调一点让它稍微侧向过道，别像证件照那样正对。
    """
    x, y = STATUE_XY
    # 基座：上下两段，上段收一圈，这样才像个台子不像个箱子
    box("plinth_b", (0.30, 0.30, STATUE_PLINTH_H / 2 - 0.03),
        loc=(x, y, STATUE_PLINTH_H / 2 - 0.03),
        material=M["plinth"], collection=g, bevel=0.008)
    box("plinth_t", (0.34, 0.34, 0.03),
        loc=(x, y, STATUE_PLINTH_H - 0.03),
        material=M["plinth"], collection=g, bevel=0.006)

    e = import_model("niulai", loc=(x, y, STATUE_PLINTH_H),
                     rot=(0, 0, 22), target_size=STATUE_H,
                     file=NIULAI_GLB, drop=NIULAI_DROP,
                     collection=g, name="statue_niulai", verbose=False)
    if e is None:
        print("[bf] !! 牛来模型没导进来，雕像只剩基座")
        return None

    # **不动材质。** 模型自带的橙牛贴图原样保留。
    return e


def stacked_chairs(M, g, loc, n=6):
    """参考照 2 左边摞着的那摞白塑料椅。库里的 plastic_monobloc_chair_01
    是单把，摞起来要自己叠 —— 每把往上 0.09、往后 0.02，这是真椅子摞起来的样子。"""
    x, y = loc
    got = 0
    for i in range(n):
        o = import_model("plastic_monobloc_chair_01",
                         loc=(x + i * 0.012, y - i * 0.021, i * 0.092),
                         rot=(0, 0, -96 + i * 1.6),
                         target_size=0.86, collection=g, verbose=False)
        if o:
            got += 1
    if got == 0:      # 库里没有就拿方块顶一摞，别在画面里留个空
        for i in range(n):
            box("stk%d" % i, (0.21, 0.21, 0.016),
                loc=(x, y - i * 0.02, 0.42 + i * 0.09),
                material=M["plastic_w"], collection=g)
    return got


# ================================================================ 灯
def lights(M, g_fix, g_lamp):
    """日光灯管为主。基调见 memory/art-style-night-campus.md ——
    **冷白 LED / 应急绿 / 路灯橙三光对撞**，这里前两种都有：
    顶上冷白日光灯，电梯口一盏应急绿。橙的那路在这间没有窗的屋里给不了，
    改由电梯楼层指示那点橙红补一小块，免得整屋只剩青白两色。"""
    # ---- 顶灯：两排吊装日光灯管，跟桌排对齐
    #
    # **导入的 mounted_fluorescent_lights 自带的材质不发光**，只导模型的话
    # 天花上就是几条黑杠（第一版渲出来就是这样）。所以**每盏都额外贴一条
    # 自发光灯管**在模型正下方 —— 灯具"自己看着在亮"这件事，观众是靠这条
    # 亮条读出来的，光源本身在画面里是看不见的。
    for row_x in (ROW_A_X - 0.15, ROW_B_X + 0.15):
        for k in range(3):
            yy = -3.0 + k * 2.9
            # **不用 mounted_fluorescent_lights 那个模型**：它进场是十几根粗黑杠，
            # 渲出来像天花上爬满了管道，比不放还糟（第二版实测）。
            # 日光灯的读数很简单 —— 一个浅色灯槽 + 一条发亮的管，自己搭更干净。
            box("fxbody_%s_%d" % (row_x, k), (0.072, 0.585, 0.030),
                loc=(row_x, yy, H - 0.105), material=M["alu"],
                collection=g_fix)
            box("fxtube_%s_%d" % (row_x, k), (0.052, 0.560, 0.014),
                loc=(row_x, yy, H - 0.142), material=M["led"],
                collection=g_fix)
            # 真光源：面光，冷白。**面积给足** —— 点光在这种大平面上会
            # 打出一圈很假的硬边热点，参考照里的日光灯是均匀铺开的。
            # 能量从 52 提到 145：第一版整屋压得只剩剪影，天花全黑。
            area("lamp_%s_%d" % (row_x, k), loc=(row_x, yy, H - 0.17),
                 size=(0.16, 1.15), energy=145.0, color=(0.90, 0.945, 1.0),
                 collection=g_lamp)

    # ---- 打天花：日光灯是吊装的，管子上方那片楼板该有反光。
    # 少了这一路，天花永远是死黑的一整片，房间读不出层高。
    for yy in (-3.0, 0.2, 3.2):
        area("lamp_ceil_%s" % yy, loc=(0, yy, H - 0.05), rot=(180, 0, 0),
             size=(3.2, 2.2), energy=26.0, color=(0.86, 0.90, 0.98),
             collection=g_lamp)

    # ---- 电梯口：一盏冷白筒灯把门打亮（那是画面的视觉终点，得压得住）
    # rot / angle 都是**度数** —— 这套库所有 rot 参数内部都会 math.radians，
    # 传弧度进来就是二次转换，灯会歪到墙里去。
    spot("lamp_ele", loc=(ELE_X, Y_BACK - 1.05, H - 0.06),
         rot=(20, 0, 0), energy=210.0, color=(0.86, 0.92, 1.0),
         angle=84.0, blend=0.50, collection=g_lamp)

    # ---- 应急绿：安全出口灯，挂在电梯左上。三光对撞里的那一路绿。
    exit_sign(g_fix, M, loc=(ELE_X - ELE_W - 0.75, Y_BACK - WALL_T - 0.06,
                             ELE_H + 0.16),
              energy=11.0, lights_collection=g_lamp)

    # ---- 环境底光：没有它 EEVEE 下阴影会死黑成一片。很弱，只托底。
    area("lamp_fill", loc=(0, -1.0, H - 0.5), size=(4.0, 7.0), energy=22.0,
         color=(0.62, 0.66, 0.74), collection=g_lamp)
    world((0.030, 0.031, 0.036), 0.26)


# ================================================================ 组装
def build():
    reset()
    setup("screen", samples=64, engine="EEVEE", exposure=0.15)

    # **场景名按用户令定成 "beginning floor"**（带空格，原样）
    bpy.context.scene.name = SCENE_NAME

    M = materials()
    # 显示器灭屏：mats_all 里的 "screen" 是亮的，这里要灭的
    M["monitor_off"] = mat("mat_mon_off", (0.017, 0.019, 0.022), rough=0.20,
                           spec=0.70)

    g_room = group("room")
    shell(M, g_room)
    elevator(M, g_room)
    wall_dressing(M, g_room)

    g_furn = group("furniture")
    desks(M, g_furn)
    stacked_chairs(M, g_furn, (-2.62, 0.35), n=6)
    statue(M, g_furn)

    g_prop = group("props")
    ok, miss = props(g_prop)

    g_fix = group("light_fixtures")
    g_lamp = group("lamps")
    lights(M, g_fix, g_lamp)

    cam = camera(loc=CAM_LOC, look_at=CAM_LOOK, focal=CAM_FOCAL)
    return dict(room=g_room, furniture=g_furn, props=g_prop,
                fixtures=g_fix, lamps=g_lamp, cam=cam,
                models_ok=ok, models_missing=miss)


if __name__ == "__main__" or True:
    S = build()
    print("[beginning floor] scene =", bpy.context.scene.name)
    print("[beginning floor] built:", info())
