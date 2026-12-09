# -*- coding: utf-8 -*-
"""
build_home.py —— 「回家」那间屋：学生宿舍单人间，2880x960 等距柱状全景

    D:/blender.exe -b --python art/script/headless.py -- home
    D:/blender.exe -b --python art/script/headless.py -- home preview
    渲完跑：python art/script/post_home.py

产出 `art/render/home/room.png`，后期拷进 `2d/home/room.png`。
Godot 那边是 `home-behind_the_screen.tscn`（start.tscn 里「回家」那扇门通向它，
见 code/start.gd 的 HOME_SCENE）。

## 这间屋是照着用户给的一段实拍视频还原的

2026-09-06 用户令：「根据这个视频还原 home 场景 并且 home 场景是 2d png」。
视频是一段竖屏手持环绕，把整间屋转了一圈。逐帧看下来能定死的东西：

    苹果绿重点墙        进门那面墙 + 床靠的那面墙（绿漆一直到顶）
    米白墙 + 白色线槽    另外两面；线槽是英式明装 PVC 槽，腰高一条，上头带插座
    白色防火门 + 全身镜   门上贴一面窄长条镜子，门顶有闭门器，门中挂一块须知牌
    洗手台              绿墙上，白色开放式台架 + 灰台面 + **圆盆式面盆** + 高抽拉龙头
                        台上一面镜子，镜子上头一支白色条形壁灯
    深炭灰衣柜          高到快顶天花，两扇门中间一条缝、两根细拉手；**紧挨着洗手台**
    单人床              绿墙边，绿白条纹被 + 床头立着一卷白色床褥（深蓝滚边）
    黑色木箱            门和洗手台中间，上头一堆线和纸巾
    白色台面 + 洗衣篮    米白墙靠门那端；台面上插排、报纸、吹风机
    白色壁龛            台面上方，里头塞塑料袋
    深棕软木告示板       壁龛下方那面墙
    白色六斗柜          台面和书桌之间（IKEA MALM 那种，抽屉面平、只有一道缝）
    浅木书桌 + 黑铁腿    靠窗那端；笔记本电脑 / 黑鼠标 / 一卷卫生纸 / 两包红色泡面
    白色塑料椅          书桌前，钢管腿
    上下推拉窗          米白墙正中，白窗台 + 台下暖气片 + 灰褐遮光帘 + 白纱帘
    窗外                白色阳台栏杆、对面一栋灰砖公寓、一棵绿树
    白色吊灯            天花正中偏门那侧，白线吊一只白色钟形灯罩（**这是夜里的主光**）
    石膏线              天花四周（老楼）
    地面                浅色木纹强化地板
    地上的乱            灰色行李箱 + 白毛巾、黑鞋、青灰色垃圾桶、绿色塑料袋、几团纸

## 白天的房间，夜里的光

**布局照视频（白天拍的），光照按夜里打**（用户令 2026-09-06：
「并且窗外是夜晚 + 灯是亮的」）。这不矛盾 —— 视频给的是「这间屋长什么样」，
用户要的是「回到家已经是后半夜」。下夜班回家本来就该是黑的。

所以主光从「窗外的天光」翻成**屋里那盏吊灯**，窗外翻成：

    对面那栋楼      一格一格的窗，**亮一半、暗一半**（夜里最便宜也最准的读法）
    路灯橙          P["street"] = (1.00, 0.62, 0.28)，斜着从窗口刮进来
    夜空冷蓝        很弱，只给窗框和栏杆一道冷边

正好凑成 memory/art-style-night-campus 那三光的家用版：
**暖白吊灯（正上方）/ 路灯橙（侧面透窗）/ 夜空冷蓝（低位填充）**。
材质仍然全部走 `_kit.mats_all()` / `f5_props.extra_mats()`，不另起一套。

## 为什么是全景不是一张平视照片

2F / 4F / 5F / 梦境那四批「2D 房间」全是 2880x960 等距柱状（每度 8 px），
Godot 那边由 `code/floor2/floor2_player.gd` 把它铺在 `bg` 上、相机在上面平移。
那个脚本的文件头自己写着「换一间屋只要在场景里换张图，脚本一个字不用改」。
照同一档出图，home 就是**免写代码**的一间屋；换成单张平视照片反而要新写平移逻辑。
而且用户给的素材本来就是一段绕一圈的视频 —— 全景才是「还原」它。

## 相机朝向：接缝甩在床和衣柜中间那段空墙上

`heading = -98`。推导（跟 build_f5 同一套，符号在 _lib.project_px_pano 里）：

    图上角度 φ = 世界方位 θ + heading      θ = atan2(x, y)，0=+Y，+90=+X
    接缝  φ=±180  =>  θ = 180 - heading = 278 ≡ -82

**接缝不在绿墙那边了**（2026-09-06 用户令「洗手池应该在柜子旁边」之后重算）。
衣柜挪去紧贴洗手台以后，+X 那面墙从 -1.86 一路被衣柜和床占到 1.23，
从屋子正中看过去 θ∈[23°, 154°] 连成一片，**再没有一段空墙能放接缝**。

现在唯一够宽的空档在 **-X 那面米白墙上、六斗柜和书桌之间**：
六斗柜占 y∈[-0.81,-0.03]（最近的角 θ=-91.8°），书桌占 y∈[0.475,1.625]
（最近的角 θ=-71.9°），中间**空出 19.9 度**。接缝落在它当中（-81.85°），
两边各留 10 度余量。为了把这个空档从 10 度撑到 20 度，斗柜往门那边挪了
0.10、书桌往窗那边挪了 0.10 —— **这两个位置是被接缝定死的，别随手改**。

画面正中（φ=0 => θ=+98）正对 +X 那面绿墙、床头那一带：
一进屋第一眼是床 + 衣柜 + 洗手台连成的那面绿墙，
左手边转到门和台面，右手边转到书桌和窗。

## 眼高

1.62（人眼），跟 2F/4F/5F 一致。梦境那批是 1.74 因为玩家在梦里是牛来妈
（build_b1_pano.EYE），这里玩家是保安本人，回到 1.62。
"""

import importlib
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402
from mathutils import Matrix, Vector               # noqa: E402

import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402
import _kit                                     # noqa: E402
importlib.reload(_kit)
from _kit import *                              # noqa: F403,E402
import f5_props as FP                           # noqa: E402
importlib.reload(FP)


# ================================================================ 尺寸
## 房间净尺寸（米）。视频里量不出绝对值，按英式学生公寓单人间的常见开间
## 反推：床 1.95 长靠墙还剩得下一条 0.9 的过道 -> 开间 2.95；
## 门到窗要塞下「台面 1.25 + 斗柜 0.78 + 书桌 1.15」三件顺排 -> 进深 4.70。
## 层高按老楼（有石膏线）给 2.92。
W, D, H = 2.95, 4.70, 2.92
HW, HD = W / 2.0, D / 2.0

## 墙体厚度。只影响门洞窗洞的侧壁看起来有多厚，给 0.12（英式砖墙抹灰）。
T = 0.12

EYE = 1.62

PANO_W, PANO_H = 2880, 960          # 3:1 = 360:120 度，每度 8 px（跟全项目同档）
HFOV, VFOV = 360.0, 120.0
HEADING = -98.0                     # 接缝甩到斗柜和书桌之间那段空墙，推导见文件头
SAMPLES = 160
PREVIEW_DIV = 4
PREVIEW_SAMPLES = 24

## 曝光。夜戏 + 一盏 60 瓦级别的吊灯，屋角本来就该暗；AgX 的趾部很吃这个，
## 压曝光会让床底 / 衣柜侧面直接掉成一团死黑。0.0 是拿 preview 试出来的。
EXPOSURE = -0.35

## 窗洞（+Y 墙）。x 半宽 0.70、z 从 0.95 到 2.42。
WIN_X, WIN_Z0, WIN_Z1 = 0.70, 0.95, 2.42
## 下扇推上去多少（用户令 2026-09-10「窗口随风随机飘荡」—— 窗帘被风吹起来，
## 风得有个来处）。10 厘米左右的缝：从屋里看得出开着，又不至于像敞着一扇窗。
SASH_OPEN = 0.15
## 门洞（-Y 墙）。中心 x = -0.85，净宽 0.86、净高 2.04。
DOOR_X, DOOR_HW, DOOR_H = -0.85, 0.43, 2.04


