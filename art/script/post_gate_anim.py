# -*- coding: utf-8 -*-
"""
post_gate_anim.py —— 把首页那几件**会动的东西**切成图层

    python art/script/post_gate_anim.py

用户令 2026-09-08：「将首页的背景 3d 渲染为动态，并且时不时有一辆车经过 +
窗户时不时会开关」（追问确认：窗户 = 窗里的灯亮灭；另加招牌偶尔闪、
车经过有声音、路灯和门厅灯轻微呼吸）。

## 为什么是"切图层"不是"渲一段视频"

主菜单那张底图一帧要两分多钟（2880x1800 / 128 采样 / Cycles）。整屏循环
序列哪怕只有 3 秒也是 72 帧 —— 三个小时 + 几百 MB，一个菜单担不起。
所以只渲**变了的那一小块**，别的地方一直用那张静图。

## 核心就一句：**拿变体图减底板**

    gate.png       底板
    gate_win.png   同一个场景，只把 ANIM_WIN 那几格窗的灯关掉
    gate_sign.png  同一个场景，只把门头招牌灭掉
    gate_car/<道>/ 车那条带子的逐帧 + 一张没车的 base.png

逐像素相减，差得多的地方就是"变了的东西"。这一步替我干了三件事：

1. **自动圈范围** —— 灯灭了不只是那块玻璃变暗，窗台、窗楣、窗下那块被照亮
   的墙一起变。手量矩形永远会漏掉这些，相减不会。
2. **软边** —— alpha 按差值大小过渡（`LO..HI`），叠回去边上没有硬缝。
3. **只留该留的** —— 没变的地方 alpha=0，图层切到最小外接矩形，
   一格窗的图层就几十 KB。

## 两张图必须**渲染设置完全一致**

变体图跟底板是同一次代码、同一个采样数、同一台机器渲的，没变的地方
逐像素几乎相同（降噪之后残差一两个色阶）。`LO=6` 就是给这点残差留的；
换了采样数或者关了降噪，残差会涨到十几，那时候满图都是"变化"。
车那条带子同理 —— 它的 `base.png` 是**同一次会话**渲的（连合成器那道
Glare 都一样），所以拿它减而不是拿底板去减。

## 产物

    2d/gate/anim/win_<i>.png     一格窗（关灯那一版），带 alpha
    2d/gate/anim/sign_<i>.png    招牌灭掉那一版
    2d/gate/anim/car_<道>_<n>.png 车的逐帧
    2d/gate/anim/parts.json      每块图层的像素矩形 + 帧率 + 几个呼吸光的位置

Godot 那边 `code/gate_anim.gd` 读 parts.json，把它们摆成 `bg` 的子节点
（所以 8 字飘移和跟随鼠标是白送的 —— 子节点跟着父节点走）。

## 拷完记得让 Godot 重新导入

    D:/destop/Godot_v4.7.1-stable_win64.exe --headless --path . --import
"""

import io
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
RENDER = os.path.join(PROJ, "art", "render")
OUT_DIR = os.path.join(PROJ, "2d", "gate", "anim")

## 差多少算"变了"。**别往下调**：降噪之后没变的地方还剩一两个色阶的残差，
## LO 压到 3 满图都会亮起来；HI 是"完全算变了"的门槛，中间是软过渡。
LO, HI = 6.0, 26.0
## 找连通块时把图缩成多大一格（像素）。16 够快，也够把"窗 + 它照亮的墙"
## 连成一块；调小了一格窗会碎成好几块图层。
CELL = 16
## 小于这么多格的连通块直接扔（采样残差凑出来的零星点）
MIN_CELLS = 3
## 切出来的矩形四周留几像素，免得软边被切掉
PAD = 6


def _np():
    import numpy as np
    return np


def load(path):
    from PIL import Image
    if not os.path.exists(path):
        return None
    return Image.open(path).convert("RGB")


def diff_alpha(base, alt):
    """两张图的差 -> 0..1 的 alpha（软边）。"""
    np = _np()
    a = np.asarray(base).astype(np.float32)
    b = np.asarray(alt).astype(np.float32)
    d = np.abs(a - b).max(axis=2)
    al = (d - LO) / (HI - LO)
    return np.clip(al, 0.0, 1.0)


