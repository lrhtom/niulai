# -*- coding: utf-8 -*-
"""2F 平面几何 —— **唯一来源**。

设计稿（art/script/gen_floor_2f.py）和监控地图（art/svg/gen_map_2f.py）
都从这里取房间和门，两张图不可能对不上。

## 门为什么按「房间对」写，不写坐标

写坐标的话，改一间屋的宽度就得回头挨个补门的位置，漏一个就是「门开在实墙上」
或者「两间屋中间有条缝」—— 而且画出来看着还挺正常，很难用眼睛发现。
现在只写 `("mgr", "offw", 1.3)`：在哪面墙、开在哪、朝哪个方向，全部由
`door_geom()` 从两间屋的矩形推出来；推不出来（两间根本不相邻、或者重叠段
比门还窄）就直接抛异常，跑不过去。

## 自检

`check()` 干两件事，缺一不可：

  1. **每扇门都真的打通了那两间屋** —— 只开这一扇、其余全堵死，从 A 洪水
     填充能不能淹到 B。
  2. **没开门的地方一律不通** —— 全部门堵死之后，每间屋必须各自封闭。
     这一条专抓「墙没画到位留了条缝」，那种缝在图上是一两个像素，肉眼没戏。

单位是米。y 轴向下（跟图像坐标一致），北在上。
"""

# ---------------------------------------------------------------- 尺寸（米）
ST_W, ST_D = 3.6, 4.6         # 楼梯厅 宽 / 进深（比走廊深，梯段要占地方）
OFF_W = 7.6                   # 集团员工办公室宽
MGR_W = 4.5                   # 经理办公室宽
AXIS_W = 3.5                  # 中轴（前台竖臂 / 中央路口）宽
FIX_W = 4.8                   # 楼层维修室宽

BAND_D = 7.0                  # 办公带进深
COR_D = 2.4                   # 走廊进深
LOB_D = 6.0                   # 前台 / 电梯厅进深
REST_D, REST_W = 5.0, 9.0     # 休息室
ELE_W, ELE_D = 3.0, 3.2       # 电梯轿厢

X0 = 0.0
X1 = X0 + ST_W
X2 = X1 + OFF_W
X3 = X2 + MGR_W
X4 = X3 + AXIS_W
X5 = X4 + FIX_W
X6 = X5 + OFF_W
X7 = X6 + ST_W

Y0 = 0.0
Y1 = Y0 + LOB_D
Y2 = Y1 + BAND_D
Y3 = Y2 + COR_D
Y4 = Y3 + REST_D

TOTAL_W, TOTAL_H = X7, Y4
AXIS_CX = (X3 + X4) / 2.0

LOB_L, LOB_R = X3 - 2.2, X4 + 2.2      # 前台比中轴宽一点，好塞下电梯
ELE_Y0 = Y0 + 0.9

WEST, EAST, AXIS = "west", "east", "axis"

# ---------------------------------------------------------------- 房间
# id: (x0, y0, x1, y1, 中文名, 副标题, 分区)
ROOMS = {
    "ele":   (LOB_L - ELE_W, ELE_Y0, LOB_L, ELE_Y0 + ELE_D, "电梯", "", AXIS),
    "lobby": (LOB_L, Y0, LOB_R, Y1, "前台 / 电梯厅", "", AXIS),
    "hub":   (X3, Y1, X4, Y3, "中央路口", "", AXIS),
    "rest":  (AXIS_CX - REST_W / 2, Y3, AXIS_CX + REST_W / 2, Y4, "休息室", "", AXIS),

    "offw":  (X0, Y1, X2, Y2, "集团员工办公室", "西", WEST),
    "mgr":   (X2, Y1, X3, Y2, "经理办公室", "", WEST),
    "corw":  (X1, Y2, X3, Y3, "走廊 西", "", WEST),
    "stw":   (X0, Y2, X1, Y2 + ST_D, "西楼梯厅", "新增", WEST),

    "fix":   (X4, Y1, X5, Y2, "楼层维修室", "", EAST),
    "offe":  (X5, Y1, X6, Y2, "集团员工办公室", "东", EAST),
    "core":  (X4, Y2, X6, Y3, "走廊 东", "", EAST),
    "ste":   (X6, Y2, X7, Y2 + ST_D, "东楼梯厅", "新增", EAST),
}

