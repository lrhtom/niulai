# -*- coding: utf-8 -*-
"""build_wolf_fix_anim.py —— 狼的维修室的**动态背景**：后墙那排机器的灯变色

    D:/blender.exe -b --python art/script/headless.py -- wfixanim
    D:/blender.exe -b --python art/script/headless.py -- wfixanim preview
    python art/script/post_wolf_fix_anim.py

产出 art/render/f3/wfix_anim_NN.png（2048x960，16 张）
     art/render/f3/wfix_anim.json（每帧各机柜用了什么颜色）
后期打成雪碧图 2d/f3/wolf_fix_anim.png + 索引 2d/f3/wolf_fix_anim.json。

用户令 2026-09-03：「渲染修理室的动态动画，后面的机器灯光会变化颜色」。

## 跟 wolf_fix.png 是**同一个机位、同一套光**

相机、屋子、灯全部 import `render_wolf_fix` 的现成函数和常量，一个数都不重写 ——
两边各写一份的话，改了机位却忘了改这边，动图和静图就对不上，
而"对不上"的表现是狼突然跟背景错开一截，很难往这上面想。

## 动的只有两样东西，而且都在**后墙**

    机柜屏   4 块。**只有纯绿 / 纯红两档，硬切，中间不插值**
             （用户令 2026-09-03「不要粉色，用纯红色 / 纯绿色」）。
             大部分时间绿，轮流有一台转红几帧 —— 读作"一路作业挂了"，
             不是"整面墙在闪"。
    状态灯   12 颗。同样只有纯绿 / 纯红，阶跃硬切。
             状态灯是离散的，做成渐变就成了呼吸灯，读作装饰而不是读数。

第一版是**青色底上做色相漂**，漂到蓝紫那一段又被高强度曝到接近白，
出来就是粉的。现在从根上没有中间色。

## 亮度归一

纯绿的视亮度是纯红的近三倍，两档给同一个 strength 的话「变红那一帧
整屋暗一大截」—— 而那张狼是**单独渲的静态图**，屋子一忽明忽暗它立刻露馅。
所以走 `render_wolf_fix.set_emit()`，按 Rec.709 亮度反算强度：
颜色在变、总光通量不变。

**工作灯（那两盏白光）一动不动**。这一条是有意的：狼是**单独一张静态抠图**，
它身上的光是那两盏白灯给的。要是把主光也一起变色，狼的受光就跟屋子对不上，
一眼看出是贴上去的。机柜屏是背光/轮廓光，在近黑的毛上本来就只有一点点边缘，
色相漂过去看不出破绽。

## 每块屏一份**独立材质** —— 现在由 build_room 直接建好

`render_wolf_fix.build_room()` 已经按 `wf_screen_%d` / `wf_led_%d_%d` 一台一份
建出来了，这儿只要按名字取来改就行，不用再复制一遍。
（第一版四块屏共用一个材质，改一块四块一起变；后来在这儿复制，
现在挪回定义处 —— 一处定义，两边都用。）

## 噪点必须锁死

Cycles 的采样种子锁死 + 关掉逐帧变种子。不锁的话每帧噪点图案不同，
播起来整幅画面会"沙沙"地沸腾 —— 那不是氛围，那是渲染没做对。
"""

import importlib
import json
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib                       # noqa: E402
importlib.reload(_lib)
from _lib import *                # noqa: F403,E402

import _kit                       # noqa: E402
importlib.reload(_kit)
import render_wolf_fix as RW      # noqa: E402
importlib.reload(RW)

import bpy                        # noqa: E402

FPS = 8
LOOP_SEC = 2.0
N = int(round(FPS * LOOP_SEC))         # 16 帧
SAMPLES = 48                           # 静图那张是 96；动图一半，靠降噪补
SEED = 20260903

