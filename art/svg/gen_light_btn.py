# -*- coding: utf-8 -*-
"""
gen_light_btn.py —— 维修室那颗开关灯按钮

产出到 2d/f2/：
    light_on.png    light_on_hover.png    96x64   灯**正开着**（点一下关）
    light_off.png   light_off_hover.png   96x64   灯**正关着**（点一下开）

对应 floor_scene/fix_room.tscn 的 `bg/light_button`，逻辑在
code/floor2/fix_room_light.gd（它每次 `_apply()` 顺手把这两张换掉）。

## 为什么是四张不是两张

平板那两条（gen_cam_tab）和门口那个箭头（gen_f2_arrow）只有 常态/悬停 两档，
因为它们**没有状态** —— 按下去做的事永远一样。这颗不一样，它是个**开关**：
同一个位置，灯开着和灯关着要长得不一样，不然玩家点完看不出自己点成了什么
（尤其这屋关灯之后几乎全黑，画面本身也在变，更需要按钮自己把话说清楚）。
所以是 2 个状态 x 2 个悬停档 = 4 张。

## 显示的是「现在是什么状态」，不是「点下去会怎样」

灯泡亮着 = 灯现在开着。这是实体开关的读法，也是这游戏里门控面板
（gen_ctl_panel）的读法：那儿的状态灯亮着就是门现在关着，不是"点了会关"。
两种读法必须全作统一，混着来是最难查的一类 bug —— 它不会崩，只会让人点错。

## 配色：灯亮=橙、灯灭=青，跟门控面板的「橙=激活」**故意不一样**

门控面板那套是 橙 = 激活 = 你主动做了什么（门关上了）。按那套推，这儿主动
做的事是**关灯**，橙就该给"灯灭"。但一个**画着不亮的灯泡的橙色按钮**是自相
矛盾的 —— 图标说"暗"，颜色说"亮"。

图标的字面意思压过抽象语义：**发光的灯泡是最好认的图标，没有之一**。
所以这儿走字面：亮=橙(INK_ON)，灭=青(INK_OFF)。
留这段话是免得以后有人照门控面板"改统一"，那会把它改坏。

## 尺寸按什么定

挂在 `bg`（scale=2）底下，所以按 **bg 的 1x 像素**做，屏幕上是两倍
（同 gen_f2_arrow / gen_cam_tab）。96x64 -> 屏幕 192x128。

上限是那台工作站的屏幕：它在贴图上是 240x120 bg 像素，按钮得**整个落在
屏幕里面**，压到边框上就成了"贴歪的贴纸"。96x64 居中放进去四边都还有余量。

## 不烤字

按项目那条「界面文字一律 Label + tr()，绝不烤进贴图」。
场景里原来那颗 Button 写着 `text = "open"` —— 那是个**没进 i18n 的硬编码
英文**，而且语义还是反的（灯开着的时候显示 "open"）。换成图标之后这行字
连同它的毛病一起没了。真要文字就往按钮上挂个 Label + tr()，
key 加进 i18n/ui.csv。

跑：python art/svg/gen_light_btn.py
"""

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
# 直接吃门控面板那套两态配色 —— 全作的"两态控件"就该是同一副颜色
from gen_ctl_panel import (BG_ON, BG_OFF, EDGE_ON, EDGE_OFF, INK_ON, INK_OFF,
                           DIM, LED_OFF)

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "f2")

W, H = 96, 64           # bg 的 1x 像素；屏幕上 192x128
SS = 4                  # 超采样
R = 9                   # 圆角
PLATE_A = 185           # 底板不透明度（悬停时更高，见 bar()）

BULB = (42, 31)         # 灯泡图标中心（1x 坐标）
GLASS_R = 12
LED = (79, 32)          # 右边那颗状态灯
LED_R = 6


