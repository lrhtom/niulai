# -*- coding: utf-8 -*-
"""gen_map_4f.py —— 4F 玩偶总装车间（低氧车间）的**监控地图风格**平面图

    python art/svg/gen_map_4f.py

出三张，跟 3F 那套一模一样的分工：
    2d/ui/monitor/map_4f.png    界面用：透明线稿，**不烤任何房间名**
    2d/f4/floor4_lit.png        楼层用：**不透明**（暗地面 + 白墙线）
    art/plan/4f_map_preview.png 给人看的：深底 + 中文名 + 分区，方便审图

为什么要那张不透明的、墙为什么是白的、PPM 为什么钉死 23 —— 理由跟 3F
一字不差，见 `gen_map_3f.py` 的文件头。4F 同样是**摸黑层**（闪光灯），
只是把 3F 的音波换成了灯锥，对贴图的要求完全一样。

房间和门来自 `art/script/floor4f_geom.py`（数据）+ `_floorplan.py`（算法）。
这个脚本一行几何都不算，只负责画。

**跟 2F/3F 是同一套制图语言**：配色、点阵字、CRT 后期、线宽层级全部从
`gen_map.py` 拿，PPM 保持 23 —— 三层的图摆在一起，一米就是一米。
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(PROJ, "art", "script"))
sys.path.insert(0, HERE)

import floor4f_geom as G          # noqa: E402
import gen_map as GM              # noqa: E402  只借配色 / 点阵字 / CRT

OUT_ASSET = os.path.join(PROJ, "2d", "ui", "monitor", "map_4f.png")
OUT_LIT = os.path.join(PROJ, "2d", "f4", "floor4_lit.png")
OUT_PREVIEW = os.path.join(PROJ, "art", "plan", "4f_map_preview.png")
CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")

W, H = 960, 760
SS = 4                            # 线稿超采样；文字最后在 1x 上画
PPM = 23.0                        # px / m —— **跟 2F 一样，不许改**
OX, OY = 52, 62                   # 图纸原点（左上）

INK, WALL, DIM, KEY, RED, CLEAR = GM.INK, GM.WALL, GM.DIM, GM.KEY, GM.RED, GM.CLEAR
HAIR, BG = GM.HAIR, GM.BG
W_OUT, W_IN = 2, 1

## 楼层版的地面色和墙色。**都不是它们看起来的颜色** —— 跑起来被
## CanvasModulate 乘成全黑，这两个值决定的是**被音波照亮时**各自有多亮。
##
## 地面压得比界面版暗、墙拉到接近纯白，两者拉开档次，白光一照墙才"发光"。
## 地面完全填 0 是不行的：0 乘任何光还是 0，那样只剩几条白线飘在虚空里，
## 读不出房间的形状。
FLOOR = (26, 30, 35)
WALL_LIT = (238, 245, 252)
## 墙线保留多少原色（0 = 纯白，1 = 完全用界面版那套青蓝/锈红）。
## 留一点点是为了让电梯那圈红还看得出是红的。
WALL_KEEP = 0.18

## 房间编号：按 ROOMS 的登记顺序（北->南、西->东）。
## 编号本身**不进贴图**（连 2F 都不烤了），留着是因为它是翻译 key
## `F4_N<编号>` 的来源。
CODES = {rid: "%02d" % (i + 1) for i, rid in enumerate(G.ROOMS)}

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

    不手写外轮廓多边形 —— 3F 是塔楼 + 连廊 + 厂房三块拼的，轮廓有十几处
    凹凸，手描一定会错，而且错了图上看不出来。这里沿每条边采样、往外探
    PROBE 米，探到空地就是外墙，连续的采样点并成一段。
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
    """门 = 干净的缺口，不画门垛。**必须在墙全部画完之后。**"""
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
    """指北针 + 比例尺。跟 2F / B1 同一套画法。"""
    cx, cy, r = W - 46, H - 92, 11
    d.ellipse(S((cx - r, cy - r, cx + r, cy + r)), outline=DIM, width=W_IN * SS)
    d.polygon([(cx * SS, (cy - r + 2) * SS), ((cx - 4) * SS, (cy + 3) * SS),
               ((cx + 4) * SS, (cy + 3) * SS)], fill=KEY)
    x0, y = OX, H - 34                       # 比例尺：5 m，跟 2F 同一档
    L = 5 * PPM
    d.line(S((x0, y, x0 + L, y)), fill=DIM, width=W_IN * SS)
    for k in range(6):
        d.line(S((x0 + k * L / 5, y - 4, x0 + k * L / 5, y + 4)),
               fill=DIM, width=W_IN * SS)


def draw_o2(d):
    """三个补气点各画一个**圈里加个十字**（用户令 2026-09-04：氧气能在指定房间续）。

    画的是**图形不是字**：这张图要出货给手机地图，一个中文都不能烤进去
    （memory/ui-text-label-i18n）。圈+十字是全球通用的"补给点"符号，
    不需要翻译，而且跟电梯那圈锈红一样，玩家扫一眼就知道该往哪儿跑。

    2026-09-04 二改（用户令「半瓶氧气房间可以取消了」）之后**只剩一个点**，
    所以不再分档 —— 圈的大小跟充电点一样，两者的区别只在内芯（十字 / 闪电）。

    位置取房间中心。氧气室 10.5 x 6.0 m，9 px 的圈离墙远得很，
    碰不到 verify_no_leak 采样的那些墙线。
    """
    for rid in G.O2:
        x0, y0, x1, y1 = G.rect(rid)
        cx, cy = (px(x0) + px(x1)) / 2.0, (py(y0) + py(y1)) / 2.0
        r = 9.0
        d.ellipse(S((cx - r, cy - r, cx + r, cy + r)), outline=KEY,
                  width=W_IN * SS)
        k = r - 3.5
        d.line(S((cx - k, cy, cx + k, cy)), fill=KEY, width=W_IN * SS)
        d.line(S((cx, cy - k, cx, cy + k)), fill=KEY, width=W_IN * SS)


def draw_power(d):
    """充电点画一个**圈里的闪电**（用户令 2026-09-04：「标记 充电房和氧气室位置」）。

    跟补气点那个「圈+十字」是**一对**：同样的圈、不同的内芯 ——
    这跟屋里那两件设备的关系一模一样（氧气箱上是白十字，充电柜上是白闪电），
    所以地图上认得的符号，走进屋里还认得。

    **不靠颜色区分**（两个都是琥珀）：整层是黑的，只有闪光灯那一下能看清，
    爆闪的高光会把颜色冲淡，形状不会。
    """
    for rid in G.POWER:
        x0, y0, x1, y1 = G.rect(rid)
        cx, cy = (px(x0) + px(x1)) / 2.0, (py(y0) + py(y1)) / 2.0
        r = 9.0
        d.ellipse(S((cx - r, cy - r, cx + r, cy + r)), outline=KEY,
                  width=W_IN * SS)
        # Z 形折线 = 闪电。**画成折线不画成面** —— 这张图 1x 只有 960 px 宽，
        # 一个 18 px 的实心闪电缩下去就是一坨；折线缩下去仍然是闪电。
        d.line(S((cx + 2.8, cy - 5.4, cx - 1.9, cy - 0.2,
                  cx + 1.9, cy + 0.2, cx - 2.8, cy + 5.4)),
               fill=KEY, width=W_IN * SS, joint="curve")


def draw_arrival(d):
    """电梯 = 你从这儿上来。**整张图只有这一处用锈红**，一眼找得到。"""
    x0, y0, x1, y1 = G.rect("ele")
    d.rectangle(S((px(x0), py(y0), px(x1), py(y1))),
                outline=RED, width=W_OUT * SS)


# ---------------------------------------------------------------- 出图
def build(preview=False):
    big = Image.new("RGBA", (W * SS, H * SS), CLEAR)
    d = ImageDraw.Draw(big)
    draw_walls(d)
    # **到站标记要画在挖门之前**，画在后面那圈红框会把电梯门又封回去。
    # 几何自检看不见这种事（它只管平面图，不管画的顺序），
    # 只有下面 verify_render() 那道像素检查抓得到 —— 2F 第一版就是这么翻的车。
    draw_arrival(d)
    punch_doors(d)
    draw_o2(d)
    draw_power(d)
    draw_furniture(d)

    img = big.resize((W, H), Image.LANCZOS)
    if preview:
        base = Image.new("RGBA", (W, H), BG + (255,))
        base.alpha_composite(img)
        img = base
    d = ImageDraw.Draw(img)

    GM.text(d, "4F", OX, 22, px=3, col=KEY)
    GM.text(d, "%d ROOM" % len(G.ROOMS), W - 26, 26, px=1, col=DIM, anchor="right")
    GM.text(d, "REV.A", W - 26, 38, px=1, col=DIM, anchor="right")
    GM.text(d, "N", W - 46, H - 74, px=1, col=DIM, anchor="center")
    GM.text(d, "5 M", OX + 5 * PPM / 2, H - 26, px=1, col=DIM, anchor="center")

    if preview:
        fz = ImageFont.truetype(CJK, 22)
        # 名字要**塞进屋子里**：4F 有 3.0 m 宽的货梯井和 3.6 m 的楼梯间，
        # 15 号字的「氧气充填站・满瓶」比屋子还长，压在墙上就没法审了。
        # 先掉副标题、再逐档缩字号，直到装得下（最小 9 号）。
        cache = {}

        def _font(sz):
            if sz not in cache:
                cache[sz] = ImageFont.truetype(CJK, sz)
            return cache[sz]

        for rid, room in G.ROOMS.items():
            x0, y0, x1, y1, nm, sub = room[0], room[1], room[2], room[3], room[4], room[5]
            cx, cy = (px(x0) + px(x1)) / 2, (py(y0) + py(y1)) / 2
            room_w = (px(x1) - px(x0)) - 10
            best = None
            for txt in ([nm + "・" + sub, nm] if sub else [nm]):
                for sz in (15, 13, 11, 9):
                    fo = _font(sz)
                    bb = d.textbbox((0, 0), txt, font=fo)
                    if bb[2] - bb[0] <= room_w:
                        best = (txt, fo, bb)
                        break
                if best:
                    break
            if best is None:                     # 屋子实在太窄，用最小号硬放
                fo = _font(9)
                best = (nm, fo, d.textbbox((0, 0), nm, font=fo))
            txt, fo, bb = best
            d.text((cx - (bb[2] - bb[0]) / 2 - bb[0], cy + 8), txt, font=fo,
                   fill=(150, 205, 210))
        # 分区标题**只在预览里**：出货那张一个中文都不能烤
        for label, rid in (("总 装 线", "rack1"), ("喷 涂 烘 道", "cell1")):
            x0, y0, x1, y1 = G.rect(rid)
            d.text((px(x0) + 16, py(y0) + 12), label, font=fz, fill=(90, 130, 135))
        GM.text(d, "PREVIEW - NAMES NOT BAKED INTO THE SHIPPED ASSET",
                OX, H - 12, px=1, col=HAIR)

    GM.W, GM.H = W, H          # CRT 后期用的是 gen_map 的模块级 W/H
    return GM.crt(img)


# ---------------------------------------------------------------- 像素复核
ALPHA_HOLE = 40                   # 低于这个算通
ALPHA_WALL = 90                   # 高于这个算有墙
JAMB_OUT = 0.55                   # 往门外多远处取样验"墙还在"（米）


def _amax(a, cx, cy, r=2):
    """取样点周围 (2r+1)^2 的最大 alpha —— 抗抗锯齿和半像素偏差。"""
    m = 0
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            x, y = int(round(cx)) + dx, int(round(cy)) + dy
            if 0 <= x < W and 0 <= y < H:
                m = max(m, a[x, y])
    return m


def verify_render(img):
    """每扇门：洞里必须透、两侧的墙必须还在。"""
    a = img.convert("RGBA").split()[3].load()
    bad = []
    for na, nb, kind, fixed, center, w, _tag in G.doors_resolved():
        hw = w / 2.0
        for t in (-0.28, 0.0, 0.28):
            c = center + hw * 2 * t
            cx, cy = ((px(fixed), py(c)) if kind == "v" else (px(c), py(fixed)))
            v = _amax(a, cx, cy)
            if v > ALPHA_HOLE:
                bad.append("门 %s<->%s 没挖通：洞里 alpha=%d（该 <=%d）"
                           % (na, nb, v, ALPHA_HOLE))
                break
        for sgn in (-1, 1):
            c = center + sgn * (hw + JAMB_OUT)
            lo, hi = G.shared_wall(na, nb)[2:]
            if not (lo + 0.05 <= c <= hi - 0.05):
                continue
            cx, cy = ((px(fixed), py(c)) if kind == "v" else (px(c), py(fixed)))
            v = _amax(a, cx, cy)
            if v < ALPHA_WALL:
                bad.append("门 %s<->%s 挖过头：%s 侧 %.2f m 处 alpha=%d（该 >=%d）"
                           % (na, nb, "负" if sgn < 0 else "正", JAMB_OUT,
                              v, ALPHA_WALL))
    return bad


def verify_no_leak(img):
    """没开门的共墙必须**整条**不透明。

    前两道检查都只盯着"门"。这一道盯的是"不该通的地方"：任何两间共墙的屋子，
    没登记门的那段墙逐点采样都得有墙。抓的是"挖门挖过界 / 房间矩形差了几厘米"
    这类事故 —— 这种缝在图上就一两个像素，肉眼扫一百遍也扫不出来。
    """
    a = img.convert("RGBA").split()[3].load()
    bad = []
    ids = list(G.ROOMS)
    dmap = {}
    for na, nb, kind, fixed, center, w, _t in G.doors_resolved():
        dmap[frozenset((na, nb))] = (center, w)

    for i in range(len(ids)):
        for j in range(i + 1, len(ids)):
            na, nb = ids[i], ids[j]
            try:
                kind, fixed, lo, hi = G.shared_wall(na, nb)
            except ValueError:
                continue
            door = dmap.get(frozenset((na, nb)))
            t = lo + 0.06
            while t <= hi - 0.06:
                if door is not None and abs(t - door[0]) <= door[1] / 2 + 0.12:
                    t += 0.08
                    continue
                cx, cy = ((px(fixed), py(t)) if kind == "v" else (px(t), py(fixed)))
                v = _amax(a, cx, cy)
                if v < ALPHA_WALL:
                    bad.append("漏风：%s|%s 的共墙在 %.2f m 处 alpha=%d（该 >=%d）"
                               % (na, nb, t, v, ALPHA_WALL))
                    break
                t += 0.08
    return bad


def verify_fits():
    """平面必须整个落在画布里，而且不许压到比例尺。

    画布是手填的常量，房间表一改就可能顶出去 —— 顶出去的部分会被**静静裁掉**，
    出图不报错，只是少了一角。
    """
    bad = []
    tw, th = G.extent()
    x1, y1 = px(tw), py(th)
    if x1 > W - 8:
        bad.append("平面右边到 %.0f px，画布只有 %d（右边被裁）" % (x1, W))
    if y1 > H - 8:
        bad.append("平面下边到 %.0f px，画布只有 %d（下边被裁）" % (y1, H))
    if y1 > H - 34 - 10:
        bad.append("平面下边 %.0f px 压到了比例尺（在 %d）" % (y1, H - 34))
    return bad


if __name__ == "__main__":
    if G.check():
        raise SystemExit("几何自检没过，不出图")
    bad = verify_fits()
    if bad:
        for b in bad:
            print("   -", b)
        raise SystemExit("画布装不下，不出图")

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

    # ---- 楼层用的不透明版：暗地面 + 白墙线
    # 把线稿的颜色往白里推（保留 WALL_KEEP 的原色），alpha 不动，
    # 再压在暗地上。这样"墙"和"地"在亮度上拉开，白光一照墙就跳出来。
    lit = Image.new("RGBA", (W, H), FLOOR + (255,))
    src = asset.convert("RGBA")
    px_src = src.load()
    for yy in range(H):
        for xx in range(W):
            r, g, b, a = px_src[xx, yy]
            if a == 0:
                continue
            px_src[xx, yy] = (
                int(r * WALL_KEEP + WALL_LIT[0] * (1 - WALL_KEEP)),
                int(g * WALL_KEEP + WALL_LIT[1] * (1 - WALL_KEEP)),
                int(b * WALL_KEEP + WALL_LIT[2] * (1 - WALL_KEEP)), a)
    lit.alpha_composite(src)
    os.makedirs(os.path.dirname(OUT_LIT), exist_ok=True)
    lit.save(OUT_LIT)
    a = lit.split()[3]
    if a.getextrema()[0] != 255:
        raise SystemExit("楼层版不是全不透明 —— 那样光还是照不亮")
    print("->", OUT_LIT, lit.size, "（不透明，给 4F 摸黑层用）")