# ================================================================ 材质
def mats():
    """`_kit.mats_all()` + 宿舍那批 + 这间屋自己的几种。"""
    M = mats_all()
    FP.extra_mats(M)

    # ---- 苹果绿重点墙。**这是这间屋的记忆点** ——
    # 视频里三面墙的信息量都不如这一面：门、镜子、洗手台、床头全在绿墙上。
    # 线性反照率给到 (0.28, 0.52, 0.03)：AgX 会把饱和色往回收一档，
    # 照 sRGB 目测值(0.53,0.72,0.13)直接换算的话渲出来是一面发灰的橄榄绿。
    M["lime"] = mat("mat_home_lime", (0.280, 0.520, 0.030), rough=0.92,
                    spec=0.28)

    # ---- 米白墙。**不能走 white_plaster_02 那张 PBR** —— 试过了：
    # 那张贴图本身是深灰的水泥抹灰，`tint` 是 COLOR 混合（只换色相不换明度），
    # `value` 又是乘法，怎么调都是一面**深灰**的墙。第一版渲出来画面正中
    # 就是一大块灰板，比天花板暗五档，一眼假。
    # 换成程序化抹灰：明度自己说了算，噪声只用来破掉"纯色卡"的感觉。
    ## **三条弯路都走过了，记下来省得再走**：
    ## 1) `pbr("white_plaster_02")` —— 那张贴图本身是深灰水泥，`tint` 只换色相
    ##    不换明度、`value` 是乘法，怎么调都是一面深灰墙；
    ## 2) `mat_noise(contrast=0.09)` —— 一整面墙像发霉；
    ## 3) `mat_noise(contrast=0.05)` 想「再淡一点」，结果**更糟**：
    ##    那个 contrast 是色带两个端点的间距，**越小越硬**（0.05 几乎是二值），
    ##    而且 mat_noise 不接纹理坐标、用的是物体的 Generated 坐标 ——
    ##    噪声按包围盒归一化，一面 4.9 米的墙上就是一片片二十厘米的黑白斑。
    ## 结论：墙就用平涂。绿墙本来也是平涂，两面墙同一个做法才对得上；
    ## 墙上的层次交给告示板 / 壁龛 / 线槽 / 灯光去做，不靠材质噪声。
    M["cream"] = mat("mat_home_cream", (0.615, 0.602, 0.570), rough=0.93,
                     spec=0.22)

    # ---- 地板。M["floor_wood"] 是同一张贴图但 value=0.52（夜戏压暗过），
    # 白天的浅色强化地板要亮得多，重开一份。
    M["wood"] = pbr("mat_home_wood", "laminate_floor_03", scale=0.42,
                    rough_mul=0.66, fallback=(0.44, 0.33, 0.21), value=1.00)

    # ---- 家具白漆（门、台面、斗柜、椅子）。**不能拿 M["white"] 顶** ——
    # 那是墙面抹灰，粗糙 0.9 带肌理，套在门板上是一扇水泥门（同 f5 的 enamel）。
    M["paint"] = mat("mat_home_paint", (0.700, 0.700, 0.688), rough=0.26,
                     spec=0.62)
    # 台面那种更冷更亮的塑贴面
    M["lam"] = mat("mat_home_lam", (0.640, 0.648, 0.652), rough=0.20,
                   spec=0.70)
    # 灰色人造石台面（洗手台）
    M["stone"] = mat("mat_home_stone", (0.330, 0.335, 0.340), rough=0.34,
                     spec=0.60)
    # 浅榉木桌面（书桌）
    M["beech"] = pbr("mat_home_beech", "oak_veneer_01", scale=0.80,
                     rough_mul=0.52, fallback=(0.52, 0.38, 0.21), value=1.05)
    # 桌面封边和黑木箱那种深棕
    M["darkwood"] = mat("mat_home_darkwood", (0.055, 0.038, 0.028),
                        rough=0.48, spec=0.36)
    # 衣柜的深炭灰哑光漆
    M["charcoal"] = mat("mat_home_charcoal", (0.036, 0.037, 0.039),
                        rough=0.44, spec=0.42)

    # ---- 镜子。门上那面和洗手台上那面共用。
    # **必须是真金属 + 粗糙度接近 0** —— 视频里那面镜子的全部意义就是
    # 「门上照得出屋里」；给个浅灰漫反射的话就成了一块贴在门上的塑料板。
    M["mirror"] = mat("mat_home_mirror", (0.900, 0.910, 0.925), rough=0.015,
                      metal=1.0, spec=1.0)

    # ---- 遮光帘（灰褐）和白纱帘。
    M["drape"] = mat("mat_home_drape", (0.170, 0.140, 0.115), rough=0.96,
                     spec=0.10, sheen=0.35)
    # 纱帘半透。alpha 给 0.30：太实就是一块白板挡住窗，
    # 太虚（<0.15）在阴天的高光里直接消失，等于没做。
    M["sheer"] = mat("mat_home_sheer", (0.780, 0.790, 0.800), rough=0.94,
                     spec=0.04, alpha=0.30)
    ## 窗玻璃。**夜里 alpha 必须比白天小得多**：屋里点着灯、外面是黑的，
    ## 玻璃上那 8% 的实体加上 0.55 的高光，反的全是屋里的亮墙 ——
    ## 窗外那栋楼被自己的窗玻璃蒙成了一片灰雾（第一版就是这样）。
    ## 收到 0.02 / spec 0.30：还留得住框边那一道反光，但看得穿。
    M["pane"] = mat("mat_home_pane", (0.820, 0.860, 0.900), rough=0.03,
                    spec=0.30, alpha=0.02)

    # ---- 绿白条纹被面。用 _lib.mat_stripe（程序化条纹），
    # 条纹方向沿 Y（床的长向），scale 22 ≈ 每 9 厘米一道，跟视频对得上。
    ## scale 是「每米几个周期」。22 那一版一道条只有 2 厘米宽，
    ## 在全景里糊成一片织物纹理，读不出「条纹被」。视频里是 7~8 厘米一道，
    ## 所以 scale=7（周期 14 厘米、一道 7 厘米）。对比度也一起拉开 ——
    ## 原来那两个色差太小，AgX 一压就成了同一个灰绿。
    M["stripe"] = mat_stripe("mat_home_stripe", c1=(0.150, 0.235, 0.130),
                             c2=(0.640, 0.650, 0.600), scale=7.0,
                             rough=0.94, axis="Y")
    # 床头立着那卷白床褥
    M["quiltw"] = mat("mat_home_quiltw", (0.620, 0.625, 0.615), rough=0.95,
                      spec=0.08, sheen=0.25)
    M["navy"] = mat("mat_home_navy", (0.018, 0.024, 0.052), rough=0.88)

    # ---- 深棕软木告示板（视频里那块是深咖色绒面板，不是软木色）
    M["board"] = mat("mat_home_board", (0.062, 0.046, 0.038), rough=0.97,
                     spec=0.06)

    # ---- 行李箱的灰帆布 / 垃圾桶的青灰 / 塑料袋的半透绿
    M["luggage"] = mat("mat_home_luggage", (0.145, 0.150, 0.160), rough=0.88,
                       spec=0.20)
    M["teal"] = mat("mat_home_teal", (0.085, 0.135, 0.130), rough=0.62,
                    spec=0.40)
    M["bag"] = mat("mat_home_bag", (0.300, 0.420, 0.240), rough=0.42,
                   spec=0.35, alpha=0.72)

    # ---- 窗外。对面那栋楼是灰砖 + 一排排深色窗；树是一坨绿。
    # 两样都很糊也没关系 —— 它们在全景里加起来才占一百多个像素宽，
    # 存在的意义只有一个：**窗洞后面不能是黑的**（memory/props-must-be-recognizable）。
    M["facade"] = pbr("mat_home_facade", "red_brick", scale=0.10,
                      rough_mul=0.95, tint=(0.24, 0.22, 0.21),
                      fallback=(0.20, 0.185, 0.175), value=0.85)
    M["fwin"] = mat("mat_home_fwin", (0.016, 0.022, 0.030), rough=0.18,
                    spec=0.70)
    # 对面楼亮着的那些窗格。**强度只要 1.5 左右** —— 它们离窗四百多个像素远，
    # 给到 6 就成了一排小太阳，把整扇窗糊白。
    M["fwin_warm"] = mat_emit("mat_home_fwin_w", (1.00, 0.72, 0.38), 3.6,
                              base=(0.30, 0.22, 0.12))
    M["fwin_cold"] = mat_emit("mat_home_fwin_c", (0.72, 0.86, 1.00), 3.2,
                              base=(0.20, 0.24, 0.30))
    # 路灯灯头的发光面
    M["street_em"] = mat_emit("mat_home_street", P["street"], 5.0,
                              base=(0.35, 0.22, 0.10))
    # 夜里的树是**剪影**，不是白天那种鲜绿。压到十分之一，
    # 留一点绿是为了被路灯打到的那几片叶子还认得出是树。
    M["leaf"] = mat("mat_home_leaf", (0.022, 0.052, 0.014), rough=0.86,
                    spec=0.20)
    M["bark"] = mat("mat_home_bark", (0.048, 0.040, 0.032), rough=0.95)

    # ---- 灯罩（白搪瓷，内壁发光）和笔记本屏
    M["shade"] = mat("mat_home_shade", (0.780, 0.782, 0.775), rough=0.30,
                     spec=0.55)
    M["shade_in"] = mat_emit("mat_home_shade_in", (1.00, 0.86, 0.66), 2.4,
                             base=(0.60, 0.55, 0.48))
    ## 笔记本屏。**2026-09-07 起它是「牛来操作系统」的入口**
    ## （home.gd 的 `laptop` 热点），所以屏上不能是一块纯色 ——
    ## 一块纯色蓝板读成"合着的盖子"，玩家不会想去点它。
    ## 底色压暗一档，亮的部分交给屏上那三条 `lcd_ui`。
    M["lcd"] = mat_emit("mat_home_lcd", (0.17, 0.22, 0.34), 1.1,
                        base=(0.015, 0.020, 0.028))
    ## 屏上的界面：一条标题栏 + 两块内容。**只要三条**——
    ## 它在全景里只有三十来个像素宽，再多就糊成一片亮斑。
    M["lcd_ui"] = mat_emit("mat_home_lcd_ui", (0.62, 0.78, 1.00), 2.6,
                           base=(0.10, 0.14, 0.20))
    # 条形壁灯（洗手台镜子上头那支）
    M["sconce"] = mat_emit("mat_home_sconce", (1.00, 0.94, 0.84), 3.0,
                           base=(0.55, 0.53, 0.50))
    # ---- 床头枕头（用户令 2026-09-10「家里面的枕头不应该是木头纹理」）。
    # 原来那根是拿书桌的榉木贴图做的圆柱 —— 渲出来就是横在床头的一根木头。
    # 视频里是一只浅棕色的枕头：棉布、哑光、带一点绒面的反光（sheen）。
    M["pillow"] = mat("mat_home_pillow", (0.560, 0.450, 0.330), rough=0.90,
                      spec=0.12, sheen=0.45)
    # ---- 烟感待机灯**熄着**的样子。一闪一闪交给 Godot 那边画
    # （code/home_anim.gd，用户令 2026-09-10「烟雾报警器的红光一直一闪一闪」）——
    # 烤一颗常亮的红点进底图，上面再怎么叠都闪不起来（灭的那一拍还是红的）。
    M["led_off"] = mat("mat_home_led_off", (0.180, 0.020, 0.018), rough=0.30,
                       spec=0.50)
    return M


# ================================================================ 外壳
def shell(g, M):
    """地面 / 天花 / 四面墙。窗洞用四块墙板围出来，**不是一块墙挖洞** ——
    Blender 里布尔挖洞在全景相机下常常在洞口留一圈黑边（法线翻了），
    分段砌的做法跟 build_f4/f5 的 `wall_run()` 一致，稳。"""
    box("floor", (HW, HD, 0.06), loc=(0, 0, -0.06), material=M["wood"],
        collection=g)
    box("ceil", (HW + T, HD + T, 0.06), loc=(0, 0, H + 0.06),
        material=M["paint"], collection=g)

    # -X：米白，书桌 / 斗柜 / 台面那面
    box("wall_w", (T / 2, HD + T, H / 2), loc=(-HW - T / 2, 0, H / 2),
        material=M["cream"], collection=g)
    # +X：苹果绿，床和衣柜那面（绿漆从进门那面拐过来）
    box("wall_e", (T / 2, HD + T, H / 2), loc=(HW + T / 2, 0, H / 2),
        material=M["lime"], collection=g)

    # -Y：进门那面，苹果绿，门洞分三块砌
    for nm, x0, x1 in (("wall_s_l", -HW - T, DOOR_X - DOOR_HW),
                       ("wall_s_r", DOOR_X + DOOR_HW, HW + T)):
        box(nm, ((x1 - x0) / 2, T / 2, H / 2),
            loc=((x0 + x1) / 2, -HD - T / 2, H / 2), material=M["lime"],
            collection=g)
    box("wall_s_t", (DOOR_HW, T / 2, (H - DOOR_H) / 2),
        loc=(DOOR_X, -HD - T / 2, (H + DOOR_H) / 2), material=M["lime"],
        collection=g)

    # +Y：窗那面，米白，窗洞分四块砌
    box("wall_n_b", (HW + T, T / 2, WIN_Z0 / 2),
        loc=(0, HD + T / 2, WIN_Z0 / 2), material=M["cream"], collection=g)
    box("wall_n_t", (HW + T, T / 2, (H - WIN_Z1) / 2),
        loc=(0, HD + T / 2, (H + WIN_Z1) / 2), material=M["cream"],
        collection=g)
    for sx in (-1, 1):
        x0, x1 = (sx * WIN_X, sx * (HW + T))
        box("wall_n_p%d" % sx, (abs(x1 - x0) / 2, T / 2,
                                (WIN_Z1 - WIN_Z0) / 2),
            loc=((x0 + x1) / 2, HD + T / 2, (WIN_Z0 + WIN_Z1) / 2),
            material=M["cream"], collection=g)

    # 踢脚线。白色、90 高 —— 视频里四面墙根都有一条，缺了的话墙和地
    # 直接对接，全景里那条线会读成「贴图接缝」。
    for p0, p1 in (((-HW, -HD), (-HW, HD)), ((HW, -HD), (HW, HD)),
                   ((-HW, -HD), (HW, -HD)), ((-HW, HD), (HW, HD))):
        skirting(g, M, p0, p1, h=0.09, t=0.016, mat_key="paint",
                 name="skirt")

    # 石膏线（老楼）。三层叠出来，天花四周一圈。
    for i, (inset, hh, zz) in enumerate(((0.00, 0.030, H - 0.030),
                                         (0.045, 0.035, H - 0.090),
                                         (0.075, 0.025, H - 0.140))):
        for sx in (-1, 1):
            box("corn_x%d_%d" % (sx, i), (0.045 - inset * 0.4, HD, hh),
                loc=(sx * (HW - inset - 0.02), 0, zz), material=M["paint"],
                collection=g)
        for sy in (-1, 1):
            box("corn_y%d_%d" % (sy, i), (HW, 0.045 - inset * 0.4, hh),
                loc=(0, sy * (HD - inset - 0.02), zz), material=M["paint"],
                collection=g)


def dado(g, M):
    """英式明装线槽 —— 米白墙腰高那条白色 PVC 方槽 + 上头的插座。

    视频里最有「这是英国学生公寓」气味的一件东西。它同时干两件事：
    把三米高的空白墙从中间切一刀，和给插座一个能长在上头的地方。
    """
    ## 只有 -X 那面墙有。**+Y 那面不能有** —— 窗洞从 z=0.95 起，
    ## 腰高 1.13 的一条槽会横在窗玻璃正中间（第一版就是这么错的）。
    z = 1.13
    box("dado_w", (0.016, HD - 0.02, 0.038), loc=(-HW + 0.016, 0, z),
        material=M["paint"], collection=g, bevel=0.005)
    box("dado_w_lip", (0.022, HD - 0.02, 0.008), loc=(-HW + 0.022, 0,
                                                      z + 0.042),
        material=M["paint"], collection=g, bevel=0.003)
    # 插座三只 + 一只开关（开关在门边，进门伸手够得着）
    # y 从 -1.85 挪到 -2.12：-1.85 那儿现在是告示板（counter() 里挪过去的）
    socket_plate(g, M, (-HW + 0.028, -2.12, z + 0.06), rot=(0, 0, 90),
                 kind="power", name="sk_a")
    socket_plate(g, M, (-HW + 0.028, 0.60, z + 0.06), rot=(0, 0, 90),
                 kind="power", name="sk_b")
    socket_plate(g, M, (-HW + 0.028, 1.35, z + 0.06), rot=(0, 0, 90),
                 kind="power", name="sk_c")
    socket_plate(g, M, (DOOR_X + DOOR_HW + 0.16, -HD + 0.020, 1.24),
                 rot=(0, 0, 180), kind="switch", name="sk_sw")


