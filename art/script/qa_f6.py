# -*- coding: utf-8 -*-
"""qa_f6.py —— 把 6F 每间屋**建出来但不渲染**，量一遍家具的位置，导出 JSON。

    D:/blender.exe -b --python art/script/headless.py -- f6qa
    D:/blender.exe -b --python art/script/headless.py -- f6qa ceo tea

## 为什么要这个东西

渲染图是**从房间正中往外看的全景**，于是有一整类错误它天生看不见：
东西摆在相机身上（人站在会议桌正中）、家具悬在半空、腿在地上而它托着的
那块板是透明的（读作"四根莫名其妙的柱子"）、大件贴到墙里去、
或者干脆这间屋就是空的。这些在**平面图**上一眼就能看出来，
在 360 全景里要盯着看半天还未必看得出。

所以这里不出图，只出**数**：每个物体的世界 AABB + 一串判据。
画平面图和出报告在 `qa_plan.py`（那边有 PIL，Blender 里没有）。

## 判据都是"读起来不对"，不是"数学上不对"

    相机撞家具   物体的水平投影盖住原点 -> 玩家站在这件东西里面
    挡门        物体压住门口那块净空 -> 门读作"打不开"
    穿墙        物体伸到墙外面去了（挂墙的东西有 0.2 m 豁免）
    悬空        离地 0.3 m 以上、脚下什么都没有、又不贴墙不贴顶
    空屋        大件数量 / 家具占地率太低 -> 这间屋是"简陋"的

一条都不许自动改。这里只负责**指出来**，改在 f6_props.py 手里。
"""

import json
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import build_f5 as B          # noqa: E402
import build_f6 as F6         # noqa: E402
import floor6f_geom as G      # noqa: E402

OUT = r"D:/godot/project/exp/art/plan/f6_qa.json"
EYE = 1.62


def _aabb(ob):
    """世界坐标 AABB。用 bound_box（已含缩放/旋转的局部盒的八个角）。"""
    pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]
    return [min(xs), min(ys), min(zs), max(xs), max(ys), max(zs)]


def _snapshot(rid):
    """建一间屋，返回 (房间信息, 外壳物体名集合, 家具物体列表)。"""
    snap = []
    orig = B._props_module

    def _hook():
        mod = orig()

        class _Wrap(object):
            def __getattr__(self, k):
                return getattr(mod, k)

            def fill(self, *a, **kw):
                # fill 之前场景里有的都是外壳（地/顶/墙/门/闷盒/窗/挡黑）
                snap.append(set(bpy.data.objects.keys()))
                return mod.fill(*a, **kw)

        return _Wrap()

    B._props_module = _hook
    try:
        info = F6.build_one(rid)
    finally:
        B._props_module = orig
    shell = snap[0] if snap else set()

    props = []
    for ob in bpy.data.objects:
        if ob.type not in ("MESH", "LIGHT", "EMPTY"):
            continue
        rec = dict(name=ob.name, type=ob.type, shell=(ob.name in shell))
        if ob.type == "LIGHT":
            p = ob.matrix_world.translation
            rec["aabb"] = [p.x, p.y, p.z, p.x, p.y, p.z]
            rec["energy"] = float(getattr(ob.data, "energy", 0.0))
        else:
            rec["aabb"] = _aabb(ob)
            ms = [s.material.name for s in ob.material_slots if s.material]
            rec["mat"] = ms[0] if ms else ""
        props.append(rec)
    return info, props


def run(only=None):
    F6._install()
    ids = [r for r in G.ROOMS if (not only or r in only)]
    out = dict(floor="6F", eye=EYE, rooms=[])
    for rid in ids:
        info, props = _snapshot(rid)
        W, D, H = info["size"]
        out["rooms"].append(dict(
            id=rid, kind=info["kind"], size=[W, D, H],
            doors=[dict(wall=d["wall"], at=d["at"], w=d["w"], other=d["other"])
                   for d in info["doors"]],
            objs=props))
        print("[f6qa] %-8s %5.1f x %-5.1f  物体 %d（外壳 %d）"
              % (rid, W, D, len(props),
                 sum(1 for o in props if o["shell"])))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False)
    print("[f6qa] -> %s（%d 间）" % (OUT, len(out["rooms"])))
    return out
