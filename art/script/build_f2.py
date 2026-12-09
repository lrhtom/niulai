"""
build_f2.py —— 2F 员工办公区的 12 个点位，3D 建模 + 渲染

    D:/blender.exe -b --python art/script/headless.py -- f2
    D:/blender.exe -b --python art/script/headless.py -- f2 mgr corw

规范在 **art/plan/2F_BUILD_SPEC.md**，先读那个。这里只放三样东西：

  1. 房间函数的**注册表**（`ROOMS`）—— 真正的房间函数分在三个模块里，
     按平面图的三个分区拆（西翼 / 东翼 / 中轴），这样多人同时写不打架。
  2. **几何换算**（`room_box` / `doors_of`）—— 从 `floor2f_geom` 把尺寸和门
     换成 Blender 局部坐标。**所有房间必须走这两个函数**，不许自己拍尺寸。
  3. `build_one` / `build_all` —— 渲染到 art/render/f2/，存档到 art/blend/f2/。

公共件（`cctv` / `slot_of` / `three_light` / `finish` / `clearance`）直接从
`build_cam` 拿 —— B1 那 11 间用的就是这套，2F 换一套的话两层会长得不像一栋楼。
"""

import importlib
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403

# **import build_cam 是安全的**：它模块级只打印一行，不会开建。
# 顺带把 _kit.DIRTY 设成 1.0（大面积材质做旧）—— 监控房间就该有这个，
# 2F 跟 B1 同一栋楼，保持一致。
import build_cam
importlib.reload(build_cam)
from build_cam import cctv, slot_of, three_light, clearance, finish  # noqa: F401,E402

import floor2f_geom as G   # noqa: E402
importlib.reload(G)

F2_W, F2_H = SIZES["cam"]          # 1280x720，全项目画面源统一尺寸

## 层高。平面图里没有这一维，统一在这儿定。
H_ROOM = 3.2
H_COR = 2.8                        # 走廊压低一点，长廊才有纵深


# ================================================================ 几何换算
def room_box(rid, h=None):
    """一间屋的 (W, D, H)，单位米。

    **平面图 y 轴向下、Blender y 轴向上**，所以进深取差的绝对值就行；
    房间在 Blender 里以自己的中心为原点（`room_shell` 就是这么建的），
    所以只要尺寸、不要平面图里的绝对位置。
    """
    x0, y0, x1, y1 = G.rect(rid)
    if h is None:
        h = H_COR if rid in ("corw", "core", "hub") else H_ROOM
    return (round(x1 - x0, 3), round(y1 - y0, 3), h)


def doors_of(rid):
    """这间屋的每扇门，换算到**房间局部坐标**。

    返回 [dict(other, wall, at, w)]：
        wall = "N"/"S"/"E"/"W"（北 = Blender +Y = 平面图 y 小的那侧）
        at   = 沿墙方向的偏移，房间中心为 0
        w    = 门净宽（米）

    **门必须开在这些位置上**，不许自己挑：平面图（art/plan/2f_plan.png）和
    监控地图（2d/ui/monitor/map_2f.png）都是从同一份 floor2f_geom 出的，
    而且各有自动检查盯着。建模这边对不上就是三处打架。
    """
    x0, y0, x1, y1 = G.rect(rid)
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    out = []
    for a, b, kind, fixed, center, w, _tag in G.doors_resolved():
        if rid not in (a, b):
            continue
        other = b if a == rid else a
        if kind == "h":                      # 横墙：y 固定
            wall = "N" if abs(fixed - y0) < 1e-6 else "S"
            at = round(center - cx, 3)
        else:                                # 竖墙：x 固定
            wall = "W" if abs(fixed - x0) < 1e-6 else "E"
            # 平面图 y 向下 -> Blender y 向上，沿墙方向要取反
            at = round(-(center - cy), 3)
        out.append(dict(other=other, wall=wall, at=at, w=round(w, 3)))
    return out


def exterior_spans(rid):
    """这间屋的哪些墙段是**外墙**（另一侧没有别的房间）。

    返回 [(wall, lo, hi)]，wall 是 N/S/E/W，lo..hi 是沿墙方向的**局部坐标**
    （房间中心为 0），跟 `doors_of()` 的 `at` 同一套。

    做法是拿整面墙减去所有邻居盖住的段。不手写外墙表 —— 手写的话改一间屋的
    尺寸就得回头把所有邻居重挑一遍，漏一处就是"这面墙其实通着外面但没人管"。
    """
    x0, y0, x1, y1 = G.rect(rid)
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    eps = 1e-6
    # (墙, 这面墙在平面图上的固定坐标, 墙的跨度, 局部坐标换算)
    walls = {
        "N": (y0, (x0, x1), lambda t: t - cx),
        "S": (y1, (x0, x1), lambda t: t - cx),
        "W": (x0, (y0, y1), lambda t: -(t - cy)),
        "E": (x1, (y0, y1), lambda t: -(t - cy)),
    }
    out = []
    for wall, (fixed, (lo, hi), to_local) in walls.items():
        covered = []
        for other in G.ROOMS:
            if other == rid:
                continue
            ox0, oy0, ox1, oy1 = G.rect(other)
            if wall == "N" and abs(oy1 - fixed) < eps:
                a, b = max(lo, ox0), min(hi, ox1)
            elif wall == "S" and abs(oy0 - fixed) < eps:
                a, b = max(lo, ox0), min(hi, ox1)
            elif wall == "W" and abs(ox1 - fixed) < eps:
                a, b = max(lo, oy0), min(hi, oy1)
            elif wall == "E" and abs(ox0 - fixed) < eps:
                a, b = max(lo, oy0), min(hi, oy1)
            else:
                continue
            if b - a > eps:
                covered.append((a, b))
        # 整面墙减去被邻居盖住的段，剩下的就是外墙
        covered.sort()
        t = lo
        for a, b in covered:
            if a - t > 0.05:
                out.append((wall, to_local(t), to_local(a)))
            t = max(t, b)
        if hi - t > 0.05:
            out.append((wall, to_local(t), to_local(hi)))
    # 局部坐标可能被换算成反序（W/E 那两面 y 取了负），统一成 lo<hi
    return [(w, min(a, b), max(a, b)) for w, a, b in out]