# ================================================================ 小件
def carrier_bag(g, M, loc, rot=0.0, s=1.0, name="bag"):
    """一只塑料购物袋。屋里三处都用它（壁龛里两只、斗柜顶一只、地上一只）。

    **三样特征缺一不可**（memory/props-must-be-recognizable）：
    揉皱的身子（三颗错开的扁球，不是一颗光球）、**两条提手环**、半透。
    第一版是一颗 `sphere` + `M["bag"]` —— 尺寸对、位置对、颜色对，
    渲出来是一只绿色的靠枕。

    **第二版矫枉过正了**：提手给了 R=0.050 / r=0.008 的粗圆环，
    加上一颗光溜的卵形身子 —— 渲出来是一把**绿色的水壶**
    （壁龛里两只、斗柜上一只，全是壶）。一个粗把手 + 一个圆肚子
    在人眼里就是壶，不是袋。第三版三处一起改：
      · 提手细一半、矮一档，两个圈**往两边岔开**（壶把是一根，袋提是两根）
      · 身子压扁、顶上收一个**捏起来的口**（袋子是被拎起来的，不是坐着的）
      · 底下再垫一颗更扁的，读成"塌在台面上"
    """
    x, y, z = loc
    for i, (dx, dy, dz, r, sx, sy, sz) in enumerate((
            (0.000, 0.000, -0.010, 0.135, 1.00, 0.86, 0.62),
            (0.058, -0.032, -0.030, 0.108, 0.92, 0.80, 0.50),
            (-0.052, 0.042, -0.022, 0.098, 0.86, 0.92, 0.46),
            (0.006, 0.004, 0.052, 0.072, 0.78, 0.70, 0.70))):
        sphere("%s_b%d" % (name, i), r=r * s,
               loc=(x + dx * s, y + dy * s, z + dz * s),
               scale=(sx, sy, sz), material=M["bag"], collection=g,
               segments=14, rings=8)
    ## 袋口和提手：**扁带子，不是锥+圆环**。
    ## 上一版的 cone 袋口 + torus 提手渲出来是"绿色小帐篷顶着两个铁环"
    ## —— 圆截面读成金属丝，锥读成壶嘴。真实的手提袋口是揉在一起的一撮，
    ## 提手是两条**扁的**软带。所以口改成两颗错开的小扁球，
    ## 带子改成两片薄板、各自往外歪。
    for k, (dx, dy) in enumerate(((-0.022, 0.010), (0.024, -0.008))):
        sphere("%s_n%d" % (name, k), r=0.042 * s,
               loc=(x + dx * s, y + dy * s, z + 0.078 * s),
               scale=(0.9, 0.8, 1.05), material=M["bag"], collection=g,
               segments=12, rings=7)
    for k, (dx, tilt) in enumerate(((-0.034, -26), (0.034, 22))):
        box("%s_h%d" % (name, k), (0.006 * s, 0.028 * s, 0.052 * s),
            loc=(x + dx * s, y + 0.004 * s, z + 0.140 * s),
            rot=(0, tilt, rot), material=M["bag"], collection=g,
            bevel=0.004 * s)


def folded_stack(g, M, loc, rot=0.0, n=4, w=0.115, d=0.085, seed=3,
                 name="fold"):
    """一摞叠好的衣物 / 毛巾。**用来顶掉认不出的塑料袋。**

    三版塑料袋都失败了（靠枕 -> 水壶 -> 带环的小绿帐篷），
    问题是"揉皱的半透薄膜"这件事在四十来个像素里没法用几个球和环表达。
    而一摞叠好的布是**最好认的东西之一**：几片等宽的薄板错开叠着，
    每片一个颜色，边缘一圈软倒角 —— 这个读法几乎不会出错，
    台面上那堆（`ct_cl*`）第一次渲就对了。

    偏离视频的地方要写清楚：视频里壁龛塞的是塑料袋。
    但验收标准是"认不认得出"（memory/props-must-be-recognizable），
    一只认不出的袋子不如一摞认得出的衣服 —— 而且学生宿舍的格子里放叠好的
    毛巾本来就成立。
    """
    import random as _rnd
    r = _rnd.Random(seed)
    x, y, z = loc
    keys = ["linen", "blanket", "denim", "quiltw", "accent2"]
    for i in range(n):
        box("%s_%d" % (name, i),
            (w * r.uniform(0.88, 1.0), d * r.uniform(0.88, 1.0), 0.026),
            loc=(x + r.uniform(-0.012, 0.012), y + r.uniform(-0.012, 0.012),
                 z + 0.026 + i * 0.052),
            rot=(0, 0, rot + r.uniform(-7, 7)),
            material=M[keys[i % len(keys)]], collection=g, bevel=0.019)


# ================================================================ 进门那面墙
def door(g, M):
    """白色防火门 + 门上那面全身镜 + 闭门器 + 须知牌 + 长条门把。

    **牌子上不刻字**（memory/ui-text-label-i18n）：界面上的字一律 Label + tr()，
    烤进贴图切语言就换不掉。这里只要墙上那扇门读得出「门上挂着张须知」就够。
    """
    y = -HD                                     # 墙内表面
    # 门套（四边）
    box("dr_lin_t", (DOOR_HW + 0.055, 0.035, 0.045),
        loc=(DOOR_X, y + 0.030, DOOR_H + 0.045), material=M["paint"],
        collection=g, bevel=0.008)
    for sx in (-1, 1):
        box("dr_lin%d" % sx, (0.055, 0.035, DOOR_H / 2),
            loc=(DOOR_X + sx * (DOOR_HW + 0.055), y + 0.030, DOOR_H / 2),
            material=M["paint"], collection=g, bevel=0.008)
    # 门扇
    box("dr_leaf", (DOOR_HW - 0.008, 0.022, DOOR_H / 2 - 0.006),
        loc=(DOOR_X, y + 0.026, DOOR_H / 2), material=M["paint"],
        collection=g, bevel=0.004)
    yf = y + 0.049                              # 门扇朝屋里那一面

    # 全身镜：窄长条，贴在门扇上。视频里它是直接粘上去的，没有框。
    box("dr_mirror", (0.170, 0.004, 0.600), loc=(DOOR_X, yf + 0.004, 1.22),
        material=M["mirror"], collection=g)
    box("dr_mir_e", (0.178, 0.003, 0.608), loc=(DOOR_X, yf + 0.001, 1.22),
        material=M["darkwood"], collection=g)

    # 须知牌（空白铝板）+ 上头一颗图钉
    box("dr_note", (0.105, 0.003, 0.072), loc=(DOOR_X + 0.14, yf + 0.003,
                                               1.92),
        material=M["paper"], collection=g, bevel=0.003)

    # 闭门器：门头一只铝盒 + 一根连杆搭到门套上
    box("dr_clo", (0.085, 0.032, 0.030), loc=(DOOR_X - 0.20, yf + 0.030,
                                              DOOR_H - 0.075),
        material=M["alu"], collection=g, bevel=0.006)
    cyl("dr_arm", r=0.010, h=0.30, rot=(0, 78, 0),
        loc=(DOOR_X - 0.06, yf + 0.045, DOOR_H + 0.005), material=M["alu"],
        collection=g, verts=8)

    # 长条门把：不锈钢背板 + 一根横把手（英式防火门标配）
    box("dr_plate", (0.032, 0.004, 0.150), loc=(DOOR_X + 0.33, yf + 0.004,
                                                1.05),
        material=M["steel"], collection=g, bevel=0.004)
    cyl("dr_lev", r=0.011, h=0.115, rot=(0, 90, 0),
        loc=(DOOR_X + 0.275, yf + 0.038, 1.05), material=M["steel"],
        collection=g, verts=10)
    cyl("dr_lev_n", r=0.017, h=0.038, rot=(90, 0, 0),
        loc=(DOOR_X + 0.33, yf + 0.020, 1.05), material=M["steel"],
        collection=g, verts=12)


def basin(g, gl, M):
    """洗手台：白色开放台架 + 灰台面 + 圆盆式面盆 + 高龙头 + 镜子 + 条形壁灯。

    **盆必须是「坐在台面上的一只碗」**，不是台面上挖个坑 ——
    视频里它是圆盆式（vessel basin），那圈从台面上立起来的白边就是
    认出它的唯一特征（memory/props-must-be-recognizable）。

    摆位受床挤：台架往屋里探 0.47 米，床头必须让到 y=-1.83 之后
    （见 bed() 的 y0）。第一版把床头顶到 -2.30，跟台架整整撞掉 0.43 米。
    """
    x, y = 0.83, -HD
    top = 0.86
    # 台架：两片白侧板 + 一片背板，底下是空的（视频里能看到地板）
    for sx in (-1, 1):
        box("bs_side%d" % sx, (0.010, 0.215, top / 2),
            loc=(x + sx * 0.365, y + 0.225, top / 2), material=M["paint"],
            collection=g)
    box("bs_back", (0.365, 0.010, top / 2), loc=(x, y + 0.020, top / 2),
        material=M["paint"], collection=g)
    box("bs_top", (0.380, 0.235, 0.015), loc=(x, y + 0.235, top + 0.015),
        material=M["stone"], collection=g, bevel=0.006)

    # 盆：上大下小的碗（cone 的 r1 是底、r2 是顶）
    cone("bs_bowl", r1=0.150, r2=0.185, h=0.125,
         loc=(x, y + 0.250, top + 0.093), material=M["paint"], collection=g)
    cone("bs_bowl_in", r1=0.126, r2=0.166, h=0.105,
         loc=(x, y + 0.250, top + 0.108), material=M["lam"], collection=g)
    cyl("bs_drain", r=0.018, h=0.006, loc=(x, y + 0.250, top + 0.048),
        material=M["steel"], collection=g, verts=12)

    # 高龙头：立柱 + 前伸的出水口 + 一根提拉杆
    cyl("bs_tap", r=0.016, h=0.30, loc=(x, y + 0.110, top + 0.165),
        material=M["steel"], collection=g, verts=14)
    cyl("bs_spout", r=0.013, h=0.135, rot=(90, 0, 0),
        loc=(x, y + 0.175, top + 0.300), material=M["steel"], collection=g,
        verts=12)
    cyl("bs_lever", r=0.008, h=0.075, rot=(0, 62, 0),
        loc=(x + 0.030, y + 0.100, top + 0.330), material=M["steel"],
        collection=g, verts=8)

    # 镜子 + 上头那支白色条形壁灯（视频里镜子上方那块发光的白盒）
    box("bs_mir", (0.250, 0.004, 0.350), loc=(x, y + 0.010, 1.62),
        material=M["mirror"], collection=g)
    box("bs_mir_e", (0.258, 0.003, 0.358), loc=(x, y + 0.006, 1.62),
        material=M["paint"], collection=g)
    box("bs_sc", (0.185, 0.045, 0.038), loc=(x, y + 0.048, 2.10),
        material=M["paint"], collection=g, bevel=0.010)
    box("bs_sc_l", (0.165, 0.030, 0.020), loc=(x, y + 0.060, 2.086),
        material=M["sconce"], collection=g)
    point("lt_sconce", (x, y + 0.20, 2.05), energy=26.0,
          color=(1.00, 0.93, 0.82), radius=0.06, collection=gl)


def trunk(g, M):
    """门和洗手台中间那只黑木箱。上头一坨线、一包纸巾、一只小铁盒。"""
    x, y, h = -0.03, -HD + 0.19, 0.44
    box("tk_body", (0.250, 0.190, h / 2), loc=(x, y, h / 2),
        material=M["darkwood"], collection=g, bevel=0.010)
    for k in (0, 1):                            # 两道抽屉缝 + 小铜拉手
        z = 0.12 + k * 0.19
        box("tk_gap%d" % k, (0.250, 0.180, 0.005), loc=(x, y - 0.006, z),
            material=M["black"], collection=g)
        cyl("tk_h%d" % k, r=0.012, h=0.070, rot=(90, 0, 0),
            loc=(x, y - 0.200, z + 0.05), material=M["brass"], collection=g,
            verts=10)
    # 台面上的东西：充电头 + 白线 + 一包纸巾 + 一只小铁盒
    box("tk_psu", (0.030, 0.026, 0.022), loc=(x - 0.14, y + 0.02, h + 0.022),
        material=M["paint"], collection=g, bevel=0.006)
    FP.cable(g, M, [(x - 0.14, y + 0.02, h + 0.03),
                    (x + 0.02, y - 0.14, h + 0.01),
                    (x + 0.20, y - 0.20, h + 0.01),
                    (x + 0.28, y - 0.10, 0.06)], r=0.006, key="paint",
             name="tk_wire")
    box("tk_tis", (0.075, 0.048, 0.030), loc=(x + 0.10, y + 0.06, h + 0.030),
        material=M["paint"], collection=g, bevel=0.010)
    cyl("tk_tin", r=0.038, h=0.045, loc=(x + 0.20, y + 0.10, h + 0.023),
        material=M["alu"], collection=g, verts=16)


