# -*- coding: utf-8 -*-
"""render_wolf_fix.py —— 3F 狼的维修室，三张图

    D:/blender.exe -b --python art/script/headless.py -- wolffix
    D:/blender.exe -b --python art/script/headless.py -- wolffix preview

出四张，**同一套场景、同一间屋**，只换相机、镜头和谁可见：

    2d/f3/wolf_fix.png       房间（**不含狼**）—— 玩家看到的背景
    2d/f3/wolf_fix_wolf.png  只有狼，透明底 —— 抠图独立，Godot 里单独一层
    2d/f3/wolf_twitch.png    **同一只狼抽搐那一下**，同机位同画幅，只换姿势
    2d/f3/wolf_pov.png       **从狼的眼睛回看** —— 机器人视角背景，**特意渲得很大**

只想重出其中几张：

    D:/blender.exe -b --python art/script/headless.py -- wolffix pov twitch

## 狼为什么单独出一张

用户令 2026-09-03「狼抠图独立」。分开的好处是狼可以在 Godot 里单独动
（呼吸、抽搐、被点击时高亮），而背景一动不动。合成一张的话这些全做不了。

**抠图是"全身、不管遮挡"**（memory/char-cutout-full-body，2026-08-28 用户令）：
渲狼那一遍把房间所有物体设成 `visible_camera = False` —— 家具对相机隐身，
所以抠出来永远是完整的一只狼，而不是被检修架切掉半条腿。
用 holdout 挖洞是另一回事（那会按遮挡关系切），这里**不用**。

## 机器人视角为什么这么大一张（2026-09-03 改）

用户令：「狼视觉可以上下左右移动，**移动范围是视角大小的 1 倍**」。

"移动范围 = 一个视角" 意味着**画面要能左右各滑半个屏、上下各滑半个屏**，
也就是这张图铺出来必须至少是视口的 **2 倍**（2560x1600 -> 5120x3200）。
原来那张 2048x960 铺出来才 3481x1632 —— 横着只多出 921 像素，竖着几乎没有余量，
滑不动。

所以这张单独换一套参数：

    画幅   3840x2400（**16:10**，跟视口同比，不是别的三张的 2048x960）
    焦距   13mm（别的三张是 18mm）—— 视野从 90 度开到 108 度
    铺放   Godot 里 scale 1.40 -> 5376x3360

5376x3360 比"视口的 2 倍"还多出四边各 128 / 80 像素 —— 那是**留给抽搐抖动的**，
不然滑到边上再一抖就会露出图外的黑边。

焦距为什么是 13 不是更广：窗口（看得见的那 2560 宽）在 13mm 下大约 67 度，
像一支 28mm 镜头，是个正常的视野；再广下去整张图会到 128 度，
直线投影在这个角度上四角会拉得很难看。

## 抽搐那一张

用户令 2026-09-03「渲染狼抽动 png，病毒越多抽动越快」。**同机位、同画幅、
同抠图规则**，只把狼整个人往前一送、拧一下 —— Godot 里两张贴图来回切就是抽搐。
分两张贴图而不是做骨骼动画：这只 glb 没有可用动画（memory/character-models-niulai），
而"抽一下"本来就该是**两帧硬切**，越硬越像机器在抽。

## 机器人视角为什么要单独渲一张

用户令 2026-09-03「机器人视觉是一堆 ui + 滤镜 + 玩家身后建筑室的图片」。
所以进入狼的机体的机体之后，背景不是别的，就是**这间屋从狼那个位置往回看**的样子 ——
门、货架、工具车，也就是玩家刚才站的地方。UI 和滤镜在 Godot 里叠。

门开在**南墙**（玩家背后）就是为了这张：回看时看得见门，读得出"我在往外看"。

## 这间屋是干什么的

3F 制作部的狼在这儿做**AI 维护**。所以北墙是一整排训练机柜（发光屏），
屋子中间是检修架，狼躺在上面，缆线从架子拉到机柜 —— 一眼看出
"这只东西正被接在什么上面"。设定见 NIULAI.md：那批玩偶的权重没训练完。
"""

import importlib
import os
import shutil
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib                       # noqa: E402
importlib.reload(_lib)
from _lib import *                # noqa: F403,E402

import _kit                       # noqa: E402
importlib.reload(_kit)
from _kit import *                # noqa: F403,E402

import bpy                        # noqa: E402

# ---------------------------------------------------------------- 尺寸
## 屋子。跟 floor3f_geom 的 `wfix` 对得上：(41,40)-(47,46) = 6 x 6 m。
W, D, H = 6.0, 6.0, 3.20
EYE = 1.62                        # 眼高，跟 2F 那几张同一个数

