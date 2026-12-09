"""
build_office_flicker.py —— 办公室主灯的"亮度梯子"，给动态背景用

产出：
    art/render/office/anim_NN.png        2048x720   时间轴上用到的每一档亮度
    art/render/office/anim_timeline.json 每帧用第几张
    art/render/office/fan_0..5.png       2048x720   扇叶旋转 6 帧（带 alpha）

**闪灯的节奏是在这里手写、在 Blender 里烤成序列的**，不是到 Godot 里
用代码模拟出来的。下面 EVENTS / LAMP_MUL 就是那两条时间轴，改一个数就改
一处节奏，渲出来是什么样，游戏里就是什么样。

每一帧都是**真的 3D 光照**：灯暗下去时，地面的高光、墙上的反弹光、桌子的
投影是一起变的，不是整幅图乘一个暗系数。

## 三条电路，两条会闪

room_lights 那个 collection 里其实塞了不该属于同一条电路的四类东西：

    天花灯带 + 走廊夜灯   -> 主灯，走 EVENTS
    台灯                 -> 自己一路，走 LAMP_MUL（在主灯基础上再乘）
    显示器打在桌面的反光   -> 不闪。屏幕本身一直亮着，它的反光跟着灭
                            就成了"屏幕亮着但不照亮桌子"
    窗外路灯             -> 不闪。市电路灯跟这栋楼没关系；跟着灭的话，
                            闪的就不是"灯"是整幅图的曝光

台灯为什么是"乘"不是给绝对值：它跟顶灯吃同一路市电，楼里掉电时必须跟着掉。
乘 1.0 就是完全跟着主灯走，只有几个非 1.0 的时刻它才单飞。

## 为什么不是老老实实渲 96 帧

4 秒 x 24fps = 96 帧，但日光灯的时间轴**绝大部分是"常亮"** —— 96 帧里有
七十多帧两路亮度都一模一样，渲出来是 70 张完全相同的图，纯浪费。

所以这里按 (主灯, 台灯) **这一对**去重：把时间轴上出现过的不同组合挑出来渲
（十几张），再输出一张「第几帧用第几张」的索引表。Godot 那边照着索引表逐帧播，
播出来跟老老实实渲 96 帧一模一样，但只渲十几张。
台灯倍率是 1.0 的帧退化成 (k, k)，跟只有一条电路时完全一致 —— 所以加台灯
这一路只多渲了 2 张（17 -> 19）。

顺带一提，Cycles 的采样种子在这里是**锁死的**（seed 固定 + 关掉逐帧变种子）。
不锁的话每帧噪点图案不同，播起来整幅画面会"沙沙"地沸腾。

## 扇叶那一趟

桌面风扇的机身（底座/脖子/护罩）是**跟房间一起渲**的，所以它有正确的接触
阴影和环境光；只有三片叶子单独渲成带 alpha 的叠加层。房间设成 holdout，
于是护罩会把叶子正确地挡住（叶子在护罩后面），贴回去严丝合缝。

三片叶子 **120 度一个循环**，所以只渲 0…100 度这 6 帧，首尾天然接上。

    D:/blender.exe -b --python art/script/headless.py -- flicker
"""

import importlib
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import math
import os

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import build_office
importlib.reload(build_office)

OUT = "office/anim_%02d"
OUT_FAN = "office/fan_%d"

## 扇叶角度。3 片叶子 => 120 度就是一整圈，6 帧 x 20 度正好覆盖且首尾相接。
FAN_STEPS = 6
FAN_SPAN = 120.0

FPS = 24
LOOP_SEC = 4.0

## 闪灯时间轴：(秒, 主灯倍率)。**阶跃**插值 —— 日光灯是通/断，不是渐变，
## 做成渐变就成了"呼吸灯"，那是坏了的 LED 不是坏了的日光灯。
##
## 手写而不是随机生成：随机的每次渲染都不一样，没法复现也没法微调；
## 手写的话想让哪一下更狠，改那一行就行。
EVENTS = [
    (0.00, 1.00),
    # ---- 第一次抽搐：短促的三下
    (1.02, 0.08), (1.06, 1.00),
    (1.11, 0.05), (1.14, 0.86),
    (1.17, 0.10), (1.22, 1.00),
    # ---- 中间安静一段，让下一次更突然
    (2.30, 0.55), (2.34, 1.00),
    # ---- 第二次：一次深掉电，然后一格一格爬回来
    (2.62, 0.03), (2.72, 0.02), (2.80, 0.06),
    (2.88, 0.04), (2.96, 0.14), (3.04, 0.09),
    (3.12, 0.30), (3.20, 0.22), (3.30, 0.55),
    (3.40, 0.44), (3.52, 0.82), (3.64, 1.00),
    # ---- 收尾再抖一下，循环回 0 秒时不会太突兀
    (3.86, 0.62), (3.90, 1.00),
]