# ================================================================ 床 / 衣柜
def bed(g, M):
    """单人床，床头顶到绿墙那头。

    视频里这张床最认得出的三样：**绿白横条纹被**、
    **床头立着的一卷白色床褥（带深蓝滚边）**、和搭在床头的一只木色长枕。
    三样缺一样就成了「一张摆着被子的板」。
    """
    x = HW - 0.50                               # 靠 +X 墙
    ## 床头让到 -0.72：**-Y 那头现在是「洗手台 + 紧挨着的衣柜」**
    ## （用户令 2026-09-06「洗手池应该在柜子旁边」）。
    ## 顺序照视频 t=12.7~15.5 那几帧：洗手台 -> 深炭灰衣柜 -> 床。
    ## 衣柜占到 y=-0.86，床头再让 0.14。
    y0, y1 = -0.72, 1.23
    yc, L = (y0 + y1) / 2, (y1 - y0)

    box("bd_base", (0.440, L / 2, 0.110), loc=(x, yc, 0.190),
        material=M["darkwood"], collection=g, bevel=0.008)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("bd_leg%d%d" % (sx, sy), (0.028, 0.028, 0.040),
                loc=(x + sx * 0.39, yc + sy * (L / 2 - 0.09), 0.040),
                material=M["darkwood"], collection=g)
    box("bd_mat", (0.432, L / 2 - 0.02, 0.075), loc=(x, yc, 0.375),
        material=M["quiltw"], collection=g, bevel=0.030)
    # 被子只盖下面 2/3，露出床头的褥子 —— 铺满的话看不出是被子
    box("bd_quilt", (0.438, L * 0.33, 0.055), loc=(x, yc + 0.30, 0.500),
        material=M["stripe"], collection=g, bevel=0.045)
    # 床头的枕头（用户令 2026-09-10「家里面的枕头不应该是木头纹理」）。
    ## 第一版是一根榉木贴图的圆柱（r 0.095 x 0.76）—— 硬边 + 木纹 = 一根木头。
    ## 现在是一只**软枕**：扁方块 + 大圆角 + 细分 + 一点点往球形拉（Cast），
    ## 四个角塌下去、中间鼓起来；棉布材质。往床尾挪了 0.10，
    ## 别跟立着那卷褥子穿插（褥子占到 y0 + 0.185）。
    ## 第一次改完是一块**坐垫**（0.06 厚、Cast 0.22）：平的、四边直。
    ## 枕头认得出靠的是**中间鼓、四边薄**，所以厚一倍半、Cast 拉到 0.38。
    pl = box("bd_pillow", (0.300, 0.190, 0.085), loc=(x - 0.02, y0 + 0.40, 0.520),
             rot=(0, 0, 3), material=M["pillow"], collection=g, bevel=0.060)
    ss = pl.modifiers.new("soft", "SUBSURF")
    ss.levels = 2
    ss.render_levels = 2
    cs = pl.modifiers.new("puff", "CAST")
    cs.factor = 0.38
    # 床头立着的那卷白床褥 + 深蓝滚边（这间屋最好认的一件东西）
    ## **矮一档、圆角收一半**。0.58x0.72 的立方 + 0.07 的大圆角，
    ## 圆角把白面吃掉一圈、露出外面那两条 navy —— 合起来就是"深蓝框 + 白屏"，
    ## 一台立在床上的电视。现在 0.58x0.56、圆角 0.035，读回"一卷叠着的褥子"。
    box("bd_roll", (0.290, 0.075, 0.280), loc=(x + 0.06, y0 + 0.11, 0.730),
        rot=(-7, 0, 0), material=M["quiltw"], collection=g, bevel=0.035)
    ## 滚边**必须做在朝相机那一面**（+Y 侧）和上沿。第一版只在 -Y 侧做了一条，
    ## 相机在 y=0、褥子在 y=-1.72，看到的永远是它背面 —— 等于没做，
    ## 那卷东西就成了一块白板。
    ## 滚边是**一圈细边**，不是一整块面板，也不是一个粗框。
    ##
    ## 第一版：0.296x0.366 的整面 navy 板贴在朝相机那一侧 -> 整卷变成深蓝板。
    ## 第二版：四条 0.014 的边框 -> 渲出来是**一台立在床上的深蓝电视**
    ##         （粗框 + 白面 = 屏幕，这是人眼的默认读法）。
    ## 第三版：边收到 0.005，而且**只做上沿和两侧、不做下沿** ——
    ##         下沿压在床垫里本来就看不见，做了只会把白的那块框死。
    ## 滚边**只留上沿那一条**。侧面那两条一旦存在，白面被圆角一缩就成了
    ## "被框住的屏幕"；只留一条横线的话，读的是"叠好的布上那道包边"。
    ## 位置也压进白体里 0.01，别让它像另一件东西架在上头。
    box("bd_roll_t", (0.292, 0.078, 0.006),
        loc=(x + 0.06, y0 + 0.110, 1.000), rot=(-7, 0, 0),
        material=M["navy"], collection=g, bevel=0.003)
    # 绿墙上那根白色挂钩杆 + 挂着的一条毛巾（视频 t=19s 那一帧，
    # 床上方靠天花那儿有一根白横条）。
    # **跟着床走**：第一版钉死在 y=-1.35，衣柜挪过来之后那儿是柜子，
    # 杆子会从柜门里穿出来。现在按床的中段算。
    box("bd_rail", (0.020, 0.420, 0.016), loc=(HW - 0.020, yc - 0.05, 1.72),
        material=M["paint"], collection=g, bevel=0.005)
    for i in range(3):
        cyl("bd_hook%d" % i, r=0.007, h=0.075, rot=(90, 0, 0),
            loc=(HW - 0.052, yc - 0.40 + i * 0.35, 1.688), material=M["steel"],
            collection=g, verts=8)
    ## 毛巾要**搭在杆上**。第一版顶边 1.67、杆在 1.72 —— 中间空 5 厘米，
    ## 渲出来是一块浮在绿墙上的白牌子，看不出是挂着的。
    ## 现在从杆上跨过去（上沿 1.745），下面再垂一段。
    ## 挂在杆的**中段**、不是末端。挂末端的话画面上是"一根横杆，末端吊着
    ## 一块白板"，读成 L 形的招牌；挂中间才是"杆上搭着一条毛巾"。
    ## 三段：跨过杆的那一小截 + 前面垂下来的一长条 + 底下翻出来的一角。
    tw_y = yc + 0.02
    box("bd_twl", (0.016, 0.078, 0.026), loc=(HW - 0.042, tw_y, 1.726),
        material=M["quiltw"], collection=g, bevel=0.011)
    box("bd_twl_a", (0.011, 0.074, 0.210), loc=(HW - 0.052, tw_y, 1.495),
        material=M["quiltw"], collection=g, bevel=0.013)
    box("bd_twl_b", (0.010, 0.066, 0.115), loc=(HW - 0.038, tw_y + 0.010,
                                                1.195),
        rot=(4, 0, 0), material=M["quiltw"], collection=g, bevel=0.015)

    # 床尾垂下来的一角白毯
    ## 摊在床尾的一条白毯。**要扁**：第一版是 0.46x0.22x0.36 的方块，
    ## 立在床尾像一块白板。压成 0.15 厚、搭在床垫边上才是一条毯子。
    box("bd_throw", (0.235, 0.118, 0.075), loc=(x - 0.12, y1 - 0.06, 0.470),
        rot=(0, 0, 12), material=M["quiltw"], collection=g, bevel=0.062)


def wardrobe(g, M):
    """深炭灰衣柜，高到快顶天花。两扇门中间一条缝 + 两根细拉手。

    **那条缝和那两根拉手就是它** —— 少了的话它在全景里是一整块黑板，
    读成「墙上有个黑洞」（memory/props-must-be-recognizable 那条空门框）。
    """
    ## **紧挨着洗手台**（用户令 2026-09-06「洗手池应该在柜子旁边」）。
    ## 洗手台的台架从 -Y 墙往屋里探到 y=-1.88，衣柜从 -1.86 起 ——
    ## 两件在墙角处肩并肩，正好是视频 t=13.8 那一帧的读法：
    ## 盆的右边紧跟着一条深色竖边。
    ## 挪过来之后 +X 墙上再没有空档给接缝，接缝改摆到 -X 墙（见文件头）。
    x, y, hgt = HW - 0.29, -1.36, 2.10
    box("wd_body", (0.290, 0.500, hgt / 2), loc=(x, y, hgt / 2),
        material=M["charcoal"], collection=g, bevel=0.010)
    # 对开缝
    box("wd_gap", (0.295, 0.008, hgt / 2 - 0.03), loc=(x - 0.005, y, hgt / 2),
        material=M["black"], collection=g)
    for sy in (-1, 1):
        cyl("wd_h%d" % sy, r=0.009, h=0.190,
            loc=(x - 0.295, y + sy * 0.055, 1.05), material=M["steel"],
            collection=g, verts=10)
    # 顶上那只纸箱（英式宿舍标准操作：柜顶堆行李）
    box("wd_box", (0.200, 0.260, 0.145), loc=(x - 0.02, y - 0.10,
                                              hgt + 0.145),
        rot=(0, 0, 8), material=M["carton"], collection=g, bevel=0.008)
    box("wd_tape", (0.022, 0.262, 0.147), loc=(x - 0.02, y - 0.10,
                                               hgt + 0.146),
        rot=(0, 0, 8), material=M["paper"], collection=g)