W_PX, H_PX = 2048, 960            # 跟 fix_room.png 同档
FOCAL = 18.0                      # 水平 90 度
SAMPLES = 96

## 机器人视角单独一套（理由见文件头）。**改这三个数就要同步改
## gen_wolf_fix_scene.py 的 POV_W/POV_H/POV_SCALE**，那边有断言兜着。
POV_PX = (3840, 2400)             # 16:10，跟视口同比
POV_FOCAL = 13.0                  # 整张 108 度，可见窗口约 67 度

## 检修台。**狼不站在上面** —— 第一版让它站台上，1.86 m 的狼加 0.62 m 的台
## 头顶到 2.5 m，在 3.2 m 的屋里几乎顶到灯，而且离相机太远看不清。
## 现在台子退到后面当工作台，狼站地上、正对玩家。
## **y 从 2.00 挪到 1.86**：台子半深 0.40，后沿原来落在 2.40，
## 而机柜正面在 2.35 —— 也就是台面后 50 毫米一直**扎在柜子里**。
## 挪完后沿 2.26，留 90 毫米空隙。
## （这个穿模从第一版就有，机柜加了踢脚板和亮屏之后才看得出来。）
RIG = dict(loc=(0.05, 1.86), w=1.60, d=0.80, h=0.90)

## 狼站哪。地上，台子前面，正对玩家 —— 它是这屋的主体，要占满画面。
WOLF_AT = (0.05, -0.30)
## 朝向。**0 是正面**（有耳朵有眼睛），180 是屁股 —— 拿两个朝向各渲一张比出来的，
## 别再改（glb 的正面就是 +Y，而相机在 -Y 看过来）。
WOLF_YAW = 0.0

## 狼。**2.10 是体长不是身高**（build_char.CHARS["wolf"] 量过：最大边是 Y）。
WOLF_LEN = 2.10
## 抽搐那一帧：整只往前一送、拧一下。绕的是**脚底中心**（import_model 的
## holder 就落在那儿），所以脚不动、身子甩出去 —— 像一次痉挛，不像整体平移。
## 幅度是拿半尺寸预览比出来的：再大就成了"换了个姿势"，读不出是同一只在抽。
WOLF_TWITCH_ROT = (5.0, -9.0, 20.0)
WOLF_TWITCH_OFF = (0.08, -0.16, 0.06)
WOLF_GLB = "wolf-v5.glb"
WOLF_DROP = ("棱角球", "Icosphere", "Sphere")   # glb 夹带的参考球，比本体还大

## 玩家站在南边看北墙那排机柜。
CAM_LOC = (0.0, -2.80, 1.70)
CAM_AIM = (0.05, 0.30, 1.05)      # 略低于眼高：看地上的狼，不看天花

## 狼的眼睛往回看（机器人视角）。头在架子前端、离地约 1.55。
## 严格按头的位置（y=-1.32）离南墙只有 1.7 米，90 度视角下几乎全是一面墙。
## 往屋里退到 -0.60：**这是有意的一点点作弊** —— 机器人视角要读得出
## "我在往外看"，得同时看见门、工具车和货架，玩家不会去量那 0.7 米。
POV_LOC = (0.05, -0.60, 1.52)
POV_AIM = (0.35, -3.05, 1.05)     # 偏向门口那一侧

OUT_DIR = "f3"
TEX_DIR = os.path.join(_lib.PROJ, "2d", "f3")

SHOTS = ("wolf_fix", "wolf_fix_wolf", "wolf_twitch", "wolf_pov")
## 命令行上的简称 -> 正式名
ALIAS = {"room": "wolf_fix", "wolf": "wolf_fix_wolf",
         "twitch": "wolf_twitch", "pov": "wolf_pov"}


# ================================================================ 灯的颜色
#
# 用户令 2026-09-03：「背景的机器灯光不要使用粉色，使用纯红色 / 纯绿色」。
#
# 原来那版是**青色底上做色相漂**，漂到蓝紫那一段、又被 strength 7 曝到接近白，
# 出来就是粉的。现在从根上没有中间色：只有下面这两档，中间不插值。

LIGHT_GRN = (0.05, 0.95, 0.12)
LIGHT_RED = (0.95, 0.06, 0.05)

## 屏 / 灯的**目标视亮度**（Rec.709），拿原来那档青色和绿色算出来的基准。
##
## **为什么要按亮度反算强度**：纯绿的视亮度是纯红的近三倍。两档给同一个
## strength 的话，「变红那一帧整屋暗一大截」—— 而那张狼是**单独渲的静态图**，
## 屋子一忽明忽暗它立刻露馅。反算之后颜色在变、总光通量不变。
SCR_LUM = 0.376 * 7.0             # 原来 (0.16,0.42,0.58) x strength 7
LED_LUM = 0.679 * 6.0             # 原来 (0.20,0.85,0.40) x strength 6

