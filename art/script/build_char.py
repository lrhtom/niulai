"""
build_char.py —— 把玩偶渲进 11 个监控房间

思路：**不是**画一张角色贴图再到处缩放，而是把模型真的摆进每个房间的
3D 场景里，用房间自己的相机和灯渲一次。这样透视、明暗、接触阴影全对，
贴回 Godot 时就是"长在背景里"而不是贴上去的。

每个房间渲两张：
    v_<room>.png   房间 + 角色（角色身上是房间的光）
    m_<room>.png   只留角色，房间物体设成 holdout（挖 alpha 洞），
                   film_transparent —— 这张的 alpha 就是抠图遮罩，
                   而且被家具挡住的部分会被正确挖掉

抠图和裁切在 post_char.py 里做（项目 Python + PIL），这里只管出图。

跑（第一个参数是角色 key，见下面的 CHARS 登记表）：
    D:/blender.exe -b --python art/script/headless.py -- char niulai
    D:/blender.exe -b --python art/script/headless.py -- char wolf
    D:/blender.exe -b --python art/script/headless.py -- char cats cam01_stage
    D:/blender.exe -b --python art/script/headless.py -- char cow
不点名房间时，只渲这只角色**走得到**的那几间（CHARS[who]["rooms"]）。

## 机位有 15 个，不是 11 个（2026-08-28）

build_cam 那 11 间房 + build_vent 那 4 段风管 = 玩家在平板上能翻到的全部机位。
两边的 finish()/_fin() 返回的 dict 结构完全一样（slots / slots3d / cam），
所以这里合成一张 SCENES 表统一驱动，房间和风管走同一个循环。

**风管里不能站着。** 管子净空 1.05 x 0.92 m，2 米的玩偶站进去脑袋在管子外面。
所以风管这 4 张一律**爬行**（crawl()），而且摆完要 fit_duct() 实测包围盒、
确认没戳穿管壁 —— 戳穿的话 holdout 会把她的背一刀切平。
"""

import importlib
import json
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
import build_cam
importlib.reload(build_cam)
import build_vent
importlib.reload(build_vent)
## 只借它的 clear_pose / rot_bone —— 摆姿势那套「换到世界空间转再换回来」的
## 做法在那边已经踩过坑调对了，不再抄一份（抄了两边就会各自漂）。
import build_jumpscare as BJ
importlib.reload(BJ)

## 牛来爸的降饱和/明度。**单独提成常量是因为它俩是量出来的**，
## 标定脚本 `art/script/calib_papa.py` 渲一张 cam02_dining 再量角色像素，
## 靶子是牛来那一档（亮度 = 房间的 1.50 倍、平均饱和 0.356）。
## 落点实测：**亮度 1.54 倍 / 饱和 0.351**，三轮收敛到的。
##
## **要迭代两三轮，一轮解不出来。** 两个方向都非线性：
##   · Saturation 是在 AgX **之前**乘的，色调映射会再压一道 ——
##     1.00 -> 实测 0.608，0.59 -> 0.187（不是 0.36），差了将近一倍；
##   · 降饱和会**把亮度顶上去**（棕褐色往灰里走，亮度反而升），
##     所以每改一次 sat，val 都得跟着重解。
## 改模型 / 改房间光之后重跑标定脚本，别在这儿手拧。
SAT_PAPA, VAL_PAPA = 0.81, 0.64

