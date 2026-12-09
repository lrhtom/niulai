# -*- coding: utf-8 -*-
"""
post_b2_turn.py —— B2 那只牛来轻轻转一下（用户令 2026-09-12「全加」）

    python art/script/post_b2_turn.py

先要有：
    art/render/b2/room.png          底板
    art/render/b2/turn/f000..       逐帧（`headless.py -- b2 turn`）
    art/render/b2/_turn.json        帧数 / 时长 / 那只牛来的像素矩形

写进：
    2d/b2/anim/turn_00..11.png      RGBA 补丁（alpha = 跟底板差多少）
    2d/b2/anim/seq.json             清单，`code/room_anim.gd` 的 `load_seq` 读它

跑完补一次导入。

## 这一段是什么

用户那条原话是「中间那只牛来偶尔抬一下头」。**抬不了头** ——
`niulai-adult-v1.glb` 是图生 3D 的模型，没有骨架（memory/character-models-niulai），
动不了单独一个部位。所以改成**整个身子极轻微地转一点再转回来**，
4 度、2.6 秒、隔二三十秒来一次。

这一屏是 `agent_void`（它开口说话那一段）的入口，"它刚才是不是动了"
这个念头正是这儿该有的。[假设] 这是我拿的主意 —— 删掉 `2d/b2/anim/seq.json`
这一段就没了，别的全不受影响。

## 为什么是"整块换掉"不是"减掉影子"

转身的时候它**既遮住一点背后的墙、自己受光的那一面也变了**，
既有变暗也有变亮。一张只能减的贡献图表达不了后者。
所以走 gate 那条车、牢房那个警卫同一条路（`_anim_post.cut_sequence`）。
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import _anim_post as AP              # noqa: E402

PROJ = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(PROJ, "art", "render", "b2")
DST = os.path.join(PROJ, "2d", "b2", "anim")

## 隔多久来一次（秒，Godot 那边在这个区间里随机）
GAP = [22.0, 55.0]


def main():
    base_p = os.path.join(SRC, "room.png")
    meta_p = os.path.join(SRC, "_turn.json")
    for p in (base_p, meta_p):
        if not os.path.isfile(p):
            print("!! 缺 %s" % p)
            return 1
    meta = json.load(open(meta_p, encoding="utf-8"))
    base = AP.load(base_p)
    h, w = base.shape[:2]
    if list(meta.get("size", [w, h])) != [w, h]:
        print("!! 底板 %dx%d 跟 meta 的 %s 对不上" % (w, h, meta["size"]))
        return 1
    n = int(meta["frames"])
    files = [os.path.join(SRC, "turn", "f%03d.png" % i) for i in range(n)]
    miss = [p for p in files if not os.path.isfile(p)]
    if miss:
        print("!! 逐帧缺 %d 张，第一张是 %s" % (len(miss), miss[0]))
        return 1

    print("[b2turn]")
    part = AP.cut_sequence(base, files, DST, "turn_%02d.png", label="转身")
    if part is None:
        return 1
    part["dur"] = float(meta.get("dur", 2.6))
    part["gap"] = GAP
    # **不 pingpong**：转出去再转回来这件事已经**渲在帧里**了
    # （build_b2.build_turn 那个 0->1->0 的余弦）。这儿再来一次就是转两趟。
    part["pingpong"] = False
    out = {"size": [w, h], "rooms": {"room": [part]}}
    os.makedirs(DST, exist_ok=True)
    with open(os.path.join(DST, "seq.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[b2turn] -> %s" % os.path.join(DST, "seq.json"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