# ================================================================ 米白墙那一排
def counter(g, M):
    """米白墙靠门那端的白色台面 + 台上的杂物，上方的白色壁龛，下方的告示板。

    ## 门前必须是空的（用户令 2026-09-07「门前不要有东西挡着」）

    第一版这个台面从 y=-2.25 起，也就是**离门那面墙只有 10 厘米**。
    它从 -X 墙往屋里探 0.46 米，横向占 x∈[-1.475,-1.012]，而门洞是
    x∈[-1.28,-0.42] —— 台面的一头正好戳在门口左边那三分之一前面。
    从屋子正中看过去，台面（方位 -155.8°~-124.2°）跟门（-169.9°~-151.4°）
    有 4.4 度重叠，台面加上头那堆衣服把门的左下角整块盖住了。

    现在整件往里缩到 y∈[-1.52,-0.88]，方位退到 -146.3°，跟门彻底分开。
    代价是台面从 1.25 米短到 0.64 米 —— **它不能再往里挪了**，
    y=-0.81 起是六斗柜，而斗柜的位置被全景接缝定死（见 drawers() 那段）。
    壁龛和告示板跟着一起挪，三件保持上下对齐。
    """
    x = -HW + 0.225
    y0, y1 = -1.52, -0.88
    yc = (y0 + y1) / 2
    box("ct_body", (0.225, (y1 - y0) / 2, 0.435), loc=(x, yc, 0.435),
        material=M["paint"], collection=g, bevel=0.006)
    box("ct_top", (0.238, (y1 - y0) / 2 + 0.012, 0.018), loc=(x, yc, 0.888),
        material=M["lam"], collection=g, bevel=0.006)

    ## 洗衣篮**摆地上，不摆台面上**。
    ## `f5_props.basket()` 的实现里是 `x, y, _z = loc` —— **z 被丢掉**，
    ## 它永远从 z=0 往上建。第一版按视频把它放在台面（z=0.906），
    ## 结果篮子建在地板上、整个埋进台面柜体里，画面上一点影子都没有。
    FP.basket(g, M, (-0.92, -0.62, 0.0), rot=-14, w=0.42, d=0.32, h=0.30,
              key="lam", full=True, seed=7, name="ct_bskt")
    # 台面上那堆没叠的衣服（视频里台面是堆着衣服的）
    import random as _rnd
    _r = _rnd.Random(11)
    for i in range(5):
        box("ct_cl%d" % i,
            (_rnd.Random(i + 3).uniform(0.09, 0.14),
             _rnd.Random(i + 5).uniform(0.08, 0.12), 0.038),
            loc=(x + _r.uniform(-0.05, 0.06), yc - 0.17 + i * 0.072,
                 0.925 + i * 0.052),
            rot=(0, 0, _r.uniform(-40, 40)),
            material=M[["linen", "blanket", "denim", "accent2",
                        "quiltw"][i]], collection=g, bevel=0.028)
    # 插排 + 电源砖 + 白线
    box("ct_strip", (0.038, 0.120, 0.018), loc=(x - 0.02, yc + 0.15, 0.924),
        rot=(0, 0, 6), material=M["paint"], collection=g, bevel=0.006)
    box("ct_led", (0.006, 0.006, 0.004), loc=(x - 0.02, yc + 0.05, 0.938),
        material=M["led_red"], collection=g)
    box("ct_psu", (0.032, 0.028, 0.038), loc=(x + 0.09, yc + 0.24, 0.944),
        material=M["plastic_d"], collection=g, bevel=0.008)
    FP.cable(g, M, [(x - 0.02, yc + 0.26, 0.93), (x - 0.14, yc + 0.34, 0.93),
                    (-HW + 0.05, -1.85, 1.10)], r=0.006, key="paint",
             name="ct_wire")
    # 报纸 / 传单（一叠斜着的薄板）
    for i in range(3):
        box("ct_pap%d" % i, (0.130, 0.090, 0.003),
            loc=(x + 0.04, yc + 0.06 + i * 0.02, 0.910 + i * 0.006),
            rot=(0, 0, -14 + i * 9), material=M["paper"], collection=g)
    box("ct_flyer", (0.110, 0.080, 0.003), loc=(x + 0.10, yc - 0.05, 0.912),
        rot=(0, 0, 22), material=M["accent2"], collection=g)
    # 吹风机：一根筒 + 一个把手（横着躺在台面上）
    cyl("ct_dry", r=0.038, h=0.170, rot=(0, 90, 0),
        loc=(x - 0.03, yc - 0.05, 0.944), material=M["plastic_d"],
        collection=g, verts=14)
    box("ct_dry_h", (0.028, 0.032, 0.055), loc=(x - 0.03, yc + 0.03, 0.945),
        rot=(0, 0, 0), material=M["plastic_d"], collection=g, bevel=0.010)

    # 白色壁龛：底板 + 顶板 + 背板 + 两片侧板，朝屋里开口。**跟台面对齐**
    sx, sy, sz = -HW + 0.155, yc, 2.00
    box("nk_b", (0.150, 0.320, 0.014), loc=(sx, sy, sz), material=M["paint"],
        collection=g)
    box("nk_t", (0.150, 0.320, 0.014), loc=(sx, sy, sz + 0.360),
        material=M["paint"], collection=g)
    box("nk_bk", (0.012, 0.320, 0.185), loc=(-HW + 0.012, sy, sz + 0.180),
        material=M["paint"], collection=g)
    for k in (-1, 1):
        box("nk_s%d" % k, (0.150, 0.012, 0.185), loc=(sx, sy + k * 0.320,
                                                      sz + 0.180),
            material=M["paint"], collection=g)
    for i, (dy, nn) in enumerate(((-0.15, 3), (0.14, 4))):
        folded_stack(g, M, (sx + 0.005, sy + dy, sz + 0.014), rot=6 - i * 14,
                     n=nn, w=0.105, d=0.115, seed=5 + i,
                     name="nk_fold%d" % i)

    # 深棕告示板 + 钉在上头的一张白纸。也跟着台面挪。
    ## 告示板**不跟台面对齐**，往门那边挪。
    ## 台面缩回去之后，-X 墙从 y=-2.35 到 -1.52 空了一大片（那是为了让开门口），
    ## 而告示板是贴在墙上的平板、**挡不着门**，正好拿它把那片空墙填上。
    ## 三件的分工变成：告示板管门那头的墙面，壁龛 + 台面管中间。
    box("nb_board", (0.014, 0.380, 0.360), loc=(-HW + 0.014, -1.86, 1.58),
        material=M["board"], collection=g, bevel=0.006)
    box("nb_pin", (0.004, 0.075, 0.105), loc=(-HW + 0.030, -1.74, 1.72),
        rot=(0, 0, 0), material=M["paper"], collection=g)
    box("nb_pin2", (0.004, 0.062, 0.082), loc=(-HW + 0.030, -1.99, 1.50),
        rot=(0, 0, 0), material=M["accent2"], collection=g)


def drawers(g, M):
    """白色六斗柜（MALM 那种）。抽屉面是平的，**只靠横缝认**，没有拉手。"""
    ## y **被接缝定死**：接缝要落在斗柜和书桌之间那段空墙上，
    ## 斗柜往门那边挪 0.10、书桌往窗那边挪 0.10，空档才从 10 度撑到 20 度
    ## （推导见文件头）。改这个数之前先回去看那一段。
    x, y = -HW + 0.245, -0.42
    w, hgt = 0.390, 1.240                       # w 是沿 Y 的半宽
    box("dw_body", (0.245, w, hgt / 2), loc=(x, y, hgt / 2),
        material=M["paint"], collection=g, bevel=0.006)
    ## **抽屉面在 `x + 0.245`，不是 `x - 0.245`** ——
    ## 柜子靠 -X 墙，`x - 0.245` 正好是贴墙那一面，
    ## 第一版六个抽屉面全埋进墙里了，渲出来是画面正中一整块白板。
    for i in range(6):
        z = 0.115 + i * 0.196
        box("dw_f%d" % i, (0.012, w - 0.010, 0.086), loc=(x + 0.245, y, z),
            material=M["paint"], collection=g, bevel=0.005)
        box("dw_g%d" % i, (0.008, w - 0.006, 0.007), loc=(x + 0.249, y,
                                                          z + 0.097),
            material=M["plastic_d"], collection=g)
    # 柜顶：一叠纸 + 一只黑充电砖 + 一个揉皱的塑料袋
    for i in range(3):
        box("dw_pap%d" % i, (0.130, 0.170, 0.003),
            loc=(x + 0.02, y - 0.08 + i * 0.02, hgt + 0.006 + i * 0.006),
            rot=(0, 0, 8 - i * 11), material=M["paper"], collection=g)
    box("dw_psu", (0.030, 0.026, 0.030), loc=(x - 0.06, y + 0.22,
                                              hgt + 0.030),
        material=M["plastic_d"], collection=g, bevel=0.008)
    ## 这个位置在画面正中偏左、离相机 1.5 米，是全屋**最扎眼的一件小物**。
    ## 放认不出的东西代价最大 —— 换成纸箱（压痕 + 胶带 = 一眼认出，
    ## 同 f5_props.carton 的思路）。
    box("dw_box", (0.145, 0.185, 0.098), loc=(x + 0.04, y - 0.24,
                                              hgt + 0.098),
        rot=(0, 0, -22), material=M["carton"], collection=g, bevel=0.008)
    box("dw_box_t", (0.018, 0.187, 0.100), loc=(x + 0.04, y - 0.24,
                                                hgt + 0.099),
        rot=(0, 0, -22), material=M["paper"], collection=g)
    box("dw_box_f", (0.090, 0.020, 0.006), loc=(x + 0.10, y - 0.09,
                                                hgt + 0.196),
        rot=(0, 0, -22), material=M["carton"], collection=g, bevel=0.004)


def desk(g, gl, M):
    """浅木书桌 + 黑铁腿 + 白塑料椅 + 桌上那一堆。

    桌上四样是从视频里逐帧数出来的：**开着的笔记本（屏是亮的）**、
    **黑鼠标**、**一卷立着的卫生纸**、**两包红色泡面**，外加一只纸箱和一根线。
    卫生纸那一卷看着荒唐，但它是视频里最扎眼的一件 —— 少了就不是那张桌子。
    """
    ## y 同样**被接缝定死**（见 drawers() 那段和文件头）。
    x, y = -HW + 0.325, 1.05
    w, top = 0.575, 0.745                       # w 是沿 Y 的半宽
    box("dk_top", (0.300, w, 0.013), loc=(x, y, top), material=M["beech"],
        collection=g, bevel=0.004)
    box("dk_edge", (0.306, w + 0.006, 0.006), loc=(x, y, top - 0.010),
        material=M["darkwood"], collection=g)
    for sx, sy in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        cyl("dk_leg%d%d" % (sx, sy), r=0.014, h=top - 0.02,
            loc=(x + sx * 0.255, y + sy * (w - 0.06), (top - 0.02) / 2),
            material=M["black"], collection=g, verts=10)
    cyl("dk_rail", r=0.012, h=w * 1.7, rot=(90, 0, 0),
        loc=(x + 0.255, y, 0.16), material=M["black"], collection=g, verts=8)

    # 笔记本：底座 + 掀起的屏 + 亮着的屏面 + 触控板
    lx, ly = x + 0.02, y + 0.14
    ## **屏必须朝屋里（+X）**，第一版给的是 `rot=(0, -76, ...)` ——
    ## 绕 Y 转负角把法线转到了 -X，屏正对着墙，玩家只看得到一块黑背板，
    ## 而墙上莫名其妙有一片蓝光。绕 Y **正** 80 度才是朝屋里。
    ## 转轴在桌子靠墙那一侧（x = lx-0.105），屏往后仰，跟真笔记本一样。
    box("dk_lap", (0.105, 0.155, 0.008), loc=(lx, ly, top + 0.021),
        rot=(0, 0, -12), material=M["plastic_d"], collection=g, bevel=0.004)
    box("dk_lap_tp", (0.045, 0.060, 0.002), loc=(lx + 0.040, ly - 0.02,
                                                 top + 0.030),
        rot=(0, 0, -12), material=M["black"], collection=g)
    box("dk_lid", (0.100, 0.155, 0.006), loc=(lx - 0.122, ly + 0.004,
                                              top + 0.114),
        rot=(0, 80, -12), material=M["plastic_d"], collection=g, bevel=0.004)
    box("dk_scr", (0.088, 0.142, 0.002), loc=(lx - 0.114, ly + 0.002,
                                              top + 0.115),
        rot=(0, 80, -12), material=M["lcd"], collection=g)
    ## 屏上那三条。**贴在屏前面 1.5 毫米**（正好齐平就是 z-fighting，
    ## 同 build_papa 里"贴在承载面上要留 0.3 毫米"那条，这儿离得远给宽一点）。
    ## 偏移方向要跟屏的法线一致：绕 Y 转 80 度之后法线是
    ## (sin80, 0, cos80) = (0.985, 0, 0.174)，再被 Z 的 -12 度带一点 Y。
    for i, (du, dv, hu, hv) in enumerate(((0.118, 0.000, 0.010, 0.132),
                                          (0.020, -0.052, 0.052, 0.072),
                                          (-0.070, 0.048, 0.038, 0.086))):
        box("dk_scr_ui%d" % i, (hu, hv, 0.0015),
            loc=(lx - 0.114 + 0.0148 + du * 0.174,
                 ly + 0.002 - 0.0031 + dv,
                 top + 0.115 + 0.0026 + du * 0.985),
            rot=(0, 80, -12), material=M["lcd_ui"], collection=g)
    # 夜里这块屏是桌上唯一的冷光，把桌面和椅背照出一小片蓝 ——
    # 这是「有人刚在这儿坐过」最省事的说法
    # 面光默认朝 -Z；rot=(0,-90,0) 把它转成朝 +X，跟屏一个方向
    area("lt_lcd", (lx - 0.06, ly, top + 0.15), rot=(0, -90, 0),
         size=(0.30, 0.22), energy=6.5, color=(0.62, 0.72, 0.95),
         collection=gl)
    ## 鼠标在笔记本**朝屋里那一侧**（+X）。第一版摆在 `lx-0.09` ——
    ## 那是把屏翻正之前的位置，翻正之后转轴在墙那侧，鼠标就藏到机身背后去了。
    sphere("dk_mouse", r=0.045, loc=(lx + 0.155, ly - 0.14, top + 0.026),
           scale=(0.72, 1.05, 0.42), material=M["plastic_d"], collection=g)

    # 立着的一卷卫生纸（中间是空的 —— 用两个圆柱套出那个孔）
    cyl("dk_tp", r=0.058, h=0.100, loc=(x - 0.10, y + 0.44, top + 0.063),
        material=M["paper"], collection=g, verts=20)
    cyl("dk_tp_h", r=0.021, h=0.104, loc=(x - 0.10, y + 0.44, top + 0.063),
        material=M["darkwood"], collection=g, verts=14)

    # 两包红色泡面（斜着叠在一起）
    for i, (dy, rz) in enumerate(((0.22, 16), (0.30, -9))):
        box("dk_ram%d" % i, (0.075, 0.098, 0.026),
            loc=(x + 0.06, y + dy, top + 0.030 + i * 0.045), rot=(0, 0, rz),
            material=M["red"], collection=g, bevel=0.014)
        box("dk_ram_l%d" % i, (0.052, 0.070, 0.002),
            loc=(x + 0.06, y + dy, top + 0.057 + i * 0.045), rot=(0, 0, rz),
            material=M["paper"], collection=g)

    # 纸箱 + 一根从桌面爬到插座的线
    box("dk_box", (0.130, 0.160, 0.075), loc=(x + 0.10, y - 0.36,
                                              top + 0.088),
        rot=(0, 0, -7), material=M["carton"], collection=g, bevel=0.008)
    ## 线要**先垂下去再爬上墙**。第一版三个点几乎共线，渲出来是一根
    ## 从桌面斜插到插座的硬杆 —— 线的读法靠的就是那一段下垂。
    FP.cable(g, M, [(lx + 0.02, ly + 0.16, top + 0.02),
                    (x - 0.10, y + 0.44, top + 0.01),
                    (x - 0.16, y + 0.60, 0.42),
                    (-HW + 0.09, 0.62, 0.66),
                    (-HW + 0.06, 0.60, 1.13)], r=0.007, key="wire",
             name="dk_wire")

    # 白塑料椅：座 + 靠背 + 四条钢管腿（视频里那把是曲面座板 + 细钢腿）
    cx, cy = x + 0.66, y - 0.06
    box("ch_seat", (0.200, 0.200, 0.011), loc=(cx, cy, 0.445),
        rot=(0, 0, -8), material=M["paint"], collection=g, bevel=0.020)
    box("ch_back", (0.014, 0.195, 0.190), loc=(cx + 0.195, cy, 0.640),
        rot=(0, -9, -8), material=M["paint"], collection=g, bevel=0.020)
    for sx, sy in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        cyl("ch_leg%d%d" % (sx, sy), r=0.010, h=0.44,
            loc=(cx + sx * 0.165, cy + sy * 0.165, 0.22), rot=(sy * 3, -sx * 3,
                                                               0),
            material=M["steel"], collection=g, verts=8)


