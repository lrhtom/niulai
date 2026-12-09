# -*- coding: utf-8 -*-
"""
export_f4_meta.py —— 把 4F 的房间/门/补气点导成 Godot 读得动的一份 JSON

    python art/script/export_f4_meta.py   ->  2d/f4/rooms.json

## 为什么要单独导一份

Godot 那边需要的东西散在三处：

  · 房间有哪些、叫什么、通向谁、哪儿能补气 —— `floor4f_geom.py`（Python，Godot 读不了）
  · 每张全景的 **heading**、每扇门在**图上**的像素位置 —— 渲染时才算得出来
    （`art/render/f4/_doors.json`）
  · 房间在**手机地图**上的像素位置 —— `art/svg/gen_map_4f.py` 的 PPM / 原点

合成一份平的 JSON 放进 `2d/f4/`，游戏只认这一个文件。

## 这份 JSON 决定了三件事，所以它必须是唯一来源

  1. **门按钮摆哪儿**（`doors[].px/py`）—— 运行时按这个在全景上生成按钮
  2. **手机地图上你在哪儿**（`rect` + 顶层的 `ppm` / `origin`）
  3. **哪间屋能补气 / 能充电，补到多少**（`o2` / `power`）

三件事共用同一份几何，所以"地图上看着通"和"真的走得过去"不可能对不上。

## 门按钮不烤进 tscn（跟 2F 不一样）

2F 是 `gen_f2_arrows.py --write` 把 25 个按钮节点写进 floor2.tscn 的。
4F 有 56 条门记录（28 扇门两边各记一次），而且这一夜还在调地图 ——
每改一次门就要重生成一次场景文件，太容易漏。所以 4F 的按钮是
**运行时按这份 JSON 生成的**（见 code/floor4/f4_doors.gd）。
代价是编辑器里看不到按钮，换来的是改地图只要重跑这个脚本。
"""

import io
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(PROJ, "art", "svg"))

SRC = os.path.join(PROJ, "art", "render", "f4", "_doors.json")
OUT = os.path.join(PROJ, "2d", "f4", "rooms.json")

## 看图相机的参数，**必须跟 code/floor2/floor2_player.gd 对得上**
## （4F 直接复用 2F 那个看图相机）。一并写进 JSON 是留痕：
## 以后谁把 FOV 改了、门却没重验，对比这两个数就知道该重跑检查。
CAM_FOV = 78.0
CAM_PAD = 2.0


def main():
    if not os.path.isfile(SRC):
        print("!! 没有 %s，先跑：" % SRC)
        print("   D:/blender.exe -b --python art/script/headless.py -- f4")
        return 1

    import floor4f_geom as G
    import gen_map_4f as MAP

    shot = {r["id"]: r for r in json.load(io.open(SRC, encoding="utf-8"))}
    adj = G.adjacency()
    rooms = {}
    missing = []
    for rid, meta in G.ROOMS.items():
        s = shot.get(rid)
        if s is None:
            missing.append(rid)
            continue
        x0, y0, x1, y1 = G.rect(rid)
        doors = []
        for m in s["marks"]:
            doors.append(dict(to=m["other"], px=m["px"], py=m["py"],
                              yaw=m["yaw"], w=m["w"], dist=m["dist"],
                              wall=m["wall"], seam=m.get("seam", 0.0)))
        # 门按**图上从左到右**排：以后要做「按 Tab 轮着选门」时顺序才自然
        doors.sort(key=lambda d: d["px"])
        rooms[rid] = dict(
            id=rid, code=MAP.CODES[rid], name_cn=meta[4], sub_cn=meta[5],
            zone=meta[6], kind=s["kind"], heading=s["heading"],
            size=s["size"], rect=[x0, y0, x1, y1],
            center=[round((x0 + x1) / 2.0, 3), round((y0 + y1) / 2.0, 3)],
            o2=round(float(G.O2.get(rid, 0.0)), 3),
            power=round(float(G.POWER.get(rid, 0.0)), 3),
            neighbours=sorted(adj.get(rid, [])),
            doors=doors,
        )
        # 补给按钮挂在哪台设备上（build_f4._fill_mark 投影的；没有补给点就不写）
        if s.get("fill"):
            rooms[rid]["fill"] = s["fill"]
    if missing:
        print("!! 这几间还没渲：%s" % missing)

    # ---- 一致性：JSON 里的门必须跟几何的邻接**完全一样**。
    # 对不上就是"图上有门但走不过去"或者反过来 —— 这种 bug 只有玩到那间屋
    # 才会发现，所以在这儿一次抓完。
    bad = []
    for rid, r in rooms.items():
        got = sorted(d["to"] for d in r["doors"])
        want = sorted(adj.get(rid, []))
        if got != want:
            bad.append("%s 的门对不上：图里 %s，几何里 %s" % (rid, got, want))
        for d in r["doors"]:
            if d["seam"] < 0:
                bad.append("%s -> %s 被接缝切开 %.1f°，按钮摆不了"
                           % (rid, d["to"], -d["seam"]))
    # 补给点必须**都有**按钮位置，而且看得见 —— 缺一个就是"进了氧气室没按钮"
    for rid in list(G.O2) + list(G.POWER):
        fl = rooms.get(rid, {}).get("fill")
        if not fl:
            bad.append("%s 是补给点但没有按钮位置（先跑 headless f4 points %s）" % (rid, rid))
        elif not fl.get("ok", False):
            bad.append("%s 的补给设备从屋子正中看不见" % rid)
    if bad:
        for b in bad:
            print("   -", b)
        return 2

    pano = next(iter(shot.values()))["pano"]
    out = dict(
        floor="4F",
        pano=dict(w=pano[0], h=pano[1], hfov=360.0, vfov=120.0),
        cam=dict(fov=CAM_FOV, pad=CAM_PAD),
        # 手机地图的坐标换算：像素 = 原点 + 米 * ppm
        map=dict(png="res://2d/ui/monitor/map_4f.png",
                 w=MAP.W, h=MAP.H, ppm=MAP.PPM, origin=[MAP.OX, MAP.OY]),
        entry=G.ENTRY,
        o2=dict((k, round(float(v), 3)) for k, v in G.O2.items()),
        power=dict((k, round(float(v), 3)) for k, v in G.POWER.items()),
        order=list(G.ROOMS),
        rooms=rooms,
    )
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with io.open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    nd = sum(len(r["doors"]) for r in rooms.values())
    print("-> %s" % OUT)
    print("   %d 间屋 / %d 条门记录（= %d 扇门两边各记一次）"
          % (len(rooms), nd, len(G.DOORS)))
    print("   %d 个补气点 %s / %d 个充电点 %s"
          % (len(G.O2), list(G.O2), len(G.POWER), list(G.POWER)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
