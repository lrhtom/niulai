"""
make_os_gallery.py —— 浏览器里那三本册子的清单

    python art/script/make_os_gallery.py

出一样东西：**`2d/ui/os/gallery.json`**，`code/os/gallery_view.gd` 读它。

## 三本册子（用户令 2026-09-07）

    地图集  7 张   每张图上**带着这一层每间屋的位置和名字**，点了能跳到房间集
    房间集  101 张 各层房间全景 + 值班室监控 + 狼的维修室 + 办公室 / 家
    幕后集  `back_stage_about/back_stage_img/` 里有什么就是什么（用户手放的）

## 幕后集**不再自动填东西**（用户令 2026-09-07：「back_stage_img 就是全部幕后集」）

第一版从 `promo/` 拷了 37 张进 `2d/ui/os/back_stage_img/` —— 那是我自作主张，
而且**目录都找错了**。用户自己建的是 `back_stage_about/back_stage_img/`
（2026-09-07 指名了路径），里面是他拍的桌面照 + Blender 截图。

那个目录**归用户**：丢几张进去就是几张，脚本只负责列一遍。
`gallery_view.gd` 还会在运行时直接扫它（扫得到就用扫的），
所以**丢完图不重跑这个脚本也能看见**。

## 地图上那些可点的格子从哪来

**一个数都不是手敲的**，全部来自游戏自己在用的那几份数据：

| 层 | 数据 | 矩形怎么算 |
|---|---|---|
| B1 值班室 | `2d/manifest.json` 的 `map.boxes` | 直接给像素，但那份是 460x560 的坐标系，要乘 2 |
| 2F | `2d/f2/doors.json` | `map_px` 是屋心，`size` 是米，`rect = 心 ± 尺寸*ppm/2` |
| 3F | `2d/f3/floor3.json` | `rect` 直接就是像素 |
| 4F/5F/6F | `2d/f<n>/rooms.json` | `rect` 是米，`px = origin + 米*ppm` |
| 梦境 B1 | `2d/dream/rooms.json` | `map` 是屋心像素，套一个固定大小的方框 |

**这就是为什么不手敲**：改了楼层几何、重渲一次地图，这些数跟着变；
抄一份出来的话对不上，而对不上的表现是"点在屋里跳到隔壁去"，很难查。

生成完会**逐条验一遍矩形有没有掉出图外**，掉了当场报出来 ——
坐标系换算错了（比如忘了乘 2）一眼就看得见。

## 房名

有 i18n key 的存 key（`k` 字段），界面上现 `tr()`；
没有的（值班室那 11 个监控房间的名字是烤在图里的，没有 key）存一个
从 id 推出来的大写名（`n` 字段）。**别把中文直接写进 json** ——
切成英文那些名字还是中文（memory/ui-text-label-i18n）。
"""

import io
import json
import os
import re

PROJ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(PROJ, "2d", "ui", "os")
BACK_REL = "back_stage_about/back_stage_img"

## 梦境那张图上每个机位套多大的框（像素）。那张图是示意图、只有点没有房间轮廓，
## 所以框是我定的。
##
## **扁的不是方的**：那张图是 920x1120 的竖构图，在窗口里只能缩到 0.45 倍，
## 一个 132 见方的框在屏幕上只有 59 px —— 三个汉字就放不下。
## 横着拉宽到 176 之后同样的缩放下有 79 px，「报告厅」一行排得下；
## 高度收到 96 是为了别跟上下那一排（相隔 142 px）撞上。
DREAM_BOX_W = 176.0
DREAM_BOX_H = 96.0


def _nat(name):
    """自然排序的键：`2` 排在 `10` 前面。

    幕后集 / 手放地图的文件名是 1、2 … 这种编号，直接 `sorted()` 是按字符串比，
    "10" < "2"，第 10 张会插到第 1、2 张中间（2026-09-12 加到两位数时发现的）。
    `gallery_view.gd` 运行时扫目录那边用的是 `naturalnocasecmp_to`，两边要一致。
    """
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", name)]


def _p(rel):
    return os.path.join(PROJ, rel.replace("/", os.sep))


def _load(rel):
    return json.load(io.open(_p(rel), encoding="utf-8"))


def _label(stem, prefix=""):
    """`cam01_stage` + `B1` -> `B1 / CAM01 STAGE`。

    下划线换空格是**必须的**：界面英文字体 term5x7 一共 69 个字形、没有 `_`，
    直接印会出一个豆腐块（`art/script/check_i18n_glyphs.py` 查的就是这类）。
    """
    name = stem.replace("_", " ").replace("-", " ").upper()
    return "%s / %s" % (prefix, name) if prefix else name


def _room(rid, prefix, img_rel, key="", rect=None):
    r = {"id": rid, "f": "res://" + img_rel if img_rel else "",
         "n": _label(rid, prefix)}
    if key:
        r["k"] = key
    if rect:
        r["rect"] = [round(v, 1) for v in rect]
    return r


