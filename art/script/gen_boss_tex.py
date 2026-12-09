# -*- coding: utf-8 -*-
"""
gen_boss_tex.py —— 老板结局那两张**贴图**（Blender 渲之前先跑）

    python art/script/gen_boss_tex.py

    -> art/render/boss_end/tex/tape.png          警戒带：黄底黑字，横着能无缝平铺
    -> art/render/boss_end/tex/police_decal.png  警车车门上那几个字（透明底白字）

用户令 2026-09-10：「警车停在楼下 并且添加警戒条 + 在黑暗中随机踱步的警察」。

## 字为什么是点阵的

项目里能随包走的字体只有 fusion-pixel（OFL，`art/lib/font/`）。门头招牌
（`gen_gate_sign.py`）也是拿它先按原生 12px 画、再整数倍 NEAREST 放大 ——
警车和警戒带跟招牌站在同一张图里，同一套字才不打架。
系统里的微软雅黑那类字体**许可不让随游戏分发**，哪怕只是烤进贴图也别碰。

## 字是烤进贴图的，这不违反 Label 那条规矩

memory/ui-text-label-i18n 管的是**界面文字**。警车车门、警戒带是世界里的
实物，而且它们在现实里本来就印着中英两种（「警察 POLICE」「警戒线 POLICE LINE」），
两种语言下看到的是同一个真实存在的东西。
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(PROJ, "art", "render", "boss_end", "tex")
FONT = os.path.join(PROJ, "art", "lib", "font",
                    "fusion-pixel-font-12px-monospaced-v2026.08.11",
                    "fusion-pixel-12px-monospaced-zh_hans.ttf")
NATIVE = 12

## 警戒带的黄。**不是纯黄**：(255,220,0) 在 AgX 下被压成一块发白的柠檬色，
## 真的警戒带是偏橙的铬黄，夜里被警灯一扫才读得出是那种塑料。
C_TAPE = (238, 184, 8)
C_INK = (16, 16, 18)
C_WHITE = (240, 244, 248)


def _dot_text(text, dots, color):
    """先按原生 12px 画，再整数倍 NEAREST 放大（同 gen_gate_sign._dot_text）。"""
    f = ImageFont.truetype(FONT, NATIVE)
    probe = Image.new("RGBA", (8, 8))
    box = ImageDraw.Draw(probe).textbbox((0, 0), text, font=f)
    w = max(1, box[2] - box[0]) + 2
    h = max(1, box[3] - box[1]) + 2
    small = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(small).text((1 - box[0], 1 - box[1]), text, font=f,
                               fill=color + (255,))
    return small.resize((w * dots, h * dots), Image.NEAREST)


def tape():
    """一个平铺单元：「警戒线 POLICE LINE 请勿跨越」+ 上下两道黑边。

    **宽高比决定了在带子上一个单元多长**：Blender 那边按
    `单元长 = 带宽 x 宽/高` 铺 UV（`build_boss_end.TAPE_W`）。
    图高 40：7.5 厘米的带子在成图上只有六七个像素，字是认不出来的 ——
    要的是**一段一段的黑块**把黄线切开，那才读作"印了字的带子"而不是一根黄绳。
    """
    txt = _dot_text("警戒线  POLICE LINE  请勿跨越", 2, C_INK)
    gap = 36
    w = txt.width + gap
    h = 40
    img = Image.new("RGBA", (w, h), C_TAPE + (255,))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w - 1, 2], fill=C_INK + (255,))
    d.rectangle([0, h - 3, w - 1, h - 1], fill=C_INK + (255,))
    img.alpha_composite(txt, (gap // 2, (h - txt.height) // 2))
    p = os.path.join(OUT, "tape.png")
    img.convert("RGB").save(p)
    print("[boss_tex] %s  %dx%d" % (p, w, h))
    return p


def decal():
    """车门上的字：上「警察」大、下「POLICE」小，透明底白字。

    贴在车门那块蓝色腰线上面（`build_boss_end.police_car`）。
    """
    big = _dot_text("警察", 12, C_WHITE)
    small = _dot_text("POLICE", 6, C_WHITE)
    w = max(big.width, small.width) + 16
    h = big.height + small.height + 10
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    img.alpha_composite(big, ((w - big.width) // 2, 0))
    img.alpha_composite(small, ((w - small.width) // 2, big.height + 6))
    p = os.path.join(OUT, "police_decal.png")
    img.save(p)
    print("[boss_tex] %s  %dx%d" % (p, w, h))
    return p


def main():
    if not os.path.exists(FONT):
        print("[boss_tex] 缺字体 %s" % FONT)
        return 1
    os.makedirs(OUT, exist_ok=True)
    tape()
    decal()
    return 0


if __name__ == "__main__":
    sys.exit(main())