def blocks(alpha):
    """把 alpha>0 的地方按 CELL 格连通起来，返回一堆像素矩形。

    不用 scipy —— 这台机器上不一定有，而且没必要：先缩成 180x113 的格子图，
    在格子上跑一遍广度优先就够了。
    """
    np = _np()
    h, w = alpha.shape
    gh, gw = (h + CELL - 1) // CELL, (w + CELL - 1) // CELL
    grid = np.zeros((gh, gw), dtype=bool)
    for j in range(gh):
        for i in range(gw):
            if alpha[j * CELL:(j + 1) * CELL, i * CELL:(i + 1) * CELL].max() > 0.02:
                grid[j, i] = True
    seen = np.zeros_like(grid)
    out = []
    for j in range(gh):
        for i in range(gw):
            if not grid[j, i] or seen[j, i]:
                continue
            stack = [(j, i)]
            seen[j, i] = True
            cells = []
            while stack:
                cj, ci = stack.pop()
                cells.append((cj, ci))
                # 八邻域：斜着挨着的也算一块（窗和它照亮的墙常常是斜着连的）
                for dj in (-1, 0, 1):
                    for di in (-1, 0, 1):
                        nj, ni = cj + dj, ci + di
                        if 0 <= nj < gh and 0 <= ni < gw and grid[nj, ni] \
                                and not seen[nj, ni]:
                            seen[nj, ni] = True
                            stack.append((nj, ni))
            if len(cells) < MIN_CELLS:
                continue
            js = [c[0] for c in cells]
            iss = [c[1] for c in cells]
            x0 = max(0, min(iss) * CELL - PAD)
            y0 = max(0, min(js) * CELL - PAD)
            x1 = min(w, (max(iss) + 1) * CELL + PAD)
            y1 = min(h, (max(js) + 1) * CELL + PAD)
            out.append((x0, y0, x1 - x0, y1 - y0))
    out = merge(out)
    out.sort(key=lambda r: (r[1], r[0]))
    return out


def merge(rects, gap=90):
    """把挨得近的块并成一块。

    一格窗关了灯，**变的不止那块玻璃**：窗台、窗楣、窗下那片被照亮的墙
    各变一块，中间隔着没变的窗间墙 —— 连通块跑出来是三四块。分成三四个
    图层的话它们会各淡各的，读作"墙自己在闪"。所以外接矩形之间
    横竖都不到 `gap` 像素的，并成一个。
    """
    rs = [list(r) for r in rects]
    changed = True
    while changed:
        changed = False
        for i in range(len(rs)):
            for j in range(i + 1, len(rs)):
                a, b = rs[i], rs[j]
                dx = max(b[0] - (a[0] + a[2]), a[0] - (b[0] + b[2]))
                dy = max(b[1] - (a[1] + a[3]), a[1] - (b[1] + b[3]))
                if dx <= gap and dy <= gap:
                    x0 = min(a[0], b[0])
                    y0 = min(a[1], b[1])
                    x1 = max(a[0] + a[2], b[0] + b[2])
                    y1 = max(a[1] + a[3], b[1] + b[3])
                    rs[i] = [x0, y0, x1 - x0, y1 - y0]
                    rs.pop(j)
                    changed = True
                    break
            if changed:
                break
    return [tuple(r) for r in rs]


def bloom(rgb, a, strength=0.75, radius=22):
    """把亮的地方糊开再加回去 —— **夜里的车灯没有光晕就不像灯**。

    Cycles 出的车灯是两块边缘刀切的白斑。原本想在 Blender 的合成器里挂一道
    Glare，结果 Blender 5 那套节点组接错了就整屏全黑（见 build_gate 里
    那段说明）。放到这儿做反而更好：**只糊车这一小块**，门厅那边的灯
    不会被顺带糊一圈；而且能顺手把 alpha 一起扩出去 ——
    只加颜色不扩 alpha 的话，光晕落在 alpha=0 的地方，叠回底图上什么都看不见。
    """
    from PIL import Image, ImageFilter
    np = _np()
    hot = np.clip((rgb.astype(np.float32) - 190.0) / 65.0, 0.0, 1.0)
    if hot.max() <= 0.0:
        return rgb, a
    im = Image.fromarray((hot * 255.0).astype(np.uint8), "RGB")
    blur = np.asarray(im.filter(ImageFilter.GaussianBlur(radius))).astype(np.float32)
    out = np.clip(rgb.astype(np.float32) + blur * strength, 0, 255).astype(np.uint8)
    ga = np.clip(a.astype(np.float32) + blur.max(axis=2) * 1.6, 0, 255).astype(np.uint8)
    return out, ga