# ================================================================ 窗
def window(g, gl, M):
    """上下推拉窗 + 白窗台 + 暖气片 + 灰褐遮光帘 + 白纱帘。"""
    y = HD
    # 窗台板（往屋里探出一截）
    box("wn_sill", (WIN_X + 0.10, 0.105, 0.022), loc=(0, y - 0.075,
                                                      WIN_Z0 - 0.022),
        material=M["paint"], collection=g, bevel=0.008)
    # 窗框：四边 + 中间的横中挺（推拉窗上下两扇）+ 一根竖中挺
    box("wn_f_b", (WIN_X, 0.055, 0.032), loc=(0, y + 0.035, WIN_Z0 + 0.032),
        material=M["paint"], collection=g)
    box("wn_f_t", (WIN_X, 0.055, 0.032), loc=(0, y + 0.035, WIN_Z1 - 0.032),
        material=M["paint"], collection=g)
    for sx in (-1, 1):
        box("wn_f_s%d" % sx, (0.036, 0.055, (WIN_Z1 - WIN_Z0) / 2),
            loc=(sx * (WIN_X - 0.036), y + 0.035, (WIN_Z0 + WIN_Z1) / 2),
            material=M["paint"], collection=g)
    box("wn_mr", (WIN_X, 0.055, 0.038), loc=(0, y + 0.035, 1.70),
        material=M["paint"], collection=g)
    box("wn_mull", (0.024, 0.048, (WIN_Z1 - WIN_Z0) / 2), loc=(0, y + 0.035,
                                                               (WIN_Z0
                                                                + WIN_Z1) / 2),
        material=M["paint"], collection=g)
    # 玻璃（两扇）。**下扇推上去 SASH_OPEN**（窗帘要被风吹，风得有个来处）。
    # 上下推拉窗的下扇走内侧那条槽，推上去是叠在上扇**前面**（往屋里 1.8 厘米），
    # 底下露出一道缝。
    box("wn_gl_up", (WIN_X - 0.05, 0.006, (WIN_Z1 - 0.06 - 1.74) / 2),
        loc=(0, y + 0.050, (1.74 + WIN_Z1 - 0.06) / 2), material=M["pane"],
        collection=g)
    lz0, lz1 = WIN_Z0 + 0.06 + SASH_OPEN, 1.66 + SASH_OPEN
    box("wn_gl_lo", (WIN_X - 0.05, 0.006, (lz1 - lz0) / 2),
        loc=(0, y + 0.032, (lz0 + lz1) / 2), material=M["pane"],
        collection=g)
    # 下扇自己的上下两根横档（跟着扇走，不然看不出是一扇推上去的窗）
    for nm, z in (("wn_sash_b", lz0 - 0.022), ("wn_sash_t", lz1 + 0.022)):
        box(nm, (WIN_X - 0.036, 0.022, 0.024), loc=(0, y + 0.030, z),
            material=M["paint"], collection=g)

    # 暖气片（窗台下）
    radiator(g, M, (0, y - 0.045, 0.545), w=1.05, h=0.50, rot=(0, 0, 0),
             name="wn_rad")

    # 窗帘杆 + 两片遮光帘（拉到两边）+ 一整片白纱帘
    box("wn_rod", (1.16, 0.018, 0.018), loc=(0, y - 0.185, 2.62),
        material=M["alu_dark"], collection=g)
    ## 两种帘子都走 `_curtain()`（能被风吹弯的布），不再是 FP.curtain 的刚体方块 ——
    ## 见那个函数的说明。布局、褶数、褶深跟原来一模一样。
    for sx in (-1, 1):
        _curtain(g, M, (sx * 1.13, y - 0.185), (sx * 0.66, y - 0.185),
                 0.28, 2.60, folds=6, key="drape", amp=0.042,
                 name="wn_dr%d" % sx)
    ## 纱帘**必须也拉到两边**，不能横着盖满窗（第一版就是盖满的）。
    ## 夜里屋里点着灯、外面是黑的 —— 一块半透白纱被屋里的灯从背面打亮，
    ## 就是一整块发光的白板，窗外那栋楼、那棵树、那盏路灯全看不见了，
    ## 等于把用户要的「窗外是夜晚」整个抹掉。
    ## 拉开之后中间是干净玻璃，纱只在两侧堆成两卷。
    for sx in (-1, 1):
        _curtain(g, M, (sx * 0.72, y - 0.128), (sx * 0.40, y - 0.128),
                 0.34, 2.52, folds=5, key="sheer", amp=0.022,
                 name="wn_sh%d" % sx)

    # 窗帘边那台白色空气净化器（视频 t=24s 那两帧，它就杵在窗帘和椅子中间）。
    # **上盖那圈深色格栅是它的脸** —— 少了就是个白箱子。
    box("ap_body", (0.145, 0.145, 0.300), loc=(-0.90, 1.98, 0.300),
        material=M["lam"], collection=g, bevel=0.030)
    box("ap_grill", (0.130, 0.130, 0.012), loc=(-0.90, 1.98, 0.606),
        material=M["plastic_d"], collection=g, bevel=0.006)
    box("ap_panel", (0.055, 0.006, 0.040), loc=(-0.90, 1.834, 0.500),
        material=M["plastic_d"], collection=g, bevel=0.006)
    box("ap_led", (0.008, 0.005, 0.004), loc=(-0.90, 1.833, 0.560),
        material=M["led_grn"], collection=g)

    # 窗台上那台小显示器（视频里放着一张峡谷照片）+ 一包红色泡面
    ## **屏是关着的**（夜里、人刚回来）。原来给了橙色发光面，
    ## 隔着窗读成「窗台上放了个纸箱」。深屏 + 细边框 + 一只底座才是显示器。
    box("wn_mon", (0.185, 0.020, 0.115), loc=(-0.34, y - 0.055,
                                              WIN_Z0 + 0.135),
        rot=(-9, 0, 0), material=M["plastic_d"], collection=g, bevel=0.005)
    box("wn_mon_s", (0.170, 0.004, 0.100), loc=(-0.34, y - 0.075,
                                                WIN_Z0 + 0.138),
        rot=(-9, 0, 0), material=M["black"], collection=g)
    cyl("wn_mon_st", r=0.022, h=0.045, loc=(-0.34, y - 0.062, WIN_Z0 + 0.022),
        material=M["plastic_d"], collection=g, verts=10)
    box("wn_mon_ft", (0.075, 0.048, 0.006), loc=(-0.34, y - 0.062,
                                                 WIN_Z0 + 0.006),
        material=M["plastic_d"], collection=g, bevel=0.004)
    box("wn_ram", (0.070, 0.092, 0.024), loc=(0.42, y - 0.070,
                                              WIN_Z0 + 0.024),
        rot=(0, 0, 12), material=M["red"], collection=g, bevel=0.012)
    cyl("wn_tp", r=0.056, h=0.098, loc=(0.20, y - 0.070, WIN_Z0 + 0.049),
        material=M["paper"], collection=g, verts=18)


def outside(g, gl, M):
    """窗外的夜：白色阳台栏杆 + 对面一栋亮着一半窗的公寓 + 一棵黑树 + 一盏路灯。

    **窗洞后面不许是黑的**（memory/props-must-be-recognizable：空门框 = 没做完）。
    夜戏尤其容易犯这个 —— 关掉天光之后窗口就是一块纯黑的方，读成「墙上有个洞」。
    对面楼那些**亮着的窗格**就是治它的：一格一格的暖黄，一眼读出
    「外面是夜、而且是城里」。

    另外两件都是**从窗口刮进屋里**的：路灯橙（本作三光之一）和夜空冷蓝。
    进屋的那两盏 `visible_camera=False` —— 否则相机透过窗户直接拍到光源本体，
    窗口会是一块过曝的白板（第一版就是这么白掉的）。
    """
    y = HD

    # 栏杆：两根横管 + 五根立柱，就在窗外 0.4 米。夜里它是被路灯照亮的那道亮边
    for z in (1.05, 1.38):
        cyl("os_rail%d" % int(z * 100), r=0.018, h=3.4, rot=(0, 90, 0),
            loc=(0, y + 0.42, z), material=M["paint"], collection=g, verts=10)
    for i in range(5):
        cyl("os_post%d" % i, r=0.014, h=1.10,
            loc=(-1.4 + i * 0.7, y + 0.42, 0.85), material=M["paint"],
            collection=g, verts=8)

    # 对面那栋楼。**窗格的亮暗是写死的图案，不是随机的** ——
    # 随机的话每次重渲这栋楼都换一副样子，改别处时分不清是不是自己改坏的。
    box("os_blk", (11.0, 1.2, 9.0), loc=(1.5, y + 15.0, 4.0),
        material=M["facade"], collection=g)
    LIT = {(0, 1), (0, 4), (0, 5), (1, 0), (1, 3), (1, 6), (1, 8),
           (2, 2), (2, 4), (2, 7), (3, 1), (3, 5), (3, 6), (4, 0),
           (4, 3), (4, 8), (5, 2), (5, 5)}
    COLD = {(1, 6), (3, 5), (4, 8), (2, 2)}     # 几户是冷白的日光灯
    for r in range(6):
        for c in range(9):
            if (r, c) in COLD:
                key = "fwin_cold"
            elif (r, c) in LIT:
                key = "fwin_warm"
            else:
                key = "fwin"
            box("os_w%d_%d" % (r, c), (0.52, 0.06, 0.62),
                loc=(-7.6 + c * 1.9, y + 13.75, 1.4 + r * 2.05),
                material=M[key], collection=g)

    # 一棵树：树干 + 三坨叶子。摆在 x=2.2 —— 从屋子正中透过 1.4 米宽的窗
    # 能看到的横向范围在 y=9.35 处只有 ±2.79 米，摆到 6 米外就永远看不见了。
    ## **高度受视野卡死**：相机在 z=1.62，窗上沿 2.42 / 下沿 0.95、
    ## 距离 2.35 —— 视线在 y=9.35 处只能扫到 z∈[-1.0, 4.8]。
    ## 第一版叶冠摆在 5.0~6.4，整棵树在画面外，等于没建。
    cyl("os_trunk", r=0.20, h=4.0, loc=(2.2, y + 7.0, 2.00),
        material=M["bark"], collection=g, verts=10)
    for i, (dx, dy, dz, r) in enumerate(((0.0, 0.0, 4.10, 1.55),
                                         (-1.15, -0.6, 3.35, 1.20),
                                         (1.05, 0.4, 3.05, 1.05))):
        sphere("os_leaf%d" % i, r=r, loc=(2.2 + dx, y + 7.0 + dy, dz),
               scale=(1.0, 0.85, 0.78), material=M["leaf"], collection=g,
               segments=16, rings=10)

    # 路灯：灯杆 + 一只发光的灯头。**灯头本身要看得见** ——
    # 只放一盏没有实体的面光，玩家只会看到「屋里莫名其妙有一道橙光」。
    ## 灯头高度同样受视野卡死（跟树一个道理）：y=5.95 那儿只看得到
    ## z∈[-0.1, 3.6]。第一版把灯头挂在 4.86，玩家只看得见半根杆。
    px, py = -1.42, y + 3.60
    cyl("os_pole", r=0.055, h=3.4, loc=(px, py, 1.70), material=M["alu_dark"],
        collection=g, verts=10)
    cyl("os_arm", r=0.045, h=0.56, rot=(0, 74, 0), loc=(px + 0.26, py, 3.32),
        material=M["alu_dark"], collection=g, verts=8)
    box("os_head", (0.22, 0.12, 0.042), loc=(px + 0.50, py, 3.24),
        material=M["alu_dark"], collection=g, bevel=0.02)
    box("os_head_l", (0.19, 0.10, 0.014), loc=(px + 0.50, py, 3.198),
        material=M["street_em"], collection=g)
    # rot=(0,0,0)：面光默认朝 -Z，也就是往下照。
    # （给 180 会把它翻上天，路面漆黑而云被照亮 —— 踩过。）
    street_light(g, (px + 0.50, py, 3.10), energy=520.0, size=(0.45, 0.28),
                 rot=(0, 0, 0), collection=gl)

    # ---- 从窗口刮进屋里的两盏。两盏都对相机隐身（理由见函数头）。
    # 路灯橙：**斜着**打（灯在窗的左前方），所以面光也偏着摆，
    # 在地板上拉出一道斜的窗影 —— 这道影子比光本身更能说明「外面有灯」。
    lo = area("lt_street", (-0.55, y + 1.05, 1.95), rot=(-72, 0, -26),
              size=(2.0, 1.6), energy=270.0, color=P["street"], spread=150.0,
              collection=gl)
    lo.visible_camera = False
    # 夜空冷蓝：很弱的一片，只给窗台、暖气片、纱帘一道冷边
    lb = area("lt_night", (0.0, y + 0.55, 1.75), rot=(-90, 0, 0),
              size=(1.8, 1.4), energy=42.0, color=(0.38, 0.55, 0.95),
              spread=170.0, collection=gl)
    lb.visible_camera = False

    # 天上那片很淡的城市辉光，用来把楼、树、栏杆从纯黑里托出来一点
    ls = area("lt_skyglow", (1.0, y + 9.0, 22.0), rot=(0, 0, 0),
              size=(30.0, 26.0), energy=520.0, color=(0.30, 0.40, 0.66),
              spread=170.0, collection=gl)
    ls.visible_camera = False


