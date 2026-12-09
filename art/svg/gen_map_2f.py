# -*- coding: utf-8 -*-
"""gen_map_2f.py —— 2F 员工办公区的**监控地图风格**平面图

    python art/svg/gen_map_2f.py

出两张：
    2d/ui/monitor/map_2f.png   出货用：透明线稿 + 房间编号，**不烤房间名**
    art/plan/2f_map_preview.png 给人看的：深底 + 中文名，方便审图

风格、配色、点阵字、CRT 后期全部**直接从 gen_map.py 拿**（B1 那张监控地图），
所以两层的图放在一起是同一套语言：外墙粗、隔墙细、门是干净的缺口、
青蓝正文 + 琥珀重点、极轻的一道扫描线。

## 几何不在这个文件里

房间和门都来自 `art/script/floor2f_geom.py`，那是**唯一来源**，
设计稿（gen_floor_2f.py）用的是同一份。门按「房间对」写、位置自动推，
所以这张图和设计稿不可能对不上。跑之前会先过一遍 `geom.check()`：
每扇门单独验通、没开门的地方验不通，任何一条不过就不出图。

## 为什么不烤房间名

memory/ui-text-label-i18n：界面文字一律 Label + 双语，绝不烤进贴图。
所以出货那张只有编号（01..12），名字留给运行时的 Label。
（B1 那张 gen_map.py 里烤了几句英文 —— 那是早于这条规矩的存量，
没跟着改是因为改它要连按钮贴图一起动。新图不再欠这笔账。）
预览那张烤中文，但它**不进游戏**，只是给人审图用的。
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(PROJ, "art", "script"))
sys.path.insert(0, HERE)

import floor2f_geom as G          # noqa: E402
import gen_map as GM              # noqa: E402  只借配色 / 点阵字 / CRT

OUT_ASSET = os.path.join(PROJ, "2d", "ui", "monitor", "map_2f.png")
OUT_PREVIEW = os.path.join(PROJ, "art", "plan", "2f_map_preview.png")
CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")

W, H = 920, 560
SS = 4                            # 线稿超采样；文字最后在 1x 上画
PPM = 23.0                        # px / m
OX, OY = 52, 62                   # 图纸原点（左上）

INK, WALL, DIM, KEY, RED, CLEAR = GM.INK, GM.WALL, GM.DIM, GM.KEY, GM.RED, GM.CLEAR
HAIR, BG = GM.HAIR, GM.BG
W_OUT, W_IN = 2, 1

## 房间编号：西→东、北→南。**只有这个进贴图**，名字是 Label 的活。
CODES = {
    "ele": "01", "lobby": "02", "hub": "03", "rest": "04",
    "offw": "05", "mgr": "06", "corw": "07", "stw": "08",
    "fix": "09", "offe": "10", "core": "11", "ste": "12",
}

EPS = 1e-6
STEP = 0.04                       # 外轮廓采样步长（米）
PROBE = 0.05                      # 往墙外探这么远，判断那一侧有没有房间


# ---------------------------------------------------------------- 坐标
def px(v):
    return OX + v * PPM


def py(v):
    return OY + v * PPM


def S(seq):
    return [c * SS for c in seq]


# ---------------------------------------------------------------- 外轮廓
def _inside_any(x, y):
    for rid in G.ROOMS:
        x0, y0, x1, y1 = G.rect(rid)
        if x0 - EPS < x < x1 + EPS and y0 - EPS < y < y1 + EPS:
            return True
    return False


def exterior_runs():
    """哪些墙段是**外墙**（另一侧没有房间）。

    不手写外轮廓多边形 —— 手写的话改一间屋的尺寸就得回来重描一遍，
    而且描错了图上看不出来。这里沿每条边采样，往外探 PROBE 米，
    探到空地就是外墙，连续的采样点并成一段。
    """
    runs = []
    for rid in G.ROOMS:
        x0, y0, x1, y1 = G.rect(rid)
        edges = [
            ("h", y0, x0, x1, (0.0, -PROBE)),      # 上
            ("h", y1, x0, x1, (0.0, +PROBE)),      # 下
            ("v", x0, y0, y1, (-PROBE, 0.0)),      # 左
            ("v", x1, y0, y1, (+PROBE, 0.0)),      # 右
        ]
        for kind, fixed, lo, hi, (dx, dy) in edges:
            n = max(2, int(round((hi - lo) / STEP)))
            run = None
            for i in range(n + 1):
                t = lo + (hi - lo) * i / n
                sx, sy = (t, fixed) if kind == "h" else (fixed, t)
                out = not _inside_any(sx + dx, sy + dy)
                if out and run is None:
                    run = t
                elif not out and run is not None:
                    runs.append((kind, fixed, run, t))
                    run = None
            if run is not None:
                runs.append((kind, fixed, run, hi))
    return runs


# ---------------------------------------------------------------- 线稿
def draw_walls(d):
    # 先把所有房间画成细隔墙
    for rid in G.ROOMS:
        x0, y0, x1, y1 = G.rect(rid)
        d.rectangle(S((px(x0), py(y0), px(x1), py(y1))),
                    outline=INK, width=W_IN * SS)
    # 外墙盖上去，粗一档 —— 线宽层级是建筑制图最基本的语言
    for kind, fixed, lo, hi in exterior_runs():
        if kind == "h":
            d.line(S((px(lo), py(fixed), px(hi), py(fixed))),
                   fill=WALL, width=W_OUT * SS)
        else:
            d.line(S((px(fixed), py(lo), px(fixed), py(hi))),
                   fill=WALL, width=W_OUT * SS)


def punch_doors(d):
    """门 = 干净的缺口，不画门垛（跟 B1 那张一致）。

    **必须在墙全部画完之后**：先挖后画的话会被后画的墙线又糊上。
    """
    pad = (W_OUT + 1) * SS
    for _a, _b, kind, fixed, center, w, _tag in G.doors_resolved():
        h = w / 2.0 * PPM * SS
        if kind == "v":
            x, y = px(fixed) * SS, py(center) * SS
            d.rectangle([x - pad, y - h, x + pad, y + h], fill=CLEAR)
        else:
            x, y = px(center) * SS, py(fixed) * SS
            d.rectangle([x - h, y - pad, x + h, y + pad], fill=CLEAR)


def draw_furniture(d):
    """指北针 + 比例尺。跟 B1 那张同一套画法。"""
    cx, cy, r = W - 46, H - 92, 11
    d.ellipse(S((cx - r, cy - r, cx + r, cy + r)), outline=DIM, width=W_IN * SS)
    d.polygon([(cx * SS, (cy - r + 2) * SS), ((cx - 4) * SS, (cy + 3) * SS),
               ((cx + 4) * SS, (cy + 3) * SS)], fill=KEY)
    x0, y = OX, H - 34                       # 比例尺：5 m
    L = 5 * PPM
    d.line(S((x0, y, x0 + L, y)), fill=DIM, width=W_IN * SS)
    for k in range(6):
        d.line(S((x0 + k * L / 5, y - 4, x0 + k * L / 5, y + 4)),
               fill=DIM, width=W_IN * SS)


def draw_arrival(d):
    """电梯 = 你从这儿上来。整张图只有这一处用锈红，一眼找得到 ——
    跟 B1 那张把值班室标红是同一个用法。"""
    x0, y0, x1, y1 = G.rect("ele")
    d.rectangle(S((px(x0), py(y0), px(x1), py(y1))),
                outline=RED, width=W_OUT * SS)


# ---------------------------------------------------------------- 出图
def build(preview=False):
    big = Image.new("RGBA", (W * SS, H * SS), CLEAR)
    d = ImageDraw.Draw(big)
    draw_walls(d)
    # **到站标记要画在挖门之前。** 画在后面的话，那圈红框会把电梯门又封回去 ——
    # 几何自检看不见这种事（它只管平面图的房间和门，不管画的顺序），
    # 只有下面 verify_render() 那道像素检查抓得到。第一版就是这么翻的车。
    draw_arrival(d)
    punch_doors(d)                 # 开口必须在墙都画完之后
    draw_furniture(d)

    img = big.resize((W, H), Image.LANCZOS)
    if preview:                    # 预览要看得清，垫一块深底
        base = Image.new("RGBA", (W, H), BG + (255,))
        base.alpha_composite(img)
        img = base
    d = ImageDraw.Draw(img)

    # ---- 文字在 1x 上画，保持锐利
    GM.text(d, "2F", OX, 22, px=3, col=KEY)
    GM.text(d, "%d ROOM" % len(G.ROOMS), W - 26, 26, px=1, col=DIM,
            anchor="right")
    GM.text(d, "REV.A", W - 26, 38, px=1, col=DIM, anchor="right")
    GM.text(d, "N", W - 46, H - 74, px=1, col=DIM, anchor="center")
    GM.text(d, "5 M", OX + 5 * PPM / 2, H - 26, px=1, col=DIM, anchor="center")

    # **房间编号不烤进图了**（用户令 2026-08-31：给玩家看的数字全换成文字）。
    #
    # 原来这里画 "01".."12"，px=1 —— 一个字才 5x7 像素，缩到手机上只有
    # 5.6 屏幕像素高，基本看不清；而且是数字，玩家还得回头对照才知道是哪间屋。
    #
    # 现在改成运行时的 Label 出**房间名**（code/floor2/map_labels.gd），
    # 双语、字号是原来的四倍。编号本身留在 `CODES` 里没删 —— 它还是
    # doors.json 的 `code` 字段、以及翻译 key `F2_N<编号>` 的来源。

    if preview:
        f = ImageFont.truetype(CJK, 15)
        for rid, (x0, y0, x1, y1, nm, sub, _z) in G.ROOMS.items():
            cx, cy = (px(x0) + px(x1)) / 2, (py(y0) + py(y1)) / 2
            s = nm + ("・" + sub if sub and sub != "新增" else "")
            b = d.textbbox((0, 0), s, font=f)
            d.text((cx - (b[2] - b[0]) / 2 - b[0], cy + 8), s, font=f,
                   fill=(150, 205, 210))
        GM.text(d, "PREVIEW - NAMES NOT BAKED INTO THE SHIPPED ASSET",
                OX, H - 12, px=1, col=HAIR)

    # CRT 那道后期用的是 gen_map 的模块级 W/H，借用前先把它们改成这张图的尺寸
    GM.W, GM.H = W, H
    return GM.crt(img)


# ---------------------------------------------------------------- 像素复核
## 几何自检（floor2f_geom.check）验的是**平面图**：门有没有落在共墙上、
## 开了之后通不通。它看不见**画的过程**出的岔子 —— 比如某一笔画在挖门之后，
## 把已经挖开的口子又糊上了。这种错在几何上完全成立，只有看渲出来的像素才知道。
##
## 所以这里再验一遍出货那张图（透明底、alpha 就是"有没有墙"）：
##   · 门洞正中那一小段必须是**透明的**（挖通了）
##   · 门洞两侧再往外一点必须是**不透明的**（墙还在，没把整面墙擦掉）
ALPHA_HOLE = 40                   # 低于这个算通
ALPHA_WALL = 90                   # 高于这个算有墙
JAMB_OUT = 0.55                   # 往门外多远处取样验"墙还在"（米）


def verify_no_leak(img):
    """没开门的共墙必须**整条**不透明。

    前两道检查（几何洪水填充 + 每扇门的像素）都只盯着"门"。这一道盯的是
    "不该通的地方"：任何两间共墙的屋子，凡是没登记门的那段墙，逐点采样都得
    有墙。抓的是"某一笔画歪了 / 挖门挖过界 / 房间矩形差了几厘米"这类事故 ——
    这种缝在图上就一两个像素，肉眼扫一百遍也扫不出来。
    """
    a = img.convert("RGBA").split()[3].load()
    bad = []
    ids = list(G.ROOMS)
    # 每对房间的门（可能没有）
    dmap = {}
    for na, nb, kind, fixed, center, w, _t in G.doors_resolved():
        dmap[frozenset((na, nb))] = (center, w)

    def amax(cx, cy, r=2):
        m = 0
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                x, y = int(round(cx)) + dx, int(round(cy)) + dy
                if 0 <= x < W and 0 <= y < H:
                    m = max(m, a[x, y])
        return m

    for i in range(len(ids)):
        for j in range(i + 1, len(ids)):
            na, nb = ids[i], ids[j]
            try:
                kind, fixed, lo, hi = G.shared_wall(na, nb)
            except ValueError:
                continue                      # 不相邻，没墙可验
            door = dmap.get(frozenset((na, nb)))
            t = lo + 0.06
            while t <= hi - 0.06:
                if door is not None and abs(t - door[0]) <= door[1] / 2 + 0.12:
                    t += 0.08                 # 这一段是门，跳过
                    continue
                cx, cy = ((px(fixed), py(t)) if kind == "v"
                          else (px(t), py(fixed)))
                v = amax(cx, cy)
                if v < ALPHA_WALL:
                    bad.append("漏风：%s|%s 的共墙在 %.2f m 处 alpha=%d（该 >=%d）"
                               % (na, nb, t, v, ALPHA_WALL))
                    break
                t += 0.08
    return bad


def verify_render(img):
    a = img.convert("RGBA").split()[3].load()
    bad = []

    def amax(cx, cy, r=2):
        """取样点周围 (2r+1)^2 的最大 alpha —— 抗抗抗锯齿和半像素偏差。"""
        m = 0
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                x, y = int(round(cx)) + dx, int(round(cy)) + dy
                if 0 <= x < W and 0 <= y < H:
                    m = max(m, a[x, y])
        return m

    for na, nb, kind, fixed, center, w, _tag in G.doors_resolved():
        hw = w / 2.0
        # 门洞里取 3 个点，全都得是透明的
        for t in (-0.28, 0.0, 0.28):
            c = center + hw * 2 * t
            cx, cy = ((px(fixed), py(c)) if kind == "v"
                      else (px(c), py(fixed)))
            v = amax(cx, cy)
            if v > ALPHA_HOLE:
                bad.append("门 %s<->%s 没挖通：洞里 alpha=%d（该 <=%d）"
                           % (na, nb, v, ALPHA_HOLE))
                break
        # 门两侧的墙必须还在
        for sgn in (-1, 1):
            c = center + sgn * (hw + JAMB_OUT)
            lo, hi = G.shared_wall(na, nb)[2:]
            if not (lo + 0.05 <= c <= hi - 0.05):
                continue          # 门顶到墙尽头了，外面没墙可验
            cx, cy = ((px(fixed), py(c)) if kind == "v"
                      else (px(c), py(fixed)))
            v = amax(cx, cy)
            if v < ALPHA_WALL:
                bad.append("门 %s<->%s 挖过头：%s 侧 %.2f m 处 alpha=%d（该 >=%d）"
                           % (na, nb, "负" if sgn < 0 else "正", JAMB_OUT,
                              v, ALPHA_WALL))
    return bad


if __name__ == "__main__":
    errs = G.check()
    if errs:
        raise SystemExit("几何自检没过，不出图")

    asset = build(preview=False)
    bad = verify_render(asset) + verify_no_leak(asset)
    if bad:
        print("!! 渲染复核不通过：")
        for b in bad:
            print("   -", b)
        raise SystemExit(1)
    print("渲染复核通过：%d 扇门在图上都是真的通的；没开门的共墙一条缝都没有"
          % len(G.DOORS))

    os.makedirs(os.path.dirname(OUT_ASSET), exist_ok=True)
    asset.save(OUT_ASSET)
    print("->", OUT_ASSET, Image.open(OUT_ASSET).size)

    os.makedirs(os.path.dirname(OUT_PREVIEW), exist_ok=True)
    build(preview=True).save(OUT_PREVIEW)
    print("->", OUT_PREVIEW, Image.open(OUT_PREVIEW).size)
