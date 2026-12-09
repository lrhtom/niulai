# -*- coding: utf-8 -*-
"""
Midnight at Marlow's —— 「玩具熊五夜后宫」类游戏全套 2D 素材生成器

* 全部美术均由本脚本程序化绘制，为原创设计，不含任何现有商业作品的角色/商标。
* 运行:  python texture/_gen_horror_assets.py
* 输出:  texture/<folder>/<name>.svg  (矢量源)  +  <name>.png (Godot 直接使用)
         texture/manifest.json                  (素材清单，供代码索引)

依赖: pip install resvg-py pillow numpy
"""
import io, json, math, os, random, re, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SCR_W, SCR_H = 1280, 720          # 游戏基准分辨率
OFF_W, OFF_H = 2048, 960          # 办公室全景图（可左右 + 上下平移）
# 2026-08-30 从 720 加高。**办公室的成品图现在是 Blender 渲的**
# （art/script/build_office.py + render_office.py + post_office.py），
# 这里这套矢量版早已不进游戏；改这个数只是为了万一有人重跑这个脚本，
# 出来的图尺寸不会跟 2d/office/ 里那批 Blender 成品打架。

# ============================================================================
#  调色板 —— 暗色霉旧披萨店
# ============================================================================
INK    = "#06070b"; NIGHT  = "#0d0f16"; SHADOW = "#12131c"
WALL_D = "#20182a"; WALL   = "#2e2340"; WALL_L = "#3d2f4f"
STRIPE = "#5a3550"; STRIPE2 = "#3a2340"
FLOOR1 = "#2a2233"; FLOOR2 = "#191424"; FLOOR3 = "#3a3046"
CARPET = "#4a1d2c"; CARPET2 = "#5f2637"
WOOD   = "#4a3226"; WOOD_D = "#2e1f18"; WOOD_L = "#65432f"
METAL  = "#4e5764"; METAL_L = "#818d9d"; METAL_D = "#2b313b"
GLASS  = "#1a2630"
RED    = "#a41f36"; RED_D  = "#6b1123"; BLOOD  = "#4d0c18"
GOLD   = "#d8ad4a"; GOLD_D = "#9a7626"; AMBER  = "#e9a13b"
CREAM  = "#e8dcc0"; PAPER  = "#cbbf9e"
CYAN   = "#7fd6c6"; CYAN_D = "#2c5f5c"; GREEN  = "#79c46a"; GREEN_D = "#2f5a34"
EYEW   = "#f3ece0"; EYEG   = "#ffd68a"; EYER   = "#ff6a6a"
WHITE  = "#f4f2ea"; GREY   = "#9aa0a8"; GREY_D = "#5a606a"

# 角色配色（原创五人组）
C_BEAR = dict(key="marlow", cn="玛洛熊",   species="bear",
              fur="#a9702f", fur_l="#c78d47", fur_d="#6b4519", belly="#d8b487",
              acc=RED, acc2=GOLD)
C_CAT  = dict(key="cinder", cn="烬猫",     species="cat",
              fur="#8c3a46", fur_l="#ab5461", fur_d="#5a2028", belly="#d9b1a0",
              acc="#2f6b78", acc2=CREAM)
C_FROG = dict(key="puddle", cn="噗哒蛙",   species="frog",
              fur="#3f7a4a", fur_l="#57a061", fur_d="#234a2c", belly="#cfd8a0",
              acc=AMBER, acc2="#2b3a2c")
C_OWL  = dict(key="ollie",  cn="奥利鸮",   species="owl",
              fur="#2f6b78", fur_l="#448d99", fur_d="#1a444e", belly="#c9c0a4",
              acc=GOLD, acc2="#22343a")
C_HOLL = dict(key="hollow", cn="空壳玛洛", species="bear",
              fur="#8a7a3c", fur_l="#a89452", fur_d="#544a22", belly="#b0a377",
              acc="#6b6030", acc2="#8a7a3c")

CAST = [C_BEAR, C_CAT, C_FROG, C_OWL, C_HOLL]

# ============================================================================
#  基础工具
# ============================================================================
A   = {}   # "folder/name" -> (w, h, svg_text)
PNG = {}   # "folder/name" -> (w, h, callable(w,h)->PIL.Image)   纯程序化位图


def svg_doc(w, h, body, defs=""):
    d = "<defs>" + defs + "</defs>\n" if defs else ""
    return ('<svg xmlns="http://www.w3.org/2000/svg" '
            f'width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n{d}{body}\n</svg>\n')


def add(key, w, h, body, defs=""):
    A[key] = (w, h, svg_doc(w, h, body, defs))


def addpng(key, w, h, fn):
    PNG[key] = (w, h, fn)


def P(seq):
    return " ".join(f"{x:.2f},{y:.2f}" for x, y in seq)


def poly(seq, fill, extra=""):
    return f'<polygon points="{P(seq)}" fill="{fill}" {extra}/>'


def rect(x, y, w, h, fill, rx=0, extra=""):
    r = f' rx="{rx}"' if rx else ""
    return (f'<rect x="{x:.2f}" y="{y:.2f}" width="{w:.2f}" height="{h:.2f}"'
            f'{r} fill="{fill}" {extra}/>')


def circ(cx, cy, r, fill, extra=""):
    return f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{r:.2f}" fill="{fill}" {extra}/>'


def ell(cx, cy, rx, ry, fill, extra=""):
    return (f'<ellipse cx="{cx:.2f}" cy="{cy:.2f}" rx="{rx:.2f}" ry="{ry:.2f}" '
            f'fill="{fill}" {extra}/>')


def path(d, fill="none", extra=""):
    return f'<path d="{d}" fill="{fill}" {extra}/>'


def line(x1, y1, x2, y2, stroke, w=2, extra=""):
    return (f'<line x1="{x1:.2f}" y1="{y1:.2f}" x2="{x2:.2f}" y2="{y2:.2f}" '
            f'stroke="{stroke}" stroke-width="{w}" {extra}/>')


def g(body, extra=""):
    return f"<g {extra}>{body}</g>"


def lerp(a, b, t):
    return a + (b - a) * t


def lerp2(p, q, t):
    return (lerp(p[0], q[0], t), lerp(p[1], q[1], t))


def ngon(cx, cy, r, n, start=-90.0):
    return [(cx + r * math.cos(math.radians(start + i * 360.0 / n)),
             cy + r * math.sin(math.radians(start + i * 360.0 / n))) for i in range(n)]


def star(cx, cy, ro, ri, n=5, start=-90.0):
    out = []
    for i in range(n * 2):
        r = ro if i % 2 == 0 else ri
        a = math.radians(start + i * 180.0 / n)
        out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return out


def rgrad(gid, stops, cx="50%", cy="50%", r="50%"):
    s = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
    return f'<radialGradient id="{gid}" cx="{cx}" cy="{cy}" r="{r}">{s}</radialGradient>'


def lgrad(gid, stops, x1="0%", y1="0%", x2="0%", y2="100%"):
    s = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
    return f'<linearGradient id="{gid}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{s}</linearGradient>'


def blurf(fid, sd):
    return (f'<filter id="{fid}" x="-60%" y="-60%" width="220%" height="220%">'
            f'<feGaussianBlur stdDeviation="{sd}"/></filter>')


def dark_defs(prefix="d"):
    """房间通用 defs：地板反光、四角暗角、灯泡辉光。"""
    return "".join([
        lgrad(prefix + "_floor", [(0, INK, 0.75), (0.55, INK, 0.25), (1, INK, 0.0)],
              y1="100%", y2="0%"),
        rgrad(prefix + "_vig", [(0.45, "#000000", 0.0), (0.78, "#000000", 0.45),
                                (1, "#000000", 0.92)]),
        rgrad(prefix + "_lamp", [(0, EYEG, 0.55), (0.4, AMBER, 0.22), (1, AMBER, 0.0)]),
        rgrad(prefix + "_glow", [(0, EYEG, 0.9), (1, EYEG, 0.0)]),
        blurf(prefix + "_b3", 3),
        blurf(prefix + "_b8", 8),
    ])


# ============================================================================
#  一点透视房间引擎
# ============================================================================
class Room:
    """一点透视房间：屏幕四角 + 后墙矩形 -> 天花板 / 地板 / 左右墙 四个梯形。"""

    def __init__(self, w, h, bw=0.44, bh=0.46, cx=0.5, cy=0.52):
        self.w, self.h = w, h
        bx, by = w * bw, h * bh
        self.x0 = w * cx - bx / 2.0
        self.x1 = w * cx + bx / 2.0
        self.y0 = h * cy - by / 2.0
        self.y1 = h * cy + by / 2.0
        self.vp = (w * cx, h * cy)

    @property
    def back(self):
        return (self.x0, self.y0, self.x1 - self.x0, self.y1 - self.y0)

    @property
    def floor_quad(self):
        return [(0, self.h), (self.w, self.h), (self.x1, self.y1), (self.x0, self.y1)]

    @property
    def ceil_quad(self):
        return [(0, 0), (self.w, 0), (self.x1, self.y0), (self.x0, self.y0)]

    @property
    def lwall_quad(self):
        return [(0, 0), (self.x0, self.y0), (self.x0, self.y1), (0, self.h)]

    @property
    def rwall_quad(self):
        return [(self.w, 0), (self.x1, self.y0), (self.x1, self.y1), (self.w, self.h)]

    @staticmethod
    def depth(t, k=3.0):
        """t=0 屏幕前沿, t=1 后墙；有理插值模拟透视压缩。"""
        return 1.0 if t >= 1.0 else t / (t + k * (1.0 - t))

    def floor_pt(self, u, t):
        d = self.depth(t)
        left = lerp2((0, self.h), (self.x0, self.y1), d)
        right = lerp2((self.w, self.h), (self.x1, self.y1), d)
        return lerp2(left, right, u)

    def ceil_pt(self, u, t):
        d = self.depth(t)
        left = lerp2((0, 0), (self.x0, self.y0), d)
        right = lerp2((self.w, 0), (self.x1, self.y0), d)
        return lerp2(left, right, u)

    def wall_pt(self, side, t, v):
        """侧墙上一点。side=-1 左 / +1 右；t 纵深 0..1；v 0=天花板 1=地板。"""
        d = self.depth(t)
        if side < 0:
            top = lerp2((0, 0), (self.x0, self.y0), d)
            bot = lerp2((0, self.h), (self.x0, self.y1), d)
        else:
            top = lerp2((self.w, 0), (self.x1, self.y0), d)
            bot = lerp2((self.w, self.h), (self.x1, self.y1), d)
        return lerp2(top, bot, v)

    # ---------- 装饰 ----------
    def floor_checker(self, c1, c2, cols=10, rows=8, t0=0.0, t1=1.0):
        out = []
        for r in range(rows):
            ta, tb = lerp(t0, t1, r / rows), lerp(t0, t1, (r + 1) / rows)
            for c in range(cols):
                ua, ub = c / cols, (c + 1) / cols
                q = [self.floor_pt(ua, ta), self.floor_pt(ub, ta),
                     self.floor_pt(ub, tb), self.floor_pt(ua, tb)]
                out.append(poly(q, c1 if (r + c) % 2 == 0 else c2))
        return "".join(out)

    def wall_band(self, va, vb, col, opacity=1.0):
        """三面墙环绕的水平色带；va/vb 为墙面高度比例 (0=天花板, 1=地面)。"""
        out = []
        by0 = lerp(self.y0, self.y1, va)
        by1 = lerp(self.y0, self.y1, vb)
        out.append(rect(self.x0, by0, self.x1 - self.x0, by1 - by0, col,
                        extra=f'opacity="{opacity}"'))
        for side in (-1, 1):
            q = [self.wall_pt(side, 1, va), self.wall_pt(side, 0, va),
                 self.wall_pt(side, 0, vb), self.wall_pt(side, 1, vb)]
            out.append(poly(q, col, extra=f'opacity="{opacity}"'))
        return "".join(out)

    def wall_stripes(self, col, n=9, wfrac=0.45, va=0.0, vb=1.0, opacity=0.5):
        """后墙 + 侧墙的竖条纹（老派披萨店墙纸）。"""
        out = []
        by0, by1 = lerp(self.y0, self.y1, va), lerp(self.y0, self.y1, vb)
        bw = (self.x1 - self.x0) / n
        for i in range(n):
            if i % 2:
                continue
            out.append(rect(self.x0 + i * bw, by0, bw * wfrac * 2, by1 - by0, col,
                            extra=f'opacity="{opacity}"'))
        for side in (-1, 1):
            for i in range(6):
                t = i / 6.0
                t2 = min(t + 0.5 / 6.0, 0.999)
                q = [self.wall_pt(side, t, va), self.wall_pt(side, t2, va),
                     self.wall_pt(side, t2, vb), self.wall_pt(side, t, vb)]
                out.append(poly(q, col, extra=f'opacity="{opacity * 0.75}"'))
        return "".join(out)

    def corner_lines(self, col=INK, w=3, op=0.5):
        e = f'opacity="{op}" stroke-linecap="square"'
        bx, by, bw, bh = self.back
        return "".join([
            line(0, 0, self.x0, self.y0, col, w, e),
            line(self.w, 0, self.x1, self.y0, col, w, e),
            line(0, self.h, self.x0, self.y1, col, w, e),
            line(self.w, self.h, self.x1, self.y1, col, w, e),
            f'<rect x="{bx}" y="{by}" width="{bw}" height="{bh}" fill="none" '
            f'stroke="{col}" stroke-width="{w}" opacity="{op}"/>',
        ])

    def base(self, wall=WALL, wall_l=WALL_L, wall_d=WALL_D,
             f1=FLOOR1, f2=FLOOR2, ceil=NIGHT, checker=True):
        out = [rect(0, 0, self.w, self.h, wall_d)]
        out.append(poly(self.ceil_quad, ceil))
        out.append(poly(self.lwall_quad, wall_d))
        out.append(poly(self.rwall_quad, wall))
        out.append(rect(*self.back, wall_l))
        out.append(self.floor_checker(f1, f2) if checker else poly(self.floor_quad, f1))
        return "".join(out)


# ============================================================================
#  摆件库 —— 每个都以「底部中心」为原点绘制，用 at() 摆放
# ============================================================================
def at(body, x, y, s=1.0, flip=False, rot=0.0, op=1.0):
    t = f"translate({x:.2f},{y:.2f})"
    if rot:
        t += f" rotate({rot:.2f})"
    t += f" scale({-s if flip else s:.4f},{s:.4f})"
    o = f' opacity="{op}"' if op < 1.0 else ""
    return f'<g transform="{t}"{o}>{body}</g>'


def pr_table(r=70, cloth=CARPET2, top=WOOD):
    """派对圆桌（俯视略压扁）。"""
    return "".join([
        ell(0, -6, r * 1.05, r * 0.22, INK, 'opacity="0.55"'),      # 地面阴影
        rect(-8, -74, 16, 70, WOOD_D, 3),                            # 桌腿
        ell(0, -74, r, r * 0.30, cloth),                             # 桌布边
        poly([(-r, -74), (r, -74), (r * 0.82, -96), (-r * 0.82, -96)], cloth),
        ell(0, -96, r * 0.82, r * 0.26, top),
        ell(0, -98, r * 0.62, r * 0.17, WOOD_L, 'opacity="0.5"'),
    ])


def pr_chair(back=True, col=RED_D):
    return "".join([
        ell(0, -3, 26, 7, INK, 'opacity="0.5"'),
        rect(-19, -34, 6, 32, WOOD_D, 2), rect(13, -34, 6, 32, WOOD_D, 2),
        rect(-22, -40, 44, 8, col, 3),
        rect(-20, -78, 40, 40, col, 5) if back else "",
        rect(-14, -70, 28, 24, INK, 3, 'opacity="0.35"') if back else "",
    ])


def pr_box(w=60, h=48, col="#5b4630"):
    return "".join([
        ell(0, -2, w * 0.62, 8, INK, 'opacity="0.5"'),
        rect(-w / 2, -h, w, h, col, 2),
        rect(-w / 2, -h, w, h * 0.22, "#6d5439", 2),
        line(0, -h, 0, 0, WOOD_D, 3),
        rect(-w * 0.32, -h * 0.62, w * 0.64, h * 0.2, PAPER, 1, 'opacity="0.35"'),
    ])


def pr_crate_stack():
    return pr_box(70, 52) + at(pr_box(54, 40), 6, -52, 1.0) + at(pr_box(46, 34), -14, -92, 1.0)


def pr_arcade(scr=CYAN_D):
    return "".join([
        ell(0, -4, 46, 10, INK, 'opacity="0.55"'),
        rect(-40, -178, 80, 176, "#2b2f45", 6),
        rect(-40, -178, 80, 60, "#1b1f30", 6),
        rect(-31, -168, 62, 44, scr, 3),
        rect(-31, -168, 62, 44, WHITE, 3, 'opacity="0.06"'),
        rect(-27, -160, 12, 10, GREEN, 1, 'opacity="0.55"'),
        rect(2, -146, 18, 8, AMBER, 1, 'opacity="0.5"'),
        poly([(-40, -118), (40, -118), (40, -104), (-40, -104)], "#3a4055"),
        circ(-16, -111, 5, RED), circ(0, -111, 5, AMBER), circ(16, -111, 5, CYAN),
        rect(-36, -100, 72, 92, "#232739", 4),
        rect(-30, -92, 60, 74, RED_D, 3, 'opacity="0.55"'),
    ])


def pr_plant():
    leaves = "".join(
        ell(math.cos(i * 1.05) * 20, -78 + math.sin(i * 1.7) * 14, 20, 9, GREEN_D,
            f'transform="rotate({i * 47 - 90} {math.cos(i * 1.05) * 20:.1f} {-78 + math.sin(i * 1.7) * 14:.1f})"')
        for i in range(7))
    return "".join([
        ell(0, -3, 30, 8, INK, 'opacity="0.5"'),
        poly([(-22, -46), (22, -46), (17, 0), (-17, 0)], "#6b4030"),
        rect(-24, -52, 48, 10, "#7d4c38", 2), leaves,
    ])


def pr_vent(w=110, h=60, col=METAL_D):
    bars = "".join(rect(-w / 2 + 7, -h + 8 + i * (h - 14) / 5.0, w - 14,
                        (h - 14) / 9.0, METAL_L, 1, 'opacity="0.35"') for i in range(5))
    return "".join([
        rect(-w / 2, -h, w, h, col, 3),
        rect(-w / 2 + 4, -h + 4, w - 8, h - 8, INK, 2),
        bars,
        circ(-w / 2 + 8, -h + 8, 3, METAL_L), circ(w / 2 - 8, -h + 8, 3, METAL_L),
        circ(-w / 2 + 8, -8, 3, METAL_L), circ(w / 2 - 8, -8, 3, METAL_L),
    ])