# ---------------------------------------------------------------- 角色登记表
## 三个 glb 全在 art/lib/model/niulai/ 这**一个**目录里，所以 folder 一律
## "niulai"，靠 file= 点名（import_model 不点名会按字母序抓到 cow-mother）。
##
## key 用的是**脚本名**（code/cats.gd / code/wolf.gd），不是模型名 ——
## 这样 2d/char/<key>/ 和 code/<key>.gd 一一对应，改路径时不用两头猜。
##
## rooms：这只角色**走得到**的房间号。它的 toy_data 里没有的房间不渲 ——
## 渲了也永远显示不出来（见 code/<key>.gd 的 next_path）。None = 全 11 间。
CHARS = {
    "niulai": dict(
        folder="niulai", glb="niulai-front-reference-v1-v7.glb",
        height=1.95,        # 最大边归一化到这个米数。这只最大边就是身高
        sat=0.62, val=0.80, rough=0.84, spec=0.16, sheen=0.35,
        rooms=None,
        # slot_rank：这只角色在每间屋里站第几合适的槽位。
        # **三只必须各不相同** —— 否则同一间屋里会像素级重合。
        slot_rank=0,
        # **2026-09-08 打开**（用户令：「修复牛来在 cam10 抠图错误」）。
        #
        # 她原来走的是老的 holdout 那条路，`cam10_storage` 因此坏得很彻底：
        # 储藏室四面都是货架，holdout 把被挡住的部分连 alpha 一起咬掉 ——
        # 抠出来是**一个头 + 两只脚**，中间整个躯干没了，头还被画幅右边切了一截。
        #
        # 成因见 memory/char-cutout-full-body：holdout 是「挖洞」；而且事前的摆位
        # 检查会因为「视线被挡」把三个候选点全否掉，退而求其次把人推到画幅外面。
        # **判据**：她的 alpha 包围盒贴着图的左右边和下边（206x337 的图，框是
        # 0,5,206,337），别的 10 间房都留着几像素余量。
        #
        # 打开之后走 hide_occluders()：家具对相机隐身而不是挖洞，
        # 摆位也只验「全身在画幅里」、不再验「视线没被挡」。
        #
        # **只重渲了 cam10 那一张。** 别的 10 张现在是完整的（包围盒四边都有
        # 余量），没有要修的；全量重渲只会平白换掉已经进游戏的图。
        # 哪天真要全量重渲，这个开关已经在这儿了。
        full_body=True,
    ),
    "cats": dict(          # 豹 —— 跟牛来同为直立体型，最大边也是身高
        folder="niulai", glb="leopard-v5.glb",
        height=1.95,
        sat=0.62, val=0.80, rough=0.84, spec=0.16, sheen=0.35,
        rooms=[1, 2, 5, 6, 7, 11],          # 西线：舞台-用餐-厨房-西廊-西尽头-机厅
        slot_rank=1,
    ),
    "wolf": dict(          # 狼 —— **四足写实**，跟另外两只不是一个路子
        folder="niulai", glb="wolf-v5.glb",
        # 这个数是**体长**不是身高：实测最大边是 Y（长 2.0 : 高 1.767），
        # 而且 1.767 那个高点是**翘起来的尾巴**，头顶只到约 1.3。
        # 2.10 折算下来肩高约 1.15、头顶约 1.35 —— 一只大得不正常的狼。
        height=2.10,
        # 这只本身就是近黑色的写实毛。再按牛来那套压暗（val 0.80）丢进
        # 本来就暗的监控房间，就是一团看不出形状的黑 —— 反过来提亮。
        sat=0.85, val=1.18, rough=0.90, spec=0.10, sheen=0.22,
        rooms=[2, 3, 4, 8, 9, 10, 11],      # 东线：用餐-派对-后台-东廊-东尽头-储藏-机厅
        slot_rank=2,
        # **不开 full_body（2026-09-08 确认过一轮，维持原样）。**
        # 试过打开 + 撤掉点名坐标：抠出来确实是完整一只狼、也不再跟牛来重叠，
        # 但用户看过实拍之后要求退回 —— 储藏室这只**就该是贴着镜头、
        # 脚被画幅切掉**的那个样子。这是构图上的取舍，不是 bug。
        # **别再拿「alpha 盒贴边」当判据自动去修它**（memory/design-is-users-call）。
    ),
    "cow": dict(           # 牛妈妈 —— 黄色牛，跟牛来同为直立体型
        folder="niulai", glb="cow-mother-v4.glb",
        # 四视图量过：最大边就是身高（0.933 x 1.016 x 2.000 归一化后）。
        # 比牛来（1.95）高一点点 —— 她是"妈妈"，同框时要能一眼分出大小。
        height=2.00,
        # 一身高饱和的亮黄。牛来那套（sat .62 / val .80）压不住她 ——
        # 黄色在压暗之后仍然是画面里最亮的东西，监控图上像一盏灯。
        # **两个数都是量出来的**，量法：在 cam02_dining 同一个场景里，
        # 拿 m_ 的 alpha 圈出角色像素，算它们的平均亮度 / 平均饱和度，
        # 跟房间平均亮度（0.2424）和牛来（亮度 1.50 倍、饱和 0.679）对齐。
        #   val  1.00 -> 1.91 倍（一眼就是贴上去的）；0.70 -> 1.76；
        #        0.55 -> 1.60；0.45 -> 1.54。取 0.45 落在牛来那一档。
        #   sat  别往下压太狠。HueSaturation 是在 AgX **之前**做的，
        #        0.52 渲出来实测饱和只剩 0.101 —— 一头灰牛，"黄色的牛妈妈"
        #        这个人设就没了。0.95 只削掉一点点糖果感，其余交给
        #        post_cam 那一道（监控画面本来就再压一次饱和）。
        # rough/sheen 跟牛来同档 —— 同一套毛毡吉祥物。
        sat=0.95, val=0.45, rough=0.86, spec=0.14, sheen=0.38,
        # **全 15 个机位**（11 间房 + 4 段风管）—— 她是唯一走风管的那只。
        rooms="all",
        # 前三只占了 0/1/2；房间只有 2~4 个槽位，rank=3 常常回绕撞上牛来，
        # 所以 _point_for 会给她一个横向偏移（见 SPREAD_D）。
        slot_rank=3,
        # 风管里站最近那个点（怼着镜头爬过来）。牛来爸排在她后面，见 shoot()。
        vent_rank=0,
        # 只有她开"让号"：豹只走西线、狼只走东线，大多数房间其实只有两只，
        # 拿死的 rank=3 会把她扔到走廊尽头（实测 29x61 像素）。见 free_rank()。
        compact_rank=True,
        # **"全身图片，不需要考虑障碍物"（2026-08-28 用户令）。**
        # 打开之后走 hide_occluders() 那条路：家具对相机隐身，抠出来永远是
        # 完整的一只牛；摆位也不再要求"视线没被挡"。见 shoot() 里的分岔。
        full_body=True,
    ),
    ## 牛来升级体（成年牛来）—— **不是第六只玩偶，是牛来本人换了个形态**
    ## （用户令 2026-09-07：「如果成年牛来是普通的牛来会变成成年牛来，
    ## 不是多一个玩具！」）。所以它跟 `niulai` 是**互斥**的：商店买了
    ## 「牛来升级系统」并且打开开关的那一夜，值班室里 toy1 读的是这一套图，
    ## 原来那只牛来一张都不出现。
    ##
    ## 由此定死两件事：
    ##   · `slot_rank=0` —— **必须跟 niulai 同号**。它站的就是牛来那个位置，
    ##     豹/狼/牛妈妈/牛来爸（1/2/3/4）照旧，谁都不用让号。
    ##     给它一个新号反而会跟别人撞（那几只是按"场上有几只"算出来的）。
    ##   · `compact_rank` **不开** —— 让号是给"多出来的角色"用的，它不是。
    ##
    ## rooms=None = 11 间房全渲（用户令「渲染成年牛来在 11 个房间的图片」）。
    ## **它实际走不到 6/7/8/9**（movement 是「随机挪 3~5 次然后直接顺移到
    ## 值班室门口」，走廊和尽头那四间不在它的路线里，见 code/toy1.gd 的
    ## ADULT_ROOMS）—— 那四张是照用户点的数渲的备份，将来改玩法就现成。
    "niulai_adult": dict(
        folder="niulai", glb="niulai-adult-v1.glb",
        # **2.20（用户令 2026-09-07 从 2.10 调上来的）** —— 全场最高，
        # 比牛来爸（2.10）再高一档、比牛来（1.95）高出一截。
        # 「升级体」在监控画面里要**一眼比原来大**，不然换没换图看不出来。
        #
        # 上限卡在**门口那张**：值班室门洞高 `build_office.DOOR_H` = 2.15 m，
        # 但角色站在门外 0.35 m 处，透视上比门框小一圈 —— 2.20 m 渲出来
        # 约 435 px，门洞 514 px，头和角还在洞里。再往上加就要先量那张图，
        # 不然犄角会戳到门楣上面的墙里去（全身抠图不管遮挡，戳出去就穿帮）。
        #
        # **跳杀那边不跟着改**：`build_jumpscare.CHARS` 里仍是 1.95，
        # 那个数是构图基准（KEYS 那串距离照 1.95 米的脑袋调的），
        # 跟"它在楼里看着多大"是两回事，动了要重标 d_k / face_dz。
        height=2.20,
        # **sat/val 是量+看出来的，别照抄牛来那一档**（那两个数是在 char_look
        # 的 `is` 比较 bug 下写的、从来没生效过，等效 sat=val=1.0）。
        # 量法见 `art/script/calib_papa.py niulai_adult`。
        #
        # ## 靶子只认亮度那一半，饱和那一半这次是**故意不追**的
        #
        # 那个脚本的靶子是牛来：亮度 = 房间的 1.50 倍、平均饱和 0.356。
        # 七轮真解到过 **1.42 倍 / 0.3555**（sat 0.76 / val 0.32）——
        # 数字漂亮，**画面上是一只灰粉色的牛**，跟旁边金橙色的牛来放一起
        # 不像同一个角色（对照图 `art/render/_preview/_sweep.png`）。
        # 原因：这个模型的贴图本身就比牛来饱和得多（同样 sat=1.00 渲出来
        # 0.829 对 0.356，两倍多），硬压到 0.356 就是把橙色抽干成灰。
        # 「认得出是牛来」优先于对齐一个数（memory/props-must-be-recognizable）。
        #
        # 落点 **1.53 倍 / 0.539**（sat 0.95 / val 0.40）：亮度正中靶心，
        # 颜色是比牛来深一档的橙棕 —— 成年体本来就该比小时候深。
        # 扫过的四档（同一张对照图）：
        #   0.76/0.32 -> 1.72 倍 / 0.273   灰粉，不像牛来
        #   0.95/0.40 -> 1.53 倍 / 0.539   **取这一档**
        #   1.00/0.55 -> 1.60 倍 / 0.725   糖果橙，太跳
        #   0.88/0.48 -> 1.82 倍 / 0.411   偏亮偏粉
        #
        # 顺带两条以后会再碰上的经验：① 降饱和会**提亮**（橙色往灰里走，
        # HSV 的 V 不变而 G/B 抬起来）；② 压暗会**提饱和**（AgX 高光段压得狠，
        # 暗一点反而留住彩度）。两个方向互相拽，解析式解不出来，只能一轮一轮量。
        sat=0.95, val=0.40, rough=0.84, spec=0.16, sheen=0.35,
        rooms=None,
        slot_rank=0,
        # 全身抠图、不管遮挡（用户令，见 memory/char-cutout-full-body）。
        full_body=True,
        # **脸朝 -X，不是 -Y。** 图生 3D 出来的这只跟库里另外几只朝向不同，
        # 四视图验过（`art/render/_preview/niulai_adult_270.png` 才是正脸）。
        # 填 90（= 脸朝 +X）渲出来是**后脑勺**，实测过。
        yaw0=270.0,
        # 这个 glb 带着一套 custom split normals 把 flat 钉死了，不清的话
        # 近景全是三角面（同 build_papa._shade_smooth）。房间图里它只有
        # 一百多像素高看不太出来，但同一个开关跳杀那边是必须的，
        # 两处保持一致，免得两套图的表面质感对不上。
        smooth=True,
    ),
    "cow_father": dict(    # 牛来爸 —— 直立体型，**唯一用绑骨版 glb 的那只**
        folder="niulai",
        # **v2 不是 v1 的新版模型，是同一个模型加了骨架**：
        # 用户给的 papa-v1.glb 里 skins=0，一根骨头都没有，
        # 而风管那 4 张必须摆爬行姿势（crawl()）—— 没骨架就只能站着，
        # 站进 1.05 x 0.92 m 的管子里脑袋在管子外面。
        # art/script/build_papa.py 绑完骨顺手导出 v2，源在 art/blend/char/papa.blend。
        glb="papa-v2-rigged.glb",
        # 实测最大边就是身高（0.355 x 0.274 x 0.831）。2.10 比牛妈妈(2.00)
        # 再高一档 —— 同框时"爸比妈大"要一眼看得出来。
        # 折算下来肩宽 0.897 m，风管净宽 1.05 m 塞得下（fit_duct 会复核）。
        height=2.10,
        # **别照抄牛妈妈那套（sat .95 / val .45）**：她那两个数是专门用来
        # 摁住一身高饱和亮黄的。牛来爸是棕褐色 + 蓝角，本来就比她暗一大截，
        # 再压到 0.45 就是一团看不出形状的黑。
        # 这两个数是**量出来的**，量法跟她那条一样（见 CHARS["cow"] 的注释）：
        # 在 cam02_dining 同一个场景里拿 m_ 的 alpha 圈出角色像素，
        # 算平均亮度 / 平均饱和，对齐牛来那一档（亮度约房间的 1.5 倍、饱和 0.36）。
        sat=SAT_PAPA, val=VAL_PAPA, rough=0.86, spec=0.14, sheen=0.38,
        # 他走得到的机位 = code/cow_father.gd 的 toy_data 键（**不含 6/7/8/9**：
        # 用户令"不走两边、不走门"，走廊和楼梯厅那四间他一辈子到不了，
        # 渲了也永远显示不出来）。12..15 是风管 —— 他跟牛妈妈一样钻管子。
        rooms=[1, 2, 3, 4, 5, 10, 11,
               "cam12_vent_nw", "cam13_vent_ne", "cam14_vent_sw", "cam15_vent_se"],
        # 前四只占了 0/1/2/3。跟牛妈妈一样开让号，理由见 free_rank()。
        slot_rank=4,
        compact_rank=True,
        # 风管里站**第二近**的点，让牛妈妈站前面 —— 见 shoot() 里那段。
        vent_rank=1,
        # 全身抠图、不管遮挡（用户令，见 memory/char-cutout-full-body）。
        full_body=True,
    ),
}

