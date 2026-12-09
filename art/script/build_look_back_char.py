"""
build_look_back_char.py —— 回头看那间屋子里的角色（蛇 snack / 牛妈妈 cow）

产出每只一张：
    art/render/look_back/snack.png    2048x720 RGBA 抠像（房间设 holdout，只留角色）
    art/render/look_back/cow.png

## 为什么只有一张、为什么单开一个脚本

回头看只有**一个视角、一个姿势** —— 不像 15 个监控机位那样"角色 x 房间"要渲一
矩阵。所以不并进 build_char.py（那边整套机器都是围着房间循环转的），
单开一个就够。

## 两只的摆位规矩正好相反

    snack   **不许挡窗户**（见 build_look_back.clutter 的用户令），只能进侧区
    cow     **就是要在窗户上**（2026-08-28 用户令："在背后窗户上"）。
            她站在窗前，被那块过曝的玻璃从背后打成一个剪影 —— 房间里唯一的
            光源就是那扇窗，人形挡在前面就是最强的一张图。
所以 check() 对两只的判定是反过来的：snack 戳进窗洞算错，cow 不戳进去才算错。

## "和背景一样黑"（2026-08-27 用户令）

这只**不打专属光**，这是跟 build_char 最大的区别。那边给三只玩偶各配了一盏
轮廓光 + 一盏补光（char_lights），目的是把它们从暗房间里**挑出来**；
这条要求正好相反 —— 蛇要沉进黑里，只有手电筒扫到才认得出那儿有个东西。所以：

  · 不建 char_rim / char_fill，只吃 look_back 场景自己的灯
    （窗外冷白 + 相机位的 flash），跟房间受同一套光，天然同一个亮度档
  · 材质再按房间实测亮度压一档（VAL/SAT，见下）
  · 抠像那一遍照样要留着房间做 holdout，不然被杂物挡住的部分不会被咬掉

## 姿态：不用转

模型本身就是**立起来**的：尾巴平铺在地、身子竖起、头在 0.80 m 高，整体只有
0.18 m 厚 —— 是个薄薄的 S 形剪影。而且四视图验过：**头朝 -Y、嘴是张开的**。
look_back 的相机在 (0,-1.20,1.15) 朝 +Y 看，所以蛇**天然正对玩家**，
yaw 给 0。转 90 度反而会把那个剪影压成一条线，什么都看不出来。
（build_char 那边 YAW_OFFSET=180 是因为那三只模型自身朝 -Y 而房间相机朝向不同，
 别照抄。）

## 摆位

堆物间只有两个合法区（见 build_look_back.clutter 的注释，用户令"窗户不许挡"）：
    侧区  |x| > 0.377 * (y + 1.20)
    中区  z < 1.15 - 0.0575 * (y + 1.20)
蛇立起来有 1 米多高，中区放不下，只能进侧区。摆完跑 check() 让它自己算，
别靠眼睛看渲染图。

跑：
    D:/blender.exe -b --python art/script/headless.py -- lookbackchar        # 蛇
    D:/blender.exe -b --python art/script/headless.py -- lookbackchar cow    # 牛妈妈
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
import build_look_back as LB
importlib.reload(LB)

DROP = ("棱角球", "Icosphere", "Sphere")

## ---- 摆位是**解出来的**，不是试出来的 ----
##
## 三条约束一起解：
##
## 1. **全身要在画幅里**（2026-08-27 用户令"全身照"）。相机 z=1.15 平视，
##    地面上离相机 d 米处的脚底落在屏幕 y = 360 + atan(1.15/d) * 12.787。
##    画幅高 720，所以脚底要 <= 720 => d >= 2.15 m => y >= 0.95。
##    （12.787 px/度 是从窗洞那两个已知对应点标定出来的：
##      WIN_Z0=0.89 -> y=402，WIN_Z1=1.76 -> y=261，都在 d=4.50。）
##    取 y=1.35 (d=2.55)：脚底 y=670，下沿还留 50 px。
##
## 2. **不许挡窗户**（见 build_look_back.clutter）。侧区条件 |x| > 0.377*d，
##    d=2.55 时是 0.961；再加上蛇自己的半个体长 SIZE/2，
##    所以 |x| >= 0.961 + 0.75 = 1.71。
##
## 3. **别站进杂物里**。左侧 x -1.4..-1.9 / y 0.9..1.6 那块是空的
##    （前面是路锥 (-1.62,0.55)，后面是叠椅 (-2.20,1.75)）。
##
## 解出来 SIZE=1.5 / LOC=(-1.80, 1.35)：蛇高 1.22 m，屏幕上 331 px 高，
## 占画幅高度的 46%。改任何一个数都要把上面三条重算一遍。
## **2026-08-28 加了摇摆动画之后 x 改成 -1.95**，理由见 CHARS["snack"] 里的注释 ——
## 第 2 条约束要按"摆到极点时"算，不是按静帧算。
## ---- 牛妈妈的摆位，同样是解出来的 ----
##
## 1. **全身**：用上面同一条公式，d = y + 1.20。她 2.00 m 高，
##    y=2.90 (d=4.10) 时脚底 y_px = 360 + atan(1.15/4.10)*12.787 ≈ 560，
##    头顶 y_px = 360 - atan(0.85/4.10)*12.787 ≈ 210 —— 上下各留 200+ px。
##    再往前（y 小）她会顶出画幅上沿，再往后就贴到远墙里去了（远墙在 y=3.30）。
## 2. **要在窗户上**：窗洞 x ±1.70、z 0.89..1.76，在 y=3.30 的远墙上。
##    她站 x=0、y=2.90，就在窗正前方 0.40 m —— 剪影从窗中间穿过去。
##    check() 会把她跟窗洞的重叠面积算出来，没重叠就是摆错了。
## 3. **别站进杂物里**：中区（|x| < 0.377*d）按 clutter 的规矩只放得下矮东西
##    （z < 1.15 - 0.0575*d），所以窗前这条正中的过道本来就是空的 —— 这也正是
##    她能站在那儿的原因。
CHARS = {
    "snack": dict(          # 蛇 —— 侧区，不挡窗
        # x 从 -1.80 挪到 -1.95：**摇摆动画逼出来的**。静帧时它的右沿在
        # 像素 732、窗洞左沿 741，只剩 9 px；一摆起来（±6°，头横移约 ±33 px）
        # 第 1~7 帧就戳进窗洞了，破了"窗户不许挡"那条铁律。
        # 往左挪 0.15 m ≈ 43 px，20 帧里最右 726，余量 +15 px。
        # 再往左会顶到叠椅 (-2.20, 1.75)：渲了两个摆动极点核对过，
        # -1.95 时蛇还站在叠椅和扫帚之间那条缝里，没穿模。
        glb="snake-v3.glb", size=1.5, loc=(-1.95, 1.35, 0.0), yaw=0.0,
        sat=0.70, val=0.22, rough=0.92, spec=0.06,
        on_window=False,
        # ---- 循环摇摆动画（2026-08-28 用户令"蛇给我渲染动画"）----
        # **这只没有骨架**（snake-v3.glb 里 skins=0，见
        # memory/character-models-niulai.md），所以摆不出蛇形蠕动，
        # 只能整只当刚体转。好在它本来就是**立起来的眼镜蛇姿态**，
        # 立着的蛇原地左右摇本来就是它最自然的待机动作。
        #   sway  绕**世界 Y**（= 相机主轴）倾倒，支点在它脚下（holder 就在那儿）——
        #         屏幕上就是节拍器式的左右摆，头摆得最多、尾巴基本不动。
        #         **不要用绕 Z**：它是个薄薄的正对镜头的 S 形剪影，绕 Z 转只是
        #         把它转侧过去变成一条线，看不出在摆。
        #   turn  绕 Z 的小幅扭头，跟 sway 差 90 度相位 —— 两个正弦差相位
        #         合成的是个椭圆轨迹，比单轴来回摆有生气。
        #   bob   上下起伏，**两倍频**（一个来回起伏两次，落在两个摆动极点上）。
        anim=dict(frames=20, fps=10.0, cols=5, rows=4,
                  sway=6.0, turn=9.0, bob=0.022),
    ),
    "cow": dict(            # 牛妈妈 —— 窗正前方，剪影压在玻璃上
        glb="cow-mother-v4.glb", size=2.00, loc=(0.0, 2.90, 0.0), yaw=0.0,
        # 比蛇亮一档（0.22 -> 0.34）。理由不一样：蛇是"沉进黑里、手电筒扫到
        # 才认得出"，她是**背光剪影** —— 身后就是那块过曝的窗玻璃，轮廓天然
        # 清楚，正面反而几乎没有光。压到 0.22 的话手电筒照上去也只是一团黑，
        # 认不出是牛；0.34 能在光斑里看出黄色和犄角，出了光斑仍然是个黑影。
        sat=0.80, val=0.34, rough=0.90, spec=0.08,
        on_window=True,
        # **"全身图片，不需要考虑障碍物"（2026-08-28 用户令）**，跟
        # build_char 那边的 full_body 是同一件事：杂物对相机隐身，
        # 抠出来是完整的一只牛，不会被窗前那堆周转箱咬掉小腿。
        # 蛇不开 —— 它那张已经进游戏了，而且它的尾巴本来就该被杂物压住。
        full_body=True,
        # ---- 循环待机动画（2026-08-28 用户令"出现在后面也会循环播放动画"）----
        # **跟蛇不一样：她自带骨骼动画。** cow-mother-v4.glb 里有 4 段
        # （Idle / Interact / Jog Forward / Walk），实测 Idle 是 0..60 帧、
        # 首尾顶点差 0.0005 m —— 本来就是接得上的循环，直接采样就行，
        # 不用像蛇那样拿刚体摇摆凑（那是因为 snake-v3.glb 里 skins=0）。
        #
        # **但光有 Idle 不够。** 实测 Idle 逐段最大顶点位移只有 0.0404 m，
        # 摊到 2 米高的身子上是 2%；她在窗口里只有一百多像素高，
        # 换算下来单帧位移不到 3 px，基本看不出在动。
        # 所以在骨骼动画之上再叠一层很轻的刚体摇摆（幅度取蛇那套的一半），
        # 让"她在动"这件事在小尺寸下也读得出来。
        anim=dict(frames=20, fps=10.0, cols=5, rows=4,
                  action="Idle", sway=3.0, turn=4.0, bob=0.015),
    ),
    "cow_father": dict(     # 牛来爸 —— 跟牛妈妈同一个窗前解
        # 绑骨版（art/script/build_papa.py 导的）。这里其实用不上骨架，
        # 但四条渲染管线共用同一个文件，少一个版本就少一处会走偏的地方。
        glb="papa-v2-rigged.glb", size=2.10, yaw=0.0,
        # 摆位照抄牛妈妈那三条约束的解（见她上面那段）—— 窗正中、y=2.90。
        # 他高 2.10 m（比她高 0.10），按同一条公式头顶仍在画幅里，不用重解。
        #
        # **他俩会不会在窗口里叠在一起？** 会同时出现（两个脚本各跑各的
        # moves()），但**错开是在运行时做的、不在这里**：贴图一进 Godot 就被
        # 随机摆到窗口的某个位置（mama_caw.gd / cow_father.gd 里那句
        # randf_range），两边给的是不同的 x 区间。渲染这一步只负责出一张
        # "压在过曝玻璃上的背光剪影"，而窗正中就是这张图最好的机位。
        loc=(0.0, 2.90, 0.0),
        # 跟她同一档亮度（0.34）。理由一样：身后就是过曝的窗玻璃，正面几乎
        # 没光，靠轮廓认人；再压就是手电筒照上去也认不出是谁。
        # sat 比她低一档（0.80 -> 0.70）：他本来就是棕褐色，不像她那身黄
        # 需要留住"黄色牛妈妈"这个识别点。
        sat=0.70, val=0.34, rough=0.90, spec=0.08,
        on_window=True,
        full_body=True,
        # ---- 动画：**只有刚体摇摆，没有骨骼动画** ----
        # 他那个 glb 是我们自己绑的骨（art/script/build_papa.py），里头
        # **一段 action 都没有** —— 所以走蛇那条路（sway/turn/bob 三条正弦），
        # 不是她那条（action="Idle" 再叠一层轻摇摆）。
        # 幅度取她的中间档：她有 Idle 打底，只需要一点点摇摆把动作放大；
        # 他没有底，全靠这三条，给小了就是一张静帧。
        # sway 是绕**世界 Y** 倒、支点在脚下 —— 2.1 m 高的人摆 2.5 度，
        # 头横移约 0.09 m，屏幕上二十几像素，读得出"他在换重心"又不像在跳舞。
        anim=dict(frames=20, fps=10.0, cols=5, rows=4,
                  sway=2.5, turn=6.0, bob=0.020),
    ),
}

WHO = "snack"               # use() 改写
OUT = "look_back/snack"
GLB = SIZE = LOC = YAW = None
DARK_SAT = DARK_VAL = DARK_ROUGH = DARK_SPEC = None
ON_WINDOW = False
FULL_BODY = False
ANIM = None


def use(who):
    """切到某只角色 —— 之后所有函数读的都是这几个模块级全局量。"""
    if who not in CHARS:
        raise KeyError("没登记的角色 %r，已有：%s" % (who, list(CHARS)))
    c = CHARS[who]
    g = globals()
    g["WHO"], g["OUT"] = who, "look_back/" + who
    g["GLB"], g["SIZE"] = c["glb"], c["size"]
    g["LOC"], g["YAW"] = c["loc"], c["yaw"]
    g["DARK_SAT"], g["DARK_VAL"] = c["sat"], c["val"]
    g["DARK_ROUGH"], g["DARK_SPEC"] = c["rough"], c["spec"]
    g["ON_WINDOW"] = c["on_window"]
    g["FULL_BODY"] = bool(c.get("full_body"))
    g["ANIM"] = c.get("anim")
    return c

## 蛇那一档的 VAL 是**量出来定的**：渲了 0.78/0.40/0.22/0.12/0.06 五档，
## 分别是同区域背景亮度的 3.24 / 1.94 / 1.14 / 0.60 / 0.26 倍。
## 用户要"和背景一样黑" => 取 1.14 倍那一档（0.22）。
## 再往下（0.12）就真的什么都看不见了，不是"一样黑"是"没有"。
## 数值本身搬进上面的 CHARS 表了，这段留着是因为它记的是**怎么定的**。

use("snack")                # 默认值，老的调用方式（不带参数）照样能跑


def _sock(b, name, v):
    if name in b.inputs:
        b.inputs[name].default_value = v


def darken(objs):
    """把角色压到跟房间同一个亮度档。

    Base Color 是贴图驱动的（模型自带 5 MB 的鳞片贴图），所以**不能写
    default_value** —— 那个值在有贴图连着的时候根本不参与计算。
    跟 build_char.char_look 一样：在贴图和 Base Color 之间插一个
    HueSaturation 节点，压饱和 + 压明度。
    """
    done = set()
    hits = []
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
            bc = b.inputs["Base Color"]
            # **从插槽自己的 links 找，不要拿 l.to_node is b 去比。**
            # bpy 的 Python 包装对象是每次访问现造的，同一份底层数据两次取到的
            # 包装可能不是同一个对象，`is` 会失败 —— 失败了就悄悄走到下面那条
            # 写 default_value 的分支，而 Base Color 有贴图连着时那个值根本不
            # 参与计算，等于整个函数白跑（第一版就是这样：报"压暗了 1 个材质"，
            # 渲出来一点没变）。
            if bc.is_linked:
                link = bc.links[0]
                hs = m.node_tree.nodes.new("ShaderNodeHueSaturation")
                hs.name = WHO + "_dark"
                hs.location = (b.location.x - 260, b.location.y - 120)
                hs.inputs["Saturation"].default_value = DARK_SAT
                hs.inputs["Value"].default_value = DARK_VAL
                src = link.from_socket
                m.node_tree.links.remove(link)
                m.node_tree.links.new(src, hs.inputs["Color"])
                m.node_tree.links.new(hs.outputs["Color"], bc)
                hits.append(hs)
            else:
                c = list(bc.default_value)
                g = sum(c[:3]) / 3.0
                bc.default_value = [
                    min(1.0, max(0.0, (g + (c[i] - g) * DARK_SAT) * DARK_VAL))
                    for i in range(3)] + [1.0]
            _sock(b, "Roughness", DARK_ROUGH)
            _sock(b, "Specular IOR Level", DARK_SPEC)
            _sock(b, "Metallic", 0.0)
    print("[%s] 压暗：材质 %d 个，插了 %d 个 HueSaturation 节点"
          % (WHO, len(done), len(hits)))
    return hits


def check(g):
    """角色跟窗洞的关系。跟 build_look_back.check_clear 同一套算法。

    返回 (重叠到窗洞的物体列表, 窗洞矩形)。**这个列表是好是坏取决于是谁**：
    蛇不许挡窗（非空 = 错），牛妈妈就是要挡在窗上（空 = 错）。
    """
    win = LB.win_rect()
    x0, x1 = win["x"] + 4, win["right"] - 4
    y0, y1 = win["y"] + 4, win["bot"] - 4
    bad = []
    for o in g.all_objects:
        if o.type != "MESH":
            continue
        pts = [project_px_pano(o.matrix_world @ Vector(c)) for c in o.bound_box]
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        if max(xs) > x0 and min(xs) < x1 and max(ys) > y0 and min(ys) < y1:
            bad.append((o.name, (round(min(xs)), round(min(ys)),
                                 round(max(xs)), round(max(ys)))))
    return bad, win


def rect_px(g):
    """角色在 2048x720 上的实际像素矩形 —— Godot 那边摆位要用。"""
    xs, ys = [], []
    for o in g.all_objects:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            p = project_px_pano(o.matrix_world @ Vector(c))
            xs.append(p[0])
            ys.append(p[1])
    return dict(x=round(min(xs)), y=round(min(ys)),
                right=round(max(xs)), bot=round(max(ys)))


def _arm_in(g):
    """collection 里的骨架。没有就返回 None（蛇就是没有）。"""
    for o in bpy.data.objects:
        if o.type == "ARMATURE" and any(c.name == g.name
                                        for c in o.users_collection):
            return o
    return None


def act_frame(arm, i, n):
    """把 glb 自带的那段动画采样到第 i 帧（共 n 帧）。

    **区间取左闭右开**：动画的首尾两帧是同一个姿势（实测差 0.0005 m），
    两头都采就会在循环处停顿一帧。Idle 是 0..60、n=20，取的是 0,3,…,57。
    """
    if arm is None or not ANIM or not ANIM.get("action"):
        return None
    act = bpy.data.actions.get(ANIM["action"])
    if act is None:
        print("[%s] !! glb 里没有名为 %r 的动画" % (WHO, ANIM["action"]))
        return None
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    f0, f1 = act.frame_range
    f = f0 + (f1 - f0) * i / float(n)
    bpy.context.scene.frame_set(int(round(f)))
    bpy.context.view_layer.update()
    return f


def sway_frame(holder, i, n):
    """把角色摆到循环动画的第 i 帧（共 n 帧）。

    三条正弦都以 2pi*i/n 为自变量，所以**第 n 帧 = 第 0 帧**，接得上、不跳。
    支点是 holder，而 import_model 把 holder 放在模型脚底中心 —— 转它等于
    绕着尾巴那一坨转，头摆得最多，正是立起来的蛇该有的样子。
    """
    th = 2.0 * math.pi * i / float(n)
    a = ANIM
    roll = a["sway"] * math.sin(th)                 # 绕世界 Y：屏幕上的左右摆
    turn = a["turn"] * math.sin(th + math.pi / 2)   # 绕 Z：扭头，差 90 度相位
    dz = a["bob"] * math.sin(2.0 * th)              # 起伏，两倍频
    holder.location = (LOC[0], LOC[1], LOC[2] + dz)
    holder.rotation_euler = Euler((0.0, math.radians(roll),
                                   math.radians(YAW + turn)), "XYZ")
    bpy.context.view_layer.update()
    return roll, turn, dz


def main(samples=64, tag="", who=None, frames=None):
    """frames 给了就渲那么多帧（覆盖 CHARS 里的 anim.frames），用来试拍。
    frames=0 强制只渲一张静帧。"""
    if who:
        use(who)
    S = LB.build(samples=samples)
    show(S["glass"], False)          # 跟 room.png 那一遍一致：窗玻璃不画

    g = group(WHO)
    holder = import_model("niulai", loc=LOC, rot=(0, 0, YAW), target_size=SIZE,
                          collection=g, name=WHO, file=GLB, drop=DROP)
    hs = darken([o for o in bpy.data.objects
                 if o.type == "MESH" and any(c.name == WHO
                                             for c in o.users_collection)])
    if not hs:
        print("[%s] !! 一个 HueSaturation 都没插上 —— 压暗没生效，别信渲染结果"
              % WHO)
    bpy.context.view_layer.update()

    bad, win = check(g)
    print("[%s] 窗洞矩形 %s" % (WHO, win))
    print("[%s] 角色的像素矩形 %s" % (WHO, rect_px(g)))
    if ON_WINDOW:
        # 她**就是要**压在窗户上，所以这里反过来判：没压上才是摆错了
        print("[%s] %s" % (WHO, "剪影压在窗户上了" if bad
                           else "!! 没压到窗户上 —— LOC 要往窗中间挪"))
    elif bad:
        print("[%s] !! 戳进窗洞了: %s" % (WHO, bad))
    else:
        print("[%s] 没挡窗户" % WHO)

    # ---- 抠像：房间 + 杂物全设 holdout，只留角色。
    # 留着 holdout 而不是干脆隐藏房间，是为了让**被杂物挡住的那部分角色**
    # 自动从 alpha 里被咬掉 —— 直接隐藏的话她会整个浮在杂物前面。
    keep = set(o.name for o in g.all_objects)
    touched = []
    for o in bpy.data.objects:
        if o.type != "MESH" or o.name in keep:
            continue
        if FULL_BODY:
            # 家具/杂物对**相机光线**隐身：她照样吃这间屋的光和影，但没有
            # 任何东西能从她的 alpha 上咬一口 —— 抠出来一定是完整的一只牛。
            if hasattr(o, "visible_camera") and o.visible_camera:
                o.visible_camera = False
                touched.append(o)
        else:
            o.is_holdout = True
            touched.append(o)
    sc = bpy.context.scene
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"

    n = ANIM["frames"] if (ANIM and frames is None) else (frames or 0)
    if n:
        # ---- 循环动画：**场景只建一遍**，每帧只动角色自己。
        # 每帧重跑一次 LB.build() 要重新导十几个模型、重建整间屋子，
        # 20 帧就是二十遍，而这些东西一帧都不会变。
        arm = _arm_in(g)
        for i in range(n):
            # 顺序：**先摆骨骼再动 holder**。反过来 frame_set 会重新求值整条
            # 依赖链，holder 的位移照样在，但读回来的包围盒可能是上一帧的。
            f = act_frame(arm, i, n)
            roll, turn, dz = sway_frame(holder, i, n)
            if f is not None and i == 0:
                print("[%s] 用 glb 自带动画 %r，采样 %d 帧"
                      % (WHO, ANIM["action"], n))
            r = rect_px(g)
            bad, _ = check(g)
            print("[%s] f%02d  摆 %+5.1f°  扭 %+5.1f°  起伏 %+.3f  "
                  "像素矩形 x %d..%d  %s"
                  % (WHO, i, roll, turn, dz, r["x"], r["right"],
                     "!! 戳进窗洞" if (bad and not ON_WINDOW) else ""))
            render("%s_f%02d%s" % (OUT, i, tag))
        # 把这只的动画规格落地成一个 json —— post_look_back.py 是纯 Python、
        # 进不来 bpy，读不到 CHARS。让它读这个文件，规格就只有 CHARS 一个源头，
        # 不用两边各抄一份帧数/行列数（抄了就一定会有一天对不上）。
        spec = dict(who=WHO, frames=n, fps=ANIM["fps"] if ANIM else 12.0,
                    cols=ANIM["cols"] if ANIM else n, rows=ANIM["rows"] if ANIM else 1)
        jp = os.path.join(_lib.RENDER, "look_back", "%s_anim.json" % WHO)
        with open(jp, "w", encoding="utf-8") as f:
            import json as _json
            f.write(_json.dumps(spec, ensure_ascii=False, indent=1))
        print("[%s] %d 帧 -> art/render/%s_f00..%02d.png   规格 -> %s"
              % (WHO, n, OUT, n - 1, os.path.basename(jp)))
    else:
        render(OUT + tag)

    for o in touched:
        if FULL_BODY:
            o.visible_camera = True
        else:
            o.is_holdout = False
    if not n:
        _verify(tag)
    return rect_px(g)


def _verify(tag=""):
    """渲完读回图，量**真实的 alpha 包围盒**，确认全身都在画幅里。

    不能拿 rect_px() 当数：那是包围盒八个角的投影、是**外接**的，
    比真实剪影大一圈。"全身照"这条只能拿渲出来的 alpha 说话。

    用 bpy.data.images 读而不是 PIL —— **Blender 自带的 Python 没有 PIL**
    （numpy 有）。而且它的 pixels 是**从下往上**排的，所以行号要翻过来
    才是屏幕坐标。
    """
    import numpy as np
    p = os.path.join(_lib.RENDER, OUT + tag + ".png")
    img = bpy.data.images.load(p, check_existing=False)
    W, H = img.size
    buf = np.empty(W * H * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    al = buf.reshape(H, W, 4)[..., 3][::-1]      # 翻成从上往下
    ys, xs = np.where(al > 0.03)
    bpy.data.images.remove(img)
    if not len(xs):
        print("[%s] !! 渲出来是空的" % WHO)
        return
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
    full = x0 > 0 and y0 > 0 and x1 < W - 1 and y1 < H - 1
    print("[%s] 实拍 alpha 包围盒 x %d..%d  y %d..%d  (画幅 %dx%d)"
          % (WHO, x0, x1, y0, y1, W, H))
    print("[%s] 全身照：%s   四边余量 左%d 右%d 上%d 下%d"
          % (WHO, "是" if full else "!! 被画幅切了", x0, W - 1 - x1, y0,
             H - 1 - y1))