def pr_poster(kind=0, w=110, h=150):
    """墙上海报：0 欢迎 / 1 通缉禁止 / 2 生日 / 3 撕破的旧报。"""
    body = [rect(-w / 2, -h, w, h, PAPER, 2),
            rect(-w / 2, -h, w, h, INK, 2, 'opacity="0.12"')]
    if kind == 0:
        body += [circ(0, -h * 0.62, w * 0.27, C_BEAR["fur"]),
                 circ(-w * 0.2, -h * 0.83, w * 0.1, C_BEAR["fur_d"]),
                 circ(w * 0.2, -h * 0.83, w * 0.1, C_BEAR["fur_d"]),
                 ell(0, -h * 0.55, w * 0.16, w * 0.11, C_BEAR["belly"]),
                 circ(-w * 0.1, -h * 0.66, w * 0.045, INK),
                 circ(w * 0.1, -h * 0.66, w * 0.045, INK),
                 rect(-w * 0.36, -h * 0.3, w * 0.72, h * 0.05, RED, 2),
                 rect(-w * 0.3, -h * 0.2, w * 0.6, h * 0.04, RED_D, 2)]
    elif kind == 1:
        body += [rect(-w * 0.38, -h * 0.9, w * 0.76, h * 0.1, RED, 1),
                 circ(0, -h * 0.52, w * 0.26, "none",
                      f'stroke="{RED}" stroke-width="9"'),
                 line(-w * 0.19, -h * 0.71, w * 0.19, -h * 0.33, RED, 9),
                 poly([(0, -h * 0.66), (w * 0.14, -h * 0.4), (-w * 0.14, -h * 0.4)], INK),
                 rect(-w * 0.34, -h * 0.2, w * 0.68, h * 0.04, INK, 1, 'opacity="0.6"'),
                 rect(-w * 0.28, -h * 0.13, w * 0.56, h * 0.035, INK, 1, 'opacity="0.45"')]
    elif kind == 2:
        body += [poly(star(0, -h * 0.6, w * 0.3, w * 0.13), GOLD),
                 rect(-w * 0.33, -h * 0.28, w * 0.66, h * 0.05, RED, 2),
                 "".join(rect(-w * 0.36 + i * w * 0.18, -h * 0.95, w * 0.1, h * 0.06,
                              [RED, CYAN, GOLD, GREEN][i % 4], 1) for i in range(5))]
    else:
        body += [rect(-w * 0.4, -h * 0.9, w * 0.8, h * 0.06, INK, 1, 'opacity="0.5"'),
                 "".join(rect(-w * 0.4, -h * (0.78 - i * 0.08), w * (0.8 - (i % 3) * 0.15),
                              h * 0.028, INK, 1, 'opacity="0.28"') for i in range(8)),
                 poly([(w * 0.5, -h), (w * 0.5, -h * 0.45), (w * 0.2, -h * 0.55),
                       (w * 0.42, -h * 0.75)], INK, 'opacity="0.75"')]
    body.append(rect(-w / 2, -h, w, h, INK, 2, 'opacity="0.25"'))   # 昏暗压色
    return "".join(body)


def pr_curtain(w=520, h=300, col=RED_D, col_l=RED):
    folds = "".join(
        poly([(-w / 2 + i * w / 9.0, -h), (-w / 2 + (i + 0.55) * w / 9.0, -h),
              (-w / 2 + (i + 0.75) * w / 9.0, 0), (-w / 2 + i * w / 9.0 - 4, 0)],
             col_l, 'opacity="0.35"') for i in range(9))
    return "".join([
        rect(-w / 2, -h, w, h, col),
        folds,
        rect(-w / 2, -h, w, h * 0.09, GOLD_D, 2),
        "".join(circ(-w / 2 + 18 + i * (w - 36) / 11.0, -h * 0.03, 7, GOLD)
                for i in range(12)),
    ])


def pr_stage(w=560, h=54, col=WOOD, col2=WOOD_D):
    return "".join([
        rect(-w / 2, -h, w, h, col2),
        rect(-w / 2, -h, w, h * 0.30, col),
        "".join(line(-w / 2 + i * w / 14.0, -h, -w / 2 + i * w / 14.0, 0, INK, 2,
                     'opacity="0.35"') for i in range(15)),
        rect(-w / 2, -h - 5, w, 6, GOLD_D, 1, 'opacity="0.8"'),
    ])


def pr_counter(w=300, h=110):
    return "".join([
        rect(-w / 2, -h, w, h, METAL_D, 3),
        rect(-w / 2, -h, w, h * 0.14, METAL_L, 2, 'opacity="0.65"'),
        "".join(rect(-w / 2 + 14 + i * (w - 28) / 3.0, -h * 0.72, (w - 28) / 3.6,
                     h * 0.55, "#39404d", 2) for i in range(3)),
        "".join(circ(-w / 2 + 14 + (i + 0.5) * (w - 28) / 3.0, -h * 0.45, 4, METAL_L)
                for i in range(3)),
    ])


def pr_fridge(w=120, h=250):
    return "".join([
        rect(-w / 2, -h, w, h, "#8d9aa6", 5),
        rect(-w / 2, -h, w, h, INK, 5, 'opacity="0.25"'),
        line(-w / 2, -h * 0.62, w / 2, -h * 0.62, METAL_D, 3),
        rect(w / 2 - 20, -h * 0.55, 8, h * 0.28, METAL_D, 3),
        rect(w / 2 - 20, -h * 0.95, 8, h * 0.26, METAL_D, 3),
        rect(-w * 0.3, -h * 0.5, w * 0.36, h * 0.16, PAPER, 1, 'opacity="0.55"'),
    ])


def pr_head_shelf(w=340):
    """后台：备用头架子。"""
    heads = "".join(at(spare_head(CAST[i % 4]), -w / 2 + 60 + i * (w - 120) / 3.0, -104, 0.5)
                    for i in range(4))
    return "".join([
        rect(-w / 2, -100, w, 12, WOOD_D, 2),
        rect(-w / 2 + 6, -88, 10, 88, WOOD_D, 2),
        rect(w / 2 - 16, -88, 10, 88, WOOD_D, 2),
        rect(-w / 2, -200, w, 12, WOOD_D, 2),
        heads,
    ])


def pr_endoskeleton():
    """裸露的内骨架（站立）。"""
    return "".join([
        ell(0, -4, 34, 9, INK, 'opacity="0.55"'),
        rect(-9, -96, 18, 92, METAL_D, 5), rect(-26, -96, 16, 92, METAL_D, 5),
        rect(-30, -190, 60, 96, METAL, 10),
        "".join(rect(-26, -180 + i * 20, 52, 8, METAL_D, 3) for i in range(4)),
        rect(-40, -186, 12, 76, METAL_D, 5), rect(28, -186, 12, 76, METAL_D, 5),
        rect(-6, -206, 12, 20, METAL_L, 4),
        ell(0, -240, 34, 38, METAL, ""),
        ell(0, -240, 34, 38, INK, 'opacity="0.18"'),
        circ(-13, -248, 10, INK), circ(13, -248, 10, INK),
        circ(-13, -248, 4.5, EYER), circ(13, -248, 4.5, EYER),
        rect(-20, -224, 40, 14, METAL_D, 3),
        "".join(rect(-18 + i * 9, -224, 5, 13, EYEW, 1) for i in range(5)),
    ])


def pr_ceiling_lamp(w=90, on=True):
    glow = ell(0, 34, 130, 60, "url(#d_lamp)") if on else ""
    return "".join([
        line(0, -70, 0, 0, METAL_D, 3),
        poly([(-w / 2, 22), (w / 2, 22), (w * 0.22, 0), (-w * 0.22, 0)],
             "#3a3f4b"),
        ell(0, 22, w / 2, 9, AMBER if on else "#2a2d36"),
        glow,
    ])


def pr_wall_cam(flip=False):
    return "".join([
        rect(-4, -30, 8, 30, METAL_D, 2),
        rect(-22, -46, 44, 22, METAL, 4),
        rect(14, -42, 16, 14, METAL_D, 3),
        circ(24, -35, 5, GLASS), circ(24, -35, 2, CYAN),
        circ(-14, -40, 3.5, RED),
    ])


def pr_fan(frame=0, s=1.0):
    """桌面风扇；frame 0..5 控制扇叶转角。"""
    ang = frame * 60.0 / 3.0
    blades = "".join(
        path(f"M0 0 Q {26 * math.cos(math.radians(ang + i * 120)):.1f} "
             f"{26 * math.sin(math.radians(ang + i * 120)):.1f} "
             f"{44 * math.cos(math.radians(ang + i * 120 + 26)):.1f} "
             f"{44 * math.sin(math.radians(ang + i * 120 + 26)):.1f} "
             f"Q {30 * math.cos(math.radians(ang + i * 120 + 40)):.1f} "
             f"{30 * math.sin(math.radians(ang + i * 120 + 40)):.1f} 0 0 Z",
             METAL_L, 'opacity="0.75"') for i in range(3))
    cage = "".join(circ(0, 0, 20 + i * 9, "none",
                        f'stroke="{METAL_D}" stroke-width="2" opacity="0.8"') for i in range(4))
    return at("".join([
        rect(-26, 44, 52, 10, METAL_D, 4),
        rect(-6, 4, 12, 44, METAL_D, 3),
        circ(0, 0, 50, METAL_D, 'opacity="0.35"'),
        blades, cage,
        circ(0, 0, 8, METAL_L), circ(0, 0, 4, METAL_D),
        circ(0, 0, 50, "none", f'stroke="{METAL}" stroke-width="4"'),
    ]), 0, 0, s)


def spare_head(c, mouth=0.12):
    """脱下来的空头（放架子/桌上）。"""
    return ani_head(c, mouth=mouth, eyes="dark", s=1.0)


def pr_cake():
    return "".join([
        ell(0, -2, 34, 8, INK, 'opacity="0.4"'),
        rect(-30, -34, 60, 32, CREAM, 4),
        rect(-30, -42, 60, 12, "#e07b8f", 6),
        "".join(rect(-22 + i * 11, -50, 4, 10, [RED, CYAN, GOLD, GREEN][i % 4], 2)
                for i in range(5)),
    ])


def pr_balloon(col=RED, h=90):
    return "".join([
        line(0, 0, 3, -h * 0.6, PAPER, 1.5, 'opacity="0.5"'),
        ell(3, -h * 0.78, h * 0.24, h * 0.28, col),
        ell(-2, -h * 0.86, h * 0.07, h * 0.10, WHITE, 'opacity="0.28"'),
    ])


def pr_partyhat(col=CYAN):
    return "".join([
        poly([(0, -46), (16, 0), (-16, 0)], col),
        circ(0, -48, 5, GOLD),
        "".join(circ(-9 + i * 8, -12 - i * 6, 3, WHITE, 'opacity="0.5"') for i in range(3)),
    ])


def pr_shelf(w=300, h=190, col=METAL_D):
    """靠墙的金属货架（储藏室用）。"""
    out = [rect(-w / 2, -h, w, h, "#1a1a20", 2)]
    for i in range(3):
        yy = -h + 12 + i * (h - 12) / 3.0
        out.append(rect(-w / 2, yy, w, 9, col, 2))
        out.append(rect(-w / 2, yy + 9, w, 5, INK, 1, 'opacity="0.5"'))
        for k in range(4):
            if (i + k) % 3 == 0:
                continue
            bw = (w - 24) / 4.4
            out.append(rect(-w / 2 + 12 + k * (w - 24) / 4.0, yy - bw * 0.62,
                            bw, bw * 0.62, ["#5b4630", "#4a4a55", "#63503a"][(i + k) % 3], 2))
    out.append(rect(-w / 2, -h, 10, h, col, 2))
    out.append(rect(w / 2 - 10, -h, 10, h, col, 2))
    return "".join(out)


def pr_pipe(w=400, y=0, col=METAL_D):
    return "".join([
        rect(-w / 2, y - 12, w, 24, col, 8),
        rect(-w / 2, y - 12, w, 7, METAL, 4, 'opacity="0.4"'),
        "".join(rect(-w / 2 + 30 + i * 100, y - 16, 12, 32, METAL, 3) for i in range(4)),
    ])


# ============================================================================
#  角色构建器 —— 原创玩偶机器人 5 人组
#  头部：以 (0,0) 为中心，半径约 54
#  全身：以「双脚中点」为原点 (0,0)，向上为负，总高约 310
# ============================================================================
def _eyes(c, mode="normal", ex=21, ey=-12, r=13, look=0.0):
    """mode: normal / glow / dark / pinpoint / wide / off"""
    out = []
    for sx in (-1, 1):
        cx = sx * ex
        if mode == "off":
            out.append(ell(cx, ey, r, r * 1.05, c["fur_d"]))
            continue
        if mode == "dark":
            out.append(ell(cx, ey, r, r * 1.05, "#050609"))
            out.append(circ(cx + look * 3, ey + 1, 2.2, "#1a1d26"))
            continue
        if mode == "pinpoint":
            out.append(ell(cx, ey, r, r * 1.05, "#050609"))
            out.append(circ(cx + look * 4, ey, 2.6, EYEW))
            out.append(circ(cx + look * 4, ey, 5.5, EYEW, 'opacity="0.28" filter="url(#d_b3)"'))
            continue
        sclera = EYEW if mode != "glow" else "#0a0b10"
        out.append(ell(cx, ey, r, r * 1.05, sclera))
        if mode == "glow":
            out.append(circ(cx + look * 4, ey, r * 0.42, EYEG))
            out.append(circ(cx + look * 4, ey, r * 0.95, EYEG,
                            'opacity="0.45" filter="url(#d_b3)"'))
        else:
            rr = r * (0.52 if mode != "wide" else 0.34)
            out.append(circ(cx + look * 4, ey + 1, rr, "#101219"))
            out.append(circ(cx + look * 4 - rr * 0.3, ey + 1 - rr * 0.3, rr * 0.34, WHITE,
                            'opacity="0.75"'))
    return "".join(out)


def _brows(c, angry=True, ex=21, ey=-30):
    if not angry:
        return ""
    out = []
    for sx in (-1, 1):
        x = sx * ex
        out.append(poly([(x - sx * 16, ey - 6), (x + sx * 14, ey + 3),
                         (x + sx * 14, ey + 10), (x - sx * 16, ey + 2)], c["fur_d"]))
    return "".join(out)


def _mouth(c, m=0.0, teeth=True, jaw=True):
    """m=0 闭合, 1 张到最大。返回口腔 + 上下牙。"""
    cav = 8.0 + 52.0 * m
    top = 8.0
    out = [path(f"M -30 {top} Q 0 {top - 8} 30 {top} L 26 {top + cav} "
                f"Q 0 {top + cav + 12} -26 {top + cav} Z", "#0a0509")]
    if teeth:
        for i in range(7):
            x = -25 + i * 8.3
            out.append(path(f"M {x} {top + 1} l 7 0 l -1 {8 + 3 * m} l -5 0 Z", EYEW))
    if jaw:
        jy = top + cav
        out.append(path(f"M -30 {jy - 6} Q 0 {jy + 18} 30 {jy - 6} "
                        f"Q 0 {jy + 34} -30 {jy - 6} Z", c["fur"]))
        out.append(path(f"M -30 {jy - 6} Q 0 {jy + 18} 30 {jy - 6} "
                        f"Q 0 {jy + 6} -30 {jy - 6} Z", c["fur_d"],
                        'opacity="0.55"'))
        for i in range(6):
            x = -21 + i * 8.4
            out.append(path(f"M {x} {jy + 8} l 6 0 l -1 {-7 - 2 * m} l -4 0 Z", EYEW,
                            'opacity="0.92"'))
    return "".join(out)


def ani_head(c, mouth=0.0, eyes="normal", angry=False, look=0.0, s=1.0,
             tilt=0.0, hat=True, damaged=False):
    sp = c["species"]
    out = []
    # --- 耳/角 ---
    if sp == "bear":
        for sx in (-1, 1):
            out.append(circ(sx * 36, -42, 20, c["fur_d"]))
            out.append(circ(sx * 36, -42, 11, c["belly"], 'opacity="0.75"'))
    elif sp == "cat":
        for sx in (-1, 1):
            out.append(poly([(sx * 20, -44), (sx * 50, -74), (sx * 52, -30)], c["fur_d"]))
            out.append(poly([(sx * 26, -44), (sx * 44, -66), (sx * 45, -36)], c["belly"],
                            'opacity="0.7"'))
    elif sp == "owl":
        for sx in (-1, 1):
            out.append(poly([(sx * 18, -46), (sx * 46, -76), (sx * 44, -34)], c["fur_d"]))
    # --- 头形 ---
    out.append(ell(0, 0, 54, 50, c["fur"]))
    out.append(path("M -54 0 Q -46 -40 0 -50 Q 46 -40 54 0 Q 30 -22 0 -24 Q -30 -22 -54 0 Z",
                    c["fur_l"], 'opacity="0.55"'))
    if damaged:
        out.append(path("M 18 -46 L 36 -18 L 22 -6 L 44 -14 L 30 -40 Z", "#0a0509",
                        'opacity="0.9"'))
        out.append(circ(30, -26, 4, METAL_L, 'opacity="0.8"'))
    # --- 面部（分种族） ---
    if sp == "owl":
        out.append(ell(-19, -8, 25, 26, c["belly"], 'opacity="0.9"'))
        out.append(ell(19, -8, 25, 26, c["belly"], 'opacity="0.9"'))
        out.append(_eyes(c, eyes, ex=19, ey=-8, r=15, look=look))
        out.append(poly([(0, 4), (12, 16), (0, 34), (-12, 16)], c["acc"]))
        out.append(_mouth(c, mouth * 0.7, teeth=False, jaw=False) if mouth > 0.02 else "")
    elif sp == "frog":
        out.append(ell(0, 6, 46, 34, c["belly"], 'opacity="0.5"'))
        for sx in (-1, 1):
            out.append(circ(sx * 28, -42, 22, c["fur_l"]))
        out.append(_eyes(c, eyes, ex=28, ey=-42, r=14, look=look))
        out.append(_mouth(c, max(mouth, 0.08), teeth=True, jaw=True))
    else:
        out.append(ell(0, 14, 34, 26, c["belly"]))
        out.append(ell(0, 6, 34, 20, c["belly"], 'opacity="0.6"'))
        out.append(_eyes(c, eyes, ex=21, ey=-14, r=13, look=look))
        out.append(_mouth(c, mouth, teeth=True, jaw=True))
        out.append(ell(0, -2, 11, 8, "#141018"))          # 鼻头
        out.append(ell(-3, -4, 4, 3, WHITE, 'opacity="0.35"'))
        if sp == "cat":
            for sx in (-1, 1):
                for k in range(3):
                    out.append(line(sx * 22, 2 + k * 7, sx * 56, -4 + k * 11,
                                    c["fur_d"], 2, 'opacity="0.65"'))
    out.append(_brows(c, angry, ex=21, ey=-30 if sp != "frog" else -58))
    # --- 接缝与铆钉（机械感） ---
    out.append(path("M 0 -50 L 0 -24", "none",
                    f'stroke="{c["fur_d"]}" stroke-width="2" opacity="0.5"'))
    for a in (-150, -120, -60, -30):
        out.append(circ(52 * math.cos(math.radians(a)), 48 * math.sin(math.radians(a)),
                        2.6, METAL_L, 'opacity="0.5"'))
    # --- 配件 ---
    if hat and c["key"] in ("marlow", "hollow"):
        out.append(rect(-20, -96, 40, 34, c["acc"] if c["key"] == "marlow" else c["fur_d"], 3))
        out.append(rect(-34, -66, 68, 9, c["acc"] if c["key"] == "marlow" else c["fur_d"], 3))
        out.append(rect(-20, -72, 40, 8, c["acc2"], 2))
    if hat and c["key"] == "ollie":
        out.append(rect(-30, -70, 60, 8, c["acc"], 3, 'opacity="0.9"'))
    body = "".join(out)
    tr = f"scale({s:.4f})" + (f" rotate({tilt:.2f})" if tilt else "")
    return f'<g transform="{tr}">{body}</g>'