# glb 里可能夹带一颗 2 米的多面球，比牛本体（0.987 米）还大 ——
# 不扔掉的话 target_size 会拿它当基准，渲出来就是一颗白球
DROP = ("棱角球", "Icosphere", "Sphere")

## ---- 15 个机位合成一张表 ----
## build_cam.ROOMS（11 间房）和 build_vent.VENTS（4 段风管）的 builder
## 返回的 dict 结构完全一样，所以这里合并了直接同一个循环跑。
## 名字本身就够区分：cam12..15 是风管，VENT_NAMES 用来分岔摆位方式。
SCENES = dict(build_cam.ROOMS)
SCENES.update(build_vent.VENTS)
ALL_ORDER = list(build_cam.ORDER) + list(build_vent.ORDER)
VENT_NAMES = set(build_vent.ORDER)

# use() 填的模块级全局量，下面所有函数都读这几个
CHAR = FOLDER = GLB = OUT = None
HEIGHT = SAT = VAL = ROUGH = SPEC = SHEEN = None
SLOT_RANK = 0
FULL_BODY = False
YAW0 = 180.0
SMOOTH = False

## 有些房间 pick_slot 挑出来的位置会被家具挡住，这里点名换一个。
SLOT_OVERRIDE = {}

## 三个预设槽位都被挡住的房间，直接给坐标。
## cam10 储藏室：三排货架在 y=±1.6，三个槽位全在中间过道，从相机
## (-3.2,-4.0) 那个角度被 y=-1.6 那排整个挡死（只露 855~1719 像素）。
## 改到南墙那条空过道上。
## 值是 {角色 key: 坐标} —— 同一间屋里不同角色要站不同的点（见 pick_slot）。
POINT_OVERRIDE = {
    # 储藏室：三排货架在 y=±1.6，三个预设槽位全在中间过道，从相机
    # (-3.2,-4.0) 那个角度被 y=-1.6 那排整个挡死（只露 855~1719 像素）。
    # 改到南墙那条空过道上；狼站同一条过道的另一头，错开不重叠。
    "cam10_storage": {
        # 狼只能塞在南过道靠相机这一头，代价是**俯角很大、基本只看得见后背**。
        # 试过的都不行：
        #   (0.4,-3.4)  距离好看了，但跟牛来重叠 10186 px —— 南过道几乎就在
        #               相机主轴上，两只站一条线就是前后叠在一起。
        #   中间/北过道 三排货架 (x=-2.4/0/2.4, y=±1.6, 高 2.4m) 把视线全挡死，
        #               这也正是这间当初要 POINT_OVERRIDE 的原因。
        #   南过道更远处 狼体长 2.1 米，摆到 x>2.6 尾巴就穿出东墙。
        # 所以维持这个位置：不重叠优先，构图认了。
        #
        # **2026-09-08 又复核了一轮，结论还是维持。** 那次牛来从南过道搬去了
        # 预设槽位，于是重试「开 full_body + 撤点名」，三个落点都不行：
        #   预设槽位 (-1.2,0)  跟牛来重叠 37% —— 从相机看两条视线几乎重合，
        #                      还是「两只站一条线前后叠着」，只是换了条线。
        #   南过道 1.2/1.8/2.2 中心落在 1138/1168/1186，**全在平板地图底下**：
        #                      那张 B1 地图盖住房间图的 x 842..1260 / y 251..720，
        #                      而南过道从相机看过去正是往右下跑的。
        #   中间 (-0.4,-0.9)   躲开了地图也躲开了牛来，但用户看过之后要原样退回。
        # **最后拍板：保留下面这个坐标。**
        "wolf": (-1.5, -3.15, 0.0),
        # 牛妈妈**不点名**：这间当初要点名，就是因为三个预设槽位全被货架挡死；
        # 她开了 full_body、家具对相机隐身，挡不挡已经无所谓，直接用预设槽位
        # （让号之后是 rank 1）反而站得正、也在画幅里。
    },
    # 报告厅：站讲台上、投影幕前。讲台是 box(半展 (4.4,1.5,0.22),
    # 中心 z=0.22)，所以**台面在 z=0.44**，不是 0.22 —— 预设槽位给的
    # z=0.22 是陷在台子里的，所以这间必须点名给坐标。
    # 牛来站正中，豹站左边，同台不挡。
    "cam01_stage": {
        "niulai": (0.0, 3.7, 0.44),
        "niulai_adult": (0.0, 3.7, 0.44),      # 同上：跟牛来同一个点
        "cats": (-2.6, 3.9, 0.44),
        # 牛妈妈站讲台右侧，跟牛来（正中）、豹（左侧）三个人在同一条台面上。
        # 这间**必须**点名：4 个预设槽位里有 3 个 z=0.22（陷在台子里），
        # 剩下那个 (0,-1.6,1.55) 在阶梯座席上、z 也是猜的。
        "cow": (2.6, 3.9, 0.44),
        # 牛来爸接着往外站。**这间同样必须点名**，理由跟她一样：
        # 不点名的话让号会把他推到 rank 3，那正好是一个 z=0.22 的槽位
        # —— 半截身子陷在台子里，而且实测跟她重叠 82.9% 的像素。
        # 台面 x 半展 4.4 m，前三只占了 -2.6 / 0 / +2.6，两端还各剩一格；
        # 写成候选串让它自己挑第一个「全身还在画幅里」的。
        "cow_father": ((-4.0, 3.9, 0.44), (4.0, 3.9, 0.44)),
    },
}

