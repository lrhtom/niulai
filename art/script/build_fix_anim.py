"""
build_fix_anim.py —— 维修室的动态背景：**顶灯抽搐 + 那扇门轻轻晃**

    D:/blender.exe -b --python art/script/headless.py -- fixanim
    python art/script/post_fix_anim.py

产出 art/render/f2_eye/fix_anim_NN.png（2048x960，24 张）
     art/render/f2_eye/fix_anim.json（每帧用了什么亮度 / 门开多少度）
后期打成雪碧图 2d/f2/fix_room_anim.png + 索引 2d/f2/fix_room_anim.json，
外加一张 GIF 预览。

## 跟 fix_room.png 是**同一个机位、同一套光**

相机参数直接 import `render_fix_room` 的常量，一个数都不重写 ——
两边各写一份的话，改了机位却忘了改这边，动图和静图就对不上，
而"对不上"的表现是玩家一进屋画面跳一下，很难往这上面想。

第 0 帧（灯全亮 + 门在基准角度）跟 `fix_room.png` 是同一张画面，
只是采样低一档。所以静图当"常态"、动图当"闹起来"，可以直接切。

## 两样东西在动，动的方式完全不同

**灯：阶跃。** 日光灯是通/断，不是渐变；做成渐变就成了呼吸灯，
那是坏了的 LED 不是坏了的日光灯。所以 `EVENTS` 是一张 (秒, 倍率) 表，
取值时找**最后一个不晚于 t 的事件**，中间不插值。同 build_office_flicker。

灯管的**自发光材质**必须跟着灯一起暗 —— 只调 light 的话，灯灭了那根管子
还在惨白地亮着，比不闪还假。而且要给它一份**独立的材质副本**：
`mat_led` 是全屋公用的，直接改它会把柜面指示灯一起拖下水。

**门：连续。** 门是被穿堂风推的，不是被开关控制的，所以走平滑曲线。
用两个正弦叠加（周期 L 和 L/2）而不是一个 —— 单个正弦太规整，
看着像门装在电机上。两项周期都能整除 L，所以首尾天然接得上。

## 门是**绕合页转**，不是原地转

`door_leaf` 里门扇是一根从合页伸出去的方料，物体原点在**门扇中心**。
直接给它加 rotation_euler.z，门会绕自己中心打转，两头都甩出墙 ——
必须绕合页那条竖轴转。合页位置从门扇自己的姿态反推：

    合页 = 门扇中心 - (门宽/2) x (cos rz, sin rz)

门框、观察窗、把手条是四个独立物体，得一起转，所以先把四个的
`matrix_world` 记下来当基准，每帧从基准重算，**不要在上一帧的基础上叠加**
（叠加会累积浮点误差，转一圈下来门会漂）。

## 噪点必须锁死

Cycles 的采样种子锁死 + 关掉逐帧变种子。不锁的话每帧噪点图案不同，
播起来整幅画面会"沙沙"地沸腾 —— 那不是氛围，那是渲染没做对。
后期那一道颗粒也得用同一个 seed，两头都锁才行（见 post_fix_anim）。
"""

import importlib
import json
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib                       # noqa: E402
importlib.reload(_lib)
from _lib import *                # noqa: F403,E402

import _kit                       # noqa: E402,F401

import build_f2                   # noqa: E402
importlib.reload(build_f2)

import render_fix_room as RF      # noqa: E402
importlib.reload(RF)

import bpy                        # noqa: E402
import mathutils                  # noqa: E402

FPS = 12
LOOP_SEC = 2.0
N = int(round(FPS * LOOP_SEC))     # 24 帧
## 动画那一趟的采样。比静图（96）低一档：24 张要渲，而画面上真正在变的
## 只有灯和一扇门，降噪之后差别看不出来。
SAMPLES = 48
SEED = 20260901                    # 锁死，见文件头

## 顶灯的时间轴：(秒, 亮度倍率)。**阶跃**，不插值。
##
## 节奏是手写的，不是随机的 —— 随机的每次渲染都不一样，没法复现也没法微调。
## 两秒里安排了三件事：开头一记短抽、中间一次半灭、最后一段"掉下去再一格
## 一格爬回来"。爬回来那段是这条时间轴的重点：一下子亮回来读作"灯闪了"，
## 挣扎着亮回来才读作"这屋的电有问题"。
EVENTS = [
    (0.00, 1.00),
    (0.30, 0.07), (0.34, 1.00),          # 一记短抽
    (0.38, 0.12), (0.42, 0.92),
    (0.96, 0.48), (1.00, 1.00),          # 中间半灭一下，为后面那次垫一下
    (1.28, 0.04), (1.36, 0.02), (1.44, 0.09),   # 掉下去
    (1.52, 0.05), (1.60, 0.26), (1.68, 0.17),   # 一格一格爬
    (1.76, 0.52), (1.84, 0.40), (1.92, 0.86),
]

