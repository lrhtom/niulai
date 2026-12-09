# -*- coding: utf-8 -*-
"""2F「员工办公区」平面图 + 点击式漫游导航图。

    python art/script/gen_floor_2f.py

输出两张 PNG 到 art/plan/：
    2f_plan.png    平面图（墙 / 门 / 三光分区 / 改动标号）
    2f_graph.png   导航图（节点 / 边 / 两个环 / 渲染张数）

**这是设计稿不是素材**，不进 texture/，也不被游戏加载 —— 放 art/plan/ 是给人看的。
坐标单位是米，画的时候乘 SCALE 转像素；改尺寸只改上面那批常量就行。

2F 的定位不是我定的：电梯面板里它早就叫「员工办公区 / STAFF OFFICE」
（i18n/ui.csv 的 EL_N_2F），第 2 夜解锁（elevator.gd 的 FLOOR_NIGHT）。
"""

import math
import os

from PIL import Image, ImageDraw, ImageFont

PROJ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FONT_PATH = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")
OUT_DIR = os.path.join(PROJ, "art", "plan")

SCALE = 40                    # px / m
MARGIN = 80
WALL = 7                      # 墙线粗细（px）

# ---------------------------------------------------------------- 配色
# 三光对撞来自 memory/art-style-night-campus：冷白 LED / 应急绿 / 路灯橙。
# 这里用的是它们**很淡的平面图版本** —— 分区靠色相认，不是真实光照。
BG = (252, 252, 250)
INK = (24, 24, 26)
Z_WEST = (223, 233, 243)      # 西翼 冷白 LED
Z_EAST = (219, 240, 224)      # 东翼 应急绿
Z_AXIS = (250, 233, 209)      # 中轴 路灯橙
NEW = (206, 61, 45)           # 改动标记
GREY = (128, 130, 136)

# ---------------------------------------------------------------- 尺寸（米）
ST_W = 3.6                    # 楼梯厅宽
ST_D = 4.6                    # 楼梯厅进深 —— 比走廊深，梯段要占地方，也放得下名字
OFF_W = 7.6                   # 集团员工办公室宽
MGR_W = 4.5                   # 经理办公室宽
AXIS_W = 3.5                  # 中轴（前台竖臂 / 中央路口）宽
FIX_W = 4.8                   # 楼层维修室宽（「楼层维修室」六个字要放得下）

BAND_D = 7.0                  # 办公带进深
COR_D = 2.4                   # 走廊进深
LOB_D = 6.0                   # 前台/电梯厅进深
REST_D = 5.0                  # 休息室进深

ELE_W, ELE_D = 3.0, 3.2       # 电梯轿厢
REST_W = 9.0                  # 休息室宽

# 横向锚点（从左往右累加）
X0 = 0.0
X1 = X0 + ST_W                # 西楼梯厅 右边
X2 = X1 + OFF_W               # 西员工办公室 右边
X3 = X2 + MGR_W               # 经理办公室 右边
X4 = X3 + AXIS_W              # 中轴 右边
X5 = X4 + FIX_W               # 维修室 右边
X6 = X5 + OFF_W               # 东员工办公室 右边
X7 = X6 + ST_W                # 东楼梯厅 右边 = 总宽

# 纵向锚点（从上往下）
Y0 = 0.0                      # 前台 上沿
Y1 = Y0 + LOB_D               # 前台 下沿 = 办公带 上沿
Y2 = Y1 + BAND_D              # 办公带 下沿 = 走廊 上沿
Y3 = Y2 + COR_D               # 走廊 下沿 = 休息室 上沿
Y4 = Y3 + REST_D              # 休息室 下沿

TOTAL_W, TOTAL_H = X7, Y4

# 前台横向：压在中轴上，往两边各鼓一点，好塞下电梯
LOB_L = X3 - 2.2
LOB_R = X4 + 2.2