# ---- 角色材质处理：卡通模型是高饱和的，直接丢进冷调房间会像贴纸。
#      具体数值一只一只在 CHARS 里给（狼是近黑写实毛，要提亮而不是压暗）。
#          sat   降饱和        val   明度（<1 压暗，>1 提亮）
#          rough 毛绒不是塑料  spec  高光
#          sheen 轮廓上一圈绒毛，这是"布"和"塑料"的分界

# ---- 角色专属光。**必须设 cutoff_distance**，否则会照亮背景，
#      导致 v 渲染跟原房间对不上（虽然遮罩会裁掉，但阴影/反弹会串味）
RIM_E, RIM_SIZE, RIM_DIST, RIM_H, RIM_CUT = 70.0, 1.6, 1.5, 1.9, 3.0
FILL_E, FILL_CUT = 14.0, 5.0
## 风管里那一套必须**整体小一号**：管子净空才 1.05 x 0.92 m，
## 房间那盏 1.6 m 见方的面光源比管子还宽，会从两侧壁里穿出来打成一片死白；
## 距离也得压（1.5 m 开外已经出了管口）。能量按平方反比大致缩到同一档照度。
VENT_RIM = dict(e=16.0, size=0.45, dist=0.75, h=0.42, cut=1.5)
VENT_FILL = dict(e=4.5, size=0.50, cut=2.6)
## 默认朝向修正：库里那几个模型自身都面朝 -Y（四视图验过），
## 不转 180 就是背对镜头。
##
## **不是所有模型都朝 -Y。** 成年牛来（图生 3D 出来的那只）面朝 +X，
## 要转 90 —— 所以这个数搬进了 CHARS 的 `yaw0`，这里只是默认值。
## 换算：place() 里 `atan2(-dx, dy)` 让局部 +Y 指向相机、再减 90 度，
## 所以「局部 +X 朝前」的模型 yaw0 = 90，「局部 -Y 朝前」的 = 180。
YAW_OFFSET = 180.0


def use(who):
    """切到某只角色 —— 之后所有出图函数读的都是这几个模块级全局量。"""
    if who not in CHARS:
        raise KeyError("没登记的角色 %r，已有：%s" % (who, list(CHARS)))
    c = CHARS[who]
    g = globals()
    g["CHAR"], g["FOLDER"], g["GLB"] = who, c["folder"], c["glb"]
    g["HEIGHT"] = c["height"]
    g["SLOT_RANK"] = c.get("slot_rank", 0)
    g["FULL_BODY"] = bool(c.get("full_body"))
    # 朝向和平滑着色**一只一个**，见 YAW_OFFSET / smooth_char 的注释
    g["YAW0"] = float(c.get("yaw0", YAW_OFFSET))
    g["SMOOTH"] = bool(c.get("smooth"))
    for k in ("sat", "val", "rough", "spec", "sheen"):
        g[k.upper()] = c[k]
    g["OUT"] = "char/" + who
    return c


def rooms_of(who):
    """角色走得到的机位名。

    rooms 可以写三种：
        None      老写法 —— **只有 11 间房**，不含风管（改成含风管的话，
                  重跑 niulai/cats/wolf 会凭空多出 4 张不该有的图）
        "all"     全部 15 个机位（11 间房 + 4 段风管）
        list      房间号（1..11，就是 build_cam.ORDER 的序号+1）或直接写机位名，
                  两种可以混着写
    """
    n = CHARS[who]["rooms"]
    if n is None:
        return list(build_cam.ORDER)
    if n == "all":
        return list(ALL_ORDER)
    return [x if isinstance(x, str) else build_cam.ORDER[x - 1] for x in n]


use("niulai")               # 默认值，老的调用方式照样能跑


def rank_slots(info):
    """把这间屋的槽位按"适合站人"排序，最合适的在前。

    scale 越接近 0.45 越好（画面里约 140 px 高，看得清又不糊脸）；
    离画幅边缘太近的排到最后（以前是直接排除，现在只降权 —— 角色多了
    以后宁可用边上那个，也比两只叠在一起强）。
    """
    W, H = SIZES["cam"]

    def key(i):
        s = info["slots"][i]
        edge = not (140 < s["x"] < W - 140 and 120 < s["y"] < H - 20)
        return (1 if edge else 0, abs(s["scale"] - 0.45))

    return sorted(range(len(info["slots"])), key=key)


def free_rank(name):
    """这只角色在这间屋该用第几号槽位 —— **取还没人占的最小号**。

    以前直接用 CHARS[who]["slot_rank"]（牛来 0 / 豹 1 / 狼 2 / 牛妈妈 3），
    问题是那个号是**全局**的：豹只去西线、狼只去东线，所以大多数房间里
    其实只站了两只，牛妈妈却仍然去拿第 4 好的槽位 —— 而 rank_slots 是
    按"离最佳构图多远"排序的，第 4 名往往是走廊尽头那个，渲出来 29x61 像素、
    一个小点。实测 cam06_west_hall 就是这样（scale 0.173）。

    现在按**这间屋里实际有谁**来让号：先收集别的角色在这间屋要用的 rank，
    再取没被占掉的最小非负整数。cam06 只有牛来(0)和豹(1)，牛妈妈就拿 2；
    cam03 只有牛来(0)和狼(2)，她直接拿 1。这样既不撞、又尽量靠前。

    **这条是按角色开关的**（CHARS[who]["compact_rank"]，默认关）。
    牛来/豹/狼那批图是按全局 rank 渲的、已经进游戏了；让号会把狼在
    cam03/04/08/09/10（没有豹的那几间）从 rank 2 挪到 rank 1，
    等于悄悄换了一批贴图的构图。所以只给新角色（牛妈妈）打开。
    """
    if not CHARS[CHAR].get("compact_rank"):
        return SLOT_RANK

    # 第一遍：**不让号**的角色，各自占着自己那个固定的全局号。
    taken = set()
    for who, c in CHARS.items():
        if who == CHAR or c.get("compact_rank"):
            continue
        if name in rooms_of(who):
            taken.add(c.get("slot_rank", 0))

    # 第二遍：让号的角色**按 slot_rank 从小到大依次解算**，
    # 每解出一个就把号占掉，轮到自己时返回。
    #
    # ## 为什么必须这么绕（2026-09-05，加牛来爸时踩的）
    #
    # 原来这里只有第一遍：每只让号角色都拿"别人的**全局** slot_rank"去算，
    # 互相看不见对方的**结果**。只有一只让号角色时这没问题；
    # 加了第二只（牛来爸 4，牛妈妈 3）之后立刻出事 ——
    # cam03_party 里非让号的只有牛来(0)和狼(2)，于是她和他**双双**算出 1，
    # 站进同一个槽位，实测抠图重叠 16909 / 19439 像素，等于套在一起。
    # 按顺序串行解算之后：她还是 1（跟以前一模一样，已经进游戏的图不受影响），
    # 他顺延到 3。
    for who, c in sorted(CHARS.items(),
                         key=lambda kv: kv[1].get("slot_rank", 0)):
        if not c.get("compact_rank"):
            continue
        r = 0
        while r in taken:
            r += 1
        if who == CHAR:
            return r
        if name in rooms_of(who):
            taken.add(r)          # 不在这间屋的让号角色不占号
    return SLOT_RANK