def black_outside(g, M, rid, gap=0.45, thick=0.30, over=3.0):
    """把这间屋**外墙以外**挡成纯黑（用户令 2026-08-31：走廊外面全黑）。

    2F 是二楼。东走廊南面本来是一整面落地玻璃，透出去是 HDRI 的街景 ——
    马路、楼、人行道，看着像站在一楼临街。挡黑之后那面玻璃就是"夜里，
    外面什么都没有"，既符合楼层，也比一堵实墙更压人。

    **只挡外墙，不碰门洞。** 门洞后面那些"邻室"闷盒是三个建模模块特意补的，
    走廊尽头透出来的暖光/绿光是分区导航的线索（"往东会离开西翼"），
    一并挡黑就把那条线索毁了。所以这里走 `exterior_spans()`，
    它只认"另一侧没有房间"的墙段。

    挡板放在墙外 `gap` 米：贴着放会跟窗框 z-fighting，放太远又会被
    玻璃的斜视角绕过去。0.45 m 是能挡住 60 度斜视的最小值。
    """
    if "f2_void" not in M:
        # 纯黑、全粗糙、零高光 —— 任何灯打上去都还是黑的
        M["f2_void"] = mat("f2_void", base=(0.0, 0.0, 0.0), rough=1.0,
                           spec=0.0)
    W, D, H = room_box(rid)
    n = 0
    for wall, lo, hi in exterior_spans(rid):
        half = (hi - lo) / 2.0 + over          # 两头各多伸 over 米，防斜视绕过
        mid = (lo + hi) / 2.0
        if wall in ("N", "S"):
            y = (D / 2.0 + gap) * (1 if wall == "N" else -1)
            box("void_%s_%d" % (wall, n), (half, thick, H / 2.0 + over),
                loc=(mid, y, H / 2.0), material=M["f2_void"], collection=g)
        else:
            x = (W / 2.0 + gap) * (1 if wall == "E" else -1)
            box("void_%s_%d" % (wall, n), (thick, half, H / 2.0 + over),
                loc=(x, mid, H / 2.0), material=M["f2_void"], collection=g)
        n += 1
    return n


def zone_of(rid):
    """西翼 / 东翼 / 中轴。决定这屋以哪种光为主 —— 见规范第 1 节。"""
    return G.ROOMS[rid][6]


def describe(rid):
    """建之前先把这屋的尺寸和门打出来，肉眼比一遍。"""
    w, d, h = room_box(rid)
    print("[f2] %-6s %-14s %s  %.2f x %.2f x %.2f m" %
          (rid, G.ROOMS[rid][4], zone_of(rid), w, d, h))
    for x in doors_of(rid):
        print("       门 -> %-6s %s 墙  偏移 %+.2f m  净宽 %.2f m"
              % (x["other"], x["wall"], x["at"], x["w"]))


# ================================================================ 注册表
## 房间函数分三个模块写（按平面图分区），这里只做汇总。
## **模块缺席不报错** —— 三个分区可以分头做，做一个能跑一个。
ROOMS = {}
ORDER = ["lobby", "hub", "rest",
         "offw", "mgr", "corw", "stw",
         "fix", "offe", "core", "ste"]

for _mod in ("f2_axis", "f2_west", "f2_east"):
    try:
        _m = importlib.import_module(_mod)
        importlib.reload(_m)
        ROOMS.update(getattr(_m, "ROOMS", {}))
    except ImportError:
        print("[f2] %s 还没写，跳过" % _mod)


# ================================================================ 出图
def build_one(name, do_render=True, do_save=True):
    if name not in ROOMS:
        print("[f2] !! 没有 %s 这间屋（已注册：%s）"
              % (name, sorted(ROOMS)))
        return None
    info = ROOMS[name]()
    if do_render:
        render("f2/" + name)
    if do_save:
        save_blend("f2/" + name)
    print("[f2] %s 完成" % name)
    return info


def build_all(do_render=True, do_save=True, only=None):
    out = []
    for name in (only or ORDER):
        if name not in ROOMS:
            continue
        try:
            out.append(build_one(name, do_render, do_save))
        except Exception as e:                       # noqa: BLE001
            import traceback
            traceback.print_exc()
            print("[f2] !! %s 失败: %s" % (name, e))
    return out


print("[build_f2] 已载入。build_one('mgr') / build_all() / describe('mgr')")
