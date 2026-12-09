# -*- coding: utf-8 -*-
"""
build_gate.py —— **牛来公司门口**（主菜单的背景图，2880x1800 单张）

    python art/script/gen_gate_sign.py                                  # 先出招牌贴图
    D:/blender.exe -b --python art/script/headless.py -- gate preview   # 1/4 尺寸试拍
    D:/blender.exe -b --python art/script/headless.py -- gate
    python art/script/post_gate.py                                      # 拷进 2d/gate/

产出 `art/render/gate/gate.png`，后期拷成 `2d/gate/gate.png`。
Godot 那边是 `gate.tscn`（**游戏的主菜单**；启动页 boot.tscn 读完就进它）。

## 这张图跟别的场景图不是一回事：它是**一张单帧透视照**，不是全景

2F/4F/5F/梦境/home 那批是 2880x960 等距柱状全景，玩家在里面转头。
这一张不转头 —— 它是菜单的底图，只在原地走一个很轻的 8 字飘移
（用户令 2026-09-08：「主页面的摄像头会有 8 字移动效果，标题不要跟着动，
只动背景」）。所以用普通透视相机，构图是**定死的一张照片**。

## 尺寸比视口大一圈，那一圈是留给飘移的

视口基准 2560x1600（16:10）。这里渲 **2880x1800**，同比例放大 1.125，
四周各多出 160/100 像素。Godot 那边 `gate.gd` 会把它按"铺满"缩放再叠飘移，
多出来的那一圈保证任何宽高比、任何飘移相位下都露不出边。
（`stretch/aspect="expand"` 下 21:9 的视口会撑到 3413 宽，靠的是那一步
cover 缩放，不是靠这张图本身够宽 —— 图只要保证**相对**有余量。）

## 构图：门在右边，左边留给菜单

标题淡入之后平移到**左上角**，底下跟着开始游戏 / 设置 / 退出三行
（用户令）。所以画面左侧三分之一必须是**安静、暗、没有细节**的地方，
不然字压在上面读不出来。

    左三分之一   空广场 + 一盏路灯打下来的橙光斜切 + 系缆桩 / 旗杆 / 岗亭
    正中偏右     雨篷 + 玻璃门厅（画面唯一的亮区，视线落点）
    右三分之一   楼梯塔（竖着的那条，五格灯）+ 货运卷帘门 + 三道立面泛光
    上部         招牌灯箱 + **六层立面**（每层做法不同）+ 屋面机房和水箱

## 六层：看一眼就该数得出来（用户令 2026-09-08「大楼有6层」）

楼层不是靠"数五条一样的窗带"读出来的，那样太费劲、也不好看。这张图里
有**三处**在同时说这件事，任缺一处都还剩两处：

    楼梯塔那条竖缝   每层休息平台亮一格，五格摞着，直接数
    五种立面做法     办公 / 制作 / 车间 / 宿舍 / 顶层退台，长得都不一样
    屋面那一堆       机房 + 水箱 + 排风筒 + 桅杆，楼顶有东西才像"到顶了"

相机因此**不对着门轴**：`look_at` 往左偏 5.5 米，门就落到画面右侧。
（不用 `shift_x` 是因为那会同时改透视中心，楼体的竖线会往一边倒。）

画面左边缘会**越过楼体左端**露出楼外 —— 那儿不是留白，是 `neighbour()`
摆的一栋更远的楼（暗、只亮几格窗）。纯黑的洞和"远处还有别的楼"看着完全
不一样：前者读作图没渲完，后者读作这是个夜里的园区。

## 三光对撞（memory/art-style-night-campus 的硬约束）

    冷白 LED    雨篷底下那四条 + 门厅里亮着的三条 + 三道立面泛光 —— 主光
    应急绿      门厅深处那块出口牌 + **楼梯塔底下那扇消防门头上那块**
    路灯橙      左前方那盏 6 米路灯 + 右边一盏更远更暗的 + 岗亭里那管灯

三样必须同时在场。夜景 HDRI 只给很弱的一点天光和远处城市，**不当主光**。

## 招牌上的字是烤进图里的，这不违反 Label 那条规矩

memory/ui-text-label-i18n 管的是**界面文字**（菜单、提示、HUD）。
门头招牌是世界里的**实物**，跟 build_beginning_floor 里那条「计算机学会」
横幅同一类。招牌本身写的是中英双语（牛来科技 / NIULAI TECHNOLOGY），
两种语言下看到的是同一块真实存在的牌子，不用换图。

**公司全名：牛来科技有限公司**（用户令 2026-09-08）。门头挂简称，
全称印在门边那块铭牌上（`gen_gate_sign.sign_door`）。
贴图由 `gen_gate_sign.py` 出，**必须贴在 plane() 上不能贴 box()**
（_lib.mat_picture 文件头：box 的默认 UV 是十字展开，只会显示原图 1/16）。


## ## 让它动起来（用户令 2026-09-08「将首页的背景 3d 渲染为动态 并且时不时
## 有一辆车经过 + 窗户时不时会开关」；追问确认：窗户 = **窗里的灯亮灭**）

## ### 做法：一张静图底板 + 几块小图层，**不是整屏序列**

## 这张图一帧 2 分 23 秒（2880x1800 / 128 采样 / Cycles）。整屏循环序列
## 哪怕只有 3 秒也是 72 帧 = 三个小时 + 几百 MB，主菜单担不起。
## 所以只渲**变了的那一小块**，四个产物：

##     gate.png         底板（原来就有的那张）
##     gate_win.png     同一个场景，只把 ANIM_WIN 那几格窗的灯反过来
##     gate_sign.png    同一个场景，只把招牌灯箱关掉
##     gate_car/<lane>/ 车那条带子的逐帧 + 一张没车的 base.png

## 后期 `post_gate_anim.py` 拿它们跟底板**逐像素相减**，变了的地方切出来存成
## 带 alpha 的小图 + 一个 parts.json；Godot 那边 `code/gate_anim.gd` 叠上去。
## **相减这一步是关键**：它把"灯亮起来顺带照亮的窗台窗楣和旁边那点墙"自动圈
## 进去，用不着一个个量矩形；alpha 按差值软过渡，边上不会有硬缝。

## 渲的顺序（三张整图 + 两条车道）：

##     D:/blender.exe -b --python art/script/headless.py -- gate
##     D:/blender.exe -b --python art/script/headless.py -- gate win
##     D:/blender.exe -b --python art/script/headless.py -- gate sign
##     D:/blender.exe -b --python art/script/headless.py -- gatecar near
##     D:/blender.exe -b --python art/script/headless.py -- gatecar far
##     python art/script/post_gate.py
##     python art/script/post_gate_anim.py
"""

import importlib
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


# ================================================================ 尺寸
OUT_W, OUT_H = 2880, 1800          # 视口 2560x1600 的 1.125 倍，见文件头
PREVIEW_DIV = 4
SAMPLES = 128
PREVIEW_SAMPLES = 24

## 曝光。**-1.15 是量出来的，不是看出来的。**
##
## 0.0 那版渲完拿 PIL 量了一遍各区域的均值（720x450 预览，0..255）：
##
##     天空 47.7   广场 56.8   左三分之一 43.4   全图均值 45.6
##
## 三个数挤在 43~57 —— 也就是整张图是一块**平的中灰**，只有招牌和门口
## 两处冒到 180+。夜景不该长这样：夜景的地板要低，亮的地方才有意义。
## 而且广场比天还亮，物理上就说不通。
##
## 压 1.15 档之后地板落到 20 上下，招牌和门厅仍在 150+，
## 左边那块给菜单压字的暗区也真的暗下来了。
## **别再往下压**：AgX 的趾部很陡，再低楼体的挂板分缝就全糊没了。
EXPOSURE = -1.15

## 门厅地坪比广场高三级台阶。**这个高差不是装饰** —— 门厅地面高一点，
## 从广场看过去玻璃里那片亮才会整个露出来，压平了会被台阶前沿切掉半截。
LOBBY_Z = 0.45
STEP_N = 3
STEP_Y0, STEP_Y1 = -3.90, -2.90    # 台阶占的进深

## 门厅玻璃幕墙的范围（x 半宽 / z 上下沿）
GLASS_HX = 7.2
GLASS_Z1 = 4.10

## 雨篷
CANOPY_Z = 4.25
CANOPY_T = 0.18                    # 半厚
CANOPY_Y = -3.40                   # 挑出到这里
CANOPY_HX = 8.2

## 招牌灯箱。贴图 896x288 = 3.111:1，**这两个半尺寸必须照着它给**，
## 比例对不上字就会被拉扁 —— 那是最容易漏掉的一处。
SIGN_HW = 2.50
SIGN_HH = SIGN_HW * 288.0 / 896.0  # = 0.804
## 招牌中心标高。**卡在雨篷顶和 2F 楼板之间那一段实墙上** ——
## 上沿 6.40 离楼板线 6.80 还有 40 厘米，下沿 4.80 离雨篷顶 4.43
## 也有 37 厘米。这两个数是六层版重排层高之后重新量的，
## 改 FLOOR_1F 或者雨篷高度都要回来对一遍。
SIGN_Z = 5.60

## ## 楼体：**六层**（用户令 2026-09-08「大楼有6层」）
##
## 每层是什么，游戏里是定死的 —— 电梯面板那几个键（i18n `EL_N_*`）：
##
##     1F 活动室      门厅这一层，通高玻璃
##     2F 员工办公区  条形窗
##     3F 制作部      条形窗 + 窗台上挂着的空调外机
##     4F 总装车间    层高最大、夹丝玻璃 + 一排排风百叶
##     5F 员工宿舍    一间一窗（**不是**条形窗）+ 外机 + 晾衣杆
##     6F 高层工作室  退进去 1.3 米，前面留一条露台
##
## **五层做成五条一模一样的窗带是最省事、也是最糟的做法**：那样"六层"
## 只能靠数窗带数出来。车间和宿舍在夜里本来就长得不一样 —— 车间是一整片
## 磨砂的灰白，宿舍是一格一格的暖黄加一排空调外机。做出这个区别，
## 看一眼就知道这栋楼有几层、而且每层干的事不一样。
FLOOR_1F = 6.80                    # 1F 特别高：门厅通高 + 上头挂招牌那一段
FLOORS = [
    # (层名, 层高, 立面做法, 这层是什么)
    ("2F", 3.10, "ribbon", "员工办公区"),
    ("3F", 3.10, "ribbon", "制作部"),
    ("4F", 3.70, "hall",   "总装车间"),
    ("5F", 2.95, "dorm",   "员工宿舍"),
    ("6F", 3.40, "exec",   "高层工作室"),
]
## 楼顶标高（女儿墙底）。**累加出来、不写死** —— 改一层的层高，
## 上面所有楼层连同女儿墙、屋面机房一起跟着走，不用手算第二遍。
BLD_Z = FLOOR_1F + sum(f[1] for f in FLOORS)        # = 23.05
PARAPET_H = 0.95                   # 女儿墙：屋面上一人高以下的东西全挡住

## 开间。**0 号开间的中心就是大门轴**，招牌 / 门 / 竖挺因此天然对齐。
BAY = 3.00
BAYS = [BAY * k for k in range(-7, 10)]             # -21 .. +27

## 楼体两端。**不对称**：平面图上这栋楼 66.8 米宽（`2d/f6/rooms.json`），
## 门开在偏左的位置。左端那个转角**看得见**（它左边就是留给菜单的暗区），
## 右端一直伸到画外 —— 右边要是也露出转角，这就成了"一个小房子"。
BLD_XL = -22.60
BLD_XR = 28.60

## 立面从里到外**四层**，2F 以上每层都照这个剖面：
##
##     y 0.25..0.70   楼体实墙（看不见，只给楼一个厚度）
##     y 0.20..0.24   玻璃 / 亮着的房间 —— **凹进去 20 厘米**
##     y 0.00..0.22   窗间墙 spandrel（只糊在不是窗的那几段 z 上）
##     y -0.09..0.02  竖挺、窗楣、窗台，掠在窗带前面
##
## 凹进去那 20 厘米是这张图上最要紧的一处几何：夜里从下往上看，
## 每个窗洞的上沿会压出一道实打实的暗边，楼立刻有了层次。
## 第一版把窗做成贴在墙前面 8 厘米的板，渲出来是"灰楼上钉了十块白板"，
## 整体读作停车楼。凸出来的板不管调多暗都做不到这一点。
WIN_Y = 0.20
SPAND_Y = 0.22

## 相机。**这一版为了六层楼退到 36 米**（用户令「大楼有6层」）。
##
## 上一版站在 26 米，那时候楼只有三条窗带、14 米高，26 米刚好把楼顶连同
## 一段夜空一起框进来。楼长到 23 米（加上屋面机房 27 米）之后，同一个机位
## 只能看到一半，必须往后退：
##
##     竖向覆盖 ≈ 0.86 x 距离     （26mm 镜头 / 36mm 画幅 / 16:10）
##     要框进 27 米高的楼 + 一点天 ≈ 31 米  ->  距离 36 米
##
## 退到 36 米之后**横向覆盖 50 米**，比原来宽了 12 米 —— 楼也得跟着变宽
## （`BLD_XR` 一直伸到画外），否则右边会露出楼的另一个转角，
## 门就不再是"一栋楼的入口"，而是"一个小房子"。
##
## 仰角 13 度：竖线会往里收一点。**这是要的** —— 从楼底下抬头看，楼本来
## 就是这个样子，而且收一点让顶楼显得更远、楼更高。再仰下去（>18 度）
## 楼会明显往后倒，读作"拿广角怼着拍的"。
##
## `look_at` 往 -X 偏 9.4 米：门因此落在画面右侧偏中（见文件头构图那段）。
CAM_LOC = (4.00, -36.00, 2.80)
CAM_AIM = (-5.40, 1.50, 11.75)
CAM_FOCAL = 26.0

SIGN_DIR = os.path.join(RENDER, "gate")