def _bulb(d, on, edge, ink):
    """灯泡。亮=玻璃泡填满 + 灯丝 + 五道光芒；灭=空泡 + 暗灯丝，没有光芒。

    **两态的差别必须是"有没有像素"，不能只是颜色深浅** —— 关灯之后整屋
    几乎全黑，屏幕整体亮度本来就在变，光靠颜色深浅玩家分不出是按钮变了
    还是屋子变了。加/减一整圈光芒是"形状变了"，一眼看得出。
    """
    bx, by = BULB[0] * SS, BULB[1] * SS
    r = GLASS_R * SS

    # 光芒先画，让玻璃泡压在上面
    if on:
        for a in (-90, -140, -40, 178, 2):
            rad = math.radians(a)
            c, s = math.cos(rad), math.sin(rad)
            d.line([(bx + c * (r + 4 * SS), by + s * (r + 4 * SS)),
                    (bx + c * (r + 9 * SS), by + s * (r + 9 * SS))],
                   fill=ink + (230,), width=2 * SS)

    # 灯头（螺纹底座）。画在玻璃泡下面、被它压住一截，看着才是一体的
    d.rounded_rectangle([bx - 7 * SS, by + 6 * SS, bx + 7 * SS, by + 17 * SS],
                        radius=2 * SS, fill=BG_OFF + (255,),
                        outline=edge + (255,), width=int(1.5 * SS))
    for k in range(2):
        yy = by + (9 + k * 4) * SS
        d.line([(bx - 5 * SS, yy), (bx + 5 * SS, yy)], fill=edge + (255,),
               width=SS)

    # 玻璃泡
    d.ellipse([bx - r, by - r, bx + r, by + r],
              fill=(ink + (70,)) if on else (LED_OFF + (200,)),
              outline=edge + (255,), width=int(1.5 * SS))

    # 灯丝：一段"M"。亮的时候是 ink，灭的时候是 DIM（还看得见，但不发光）
    fc = ink + (255,) if on else DIM + (255,)
    d.line([(bx - 5 * SS, by + 4 * SS), (bx - 2.5 * SS, by - 4 * SS),
            (bx, by + 2 * SS), (bx + 2.5 * SS, by - 4 * SS),
            (bx + 5 * SS, by + 4 * SS)],
           fill=fc, width=int(1.5 * SS), joint="curve")


def bar(on, hover):
    """on=True 是「灯正开着」那张。"""
    nw, nh = W * SS, H * SS
    img = Image.new("RGBA", (nw, nh), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    edge = EDGE_ON if on else EDGE_OFF
    ink = INK_ON if on else INK_OFF
    bg = BG_ON if on else BG_OFF
    plate = PLATE_A
    if hover:
        # **只调亮度，形状一个不动** —— 形状一变，鼠标扫过去牌子会"跳"一下，
        # 读作画面出错而不是可以点。（同 gen_f2_arrow / gen_cam_tab。）
        edge = tuple(min(255, int(c * 1.45)) for c in edge)
        ink = tuple(min(255, int(c * 1.25)) for c in ink)
        bg = tuple(min(255, int(c * 1.35)) for c in bg)
        plate = 225

    d.rounded_rectangle([2 * SS, 2 * SS, nw - 2 * SS, nh - 2 * SS],
                        radius=R * SS, fill=bg + (plate,),
                        outline=edge + (255,), width=2 * SS)
    # 左边那道色带：照抄门控面板，隔着老远也能靠一条颜色读出状态
    d.rounded_rectangle([5 * SS, 7 * SS, 10 * SS, (H - 7) * SS], radius=2 * SS,
                        fill=edge + (255,))

    _bulb(d, on, edge, ink)

    # 右边的状态灯。灯泡认不出来的时候（缩得很小、或者玩家没细看），
    # 这颗纯色圆点是第二道保险
    lx, ly, lr = LED[0] * SS, LED[1] * SS, LED_R * SS
    d.ellipse([lx - lr, ly - lr, lx + lr, ly + lr],
              fill=(ink if on else LED_OFF) + (255,), outline=edge + (255,),
              width=SS)
    if on:
        d.ellipse([lx - lr - 4 * SS, ly - lr - 4 * SS,
                   lx + lr + 4 * SS, ly + lr + 4 * SS],
                  outline=(edge[0] // 2, edge[1] // 2, edge[2] // 2), width=SS)

    img = img.resize((W, H), Image.LANCZOS)
    # 外面透一点辉光。**灭的那两张更需要它**：灯一关，背景换成
    # fix_room_dark（几乎全黑），纯线稿的边会被背景吃掉，
    # 而这颗按钮恰恰是把灯开回来的唯一入口。
    blur = (3.5 if hover else 2.5) if on else (5.0 if hover else 4.0)
    return Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(blur)),
                                 img)


def main():
    os.makedirs(OUT, exist_ok=True)
    for on in (True, False):
        for hover in (False, True):
            f = os.path.join(OUT, "light_%s%s.png"
                             % ("on" if on else "off",
                                "_hover" if hover else ""))
            bar(on, hover).save(f)
            print("  %-22s %dx%d  %.1f KB（屏幕上 %dx%d）"
                  % (os.path.basename(f), W, H,
                     os.path.getsize(f) / 1024.0, W * 2, H * 2))
    print("\n  fix_room.tscn 里 light_button 的矩形（bg 局部坐标，保持用户摆的中心）：")
    print("    offset_left = %-8.1f offset_right  = %.1f" % (689.5, 689.5 + W))
    print("    offset_top  = %-8.1f offset_bottom = %.1f" % (-7.5, -7.5 + H))


if __name__ == "__main__":
    main()