## 台灯自己那一路：(秒, **在主灯基础上再乘的倍率**)。
##
## 为什么是"乘"不是"给绝对值"：台灯跟顶灯吃的是同一路市电，楼里掉电的时候
## 它必须跟着掉 —— 大停电那两秒只有台灯还煌煌地亮着，那不是恐怖是穿帮。
## 所以 台灯亮度 = 主灯亮度 x 下面这个倍率，倍率默认 1.0 = 完全跟着主灯走。
##
## **这一路只在主灯常亮的那几段抖**，是有意的，两个原因：
##   1. 画面上：主灯稳、桌上那盏小灯自己嗡嗡地抽 —— 比两盏一起闪吓人得多，
##      因为"屋子好好的、偏偏你手边这盏不对劲"。
##   2. 成本上：倍率 = 1.0 的帧，(主灯, 台灯) 组合跟原来一模一样，不多渲一张。
##      只有下面这几个非 1.0 的倍率才各多渲一张。现在是 2 个 => 只多 2 张。
##
## 顺带把原来那条时间轴最闲的地方填上了：96 帧里有七十多帧主灯是常亮的，
## 以前那一大段除了风扇什么都不动。
LAMP_MUL = [
    (0.00, 1.00),
    (0.44, 0.30), (0.48, 1.00),      # 开场先自己抽一下，跟主灯没关系
    (1.62, 0.06), (1.67, 1.00),      # 主灯刚缓过来，台灯接着来两下
    (1.71, 0.30), (1.75, 1.00),
    (2.44, 0.06), (2.50, 1.00),      # 大掉电前最后一声预兆
]


def level_at(t, events=None):
    """阶跃求值：取最后一个不晚于 t 的事件。"""
    events = EVENTS if events is None else events
    k = events[0][1]
    for et, ek in events:
        if et <= t + 1e-6:
            k = ek
        else:
            break
    return k


def timeline():
    """算出每帧的 (主灯, 台灯) 亮度，再按**这一对**去重。

    去重的键从"一个亮度"变成"一对亮度" —— 两条电路各走各的，只有两边都
    一样的帧才是同一张图。台灯倍率是 1.0 的帧，这一对退化成 (k, k)，
    跟只有一条电路时完全一致，所以加台灯这一路**没有把原来那 17 张变多**，
    只多出倍率非 1.0 的那几张。

    返回 (pairs, index)：pairs[j] = (主灯亮度, 台灯亮度)，index[i] = 第 i 帧用第几张。
    """
    n = int(round(LOOP_SEC * FPS))
    pairs, index = [], []
    for i in range(n):
        t = i / float(FPS)
        k = round(level_at(t, EVENTS), 3)
        kl = round(k * level_at(t, LAMP_MUL), 3)
        p = (k, kl)
        if p not in pairs:
            pairs.append(p)
        index.append(pairs.index(p))
    return pairs, index

## ---- 房间那一堆灯里，哪些归主灯这条线管
##
## room_lights 这个 collection 里其实塞了四类东西，它们**不该是同一条电路**：
##   天花灯带 + 走廊夜灯  -> 主灯，闪
##   台灯                -> 自己一路，见 LAMP_MUL
##   屏幕反光            -> 不闪。两块显示器的自发光材质 (mat_mon_on) 本来就
##                          不在这个 collection 里、一直亮着；它打在桌面上的
##                          蓝光要是跟着主灯灭了，就成了"屏幕亮着但不照亮桌子"。
##   窗外路灯            -> 不闪。那是市电路灯，跟这栋楼没关系。楼里跳闸它还亮着，
##                          正好给漆黑的画面留一点轮廓 —— 全灭掉的话闪的就不是
##                          "灯"，是整幅图的曝光。
LAMP_NAMES = ("lamp_desk",)
STATIC_NAMES = ("lamp_screen", "streetlight")
## 台灯灯罩里那条发光管。它是 room 那个 collection 里的 mesh（跟灯座灯杆在一起），
## 不在 room_lights 里，所以下面 remember 扫 collection 是扫不到的，得点名。
## 不跟着台灯一起明灭的话，台灯"灭"的时候灯罩还亮着 —— 比不闪还假。
LAMP_MATS = ("mat_lamp_on",)

