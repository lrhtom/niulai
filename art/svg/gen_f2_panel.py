# -*- coding: utf-8 -*-
"""
gen_f2_panel.py —— 系统维护页那六颗维护按钮 + 门口那颗「下班」按钮

产出到 2d/f2/：
    fixbtn{,_hover,_off}.png   148x111   维护按钮（六颗共用同一套图）
    days_off{,_hover,_off}.png 320x260   门口的下班按钮（底下留给「下班」那块 Label）

## 两套图的**倍率不一样**，别抄错

    fixbtn    挂在平板屏幕里 -> bg(x2) x cam_yunque(x0.74) = **x1.48**
              节点矩形 100x75  ->  贴图 148x111
    days_off  挂在 `bg` 底下（跟平板那两条、开关灯那颗一样）-> 只有 **x2**
              节点矩形 160x130 ->  贴图 320x260

两处都按"贴图 = 屏幕像素"做，上屏才是 1:1 不糊。

## 维护按钮为什么有 _off 这一档

用户令：**灯开着**且鼠标压在按钮上才涨进度。所以"灯灭了"要看得出来 ——
不然玩家会一直悬着、一直不动，读作卡死。`_off` 同时也用在"这一条已经 100%"
上：两种情况都是"现在按它没用"，共用一张图，具体是哪种由旁边那条进度条说清楚
（满了 vs 没满）。

## 六颗长得一模一样

不给它们编号（那是烤字，见项目规则），也不画六个不同图标 —— 每一行左边是
按钮、右边是这条子系统的名字 Label（tr() 填，fix_panel.gd 管），
名字才是区分它们的东西。六颗一样反而读作"同一种操作，做六遍"，正是它的意思。

## days_off 的图标：一扇门 + 往外的箭头

不是时钟也不是打卡机 —— 玩家在这儿做的事是**离开这间屋**，门+箭头是最直白的。

## days_off 也有 _off：六条没修满时**按不了**（用户令 2026-09-01）

这推翻了上一版"没修完也能出门、只是跳失败页"。现在门是锁的，失败页留着
给别的失败路径 / 别的楼层用（它本来就是设计成可复用的，见 code/shift_result.gd）。

跑：python art/svg/gen_f2_panel.py
"""

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_ctl_panel import (BG_OFF, BG_ON, EDGE_OFF, EDGE_ON, INK_OFF, INK_ON,
                           DIM, LED_OFF)

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "f2")
SS = 4


def _plate(d, nw, nh, r, edge, bg, plate, wide=2.5):
    d.rounded_rectangle([3 * SS, 3 * SS, nw - 3 * SS, nh - 3 * SS],
                        radius=r * SS, fill=bg + (plate,),
                        outline=edge + (255,), width=int(wide * SS))


def _tone(state, edge, ink, bg, plate):
    """三档配色。**只调亮度，形状一个不动**（同 gen_f2_arrow / gen_cam_tab）。"""
    if state == "hover":
        return (tuple(min(255, int(c * 1.45)) for c in edge),
                tuple(min(255, int(c * 1.25)) for c in ink),
                tuple(min(255, int(c * 1.35)) for c in bg), 232)
    if state == "off":
        # 不可用整体压暗：TextureButton 不像 Button 会自己给 disabled 上灰，
        # 一点不改的话玩家会一直悬、一直没反应。
        return (tuple(int(c * 0.45) for c in edge), DIM,
                tuple(int(c * 0.8) for c in bg), 150)
    return edge, ink, bg, 200


# ---------------------------------------------------------------- 维护按钮
FB_W, FB_H = 148, 111


def _wrench(d, cx, cy, ink, s):
    """扳手：一个开口的六角头 + 斜握把。纯形状，没有一个字。"""
    ang = math.radians(-38)
    ca, sa = math.cos(ang), math.sin(ang)
    # 握把
    hw = 5 * s
    px, py = -sa * hw, ca * hw
    x0, y0 = cx - ca * 6 * s, cy - sa * 6 * s
    x1, y1 = cx - ca * 26 * s, cy - sa * 26 * s
    d.polygon([(x0 + px, y0 + py), (x1 + px, y1 + py),
               (x1 - px, y1 - py), (x0 - px, y0 - py)], fill=ink + (255,))
    # 头：外六角减去一个缺口和轴孔
    hx, hy = cx + ca * 12 * s, cy + sa * 12 * s
    r = 13 * s
    pts = [(hx + math.cos(math.radians(a) + ang) * r,
            hy + math.sin(math.radians(a) + ang) * r) for a in range(0, 360, 60)]
    d.polygon(pts, fill=ink + (255,))
    d.ellipse([hx - 6 * s, hy - 6 * s, hx + 6 * s, hy + 6 * s],
              fill=(0, 0, 0, 0))
    # 开口：朝外咬一个 V
    ox, oy = hx + ca * 13 * s, hy + sa * 13 * s
    d.polygon([(ox + ca * 6 * s, oy + sa * 6 * s),
               (ox - sa * 7 * s, oy + ca * 7 * s),
               (ox + sa * 7 * s, oy - ca * 7 * s)], fill=(0, 0, 0, 0))