## 一台机柜连着红几帧。**大部分时间是绿的** —— 一排全红读成"整台机器废了"，
## 而这屋的设定是"机器在跑，只是有一路卡着"。
## 每台错开 5 帧，所以同一时刻最多一两台是红的，像故障在机柜之间轮转。
RED_FRAMES = 4
RED_PITCH = 5

OUT_DIR = "f3"
RENDER_DIR = os.path.join(_lib.PROJ, "art", "render", OUT_DIR)


def _find_mats():
    """按名字取 build_room 建好的那些材质（一台一份，见文件头）。"""
    scr = []
    led = []
    for i in range(RW.RACKS):
        m = RW.scr_mat(i)
        if m is None:
            raise SystemExit("找不到材质 wf_screen_%d —— build_room 改过了？" % i)
        scr.append(m)
        for k in range(RW.RACK_LEDS):
            ml = RW.led_mat(i, k)
            if ml is None:
                raise SystemExit("找不到材质 wf_led_%d_%d" % (i, k))
            led.append(((i, k), ml))
    return scr, led


def _frame_state(f):
    """第 f 帧：四块屏红不红 + 十二颗灯红不红。True = 红。"""
    scr = []
    for i in range(RW.RACKS):
        scr.append(((f + i * RED_PITCH) % N) < RED_FRAMES)
    led = {}
    for i in range(RW.RACKS):
        for k in range(RW.RACK_LEDS):
            # 每颗自己的相位，整排不会一起跳
            led["%d_%d" % (i, k)] = ((f + i * 3 + k * 5) % 8) < 2
    return scr, led


def main(preview=False):
    div = 4 if preview else 1
    RW.build_room()
    RW.add_wolf(None)
    # 狼不进背景那一张 —— 它是独立一层（同 render_wolf_fix 的 wolf_fix）
    for o in list(bpy.data.collections["wolf"].objects):
        o.hide_render = True

    scr_mats, led_mats = _find_mats()

    sc = bpy.context.scene
    sc.render.resolution_x = RW.W_PX // div
    sc.render.resolution_y = RW.H_PX // div
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 12 if preview else SAMPLES
    sc.cycles.use_denoising = True
    sc.render.film_transparent = False
    # 种子锁死，不然每帧噪点图案不同，播起来整幅画面在沸腾
    sc.cycles.seed = SEED
    if hasattr(sc.cycles, "use_animated_seed"):
        sc.cycles.use_animated_seed = False

    camera(loc=RW.CAM_LOC, look_at=RW.CAM_AIM, focal=RW.FOCAL)

    meta = {"n": N, "fps": FPS, "size": [RW.W_PX, RW.H_PX], "frames": []}
    for f in range(N):
        scr, led = _frame_state(f)
        for i in range(RW.RACKS):
            RW.set_emit(scr_mats[i],
                        RW.LIGHT_RED if scr[i] else RW.LIGHT_GRN, RW.SCR_LUM)
        for key, m in led_mats:
            RW.set_emit(m, RW.LIGHT_RED if led["%d_%d" % key] else RW.LIGHT_GRN,
                        RW.LED_LUM)
        bpy.context.view_layer.update()
        nm = "wfix_anim%s_%02d" % ("_preview" if preview else "", f)
        print("[wfixanim] %s  屏 %s" % (nm, "".join("R" if r else "G" for r in scr)))
        render("%s/%s" % (OUT_DIR, nm))
        meta["frames"].append({
            "screens": ["red" if r else "green" for r in scr],
            "leds": {k: ("red" if v else "green") for k, v in led.items()},
        })
    if not preview:
        os.makedirs(RENDER_DIR, exist_ok=True)
        with open(os.path.join(RENDER_DIR, "wfix_anim.json"), "w",
                  encoding="utf-8") as fp:
            json.dump(meta, fp, ensure_ascii=False, indent=1)
        print("[wfixanim] 出了 %d 帧 -> 跑 post_wolf_fix_anim.py 打雪碧图" % N)


if __name__ == "__main__":
    main()