## 车那几张存的时候缩一半。**171 张全尺寸大约 200 MB 显存** —— 主菜单
## 背景上一个偶尔开过去的东西不值这个价。车本来就在动、又是夜里，
## 缩一半几乎看不出来；Godot 那边把精灵放大回去（`gate_anim.CAR_SCALE`）。
CAR_SCALE = 0.5


def cut(alt, alpha, rect, path, glow=False, scale=1.0):
    """按矩形从变体图里切一块，alpha 用差值。

    **RGB 整块都留着**（alpha=0 的地方也留）：抠成透明黑的话，
    Godot 生成 mipmap 时黑色会渗进边上的半透明像素，缩小之后镶一圈黑边。
    """
    from PIL import Image
    np = _np()
    x, y, w, h = rect
    rgb = np.asarray(alt).astype(np.uint8)[y:y + h, x:x + w]
    a = (np.clip(alpha[y:y + h, x:x + w], 0.0, 1.0) * 255.0).astype(np.uint8)
    if glow:
        rgb, a = bloom(rgb, a)
    im = Image.fromarray(np.dstack([rgb, a]), "RGBA")
    if scale != 1.0:
        im = im.resize((max(1, int(w * scale)), max(1, int(h * scale))),
                       Image.LANCZOS)
    im.save(path, optimize=True)
    return os.path.getsize(path)


def do_plate(name, base, alt_path, prefix, parts, log, rects=None):
    """一张变体图 -> 一堆图层。

    `rects` 是 Blender 那边**投影出来的**窗洞/招牌矩形（`points.json`）。
    有它就照着切，没有才退回"拿差值找连通块"。

    ## 为什么不靠连通块

    关掉四盏灯，整面墙的亮度都会**微微**变一点（少了四个光源）。差值超过
    LO 的地方于是从窗一路连到广场，第一版切出来一块 1708x940 的巨图 ——
    等于把半个立面拿去淡入淡出，一闪整栋楼都在动。投影出来的矩形不会有
    这个问题：要哪块就是哪块。
    """
    alt = load(alt_path)
    if alt is None:
        log.append("[post_anim] 缺 %s —— 跳过 %s" % (alt_path, name))
        return
    if alt.size != base.size:
        log.append("[post_anim] %s 尺寸对不上 %s != %s" % (name, alt.size, base.size))
        return
    al = diff_alpha(base, alt)
    if rects:
        items = [(r["id"], r["rect"]) for r in rects]
    else:
        items = [("%s_%d" % (prefix, i), list(r))
                 for i, r in enumerate(blocks(al))]
        log.append("[post_anim] %s 没有投影矩形，退回连通块（可能切得不准）" % name)
    n = 0
    kept = 0
    np = _np()
    for rid, r in items:
        x, y, w, h = r
        sub = al[y:y + h, x:x + w]
        if sub.size == 0 or sub.max() <= 0.05:
            log.append("[post_anim] %s / %s 那块**一点没变** —— 变体图渲错了？"
                       % (name, rid))
            continue
        f = "%s_%s.png" % (prefix, rid)
        sz = cut(alt, al, tuple(r), os.path.join(OUT_DIR, f))
        parts.append({"file": f, "rect": list(r), "id": rid})
        n += sz
        kept += 1
    log.append("[post_anim] %-5s %2d 块  %.0f KB" % (name, kept, n / 1024.0))


