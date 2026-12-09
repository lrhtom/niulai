# -*- coding: utf-8 -*-
"""gen_virus.py —— 机器人视角里那两帧「病毒」图标

    python art/svg/gen_virus.py

    2d/f3/virus_a.svg / .png   256x256
    2d/f3/virus_b.svg / .png   256x256

用户令 2026-09-03：「狼视角里面会随机出现病毒图表（2 张 svg 并且每秒切换）
需要鼠标点击杀毒」。

## 为什么是两帧硬切、不是补间动画

一秒一换、两帧硬切 —— 这是**故障感**的来源。补间会变成"平滑地呼吸"，
读起来像个友好的加载动画；硬切才像信号里蹦出来的东西。
两帧之间差得越明显越好，所以不是同一张图缩放：

    A  八根短刺，核大，方眼睛瞪着     -> "它在这儿"
    B  刺转 22.5 度并且更长，核缩小，
       眼睛眯成缝，外圈碎成四段弧     -> "它在动"

刺的角度错开半格是关键：两帧叠在同一个位置时，边缘会**来回跳**而不是
原地涨缩，余光里就能察觉到画面某处有东西在闪。

## 为什么是红的

整个工程里红 = 狼 / 禁行（见 art/svg/gen_f3_bits.py 的 RED）。机器人视角
自己是青绿的，红色病毒压在青绿上是补色对撞，一眼跳出来 ——
玩家要在**滑动的大画面**里找它们，找不到就等于没有这个玩法。
"""

import io
import os

import resvg_py
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(PROJ, "2d", "f3")

PX = 256
C = PX / 2.0

RED = "#e0403c"          # 主体，跟 gen_f3_bits 的 RED (216,62,58) 同一档
RED_DK = "#5c1310"       # 核心底色
RED_HI = "#ffb3ad"       # 高光 / 眼睛
GLOW = "#ff5a54"


def _spikes(n, phase, r0, r1, half, knob):
    """n 根锥形刺，从半径 r0 长到 r1；phase 是起始角（度）。"""
    import math
    out = []
    for i in range(n):
        a = math.radians(phase + i * 360.0 / n)
        da = math.radians(half)
        ax, ay = C + r0 * math.cos(a - da), C + r0 * math.sin(a - da)
        bx, by = C + r0 * math.cos(a + da), C + r0 * math.sin(a + da)
        tx, ty = C + r1 * math.cos(a), C + r1 * math.sin(a)
        out.append('<path d="M%.1f %.1f L%.1f %.1f L%.1f %.1f Z" fill="%s"/>'
                   % (ax, ay, tx, ty, bx, by, RED))
        out.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s"/>'
                   % (tx, ty, knob, GLOW))
    return "".join(out)


def _head():
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
        'viewBox="0 0 %d %d">' % (PX, PX, PX, PX)
        + '<defs><radialGradient id="g" cx="50%%" cy="50%%" r="50%%">'
        + '<stop offset="0" stop-color="%s" stop-opacity="0.55"/>' % GLOW
        + '<stop offset="0.55" stop-color="%s" stop-opacity="0.18"/>' % GLOW
        + '<stop offset="1" stop-color="%s" stop-opacity="0"/>' % GLOW
        + '</radialGradient></defs>'
        + '<circle cx="%.1f" cy="%.1f" r="%.1f" fill="url(#g)"/>' % (C, C, C)
    )


def frame_a():
    b = [_head()]
    b.append(_spikes(8, 0.0, 46.0, 96.0, 11.0, 7.0))
    b.append('<circle cx="%.1f" cy="%.1f" r="54" fill="%s" stroke="%s" '
             'stroke-width="6"/>' % (C, C, RED_DK, RED))
    # 方眼睛瞪着 + 三颗牙 —— 小尺寸下唯一还读得出"有敌意"的组合
    b.append('<rect x="%.1f" y="%.1f" width="20" height="20" fill="%s"/>'
             % (C - 30, C - 22, RED_HI))
    b.append('<rect x="%.1f" y="%.1f" width="20" height="20" fill="%s"/>'
             % (C + 10, C - 22, RED_HI))
    for k in range(3):
        b.append('<rect x="%.1f" y="%.1f" width="10" height="16" fill="%s"/>'
                 % (C - 23 + k * 18, C + 12, RED_HI))
    b.append("</svg>")
    return "".join(b)


def frame_b():
    b = [_head()]
    b.append(_spikes(8, 22.5, 42.0, 106.0, 8.0, 5.0))
    # 外圈碎成四段弧：**只有 B 帧有**，切换时整圈会闪一下
    import math
    for i in range(4):
        a0 = math.radians(22.5 + i * 90.0)
        a1 = math.radians(22.5 + i * 90.0 + 52.0)
        r = 76.0
        b.append('<path d="M%.1f %.1f A%.1f %.1f 0 0 1 %.1f %.1f" '
                 'fill="none" stroke="%s" stroke-width="5" opacity="0.85"/>'
                 % (C + r * math.cos(a0), C + r * math.sin(a0), r, r,
                    C + r * math.cos(a1), C + r * math.sin(a1), GLOW))
    b.append('<circle cx="%.1f" cy="%.1f" r="48" fill="%s" stroke="%s" '
             'stroke-width="6"/>' % (C, C, RED_DK, RED))
    # 眼睛眯成缝、牙合上 —— 跟 A 帧是同一张脸的两个瞬间
    b.append('<rect x="%.1f" y="%.1f" width="24" height="8" fill="%s"/>'
             % (C - 32, C - 16, RED_HI))
    b.append('<rect x="%.1f" y="%.1f" width="24" height="8" fill="%s"/>'
             % (C + 8, C - 16, RED_HI))
    b.append('<rect x="%.1f" y="%.1f" width="44" height="9" fill="%s"/>'
             % (C - 22, C + 14, RED_HI))
    b.append("</svg>")
    return "".join(b)


def main():
    os.makedirs(OUT, exist_ok=True)
    for nm, svg in (("virus_a", frame_a()), ("virus_b", frame_b())):
        base = os.path.join(OUT, nm)
        with io.open(base + ".svg", "w", encoding="utf-8", newline="\n") as f:
            f.write(svg)
        raw = resvg_py.svg_to_bytes(svg_string=svg, width=PX, height=PX)
        if isinstance(raw, list):
            raw = bytes(raw)
        img = Image.open(io.BytesIO(raw)).convert("RGBA")
        if img.size != (PX, PX):
            img = img.resize((PX, PX), Image.LANCZOS)
        bb = img.split()[3].getbbox()
        if bb is None:
            raise SystemExit("%s 渲出来是全透明的" % nm)
        img.save(base + ".png")
        print("  %-12s %dx%d  不透明区 %s  %.1f KB"
              % (nm + ".png", PX, PX, bb,
                 os.path.getsize(base + ".png") / 1024.0))


if __name__ == "__main__":
    main()