# ---------------------------------------------------------------- 房间表
# (x0, y0, x1, y1, 名字, 底色, 副标题)
ROOMS = [
    (X0, Y2, X1, Y2 + ST_D, "西楼梯厅", Z_WEST, "新增"),
    (X6, Y2, X7, Y2 + ST_D, "东楼梯厅", Z_EAST, "新增"),

    (X0, Y1, X2, Y2, "集团员工办公室", Z_WEST, "西"),
    (X2, Y1, X3, Y2, "经理办公室", Z_WEST, ""),
    (X4, Y1, X5, Y2, "楼层维修室", Z_EAST, ""),
    (X5, Y1, X6, Y2, "集团员工办公室", Z_EAST, "东"),

    # 中央路口**一间到底**（Y1..Y3）：前台下来、通两条走廊、再往南进休息室，
    # 四个方向都在这一个节点上交汇。切成上下两格的话图上看着像两个房间。
    (X3, Y1, X4, Y3, "中央路口", Z_AXIS, ""),
    (X1, Y2, X3, Y3, "走廊 西", Z_WEST, ""),
    (X4, Y2, X6, Y3, "走廊 东", Z_EAST, ""),

    (LOB_L, Y0, LOB_R, Y1, "前台 / 电梯厅", Z_AXIS, ""),
    (LOB_L - ELE_W, Y0 + 0.9, LOB_L, Y0 + 0.9 + ELE_D, "电梯", Z_AXIS, ""),

    ((X3 + X4) / 2 - REST_W / 2, Y3, (X3 + X4) / 2 + REST_W / 2, Y4,
     "休息室", Z_AXIS, ""),
]

# ---------------------------------------------------------------- 门
# ("h"|"v", 沿墙坐标, 中心, 宽, 标号, 标号偏移米)
#   h = 横墙（y 固定）  v = 竖墙（x 固定）
# 标号偏移是把红圈从门口挪开一点，免得压在房间名上。
DOORS = [
    # 中轴
    ("v", LOB_L, Y0 + 0.9 + ELE_D / 2, 1.6, "", (0, 0)),   # 电梯 <-> 前台
    ("h", Y1, (X3 + X4) / 2, 2.4, "", (0, 0)),             # 前台 <-> 中央路口
    ("h", Y3, (X3 + X4) / 2, 2.0, "", (0, 0)),             # 中央路口 <-> 休息室

    # 四间办公室开向走廊（横墙 Y2）
    ("h", Y2, X1 + 3.0, 1.4, "", (0, 0)),                  # 西办公室
    ("h", Y2, X2 + MGR_W / 2, 1.4, "", (0, 0)),            # 经理办公室
    ("h", Y2, X4 + FIX_W / 2, 1.4, "", (0, 0)),            # 维修室
    ("h", Y2, X6 - 3.0, 1.4, "", (0, 0)),                  # 东办公室

    # 楼梯厅开向走廊（竖墙）—— 标号往走廊那边挪，别压在「西楼梯厅」上
    ("v", X1, Y2 + 1.2, 1.6, "2", (1.5, 0)),
    ("v", X6, Y2 + 1.2, 1.6, "2", (-1.5, 0)),

    # **新增的两扇内门 —— 两个环就靠它们**
    ("v", X2, Y1 + BAND_D * 0.62, 1.3, "1", (-1.5, 0)),    # 西办公室 <-> 经理办公室
    ("v", X5, Y1 + BAND_D * 0.62, 1.3, "1", (1.5, 0)),     # 维修室 <-> 东办公室
]

NEW_DOOR_TAGS = {"1", "2"}


# ================================================================ 工具
def mx(v):
    return MARGIN + v * SCALE


def my(v):
    return MARGIN + v * SCALE


def font(sz):
    return ImageFont.truetype(FONT_PATH, sz)


def text_c(d, xy, s, f, fill=INK):
    b = d.textbbox((0, 0), s, font=f)
    d.text((xy[0] - (b[2] - b[0]) / 2 - b[0], xy[1] - (b[3] - b[1]) / 2 - b[1]),
           s, font=f, fill=fill)