def pick_slot(info, rank=0):
    """第 rank 合适的槽位。

    **rank 是每只角色一个**（CHARS[who]["slot_rank"]）。以前不分角色都挑
    同一个"最佳"槽位，于是两只玩偶只要同时在一间屋里，就是**像素级重合** ——
    px 都一样。分开 rank 之后，同一间屋里三只各站各的位置。

    槽位数不够就回绕，宁可挤也不报错（cam05_kitchen 只有 2 个槽）。
    """
    order = rank_slots(info)
    return order[rank % len(order)] if order else 0


## 槽位不够用、rank 回绕时，把角色沿"垂直于视线"的方向挪开这么远。
## 1.05 m 是解出来的下限：玩偶肩宽约 0.93 m，两只并排站要不重叠，
## 中心距至少得等于肩宽，再留 0.12 m 缝。
SPREAD_D = 1.05

## 风管里第二只往里退多少米（每一档 vent_rank）。
##
## 管子是一条直线，两只都怼着镜头爬就是像素级重合（实测 19203/21442）。
## 1.10 m 是这么定的：最近的槽位离镜头约 1.9 m，退到 3.0 m 之后
## 视角大小是前一只的约 0.63 倍 —— 一眼看得出"后面还有一只"，
## 又不会小到认不出是什么（管子尽头那个 4.7 m 的槽位就是认不出的反例）。
VENT_GAP = 1.10


def _lateral(pt, cam_loc):
    """垂直于视线的水平单位向量 —— 沿这个方向挪，画面上的位移最大、
    进深变化最小（沿视线挪只会一前一后叠在一起，那正是要避免的）。"""
    dx, dy = pt[0] - cam_loc[0], pt[1] - cam_loc[1]
    n = math.hypot(dx, dy) or 1.0
    return (-dy / n, dx / n)


def _clear_los(pt, cam_loc, h=1.30):
    """相机到 pt 上方 h 米这条线上有没有别的东西挡着。

    挪位置最容易出的两种错 —— 挪进墙里、挪到柜子后面 —— 都会被这一条
    射线抓到：点在墙里的话，射线先撞上墙面就返回 False。
    比渲一张再看便宜得多，所以挪之前先问它。
    """
    sc = bpy.context.scene
    deps = bpy.context.evaluated_depsgraph_get()
    org = Vector(cam_loc)
    d = Vector((pt[0], pt[1], pt[2] + h)) - org
    L = d.length
    if L < 1e-6:
        return False
    d.normalize()
    hit = sc.ray_cast(deps, org, d, distance=L - 0.10)[0]
    return not hit


def _ok_here(pt, cam_loc):
    """这个点能不能站。

    FULL_BODY 的角色**不看遮挡**（2026-08-28 用户令"不需要考虑障碍物"）——
    家具本来就会对相机隐身，站在货架后面照样是完整的一只牛，
    再拿"视线被挡"去否掉候选点，只会把她逼到画幅外面（cam10_storage 实测：
    三个候选全被货架挡掉，退回第一个之后人跑到画幅下沿外了）。
    """
    return True if FULL_BODY else _clear_los(pt, cam_loc)


def _in_frame(pt, margin=40):
    """脚底和头顶都还在画幅里吗（"全身照"这条的事前检查）。

    这里只是**粗筛**：拿的是地面点和头顶点两个投影，管不了摊开的胳膊。
    真正说了算的是渲完之后 verify_full_body() 量的 alpha 包围盒。
    """
    W, H = SIZES["cam"]
    # project_px 返回的是**三元组** (px, py, z)，z<0 表示在相机背后 ——
    # 按两元组解包会 "too many values to unpack"，而这个函数被 and 短路
    # 藏在后半段，只有真的走到"挪位置"分支的房间才炸，很难一眼看出来。
    for x, y, z in (project_px(pt),
                    project_px((pt[0], pt[1], pt[2] + HEIGHT))):
        if z < 0 or not (margin < x < W - margin and margin < y < H - margin):
            return False
    return True


def _point_for(name, info, i, rank=0):
    """这只角色在这间屋该站哪。点名过的用点名的，否则用排序出来的槽位。

    **rank 超过槽位数时要横向挪开**（2026-08-28）。以前直接 `rank % len`
    回绕，第 4 只角色（牛妈妈 rank=3）在只有 3 个槽的房间里就回绕到
    rank 0 —— 跟牛来**像素级重合**，跟当初三只共用一个"最佳槽位"是同一个坑。
    现在回绕之后再沿视线的垂线挪 SPREAD_D，左右两个方向都试，
    挑第一个「视线没被挡 + 全身还在画幅里」的。两边都不行就认了回绕的原位，
    并且打印出来 —— 这种房间该进 POINT_OVERRIDE 手点坐标。
    """
    ov = POINT_OVERRIDE.get(name)
    if isinstance(ov, dict):
        ov = ov.get(CHAR)
    if ov is not None:
        # 点名的可以是**一个点**，也可以是**一串候选点** —— 候选串按顺序试，
        # 取第一个「视线没被挡 + 全身还在画幅里」的。储藏室那种到处是货架的
        # 屋子，与其在注释里记"这几个我试过都不行"，不如把候选写进来让它自己挑。
        cands = [ov] if isinstance(ov[0], (int, float)) else list(ov)
        for c in cands:
            if len(cands) == 1 or (_ok_here(c, info["cam"]) and _in_frame(c)):
                return tuple(c)
        print("[char] !! %s 的候选点 %s 一个都不通，退回第一个" % (name, cands))
        return tuple(cands[0])

    pt = tuple(info["slots3d"][i])
    n = len(info["slots"]) or 1
    if rank < n:
        return pt
    ring = rank // n                    # 回绕了几圈，越多挪越远
    ux, uy = _lateral(pt, info["cam"])
    for sign in (1, -1):
        d = SPREAD_D * ring * sign
        cand = (pt[0] + ux * d, pt[1] + uy * d, pt[2])
        if _ok_here(cand, info["cam"]) and _in_frame(cand):
            print("[char] %s 槽位回绕，横向挪 %+.2f m -> %s"
                  % (name, d, tuple(round(v, 2) for v in cand)))
            return cand
    print("[char] !! %s 两边都挪不开（挡住或出画），只能跟 rank%d 重合 —— "
          "这间该进 POINT_OVERRIDE" % (name, rank % n))
    return pt


def smooth_char(objs):
    """清掉 custom split normals 再按 40 度平滑着色。**只对开了 `smooth` 的角色。**

    图生 3D 出来的 glb（成年牛来、牛来爸）带着一套自定义分裂法线把 flat
    钉死了 —— 光翻 `use_smooth` 没用，近景全是三角面。两步照抄
    `build_papa._shade_smooth()`，理由一模一样；**按角度而不是无脑全平滑**，
    角根、蹄口、耳缘那些真·硬边要留着，全平滑会把角跟脑袋糊成一坨。

    **默认关**：牛来/豹/狼/牛妈妈那批图是没平滑过渲的、已经进游戏了，
    全局打开等于悄悄换掉一批贴图的表面质感。
    """
    if not SMOOTH:
        return 0
    n = 0
    for o in objs:
        if o.type != "MESH":
            continue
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
    print("[char] 平滑着色 %d 个网格（40 度）" % n)
    return n