# ================================================================ 天花 / 地面
def ceiling(g, gl, M):
    """白色吊灯（钟形罩，白线吊下来）+ 烟感。

    **这盏是夜里的主光**（用户令 2026-09-06「灯是亮的」）。
    强度按一只 60 瓦白炽的观感给：够把整间屋托起来，但屋角、床底、
    衣柜侧面仍然是暗的 —— 一盏吊灯本来就照不匀，照匀了就成了摄影棚。

    色温压到 2700K 一档的暖（1.00 / 0.84 / 0.60）。跟窗外的路灯橙
    是两种不同的暖：路灯更红更脏，吊灯更黄更干净，两片光在窗边地板上
    交界的地方能看出来 —— 这就是三光对撞在家用尺度上的样子。
    """
    x, y = 0.10, -0.70
    cyl("cl_rose", r=0.055, h=0.026, loc=(x, y, H - 0.013),
        material=M["paint"], collection=g, verts=16)
    cyl("cl_cord", r=0.0045, h=0.72, loc=(x, y, H - 0.39),
        material=M["paint"], collection=g, verts=6)
    cone("cl_shade", r1=0.158, r2=0.062, h=0.255, loc=(x, y, 2.14),
         material=M["shade"], collection=g)
    cone("cl_shade_i", r1=0.148, r2=0.058, h=0.235, loc=(x, y, 2.146),
         material=M["shade_in"], collection=g)
    point("lt_lamp", (x, y, 2.06), energy=120.0, color=(1.00, 0.84, 0.60),
          radius=0.12, collection=gl)
    # 罩子上沿漏出来的一点光，把天花板打亮一圈 —— 没有这一下，
    # 天花在夜里是纯黑的，灯就像贴在一张黑纸上
    point("lt_lamp_up", (x, y, 2.30), energy=26.0, color=(1.00, 0.88, 0.70),
          radius=0.10, collection=gl)

    smoke_detector(g, M, (-0.30, 1.30, H - 0.02), name="cl_smoke")
    # 待机灯在底图里是**熄的**，亮的那一拍由 Godot 叠上去（见 mats() 里 led_off）
    led = bpy.data.objects.get("cl_smoke_led")
    if led is not None:
        led.data.materials.clear()
        led.data.materials.append(M["led_off"])


def clutter(g, M):
    """地上的乱。视频里这间屋最真的地方就是「地上有东西」——
    干净的地板会把它渲成样板间，而这是有人正住着的屋。"""
    ## **门前那一块必须空着**（用户令 2026-09-07）。判据不是"离门远"，
    ## 是**从屋子正中看过去它挡不挡门**：门在方位 -160°、2.50 米外，
    ## 门槛那条边在俯角 -33°。行李箱原来摆在 (-0.68, -1.73)，
    ## 距离 1.86 米、连毛巾高 0.75 —— 顶边在俯角 -25°，**比门槛还高**，
    ## 正好把门的下面一截盖住。挪到 (-0.45, -0.72) 之后距离 0.83 米，
    ## 顶边掉到 -46°，落在门槛下面，怎么摆都挡不着了。
    lx, ly = -0.45, -0.72
    box("cl_case", (0.205, 0.150, 0.320), loc=(lx, ly, 0.335), rot=(0, 0, -12),
        material=M["luggage"], collection=g, bevel=0.045)
    box("cl_case_s", (0.070, 0.006, 0.055), loc=(lx - 0.175, ly - 0.06, 0.42),
        rot=(0, 0, -12), material=M["accent2"], collection=g)
    for sx in (-1, 1):
        cyl("cl_wh%d" % sx, r=0.032, h=0.030, rot=(0, 90, 0),
            loc=(lx + sx * 0.16, ly + 0.10, 0.032), material=M["plastic_d"],
            collection=g, verts=10)
    box("cl_towel", (0.230, 0.180, 0.055), loc=(lx - 0.02, ly - 0.03, 0.690),
        rot=(4, -6, -12), material=M["quiltw"], collection=g, bevel=0.055)

    # 一双黑鞋
    for i, (dx, dy, rz) in enumerate(((0.0, 0.0, 24), (0.15, -0.13, -8))):
        box("cl_shoe%d" % i, (0.055, 0.135, 0.045),
            loc=(0.16 + dx, -1.05 + dy, 0.048), rot=(0, 0, rz),
            material=M["plastic_d"], collection=g, bevel=0.035)

    # 青灰色垃圾桶（上大下小 —— 直筒的话读成凳子）
    cone("cl_bin", r1=0.115, r2=0.145, h=0.300, loc=(-0.78, -0.55, 0.150),
         material=M["teal"], collection=g)
    box("cl_bin_t", (0.060, 0.045, 0.030), loc=(-0.76, -0.57, 0.310),
        rot=(0, 0, 14), material=M["paint"], collection=g, bevel=0.010)

    # 绿色塑料袋（靠着台面）
    carrier_bag(g, M, (-0.30, -1.15, 0.130), rot=34, s=1.05, name="cl_bag")

    # 几团纸巾
    FP_seeds = ((0.30, -1.55), (0.52, -0.95), (-0.05, -1.86), (0.66, -2.02))
    for i, (px, py) in enumerate(FP_seeds):
        sphere("cl_tis%d" % i, r=0.045, loc=(px, py, 0.026),
               scale=(1.0, 0.85, 0.45), material=M["paper"], collection=g,
               segments=10, rings=6)


# ================================================================ 热点导出
## 屋里能点的两样东西。**坐标不写死在 .tscn 里，从这儿导出来**
## —— 跟 4F/5F 的门按钮同一个路子（f5_doors.gd 按 rooms.json 运行时生成）：
## 摆位一改，图和按钮一起变；烤进场景的话改一次图就得手动对一次坐标，
## 迟早对不上。
##
##   door     那扇白门 -> 回去上班（回 start.tscn）
##   laptop   桌上那台笔记本 -> 牛来操作系统（niulai_os.tscn，用户令 2026-09-06）
##
## 值是**成品图（2880x960）上的像素矩形**，左上原点。
HOTSPOTS = {
    "door": ["dr_leaf"],
    "laptop": ["dk_lid", "dk_scr", "dk_lap"],
}


def _corners(names):
    """这几个物体的世界空间包围盒八个角。

    静态网格用 `matrix_world @ bound_box` 是准的；
    **蒙皮网格不能这么量**（那是绑定姿势的盒子，见 memory/godot-verify-loop
    第 4 条）—— 这屋里没有蒙皮网格，所以走这条最省事。
    """
    pts = []
    for n in names:
        o = bpy.data.objects.get(n)
        if o is None or o.type != "MESH":
            print("[home] !! 热点找不到网格 %s" % n)
            continue
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    return pts


def export_hotspots(cam, w, h):
    """把热点矩形写进 `art/render/home/_hotspots.json`。

    `w, h` 是**这一趟实际渲的尺寸**（preview 是四分之一），
    换算回成品尺寸再写 —— 不然拿 preview 跑一次就会把坐标写小四倍。
    """
    import json
    kx, ky = PANO_W / float(w), PANO_H / float(h)
    out = {"pano": [PANO_W, PANO_H], "heading": HEADING, "eye": EYE,
           "rects": {}}
    for key, names in HOTSPOTS.items():
        pts = _corners(names)
        if not pts:
            continue
        r = rect_px_pano(pts, cam=cam)
        rr = dict(x=int(round(r["x"] * kx)), y=int(round(r["y"] * ky)),
                  w=int(round(r["w"] * kx)), h=int(round(r["h"] * ky)))
        # 横跨接缝的热点在图上会被劈成两半，按钮摆不成 ——
        # 这里直接卡死，别让它悄悄生成一个横贯整幅图的巨大矩形。
        if rr["w"] > PANO_W * 0.5:
            print("[home] !! 热点 %s 横跨接缝（宽 %d），没导出" % (key, rr["w"]))
            continue
        out["rects"][key] = rr
        print("[home] 热点 %-7s x=%4d y=%3d w=%3d h=%3d"
              % (key, rr["x"], rr["y"], rr["w"], rr["h"]))
    path = os.path.join(_lib.RENDER, "home", "_hotspots.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[home] 热点 -> %s" % path)
    return out


# ================================================================ 风 / 动态图层
## 用户令 2026-09-10：「动态渲染家里面的场景 比如窗口随风随机飘荡和灯光微微呼吸等等
## 上面的烟雾报警器的红光也是一直一闪一闪才比较好」。
##
## 做法跟首页 gate 一样（memory/gate-background-animated）：**静图底板 + 只渲变了的
## 那一小块**。整幅 2880x960 / 160 采样在这台核显上要几分钟，逐帧渲整幅不现实。
##
##     home          底板（窗帘静止、烟感灯熄着）
##     home nolamp   同一张，屋里两盏灯（吊灯 + 镜前灯）全关 -> 灯光呼吸用
##     home gust     一阵风：只渲窗户 + 窗帘那一块，GUST_N 帧，首尾两帧静止 = 底板
##     home gust dry 只算那一块的矩形和帧数，不渲
##     home gust peak  整幅低清渲「静止 / 最猛」两张，相减看变化是不是都在矩形里
##
## Godot 那边（code/home_anim.gd）：风是随机隔几秒来一阵、每阵大小不一
## （从头播到随机一帧再倒回来）；灯光呼吸 = 底板往「关灯版」挪百分之几；
## 烟感红灯是叠上去的一颗发光点。三样的坐标都在 `_anim.json` 里，
## 是这边**投影算出来的**，不是在截图上量的。

## 能被风吹动的窗帘。布局照抄 f5_props.curtain（一排交错的窄条 = 褶），
## 但每一条是**竖向切成 CLOTH_NZ 段的面片**，不是一块方块 ——
## 方块是刚体，只能整条转；面片可以从杆子那头往下一点点弯出去，才像布。
## 登记进 CLOTH，`wind_pose(t)` 按时刻逐顶点摆。
CLOTH = []              # [(obj, 静止时的局部坐标, 帘子种类, 第几条, 在帘子上的位置 0..1)]
CLOTH_NZ = 24

## 一阵风多长、渲几帧。帧距 = GUST_T / (GUST_N - 1)，首尾两帧是静止。
GUST_T = 3.2
GUST_N = 40

## 两种帘子各自怎么被吹：
##   A    底边往屋里鼓出去多少（米），纱帘轻、遮光帘沉
##   B    顺着风横着摆多少
##   f/k  那道波的频率（Hz）和沿布往下传的快慢
##   rip  纱帘额外那层细抖
WIND = {
    "sheer": dict(A=0.40, B=0.08, f=0.85, k=0.9, rip=0.016),
    "drape": dict(A=0.17, B=0.035, f=0.60, k=0.6, rip=0.0),
}
## 风从哪边斜着进来（+1 = 从 -X 往 +X 吹）。两片帘子往同一边偏，读作一阵穿堂风。
WIND_X = 1.0

