"""
gen_bars.py —— 只重出 POWER LEFT / USAGE 两块面板的底板

条子本身由 Godot 内置 ProgressBar 实时绘制（background + fill 两个
StyleBoxFlat），这里只出「外框 + 字 + 凹槽」两张图：
    2d/ui/hud/power_frame.png   420x96   凹槽 (14,44,392,38)
    2d/ui/hud/usage_frame.png   240x84   凹槽 (14,38,212,34)

为什么不直接跑 2d/_gen_horror_assets.py：
    那个脚本的 main() 末尾会重写 2d/manifest.json，会把 post_cam.py 回写进去的
    角色槽位冲掉。所以这里只 import 它、调 build_ui() 拿 SVG，自己渲这两张。

跑：python art/svg/gen_bars.py
"""

import io
import os
import sys

PROJ = r"D:/godot/project/exp"
sys.path.insert(0, os.path.join(PROJ, "2d"))

import _gen_horror_assets as G          # noqa: E402
import resvg_py                          # noqa: E402
from PIL import Image                    # noqa: E402

KEYS = ("ui/power_frame", "ui/usage_frame")


def main():
    G.build_ui()                         # 只填 G.A，不写盘
    for key in KEYS:
        w, h, svg = G.A[key]
        rel = G.remap(key)               # ui/power_frame -> ui/hud/power_frame
        d = os.path.join(PROJ, "2d", os.path.dirname(rel))
        os.makedirs(d, exist_ok=True)
        base = os.path.join(d, os.path.basename(rel))
        with open(base + ".svg", "w", encoding="utf-8") as f:
            f.write(svg)
        raw = resvg_py.svg_to_bytes(svg_string=svg, width=w, height=h)
        if isinstance(raw, list):
            raw = bytes(raw)
        img = Image.open(io.BytesIO(raw)).convert("RGBA")
        if img.size != (w, h):
            img = img.resize((w, h), Image.LANCZOS)
        img.save(base + ".png")
        print("  %-28s %dx%d  %.1f KB"
              % (rel + ".png", w, h, os.path.getsize(base + ".png") / 1024.0))


if __name__ == "__main__":
    main()