# ================================================================ 材质
def mats():
    M = mats_all()
    # ---- 广场铺装。**不用 M["floor"]（自流平）** —— 那是室内地坪，
    # 拿到室外会像一块打磨过的水泥板，没有分格缝，一眼假。
    M["paving"] = pbr("mat_gate_paving", "hexagonal_concrete_paving",
                      scale=0.45, rough_mul=0.92,
                      fallback=(0.105, 0.108, 0.114), value=0.42)
    # ---- 沥青车道（画面最外侧那条）
    M["asphalt"] = pbr("mat_gate_asphalt", "asphalt_02", scale=0.40,
                       rough_mul=1.0, fallback=(0.045, 0.046, 0.050),
                       value=0.38)
    # ---- 楼体外墙：预制混凝土挂板。比室内那版暗一档 ——
    # 夜里外墙只有天光和路灯的余光，跟室内被 LED 直照的墙不是一个亮度。
    # `pbr()` 的 scale 是**每米重复几次**（_kit.pbr 用 Object 坐标 + BOX 投影）。
    # 第一版写 0.10 = 十米一张图，整面墙成了几块巨型斑纹，像岩壁不像挂板；
    # 而且这张贴图本身偏暖，不 tint 的话是一面褐色的墙。
    # 0.55（约两米一块板）+ 冷灰 tint 才读得出"预制混凝土挂板"。
    M["facade"] = pbr("mat_gate_facade", "preconcrete_wall_001", scale=0.55,
                      rough_mul=0.90, fallback=(0.150, 0.154, 0.162),
                      tint=(0.40, 0.41, 0.44), value=0.50)
    # ---- 招牌灯箱。emit 给到 3.0：它是画面上部唯一的自发光，
    # 亮度要压得住路灯橙又不能糊掉点阵（试过 8.0，字全烧成一片青）。
    M["sign_main"] = mat_picture("mat_gate_sign_main",
                                 os.path.join(SIGN_DIR, "sign_main.png"),
                                 rough=0.40, value=1.0, emit=3.0)
    # ---- 门边小铭牌 / 立牌：**不自发光**，靠雨篷的 LED 照着。
    # 给了自发光的话夜里会飘成两块小灯箱，读作"这也是招牌"，喧宾夺主。
    M["sign_door"] = mat_picture("mat_gate_sign_door",
                                 os.path.join(SIGN_DIR, "sign_door.png"),
                                 rough=0.35, value=0.90, emit=0.0)
    M["sign_notice"] = mat_picture("mat_gate_sign_notice",
                                   os.path.join(SIGN_DIR, "sign_notice.png"),
                                   rough=0.45, value=0.85, emit=0.0)
    # ---- 上面几层那些**没亮灯**的窗。近黑、带一点天空反射。
    M["win_dark"] = mat("mat_gate_win_dark", (0.012, 0.016, 0.022),
                        rough=0.06, spec=0.62, metal=0.0)
    # ---- 亮着灯的那几格窗：淡冷白自发光
    # **strength 一路压到 0.35**。1.6 -> 0.85 -> 0.35 试了三档：
    # 前两档在夜景里都是几块纯白的板，楼上比门口还抢眼 ——
    # 门口才该是全图最亮的地方。0.35 刚好读作"这间屋亮着灯"而不是一块灯板。
    M["win_lit"] = mat_emit("mat_gate_win_lit", (0.70, 0.78, 0.92),
                            strength=0.35)
    # 有人把台灯开着的那几格：偏暖。**冷暖各有几格**楼才像有人住过 ——
    # 全是同一个色温读作"整栋楼归一个开关管"。
    M["win_warm"] = mat_emit("mat_gate_win_warm", (0.95, 0.78, 0.55),
                             strength=0.32)
    # 远处那栋楼的亮窗还要更暗（隔着几十米 + 大气）
    M["win_far"] = mat_emit("mat_gate_win_far", (0.66, 0.72, 0.88),
                            strength=0.18)
    # ---- 4F 车间那种夹丝玻璃。**不透明** —— 车间里头不该看得见，
    # 但夜里它也不是黑的：从外面看是一块比周围墙亮一点的灰白板。
    # 第一版是纯漫反射（base 0.088）—— 预览里整条 4F 是**黑的**：
    # 上面几层根本没有光照得到，不发光的东西在这儿就等于不存在。
    # 给一档极弱的自发光（0.06），读作"车间里留着一盏安全照明，
    # 隔着磨砂玻璃透出来的一层灰白"，而不是一块灯板。
    M["glass_wire"] = mat_emit("mat_gate_wire", (0.52, 0.57, 0.60),
                               strength=0.06, base=(0.088, 0.098, 0.104))
    # 6F 那片通高玻璃。**比夹丝还弱一半**（0.03）：顶层退在阴影里，
    # 全黑的话那一段读作"楼顶挖了个洞"，而不是"玻璃后面是暗的"。
    M["win_void"] = mat_emit("mat_gate_win_void", (0.36, 0.42, 0.48),
                             strength=0.03, base=(0.014, 0.017, 0.021))
    # ---- 车间夜里留的那两盏工作灯：**比办公灯更冷更闷**（隔着夹丝玻璃）
    M["win_hall"] = mat_emit("mat_gate_win_hall", (0.62, 0.70, 0.76),
                             strength=0.26)
    # ---- 楼梯间那条竖缝里的常明灯。**最暗的一档**（0.20）：
    # 它一共要亮五格，每格都跟办公室一样亮的话，这条缝会变成整栋楼最亮的东西。
    M["win_stair"] = mat_emit("mat_gate_win_stair", (0.74, 0.80, 0.88),
                              strength=0.20)
    # ---- 窗户里面那间屋子的墙 / 顶 / 地。**不自发光** —— 屋里那盏顶灯
    # 是一盏真的面光，墙是被照亮的，不是自己发光的。三个色分开给：
    # 天花最浅（灯就贴在上面）、墙中间、地板最深，一格窗里因此有层次，
    # 而不是一块均匀的亮斑。
    M["room_ceil"] = mat("mat_gate_room_ceil", (0.62, 0.60, 0.57), rough=0.90)
    M["room_wall"] = mat("mat_gate_room_wall", (0.40, 0.39, 0.37), rough=0.92)
    M["room_floor"] = mat("mat_gate_room_floor", (0.16, 0.15, 0.14),
                          rough=0.55, spec=0.55)
    # 屋里那件家具的剪影：比墙暗得多，逆着灯看是一块黑影
    M["room_prop"] = mat("mat_gate_room_prop", (0.075, 0.072, 0.068),
                         rough=0.75)
    # 还亮着的那台显示器 —— **一格窗里最小的一点冷光**，
    # 有它这间屋才像"人刚走开一会儿"，而不是"灯忘了关"
    M["room_screen"] = mat_emit("mat_gate_room_screen", (0.55, 0.72, 0.95),
                                strength=2.2)
    # 窗帘 / 卷帘：厚一点的米白，**挡光**（所以它自己在窗台上投一道影）
    M["room_blind"] = mat("mat_gate_room_blind", (0.52, 0.49, 0.44),
                          rough=0.95)
    # ---- 晾在宿舍窗外的衣服。**不自发光**，靠远处的天光照着，
    # 在暗墙上是几块偏冷的浅斑。
    M["cloth"] = mat("mat_gate_cloth", (0.285, 0.300, 0.315), rough=0.92)
    # ---- 航空障碍灯（屋顶桅杆顶上那一点红）。夜里必须开着，是法规。
    M["beacon"] = mat_emit("mat_gate_beacon", (1.00, 0.10, 0.06), strength=9.0)
    # ---- 地面上的积水。粗糙度压到 0.05 = 镜面，门厅那片亮才照得进去。
    M["puddle"] = mat("mat_gate_puddle", (0.016, 0.018, 0.021), rough=0.05,
                      spec=0.9)
    # ---- 车道上的划线漆：**旧的**。纯白的线在夜景里会跳成一条亮带。
    M["paint"] = mat("mat_gate_paint", (0.255, 0.255, 0.240), rough=0.85)
    # ---- 岗亭里那盏灯管的暖白
    M["booth"] = mat_emit("mat_gate_booth", (1.00, 0.86, 0.66), strength=1.6)
    M["sky_glow"] = mat_emit("mat_gate_skyglow", (0.10, 0.14, 0.24),
                             strength=0.6)
    # ---- 招牌**灭掉**的那一版（gate_sign.png 用）。同一张贴图、emit=0、
    # 再压暗一档：熄了的灯箱不是一块黑板，那层膜和上面的字还在，只是不发光。
    M["sign_off"] = mat_picture("mat_gate_sign_off",
                                os.path.join(SIGN_DIR, "sign_main.png"),
                                rough=0.40, value=0.30, emit=0.0)
    # ---- 那辆开过去的车。夜里 13 米外看到的是**剪影 + 四盏灯**，
    # 车漆压得比楼还暗，只靠边缘那一线高光和玻璃的反射把体量读出来。
    # 车漆调了三次：0.045（一块黑板）-> 0.085（还是黑板）-> 0.130。
    # 夜里的车漆**不是全黑的**，它得接得住路灯那点橙光，
    # 车顶和机盖上那一条高光才是"这是个有体积的东西"的全部证据。
    # metal 也一路压下来：金属度高了漫反射就没了，光一挪整辆车又黑回去。
    M["car_body"] = mat("mat_gate_car_body", (0.130, 0.136, 0.152),
                        rough=0.30, spec=0.95, metal=0.20)
    # **玻璃要比车漆浅**：夜里从外面看，车窗反的是天光，比车身亮 ——
    # 这是把座舱从车身里分出来的唯一线索。压得比车漆还黑的话
    # （第一版 0.009），整辆车糊成一坨，读作一辆平板货车。
    M["car_glass"] = mat("mat_gate_car_glass", (0.030, 0.036, 0.048),
                         rough=0.03, spec=0.98)
    M["car_tyre"] = mat("mat_gate_car_tyre", (0.018, 0.018, 0.020), rough=0.95)
    M["car_trim"] = mat("mat_gate_car_trim", (0.105, 0.112, 0.120),
                        rough=0.32, metal=0.80)
    # 车灯的自发光**要比楼上那些窗高两个数量级**：它离镜头只有 13 米，
    # 又是直射光源，压低了就成了两块灰斑。
    # 16.0 试拍出来是两张纯白的卡（AgX 直接烧平）。9.0 + 灯本身做窄一点 +
    # 合成器那道 Glare 的光晕，才读作"两盏灯"而不是"两块白牌子"。
    M["car_head"] = mat_emit("mat_gate_car_head", (0.94, 0.96, 1.00),
                             strength=9.0)
    M["car_tail"] = mat_emit("mat_gate_car_tail", (1.00, 0.09, 0.05),
                             strength=7.0)
    return M


# ================================================================ 广场
def plaza(g, M):
    """脚下那片地。三段：铺装广场 -> 路缘 -> 沥青车道。

    **必须铺得比相机看得到的还远**（y 一直拉到 -60）。少铺一截的话
    地平线那儿会露出世界背景的 HDRI，夜里就是一条突兀的亮边。

    ## 车道往前挪了 12 米（2026-09-08 六层版）

    相机退到 36 米之后，画面下边缘落在楼前 20.6 米处 —— 原来摆在 -29 / -34
    的路缘和车道**整个掉到画外**，画面底下只剩一大片空铺装。现在路缘摆在
    -17.5：那条深色的沥青带正好压在画面最下面一条，给广场收了个边，
    "这是马路边的一栋楼"也读得出来了。
    """
    plane("plaza", (40.0, 9.0), loc=(2.0, -8.5, 0.0), material=M["paving"],
          collection=g)
    box("kerb", (40.0, 0.14, 0.07), loc=(2.0, -17.5, 0.07),
        material=M["concrete2"], collection=g)
    plane("road", (46.0, 5.5), loc=(2.0, -23.0, 0.005), material=M["asphalt"],
          collection=g)
    plane("far", (70.0, 18.0), loc=(0.0, -46.0, 0.0), material=M["asphalt"],
          collection=g)
    # 车道中心那条虚线。**夜景里最容易漏掉的一处** —— 一条断续的旧白线
    # 就能把"沥青路"和"没渲完的黑地"分开。
    for i in range(9):
        plane("lane%d" % i, (1.10, 0.07), loc=(-26.0 + i * 6.5, -23.0, 0.012),
              material=M["paint"], collection=g)
    # 两口井盖 + 一道雨水篦子：地不是一块干净的板
    for i, (x, y) in enumerate(((-6.5, -12.4), (9.5, -14.6))):
        cyl("manhole%d" % i, r=0.36, h=0.03, loc=(x, y, 0.012),
            material=M["alu_dark"], collection=g, verts=20)
    for i in range(7):
        plane("grate%d" % i, (0.17, 0.028),
              loc=(11.6 + i * 0.40, -17.15, 0.014), material=M["steel"],
              collection=g)


def steps(g, M):
    """入口三级台阶 + 门厅前的平台。"""
    rise = LOBBY_Z / STEP_N
    depth = (STEP_Y1 - STEP_Y0) / STEP_N
    for i in range(STEP_N):
        z0 = i * rise
        y0 = STEP_Y0 + i * depth
        box("step%d" % i, (9.6, (STEP_Y1 - y0) / 2.0, (z0 + rise) / 2.0),
            loc=(0.0, (y0 + STEP_Y1) / 2.0, (z0 + rise) / 2.0),
            material=M["concrete2"], collection=g)
    # 平台（台阶顶到玻璃幕墙）
    box("apron", (9.6, abs(STEP_Y1) / 2.0, LOBBY_Z / 2.0),
        loc=(0.0, STEP_Y1 / 2.0, LOBBY_Z / 2.0), material=M["concrete2"],
        collection=g)
    # 台阶两侧的实体栏板 —— 没有的话台阶像一块飘着的板
    for sx in (-1, 1):
        box("cheek%d" % sx, (0.22, (STEP_Y1 - STEP_Y0) / 2.0, 0.34),
            loc=(sx * 9.4, (STEP_Y0 + STEP_Y1) / 2.0, 0.34),
            material=M["concrete2"], collection=g)


def bollards(g, M, n=9):
    """广场上那排系缆桩。**画面左侧靠它撑着** —— 那一片是留给菜单的暗区，
    全空的话读作"图没渲完"，给几根竖线就成立了。顶上那圈反光带是关键：
    路灯一照就有一串小亮点，读得出是金属桩不是水泥墩。

    六层版画面宽了 12 米，这排桩跟着从 7 根加到 9 根；同时从 -6.4 挪到
    -8.0 —— 原来那个位置在新构图里正顶在台阶脸上。
    """
    for i in range(n):
        x = -16.0 + i * 2.75
        cyl("boll%d" % i, r=0.085, h=0.95, loc=(x, -8.0, 0.475),
            material=M["alu_dark"], collection=g, verts=14)
        cyl("bollring%d" % i, r=0.092, h=0.05, loc=(x, -8.0, 0.80),
            material=M["white"], collection=g, verts=14)


# ================================================================ 楼
def _slab(g, name, x0, x1, y0, y1, z0, z1, m, bevel=0.0):
    """按**两个角点**建一块板（`box()` 收的是中心 + 半尺寸）。

    这个立面上有一百多块板。每块都手写"中心 = (x0+x1)/2、半宽 = (x1-x0)/2"
    是错误的温床：算错一处就是一条穿模的缝或者一块错位的墙，
    而夜景里那地方本来就黑，成图上根本看不出来。统一在这儿转一次。
    """
    if x1 - x0 <= 0.0 or z1 - z0 <= 0.0:
        return None
    return box(name, ((x1 - x0) / 2.0, (y1 - y0) / 2.0, (z1 - z0) / 2.0),
               loc=((x0 + x1) / 2.0, (y0 + y1) / 2.0, (z0 + z1) / 2.0),
               material=m, collection=g, bevel=bevel)


def floor_levels():
    """[(层名, 楼板标高, 层高, 做法, 说明)]，标高从 `FLOOR_1F` 往上累加。"""
    out, z = [], FLOOR_1F
    for name, h, kind, why in FLOORS:
        out.append((name, z, h, kind, why))
        z += h
    return out


def _spandrel(g, M, tag, z0, z1):
    """窗间墙：把**不是窗**的那一段 z 用实墙糊满。"""
    _slab(g, "spand_" + tag, BLD_XL, BLD_XR, 0.0, SPAND_Y, z0, z1, M["facade"])


def _reveal(g, M, tag, zw0, zw1):
    """窗洞的上下沿（窗楣 + 窗台），比窗间墙再挑出 3 厘米。

    凹进去那道阴影靠这两条压出来 —— 少了它们，窗带就是"贴在墙上的一块黑板"。
    """
    for i, zz in enumerate((zw0, zw1)):
        _slab(g, "lip_%s_%d" % (tag, i), BLD_XL, BLD_XR, 0.0, SPAND_Y + 0.03,
              zz - 0.06, zz + 0.06, M["concrete2"])


def _mullions(g, M, tag, xs, z0, z1, y0=-0.09, y1=0.02, w=0.05):
    """竖挺。掠在窗带**外面**（y 是负的），才有一道自己的影子。"""
    for i, x in enumerate(xs):
        _slab(g, "fin_%s_%d" % (tag, i), x - w, x + w, y0, y1, z0, z1,
              M["alu"])


## 窗洞后面那间屋子有多深 / 从哪儿起。
##
## 外墙那块 `upper_mass` 占 y=0.25..0.70，屋子从它背后 0.72 起往里做 —— 这一格的
## mass 会被 `_upper_mass()` **掏掉一段**，不然屋子藏在实墙后面，白建。
ROOM_Y0 = 0.72
ROOM_D = 3.10


