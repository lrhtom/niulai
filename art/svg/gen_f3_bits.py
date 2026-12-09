# -*- coding: utf-8 -*-
"""gen_f3_bits.py —— 3F 摸黑层要用的三张小图

    python art/svg/gen_f3_bits.py

    2d/f3/dot_player.png   玩家那颗蓝点（一直钉在屏幕正中）
    2d/f3/echo_ring.png    回声那圈**波前**，给 PointLight2D 当 texture
    2d/f3/echo_glow.png    波扫过之后留的余晖，同样给 PointLight2D 用
    2d/f3/ele_home.png     电梯位置那颗"回电梯"按钮（常亮琥珀，黑暗里也看得见）
    2d/f3/ele_home_hover.png
    2d/f3/barrier.png      可进入房间门口那道**琥珀**斜条纹挡板（可平铺）
    2d/f3/barrier_deny.png 禁止通行房间门口那道**红色**斜条纹挡板
    2d/f3/wolf_dot.png     狼那颗红点（跟玩家那颗一样大）
    2d/f3/wolf_ring.png    狼的红色圆环（点的 3 倍；碰到就跳杀）
    2d/f3/wfix_btn.png     狼的维修室那颗标记（红色 + 扳手），带 _hover
    2d/f3/nav_arrow.png    玩家旁边那个导航箭头（琥珀，朝右画）
    2d/f3/ptab_on/off/hover.png  手机顶上那排页签（浏览器标签样式）

## 为什么点是蓝的，而地图是青的

地图整套是青蓝（INK 150,205,210）+ 琥珀重点。玩家点要**一眼从地图里跳出来**，
所以往蓝里推、还带一圈亮芯：同色系会跟墙线糊在一起，尤其墙线被回声照亮那一瞬。

## 光环贴图为什么是「环」不是「圆」

Light2D 的贴图决定光的形状。给一张实心圆，波看起来就是一团越涨越大的雾；
给一个环，看起来才是**一圈往外推的波前** —— 而且环内是暗的，
玩家能明确读出「刚才那一下扫到哪儿了」。

余晖那张才是实心的：它负责让波扫过之后的几秒里还看得见轮廓
（不然波过去就全黑，根本来不及看）。

## 尺寸和 Light2D 的关系

Light2D 按贴图的**原始像素**画，再乘 `texture_scale`。所以这两张要够大，
放大到覆盖半个楼层时才不糊 —— 512 是在显存和锐度之间取的。
"""

import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(PROJ, "2d", "f3")

DOT_PX = 64                       # 蓝点画布
RING_PX = 512                     # 光环 / 余晖画布

BLUE = (86, 168, 255)             # 波前 + 点的主色
AMBER = (232, 168, 92)            # 琥珀 —— 跟地图上电梯那圈红/琥珀同一套
AMBER_HI = (255, 216, 150)
RED = (216, 62, 58)               # 狼 / 禁行 —— 跟琥珀（可用）明确分开
RED_CORE = (255, 196, 190)
BLUE_CORE = (222, 240, 255)       # 点的亮芯

## 波前在半径的哪一档、多厚（占半径的比例）。
## 0.80 是让环尽量靠外 —— 环越靠边，同样的 texture_scale 能推得越远。
RING_AT = 0.80
RING_W = 0.13


def _save(img, name):
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, name)
    img.save(p)
    print("->", p, img.size)


def dot(main=None, core=None):
    """一颗点：亮芯 + 晕 + 一圈更实的边。4 倍超采样再缩，边缘才干净。
    默认蓝色（玩家）；传颜色就出别的（狼是红的）。"""
    ss = 4
    n = DOT_PX * ss
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    p = im.load()
    c = (n - 1) / 2.0
    r_core = n * 0.16
    r_edge = n * 0.26
    r_halo = n * 0.46
    MAIN = main or BLUE
    CORE = core or BLUE_CORE
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - c, y - c)
            if d <= r_core:
                p[x, y] = CORE + (255,)
            elif d <= r_edge:
                t = (d - r_core) / (r_edge - r_core)
                col = tuple(int(CORE[i] + (MAIN[i] - CORE[i]) * t)
                            for i in range(3))
                p[x, y] = col + (255,)
            elif d <= r_halo:
                t = (d - r_edge) / (r_halo - r_edge)
                a = int(210 * (1.0 - t) ** 2)
                p[x, y] = MAIN + (a,)
    return im.resize((DOT_PX, DOT_PX), Image.LANCZOS)