## 窗外那棵树跟着晃（同一阵风）。[物体, 最大角度（度）, 相位]，绕树根转。
TREE_PARTS = (("os_trunk", 0.35, 0.0), ("os_leaf0", 1.3, 0.2),
              ("os_leaf1", 1.6, 1.1), ("os_leaf2", 1.5, 2.0))
TREE = {}               # 名字 -> (静止时的 matrix_world, 角度, 相位)

## 那一块矩形四周再放宽多少像素（成品尺寸）。Godot 那边在这圈里做羽化，
## 布动到这圈里就会跟底板糊在一起，所以要比布最远能到的地方再宽一截。
GUST_MARGIN = 40

## 灯光呼吸用的「关灯版」要关掉的东西：三盏点光 + 两种发光材质。
LAMP_LIGHTS = ("lt_lamp", "lt_lamp_up", "lt_sconce")
LAMP_EMIT = ("mat_home_shade_in", "mat_home_sconce")


def _cloth_strip(g, name, hw, z0, z1, loc, ang, material):
    """一条竖着的布：3 列 x (CLOTH_NZ + 1) 行的面片，薄薄加一层厚度。"""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    hz = (z1 - z0) / 2.0
    cols = (-hw, 0.0, hw)
    grid = []
    for r in range(CLOTH_NZ + 1):
        z = hz - 2.0 * hz * r / CLOTH_NZ            # 从上往下
        grid.append([bm.verts.new((x, 0.0, z)) for x in cols])
    for r in range(CLOTH_NZ):
        for c in range(len(cols) - 1):
            bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1],
                          grid[r + 1][c]))
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(material)
    o = bpy.data.objects.new(name, me)
    g.objects.link(o)
    o.location = loc
    o.rotation_euler = (0.0, 0.0, math.radians(ang))
    sol = o.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.010
    sol.offset = 0.0
    return o


def _curtain(g, M, p0, p1, z0, z1, folds, key, amp, name):
    """一片有褶、能被风吹的帘子。p0 是贴墙那头，p1 是朝窗中间那头。"""
    x0, y0 = p0
    x1, y1 = p1
    L = math.hypot(x1 - x0, y1 - y0)
    ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
    nx, ny = -(y1 - y0) / L, (x1 - x0) / L
    for i in range(folds):
        f = (i + 0.5) / folds
        cx, cy = x0 + (x1 - x0) * f, y0 + (y1 - y0) * f
        off = amp * (1 if i % 2 else -1)
        o = _cloth_strip(g, "%s_%d" % (name, i), L / folds * 0.62, z0, z1,
                         (cx + nx * off, cy + ny * off, (z0 + z1) / 2.0),
                         ang, M[key])
        CLOTH.append((o, [v.co.copy() for v in o.data.vertices], key, i, f))
    return name


def gust_env(t):
    """一阵风的包络：0 -> 1 -> 0，首尾速度也是 0（sin 的平方）。
    所以第一帧和最后一帧都**正好是静止**，接回底板没有跳变。"""
    u = min(max(t / GUST_T, 0.0), 1.0)
    return math.sin(math.pi * u) ** 2


def _tree_register():
    TREE.clear()
    for nm, amp, ph in TREE_PARTS:
        o = bpy.data.objects.get(nm)
        if o is not None:
            TREE[nm] = (o.matrix_world.copy(), amp, ph)


def wind_pose(t):
    """把帘子和树摆到这一阵风的第 t 秒。t=0 / t=GUST_T 是静止。"""
    e = gust_env(t)
    for o, rest, key, i, f in CLOTH:
        P = WIND[key]
        inv = Matrix.Rotation(-o.rotation_euler.z, 3, "Z")
        ztop = max(r.z for r in rest)
        zbot = min(r.z for r in rest)
        wf = 0.55 + 0.45 * f                         # 越靠窗中间那头被吹得越多
        for v, r in zip(o.data.vertices, rest):
            s = (ztop - r.z) / (ztop - zbot)         # 0 = 杆子上，1 = 底边
            ph = 2.0 * math.pi * (P["f"] * t - P["k"] * s) + 0.20 * i
            dy = -e * wf * P["A"] * s ** 1.7 * (0.70 + 0.30 * math.sin(ph))
            dy -= e * P["rip"] * s * math.sin(2.0 * math.pi * 2.4 * t - 5.0 * s + i)
            dx = (e * wf * P["B"] * s ** 2 * (0.4 + 0.6 * math.sin(0.7 * ph + 1.1))
                  * WIND_X)
            d = inv @ Vector((dx, dy, 0.0))          # 世界位移 -> 这条布的局部
            v.co = (r.x + d.x, r.y + d.y, r.z)
        o.data.update()
    piv = Vector((2.2, HD + 7.0, 0.0))               # 树根（outside() 里的树干）
    for nm, (m0, amp, ph) in TREE.items():
        a = math.radians(amp) * e * math.sin(2.0 * math.pi * 0.55 * t + ph)
        b = math.radians(amp * 0.6) * e * math.sin(2.0 * math.pi * 0.37 * t
                                                   + ph + 0.9)
        R = (Matrix.Translation(piv) @ Matrix.Rotation(a, 4, "Y")
             @ Matrix.Rotation(b, 4, "X") @ Matrix.Translation(-piv))
        bpy.data.objects[nm].matrix_world = R @ m0
    bpy.context.view_layer.update()


def _gust_points():
    """一阵风里布能到的所有地方 + 整扇窗，世界坐标。"""
    pts = []
    for k in range(0, 33):
        wind_pose(GUST_T * k / 32.0)
        for o, _rest, _key, _i, _f in CLOTH:
            mw = o.matrix_world
            pts.extend(mw @ v.co for v in o.data.vertices)
    wind_pose(0.0)
    pts.extend(_corners([o.name for o in bpy.data.objects
                         if o.type == "MESH" and o.name.startswith("wn_")]))
    return pts


def export_anim(cam, w, h):
    """把动态图层要的坐标写进 `art/render/home/_anim.json`（成品尺寸的像素）：
    烟感灯那一点、风那一块的矩形、帧数和时长。"""
    import json
    kx, ky = PANO_W / float(w), PANO_H / float(h)
    led = bpy.data.objects.get("cl_smoke_led")
    lx, ly, _d = project_px_pano(led.matrix_world.translation, cam=cam)
    r = rect_px_pano(_gust_points(), cam=cam)
    x0 = max(0, int(r["x"] * kx) - GUST_MARGIN)
    y0 = max(0, int(r["y"] * ky) - GUST_MARGIN)
    x1 = min(PANO_W, int(math.ceil(r["right"] * kx)) + GUST_MARGIN)
    y1 = min(PANO_H, int(math.ceil(r["bot"] * ky)) + GUST_MARGIN)
    out = {"pano": [PANO_W, PANO_H],
           "led": [round(lx * kx, 1), round(ly * ky, 1)],
           "gust": {"rect": [x0, y0, x1 - x0, y1 - y0], "frames": GUST_N,
                    "dur": GUST_T, "margin": GUST_MARGIN}}
    path = os.path.join(_lib.RENDER, "home", "_anim.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[home] 烟感灯 (%.1f, %.1f)   风那一块 x=%d y=%d w=%d h=%d   %d 帧 / %.1f 秒"
          % (out["led"][0], out["led"][1], x0, y0, x1 - x0, y1 - y0,
             GUST_N, GUST_T))
    return out


def _lamps_off():
    for n in LAMP_LIGHTS:
        o = bpy.data.objects.get(n)
        if o is not None and o.type == "LIGHT":
            o.data.energy = 0.0
    for n in LAMP_EMIT:
        m = bpy.data.materials.get(n)
        b = bsdf_of(m) if m else None
        if b is not None and "Emission Strength" in b.inputs:
            b.inputs["Emission Strength"].default_value = 0.0


# ================================================================ 组装
def build():
    """搭整间屋。返回 (几何 collection, 灯 collection)。"""
    reset()
    CLOTH.clear()
    M = mats()
    g = group("home")
    gl = group("home_lights")

    shell(g, M)
    dado(g, M)
    door(g, M)
    basin(g, gl, M)
    trunk(g, M)
    bed(g, M)
    wardrobe(g, M)
    counter(g, M)
    drawers(g, M)
    desk(g, gl, M)
    window(g, gl, M)
    outside(g, gl, M)
    ceiling(g, gl, M)
    clutter(g, M)

    # 环境：夜空。**不用 world_hdri** —— 那八张夜景 HDRI 里都带街景和路灯，
    # 而这间屋的窗外已经自己建了一栋楼 + 一棵树 + 一盏路灯（outside()），
    # 再叠一张 HDRI 就是两套街景穿模。这里只要一片干净的深蓝夜空。
    world(color=(0.020, 0.030, 0.052), strength=1.0)
    _tree_register()
    return g, gl


def main(preview=False, save=False, variant="base"):
    """variant：base = 底板；nolamp = 屋里两盏灯全关（灯光呼吸用）。"""
    w, h = ((PANO_W // PREVIEW_DIV, PANO_H // PREVIEW_DIV) if preview
            else (PANO_W, PANO_H))
    build()
    if variant == "nolamp":
        _lamps_off()
    sc = setup((w, h), samples=(PREVIEW_SAMPLES if preview else SAMPLES),
               engine="CYCLES", exposure=EXPOSURE)
    # 白墙靠互相反弹才有柔和的填充光（跟 build_f5 同一个理由），别压反弹次数
    sc.cycles.max_bounces = 6
    # **种子钉死**：底板、关灯版、风那一批帧必须是同一套噪声，
    # 静止那一帧才能跟底板对得上（接缝那圈羽化才看不出来）
    sc.cycles.seed = 0
    cam = cam_pano(loc=(0.0, 0.0, EYE), hfov=HFOV, vfov=VFOV, res=(w, h),
                   heading=HEADING)
    bpy.context.view_layer.update()
    print("[home] %.2f x %.2f x %.2f m   眼高 %.2f   朝向 %+.1f°   %dx%d"
          % (W, D, H, EYE, HEADING, w, h))
    # **热点在渲染之前导** —— 渲一趟要几分钟，坐标错了不该等到渲完才知道。
    export_hotspots(cam, w, h)
    export_anim(cam, w, h)
    if save:
        save_blend("home/room")
    tag = "" if variant == "base" else "_" + variant
    return render(("home_preview/room" if preview else "home/room") + tag)


def main_gust(preview=False, dry=False, only=None, peak=False):
    """一阵风：只渲窗户 + 窗帘那一块（border render + crop），GUST_N 帧。

    `dry`  只算矩形和帧数、一帧不渲 —— 矩形错了就是几十分钟白渲，**先 dry 一次**
    `only` 只渲点名的那几帧（补渲 / 试拍）
    `peak` 整幅低清各渲一张「静止」和「最猛那一帧」，拿去相减，
           看变了的地方是不是全落在矩形里（布挡住的路灯光会不会拖到矩形外面）
    """
    lo = preview or peak
    w, h = ((PANO_W // PREVIEW_DIV, PANO_H // PREVIEW_DIV) if lo
            else (PANO_W, PANO_H))
    build()
    sc = setup((w, h), samples=(PREVIEW_SAMPLES if lo else SAMPLES),
               engine="CYCLES", exposure=EXPOSURE)
    sc.cycles.max_bounces = 6
    sc.cycles.seed = 0                   # 同 main()：跟底板同一套噪声
    cam = cam_pano(loc=(0.0, 0.0, EYE), hfov=HFOV, vfov=VFOV, res=(w, h),
                   heading=HEADING)
    bpy.context.view_layer.update()
    a = export_anim(cam, w, h)
    if dry:
        return a
    if peak:
        wind_pose(0.0)
        render("home_preview/gust_rest")
        wind_pose(GUST_T * 0.5)
        render("home_preview/gust_peak")
        wind_pose(0.0)
        return a
    x, y, rw, rh = a["gust"]["rect"]
    sc.render.use_border = True
    sc.render.use_crop_to_border = True
    sc.render.border_min_x = x / float(PANO_W)
    sc.render.border_max_x = (x + rw) / float(PANO_W)
    sc.render.border_min_y = 1.0 - (y + rh) / float(PANO_H)
    sc.render.border_max_y = 1.0 - y / float(PANO_H)
    sub = "home_gust_preview" if preview else "home_gust"
    for i in range(GUST_N):
        if only and i not in only:
            continue
        wind_pose(GUST_T * i / float(GUST_N - 1))
        render("%s/f%03d" % (sub, i))
    wind_pose(0.0)
    return a


print("[build_home] 已载入。main() / main(preview=True)")