# ============================================================================
#  一层一层地读
# ============================================================================
def f_b1():
    """值班室监控。矩形在 manifest 里，但那份是半尺寸坐标系。"""
    m = _load("2d/manifest.json")["map"]
    img_w, img_h = 920, 1120                       # map.png 的真实像素
    k = img_w / float(m["size"][0])                # = 2.0
    rooms = []
    for b in m["boxes"]:
        rid = b["id"]
        rooms.append(_room(rid, "B1 CAM", "2d/cam/%s.png" % rid, rect=(
                b["x"] * k, b["y"] * k, (b["x"] + b["w"]) * k,
                (b["y"] + b["h"]) * k)))
    # 四个风管机位**在地图上没有格子**（值班室那张图只画了房间）。
    # 它们的按钮位置在 `cam_map.VENT_BTN` 里，跟这张平面图是两套坐标 ——
    # memory/vent-cam-positions 明说了那两套**故意不一致，别去对齐**。
    # 所以只把图收进房间集，不给地图格子。
    for rid in ["cam12_vent_nw", "cam13_vent_ne", "cam14_vent_sw",
                "cam15_vent_se"]:
        if os.path.isfile(_p("2d/cam/%s.png" % rid)):
            rooms.append(_room(rid, "B1 VENT", "2d/cam/%s.png" % rid))
    return {"map": "2d/ui/monitor/map.png", "prefix": "B1", "w": img_w,
            "h": img_h, "rooms": rooms}


def f_2f():
    d = _load("2d/f2/doors.json")
    ppm = float(d["map"]["ppm"])
    rooms = []
    for rid, r in d["rooms"].items():
        pano = str(r.get("pano", ""))
        img = pano.replace("res://", "") if pano else ""
        rect = None
        if r.get("map_px") and r.get("size"):
            cx, cy = r["map_px"]
            hw = float(r["size"][0]) * ppm * 0.5
            hh = float(r["size"][1]) * ppm * 0.5
            rect = (cx - hw, cy - hh, cx + hw, cy + hh)
        rooms.append(_room(rid, "2F", img, str(r.get("name_key", "")), rect))
    return {"map": "2d/ui/monitor/map_2f.png", "prefix": "2F",
            "w": int(d["map"]["w"]), "h": int(d["map"]["h"]), "rooms": rooms}


## ## 3F 那层里**有自己一张图**的房间
##
## 3F 是俯视摸黑的平面图，32 间屋绝大多数没有"一间一张"的画面 ——
## 但**狼的维修室有**（用户令 2026-09-07：「狼的维修室可以跳转」）。
## 它自己是一屏（`floor_scene/f3/wolf_fix.tscn`），底图就是这张。
##
## 表里没有的房间照样在地图上印名字，只是点不动。
## 以后 3F 哪间屋做出了自己的画面，往这儿加一行就能点。
F3_IMG = {
    "wfix": "2d/f3/wolf_fix.png",
}


def f_3f():
    """3F 大部分房间**没有一间一张的房间图** —— 那层是俯视摸黑的平面图。

    没图的进不了房间集（`f` 是空的），地图上的格子也就点不动，
    但名字照印 —— 用户要的是"地图需要房间说明"，说明本身是有的。
    有图的（见 `F3_IMG`）跟别的层一样，点了就跳。
    """
    d = _load("2d/f3/floor3.json")
    rooms = []
    for r in d["rooms"]:
        x, y, w, h = r["rect"]
        img = F3_IMG.get(r["id"], "")
        if img and not os.path.isfile(_p(img)):
            print("  3F  %s 的图不在 (%s)，当没图处理" % (r["id"], img))
            img = ""
        rooms.append(_room(r["id"], "3F", img, str(r.get("name_key", "")),
                           (x, y, x + w, y + h)))
    return {"map": "2d/ui/monitor/map_3f.png", "prefix": "3F", "w": 1910,
            "h": 1200, "rooms": rooms}


def f_upper(n):
    """4F / 5F / 6F：矩形是米，按 `origin + 米 * ppm` 换成像素。"""
    d = _load("2d/f%d/rooms.json" % n)
    m = d["map"]
    ppm = float(m["ppm"])
    ox, oy = m["origin"]
    rooms = []
    for rid, r in d["rooms"].items():
        x0, y0, x1, y1 = r["rect"]
        img = "2d/f%d/room/%s.png" % (n, rid)
        rooms.append(_room(rid, "%dF" % n, img if os.path.isfile(_p(img)) else "",
                           "F%d_R_%s" % (n, rid.upper()),
                           (ox + x0 * ppm, oy + y0 * ppm,
                            ox + x1 * ppm, oy + y1 * ppm)))
    return {"map": "2d/ui/monitor/map_%df.png" % n, "prefix": "%dF" % n,
            "w": int(m["w"]), "h": int(m["h"]), "rooms": rooms}