_BASE_E = {}        # 主灯物体名 -> 原始 energy
_BASE_EM = {}       # 材质名 -> 原始 Emission Strength
_LAMP_E = {}        # 台灯物体名 -> 原始 energy
_LAMP_EM = {}       # 台灯自发光材质名 -> 原始 Emission Strength


def remember(collection):
    """记下各条电路的原始亮度，以及**这一组里的自发光材质**。

    自发光必须一起记：灯管本身是个自发光的 mesh，只调 light 的话，
    灯灭了那根管子还在惨白地亮着。
    只收这个 collection 里的材质 —— 显示器和绿色应急灯是别的 collection，
    它们不归主灯这条线管，断电了也得亮着。
    """
    _BASE_E.clear()
    _BASE_EM.clear()
    _LAMP_E.clear()
    _LAMP_EM.clear()
    for name in LAMP_MATS:
        m = bpy.data.materials.get(name)
        b = bsdf_of(m) if m is not None else None
        if b is not None and "Emission Strength" in b.inputs:
            _LAMP_EM[name] = b.inputs["Emission Strength"].default_value
    for o in collection.all_objects:
        if o.type == "LIGHT":
            if o.name.startswith(STATIC_NAMES):
                continue
            if o.name.startswith(LAMP_NAMES):
                _LAMP_E[o.name] = o.data.energy
            else:
                _BASE_E[o.name] = o.data.energy
        elif o.type == "MESH":
            for slot in o.material_slots:
                m = slot.material
                if m is None or not m.use_nodes or m.name in _BASE_EM:
                    continue
                b = bsdf_of(m)
                if b is None or "Emission Strength" not in b.inputs:
                    continue
                v = b.inputs["Emission Strength"].default_value
                if v > 1e-4 and m.name not in LAMP_MATS:
                    _BASE_EM[m.name] = v
    return len(_BASE_E), len(_BASE_EM), len(_LAMP_E) + len(_LAMP_EM)


def dim(k, kl=None):
    """k = 主灯倍率，kl = 台灯倍率。kl 省略时台灯完全跟着主灯走。"""
    kl = k if kl is None else kl
    for name, e in _BASE_E.items():
        o = bpy.data.objects.get(name)
        if o is not None:
            o.data.energy = e * k
    for name, v in _BASE_EM.items():
        m = bpy.data.materials.get(name)
        b = bsdf_of(m) if m is not None else None
        if b is not None:
            b.inputs["Emission Strength"].default_value = v * k
    for name, e in _LAMP_E.items():
        o = bpy.data.objects.get(name)
        if o is not None:
            o.data.energy = e * kl
    for name, v in _LAMP_EM.items():
        m = bpy.data.materials.get(name)
        b = bsdf_of(m) if m is not None else None
        if b is not None:
            # 灯罩那条管不跟着掉到全黑：真日光灯/白炽丝在电压不足时是**暗红**，
            # 不是消失。留 8% 底，灭的那一帧还看得见一条暗暗的橙线。
            b.inputs["Emission Strength"].default_value = v * (0.04 + 0.96 * kl)


def fan_pass(S):
    """只渲扇叶那一趟。亮度那 17 张跟它无关，改扇叶不用重渲。"""
    # ---- 扇叶叠加层：房间设 holdout，只留三片叶子，带 alpha
    sc = bpy.context.scene
    old_t, old_c = sc.render.film_transparent, sc.render.image_settings.color_mode
    # _lib.setup 里 color_mode 是跟着 transparent 走的，只翻一个存出来还是没 alpha
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    touched = []
    for o in bpy.data.objects:
        if o.type == "MESH" and o.name.startswith("fan_blade"):
            continue
        if o.type == "MESH" and hasattr(o, "is_holdout"):
            o.is_holdout = True
            touched.append(o)
    show(S["rotor"], True)
    rotor = S["rotor_obj"]
    for i in range(FAN_STEPS):
        a = FAN_SPAN / FAN_STEPS * i
        rotor.rotation_euler = Euler((0.0, math.radians(a), 0.0), "XYZ")
        bpy.context.view_layer.update()
        print("[flicker] 扇叶第 %d 帧  %.0f 度" % (i, a))
        render(OUT_FAN % i)
    for o in touched:
        o.is_holdout = False
    sc.render.film_transparent = old_t
    sc.render.image_settings.color_mode = old_c
    rotor.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")