## 静图那一版每个机柜是绿还是红。**大部分绿** —— 一排全红读成"整台机器废了"，
## 而这屋的设定是"机器在跑，只是有一路卡着"。
RACK_RED = (False, False, True, False)

RACKS = 4                          # 北墙几台机柜
RACK_LEDS = 3                      # 每台顶上几颗状态灯
## 机柜的外形（米）。**别动** —— 相机、狼的站位、点击热区全是按这个构图定的。
RACK_W, RACK_D, RACK_H = 1.20, 0.62, 2.05
RACK_X0, RACK_PITCH = -2.10, 1.40


def lum(rgb):
    """Rec.709 视亮度。"""
    return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]


def emit_str(rgb, target):
    """要多大 strength 才能让这个颜色发出 target 那么多光（理由见上）。"""
    v = lum(rgb)
    return target / v if v > 1e-4 else 1.0


def set_emit(m, rgb, target):
    """把一份材质的自发光设成 rgb，强度按亮度归一。

    输入口的名字在不同 Blender 版本里不一样（Emission Color / Emission），
    两个都试。底色也跟着走 —— 不然颜色换了，壳子上的固有色还留在原来那档，
    屏的边缘会出现一圈对不上的颜色。
    """
    b = bsdf_of(m)
    if b is None:
        return
    for k in ("Emission Color", "Emission"):
        if k in b.inputs:
            b.inputs[k].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
            break
    if "Emission Strength" in b.inputs:
        b.inputs["Emission Strength"].default_value = emit_str(rgb, target)
    if "Base Color" in b.inputs:
        b.inputs["Base Color"].default_value = (
            min(1.0, rgb[0] * 0.9), min(1.0, rgb[1] * 0.9),
            min(1.0, rgb[2] * 0.9), 1.0)


def scr_mat(i):
    """第 i 台机柜的屏材质。**一台一份** —— 动画要让它们各变各的。"""
    return bpy.data.materials.get("wf_screen_%d" % i)


def led_mat(i, k):
    return bpy.data.materials.get("wf_led_%d_%d" % (i, k))


