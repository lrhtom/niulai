# -*- coding: utf-8 -*-
"""
export_room_fx.py —— 全景房间里**会亮的东西在画面的哪儿**（用户令 2026-09-12「全加」）

    D:/blender.exe -b --python art/script/headless.py -- roomfx
    D:/blender.exe -b --python art/script/headless.py -- roomfx f5
    D:/blender.exe -b --python art/script/headless.py -- roomfx f6 ceo chief
    D:/blender.exe -b --python art/script/headless.py -- roomfx b2

    -> 2d/f2/anim/fx.json      2F 大堂 11 间
    -> 2d/f5/anim/fx.json      5F 宿舍 21 间
    -> 2d/f6/anim/fx.json      6F 顶楼 13 间
    -> 2d/dream/anim/fx.json   梦境 B1 17 个机位
    -> 2d/b2/anim/fx.json      B2 研发部（一张透视图，不是全景）

消费方：`code/room_anim.gd`（一份通用件，五层共用）。

## 这个脚本**不渲染**

它只把屋子搭出来、架好那台全景相机，然后把场景里**会发光的东西**挨个投影到
画面像素上。一间屋几秒钟，62 间几分钟。

对照一下：重渲一遍 62 张 Cycles 全景要**两个多小时**。而"让一间屋活过来"
最见效的那几样 —— 指示灯在眨、屏幕在闪、空气里有灰尘 —— 根本不需要重渲，
只需要**知道它们在画面的哪个位置**。差分渲染（home / gate / 牢房那一套）
留给真正需要"这盏灯的光打在整间屋子上"的场合。

## 为什么是扫场景，不是让每个 builder 自己报

五层五套 builder（`build_f5` / `build_f6` / `render_f2_eye` / `build_b1_pano` /
`build_b2`），底下还有 `f5_props` / `f6_props` / `detail_a..d` 十几个道具模块，
几百处 `mat(..., emit=...)`。挨个去改、以后加一件道具还得记得报一次 —— 迟早漏。

扫场景是**结果导向**的：材质上挂了自发光、或者摆了一盏灯，就一定会被扫到。
以后往屋里加一台会亮的机器，重跑一次这个脚本就自动有了。

## 分成四类，Godot 那边按类给不同的动法

    led      小（角直径 < LED_DEG 度）的自发光    -> 一颗一颗地眨，各有各的节奏
    tube     细长（长宽比 > TUBE_AR）的自发光     -> 市电微颤 + 偶尔闪一串
    screen   其余成片的自发光                     -> 屏幕那种很轻的起伏 + 偶尔一道刷新带
    lamp     analytic 灯（area/point/spot）       -> 一整片很慢的呼吸

## 三道护栏

1. **挡住的不要**：360 度全景里，柜子背后、墙那一侧的灯也在场景里。
   从相机往它打一条射线，半路被挡住就丢掉 —— 否则会在一堵墙上凭空多一颗亮点。
2. **骑在接缝上的不要**：等距柱状图的左右边是同一条线，横跨接缝的矩形投影出来
   会是"几乎整幅那么宽"的一个框。宽度超过半幅一律丢（同 `build_home.export_hotspots`）。
3. **每间屋最多 MAX_FX 个**：一间机房几十颗指示灯全挂上去，Godot 那边就是几十个
   节点每帧在算 —— 按"离相机近 + 亮"排个序，取前面那些。剩下的本来也看不清。
"""
import importlib
import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403

PROJ = r"D:/godot/project/exp"