def power_out_pass(S):
    """真·断电那一张：主灯灭、**显示器也灭**、风扇停，只剩应急灯那点绿。

    跟 blackout.png 不是一回事 —— 那张是"主灯跳闸"，两块屏还亮着（所以它能
    当闪灯序列的最暗档）。这张是电全没了，屏幕跟着黑，屋里只剩应急灯和窗外
    透进来的一点街灯。给 power_out.tscn 当底图。
    """
    show(S["room"], True)
    show(S["lights"], False)
    show(S["emergency"], True)          # 应急灯自带电池，断电照亮
    for g in S["doors"].values():
        show(g, False)
    for g in S["halls"].values():
        show(g, False)
    show(S["rotor"], False)             # 没电了扇叶也停
    build_office.lamp_emit(0.0)         # 台灯灯管同理，也不在 lights 里

    # 显示器是自发光材质，不在 lights 这个 collection 里，得单独关
    m = bpy.data.materials.get("mat_mon_on")
    b = bsdf_of(m) if m is not None else None
    old = None
    if b is not None and "Emission Strength" in b.inputs:
        old = b.inputs["Emission Strength"].default_value
        b.inputs["Emission Strength"].default_value = 0.0

    print("[power_out] 主灯灭 + 显示器灭，只剩应急灯")
    render("office/power_out")

    if b is not None and old is not None:
        b.inputs["Emission Strength"].default_value = old
    build_office.lamp_emit(1.0)


def main():
    S = build_office.build()

    # 跟 render_office.py 的 only() 同一个状态：门开着、走廊灯关着、应急灯常亮。
    # 第 0 档必须跟 room.png 像素级同源，否则闪灯回到"最亮"时会跳一下。
    show(S["room"], True)
    show(S["lights"], True)
    show(S["emergency"], True)
    for g in S["doors"].values():
        show(g, False)
    for g in S["halls"].values():
        show(g, False)
    # 渲亮度梯子时把扇叶藏掉 —— 机身留着（它要有接触阴影），
    # 叶子等下单独渲成叠加层，不然 8 档 x 6 个角度就是 48 帧
    show(S["rotor"], False)

    n_light, n_em, n_lamp = remember(S["lights"])
    print("[flicker] 主灯 %d 盏 + 自发光材质 %d 种；台灯 %d 盏（自己一路）"
          % (n_light, n_em, n_lamp))
    print("[flicker] 不参与闪烁：%s" % ", ".join(
        o.name for o in S["lights"].all_objects
        if o.type == "LIGHT" and o.name.startswith(STATIC_NAMES)))

    # 锁死采样种子：不锁的话每帧噪点图案不同，播放时整幅画面会"沸腾"
    cy = bpy.context.scene.cycles
    cy.seed = 0
    if hasattr(cy, "use_animated_seed"):
        cy.use_animated_seed = False

    pairs, index = timeline()
    n_solo = sum(1 for k, kl in pairs if abs(kl - k) > 1e-6)
    print("[flicker] 时间轴 %.1f 秒 @ %dfps = %d 帧，去重后只要渲 %d 张"
          % (LOOP_SEC, FPS, len(index), len(pairs)))
    print("[flicker]   其中 %d 张是台灯单独抖的（主灯稳、只有桌上那盏在闪）"
          % n_solo)
    for i, (k, kl) in enumerate(pairs):
        dim(k, kl)
        bpy.context.view_layer.update()
        print("[flicker] 第 %d 张  主灯 x%.3f  台灯 x%.3f%s"
              % (i, k, kl, "   <- 台灯单飞" if abs(kl - k) > 1e-6 else ""))
        render(OUT % i)

    # 索引表落盘，post_office_flicker.py 读它生成 GDScript 常量
    import json
    tl = os.path.join(_lib.RENDER, "office", "anim_timeline.json")
    with open(tl, "w", encoding="utf-8") as f:
        json.dump({"fps": FPS, "index": index,
                   "levels": [k for k, _ in pairs],
                   "lamp": [kl for _, kl in pairs]}, f)
    print("[flicker] 索引表 ->", tl)

    dim(1.0, 1.0)

    fan_pass(S)

    save_blend("office/office_flicker")
    print("[flicker] %d 张亮度组合 + %d 帧扇叶 -> art/render/office/"
          % (len(pairs), FAN_STEPS))