def _limb(x, y, l1, l2, a1, a2, w, c, hand=True):
    inner = [rect(-w / 2, 0, w, l1 + w * 0.4, c["fur"], w / 2),
             circ(0, 0, w * 0.58, c["fur_d"])]
    fore = [rect(-w * 0.44, 0, w * 0.88, l2 + w * 0.3, c["fur"], w * 0.44),
            circ(0, 0, w * 0.5, c["fur_d"])]
    if hand:
        fore.append(circ(0, l2, w * 0.62, c["fur_l"]))
        for k in range(3):
            fore.append(ell(-w * 0.4 + k * w * 0.4, l2 + w * 0.5, w * 0.17, w * 0.26,
                            c["fur_l"]))
    inner.append(f'<g transform="translate(0,{l1}) rotate({a2:.2f})">{"".join(fore)}</g>')
    return f'<g transform="translate({x:.2f},{y:.2f}) rotate({a1:.2f})">{"".join(inner)}</g>'


def _leg(x, y, l1, l2, a1, a2, w, c):
    inner = [rect(-w / 2, 0, w, l1 + w * 0.4, c["fur"], w / 2),
             circ(0, 0, w * 0.6, c["fur_d"])]
    lower = [rect(-w * 0.46, 0, w * 0.92, l2, c["fur"], w * 0.46),
             circ(0, 0, w * 0.52, c["fur_d"]),
             ell(w * 0.2, l2 + w * 0.1, w * 0.85, w * 0.34, c["fur_d"])]
    inner.append(f'<g transform="translate(0,{l1}) rotate({a2:.2f})">{"".join(lower)}</g>')
    return f'<g transform="translate({x:.2f},{y:.2f}) rotate({a1:.2f})">{"".join(inner)}</g>'


def _accessory(c, pose):
    """手持道具：熊=麦克风 / 猫=吉他 / 蛙=铙钹 / 鸮=提灯。"""
    k = c["key"]
    if k == "marlow":
        return at("".join([rect(-4, 0, 8, 34, METAL_D, 3), circ(0, -6, 11, METAL_L),
                           circ(0, -6, 7, METAL_D)]), 58, -196, 1.0)
    if k == "cinder":
        return at("".join([ell(0, 0, 34, 26, WOOD), ell(0, 0, 22, 16, WOOD_D),
                           rect(-6, -78, 12, 62, WOOD_D, 2),
                           rect(-9, -92, 18, 18, "#241a15", 2),
                           "".join(line(-14 + i * 7, -74, -14 + i * 7, 24, CREAM, 1,
                                        'opacity="0.55"') for i in range(5))]),
                  -56, -206, 0.9)
    if k == "puddle":
        return "".join([at("".join([circ(0, 0, 26, GOLD_D), circ(0, 0, 17, GOLD),
                                    circ(0, 0, 6, GOLD_D)]), -62, -190, 1.0),
                        at("".join([circ(0, 0, 26, GOLD_D), circ(0, 0, 17, GOLD),
                                    circ(0, 0, 6, GOLD_D)]), 62, -190, 1.0)])
    if k == "ollie":
        return at("".join([line(0, -30, 0, 0, METAL_D, 3),
                           rect(-14, 0, 28, 34, METAL_D, 4),
                           rect(-10, 4, 20, 26, AMBER, 2),
                           ell(0, 17, 40, 30, "url(#d_lamp)")]), 60, -190, 1.0)
    return ""


POSES = {
    #            larm(a1,a2)  rarm(a1,a2)  lleg(a1,a2) rleg(a1,a2) tilt lean
    "stand":  ((14, 6),   (-14, -6),  (3, -2),  (-3, 2),   0.0,  0.0),
    "hold":   ((26, 44),  (-30, -50), (4, -3),  (-4, 3),  -3.0,  0.0),
    "walk":   ((34, 18),  (-38, -22), (22, -14), (-20, 16), 4.0,  4.0),
    "lean":   ((44, 30),  (-20, -14), (10, -6), (-8, 5),   9.0, 10.0),
    "reach":  ((128, 34), (-128, -34), (6, -4), (-6, 4),   0.0,  6.0),
    "raise":  ((158, 22), (-158, -22), (10, -8), (-10, 8), 0.0, -4.0),
    "slump":  ((8, 62),   (-8, -62),  (26, -34), (-26, 34), 14.0, 16.0),
}


def ani_figure(c, pose="stand", mouth=0.0, eyes="normal", angry=False, look=0.0,
               prop=False, s=1.0, shadow=True):
    la, ra, ll, rl, tilt, lean = POSES.get(pose, POSES["stand"])
    out = []
    if shadow:
        out.append(ell(0, -4, 62, 13, INK, 'opacity="0.55"'))
    out.append(_leg(-24, -96, 52, 44, ll[0], ll[1], 30, c))
    out.append(_leg(24, -96, 52, 44, rl[0], rl[1], 30, c))
    body = []
    body.append(_limb(-52, -186, 54, 48, la[0], la[1], 26, c))
    body.append(rect(-46, -196, 92, 108, c["fur"], 34))
    body.append(ell(0, -132, 34, 40, c["belly"], 'opacity="0.85"'))
    body.append(path(f"M -46 -186 Q 0 -206 46 -186 L 46 -160 Q 0 -178 -46 -160 Z",
                     c["fur_l"], 'opacity="0.4"'))
    # 领结 / 项圈
    if c["key"] in ("marlow", "hollow"):
        body.append(poly([(-30, -206), (-6, -216), (-6, -190)], c["acc"]))
        body.append(poly([(30, -206), (6, -216), (6, -190)], c["acc"]))
        body.append(circ(0, -203, 9, c["acc2"]))
    elif c["key"] == "cinder":
        body.append(rect(-30, -212, 60, 13, c["acc"], 5))
        body.append(circ(0, -196, 9, GOLD))
        body.append(circ(0, -196, 4, GOLD_D))
    elif c["key"] == "puddle":
        body.append(rect(-34, -212, 68, 12, c["acc"], 4))
        body.append("".join(circ(-22 + i * 11, -200, 4, c["acc2"]) for i in range(5)))
    else:
        body.append(poly([(-34, -214), (34, -214), (0, -186)], c["acc"], 'opacity="0.9"'))
    body.append(_limb(52, -186, 54, 48, ra[0], ra[1], 26, c))
    body.append(f'<g transform="translate(0,-252)">'
                f'{ani_head(c, mouth, eyes, angry, look, 1.0, tilt)}</g>')
    out.append(f'<g transform="rotate({lean:.2f},0,-90)">{"".join(body)}</g>')
    if prop:
        out.append(_accessory(c, pose))
    return f'<g transform="scale({s:.4f})">{"".join(out)}</g>'


def ani_bust(c, mouth=0.35, eyes="glow", angry=True, look=0.0, s=1.0):
    """半身特写（门口/走廊尽头出现时用）。"""
    out = [ell(0, -6, 90, 16, INK, 'opacity="0.5"'),
           rect(-70, -170, 140, 170, c["fur"], 40),
           ell(0, -80, 50, 58, c["belly"], 'opacity="0.8"'),
           _limb(-78, -150, 60, 54, 30, 40, 34, c),
           _limb(78, -150, 60, 54, -30, -40, 34, c)]
    if c["key"] in ("marlow", "hollow"):
        out += [poly([(-42, -186), (-8, -200), (-8, -166)], c["acc"]),
                poly([(42, -186), (8, -200), (8, -166)], c["acc"]),
                circ(0, -183, 13, c["acc2"])]
    out.append(f'<g transform="translate(0,-244)">'
               f'{ani_head(c, mouth, eyes, angry, look, 1.45)}</g>')
    return f'<g transform="scale({s:.4f})">{"".join(out)}</g>'


# ============================================================================
#  办公室全景 (2048x720) —— 与三张 overlay 完全对齐，可直接叠加
# ============================================================================
DOOR_L = dict(x=190, w=340, top=140, bot=610)     # 左门洞
DOOR_R = dict(x=OFF_W - 190 - 340, w=340, top=140, bot=610)
PANEL_L = (566, 250)                               # 左按钮面板中心
PANEL_R = (OFF_W - 566, 250)


def _office_shell():
    W, H = OFF_W, OFF_H
    out = [rect(0, 0, W, H, WALL_D)]
    # 天花板
    out.append(rect(0, 0, W, 150, "#15111d"))
    out.append(poly([(0, 0), (W, 0), (W - 60, 150), (60, 150)], "#1b1526"))
    for i in range(14):
        x = 60 + i * (W - 120) / 13.0
        out.append(line(x, 0, x * 0.94 + W * 0.03, 150, INK, 2, 'opacity="0.35"'))
    out.append(rect(0, 132, W, 18, WALL_D))
    # 管道
    out.append(at(pr_pipe(W + 40), W / 2, 44, 1.0, op=0.75))
    # 墙
    out.append(rect(0, 150, W, 330, WALL))
    for i in range(24):
        if i % 2 == 0:
            out.append(rect(i * W / 24.0, 150, W / 48.0, 330, WALL_L, 0, 'opacity="0.45"'))
    out.append(rect(0, 452, W, 16, STRIPE))
    out.append(rect(0, 468, W, 130, WALL_D))
    out.append(rect(0, 468, W, 8, STRIPE2))
    # 地板（近大远小的横条 + 棋盘）
    out.append(rect(0, 598, W, H - 598, FLOOR2))
    y = 598.0
    step = 9.0
    row = 0
    while y < H:
        nh = step
        cols = 26
        for c in range(cols):
            x0 = c * W / cols
            out.append(rect(x0, y, W / cols + 1, nh + 1,
                            FLOOR1 if (row + c) % 2 == 0 else FLOOR2))
        y += nh
        step *= 1.36
        row += 1
    out.append(rect(0, 598, W, 6, INK, 0, 'opacity="0.6"'))
    return out


def _doorway(d, lit=False, hall_col=None):
    """门洞内部（含一小段走廊透视）。lit=True 时点亮走廊。"""
    x, w, top, bot = d["x"], d["w"], d["top"], d["bot"]
    hc = hall_col or ("#3f3350" if lit else "#221a2e")
    fc = "#2a2136" if lit else "#181322"
    inset = 60
    out = [rect(x, top, w, bot - top, "#0b0812")]
    out.append(poly([(x, top), (x + w, top), (x + w - inset, top + 70),
                     (x + inset, top + 70)], "#191325"))
    out.append(poly([(x, bot), (x + w, bot), (x + w - inset, bot - 90),
                     (x + inset, bot - 90)], fc))
    out.append(poly([(x, top), (x + inset, top + 70), (x + inset, bot - 90),
                     (x, bot)], hc))
    out.append(poly([(x + w, top), (x + w - inset, top + 70),
                     (x + w - inset, bot - 90), (x + w, bot)], hc))
    out.append(rect(x + inset, top + 70, w - inset * 2, bot - top - 160,
                    "#332a44" if lit else "#120d1c"))
    if not lit:
        out.append(rect(x + inset, bot - 150, w - inset * 2, 60, "#1d1729", 0,
                        'opacity="0.9"'))
    out.append(rect(x + inset, top + 70, w - inset * 2, bot - top - 160, "none", 0,
                    f'stroke="{INK}" stroke-width="3" opacity="0.55"'))
    if lit:
        out.append(rect(x + inset, top + 70, w - inset * 2, 14, STRIPE, 0, 'opacity="0.8"'))
        out.append(rect(x + inset, bot - 150, w - inset * 2, 60, WALL_D, 0, 'opacity="0.9"'))
        out.append(at(pr_ceiling_lamp(60, True), x + w / 2, top + 74, 0.75, op=0.9))
    return "".join(out)


def _door_frame(d):
    x, w, top, bot = d["x"], d["w"], d["top"], d["bot"]
    t = 26
    out = [rect(x - t, top - t, w + t * 2, t, METAL_D, 3),
           rect(x - t, top - t, t, bot - top + t * 2, METAL_D, 3),
           rect(x + w, top - t, t, bot - top + t * 2, METAL_D, 3),
           rect(x - t, top - t, w + t * 2, 6, METAL, 2, 'opacity="0.5"')]
    for i in range(9):
        yy = top + i * (bot - top) / 8.0
        out.append(circ(x - t / 2, yy, 4, METAL_L, 'opacity="0.55"'))
        out.append(circ(x + w + t / 2, yy, 4, METAL_L, 'opacity="0.55"'))
    out.append(rect(x - t - 10, bot, w + t * 2 + 20, 14, METAL_D, 2))
    return "".join(out)


def _btn_panel(cx, cy, door_on=False, light_on=False):
    """门/灯的空面板底座 —— 只画外壳和两个方形凹槽，按钮本身留给引擎里的节点。

    凹槽是 76x76、内嵌面 68x68，正好等于 ui/btn_door_*.png / btn_light_*.png
    （160x160，按钮面 136x136）缩放 0.5 之后的大小。
    凹槽中心（办公室大图像素坐标）：
        左面板  门 (cx, cy-38)   灯 (cx, cy+44)
        右面板  同上
    """
    _ = door_on, light_on
    out = [rect(cx - 56, cy - 92, 112, 190, "#241d2e", 8),
           rect(cx - 56, cy - 92, 112, 190, "none", 8,
                f'stroke="{METAL}" stroke-width="4"'),
           rect(cx - 50, cy - 86, 100, 178, "#191420", 6)]
    for i in range(2):
        top = cy - 76 + i * 82
        out.append(rect(cx - 38, top, 76, 76, "#0d0a12", 6))              # 凹槽
        out.append(rect(cx - 34, top + 4, 68, 68, "#07060a", 5))          # 槽底
        out.append(rect(cx - 34, top + 4, 68, 14, INK, 5, 'opacity="0.6"'))
        for (sx, sy) in ((-44, top - 6), (44, top - 6),
                         (-44, top + 82), (44, top + 82)):
            out.append(circ(cx + sx, sy, 3, METAL_L, 'opacity="0.45"'))
    out.append(rect(cx - 56, cy - 92, 112, 10, METAL, 5, 'opacity="0.35"'))
    return "".join(out)


