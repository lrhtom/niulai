"""_slotguard.py —— 「新加的细节不许挡住角色」的回归检查

build_char.py 是拿 build_cam.ROOMS[name]() **重建同一个场景**、再把角色摆进去
渲的（见 build_char.SCENES）。所以往房间里加家具不是"只影响背景图"——
它会真的把角色埋进货架里、或者挡在角色前面。

对每个 slots3d 落位点查两件事：
  1) 占位 intrude —— 谁的包围盒插进了"人站的那根圆柱"(r=SLOT_R, h=SLOT_H)
  2) 遮挡 block   —— 相机到落位点上方 0.2/0.9/1.7 米那三条射线，先撞上谁

结果写成可 diff 的 JSON。加细节**之前**存一份 baseline，加完再存一份，
判据是「没有哪个点比 baseline 更糟」——
有些房间本来就挡（cam10 的货架就是故意的），不能一刀切要求全清。

    D:/blender.exe -b --python art/script/_slotguard.py -- baseline
    D:/blender.exe -b --python art/script/_slotguard.py -- after
    python art/script/_slotguard.py            # 纯 python：比对 baseline / after

tag 可以是任意名字，房间也可以点名 —— **多个人同时改不同房间时必须这么用**，
不然大家都往 _slotguard_after.json 里写，互相盖掉：

    D:/blender.exe -b --python art/script/_slotguard.py -- a cam01_stage cam02_dining
    python art/script/_slotguard.py baseline a
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "render", "cam")

SLOT_R = 0.55        # 角色站位的净空半径（玩具熊肩宽约 0.9 米，留一点余量）
SLOT_H = 2.10        # 净空高度，比最高的那只（牛妈妈 2.00）再高一点
SLOT_Z0 = 0.08       # 从脚面往上 8 厘米才开始算「占位」——
                     # 地胶带、地上的纸、门槛这种趴在地上的东西压根不挡人，
                     # 从 0 起算的话它们会把报告表刷满，真正的问题反而看不见
RAY_H = (0.20, 0.90, 1.70)


# ============================================================ Blender 侧
def _bbox(o):
    """世界坐标包围盒 (x0,x1,y0,y1,z0,z1)。"""
    import mathutils                                     # noqa: F401
    pts = [o.matrix_world @ __import__("mathutils").Vector(c)
           for c in o.bound_box]
    xs = [p.x for p in pts]; ys = [p.y for p in pts]; zs = [p.z for p in pts]
    return (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs))


def _hits_cylinder(bb, pt, r=SLOT_R, h=SLOT_H, z0=SLOT_Z0):
    """轴对齐包围盒和竖圆柱有没有交叠。

    圆柱用"矩形上离圆心最近的点"判：这是标准的 AABB-圆 相交测试，
    比拿包围盒当方块判要准 —— 不然墙角的柜子会被误报。
    """
    x0, x1, y0, y1, bz0, bz1 = bb
    if bz1 <= pt[2] + z0 or bz0 >= pt[2] + h:
        return 0.0
    cx = min(max(pt[0], x0), x1)
    cy = min(max(pt[1], y0), y1)
    d2 = (cx - pt[0]) ** 2 + (cy - pt[1]) ** 2
    if d2 >= r * r:
        return 0.0
    # 返回"插进来多深"，方便排序看哪个最严重
    return round(r - d2 ** 0.5, 3)


def scan(info):
    """在当前已经建好的场景里扫一遍。info 是 build_cam.finish() 的返回值。"""
    import bpy
    from mathutils import Vector

    sc = bpy.context.scene
    deps = bpy.context.evaluated_depsgraph_get()
    cam = Vector(info["cam"])

    meshes = [o for o in sc.objects if o.type == "MESH" and o.visible_get()]
    bbs = [(o.name, _bbox(o)) for o in meshes]

    rows = []
    for i, pt in enumerate(info["slots3d"]):
        intrude = []
        for nm, bb in bbs:
            d = _hits_cylinder(bb, pt)
            if d > 0:
                intrude.append([nm, d])
        intrude.sort(key=lambda a: (-a[1], a[0]))

        block = []
        for hz in RAY_H:
            tgt = Vector((pt[0], pt[1], pt[2] + hz))
            d = tgt - cam
            L = d.length
            hit, loc, _, _, obj, _ = sc.ray_cast(deps, cam, d.normalized(),
                                                 distance=L - 0.02)
            block.append(obj.name if hit else None)

        rows.append(dict(i=i, pt=[round(v, 3) for v in pt],
                         intrude=intrude, block=block))
    return rows


def run(tag="baseline", only=None):
    """重建全部房间跑一遍（不渲染，秒级）。"""
    sys.path.insert(0, HERE)
    import build_cam

    out = {}
    for name in (only or build_cam.ORDER):
        info = build_cam.ROOMS[name]()
        out[name] = scan(info)
        n_in = sum(len(r["intrude"]) for r in out[name])
        n_bl = sum(1 for r in out[name] for b in r["block"] if b)
        print("[slotguard] %-20s 占位 %2d / 遮挡 %d(共 %d 条射线)"
              % (name, n_in, n_bl, len(out[name]) * len(RAY_H)))

    os.makedirs(OUT, exist_ok=True)
    p = os.path.normpath(os.path.join(OUT, "_slotguard_%s.json" % tag))
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[slotguard] ->", p)
    return p


# ============================================================ 纯 python 侧
def compare(a="baseline", b="after"):
    """b 相对 a 有没有变糟。变糟 = 新增占位物体 / 新增被挡的射线。"""
    pa = os.path.normpath(os.path.join(OUT, "_slotguard_%s.json" % a))
    pb = os.path.normpath(os.path.join(OUT, "_slotguard_%s.json" % b))
    for p in (pa, pb):
        if not os.path.exists(p):
            print("!! 缺", p)
            return 1
    A = json.load(open(pa, encoding="utf-8"))
    B = json.load(open(pb, encoding="utf-8"))

    bad = 0
    for name in sorted(B):
        ra, rb = {r["i"]: r for r in A.get(name, [])}, B[name]
        for r in rb:
            old = ra.get(r["i"])
            if old is None:
                print("  %s slot%d: baseline 里没有这个槽位（槽位数变了？）"
                      % (name, r["i"]))
                bad += 1
                continue
            was = {n for n, _ in old["intrude"]}
            now = {n for n, _ in r["intrude"]}
            new = sorted(now - was)
            if new:
                print("  %s slot%d %s 新增占位: %s"
                      % (name, r["i"], r["pt"], new))
                bad += 1
            for k, (x, y) in enumerate(zip(old["block"], r["block"])):
                if y and not x:
                    print("  %s slot%d 射线 h=%.2f 新被 %r 挡住"
                          % (name, r["i"], RAY_H[k], y))
                    bad += 1
                elif y and x and y != x:
                    print("  %s slot%d 射线 h=%.2f 挡住的物体从 %r 变成 %r"
                          % (name, r["i"], RAY_H[k], x, y))
    print("[slotguard] %s" % ("全部通过 ✓" if bad == 0 else "!! %d 处变糟" % bad))
    return bad


if __name__ == "__main__":
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    if "bpy" in sys.modules:
        # Blender 里跑：<tag> [房间...]
        run(args[0] if args else "after", args[1:] or None)
    else:
        # 纯 python 跑：[基准 tag] [待查 tag]
        # **不能只认 `--` 后面的参数**。Blender 需要 `--` 是因为它自己要吃掉
        # 前面那些参数；纯 python 跑的时候根本没有 `--`，于是 args 恒为空、
        # 无论命令行写什么都退回去比 baseline vs after ——
        # 一个"永远打印全部通过"的假绿灯（2026-08-29 被子 agent 抓到）。
        cli = args or sys.argv[1:]
        sys.exit(1 if compare(*(cli[:2] or ["baseline", "after"])) else 0)