# ================================================================ 平面图
def plan():
    W = int(mx(TOTAL_W) + MARGIN)
    H = int(my(TOTAL_H) + MARGIN + 210)          # 底下留图例
    # 楼梯厅比走廊深，可能探到 TOTAL_H 以下；真探出去就把画布再放高一点
    H = max(H, int(my(Y2 + ST_D) + MARGIN + 210))
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)

    f_room = font(26)
    f_sub = font(19)
    f_small = font(20)
    f_title = font(38)

    # ---- 底色
    for x0, y0, x1, y1, _nm, col, _sub in ROOMS:
        d.rectangle([mx(x0), my(y0), mx(x1), my(y1)], fill=col)

    # ---- 墙
    for x0, y0, x1, y1, _nm, _col, _sub in ROOMS:
        d.rectangle([mx(x0), my(y0), mx(x1), my(y1)], outline=INK, width=WALL)

    # ---- 门洞：拿白色把墙打穿，再画一道开启弧
    for kind, fixed, center, wide, tag, off in DOORS:
        half = wide / 2 * SCALE
        pad = WALL // 2 + 1
        col = NEW if tag in NEW_DOOR_TAGS else GREY
        if kind == "v":
            x = mx(fixed)
            y = my(center)
            d.rectangle([x - pad, y - half, x + pad, y + half], fill=BG)
            d.arc([x - half * 2, y - half, x + half * 2, y + half * 3],
                  180, 270, fill=col, width=3)
        else:
            x = mx(center)
            y = my(fixed)
            d.rectangle([x - half, y - pad, x + half, y + pad], fill=BG)
            d.arc([x - half, y - half * 2, x + half * 3, y + half * 2],
                  90, 180, fill=col, width=3)
        if tag:
            bx = (mx(fixed) if kind == "v" else mx(center)) + off[0] * SCALE
            by = (my(center) if kind == "v" else my(fixed)) + off[1] * SCALE
            d.ellipse([bx - 17, by - 17, bx + 17, by + 17], fill=NEW)
            text_c(d, (bx, by), tag, f_small, fill=(255, 255, 255))

    # ---- 房间名
    for x0, y0, x1, y1, nm, _col, sub in ROOMS:
        if not nm:
            continue
        cx, cy = (mx(x0) + mx(x1)) / 2, (my(y0) + my(y1)) / 2
        if sub:
            text_c(d, (cx, cy - 16), nm, f_room)
            text_c(d, (cx, cy + 18), sub, f_sub, fill=NEW if sub == "新增" else GREY)
        else:
            text_c(d, (cx, cy), nm, f_room)

    # ---- 标题 + 比例
    d.text((MARGIN, 26), "2F  员工办公区 —— 点击式漫游  修订版",
           font=f_title, fill=INK)
    d.text((MARGIN, my(TOTAL_H) + 26),
           "总宽 %.1f m x 进深 %.1f m" % (TOTAL_W, TOTAL_H), font=f_small, fill=GREY)
    # 比例尺
    sy = my(TOTAL_H) + 62
    d.line([MARGIN, sy, MARGIN + 5 * SCALE, sy], fill=INK, width=4)
    for i in range(6):
        d.line([MARGIN + i * SCALE, sy - 8, MARGIN + i * SCALE, sy + 8],
               fill=INK, width=3)
    d.text((MARGIN + 5 * SCALE + 14, sy - 14), "5 m", font=f_small, fill=INK)

    # ---- 图例
    ly = my(TOTAL_H) + 108
    for i, (col, name) in enumerate([
            (Z_WEST, "西翼 冷白 LED"), (Z_AXIS, "中轴 路灯橙"),
            (Z_EAST, "东翼 应急绿")]):
        x = MARGIN + i * 300
        d.rectangle([x, ly, x + 44, ly + 30], fill=col, outline=INK, width=3)
        d.text((x + 58, ly + 2), name, font=f_small, fill=INK)

    ly2 = ly + 52
    d.ellipse([MARGIN - 1, ly2, MARGIN + 33, ly2 + 34], fill=NEW)
    text_c(d, (MARGIN + 16, ly2 + 17), "1", f_small, fill=(255, 255, 255))
    d.text((MARGIN + 48, ly2 + 3),
           "新增内门 —— 每侧连成一个环，进得去也绕得出来", font=f_small, fill=INK)
    d.ellipse([MARGIN + 700 - 1, ly2, MARGIN + 700 + 33, ly2 + 34], fill=NEW)
    text_c(d, (MARGIN + 716, ly2 + 17), "2", f_small, fill=(255, 255, 255))
    d.text((MARGIN + 748, ly2 + 3),
           "新增楼梯厅 —— 对上 B1 的东西楼梯厅 + 第二出口", font=f_small, fill=INK)

    os.makedirs(OUT_DIR, exist_ok=True)
    p = os.path.join(OUT_DIR, "2f_plan.png")
    im.save(p)
    print("平面图 ->", p, im.size)


