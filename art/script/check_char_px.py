# -*- coding: utf-8 -*-
"""体检：`code/<who>.gd` 里硬抄的 `px` 跟 `_place.json` 的裁切中心对不对得上。

    python art/script/check_char_px.py

## 为什么要有这个

角色贴图在房间里的落点是 `art/render/char/<who>/_place.json` 算出来的，
但游戏读的是**手抄进 GDScript 的那一份**（`code/<who>.gd` 的 `px`）。
重渲一张图、角色站位变了，`_place.json` 会自动更新，**GDScript 那份不会** ——
于是贴图画在旧位置上，可能整只跑到画幅外面。

**这件事不会报任何错**：Godot 照样加载，游戏照样跑，只是那只玩偶站错了地方。
2026-09-08 修狼的 cam10 时就中过一次：中途换过两轮坐标，最后一轮忘了同步，
`wolf.gd` 停在中间那次的 (546,499)，而真值是 (1181.5,551)，差了整整半个画幅。

所以重渲之后**一定要跑一遍这个**。它是纯读取，不改任何文件。

## 判据

`_place.json` 每条有 `cx`/`cy`（裁切中心）。GDScript 那边形如

    <房间号>: {
        ...
        "px": Vector2(<x>, <y>),
        "texture": preload("res://2d/char/<who>/<room>.png"),

拿 texture 那一行认房间、拿紧挨着的 px 认坐标，逐条比。
差 0.5 像素以内算过（两边都是一位小数）。
"""

import io
import json
import os
import re
import sys

ROOT = "D:/godot/project/exp"

## 哪个脚本管哪只角色。**一个脚本可以管两套图**：`toy1.gd` 里同时有普通牛来
## 和成年牛来（它俩是同一只角色的两个形态，见 memory/niulai-adult-upgrade）。
SCRIPTS = {
    "code/toy1.gd": ["niulai", "niulai_adult"],
    "code/wolf.gd": ["wolf"],
    "code/cats.gd": ["cats"],
    "code/mama_caw.gd": ["cow"],
    "code/cow_father.gd": ["cow_father"],
}

TOL = 0.5

## 抓 `"px": Vector2(x, y),` + 紧跟着的 `"texture": preload(".../<who>/<room>.png")`。
## 中间允许有别的键（有的角色在 px 和 texture 之间还写了 next_path/scale），
## 所以用 `[^}]*?` 非贪婪跨过去，但不许跨出这一条记录（不吃 `}`）。
PAT = re.compile(
    r'"px"\s*:\s*Vector2\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)\s*,'
    r'[^}]*?"texture"\s*:\s*preload\("res://2d/char/([A-Za-z0-9_]+)/([A-Za-z0-9_]+)\.png"\)')


def load_place(who):
    p = os.path.join(ROOT, "art/render/char", who, "_place.json")
    if not os.path.exists(p):
        return None
    return {r["id"]: (r["cx"], r["cy"])
            for r in json.load(io.open(p, encoding="utf-8"))}


def main():
    bad = seen = 0
    missing = []
    for rel, whos in sorted(SCRIPTS.items()):
        gd = os.path.join(ROOT, rel)
        if not os.path.exists(gd):
            print("  %s 不在，跳过" % rel)
            continue
        text = io.open(gd, encoding="utf-8").read()
        place = {w: load_place(w) for w in whos}
        for w in whos:
            if place[w] is None:
                missing.append("%s（没有 _place.json，可能还没渲过）" % w)
        print("==== %s" % rel)
        for px, py, who, room in PAT.findall(text):
            if place.get(who) is None:
                continue
            want = place[who].get(room)
            if want is None:
                print("  ?? %-14s %-22s _place.json 里没有这间" % (who, room))
                continue
            seen += 1
            dx, dy = abs(float(px) - want[0]), abs(float(py) - want[1])
            if dx <= TOL and dy <= TOL:
                continue
            bad += 1
            print("  !! %-14s %-22s 脚本里 (%s, %s)  真值 (%.1f, %.1f)  差 (%.1f, %.1f)"
                  % (who, room, px, py, want[0], want[1], dx, dy))
    for m in missing:
        print("  -- %s" % m)
    print("\n=== %d 条对过 / %d 条对不上 ===" % (seen, bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