def _room(g, M, gl, tag, x, hw, zw0, zw1, zf, zc, key="win_lit", blind=0.0,
          on=True, dorm=False):
    """一格窗**后面那间屋子**（用户令 2026-09-08「窗户的细节要建好 包括光影」）。

    ## 为什么不能还用一块自发光板

    老写法是往玻璃上贴一块 2 厘米厚的 emit 板。夜里放大看：没有进深、
    里头没有东西、而且它**几乎不往外照光** —— 窗台、窗楣、窗底下那块墙
    全是黑的，一眼看出是贴上去的。

    ## 现在这一格里有什么

        楼板 / 天花 / 后墙 / 两侧隔墙   把"这是一间屋"围出来
        天花上一盏真的面光             照亮墙和窗台，光从洞口漏到立面上
        一件家具的剪影                 办公层桌子 + 一台还亮着的显示器
                                       宿舍床 + 衣柜
        帘子（blind > 0 时）           **一块真的帘子**挂在洞口，自己有影子

    `on=False` 就是**同一间屋、灯关了**：几何一个点都不变，只是没有那盏面光
    和显示器。`gate_win.png` 那一版就靠这个 —— 后期跟底板相减，
    变的只有光，切出来的图层才干净。
    """
    y0, y1 = ROOM_Y0, ROOM_Y0 + ROOM_D
    t = 0.06                                   # 墙厚
    # ---- 围合。**六个面都要**：少一个面就漏一条缝出去，夜里是一道亮边
    _slab(g, "rm_f_" + tag, x - hw - t, x + hw + t, y0, y1, zf, zf + t,
          M["room_floor"])
    _slab(g, "rm_c_" + tag, x - hw - t, x + hw + t, y0, y1, zc - t, zc,
          M["room_ceil"])
    _slab(g, "rm_b_" + tag, x - hw - t, x + hw + t, y1 - t, y1, zf, zc,
          M["room_wall"])
    for sx, sn in ((-1, "l"), (1, "r")):
        xx = x + sx * (hw + t)
        _slab(g, "rm_%s_%s" % (sn, tag), min(xx, xx - sx * t),
              max(xx, xx - sx * t), y0, y1, zf, zc, M["room_wall"])
    # ---- 顶灯。灯管本体（看得见的那条）+ 一盏真的面光（干活的那个）
    if on:
        warm = key == "win_warm"
        col = (1.00, 0.86, 0.66) if warm else (0.86, 0.92, 1.00)
        _slab(g, "rm_tube_" + tag, x - hw * 0.55, x + hw * 0.55,
              y0 + ROOM_D * 0.36, y0 + ROOM_D * 0.52, zc - t - 0.05, zc - t,
              M["win_warm" if warm else "win_lit"])
        # **energy 给得很省**：这盏灯要照亮一间屋 + 从洞口漏一点到立面上，
        # 给大了整格窗会烧成一块白板（老版本那块 emit 板就是那个样子）。
        area("rm_lt_" + tag, (x, y0 + ROOM_D * 0.44, zc - t - 0.07),
             size=(hw * 1.1, ROOM_D * 0.30), energy=(18.0 if dorm else 24.0),
             color=col, collection=gl)
    # ---- 家具。**只有窗台以上的东西看得见** —— 相机在楼底下往上看，
    # 视线穿过窗洞是**往上斜**的：桌面（0.75 米）、椅座、床，全在窗台
    # （2F/3F 是 0.95，5F 是 0.95）底下，一个像素都露不出来。
    # 第一版摆了一桌一椅一显示器，渲出来是**一间空白盒子**，
    # 白建（2026-09-08 拿全尺寸图放大才看出来）。
    # 所以真正在演的是这几件：后墙上的板、顶天立地的柜子、隔断、
    # 还有天花本身 —— 都在 1.1 米以上。
    if dorm:
        # 衣柜（到 1.95）+ 后墙上一块小搁板 + 挂在杆上的一条毛巾
        _slab(g, "rm_wd_" + tag, x + hw * 0.28, x + hw - 0.06,
              y1 - 0.62, y1 - t, zf + t, zf + 1.95, M["room_prop"])
        _slab(g, "rm_shelf_" + tag, x - hw + 0.08, x + hw * 0.10,
              y1 - 0.34, y1 - t, zf + 1.52, zf + 1.60, M["room_prop"])
        _slab(g, "rm_towel_" + tag, x - hw + 0.16, x - hw + 0.46,
              y1 - 0.30, y1 - 0.26, zf + 1.05, zf + 1.50, M["room_blind"])
        # 床只露一个头板 —— 床身在窗台下，但头板顶到 1.05
        _slab(g, "rm_bedh_" + tag, x - hw + 0.06, x - hw + 0.14,
              y0 + 0.40, y0 + 1.35, zf + t, zf + 1.05, M["room_prop"])
    else:
        # 后墙上那块白板 —— **一格窗里最好认的一件**：一块比墙更亮的方板，
        # 边上一道深色的框，一眼是"办公室"
        _slab(g, "rm_wb_" + tag, x - hw + 0.24, x + hw - 0.24,
              y1 - 0.10, y1 - 0.06, zf + 1.15, zf + 2.00, M["room_ceil"])
        _slab(g, "rm_wbf_" + tag, x - hw + 0.20, x + hw - 0.20,
              y1 - 0.13, y1 - 0.09, zf + 1.11, zf + 2.04, M["room_prop"])
        # 顶天立地的文件柜（靠一侧）
        _slab(g, "rm_cab_" + tag, x + hw - 0.62, x + hw - 0.10,
              y1 - 0.55, y1 - t, zf + t, zf + 2.02, M["room_prop"])
        # 一片办公隔断，挡在屋子中间：**把那块亮斑切开**，
        # 不然整格窗还是一块均匀的白
        _slab(g, "rm_par_" + tag, x - hw + 0.10, x - hw + 0.16,
              y0 + 0.90, y0 + 2.10, zf + t, zf + 1.42, M["room_prop"])
        # 桌子和显示器留着：看不见本体，但显示器那点冷光会打在隔断和
        # 白板下沿上 —— **那一点冷色是这间屋"有人刚走开"的全部证据**
        _slab(g, "rm_dsk_" + tag, x - hw + 0.12, x + hw - 0.12,
              y0 + 0.55, y0 + 1.30, zf + 0.70, zf + 0.76, M["room_prop"])
        if on:
            _slab(g, "rm_scr_" + tag, x - 0.30, x + 0.30,
                  y0 + 0.86, y0 + 0.90, zf + 0.78, zf + 1.14,
                  M["room_screen"])
            _slab(g, "rm_scb_" + tag, x - 0.32, x + 0.32,
                  y0 + 0.90, y0 + 0.95, zf + 0.76, zf + 1.16, M["room_prop"])
    # ---- 帘子：**挂在洞口里的一块真布**，不是把亮板截短
    if blind > 0.0:
        zb = zw1 - (zw1 - zw0) * blind
        _slab(g, "rm_bl_" + tag, x - hw + 0.03, x + hw - 0.03,
              WIN_Y + 0.10, WIN_Y + 0.14, zb, zw1 - 0.02, M["room_blind"])
        # 卷帘盒：帘子总得从什么东西里出来
        _slab(g, "rm_blb_" + tag, x - hw + 0.02, x + hw - 0.02,
              WIN_Y + 0.06, WIN_Y + 0.18, zw1 - 0.02, zw1 + 0.10,
              M["alu_dark"])


## ## 哪几间亮着
##
## 规矩两条，六层版照旧：
##
##   1. **任意两格不相邻（含斜对角）** —— 挨着的两格会连成一块亮板，
##      读作"这一层在加班"，而这栋楼的设定是夜里几乎没人。
##   2. **x < -8 的那一半一格都不许亮** —— 画面左边三分之一是给标题和
##      三行菜单压字用的暗区（见文件头构图）。这条比第一条更硬：
##      左边多一格亮窗，菜单就有一行读不清。
##
## 值 = (开间中心 x, 材质 key, 卷帘挡掉的比例)
## 第一版把界限划在 x >= -8，量过之后放宽到 **-12**：
## 标题那四个字最宽到画面 35%（= 楼体 x=-12.5），三行菜单只到 21%
## （= x=-19.7）。-12 以右的窗压不到任何一个字，而 -12..-8 那一段
## 原来空着 —— 成图上是一大片没东西的暗墙。
LIT_2F = ((-12.0, "win_warm", 0.50), (-3.0, "win_lit", 0.0),
          (9.0, "win_warm", 0.35), (21.0, "win_lit", 0.0))
LIT_3F = ((-9.0, "win_lit", 0.35), (3.0, "win_lit", 0.0),
          (18.0, "win_lit", 0.55))
LIT_5F = ((-12.0, "win_warm", 0.30), (-6.0, "win_warm", 0.0),
          (0.0, "win_warm", 0.40), (6.0, "win_lit", 0.0),
          (15.0, "win_warm", 0.0), (24.0, "win_warm", 0.25))


## ## 会亮灭的那几格（用户令 2026-09-08「窗户时不时会开关」）
##
## **全部是底图里本来就亮着的**：`gate_win.png` 那一版把它们熄掉，切出来的
## 图层叠上去 = 关灯，淡出 = 又开了灯。一开一关都有，读作"楼里还有人"。
##
## ### 为什么不新点亮几格
##
## 上面那两条规矩（任意两格不相邻含斜对角 / x < -12 一格都不许亮）下，
## 这面立面**已经排到密度上限**了。量过一遍：2F 想加只剩 13/14/15
## （离 2F 的 9 差 4、离 3F 的 18 差 3~4），3F 只剩 12（正撞楼梯塔
## 10.55..13.45），5F 是一间一窗、间距就 3 米，任何空格都贴着一个亮格。
## 硬塞一个进去，成图上就是两格连成一块亮板 —— 正是那条规矩要防的事。
##
## ### 还得**在画里**
##
## 第一版挑了 2F x=21 和 5F x=24，投影下来的矩形宽度是**负的** ——
## 那两格在画面右边缘之外（这一版构图的可见范围大约 x = -28 .. +19，
## 楼体一直伸到 28.6，右边一大截根本不出镜）。
## 白渲一版 `gate_win.png` 才发现，所以 `anim_rects()` 现在会当场喊出来。
##
## 值 = (层名, 开间中心 x)，必须在对应的 LIT_* 里真的有一条。
ANIM_WIN = (
    ("2F", -3.0),
    ("2F", 9.0),
    ("3F", 3.0),
    ("5F", -6.0),
    ("5F", 0.0),
    ("5F", 15.0),
)


def lit_rooms(name):
    """这一层有屋子的是哪几格。

    **`gate_win.png` 那一版不在这儿减**：屋子照建，只是不点灯
    （`band_*` 收的 `flip_off`）。几何一个点都不变，后期跟底板相减
    才只剩"光变了"那一块，切出来的图层不会带上一圈几何差。
    """
    return {"2F": LIT_2F, "3F": LIT_3F, "5F": LIT_5F}[name]


for _f, _x in ANIM_WIN:
    assert any(abs(r[0] - _x) < 1e-6
               for r in {"2F": LIT_2F, "3F": LIT_3F, "5F": LIT_5F}[_f]), \
        "ANIM_WIN 里的 %s x=%s 在 LIT_%s 里没有 —— 它必须是底图里亮着的那几格之一" \
        % (_f, _x, _f)


def facade(g, M, gl, flip=False):
    """整个立面。1F 单做，2F 以上照 `FLOORS` 那张表分五种做法。

    `flip` = 出 `gate_win.png` 那一版，把 ANIM_WIN 那几格窗的灯熄掉。
    """
    lv = floor_levels()
    _HOLES.clear()

    # ---- 1F：中间一段玻璃门厅，两侧实墙
    _slab(g, "pier_l", BLD_XL, -GLASS_HX, 0.0, 0.70, 0.0, GLASS_Z1,
          M["facade"])
    _slab(g, "pier_r", GLASS_HX, BLD_XR, 0.0, 0.70, 0.0, GLASS_Z1,
          M["facade"])
    # axis="y" = 垂直于 Y 的一片墙，参数里的 y0/y1 是**沿墙方向**（这里是 X）
    glazing(g, M, 0.0, -GLASS_HX, GLASS_HX, LOBBY_Z, GLASS_Z1, axis="y",
            mull=1.60)
    # 1F 顶上那一段实墙 —— 招牌就挂在这儿（见 `sign()`）
    _slab(g, "signband", BLD_XL, BLD_XR, 0.0, 0.70, GLASS_Z1, FLOOR_1F,
          M["facade"])
    # 勒脚：墙根那一道深色的边。**没有它墙像是插进地里的**。
    # 只做两侧实墙那两段 —— 整条通着做会从门厅玻璃底下横穿过去，
    # 在门厅地坪上多出一道 10 厘米的坎。
    _slab(g, "plinth_l", BLD_XL - 0.06, -GLASS_HX, -0.06, 0.72, 0.0, 0.55,
          M["concrete"])
    _slab(g, "plinth_r", GLASS_HX, BLD_XR, -0.06, 0.72, 0.0, 0.55,
          M["concrete"])

    for name, z0, h, kind, why in lv:
        off = set(x for f, x in ANIM_WIN if f == name) if flip else set()
        if kind == "ribbon":
            band_ribbon(g, M, gl, name, z0, h, rooms=lit_rooms(name),
                        flip_off=off)
            if name == "3F":
                # 制作部窗台上挂着的两台外机 —— 这层白天开机器，夜里也得散热
                for x in (-1.5, 13.5):
                    ac_unit(g, M, x, z0 + 0.95 - 0.05, "f3x%d" % int(x))
        elif kind == "hall":
            band_hall(g, M, name, z0, h)
        elif kind == "dorm":
            # racks 的 x **必须避开楼梯塔（12 +- 1.45）**：第一版摆在 12，
            # 三件衣服正好挂在竖缝前面，成图上是"楼梯间窗里有三个亮方块"
            band_dorm(g, M, gl, name, z0, h, rooms=lit_rooms(name),
                      racks=(6.0, 18.0), flip_off=off)
        elif kind == "exec":
            band_exec(g, M, gl, name, z0, h)

    # **实墙最后建**：它要按各层填进 `_HOLES` 的洞来切，
    # 所以必须等 band_* 全跑完（顺序反了就是一整块没洞的墙）。
    _upper_mass(g, M, lv, flip)
    stair_core(g, M, gl)
    core_door(g, M, gl)
    service_door(g, M, gl)
    services(g, M, gl)
    roof(g, M, gl)


## 哪几格要在实墙 / 玻璃上掏洞：`[(x, hw, zw0, zw1)]`，按层名分组。
## `facade()` 建各层的时候顺手填进来，`_upper_mass()` 再照着掏。
_HOLES = {}


def _win_band(name, z0, h):
    """这一层的窗洞上下沿。跟各 band_* 里的算法**必须一致** ——
    对不上就是墙上掏错地方，成图上一道亮缝。"""
    if name in ("2F", "3F"):
        return z0 + 0.95, z0 + 0.95 + 1.60
    if name == "4F":
        return z0 + 1.10, z0 + 3.10
    if name == "5F":
        return z0 + 0.95, z0 + 0.95 + 1.45
    return None


def _upper_mass(g, M, lv, flip=False):
    """2F..6F 楼板那一大块实墙，**在亮着的那几格上开洞**。

    Blender 这套没有布尔（`_lib` 只有 box/plane/cyl），所以只能按段拼：
    每层分成"窗带下面 / 窗带里面 / 窗带上面"三条，中间那条再按洞的 x 切开。
    """
    z_lo, z_hi = FLOOR_1F, lv[-1][1]
    for name, z0, h, kind, why in lv:
        if z0 >= z_hi:
            break
        band = _win_band(name, z0, h)
        z_top = min(z0 + h, z_hi)
        if band is None:
            _slab(g, "mass_" + name, BLD_XL, BLD_XR, 0.25, 0.70,
                  max(z0, z_lo), z_top, M["facade"])
            continue
        zw0, zw1 = band
        _slab(g, "mass_%s_a" % name, BLD_XL, BLD_XR, 0.25, 0.70,
              max(z0, z_lo), zw0, M["facade"])
        _slab(g, "mass_%s_b" % name, BLD_XL, BLD_XR, 0.25, 0.70,
              zw1, z_top, M["facade"])
        cuts = sorted(_HOLES.get(name, []))
        x = BLD_XL
        for i, (x0, x1) in enumerate(cuts):
            _slab(g, "mass_%s_c%d" % (name, i), x, x0, 0.25, 0.70, zw0, zw1,
                  M["facade"])
            x = x1
        _slab(g, "mass_%s_end" % name, x, BLD_XR, 0.25, 0.70, zw0, zw1,
              M["facade"])


def _seg_glass(g, M, name, x0, x1, zw0, zw1, holes, mat_key="win_dark"):
    """把一条通长的窗玻璃按洞切成几段。

    亮着的那几格**不铺暗玻璃** —— 铺了就把屋子挡在后面了（暗玻璃是不透明的
    深色板，它演的是"反着天光的黑窗"）。
    """
    x = x0
    for i, (a, b) in enumerate(sorted(holes)):
        a = max(a, x0)
        b = min(b, x1)
        if b <= x:
            continue
        _slab(g, "win_%s_%d" % (name, i), x, a, WIN_Y, WIN_Y + 0.04,
              zw0 + 0.04, zw1 - 0.04, M[mat_key])
        x = b
    _slab(g, "win_%s_end" % name, x, x1, WIN_Y, WIN_Y + 0.04,
          zw0 + 0.04, zw1 - 0.04, M[mat_key])


def band_ribbon(g, M, gl, name, z0, h, rooms=(), sill=0.95, win=1.60,
                flip_off=()):
    """条形窗那两层：2F 员工办公区 / 3F 制作部。"""
    zw0, zw1 = z0 + sill, z0 + sill + win
    hw = 1.26
    _spandrel(g, M, name + "a", z0, zw0)
    _spandrel(g, M, name + "b", zw1, z0 + h)
    # 亮着的那几格：外墙和暗玻璃都要让开，后面是真的屋子
    holes = [(x - hw, x + hw) for x, key, blind in rooms]
    _HOLES[name] = holes
    _seg_glass(g, M, name, BLD_XL + 0.5, BLD_XR - 0.5, zw0, zw1, holes)
    _reveal(g, M, name, zw0, zw1)
    _mullions(g, M, name, [x + BAY / 2.0 for x in BAYS], zw0, zw1)
    for i, (x, key, blind) in enumerate(rooms):
        _room(g, M, gl, "%s%d" % (name, i), x, hw, zw0, zw1, z0, z0 + h - 0.35,
              key=key, blind=blind, on=(x not in flip_off))


def band_hall(g, M, name, z0, h):
    """4F 总装车间。**跟办公层长得完全不一样**，这是"一眼看出六层"的关键。

    · 层高最大（3.7 米），窗也最高（2 米）
    · **夹丝玻璃，不透明**：车间里头不该看得见，但夜里它也不是黑的 ——
      从外面看是一块比周围墙亮一点的灰白板
    · 窗上头一条排风百叶，每个开间四片
    · 竖挺**加密一倍**（1.5 米一根）—— 工业窗就是这么分格的
    """
    zw0, zw1 = z0 + 1.10, z0 + 3.10
    _spandrel(g, M, name + "a", z0, zw0)
    _spandrel(g, M, name + "b", zw1, z0 + h)
    _slab(g, "win_" + name, BLD_XL + 0.5, BLD_XR - 0.5, WIN_Y, WIN_Y + 0.04,
          zw0 + 0.04, zw1 - 0.04, M["glass_wire"])
    _reveal(g, M, name, zw0, zw1)
    _mullions(g, M, name, [x + BAY / 2.0 for x in BAYS] + list(BAYS),
              zw0, zw1, w=0.06)
    # 排风百叶
    lz0, lz1 = zw1 + 0.18, zw1 + 0.60
    for i, x in enumerate(BAYS):
        _slab(g, "lvbox%d" % i, x - 1.06, x + 1.06, -0.02, 0.10, lz0, lz1,
              M["alu_dark"])
        for k in range(4):
            zz = lz0 + 0.06 + k * 0.10
            _slab(g, "lv%d_%d" % (i, k), x - 1.00, x + 1.00, -0.06, 0.06,
                  zz, zz + 0.045, M["alu"])
    # 车间夜里留的两盏工作灯。**只两盏、且不相邻** —— 这层楼是关着的。
    for i, x in enumerate((6.0, 15.0)):
        _slab(g, "hall_lit%d" % i, x - 1.30, x + 1.30, WIN_Y - 0.025,
              WIN_Y - 0.005, zw0 + 0.08, zw1 - 0.08, M["win_hall"])