## 门。`f2_east.f2_fix` 里那扇通东办公室的门是 `ajar=14` 度虚掩着的，
## 这里在那个角度上下**微微**晃 —— 两个正弦叠加，见文件头。
##
## 幅度按**自由端摆动 ±4.8 厘米**定，不是按角度定：
## 摆的是"穿堂风推了一下"，人眼读的是门缝变了多少，不是转了几度。
## 再大就不是穿堂风，是"有东西在推门"（那是另一件事，真要做那个效果，
## 把幅度加到 6 度以上并且配一声门轴响）。
##
## **2026-09-02 重算**：那扇门从单扇 1.24 米改成了对开双扇（用户令，
## 见 f2_east.door_fill），动的是靠 +u 那一扇 `dr_offe_b`，宽 0.61 米。
## 门扇窄了一半，同样的 ±4.8 厘米就得转两倍的角度：
##     asin(0.048 / 0.61) = 4.5 度，原来是 asin(0.048 / 1.24) = 2.2 度
## 所以 A1/A2 各乘 2.05。**不改的话门只晃 2.3 厘米，等于看不见。**
DOOR_A1, DOOR_A2 = 3.0, 1.4
## **必须是 `dr_offe_b` 不是 `dr_offe`**：改成双扇之后已经没有叫 `dr_offe`
## 的物体了，只有 `dr_offe_a` / `dr_offe_b` 那两扇。写 `dr_offe` 的话
## `wire_door()` 里那句 `o.name in DOOR_NAMES` 一个都匹配不上，
## 会退回 `objs[0]`（可能是块踢脚板），拿它的姿态去反推合页 ——
## **不报错**，只是两扇门一起绕着一个莫名其妙的轴转。
DOOR_NAMES = ("dr_offe_b",)        # 这几个前缀的物体一起绕合页转
DOOR_W = 0.61                      # = (d_offe["w"] - 0.06) / 2 - 0.01，见 door_fill

## 顶灯：`three_light` 建出来的那盏 area 灯叫 ledlight，灯管 mesh 叫 leddif。
## **只有亮着的那一条**才挂 mat_led（灭的那两条挂 mat_wall_white），
## 所以认材质、不认物体名 —— 名字带不带 .001 后缀取决于建屋顺序。
LIGHT_PREFIX = "ledlight"
TUBE_PREFIX = "leddif"
LED_MAT = "mat_led"
ANIM_MAT = "fix_led_anim"

OUT = "f2_eye/fix_anim_%02d"
META = os.path.join(_lib.RENDER, "f2_eye", "fix_anim.json")


def level_at(t):
    """阶跃求值：取最后一个不晚于 t 的事件。"""
    k = EVENTS[0][1]
    for et, ek in EVENTS:
        if et <= t + 1e-6:
            k = ek
        else:
            break
    return k


def door_delta(t):
    """门相对基准角度偏几度。两个正弦叠加，周期都能整除 LOOP_SEC，首尾接得上。"""
    w = 2.0 * math.pi / LOOP_SEC
    return DOOR_A1 * math.sin(w * t) + DOOR_A2 * math.sin(2.0 * w * t + 1.1)


# ---------------------------------------------------------------- 灯
def _emit_input(m):
    """拿到这块材质的「自发光强度」输入口。Principled 和 Emission 两种都认。"""
    b = bsdf_of(m)
    if b is not None and "Emission Strength" in b.inputs:
        return b.inputs["Emission Strength"]
    e = node_of(m.node_tree, "ShaderNodeEmission")
    return e.inputs["Strength"] if e is not None else None


def wire_lights():
    """找到亮着的那盏顶灯和它的灯管，返回 (灯, 原始能量, 强度输入口, 原始强度)。

    灯管要**换成一份独立的材质副本**：`mat_led` 是全屋公用的
    （柜面指示灯之类也挂它），直接改原材质会把它们一起拖暗。
    """
    lamps = [o for o in bpy.data.objects
             if o.type == "LIGHT" and o.name.startswith(LIGHT_PREFIX)]
    tubes = []
    for o in bpy.data.objects:
        if o.type != "MESH" or not o.name.startswith(TUBE_PREFIX):
            continue
        if any(m is not None and m.name == LED_MAT for m in o.data.materials):
            tubes.append(o)
    if not lamps:
        raise SystemExit("!! 屋里没找到 %s* 的灯，时间轴没东西可动" % LIGHT_PREFIX)
    src = bpy.data.materials[LED_MAT]
    anim = bpy.data.materials.get(ANIM_MAT) or src.copy()
    anim.name = ANIM_MAT
    for o in tubes:
        o.data.materials.clear()
        o.data.materials.append(anim)
    inp = _emit_input(anim)
    print("[fixanim] 顶灯 %d 盏（%s）、灯管 %d 段换成独立材质 %s"
          % (len(lamps), " ".join(o.name for o in lamps), len(tubes), ANIM_MAT))
    return (lamps, [o.data.energy for o in lamps], inp,
            inp.default_value if inp else 0.0)