# ---------------------------------------------------------------- 门
# (A, B, 净宽米, 标号)  标号非空 = 相对原设计的改动，图上打红圈
#
# **顺序无所谓**，door_geom 会自己判断谁在谁的哪一边。
DOORS = [
    ("ele", "lobby", 1.6, ""),        # 电梯门
    ("lobby", "hub", 2.4, ""),        # 前台 -> 中央路口
    ("hub", "corw", 2.2, ""),         # 路口 <-> 走廊西（敞口，不是门）
    ("hub", "core", 2.2, ""),         # 路口 <-> 走廊东（敞口）
    ("hub", "rest", 2.0, ""),         # 路口 -> 休息室

    ("offw", "corw", 1.4, ""),
    ("mgr", "corw", 1.4, ""),
    ("fix", "core", 1.4, ""),
    ("offe", "core", 1.4, ""),

    ("stw", "corw", 1.6, "2"),        # 新增楼梯厅
    ("ste", "core", 1.6, "2"),

    ("offw", "mgr", 1.3, "1"),        # 新增内门 —— 西翼那个环
    ("fix", "offe", 1.3, "1"),        # 新增内门 —— 东翼那个环
]

EPS = 1e-6


def rect(rid):
    return ROOMS[rid][:4]


def shared_wall(a, b):
    """两间屋共的那面墙。返回 (kind, fixed, lo, hi)：

        kind = "v" 竖墙（x = fixed，y 从 lo 到 hi）
        kind = "h" 横墙（y = fixed，x 从 lo 到 hi）

    不相邻就抛 ValueError —— **故意不返回 None**，让它当场炸，
    而不是安安静静画出一扇开在实墙上的门。
    """
    ax0, ay0, ax1, ay1 = rect(a)
    bx0, by0, bx1, by1 = rect(b)
    # 竖墙：一间的右边 == 另一间的左边
    for (p0, p1, q0, q1, x) in ((ax1, bx0, None, None, ax1),
                                (bx1, ax0, None, None, bx1)):
        if abs(p0 - p1) < EPS:
            lo, hi = max(ay0, by0), min(ay1, by1)
            if hi - lo > EPS:
                return ("v", x, lo, hi)
    # 横墙
    for (p0, p1, y) in ((ay1, by0, ay1), (by1, ay0, by1)):
        if abs(p0 - p1) < EPS:
            lo, hi = max(ax0, bx0), min(ax1, bx1)
            if hi - lo > EPS:
                return ("h", y, lo, hi)
    raise ValueError("%s 和 %s 不相邻，开不了门" % (a, b))


def door_geom(a, b, w):
    """一扇门的几何：(kind, fixed, center, w)。门居中放在共有墙段上。"""
    kind, fixed, lo, hi = shared_wall(a, b)
    span = hi - lo
    if w > span + EPS:
        raise ValueError("%s<->%s 的门宽 %.2f 超过共墙长度 %.2f"
                         % (a, b, w, span))
    return (kind, fixed, (lo + hi) / 2.0, w)


def doors_resolved():
    """全部门解算好的列表：(A, B, kind, fixed, center, 宽, 标号)。"""
    out = []
    for a, b, w, tag in DOORS:
        kind, fixed, center, ww = door_geom(a, b, w)
        out.append((a, b, kind, fixed, center, ww, tag))
    return out


def adjacency():
    """意图中的连通图（无向）。"""
    g = {k: set() for k in ROOMS}
    for a, b, _w, _t in DOORS:
        g[a].add(b)
        g[b].add(a)
    return g