def ac_unit(g, M, x, z, tag):
    """挂在窗台底下的空调外机 + 两条角钢托架。

    **这一件比什么都管用**：一排外机挂上去，这层楼立刻从"办公楼立面"
    变成"住着人的楼"。宿舍那一层的辨识度基本就靠它。
    """
    _slab(g, "ac_" + tag, x - 0.42, x + 0.42, -0.40, -0.02, z - 0.62,
          z - 0.10, M["alu"])
    _slab(g, "acg_" + tag, x - 0.33, x + 0.33, -0.43, -0.40, z - 0.56,
          z - 0.16, M["alu_dark"])
    for k, sx in enumerate((-0.37, 0.37)):
        _slab(g, "acbr_%s_%d" % (tag, k), x + sx - 0.03, x + sx + 0.03,
              -0.42, -0.02, z - 0.70, z - 0.62, M["steel"])


def dry_rack(g, M, x, z, tag, n=3):
    """宿舍窗外那根晾衣杆，挑出去半米，上头搭着两三件衣服。

    夜里它是**几块浅色的小方片挂在暗墙上**，比任何贴图细节都更能说明
    这一层住着人 —— 玩家自己就住在这种屋里（home 那间照实拍视频还原的）。
    """
    for k, sx in enumerate((-0.62, 0.62)):
        _slab(g, "drb_%s_%d" % (tag, k), x + sx - 0.02, x + sx + 0.02,
              -0.58, -0.02, z - 0.04, z + 0.03, M["steel"])
    cyl("drrod_" + tag, r=0.018, h=1.32, loc=(x, -0.55, z), rot=(0, 90, 0),
        material=M["steel"], collection=g, verts=8)
    for k in range(n):
        cx = x - 0.42 + k * 0.42
        _slab(g, "drc_%s_%d" % (tag, k), cx - 0.15, cx + 0.15, -0.575,
              -0.555, z - 0.50, z - 0.02, M["cloth"])


def band_dorm(g, M, gl, name, z0, h, rooms=(), racks=(), sill=0.95,
              win=1.45, flip_off=()):
    """5F 员工宿舍。**一间一窗**，不是条形窗。

    这是整栋楼夜里最有人味的一层：一格一格的暖黄、一排空调外机、
    两根晾衣杆，亮着的那几格里还有一格拉了半截窗帘。
    """
    zw0, zw1 = z0 + sill, z0 + sill + win
    hw = 0.78
    _spandrel(g, M, name + "a", z0, zw0)
    _spandrel(g, M, name + "b", zw1, z0 + h)
    lit = dict((r[0], r) for r in rooms)
    _HOLES[name] = [(x - hw, x + hw) for x in lit]
    # 第一扇窗左边那段墙
    _slab(g, "pier_%s_L" % name, BLD_XL, BAYS[0] - hw, 0.0, SPAND_Y,
          zw0, zw1, M["facade"])
    for i, x in enumerate(BAYS):
        # 窗间墙：把条形窗断成一间一窗
        _slab(g, "pier_%s_%d" % (name, i), x + hw, min(x + BAY - hw, BLD_XR),
              0.0, SPAND_Y, zw0, zw1, M["facade"])
        r = lit.get(x)
        # **亮着的那几间不铺暗玻璃**：铺了就把屋子挡在后面
        if r is None:
            _slab(g, "win_%s_%d" % (name, i), x - hw, x + hw, WIN_Y,
                  WIN_Y + 0.04, zw0, zw1, M["win_dark"])
        # 中横挺（推拉窗的中缝）
        _slab(g, "wmul_%s_%d" % (name, i), x - 0.03, x + 0.03, -0.02, 0.02,
              zw0, zw1, M["alu"])
        if r is not None:
            _room(g, M, gl, "%s%d" % (name, i), x, hw - 0.07, zw0, zw1,
                  z0, z0 + h - 0.40, key=r[1], blind=r[2],
                  on=(x not in flip_off), dorm=True)
        if i % 2 == 0:                       # 隔一间挂一台外机
            ac_unit(g, M, x + 1.05, zw0 - 0.06, "%s%d" % (name, i))
    _reveal(g, M, name, zw0, zw1)
    for x in racks:
        dry_rack(g, M, x, zw0 + 0.60, "%s%d" % (name, int(x)))


def band_exec(g, M, gl, name, z0, h):
    """6F 高层工作室 —— 顶层**退进去 1.3 米**，前面留一条露台。

    退台是"这是顶层"最省事也最像的一招：楼顶那条线因此分成两段，
    远看就知道上面还有一截收进去的体量。露台那排竖杆顺手把顶层的
    水平线断开。

    **只有一间亮着**：档案里写了 CEO 办公室在 6F（i18n `STF_D_CEO`），
    那句话跟这一盏灯是同一件事 —— 主菜单上就看得见还有人没走。
    """
    SET = 1.30
    # ---- 露台板（= 5F 的屋面）+ 护栏
    _slab(g, "terrace", BLD_XL, BLD_XR, -0.12, SET + 0.40, z0 - 0.34, z0,
          M["concrete2"])
    for i, x in enumerate([x + BAY / 2.0 for x in BAYS] + list(BAYS)):
        if x < BLD_XL + 0.4 or x > BLD_XR - 0.4:
            continue
        cyl("trpost%d" % i, r=0.026, h=1.02, loc=(x, 0.06, z0 + 0.51),
            material=M["steel"], collection=g, verts=8)
    for k, zz in enumerate((z0 + 1.00, z0 + 0.56)):
        _slab(g, "trrail%d" % k, BLD_XL, BLD_XR, 0.03, 0.09, zz - 0.025,
              zz + 0.025, M["steel"])
    # ---- 退进去的体量：实墙在后，通高玻璃在前
    # 实墙同样分两段：CEO 那间的屋子要从这儿伸进去
    for k, (mx0, mx1) in enumerate(((BLD_XL, 13.4), (16.8, BLD_XR))):
        _slab(g, "execmass%d" % k, mx0, mx1, SET + 0.26, SET + 0.90, z0,
              z0 + h, M["facade"])
    _slab(g, "execmass_t", BLD_XL, BLD_XR, SET + 0.26, SET + 0.90,
          z0 + h - 0.35, z0 + h, M["facade"])
    # 玻璃**分两段绕开 CEO 那间**（13.4..16.8）：那一格要看得进去
    for k, (gx0, gx1) in enumerate(((BLD_XL + 0.4, 13.4),
                                    (16.8, BLD_XR - 0.4))):
        _slab(g, "execglass%d" % k, gx0, gx1, SET + 0.22, SET + 0.26,
              z0 + 0.45, z0 + h - 0.35, M["win_void"])
    _mullions(g, M, name, [x + BAY / 2.0 for x in BAYS], z0 + 0.45,
              z0 + h - 0.35, y0=SET + 0.12, y1=SET + 0.22)
    for k, zz in enumerate((z0 + 0.45, z0 + h - 0.35)):
        _slab(g, "exectr%d" % k, BLD_XL + 0.4, BLD_XR - 0.4, SET + 0.12,
              SET + 0.24, zz - 0.05, zz + 0.05, M["alu"])
    # ---- CEO 那间：整栋楼最高的那盏灯。
    # **也是一间真的屋子**：玻璃在这一段让开，后面有地、顶、后墙、
    # 一张大班台和一盏顶灯（用户令 2026-09-08「全部窗户的细节要建好」）。
    ex0, ex1 = 13.4, 16.8
    ez0, ez1 = z0 + 0.45, z0 + h - 0.35
    ey0, ey1 = SET + 0.26, SET + 0.26 + 2.60
    _slab(g, "exec_f", ex0 - 0.08, ex1 + 0.08, ey0, ey1, z0, z0 + 0.06,
          M["room_floor"])
    _slab(g, "exec_c", ex0 - 0.08, ex1 + 0.08, ey0, ey1, ez1 - 0.06, ez1,
          M["room_ceil"])
    _slab(g, "exec_bk", ex0 - 0.08, ex1 + 0.08, ey1 - 0.06, ey1, z0, ez1,
          M["room_wall"])
    for sx, sn in ((ex0 - 0.08, "l"), (ex1, "r")):
        _slab(g, "exec_w" + sn, sx, sx + 0.08, ey0, ey1, z0, ez1,
              M["room_wall"])
    _slab(g, "exec_tube", ex0 + 0.6, ex1 - 0.6, ey0 + 0.9, ey0 + 1.5,
          ez1 - 0.11, ez1 - 0.06, M["win_lit"])
    area("exec_lt", ((ex0 + ex1) / 2.0, ey0 + 1.2, ez1 - 0.13),
         size=(1.6, 0.55), energy=26.0, color=(0.86, 0.92, 1.00),
         collection=gl)
    # 大班台 + 背后那排书柜的剪影
    _slab(g, "exec_desk", ex0 + 0.5, ex1 - 0.5, ey0 + 0.5, ey0 + 1.4,
          z0 + 0.70, z0 + 0.76, M["room_prop"])
    _slab(g, "exec_shelf", ex0 + 0.3, ex1 - 0.3, ey1 - 0.46, ey1 - 0.06,
          z0 + 0.06, z0 + 1.90, M["room_prop"])
    # ---- 露台上那两个花池：顶层有人打理，跟楼下"没人管"的感觉分开
    for k, x in enumerate((10.2, 19.6)):
        _slab(g, "trpot%d" % k, x - 0.38, x + 0.38, 0.42, 1.16, z0,
              z0 + 0.52, M["concrete2"])


def stair_core(g, M, gl):
    """楼梯间那条突出立面的竖塔 —— **"六层"最快数出来的地方**。

    办公楼的楼梯间在立面上通常是一条从上到下的竖缝，每层休息平台对着
    一格窗、里头常年亮一盏。这一条竖着的东西同时干三件事：

        1. 把五条横着的窗带断开，立面不再是五条平行线
        2. **每层亮一格，从下往上正好数得出五格**（1F 是门厅，在下面）
        3. 给右半边一条竖向的亮线，跟左边那块暗区拉开对比

    做成**突出 0.46 米的塔**而不是凹进去的缝：突出来的塔会在立面上投一道
    自己的影子，而且它一路捅出女儿墙 —— 屋面出口那个小房子就是它，
    一件东西干两件事。

    摆在门轴右边 12 米（画面右侧三分之一），碰不到菜单那块暗区。
    """
    X, HW, PRJ = 12.0, 1.45, 0.46
    SW = 0.72                                   # 竖缝半宽
    # **从地面起，不是从 4.10 起**：第一版让塔悬在雨篷那条线上头，
    # 成图上像一块贴在墙上的板。塔落到地就有了根，底下那扇消防疏散门
    # 也顺理成章 —— 右半边因此多了一点绿（应急出口那块牌子）。
    zb, zt = 0.0, BLD_Z + 1.55
    z0, z1 = FLOOR_1F - 0.30, BLD_Z + 0.20      # 竖缝上下端
    # 塔身：缝两边 + 缝上下，**中间留空给缝**（没有布尔，只能拼）
    _slab(g, "core_l", X - HW, X - SW, -PRJ, 0.10, zb, zt, M["facade"])
    _slab(g, "core_r", X + SW, X + HW, -PRJ, 0.10, zb, zt, M["facade"])
    _slab(g, "core_b", X - SW, X + SW, -PRJ, 0.10, zb, z0, M["facade"])
    _slab(g, "core_t", X - SW, X + SW, -PRJ, 0.10, z1, zt, M["facade"])
    _slab(g, "core_cap", X - HW - 0.12, X + HW + 0.12, -PRJ - 0.12, 0.10,
          zt, zt + 0.22, M["concrete2"])
    # ---- 缝里面**是一段真的楼梯间**（用户令 2026-09-08「窗户的细节要建好」）
    #
    # 老写法：一块 `win_stair` 的自发光板贴在玻璃**外面**，五格摞着。
    # 那是"墙上贴了五张纸"，凑近看没有进深，也不往塔面上照一点光。
    # 现在每层休息平台那一格：玻璃让开、里头有平台板 + 栏杆 + 后墙，
    # 墙上一盏真的灯。**灯是面光不是发光板** —— 塔面那两条竖边因此被照亮，
    # 突出的塔身在立面上投的影子也才有个来源。
    _slab(g, "core_back", X - SW, X + SW, 0.06, 0.10, z0, z1, M["room_wall"])
    lits = []
    for name, zf, h, kind, why in floor_levels():
        za, zb2 = zf + 0.40, zf + h - 0.55
        lits.append((za, zb2))
        # 休息平台 + 栏杆（逆着灯是两条横的黑影，一眼是楼梯间不是走廊）
        _slab(g, "core_land_" + name, X - SW + 0.05, X + SW - 0.05,
              -0.24, 0.06, za - 0.10, za - 0.02, M["room_floor"])
        for k, zz in enumerate((za + 0.42, za + 0.86)):
            _slab(g, "core_rail_%s_%d" % (name, k), X - SW + 0.08,
                  X + SW - 0.08, -0.20, -0.16, zz - 0.022, zz + 0.022,
                  M["steel"])
        # 墙上那盏灯：看得见的灯罩 + 一盏真的面光
        _slab(g, "core_lamp_" + name, X - 0.34, X + 0.34, 0.02, 0.06,
              zb2 - 0.30, zb2 - 0.14, M["win_stair"])
        area("core_lt_" + name, (X, 0.00, zb2 - 0.22), rot=(-90, 0, 0),
             size=(0.66, 0.16), energy=9.0, color=(0.80, 0.86, 0.95),
             collection=gl)
        _slab(g, "core_band_" + name, X - SW - 0.02, X + SW + 0.02,
              -PRJ - 0.03, -0.28, zf - 0.15, zf + 0.15, M["concrete2"])
    # ---- 玻璃：**只铺没开灯的那几段**（亮着那格要看得进去）
    zz = z0
    for k, (za, zb2) in enumerate(lits):
        _slab(g, "core_glass%d" % k, X - SW, X + SW, -0.34, -0.30, zz, za,
              M["win_dark"])
        zz = zb2
    _slab(g, "core_glass_end", X - SW, X + SW, -0.34, -0.30, zz, z1,
          M["win_dark"])


def core_door(g, M, gl, x=12.0, prj=0.46):
    """楼梯塔底下那扇消防疏散门 + 门头的应急出口牌。

    **这是画面右半边唯一的绿**（memory/art-style-night-campus 要三光对撞：
    冷白 LED / 应急绿 / 路灯橙，三样必须同时在场）。门厅深处那块绿离得远、
    又隔着玻璃，右边这一块补上，绿色才在画面上真的站得住。
    """
    _slab(g, "cd_frame", x - 0.72, x + 0.72, -prj - 0.06, -prj + 0.02, 0.0,
          2.42, M["concrete2"])
    _slab(g, "cd_leaf", x - 0.60, x + 0.60, -prj - 0.09, -prj - 0.04, 0.02,
          2.26, M["alu_dark"])
    _slab(g, "cd_split", x - 0.02, x + 0.02, -prj - 0.10, -prj - 0.05, 0.02,
          2.26, M["alu"])
    for k, sx in enumerate((-0.14, 0.14)):      # 推杆
        _slab(g, "cd_bar%d" % k, x + sx - 0.02, x + sx + 0.02, -prj - 0.14,
              -prj - 0.09, 1.02, 1.10, M["steel"])
    exit_sign(g, M, (x, -prj - 0.12, 2.62), energy=13.0, lights_collection=gl)