def do_car(lane, out, log):
    from PIL import Image
    meta_path = os.path.join(RENDER, "gate_car", lane, "meta.json")
    if not os.path.exists(meta_path):
        log.append("[post_anim] 没渲 %s 那条车道，跳过" % lane)
        return
    meta = json.load(io.open(meta_path, encoding="utf-8"))
    bx, by, bw, bh = meta["band"]
    base = load(os.path.join(RENDER, "gate_car", lane, "base.png"))
    if base is None:
        log.append("[post_anim] %s 少了 base.png（没车那张），跳过" % lane)
        return
    frames = []
    total = 0
    for i in range(int(meta["frames"])):
        p = os.path.join(RENDER, "gate_car", lane, "f%03d.png" % i)
        alt = load(p)
        if alt is None:
            continue
        al = diff_alpha(base, alt)
        rects = blocks(al)
        if not rects:
            continue
        # 一帧只有一辆车 —— 把所有连通块并成**一个**矩形（车身和它前面那摊
        # 灯常常是断开的两块，分成两张图 Godot 那边就要摆两个精灵）
        x0 = min(r[0] for r in rects)
        y0 = min(r[1] for r in rects)
        x1 = max(r[0] + r[2] for r in rects)
        y1 = max(r[1] + r[3] for r in rects)
        # 光晕要糊出去几十像素，矩形得先放大，不然糊到边上被切掉
        gp = 40
        x0 = max(0, x0 - gp)
        y0 = max(0, y0 - gp)
        x1 = min(bw, x1 + gp)
        y1 = min(bh, y1 + gp)
        rect = (x0, y0, x1 - x0, y1 - y0)
        f = "car_%s_%03d.png" % (lane, i)
        total += cut(alt, al, rect, os.path.join(OUT_DIR, f), glow=True,
                     scale=CAR_SCALE)
        # rect 是**带子里**的坐标，加上带子在整图里的位置才是最终坐标
        frames.append({"file": f, "rect": [rect[0] + bx, rect[1] + by,
                                           rect[2], rect[3]]})
    out[lane] = {"fps": int(meta["fps"]), "frames": frames}
    log.append("[post_anim] 车 %-4s %3d 帧  %.1f MB" % (lane, len(frames),
                                                        total / 1048576.0))


def main():
    try:
        import numpy  # noqa: F401
        from PIL import Image  # noqa: F401
    except ImportError:
        print("[post_anim] 需要 PIL + numpy")
        return 1
    base_path = os.path.join(RENDER, "gate", "gate.png")
    base = load(base_path)
    if base is None:
        print("[post_anim] 还没渲底板：%s" % base_path)
        print("            D:/blender.exe -b --python art/script/headless.py -- gate")
        return 1
    if os.path.isdir(OUT_DIR):
        shutil.rmtree(OUT_DIR)
    os.makedirs(OUT_DIR)
    log = []
    parts = {"size": list(base.size), "windows": [], "sign": [], "cars": {}}
    # 窗洞 / 招牌的矩形、几个呼吸光的位置，都是渲底板时投影出来的
    # （`build_gate.dump_points`；只想重出这份 json 就跑
    #  `headless.py -- gate points`，四十秒，不用重渲）
    pj = os.path.join(RENDER, "gate", "points.json")
    pts = json.load(io.open(pj, encoding="utf-8")) if os.path.exists(pj) else {}
    if not pts:
        log.append("[post_anim] 没有 points.json —— 退回连通块 + 写死的呼吸光位置")
    do_plate("窗", base, os.path.join(RENDER, "gate", "gate_win.png"),
             "win", parts["windows"], log, pts.get("windows"))
    do_plate("招牌", base, os.path.join(RENDER, "gate", "gate_sign.png"),
             "sign", parts["sign"], log, pts.get("sign"))
    for lane in ("near", "far"):
        do_car(lane, parts["cars"], log)
    if pts.get("points"):
        parts["points"] = pts["points"]
    with io.open(os.path.join(OUT_DIR, "parts.json"), "w",
                 encoding="utf-8") as f:
        json.dump(parts, f, ensure_ascii=False, indent=1)
    for line in log:
        print(line)
    total = sum(os.path.getsize(os.path.join(OUT_DIR, f))
                for f in os.listdir(OUT_DIR))
    print("[post_anim] -> %s  共 %d 个文件  %.1f MB"
          % (OUT_DIR, len(os.listdir(OUT_DIR)), total / 1048576.0))
    print("[post_anim] 别忘了让 Godot 重新导入（见文件头）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