## 角直径小于这么多度算「指示灯」
LED_DEG = 1.6
## 长宽比超过这个算「灯管」
TUBE_AR = 3.2
## 一间屋最多导出几个
MAX_FX = 22
## 自发光强度低于这个不算（0 的材质到处都是）
EMIT_MIN = 0.05
## analytic 灯低于这个瓦数不导（补光用的小灯，画面上看不出）
LAMP_MIN_E = 25.0
## 太远的不要（米）—— 十几米外的一颗 LED 在 2880 宽的图上不到一个像素。
## **按层给**：B2 是一间 26x17 米的大厅，14 米会把对面半个机柜阵列全砍掉；
## 宿舍和办公室一间也就五六米见方，给太大只会把墙那边的灯放进来。
MAX_DIST = 14.0
MAX_DIST_BY_TAG = {"b2": 24.0}
## 画面上的半径至少给这么多像素 —— 一颗 LED 投影出来只有几个像素，
## 但它的**光晕**看起来要大得多，Godot 那边按 rpx 撑开画
MIN_RPX = 3.0
## 半径**封顶**：占画面宽度的几成。
##
## 这一条不是保险，是修一个真 bug：顶灯那种大面光要是离相机很近，
## "沿垂直视线方向推 size/2 米再投影"量出来的会是一个**离谱的角度** ——
## 5F 大堂实测到过 2513 像素（2880 宽的全景上等于 314 度），
## 再乘 Godot 那边的光晕倍数，一颗顶灯的光斑就铺满了整幅图，
## 表现是"整间屋在一起明灭"而不是"那盏灯在呼吸"。
## 近到极处（灯几乎就在头顶）时这个投影本来就是退化的，封顶最省事。
MAX_RPX_FRAC = 0.05


# ================================================================ 扫描
def _emissive(mat):
    """这个材质在发光吗？返回 (亮度, 颜色) 或 None"""
    if mat is None or not mat.use_nodes:
        return None
    b = bsdf_of(mat)
    if b is None:
        return None
    inp = b.inputs
    if "Emission Strength" not in inp:
        return None
    s = float(inp["Emission Strength"].default_value)
    if s < EMIT_MIN:
        return None
    col = None
    for k in ("Emission Color", "Emission"):
        if k in inp:
            try:
                col = list(inp[k].default_value)[:3]
            except TypeError:
                col = None
            break
    if col is None or max(col) <= 0.004:
        return None
    return s, col


def _world_corners(o):
    """物体世界包围盒的 8 个角"""
    return [o.matrix_world @ Vector(c) for c in o.bound_box]


def _blocked(sc, dg, origin, target):
    """从相机到目标之间有没有东西挡着。留 2 厘米余量，免得打在目标自己身上。"""
    d = Vector(target) - Vector(origin)
    dist = d.length
    if dist < 0.05:
        return False, dist
    hit = sc.ray_cast(dg, Vector(origin), d.normalized(),
                      distance=max(0.02, dist - 0.02))
    return bool(hit[0]), dist


def _seam_ok(rect, w):
    """横跨 ±180 度接缝的框投影出来会是"几乎整幅那么宽"，一律丢掉"""
    return rect["w"] < w * 0.5 and rect["w"] > 0