def service_door(g, M, gl, x0=14.6, x1=18.4, h=3.60):
    """右边那扇卷帘货运门 + 门头的一盏防水灯。

    4F 是总装车间（i18n `EL_N_4F`）—— 一栋要往里搬机器的楼，
    正门旁边**必须有一个货运口**，不然那层车间的东西是怎么进去的。
    卷帘那一排横棱在斜射的灯光下会排出一串细线，右半边因此不再是一面空墙。

    **x 只能摆在 14.6..18.4**：画框右边缘落在楼体的 x=+19.9 上，
    第一版摆在 19.6..23.4 —— 整扇门在画外，白渲一遍。
    立面上右半边的位置一共就这么点：门厅玻璃到 7.2、楼梯塔占 10.55..13.45、
    再往右到 19.9 就出画了。
    """
    _slab(g, "sd_jamb_l", x0 - 0.22, x0, -0.10, 0.02, 0.0, h + 0.30,
          M["concrete2"])
    _slab(g, "sd_jamb_r", x1, x1 + 0.22, -0.10, 0.02, 0.0, h + 0.30,
          M["concrete2"])
    _slab(g, "sd_lintel", x0 - 0.22, x1 + 0.22, -0.16, 0.02, h, h + 0.30,
          M["concrete2"])
    n = int((h - 0.2) / 0.30)
    for i in range(n):
        z = 0.10 + i * 0.30
        _slab(g, "sd_slat%d" % i, x0, x1, -0.08, -0.02, z, z + 0.26,
              M["alu"])
    # 门头那盏防水灯：**唯一照到这面墙的光**，卷帘的横棱靠它才有影子
    _slab(g, "sd_lamp", (x0 + x1) / 2.0 - 0.22, (x0 + x1) / 2.0 + 0.22,
          -0.34, -0.10, h + 0.34, h + 0.50, M["alu_dark"])
    spot("sd_lampl", ((x0 + x1) / 2.0, -0.30, h + 0.34), rot=(28, 0, 0),
         energy=110.0, color=(1.0, 0.88, 0.72), angle=100.0, blend=0.5,
         collection=gl)
    # 门口堆着的两只周转箱：给这面墙一个"这儿真的在用"的注脚
    for i, (dx, dy, sz) in enumerate(((-0.6, -1.30, 0.62),
                                      (0.5, -1.65, 0.55))):
        import_model("plastic_crate_02",
                     loc=((x0 + x1) / 2.0 + dx, dy, 0.0), target_size=sz,
                     collection=g, name="sdcrate%d" % i)