def ring():
    """波前：一圈亮环，内外都衰减到 0。给 Light2D 当贴图，白色即可 ——
    颜色由 PointLight2D 的 color 决定，贴图只管形状。"""
    n = RING_PX
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    p = im.load()
    c = (n - 1) / 2.0
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - c, y - c) / c          # 0..1（角上 >1）
            if d > 1.0:
                continue
            t = abs(d - RING_AT) / RING_W
            if t >= 1.0:
                continue
            v = math.cos(t * math.pi / 2.0) ** 2      # 环心最亮，两边平滑到 0
            g = int(255 * v)
            p[x, y] = (255, 255, 255, g)
    return im


def glow():
    """余晖：实心径向衰减。中间不做成全白 —— 全白会把玩家脚下那片
    照成一块死白，看不出墙。"""
    n = RING_PX
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    p = im.load()
    c = (n - 1) / 2.0
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - c, y - c) / c
            if d > 1.0:
                continue
            v = (1.0 - d) ** 1.6
            p[x, y] = (255, 255, 255, int(235 * v))
    return im


def ele(hover=False):
    """回电梯按钮：一个琥珀方框 + 上下两个箭头（电梯的通用符号）。

    **它不吃黑幕**（挂在 follow_viewport 的 CanvasLayer 上），所以整层是黑的
    时候它照样亮着 —— 这是有意的：摸黑层里出口必须一直看得见，
    不然玩家会在 3588 m² 里瞎转。
    """
    ss = 4
    n = 72 * ss
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    col = AMBER_HI if hover else AMBER
    pad = int(n * 0.10)
    r = int(n * 0.16)
    d.rounded_rectangle([pad, pad, n - pad, n - pad], radius=r,
                        outline=col + (255,), width=int(n * 0.045))
    d.rounded_rectangle([pad, pad, n - pad, n - pad], radius=r,
                        fill=col + (46 if not hover else 78,))
    cx = n // 2
    a = int(n * 0.15)                       # 箭头半宽
    for up in (True, False):
        cy = int(n * (0.34 if up else 0.66))
        h = int(n * 0.11)
        tip = cy - h if up else cy + h
        d.polygon([(cx, tip), (cx - a, cy + (h if up else -h)),
                   (cx + a, cy + (h if up else -h))], fill=col + (255,))
    return im.resize((72, 72), Image.LANCZOS)


