"""
build_jumpscare.py —— 跳杀序列（每只角色 16 帧 PNG）

**为什么不是视频**：Godot 4 的 VideoStreamPlayer 只吃 Ogg Theora，没有
alpha、起播不是帧精确的、画质也糊。跳杀就 0.6 秒，PNG 序列又小又可控。

思路跟 build_char.py 一脉相承 —— 不是画一张角色图再糊上去，而是把牛真的
摆进**办公室的 3D 场景**里，用一台广角透视相机站在玩家眼睛的位置拍。
所以透视、地面阴影、墙上的反弹光全是真的。

跟 build_char 的三点不同：
1. 办公室平时是**全景**相机 (cam_pano, 150 度等距柱状) 渲 2048x720 的可横滚
   背景；跳杀是你自己的眼睛在看，得换成普通透视相机（25mm 广角）。
2. 不用渲遮罩 —— 跳杀是整屏事件，不透明，没有抠图这一步。
3. **要摆骨骼**。niulai_manifest.json 说这个模型带 Idle/Walk/Jog/Interact
   四段动画，但那是那个 Godot 工程里的说法 —— 这个 glb 文件本身
   `animations` 数组是**空的**（用 struct 解 glb 的 JSON 块验过）。
   好在骨架是完整的人形命名（hips/spine/chest/head/upperarm_*/...），
   所以这里逐帧手摆。

## 两个关键做法

**头部锚点是解出来的，不是猜的。** KEYS 表给的是「**头**要落在相机前方多少米、
偏多少」，不是脚的位置 —— 观众看到的是脸的大小和位置。但摆完骨骼（含胸部
前倾、脖子仰角）之后头会跑掉，所以流程是：先摆姿势 → 量出头骨在世界空间的
实际位置 → 把整个 Empty 平移这个差值。刚体变换，一次就精确对齐。

**骨骼旋转在世界空间做。** glTF 导入后骨骼的局部轴向是任意的（roll 不可控），
按局部轴转纯属撞运气。换算到世界空间转再换回去，X = 左右轴（点头/抬臂）、
Z = 竖直轴（转身/扭头），所见即所得。轴向是渲了一张 8 格对照表验的。

## 没骨架的角色

狼那个 glb 里 `skins=0`，一根骨头都没有，而且是**四足**的。所以它走的是
另一条岔路：不摆骨骼，整只当刚体转；「脸心」不靠 head 骨而是按几何量
（最靠前 + 上半身高度那一坨顶点）。分岔点在 calibrate_face / head_world /
place_char 三处，登记表里的 `rigged` 是总开关。

    D:/blender.exe -b --python art/script/headless.py -- jumpscare niulai
    D:/blender.exe -b --python art/script/headless.py -- jumpscare wolf
    D:/blender.exe -b --python art/script/headless.py -- jumpscare cats 0 8 15  # 只渲这几帧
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
import build_office
importlib.reload(build_office)

from mathutils import Matrix

## 牛来爸那两个数，量出来的（靶子是牛来那一档：f08 平均亮度 0.572 / 饱和 0.395）。
##
## **饱和对上了，亮度对不上，这是有意认的。** 落点实测 f08 亮度 0.411 / 饱和 0.393。
## val 从 0.85 提到 1.23（+45%）只把亮度抬了 6% —— AgX 在高光段压得很狠，
## 再往上加只会把他洗成一只荧光橙的牛，"棕褐色 + 蓝角"这个人设就没了。
## 他本来就比牛来那身浅茶色暗一档（跟狼是同一类问题，那只给到 1.30 也仍然偏暗）。
SAT_JS, VAL_JS = 1.05, 1.23

## 牛来爸的取景两参数，见 CHARS["cow_father"]。
##
## head_bias 是**渲对照表挑的**（-60/-40/-20/0/+20/+40 六档，f15，
## 出图在 art/render/jumpscare/_bias/_sheet.png）：
##   -60/-40  下巴翘起来，满屏是口鼻底面，眼睛全没了
##   **-20**  眉骨 + 眼睛 + 两只角 + 口鼻同框，正对镜头 —— 取这一档
##   0/+20/+40 一路低头，最后只剩脑门和角根
## 也就是说这副骨架的 rest pose 比 head_pitch() 的假设**低头 20 度**。
##
## d_k=1.55：他的头（含那对角）比牛来的大一大截 —— 同样归一化到 1.95 m，
## 脸的高度牛来 0.566 m、他 0.768 m。照牛来那串 d 走，最后几帧就是一堵口鼻墙。
HEAD_BIAS_PAPA, D_K_PAPA = -20.0, 1.55

## 成年牛来的取景 / 配色参数。**跟别的角色一样是量出来的。**
##
## `D_K_ADULT = 0.70`：**这一只的 d_k 不是按头多大算的，是按"脸能不能糊满
## 屏幕"量的**，跟另外几只的理由不一样，别照着头部高度去推。
##
## 头部高度确实同档（这只 0.370 m，牛来 0.390，`calibrate_face()` 会印出来），
## 但**这只是个薄片**（单张正面图生 3D，进深只有身高的 19%，
## 见 build_niulai_adult.py）。牛来的口鼻比脸心还往前伸 **0.29 m**，
## 所以把脸心摆到 0.46 m 时鼻尖已经怼到 0.17 m；这只的最前点只比脸心
## 前 0.036 m —— 同样摆到 0.46 m，整只都在半米开外。
##
## 实测的后果：**角色占画幅**这一列（post_jumpscare 会印）
##     牛来        10% -> 52%
##     牛来爸       4% -> 42%
##     这只 d_k=1.00 7% -> 31%，而且 f08 之后基本不涨了
## 也就是最后那几帧根本不"扑"到脸上，只是一只站在半米外的牛。
## 按面积随 1/d^2 反解，0.70 把末帧拉回 50% 上下 —— 跟牛来同档。
D_K_ADULT = 0.70
##
## `SAT/VAL`：靶子是牛来的 f08（**平均亮度 0.5719 / 平均饱和 0.3948**，
## 从 art/render/jumpscare/niulai/f08.png 量的）。中性（1.00/1.00）下这只是
## 0.4545 / 0.5664 —— 比牛来暗一档、饱和高得多。
## **饱和不追平**，理由跟房间图那边一样（build_char.CHARS 里那段）：
## 这个模型的贴图本身就橙得多，硬压到 0.39 会把它洗成灰粉色，
## 「认得出是牛来」优先于对齐一个数。
FACE_DZ_ADULT = 0.26
## 落点实测（f08）：**亮度 0.5296 / 饱和 0.4063**，靶子 0.5719 / 0.3948。
## 饱和几乎正中，亮度差 7% —— 不再往上追：牛来爸那条注释已经量过，
## val 从 0.85 提到 1.23（+45%）只把亮度抬了 6%，AgX 在高光段就是这么压的，
## 再加只会把它洗成一只荧光橙的牛。
SAT_ADULT, VAL_ADULT = 0.85, 1.15

# ---------------------------------------------------------------- 角色登记表
## key 跟 build_char.CHARS 一致（= 脚本名），三个 glb 都在 niulai/ 一个目录里。
##
## **rigged 是这张表里最要紧的一项**：狼那个 glb 里 skins=0、一根骨头都没有
## （用 struct 解 glb 的 JSON 块验过，见文件头）。没骨架就摆不了姿势，
## 只能整只当刚体转 —— 下面 place_char / calibrate_face / head_world
## 三处都为这条分了岔。
##
##   d_k   KEYS 里 d（脸心离镜头多少米）的缩放。**这是"头多大"的补偿**：
##         KEYS 那串距离是照牛来的脑袋调的，而同样归一化到 1.95 米高时，
##         各只的头大小差很多（实测头部区域高度：牛来 0.390、牛妈妈 0.627，
##         1.61 倍）。头大的用同一个 d，最后几帧就是一堵口鼻墙、眼睛全被挤
##         出画幅，认不出是谁。乘上这一项把**脸在画面里的视角大小**拉回同一档。
##   hz_k  KEYS 里 hz（头高出眼睛多少米）的缩放。狼是四足的，头本来就在
##         1.3 米上下，按牛来那套 hz=0.59 去够 1.74 米的话，会被贴地护栏
##         一路怼回地面，等于白算。乘 0.35 之后目标高度落在它够得着的范围里。
##   pit_k **两个分支含义不同**：
##         有骨架 —— KEYS 里 pit 直接当身体前倾角用（脖子会自己负回来），
##                   这一项恒为 1.0，只是占个位。
##         没骨架 —— 身体转多少脸就转多少，pit 直接用会把鼻子怼进地里。
##                   实际角度 = 「让脸正对镜头」的解 + pit * pit_k，
##                   所以这一项是**额外前压**的比例，不是绝对角度。
CHARS = {
    "niulai": dict(
        folder="niulai", glb="niulai-front-reference-v1-v7.glb",
        height=1.95,        # 跟 build_char 一致，11 个房间里的牛就是这么高
        # head_bias 渲了 -40/-20/0/+20/+40/+60/+80/+90/+120 九档对照表挑的：
        # **0 就是对的**，这只的 rest pose 跟解算的假设一致，脖子不用额外修正。
        # 往负走口鼻会翘起来盖住眼睛，往正走只剩脑门。（豹那只要 +40，别照抄。）
        #
        # d_k=1.61 是**量出来的**：同样归一化到 1.95 米高，头部区域的高度
        # 牛来 0.390 m、她 0.627 m，1.61 倍。KEYS 那串距离是照牛来的脑袋调的，
        # 她照搬的话 f05 之后就是一堵口鼻墙、眼睛全挤出画幅（对照图验过）。
        # 乘 1.61 之后每一帧的脸在画面里的视角大小跟牛来同档。
        rigged=True, hz_k=1.00, pit_k=1.00, head_bias=0.0, d_k=1.61,
        sat=0.86, val=1.00, rough=0.86, spec=0.14, sheen=0.40,
    ),
    "cats": dict(          # 豹 —— 骨骼命名跟牛来**一模一样**，POSE 表直接通用
        folder="niulai", glb="leopard-v5.glb",
        height=1.95,
        # head_bias：脖子仰角的**每只角色常量修正**，见 head_pitch()。
        # 骨骼名一样不等于 rest pose 一样。这只按牛来那套解出来的 head_x
        # 是 -39.7 度，摆出来 f04 之后满屏是脑门、五官全看不见；
        # 渲了一张 6 格对照表（bias 30/40/50/60/70/80）挑出来 +40 最正 ——
        # 也就是**这只的头基本不用转**，rest pose 已经是"看着你"的角度了。
        # 小于 +40 会低头露脑门，大于 +40 会抬下巴丢眼睛。
        rigged=True, hz_k=1.00, pit_k=1.00, head_bias=40.0,
        sat=0.86, val=1.04, rough=0.86, spec=0.14, sheen=0.40,
    ),
    "wolf": dict(          # 狼 —— 四足 + **无骨架**
        folder="niulai", glb="wolf-v5.glb",
        height=2.10,        # 这是**体长**，最大边是 Y 不是 Z（见 build_char）
        rigged=False, hz_k=0.35, pit_k=0.22, head_bias=0.0,
        # 近黑写实毛，闪光灯下也容易糊成一团黑剪影，明度要往上提
        sat=0.92, val=1.30, rough=0.90, spec=0.10, sheen=0.25,
    ),
    "snack": dict(         # 蛇 —— **无骨架**，跟狼走同一条刚体分支
        folder="niulai", glb="snake-v3.glb",
        # 这是**体高**：它立起来是个薄薄的 S 形，最大边就是高度。
        # 1.30 比另外几只矮一截 —— 它本来就是条蛇，不是站着的玩偶。
        height=1.30,
        # hz_k 跟狼同理：头在 0.80 m 上下，按直立那套 hz 去够 1.74 m
        # 会被贴地护栏一路怼回地面。
        rigged=False, hz_k=0.45, pit_k=0.20, head_bias=0.0,
        # **2026-09-01 重标定**：原来是 sat=0.90 / val=1.20，那是在
        # _skin_char 的 `is` 比较 bug 下写的（SAT/VAL 从来没生效，等效 1.0）。
        # bug 修好之后第一次真渲出来实测：平均亮度 0.784、平均饱和 **0.075** ——
        # 五只里最亮、最灰，屏幕上是一根发白的管子，看不出是蛇。
        # 对照组：牛来 0.734/0.356，牛妈妈 0.721/0.366，狼 0.451/0.095。
        #
        # 这个模型的底图本身就偏灰（回头看那张 look_back 在完全另一套光下
        # 实测饱和也才 0.110），所以 sat 得**往上**给而不是往下压 ——
        # 0.90 是在压一个已经没什么颜色的东西。1.60 把有效饱和拉到 0.12 上下，
        # 跟狼同档（狼 0.095 是能接受的，它本来就是近黑写实毛）。
        # val 从 1.20 压到 0.88，把亮度带回 0.72 那一档。
        sat=1.60, val=0.88, rough=0.88, spec=0.16, sheen=0.10,
    ),
    ## 牛来升级体（成年牛来）—— **不是第六只，是牛来换了个形态**
    ## （用户令 2026-09-07「跳杀也是会跟着变」）。商店买了「牛来升级系统」
    ## 并且开着开关的那一夜，`code/toy1.gd` 播的是这一套 16 帧，
    ## `2d/fx/jumpscare/niulai.png` 那一套一帧都不出现。
    ##
    ## **无骨架**（图生 3D 出来的 glb，skins=0），走狼/蛇那条刚体分支。
    ##
    ## `yaw0` 是这张表里给它新开的一项：狼和蛇都天然面朝 -Y，
    ## 这一只面朝 **-X**（四视图核过，见 build_niulai_adult.py 的「朝向」）。
    ## 不先把朝向掰过来的话，**三处会同时错**：
    ##   · `calibrate_face` 的无骨架分支是按 y 取"最靠前的 30%"找脸的，
    ##     对 -X 朝向的模型那取到的是**左半边身子**；
    ##   · `place_char` 的 `Euler((pit, 0, yaw), "XYZ")` 里 Rx 是绕**局部** X 轴，
    ##     对 -X 朝向的模型那是**翻滚**不是前倾；
    ##   · KEYS 里那串 yaw 抖动也就跟着变成了绕着脸的轴转。
    ## 所以 `pre_yaw()` 把这 90 度**烤进子物体**，holder 自己的旋转留给
    ## place_char 用 —— 见那个函数的注释。
    "niulai_adult": dict(
        folder="niulai", glb="niulai-adult-v1.glb",
        # **1.95，跟牛来/豹/牛妈妈同一档**，不是房间图里那个 2.10。
        # KEYS 那串距离是照 1.95 米高的脑袋调的；这里改高只会让整段构图偏，
        # "升级体比较大"这件事由房间图和门口那两张去表现，跳杀是一张糊满
        # 屏幕的脸，大小本来就由 d/d_k 说了算。
        height=1.95,
        rigged=False, yaw0=90.0, smooth=True,
        # **0.70 不是 0.5**：它是个大肚子的 Q 版，肚子跟口鼻一样往前凸，
        # 按默认那条线圈出来的"头"里混着整个胸腹，脸心会掉到脖子下面。
        # 见 calibrate_face() 的注释。
        head_z=0.70,
        # 几何法解出来的脸心还是低了 —— 下巴和垂肉都算进了那坨顶点。
        # **0.26 是渲对照表挑的**（0.10 / 0.18 / 0.26 三档，各出 f08 + f15）：
        # 0.10 和 0.18 的 f08 都把犄角切在画幅外，0.26 才是
        # 「整颗头 + 两只角 + 脸」同框。对照图是一次性的，渲完就删了；
        # 要重来的话把这三档写进一个小脚本、把 OUT 改成
        # "jumpscare/_dz/<档位>" 再拼图看。
        face_dz=FACE_DZ_ADULT,
        # hz_k=1.00：它是直立的，头本来就在 1.7 米上下，跟牛来同档
        # （狼 0.35 / 蛇 0.45 那两个是给四足和贴地的角色用的，别照抄）。
        hz_k=1.00,
        # pit_k：无骨架分支里这是**额外前压**的比例，不是绝对角度。
        # 狼 0.22 / 蛇 0.20；这只是直立的，扑下来要更狠一点。
        pit_k=0.28, head_bias=0.0,
        # d_k / sat / val 见下面 ADULT_* 三个常量（都是量出来的）。
        d_k=D_K_ADULT, sat=SAT_ADULT, val=VAL_ADULT,
        rough=0.86, spec=0.14, sheen=0.40,
    ),
    "cow": dict(           # 牛妈妈 —— 直立体型，骨架跟牛来同一套命名
        folder="niulai", glb="cow-mother-v4.glb",
        height=1.95,        # 跟牛来/豹同一档，跳杀里三只脸的大小才一致
        # head_bias 是**渲对照表量出来的**（0/15/30/45/60 五档 + 一档负的），
        # 不是猜的 —— 见 head_pitch() 的注释：骨骼名一样不代表 rest pose 一样。
        # head_bias 渲了 -40/-20/0/+20/+40/+60/+80/+90/+120 九档对照表挑的：
        # **0 就是对的**，这只的 rest pose 跟解算的假设一致，脖子不用额外修正。
        # 往负走口鼻会翘起来盖住眼睛，往正走只剩脑门。（豹那只要 +40，别照抄。）
        #
        # d_k=1.61 是**量出来的**：同样归一化到 1.95 米高，头部区域的高度
        # 牛来 0.390 m、她 0.627 m，1.61 倍。KEYS 那串距离是照牛来的脑袋调的，
        # 她照搬的话 f05 之后就是一堵口鼻墙、眼睛全挤出画幅（对照图验过）。
        # 乘 1.61 之后每一帧的脸在画面里的视角大小跟牛来同档。
        rigged=True, hz_k=1.00, pit_k=1.00, head_bias=0.0, d_k=1.61,
        # **别再压饱和了。** 跳杀是闪光灯怼脸，本身就把颜色洗掉一大截：
        # sat=0.78 渲出来实测平均饱和只剩 0.201，而牛来是 0.353、豹 0.269 ——
        # 她成了一头奶油色的牛，"黄色牛妈妈"这个人设直接没了。
        # 注意另外三只是在 _skin_char 那个 bug 下渲的（SAT/VAL 从未生效，
        # 等效 sat=val=1.0），所以要跟她们同档，这里就得给 1.00。
        # val 反过来要压：实测 0.80 时平均亮度 0.671 > 牛来的 0.613，
        # 按 0.80*0.613/0.671 折下来取 0.73。
        sat=1.00, val=0.73, rough=0.86, spec=0.14, sheen=0.40,
        # **必须摘 action。** 这个 glb 自带 4 段动画（Idle/Interact/Jog/Walk），
        # glTF 导入器会把 Idle 挂上去，动画系统每次求值都往 pose bone 的
        # matrix_basis 上写 —— 跟这里手摆的姿势抢同一个地方。
        # 牛来那个 glb 是 0 段动画，所以这套机器一直没碰上这条。
        drop_action=True,
    ),
    "cow_father": dict(    # 牛来爸 —— 骨架是我们自己绑的，命名照抄这一套
        folder="niulai", glb="papa-v2-rigged.glb",
        height=1.95,        # 跟另外三只同一档，跳杀里几张脸的大小才一致
        # **他的胳膊不参与形变**（build_papa.py 里 use_deform=False：这个模型
        # 手臂跟躯干是连续的一块几何，硬绑上去一抬手就把肚子拽走）。所以 POSE
        # 表里 ax/ay 那两列对他等于空转 —— 不是写错了，是他没有能张开的胳膊。
        # 会动的是 hips（holder 的 pit 前倾）/ chest（含胸拧腰）/ head（脸怼镜头），
        # 扑击感全靠这三样 + 相机滚转。
        #
        # d_k / head_bias 见上面那两个常量（都是渲对照表挑出来的）。
        rigged=True, hz_k=1.00, pit_k=1.00, head_bias=HEAD_BIAS_PAPA, d_k=D_K_PAPA,
        # 闪光灯怼脸会把颜色洗掉一截，所以这里**不压饱和**（跟牛妈妈同理）。
        # val 是量出来的：靶子是牛来那一档（平均亮度 0.613 / 平均饱和 0.353）。
        sat=SAT_JS, val=VAL_JS, rough=0.86, spec=0.14, sheen=0.38,
    ),
}

# glb 里可能夹带一颗 2 米的多面球，比牛本体还大；不扔掉 target_size 会拿它当基准
DROP = ("棱角球", "Icosphere", "Sphere")

# use() 填的模块级全局量
CHAR = FOLDER = GLB = OUT = None
HEIGHT = HZ_K = PIT_K = None
HEAD_BIAS = 0.0
RIGGED = True
DROP_ACTION = False
YAW0 = 0.0
SMOOTH = False
HEAD_Z = 0.5
FACE_DZ = 0.0
D_K = 1.0
SAT = VAL = ROUGH = SPEC = SHEEN = None

CAM = build_office.CAM_LOC  # (0.0, -1.20, 1.15) 坐在值班台后面的眼高
FOCAL = 25.0                # 广角。25mm 下 0.46m 处画幅宽 0.66m —— 一张脸刚好塞满
SIZE = (1280, 800)          # 视口 2560x1600 的一半，进游戏 x2 正好铺满、不拉伸


def use(who):
    """切到某只角色。之后 build() / build_all() 读的都是这些全局量。"""
    if who not in CHARS:
        raise KeyError("没登记的角色 %r，已有：%s" % (who, list(CHARS)))
    c = CHARS[who]
    g = globals()
    g["CHAR"], g["FOLDER"], g["GLB"] = who, c["folder"], c["glb"]
    g["HEIGHT"], g["RIGGED"] = c["height"], c["rigged"]
    g["HZ_K"], g["PIT_K"] = c["hz_k"], c["pit_k"]
    g["HEAD_BIAS"] = c.get("head_bias", 0.0)
    g["DROP_ACTION"] = bool(c.get("drop_action"))
    g["D_K"] = float(c.get("d_k", 1.0))
    # 朝向修正和平滑着色**一只一个**，见 pre_yaw() / smooth_char()
    g["YAW0"] = float(c.get("yaw0", 0.0))
    g["SMOOTH"] = bool(c.get("smooth"))
    g["HEAD_Z"] = float(c.get("head_z", 0.5))
    g["FACE_DZ"] = float(c.get("face_dz", 0.0))
    for k in ("sat", "val", "rough", "spec", "sheen"):
        g[k.upper()] = c[k]
    g["OUT"] = "jumpscare/" + who
    return c


use("niulai")               # 默认值 —— build_title.py 直接 J.build() 就靠这个

## 只出牛、透明底。房间照样搭、照样开灯 —— 它对**相机光线**隐身，但仍然给牛
## 打光、投影、反弹。所以牛身上是真实的办公室光照，不是棚拍贴纸。
## 想要"连办公室一起"的整幅版本，把这个改成 False 重跑即可。
CUTOUT = True

# ---- 角色材质：跟 build_char 同一套，但没那么克制 —— 这一下是打了闪光灯的，
#      饱和度留高一点才够冲；粗糙度照旧，毛绒不能反光像塑料。
#      具体数值一只一只在 CHARS 里给，use() 装进上面那几个全局量。

FILL_E = 26.0               # 底部补光在 1 米处的瓦数，实际按 d^2 缩放

# ---------------------------------------------------------------- 逐帧编排
# hx  头在画面里往右偏多少米（0 = 正中）
# d   头心在相机**前方**多少米。这是整段的节奏主轴：2.6 冲到 0.40
#     （不能再近了 —— 口鼻还要往前探 0.29 米；而且 25mm 在 0.46 米处画幅宽
#      0.66 米，一张 0.5 米宽的脸已经占 75%，再近相机一抖脸就出画）
# hz  头心相对眼高（1.15m）的高度差。**前段是正的** —— 牛站着 1.75 米高，
#     你坐着才 1.15 米，它的头本来就在你上方；扑到跟前才降到视线高度
# gnd 这一帧要不要踩在地上。前 5 帧看得见全身，脚必须落地；后面整幅是脸，
#     腿早出画了，再强行贴地反而扑不下来
# pit 身体前倾角，正 = 头朝相机压下来
# yaw 偏航抖动，正负交替 = 身子左右甩
# rol 相机滚转（度）—— 跟 yaw 反着打更晕
# sx/sz 相机自身的位移抖动（米）
# fl  主光倍率。前段暗，扑到脸上那几帧打到最亮，中间掉两帧做频闪
KEYS = [
    # hx      d      hz    pit  yaw  rol    sx     sz     fl   gnd
    (0.10,  2.600,  0.59,   6,  -8,   0,  0.00,  0.00, 0.55, 1),
    (0.02,  2.050,  0.58,  10,   7,  -3,  0.02,  0.01, 0.75, 1),
    (-0.08, 1.600,  0.54,  16,  -6,   4, -0.03, -0.01, 1.00, 1),
    (0.06,  1.260,  0.48,  22,   9,  -6,  0.04,  0.02, 1.25, 1),
    (-0.05, 1.000,  0.41,  27,  -7,   7, -0.05,  0.01, 0.45, 1),
    (0.04,  0.880,  0.34,  31,  10,  -9,  0.05, -0.02, 1.60, 0),
    (-0.06, 0.780,  0.27,  35,  -9,  10, -0.05,  0.02, 1.35, 0),
    (0.05,  0.720,  0.22,  30,  11, -11,  0.05,  0.02, 0.35, 0),
    (-0.04, 0.660,  0.18,  37, -10,  12, -0.05, -0.02, 1.85, 0),
    (0.04,  0.620,  0.15,  32,  12, -12,  0.05,  0.02, 1.55, 0),
    (-0.04, 0.580,  0.13,  39, -11,  13, -0.04,  0.03, 0.40, 0),
    (0.03,  0.560,  0.11,  33,  13, -13,  0.04, -0.03, 1.95, 0),
    (-0.03, 0.530,  0.10,  40, -12,  14, -0.04,  0.03, 1.70, 0),
    (0.03,  0.510,  0.09,  35,  12, -14,  0.04,  0.03, 2.05, 0),
    (-0.02, 0.480,  0.09,  41, -11,  15, -0.03, -0.03, 0.50, 0),
    (0.00,  0.460,  0.08,  37,   6, -15,  0.03,  0.03, 2.20, 0),
]

# 骨骼姿势，跟 KEYS 逐行对应。全部是**世界空间**的度数。
# ax  upperarm 绕 X。**负** = 双臂往前上方抬（对照表里 X-70 就是这个爪状）
# ay  upperarm 绕 Y，左正右负 = 双臂往两侧张开
# hd  head 绕 X 的**额外偏置**，不是绝对角度。
#     世界空间 Rx(+) 是把脸**往下**压（(0,-1,0) -> (0,-cos,-sin)），所以身体
#     前倾多少，脖子就得**负**回来多少。这个基准值由 head_pitch() 按
#     "脸正对镜头"解出来，这里只叠几度抖动 —— 正数低头、负数抬下巴。
#     第一版把它当绝对角度写成正的 30~45，等于在 27 度体前倾上又加了 30 度，
#     渲出来 f04 之后整幅全是没五官的头顶。
# hz  head 绕 Z = 扭头
# cz  chest 绕 Z = 拧腰，正负交替让上半身左右晃
# cx  chest 绕 X = 含胸前压
# hs  head 骨骼缩放 —— 卡通式夸张，最后几帧脸再涨一圈
POSE = [
    # ax    ay   hd   hz   cz   cx    hs
    (-15,   10,   2,  -6,   8,   4, 1.00),
    (-28,   16,   1,   5, -10,   6, 1.00),
    (-40,   22,  -2,  -5,  12,   8, 1.02),
    (-52,   28,   3,   7, -14,  10, 1.03),
    (-62,   34,  -3,  -6,  15,  10, 1.04),
    (-74,   40,   4,   8, -16,  12, 1.05),
    (-82,   44,  -4,  -7,  17,  12, 1.06),
    (-78,   40,   5,   9, -15,  10, 1.05),
    (-88,   47,  -5,  -8,  18,  13, 1.08),
    (-83,   43,   6,  10, -16,  11, 1.07),
    (-92,   50,  -6,  -9,  19,  14, 1.05),
    (-86,   45,   7,  11, -17,  12, 1.08),
    (-95,   52,  -6, -10,  20,  14, 1.06),
    (-88,   47,   8,  10, -18,  12, 1.05),
    (-97,   54,  -7,  -9,  21,  15, 1.07),
    (-92,   50,   3,   4, -12,  13, 1.08),
]


def head_pitch(d, hz, pit, cx, bias):
    """脖子该仰多少度，才能让脸正对着镜头。

    头会**继承**身体的前倾（holder 的 pit）和含胸（chest 的 cx），所以脖子
    要先把这两样负回来；再补上相机的仰角 —— 头在眼睛上方 hz、前方 d，
    连线跟水平面成 atan2(hz, d)，脸得同样低头这么多才是"看着你"。

    最后叠一个每只角色的常量 HEAD_BIAS：**骨骼名一样不代表 rest pose 一样**，
    换个模型这套解算会整体偏几十度（豹就是），靠渲对照表量出来补回去。
    正数低头、负数抬下巴。
    """
    return math.degrees(math.atan2(hz, d)) - (pit + cx) + bias + HEAD_BIAS


# ---------------------------------------------------------------- 骨骼
def clear_pose(arm):
    """matrix_basis 清零才是真复位。

    逐骨骼写回缓存的 pose.matrix 是**错的**：matrix 是骨架空间的，
    改完父骨骼会连带把子骨骼推走，写回顺序稍有不同结果就不一样
    （对照表第一版就因为这个，"只转头"那格连胳膊都抬起来了）。
    """
    for b in arm.pose.bones:
        b.matrix_basis = Matrix()
    bpy.context.view_layer.update()


def rot_bone(arm, name, axis, deg):
    """绕**世界空间**的某根轴转某块骨头，绕它自己的骨头端点转。

    glTF 导入后骨骼局部轴向不可控，按局部轴转是撞运气；换到世界空间
    转完再换回去，X/Y/Z 就是所见即所得的左右/前后/上下。
    """
    if abs(deg) < 1e-4 or name not in arm.pose.bones:
        return
    pb = arm.pose.bones[name]
    M = arm.matrix_world
    mw = M @ pb.matrix
    piv = mw.translation.copy()
    mw.translation = (0.0, 0.0, 0.0)
    mw = Matrix.Rotation(math.radians(deg), 4, axis) @ mw
    mw.translation = piv
    pb.matrix = M.inverted() @ mw
    bpy.context.view_layer.update()


def apply_pose(arm, row, head_x):
    """摆一帧。**必须从父到子**：先胸后头再胳膊，反过来父骨骼会把子骨骼推翻。

    head_x 是解出来的绝对抬头角（见 head_pitch），row 里那一列只是叠加的抖动。
    """
    if arm is None:                      # 没骨架就没有"姿势"这回事
        return
    ax, ay, _hd, hz, cz, cx, hs = row
    clear_pose(arm)
    rot_bone(arm, "chest", "Z", cz)
    rot_bone(arm, "chest", "X", cx)
    rot_bone(arm, "head", "X", head_x)
    rot_bone(arm, "head", "Z", hz)
    for side, s in (("l", 1.0), ("r", -1.0)):
        rot_bone(arm, "upperarm_" + side, "X", ax)
        rot_bone(arm, "upperarm_" + side, "Y", ay * s)
    if "head" in arm.pose.bones and abs(hs - 1.0) > 1e-4:
        arm.pose.bones["head"].scale = (hs, hs, hs)   # 转完再压缩放，别被 matrix 冲掉
        bpy.context.view_layer.update()


FACE_LOCAL = None           # 脸心在 head 骨局部坐标里的位置，calibrate_face() 填


def _rest_points(holder, arm):
    """静止姿势、holder 归零之后的全部网格顶点（世界坐标）。"""
    if arm is not None:
        clear_pose(arm)
    holder.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
    holder.location = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in _meshes_under(holder):
        ev = o.evaluated_get(dg)
        m = ev.matrix_world
        pts += [m @ v.co for v in ev.data.vertices]
    return pts


def calibrate_face(holder, arm):
    """量出「脸心」的位置，构图就以它为准。返回的是**局部坐标**：
    有骨架时是 head 骨的局部系，没骨架时是 holder 的局部系 ——
    这样摆完姿势/转完身，head_world() 乘回去就自动跟着走。

    为什么不能拿骨尾或头部重心当锚点：这颗头是个大圆球，**重心在颅顶**
    （实测头部区域顶点重心 z=1.754，而口鼻尖在 z=1.543）。把重心摆到画面
    中心，等于把脸挤到画幅下沿 —— f09 之后满屏是脑门就是这么来的。

    有骨架：取颈关节以上的顶点，再只留 y 最靠前的 45%（那就是脸：眉骨 +
    眼 + 口鼻），求重心。

    没骨架（狼）：没有"颈关节"可依，改用几何。模型一律面朝 -Y（朝向不对的
    先让 `pre_yaw()` 掰过来），所以先按 y 取最靠前的 30%，再在其中只留
    **HEAD_Z 那条高度线以上**的 —— 这一步不能省：四足动物的前爪跟鼻子的
    y 差不多靠前，不按高度筛的话脸心会被前爪拽到地面上去。
    剩下的就是脑袋，再取其中最靠前的 45% 当脸。

    ## `head_z`：那条高度线在哪，**一只一个**（2026-09-07 加）

    默认 0.5（身高一半），狼和蛇一直用的就是这个。成年牛来照这个走会出事：
    它是个**大肚子的 Q 版**，肚子往前凸得跟口鼻一样远，"上半身 + 最靠前"
    圈出来的是**胸腹**，解出的脸心落在 z=1.436（1.95 米高的模型），
    比真正的眼睛低了二十多厘米。摆位是把脸心对到目标点的，于是 f08 之后
    整颗头都顶到画幅外面，屏幕上只剩下巴和胸口（对照图
    art/render/jumpscare/niulai_adult/ 第一版）。
    改成 0.70 之后那条线抬到脖子上方，圈出来的才是脑袋。

    **别把默认值改掉** —— 狼和蛇那两套图是按 0.5 渲的、已经进游戏了。
    """
    pts = _rest_points(holder, arm)
    if not pts:
        raise RuntimeError("%s 一个网格顶点都没有" % CHAR)

    if arm is not None:
        pb = arm.pose.bones["head"]
        bone = arm.matrix_world @ pb.matrix
        joint_z = bone.translation.z
        head = [p for p in pts if p.z > joint_z - 0.02]
        if not head:
            return Vector((0.0, pb.length, 0.0))
    else:
        zs = [p.z for p in pts]
        zlo, zhi = min(zs), max(zs)
        zmid = zlo + (zhi - zlo) * HEAD_Z
        ys = sorted(p.y for p in pts)
        front = ys[max(0, int(len(ys) * 0.30) - 1)]
        head = [p for p in pts if p.y <= front and p.z >= zmid]
        if not head:                       # 兜底：真没有就退回"最靠前的 10%"
            cut = ys[max(0, int(len(ys) * 0.10) - 1)]
            head = [p for p in pts if p.y <= cut] or pts

    cut = sorted(p.y for p in head)[max(0, int(len(head) * 0.45) - 1)]
    face = [p for p in head if p.y <= cut] or head
    c = sum(face, Vector()) / len(face)
    # **最后一道人工修正**（CHARS 的 `face_dz`，默认 0）。
    # 几何法只能算出"最靠前那坨顶点的重心"，它跟"观众觉得脸在哪"差多少
    # 一只一个样 —— 成年牛来的下巴和垂肉都算进了那坨，重心被拽低 0.18 m，
    # 摆位把它对到目标点之后眼睛整个顶到画幅外面（渲了 0/0.10/0.18/0.26
    # 四档对照表挑的）。往上加就是把整只往下挪。
    c = c + Vector((0.0, 0.0, FACE_DZ))
    # 头部区域的高度是 **d_k 的量法**（见 CHARS 的 d_k 那条：靶子是牛来的
    # 0.390 m），所以顺手印出来，省得再写一个量脚本。
    hz_lo = min(p.z for p in head)
    hz_hi = max(p.z for p in head)
    print("[jumpscare] 脸心世界坐标 %s（%s；头部顶点 %d，取最前 %d；"
          "头部区域 z %.3f..%.3f = %.3f m -> d_k 参考 %.2f）"
          % (tuple(round(v, 3) for v in c),
             "骨架" if arm is not None else "无骨架/几何",
             len(head), len(face), hz_lo, hz_hi, hz_hi - hz_lo,
             (hz_hi - hz_lo) / 0.390))
    return (bone.inverted() @ c) if arm is not None else (
        holder.matrix_world.inverted() @ c)


def head_world(holder, arm):
    """脸心在世界空间的位置。构图、头部俯仰解算都以它为锚。

    FACE_LOCAL 存在哪个空间，这里就得从哪个空间乘回去 —— 见 calibrate_face。
    """
    if arm is None:
        return holder.matrix_world @ FACE_LOCAL
    pb = arm.pose.bones["head"]
    return arm.matrix_world @ (pb.matrix @ FACE_LOCAL)


# ---------------------------------------------------------------- 摆位
NEAR_MIN = 0.055            # 网格离镜头至少留这么多米，配 CLIP_START 用
CLIP_START = 0.015          # 相机近裁剪面。默认 0.1 米 —— 口鼻怼到 5 厘米就被切没了


def mesh_bounds(holder):
    """摆完姿势后角色网格的真实包围盒（走 depsgraph，含骨骼形变）。

    不能用 object.bound_box —— 那是**静止姿势**的盒子，骨骼摆过之后完全不作数。
    """
    dg = bpy.context.evaluated_depsgraph_get()
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in _meshes_under(holder):
        ev = o.evaluated_get(dg)
        m = ev.matrix_world
        for v in ev.data.vertices:
            w = m @ v.co
            for i in range(3):
                lo[i] = min(lo[i], w[i])
                hi[i] = max(hi[i], w[i])
    return lo, hi


def place_char(holder, arm, hx, d, hz, pit, yaw, gnd, row):
    """先定朝向、摆姿势，再把整个人平移到「头正好落在目标点」，最后过两道护栏。

    不预先算头高：摆完骨骼之后头的实际位置跟静止姿势差很多（胸前倾 +
    脖子上仰，前后能差十几厘米，在 0.4 米的距离上就是三成的构图误差）。
    整体是刚体平移，量一次差值补一次就精确了。

    两道护栏都是**自纠正**的，实测出来的数，不靠手调：
    · 贴地：gnd 帧把包围盒底**对齐**到 z=0（抬上来也压下去）。第一版 hz
      符号写反，牛整个陷到地下 0.99 米，画面里只剩个头顶在桌子后面。
    · 近裁剪：牛的口鼻比头心还往前伸 0.29 米（实测 y -0.419 vs -0.126），
      头心摆到 0.40 米时鼻尖离镜头只剩 0.09 米。所以既要把 clip_start
      压到 0.015，也要兜底保证不会真的穿进镜头里。

    **没骨架的角色（狼）走另一条岔路。** 身体转多少脸就转多少，KEYS 里那个
    一路涨到 41 度的 pit 直接用会把鼻子怼进地里、满屏后脑勺 —— 正是当初
    有骨架那版把 hd 当绝对角度写错时的同一个坑。所以这里改成解出「脸正对
    镜头」的角度（atan2(hz, d)），再按 pit_k 叠一点点额外前压当扑击感。
    """
    hz = hz * HZ_K              # 四足角色够不到 biped 那个头高，见 CHARS.hz_k
    if arm is not None:
        holder.rotation_euler = Euler((math.radians(pit), 0.0,
                                       math.radians(yaw)), "XYZ")
        bpy.context.view_layer.update()
        apply_pose(arm, row, head_pitch(d, hz, pit, row[5], row[2]))
    else:
        body = math.degrees(math.atan2(hz, d)) + pit * PIT_K
        holder.rotation_euler = Euler((math.radians(body), 0.0,
                                       math.radians(yaw)), "XYZ")
        bpy.context.view_layer.update()
    target = Vector((CAM[0] + hx, CAM[1] + d, CAM[2] + hz))
    holder.location = holder.location + (target - head_world(holder, arm))
    bpy.context.view_layer.update()

    lo, _ = mesh_bounds(holder)
    fix = Vector((0.0, 0.0, 0.0))
    if gnd:
        # **两个方向都要修**：陷进地里要拔上来，浮在半空也要压下去。
        # 只写 `if lo.z < 0` 的话，头部锚点一变（比如豹加了 head_bias 之后
        # 头不再前倾、整只被顶高）前几帧就悬空 0.37 米，看着像在飘。
        fix.z = -lo.z
    near = CAM[1] + NEAR_MIN
    if lo.y + fix.y < near:
        fix.y = near - lo.y                            # 整体往后推出镜头
    if fix.length > 1e-5:
        holder.location = holder.location + fix
        bpy.context.view_layer.update()
    return fix


def place_cam(cam, sx, sz, rol):
    cam.location = (CAM[0] + sx, CAM[1], CAM[2] + sz)
    aim(cam, (cam.location[0], cam.location[1] + 4.0, cam.location[2]))
    cam.rotation_euler.rotate_axis("Z", math.radians(rol))   # 相机自身滚转
    bpy.context.view_layer.update()


# ---------------------------------------------------------------- 灯
def remember(collection):
    """把原始亮度记在自定义属性里，之后按倍率调暗时才有基准。"""
    for o in collection.all_objects:
        if o.type == "LIGHT":
            o["js_base"] = o.data.energy


def dim(collection, k):
    """整组灯按倍率调暗。show() 只能全开全关，做不出"背景一点点沉下去"。"""
    for o in collection.all_objects:
        if o.type == "LIGHT" and "js_base" in o:
            o.data.energy = o["js_base"] * k


_EMIT = {}


def remember_emissive():
    """灯管本身是自发光材质，跟灯是两回事 —— 只调灯的话画面里那根 LED
    还是一样惨白，背景根本沉不下去。"""
    for m in bpy.data.materials:
        b = bsdf_of(m)
        if b is None or "Emission Strength" not in b.inputs:
            continue
        v = b.inputs["Emission Strength"].default_value
        if v > 1e-4:
            _EMIT[m.name] = v


def dim_emissive(k):
    for name, v in _EMIT.items():
        b = bsdf_of(bpy.data.materials[name])
        if b is not None:
            b.inputs["Emission Strength"].default_value = v * k


# ---------------------------------------------------------------- 搭场景
def _meshes_under(root):
    """递归收子节点 —— 网格是挂在 Armature 上的，Armature 才挂在 Empty 上，
    只看直接子节点会一个都找不到（第一版就是这么把整个办公室量进去的）。"""
    out, stack = [], [root]
    while stack:
        p = stack.pop()
        for o in bpy.context.scene.objects:
            if o.parent is p:
                stack.append(o)
                if o.type == "MESH":
                    out.append(o)
    return out


def pre_yaw(holder, deg):
    """把朝向修正**烤进 holder 的子物体**，让模型的局部 -Y 变成"正脸方向"。

    为什么不能直接写 `holder.rotation_euler.z = deg`：`place_char()` 每一帧
    都会整个覆写 holder 的 rotation_euler（`Euler((pit, 0, yaw), "XYZ")`），
    写在 holder 上的基准角第一帧就没了。

    也不能改成 `Euler((pit, 0, yaw + deg))`：那个 Euler 是 XYZ 序，
    **Rx 先转**，绕的是模型自己的左右轴 —— 只有模型已经面朝 -Y 时，
    局部 X 才真是"左右"。朝 -X 的模型按那样转出来是**翻滚**不是前倾。

    所以在这儿一次性把子物体绕 holder 的局部 Z 转过去。之后：
    calibrate_face 按 y 找脸、place_char 绕 X 前倾、KEYS 里的 yaw 抖动，
    三处都回到"模型面朝 -Y"这个共同假设上。

    `matrix_local` 就是相对 holder 的变换（holder 是 import_model 建的 Empty，
    子物体的 matrix_parent_inverse 已经算进 matrix_local 里了），左乘一个
    绕 Z 的旋转即可，位置和缩放都跟着一起转。
    """
    if abs(deg) < 1e-6:
        return 0
    R = Matrix.Rotation(math.radians(deg), 4, "Z")
    n = 0
    for o in bpy.context.scene.objects:
        if o.parent is holder:
            o.matrix_local = R @ o.matrix_local
            n += 1
    bpy.context.view_layer.update()
    print("[jumpscare] 朝向修正：%d 个子物体绕 Z 转 %+.0f 度（-> 面朝 -Y）"
          % (n, deg))
    return n


def smooth_char(holder):
    """清 custom split normals + 按 40 度平滑着色。**只对开了 `smooth` 的角色。**

    图生 3D 出来的 glb 带着一套自定义分裂法线把 flat 钉死了，光翻 `use_smooth`
    没用。跳杀是一张糊满屏幕的脸，不做的话满脸三角面 —— 比在 140 px 的监控
    画面里明显得多。两步照抄 `build_papa._shade_smooth()`，**按角度**而不是
    无脑全平滑，角根和口鼻那些真·硬边要留着。

    **默认关**：牛来/豹/狼/牛妈妈/牛来爸那几套跳杀图是没平滑过渲的、
    已经进游戏了。
    """
    if not SMOOTH:
        return 0
    n = 0
    for o in _meshes_under(holder):
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        try:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        except Exception:
            pass
        done = False
        for op in ("shade_smooth_by_angle", "shade_auto_smooth"):
            fn = getattr(bpy.ops.object, op, None)
            if fn is not None and fn.poll():
                fn(angle=math.radians(40.0))
                done = True
                break
        if not done:
            bpy.ops.object.shade_smooth()
        n += 1
    print("[jumpscare] 平滑着色 %d 个网格（40 度）" % n)
    return n


def _skin_char(holder):
    """只改角色自己的材质，别碰房间的。

    **Base Color 上挂了贴图时，写 default_value 是没用的** —— 三个模型的
    材质都是贴图驱动的，所以必须跟 build_char.char_look 一样，在贴图和
    Base Color 之间插一个 Hue/Saturation 节点来调。第一版直接写
    default_value，等于什么都没做：niulai 的 val 本来就是 1.00 看不出来，
    但狼要靠 val=1.30 把近黑的毛提起来，不修就是一团黑剪影。
    """
    seen = set()
    for o in _meshes_under(holder):
        for slot in o.material_slots:
            m = slot.material
            if m is None or m.name in seen or not m.use_nodes:
                continue
            seen.add(m.name)
            b = bsdf_of(m)
            if b is None:
                continue
            # **从插槽自己的 links 取，不要拿 l.to_node is b 去比。**
            # bpy 的 Python 包装对象是每次访问现造的，同一份底层数据两次取到的
            # 包装不是同一个对象，`is` 永远匹配不上 —— 四个模型实测命中 0 次。
            # 匹配不上就悄悄走下面那条写 default_value 的分支，而 Base Color
            # 挂着贴图时那个值根本不参与计算，等于 SAT/VAL 一直在空转
            # （狼那句 val=1.30「把近黑的毛提起来」其实从来没生效过）。
            # build_look_back_char.darken() 早就踩过并写下了这条。
            #
            # **重跑旧角色会变色**：niulai/cats/wolf 那三套已经进游戏的跳杀图
            # 是在 SAT/VAL 空转的情况下渲的，修好之后重跑颜色会变，
            # 要重跑就得连它们的 sat/val 一起重新量。
            bc = b.inputs["Base Color"]
            link = bc.links[0] if bc.is_linked else None
            if link is not None:
                hs = m.node_tree.nodes.new("ShaderNodeHueSaturation")
                hs.location = (b.location.x - 260, b.location.y - 120)
                hs.inputs["Saturation"].default_value = SAT
                hs.inputs["Value"].default_value = VAL
                src = link.from_socket
                m.node_tree.links.remove(link)
                m.node_tree.links.new(src, hs.inputs["Color"])
                m.node_tree.links.new(hs.outputs["Color"], bc)
            else:
                c = bc.default_value
                g = (max(c[0], c[1], c[2]) + min(c[0], c[1], c[2])) * 0.5
                for i in range(3):
                    c[i] = min(1.0, max(0.0, (g + (c[i] - g) * SAT) * VAL))
            for k, v in (("Roughness", ROUGH), ("Specular IOR Level", SPEC),
                         ("Sheen Weight", SHEEN)):
                if k in b.inputs:
                    b.inputs[k].default_value = v
    return sorted(seen)


def build():
    S = build_office.build()                      # 房间 + 灯 + 门 + 走廊灯

    # 全景相机换成广角透视。跳杀是"你自己的眼睛"，不是那张可横滚的全景背景。
    setup(SIZE, samples=64, engine="CYCLES", exposure=-0.35,
          transparent=CUTOUT)
    if S.get("cam"):
        bpy.data.objects.remove(S["cam"], do_unlink=True)
    cam = camera(loc=CAM, look_at=(CAM[0], CAM[1] + 4.0, CAM[2]), focal=FOCAL)
    cam.data.clip_start = CLIP_START

    holder = import_model(FOLDER, loc=(0, 0, 0), target_size=HEIGHT,
                          name=CHAR + "_js", file=GLB, drop=DROP)
    if holder is None:
        raise RuntimeError("%s 的模型没导进来（%s/%s）" % (CHAR, FOLDER, GLB))
    arm = next((o for o in _all_under(holder) if o.type == "ARMATURE"), None)
    if arm is None and RIGGED:
        # 登记表说有骨架却找不到 —— 宁可炸掉也别默默渲出一堆静止姿势
        raise RuntimeError("%s 在 CHARS 里登记成 rigged，却没找到骨架" % CHAR)
    if arm is not None:
        if DROP_ACTION and arm.animation_data is not None:
            print("[jumpscare] 摘掉自带 action %s —— 它会跟手摆的姿势抢 matrix_basis"
                  % getattr(arm.animation_data.action, "name", "?"))
            arm.animation_data.action = None
            bpy.context.view_layer.update()
        print("[jumpscare] 骨架 %s，%d 块骨头" % (arm.name, len(arm.pose.bones)))
    else:
        print("[jumpscare] %s 没有骨架 —— 整只当刚体摆，POSE 表这一趟不生效"
              % CHAR)
    # **必须排在 calibrate_face 前面**：脸心是按"模型面朝 -Y"找的。
    pre_yaw(holder, YAW0)
    smooth_char(holder)
    globals()["FACE_LOCAL"] = calibrate_face(holder, arm)
    print("[jumpscare] 角色材质:", _skin_char(holder))

    # 主光：紧贴相机上方的裸点光 = 闪光灯直打，硬影、脸发白，正是那个味
    key = point("js_key", (CAM[0], CAM[1] - 0.18, CAM[2] + 0.42),
                energy=90.0, color=(1.0, 0.95, 0.88), radius=0.10)
    # 冷调轮廓光在牛身后，把它从暗背景里剥出来
    rim = point("js_rim", (0.9, CAM[1] + 2.6, 2.2),
                energy=70.0, color=(0.62, 0.80, 1.0), radius=0.35)
    # 底部补光：主光在相机上方直打，下巴、胸腹、腿全在阴影里。整幅版本无所谓
    # （那些地方本来就该黑），但抠成透明底之后就是一大块死黑剪影贴在画面上。
    # 能量按 d^2 缩放，2.6 米和 0.46 米处照度才差不多 —— 点光是平方反比衰减的。
    fill = point("js_fill", (CAM[0], CAM[1] + 0.25, 0.35),
                 energy=1.0, color=(0.95, 0.90, 0.84), radius=0.40)
    key["js_e"], rim["js_e"] = key.data.energy, rim.data.energy
    fill["js_e"] = FILL_E

    remember(S["lights"])
    remember(S["emergency"])
    remember_emissive()
    if CUTOUT:
        print("[jumpscare] 抠像模式：房间对相机隐身 %d 个物体" % hide_room(S))
    return dict(cam=cam, holder=holder, arm=arm, key=key, rim=rim,
                fill=fill, S=S)


def hide_room(S):
    """房间对**相机光线**隐身，但照样给牛打光、投影、反弹。

    用 `visible_camera = False` 而不是 build_char.py 那套 `is_holdout`：
    holdout 是"挖洞"，牛被桌子挡住的部分会连着一起被挖掉 —— 前几帧牛站在
    值班台后面，抠出来就是没有腿的半截牛。这里要的是**完整的一只牛**，
    随便往哪个背景上贴都成立，所以让房间对相机不可见、但保留它在光照里的
    存在（反弹光、投影、遮挡灯光全都还在）。

    **同时关掉 shadow 光线**：主光在相机上方，值班台和两台显示器正好挡在
    光路上，会往牛的胸口和小臂上投出几道硬黑条（f08 实测 5.9% 的牛身像素
    黑到 <0.03）。整幅版本里这是对的 —— 牛本来就站在桌子后面；但抠成透明底
    之后牛是要贴在最上层的，桌子的影子落在它身上就说不通了。

    diffuse / glossy 这些保持可见，房间的反弹光照样打在牛身上 —— 那正是
    "长在场景里"和"棚拍贴纸"的分界。

    副产品：这样只要渲一遍。holdout 那套得渲 beauty + matte 两遍。
    """
    n = 0
    groups = [S["room"], S["lights"], S["emergency"]]
    groups += [g for grp in (S["doors"], S["halls"]) for g in grp.values()]
    for g in groups:
        for o in g.all_objects:
            if o.type != "MESH" or not hasattr(o, "visible_camera"):
                continue
            o.visible_camera = False
            o.visible_shadow = False
            n += 1
    return n


def _all_under(root):
    out, stack = [], [root]
    while stack:
        p = stack.pop()
        for o in bpy.context.scene.objects:
            if o.parent is p:
                out.append(o)
                stack.append(o)
    return out


# ---------------------------------------------------------------- 出图
def build_all(who=None, only=None):
    if who:
        use(who)
    C = build()
    idx = [int(i) for i in only] if only else list(range(len(KEYS)))
    for i in idx:
        hx, d, hz, pit, yaw, rol, sx, sz, fl, gnd = KEYS[i]
        d *= D_K                       # 头大的角色整体退远一点，见 CHARS 的 d_k
        fix = place_char(C["holder"], C["arm"], hx, d, hz, pit, yaw, gnd,
                         POSE[i])
        place_cam(C["cam"], sx, sz, rol)
        C["key"].data.energy = C["key"]["js_e"] * fl
        C["rim"].data.energy = C["rim"]["js_e"] * (0.35 + 0.65 * fl)
        C["fill"].data.energy = C["fill"]["js_e"] * max(0.35, d) ** 2
        t = i / float(len(KEYS) - 1)
        # 整幅模式：背景随扑近一路沉下去，最后几帧基本全黑。
        # 抠像模式：**不能这么压** —— 没有背景可沉，压下去只是把牛自己压成
        # 一团黑剪影。房间灯在这里的作用只剩"给牛当环境光"，留一半就够。
        k = max(0.45, 1.0 - 0.55 * t) if CUTOUT else max(0.05, 1.0 - 1.30 * t)
        dim(C["S"]["lights"], k)
        dim(C["S"]["emergency"], max(0.12, 1.0 - 0.95 * t) if not CUTOUT else k)
        dim_emissive(k)
        lo, hi = mesh_bounds(C["holder"])
        print("[jumpscare] f%02d 头心 %.3fm | 最近 %.3fm | 底 %+.3f | 护栏 %s"
              % (i, head_world(C["holder"], C["arm"]).y - CAM[1],
                 lo.y - CAM[1], lo.z,
                 "y%+.3f z%+.3f" % (fix.y, fix.z) if fix.length > 1e-5
                 else "没动"))
        render("%s/f%02d" % (OUT, i))
    save_blend("jumpscare_" + CHAR)
    print("[jumpscare] %d 帧 -> art/render/%s/" % (len(idx), OUT))