def services(g, M, gl):
    """立面上的管子和灯 —— 一栋楼看着"是真的"多半靠这些没人会主动注意、
    但少了就不对的东西。

    雨水管 / 立面泛光 / 水泵接合器 / 墙上那两个电箱。
    """
    # ---- 雨水管：三根，从女儿墙一路到地面，每 3 米一个卡箍。
    # x 得避开门厅玻璃（±7.2）和楼梯塔（12±1.45）。
    for k, x in enumerate((-16.5, 9.2, 24.0)):
        cyl("dpipe%d" % k, r=0.075, h=BLD_Z - 0.60,
            loc=(x, -0.16, (BLD_Z + 0.60) / 2.0), material=M["alu_dark"],
            collection=g, verts=10)
        for j in range(int((BLD_Z - 1.4) // 3.0) + 1):
            _slab(g, "dclip%d_%d" % (k, j), x - 0.11, x + 0.11, -0.07, 0.02,
                  1.3 + j * 3.0, 1.42 + j * 3.0, M["steel"])
        # 落水斗（顶）和弯头（底）
        _slab(g, "dhead%d" % k, x - 0.20, x + 0.20, -0.28, -0.02,
              BLD_Z - 0.75, BLD_Z - 0.20, M["alu_dark"])
        _slab(g, "dshoe%d" % k, x - 0.10, x + 0.10, -0.44, -0.06, 0.20, 0.46,
              M["alu_dark"])
    # ---- 立面泛光：三盏，**只装在右半边**。左边三分之一是给菜单压字的
    # 暗区（见文件头构图），那儿多一盏灯就等于把菜单弄花。
    # x 要同时避开货运门（19.6..23.4）、岗亭（17.5）和雨水管。
    # **角度收到 46 度**：第一版 66 度打上去是一片糊光，收窄之后
    # 每一盏在墙上拉出一道竖着的亮痕，六层楼的横线被它切了三刀。
    # 26.2 那盏第一版整个在画外（画框右边缘 = 楼体 x+19.9），白点了一盏。
    for k, x in enumerate((8.6, 13.9, 19.2)):
        _slab(g, "flood%d" % k, x - 0.17, x + 0.17, -1.36, -1.04, 0.10, 0.26,
              M["alu_dark"])
        spot("floodlt%d" % k, (x, -1.20, 0.32), rot=(170, 0, 0), energy=380.0,
             color=P["led"], angle=46.0, blend=0.55, collection=gl)
    # ---- 水泵接合器 + 两个电箱：墙根上的小东西
    for k, sx in enumerate((-11.5, -10.6)):
        cyl("fdc%d" % k, r=0.055, h=0.9, loc=(sx, -0.32, 0.72),
            material=M["red"], collection=g, verts=10)
    for k, x in enumerate((18.5, 20.0)):
        _slab(g, "ebox%d" % k, x - 0.30, x + 0.30, -0.22, -0.02, 0.75, 1.65,
              M["alu_dark"])


def roof(g, M, gl):
    """屋面：女儿墙 + **探得出女儿墙的**那几件东西。

    ## 只有高过女儿墙的东西才看得见

    相机在楼前 36 米、往上仰 13 度看这栋 23 米的楼。屋面上一件东西离
    女儿墙越远就要越高才露得出来（大约每往后一米要多长 0.23 米）。
    所以"在屋面上摆一排空调外机"是白摆 —— 它们全在女儿墙后面。

    真正在夜空上剪出轮廓、也正是让一栋楼看着是真楼的，只有这几件：

        楼梯间出屋面      `stair_core()` 那条竖塔自己捅上来的
        电梯机房          更高的一个方盒子
        不锈钢水箱        架在钢支架上的圆罐
        排风机            带风帽的圆筒，两个
        桅杆 + 障碍灯     最高的那一点红（航空障碍灯，夜里必开）
    """
    ZR = BLD_Z
    # 屋面板：看不见，但机房得站在上头
    _slab(g, "roofdeck", BLD_XL, BLD_XR, 1.30, 16.0, ZR - 0.30, ZR,
          M["concrete2"])
    # 女儿墙 + 压顶
    _slab(g, "parapet", BLD_XL - 0.14, BLD_XR, 1.16, 1.54, ZR,
          ZR + PARAPET_H, M["facade"])
    _slab(g, "coping", BLD_XL - 0.18, BLD_XR, 1.10, 1.60, ZR + PARAPET_H,
          ZR + PARAPET_H + 0.10, M["concrete2"])
    # ---- 电梯机房
    _slab(g, "liftroom", 3.0, 8.6, 2.4, 7.6, ZR, ZR + 4.05, M["facade"])
    _slab(g, "liftcap", 2.8, 8.8, 2.2, 7.8, ZR + 4.05, ZR + 4.22,
          M["concrete2"])
    # 机房山墙上那台排风扇（一个圆洞 + 一圈框）
    cyl("liftfan", r=0.42, h=0.10, loc=(5.8, 2.35, ZR + 2.75), rot=(90, 0, 0),
        material=M["alu_dark"], collection=g, verts=16)
    # ---- 不锈钢水箱：四条腿架起来。**圆的东西在一堆方盒子里最跳**，
    # 屋顶轮廓靠它才不是一排积木。
    # **架高到 2.9 米、往前挪到 y=4.2**：第一版（1.9 米 / y=6）只有罐顶
    # 那一条弧露在女儿墙上头，成图上是个说不清是什么的小圆片。
    # 屋面上的东西离女儿墙每远一米，就要多长 0.23 米才露得出来。
    for k, (dx, dy) in enumerate(((-1.30, -1.30), (1.30, -1.30),
                                  (-1.30, 1.30), (1.30, 1.30))):
        _slab(g, "tankleg%d" % k, -5.0 + dx - 0.09, -5.0 + dx + 0.09,
              4.2 + dy - 0.09, 4.2 + dy + 0.09, ZR, ZR + 2.90, M["steel"])
    for k, zz in enumerate((ZR + 1.05, ZR + 2.20)):     # 支架的横撑
        _slab(g, "tankbr%d" % k, -6.4, -3.6, 2.85, 2.95, zz, zz + 0.09,
              M["steel"])
    cyl("tank", r=1.55, h=2.05, loc=(-5.0, 4.2, ZR + 3.92),
        material=M["steel"], collection=g, verts=24)
    cyl("tanklid", r=0.34, h=0.14, loc=(-5.6, 3.6, ZR + 5.01),
        material=M["alu_dark"], collection=g, verts=12)
    # ---- 两个排风筒
    for k, x in enumerate((16.8, 19.6)):
        cyl("duct%d" % k, r=0.40, h=2.90, loc=(x, 3.6, ZR + 1.45),
            material=M["alu_dark"], collection=g, verts=16)
        cyl("cowl%d" % k, r=0.58, h=0.24, loc=(x, 3.6, ZR + 3.02),
            material=M["alu"], collection=g, verts=16)
    # ---- 桅杆 + 航空障碍灯
    cyl("mast", r=0.07, h=5.20, loc=(22.4, 7.6, ZR + 2.60),
        material=M["alu_dark"], collection=g, verts=10)
    for k, zz in enumerate((ZR + 3.30, ZR + 4.20)):
        _slab(g, "mastarm%d" % k, 21.5, 23.3, 7.55, 7.65, zz, zz + 0.06,
              M["alu_dark"])
    sphere("beacon", r=0.11, loc=(22.4, 7.6, ZR + 5.32), material=M["beacon"],
           collection=g, segments=12, rings=8)
    point("beaconlt", (22.4, 7.6, ZR + 5.32), energy=14.0,
          color=(1.0, 0.14, 0.07), radius=0.14, collection=gl)
    # ---- 屋面出口那扇门上头的一盏白炽：屋顶上唯一的人造光，
    # 它把楼梯塔顶那一小块照出来，塔才不是一根黑柱子。
    _slab(g, "roofdoor", 11.2, 12.8, 0.06, 0.12, ZR + 0.10, ZR + 2.20,
          M["alu_dark"])
    point("roofdoorlt", (12.0, -0.35, ZR + 2.45), energy=22.0,
          color=(1.0, 0.86, 0.68), radius=0.10, collection=gl)


def neighbour(g, M):
    """左后方那两栋更远的楼 + 从转角往左伸出去的一道园区围墙。

    **它们唯一的作用是把画面左边那块空填住**（见文件头构图那段）。
    相机退到 36 米之后视野比楼宽，左边缘越过楼体转角看到楼外；
    那一块又正好是菜单压字的地方 —— 纯黑的洞读作"图没渲完"，
    摆两栋暗楼进去就读作"园区里还有别的楼"，而且**不会更亮**，
    压字照样清楚。

    亮窗**一共只有六格、而且全在下半截**：菜单那三行字压在画面左上，
    上半截必须是干净的暗。（六层版把主楼加高之后这条更要紧 ——
    远楼的顶现在正好顶到"设置"那一行的高度。）
    """
    # 近的那栋
    box("nb_body", (13.0, 9.0, 9.60), loc=(-38.0, 20.0, 9.60),
        material=M["facade"], collection=g)
    box("nb_top", (13.4, 9.4, 0.30), loc=(-38.0, 20.0, 19.5),
        material=M["concrete2"], collection=g)
    for i, (dx, dz) in enumerate(((-6.5, 6.4), (-1.5, 10.2), (4.0, 7.6),
                                  (8.5, 12.0))):
        box("nb_win%d" % i, (1.35, 0.06, 0.70),
            loc=(-38.0 + dx, 10.94, dz), material=M["win_far"], collection=g)
    # 更远的那栋：只是一块比夜空亮一点的剪影，给左上角一个层次
    box("nb2_body", (16.0, 10.0, 13.0), loc=(-64.0, 48.0, 13.0),
        material=M["facade"], collection=g)
    for i, (dx, dz) in enumerate(((-7.0, 9.0), (6.0, 15.5))):
        box("nb2_win%d" % i, (1.6, 0.06, 0.8), loc=(-64.0 + dx, 37.94, dz),
            material=M["win_far"], collection=g)
    # ---- 园区围墙：从主楼那个转角往左伸出去，把楼和远楼之间那道缝收住。
    # **摆在 y=1.6**（贴着楼体线）而不是原来的 -6：新构图下画面左边缘在
    # 近处收得很窄，摆在广场上的墙整段都掉到画外了。
    box("wall", (8.7, 0.18, 1.30), loc=(-31.3, 1.60, 1.30),
        material=M["concrete"], collection=g)
    box("wallcap", (8.8, 0.24, 0.06), loc=(-31.3, 1.60, 2.66),
        material=M["concrete2"], collection=g)
    for i in range(17):
        cyl("wbar%d" % i, r=0.022, h=0.85, loc=(-39.8 + i * 1.06, 1.60, 3.08),
            material=M["alu_dark"], collection=g, verts=6)


def canopy(g, M, gl):
    """入口雨篷 + 两根柱子 + 篷底那四条 LED（**这是全图的主光**）。"""
    box("canopy", (CANOPY_HX, abs(CANOPY_Y) / 2.0, CANOPY_T),
        loc=(0.0, CANOPY_Y / 2.0, CANOPY_Z), material=M["concrete2"],
        collection=g)
    # 篷边那道铝收边 —— 光打上去有一条亮边，雨篷才不是一块糊板
    box("canopy_edge", (CANOPY_HX + 0.04, 0.05, CANOPY_T + 0.03),
        loc=(0.0, CANOPY_Y - 0.05, CANOPY_Z), material=M["alu"],
        collection=g)
    for sx in (-1, 1):
        cyl("cancol%d" % sx, r=0.17, h=CANOPY_Z - CANOPY_T - LOBBY_Z,
            loc=(sx * 7.4, CANOPY_Y + 0.55,
                 LOBBY_Z + (CANOPY_Z - CANOPY_T - LOBBY_Z) / 2.0),
            material=M["alu_dark"], collection=g, verts=20)
    # 篷底 LED：四条，沿 X 排开，全亮（入口该是整条街最亮的地方）
    for i in range(4):
        led_linear(g, M, (-5.4 + i * 3.6, CANOPY_Y / 2.0,
                          CANOPY_Z - CANOPY_T - 0.02),
                   length=2.6, axis="y", energy=340.0, on=True,
                   lights_collection=gl)
    # 台阶前那一摊光。**单靠篷底那四条打不到台阶**（它们贴着篷顶、
    # 面光只往正下方铺），台阶会整个掉进阴影里，门口看着像关着门。
    # **rot 必须是 (0,0,0)**：Blender 的面光默认朝自己的 -Z 出光，
    # 原来写的 (180,0,0) 把它翻成朝上 —— 这盏"台阶前那一摊光"
    # 一直在照雨篷底板。同一个错在 street() 里也有一份。
    area("porchpool", (0.0, CANOPY_Y + 0.9, CANOPY_Z - 0.45),
         size=(11.0, 4.0), energy=280.0, color=P["led"], collection=gl)


def entrance(g, M):
    """门厅玻璃上的那两扇平移门 + 门边的铭牌和刷卡机。

    门**做在玻璃前面 0.06 米**，不跟幕墙共面 —— 共面会 z-fighting，
    EEVEE 下表现是门框边缘一闪一闪的黑线。
    """
    # 两扇门扇（对开）
    for sx in (-1, 1):
        box("leaf%d" % sx, (0.82, 0.02, (2.45 - LOBBY_Z) / 2.0),
            loc=(sx * 0.86, -0.06, LOBBY_Z + (2.45 - LOBBY_Z) / 2.0),
            material=M["glass"], collection=g)
        # 门框
        for ex in (-0.82, 0.82):
            box("leafmull%d_%d" % (sx, int(ex * 10)),
                (0.035, 0.035, (2.45 - LOBBY_Z) / 2.0),
                loc=(sx * 0.86 + ex, -0.06,
                     LOBBY_Z + (2.45 - LOBBY_Z) / 2.0),
                material=M["alu"], collection=g)
        # 竖长拉手
        cyl("pull%d" % sx, r=0.022, h=1.05,
            loc=(sx * 0.20, -0.14, LOBBY_Z + 1.05),
            material=M["steel"], collection=g, verts=12)
    # 门头横梁
    box("doorhead", (1.75, 0.06, 0.06), loc=(0.0, -0.06, 2.45),
        material=M["alu"], collection=g)
    # ---- 门右边那块铭牌（贴图必须贴 plane，见文件头）
    plane("plaque", (0.30, 0.375), loc=(2.35, -0.10, 1.72), rot=(90, 0, 0),
          material=M["sign_door"], collection=g)
    box("plaque_bk", (0.32, 0.02, 0.395), loc=(2.35, -0.07, 1.72),
        material=M["alu_dark"], collection=g)
    # ---- 刷卡门禁
    box("reader", (0.055, 0.02, 0.075), loc=(1.85, -0.10, 1.15),
        material=M["alu_dark"], collection=g)
    box("reader_led", (0.012, 0.006, 0.012), loc=(1.85, -0.12, 1.20),
        material=M["led_red"], collection=g)


def notice(g, M):
    """门口那块立牌（夜间出入须知）。斜着立在台阶右前方。"""
    plane("notice", (0.36, 0.49), loc=(4.30, -4.60, 1.02), rot=(78, 0, -16),
          material=M["sign_notice"], collection=g)
    box("notice_bk", (0.38, 0.03, 0.51), loc=(4.34, -4.54, 1.02),
        rot=(-12, 0, -16), material=M["alu_dark"], collection=g)
    for dx in (-0.26, 0.26):
        cyl("notice_leg%d" % int(dx * 100), r=0.022, h=0.55,
            loc=(4.30 + dx, -4.52, 0.27), material=M["steel"],
            collection=g, verts=10)


# ================================================================ 门厅内部
def lobby(g, M, gl):
    """玻璃后面那间门厅。**它必须有东西** —— 玻璃幕墙后头是一片空黑的话，
    整张图最亮的那一块就成了一块灰板，门厅读不出是门厅
    （memory/props-must-be-recognizable）。
    """
    LX, LY, LZ = 10.0, 15.0, GLASS_Z1
    plane("lob_floor", (LX, LY / 2.0), loc=(0.0, LY / 2.0, LOBBY_Z),
          material=M["floor_tile"], collection=g)
    box("lob_back", (LX, 0.2, (LZ - LOBBY_Z) / 2.0),
        loc=(0.0, LY, (LZ + LOBBY_Z) / 2.0), material=M["white"],
        collection=g)
    for sx in (-1, 1):
        box("lob_side%d" % sx, (0.2, LY / 2.0, (LZ - LOBBY_Z) / 2.0),
            loc=(sx * LX, LY / 2.0, (LZ + LOBBY_Z) / 2.0),
            material=M["concrete"], collection=g)
    plane("lob_ceil", (LX, LY / 2.0), loc=(0.0, LY / 2.0, LZ), rot=(180, 0, 0),
          material=M["white"], collection=g)

    # ---- 前台。摆在**画面右侧**那一半，左边留空给菜单压字
    counter(g, M, (2.60, 5.20, LOBBY_Z), w=3.2, d=0.75, h=0.95)
    ply_panels(g, M, 2.60, 3.60, 6.80, LOBBY_Z, LOBBY_Z + 2.4, axis="y", n=5)

    # ---- 柱子（结构感 + 把门厅的进深读出来）
    for x in (-5.2, 5.2):
        for y in (4.2, 9.6):
            column(g, M, (x, y, LOBBY_Z), r=0.22, h=LZ - LOBBY_Z)

    # ---- 后墙那两台电梯。**这一处是叙事扣子**：start.tscn 里玩家就是
    # 从电梯出来的，门口能看见同一组电梯，两个场景才是同一栋楼。
    for i, x in enumerate((-2.2, 0.9)):
        box("elev%d" % i, (0.62, 0.06, 1.10),
            loc=(x, LY - 0.22, LOBBY_Z + 1.10), material=M["steel"],
            collection=g)
        box("elevsplit%d" % i, (0.012, 0.02, 1.10),
            loc=(x, LY - 0.30, LOBBY_Z + 1.10), material=M["alu_dark"],
            collection=g)
        box("elevind%d" % i, (0.16, 0.03, 0.07),
            loc=(x, LY - 0.26, LOBBY_Z + 2.42), material=M["accent"],
            collection=g)

    # ---- 门厅的 LED：六条**只亮三条**（夜间模式，隔一条亮一条）
    for i in range(6):
        led_linear(g, M, (-6.0 + i * 2.4, 6.0, LZ - 0.10), length=5.0,
                   axis="y", energy=110.0, on=(i % 2 == 0),
                   lights_collection=gl)

    # ---- 应急出口绿。**全图唯一的绿**，摆在门厅深处左侧，
    # 冷白和路灯橙之间插一点绿，三光才对撞得起来。
    exit_sign(g, M, (-7.6, 12.4, LOBBY_Z + 2.35), energy=16.0,
              lights_collection=gl)

    dome_cam(g, M, (0.0, 2.60, LZ - 0.05))
    bins(g, M, (-6.4, 2.20, LOBBY_Z), n=3)


# ================================================================ 灯
def street(g, gl, M):
    """路灯。**橙色那一路光**，也是画面左侧唯一的光源。

    ## 两盏灯原来都是朝天上照的

    `street_light()` 收的 rot 直接给了灯的 `rotation_euler`，而 Blender 的
    面光**默认朝自己的 -Z 出光**（`led_linear()` 挂在天花上、一个 rot 都不给，
    就是靠这个朝下打）。原来这儿写的 `rot=(180, 0, 0)` 把它翻成了朝 +Z ——
    **两盏路灯一直在照天**。广场上那点亮全是门厅漏出来的和 HDRI 兜的底，
    "路灯橙"这一路光其实一次都没到过地面。改回 `(0, 0, 0)`。
    （同一个错在 `canopy()` 的 porchpool 上也有一份，一起改了。）

    ## 位置也跟着新构图挪了

    左边那盏原来在 (-18, -19)：新画面下边缘落在楼前 20.6 米，那个位置
    **整根杆都在画外**。挪到 (-16, -12.5) —— 杆刚好压在画面左边缘里侧，
    光落在左前方的广场上，给暗区一点橙色的层次，却照不到墙。
    """
    for i, (x, y, e) in enumerate(((-16.0, -12.5, 760.0),
                                   (11.5, -14.5, 440.0))):
        cyl("lamp_pole%d" % i, r=0.09, h=6.2, loc=(x, y, 3.1),
            material=M["alu_dark"], collection=g, verts=12)
        box("lamp_arm%d" % i, (0.06, 0.55, 0.05), loc=(x, y - 0.55, 6.15),
            material=M["alu_dark"], collection=g)
        box("lamp_head%d" % i, (0.22, 0.42, 0.06), loc=(x, y - 1.05, 6.05),
            material=M["street_emit"], collection=g)
        street_light(g, (x, y - 1.05, 5.95), energy=e, size=(1.2, 2.2),
                     collection=gl)


def sign(g, gl, M, off=False):
    """雨篷上方那块招牌灯箱 + 它自己那一点溢光。

    `off` = 出 `gate_sign.png` 那一版：灯箱**灭掉**（用户令 2026-09-08
    「门头招牌偶尔闪一下」）。灭掉不是变成一块黑板 —— 熄了的灯箱在夜里
    还是看得见那层膜和上面的字，只是不自发光了，所以换的是同一张贴图的
    `emit=0` 版本，顺带把它照亮下面那块墙的 `signglow` 一起关掉。
    """
    plane("signface", (SIGN_HW, SIGN_HH), loc=(0.0, -0.36, SIGN_Z),
          rot=(90, 0, 0), material=M["sign_off" if off else "sign_main"],
          collection=g)
    # 灯箱的壳（比面板大一圈），让它是"挂在墙上的一个箱子"
    box("signbox", (SIGN_HW + 0.10, 0.16, SIGN_HH + 0.10),
        loc=(0.0, -0.20, SIGN_Z), material=M["alu_dark"], collection=g)
    # 招牌把它下面那块墙照亮一点点 —— 没有这一下，灯箱看着像贴纸
    if not off:
        area("signglow", (0.0, -0.90, SIGN_Z), rot=(90, 0, 0),
             size=(5.4, 1.8), energy=26.0, color=P["accent"], collection=gl)


def sky():
    """夜空。**HDRI 只照明，不出镜** —— 这是这张图上最要紧的一处处理。

    ## 为什么不能直接用 `_kit.world_hdri()`

    那个函数把 HDRI 接在 Background 上，于是**相机也看得见它**。
    `modern_evening_street` 是一张实拍的黄昏街景，里头有一栋亮着的玻璃塔；
    在这个构图里它正好糊在**画面左上角** —— 而左上角是标题和菜单要占的地方
    （用户令）。字压在一张照片上，两边都读不清。而且一张黄昏的实拍天空
    跟这张后半夜的图不是一个时间。

    ## 做法：Light Path 把"看见的"和"照亮的"分开

        Is Camera Ray == 1  ->  一层自己画的夜空渐变（深蓝到近黑）
        其余（漫反射/光泽/折射）->  原来那张 HDRI

    所以玻璃、铝板、湿地面上**照样有城市的反光**（这是夜景的质感来源），
    但镜头里看到的天是干净的、暗的、可以压字的。

    渐变用 Generated 的 Z（世界向上）做：地平线附近留一点城市辉光的暖灰，
    往上迅速掉到近黑。**顶上不能是纯 0** —— AgX 会把纯黑区域压成一块死板，
    楼顶轮廓反而看不出来。
    """
    # strength 0.14：HDRI 在这儿只管**反光和一点点环境填充**。
    # 0.22 那版把广场整个提亮成了阴天（实测广场比天空还亮），
    # 三光对撞立刻糊掉 —— 夜景的环境光就该少得可怜。
    w = world_hdri("modern_evening_street", strength=0.14, rotation=18.0)
    nt = w.node_tree
    bg_hdri = node_of(nt, "ShaderNodeBackground")
    out = node_of(nt, "ShaderNodeOutputWorld")

    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-900, -560)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ"); sep.location = (-700, -560)
    nt.links.new(tc.outputs["Generated"], sep.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB"); ramp.location = (-500, -560)
    ramp.color_ramp.interpolation = "EASE"
    ramp.color_ramp.elements[0].position = 0.44          # 地平线
    ramp.color_ramp.elements[0].color = (0.022, 0.026, 0.038, 1.0)
    ramp.color_ramp.elements[1].position = 0.62          # 天顶
    ramp.color_ramp.elements[1].color = (0.004, 0.005, 0.011, 1.0)
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    bg_cam = nt.nodes.new("ShaderNodeBackground"); bg_cam.location = (-260, -560)
    bg_cam.inputs[1].default_value = 1.0
    nt.links.new(ramp.outputs["Color"], bg_cam.inputs[0])

    lp = nt.nodes.new("ShaderNodeLightPath"); lp.location = (-260, -260)
    mix = nt.nodes.new("ShaderNodeMixShader"); mix.location = (-60, -380)
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(bg_hdri.outputs["Background"], mix.inputs[1])
    nt.links.new(bg_cam.outputs["Background"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    return w


def guard_booth(g, M, gl, loc):
    """门口的岗亭。**这是个看监控的游戏** —— 门口有个亮着的岗亭，
    玩家一眼就知道这地方晚上有人值班，而他自己等会儿要去的是地下那间。

    里头是一盏顶灯、一张桌、一台小监视器（桌上那点青蓝就是它）。
    """
    x, y, z = loc
    W, D, H = 1.35, 1.10, 2.70
    # 底座 + 四角柱 + 顶盖
    _slab(g, "gb_base", x - W, x + W, y - D, y + D, 0.0, 0.18, M["concrete2"])
    _slab(g, "gb_roof", x - W - 0.16, x + W + 0.16, y - D - 0.16,
          y + D + 0.16, H, H + 0.16, M["alu_dark"])
    for k, (sx, sy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        _slab(g, "gb_col%d" % k, x + sx * W - 0.07, x + sx * W + 0.07,
              y + sy * D - 0.07, y + sy * D + 0.07, 0.18, H, M["alu"])
    # 三面玻璃 + 后面一块实墙
    for k, (x0, x1, y0, y1) in enumerate((
            (x - W, x + W, y - D - 0.02, y - D + 0.02),
            (x - W - 0.02, x - W + 0.02, y - D, y + D),
            (x + W - 0.02, x + W + 0.02, y - D, y + D))):
        _slab(g, "gb_glz%d" % k, x0, x1, y0, y1, 0.95, H - 0.12, M["glass"])
        _slab(g, "gb_sill%d" % k, x0 - 0.02, x1 + 0.02, y0 - 0.02, y1 + 0.02,
              0.86, 0.95, M["alu"])
    _slab(g, "gb_back", x - W, x + W, y + D - 0.06, y + D, 0.18, H,
          M["facade"])
    _slab(g, "gb_lo", x - W, x + W, y - D, y - D + 0.06, 0.18, 0.86,
          M["facade"])
    # 桌 + 监视器 + 顶灯
    _slab(g, "gb_desk", x - W + 0.1, x + W - 0.1, y - D + 0.12, y - D + 0.68,
          0.72, 0.78, M["ply"])
    _slab(g, "gb_mon", x - 0.28, x + 0.28, y - D + 0.30, y - D + 0.34,
          0.80, 1.18, M["screen"])
    _slab(g, "gb_lamp", x - 0.55, x + 0.55, y - 0.12, y + 0.12, H - 0.16,
          H - 0.10, M["booth"])
    # 26 那一档屋里几乎是黑的，读作"一个棚子"。55 之后灯管、桌面、
    # 桌上那台小监视器全出来了 —— **岗亭要么亮得看得清里头，要么别摆**。
    area("gb_light", (x, y, H - 0.22), size=(1.3, 0.5), energy=55.0,
         color=(1.0, 0.88, 0.70), collection=gl)


def forecourt(g, M, gl):
    """广场上那些"公司门口该有"的东西。

    · **岗亭**（右边，里头亮着）—— 见 `guard_booth()`
    · **三根旗杆**：中国的公司门口标配。夜里旗子收了，只剩三条竖线 ——
      它们在暗区里是**剪影**，正好给左半边一点垂直的东西
    · **企业铭石**：广场左前那块立着的石头，正面就是门边那块铭牌
      （同一张贴图 `sign_door.png`，公司全名"牛来科技有限公司"）
    · **台阶扶手**：不锈钢的，两侧各一道
    · **两摊积水**：夜景里水面反光比什么都值钱 —— 门厅那片亮会掉进去
    """
    # 岗亭摆在**广场左边**（-13.5, -6）。它本来在右边，但右边那 6 米宽的
    # 墙要留给货运门（`service_door()`），两件东西挤不下。
    #
    # 摆进"留给菜单的暗区"是**算过的**：菜单最低那一行落在画面 45% 高的
    # 位置，而岗亭那盏灯在 85% 高 —— 差着四十个百分点，压不到字。
    # 换来的是左下角有一处暖光：一间亮着灯、没有人的岗亭，
    # 比一片纯黑更像"这地方晚上有人值班"。
    guard_booth(g, M, gl, (-16.5, -2.0, 0.0))

    # ---- 三根旗杆。**摆在 -13.5..-7.5**：再往左就出画，再往右就挡门。
    # 7.5 米高，杆顶落在画面 47% 高的位置 —— 菜单最后一行在 38%，
    # 差着 9 个百分点，压不到字。
    for k, x in enumerate((-13.5, -10.5, -7.5)):
        _slab(g, "flagbase%d" % k, x - 0.30, x + 0.30, -14.3, -13.7, 0.0,
              0.22, M["concrete2"])
        cyl("flagpole%d" % k, r=0.055, h=7.50, loc=(x, -14.0, 3.97),
            material=M["alu"], collection=g, verts=10)
        sphere("flagball%d" % k, r=0.075, loc=(x, -14.0, 7.78),
               material=M["alu"], collection=g, segments=10, rings=6)

    # ---- 企业铭石
    # x 往右挪了 1.7 米：原来那个位置正好压在**左下角那行版本号**上
    # （`gate.gd` 的 CORNER_PAD 把它摆在画面 4.7% 宽 / 92% 高）。
    _slab(g, "stone", -16.9, -15.1, -10.5, -10.0, 0.0, 2.05, M["concrete"])
    _slab(g, "stone_base", -17.3, -14.7, -10.7, -9.8, 0.0, 0.16,
          M["concrete2"])
    plane("stone_plate", (0.44, 0.55), loc=(-16.0, -10.52, 1.15),
          rot=(90, 0, 0), material=M["sign_door"], collection=g)
    # 铭石底下那盏小地埋灯 —— **暗区里唯一允许的一点亮**：它在画面 85% 高
    # 的位置，菜单最低那行在 38%，碰不着。
    spot("stonelt", (-16.0, -11.25, 0.14), rot=(150, 0, 0), energy=26.0,
         color=(1.0, 0.80, 0.55), angle=54.0, blend=0.7, collection=gl)

    # ---- 台阶扶手
    for sx in (-1, 1):
        x = sx * 9.05
        for k, y in enumerate((-3.95, -2.75)):
            cyl("hrpost%d_%d" % (sx, k), r=0.026, h=1.0,
                loc=(x, y, 0.42 + 0.5 * k * 0.45), material=M["steel"],
                collection=g, verts=8)
        cyl("hrail%d" % sx, r=0.026, h=1.35, loc=(x, -3.35, 1.15),
            rot=(78, 0, 0), material=M["steel"], collection=g, verts=8)

    # ---- 两条长椅。**广场那么大，一件坐得下人的东西都没有是不对的**；
    # 而且它们在暗区里是两条横着的剪影，正好压住旗杆那三条竖线。
    for k, (x, y) in enumerate(((-11.0, -10.6), (-4.6, -11.4))):
        _slab(g, "bench%d" % k, x - 0.95, x + 0.95, y - 0.28, y + 0.28,
              0.0, 0.40, M["concrete2"])
        for j in range(3):
            _slab(g, "benchslat%d_%d" % (k, j), x - 0.90, x + 0.90,
                  y - 0.26 + j * 0.18, y - 0.13 + j * 0.18, 0.40, 0.45,
                  M["ply"])

    # ---- 两摊积水
    for k, (x, y, r) in enumerate(((-7.5, -13.2, 2.30), (3.6, -15.6, 1.55))):
        cyl("puddle%d" % k, r=r, h=0.006, loc=(x, y, 0.006),
            material=M["puddle"], collection=g, verts=20)


def props(g, M):
    """门口的绿植 / 垃圾桶 / 监控。全部走 art/lib 里已有的 CC0 模型
    （memory/art-pipeline-blender-first：开源优先，自己搭是最后手段）。
    """
    for i, (mid, loc, sz) in enumerate((
            ("potted_plant_02", (3.30, -1.30, LOBBY_Z), 1.35),
            ("potted_plant_02", (-3.30, -1.30, LOBBY_Z), 1.35),
            ("potted_plant_01", (5.90, -2.20, LOBBY_Z), 0.95),
            ("metal_trash_can", (-5.20, -2.10, LOBBY_Z), 0.80),
            # ---- 台阶外面这两件是六层版新加的：广场那么大，台阶底下
            # 一件东西都没有的话，人眼没有东西可以量"这个门有多大"。
            # x 从 10.6 挪到 7.6：10.6 那个位置正堵在楼梯塔的消防门口，
            # 成图上像"疏散通道摆了盆花"
            ("potted_plant_02", (7.60, -4.60, 0.0), 1.55),
            ("metal_trash_can", (-10.40, -4.40, 0.0), 0.85))):
        import_model(mid, loc=loc, target_size=sz, collection=g,
                     name="prop%d" % i)
    # 雨篷底下那颗监控 —— 这是个监控游戏，门口该看得见摄像头
    import_model("security_camera_01", loc=(-6.30, -2.60, CANOPY_Z - 0.34),
                 rot=(0, 0, 205), target_size=0.42, collection=g,
                 name="gatecam")
    # 岗亭顶上再来一颗，朝着广场 —— 一颗是"门口有监控"，两颗才是"这地方
    # 被看着"（同 f2/f3 走廊那几颗的摆法）
    import_model("security_camera_01", loc=(13.60, -8.90, 2.98),
                 rot=(0, 0, 250), target_size=0.40, collection=g,
                 name="gatecam2")


# ================================================================ 组装
def build(variant="base"):
    """`variant`：

        base   底板，跟原来一样
        win    ANIM_WIN 那几格窗的灯反过来（其余一模一样）
        sign   招牌灯箱灭掉（其余一模一样）
        dark   楼断电（自爆结局用，见 power_out）
        fire   断电 + 整栋楼在烧（同上）

    **除了点名那一处，别的一个字都不能变** —— 后期是拿它跟底板逐像素相减
    来找"哪儿变了"的，多变一处就多切一块图层出来。
    """
    reset()
    M = mats()
    # 路灯灯头的自发光。放在这儿而不是 mats()：它只有 street() 用得上。
    M["street_emit"] = mat_emit("mat_gate_street_emit", P["street"],
                                strength=4.0)
    g = group("gate")
    gl = group("gate_lights")

    plaza(g, M)
    steps(g, M)
    bollards(g, M)
    neighbour(g, M)
    facade(g, M, gl, flip=(variant == "win"))   # 六层立面 + 楼梯塔 + 管线 + 屋面
    canopy(g, M, gl)
    entrance(g, M)
    notice(g, M)
    lobby(g, M, gl)
    sign(g, gl, M, off=(variant in ("sign", "dark", "fire")))
    street(g, gl, M)
    forecourt(g, M, gl)          # 岗亭 / 旗杆 / 铭石 / 扶手 / 积水
    props(g, M)

    # 夜空 + 环境光。HDRI 只照明不出镜，理由见 sky()。
    sky()
    if variant in ("dark", "fire"):
        power_out(gl, M, fire=(variant == "fire"))
    M_CAR_CACHE[0] = M          # main_car 每帧重建车要用
    return g, gl


# ================================================================ 自爆结局的两张板子
## 用户令 2026-09-10：「播放一段 3d 由下到上的牛来大楼爆炸的动画，然后炸完后
## 整个大楼是着火并且镜头 8 字晃动，然后开始播放字幕」+「使用 blender + 2d 场景」。
##
## 所以还是这张图的路子（同主菜单那套动态图层，见文件头「让它动起来」）：
## **同一个场景多渲两张，后期跟底板逐像素相减，切成一层层贴回去**。
##
##     gate.png         底板（原来就有）
##     gate_dark.png    楼断电：屋里的灯 / 招牌 / 门厅 / 雨篷灯全灭，窗全黑
##     gate_fire.png    在 dark 之上整栋楼在烧：屋里全是橙光、立面和广场被火照着
##
## 后期 `post_gate_boom.py` 拿 dark 减底板、fire 减 dark，**按楼层切成横带**
## （楼层在画面上就是一条条横带，`dump_floors()` 把每层的像素范围投影出来），
## Godot 那边一层一层叠：炸到第几层，第几层的"灭"和"烧"就淡进来 ——
## 「由下到上」靠的就是这个。火苗 / 爆炸 / 烟是 Mantaflow 模拟的序列帧
## （`build_fire_fx.py`），贴在窗带上。
##
## ## 为什么不是实时 3D
##
## 2026-09-10 上午试过把楼导成 glb 在 Godot 里实时炸（粒子 + 灯）。
## 火用粒子怎么调都是一片发光的泡泡 —— 火的形状只有流体给得出来；
## 而且全作别的画面全是 Blender 渲的，一屏实时的跟别处不是一个质感。
## 用户当天就否了（「火焰使用真实火焰纹理 并且使用 blender + 2d 场景」），
## 那一版连同 3d/gate_bld.glb 已经删干净，别再走回去。

## 断电时留着的灯：楼外面的（路灯 / 岗亭 / 铭石射灯）—— 市政的电跟楼没关系。
KEEP_ON = ("streetlight", "gb_light", "stonelt")
## 断电时要灭掉的自发光材质。
POWER_MATS = ("mat_gate_win_lit", "mat_gate_win_warm", "mat_gate_win_hall",
              "mat_gate_win_stair", "mat_gate_win_void", "mat_gate_wire",
              "mat_gate_room_screen", "mat_gate_beacon", "mat_led", "mat_exit",
              "mat_led_red", "mat_led_grn", "mat_screen")
## 火的颜色 / 屋里那盏面光烧起来之后是原来的几倍。
FIRE_COL = (1.00, 0.46, 0.13)
FIRE_ROOM_MUL = 5.5


def _emit_strength(m, val, color=None):
    b = bsdf_of(m)
    if b is None:
        return
    if "Emission Strength" in b.inputs:
        b.inputs["Emission Strength"].default_value = val
    if color is not None:
        for k in ("Emission Color", "Emission"):
            if k in b.inputs:
                b.inputs[k].default_value = (*color, 1.0)
                break


def power_out(gl, M, fire=False):
    """楼断电（dark）；`fire=True` 再让整栋楼烧起来（fire）。

    **在 build() 末尾对着建好的场景改**，不往各个 band_* 里塞开关 ——
    那些函数已经够长了，而且"全灭"就是一句：把这些材质的自发光归零、
    把楼里的灯删掉。
    """
    for name in POWER_MATS:
        m = bpy.data.materials.get(name)
        if m is not None:
            _emit_strength(m, 0.0)
    for o in list(gl.objects):
        if o.type != "LIGHT" or o.name.startswith(KEEP_ON):
            continue
        if fire and o.name.startswith(("rm_lt_", "core_lt_", "exec_lt")):
            # 屋里那盏灯变成火：橙、亮好几倍、大一点。**留着不删** ——
            # 它就在屋子天花上，从窗洞往外照的正是它
            o.data.color = FIRE_COL
            o.data.energy *= FIRE_ROOM_MUL
            if hasattr(o.data, "size"):
                o.data.size *= 1.6
            continue
        bpy.data.objects.remove(o, do_unlink=True)
    if not fire:
        return
    # ---- 所有窗都在往外透火光，不只是那几间建了屋子的。暗玻璃 / 夹丝玻璃 /
    # 6F 那片通高玻璃全给一档橙色自发光 —— 一栋在烧的楼没有一扇黑窗。
    for name, st in (("mat_gate_win_dark", 0.55), ("mat_gate_wire", 0.50),
                     ("mat_gate_win_void", 0.45)):
        m = bpy.data.materials.get(name)
        if m is not None:
            _emit_strength(m, st, color=FIRE_COL)
    # ---- 立面前面一排火光：每层每 6 米一盏，照墙、照窗楣、照广场。
    # 这是"楼在烧"照到**外面**的那一部分：窗洞里的光只管屋里。
    lv = floor_levels()
    k = 0
    for name, z0, h, kind, why in lv:
        band = _win_band(name, z0, h) or (z0 + 0.9, z0 + h - 0.6)
        zc = (band[0] + band[1]) / 2.0
        x = BLD_XL + 3.0
        while x < 20.0:
            # 每盏亮度不一样（0.55~1.0 倍），墙上才有明有暗；全一样就是一排路灯
            point("firelt_%d" % k, (x, -1.4, zc), energy=190.0 * (0.55 + 0.45 * ((k * 7) % 5) / 4.0),
                  color=FIRE_COL, radius=0.9, collection=gl)
            k += 1
            x += 6.0
    # 门厅 + 屋面各来一盏大的
    area("firelt_lobby", (0.0, -2.0, 3.2), size=(12.0, 3.0), energy=900.0,
         color=FIRE_COL, collection=gl)
    area("firelt_roof", (2.0, 1.0, BLD_Z + 3.6), size=(30.0, 4.0),
         energy=1400.0, color=FIRE_COL, collection=gl)
    # 广场被照亮：一块低低的暖光从楼门口往前铺
    area("firelt_plaza", (0.0, -8.0, 6.0), rot=(-30, 0, 0), size=(24.0, 8.0),
         energy=1600.0, color=FIRE_COL, collection=gl)
    print("[gate/fire] 火光 %d 盏 + 3 块" % k)


def dump_floors(cam, w, h):
    """每层在画面上占哪条横带，写成 json 给后期切图层 + Godot 摆火用。

    楼层在画面上是横带（有一点透视，但切图按矩形够用）。
    横向取楼体左端到画面右边（右端伸到画外）；竖向按楼板标高投影。
    """
    import json
    lv = floor_levels()
    floors = [("1F", 0.0, FLOOR_1F, "lobby", (LOBBY_Z, GLASS_Z1))]
    for name, z0, hh, kind, why in lv:
        floors.append((name, z0, z0 + hh, kind, _win_band(name, z0, hh) or (z0 + 0.9, z0 + hh - 0.6)))
    out = {"size": [w, h], "floors": [], "img": "gate"}
    xr = ((BLD_XL - 0.5, BLD_XR), (-0.6, 0.8))
    for name, z0, z1, kind, (zw0, zw1) in floors:
        out["floors"].append({
            "name": name, "kind": kind,
            "rect": _rect(cam, (xr[0], xr[1], (z0, z1)), w, h, pad=6.0),
            "win": _rect(cam, (xr[0], xr[1], (zw0, zw1)), w, h),
        })
    out["floors"].append({
        "name": "roof", "kind": "roof",
        "rect": _rect(cam, (xr[0], xr[1], (BLD_Z, BLD_Z + 5.0)), w, h, pad=6.0),
        "win": _rect(cam, (xr[0], xr[1], (BLD_Z + PARAPET_H, BLD_Z + 3.0)), w, h),
    })
    # 地面那一块：楼底到画面底边，火光照在广场上的部分
    out["ground"] = _rect(cam, ((-40.0, 40.0), (-24.0, 0.0), (-0.1, 0.4)), w, h, pad=6.0)
    out["door"] = _project(cam, (0.0, 0.0, 1.2), w, h)
    out["sign"] = _rect(cam, ((-SIGN_HW, SIGN_HW), (-0.3, 0.0),
                              (SIGN_Z - SIGN_HH, SIGN_Z + SIGN_HH)), w, h)
    path = os.path.join(RENDER, "gate", "boom_layout.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[gate] boom_layout ->", path)
    return path


def main(preview=False, save=False, variant="base", points_only=False):
    w, h = ((OUT_W // PREVIEW_DIV, OUT_H // PREVIEW_DIV) if preview
            else (OUT_W, OUT_H))
    build(variant)
    sc = setup((w, h), samples=(PREVIEW_SAMPLES if preview else SAMPLES),
               engine="CYCLES", exposure=EXPOSURE)
    sc.cycles.max_bounces = 6
    cam = camera(loc=CAM_LOC, look_at=CAM_AIM, focal=CAM_FOCAL)
    bpy.context.view_layer.update()
    print("[gate] %s %dx%d  samples=%d  cam=%s -> %s  f=%.0fmm"
          % (variant, w, h, sc.cycles.samples, CAM_LOC, CAM_AIM, CAM_FOCAL))
    if variant == "base" and not preview:
        dump_points(cam, w, h)
        dump_floors(cam, w, h)
    if points_only:
        # 只要 points.json，不渲（改了窗的挑选之后重出坐标用，四十秒的事，
        # 不用为了一份 json 再等三分钟）
        return None
    if save:
        save_blend("gate/gate")
    tag = "" if variant == "base" else "_" + variant
    return render(("gate_preview/gate" if preview else "gate/gate") + tag)


# ================================================================ 投影出像素坐标
## Godot 那边要在**几个特定位置**盖一层很淡的加法光斑（用户令 2026-09-08
## 「路灯和门厅灯轻微呼吸」）。那几个点的像素坐标**不能靠眼睛在图上点** ——
## 相机、楼高、构图任何一处一改就全错，而且错了看不出来（光斑本来就淡）。
## 所以渲底板的时候顺手把世界坐标投影一遍写进 json，后期原样搬给 Godot。
GLOW_POINTS = {
    # 左前那盏路灯的灯头（画面左侧唯一的光源）
    "lamp_l": (-16.00, -13.55, 6.05),
    # 右边那盏更远更暗的
    "lamp_r": (11.50, -15.55, 6.05),
    # 门厅：画面唯一的亮区，视线落点
    "lobby": (0.00, 6.00, 2.40),
    # 雨篷底下那四条 LED 打出来的那摊光
    "porch": (0.00, -2.60, 0.45),
    # 招牌（闪的时候顺带让周围也暗一下）
    "sign": (0.00, -0.36, SIGN_Z),
}


def _project(cam, pt, w, h):
    """世界坐标 -> 像素坐标（左上角原点）。"""
    from bpy_extras.object_utils import world_to_camera_view
    co = world_to_camera_view(bpy.context.scene, cam, Vector(pt))
    return [round(co.x * w, 1), round((1.0 - co.y) * h, 1)]


def _rect(cam, box, w, h, pad=0.0):
    """一个世界包围盒在画面上的像素矩形（左上角 x, y, 宽, 高）。"""
    xs, ys = [], []
    for px in box[0]:
        for py in box[1]:
            for pz in box[2]:
                u, v = _project(cam, (px, py, pz), w, h)
                xs.append(u)
                ys.append(v)
    x0 = max(0.0, min(xs) - pad)
    y0 = max(0.0, min(ys) - pad)
    x1 = min(float(w), max(xs) + pad)
    y1 = min(float(h), max(ys) + pad)
    # 整个在画外的时候上面两行会交叉（x0 > x1），宽高就成了负数。
    # **不能就这么返回**：负宽的矩形一路传到 Godot 才炸，而且是"图层不见了"
    # 这种查不出来的症状。这儿直接给 0，调用方照 0 判空。
    if x1 <= x0 or y1 <= y0:
        return [int(x0), int(y0), 0, 0]
    return [int(x0), int(y0), int(round(x1 - x0)), int(round(y1 - y0))]


def anim_rects(cam, w, h):
    """会亮灭的那几格窗、还有招牌，各自在画面上占哪块像素。

    **不靠后期去"找"哪儿变了**：第一版拿差值跑连通块，结果关四盏灯连带
    整面墙的微弱变化连成一片，切出来一块 1708x940 的巨图（等于把半个立面
    当成一个图层在淡入淡出）。这里直接把窗洞的世界坐标投影下来，
    要哪块就是哪块，再往外放一点给光溢出留地方。
    """
    lv = dict((n, (z0, hh)) for n, z0, hh, k, why in floor_levels())
    out = {"windows": [], "sign": []}
    for f, x in ANIM_WIN:
        z0, hh = lv[f]
        zw0, zw1 = _win_band(f, z0, hh)
        hw = 0.71 if f == "5F" else 1.26
        # y 只取立面那一层薄片：屋子在洞后面，投影本来就落在洞里
        r = _rect(cam, ((x - hw, x + hw), (-0.10, 0.30), (zw0, zw1)),
                  w, h, pad=70.0)
        if r[2] <= 0 or r[3] <= 0:
            # **这一格在画外**。渲了也白渲，而且后期会切出一张空图
            print("[gate] ANIM_WIN 的 %s x=%s 落在画外，跳过 —— "
                  "这一版构图看得见的大约是 x = -28 .. +19" % (f, x))
            continue
        out["windows"].append({"id": "%s_%d" % (f, int(x)), "rect": r})
    out["sign"].append({
        "id": "sign",
        # 招牌灭掉不只是灯箱本身变暗，它照亮的那块墙和雨篷一起变 —— pad 给大些
        "rect": _rect(cam, ((-SIGN_HW - 0.3, SIGN_HW + 0.3), (-0.55, 0.0),
                            (SIGN_Z - SIGN_HH - 0.3, SIGN_Z + SIGN_HH + 0.3)),
                      w, h, pad=150.0)})
    return out


def dump_points(cam, w, h):
    import json
    out = {"size": [w, h],
           "points": dict((k, _project(cam, v, w, h))
                          for k, v in GLOW_POINTS.items())}
    out.update(anim_rects(cam, w, h))
    path = os.path.join(RENDER, "gate", "points.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[gate] points ->", path)
    return path


# ================================================================ 那辆车
## ## 车走画面最底下那条沥青车道
##
## `plaza()` 里那块 `road`：46 米宽、5.5 米进深、中心 y=-23。相机在 y=-36，
## 所以车离镜头**只有 13 米** —— 这个距离上透视变化极大（从斜前方转到正侧面
## 再转到斜后方），拿一张图平移过去是不行的，**必须逐帧渲**。
##
## 但只渲**底下那一条带**（Blender 的 border render + `use_crop_to_border`）：
## 车连同它的灯摊在画面下面那一截，带子约占全图 1/4，一帧从 2 分 23 秒
## 掉到半分钟上下。带子的上下边**是算出来的**（`_band()` 把一个把车和路面
## 都框住的世界包围盒投影一遍），不是拍脑袋定的。
##
## ## 车只能走 y=-20.3..-17.6 这 2.7 米，别处一律看不见
##
## `plaza()` 那块 road 是 `plane(size=(46, 5.5))`，**size 是半尺寸** ——
## 路面其实铺了 y=-34..-12 一大片。但画框下边缘只到楼前 20.6 米
## （`street()` 文件头量过的那个数），路缘又压在 -17.5：
##
##     y < -20.6   在画框下面，一个像素都看不见
##     y > -17.5   上了路缘，那是广场不是路
##
## 中间**只剩 2.7 米**，正好一条车道宽。第一版照"车道中心 y=-23"摆车，
## 成图上只剩一个车顶贴在画面最底下（试拍 f018/f040/f062 就是这么发现的）。
##
## 两个方向各给一个 y（差 1.2 米），**两辆车永远不会同时出现**，
## 所以不用真的排得下两条道；一前一后反而让两趟看着不一样。
CAR_LANES = {
    "near": {"y": -19.70, "dir": 1},     # 从左往右
    "far": {"y": -18.50, "dir": -1},     # 从右往左
}
## 帧率和车速。**24 fps 不能再低**：车横穿画面只要两三秒，18 fps 下
## 是一格一格挪过去的。9.5 m/s ≈ 34 km/h —— 比第一版快一档，
## 一趟从九十多帧压到七十来帧（一帧十几秒，帧数就是渲染时间）。
CAR_FPS = 24
CAR_SPEED = 9.5
## 车那条带子用多少采样。整图是 128；带子只有 1/4 大，但它有一百七十来帧，
## **帧数就是渲染时间**。40 + 降噪，暗部平得很。
CAR_SAMPLES = 40
## 车身尺寸（米）：一辆普通三厢轿车
CAR_L, CAR_W, CAR_H = 4.40, 1.80, 1.45


def car(g, M, gl, x, lane):
    """一辆小轿车，车头朝 `lane["dir"]` 那一边。

    **不是从库里下的模型** —— `art/lib/model/` 里一辆车都没有，Poly Haven
    的 521 个模型里唯一沾边的是 `covered_car`（盖着车衣的，没轮子没灯，
    是停着的道具不是开过去的车）。所以按尺寸自己搭一辆：4.40 x 1.80 x 1.45。
    夜里 13 米外看到的是**剪影 + 四盏灯**，体量和灯位对了就认得出
    （memory/props-must-be-recognizable）。
    """
    d = lane["dir"]
    y = lane["y"]
    hl, hw = CAR_L / 2.0, CAR_W / 2.0

    def at(dx, dy=0.0):
        return (x + d * dx, y + d * dy)

    # ---- 下半身：机盖 / 行李厢 / 门槛连成一块，倒角切出肩线
    cx, cy = at(0.0)
    box("car_body", (hl, hw, 0.29), loc=(cx, cy, 0.71),
        material=M["car_body"], collection=g, bevel=0.12)
    # ---- 上半身：一圈玻璃 + 一块车顶。**两块分开做**，不然整个座舱是
    # 一个黑盒子，夜里读不出"这是车窗"。
    #
    # 座舱**只往后挪 0.10、长度给到 2.7 米**（第一版 2.3 米 + 后挪 0.15，
    # 试拍出来前脸一大截平的、后面拱起一块，读作平板小货车不是轿车）。
    gx, gy = at(-0.10)
    box("car_glass", (1.35, hw - 0.03, 0.150), loc=(gx, gy, 1.180),
        material=M["car_glass"], collection=g, bevel=0.06)
    box("car_roof", (1.18, hw - 0.07, 0.060), loc=(gx, gy, 1.390),
        material=M["car_body"], collection=g, bevel=0.06)
    # B 柱：把侧窗断成两格。**一格长玻璃读作面包车**，两格才是轿车
    for sy2 in (hw - 0.02, -(hw - 0.02)):
        bx2, by2 = at(-0.10, sy2)
        box("car_pil_%d" % int(sy2 * 100), (0.05, 0.02, 0.150),
            loc=(bx2, by2, 1.180), material=M["car_body"], collection=g)
    # ---- 四个轮子。轴沿 Y，所以圆柱要绕 X 转 90 度。
    # 轮胎外面再套一个浅一档的轮毂 —— 全黑的轮子在暗地面上等于没有，
    # 有个亮一点的圆心，"这东西有轮子"才看得出来
    for sx in (1.31, -1.31):
        for sy in (hw - 0.06, -(hw - 0.06)):
            wx, wy = at(sx, sy)
            tag2 = "%d_%d" % (int(sx * 10), int(sy * 10))
            cyl("car_wheel_" + tag2, r=0.32, h=0.22, loc=(wx, wy, 0.32),
                rot=(90, 0, 0), material=M["car_tyre"], collection=g, verts=16)
            cyl("car_rim_" + tag2, r=0.19, h=0.24, loc=(wx, wy, 0.32),
                rot=(90, 0, 0), material=M["car_trim"], collection=g, verts=12)
    # ---- 前后保险杠那道亮边：给剪影一条能看出车头车尾的线
    for tag, dx in (("f", hl - 0.04), ("r", -(hl - 0.04))):
        tx, ty = at(dx)
        box("car_bump_" + tag, (0.05, hw - 0.02, 0.10), loc=(tx, ty, 0.52),
            material=M["car_trim"], collection=g)
    # ---- 大灯 / 尾灯
    for sy in (0.62, -0.62):
        hx, hy = at(hl - 0.03, sy)
        box("car_head_%d" % int(sy * 100), (0.05, 0.17, 0.07),
            loc=(hx, hy, 0.80), material=M["car_head"], collection=g)
        tx2, ty2 = at(-(hl - 0.03), sy + (0.05 if sy > 0 else -0.05))
        box("car_tail_%d" % int(sy * 100), (0.04, 0.22, 0.075),
            loc=(tx2, ty2, 0.88), material=M["car_tail"], collection=g)
    # 尾部那条横贯的灯带：**认车尾最快的一件**，也把车尾和夜色分开
    bx3, by3 = at(-(hl - 0.02))
    box("car_tailbar", (0.03, hw - 0.30, 0.022), loc=(bx3, by3, 0.90),
        material=M["car_tail"], collection=g)
    # ---- 两束前照灯。**聚光默认朝 -Z 出光**（memory/gate-building-six-floors
    # 那条坑）：绕 Y 转 -90 度才是朝 +X，再多转 8 度让光压到路面上。
    ry = -82.0 if d > 0 else 82.0
    for sy in (0.62, -0.62):
        sx2, sy2 = at(hl + 0.05, sy)
        spot("car_beam_%d" % int(sy * 100), (sx2, sy2, 0.78), rot=(0, ry, 0),
             energy=900.0, color=(1.00, 0.97, 0.90), angle=64.0, blend=0.55,
             radius=0.10, collection=gl)
    # ---- 尾灯在身后铺的那一点红。很弱，但**没有它车尾是一片死黑**
    rx2, ry2 = at(-(hl + 0.05))
    spot("car_glow", (rx2, ry2, 0.72), rot=(0, -ry, 0), energy=90.0,
         color=(1.00, 0.16, 0.10), angle=88.0, blend=0.8, radius=0.12,
         collection=gl)


## 带子要框住的世界范围。y 要**同时罩住车道和路缘外那一截广场** ——
## 车灯是横着打的，光摊在路面上（在车道里），但擦过路缘会亮到广场上去，
## 少框那一截，带子上边缘就会出现一条"里面亮外面暗"的横缝。
## 高到 2.4 米（车顶 1.45 + 余量）。
BAND_BOX = ((-34.0, 38.0), (-21.5, -13.0), (0.0, 2.40))


def _band(cam, w, h):
    """算车那条带子在画面上的上下边（Blender 的 border 用 0..1、**从下往上**）。

    **只能拿画面里的点算**：包围盒左右两端在画外几十米，
    投影出来的 v 是发散的（透视投影对画外的点照给数，但那个数没有意义），
    直接 min/max 会把整张图圈进来 —— 第一版就是这么渲了一整屏
    （219 帧 720x450 全幅）。所以沿 x 采一排点，**只留 u 落在画面里的那些**。
    """
    from bpy_extras.object_utils import world_to_camera_view
    sc = bpy.context.scene
    vs = []
    bx0, bx1 = BAND_BOX[0]
    for i in range(121):
        px = bx0 + (bx1 - bx0) * i / 120.0
        for py in BAND_BOX[1]:
            for pz in BAND_BOX[2]:
                co = world_to_camera_view(sc, cam, Vector((px, py, pz)))
                if co.z > 0.0 and -0.10 <= co.x <= 1.10:
                    vs.append(co.y)
    assert vs, "带子那个包围盒一个点都没落进画面 —— 检查 BAND_BOX"
    v0 = max(0.0, min(vs) - 0.02)
    v1 = min(1.0, max(vs) + 0.02)
    # 对齐到整像素，免得 crop 出来的高度跟算出来的差一行
    y0 = int(round((1.0 - v1) * h))
    y1 = int(round((1.0 - v0) * h))
    return y0, y1


def _car_span(cam, lane, w, h):
    """车从哪儿开到哪儿：**整车全在画外**的那两个 x。

    不算的话要么车凭空出现在画面里，要么白渲十几帧全是空路。
    """
    from bpy_extras.object_utils import world_to_camera_view
    d, y = lane["dir"], lane["y"]
    hl, hw = CAR_L / 2.0, CAR_W / 2.0

    def us(x):
        """车在这个 x 上的屏幕横向范围。**相机背后的角点要扔掉**。

        `world_to_camera_view` 对 z<=0（镜头背后）的点照样给数，但那个数是
        除以负深度得来的，会翻到几百 —— 第一版没滤，于是 x=55 那种明明在
        镜头身后的位置也算成"在画里"，一趟渲了 219 帧全是空路。
        """
        out = []
        for dx in (-hl, hl):
            for dy in (-hw, hw):
                for dz in (0.0, CAR_H):
                    co = world_to_camera_view(bpy.context.scene, cam,
                                              Vector((x + dx, y + dy, dz)))
                    if co.z > 0.0:
                        out.append(co.x)
        return (min(out), max(out)) if out else None

    xs = [x * 0.5 for x in range(-100, 121)]        # -50 .. 60 米
    inside = []
    for x in xs:
        r = us(x)
        if r is not None and r[1] > -0.03 and r[0] < 1.03:
            inside.append(x)
    assert inside, "车在这条道上一帧都进不了画 —— 检查 CAR_LANES 的 y"
    lo, hi = min(inside) - 1.0, max(inside) + 1.0
    print("[gate/car] 可见 x %.1f..%.1f  （u@lo=%.2f..%.2f  u@hi=%.2f..%.2f）"
          % (lo, hi, us(lo)[0], us(lo)[1], us(hi)[0], us(hi)[1]))
    return (lo, hi) if d > 0 else (hi, lo)


def main_car(lane_name="near", preview=False, save=False, dry=False,
             only=None):
    """渲一条车道的整趟：`base.png`（没车）+ `f000.png` 起的逐帧。

    `dry=True` 只把带子和起止 x 算出来打印，一帧都不渲 —— 这两个数错了
    就是几十分钟白渲，**先 dry 一次再开渲**。

    `only=[10, 40]` 只渲点名的那几帧（试拍车长什么样 / 补渲挂掉的一帧）。
    """
    lane = CAR_LANES[lane_name]
    w, h = ((OUT_W // PREVIEW_DIV, OUT_H // PREVIEW_DIV) if preview
            else (OUT_W, OUT_H))
    g, gl = build("base")
    sc = setup((w, h), samples=(PREVIEW_SAMPLES if preview else CAR_SAMPLES),
               engine="CYCLES", exposure=EXPOSURE)
    sc.cycles.max_bounces = 6
    cam = camera(loc=CAM_LOC, look_at=CAM_AIM, focal=CAM_FOCAL)
    bpy.context.view_layer.update()
    _cull_for_band(gl)
    y0, y1 = _band(cam, w, h)
    sc.render.use_border = True
    sc.render.use_crop_to_border = True
    sc.render.border_min_x = 0.0
    sc.render.border_max_x = 1.0
    sc.render.border_min_y = 1.0 - float(y1) / h
    sc.render.border_max_y = 1.0 - float(y0) / h
    x_lo, x_hi = _car_span(cam, lane, w, h)
    step = CAR_SPEED / float(CAR_FPS) * lane["dir"]
    n = max(2, int(round(abs(x_hi - x_lo) / abs(step))) + 1)
    print("[gate/car] %s  band y=%d..%d (%d px)  x %.1f -> %.1f  %d 帧 @%dfps"
          % (lane_name, y0, y1, y1 - y0, x_lo, x_hi, n, CAR_FPS))
    import json
    meta = {"lane": lane_name, "band": [0, y0, w, y1 - y0], "fps": CAR_FPS,
            "frames": n, "size": [w, h]}
    out_dir = os.path.join(RENDER, "gate_car", lane_name)
    os.makedirs(out_dir, exist_ok=True)
    if dry:
        print("[gate/car] dry —— 不渲。带子 %d 行 / %d 帧" % (y1 - y0, n))
        return meta
    with open(os.path.join(out_dir, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    # 没车的那一张：后期拿它相减找"哪儿是车"
    render("gate_car/%s/base" % lane_name)
    if save:
        save_blend("gate/gate_car_" + lane_name)
    for i in range(n):
        if only and i not in only:
            continue
        x = x_lo + step * i
        car(g, M_CAR_CACHE[0], gl, x, lane)
        render("gate_car/%s/f%03d" % (lane_name, i))
        _drop_car(g, gl)
    return out_dir


## ## 车灯的光晕**不在 Blender 里做**（2026-09-08 踩过一次）
##
## 第一版给车那一趟挂了合成器的 Glare（雾状光晕）。Blender 5 把合成器从
## `scene.node_tree` 挪成了 `scene.compositing_node_group` —— 一个独立的
## 节点组，得自己开进出口。照 5.x 的写法接完，**渲出来整条带子是全黑的**
## （节点组的输入没接上渲染结果，输出就是零），而且**一声不响**：
## Blender 正常退出、PNG 正常写盘、171 帧全是黑的，直到后期拿去相减
## 才发现 max=0。
##
## 光晕改到后期做（`post_gate_anim.py` 的 `bloom()`）：那儿本来就要把车
## 从背景里切出来，顺手对亮的地方做一次高斯扩散再加回去，效果一样，
## 而且**只作用在车那一小块上**，不会顺带把门厅的灯也糊一圈。


## `build()` 里那份材质表 —— `main_car` 每帧要重建车，得拿得到它。
M_CAR_CACHE = [None]


## 渲车那条带子时**把楼上那些屋里的灯关掉**。
##
## 带子只有画面最底下 425 行（广场 + 路 + 门厅最下面一点）。二到六层那十四盏
## 屋里的面光离它十五米开外、又被外墙挡着，对带子里的像素**贡献不到一个色阶**，
## 但每一盏都要进光树、每根光线都要采一遍 —— 一帧 38 秒里有一多半花在这上面。
##
## 关掉安全吗：后期是拿**同一次会话渲的 `base.png`** 去减帧的，
## 两边都没有这些灯，没变的地方仍然逐像素对得上；切出来的图层只有车那一块，
## 那块的颜色本来就跟屋里的灯无关。
CULL_FOR_BAND = ("rm_lt_", "core_lt_", "exec_lt")


def _cull_for_band(gl):
    n = 0
    for o in list(gl.objects):
        if o.name.startswith(CULL_FOR_BAND):
            bpy.data.objects.remove(o, do_unlink=True)
            n += 1
    print("[gate/car] 关掉楼上 %d 盏屋里的灯（带子照不到，白采样）" % n)


def _drop_car(g, gl):
    """把上一帧那辆车（连它的灯）从场景里删干净。

    **一帧一删**，不能只挪位置：车灯是 SPOT，挪位置的话上一帧留下的
    `car_beam` 会跟这一帧的叠在一起，第二帧起路面就白了。
    """
    for coll in (g, gl):
        for o in list(coll.objects):
            if o.name.startswith("car_"):
                bpy.data.objects.remove(o, do_unlink=True)


print("[build_gate] 已载入。main() / main(preview=True)")
