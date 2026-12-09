"""
gen_tabbar.py —— 屏幕底部那几条悬停横条

产出到 2d/ui/button/：
    tab_raise_normal.png  tab_raise_hover.png   1024x98   ^ RAISE MONITOR
    tab_lower_normal.png  tab_lower_hover.png   2048x98   v LOWER MONITOR
    tab_turn_normal.png   tab_turn_hover.png     640x98   180 度回转箭头 TURN AROUND

高度统一 98，1:1 像素（挂在 Camera2D 下、无缩放，所以 1 局部单位 = 1 屏幕像素）。
条子贴着屏幕底边，所以只有上面两个角是圆的，下面是平的。

## 三条为什么不一样长

    tab_raise  1024   平板收着的时候露出来。占屏幕底边**左半段**。
    tab_turn   1024   回头看后面那半间屋子。占**右半段**，跟上翻条一样长。
    tab_lower  2048   平板举起来的时候露出来。**故意留满宽**：这时候整个下半屏
                      都被平板占着，玩家只想赶紧放下来，判定区越大越好，
                      而且这时候也不该能转身，没人跟它抢这条边。

原来上翻条一个人吃满 2048。现在那条底边一分为二：左边举平板、右边转身，
中间留一道缝。留缝不是为了好看 —— 两条都是**悬停**触发的，贴在一起的话
鼠标沿着底边滑过去会顺手把另一个也蹭着。

raise / lower 两条是**悬停**触发，所以视觉上要一眼看出"把鼠标移过来"：
中间是标签 + 一对大箭头，两侧一路排小箭头往外淡出，像自动扶梯的指示带。

turn 那条 2026-08-28 改成了**点击**触发（见 code/player.gd）。箭头带保留 ——
它指的是"要动作的地方在中间"，点击照样成立，而且三条底边横条长得同一个样式
才不会显得是两套东西；真正的区别写在角标那行小字上，见 HINT。

配色跟 gen_ctl_panel.py 同源（深板岩 + 青蓝），见
memory/art-style-night-campus.md。

跑：python art/svg/gen_tabbar.py
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import text, tw          # 复用那套 5x7 点阵字

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "ui", "button")
H = 98
SS = 4
R = 12                                # 上面两个角的圆角

## 每条自己的宽度。改这里就够了 —— 底板、箭头、文字全按传进来的宽度算，
## 没有别处再写死 2048。改完记得同步 main.tscn 里那几个 offset_left/right
## （节点矩形跟贴图不一致的话，TextureButton 会把图拉伸，而且悬停判定
##  用的是节点矩形不是贴图）。
WIDTH = {"raise": 1024, "lower": 2048, "turn": 1024}

BG_TOP = (17, 22, 26)
BG_BOT = (8, 10, 13)
EDGE = (44, 96, 104)                  # 青蓝，跟门灯面板同色
INK = (126, 196, 200)
DIM = (40, 58, 64)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def chevron(d, cx, cy, w, h, t, col, up):
    """人字箭头。up=True 尖朝上。"""
    sy = -1 if up else 1
    d.line([((cx - w) * SS, (cy - sy * h) * SS),
            (cx * SS, (cy + sy * h) * SS),
            ((cx + w) * SS, (cy - sy * h) * SS)],
           fill=col, width=int(t * SS), joint="curve")


def chevron_h(d, cx, cy, w, h, t, col, right):
    """横躺的人字箭头。转身条两侧用它指向中间 —— 上下没有方向可指，
    但"往中间来"这个意思还得有。"""
    sx = 1 if right else -1
    d.line([((cx - sx * w) * SS, (cy - h) * SS),
            ((cx + sx * w) * SS, cy * SS),
            ((cx - sx * w) * SS, (cy + h) * SS)],
           fill=col, width=int(t * SS), joint="curve")


def uturn(d, cx, cy, r, t, col):
    """180 度回转箭头：上半圆 + 两端各一个朝下的箭头。

    上下箭头（raise/lower）指的是平板往哪走；这一条指的是**你自己**转过身去，
    所以不能再用人字箭头，不然三条底边横条长得一模一样，玩家分不出来。
    """
    d.arc([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
          180, 360, fill=col, width=int(t * SS))
    a = t * 1.7
    for sx in (-1, 1):
        x = cx + sx * r
        d.polygon([((x - a) * SS, cy * SS), ((x + a) * SS, cy * SS),
                   (x * SS, (cy + a * 1.9) * SS)], fill=col)


## 中间那行大字。
##
## 2026-08-28：转身条的大字从 "TURN AROUND" 改成 "CLICK TO TURN AROUND" ——
## 三条横条里只有它是点击触发的，把"点"这个字直接写进主标题，玩家扫一眼就分得开，
## 不用去读角落里那行 1px 的小字。
## 副作用：大字从 11 个字符变成 20 个（px=4 时 260 -> 476 宽），两侧的小箭头带
## 一个都排不下了（band 起点 376 > 终点 373）。这是可以接受的 —— 那条带子的意思是
## "把鼠标移过来"，对点击本来就没那么必要。别为了把箭头塞回去缩字号，
## 这一条的可读性优先。
LABEL = {"raise": "RAISE MONITOR", "lower": "LOWER MONITOR",
         "turn": "CLICK TO TURN AROUND"}
CORNER = {"raise": "RAISING", "lower": "LOWERING", "turn": "TURNING"}

## 角标上那行小字 —— 告诉玩家这一条怎么触发。
##
## 2026-08-28：转身条改成**点击**触发（见 code/player.gd），平板那两条仍然是
## 悬停，所以这行字必须分开写，不能再全局写死一个 "HOVER TO ACTIVATE"。
## 两句都是 17 个字符，而字体是等宽的（gen_map.tw = len(s) * (5+gap) * px - gap*px），
## 所以版面预算一个字都不用改，三条底边横条的小箭头数量也不会跟着变。
HINT = {"raise": "HOVER TO ACTIVATE", "lower": "HOVER TO ACTIVATE",
        "turn": "CLICK TO ACTIVATE"}


def bar(kind, hover):
    W = WIDTH[kind]
    ink = tuple(min(255, int(c * 1.30)) for c in INK) if hover else INK
    edge = tuple(min(255, int(c * 1.70)) for c in EDGE) if hover else EDGE
    top = tuple(min(255, int(c * 1.55)) for c in BG_TOP) if hover else BG_TOP

    # ---- 底板：上圆角 + 竖向渐变
    big = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([0, 0, W * SS - 1, (H + R) * SS], radius=R * SS,
                        fill=top + (255,))
    grad = Image.new("RGBA", (1, H), (0, 0, 0, 0))
    for y in range(H):
        grad.putpixel((0, y), lerp(top, BG_BOT, y / float(H - 1)) + (255,))
    grad = grad.resize((W * SS, H * SS), Image.BILINEAR)
    mask = Image.new("L", (W * SS, H * SS), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, W * SS - 1, (H + R) * SS], radius=R * SS, fill=255)
    big = Image.composite(grad, Image.new("RGBA", big.size, (0, 0, 0, 0)), mask)
    d = ImageDraw.Draw(big)

    # ---- 顶边那条唇线
    d.rounded_rectangle([0, 0, W * SS - 1, (H + R) * SS], radius=R * SS,
                        outline=edge + (255,), width=2 * SS)

    label = LABEL[kind]
    lw = tw(label, 4, 1)
    cy = H // 2
    up = kind == "raise"

    # ---- 版面预算。**条子变短之后这里必须算，不能照抄 2048 那版的写法。**
    # 一条上有三样东西从中间往两边排：标签 -> 大箭头 -> 小箭头带 -> 角标文字。
    # 2048 宽时它们互相够不着，随便摆；1024 和 640 上小箭头带会一路排到角标
    # 文字身上（第一版就是：人字箭头从 "HOVER TO ACTIVATE" 中间穿过去）。
    # 角标宽度按**最长的那个词**算，不按当前状态 —— 否则 normal 和 hover
    # 两张图的小箭头数量会不一样，鼠标一进来整条带子会跳一下。
    big_r = 17 if kind == "turn" else 22
    inner = lw / 2 + 62 + big_r                   # 大箭头外缘离中心多远
    cw = tw(HINT[kind], 1)
    show_corner = (W / 2 - inner) > (24 + cw + 14)
    band_stop = W / 2 - ((24 + cw + 14) if show_corner else 30)

    # ---- 中间一对大箭头
    if kind == "turn":
        for sx in (-1, 1):
            uturn(d, W / 2 + sx * (lw / 2 + 60), cy - 3, big_r, 5,
                  ink + (255,))
    else:
        for sx in (-1, 1):
            chevron(d, W / 2 + sx * (lw / 2 + 62), cy, big_r, 11, 5,
                    ink + (255,), up)

    # ---- 两侧一路小箭头往外淡出。排到 band_stop 就停，够排几个算几个：
    # 2048 每边 13 个，1024 每边 2 个，640 一个都排不下（本来也不需要，
    # 那条只有 640 宽，一眼就看得全）。
    x = lw / 2 + 62 + 76
    k = 0
    while x < band_stop:
        f = min(1.0, k / 9.0)
        col = lerp(ink, BG_BOT, f) + (255,)
        for sx in (-1, 1):
            if kind == "turn":
                chevron_h(d, W / 2 + sx * x, cy, 7, 13, 3, col, sx < 0)
            else:
                chevron(d, W / 2 + sx * x, cy, 13, 7, 3, col, up)
        x += 62
        k += 1

    img = big.resize((W, H), Image.LANCZOS)
    if hover:                                     # 悬停时唇线上方透一点辉光
        glow = img.filter(ImageFilter.GaussianBlur(5.0))
        img = Image.alpha_composite(glow, img)

    # ---- 文字在 1x 上画，保持锐利
    d = ImageDraw.Draw(img)
    text(d, label, W // 2, cy - 14, px=4, col=ink, anchor="center")
    if show_corner:
        corner = CORNER[kind] if hover else HINT[kind]
        text(d, corner, 24, cy - 3, px=1, col=edge if hover else DIM)
        text(d, corner, W - 24, cy - 3, px=1, col=edge if hover else DIM,
             anchor="right")
    return img


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    n = 0
    for kind in ("raise", "lower", "turn"):
        for hover in (False, True):
            f = "tab_%s_%s.png" % (kind, "hover" if hover else "normal")
            bar(kind, hover).save(os.path.join(OUT, f))
            print("  %-24s %dx%d  %.1f KB"
                  % (f, WIDTH[kind], H,
                     os.path.getsize(os.path.join(OUT, f)) / 1024.0))
            n += 1
    print("[gen_tabbar] %d 张 -> 2d/ui/button/" % n)
    print()
    print("  main.tscn 里 player 底下三个 TextureButton 的矩形"
          "（视口 2560x1600，player 局部坐标原点在正中）：")
    for kind, l, r in (("tab_raise", -1188, -164),
                       ("tab_turn", 164, 1188),
                       ("tab_lower", -1024, 1024)):
        print("      %-10s offset_left = %-6d offset_right = %-6d"
              "  offset_top = 691  offset_bottom = 789"
              % (kind, l, r))