# ---------------------------------------------------------------- 门
def wire_door():
    """记下门那几个零件的原始姿态，并反推合页在哪。

    合页 = 门扇中心 - (门宽/2) x (cos rz, sin rz)，见文件头。
    门扇本体是四个零件里**没有后缀**的那个（dr_offe），它的 rz 就是门的朝向。
    """
    objs = [o for o in bpy.data.objects
            if any(o.name == p or o.name.startswith(p + "_")
                   for p in DOOR_NAMES)]
    if not objs:
        raise SystemExit("!! 屋里没找到 %s，门动不了" % str(DOOR_NAMES))
    leaf = next((o for o in objs if o.name in DOOR_NAMES), objs[0])
    rz = leaf.rotation_euler.z
    hinge = mathutils.Vector((
        leaf.location.x - (DOOR_W / 2.0) * math.cos(rz),
        leaf.location.y - (DOOR_W / 2.0) * math.sin(rz),
        0.0))
    base = {o.name: o.matrix_world.copy() for o in objs}
    print("[fixanim] 门 %d 个零件（%s），合页在 (%.3f, %.3f)"
          % (len(objs), " ".join(o.name for o in objs), hinge.x, hinge.y))
    return objs, base, hinge


def set_door(objs, base, hinge, delta_deg):
    """绕合页那条竖轴转 delta 度。**每帧都从 base 重算**，不在上一帧上叠。"""
    T = mathutils.Matrix.Translation(hinge)
    R = mathutils.Matrix.Rotation(math.radians(delta_deg), 4, "Z")
    Mx = T @ R @ T.inverted()
    for o in objs:
        o.matrix_world = Mx @ base[o.name]


# ---------------------------------------------------------------- 主流程
def main(preview=False):
    build_f2.ROOMS["fix"]()
    # **跟静图删同一扇门**：相机就站在那个门洞里，不删的话 24 帧全是一块绿墙
    # （见 render_fix_room.drop_cam_door 的说明）。两边必须一致，
    # 否则静图切到动图会突然多出一扇门。
    RF.drop_cam_door()
    lamps, lamp_e, emit_in, emit_e = wire_lights()
    dobjs, dbase, hinge = wire_door()

    sc = bpy.context.scene
    div = 4 if preview else 1
    sc.render.resolution_x = RF.W_PX // div
    sc.render.resolution_y = RF.H_PX // div
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 12 if preview else SAMPLES
    sc.cycles.use_denoising = True
    # **锁死噪点**，见文件头
    sc.cycles.seed = SEED
    if hasattr(sc.cycles, "use_animated_seed"):
        sc.cycles.use_animated_seed = False
    camera(loc=RF.CAM_LOC, look_at=RF.CAM_AIM, focal=RF.FOCAL)
    bpy.context.view_layer.update()

    frames = []
    for i in range(N):
        t = i / float(FPS)
        k = level_at(t)
        dd = door_delta(t)
        for o, e in zip(lamps, lamp_e):
            o.data.energy = e * k
        if emit_in is not None:
            emit_in.default_value = emit_e * k
        set_door(dobjs, dbase, hinge, dd)
        bpy.context.view_layer.update()
        print("[fixanim] 第 %2d/%d 帧  t=%.3fs  灯 %.2f  门 %+.2f°"
              % (i + 1, N, t, k, dd))
        render((OUT % i) + ("_preview" if preview else ""))
        frames.append(dict(i=i, t=round(t, 4), light=k, door=round(dd, 3)))

    if preview:
        return frames
    os.makedirs(os.path.dirname(META), exist_ok=True)
    with open(META, "w", encoding="utf-8") as f:
        json.dump(dict(fps=FPS, loop=LOOP_SEC, n=N,
                       size=[RF.W_PX, RF.H_PX], frames=frames),
                  f, ensure_ascii=False, indent=1)
    print("[fixanim] %d 帧 -> %s" % (N, META))
    return frames


if __name__ == "__main__" or True:
    print("[build_fix_anim] 已载入。main()")