# ================================================================ 导航图
# (id, x, y, 显示名, 视角数, 分区)
NODES = [
    ("ele",   0.10, 0.06, "电梯", 0, "axis"),
    ("lob",   0.50, 0.06, "前台 / 电梯厅", 2, "axis"),
    ("hub",   0.50, 0.42, "中央路口", 2, "axis"),
    ("rest",  0.50, 0.86, "休息室", 1, "axis"),
    ("cw",    0.26, 0.42, "走廊 西", 2, "west"),
    ("ce",    0.74, 0.42, "走廊 东", 2, "east"),
    ("stw",   0.05, 0.42, "西楼梯厅", 1, "west"),
    ("ste",   0.95, 0.42, "东楼梯厅", 1, "east"),
    ("mgr",   0.30, 0.16, "经理办公室", 1, "west"),
    ("offw",  0.14, 0.72, "员工办公室 西", 1, "west"),
    ("fix",   0.70, 0.16, "楼层维修室", 1, "east"),
    ("offe",  0.86, 0.72, "员工办公室 东", 1, "east"),
]
EDGES = [("ele", "lob"), ("lob", "hub"), ("hub", "rest"),
         ("hub", "cw"), ("hub", "ce"), ("cw", "stw"), ("ce", "ste"),
         ("cw", "mgr"), ("cw", "offw"), ("ce", "fix"), ("ce", "offe")]
LOOP_EDGES = [("mgr", "offw"), ("fix", "offe")]
ZC = {"west": Z_WEST, "east": Z_EAST, "axis": Z_AXIS}


def graph():
    W, H = 1560, 880
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    f_t = font(36)
    f_n = font(23)
    f_s = font(19)

    pad_x, pad_y, top = 120, 90, 110
    pos = {i: (pad_x + x * (W - pad_x * 2), top + y * (H - top - pad_y - 60))
           for i, x, y, _n, _v, _z in NODES}

    for a, b in EDGES:
        d.line([pos[a], pos[b]], fill=GREY, width=5)
    for a, b in LOOP_EDGES:
        x0, y0 = pos[a]
        x1, y1 = pos[b]
        for t in range(0, 100, 8):                    # 虚线 = 新增
            u0, u1 = t / 100.0, min(1.0, (t + 4) / 100.0)
            d.line([x0 + (x1 - x0) * u0, y0 + (y1 - y0) * u0,
                    x0 + (x1 - x0) * u1, y0 + (y1 - y0) * u1],
                   fill=NEW, width=6)

    total = 0
    for i, _x, _y, nm, views, z in NODES:
        cx, cy = pos[i]
        rw, rh = 118, 40
        d.rounded_rectangle([cx - rw, cy - rh, cx + rw, cy + rh], radius=12,
                            fill=ZC[z], outline=INK, width=4)
        text_c(d, (cx, cy - 9), nm, f_n)
        lab = "复用 3D 电梯" if views == 0 else "%d 张视角" % views
        text_c(d, (cx, cy + 19), lab, f_s, fill=GREY)
        total += views

    d.text((pad_x, 30), "2F 点击式漫游 —— 节点与连边", font=f_t, fill=INK)
    d.text((pad_x, H - 72),
           "实线 = 原设计已有的通路      红虚线 = 新增内门，两侧各成一个环",
           font=f_s, fill=INK)
    d.text((pad_x, H - 42),
           "渲染总量 %d 张静帧（原设计也是 15 张：多了两个楼梯厅，"
           "少了两段冗余走廊）" % total, font=f_s, fill=INK)

    os.makedirs(OUT_DIR, exist_ok=True)
    p = os.path.join(OUT_DIR, "2f_graph.png")
    im.save(p)
    print("导航图 ->", p, im.size, " 视角合计 =", total)


if __name__ == "__main__":
    plan()
    graph()
