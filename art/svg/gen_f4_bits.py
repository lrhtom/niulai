# -*- coding: utf-8 -*-
"""gen_f4_bits.py —— 4F 摸黑车间要用的几张小图

    python art/svg/gen_f4_bits.py

    2d/f4/torch.png        **手电筒**的光斑，给 PointLight2D 当 texture
    2d/f4/torch_dim.png    手电筒电量低时那一档（更小更黄）
    2d/f4/flash.png        **闪光灯**爆闪那一下的光斑（几乎铺满全屏）
    2d/f4/door_mark.png    门上那个"走过去"的标记 + _hover
    2d/f4/o2_pip.png       氧气条的一格
    2d/f4/shock_btn.png    电击键 + _hover

## 手电筒为什么是**横椭圆**不是正圆

这一层的画面是 2880x960 的全景铺开、相机在上面平移 —— 屏幕本身是宽的，
而且玩家关心的东西（门、豹拉、地上的黄线）几乎都在**水平方向**排开。
正圆的光斑上下浪费一大块（照到的全是天花和脚下），左右又不够宽，
读起来像举着一盏小台灯，不像端着手电筒扫过去。

所以横 : 竖 = 1 : 0.62。这个比例还有一个实际作用：**上下留黑**能一直提醒
"你看不见全部"，而如果上下也照亮，那就等于开着灯逛工厂了。

## 三层，缺一不可

    热芯   中间那一小块几乎全白，边界很硬 —— 手电筒真正照实的那一圈
    主束   到 0.58 半径为止的主要亮区，按 gamma 衰减
    溢光   一直拖到边缘的极暗辉光，让光斑不是"一个贴上去的圆"

第一版只有主束一层，跑起来光斑边缘是一条能看见的圆弧，画面像被抠了个洞。

## Light2D 的贴图是**乘上去**的，所以底色必须是黑

贴图里的黑 = 不加光。所以四角必须是纯黑，不能是深灰 ——
深灰会让整屏都亮一点点，"整层是黑的"这条就废了。
"""

import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(PROJ, "2d", "f4")

TORCH_PX = 512                    # 光斑画布（正方，靠 ASPECT 压扁）
ASPECT = 0.62                     # 竖 / 横

## 手电筒的白。**偏冷一点点**（跟 build_f4.TORCH_COL 同一个方向），
## 这样画面里的应急绿和指示红才显得是"另一种光"。
TORCH_COL = (222, 236, 255)
TORCH_DIM = (255, 214, 150)       # 电量低：泛黄、变小

AMBER = (232, 168, 92)            # 门标记 —— 跟 2F/3F 同一套琥珀
AMBER_HI = (255, 216, 150)
CYAN = (150, 205, 210)
RED = (216, 62, 58)
RED_HI = (255, 196, 190)


def _save(img, name):
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, name + ".png")
    img.save(p)
    print("->", p, img.size)
    return p


# ---------------------------------------------------------------- 手电筒
def torch(col=None, core=0.22, main=0.58, aspect=None, gamma=2.4):
    """光斑。三层叠加，见文件头。

    `core` / `main` 是占半径的比例；`gamma` 越大主束收得越紧。
    默认这一组（0.22 / 0.58 / 2.4）是**照着实机截图调的**：
    第一版 0.16 / 0.62 / 2.1 在游戏里是一团糊在屏幕中间的雾，
    芯不够实、边不够收。
    """
    col = col or TORCH_COL
    aspect = ASPECT if aspect is None else aspect
    n = TORCH_PX
    img = Image.new("RGBA", (n, n), (0, 0, 0, 255))
    px = img.load()
    c = (n - 1) / 2.0
    for y in range(n):
        # 竖直方向按 aspect 压扁：同样的像素距离算作更大的"半径"
        dy = (y - c) / (c * aspect)
        for x in range(n):
            dx = (x - c) / c
            r = math.hypot(dx, dy)
            if r >= 1.0:
                continue
            if r <= core:
                v = 1.0
            elif r <= main:
                t = (r - core) / (main - core)
                v = (1.0 - t) ** gamma
                # 主束末端只留两成（原来三成）。**这一档决定光斑是"手电筒"
                # 还是"一团雾"**：留太多的话芯和边缘的亮度差拉不开，
                # 实机截图上看着像屏幕中间糊了一块雾（第一版就是）。
                v = 0.20 + 0.80 * v
            else:
                t = (r - main) / (1.0 - main)
                v = 0.20 * (1.0 - t) ** 3.0  # 溢光：收得更快
            px[x, y] = (int(col[0] * v), int(col[1] * v), int(col[2] * v), 255)
    return img


# ---------------------------------------------------------------- 闪光灯
def flash(px_size=512, flat=0.52, gamma=1.5):
    """**闪光灯那一下**的光斑，给爆闪那盏 PointLight2D 当 texture
    （用户令 2026-09-04：「闪光灯是点击空格就会闪一下全屏然后淡出」）。

    ## 跟手电筒那张正好相反

        手电筒  横椭圆、芯很实、边收得快   —— 只照见一小块，方向性靠它
        闪光灯  接近正圆、**中间一大片是平的**、只在最外圈掉下去
                —— 目的是"一下子看见整间屋"，不是照一个方向

    所以 `flat=0.52`：半径 52% 以内**一律满值**，之后才衰减。
    铺满 2560x1600 的视口之后，屏幕四角刚好落在衰减段的末尾 ——
    照亮整屏，但四角略暗，读起来才像一次真的爆闪，不像贴了一块白布。

    **不做成纯白方块**：那样淡出时是整屏均匀变暗，很假；
    有衰减的话，暗下去的过程是"从四周往中间收"，跟眼睛的余像一致。
    """
    n = px_size
    img = Image.new("RGBA", (n, n), (0, 0, 0, 255))
    px = img.load()
    c = (n - 1) / 2.0
    for y in range(n):
        dy = (y - c) / c
        for x in range(n):
            dx = (x - c) / c
            r = math.hypot(dx, dy)
            if r >= 1.0:
                continue
            if r <= flat:
                v = 1.0
            else:
                t = (r - flat) / (1.0 - flat)
                v = (1.0 - t) ** gamma
            px[x, y] = (int(255 * v), int(252 * v), int(246 * v), 255)
    return img