# ================================================================ 自检
def _raster(open_doors, ppm=12, wall_px=3):
    """把墙栅格化成布尔网格（True = 走不通）。

    `open_doors` 是要打开的门列表（(a,b) 元组集合）；不在里面的门当实墙。
    ppm = 每米多少格；wall_px = 墙线粗细（格）。
    """
    import numpy as np
    w = int(round(TOTAL_W * ppm)) + 2
    h = int(round(max(TOTAL_H, Y2 + ST_D) * ppm)) + 2
    grid = np.zeros((h, w), dtype=bool)

    def px(v):
        return int(round(v * ppm)) + 1

    half = wall_px // 2
    for rid in ROOMS:
        x0, y0, x1, y1 = rect(rid)
        a, b, c, d = px(x0), px(y0), px(x1), px(y1)
        grid[b - half:b + half + 1, a - half:c + half + 1] = True   # 上
        grid[d - half:d + half + 1, a - half:c + half + 1] = True   # 下
        grid[b - half:d + half + 1, a - half:a + half + 1] = True   # 左
        grid[b - half:d + half + 1, c - half:c + half + 1] = True   # 右

    for a, b, kind, fixed, center, ww, _tag in doors_resolved():
        if (a, b) not in open_doors and (b, a) not in open_doors:
            continue
        hw = ww / 2.0
        if kind == "v":
            grid[px(center - hw):px(center + hw) + 1,
                 px(fixed) - half - 1:px(fixed) + half + 2] = False
        else:
            grid[px(fixed) - half - 1:px(fixed) + half + 2,
                 px(center - hw):px(center + hw) + 1] = False
    return grid, ppm


def _flood(grid, ppm, start_rid):
    """从某间屋的形心洪水填充，返回被淹到的房间 id 集合。"""
    import numpy as np
    from collections import deque

    def px(v):
        return int(round(v * ppm)) + 1

    x0, y0, x1, y1 = rect(start_rid)
    sx, sy = px((x0 + x1) / 2), px((y0 + y1) / 2)
    h, w = grid.shape
    seen = np.zeros_like(grid)
    q = deque([(sy, sx)])
    seen[sy, sx] = True
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and not grid[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    hit = set()
    for rid in ROOMS:
        a, b, c, d = rect(rid)
        if seen[px((b + d) / 2), px((a + c) / 2)]:
            hit.add(rid)
    return hit


def check(verbose=True):
    """把两件事都验一遍。返回错误列表（空 = 全过）。"""
    errs = []

    # ---- 0. 每扇门的几何都推得出来，且宽度塞得进共墙
    try:
        resolved = doors_resolved()
    except ValueError as e:
        return ["门几何解算失败：%s" % e]

    # ---- 1. 没开门的地方一律不通：全堵死之后每间屋必须各自封闭
    grid, ppm = _raster(set())
    for rid in ROOMS:
        hit = _flood(grid, ppm, rid)
        if hit != {rid}:
            errs.append("漏风：全部门堵死时 %s 仍能到达 %s（墙没合拢）"
                        % (rid, sorted(hit - {rid})))

    # ---- 2. 每扇门都真的打通了那两间屋（只开这一扇）
    for a, b, _k, _f, _c, _w, _t in resolved:
        g, p = _raster({(a, b)})
        hit = _flood(g, p, a)
        if b not in hit:
            errs.append("没打通：只开 %s<->%s 这一扇时，%s 到不了 %s" % (a, b, a, b))
        extra = hit - {a, b}
        if extra:
            errs.append("串门：只开 %s<->%s 时却还能到 %s" % (a, b, sorted(extra)))

    # ---- 3. 全开之后整层必须是一个连通块
    g, p = _raster({(a, b) for a, b, _w, _t in DOORS})
    hit = _flood(g, p, "lobby")
    missing = set(ROOMS) - hit
    if missing:
        errs.append("从前台走不到：%s" % sorted(missing))

    if verbose:
        if errs:
            print("!! 自检不通过：")
            for e in errs:
                print("   -", e)
        else:
            print("自检通过：%d 间屋 / %d 扇门，全部门对得上，无多余缝隙"
                  % (len(ROOMS), len(DOORS)))
    return errs


if __name__ == "__main__":
    check()
