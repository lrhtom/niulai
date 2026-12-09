# -*- coding: utf-8 -*-
"""
gen_cam_tab.py —— 维修室那台云雀监控的两条悬停竖条

产出到 2d/f2/：
    cam_open.png   cam_open_hover.png    48x320   ">" 把平板拉进来
    cam_close.png  cam_close_hover.png   48x320   "<" 把平板推出去

对应 floor_scene/fix_room.tscn 的 `bg/cam_open_button` 和 `bg/cam_close_button`，
逻辑在 code/floor2/cam_yunque.gd。

## 为什么是**竖**条

值班室那三条（gen_tabbar.py）是横条，因为那台平板从**下面**翻上来。
这一台从**左边**横着滑进来（cam_yunque.gd 的状态机），运动方向是水平的，
所以判定区得是竖的、箭头得是横躺的 —— 条子的长边永远垂直于运动方向，
不然"把鼠标往这边挪"这个提示就跟实际发生的事对不上。

## 尺寸按什么定

挂在 `bg`（scale=2）底下，所以贴图按 **bg 的 1x 像素**做，屏幕上是两倍
（同 gen_f2_arrow.py）。48x320 -> 屏幕 96x640。

对照值班室那三条：1024x98 屏幕像素 = 屏宽 40% x 屏高 6%。
这条 96x640 = 屏宽 3.75% x 屏高 40%，把那个比例转九十度，手感一致。

**不要照抄横条的 98 去当宽度**：那是屏幕像素，在 bg 里要除以 2。
写 98 的话屏幕上会是 196 px 宽的一根柱子，把左边那道走廊整个糊住。

## 它是屋里的热点，不是贴屏幕边的 UI

cam_yunque.gd 说得很明白：这两颗按钮挂在 `bg` 底下 = 钉在**屋子**里，
只有相机推到最左才进得了画面（"得走到那面墙跟前才够得着这台平板"）。
所以四个角都是圆的、底板半透明 —— 它是**浮在房间画面上的一块牌子**，
不是靠着屏幕边、只圆两个角的那种条（横条那三条才是后者）。
半透明也是必须的：实心的会把左边那道走廊挖掉一块，而那儿本来就黑，
挖掉之后玩家读不出墙的边界在哪。

## 不烤字

按项目那条「界面文字一律 Label + tr()，绝不烤进贴图」——
本层的 gen_f2_arrow.py 已经是这么做的（它连房间编号都留给 Label）。
横条那三条（gen_tabbar.py）里还烤着 RAISE MONITOR 那些字，那是更早的资产，
别拿它当范本。要文字就在 fix_room.tscn 里往按钮上挂个 Label。

配色跟值班室那套青蓝同源（gen_tabbar / gen_ctl_panel），
见 memory/art-style-night-campus.md。

跑：python art/svg/gen_cam_tab.py
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_tabbar import EDGE, INK, BG_TOP

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "f2")

W, H = 48, 320          # bg 的 1x 像素；屏幕上 96x640
SS = 4                  # 超采样
R = 10                  # 圆角
PAD = 3                 # 底板离贴图边的留白，给辉光留地方


def _chevron(d, cx, cy, w, h, t, col, right):
    """横躺的人字箭头。right=True 尖朝右。"""
    sx = 1 if right else -1
    d.line([(cx - sx * w, cy - h), (cx + sx * w, cy), (cx - sx * w, cy + h)],
           fill=col, width=int(t), joint="curve")


def _tablet(d, cx, cy, col, a):
    """中间那个平板小图标 —— 一眼看出这条子是管"那台平板"的。

    **必须有它**：光有箭头的话，这条子跟走廊里的"往那边走"箭头
    （gen_f2_arrow）长得一样，玩家会以为是移动热点。
    """
    w, h = 11 * SS, 8 * SS
    d.rounded_rectangle([cx - w, cy - h, cx + w, cy + h], radius=2 * SS,
                        outline=col + (a,), width=2 * SS)
    d.rounded_rectangle([cx - w + 3 * SS, cy - h + 3 * SS,
                         cx + w - 3 * SS, cy + h - 3 * SS],
                        radius=1 * SS, fill=col + (int(a * 0.42),))


def bar(right, hover):
    """right=True 是开条（把平板拉进来），False 是关条（推出去）。"""
    nw, nh = W * SS, H * SS
    img = Image.new("RGBA", (nw, nh), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # 悬停档**只调这三个数，形状一个不动** —— 形状一变，鼠标扫过去牌子会
    # "跳"一下，读作画面出错而不是可以点。（照抄 gen_f2_arrow 的那条。）
    edge = tuple(min(255, int(c * 1.75)) for c in EDGE) if hover else EDGE
    ink = tuple(min(255, int(c * 1.35)) for c in INK) if hover else INK
    plate = 195 if hover else 140

    p = PAD * SS
    d.rounded_rectangle([p, p, nw - p, nh - p], radius=R * SS,
                        fill=BG_TOP + (plate,), outline=edge + (255,),
                        width=2 * SS)

    cx, cy = nw / 2.0, nh / 2.0
    _tablet(d, cx, cy, ink, 255)

    # 一对大箭头贴着图标上下，再往两头排小箭头、一路淡出 ——
    # 跟横条那套"自动扶梯指示带"是同一个读法，只是转了九十度。
    for dy in (-1, 1):
        _chevron(d, cx, cy + dy * 44 * SS, 8 * SS, 11 * SS, 4 * SS,
                 ink + (255,), right)
        for k in range(4):
            y = cy + dy * (74 + k * 25) * SS
            a = int(200 * (1.0 - k / 4.6))
            _chevron(d, cx, y, 6 * SS, 8 * SS, 3 * SS, ink + (a,), right)

    img = img.resize((W, H), Image.LANCZOS)
    # 外面透一点辉光：压在深色房间图上，纯线稿的边会被背景吃掉
    return Image.alpha_composite(
        img.filter(ImageFilter.GaussianBlur(4.0 if hover else 2.5)), img)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, right in (("cam_open", True), ("cam_close", False)):
        for hover in (False, True):
            f = os.path.join(OUT, "%s%s.png" % (name, "_hover" if hover else ""))
            bar(right, hover).save(f)
            print("  %-22s %dx%d  %.1f KB（屏幕上 %dx%d）"
                  % (os.path.basename(f), W, H,
                     os.path.getsize(f) / 1024.0, W * 2, H * 2))
    print("\n  fix_room.tscn 里那两颗 Button 的矩形照这个填（bg 局部坐标）：")
    print("    offset_left = -1014   offset_right = %d" % (-1014 + W))
    print("    offset_top  = %-6d  offset_bottom = %d" % (-H / 2, H / 2))
    print("  （现在是 8x8 的占位；节点矩形必须跟贴图一样大 —— 悬停判定用的是"
          "节点矩形，不是贴图）")


if __name__ == "__main__":
    main()