def scan(sc, cam, eye, pano=True, max_dist=MAX_DIST):
    """把这个场景里会亮的东西全扫出来，返回 fx 列表（画面像素坐标）"""
    dg = bpy.context.evaluated_depsgraph_get()
    w, h = sc.render.resolution_x, sc.render.resolution_y
    hfov = float(cam.get("hfov", 360.0)) if pano else 0.0
    deg_px = (w / hfov) if pano else 0.0     # 一度几个像素
    origin = tuple(cam.matrix_world.translation)
    out = []

    def proj(p):
        if pano:
            return project_px_pano(p, cam=cam, scene=sc)
        return project_px(p, scene=sc)

    def rect(points):
        if pano:
            return rect_px_pano(points, cam=cam, scene=sc)
        return rect_px(points, scene=sc)

    # ---------------------------------------------------------- 自发光的面
    for o in sc.objects:
        if o.type != "MESH" or o.hide_render:
            continue
        hit = None
        for slot in o.material_slots:
            e = _emissive(slot.material)
            if e is not None:
                hit = e
                break
        if hit is None:
            continue
        stren, col = hit
        cs = _world_corners(o)
        ctr = sum(cs, Vector((0, 0, 0))) / 8.0
        blocked, dist = _blocked(sc, dg, origin, ctr)
        if blocked or dist > max_dist:
            continue
        px, py, _ = proj(ctr)
        if not (0.0 <= px <= w and -h * 0.2 <= py <= h * 1.2):
            continue
        r = rect(cs)
        if pano and not _seam_ok(r, w):
            continue
        # 世界尺寸 -> 角直径（度）。**用世界尺寸算，不用投影出来的框** ——
        # 全景图靠近上下边缘会被拉得很扁，框的高宽比在那儿是骗人的。
        dims = [o.dimensions.x, o.dimensions.y, o.dimensions.z]
        dims.sort()
        big, mid = dims[2], dims[1]
        ang = math.degrees(math.atan2(big * 0.5, max(dist, 0.2))) * 2.0
        ar = big / max(mid, 1e-4)
        if ang < LED_DEG:
            kind = "led"
        elif ar > TUBE_AR:
            kind = "tube"
        else:
            kind = "screen"
        rpx = min(w * MAX_RPX_FRAC, max(MIN_RPX, max(r["w"], r["h"]) * 0.5))
        out.append(dict(k=kind, at=[round(px, 1), round(py, 1)],
                        rect=[r["x"], r["y"], max(2, r["w"]), max(2, r["h"])],
                        rpx=round(rpx, 1),
                        c=[round(c, 3) for c in col], d=round(dist, 2),
                        ang=round(ang, 2), s=round(stren, 2),
                        n=o.name))

    # ---------------------------------------------------------- analytic 灯
    for o in sc.objects:
        if o.type != "LIGHT" or o.hide_render:
            continue
        d = o.data
        e = float(getattr(d, "energy", 0.0))
        if e < LAMP_MIN_E:
            continue
        p = tuple(o.matrix_world.translation)
        blocked, dist = _blocked(sc, dg, origin, p)
        if blocked or dist > max_dist:
            continue
        px, py, _ = proj(p)
        if not (0.0 <= px <= w and -h * 0.2 <= py <= h * 1.2):
            continue
        # 灯本身没有"大小"可投影，按它的 size / radius 估一个角直径
        size = 0.35
        if d.type == "AREA":
            size = max(float(getattr(d, "size", 0.3)),
                       float(getattr(d, "size_y", 0.3)))
        elif d.type == "POINT":
            size = max(0.12, float(getattr(d, "shadow_soft_size", 0.12)) * 2.0)
        ang = math.degrees(math.atan2(size * 0.5, max(dist, 0.2))) * 2.0
        # 半径**量出来**，不是拿角度换算：透视图没有"每度几像素"，
        # 全景图靠近上下边缘每度对应的像素也不是常数。
        # 做法是把灯心沿着"垂直于视线的方向"推 size/2 米，投影一下量两点距离。
        side = (Vector(p) - Vector(origin)).normalized().cross(Vector((0, 0, 1)))
        if side.length < 1e-4:
            side = Vector((1, 0, 0))
        qx, qy, _ = proj(tuple(Vector(p) + side.normalized() * (size * 0.5)))
        rpx = min(w * MAX_RPX_FRAC, max(MIN_RPX, math.hypot(qx - px, qy - py)))
        out.append(dict(k="lamp", at=[round(px, 1), round(py, 1)],
                        rpx=round(rpx, 1),
                        c=[round(c, 3) for c in list(d.color)[:3]],
                        d=round(dist, 2), ang=round(max(ang, 1.2), 2),
                        e=round(e, 1), n=o.name))

    # ---------------------------------------------------------- 挑前 MAX_FX 个
    # 近的、亮的、成片的排前面。指示灯给一点加成 —— 它们最小，但"在眨的那颗灯"
    # 恰恰是让一间屋活过来最管用的东西。
    def score(f):
        bonus = {"led": 2.2, "screen": 1.6, "tube": 1.4, "lamp": 1.0}[f["k"]]
        return bonus * f.get("ang", 1.0) / max(f["d"], 0.5)

    out.sort(key=score, reverse=True)
    out = out[:MAX_FX]
    # **物体名留着**：光斑摆错了位置的时候，"哪一样东西"是唯一能追下去的线索
    # （2026-09-12 第一版把它删了省字节，结果查"这块亮斑是啥"只能靠猜）。
    # 一间屋二十来个名字，整份 json 也就多几 KB。
    return out, deg_px


