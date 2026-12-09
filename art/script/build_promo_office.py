# -*- coding: utf-8 -*-
"""
build_promo_office.py —— 升职恭喜页的两张底图：**2F 员工办公室** / **2F 经理办公室**

    D:/blender.exe -b --python art/script/headless.py -- promooffice preview          # 两张小预览
    D:/blender.exe -b --python art/script/headless.py -- promooffice                  # 两张正式
    D:/blender.exe -b --python art/script/headless.py -- promooffice staff [preview]  # 只渲一张
    python art/script/post_promo_office.py                                            # -> 2d/promotion/

用户令 2026-09-13：

    「渲染一个小员工办公室的png画面 如果玩家打过第5夜专注（转正）那么跳转到这里 并且使用打字特效恭喜
      如果升经理 也 渲染2楼经理办公室的图像并且使用打字特效恭喜」

## 屋子就是游戏里那两间

`build_f2` 注册表里的 `offe`（集团员工办公室·东）和 `mgr`（经理办公室），**原样建、一件家具都不挪** ——
玩家在 2F 走进过这两间，恭喜页上看到的必须是同一间（同 build_boss_office 对 6F CEO 办公室的规矩）。

**员工办公室挑东边那间**（7.6 x 7 m），不挑西边那间（11.2 x 7 m 的大开间）：用户说的是「小员工办公室」，
而且东边那间两组背靠背工位，一张图装得下"你的工位"。[假设]

只改两样：

    灯      游戏里 `offe` 是"夜里灯几乎全灭"（灯带只留最里面一条，给监控画面的气氛）。
            恭喜页要看得清屋里：建屋之前把 `led_linear` 包一层，**每一条灯带都走原来的函数亮起来**，
            关着的给一个亮度。`mgr` 本来就全开，不动。窗外照旧是夜 —— 这栋楼的基调就是夜里
            （memory/art-style-night-campus），"熬过第五夜"也正好是天还没亮的时候。[假设]
    机位    不是监控探头。一台普通相机、人眼高度：
              员工办公室  站在南边进门那一侧，斜着往东北看两组工位 + 落地玻璃转角
              经理办公室  站在访客那一侧（南），正对大桌、老板椅、椅子背后的北窗
"""

import importlib
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402

import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402

OUT = "promo_office"
W_OUT, H_OUT = 2560, 1600
SAMPLES = 128

## 每张一份：房间 id、机位、对准哪儿、焦距、曝光
SHOTS = {
    # 员工办公室：第一版对准 (1.35, 1.75, 0.98)，画面正中是地上那两个垃圾桶（-0.05, -1.35）——
    # 抬高视线、往东挪一点，垃圾桶落到下沿外面，工位 + 玻璃转角 + 灯带占画面
    "staff": dict(room="offe", loc=(-2.80, -2.85, 1.55), aim=(1.55, 1.70, 1.22), focal=22.0,
                  exposure=0.05),
    # 两张第一版曝光 -0.35 / -0.40 偏暗 —— 恭喜页上还要压一层暗幕再印字，底图本身得亮一档
    "manager": dict(room="mgr", loc=(0.85, -2.95, 1.48), aim=(-0.10, 1.75, 1.05), focal=22.0,
                    exposure=0.0),
}
## 被强制打开的那几条灯带给多亮（原来 e=0 的）。`mgr` 那两条原本就是 190 / 175，这个数照着它挑
LED_ON_E = 150.0


def _force_leds_on():
    """建屋之前把 `led_linear` 换成"永远开着"的版本。

    **换在调用方的模块里**：`three_light` 在 build_cam 里、用的是 build_cam 模块全局的 `led_linear`
    （`from _kit import *` 拷过去的名字），光改 `_kit.led_linear` 没用。三个模块都换一遍。
    """
    import _kit
    import build_cam
    orig = _kit.led_linear

    def lit(g, M, loc, length=2.4, axis="y", energy=90.0, on=True, lights_collection=None):
        e = energy if (on and energy > 0.0) else LED_ON_E
        return orig(g, M, loc, length=length, axis=axis, energy=e, on=True,
                    lights_collection=lights_collection)

    mods = [_kit, build_cam]
    for nm in ("f2_east", "f2_west", "f2_axis"):
        try:
            mods.append(importlib.import_module(nm))
        except ImportError:
            pass
    for m in mods:
        if hasattr(m, "led_linear"):
            m.led_linear = lit
    return orig


def shoot(kind, preview=False):
    spec = SHOTS[kind]
    _force_leds_on()
    import build_f2
    # **别 reload build_f2**：它模块级会 reload f2_east / f2_west，刚换进去的 led_linear 就被冲掉了。
    # 所以换灯在前、取注册表在后，而且直接调房间函数，不走 build_one（那个会顺手渲一张监控图、存 .blend）
    fn = build_f2.ROOMS[spec["room"]]
    fn()
    w, h = (W_OUT // 4, H_OUT // 4) if preview else (W_OUT, H_OUT)
    sc = setup((w, h), samples=(24 if preview else SAMPLES), engine="EEVEE",
               exposure=spec["exposure"])
    camera(loc=spec["loc"], look_at=spec["aim"], focal=spec["focal"])
    bpy.context.view_layer.update()
    tag = "_preview" if preview else ""
    p = render("%s%s/%s" % (OUT, tag, kind))
    print("[promo_office] %s (%s) -> %s" % (kind, spec["room"], p))
    return p


def main(kinds=None, preview=False):
    # 每张之间要重新载入 build_f2：房间函数开头的 reset() 会清场景，但 led_linear 的包装
    # 要在 import build_f2 **之前**就位，所以一张一个 Blender 进程最稳（headless.py 那边按张分开调）
    for k in (kinds or list(SHOTS)):
        shoot(k, preview)


print("[build_promo_office] 已载入。main() / main(['staff'], preview=True)")