def danger_ring(px_size=192):
    """狼的红色圆环。**函数不能叫 ring** —— 上面回声那圈波前已经占了这个名字，
    重名会让 `_save(ring(), "echo_ring.png")` 悄悄写出一张红圈（实测翻过车）。**空心**：中间要看得见地图，环本身才是"危险半径"。

    直径 = 点的 3 倍（用户令 2026-09-03）。玩家碰到这个环就跳杀，
    所以它不是装饰，是**判定范围的可视化** —— 画细了玩家会误判，
    画太粗又看不出边界在哪，取半径的 6%。
    """
    ss = 3
    n = px_size * ss
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = int(n * 0.06)
    d.ellipse([w, w, n - w, n - w], outline=RED + (255,), width=w)
    # 内圈再描一道浅的，暗处也分得出边
    d.ellipse([w * 2, w * 2, n - w * 2, n - w * 2],
              outline=RED + (90,), width=max(1, w // 3))
    return im.resize((px_size, px_size), Image.LANCZOS)


def barrier(col=None):
    """门口的斜条纹挡板。**可平铺**：TextureRect 用 STRETCH_TILE 铺满门洞，
    这样门宽从 1.0 m 到 2.4 m 都不会把条纹拉斜。

    颜色是琥珀 + 深底 —— 墙被音波照亮时是**白**的，这道是琥珀，
    一眼分得出"这不是墙，是拦着的"（用户令 2026-09-03「颜色不一样的条纹」）。
    """
    # **28 不是 64**：一道门才 37 px 宽，64 的循环在门里只露得出一条斜杠，
    # 读不出"条纹"。28 能在门里走完一个多循环。
    n = 28
    im = Image.new("RGBA", (n * 4, n * 4), (18, 14, 10, 255))
    d = ImageDraw.Draw(im)
    w = n * 4 // 4                          # 条纹宽
    # 画到 2 倍范围再取模，斜条纹左右才接得上（平铺时不断）
    c = col or AMBER
    for k in range(-4, 8):
        x = k * w * 2
        d.polygon([(x, 0), (x + w, 0), (x + w + n * 4, n * 4), (x + n * 4, n * 4)],
                  fill=c + (255,))
    return im.resize((n, n), Image.LANCZOS)


def room_btn(icon, col, hover=False):
    """楼层上的**房间标记按钮**。跟电梯那颗同一套外框，只换图标和颜色：

        icon = "lift"   上下箭头，琥珀   -> 电梯，出口
        icon = "wrench" 扳手，红        -> 狼的维修室，禁行

    颜色分工跟挡板一致：琥珀 = 你能用的，红 = 拦着的。
    这两颗都挂在不吃黑幕的 CanvasLayer 上，所以整层漆黑时也一直看得见。
    """
    ss = 4
    n = 72 * ss
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = tuple(min(255, int(v * 1.25)) for v in col) if hover else col
    pad = int(n * 0.10)
    r = int(n * 0.16)
    d.rounded_rectangle([pad, pad, n - pad, n - pad], radius=r,
                        outline=c + (255,), width=int(n * 0.045))
    d.rounded_rectangle([pad, pad, n - pad, n - pad], radius=r,
                        fill=c + (78 if hover else 46,))
    cx = n // 2
    if icon == "lift":
        a = int(n * 0.15)
        for up in (True, False):
            cy = int(n * (0.34 if up else 0.66))
            h = int(n * 0.11)
            tip = cy - h if up else cy + h
            d.polygon([(cx, tip), (cx - a, cy + (h if up else -h)),
                       (cx + a, cy + (h if up else -h))], fill=c + (255,))
    else:
        # 扳手：一根斜杆 + 开口的头。画得糙一点没关系，
        # 它在屏幕上只有 36 px，读的是"轮廓不是电梯箭头"这件事
        w = int(n * 0.085)
        d.line([(int(n * 0.34), int(n * 0.66)), (int(n * 0.63), int(n * 0.37))],
               fill=c + (255,), width=w)
        hr = int(n * 0.115)
        d.ellipse([int(n * 0.58) - hr, int(n * 0.32) - hr,
                   int(n * 0.58) + hr, int(n * 0.32) + hr],
                  outline=c + (255,), width=int(w * 0.75))
        d.rectangle([int(n * 0.60), int(n * 0.20), int(n * 0.74), int(n * 0.30)],
                    fill=(0, 0, 0, 0))          # 开口
    return im.resize((72, 72), Image.LANCZOS)


def check():
    """出图之后核一遍，免得参数写错出一张全黑或者全白的贴图。"""
    bad = []
    r = Image.open(os.path.join(OUT, "echo_ring.png")).split()[3]
    n = r.size[0]
    c = n // 2
    px = r.load()
    at = int(c * RING_AT)
    if px[c + at, c] < 200:
        bad.append("光环在 %.2f 半径处不够亮（alpha=%d）" % (RING_AT, px[c + at, c]))
    if px[c, c] > 20:
        bad.append("光环中心不该亮（alpha=%d）—— 那就成实心圆了" % px[c, c])
    if px[c + int(c * 0.99), c] > 20:
        bad.append("光环贴到边了，放大时会看见方形截断")
    g = Image.open(os.path.join(OUT, "echo_glow.png")).split()[3].load()
    if g[c, c] < 200:
        bad.append("余晖中心不够亮")
    d = Image.open(os.path.join(OUT, "dot_player.png"))
    if d.split()[3].load()[DOT_PX // 2, DOT_PX // 2] < 250:
        bad.append("玩家点中心是透明的")
    wf = Image.open(os.path.join(OUT, "wfix_btn.png")).convert("RGBA")
    wfp = wf.load()
    if wfp[36, 36][3] < 30:
        bad.append("维修室图标中间是空的")
    if wfp[2, 2][3] > 20:
        bad.append("维修室图标四角不该有东西")
    if wfp[36, 36][0] < wfp[36, 36][2] + 30:
        bad.append("维修室图标不是红的（该跟电梯的琥珀分开）")
    e = Image.open(os.path.join(OUT, "ele_home.png")).split()[3].load()
    if e[36, 36] < 30:
        bad.append("电梯图标中间是空的")
    if e[2, 2] > 20:
        bad.append("电梯图标四角不该有东西（外面要透明）")
    wd = Image.open(os.path.join(OUT, "wolf_dot.png")).convert("RGB")
    if wd.load()[DOT_PX // 2, DOT_PX // 2][0] < 200:
        bad.append("狼那颗点不是红的")
    wr = Image.open(os.path.join(OUT, "wolf_ring.png"))
    wrp = wr.convert("RGBA").load()
    if wrp[96, 96][3] > 20:
        bad.append("圆环中心该是空的 —— 实心的话看不见底下的地图")
    # 环带的确切位置跟线宽/缩放有关，**扫一列取最大**，别钉死某一个像素
    edge = max(wrp[96, y][3] for y in range(2, 30))
    if edge < 150:
        bad.append("圆环边上没画出来（顶部一列最大 alpha=%d）" % edge)
    bar = Image.open(os.path.join(OUT, "barrier.png")).convert("RGB")
    bp = bar.load()
    n = bar.size[0]
    # 左右两列必须能接上（平铺不断）：同一行的第 0 列和第 n-1 列该在同一条纹里
    seam = sum(1 for y in range(n) if abs(bp[0, y][0] - bp[n - 1, y][0]) > 90)
    if seam > n * 0.3:
        bad.append("条纹左右接不上（%d/%d 行断开），平铺会看见缝" % (seam, n))
    if len({bp[x, 8] for x in range(0, n, 4)}) < 2:
        bad.append("条纹是纯色的 —— 没画出斜纹")
    return bad


## 导航箭头的画布。比蓝点大一圈 —— 它要在点旁边被一眼读出方向，
## 太小就只是"点旁边有个小疙瘩"。
NAV_PX = 72


def nav_arrow():
    """导航箭头：一个实心三角 + 尾巴上的一道亮脊，**朝右**画。

    ## 为什么必须朝右

    Godot 里 `Vector2.angle()` 返回的是**跟 +x 轴的夹角**，而 Sprite2D 的
    `rotation` 也是从 +x 起算。贴图朝右画，脚本里就是一句

        arrow.rotation = (目标 - 自己).angle()

    不用再补 `- PI/2` 那种偏移量。朝上画的话每个用它的人都得记得补那一下，
    补漏了的表现是"箭头永远差 90 度"，而且只在某几个方向看着像对的。

    ## 颜色跟电梯标记同一套琥珀

    F3_HELP_5 里写的是"琥珀色那个电梯标记一直亮着 —— 那是出口"。
    导航箭头默认就指电梯，两者同色，玩家不用再学第二套配色。
    """
    ss = 4
    n = NAV_PX * ss
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = (n - 1) / 2.0
    # 三角：尖在右，两个尾角在左；尾部中间往里凹一刀，凹成箭头而不是三角旗
    tip = (n * 0.94, c)
    back_up = (n * 0.16, n * 0.14)
    back_dn = (n * 0.16, n * 0.86)
    notch = (n * 0.40, c)
    d.polygon([tip, back_up, notch, back_dn], fill=AMBER + (255,))
    # 亮脊：从凹口到尖，让箭头在黑底上有厚度，不然是一块平的橙色
    d.polygon([(n * 0.90, c), (n * 0.34, n * 0.36),
               (n * 0.46, c), (n * 0.34, n * 0.64)],
              fill=AMBER_HI + (255,))
    return im.resize((NAV_PX, NAV_PX), Image.LANCZOS)


## ------------------------------------------------------------ 手机页签
## 3F 手机顶上那排页签，做成**浏览器标签页**的样子（用户令 2026-09-03）。
##
## ## 只给 3F 用，别去动 2F 那套
##
## 这台手机原来借的是 `2d/f2/tab_help.png` 那一套 —— 那是 **2F 平板**的页签，
## 改它会把 2F 一起改了。所以这里出一套 3F 自己的 `ptab_*`。
##
## ## 浏览器标签靠什么读出来
##
## 三件事，缺一件就不像：
##   1. **上圆下方**：只有上面两个角是圆的，底边是平的、要贴在基准线上
##   2. **选中的那个跟页面连成一体**：底色 = 页面底色，而且**底下没有边** ——
##      所以它把那条基准线盖掉了，看起来是"这张标签就是这一页"
##   3. **没选中的那个浮在线上面**：底部两行留空，基准线从它下面穿过去
##
## 页面底色是从 `2d/f2/phone.png` 的屏幕正中量出来的 (33,43,54)。
## 量出来而不是手调：手调的话机身贴图一换，选中的标签就会跟页面差一点点，
## 那种"差一点点"比差很多还难看。
PTAB = (240, 76)
PTAB_R = 14                       # 上面两个圆角
PANEL = (33, 43, 54)              # 页面底色 = 手机屏幕底色
PTAB_OFF_BG = (23, 30, 39)        # 没选中：比页面更暗，往后退一层
PTAB_EDGE_ON = AMBER
PTAB_EDGE_OFF = (74, 104, 110)    # 暗青，跟界面里的 C_DIM 一套
PTAB_EDGE_HOVER = (120, 164, 172)


def phone_tab(kind="off"):
    """一张页签。kind: "on" 选中 / "off" 没选中 / "hover" 悬停。"""
    ss = 4
    w, h = PTAB[0] * ss, PTAB[1] * ss
    r = PTAB_R * ss
    on = kind == "on"
    bg = PANEL if on else PTAB_OFF_BG
    edge = PTAB_EDGE_ON if on else (
        PTAB_EDGE_HOVER if kind == "hover" else PTAB_EDGE_OFF)
    # 画布往下多留一截，圆角矩形的**下面两个角落在画布外**，
    # 裁掉之后底边就是平的 —— 比自己拼"上半圆角 + 下半方角"稳
    im = Image.new("RGBA", (w, h + r * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, w - 1, h + r * 2 - 1], radius=r,
                        fill=bg + (255,), outline=edge + (255,),
                        width=2 * ss)
    im = im.crop((0, 0, w, h))
    if not on:
        # 没选中的：**底部两行清空**，让基准线从下面穿过去。
        # 选中的那个不清 —— 它要用自己的底色把基准线盖掉（见上面第 2 条）。
        cut = Image.new("RGBA", (w, 2 * ss), (0, 0, 0, 0))
        im.paste(cut, (0, h - 2 * ss))
    return im.resize(PTAB, Image.LANCZOS)


if __name__ == "__main__":
    _save(dot(), "dot_player.png")
    _save(ring(), "echo_ring.png")
    _save(glow(), "echo_glow.png")
    _save(ele(False), "ele_home.png")
    _save(ele(True), "ele_home_hover.png")
    _save(barrier(), "barrier.png")
    _save(barrier(RED), "barrier_deny.png")
    _save(dot(RED, RED_CORE), "wolf_dot.png")
    _save(danger_ring(192), "wolf_ring.png")
    _save(room_btn("wrench", RED, False), "wfix_btn.png")
    _save(room_btn("wrench", RED, True), "wfix_btn_hover.png")
    _save(nav_arrow(), "nav_arrow.png")
    _save(phone_tab("on"), "ptab_on.png")
    _save(phone_tab("off"), "ptab_off.png")
    _save(phone_tab("hover"), "ptab_hover.png")
    bad = check()
    if bad:
        for b in bad:
            print("   -", b)
        raise SystemExit(1)
    print("复核通过：环是环、余晖是实心、点心不透明")