# ================================================================ 建屋
def _rack(g, M, i, x):
    """一台训练机柜。

    **这面墙就是这间屋的理由**，所以它是全屋细节最密的地方：
    踢脚板 / 锤纹漆机身 / 拉丝铝屏框 / 冲孔进出风 / 三台 1U 设备 /
    侧面把手 / 顶盖 / 走线格兰头。第一版是"一个方块 + 一块发光面"，
    在 2048 宽的画幅上放大之后一眼看出是占位物。

    竖向分层（机身 0.08 .. 2.05）：
        0.08..0.30  下进风（冲孔）
        0.32..0.72  三台 1U 设备，各带一颗电源灯
        0.78..1.83  屏（中心 1.305）+ 拉丝铝框
        1.87..1.93  三颗状态灯  <- 动画换的就是这几颗和屏
        1.96..2.03  上出风
    """
    y_body = D / 2 - RACK_D / 2 - 0.03          # 机身中心 y
    # **正面是 y 更小的那一侧** —— 相机在 y=-2.8 往 +y 看。
    # 面板上的东西一律往 -y 方向叠（`y_face - t`），写成 + 就全埋进柜子里，
    # 而且不报错：预览里只剩几颗半厚 10mm 的灯露出 2 毫米（第一版就是这样）。
    y_face = y_body - RACK_D / 2                 # 机身正面 y
    hw = RACK_W / 2

    # ---- 踢脚板：机身往里缩一圈坐在上面。**有没有这一条差别很大** ——
    # 直接落地的柜子看着像贴在墙上的贴纸，缩进去才有"这东西有重量"。
    box("rack%d_plinth" % i, (hw - 0.04, RACK_D / 2 - 0.05, 0.04),
        loc=(x, y_body, 0.04), material=M["rack_dk"], collection=g)
    # ---- 机身：锤纹漆。工业设备就该是这个面，比平涂多一层细碎的高光
    box("rack%d" % i, (hw, RACK_D / 2, (RACK_H - 0.08) / 2),
        loc=(x, y_body, 0.08 + (RACK_H - 0.08) / 2), material=M["rack"],
        collection=g, bevel=0.006)
    # ---- 顶盖：比机身宽一点点，压出一道帽檐的阴影
    box("rack%d_cap" % i, (hw + 0.012, RACK_D / 2 + 0.012, 0.012),
        loc=(x, y_body, RACK_H + 0.012), material=M["bezel"], collection=g)

    # ---- 屏 + 拉丝铝框。屏比框浅 8 毫米，坐在一个凹槽里
    box("rack%d_scr" % i, (0.46, 0.008, 0.525), loc=(x, y_face - 0.010, 1.305),
        material=scr_mat(i), collection=g)
    for nm, sx, sz, hx, hz in (("t", 0.0, 0.560, 0.500, 0.035),
                               ("b", 0.0, -0.560, 0.500, 0.035),
                               ("l", -0.495, 0.0, 0.035, 0.525),
                               ("r", 0.495, 0.0, 0.035, 0.525)):
        box("rack%d_bz_%s" % (i, nm), (hx, 0.012, hz),
            loc=(x + sx, y_face - 0.014, 1.305 + sz), material=M["bezel"],
            collection=g, bevel=0.003)

    # ---- 屏上的"内容"。**一整块纯色的发光面读作彩纸，不是显示器** ——
    # 在前面叠一层深色的细几何（表头 / 数据行 / 一小片方块阵 / 分隔线），
    # 亮面被切碎之后才读得出"这块屏在显示什么"。
    # 每台按 i 错开行数和长度，四台才不像复制粘贴。
    yc = y_face - 0.022
    box("rack%d_sc_hd" % i, (0.40, 0.003, 0.026), loc=(x, yc, 1.752),
        material=M["rack_dk"], collection=g)
    box("rack%d_sc_dv" % i, (0.003, 0.003, 0.40), loc=(x + 0.16, yc, 1.31),
        material=M["rack_dk"], collection=g)
    for r in range(5):
        wr = 0.30 - ((r + i) % 4) * 0.045
        box("rack%d_sc_r%d" % (i, r), (wr, 0.003, 0.013),
            loc=(x - 0.44 + wr, yc, 1.63 - r * 0.078),
            material=M["rack_dk"], collection=g)
    for c in range(6):
        box("rack%d_sc_b%d" % (i, c), (0.028, 0.003, 0.022),
            loc=(x + 0.24 + (c % 3) * 0.075, yc, 1.60 - (c // 3) * 0.062),
            material=M["rack_dk"], collection=g)
    # 底下一条进度：分成 8 格，按 i 亮到不同长度（暗格 = 还没跑到）
    for c in range(8):
        if c > 3 + i:
            box("rack%d_sc_p%d" % (i, c), (0.038, 0.003, 0.012),
                loc=(x - 0.38 + c * 0.105, yc, 1.02),
                material=M["rack_dk"], collection=g)
    box("rack%d_sc_pf" % i, (0.44, 0.002, 0.020), loc=(x, yc + 0.001, 1.02),
        material=M["rack_dk"], collection=g)

    # ---- 上下冲孔进出风。`mat_perf` 是真的冲孔材质，不是画上去的点
    for nm, z, hz in (("in", 0.19, 0.11), ("out", 1.995, 0.035)):
        box("rack%d_vent_%s" % (i, nm), (0.48, 0.010, hz),
            loc=(x, y_face - 0.008, z), material=M["perf"], collection=g)

    # ---- 三台 1U 设备。每台一条面板 + 一颗常绿的电源灯 + 两个把手
    for k in range(3):
        z = 0.66 - k * 0.15
        box("rack%d_u%d" % (i, k), (0.50, 0.014, 0.052),
            loc=(x, y_face - 0.012, z), material=M["bezel"], collection=g,
            bevel=0.004)
        box("rack%d_u%d_led" % (i, k), (0.010, 0.006, 0.010),
            loc=(x - 0.44, y_face - 0.026, z), material=M["led_grn"],
            collection=g)
        for du in (-0.53, 0.53):
            box("rack%d_u%d_h%d" % (i, k, int(du * 10)),
                (0.018, 0.022, 0.030), loc=(x + du, y_face - 0.026, z),
                material=M["steel"], collection=g, bevel=0.004)

    # ---- 三颗状态灯。**动画换的就是这几颗**（名字被 build_wolf_fix_anim 查）
    for k in range(RACK_LEDS):
        box("rack%d_l%d" % (i, k), (0.035, 0.010, 0.035),
            loc=(x - 0.24 + k * 0.24, y_face - 0.012, 1.90),
            material=led_mat(i, k), collection=g)
    # 灯下面一条压边，让它们看着是嵌在面板里而不是贴上去的
    box("rack%d_lstrip" % i, (0.30, 0.008, 0.006),
        loc=(x, y_face - 0.006, 1.855), material=M["rack_dk"], collection=g)

    # ---- 侧面竖把手（两根），机柜是能被拖出来的
    for du in (-hw - 0.014, hw + 0.014):
        box("rack%d_grip%d" % (i, int(du * 10)), (0.014, 0.030, 0.20),
            loc=(x + du, y_face + 0.10, 1.30), material=M["steel"],
            collection=g, bevel=0.004)

    # ---- 顶上的走线格兰头 + 到桥架的那一段
    for du in (-0.30, 0.30):
        cyl("rack%d_gl%d" % (i, int(du * 10)), r=0.026, h=0.05,
            loc=(x + du, y_body + 0.06, RACK_H + 0.045), material=M["alu"],
            collection=g, verts=10)
    wall_pipe(g, M, (x, y_body, RACK_H + 0.07), (x, y_body, H - 0.28),
              r=0.022, mat_key="alu", clips=1, name="rk%d_up" % i)


def _bench(g, M):
    """屋子中间那张检修台。

    第一版是"台面 + 四条腿 + 三个小方块"。现在补上：下层搁板 / 斜撑 /
    脚轮 / 台面挡边 / 显示器摇臂 / 工具托盘 / 一卷线。
    **狼站在台子前面**，所以台子在画面里其实只露出半截 —— 但露出的那半截
    是玩家离得最近的东西，糙一点当场就看得出来。
    """
    rx, ry = RIG["loc"]
    hw, hd, hh = RIG["w"] / 2, RIG["d"] / 2, RIG["h"]

    box("rig_top", (hw, hd, 0.022), loc=(rx, ry, hh), material=M["steel"],
        collection=g, bevel=0.004)
    # 台面挡边：后侧一条立起来的挡板，东西不会滑到墙缝里
    box("rig_lip", (hw, 0.012, 0.045), loc=(rx, ry + hd, hh + 0.045),
        material=M["steel"], collection=g)
    # 下层搁板
    box("rig_shelf", (hw - 0.06, hd - 0.05, 0.012), loc=(rx, ry, 0.34),
        material=M["bezel"], collection=g)

    for sx in (-1, 1):
        for sy in (-1, 1):
            lx = rx + sx * (hw - 0.09)
            ly = ry + sy * (hd - 0.12)
            box("rig_leg%d%d" % (sx, sy), (0.030, 0.030, (hh - 0.07) / 2),
                loc=(lx, ly, 0.07 + (hh - 0.07) / 2), material=M["steel"],
                collection=g, bevel=0.004)
            # 脚轮：一个叉 + 一个轮
            box("rig_fk%d%d" % (sx, sy), (0.026, 0.014, 0.030),
                loc=(lx, ly, 0.058), material=M["alu"], collection=g)
            cyl("rig_cst%d%d" % (sx, sy), r=0.032, h=0.024,
                loc=(lx, ly, 0.032), rot=(0, 90, 0), material=M["rubber"],
                collection=g, verts=14)
    # 两侧斜撑，台子才不像四根牙签顶着一块板
    for sx in (-1, 1):
        box("rig_br%d" % sx, (0.012, hd - 0.14, 0.012),
            loc=(rx + sx * (hw - 0.09), ry, 0.40), material=M["steel"],
            collection=g)

    # 台面上的零件：托盘 + 几个不一样大的小件（原来三个一样大，像复制粘贴）
    box("rig_tray", (0.22, 0.15, 0.018), loc=(rx - 0.50, ry + 0.06, hh + 0.031),
        material=M["alu_dark"], collection=g, bevel=0.006)
    for i, (dx, dy, s, key) in enumerate((
            (-0.52, 0.05, 0.035, "steel"), (-0.46, 0.10, 0.026, "brass"),
            (0.06, 0.02, 0.055, "alu"), (0.16, 0.10, 0.038, "plastic_d"),
            (0.55, 0.04, 0.048, "steel"), (0.62, -0.06, 0.030, "accent"))):
        box("rig_part%d" % i, (s, s * 0.72, s * 0.62),
            loc=(rx + dx, ry + dy, hh + 0.022 + s * 0.62),
            rot=(0, 0, 17 * i), material=M[key], collection=g, bevel=0.004)
    # 一卷盘着的线
    torus("rig_coil", R=0.11, r=0.016, loc=(rx + 0.42, ry + 0.16, hh + 0.038),
          material=M["plastic_d"], collection=g)

    # 显示器摇臂 + 一块小屏，朝着狼那一侧
    cyl("rig_arm0", r=0.018, h=0.42, loc=(rx + 0.70, ry + 0.22, hh + 0.21),
        material=M["alu_dark"], collection=g, verts=10)
    box("rig_arm1", (0.16, 0.014, 0.014), loc=(rx + 0.55, ry + 0.22, hh + 0.40),
        material=M["alu_dark"], collection=g)
    box("rig_mon", (0.16, 0.012, 0.10), loc=(rx + 0.40, ry + 0.21, hh + 0.36),
        rot=(0, 0, -16), material=M["alu_dark"], collection=g, bevel=0.005)
    box("rig_mon_s", (0.145, 0.006, 0.086),
        loc=(rx + 0.397, ry + 0.198, hh + 0.36), rot=(0, 0, -16),
        material=M["screen"], collection=g)


def build_room():
    """壳 + 北墙训练机柜 + 检修台 + 南墙那套（门/货架/工具车）+ 天花细节。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")

    # ---- 这屋自己的几种材质
    #
    # 机身用**锤纹漆**：工业设备的典型面，比平涂多一层细碎高光，
    # 在 2048 宽的画幅上放大之后差别很明显。
    M["rack"] = mat_hammerite("wf_rack", base=(0.052, 0.056, 0.062),
                              rough=0.44, scale=110.0)
    M["rack_dk"] = mat("wf_rack_dk", (0.024, 0.026, 0.030), rough=0.60)
    M["bezel"] = mat_brushed_alu("wf_bezel", base=(0.098, 0.104, 0.112),
                                 rough=0.34)
    # 屏和状态灯**一台一份材质**（原来四台共用一份，动画里没法各变各的）。
    # 建在这儿而不是动画脚本里复制：一处定义，两边都用。
    for i in range(RACKS):
        m = mat_emit("wf_screen_%d" % i, LIGHT_GRN, 1.0)
        set_emit(m, LIGHT_RED if RACK_RED[i] else LIGHT_GRN, SCR_LUM)
        for k in range(RACK_LEDS):
            ml = mat_emit("wf_led_%d_%d" % (i, k), LIGHT_GRN, 1.0)
            set_emit(ml, LIGHT_RED if (i + k) % 5 == 0 else LIGHT_GRN, LED_LUM)

    room_shell(g, M, W, D, H, floor="floor", wall="concrete", ceil_perf=False)
    # 踢脚线。**墙和地之间那条线是"这是个真房间"最便宜的信号**
    for p0, p1 in (((-W / 2, -D / 2), (W / 2, -D / 2)),
                   ((-W / 2, D / 2), (W / 2, D / 2)),
                   ((-W / 2, -D / 2), (-W / 2, D / 2)),
                   ((W / 2, -D / 2), (W / 2, D / 2))):
        skirting(g, M, p0, p1, h=0.10, name="skirt_%d_%d"
                 % (int(p0[0] * 10), int(p0[1] * 10)))

    # ---- 北墙：一整排训练机柜
    for i in range(RACKS):
        _rack(g, M, i, RACK_X0 + i * RACK_PITCH)
    box("wtray", (2.5, 0.08, 0.02), loc=(0.0, D / 2 - 0.34, H - 0.26),
        material=M["steel"], collection=g)
    cable_drop(g, M, (1.15, D / 2 - 0.34, H - 0.30), h=0.34, n=3, spread=0.035)

    # ---- 屋子中间：检修台
    _bench(g, M)
    # 缆线：**从狼背上方接到机柜**。这三根是"它正被接在什么上面"的唯一线索，
    # 接在台子上就读成"台子在充电"，读不出跟狼的关系。
    #
    # **终点必须落在柜与柜的空隙里**（x = -1.40 / 0 / 1.40，每条 200 毫米宽）。
    # 原来终点在 y=2.34、x 落在柜子正面上 —— 而屏这一版往前凸出 10 毫米、
    # 占着 y 2.332..2.348，于是三根管子的头正好**埋在屏里**，
    # 渲出来就是三根钢管插进发光面板（用户 2026-09-03 指出来的）。
    # 走空隙就没有面可穿，而且读起来是"线绕到机柜背后去了"。
    #
    # 材质也从 alu 换成深色塑料：那是**线**不是钢管，
    # 拉丝铝在亮屏前面反光太强，喧宾夺主。
    wx, wy = WOLF_AT
    for i, (dx, gx) in enumerate(((-0.30, -1.40), (0.0, 0.0), (0.30, 1.40))):
        wall_pipe(g, M, (wx + dx, wy + 0.25, 1.42), (gx, D / 2 - 0.45, 1.70),
                  r=0.014, mat_key="plastic_d", clips=0, name="loom%d" % i)
    floor_tape(g, M, (wx - 1.15, wy - 1.5), (wx - 1.15, wy + 2.2), w=0.06)
    floor_tape(g, M, (wx + 1.15, wy - 1.5), (wx + 1.15, wy + 2.2), w=0.06)

    # ---- 南墙（玩家背后）：门 + 货架 + 工具车。**机器人视角看的就是这一片**
    door_set(g, M, (1.35, -D / 2 + 0.06, 0.0), w=1.10, h=2.15, glazed=True,
             rot=(0, 0, 0))
    shelving(g, M, (-2.05, -D / 2 + 0.26, 0.0), w=1.9, d=0.45, h=2.0,
             tiers=4, filled=True)
    import_model("tool_cart", loc=(-0.85, -1.95, 0.0), rot=(0, 0, 24),
                 scale=1.0, collection=g)
    counter(g, M, (2.20, -1.30, 0.0), w=1.5, d=0.66, h=0.92, steel_top=True)
    socket_plate(g, M, (0.30, -D / 2 + 0.02, 0.36), kind="power")
    socket_plate(g, M, (0.55, -D / 2 + 0.02, 0.36), kind="data")
    fire_alarm(g, M, (-2.60, -D / 2 + 0.02, 1.45))
    extinguisher(g, M, (2.62, -D / 2 + 0.20, 0.0))
    exit_sign(g, M, (1.35, -D / 2 + 0.10, 2.32), lights_collection=gl)
    emergency_light(g, M, (0.10, -D / 2 + 0.03, 2.42))
    # 机器人视角正对着南墙，这几件是那一张里唯一的"有人来过"
    notice_board(g, M, (-0.40, -D / 2 + 0.02, 1.55), w=1.00, h=0.72, n=6,
                 seed=11)
    mop_set(g, M, (2.55, -2.35, 0.0), rot=(0, 0, -14))
    bins(g, M, (-2.55, -1.20, 0.0), n=2)
    paper_scatter(g, M, (-1.40, -1.05, 0.0), n=5, r=0.55, seed=17)

    # ---- 东西墙：管线、格栅、暖气、钟
    wall_vent(g, M, (-W / 2 + 0.02, 1.10, 2.30), w=0.52, h=0.32, louvres=6,
              rot=(0, 0, 90))
    wall_vent(g, M, (W / 2 - 0.02, 0.20, 2.30), w=0.46, h=0.28, louvres=5,
              rot=(0, 0, -90))
    for i in range(2):
        wall_pipe(g, M, (W / 2 - 0.16, -1.6 + i * 0.34, 0.20),
                  (W / 2 - 0.16, 2.4 + i * 0.34, 0.20),
                  r=0.05, mat_key="alu", clips=3, name="pipe%d" % i)
    radiator(g, M, (-W / 2 + 0.07, -1.55, 0.42), w=0.90, h=0.50,
             rot=(0, 0, 90))
    wall_clock(g, M, (-W / 2 + 0.03, -0.30, 2.20), rot=(0, 0, 90), r=0.13)

    # ---- 天花板。**夜里天花板是一整片黑**，几颗针尖大的灯是最有性价比的细节
    ceiling_services(g, M, -2.4, 2.4, x=-1.85, z=H - 0.18, n_pipe=3)
    ac_diffuser(g, M, (-1.30, -1.30, H), size=(0.34, 0.34))
    ac_diffuser(g, M, (1.60, 1.20, H), size=(0.30, 0.30))
    smoke_detector(g, M, (0.60, -0.80, H))
    sprinkler(g, M, (-0.90, 0.90, H))
    sprinkler(g, M, (1.90, -1.60, H))
    ceiling_speaker(g, M, (-2.10, 0.10, H))
    # 这是个监控游戏 —— 屋里看得见摄像头本身才对味
    dome_cam(g, M, (2.20, 2.10, H))

    # ---- 灯
    #
    # **这只狼是近黑色的写实毛**（build_char 在监控房里得把它提亮到 val 1.18
    # 才看得见形状）。第一版只有一盏 55 W 顶灯，抠出来是一团纯黑的剪影。
    # 维修室本来就该有检修灯，所以补光是合理的、不是硬调。
    #
    # **这两盏一动不动**（动画只换机柜那一排）：狼是单独渲的静态抠图，
    # 它身上的光就是这两盏给的，主光一变色，狼立刻看出是贴上去的。
    led_linear(gl, M, (WOLF_AT[0], WOLF_AT[1] + 0.3, 2.45), length=2.6,
               axis="y", energy=170.0, on=True)
    led_linear(gl, M, (WOLF_AT[0], WOLF_AT[1] - 1.5, 2.25), length=1.6,
               axis="x", energy=70.0, on=True)
    world(color=(0.015, 0.019, 0.024), strength=0.10)
    return M, g


def add_wolf(M, twitch=False):
    """把狼摆到地上，头朝南（朝玩家）。返回它的 collection。

    `twitch=True` 出的是**抽搐那一帧**：同一只、同一个位置，只是整个人
    绕脚底拧过去一点、往前送一点。两张图必须**同机位同画幅**，
    Godot 里才能原地换贴图（换位置就成了瞬移）。
    """
    gw = group("wolf")
    wx, wy = WOLF_AT
    loc = (wx, wy, 0.0)
    rot = (0.0, 0.0, WOLF_YAW)
    if twitch:
        loc = (wx + WOLF_TWITCH_OFF[0], wy + WOLF_TWITCH_OFF[1],
               WOLF_TWITCH_OFF[2])
        rot = (WOLF_TWITCH_ROT[0], WOLF_TWITCH_ROT[1],
               WOLF_YAW + WOLF_TWITCH_ROT[2])
    import_model("niulai", loc=loc, rot=rot,
                 target_size=WOLF_LEN, collection=gw, name="wolf",
                 file=WOLF_GLB, drop=WOLF_DROP)
    return gw


def hide_room(hide):
    """房间所有物体对相机隐身（渲狼那一遍用）。

    **是 visible_camera 不是 is_holdout**：holdout 会按遮挡关系把狼切开，
    而用户要的是"全身、不管遮挡"（memory/char-cutout-full-body）。
    灯不用管 —— 它们本来就不进相机可见性这套。
    """
    n = 0
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        if any(c.name == "wolf" for c in o.users_collection):
            continue
        if hasattr(o, "visible_camera"):
            o.visible_camera = not hide
            n += 1
    return n


# ================================================================ 出图
def shoot(kind, preview=False):
    M, _g = build_room()
    gw = add_wolf(M, twitch=(kind == "wolf_twitch"))

    # 机器人视角单独一套画幅和镜头（理由见文件头）
    is_pov = (kind == "wolf_pov")
    w_px, h_px = POV_PX if is_pov else (W_PX, H_PX)
    focal = POV_FOCAL if is_pov else FOCAL
    cam_at = POV_LOC if is_pov else CAM_LOC

    sc = bpy.context.scene
    sc.render.resolution_x = w_px // (4 if preview else 1)
    sc.render.resolution_y = h_px // (4 if preview else 1)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 16 if preview else SAMPLES
    sc.cycles.use_denoising = True
    # 两张抠图都要透明底 —— 抽搐那张跟正常那张必须是同一种图，
    # 少一个 or 就会渲出一张带房间背景的狼，在 Godot 里换贴图时闪一下黑框。
    sc.render.film_transparent = kind in ("wolf_fix_wolf", "wolf_twitch")

    if kind == "wolf_fix":
        # 背景那张**不要狼** —— 狼是独立一层，合在一起就没法单独动了
        for o in list(gw.objects):
            o.hide_render = True
        camera(loc=CAM_LOC, look_at=CAM_AIM, focal=FOCAL)
    elif kind in ("wolf_fix_wolf", "wolf_twitch"):
        n = hide_room(True)
        print("[wolffix] 抠图：%d 个房间物体对相机隐身（全身、不管遮挡）" % n)
        camera(loc=CAM_LOC, look_at=CAM_AIM, focal=FOCAL)
    else:                              # wolf_pov
        for o in list(gw.objects):
            o.hide_render = True       # 从自己眼睛里看不见自己
        camera(loc=POV_LOC, look_at=POV_AIM, focal=POV_FOCAL)

    bpy.context.view_layer.update()
    nm = kind + ("_preview" if preview else "")
    print("[wolffix] %s  %dx%d  焦距 %.0fmm  机位 %s"
          % (nm, sc.render.resolution_x, sc.render.resolution_y, focal,
             str(cam_at)))
    src = render("%s/%s" % (OUT_DIR, nm))
    if preview:
        return src
    os.makedirs(TEX_DIR, exist_ok=True)
    dst = os.path.join(TEX_DIR, kind + ".png")
    shutil.copyfile(src, dst)
    print("[wolffix] -> %s" % dst)
    return dst


def main(preview=False, only=None):
    """`only` 是简称或正式名的列表；不给就四张全出。"""
    want = list(SHOTS)
    if only:
        want = []
        for a in only:
            k = ALIAS.get(a, a)
            if k not in SHOTS:
                raise SystemExit("不认识的镜头 %r —— 可选 %s 或 %s"
                                 % (a, "/".join(SHOTS), "/".join(ALIAS)))
            want.append(k)
    print("[wolffix] 这一趟出：%s%s"
          % ("/".join(want), "（预览，四分之一大小）" if preview else ""))
    for k in want:
        shoot(k, preview)


if __name__ == "__main__":
    main()