# ---------------------------------------------------------------- 门标记
def door_mark(hover=False, px_size=128):
    """门上那个标记：一个**朝上的人字箭头** + 一圈方框。

    ## 为什么是方框不是圆

    这一层的门在画面里就是一个**竖着的黑长方形 + 琥珀门套**（见 build_f4）。
    标记做成同样的方框，一眼就读成"这个洞是能进的"；圆形标记会读成
    "地上有个东西"。方框还比圆更容易在一堆机器的轮廓里认出来。
    """
    n = px_size
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    col = AMBER_HI if hover else AMBER
    a = 255 if hover else 205
    w = max(2, n // 32)
    # 外框：四个角的短边，不画整圈 —— 整圈会把门洞框死，看着像加了一道门
    m = n // 8
    L = n // 4
    for (x0, y0, dx, dy) in ((m, m, 1, 1), (n - m, m, -1, 1),
                             (m, n - m, 1, -1), (n - m, n - m, -1, -1)):
        d.line([(x0, y0), (x0 + dx * L, y0)], fill=col + (a,), width=w)
        d.line([(x0, y0), (x0, y0 + dy * L)], fill=col + (a,), width=w)
    # 中间的人字箭头（朝上 = 往里走）
    cx, cy = n // 2, n // 2
    s = n // 5
    for k in (0, 1):
        yy = cy + k * s - s // 2
        d.line([(cx - s, yy + s // 2), (cx, yy - s // 2), (cx + s, yy + s // 2)],
               fill=col + (a,), width=w + 1, joint="curve")
    return img


# ---------------------------------------------------------------- HUD
def o2_pip(on=True, px_size=24):
    """氧气条的一格。满是青、空是暗青 —— **不用红绿**：
    这一层已经有红（指示灯）和绿（出口牌）在场，HUD 再用同一对颜色会打架。"""
    img = Image.new("RGBA", (px_size, px_size * 3), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = CYAN if on else (46, 66, 70)
    d.rectangle([2, 2, px_size - 3, px_size * 3 - 3], fill=c + (235 if on else 150,))
    return img


def shock_btn(hover=False, px_size=160):
    """电击键：一道闪电。电满 10 次就把豹拉带回去了，这是这一夜的主动作。"""
    n = px_size
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    col = RED_HI if hover else RED
    w = max(2, n // 40)
    d.ellipse([w, w, n - w - 1, n - w - 1], outline=col + (230,), width=w * 2)
    # 闪电：两笔折线，粗一点才在黑底上看得清
    pts = [(n * 0.56, n * 0.20), (n * 0.36, n * 0.52), (n * 0.50, n * 0.52),
           (n * 0.42, n * 0.82), (n * 0.66, n * 0.46), (n * 0.51, n * 0.46),
           (n * 0.60, n * 0.20)]
    d.polygon(pts, fill=col + (255,))
    return img


# ---------------------------------------------------------------- 自检
def check():
    """两条硬指标，不合格就别出图。

    1. 光斑四角必须是**纯黑**（Light2D 是乘上去的，四角不黑 = 整屏泛白）
    2. 光斑中心必须够亮（不然手电筒照不亮东西，得靠调 energy 硬顶）
    """
    bad = []
    t = torch()
    px = t.load()
    n = t.size[0]
    for (x, y) in ((1, 1), (n - 2, 1), (1, n - 2), (n - 2, n - 2)):
        v = max(px[x, y][:3])
        if v > 2:
            bad.append("光斑角上不是黑的：(%d,%d) = %d" % (x, y, v))
    mid = px[n // 2, n // 2][:3]
    if min(mid) < 200:
        bad.append("光斑中心不够亮：%s" % (mid,))
    # 竖直方向必须比水平先暗下去（横椭圆）
    hx = px[int(n * 0.5 + n * 0.30), n // 2][0]
    vy = px[n // 2, int(n * 0.5 + n * 0.30)][0]
    if not vy < hx:
        bad.append("光斑不是横椭圆：水平 0.3R=%d，竖直 0.3R=%d" % (hx, vy))
    return bad


if __name__ == "__main__":
    bad = check()
    if bad:
        for b in bad:
            print("   -", b)
        raise SystemExit("光斑自检没过，不出图")
    print("光斑自检通过：四角纯黑、中心够亮、横椭圆")
    _save(torch(), "torch")
    _save(torch(col=TORCH_DIM, core=0.10, main=0.44, gamma=2.6), "torch_dim")
    _save(flash(), "flash")
    _save(door_mark(False), "door_mark")
    _save(door_mark(True), "door_mark_hover")
    _save(o2_pip(True), "o2_pip")
    _save(o2_pip(False), "o2_pip_off")
    _save(shock_btn(False), "shock_btn")
    _save(shock_btn(True), "shock_btn_hover")
