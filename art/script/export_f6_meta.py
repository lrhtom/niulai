# -*- coding: utf-8 -*-
"""
export_f6_meta.py —— 把 6F 的房间/门导成 Godot 读得动的一份 JSON

    python art/script/export_f6_meta.py   ->  2d/f6/rooms.json

跟 `export_f5_meta.py` 同一件事、同一套自检（门必须跟几何的邻接完全一样、
不许有被接缝切开的门），只有两处不同：

  · 这一层的权限门只有一间：CEO 办公室要 BOSS（用户令 2026-09-07，
    见 `floor6f_geom.PRIV`）。"权限房间必须有门"那条自检因此不再是空跑 ——
    它保证的是"锁规则真的挂在一扇走得到的门上"，不是挂在一间死屋子上。
  · 5F 导的是 `dream`（梦境测试房 + 报酬区间），这一层导的是 `sandbox`
    ——**只是"规划沙盒在哪间屋"这一个字段**。沙盒本身先不做
    （用户令 2026-09-07），导出来是为了以后接那台"制作引擎"时，
    Godot 那边知道去哪找它，不用回头改几何。

这份 JSON 决定三件事：门按钮摆在全景图的哪个像素、手机地图上你在哪儿、
房间叫什么。三件事共用同一份几何，所以"地图上看着通"和"真的走得过去"
不可能对不上。
"""


import io
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(PROJ, "art", "svg"))

SRC = os.path.join(PROJ, "art", "render", "f6", "_doors.json")
OUT = os.path.join(PROJ, "2d", "f6", "rooms.json")

## 看图相机的参数，**必须跟 code/floor2/floor2_player.gd 对得上**
## （5F 直接复用 2F 那个看图相机，同 4F）。一并写进 JSON 是留痕。
CAM_FOV = 78.0
CAM_PAD = 2.0


def main():
    if not os.path.isfile(SRC):
        print("!! 没有 %s，先跑：" % SRC)
        print("   D:/blender.exe -b --python art/script/headless.py -- f6")
        return 1

    import floor6f_geom as G
    import gen_map_6f as MAP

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
            # 进这间屋要几级权限。空串 = 谁都能进。
            priv=str(G.PRIV.get(rid, "")),
            neighbours=sorted(adj.get(rid, [])),
            doors=doors,
        )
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
    # 权限房间必须真的存在，而且**必须有门**（否则那条规则永远触发不了）
    for rid in G.PRIV:
        if rid not in G.ROOMS:
            bad.append("PRIV 里的 %s 不是这一层的房间" % rid)
        elif not adj.get(rid):
            bad.append("PRIV 里的 %s 一扇门都没有，权限规则永远用不上" % rid)
    if G.SANDBOX["room"] not in G.ROOMS:
        bad.append("SANDBOX 指的 %s 不是这一层的房间" % G.SANDBOX["room"])
    if bad:
        for b in bad:
            print("   -", b)
        return 2

    pano = next(iter(shot.values()))["pano"]
    out = dict(
        floor="6F",
        pano=dict(w=pano[0], h=pano[1], hfov=360.0, vfov=120.0),
        cam=dict(fov=CAM_FOV, pad=CAM_PAD),
        # 手机地图的坐标换算：像素 = 原点 + 米 * ppm
        map=dict(png="res://2d/ui/monitor/map_6f.png",
                 w=MAP.W, h=MAP.H, ppm=MAP.PPM, origin=[MAP.OX, MAP.OY]),
        entry=G.ENTRY,
        # 出口：点它 = 下班回 start（同 4F 的 EXIT_ROOM）
        exit="ele",
        priv=dict((k, str(v)) for k, v in G.PRIV.items()),
        # 规划沙盒在哪间屋。**这一版它只是家具**（用户令「先不做」）——
        # 导出来是为了以后接那台"制作引擎"时，Godot 那边知道去哪找它。
        sandbox=dict(room=G.SANDBOX["room"]),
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
    print("   权限门 %s   规划沙盒在 %s（先不做）"
          % ("无" if not G.PRIV else ", ".join("%s=%s" % kv
                                              for kv in G.PRIV.items()),
             G.SANDBOX["room"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
