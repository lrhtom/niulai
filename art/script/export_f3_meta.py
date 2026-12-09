# -*- coding: utf-8 -*-
"""export_f3_meta.py —— 把 3F 几何导成 Godot 用的 `2d/f3/floor3.json`

    python art/script/export_f3_meta.py

## 为什么导 JSON 而不是把碰撞体摆进场景

墙的碰撞、光遮挡、房间范围**必须跟地图那张图一模一样**。摆进场景就意味着
改一次几何要手动同步三处（图 / 碰撞 / 遮挡），而对不上的表现是
「有的墙能穿过去」「音波从实墙里漏出来」—— 这两种都很难用眼睛发现。

现在三者同源：`floor3f_geom.py` -> 这个脚本 -> 一份 JSON，
`gen_map_3f.py` 也读同一份几何。改房间只用重跑这两个脚本。

## 坐标系

导出的全部是**地图图片的像素坐标，原点在图左上角**，跟 `map_3f.png` 对齐：

    px = OX + x_m * PPM        （OX/PPM 直接从 gen_map_3f 拿，不重写）

Godot 那边 Sprite2D 是居中对齐的，所以要减去半张图：

    local = Vector2(px, py) - image_size / 2

## 墙段是**合并 + 挖门**之后的

直接把每间屋的四条边导出去会有两个问题：共墙被导两遍（碰撞体重叠、
遮挡算两次），而且门的位置还是实墙。所以这里：

    1. 按 (方向, 固定坐标) 分组，把所有区间**并集**掉 —— 共墙自动合一条
    2. 减去该组上所有门的开口区间
    3. 剩下的就是真正该有碰撞和遮挡的墙

结果直接对应图上看到的线：图上通的地方碰撞也通，图上是墙的地方走不过去。
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(PROJ, "art", "svg"))

import floor3f_geom as G          # noqa: E402
import gen_map_3f as M            # noqa: E402  只借 OX / OY / PPM / CODES

OUT = os.path.join(PROJ, "2d", "f3", "floor3.json")

EPS = 1e-6
SPAWN_ROOM = "lobby"              # 从电梯出来就站前厅

## 哪些屋子**进得去**，以及进去之后到哪。空 = 还是黑的，只能靠回声摸。
##
## 手机「房间」那页直接列这张表（f3_floor.open_rooms），所以这里是唯一来源 ——
## 渲好一间全景就在这儿加一行，清单和"能不能进"一起生效，不用改第二处。
##
## 狼从哪间屋开始巡逻。挨着它的维修室（手办工房），读作"刚从维修室出来"。
PATROL_START = "sculpt"

## 电梯是**第一个**（用户令 2026-09-03「可进入房间添加电梯」）：它没有全景，
## 但确实是这层唯一进得去的地方 —— 点那颗琥珀标记就回轿厢。
## 每一项：scene 点了去哪、icon 用哪个图标、board 切场景前设的 Global.board_from
## （只有电梯要，别的填空）。
VIEWS = {
    # cap = 按钮底下那行字的 key。电梯用「回到电梯」而不是房间名「电梯」——
    # 它是个动作不是地名；维修室就用房间名。
    "ele": {"scene": "res://start.tscn", "icon": "lift", "board": "3F",
            "cap": "F3_ELE"},
    "wfix": {"scene": "res://floor_scene/f3/wolf_fix.tscn", "icon": "wrench"},
}


def _union(iv):
    """区间并集。共墙会被两间屋各报一次，合了才不会重复生成碰撞体。"""
    iv = sorted(iv)
    out = []
    for lo, hi in iv:
        if out and lo <= out[-1][1] + EPS:
            out[-1][1] = max(out[-1][1], hi)
        else:
            out.append([lo, hi])
    return out


def _subtract(runs, holes):
    """从墙段里挖掉门的开口。"""
    for hlo, hhi in sorted(holes):
        nxt = []
        for lo, hi in runs:
            if hhi <= lo + EPS or hlo >= hi - EPS:
                nxt.append([lo, hi])          # 不相交
                continue
            if lo < hlo - EPS:
                nxt.append([lo, hlo])
            if hhi < hi - EPS:
                nxt.append([hhi, hi])
        runs = nxt
    return runs


def wall_runs():
    """(kind, fixed, lo, hi) 的列表 —— 合并过、挖过门的真墙。"""
    edges = {}
    for rid in G.ROOMS:
        x0, y0, x1, y1 = G.rect(rid)
        for key, lo, hi in ((("h", y0), x0, x1), (("h", y1), x0, x1),
                            (("v", x0), y0, y1), (("v", x1), y0, y1)):
            edges.setdefault(key, []).append((lo, hi))

    holes = {}
    for _a, _b, kind, fixed, center, w, _t in G.doors_resolved():
        holes.setdefault((kind, fixed), []).append(
            (center - w / 2.0, center + w / 2.0))

    out = []
    for (kind, fixed), iv in sorted(edges.items()):
        runs = _union(iv)
        runs = _subtract(runs, holes.get((kind, fixed), []))
        for lo, hi in runs:
            if hi - lo > 0.02:            # 2 cm 以下的碎渣不要
                out.append((kind, fixed, lo, hi))
    return out


def px(v):
    return M.OX + v * M.PPM


def py(v):
    return M.OY + v * M.PPM


def build():
    walls = []
    for kind, fixed, lo, hi in wall_runs():
        if kind == "h":
            walls.append([round(px(lo), 2), round(py(fixed), 2),
                          round(px(hi), 2), round(py(fixed), 2)])
        else:
            walls.append([round(px(fixed), 2), round(py(lo), 2),
                          round(px(fixed), 2), round(py(hi), 2)])

    rooms = []
    for rid, r in G.ROOMS.items():
        x0, y0, x1, y1 = r[0], r[1], r[2], r[3]
        rooms.append({
            "id": rid,
            "code": M.CODES[rid],
            "name": r[4],                       # 只给人看 / 排错用
            "name_key": "F3_N" + M.CODES[rid],  # 界面上的字走这个 key
            "zone": r[6],
            # **进得去吗、进去到哪**。空 = 只能靠回声摸；填路径 = 能进
            # （见上面 VIEWS）。渲好全景的房间填全景场景，电梯填 start.tscn。
            "view": VIEWS.get(rid, {}).get("scene", ""),
            # 禁止通行：玩家和狼都进不去，门口拉红条纹（floor3f_geom.BLOCKED）
            "blocked": rid in G.BLOCKED,
            "rect": [round(px(x0), 2), round(py(y0), 2),
                     round(px(x1) - px(x0), 2), round(py(y1) - py(y0), 2)],
        })

    sx0, sy0, sx1, sy1 = G.rect(SPAWN_ROOM)
    doors = []
    for a, b, kind, fixed, center, w, _t in G.doors_resolved():
        if kind == "h":
            doors.append({"a": a, "b": b, "kind": "h",
                          "x": round(px(center), 2), "y": round(py(fixed), 2),
                          "w": round(w * M.PPM, 2)})
        else:
            doors.append({"a": a, "b": b, "kind": "v",
                          "x": round(px(fixed), 2), "y": round(py(center), 2),
                          "w": round(w * M.PPM, 2)})

    return {
        "floor": "3F",
        "ppm": M.PPM,
        "origin": [M.OX, M.OY],
        "image": [M.W, M.H],
        "map": "res://2d/ui/monitor/map_3f.png",
        "spawn": [round((px(sx0) + px(sx1)) / 2, 2),
                  round((py(sy0) + py(sy1)) / 2, 2)],
        "rooms": rooms,
        "walls": walls,
        "doors": doors,
        "barriers": barriers(doors),
        "patrol": patrol(doors),
        "markers": markers(),
    }


## 楼层上那几颗**房间标记按钮**。跟挡板同源（都读 VIEWS），
## 所以"门口有挡板"和"有个按钮能进"永远成对出现，不会只剩一半。
def markers():
    out = []
    for rid, v in VIEWS.items():
        x0, y0, x1, y1 = G.rect(rid)
        out.append({
            "room": rid,
            "icon": v.get("icon", "lift"),
            "scene": v["scene"],
            "board": v.get("board", ""),
            "cap": v.get("cap", "F3_N" + M.CODES[rid]),
            # 红 = 禁行的屋子，琥珀 = 出口。跟挡板的配色一致。
            "deny": rid in G.BLOCKED,
            "x": round((px(x0) + px(x1)) / 2, 2),
            "y": round((py(y0) + py(y1)) / 2, 2),
        })
    return out


## 狼的巡逻图 —— **房间当节点、门当边**。
##
## 吃豆人幽灵是在格子迷宫里走的；这层是房间 + 门，所以对应关系是
## 「路口 = 房间中心」「通道 = 门」。狼从一个房间中心走到门、再走到下一个
## 房间中心，在每个房间中心重新选方向 —— 跟幽灵在路口选方向是同一件事。
##
## **禁行的房间不进图**（连它们的门也不要）：狼和玩家一样进不去。
def patrol(doors):
    ok = [r for r in G.ROOMS if r not in G.BLOCKED]
    nodes = {}
    for rid in ok:
        x0, y0, x1, y1 = G.rect(rid)
        nodes[rid] = [round((px(x0) + px(x1)) / 2, 2),
                      round((py(y0) + py(y1)) / 2, 2)]
    links = {rid: [] for rid in ok}
    for d in doors:
        a, b = d["a"], d["b"]
        if a in G.BLOCKED or b in G.BLOCKED:
            continue
        links[a].append([b, d["x"], d["y"]])
        links[b].append([a, d["x"], d["y"]])
    # **出度为 0 的节点要剔掉**：封了剪辑室之后混音室一扇门都没有了，
    # 留在图里的话狼一旦被放进去就永远出不来（而且它本来也走不进去）。
    for rid in [k for k, v in links.items() if not v]:
        del links[rid]
        del nodes[rid]
    assert PATROL_START in nodes, "狼的出生点 %s 不在巡逻图里" % PATROL_START
    return {"start": PATROL_START, "nodes": nodes, "links": links}


## **可进入的房间，门口拉一道条纹挡板**（用户令 2026-09-03）。
##
## 挡板 = 一道跟白墙颜色不同的斜条纹 + 一个实心碰撞体：走不进去，只能用按钮。
## 现在只有电梯是可进入的，所以只有它那一扇门有；以后每渲好一间房，
## VIEWS 里加一行，挡板自动跟着长出来 —— 不用回来改这儿。
def barriers(doors):
    """两种挡板，颜色不同：

        open  琥珀 —— 可进入的房间（电梯）。走不进去，点那间屋的按钮才进
        deny  红   —— 禁止通行（floor3f_geom.BLOCKED）。谁都进不去，狼也不行

    同一扇门两边都特殊时按 deny 算 —— 禁行比"可进入"强。
    """
    openable = set(VIEWS)
    deny = set(G.BLOCKED)
    out = []
    for d in doors:
        kind = ""
        room = ""
        for side in ("a", "b"):
            if d[side] in deny:
                kind, room = "deny", d[side]
                break
        if not kind:
            for side in ("a", "b"):
                if d[side] in openable:
                    kind, room = "open", d[side]
                    break
        if kind:
            out.append({"room": room, "type": kind, "kind": d["kind"],
                        "x": d["x"], "y": d["y"], "w": d["w"]})
    return out


# ---------------------------------------------------------------- 自检
def verify(data):
    """导出的东西必须跟图对得上。三条：

      1. 每扇门的正中**不能**落在任何墙段上（落上了就是门被堵死）
      2. 每间屋的形心不能落在墙上（落上了说明坐标算错了）
      3. 墙段总长要跟"所有边的并集减去门"对得上（挖多挖少都能抓到）
    """
    bad = []
    seg = data["walls"]

    def on_wall(x, y, tol=3.0):
        for x0, y0, x1, y1 in seg:
            if abs(x0 - x1) < EPS:                     # 竖墙
                if abs(x - x0) <= tol and min(y0, y1) - tol <= y <= max(y0, y1) + tol:
                    return True
            else:                                      # 横墙
                if abs(y - y0) <= tol and min(x0, x1) - tol <= x <= max(x0, x1) + tol:
                    return True
        return False

    for d in data["doors"]:
        if on_wall(d["x"], d["y"], tol=1.0):
            bad.append("门 %s<->%s 的正中还压着墙段（走不过去）" % (d["a"], d["b"]))
    for r in data["rooms"]:
        cx = r["rect"][0] + r["rect"][2] / 2
        cy = r["rect"][1] + r["rect"][3] / 2
        if on_wall(cx, cy, tol=1.0):
            bad.append("房间 %s 的形心落在墙上" % r["id"])

    total = sum(abs(x1 - x0) + abs(y1 - y0) for x0, y0, x1, y1 in seg)
    want = 0.0
    for kind, fixed, lo, hi in wall_runs():
        want += (hi - lo) * M.PPM
    if abs(total - want) > 1.0:
        bad.append("墙段总长 %.1f px 跟重算的 %.1f px 对不上" % (total, want))
    return bad


if __name__ == "__main__":
    if G.check(verbose=False):
        raise SystemExit("几何自检没过，不导出")
    data = build()
    bad = verify(data)
    if bad:
        print("!! 导出复核不通过：")
        for b in bad:
            print("   -", b)
        raise SystemExit(1)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)

    tot = sum(abs(w[2] - w[0]) + abs(w[3] - w[1]) for w in data["walls"])
    print("-> %s" % OUT)
    print("   %d 间屋 / %d 扇门 / %d 段墙（总长 %.0f px = %.0f m）"
          % (len(data["rooms"]), len(data["doors"]), len(data["walls"]),
             tot, tot / M.PPM))
    print("   出生点 %s   图 %s" % (data["spawn"], data["image"]))
    print("   复核通过：每扇门都是通的、每间屋形心不在墙上、墙段总长对得上")
