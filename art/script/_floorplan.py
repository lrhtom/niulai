# -*- coding: utf-8 -*-
"""楼层平面的**通用**几何算法 —— 门的解算 + 三道自检。

## 为什么单独抽出来

`floor2f_geom.py` 里这套算法是写死在模块级的（直接读它自己的 ROOMS/DOURS）。
3F 要用同一套，照抄一份就意味着以后修 bug 得记着修两处 —— 而这套东西正是
"错了肉眼看不出来"的那类代码，双份必然烂掉。

这里把它改成**吃参数**：`rooms` / `doors` 传进来，谁调都行。

**2F 那份没动**：它已经验过、出过图，为了统一去改一个能跑的东西不划算。
以后 2F 要改几何时再顺手迁过来（迁的时候拿 `check()` 的输出对一遍就知道有没有迁错）。

单位是米。y 轴向下（跟图像坐标一致），北在上。

    rooms: {id: (x0, y0, x1, y1, 中文名, 副标题, 分区)}
    doors: [(A, B, 净宽米, 标号), ...]
"""

EPS = 1e-6


def rect(rooms, rid):
    return rooms[rid][:4]


def shared_wall(rooms, a, b):
    """两间屋共的那面墙 -> (kind, fixed, lo, hi)。

        kind = "v" 竖墙（x = fixed，y 从 lo 到 hi）
        kind = "h" 横墙（y = fixed，x 从 lo 到 hi）

    不相邻就抛 ValueError —— **故意不返回 None**，让它当场炸，
    而不是安安静静画出一扇开在实墙上的门。
    """
    ax0, ay0, ax1, ay1 = rect(rooms, a)
    bx0, by0, bx1, by1 = rect(rooms, b)
    for p0, p1, x in ((ax1, bx0, ax1), (bx1, ax0, bx1)):
        if abs(p0 - p1) < EPS:
            lo, hi = max(ay0, by0), min(ay1, by1)
            if hi - lo > EPS:
                return ("v", x, lo, hi)
    for p0, p1, y in ((ay1, by0, ay1), (by1, ay0, by1)):
        if abs(p0 - p1) < EPS:
            lo, hi = max(ax0, bx0), min(ax1, bx1)
            if hi - lo > EPS:
                return ("h", y, lo, hi)
    raise ValueError("%s 和 %s 不相邻，开不了门" % (a, b))


def door_geom(rooms, a, b, w):
    """一扇门的几何：(kind, fixed, center, w)。门居中放在共有墙段上。"""
    kind, fixed, lo, hi = shared_wall(rooms, a, b)
    span = hi - lo
    if w > span + EPS:
        raise ValueError("%s<->%s 的门宽 %.2f 超过共墙长度 %.2f" % (a, b, w, span))
    return (kind, fixed, (lo + hi) / 2.0, w)


def doors_resolved(rooms, doors):
    """全部门解算好：(A, B, kind, fixed, center, 宽, 标号)。"""
    out = []
    for a, b, w, tag in doors:
        kind, fixed, center, ww = door_geom(rooms, a, b, w)
        out.append((a, b, kind, fixed, center, ww, tag))
    return out


def adjacency(rooms, doors):
    g = {k: set() for k in rooms}
    for a, b, _w, _t in doors:
        g[a].add(b)
        g[b].add(a)
    return g


def extent(rooms):
    """整层的包围盒 (w, h) —— 栅格化要用，别手写常量（写了就会跟房间表脱节）。"""
    w = max(r[2] for r in rooms.values())
    h = max(r[3] for r in rooms.values())
    return w, h


# ================================================================ 自检
def _raster(rooms, doors, open_doors, ppm=12, wall_px=3):
    """把墙栅格化成布尔网格（True = 走不通）。

    `open_doors` 是要打开的门（(a,b) 元组集合）；不在里面的当实墙。
    """
    import numpy as np
    tw, th = extent(rooms)
    w = int(round(tw * ppm)) + 2
    h = int(round(th * ppm)) + 2
    grid = np.zeros((h, w), dtype=bool)

    def px(v):
        return int(round(v * ppm)) + 1

    half = wall_px // 2
    for rid in rooms:
        x0, y0, x1, y1 = rect(rooms, rid)
        a, b, c, d = px(x0), px(y0), px(x1), px(y1)
        grid[b - half:b + half + 1, a - half:c + half + 1] = True
        grid[d - half:d + half + 1, a - half:c + half + 1] = True
        grid[b - half:d + half + 1, a - half:a + half + 1] = True
        grid[b - half:d + half + 1, c - half:c + half + 1] = True

    for a, b, kind, fixed, center, ww, _tag in doors_resolved(rooms, doors):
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


def _flood(rooms, grid, ppm, start_rid):
    """从某间屋的形心洪水填充，返回被淹到的房间 id 集合。"""
    import numpy as np
    from collections import deque

    def px(v):
        return int(round(v * ppm)) + 1

    x0, y0, x1, y1 = rect(rooms, start_rid)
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
    for rid in rooms:
        a, b, c, d = rect(rooms, rid)
        if seen[px((b + d) / 2), px((a + c) / 2)]:
            hit.add(rid)
    return hit


def check(rooms, doors, entry, verbose=True):
    """三件事全验一遍。返回错误列表（空 = 全过）。`entry` 是"从哪间屋起步"。"""
    errs = []
    try:
        resolved = doors_resolved(rooms, doors)
    except ValueError as e:
        return ["门几何解算失败：%s" % e]

    # 0. 房间之间不许重叠 —— 重叠了洪水填充照样能过，但那是两间屋叠在一起
    ids = list(rooms)
    for i in range(len(ids)):
        for j in range(i + 1, len(ids)):
            ax0, ay0, ax1, ay1 = rect(rooms, ids[i])
            bx0, by0, bx1, by1 = rect(rooms, ids[j])
            ox = min(ax1, bx1) - max(ax0, bx0)
            oy = min(ay1, by1) - max(ay0, by0)
            if ox > EPS and oy > EPS:
                errs.append("重叠：%s 和 %s 叠了 %.2f x %.2f m"
                            % (ids[i], ids[j], ox, oy))

    # 1. 没开门的地方一律不通：全堵死之后每间屋必须各自封闭
    grid, ppm = _raster(rooms, doors, set())
    for rid in rooms:
        hit = _flood(rooms, grid, ppm, rid)
        if hit != {rid}:
            errs.append("漏风：全部门堵死时 %s 仍能到达 %s（墙没合拢）"
                        % (rid, sorted(hit - {rid})))

    # 2. 每扇门都真的打通了那两间屋（只开这一扇）
    for a, b, _k, _f, _c, _w, _t in resolved:
        g, p = _raster(rooms, doors, {(a, b)})
        hit = _flood(rooms, g, p, a)
        if b not in hit:
            errs.append("没打通：只开 %s<->%s 这一扇时，%s 到不了 %s" % (a, b, a, b))
        extra = hit - {a, b}
        if extra:
            errs.append("串门：只开 %s<->%s 时却还能到 %s" % (a, b, sorted(extra)))

    # 3. 全开之后整层必须是一个连通块
    g, p = _raster(rooms, doors, {(a, b) for a, b, _w, _t in doors})
    hit = _flood(rooms, g, p, entry)
    missing = set(rooms) - hit
    if missing:
        errs.append("从 %s 走不到：%s" % (entry, sorted(missing)))

    if verbose:
        if errs:
            print("!! 自检不通过：")
            for e in errs:
                print("   -", e)
        else:
            print("自检通过：%d 间屋 / %d 扇门，不重叠、门全对得上、无多余缝隙"
                  % (len(rooms), len(doors)))
    return errs