def fixbtn(state):
    nw, nh = FB_W * SS, FB_H * SS
    img = Image.new("RGBA", (nw, nh), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    edge, ink, bg, plate = _tone(state, EDGE_OFF, INK_OFF, BG_OFF, 200)
    _plate(d, nw, nh, 10, edge, bg, plate)
    d.rounded_rectangle([6 * SS, 9 * SS, 10 * SS, (FB_H - 9) * SS],
                        radius=2 * SS, fill=edge + (255,))
    _wrench(d, nw / 2.0 + 3 * SS, nh / 2.0, ink, SS)
    img = img.resize((FB_W, FB_H), Image.LANCZOS)
    blur = {"hover": 4.5, "normal": 3.0, "off": 1.8}[state]
    return Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(blur)), img)


# ---------------------------------------------------------------- 下班按钮
DO_W, DO_H = 320, 260   # 节点矩形 160x130（days_off 挂在 bg 底下，只有 x2）

## 底下这一条**故意留空**：那儿是「下班」两个字的位置（用户令 2026-09-01）。
## 字不烤进贴图（memory/ui-text-label-i18n），由 fix_room.tscn 里那块 Label 填。
TEXT_BAND = 80


def days_off(state):
    """state: "normal" / "hover" / "off"（六条还没修满，按不了）"""
    nw, nh = DO_W * SS, DO_H * SS
    img = Image.new("RGBA", (nw, nh), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # **用橙不用青**：门口这颗是"结束这一班"，是整间屋唯一一个**不可撤销**的
    # 操作（点了就淡黑、就结算）。橙 = 激活/要紧，跟门控面板同一个语言。
    #
    # 不可用那一档退回**青灰**：橙的意思是"能按而且要紧"，按不了的时候
    # 还穿着那身色就是在骗人。
    if state == "off":
        edge, ink, bg, plate = _tone("off", EDGE_OFF, INK_OFF, BG_OFF, 200)
    else:
        edge, ink, bg, plate = _tone(state, EDGE_ON, INK_ON, BG_ON, 205)
    _plate(d, nw, nh, 16, edge, bg, plate, wide=3.0)

    s = SS
    # 图标整体往上让：中心落在"不含字条"那一段的正中
    cy = (nh - TEXT_BAND * SS) / 2.0
    dx = nw / 2.0 - 38 * s
    dw, dh = 30 * s, 50 * s
    d.rounded_rectangle([dx - dw, cy - dh, dx + dw, cy + dh], radius=3 * s,
                        outline=ink + (255,), width=int(4 * s))
    d.line([(dx + dw - 12 * s, cy - dh + 8 * s),
            (dx + dw - 12 * s, cy + dh - 8 * s)], fill=ink + (170,),
           width=int(3 * s))
    d.ellipse([dx + dw - 22 * s, cy - 3 * s, dx + dw - 16 * s, cy + 3 * s],
              fill=ink + (255,))
    ax = nw / 2.0 + 16 * s
    d.line([(ax, cy), (ax + 48 * s, cy)], fill=ink + (255,), width=int(7 * s))
    d.polygon([(ax + 48 * s, cy - 15 * s), (ax + 74 * s, cy),
               (ax + 48 * s, cy + 15 * s)], fill=ink + (255,))
    # 图标和字之间一道细线，把两段分开
    yb = nh - TEXT_BAND * SS
    d.line([(26 * s, yb), (nw - 26 * s, yb)],
           fill=(DIM if state == "off" else edge) + (255,), width=int(2 * s))

    img = img.resize((DO_W, DO_H), Image.LANCZOS)
    blur = {"hover": 6.0, "normal": 4.0, "off": 2.2}[state]
    return Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(blur)), img)


def main():
    os.makedirs(OUT, exist_ok=True)
    for state, suf in (("normal", ""), ("hover", "_hover"), ("off", "_off")):
        f = os.path.join(OUT, "fixbtn%s.png" % suf)
        fixbtn(state).save(f)
        print("  %-20s %dx%d  %.1f KB" % (os.path.basename(f), FB_W, FB_H,
                                          os.path.getsize(f) / 1024.0))
    for state, suf in (("normal", ""), ("hover", "_hover"), ("off", "_off")):
        f = os.path.join(OUT, "days_off%s.png" % suf)
        days_off(state).save(f)
        print("  %-20s %dx%d  %.1f KB" % (os.path.basename(f), DO_W, DO_H,
                                          os.path.getsize(f) / 1024.0))
    print("")
    print("  矩形：fixbtn 100x75（page_fix 局部）  days_off 160x130（bg 局部）")
    print("  days_off 底下 %d px（贴图坐标）留给「下班」那块 Label" % TEXT_BAND)


if __name__ == "__main__":
    main()