def f_dream():
    d = _load("2d/dream/rooms.json")
    m = d["map"]
    rooms = []
    for rid, r in d["rooms"].items():
        img = "2d/dream/room/%s.png" % rid
        c = r.get("map")
        rect = None
        if c:
            rect = (c[0] - DREAM_BOX_W / 2, c[1] - DREAM_BOX_H / 2,
                    c[0] + DREAM_BOX_W / 2, c[1] + DREAM_BOX_H / 2)
        rooms.append(_room(rid, "DREAM", img if os.path.isfile(_p(img)) else "",
                           str(r.get("name_key", "")), rect))
    return {"map": "2d/dream/map_b1.png", "prefix": "DREAM",
            "w": int(m["w"]), "h": int(m["h"]), "rooms": rooms}


## 顺序 = 地图集和房间集里的翻页顺序，从地下往上。
FLOORS = [f_dream, f_b1, f_2f, f_3f,
          lambda: f_upper(4), lambda: f_upper(5), lambda: f_upper(6)]

## 不属于任何一层、但也是"房间"的两张。接在房间集最后。
EXTRA = [("2d/office/room.png", "B1 OFFICE / DUTY ROOM"),
         ("2d/home/room.png", "HOME / DORM")]

## ## 用户自己往地图集里加的图
##
## 跟 `back_stage_img/` 并排的那个目录（用户 2026-09-07 建的，现在是空的）。
## 里面放什么就**接在七张楼层图后面**，没有可点的格子 ——
## 那些格子要靠楼层数据算，外来的图没有。
##
## 空着也没关系：那七张楼层图照常在。
MAP_EXTRA_REL = "back_stage_about/all_map"


# ============================================================================
#  幕后集
# ============================================================================
def back():
    """`back_stage_img/` 里有什么就是什么。**不往里放东西。**"""
    d = _p(BACK_REL)
    if not os.path.isdir(d):
        os.makedirs(d, exist_ok=True)
    out = []
    for f in sorted(os.listdir(d), key=_nat):
        if os.path.splitext(f)[1].lower() not in (".png", ".jpg", ".jpeg",
                                                  ".webp"):
            continue
        out.append({"f": "res://%s/%s" % (BACK_REL, f),
                    "n": _label(os.path.splitext(f)[0])})
    return out


# ============================================================================
def main():
    maps, rooms, warn = [], [], []
    for fn in FLOORS:
        fl = fn()
        spots = []
        for r in fl["rooms"]:
            if r["f"]:
                rooms.append({"f": r["f"], "n": r["n"]})
            if not r.get("rect"):
                continue
            x0, y0, x1, y1 = r["rect"]
            # **验一遍**：矩形掉出图外 = 坐标系换算错了（忘了乘 2 之类）。
            if x0 < -2 or y0 < -2 or x1 > fl["w"] + 2 or y1 > fl["h"] + 2:
                warn.append("%s %s 的格子 (%.0f %.0f %.0f %.0f) 掉出 %dx%d 了"
                            % (fl["prefix"], r["id"], x0, y0, x1, y1,
                               fl["w"], fl["h"]))
            s = {"x": x0, "y": y0, "w": round(x1 - x0, 1),
                 "h": round(y1 - y0, 1), "n": r["n"], "r": r["f"]}
            if r.get("k"):
                s["k"] = r["k"]
            spots.append(s)
        maps.append({"f": "res://" + fl["map"],
                     "n": _label(os.path.basename(fl["map"])[:-4], fl["prefix"]),
                     "w": fl["w"], "h": fl["h"], "spots": spots})
        print("  %-6s 地图 1 张   房间 %2d 间   可点的格子 %2d 个"
              % (fl["prefix"], sum(1 for r in fl["rooms"] if r["f"]),
                 sum(1 for s in spots if s["r"])))

    for rel, name in EXTRA:
        if os.path.isfile(_p(rel)):
            rooms.append({"f": "res://" + rel, "n": name})

    d = _p(MAP_EXTRA_REL)
    n_extra = 0
    if os.path.isdir(d):
        for f in sorted(os.listdir(d), key=_nat):
            if os.path.splitext(f)[1].lower() not in (".png", ".jpg", ".jpeg",
                                                      ".webp"):
                continue
            maps.append({"f": "res://%s/%s" % (MAP_EXTRA_REL, f),
                         "n": _label(os.path.splitext(f)[0]),
                         "w": 0, "h": 0, "spots": []})
            n_extra += 1
    print("  %-6s 地图 %d 张（%s 里手放的）" % ("EXTRA", n_extra, MAP_EXTRA_REL))

    data = {"maps": maps, "rooms": rooms, "back": back()}
    os.makedirs(OUT_DIR, exist_ok=True)
    p = os.path.join(OUT_DIR, "gallery.json")
    json.dump(data, io.open(p, "w", encoding="utf-8"), ensure_ascii=False,
              indent=1)
    print("地图 %d / 房间 %d / 幕后 %d  ->  %s"
          % (len(maps), len(rooms), len(data["back"]), p))
    if warn:
        print("\n⚠ %d 个格子掉出图外，坐标系可能换算错了：" % len(warn))
        for w in warn[:12]:
            print("   " + w)
    else:
        print("全部格子都在图里。")


if __name__ == "__main__":
    main()