# ================================================================ 每层的适配
def _f2(rid):
    import render_f2_eye
    importlib.reload(render_f2_eye)
    render_f2_eye.shoot(rid, do_render=False)
    return bpy.context.scene, bpy.context.scene.camera, render_f2_eye.EYE


def _f5(rid):
    import build_f5
    importlib.reload(build_f5)
    build_f5.shoot(rid, do_render=False)
    return bpy.context.scene, bpy.context.scene.camera, build_f5.EYE


def _f6(rid):
    # **走 build_f6.shoot，不是 build_f5.shoot** —— 它会先 `_install()`
    # 把 6F 的几何 / 道具 / 朝向表装进 build_f5 那台机器。
    # 直接调 build_f5 的话建出来的是 5F 的屋子，名字却按 6F 存。
    import build_f6
    importlib.reload(build_f6)
    build_f6.shoot(rid, do_render=False)
    return bpy.context.scene, bpy.context.scene.camera, build_f6.B.EYE


def _dream(name):
    import build_b1_pano
    importlib.reload(build_b1_pano)
    build_b1_pano.shoot(name, do_render=False)
    return bpy.context.scene, bpy.context.scene.camera, build_b1_pano.EYE


def _b2(_rid):
    import build_b2
    importlib.reload(build_b2)
    build_b2.build(do_render=False)
    return bpy.context.scene, bpy.context.scene.camera, 0.0


def _rooms(tag):
    if tag == "f2":
        import build_f2
        importlib.reload(build_f2)
        return list(build_f2.ROOMS)
    if tag == "f5":
        import build_f5
        importlib.reload(build_f5)
        return list(build_f5.ORDER)
    if tag == "f6":
        import build_f6
        importlib.reload(build_f6)
        return list(build_f6.G.ROOMS)
    if tag == "dream":
        import build_b1_pano
        importlib.reload(build_b1_pano)
        return list(build_b1_pano.SCENES)
    return ["room"]


FLOORS = {
    "f2": (_f2, "2d/f2/anim", True),
    "f5": (_f5, "2d/f5/anim", True),
    "f6": (_f6, "2d/f6/anim", True),
    "dream": (_dream, "2d/dream/anim", True),
    "b2": (_b2, "2d/b2/anim", False),
}


def build(tag, only=None):
    fn, dst, pano = FLOORS[tag]
    rooms = only or _rooms(tag)
    out = {"rooms": {}}
    for rid in rooms:
        try:
            sc, cam, eye = fn(rid)
        except Exception as ex:                       # noqa: BLE001
            print("[roomfx] !! %s/%s 建不起来：%s" % (tag, rid, ex))
            continue
        if cam is None:
            print("[roomfx] !! %s/%s 没有相机" % (tag, rid))
            continue
        fx, deg_px = scan(sc, cam, eye, pano=pano,
                          max_dist=MAX_DIST_BY_TAG.get(tag, MAX_DIST))
        out.setdefault("size", [sc.render.resolution_x, sc.render.resolution_y])
        out["pano"] = bool(pano)
        if pano:
            out["deg_px"] = round(deg_px, 4)
        out["rooms"][rid] = fx
        n = {}
        for f in fx:
            n[f["k"]] = n.get(f["k"], 0) + 1
        print("[roomfx] %-6s %-16s %2d 个  %s" % (tag, rid, len(fx),
              "  ".join("%s x%d" % kv for kv in sorted(n.items()))))
    d = os.path.join(PROJ, dst)
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, "fx.json")
    # 挑着重跑的时候**合并**，别把没跑的那些屋子清掉
    if only and os.path.isfile(p):
        old = json.load(open(p, encoding="utf-8"))
        old.setdefault("rooms", {}).update(out["rooms"])
        old.update({k: v for k, v in out.items() if k != "rooms"})
        out = old
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("[roomfx] -> %s   %d 间" % (p, len(out["rooms"])))
    return out


def build_all(only=None):
    tags = only or list(FLOORS)
    for t in tags:
        if t in FLOORS:
            build(t)
        else:
            print("[roomfx] !! 没有 %s 这一层（有的是 %s）" % (t, list(FLOORS)))
