# -*- coding: utf-8 -*-
"""
export_f2_meta.py —— 把 2F 的房间/门数据导成 Godot 读得动的一份 JSON

    python art/script/export_f2_meta.py   ->  2d/f2/doors.json

## 为什么要单独导一份

Godot 那边需要知道的三样东西分散在两处：

  · 房间有哪些、叫什么、属于哪个分区、门通向谁 —— 在 `floor2f_geom.py`
  · 每张全景的 **heading**、每扇门在**图上**占哪一段角度 —— 在渲染时才算得出来
    （`art/render/f2_eye/_doors.json`）

前者是 Python 模块，Godot 读不了；后者是渲染中间产物，不该让游戏去 art/ 里翻。
所以合并成一份平的 JSON 放进 `2d/f2/`，游戏只认这一个文件。

## heading 是干什么的

全景不是正对北渲的 —— 每间屋都转了一个角度，好让**接缝落在没有门的墙上**
（见 render_f2_eye.best_heading）。所以「世界方位」和「图上角度」差一个 heading：

    图上角度 = 世界方位 + heading      （都归一到 ±180）

要做「进屋时朝向来路那扇门」「点某扇门就转过去」，用的是**图上角度**，
也就是每扇门记录里的 `yaw`。heading 一并存着，是为了以后要反推世界方位时有据可查。
"""

import io
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

SRC = os.path.join(PROJ, "art", "render", "f2_eye", "_doors.json")
OUT = os.path.join(PROJ, "2d", "f2", "doors.json")

## 看图相机的参数，**必须跟 code/floor2/floor2_player.gd 对得上**。
## 一并写进 JSON 是为了让"这批图是按什么相机验过的"留在数据里 ——
## 以后谁把 FOV 改了、门却没重验，对比这两个数就知道该重跑检查了。
CAM_FOV = 78.0
CAM_PAD = 2.0


def _pano_consts():
    """全景覆盖多少度 —— 从 render_f2_eye.py 的**源码里抠**，不 import 它。

    那个模块 import 了 `_lib`，而 `_lib` 第一行就 `import bpy` ——
    只有在 Blender 里跑得起来。这个导出脚本本来是普通 python 就该能跑的
    （它只是把两份数据拼一起），为了拿四个常量就把整条工具链绑死在 Blender 上
    不值。所以正则抠出来。

    抠不到就报错退出，**不给默认值** —— 默认值错了的表现是
    "上下看能看出图外面去"，不报错、只是露黑边，最难查。
    """
    import re
    src = io.open(os.path.join(HERE, "render_f2_eye.py"),
                  encoding="utf-8").read()
    def grab(name):
        m = re.search(r"^%s\s*=\s*([0-9.]+)" % name, src, re.M)
        if m:
            return float(m.group(1))
        m = re.search(r"^PANO_W,\s*PANO_H\s*=\s*(\d+),\s*(\d+)", src, re.M)
        if m and name in ("PANO_W", "PANO_H"):
            return float(m.group(1 if name == "PANO_W" else 2))
        m = re.search(r"^HFOV,\s*VFOV\s*=\s*([0-9.]+),\s*([0-9.]+)", src, re.M)
        if m and name in ("HFOV", "VFOV"):
            return float(m.group(1 if name == "HFOV" else 2))
        raise SystemExit("!! render_f2_eye.py 里找不到 %s，抠不出全景参数" % name)
    return dict(hfov=grab("HFOV"), vfov=grab("VFOV"),
                w=int(grab("PANO_W")), h=int(grab("PANO_H")))


