"""
gen_ctl_panel.py —— 值班台右屏的卷帘门控制面板 UI

产出到 2d/ui/button/：
    ctl_{l,r}_door_{off,on}.png          216x88，两个按钮各两态
    ctl_{l,r}_door_{off,on}_hover.png    悬停态（边框和字更亮）
以及 2d/ui/hud/ctl_title.png（面板抬头）、ctl_footer.png（底部状态条）

这是**屏幕空间 UI**，按 memory/art-pipeline-blender-first.md 的分工留在 2D 生成。
配色跟 memory/art-style-night-campus.md 一致：
    深板岩底 + 青蓝(常态) / 橙(激活)，跟场景里的导视色同源。

摆位（在 520x283 的 sub_screen 面板局部坐标里，原点在中心）：
    抬头        y = -118
    L DOOR   (-120, 0)        R DOOR   (120, 0)
    按钮 216x88

2026-08-27：走廊开关灯那两个按钮删了（玩法不要它），原来上下两排现在只剩
一排，所以门按钮从 y=-46 挪到竖直居中的 y=0。

跑：python art/svg/gen_ctl_panel.py
"""

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import text, tw          # 复用那套 5x7 点阵字

PROJ = r"D:/godot/project/exp"
BTN_DIR = os.path.join(PROJ, "2d", "ui", "button")
HUD_DIR = os.path.join(PROJ, "2d", "ui", "hud")
W, H = 216, 88
SS = 4

# ---------------------------------------------------------------- 配色
BG_OFF   = (16, 21, 25)
BG_ON    = (32, 20, 12)
EDGE_OFF = (44, 96, 104)      # 青蓝
EDGE_ON  = (196, 96, 34)      # 橙
INK_OFF  = (126, 196, 200)
INK_ON   = (248, 176, 96)
DIM      = (58, 74, 80)
LED_OFF  = (28, 40, 44)
GLASS    = (255, 255, 255)


def rr(d, box, r, fill=None, outline=None, w=1):
    d.rounded_rectangle([c * SS for c in box], radius=r * SS, fill=fill,
                        outline=outline, width=w * SS)


# ---------------------------------------------------------------- 图标
def icon_door(d, cx, cy, on, edge, ink):
    """卷帘门：关着的时候整扇拉满百叶片，开着只剩顶上的卷帘箱。"""
    x0, x1 = cx - 20, cx + 20
    y0, y1 = cy - 24, cy + 24
    rr(d, (x0, y0, x1, y1), 3, fill=(10, 13, 15), outline=DIM, w=1)
    # 顶上的卷帘箱，任何时候都在
    rr(d, (x0 - 2, y0 - 4, x1 + 2, y0 + 4), 2, fill=edge)
    if on:                                   # 关门 = 百叶片拉满
        for i in range(9):
            yy = y0 + 8 + i * 4.4
            d.rectangle([(x0 + 3) * SS, yy * SS, (x1 - 3) * SS,
                         (yy + 2.6) * SS], fill=ink)
    else:                                    # 开门 = 露出门洞和地面
        d.rectangle([(x0 + 4) * SS, (y1 - 5) * SS, (x1 - 4) * SS, y1 * SS],
                    fill=(24, 34, 38))
        for i in range(2):                   # 收起来的两片
            yy = y0 + 7 + i * 4.4
            d.rectangle([(x0 + 3) * SS, yy * SS, (x1 - 3) * SS,
                         (yy + 2.4) * SS], fill=DIM)



# ---------------------------------------------------------------- 按钮
def button(side, kind, on, hover=False):
    big = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    edge = EDGE_ON if on else EDGE_OFF
    ink = INK_ON if on else INK_OFF
    bg = BG_ON if on else BG_OFF
    if hover:
        edge = tuple(min(255, int(c * 1.45)) for c in edge)
        ink = tuple(min(255, int(c * 1.25)) for c in ink)
        bg = tuple(min(255, int(c * 1.35)) for c in bg)

    rr(d, (2, 2, W - 3, H - 3), 7, fill=bg, outline=edge, w=2)
    # 左侧一条色带，一眼分辨状态
    rr(d, (5, 6, 10, H - 7), 2, fill=edge)
    # 图标
    icon_door(d, 44, H // 2, on, edge, ink)
    # 分隔线
    d.line([(74 * SS, 12 * SS), (74 * SS, (H - 12) * SS)], fill=DIM, width=SS)
    # 状态灯
    cx, cy, r = W - 20, H // 2, 7
    d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
              fill=ink if on else LED_OFF, outline=edge, width=SS)
    if on:
        d.ellipse([(cx - r - 4) * SS, (cy - r - 4) * SS,
                   (cx + r + 4) * SS, (cy + r + 4) * SS],
                  outline=(edge[0] // 2, edge[1] // 2, edge[2] // 2), width=SS)

    img = big.resize((W, H), Image.LANCZOS)
    if on:                                   # 激活态给一圈辉光
        glow = img.filter(ImageFilter.GaussianBlur(3.0))
        img = Image.alpha_composite(glow, img)
    d = ImageDraw.Draw(img)

    # 文字在 1x 上画，保持锐利
    label = "%s %s" % ("L" if side == "l" else "R", kind.upper())
    text(d, label, 84, 22, px=3, col=ink)
    state = "SHUT" if on else "OPEN"
    text(d, state, 84, 52, px=2, col=ink if on else DIM)
    text(d, "%s" % ("WEST" if side == "l" else "EAST"), W - 34, 52, px=1,
         col=DIM, anchor="right")
    return img


def title():
    w, h = 520, 34
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.line([(34, h - 6), (w - 34, h - 6)], fill=(38, 66, 72))
    text(d, "PERIMETER CONTROL", 36, 8, px=3, col=(126, 196, 200))
    text(d, "B1.001", w - 36, 12, px=2, col=(84, 116, 122), anchor="right")
    return img


def footer():
    w, h = 520, 26
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.line([(34, 5), (w - 34, 5)], fill=(38, 66, 72))
    text(d, "SHUT DOORS DRAW EXTRA POWER", 36, 12, px=1,
         col=(78, 106, 112))
    text(d, "USAGE SHOWN ON LEFT SCREEN", w - 36, 12, px=1,
         col=(78, 106, 112), anchor="right")
    return img


if __name__ == "__main__":
    os.makedirs(BTN_DIR, exist_ok=True)
    os.makedirs(HUD_DIR, exist_ok=True)
    n = 0
    for side in ("l", "r"):
        for kind in ("door",):
            for on in (False, True):
                for hover in (False, True):
                    im = button(side, kind, on, hover)
                    name = "ctl_%s_%s_%s%s.png" % (
                        side, kind, "on" if on else "off",
                        "_hover" if hover else "")
                    im.save(os.path.join(BTN_DIR, name))
                    n += 1
    title().save(os.path.join(HUD_DIR, "ctl_title.png"))
    footer().save(os.path.join(HUD_DIR, "ctl_footer.png"))
    print("[gen_ctl_panel] %d 个按钮贴图 + 抬头/底条 -> 2d/ui/" % n)
