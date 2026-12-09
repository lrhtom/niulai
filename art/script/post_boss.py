# -*- coding: utf-8 -*-
"""
post_boss.py —— 把 boss 战渲出来的图搬进项目

    python art/script/post_boss.py

    art/render/boss/office.png           -> 2d/boss/office.png           2560x1600 值班室底图，1:1（同 B2）
    art/render/boss/rooms/p<k>_<vv>.png  -> 2d/boss/rooms/p<k>_<vv>.png  1280x720  120 间屋（6 个人格 x 20 间）

搬完记得 Godot `--headless --import` 一次（memory/godot-verify-loop）。
"""

import os
import shutil

PROJ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(PROJ, "art", "render", "boss")
DST = os.path.join(PROJ, "2d", "boss")


def main():
    os.makedirs(DST, exist_ok=True)
    os.makedirs(os.path.join(DST, "rooms"), exist_ok=True)
    names = ["office.png"] + ["rooms/p%d_%02d.png" % (k, v) for k in range(1, 7) for v in range(1, 21)]
    n = 0
    for nm in names:
        s = os.path.join(SRC, nm)
        if not os.path.exists(s):
            print("[post_boss] 没有 %s，跳过" % nm)
            continue
        d = os.path.join(DST, nm)
        shutil.copyfile(s, d)
        n += 1
        print("[post_boss] %s  %.1f MB" % (os.path.relpath(d, PROJ), os.path.getsize(d) / 1048576.0))
    print("[post_boss] 搬了 %d 张" % n)


if __name__ == "__main__":
    main()