def _sock(bsdf, name, v):
    """Principled 的插槽名各版本有出入，取不到就跳过，别整段炸掉。"""
    if name in bsdf.inputs:
        bsdf.inputs[name].default_value = v


def char_look(objs):
    """把卡通模型调成"夜里的毛绒吉祥物"：降饱和、压暗、加绒毛、去高光。

    ## 2026-08-28：SAT/VAL 以前一直是空转的

    原来找那条 Base Color 连线的写法是
    `next(l for l in node_tree.links if l.to_node is b and ...)`，
    **`is` 永远匹配不上** —— bpy 的 Python 包装对象是每次访问现造的，
    同一份底层数据两次取到的包装不是同一个对象。于是它一路走到 else 分支去写
    `default_value`，而 Base Color 上挂着贴图时那个值根本不参与计算：
    四个模型（牛来 / 豹 / 狼 / 牛妈妈）实测 identity-match 全是 0，
    也就是说 CHARS 里的 sat/val 从来没生效过，只有 rough/spec/sheen 生效了。
    build_look_back_char.darken() 早就踩过并写下了这条，这里照它改成从
    **插槽自己的 links** 取。

    **后果要知道**：2d/char/{niulai,cats,wolf}/ 那批已经进游戏的图，是在
    sat/val 空转的情况下渲的。这次修好之后重跑那三只，颜色会变 ——
    要重跑就得连它们的 sat/val 一起重新量（量法见 CHARS["cow"] 的注释）。
    """
    done = set()
    hits = 0
    for o in objs:
        if o.type != "MESH":
            continue
        for m in o.data.materials:
            if m is None or m.name in done or not m.use_nodes:
                continue
            done.add(m.name)
            b = bsdf_of(m)
            if b is None:
                continue
            # 在贴图和 Base Color 之间插一个色相/饱和度节点
            bc = b.inputs["Base Color"]
            link = bc.links[0] if bc.is_linked else None
            if link is not None:
                hits += 1
                hs = m.node_tree.nodes.new("ShaderNodeHueSaturation")
                hs.location = (b.location.x - 260, b.location.y - 120)
                hs.inputs["Saturation"].default_value = SAT
                hs.inputs["Value"].default_value = VAL
                src = link.from_socket
                m.node_tree.links.remove(link)
                m.node_tree.links.new(src, hs.inputs["Color"])
                m.node_tree.links.new(hs.outputs["Color"], b.inputs["Base Color"])
            else:
                c = list(bc.default_value)
                g = sum(c[:3]) / 3.0
                bc.default_value = [
                    min(1.0, max(0.0, (g + (c[i] - g) * SAT) * VAL))
                    for i in range(3)] + [1.0]
            _sock(b, "Roughness", ROUGH)
            _sock(b, "Specular IOR Level", SPEC)
            _sock(b, "Metallic", 0.0)
            _sock(b, "Sheen Weight", SHEEN)
            _sock(b, "Sheen Roughness", 0.35)
    if done and not hits:
        print("[char] !! %s 一个 HueSaturation 都没插上 —— sat/val 没生效" % CHAR)
    return done


def char_lights(pt, cam_loc, g, vent=False):
    """角色专属的轮廓光 + 极弱补光。
    两盏都设了 cutoff_distance，光够不到墙，所以背景跟原房间渲染保持一致。

    vent=True 换成 VENT_RIM / VENT_FILL 那一套小号的，见常量处的注释。
    风管里角色是**趴着**的，两盏灯的高度也跟着压到管子里（h 0.42 / 0.55），
    照房间那套架到 1.9 m，灯会在管子外面、什么都照不到。
    """
    dx, dy = pt[0] - cam_loc[0], pt[1] - cam_loc[1]
    n = math.hypot(dx, dy) or 1.0
    ux, uy = dx / n, dy / n
    R = VENT_RIM if vent else dict(e=RIM_E, size=RIM_SIZE, dist=RIM_DIST,
                                   h=RIM_H, cut=RIM_CUT)
    F = VENT_FILL if vent else dict(e=FILL_E, size=1.8, cut=FILL_CUT)
    aim_h = 0.35 if vent else 1.0
    fill_h = 0.55 if vent else 1.6

    # 轮廓光：架在角色背后偏上，冷白，把剪影从暗背景里挑出来
    rim = area("char_rim",
               loc=(pt[0] + ux * R["dist"], pt[1] + uy * R["dist"],
                    pt[2] + R["h"]),
               size=(R["size"], R["size"]), energy=R["e"], color=P["led"],
               collection=g)
    aim(rim, (pt[0], pt[1], pt[2] + aim_h))
    rim.data.use_custom_distance = True
    rim.data.cutoff_distance = R["cut"]

    # 补光：从相机方向来，能量很低，只保证暗房间里不会糊成一团黑
    fill = area("char_fill",
                loc=(cam_loc[0] * 0.25 + pt[0] * 0.75,
                     cam_loc[1] * 0.25 + pt[1] * 0.75, pt[2] + fill_h),
                size=(F["size"], F["size"]), energy=F["e"], color=P["led"],
                collection=g)
    aim(fill, (pt[0], pt[1], pt[2] + aim_h * 0.9))
    fill.data.use_custom_distance = True
    fill.data.cutoff_distance = F["cut"]
    return rim, fill


def place(pt, cam_loc):
    """把玩偶摆在 pt，脸朝相机。"""
    # 绕 Z 转 θ 时局部 +Y 变成 (-sinθ, cosθ)，要让它指向相机就是 atan2(-dx, dy)。
    # 写成 atan2(dx, dy) 会得到关于 Y 轴的镜像朝向。
    dx, dy = cam_loc[0] - pt[0], cam_loc[1] - pt[1]
    yaw = math.degrees(math.atan2(-dx, dy))
    g = group("char_" + CHAR)
    e = import_model(FOLDER, loc=tuple(pt), rot=(0, 0, yaw + YAW0),
                     target_size=HEIGHT, collection=g, name="char",
                     file=GLB, drop=DROP)
    smooth_char(_char_objects(g))
    char_look(_char_objects(g))
    char_lights(pt, cam_loc, g)
    return g, e


# ================================================================ 风管：爬行
## 管子净空 build_vent.DW x build_vent.DH = 1.05 x 0.92 m，管底在 z=0。
## 站着的 2 米玩偶脑袋在管子外面 —— 而且 holdout 会把露在管壁外的部分
## **一刀切平**（管壁挡在相机和她之间），渲出来就是半截身子。所以只能爬。
##
## 角度是**量出来**的，不是手调的 —— 每一档都渲了对照图 / 量了包围盒：
##
##   · hips +88   身子放平（世界 Rx(+) 是把脸往下压，见
##                memory/character-models-niulai.md）。88 是扫出来的最优：
##                84 度时包围盒高 0.99 m（要缩到 0.83），88 度 0.89 m。
##                **别改成"把弯分给 spine/bone_2/chest"** —— 试过
##                45/22/12/8 那一档，高度反而涨到 1.10 m，因为脊柱一节节弯
##                会把整个背拱起来，而单在髋部一次转到位是最扁的。
##   · upperarm Y ±26  **这一项是宽度的全部**。只绕 X 转的话胳膊还挂在
##                身体两侧，包围盒宽 1.177 m > 管子净宽 1.05，怎么都塞不下；
##                绕 Y 把上臂往身体中线收 26 度之后宽 0.79 m，一下就够了。
##   · head -60   抬头看镜头。这是**用四格对照图挑的**（-15/-40/-60/-80）：
##                -15 只看得见后脑勺和犄角；-80 下巴翘起来、只剩口鼻底面；
##                -60 眼睛、怒眉、犄角、口鼻全在，正对镜头。
##                代价是抬头会顶管顶，fit_duct 得把她缩到约 0.72
##                （等效站高 1.44 m）—— 认了，脸比尺寸重要。
##   · upperleg -72 大腿从"跟着躯干翻到身后水平"转回竖直向下 = 跪姿。
##   · lowerleg +64 小腿再往后放平，膝盖着地、脚背贴管底。
##   · lowerarm +18 前臂略前伸，手撑在管底。
##   · chest -8   胸口反弓一点，别缩成一坨。
## 摆完一律走 fit_duct() 实测，不信这几个数字。
CRAWL = dict(hips=88.0, chest=-8.0, head=-60.0,
             upperleg=-72.0, lowerleg=64.0,
             upperarm=-62.0, upperarm_y=26.0, lowerarm=18.0)