def main():
    if not os.path.isfile(SRC):
        print("!! 没有 %s，先跑 headless.py -- f2eye" % SRC)
        return 1
    import floor2f_geom as G
    sys.path.insert(0, os.path.join(PROJ, "art", "svg"))
    import gen_map_2f as MAP

    shot = {r["id"]: r for r in json.load(open(SRC, encoding="utf-8"))}
    codes = MAP.CODES
    reach = 180.0 - CAM_PAD
    rooms = {}
    bad = []
    for rid, meta in G.ROOMS.items():
        x0, y0, x1, y1, name, sub, zone = meta
        r = dict(name=name, sub=sub, zone=zone,
                 size=[round(x1 - x0, 3), round(y1 - y0, 3)],
                 pano="", heading=0.0, doors=[])
        # ---- 下面四样**每一间都要有，包括电梯**。
        #
        # 电梯没有全景（它是 start.tscn 里那台真 3D 轿厢），所以以前整块都塞在
        # `if s:` 里 —— 结果 doors.json 里电梯那条没有 map_px，
        # 地图上就少一块牌子，而且是**安静地少**：没有报错，只是那间屋没名字。
        #
        # `code` 是监控地图上印的编号（gen_map_2f.CODES），`name_key` 是它对应的
        # 翻译 key。**名字本身不进 json**：那等于把文案烤进数据，
        # 切语言就换不掉了（用户令：界面文字一律 Label + 双语）。
        r["code"] = codes[rid]
        r["name_key"] = "F2_N%s" % codes[rid]
        r["map_px"] = [round(MAP.px((x0 + x1) / 2.0), 1),
                       round(MAP.py((y0 + y1) / 2.0), 1)]
        # 屋子在地图图片上占多大（像素）。地图上的名字牌按这个决定放不放得下、
        # 要不要缩一档字号。
        r["map_size"] = [round((x1 - x0) * MAP.PPM, 1),
                         round((y1 - y0) * MAP.PPM, 1)]
        s = shot.get(rid)
        if s:
            r["pano"] = "res://2d/f2/%s.png" % rid
            r["heading"] = s.get("heading", 0.0)
            r["size_px"] = s.get("size", [0, 0])
            for m in s["marks"]:
                need = abs(m["yaw"]) + m["half"]
                if need > reach or 2 * m["half"] > CAM_FOV:
                    bad.append("%s -> %s 占 %.1f°" % (rid, m["other"], need))
                r["doors"].append(dict(
                    to=m["other"], wall=m["wall"], w=m["w"],
                    # 图上角度：0 = 画面正中，向右为正。转头直接用这个数。
                    yaw=m["yaw"], half=m["half"],
                    dist=round(m["dist"], 3),
                    shut=bool(m.get("shut")),
                    # 画面像素坐标，做点击热区用
                    px=round(m["x"], 1), py=round(m["y"], 1)))
        else:
            # 电梯没有全景（复用 start_room.glb 里那台真 3D 轿厢）
            for d in G.doors_resolved():
                if rid in (d[0], d[1]):
                    r["doors"].append(dict(to=d[1] if d[0] == rid else d[0],
                                           w=d[5]))
        rooms[rid] = r

    # 全景本身覆盖多少度。**必须从 render_f2_eye 现读，别在这儿写死** ——
    # 它决定了 Godot 那边"一像素多少度"，写死之后哪天渲染参数一改就全错，
    # 而且错法是"上下看能看出图外面去"，不报错、只是露黑边。
    pano = _pano_consts()
    data = dict(cam=dict(fov=CAM_FOV, pad=CAM_PAD, reach=reach),
                pano=pano,
                # 地图那张图的尺寸。玩家标记是 map 那个 Sprite2D 的子节点，
                # 而 Sprite2D 居中，所以局部坐标 = map_px - 图的一半。
                map=dict(file="res://2d/ui/monitor/map_2f.png",
                         w=MAP.W, h=MAP.H, ppm=MAP.PPM),
                rooms=rooms)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    n_door = sum(len(r["doors"]) for r in rooms.values())
    print("-> %s" % OUT)
    print("   %d 间屋 / %d 扇门 / %d 张全景"
          % (len(rooms), n_door, sum(1 for r in rooms.values() if r["pano"])))
    if bad:
        print("   !! 这几扇相机取不全：%s" % "  ".join(bad))
    else:
        print("   全部门在 ±%.0f° 内，相机转到头都能整扇取到" % reach)
    return 0


if __name__ == "__main__":
    sys.exit(main())
