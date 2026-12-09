"""
gen_gameover.py —— 死亡结算屏

产出：
    2d/screen/game_over.png              2560x1600，视口原尺寸，静态部分全烤进去
    2d/ui/button/go_menu_{normal,hover}.png    560x130

设计取向：**不做通用的血字 GAME OVER**，做成这栋楼的安防系统给你开的一张
事故单 —— 跟右屏 PERIMETER CONTROL、左屏 HOW TO PLAY、平板边框是同一套
视觉语言（5x7 点阵字 + 青蓝/琥珀 + 深板岩）。死了不是"游戏结束"，是
"当班中止，已记录"，这比一张吓人的脸更贴 memory/art-style-night-campus.md。

原来那张 2d/screen/gameover.png 是早期占位素材生成器出的通用玩具熊头，
既不是本作画风也不是牛来，这里不复用。

**动态部分不烤进去**：第几夜、几点死的，由 game_over.tscn 里的 Sprite2D 拿
现成的 ui/hud/night_*.png 和 seg_strip.png 摆，跟左屏时钟同一套贴图。
下面 SLOTS 里打印的坐标就是场景里要填的数，改版面记得同步。

跑：python art/svg/gen_gameover.py
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import text, tw          # 复用那套 5x7 点阵字

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "screen", "game_over.png")
BTN_DIR = os.path.join(PROJ, "2d", "ui", "button")
W, H = 2560, 1600                     # 视口原尺寸，1:1 铺满不缩放

# ---------------------------------------------------------------- 配色
BG0 = (5, 7, 9)                       # 顶部
BG1 = (10, 13, 16)                    # 中段稍亮，像 CRT 中心亮一点
INK = (150, 205, 210)                 # 青蓝正文
KEY = (232, 168, 92)                  # 琥珀标题 / 键名
DIM = (60, 78, 84)
HAIR = (44, 74, 80)
RED = (198, 74, 62)

# ---------------------------------------------------------------- 版面
TITLE_Y = 300
RULE1_Y = 452
SUB_Y = 492
ROW_Y = 660                           # 夜数徽章 / 时钟这一行的**顶边**
KV_Y = 900                            # CAUSE / STATUS 两行
KV_STEP = 96
RULE2_Y = 1128
BTN_Y = 1244                          # 按钮顶边
HINT_Y = 1470
COL_K, COL_V = 830, 1200              # 键名列 / 值列的左边界
BTN_W, BTN_H = 560, 130


def bg():
    """底：竖向渐变 + 扫描线 + 暗角 + 颗粒。全在 numpy 上做，比逐像素画快得多。"""
    y = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    # 中段亮、上下暗 —— 用 sin 起个鼓包，别用线性，线性看着像色带
    # clip 不能省：y=1 时 sin 会得到 -1e-16 这种极小负数，
    # 负数开 0.7 次方直接是 NaN，整幅图会变成花的
    k = np.clip(np.sin(y * np.pi), 0.0, None) ** 0.7
    a = (np.array(BG0, dtype=np.float32) * (1 - k)
         + np.array(BG1, dtype=np.float32) * k)
    a = np.repeat(a[:, None, :], W, axis=1) if a.ndim == 2 else a
    img = np.broadcast_to(a, (H, W, 3)).astype(np.float32).copy()

    # 扫描线：每 3 像素压一道，很淡，只在暗底上隐约可见
    img[::3] *= 0.86

    # 暗角
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    nx = (xx / (W - 1) - 0.5) * 2.0
    ny = (yy / (H - 1) - 0.5) * 2.0
    r = np.sqrt(nx * nx * 0.72 + ny * ny)
    img *= np.clip(1.0 - 0.55 * np.clip(r - 0.35, 0, None) ** 1.5, 0, 1)[..., None]

    rng = np.random.default_rng(9)
    img += rng.normal(0, 3.4, (H, W, 1)).astype(np.float32)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


def frame(d):
    """双线外框 + 四角切口 —— 仪表盘/图纸的画法，比一圈实线利落。"""
    for inset, col in ((72, HAIR), (82, (26, 44, 48))):
        d.rectangle([inset, inset, W - 1 - inset, H - 1 - inset], outline=col)
    c, m = 150, 72                    # 四角各露一小段亮色
    for x0, y0, dx, dy in ((m, m, 1, 1), (W - 1 - m, m, -1, 1),
                           (m, H - 1 - m, 1, -1), (W - 1 - m, H - 1 - m, -1, -1)):
        d.line([(x0, y0), (x0 + dx * c, y0)], fill=KEY)
        d.line([(x0, y0), (x0, y0 + dy * c)], fill=KEY)


def main():
    img = bg()
    d = ImageDraw.Draw(img)
    frame(d)

    # ---- 标题。琥珀底色上再叠一层模糊做辉光，像发热的荧光屏
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    gd = ImageDraw.Draw(glow)
    text(gd, "SHIFT TERMINATED", W / 2, TITLE_Y, px=13, col=KEY, anchor="center")
    img = Image.fromarray(np.clip(
        np.asarray(img, dtype=np.float32)
        + np.asarray(glow.filter(ImageFilter.GaussianBlur(16)),
                     dtype=np.float32) * 0.55, 0, 255).astype(np.uint8), "RGB")
    d = ImageDraw.Draw(img)
    text(d, "SHIFT TERMINATED", W / 2, TITLE_Y, px=13, col=KEY, anchor="center")

    d.line([(COL_K - 130, RULE1_Y), (W - COL_K + 130, RULE1_Y)], fill=HAIR)
    text(d, "INCIDENT LOG - SECURITY LODGE B1.001", W / 2, SUB_Y, px=4,
         col=DIM, anchor="center")

    # ---- 键值两行（静态）
    for i, (k, v, col) in enumerate((
            ("CAUSE", "PHYSICAL CONTACT", RED),
            ("STATUS", "WATCH ENDED - NO RELIEF SENT", INK))):
        y = KV_Y + i * KV_STEP
        text(d, k, COL_K, y, px=5, col=KEY)
        text(d, v, COL_V, y, px=5, col=col)

    d.line([(COL_K - 130, RULE2_Y), (W - COL_K + 130, RULE2_Y)], fill=HAIR)
    text(d, "CLICK TO RETURN TO MAIN MENU", W / 2, HINT_Y, px=3,
         col=DIM, anchor="center")

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT)

    # ---- 动态槽位：场景里那几个 Sprite2D 要摆在这些**中心点**上
    # 时钟：seg_strip 单帧 72x104，缩放 1.5 => 108 宽；字距取 118 而不是 110，
    # 留 10px 缝。段码字自带"熄灭段"的暗影，贴太紧会看成连笔（03:47 的 4 和 7
    # 第一版就糊在一起了）。
    dx = 118
    x0 = COL_V + 54
    slots = {
        "night": (COL_K + 150, ROW_Y + 55),        # night_*.png 300x110，缩放 1.35
        "h10": (x0, ROW_Y + 52),
        "h01": (x0 + dx, ROW_Y + 52),
        "colon": (x0 + dx * 2 - 12, ROW_Y + 52),
        "m10": (x0 + dx * 2 + 94, ROW_Y + 52),
        "m01": (x0 + dx * 3 + 94, ROW_Y + 52),
        "am": (x0 + dx * 4 + 128, ROW_Y + 52),
        "menu": (W / 2, BTN_Y + BTN_H / 2),
    }
    print("[gen_gameover] %s  %dx%d  %.0f KB"
          % (OUT, W, H, os.path.getsize(OUT) / 1024))
    print("  场景槽位（中心点，game_over.tscn 里照抄；时钟缩放 1.5、夜数 1.35）：")
    for k, v in slots.items():
        print("    %-6s %s" % (k, tuple(int(c) for c in v)))
    return slots


# ---------------------------------------------------------------- 按钮
def button(label, hover=False):
    """全游戏共用的一种按钮：圆角机壳 + 左右两条导光带 + 点阵字。
    标题屏（gen_title.py）也用这个，两屏的按钮长一样才像同一套系统。"""
    ss = 3
    edge = KEY if hover else (120, 176, 182)
    ink = (255, 214, 150) if hover else INK
    bg_c = (44, 28, 16) if hover else (14, 19, 22)
    big = Image.new("RGBA", (BTN_W * ss, BTN_H * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([2 * ss, 2 * ss, (BTN_W - 3) * ss, (BTN_H - 3) * ss],
                        radius=10 * ss, fill=bg_c, outline=edge, width=3 * ss)
    # 左右各一条短色带，像实体按键的导光条
    for x in (16, BTN_W - 22):
        d.rounded_rectangle([x * ss, 26 * ss, (x + 6) * ss, (BTN_H - 26) * ss],
                            radius=3 * ss, fill=edge)
    img = big.resize((BTN_W, BTN_H), Image.LANCZOS)
    if hover:
        img = Image.alpha_composite(
            img.filter(ImageFilter.GaussianBlur(4.0)), img)
    d = ImageDraw.Draw(img)
    text(d, label, BTN_W / 2, BTN_H / 2 - 21, px=6, col=ink, anchor="center")
    return img


if __name__ == "__main__":
    main()
    os.makedirs(BTN_DIR, exist_ok=True)
    for hov in (False, True):
        # 这颗按钮是**回主菜单**，不是重开本夜 —— 文案、文件名、
        # game_over.gd 里的跳转目标三处必须一致，不然按钮会骗人
        button("MAIN MENU", hov).save(os.path.join(
            BTN_DIR, "go_menu_%s.png" % ("hover" if hov else "normal")))
    print("  按钮 go_menu_{normal,hover}.png  %dx%d" % (BTN_W, BTN_H))