DUCT_PAD = 0.035        # 离管壁留这么多，别穿模


def _arm_in(g):
    """collection 里的骨架。没有就返回 None（没骨架的角色摆不了姿势）。"""
    for o in bpy.data.objects:
        if o.type == "ARMATURE" and any(c.name == g.name
                                        for c in o.users_collection):
            return o
    return None


def _mesh_bbox(g):
    """**实测**的世界包围盒（走 depsgraph）。

    不能用 object.bound_box —— 那是静止姿势的盒子，骨骼摆过之后完全不作数
    （build_jumpscare 的贴地护栏踩过同一个坑）。
    """
    deps = bpy.context.evaluated_depsgraph_get()
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in _char_objects(g):
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(deps)
        m = ev.matrix_world
        for v in ev.data.vertices:
            w = m @ v.co
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    return lo, hi


def crawl(arm):
    """摆成爬行。**必须从父到子**：hips 是根，先转它，再转胸/头/四肢。

    反过来的话父骨骼会把已经摆好的子骨骼整个推翻
    （build_jumpscare.apply_pose 的注释是同一件事）。

    **第一件事是把 action 摘掉。** 牛妈妈这个 glb 自带 4 段动画
    （Idle / Interact / Jog Forward / Walk），导入时 glTF 导入器会把 Idle
    挂到 armature.animation_data.action 上。动画系统每次求值都会往
    pose bone 的 matrix_basis 上写，跟我们手摆的姿势抢同一个地方 ——
    留着它，这段姿势到底生不生效就成了看运气的事。
    （牛来那个 glb 是 0 段动画，所以 build_jumpscare 从来没碰上这条；
     豹和牛妈妈都有动画，**这里只在爬行分支摘**，站姿那条路一个字不动，
     免得重跑 cats/niulai 时出的图跟已经进游戏的那批对不上。）
    """
    if arm is None:
        print("[char] !! %s 没有骨架，摆不了爬行姿势" % CHAR)
        return False
    if arm.animation_data is not None:
        arm.animation_data.action = None
    bpy.context.view_layer.update()
    BJ.clear_pose(arm)
    BJ.rot_bone(arm, "hips", "X", CRAWL["hips"])
    BJ.rot_bone(arm, "chest", "X", CRAWL["chest"])
    BJ.rot_bone(arm, "head", "X", CRAWL["head"])
    for side, sign in (("l", 1.0), ("r", -1.0)):
        BJ.rot_bone(arm, "upperleg_" + side, "X", CRAWL["upperleg"])
        BJ.rot_bone(arm, "lowerleg_" + side, "X", CRAWL["lowerleg"])
        BJ.rot_bone(arm, "upperarm_" + side, "X", CRAWL["upperarm"])
        # 绕 Y 把上臂往身体中线收 —— 管子塞不塞得下全看这一下，见 CRAWL 注释
        BJ.rot_bone(arm, "upperarm_" + side, "Y", CRAWL["upperarm_y"] * sign)
        BJ.rot_bone(arm, "lowerarm_" + side, "X", CRAWL["lowerarm"])
    return True


def fit_duct(holder, g, tries=4):
    """把爬行的角色塞进管子里：先贴管底，再确认没顶穿管顶/侧壁。

    顶穿了就整体等比缩小（不是压扁 —— 压扁会让她比例失真，一眼假），
    每轮按超出的比例算缩放系数，最多 tries 轮。缩到最后还超就照实打印，
    让调用方知道这张图不能信。
    """
    DW, DH = build_vent.DW, build_vent.DH
    for _ in range(tries):
        lo, hi = _mesh_bbox(g)
        holder.location.z += DUCT_PAD - lo.z          # 先贴管底
        bpy.context.view_layer.update()
        lo, hi = _mesh_bbox(g)
        room_h = DH - 2 * DUCT_PAD
        room_w = DW - 2 * DUCT_PAD
        over = max((hi.z - DUCT_PAD) / room_h,
                   max(abs(lo.x), abs(hi.x)) / (room_w / 2.0))
        if over <= 1.0:
            print("[char] 风管贴合：高 %.3f/%.3f m  宽 %.3f/%.3f m  缩放 %.3f"
                  % (hi.z - lo.z, DH, hi.x - lo.x, DW, holder.scale.x))
            return True
        k = 1.0 / over * 0.995
        holder.scale = tuple(v * k for v in holder.scale)
        bpy.context.view_layer.update()
    lo, hi = _mesh_bbox(g)
    print("[char] !! 风管塞不下：z %.3f..%.3f  x %.3f..%.3f（管子 %.2f x %.2f）"
          % (lo.z, hi.z, lo.x, hi.x, DW, DH))
    return False


def place_vent(pt, cam_loc):
    """把角色爬进管子里。跟 place() 的两处不同都在注释里写死了。"""
    dx, dy = cam_loc[0] - pt[0], cam_loc[1] - pt[1]
    yaw = math.degrees(math.atan2(-dx, dy)) + YAW_OFFSET
    g = group("char_" + CHAR)
    # **先不转 yaw**：crawl() 里的 rot_bone 绕的是**世界** X 轴，
    # 只有模型还朝着自己的初始方向（面朝 -Y）时，世界 X 才等于它的左右轴。
    # 摆完再把 holder 转过去 —— 姿势存在 matrix_basis 里，会跟着一起转。
    e = import_model(FOLDER, loc=tuple(pt), rot=(0, 0, 0),
                     target_size=HEIGHT, collection=g, name="char",
                     file=GLB, drop=DROP)
    smooth_char(_char_objects(g))
    crawl(_arm_in(g))
    e.rotation_euler = Euler((0.0, 0.0, math.radians(yaw)), "XYZ")
    bpy.context.view_layer.update()
    fit_duct(e, g)
    char_look(_char_objects(g))
    char_lights(pt, cam_loc, g, vent=True)
    return g, e


