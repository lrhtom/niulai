"""
post_cam.py —— art/render/cam/*  →  texture/cam/*  (1280x720)

顺带把 Blender 算出来的角色槽位回写进 texture/manifest.json，
这样"玩具熊站在哪、该画多大"跟 3D 场景永远是一致的，不用手填坐标。

用项目 Python 跑：
    python art/script/post_cam.py
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import RENDER, TEXTURE, cctv, load, save

ROOMS = ["cam01_stage", "cam02_dining", "cam03_party", "cam04_backstage",
         "cam05_kitchen", "cam06_west_hall", "cam07_west_corner",
         "cam08_east_hall", "cam09_east_corner", "cam10_storage",
         "cam11_arcade",
         # 通风管道里的 4 个机位（art/script/build_vent.py）——
         # 跟房间那 11 张走同一条 cctv() 处理链，不然一眼看得出是两套素材
         "cam12_vent_nw", "cam13_vent_ne", "cam14_vent_sw", "cam15_vent_se"]

# 每间屋子的处理参数微调：越靠里的房间镜头越旧、噪点越重
TUNE = {
    "cam01_stage":      dict(gr=0.026, bar=0.10, gain=1.04),
    "cam02_dining":     dict(gr=0.026, bar=0.12),
    "cam03_party":      dict(gr=0.030, bar=0.11),
    "cam04_backstage":  dict(gr=0.042, bar=0.09, gain=1.12, vig=0.52),
    "cam05_kitchen":    dict(gr=0.028, bar=0.10, sat=0.78),
    "cam06_west_hall":  dict(gr=0.030, bar=0.13),
    "cam07_west_corner": dict(gr=0.030, bar=0.12),
    "cam08_east_hall":  dict(gr=0.032, bar=0.13),
    "cam09_east_corner": dict(gr=0.032, bar=0.12),
    "cam10_storage":    dict(gr=0.048, bar=0.09, gain=1.18, vig=0.54),
    "cam11_arcade":     dict(gr=0.030, bar=0.11, sat=0.94),
    # 管子里那 4 张：**桶形畸变要更大**（bar），因为管口本来就是个方框，
    # 畸变小了会显得像张贴图而不是镜头拍的；饱和度压低 —— 镀锌板只有冷灰。
    "cam12_vent_nw":    dict(gr=0.038, bar=0.16, sat=0.70, vig=0.52),
    "cam13_vent_ne":    dict(gr=0.040, bar=0.16, sat=0.70, vig=0.52),
    "cam14_vent_sw":    dict(gr=0.038, bar=0.15, sat=0.72, vig=0.50),
    "cam15_vent_se":    dict(gr=0.036, bar=0.15, sat=0.76, vig=0.50),
}


def main():
    done, missing = [], []
    for i, name in enumerate(ROOMS):
        src = os.path.join(RENDER, "cam", name + ".png")
        if not os.path.exists(src):
            missing.append(name)
            continue
        img = load("cam/" + name)
        out = cctv(img, seed=17 + i * 7, **TUNE.get(name, {}))
        p = save(out, "cam/" + name, rgb_only=True)
        done.append((name, os.path.getsize(p)))

    for name, n in done:
        print("  %-20s %8.1f KB" % (name, n / 1024.0))
    if missing:
        print("  !! 还没渲染:", missing)

    write_slots()


def write_slots():
    """把 Blender 算的槽位写回 manifest.json。"""
    sp = os.path.join(RENDER, "cam", "_slots.json")
    mp = os.path.join(TEXTURE, "manifest.json")
    if not (os.path.exists(sp) and os.path.exists(mp)):
        print("  (槽位或 manifest 缺失，跳过回写)")
        return
    slots = {r["id"]: r["slots"] for r in json.load(open(sp, encoding="utf-8"))}
    man = json.load(open(mp, encoding="utf-8"))
    n = 0
    for cam in man.get("cameras", []):
        s = slots.get(cam["id"])
        if s:
            cam["slots"] = s
            n += 1
    man["note"] = ("3D 场景由 art/script/build_cam.py + build_office.py 生成并"
                   "用 Blender 渲染；UI/噪点仍由 texture/_gen_horror_assets.py "
                   "程序化生成。风格见 memory/art-style-night-campus.md。")
    with open(mp, "w", encoding="utf-8") as f:
        json.dump(man, f, ensure_ascii=False, indent=1)
    print("  manifest.json 槽位已回写 %d 间" % n)


if __name__ == "__main__":
    main()