def _desk():
    cx = OFF_W / 2
    out = [
        rect(cx - 430, 596, 860, 26, WOOD_D, 4),
        rect(cx - 420, 618, 840, 106, WOOD, 6),
        rect(cx - 420, 618, 840, 14, WOOD_L, 4, 'opacity="0.6"'),
        # 显示器
        rect(cx - 150, 470, 300, 150, "#1d222c", 8),
        rect(cx - 138, 482, 276, 118, "#0a1016", 4),
        rect(cx - 132, 488, 264, 106, CYAN_D, 3, 'opacity="0.55"'),
        rect(cx - 132, 488, 264, 106, WHITE, 3, 'opacity="0.05"'),
        rect(cx - 26, 620, 52, 22, "#1d222c", 3),
        rect(cx - 70, 640, 140, 12, "#1d222c", 4),
        # 纸张
        at("".join([rect(-60, -44, 120, 44, PAPER, 2),
                    "".join(rect(-50, -36 + i * 8, 92 - (i % 3) * 20, 3, INK, 1,
                                 'opacity="0.35"') for i in range(4))]),
           cx - 330, 646, 1.0, rot=-6),
        at("".join([rect(-52, -38, 104, 38, CREAM, 2),
                    rect(-40, -30, 80, 4, RED, 1, 'opacity="0.5"')]),
           cx + 300, 650, 1.0, rot=5),
        # 杯子
        at("".join([rect(-18, -34, 36, 34, CREAM, 4),
                    path("M 18 -28 q 16 8 0 18", "none",
                         f'stroke="{CREAM}" stroke-width="6"'),
                    ell(0, -34, 18, 6, "#6b4030")]), cx + 200, 640, 1.0),
        # 电话
        at("".join([rect(-40, -22, 80, 22, "#22262f", 4),
                    rect(-34, -34, 68, 14, "#2c313c", 4),
                    "".join(circ(-22 + (i % 3) * 16, -14 + (i // 3) * 9, 3, GREY_D)
                            for i in range(9))]), cx - 250, 660, 1.0),
        # 玩偶
        at(ani_figure(C_BEAR, "stand", 0.0, "normal", prop=False, shadow=False),
           cx + 366, 640, 0.16),
        at(ani_figure(C_CAT, "stand", 0.0, "normal", prop=False, shadow=False),
           cx + 402, 642, 0.14),
    ]
    out.append(at(pr_fan(0), cx - 360, 566, 0.95))
    return "".join(out)


def build_office():
    W, H = OFF_W, OFF_H
    body = _office_shell()
    # 墙面装饰
    body.append(at(pr_poster(0, 130, 178), 760, 452))
    body.append(at(pr_poster(2, 120, 160), 900, 448))
    body.append(at(pr_poster(3, 120, 156), W - 800, 450))
    body.append(at(pr_poster(1, 126, 168), W - 660, 452))
    body.append(at(pr_vent(120, 66), W / 2, 300, 1.0))
    body.append(at(pr_wall_cam(), 300, 150, 0.9))
    body.append(at(pr_ceiling_lamp(120, True), W / 2, 60, 1.0, op=0.85))
    body.append(at(pr_ceiling_lamp(90, False), W / 2 - 520, 66, 0.8, op=0.8))
    body.append(at(pr_ceiling_lamp(90, False), W / 2 + 520, 66, 0.8, op=0.8))
    # 门洞
    body.append(_doorway(DOOR_L, lit=False))
    body.append(_doorway(DOOR_R, lit=False))
    body.append(_door_frame(DOOR_L))
    body.append(_door_frame(DOOR_R))
    # 按钮面板不画进底图，交给引擎里的节点（见 PANEL_L / PANEL_R 坐标）
    # 桌子
    body.append(_desk())
    # 氛围
    body.append(rect(0, 0, W, H, "url(#o_top)"))
    body.append(rect(0, 0, W, H, "url(#o_vig)"))
    defs = dark_defs() + lgrad("o_top", [(0, INK, 0.55), (0.35, INK, 0.0),
                                         (0.8, INK, 0.0), (1, INK, 0.5)]) + \
        rgrad("o_vig", [(0.35, "#000000", 0.0), (0.72, "#000000", 0.30),
                        (1, "#000000", 0.80)], r="62%")
    add("bg/office_room", W, H, "".join(body), defs)

    # ---- 关灯/断电版 ----
    dark = _office_shell()
    dark.append(_doorway(DOOR_L))
    dark.append(_doorway(DOOR_R))
    dark.append(_door_frame(DOOR_L))
    dark.append(_door_frame(DOOR_R))
    dark.append(_desk())
    dark.append(rect(0, 0, W, H, "#03040a", 0, 'opacity="0.90"'))
    dark.append(rect(0, 0, W, H, "url(#o_vig)"))
    add("bg/office_blackout", W, H, "".join(dark), defs)

    # ---- 关门 overlay ----
    for side, d in (("left", DOOR_L), ("right", DOOR_R)):
        x, w, top, bot = d["x"], d["w"], d["top"], d["bot"]
        o = [rect(x, top, w, bot - top, "#2c313b")]
        n = 13
        for i in range(n):
            yy = top + i * (bot - top) / n
            o.append(rect(x, yy, w, (bot - top) / n * 0.62, "#3a4150", 3))
            o.append(rect(x, yy + (bot - top) / n * 0.62, w, (bot - top) / n * 0.30,
                          "#20252d", 2))
        o.append(rect(x, top, w, bot - top, "url(#sh_g)"))
        o.append(rect(x, bot - 26, w, 26, METAL_D, 3))
        o.append(rect(x + w / 2 - 40, bot - 20, 80, 12, METAL_L, 4, 'opacity="0.7"'))
        o.append(rect(x, top, w, 10, METAL_D, 2))
        add(f"bg/office_door_{side}_closed", W, H, "".join(o),
            lgrad("sh_g", [(0, WHITE, 0.14), (0.4, INK, 0.10), (1, INK, 0.45)],
                  x2="100%", y2="0%"))

    # ---- 开门态：同尺寸的全透明图，用来跟 *_closed 做贴图互换 ----
    for side in ("left", "right"):
        add(f"bg/office_door_{side}_open", W, H, "")

    # ---- 走廊灯 overlay ----
    for side, d in (("left", DOOR_L), ("right", DOOR_R)):
        x, w, top, bot = d["x"], d["w"], d["top"], d["bot"]
        o = [_doorway(d, lit=True)]
        o.append(rect(x - 60, top - 40, w + 120, bot - top + 120, "url(#lt_g)"))
        o.append(rect(x, top, w, bot - top, AMBER, 0, 'opacity="0.10"'))
        add(f"bg/office_light_{side}", W, H, "".join(o),
            dark_defs() + rgrad("lt_g", [(0, EYEG, 0.30), (0.55, AMBER, 0.10),
                                         (1, AMBER, 0.0)]))


# ============================================================================
#  监控房间 (1280x720) —— 房间内不画机器人，改由代码把角色精灵放到 slot 上
# ============================================================================
CAM_META = []      # 供 manifest.json：{id, cn, file, slots:[{x,y,scale}]}


def _scale_at(r, t):
    return lerp(1.0, 0.26, r.depth(t))


def _atmos(r, tint=None, vig="c_vig"):
    out = [poly(r.floor_quad, "url(#c_floor)")]
    if tint:
        out.append(rect(0, 0, r.w, r.h, tint[0], 0, f'opacity="{tint[1]}"'))
    out.append(rect(0, 0, r.w, r.h, f"url(#{vig})"))
    return "".join(out)


def _wall_quad(r, side, t0, t1, v0, v1):
    return [r.wall_pt(side, t0, v0), r.wall_pt(side, t1, v0),
            r.wall_pt(side, t1, v1), r.wall_pt(side, t0, v1)]


def _wall_door(r, side, t0, t1, v0=0.16, v1=0.90):
    out = [poly(_wall_quad(r, side, t0, t1, v0 - 0.05, v1), METAL_D)]
    out.append(poly(_wall_quad(r, side, t0 + 0.012, t1 - 0.012, v0, v1 - 0.01), "#08060d"))
    return "".join(out)


def _wall_poster(r, side, t, kind=0, v0=0.26, v1=0.62, tw=0.09):
    q = _wall_quad(r, side, t, t + tw, v0, v1)
    body = [poly(q, PAPER)]
    cx = sum(p[0] for p in q) / 4.0
    cy = sum(p[1] for p in q) / 4.0
    hgt = abs(q[3][1] - q[0][1])
    body.append(at(pr_poster(kind, hgt * 0.62, hgt * 0.9), cx, cy + hgt * 0.45,
                   1.0, op=0.95))
    return "".join(body)


def _ceiling_row(r, n=4, t0=0.1, t1=0.95, on=(True, False, True, False)):
    out = []
    for i in range(n):
        t = lerp(t0, t1, i / max(n - 1, 1))
        x, y = r.ceil_pt(0.5, t)
        out.append(at(pr_ceiling_lamp(100, on[i % len(on)]), x, y, _scale_at(r, t) * 0.9,
                      op=0.9))
    return "".join(out)


def _cam_defs():
    return dark_defs("d") + "".join([
        lgrad("c_floor", [(0, INK, 0.42), (0.5, INK, 0.12), (1, INK, 0.0)],
              y1="100%", y2="0%"),
        rgrad("c_vig", [(0.42, "#000000", 0.0), (0.76, "#000000", 0.26),
                        (1, "#000000", 0.74)], r="66%"),
        rgrad("c_spot", [(0, EYEG, 0.30), (0.5, AMBER, 0.10), (1, AMBER, 0.0)]),
    ])


def _cam(cid, cn, body, slots, w=SCR_W, h=SCR_H):
    add(f"cam/{cid}", w, h, body, _cam_defs())
    CAM_META.append(dict(id=cid, cn=cn, file=f"cam/{cid}.png",
                         slots=[dict(x=round(x, 1), y=round(y, 1), scale=round(s, 3))
                                for (x, y, s) in slots]))


def build_cams():
    # ---------- CAM 01 表演舞台 ----------
    r = Room(SCR_W, SCR_H, bw=0.60, bh=0.54, cy=0.42)
    b = [r.base(f1="#332a3d", f2="#221b2c")]
    b.append(r.wall_stripes(STRIPE, n=11, va=0.0, vb=0.72, opacity=0.35))
    b.append(r.wall_band(0.72, 0.86, STRIPE2, 0.9))
    b.append(at(pr_curtain(r.x1 - r.x0 + 10, (r.y1 - r.y0) * 0.90),
                (r.x0 + r.x1) / 2, r.y1 + 2))
    st_y = r.floor_pt(0.5, 0.80)[1]
    b.append(at(pr_stage(760, 58), SCR_W / 2, st_y))
    for u in (0.26, 0.5, 0.74):
        px = r.floor_pt(u, 0.80)[0]
        b.append(ell(px, st_y - 58, 52, 13, INK, 'opacity="0.45"'))
        b.append(ell(px, st_y - 250, 140, 200, "url(#c_spot)"))
    b.append(_ceiling_row(r, 3, 0.2, 0.9, (True, True, False)))
    b.append(at(pr_wall_cam(), 90, 60, 1.0, op=0.85))
    b.append(r.corner_lines(op=0.35))
    b.append(_atmos(r))
    slots = [(r.floor_pt(u, 0.80)[0], st_y - 58, _scale_at(r, 0.80))
             for u in (0.26, 0.5, 0.74)]
    _cam("cam01_stage", "CAM 01 · 表演舞台", "".join(b), slots)

    # ---------- CAM 02 用餐区 ----------
    r = Room(SCR_W, SCR_H, bw=0.36, bh=0.44, cy=0.41)
    b = [r.base(f1="#352b40", f2="#241d2f")]
    b.append(r.wall_stripes(STRIPE, n=7, vb=0.6, opacity=0.28))
    b.append(r.wall_band(0.60, 0.74, STRIPE2, 0.85))
    b.append(rect(r.x0 + 10, r.y0 + 18, r.x1 - r.x0 - 20, 26, RED_D, 4))
    b.append("".join(poly([(r.x0 + 18 + i * 30, r.y0 + 44), (r.x0 + 42 + i * 30, r.y0 + 44),
                           (r.x0 + 30 + i * 30, r.y0 + 66)],
                          [GOLD, CYAN, RED, GREEN][i % 4])
                     for i in range(int((r.x1 - r.x0 - 30) / 30))))
    for (u, t) in ((0.14, 0.12), (0.86, 0.10), (0.26, 0.46), (0.74, 0.50), (0.5, 0.76)):
        x, y = r.floor_pt(u, t)
        s = _scale_at(r, t) * 1.15
        b.append(at(pr_chair(), x - 96 * s, y, s * 0.95))
        b.append(at(pr_chair(), x + 96 * s, y, s * 0.95, flip=True))
        b.append(at(pr_table(70), x, y, s))
        b.append(at(pr_partyhat([CYAN, RED, GOLD][int(u * 3) % 3]), x + 20 * s,
                    y - 100 * s, s * 0.75))
    b.append(_ceiling_row(r, 4, 0.12, 0.92, (True, False, True, True)))
    b.append(at(pr_wall_cam(), SCR_W - 90, 58, 1.0, True, op=0.85))
    b.append(r.corner_lines(op=0.3))
    b.append(_atmos(r))
    slots = [(*r.floor_pt(u, t), _scale_at(r, t))
             for (u, t) in ((0.10, 0.34), (0.5, 0.28), (0.90, 0.36), (0.5, 0.86))]
    _cam("cam02_dining", "CAM 02 · 用餐区", "".join(b), slots)

    # ---------- CAM 03 派对角 ----------
    r = Room(SCR_W, SCR_H, bw=0.42, bh=0.48, cx=0.46, cy=0.42)
    b = [r.base(f1=CARPET, f2=CARPET2)]
    b.append(r.wall_band(0.0, 0.16, RED_D, 0.85))
    b.append(r.wall_stripes(CREAM, n=9, va=0.16, vb=0.66, opacity=0.14))
    b.append(_wall_poster(r, -1, 0.42, 2))
    b.append(_wall_poster(r, 1, 0.38, 0))
    b.append(rect(r.x0 + 20, r.y0 + 30, r.x1 - r.x0 - 40, 18, GOLD_D, 3))
    for i in range(9):
        x = r.x0 + 30 + i * (r.x1 - r.x0 - 60) / 8.0
        b.append(at(pr_balloon([RED, CYAN, GOLD, GREEN][i % 4], 108), x,
                    r.y0 + 172, 1.0))
    for (u, t) in ((0.22, 0.16), (0.78, 0.20), (0.5, 0.62)):
        x, y = r.floor_pt(u, t)
        s = _scale_at(r, t) * 1.2
        b.append(at(pr_table(64, cloth="#8d5a68", top=CREAM), x, y, s))
        b.append(at(pr_cake(), x, y - 100 * s, s * 1.0))
        b.append(at(pr_chair(False), x - 88 * s, y, s * 0.9))
    b.append(_ceiling_row(r, 3, 0.2, 0.9, (True, True, True)))
    b.append(r.corner_lines(op=0.3))
    b.append(_atmos(r, (RED_D, 0.06)))
    slots = [(*r.floor_pt(u, t), _scale_at(r, t))
             for (u, t) in ((0.16, 0.42), (0.55, 0.35), (0.86, 0.5))]
    _cam("cam03_party", "CAM 03 · 派对角", "".join(b), slots)

    # ---------- CAM 04 后台 ----------
    r = Room(SCR_W, SCR_H, bw=0.42, bh=0.46, cy=0.42)
    b = [r.base(wall="#241d2c", wall_l="#2c2436", wall_d="#191322",
                f1="#282232", f2="#1b1626", checker=False)]
    b.append(r.wall_band(0.55, 0.60, METAL_D, 0.8))
    b.append(at(pr_head_shelf(340), (r.x0 + r.x1) / 2, r.y1 - 4, 1.0))
    b.append(at(pr_endoskeleton(), *r.floor_pt(0.12, 0.24), _scale_at(r, 0.24) * 1.35))
    b.append(at(pr_crate_stack(), *r.floor_pt(0.9, 0.20), _scale_at(r, 0.20) * 1.2))
    b.append(at(pr_box(90, 66), *r.floor_pt(0.68, 0.62), _scale_at(r, 0.62) * 1.15))
    b.append(_wall_poster(r, -1, 0.30, 1))
    b.append(_wall_poster(r, 1, 0.34, 3))
    b.append(_ceiling_row(r, 3, 0.25, 0.92, (False, True, False)))
    b.append(at(pr_pipe(SCR_W), SCR_W / 2, 40, 0.9, op=0.7))
    b.append(r.corner_lines(op=0.35))
    b.append(_atmos(r, ("#101820", 0.10)))
    slots = [(*r.floor_pt(u, t), _scale_at(r, t))
             for (u, t) in ((0.42, 0.55), (0.5, 0.92), (0.8, 0.6))]
    _cam("cam04_backstage", "CAM 04 · 后台", "".join(b), slots)

    # ---------- CAM 05 厨房 ----------
    r = Room(SCR_W, SCR_H, bw=0.40, bh=0.46, cy=0.41)
    b = [r.base(wall="#232a30", wall_l="#2b333b", wall_d="#171c21",
                f1="#2f363d", f2="#212930")]
    b.append(r.wall_band(0.10, 0.55, "#38424c", 0.55))
    for i in range(10):
        b.append(line(r.x0 + i * (r.x1 - r.x0) / 10.0, r.y0 + (r.y1 - r.y0) * 0.10,
                      r.x0 + i * (r.x1 - r.x0) / 10.0, r.y0 + (r.y1 - r.y0) * 0.55,
                      "#222a31", 2, 'opacity="0.6"'))
    b.append(at(pr_counter(300, 100), (r.x0 + r.x1) / 2, r.y1 - 2, 0.95))
    b.append(at(pr_fridge(120, 250), *r.floor_pt(0.08, 0.30), _scale_at(r, 0.30) * 1.25))
    b.append(at(pr_counter(280, 104), *r.floor_pt(0.9, 0.32), _scale_at(r, 0.32) * 1.15))
    b.append("".join(at("".join([ell(0, -8, 26, 9, METAL_L),
                                 rect(-24, -30, 48, 24, METAL, 4)]),
                        r.x0 + 60 + i * 70, r.y0 + (r.y1 - r.y0) * 0.16, 0.55)
                     for i in range(4)))
    b.append(at(pr_pipe(SCR_W), SCR_W / 2, 54, 1.0, op=0.8))
    b.append(_ceiling_row(r, 3, 0.2, 0.9, (True, False, True)))
    b.append(r.corner_lines(op=0.3))
    b.append(_atmos(r, ("#0e1a1a", 0.12)))
    slots = [(*r.floor_pt(u, t), _scale_at(r, t)) for (u, t) in ((0.45, 0.6), (0.6, 0.95))]
    _cam("cam05_kitchen", "CAM 05 · 厨房", "".join(b), slots)

    # ---------- CAM 06/08 走廊 ----------
    for cid, cn, flip in (("cam06_west_hall", "CAM 06 · 西走廊", False),
                          ("cam08_east_hall", "CAM 08 · 东走廊", True)):
        r = Room(SCR_W, SCR_H, bw=0.15, bh=0.34, cx=0.52 if not flip else 0.48, cy=0.44)
        b = [r.base(f1="#2e2637", f2="#1e1828")]
        b.append(r.wall_band(0.58, 0.70, STRIPE2, 0.9))
        b.append(r.wall_stripes(STRIPE, n=3, vb=0.58, opacity=0.22))
        side = -1 if not flip else 1
        b.append(_wall_door(r, side, 0.30, 0.46))
        b.append(_wall_door(r, side, 0.62, 0.74))
        b.append(_wall_poster(r, -side, 0.36, 0, v0=0.24, v1=0.58, tw=0.10))
        b.append(_wall_poster(r, -side, 0.60, 3, v0=0.26, v1=0.56, tw=0.09))
        b.append(_wall_poster(r, -side, 0.80, 1, v0=0.28, v1=0.55, tw=0.08))
        b.append(rect(r.x0, r.y0, r.x1 - r.x0, r.y1 - r.y0, "#2a2038"))
        b.append(rect(r.x0 + 10, r.y0 + 20, r.x1 - r.x0 - 20, r.y1 - r.y0 - 20, "#120d1c"))
        b.append(rect(r.x0 + 10, r.y0 + 20, r.x1 - r.x0 - 20, r.y1 - r.y0 - 20,
                      "url(#c_spot)"))
        b.append(rect(r.x0 - 30, r.y0 - 26, r.x1 - r.x0 + 60, 22, METAL_D, 2))
        b.append(at(pr_vent(70, 42), (r.x0 + r.x1) / 2, r.y0 - 30, 0.9))
        b.append(_ceiling_row(r, 5, 0.05, 0.95, (True, False, True, False, True)))
        b.append(at(pr_wall_cam(flip), 80 if not flip else SCR_W - 80, 56, 1.0, flip,
                    op=0.85))
        b.append(r.corner_lines(op=0.4))
        b.append(_atmos(r))
        slots = [(*r.floor_pt(0.5, t), _scale_at(r, t)) for t in (0.15, 0.45, 0.75, 0.95)]
        _cam(cid, cn, "".join(b), slots)

    # ---------- CAM 07/09 走廊尽头 ----------
    for cid, cn, flip in (("cam07_west_corner", "CAM 07 · 西走廊尽头", False),
                          ("cam09_east_corner", "CAM 09 · 东走廊尽头", True)):
        r = Room(SCR_W, SCR_H, bw=0.46, bh=0.56, cx=0.5, cy=0.45)
        b = [r.base(f1="#332a3e", f2="#221b2e")]
        b.append(r.wall_band(0.66, 0.80, STRIPE2, 0.9))
        b.append(r.wall_stripes(STRIPE, n=7, vb=0.66, opacity=0.25))
        # 尽头就是办公室门
        bx, by, bw_, bh_ = r.back
        b.append(rect(bx + bw_ * 0.24, by + bh_ * 0.10, bw_ * 0.52, bh_ * 0.90, METAL_D, 4))
        b.append(rect(bx + bw_ * 0.28, by + bh_ * 0.14, bw_ * 0.44, bh_ * 0.86, "#0a0810", 3))
        b.append(rect(bx + bw_ * 0.31, by + bh_ * 0.20, bw_ * 0.38, bh_ * 0.30, GLASS, 3,
                      'opacity="0.65"'))
        b.append(rect(bx + bw_ * 0.31, by + bh_ * 0.20, bw_ * 0.38, bh_ * 0.30, WHITE, 3,
                      'opacity="0.05"'))
        b.append(_wall_poster(r, -1 if not flip else 1, 0.45, 2, v0=0.28, v1=0.62, tw=0.12))
        b.append(at(pr_vent(100, 56), bx + bw_ * 0.5, by + bh_ * 0.09, 1.0))
        b.append(_ceiling_row(r, 3, 0.15, 0.92, (True, True, False)))
        b.append(at(pr_wall_cam(flip), 84 if not flip else SCR_W - 84, 54, 1.0, flip,
                    op=0.85))
        b.append(r.corner_lines(op=0.35))
        b.append(_atmos(r))
        slots = [(*r.floor_pt(u, t), _scale_at(r, t))
                 for (u, t) in ((0.5, 0.55), (0.5, 0.95), (0.22, 0.7))]
        _cam(cid, cn, "".join(b), slots)

    # ---------- CAM 10 储藏室 ----------
    r = Room(SCR_W, SCR_H, bw=0.34, bh=0.42, cy=0.41)
    b = [r.base(wall="#241f26", wall_l="#2b2530", wall_d="#181419",
                f1="#2a262c", f2="#1d1a20", checker=False)]
    b.append(r.wall_band(0.62, 0.68, METAL_D, 0.75))
    for (u, t, s) in ((0.08, 0.10, 1.3), (0.92, 0.12, 1.3), (0.26, 0.48, 1.25),
                      (0.78, 0.54, 1.25), (0.5, 0.88, 1.2)):
        x, y = r.floor_pt(u, t)
        b.append(at(pr_crate_stack(), x, y, _scale_at(r, t) * s))
    b.append(at(pr_box(96, 70), *r.floor_pt(0.5, 0.34), _scale_at(r, 0.34) * 1.2))
    b.append(at(pr_shelf(r.x1 - r.x0 - 30, (r.y1 - r.y0) * 0.72),
                (r.x0 + r.x1) / 2, r.y1 - 2, 1.0))
    b.append(_wall_poster(r, -1, 0.34, 3, v0=0.24, v1=0.54, tw=0.10))
    b.append(_wall_poster(r, 1, 0.30, 1, v0=0.24, v1=0.54, tw=0.10))
    b.append(at(pr_pipe(SCR_W + 40), SCR_W / 2, 60, 1.0, op=0.85))
    b.append(at(pr_pipe(SCR_W + 40), SCR_W / 2, 104, 0.8, op=0.55))
    b.append(_ceiling_row(r, 2, 0.3, 0.9, (True, False)))
    b.append(r.corner_lines(op=0.4))
    b.append(_atmos(r, ("#0b0d12", 0.16)))
    slots = [(*r.floor_pt(u, t), _scale_at(r, t)) for (u, t) in ((0.5, 0.6), (0.5, 0.95))]
    _cam("cam10_storage", "CAM 10 · 储藏室", "".join(b), slots)

    # ---------- CAM 11 游戏机厅 ----------
    r = Room(SCR_W, SCR_H, bw=0.32, bh=0.42, cy=0.41)
    b = [r.base(f1=CARPET, f2="#3a1424")]
    b.append(r.wall_band(0.0, 0.12, "#241c33", 0.9))
    b.append(r.wall_stripes(CYAN_D, n=5, va=0.12, vb=0.7, opacity=0.18))
    for (u, t, fl) in ((0.05, 0.08, False), (0.06, 0.42, False), (0.07, 0.72, False),
                       (0.95, 0.10, True), (0.94, 0.46, True), (0.93, 0.76, True)):
        x, y = r.floor_pt(u, t)
        b.append(at(pr_arcade(CYAN_D if (t * 10) % 2 < 1 else "#3a2450"), x, y,
                    _scale_at(r, t) * 1.45, flip=fl))
    b.append(at(pr_arcade("#3a2450"), *r.floor_pt(0.34, 0.88),
                _scale_at(r, 0.88) * 1.2))
    b.append(_ceiling_row(r, 3, 0.25, 0.95, (False, True, False)))
    b.append(rect(r.x0, r.y0, r.x1 - r.x0, (r.y1 - r.y0) * 0.16, RED_D, 3,
                  'opacity="0.85"'))
    b.append(r.corner_lines(op=0.35))
    b.append(_atmos(r, ("#170f26", 0.12)))
    slots = [(*r.floor_pt(u, t), _scale_at(r, t)) for (u, t) in ((0.5, 0.55), (0.5, 0.95))]
    _cam("cam11_arcade", "CAM 11 · 游戏机厅", "".join(b), slots)


# ============================================================================
#  标题 / 结算 / 过场
# ============================================================================
def build_screens():
    W, H = SCR_W, SCR_H
    d = _cam_defs()

    # ---- 标题背景：夜里的店门口 ----
    b = [rect(0, 0, W, H, "#0a0a12"),
         rect(0, 0, W, H, "url(#t_sky)"),
         rect(0, H * 0.72, W, H * 0.28, "#141320"),
         rect(0, H * 0.72, W, 8, "#1e1c2e")]
    b.append(rect(W * 0.12, H * 0.16, W * 0.76, H * 0.58, "#1a1626", 6))
    b.append(rect(W * 0.12, H * 0.16, W * 0.76, H * 0.10, RED_D, 4))
    b.append(rect(W * 0.14, H * 0.30, W * 0.30, H * 0.34, "#0d0b14", 4))
    b.append(rect(W * 0.56, H * 0.30, W * 0.30, H * 0.34, "#0d0b14", 4))
    b.append(rect(W * 0.455, H * 0.34, W * 0.09, H * 0.40, "#120f1a", 3))
    b.append(ell(W * 0.29, H * 0.47, W * 0.15, H * 0.18, "url(#t_win)"))
    b.append(ell(W * 0.71, H * 0.47, W * 0.15, H * 0.18, "url(#t_win)",
                 'opacity="0.65"'))
    b.append(at(ani_figure(C_BEAR, "stand", 0.0, "pinpoint", angry=True),
               W * 0.29, H * 0.63, 0.36, op=0.55))
    b.append(at(pr_ceiling_lamp(140, True), W * 0.5, H * 0.12, 1.2, op=0.7))
    b.append(rect(0, 0, W, H, "url(#c_vig)"))
    add("bg/title_bg", W, H, "".join(b),
        d + lgrad("t_sky", [(0, "#161a2e", 1.0), (0.6, "#0c0c16", 1.0), (1, "#08080e", 1.0)])
        + rgrad("t_win", [(0, AMBER, 0.34), (0.5, AMBER, 0.11), (1, AMBER, 0.0)]))

    # ---- 夜间过场（写字用的黑底） ----
    b = [rect(0, 0, W, H, "#05060a"),
         ell(W / 2, H / 2, W * 0.42, H * 0.34, "#0d0f18", 'opacity="0.9"'),
         rect(0, 0, W, H, "url(#c_vig)")]
    add("bg/night_intro", W, H, "".join(b), d)

    # ---- 6AM 通关 ----
    b = [rect(0, 0, W, H, "url(#w_sky)"),
         rect(0, H * 0.66, W, H * 0.34, "#2a2233")]
    for i in range(30):
        b.append(rect(i * W / 30.0, H * 0.66, W / 60.0, H * 0.34, "#332a3f"))
    b.append(ell(W / 2, H * 0.68, W * 0.46, H * 0.40, "url(#w_glow)"))
    b.append(circ(W / 2, H * 0.66, 90, "#ffdca0", 'opacity="0.55" filter="url(#d_b8)"'))
    b.append(circ(W / 2, H * 0.66, 54, "#fff0cd"))
    b.append(rect(0, 0, W, H, "url(#c_vig)"))
    add("bg/win_6am", W, H, "".join(b),
        d + lgrad("w_sky", [(0, "#2a3350", 1.0), (0.55, "#6b4a52", 1.0), (1, "#c2814f", 1.0)])
        + rgrad("w_glow", [(0, "#ffd9a0", 0.45), (0.45, AMBER, 0.15), (1, AMBER, 0.0)]))

    # ---- Game Over ----
    b = [rect(0, 0, W, H, "#07070c")]
    for i in range(70):
        yy = (i * 37 % H)
        b.append(rect(0, yy, W, 2, WHITE, 0, f'opacity="{0.015 + (i % 5) * 0.006:.3f}"'))
    b.append(ell(W / 2, H * 0.50, W * 0.40, H * 0.40, "url(#go_glow)"))
    b.append(at(ani_head(C_HOLL, 0.22, "pinpoint", angry=True, hat=True, damaged=True),
                W / 2, H * 0.48, 1.9, op=0.35))
    b.append(rect(0, 0, W, H, "url(#c_vig)"))
    add("bg/gameover_bg", W, H, "".join(b),
        d + rgrad("go_glow", [(0, RED_D, 0.30), (0.5, RED_D, 0.10), (1, RED_D, 0.0)]))

    # ---- 断电黑屏（只剩一点音乐盒微光） ----
    b = [rect(0, 0, W, H, "#020306"),
         ell(W / 2, H * 0.55, W * 0.2, H * 0.2, AMBER, 'opacity="0.05"'),
         rect(0, 0, W, H, "url(#c_vig)")]
    add("bg/blackout_screen", W, H, "".join(b), d)


# ============================================================================
#  Jumpscare 三帧序列（1280x720，每个角色一组）
# ============================================================================
def build_jumpscares():
    W, H = SCR_W, SCR_H
    for c in CAST:
        for i, (sc, mouth, tilt, look) in enumerate((
                (2.05, 0.35, -7.0, 0.4), (3.20, 0.78, 5.0, -0.3), (4.60, 1.0, -2.0, 0.0))):
            b = [rect(0, 0, W, H, "#05050a")]
            b.append(rect(0, 0, W, H, "url(#js_bg)"))
            # 举起来的双臂
            b.append(at(_limb(-150, -40, 150, 130, 150 - i * 8, 30, 70, c),
                        W / 2, H * 0.95, 1.0 + i * 0.28))
            b.append(at(_limb(150, -40, 150, 130, -150 + i * 8, -30, 70, c),
                        W / 2, H * 0.95, 1.0 + i * 0.28))
            b.append(at(ani_head(c, mouth, "pinpoint" if i < 2 else "glow", True,
                                 look, 1.0, tilt, hat=(i == 0)),
                        W / 2, H * (0.50 + i * 0.02), sc))
            b.append(rect(0, 0, W, H, RED_D, 0, f'opacity="{0.04 + i * 0.05:.2f}"'))
            b.append(rect(0, 0, W, H, "url(#c_vig)"))
            add(f"jumpscare/{c['key']}_{i + 1}", W, H, "".join(b),
                _cam_defs() + rgrad("js_bg", [(0, c["fur_d"], 0.45),
                                              (0.6, c["fur_d"], 0.16),
                                              (1, INK, 0.0)], cy="55%", r="62%"))


# ============================================================================
#  5x7 像素字体（resvg 不渲染 <text>，所以自带一套矢量点阵字）
# ============================================================================
_F = {
    "A": "01110/10001/10001/11111/10001/10001/10001",
    "B": "11110/10001/10001/11110/10001/10001/11110",
    "C": "01110/10001/10000/10000/10000/10001/01110",
    "D": "11110/10001/10001/10001/10001/10001/11110",
    "E": "11111/10000/10000/11110/10000/10000/11111",
    "F": "11111/10000/10000/11110/10000/10000/10000",
    "G": "01110/10001/10000/10111/10001/10001/01111",
    "H": "10001/10001/10001/11111/10001/10001/10001",
    "I": "11111/00100/00100/00100/00100/00100/11111",
    "J": "00111/00010/00010/00010/00010/10010/01100",
    "K": "10001/10010/10100/11000/10100/10010/10001",
    "L": "10000/10000/10000/10000/10000/10000/11111",
    "M": "10001/11011/10101/10101/10001/10001/10001",
    "N": "10001/11001/10101/10011/10001/10001/10001",
    "O": "01110/10001/10001/10001/10001/10001/01110",
    "P": "11110/10001/10001/11110/10000/10000/10000",
    "Q": "01110/10001/10001/10001/10101/10010/01101",
    "R": "11110/10001/10001/11110/10100/10010/10001",
    "S": "01111/10000/10000/01110/00001/00001/11110",
    "T": "11111/00100/00100/00100/00100/00100/00100",
    "U": "10001/10001/10001/10001/10001/10001/01110",
    "V": "10001/10001/10001/10001/10001/01010/00100",
    "W": "10001/10001/10001/10101/10101/11011/10001",
    "X": "10001/01010/00100/00100/00100/01010/10001",
    "Y": "10001/01010/00100/00100/00100/00100/00100",
    "Z": "11111/00001/00010/00100/01000/10000/11111",
    "0": "01110/10001/10011/10101/11001/10001/01110",
    "1": "00100/01100/00100/00100/00100/00100/01110",
    "2": "01110/10001/00001/00110/01000/10000/11111",
    "3": "11111/00010/00100/00010/00001/10001/01110",
    "4": "00010/00110/01010/10010/11111/00010/00010",
    "5": "11111/10000/11110/00001/00001/10001/01110",
    "6": "00110/01000/10000/11110/10001/10001/01110",
    "7": "11111/00001/00010/00100/01000/01000/01000",
    "8": "01110/10001/10001/01110/10001/10001/01110",
    "9": "01110/10001/10001/01111/00001/00010/01100",
    " ": "00000/00000/00000/00000/00000/00000/00000",
    ":": "00000/00100/00100/00000/00100/00100/00000",
    ".": "00000/00000/00000/00000/00000/01100/01100",
    ",": "00000/00000/00000/00000/01100/01100/01000",
    "-": "00000/00000/00000/11111/00000/00000/00000",
    "'": "00100/00100/00100/00000/00000/00000/00000",
    "!": "00100/00100/00100/00100/00100/00000/00100",
    "?": "01110/10001/00001/00010/00100/00000/00100",
    "/": "00001/00010/00010/00100/01000/01000/10000",
    "%": "11001/11010/00010/00100/01000/01011/10011",
    "#": "01010/11111/01010/01010/11111/01010/00000",
    "+": "00000/00100/00100/11111/00100/00100/00000",
    ">": "10000/01000/00100/00010/00100/01000/10000",
    "<": "00001/00010/00100/01000/00100/00010/00001",
    "*": "00000/10101/01110/11111/01110/10101/00000",
}


def text5(s, x, y, px=4, col=WHITE, gap=1, anchor="left", extra=""):
    """点阵文字。(x,y) 为左上角；anchor=center 时 x 为中心。"""
    s = s.upper()
    tw = len(s) * (5 + gap) * px - gap * px
    if anchor == "center":
        x -= tw / 2.0
    elif anchor == "right":
        x -= tw
    out = []
    for i, ch in enumerate(s):
        rows = _F.get(ch, _F["?"]).split("/")
        ox = x + i * (5 + gap) * px
        for ry, row in enumerate(rows):
            run = 0
            for cx in range(6):
                on = cx < 5 and row[cx] == "1"
                if on:
                    run += 1
                elif run:
                    out.append(rect(ox + (cx - run) * px, y + ry * px, run * px, px,
                                    col, 0, extra))
                    run = 0
    return "".join(out)


def text5_w(s, px=4, gap=1):
    return len(s) * (5 + gap) * px - gap * px


_SEG = {
    "0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg",
    "5": "acdfg", "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg",
    "-": "g", " ": "",
}


def seg7(ch, x, y, w=48, h=88, on=CYAN, off="#132126", t=9):
    """七段数码管字形。"""
    segs = _SEG.get(ch, "")
    q = []

    def horiz(yy):
        return [(x + t * 0.6, yy), (x + w - t * 0.6, yy), (x + w - t * 1.2, yy + t / 2),
                (x + t * 1.2, yy + t / 2), (x + w - t * 1.2, yy + t / 2),
                (x + t * 1.2, yy + t / 2)]

    def hbar(yy):
        return [(x + t * 0.5, yy), (x + w - t * 0.5, yy),
                (x + w - t * 1.3, yy + t), (x + t * 1.3, yy + t)]

    def vbar(xx, yy, hh):
        return [(xx, yy + t * 0.5), (xx + t, yy + t * 1.2),
                (xx + t, yy + hh - t * 1.2), (xx, yy + hh - t * 0.5),
                (xx - t, yy + hh - t * 1.2), (xx - t, yy + t * 1.2)]

    layout = {
        "a": hbar(y),
        "d": hbar(y + h - t),
        "g": hbar(y + (h - t) / 2),
        "f": vbar(x + t / 2, y, (h - t) / 2 + t / 2),
        "b": vbar(x + w - t / 2, y, (h - t) / 2 + t / 2),
        "e": vbar(x + t / 2, y + (h - t) / 2, (h - t) / 2 + t / 2),
        "c": vbar(x + w - t / 2, y + (h - t) / 2, (h - t) / 2 + t / 2),
    }
    _ = horiz
    for k, pts_ in layout.items():
        q.append(poly(pts_, on if k in segs else off,
                      'opacity="1"' if k in segs else 'opacity="0.35"'))
    return "".join(q)


# ============================================================================
#  角色精灵 & 图标
# ============================================================================
CHAR_META = []
MAP_META = []      # 平面图上每个房间格子的矩形（供做点击区）


def build_chars():
    for c in CAST:
        k = c["key"]
        # 站立 / 行走 / 前倾 / 瘫坐  —— 脚底在 (180, 366)
        for pose, mouth, eyes, prop, ang in (
                ("stand", 0.0, "normal", True, False),
                ("walk", 0.12, "normal", False, False),
                ("lean", 0.30, "pinpoint", False, True),
                ("slump", 0.06, "dark", False, False),
                ("raise", 0.65, "glow", False, True)):
            b = at(ani_figure(c, pose, mouth, eyes, angry=ang, prop=prop),
                   180, 366, 1.0)
            add(f"char/{k}_{pose}", 360, 380, b, dark_defs())
        # 门口半身特写
        add(f"char/{k}_door", 560, 640,
            at(ani_bust(c, 0.34, "glow", True), 280, 624, 1.0), dark_defs())
        # 走廊尽头探头
        add(f"char/{k}_peek", 420, 420,
            at(ani_head(c, 0.18, "pinpoint", True, 0.5, 1.0, -14), 210, 240, 1.5),
            dark_defs())
        # 空头道具
        add(f"char/{k}_head", 256, 256,
            at(ani_head(c, 0.10, "dark", False, 0.0, 1.0, 6, hat=False), 128, 150, 1.4),
            dark_defs())
        # UI 头像
        b = [circ(64, 64, 62, "#12101a"), circ(64, 64, 62, "none",
                                               f'stroke="{c["fur_d"]}" stroke-width="4"'),
             at(ani_head(c, 0.06, "normal", False, 0.0, 1.0, 0, hat=False), 64, 72, 0.92)]
        add(f"char/{k}_icon", 128, 128, "".join(b), dark_defs())
        CHAR_META.append(dict(
            key=k, cn=c["cn"], species=c["species"],
            sprites=[f"char/{k}_{p}.png" for p in
                     ("stand", "walk", "lean", "slump", "raise",
                      "door", "peek", "head", "icon")],
            jumpscare=[f"jumpscare/{k}_{i}.png" for i in (1, 2, 3)],
            # 锚点 = 该图里角色「脚底中心」(或头心) 的像素坐标，摆到 slot 上时对齐它
            anchors=dict(stand=[180, 366], walk=[180, 366], lean=[180, 366],
                         slump=[180, 366], raise_=[180, 366],
                         door=[280, 624], peek=[210, 240], head=[128, 150],
                         icon=[64, 64]),
            figure_height=310))


# ============================================================================
#  UI
# ============================================================================
def build_ui():
    W, H = SCR_W, SCR_H
    d = dark_defs()

    # ---- 监控器外框（中间镂空） ----
    b = [path(f"M 0 0 H {W} V {H} H 0 Z M 64 46 H {W - 64} V {H - 96} H 64 Z",
              "#0c0e14", 'fill-rule="evenodd"'),
         path(f"M 0 0 H {W} V {H} H 0 Z M 64 46 H {W - 64} V {H - 96} H 64 Z",
              "#171a24", 'fill-rule="evenodd" opacity="0.7"')]
    b.append(rect(52, 34, W - 104, H - 118, "none", 14,
                  f'stroke="#20242f" stroke-width="10"'))
    b.append(rect(60, 42, W - 120, H - 134, "none", 10,
                  f'stroke="{METAL_D}" stroke-width="4"'))
    for i in range(2):
        b.append(circ(96 + i * 30, H - 58, 9, METAL_D))
    b.append(circ(W - 96, 24, 8, RED))
    b.append(text5("REC", W - 82, 17, 3, RED))
    b.append(text5("CAM SYSTEM  V1.03", 80, 17, 3, CYAN, extra='opacity="0.75"'))
    b.append(text5("MIDNIGHT AT MARLOWS", W / 2, H - 58, 4, "#39424f", anchor="center"))
    b.append(rect(0, 0, W, H, "url(#m_edge)"))
    add("ui/monitor_frame", W, H, "".join(b),
        d + rgrad("m_edge", [(0.55, "#000000", 0.0), (1, "#000000", 0.55)]))

    # ---- 摄像头地图 ----
    MW, MH = 460, 560
    rooms = [
        ("cam01_stage", "01", 40, 40, 170, 90), ("cam02_dining", "02", 40, 140, 260, 110),
        ("cam03_party", "03", 230, 40, 190, 90), ("cam04_backstage", "04", 320, 140, 100, 110),
        ("cam05_kitchen", "05", 40, 262, 110, 96), ("cam11_arcade", "11", 168, 262, 132, 96),
        ("cam10_storage", "10", 318, 262, 102, 96),
        ("cam06_west_hall", "06", 78, 372, 96, 66), ("cam08_east_hall", "08", 286, 372, 96, 66),
        ("cam07_west_corner", "07", 78, 450, 96, 60),
        ("cam09_east_corner", "09", 286, 450, 96, 60),
    ]
    b = [rect(0, 0, MW, MH, "#0b1014", 8),
         rect(0, 0, MW, MH, "none", 8, f'stroke="{CYAN_D}" stroke-width="3"')]
    for _id, num, x, y, w, h in rooms:
        MAP_META.append(dict(id=_id, num=num, x=x, y=y, w=w, h=h))
        b.append(rect(x, y, w, h, "#10202a", 4))
        b.append(rect(x, y, w, h, "none", 4, f'stroke="{CYAN_D}" stroke-width="2"'))
        b.append(text5(num, x + w / 2, y + h / 2 - 10, 3, CYAN, anchor="center"))
    b.append(rect(186, 460, 88, 66, "#1a2630", 4))
    b.append(rect(186, 460, 88, 66, "none", 4, f'stroke="{AMBER}" stroke-width="2"'))
    b.append(text5("YOU", 230, 486, 3, AMBER, anchor="center"))
    b.append(text5("FLOOR MAP", MW / 2, 16, 3, CYAN_D, anchor="center"))
    add("ui/monitor_map", MW, MH, "".join(b), d)
    # 地图按钮（单个摄像头按钮 3 态）
    for name, fill, stroke, txt in (("cam_btn", "#10202a", CYAN_D, CYAN),
                                    ("cam_btn_hover", "#17303c", CYAN, WHITE),
                                    ("cam_btn_active", "#1d4a4a", GREEN, WHITE)):
        b = [rect(2, 2, 156, 52, fill, 6),
             rect(2, 2, 156, 52, "none", 6, f'stroke="{stroke}" stroke-width="3"'),
             text5("CAM", 16, 22, 3, txt),
             text5("00", 84, 18, 4, txt)]
        if name.endswith("active"):
            b.append(circ(142, 14, 6, RED))
        add(f"ui/{name}", 160, 56, "".join(b), d)

    # ---- 门 / 灯 按钮（HUD 用，带按下态） ----
    for key, base, glowc, icon in (("door", "#c8443f", "#ff7b63", "door"),
                                   ("light", "#3f7fc8", "#7fd0ff", "light")):
        for state in ("off", "on"):
            col = glowc if state == "on" else base
            b = [rect(6, 6, 148, 148, "#0d0a12", 16),
                 rect(12, 12, 136, 136, col, 12),
                 rect(12, 12, 136, 44, WHITE, 12, 'opacity="0.16"')]
            if state == "on":
                b.insert(0, rect(0, 0, 160, 160, col, 20,
                                 'opacity="0.4" filter="url(#d_b8)"'))
            if icon == "door":
                b.append(rect(46, 44, 68, 72, "#2a1016", 5, 'opacity="0.75"'))
                b += [line(46, 58 + k * 16, 114, 58 + k * 16, "#2a1016", 6,
                           'opacity="0.65"') for k in range(4)]
            else:
                b.append(poly([(80, 42), (108, 92), (52, 92)], "#10202e",
                              'opacity="0.8"'))
                b.append(rect(70, 92, 20, 20, "#10202e", 3, 'opacity="0.8"'))
                b.append("".join(line(80 + 34 * math.cos(math.radians(a)),
                                      70 + 34 * math.sin(math.radians(a)),
                                      80 + 48 * math.cos(math.radians(a)),
                                      70 + 48 * math.sin(math.radians(a)),
                                      "#10202e", 5, 'opacity="0.6"')
                                 for a in (-140, -110, -70, -40)))
            b.append(rect(12, 12, 136, 136, "none", 12,
                          f'stroke="{INK}" stroke-width="4" opacity="0.7"'))
            add(f"ui/btn_{key}_{state}", 160, 160, "".join(b), d)

    # ---- 电量条 / 用电量条：只出外框 + 字 + 凹槽 ----
    #
    # 2026-08-27 改版：条子本身交给 Godot 内置的 ProgressBar 实时画
    # （background + fill 两个 StyleBoxFlat），不再是贴图，也不再分格。
    # 于是这里不出 power_fill_{green,amber,red} 和 usage_1..5 了。
    #
    # 凹槽比 ProgressBar 的矩形四边各大 3 px，所以填充到 100% 也压不到描边。
    #   power  凹槽 (14,44,392,38)   ->  条 (17,47,386,32)
    #   usage  凹槽 (14,38,212,34)   ->  条 (17,41,206,28)
    def socket(x, y, w, h):
        return (rect(x, y, w, h, "#141922", 4)
                + rect(x, y, w, h, "none", 4,
                       f'stroke="{METAL_D}" stroke-width="2"'))

    add("ui/power_frame", 420, 96, "".join([
        rect(0, 0, 420, 96, "#0c0f14", 8),
        rect(0, 0, 420, 96, "none", 8, f'stroke="{METAL_D}" stroke-width="3"'),
        text5("POWER LEFT", 16, 14, 3, GREY),
        socket(14, 44, 392, 38)]), d)

    add("ui/usage_frame", 240, 84, "".join([
        rect(0, 0, 240, 84, "#0c0f14", 8),
        rect(0, 0, 240, 84, "none", 8, f'stroke="{METAL_D}" stroke-width="3"'),
        text5("USAGE", 14, 12, 3, GREY),
        socket(14, 38, 212, 34)]), d)

    # ---- 时钟数码管：0-9 / : / AM ----
    cells = list("0123456789") + [":", "A"]
    for ch in cells:
        name = {"..": "dot", ":": "colon"}.get(ch, ch)
        if ch == ":":
            b = circ(32, 30, 9, CYAN) + circ(32, 74, 9, CYAN)
            add("ui/seg_colon", 64, 104, b, d)
        elif ch == "A":
            b = text5("AM", 6, 30, 8, CYAN)
            add("ui/seg_am", text5_w("AM", 8) + 12, 104, b, d)
        else:
            add(f"ui/seg_{name}", 72, 104, seg7(ch, 8, 8, 56, 88), d)
    # 整块时钟底板
    b = [rect(0, 0, 330, 130, "#0a0d12", 10),
         rect(0, 0, 330, 130, "none", 10, f'stroke="{METAL_D}" stroke-width="3"'),
         seg7("1", 24, 20, 56, 88), seg7("2", 96, 20, 56, 88),
         circ(178, 44, 8, CYAN), circ(178, 84, 8, CYAN),
         text5("AM", 208, 46, 8, CYAN)]
    add("ui/clock_panel", 330, 130, "".join(b), d)
    # 夜数牌
    for n in range(1, 8):
        b = [rect(0, 0, 300, 110, "#0a0d12", 10),
             rect(0, 0, 300, 110, "none", 10, f'stroke="{GOLD_D}" stroke-width="3"'),
             text5("NIGHT", 24, 24, 6, GOLD),
             text5(str(n), 250, 22, 9, GOLD, anchor="center")]
        add(f"ui/night_{n}", 300, 110, "".join(b), d)

    # ---- 七段数码管 0-9 横向图集 (Sprite2D: hframes=10, frame=n) ----
    add("ui/seg_strip", 72 * 10, 104,
        "".join(seg7(str(i), 8 + i * 72, 8, 56, 88) for i in range(10)), d)

    # ---- 数字条 0-9 + %  (Sprite2D: hframes=11, frame=n 直接切) ----
    NUM_CW, NUM_CH, NUM_PX = 52, 64, 8
    _chars = "0123456789%"
    nb = []
    for i, ch in enumerate(_chars):
        nb.append(text5(ch, i * NUM_CW + (NUM_CW - text5_w(ch, NUM_PX)) / 2.0,
                        (NUM_CH - NUM_PX * 7) / 2.0, NUM_PX, WHITE))
    add("ui/num_strip", NUM_CW * len(_chars), NUM_CH, "".join(nb), d)

    # ---- LOGO ----
    LW, LH = 900, 380
    b = [rect(0, 0, LW, LH, "#000000", 0, 'opacity="0"'),
         ell(LW / 2, 120, 360, 118, RED_D, 'opacity="0.22"')]
    b.append(at(ani_head(C_BEAR, 0.16, "glow", True, 0.0, 1.0, -5), LW / 2, 112, 0.92))
    b.append(text5("MIDNIGHT AT", LW / 2, 186, 6, CREAM, anchor="center"))
    b.append(text5("MARLOW'S", LW / 2, 238, 11, GOLD, anchor="center"))
    b.append(rect(LW / 2 - 210, 330, 420, 5, RED, 2))
    b.append(text5("FIVE NIGHTS ON THE CLOCK", LW / 2, 346, 3, GREY,
                   anchor="center"))
    add("ui/logo", LW, LH, "".join(b), d)
    # 每个摄像头的英文标签（免字体，直接贴图）
    for cm in CAM_META:
        num = cm["id"][3:5]
        en = dict(cam01="STAGE", cam02="DINING", cam03="PARTY", cam04="BACKSTAGE",
                  cam05="KITCHEN", cam06="WEST HALL", cam07="WEST CORNER",
                  cam08="EAST HALL", cam09="EAST CORNER", cam10="STORAGE",
                  cam11="ARCADE")[cm["id"][:5]]
        s = f"CAM {num}  {en}"
        add(f"ui/camlabel_{num}", text5_w(s, 4) + 24, 44,
            rect(0, 0, text5_w(s, 4) + 24, 44, "#0b1014", 6, 'opacity="0.75"') +
            text5(s, 12, 10, 4, CYAN), d)

    # ---- 提示 / 文本面板 ----
    b = [rect(0, 0, 820, 300, "#0b0e14", 12, 'opacity="0.95"'),
         rect(0, 0, 820, 300, "none", 12, f'stroke="{METAL_D}" stroke-width="4"'),
         rect(14, 14, 792, 272, "none", 8, f'stroke="{CYAN_D}" stroke-width="2"'),
         circ(40, 40, 8, RED), circ(66, 40, 8, AMBER), circ(92, 40, 8, GREEN)]
    add("ui/dialog_panel", 820, 300, "".join(b), d)

    b = [poly([(6, 8), (500, 2), (512, 660), (12, 668)], PAPER),
         poly([(6, 8), (500, 2), (512, 660), (12, 668)], "none",
              f'stroke="{WOOD_D}" stroke-width="3" opacity="0.4"')]
    b += [rect(40, 60 + i * 34, 420 - (i % 4) * 70, 7, "#5b5140", 2,
               'opacity="0.35"') for i in range(16)]
    b.append(text5("NIGHT SHIFT NOTES", 60, 20, 4, "#6b5f48"))
    add("ui/note_paper", 520, 680, "".join(b), d)

    # ---- 摄像头切换 / 状态小件 ----
    add("ui/monitor_tab", 420, 90,
        "".join([rect(0, 20, 420, 70, "#151922", 10),
                 rect(0, 20, 420, 70, "none", 10, f'stroke="{METAL_D}" stroke-width="3"'),
                 poly([(210, 4), (240, 34), (180, 34)], CYAN),
                 text5("CAMERAS", 210, 52, 5, CYAN, anchor="center")]), d)
    # 监控标签的「已举起」态：箭头朝下 + 高亮
    add("ui/monitor_tab_on", 420, 90,
        "".join([rect(0, 20, 420, 70, "#1d3a3a", 10),
                 rect(0, 20, 420, 70, "none", 10, f'stroke="{GREEN}" stroke-width="3"'),
                 rect(6, 26, 408, 22, WHITE, 8, 'opacity="0.07"'),
                 poly([(210, 34), (240, 4), (180, 4)], GREEN),
                 text5("CAMERAS", 210, 52, 5, WHITE, anchor="center"),
                 circ(384, 14, 6, RED)]), d)
    add("ui/audio_only", SCR_W, SCR_H,
        "".join([rect(0, 0, SCR_W, SCR_H, "#05060a"),
                 text5("AUDIO ONLY", SCR_W / 2, SCR_H / 2 - 40, 10, GREY,
                       anchor="center"),
                 text5("VIDEO FEED DISABLED", SCR_W / 2, SCR_H / 2 + 40, 4, GREY_D,
                       anchor="center")]), d)
    add("ui/no_signal", SCR_W, SCR_H,
        "".join([rect(0, 0, SCR_W, SCR_H, "#0a0a0e"),
                 "".join(rect(0, i * 40, SCR_W, 20, WHITE, 0, 'opacity="0.02"')
                         for i in range(18)),
                 text5("NO SIGNAL", SCR_W / 2, SCR_H / 2 - 30, 10, "#3a4048",
                       anchor="center")]), d)
    add("ui/warning_frame", SCR_W, SCR_H,
        "".join([rect(0, 0, SCR_W, SCR_H, "none", 0,
                      f'stroke="{RED}" stroke-width="18" opacity="0.85"'),
                 rect(0, 0, SCR_W, SCR_H, "url(#warn_g)"),
                 text5("WARNING", SCR_W / 2, 40, 6, RED, anchor="center")]),
        d + rgrad("warn_g", [(0.6, RED, 0.0), (1, RED, 0.35)]))
    add("ui/rec_dot", 64, 64, circ(32, 32, 14, RED) +
        circ(32, 32, 22, RED, 'opacity="0.35" filter="url(#d_b3)"'), d)
    add("ui/signal_bars", 96, 64,
        "".join(rect(6 + i * 22, 52 - i * 14, 16, 10 + i * 14, CYAN, 2,
                     f'opacity="{0.4 + i * 0.2:.1f}"') for i in range(4)), d)
    add("ui/cursor", 40, 40,
        poly([(4, 2), (34, 20), (20, 22), (14, 36)], WHITE) +
        poly([(4, 2), (34, 20), (20, 22), (14, 36)], "none",
             f'stroke="{INK}" stroke-width="3"'), d)
    # 小图标
    icons = {
        "battery": (rect(4, 14, 44, 28, "none", 4, f'stroke="{GREEN}" stroke-width="4"') +
                    rect(48, 22, 8, 12, GREEN, 2) + rect(10, 20, 30, 16, GREEN, 2)),
        "camera": (rect(4, 16, 34, 26, CYAN, 4) +
                   poly([(40, 22), (58, 14), (58, 44), (40, 36)], CYAN)),
        "door": (rect(10, 6, 40, 50, AMBER, 3) + circ(42, 32, 4, INK)),
        "light": (poly([(30, 8), (46, 36), (14, 36)], AMBER) + rect(24, 36, 12, 12, AMBER, 2)),
        "clock": (circ(30, 30, 24, "none", f'stroke="{CYAN}" stroke-width="4"') +
                  line(30, 30, 30, 16, CYAN, 4) + line(30, 30, 41, 34, CYAN, 4)),
        "warning": (poly([(30, 6), (56, 52), (4, 52)], "none",
                         f'stroke="{RED}" stroke-width="4"') +
                    rect(27, 20, 6, 18, RED, 2) + rect(27, 42, 6, 6, RED, 2)),
        "fan": (circ(30, 30, 22, "none", f'stroke="{METAL_L}" stroke-width="3"') +
                "".join(ell(30 + 12 * math.cos(math.radians(a)),
                            30 + 12 * math.sin(math.radians(a)), 11, 5, METAL_L,
                            f'transform="rotate({a} {30 + 12 * math.cos(math.radians(a)):.1f} '
                            f'{30 + 12 * math.sin(math.radians(a)):.1f})" opacity="0.8"')
                        for a in (0, 120, 240))),
        "mute": (poly([(8, 22), (20, 22), (34, 10), (34, 50), (20, 38), (8, 38)], GREY) +
                 line(40, 18, 56, 42, RED, 5) + line(56, 18, 40, 42, RED, 5)),
    }
    for k, v in icons.items():
        add(f"ui/icon_{k}", 64, 64, v, d)


# ============================================================================
#  监控平板 —— 完全举起、挡在脸前的第一人称视角 (1280x720)
#  屏幕区域镂空：把摄像头画面放在这张图【下面】即可
# ============================================================================
def _round_poly(pts, r):
    """任意多边形的圆角路径。"""
    def unit(a, b):
        dx, dy = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dy) or 1.0
        return (dx / L, dy / L)

    n = len(pts)
    d = []
    for i in range(n):
        p, pp, pn = pts[i], pts[(i - 1) % n], pts[(i + 1) % n]
        u1, u2 = unit(p, pp), unit(p, pn)
        a = (p[0] + u1[0] * r, p[1] + u1[1] * r)
        b = (p[0] + u2[0] * r, p[1] + u2[1] * r)
        d.append(("M" if i == 0 else "L") + f" {a[0]:.2f} {a[1]:.2f}")
        d.append(f"Q {p[0]:.2f} {p[1]:.2f} {b[0]:.2f} {b[1]:.2f}")
    return " ".join(d) + " Z"


# 机身 / 屏幕的四角（下沿更宽 = 离脸更近的透视）
TB_OUT = [(40, 4), (1240, 4), (1276, 716), (4, 716)]
TB_SCR = [(88, 44), (1192, 44), (1214, 592), (66, 592)]
TB_BODY = "#2b313d"; TB_DARK = "#1b1f27"; TB_LIGHT = "#3d4657"; TB_EDGE = "#151920"


def _tb_thumb():
    """戴手套的拇指（原点在袖口底部中心，指尖朝上）。"""
    return "".join([
        ell(0, 34, 48, 100, "#39404e"),
        ell(0, -50, 42, 46, "#39404e"),
        ell(-10, 10, 30, 68, "#4a5364", 'opacity="0.5"'),
        ell(-8, -58, 22, 24, "#4a5364", 'opacity="0.45"'),
        path("M -32 -34 Q 0 -66 32 -34", "none",
             'stroke="#1d212a" stroke-width="4" opacity="0.65"'),
        path("M -20 -6 Q 0 -18 20 -6", "none",
             'stroke="#1d212a" stroke-width="3" opacity="0.4"'),
        rect(-52, 104, 104, 46, "#2c323e", 10),
        rect(-52, 104, 104, 12, "#596274", 6, 'opacity="0.45"'),
        "".join(line(-44 + i * 18, 118, -44 + i * 18, 146, "#1d212a", 3,
                     'opacity="0.35"') for i in range(6)),
    ])


def _tb_shell(hands=True):
    b = []
    # --- 机身 ---
    b.append(path(_round_poly(TB_OUT, 30) + " " + _round_poly(TB_SCR, 16), TB_EDGE,
                  'fill-rule="evenodd"'))
    b.append(path(_round_poly([(46, 10), (1234, 10), (1268, 710), (12, 710)], 26)
                  + " " + _round_poly(TB_SCR, 16), TB_BODY,
                  'fill-rule="evenodd"'))
    # 顶面高光斜边
    b.append(path(_round_poly([(52, 14), (1228, 14), (1232, 38), (48, 38)], 10),
                  TB_LIGHT, 'opacity="0.55"'))
    b.append(path(_round_poly([(20, 690), (1260, 690), (1262, 706), (18, 706)], 8),
                  TB_DARK, 'opacity="0.75"'))
    # 四角橡胶护角
    for (cx, cy, sx, sy) in ((70, 34, 1, 1), (1210, 34, -1, 1),
                             (44, 686, 1, -1), (1236, 686, -1, -1)):
        b.append(path(f"M {cx - 46 * sx} {cy + 40 * sy} L {cx - 46 * sx} {cy - 14 * sy} "
                      f"Q {cx - 44 * sx} {cy - 32 * sy} {cx - 22 * sx} {cy - 32 * sy} "
                      f"L {cx + 34 * sx} {cy - 32 * sy} L {cx + 34 * sx} {cy - 8 * sy} "
                      f"L {cx - 20 * sx} {cy - 8 * sy} L {cx - 20 * sx} {cy + 40 * sy} Z",
                      "#20242e", 'opacity="0.9"'))
    # 侧面音量键 / 电源键
    b.append(rect(0, 250, 14, 96, "#232833", 6))
    b.append(rect(1266, 250, 14, 130, "#232833", 6))
    # --- 屏幕内陷阴影（一半压在镂空区上，会盖住画面边缘）---
    b.append(path(_round_poly(TB_SCR, 16), "none",
                  f'stroke="{TB_EDGE}" stroke-width="14" opacity="0.85"'))
    b.append(path(_round_poly(TB_SCR, 16), "none",
                  'stroke="#000000" stroke-width="26" opacity="0.30"'))
    b.append(path(_round_poly(TB_SCR, 16), "none",
                  f'stroke="{TB_LIGHT}" stroke-width="2" opacity="0.45"'))
    # --- 顶部条 ---
    b.append(circ(640, 24, 8, "#141821"))
    b.append(circ(640, 24, 4, "#2b4a52"))
    b.append(circ(638, 22, 1.6, CYAN, 'opacity="0.8"'))
    b.append(circ(146, 24, 7, GREEN))
    b.append(circ(146, 24, 12, GREEN, 'opacity="0.35" filter="url(#d_b3)"'))
    b.append(text5("LIVE", 166, 18, 3, GREEN))
    b.append(text5("SIG", 1054, 18, 3, "#4d5667"))
    b.append("".join(rect(1104 + i * 16, 32 - i * 6, 10, 6 + i * 6, CYAN, 2,
                          f'opacity="{0.35 + i * 0.2:.2f}"') for i in range(4)))
    for x in (60, 1220):
        b.append(circ(x, 24, 5, "#171b23"))
        b.append(circ(x, 24, 2.4, "#4a5364", 'opacity="0.7"'))
    # --- 下巴：喇叭 / 按钮 / 铭牌 / 电量 ---
    for row in range(2):
        for i in range(8):
            b.append(circ(220 + i * 17, 634 + row * 20, 4.2, "#171b23"))
    b.append(text5("MARLOW SEC-SYS", 392, 620, 3, "#5c6579"))
    b.append(text5("MODEL MK-7", 392, 652, 3, "#454e60"))
    for i, icon in enumerate("<*>"):
        bx = 702 + i * 78
        b.append(rect(bx - 26, 626, 52, 52, "#20252f", 12))
        b.append(rect(bx - 22, 630, 44, 44, "#333b49", 10))
        b.append(rect(bx - 22, 630, 44, 14, "#495365", 10, 'opacity="0.35"'))
        b.append(text5(icon, bx, 642, 4, "#8b96aa", anchor="center"))
    b.append(circ(912, 652, 9, RED))
    b.append(circ(912, 652, 15, RED, 'opacity="0.35" filter="url(#d_b3)"'))
    b.append(text5("REC", 932, 644, 3, "#8a4048"))
    b.append(rect(1000, 636, 66, 32, "none", 5,
                  'stroke="#4a5364" stroke-width="4"'))
    b.append(rect(1066, 645, 8, 14, "#4a5364", 2))
    b.append("".join(rect(1007 + i * 20, 643, 15, 18, GREEN, 2) for i in range(3)))
    # --- 磨损：胶带 / 贴纸 / 划痕 ---
    b.append(at(rect(-58, -20, 116, 40, "#c9bb92", 2, 'opacity="0.28"'),
                1262, 430, 1.0, rot=84))
    b.append(at(poly(star(0, 0, 19, 9), GOLD, 'opacity="0.5"'), 1204, 700, 1.0, rot=12))
    rng = random.Random(42)
    for _ in range(14):
        x0 = rng.uniform(20, 1240); y0 = rng.uniform(600, 706)
        b.append(line(x0, y0, x0 + rng.uniform(-70, 70), y0 + rng.uniform(-6, 6),
                      "#5c6579", rng.uniform(1, 2),
                      f'opacity="{rng.uniform(0.06, 0.16):.2f}"'))
    for _ in range(8):
        x0 = rng.uniform(20, 1240); y0 = rng.uniform(10, 44)
        b.append(line(x0, y0, x0 + rng.uniform(-50, 50), y0 + rng.uniform(-4, 4),
                      "#5c6579", 1.4, f'opacity="{rng.uniform(0.06, 0.14):.2f}"'))
    # --- 屏幕玻璃反光（浅，压在画面上）---
    b.append(g("".join([
        poly([(118, 592), (392, 44), (498, 44), (224, 592)], WHITE, 'opacity="0.045"'),
        poly([(536, 592), (810, 44), (858, 44), (584, 592)], WHITE, 'opacity="0.028"'),
    ]), 'clip-path="url(#tb_scr)"'))
    # --- 双手 ---
    if hands:
        b.append(at(_tb_thumb(), 126, 612, 1.04, rot=-17))
        b.append(at(_tb_thumb(), 1156, 612, 1.04, flip=True, rot=17))
    return "".join(b)


def build_tablet():
    W, H = SCR_W, SCR_H
    defs = dark_defs() + f'<clipPath id="tb_scr"><path d="{_round_poly(TB_SCR, 16)}"/></clipPath>'
    add("ui/tablet_full", W, H, _tb_shell(True), defs)
    add("ui/tablet_full_nohands", W, H, _tb_shell(False), defs)

    # 可选的强反光层：铺在画面之上、平板之下
    gl = [g("".join([
        poly([(60, 592), (420, 44), (600, 44), (250, 592)], WHITE, 'opacity="0.07"'),
        poly([(640, 592), (980, 44), (1050, 44), (710, 592)], WHITE, 'opacity="0.05"'),
        poly([(1080, 592), (1200, 300), (1214, 300), (1214, 592)], WHITE,
             'opacity="0.035"'),
        rect(66, 44, 1148, 548, "url(#tb_edge)"),
    ]), 'clip-path="url(#tb_scr)"')]
    add("ui/tablet_glass", W, H, "".join(gl),
        defs + rgrad("tb_edge", [(0.55, "#000000", 0.0), (0.85, "#000000", 0.18),
                                 (1, "#000000", 0.45)]))

    # 收起状态（只露出上边缘，用来做"举起/放下"的起始帧）
    low = [g(_tb_shell(True), 'transform="translate(0,596)"')]
    add("ui/tablet_lowered", W, H, "".join(low), defs)


# ============================================================================
#  摄像头按钮 —— CAM 01…11 各三态，全部放在 texture/cambtn/
# ============================================================================
CAM_EN = {
    "cam01": "STAGE", "cam02": "DINING", "cam03": "PARTY", "cam04": "BACKSTAGE",
    "cam05": "KITCHEN", "cam06": "WEST HALL", "cam07": "WEST CORNER",
    "cam08": "EAST HALL", "cam09": "EAST CORNER", "cam10": "STORAGE",
    "cam11": "ARCADE",
}

BTN_STATES = (
    # name      底色       描边     文字        左侧色条
    ("normal", "#0e1c24", "#2c5f5c", "#6fb8ae", "#2c5f5c"),
    ("hover",  "#17323c", "#7fd6c6", "#f4f2ea", "#7fd6c6"),
    ("active", "#1b4442", "#79c46a", "#f4f2ea", "#79c46a"),
    ("off",    "#161a1e", "#33393f", "#4a5158", "#33393f"),   # 该摄像头故障/无信号
)

# ============================================================================
#  商店商品图 (192x192)
# ============================================================================
#  用户令 2026-08-29：商店里每件商品要有 png 图。
#
#  尺寸定 **192**（现有 ui/icon 那批是 64）：商店那一行的字是 96px 的中文，
#  64 的图摆在旁边像个错误。192 = 96 的两倍，行高 144 里留得下 24px 上下气口。
#
#  画法沿用 ui/icon 那套：**平涂剪影 + 一个强调色**，不打光不描边。
#  在 2560x1600 上缩到 144 显示，细节多了反而糊成一团。
SHOP_PX = 192


def _q_mark(col=AMBER, w=22):
    """一个粗问号。牛牛爸那件商品的图（用户令：图片是一个问号）。

    **是画出来的不是打的字**：这个文件里的 text5() 是 5x7 点阵字，
    放到 192px 会变成一堆大方块；而 resvg 不渲染 <text>，用不了真字体。
    所以问号就是"一段圆弧 + 一竖 + 一个点"，三笔画出来的。
    """
    k = 'stroke="%s" stroke-width="%d" stroke-linecap="round"' % (col, w)
    return (path("M 60 68 A 36 36 0 1 1 96 104 L 96 116", "none", k)
            + circ(96, 150, 13, col))


def build_shop():
    d = dark_defs()

    # 摄像头：机身 + 镜头锥 + 吊架，机身上一颗红色录制灯
    add("ui/shop_cam", SHOP_PX, SHOP_PX,
        rect(60, 130, 24, 26, METAL_L) + rect(36, 152, 72, 14, METAL_L, 6)
        + rect(20, 60, 100, 70, CYAN, 12)
        + poly([(120, 72), (172, 46), (172, 144), (120, 118)], CYAN)
        + circ(44, 80, 9, RED), d)

    # 手电筒：筒身 + 灯头 + 光锥。等级同时管光圈大小和亮度，所以光锥是主角。
    #
    # **光锥只能是一块不透明的亮色**（2026-08-29 返工两次）：
    # 第一版是一整块 opacity=0.30 的琥珀，叠在近黑的商店底上算出来是
    # (89,76,47) —— 一块暗棕色三角，整个图看着像个喇叭而不是手电。
    # 改成「里层实心 + 外层 0.28」之后外层还是同一个毛病：0.28 算出来是
    # (81,71,57)，比机身的 METAL_L(129,141,157) 还暗，看着像喇叭外壳。
    # 平涂图标里的「光」只能靠**比周围实物更亮**来表达，半透明一律无效。
    add("ui/shop_torch", SHOP_PX, SHOP_PX,
        poly([(130, 58), (188, 30), (188, 162), (130, 134)], EYEG)
        + rect(16, 80, 80, 32, METAL_L, 10)
        + rect(36, 70, 22, 12, METAL_D, 4)
        + poly([(94, 62), (132, 46), (132, 146), (94, 130)], CYAN), d)

    # 电池：外壳描边 + 正极帽 + 里面的电量块（跟 ui/icon_battery 一个画法，放大版）
    add("ui/shop_battery", SHOP_PX, SHOP_PX,
        rect(16, 52, 140, 88, "none", 12,
             'stroke="%s" stroke-width="10"' % GREEN)
        + rect(158, 78, 18, 36, GREEN, 6)
        + rect(32, 68, 108, 56, GREEN, 6), d)

    # 电源耐用度：电源盒 + 两个接线柱 + 一道闪电
    add("ui/shop_power", SHOP_PX, SHOP_PX,
        rect(56, 26, 22, 20, METAL_D, 4) + rect(114, 26, 22, 20, METAL_D, 4)
        + rect(34, 44, 124, 118, METAL_L, 16)
        + poly([(106, 60), (70, 108), (94, 108), (84, 150), (122, 98),
                (98, 98)], AMBER), d)

    # 燕子管道回声检测系统：管道 + 法兰 + 拾音头 + 三道回声弧。
    #
    # 弧是**整半圆、圆心落在拾音头顶边**（第一版是四分之一弧且起点埋在盒子里，
    # 缩到 144 看着像个歪掉的 wifi）。半圆的两个端点正好贴着盒子左右，
    # 一眼看出是"从这里发出去的"。
    waves = "".join(
        path("M %d 62 A %d %d 0 0 1 %d 62" % (96 - r, r, r, 96 + r), "none",
             'stroke="%s" stroke-width="8" opacity="%.2f" '
             'stroke-linecap="round"' % (CYAN, o))
        for r, o in ((26, 0.95), (40, 0.6), (54, 0.35)))
    add("ui/shop_echo", SHOP_PX, SHOP_PX,
        waves
        + rect(8, 106, 176, 52, METAL_L, 10)
        + rect(46, 96, 16, 72, METAL_D, 4) + rect(126, 96, 16, 72, METAL_D, 4)
        + rect(74, 62, 44, 46, CYAN, 8), d)

    # 记忆消除器：脑袋剪影 + 里面一团记忆的卷曲 + 一块正在擦过去的橡皮 + 橡皮屑。
    #
    # 这件商品**免费而且不可逆**（点两下就把整个存档归零），所以图上要一眼
    # 看出「有东西正在被抹掉」——光画一块橡皮会被当成文具，光画脑袋会被当成头像。
    add("ui/shop_wipe", SHOP_PX, SHOP_PX,
        circ(80, 96, 50, METAL_L) + rect(56, 96, 56, 64, METAL_L, 12)
        + path("M 56 90 C 70 64 100 78 94 102 C 88 124 60 118 60 104", "none",
               'stroke="%s" stroke-width="9" stroke-linecap="round"' % CYAN)
        + g(rect(92, 74, 90, 48, AMBER, 8) + rect(92, 74, 26, 48, CREAM, 8),
            'transform="rotate(-28 137 98)"')
        + circ(176, 62, 8, CREAM, 'opacity="0.85"')
        + circ(190, 86, 6, CREAM, 'opacity="0.6"')
        + circ(164, 40, 5, CREAM, 'opacity="0.45"'), d)

    # 牛来升级系统：牛头剪影 + 右下角一个绿色升级徽章。
    #
    # 徽章**放右下角而不是头顶**：牛角本来就顶到 y=50，头顶再压一个箭头
    # 会跟角糊成一坨；缩到 144 显示时，角落里那个圆反而是最先认出来的东西。
    add("ui/shop_niulai", SHOP_PX, SHOP_PX,
        path("M 58 92 Q 40 62 60 50", "none",
             'stroke="%s" stroke-width="12" stroke-linecap="round"' % CREAM)
        + path("M 134 92 Q 152 62 132 50", "none",
               'stroke="%s" stroke-width="12" stroke-linecap="round"' % CREAM)
        + ell(48, 104, 20, 12, AMBER) + ell(144, 104, 20, 12, AMBER)
        + ell(96, 126, 44, 40, AMBER)
        + circ(80, 116, 6, INK) + circ(112, 116, 6, INK)
        + ell(96, 150, 24, 15, CREAM)
        + circ(152, 150, 32, GREEN)
        + poly([(152, 130), (172, 152), (161, 152), (161, 170),
                (143, 170), (143, 152), (132, 152)], WHITE), d)

    # agent 牛来：一块显示器 + 屏幕里的牛头 + 两条走线。
    #
    # 它「能控制电子世界」，所以图上的重点是**牛来在屏幕里面**，
    # 不是牛来拿着电脑 —— 前者一眼看出是数字化的它，后者只是个上网的牛。
    add("ui/shop_agent", SHOP_PX, SHOP_PX,
        rect(84, 148, 24, 16, METAL_L) + rect(58, 164, 76, 14, METAL_L, 6)
        + rect(16, 30, 160, 118, METAL_L, 12)
        + rect(28, 42, 136, 94, INK, 8)
        + line(36, 56, 62, 56, CYAN, 5) + circ(36, 56, 6, CYAN)
        + line(130, 122, 156, 122, CYAN, 5) + circ(156, 122, 6, CYAN)
        + ell(70, 78, 13, 8, AMBER) + ell(122, 78, 13, 8, AMBER)
        + ell(96, 90, 30, 26, AMBER)
        + circ(86, 84, 4, INK) + circ(106, 84, 4, INK)
        + ell(96, 105, 17, 11, CREAM), d)

    # 牛牛爸：一个问号（用户令）。**这件商品故意不画实物** ——
    # 买之前不知道买的是什么，就是它的卖点。
    add("ui/shop_papa", SHOP_PX, SHOP_PX, _q_mark(), d)


BTN_W, BTN_H = 240, 76


def build_cam_buttons():
    for cm in CAM_META:
        key = cm["id"][:5]                    # cam01
        num = key[3:5]
        en = CAM_EN[key]
        for name, bg, bd, tx, accent in BTN_STATES:
            b = [rect(2, 2, BTN_W - 4, BTN_H - 4, bg, 9),
                 rect(2, 2, BTN_W - 4, BTN_H - 4, "none", 9,
                      f'stroke="{bd}" stroke-width="3"')]
            if name in ("hover", "active"):
                b.append(rect(7, 7, BTN_W - 14, 22, WHITE, 8, 'opacity="0.07"'))
            b += [rect(5, 12 + i * 8, BTN_W - 10, 2, "#000000", 0, 'opacity="0.10"')
                  for i in range(7)]
            b.append(rect(13, 16, 7, BTN_H - 32, accent, 3))
            b.append(text5("CAM " + num, 32, 15, 4, tx))
            b.append(text5(en, 32, 46, 3, tx, extra='opacity="0.85"'))
            if name == "active":
                b.append(circ(BTN_W - 26, 21, 6, RED))
                b.append(circ(BTN_W - 26, 21, 11, RED,
                              'opacity="0.45" filter="url(#d_b3)"'))
            if name == "off":
                b.append(line(30, 20, BTN_W - 30, BTN_H - 22, "#3f464d", 3,
                              'opacity="0.7"'))
            add(f"ui/cambtn/{key}_{name}", BTN_W, BTN_H, "".join(b), dark_defs())
        cm["button"] = f"ui/cambtn/{key}_normal.png"
        cm["button_states"] = [f"ui/cambtn/{key}_{n}.png" for n, *_ in BTN_STATES]
        cm["label_en"] = en


# ============================================================================
#  程序化位图特效（numpy + PIL）
# ============================================================================
def _np():
    import numpy as np
    return np


def fx_static(seed, alpha=255, contrast=1.0):
    def fn(w, h):
        np = _np()
        from PIL import Image
        rng = np.random.default_rng(seed)
        n = rng.integers(0, 256, (h, w)).astype(np.float32)
        n = np.clip((n - 128) * contrast + 128, 0, 255)
        # 少量水平拉丝，更像模拟信号
        band = rng.integers(0, 4, (h, 1)).astype(np.float32) * 6.0
        n = np.clip(n + band, 0, 255).astype(np.uint8)
        a = np.full((h, w), alpha, np.uint8) if alpha >= 255 else \
            (n.astype(np.float32) * (alpha / 255.0)).astype(np.uint8)
        arr = np.dstack([n, n, n, a])
        return Image.fromarray(arr, "RGBA")
    return fn


def fx_static_heavy(seed):
    def fn(w, h):
        np = _np()
        from PIL import Image
        rng = np.random.default_rng(seed)
        n = rng.integers(30, 235, (h, w)).astype(np.float32)
        for _ in range(9):                       # 撕裂条
            y = rng.integers(0, h - 20)
            hh = int(rng.integers(6, 40))
            sh = int(rng.integers(-90, 90))
            n[y:y + hh] = np.roll(n[y:y + hh], sh, axis=1)
            n[y:y + hh] *= float(rng.uniform(0.75, 1.35))
        n = np.clip(n, 0, 255).astype(np.uint8)
        a = np.clip(n.astype(np.float32) * 0.75 + 40, 0, 255).astype(np.uint8)
        return Image.fromarray(np.dstack([n, n, n, a]), "RGBA")
    return fn


def fx_scanlines(period=4, strength=0.30):
    def fn(w, h):
        np = _np()
        from PIL import Image
        a = np.zeros((h, w), np.float32)
        a[::period] = 255.0 * strength
        a[1::period] = 255.0 * strength * 0.55
        z = np.zeros((h, w), np.uint8)
        return Image.fromarray(np.dstack([z, z, z, a.astype(np.uint8)]), "RGBA")
    return fn


def fx_vignette(power=2.2, strength=0.92, tint=(0, 0, 0)):
    def fn(w, h):
        np = _np()
        from PIL import Image
        yy, xx = np.mgrid[0:h, 0:w]
        dx = (xx - w / 2.0) / (w / 2.0)
        dy = (yy - h / 2.0) / (h / 2.0)
        r = np.sqrt(dx * dx + dy * dy) / math.sqrt(2)
        a = np.clip((r ** power) * 255.0 * strength / 0.55, 0, 255).astype(np.uint8)
        ch = [np.full((h, w), c, np.uint8) for c in tint]
        return Image.fromarray(np.dstack(ch + [a]), "RGBA")
    return fn


def fx_grain(seed=3, strength=0.12):
    def fn(w, h):
        np = _np()
        from PIL import Image
        rng = np.random.default_rng(seed)
        n = rng.normal(128, 34, (h, w))
        n = np.clip(n, 0, 255).astype(np.uint8)
        a = np.full((h, w), int(255 * strength), np.uint8)
        return Image.fromarray(np.dstack([n, n, n, a]), "RGBA")
    return fn


def fx_radial(color=(255, 255, 255), power=1.6, inner=0.0):
    def fn(w, h):
        np = _np()
        from PIL import Image
        yy, xx = np.mgrid[0:h, 0:w]
        dx = (xx - w / 2.0) / (w / 2.0)
        dy = (yy - h / 2.0) / (h / 2.0)
        r = np.clip(np.sqrt(dx * dx + dy * dy), 0, 1)
        a = np.clip((1.0 - r) ** power * 255.0, 0, 255)
        a[r < inner] = 255
        ch = [np.full((h, w), c, np.uint8) for c in color]
        return Image.fromarray(np.dstack(ch + [a.astype(np.uint8)]), "RGBA")
    return fn


def fx_light_cone(color=(255, 226, 160), spread=0.55):
    def fn(w, h):
        np = _np()
        from PIL import Image
        yy, xx = np.mgrid[0:h, 0:w]
        dx = (xx - w / 2.0) / (w / 2.0)
        dy = yy / float(h)
        ang = np.abs(dx) / np.maximum(dy, 1e-3)
        a = np.clip(1.0 - ang / spread, 0, 1) * np.clip(1.0 - dy, 0, 1) ** 1.2
        a = (a * 255).astype(np.uint8)
        ch = [np.full((h, w), c, np.uint8) for c in color]
        return Image.fromarray(np.dstack(ch + [a]), "RGBA")
    return fn


def fx_dust(seed=11, n=260):
    def fn(w, h):
        from PIL import Image, ImageDraw, ImageFilter
        rng = random.Random(seed)
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        dr = ImageDraw.Draw(im)
        for _ in range(n):
            x, y = rng.uniform(0, w), rng.uniform(0, h)
            r = rng.uniform(0.8, 3.4)
            a = int(rng.uniform(40, 190))
            dr.ellipse([x - r, y - r, x + r, y + r], fill=(236, 226, 200, a))
        return im.filter(ImageFilter.GaussianBlur(0.7))
    return fn


def fx_splat(seed=5, color=(24, 20, 26)):
    def fn(w, h):
        from PIL import Image, ImageDraw, ImageFilter
        rng = random.Random(seed)
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        dr = ImageDraw.Draw(im)
        cx, cy = w / 2.0, h / 2.0
        for _ in range(7):
            r = rng.uniform(w * 0.10, w * 0.22)
            x = cx + rng.uniform(-w * 0.10, w * 0.10)
            y = cy + rng.uniform(-h * 0.10, h * 0.10)
            dr.ellipse([x - r, y - r * 0.86, x + r, y + r * 0.86], fill=color + (235,))
        for _ in range(34):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(w * 0.16, w * 0.46)
            r = rng.uniform(2.0, 11.0)
            x, y = cx + math.cos(a) * d, cy + math.sin(a) * d * 0.8
            dr.ellipse([x - r, y - r, x + r, y + r], fill=color + (215,))
        return im.filter(ImageFilter.GaussianBlur(1.4))
    return fn


def fx_carpet(seed=21, base=(74, 29, 44), spec=(95, 38, 55)):
    def fn(w, h):
        np = _np()
        from PIL import Image
        rng = np.random.default_rng(seed)
        n = rng.random((h, w))
        arr = np.zeros((h, w, 4), np.uint8)
        for i in range(3):
            arr[:, :, i] = (base[i] + (spec[i] - base[i]) * (n > 0.62)).astype(np.uint8)
        arr[:, :, 3] = 255
        arr[::8, :, :3] = (arr[::8, :, :3] * 0.86).astype(np.uint8)
        return Image.fromarray(arr, "RGBA")
    return fn


def fx_metal(seed=31):
    def fn(w, h):
        np = _np()
        from PIL import Image
        rng = np.random.default_rng(seed)
        base = np.full((h, w), 78.0)
        base += rng.normal(0, 7, (h, w))
        base[::16] -= 22
        base[:, ::16] -= 22
        v = np.clip(base, 0, 255).astype(np.uint8)
        arr = np.dstack([v, (v * 1.05).clip(0, 255).astype(np.uint8),
                         (v * 1.15).clip(0, 255).astype(np.uint8),
                         np.full((h, w), 255, np.uint8)])
        return Image.fromarray(arr, "RGBA")
    return fn


def build_fx():
    for i in range(8):
        addpng(f"fx/static_{i:02d}", 512, 512, fx_static(100 + i))
        addpng(f"fx/static_alpha_{i:02d}", 512, 512, fx_static(200 + i, alpha=150))
    for i in range(4):
        addpng(f"fx/static_heavy_{i:02d}", SCR_W, SCR_H, fx_static_heavy(300 + i))
    addpng("fx/scanlines", 8, 8, fx_scanlines(4, 0.34))
    addpng("fx/scanlines_fine", 4, 4, fx_scanlines(2, 0.22))
    addpng("fx/vignette", SCR_W, SCR_H, fx_vignette())
    addpng("fx/vignette_soft", SCR_W, SCR_H, fx_vignette(1.7, 0.62))
    addpng("fx/vignette_wide", OFF_W, OFF_H, fx_vignette(2.0, 0.85))
    addpng("fx/grain", 256, 256, fx_grain())
    addpng("fx/flash_white", SCR_W, SCR_H, fx_radial((255, 255, 255), 1.2, 0.12))
    addpng("fx/flash_red", SCR_W, SCR_H, fx_radial((190, 40, 56), 1.6))
    addpng("fx/glow_warm", 512, 512, fx_radial((255, 214, 138), 2.0))
    addpng("fx/glow_cyan", 512, 512, fx_radial((127, 214, 198), 2.0))
    addpng("fx/light_cone", 512, 512, fx_light_cone())
    addpng("fx/dust", 512, 512, fx_dust())
    addpng("fx/oil_splat", 512, 512, fx_splat())
    addpng("tile/carpet", 128, 128, fx_carpet())
    addpng("tile/metal_plate", 128, 128, fx_metal())

    # 风扇 6 帧 + 矢量瓷砖
    for i in range(6):
        add(f"fx/fan_{i:02d}", 160, 200, at(pr_fan(i), 80, 96, 1.3), dark_defs())
    add("tile/floor_check", 128, 128,
        rect(0, 0, 64, 64, FLOOR1) + rect(64, 64, 64, 64, FLOOR1) +
        rect(64, 0, 64, 64, FLOOR2) + rect(0, 64, 64, 64, FLOOR2) +
        rect(0, 0, 128, 128, "none", 0, f'stroke="{INK}" stroke-width="2" opacity="0.4"'))
    add("tile/wall_stripe", 128, 256,
        rect(0, 0, 128, 256, WALL) + rect(0, 0, 64, 256, WALL_L) +
        rect(0, 0, 128, 10, STRIPE2, 0, 'opacity="0.6"'))
    add("tile/wall_wainscot", 128, 128,
        rect(0, 0, 128, 128, WALL_D) + rect(0, 0, 128, 8, STRIPE) +
        rect(6, 20, 116, 96, "none", 4,
             f'stroke="{INK}" stroke-width="3" opacity="0.35"'))
    # 玻璃反光 / 屏幕曲率
    add("fx/screen_curve", SCR_W, SCR_H,
        rect(0, 0, SCR_W, SCR_H, "url(#sc_g)"),
        rgrad("sc_g", [(0.55, WHITE, 0.0), (0.85, WHITE, 0.04), (1, WHITE, 0.10)]))
    # 玻璃裂纹（jumpscare 备用）
    rng = random.Random(9)
    cracks = []
    for _ in range(26):
        a = rng.uniform(0, math.tau)
        x, y = SCR_W / 2, SCR_H / 2
        d = ""
        for k in range(5):
            nx = x + math.cos(a) * rng.uniform(40, 130)
            ny = y + math.sin(a) * rng.uniform(40, 130)
            d += f"{'M' if k == 0 else 'L'} {x:.0f} {y:.0f} L {nx:.0f} {ny:.0f} "
            x, y, a = nx, ny, a + rng.uniform(-0.5, 0.5)
        cracks.append(path(d, "none",
                           f'stroke="{WHITE}" stroke-width="{rng.uniform(1, 3):.1f}" '
                           f'opacity="0.35" stroke-linecap="round"'))
    add("fx/glass_crack", SCR_W, SCR_H, "".join(cracks))



# ============================================================================
#  目录整理：内部 key -> 磁盘上的最终路径
#  （脚本内部还是用 "bg/office_room" 这种短名，写盘时统一翻译）
# ============================================================================
FINAL_PREFIXES = ("office/", "screen/", "cam/", "tile/",
                  "ui/button/", "ui/monitor/", "ui/hud/", "ui/icon/", "ui/panel/",
                  "ui/shop/",
                  "fx/static/", "fx/overlay/", "fx/light/", "fx/prop/")


def remap(key):
    # 已经是最终路径就原样返回（remap 可能被套用两次）
    if key.startswith(FINAL_PREFIXES) or re.match(r"^(char|jumpscare)/[a-z]+/", key):
        return key
    folder, name = key.split("/", 1)

    if folder == "bg":
        M = {"office_room": "office/room", "office_blackout": "office/blackout",
             "title_bg": "screen/title", "night_intro": "screen/night_intro",
             "win_6am": "screen/win_6am", "gameover_bg": "screen/gameover",
             "blackout_screen": "screen/blackout"}
        if name in M:
            return M[name]
        m = re.match(r"office_door_(left|right)_(closed|open)$", name)
        if m:
            return "office/door/%s_%s" % m.groups()
        m = re.match(r"office_light_(left|right)$", name)
        if m:
            return "office/light/%s" % m.group(1)

    if folder == "char":
        who, pose = name.split("_", 1)
        return "char/%s/%s" % (who, pose)

    if folder == "jumpscare":
        who, n = name.rsplit("_", 1)
        return "jumpscare/%s/%s" % (who, n)

    if folder == "ui":
        if name.startswith("cambtn/"):
            return "ui/button/cam/" + name.split("/", 1)[1]
        B = {"btn_door_off": "door_off", "btn_door_on": "door_on",
             "btn_light_off": "light_off", "btn_light_on": "light_on",
             "monitor_tab": "tab_off", "monitor_tab_on": "tab_on",
             "cam_btn": "generic_normal", "cam_btn_hover": "generic_hover",
             "cam_btn_active": "generic_active"}
        if name in B:
            return "ui/button/" + B[name]
        MON = ("monitor_frame", "monitor_map", "audio_only", "no_signal",
               "tablet_full", "tablet_full_nohands", "tablet_glass", "tablet_lowered")
        if name in MON:
            return "ui/monitor/" + name.replace("monitor_", "")
        if name.startswith("icon_"):
            return "ui/icon/" + name[5:]
        if name.startswith("shop_"):
            return "ui/shop/" + name[5:]
        if (name.startswith(("power_", "usage_", "night_", "seg_"))
                or name in ("clock_panel", "num_strip", "rec_dot", "signal_bars",
                            "warning_frame")):
            return "ui/hud/" + name
        if name.startswith("camlabel_") or name in ("logo", "dialog_panel",
                                                    "note_paper", "cursor"):
            return "ui/panel/" + name

    if folder == "fx":
        if name.startswith("static"):
            return "fx/static/" + name.replace("static_", "", 1)
        if name.startswith(("scanlines", "vignette")) or name in (
                "grain", "screen_curve", "glass_crack"):
            return "fx/overlay/" + name
        if name.startswith(("glow_", "flash_")) or name == "light_cone":
            return "fx/light/" + name
        if name.startswith("fan_") or name in ("dust", "oil_splat"):
            return "fx/prop/" + name

    return key          # cam/ 和 tile/ 不动


def remap_deep(obj):
    """把 manifest 里所有 '<folder>/<name>.png' 形式的字符串一起翻译。"""
    if isinstance(obj, str):
        if obj.endswith((".png", ".svg")) and "/" in obj:
            return remap(obj.rsplit(".", 1)[0]) + "." + obj.rsplit(".", 1)[1]
        return obj
    if isinstance(obj, list):
        return [remap_deep(v) for v in obj]
    if isinstance(obj, dict):
        return {k: remap_deep(v) for k, v in obj.items()}
    return obj


# ============================================================================
#  写盘
# ============================================================================
def main():
    import resvg_py
    from PIL import Image

    build_office()
    build_cams()
    build_screens()
    build_jumpscares()
    build_chars()
    build_ui()
    build_shop()
    build_cam_buttons()
    build_tablet()
    build_fx()

    # 只重生成指定前缀的素材:  python _gen_horror_assets.py ui/tablet
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    n_svg = n_png = n_fail = 0
    manifest = dict(
        project="Midnight at Marlow's",
        note="全部素材由 texture/_gen_horror_assets.py 程序化生成，原创设计，可自由修改/商用。",
        screen=[SCR_W, SCR_H], office=[OFF_W, OFF_H],
        office_layout=dict(
            door_left=DOOR_L, door_right=DOOR_R,
            panel_left=list(PANEL_L), panel_right=list(PANEL_R),
            overlays=dict(
                base="bg/office_room.png",
                blackout="bg/office_blackout.png",
                door_left_closed="bg/office_door_left_closed.png",
                door_right_closed="bg/office_door_right_closed.png",
                light_left="bg/office_light_left.png",
                light_right="bg/office_light_right.png"),
            hint="六张图同为 2048x720，直接叠在同一坐标即可；角色在门口时用 char/<key>_door.png "
                 "居中贴到 door_* 的 x+w/2、y=bot。"),
        cameras=CAM_META, characters=CHAR_META,
        map=dict(file="ui/monitor_map.png", size=[460, 560], boxes=MAP_META),
        cam_buttons=dict(folder="ui/cambtn", size=[BTN_W, BTN_H],
                         states=[n for n, *_ in BTN_STATES],
                         naming="ui/cambtn/<camID>_<state>.png"),
        files=[])

    for key, (w, h, text) in sorted(A.items()):
        if only and not remap(key).startswith(only):
            continue
        folder, name = remap(key).rsplit("/", 1)
        d = os.path.join(ROOT, folder)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, name + ".svg"), "w", encoding="utf-8") as f:
            f.write(text)
        n_svg += 1
        try:
            raw = resvg_py.svg_to_bytes(svg_string=text, width=w, height=h)
            if isinstance(raw, list):
                raw = bytes(raw)
            img = Image.open(io.BytesIO(raw)).convert("RGBA")
            if img.size != (w, h):
                img = img.resize((w, h), Image.LANCZOS)
            img.save(os.path.join(d, name + ".png"))
            n_png += 1
            manifest["files"].append(dict(path=key + ".png", w=w, h=h,
                                          src=key + ".svg"))
        except Exception as e:                       # noqa: BLE001
            n_fail += 1
            print("  ! PNG 失败 %s: %s" % (key, e))

    for key, (w, h, fn) in sorted(PNG.items()):
        if only and not remap(key).startswith(only):
            continue
        folder, name = remap(key).rsplit("/", 1)
        d = os.path.join(ROOT, folder)
        os.makedirs(d, exist_ok=True)
        fn(w, h).save(os.path.join(d, name + ".png"))
        n_png += 1
        manifest["files"].append(dict(path=key + ".png", w=w, h=h,
                                      src="procedural"))

    manifest = remap_deep(manifest)
    with open(os.path.join(ROOT, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)

    print("SVG: %d    PNG: %d    失败: %d    清单: manifest.json" % (n_svg, n_png, n_fail))


if __name__ == "__main__":
    random.seed(7)
    main()