def verify_full_body(rel):
    """渲完读回 m_ 那张，量**真实的 alpha 包围盒**，确认全身都在画幅里。

    "全身照"这条只能拿渲出来的 alpha 说话：包围盒八角的投影是外接的、偏大，
    而摊开的胳膊和摆过的姿势事前算不准。
    用 bpy.data.images 读而不是 PIL —— Blender 自带的 Python 没有 PIL；
    它的 pixels 是**从下往上**排的，行号要翻过来才是屏幕坐标。
    （跟 build_look_back_char._verify 同一套，那边只有一张图所以没抽出来。）
    """
    import numpy as np
    path = os.path.join(_lib.RENDER, rel + ".png")
    img = bpy.data.images.load(path, check_existing=False)
    W, H = img.size
    buf = np.empty(W * H * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    al = buf.reshape(H, W, 4)[..., 3][::-1]
    bpy.data.images.remove(img)
    ys, xs = np.where(al > 0.03)
    if not len(xs):
        print("[char] !! %s 渲出来是空的" % rel)
        return dict(empty=True, full=False)
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
    full = x0 > 0 and y0 > 0 and x1 < W - 1 and y1 < H - 1
    px = int((al > 0.5).sum())
    print("   全身：%s  alpha 盒 x %d..%d y %d..%d  本体 %d px  余量 左%d 右%d 上%d 下%d"
          % ("是" if full else "!! 被画幅切了", x0, x1, y0, y1, px,
             x0, W - 1 - x1, y0, H - 1 - y1))
    return dict(empty=False, full=full, px=px,
                box=[x0, y0, x1, y1])


def _char_objects(g):
    """collection 里除了模型还有那两盏专属灯，做遮罩/材质时要排掉灯。"""
    return [o for o in bpy.data.objects if o.type != "LIGHT" and (
            any(c.name == g.name for c in o.users_collection)
            or (o.parent and any(c.name == g.name
                                 for c in o.parent.users_collection)))]


def shoot(name):
    """建机位场景 -> 放玩偶 -> 渲 v 和 m 两张。

    房间和风管走同一个函数，只在**怎么摆**上分岔：房间站着（place），
    风管趴着爬（place_vent）—— 分岔的理由见 CRAWL 那段注释。
    """
    info = SCENES[name]()
    rank = free_rank(name)
    i = SLOT_OVERRIDE.get((CHAR, name),
                          SLOT_OVERRIDE.get(name, pick_slot(info, rank)))
    vent = name in VENT_NAMES
    if vent:
        # 风管是一条直管，横向挪没有意义（挪出去就在管壁里），所以不走
        # _point_for 那套 spread。也**不走 rank_slots** —— 那个按
        # 「scale 越接近 0.45 越好」排序，在管子里会把她排到 6.8 米开外，
        # 渲出来是管子尽头一个小点。爬管子这张要的正相反：**取最近的槽位**，
        # 让她怼着镜头爬过来。
        # 管子里**永远取最近的那个槽位**，然后按 vent_rank 沿管轴往里退。
        #
        # 不走 rank_slots：那个按「scale 越接近 0.45 越好」排序，
        # 在管子里会把角色排到 6.8 米开外，渲出来是管子尽头一个小点。
        # 爬管子这张要的正相反 —— 怼着镜头爬过来。
        #
        # **也不能直接用"第二近的槽位"给第二只。** 试过：管子里预设的槽位
        # 之间隔得很远（cam12 实测最近 1.9 m、下一个 4.7 m），第二只的本体
        # 从 14851 px 掉到 2145 px —— 管子尽头一个认不出的小点。
        # 所以改成**自己按米退**：沿相机->槽位这条线（正好就是管轴）
        # 往里挪 vent_rank * VENT_GAP，退多少完全可控。
        i = max(range(len(info["slots"])),
                key=lambda k: info["slots"][k]["scale"])
        pt = tuple(info["slots3d"][i])
        vr = int(CHARS[CHAR].get("vent_rank", 0))
        if vr:
            cx, cy = info["cam"][0], info["cam"][1]
            dx, dy = pt[0] - cx, pt[1] - cy
            n = math.hypot(dx, dy) or 1.0
            d = VENT_GAP * vr
            pt = (pt[0] + dx / n * d, pt[1] + dy / n * d, pt[2])
            print("[char] 风管让位：沿管轴往里退 %.2f m -> %s"
                  % (d, tuple(round(v, 2) for v in pt)))
    else:
        pt = _point_for(name, info, i, rank)
    g, _ = (place_vent(pt, info["cam"]) if vent else place(pt, info["cam"]))
    bpy.context.view_layer.update()

    chars = set(o.name for o in _char_objects(g))
    sc = bpy.context.scene
    old_t = sc.render.film_transparent
    old_c = sc.render.image_settings.color_mode
    touched = []

    if FULL_BODY:
        # ---- "不需要考虑障碍物"：家具对**相机光线**隐身，v 和 m 两遍都隐。
        #
        # 为什么两遍都要隐：只在遮罩那一遍隐的话，m 会多露出"被货架挡着的
        # 那半只牛"，但 v 在那块像素上画的是货架 —— 合成出来就是一头身上
        # 长着货架的牛。两遍必须看到同一个东西。
        #
        # 为什么是 visible_camera 不是 is_holdout：holdout 是"挖洞"，被挡住的
        # 部分会连着从 alpha 里被咬掉，抠出来是半截牛（build_jumpscare.hide_room
        # 的注释是同一件事）。
        #
        # **shadow 光线保留。** 跳杀那边连 visible_shadow 一起关，是因为值班台
        # 正挡在主光和牛之间、往它胸口投硬黑条；房间这边没有那种贴脸的遮挡，
        # 留着投影反而让她真的"在这间屋里"，而不是浮在上面。
        n = 0
        for o in bpy.data.objects:
            if o.name in chars or o.type != "MESH":
                continue
            if not hasattr(o, "visible_camera") or not o.visible_camera:
                continue
            o.visible_camera = False
            touched.append(o)
            n += 1
        print("   全身模式：%d 个家具对相机隐身" % n)
        render(OUT + "/v_" + name)
        sc.render.film_transparent = True
        sc.render.image_settings.color_mode = "RGBA"
        render(OUT + "/m_" + name)
        sc.render.film_transparent = old_t
        sc.render.image_settings.color_mode = old_c
        for o in touched:
            o.visible_camera = True
    else:
        render(OUT + "/v_" + name)

        # ---- 遮罩：房间物体全设 holdout（挖掉 alpha），只留角色
        for o in bpy.data.objects:
            if o.name in chars or o.type != "MESH":
                continue
            o.is_holdout = True
            touched.append(o)
        # _lib.setup 里 color_mode 是跟着 transparent 走的，房间建的时候是 RGB，
        # 只翻 film_transparent 存出来还是没 alpha 通道 —— 两个都得改
        sc.render.film_transparent = True
        sc.render.image_settings.color_mode = "RGBA"
        render(OUT + "/m_" + name)
        sc.render.film_transparent = old_t
        sc.render.image_settings.color_mode = old_c
        for o in touched:
            o.is_holdout = False

    # "全身照"是渲完才能验的 —— 事前那个 _in_frame 只看脚和头顶两个点
    chk = verify_full_body(OUT + "/m_" + name)

    # px 必须按**实际站位**重算，不能直接用 info["slots"][i] ——
    # POINT_OVERRIDE 的房间那两个已经对不上了
    return dict(id=name, slot=i, rank=rank, slot3d=list(pt), vent=vent,
                px=build_cam.slot_of(pt), cam=info["cam"],
                full_body=chk.get("full"), body_px=chk.get("px"),
                alpha_box=chk.get("box"))


def build_all(who=None, only=None):
    """who 给了就先切角色；only 不给就按登记表里那只角色走得到的房间来。"""
    if who:
        use(who)
    out = []
    for name in (only or rooms_of(CHAR)):
        try:
            out.append(shoot(name))
            print("[char] %s rank %d 槽位 %d %s"
                  % (name, out[-1]["rank"], out[-1]["slot"], out[-1]["px"]))
        except Exception as e:
            import traceback
            traceback.print_exc()
            print("[char] !! %s 失败: %s" % (name, e))
    p = os.path.join(_lib.RENDER, OUT, "_shots.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[char] ->", p)
    bad = [r["id"] for r in out if r.get("full_body") is False]
    if bad:
        print("[char] !! 被画幅切了（不是全身照）: %s" % bad)
    else:
        print("[char] 全部 %d 张都是全身照" % len(out))
    return out


print("[build_char] 已载入。build_all('wolf') / use('cats'); shoot('cam02_dining')")
