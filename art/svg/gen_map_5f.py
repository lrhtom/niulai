# -*- coding: utf-8 -*-
"""gen_map_5f.py —— 5F 员工宿舍的**监控地图风格**平面图

    python art/svg/gen_map_5f.py

出三张，跟 3F / 4F 那套一模一样的分工：
    2d/ui/monitor/map_5f.png    界面用：透明线稿，**不烤任何房间名**
    2d/f5/floor5_lit.png        楼层用：**不透明**（暗地面 + 白墙线）
    art/plan/5f_map_preview.png 给人看的：深底 + 中文名 + 分区，方便审图

房间和门来自 `art/script/floor5f_geom.py`（数据）+ `_floorplan.py`（算法）。
这个脚本一行几何都不算，只负责画。

**跟 2F/3F/4F 是同一套制图语言**：配色、点阵字、CRT 后期、线宽层级全部从
`gen_map.py` 拿，PPM 保持 23 —— 四层的图摆在一起，一米就是一米。

## 这一层多画两个符号

    影厅（cine）      圈里一把锁    —— 正式员工才刷得开（geom 的 `PRIV`）
    梦境测试房（dream） 圈里一弯月   —— 牛牛妈在里面（geom 的 `DREAM`）

**画的是图形不是字**：这张图要出货给手机地图，一个中文都不能烤进去
（memory/ui-text-label-i18n）。锁和月亮不需要翻译，扫一眼就知道
"那间进不去"和"那间是睡觉的"。

跟 4F 的补气/充电符号是同一套语法：一样大的圈、不同的内芯，
**不靠颜色区分** —— 宿舍层夜里也是暗的，形状比颜色扛得住。
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(PROJ, "art", "script"))
sys.path.insert(0, HERE)

import floor5f_geom as G          # noqa: E402
import gen_map as GM              # noqa: E402  只借配色 / 点阵字 / CRT

OUT_ASSET = os.path.join(PROJ, "2d", "ui", "monitor", "map_5f.png")
OUT_LIT = os.path.join(PROJ, "2d", "f5", "floor5_lit.png")
OUT_PREVIEW = os.path.join(PROJ, "art", "plan", "5f_map_preview.png")
CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")

W, H = 960, 760
SS = 4                            # 线稿超采样；文字最后在 1x 上画
PPM = 23.0                        # px / m —— **跟 2F/3F/4F 一样，不许改**
OX, OY = 52, 62                   # 图纸原点（左上）

INK, WALL, DIM, KEY, RED, CLEAR = GM.INK, GM.WALL, GM.DIM, GM.KEY, GM.RED, GM.CLEAR
HAIR, BG = GM.HAIR, GM.BG
W_OUT, W_IN = 2, 1

## 楼层版的地面色和墙色。理由跟 4F 一字不差（见 gen_map_4f.py）：
## 跑起来被 CanvasModulate 乘成全黑，这两个值决定的是**被光照亮时**各自有多亮。
FLOOR = (26, 30, 35)
WALL_LIT = (238, 245, 252)
WALL_KEEP = 0.18

## 房间编号：按 ROOMS 的登记顺序（北->南、西->东）。
## 编号本身**不进贴图**，留着是因为它是翻译 key `F5_N<编号>` 的来源。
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

    5F 的轮廓**不是矩形**：西南、东南各有一个 3.6 x 6.4 m 的天井
    （楼梯厅到 y=18.8 就停，南排从 x=3.6 起）。手描一定会漏掉那两个凹口，
    所以照 3F/4F 的老办法：沿每条边采样、往外探 PROBE 米，探到空地就是外墙。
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
    """指北针 + 比例尺。跟 2F / 3F / 4F 同一套画法。"""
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


def _center_px(rid):
    x0, y0, x1, y1 = G.rect(rid)
    return (px(x0) + px(x1)) / 2.0, (py(y0) + py(y1)) / 2.0


def draw_lock(d):
    """权限门画一把**圈里的锁**（用户令 2026-09-04：影厅要正式员工特权）。

    锁体是个小方块、锁梁是半个圆环 —— 缩到 1x 只有 18 px 也还认得出，
    因为"上面一个拱、下面一个方"这个剪影很难跟别的符号搞混。
    """
    for rid in G.PRIV:
        cx, cy = _center_px(rid)
        r = 9.0
        d.ellipse(S((cx - r, cy - r, cx + r, cy + r)), outline=KEY,
                  width=W_IN * SS)
        # 锁梁：半圆弧，开口朝下
        d.arc(S((cx - 3.2, cy - 5.6, cx + 3.2, cy + 0.8)), 180, 360,
              fill=KEY, width=W_IN * SS)
        # 锁体：实心小方块（这么小，描边会糊成一团，填实反而清楚）
        d.rectangle(S((cx - 4.0, cy - 0.6, cx + 4.0, cy + 5.0)), fill=KEY)


def draw_dream(d):
    """梦境测试房画一**弯月**（用户令 2026-09-04：牛牛妈在里面，会造梦）。

    月牙 = 两个圆相减：外圆用琥珀画满，再用背景色的偏心圆咬掉一口。
    **不能用透明色咬** —— 这张图是 RGBA、要出货给手机地图叠在楼层上，
    咬出来的洞会连底下的地面一起透掉，读作"这儿有个窟窿"。
    咬的时候直接填 CLEAR 是对的：外面那个圈本来就画在透明底上，
    月牙自己就是一块实心琥珀，咬掉的部分回到透明 —— 正是想要的。
    """
    rid = G.DREAM["room"]
    if rid not in G.ROOMS:
        return
    cx, cy = _center_px(rid)
    r = 9.0
    d.ellipse(S((cx - r, cy - r, cx + r, cy + r)), outline=KEY,
              width=W_IN * SS)
    rr = 5.6
    d.ellipse(S((cx - rr, cy - rr, cx + rr, cy + rr)), fill=KEY)
    d.ellipse(S((cx - rr + 2.6, cy - rr - 0.6, cx + rr + 2.6, cy + rr - 0.6)),
              fill=CLEAR)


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
    # **到站标记要画在挖门之前**，画在后面那圈红框会把电梯门又封回去
    # （2F 第一版就是这么翻的车，只有 verify_render 抓得到）。
    draw_arrival(d)
    punch_doors(d)
    draw_lock(d)
    draw_dream(d)
    draw_furniture(d)

    img = big.resize((W, H), Image.LANCZOS)
    if preview:
        base = Image.new("RGBA", (W, H), BG + (255,))
        base.alpha_composite(img)
        img = base
    d = ImageDraw.Draw(img)

    GM.text(d, "5F", OX, 22, px=3, col=KEY)
    GM.text(d, "%d ROOM" % len(G.ROOMS), W - 26, 26, px=1, col=DIM, anchor="right")
    GM.text(d, "REV.A", W - 26, 38, px=1, col=DIM, anchor="right")
    GM.text(d, "N", W - 46, H - 74, px=1, col=DIM, anchor="center")
    GM.text(d, "5 M", OX + 5 * PPM / 2, H - 26, px=1, col=DIM, anchor="center")

    if preview:
        fz = ImageFont.truetype(CJK, 22)
        # 名字要**塞进屋子里**：电梯井只有 3.0 m 宽、楼梯厅 3.6 m，
        # 15 号字的「梦境测试房・505」比屋子还长，压在墙上就没法审了。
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
        for label, rid in (("寝 室 区", "d01"), ("腾 出 来 的 两 间", "cine")):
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

    抓的是"挖门挖过界 / 房间矩形差了几厘米"这类事故 ——
    这种缝在图上就一两个像素，肉眼扫一百遍也扫不出来。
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
    """平面必须整个落在画布里，而且不许压到比例尺。"""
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
    print("->", OUT_LIT, lit.size, "（不透明，给 5F 用）")
