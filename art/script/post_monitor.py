"""
post_monitor.py —— art/render/ui/monitor_frame.png -> 2d/ui/monitor/frame.png

3D 渲出来的是**没有字**的机身（Blender 这套没接字体）。字用项目里那套 5x7
点阵字后期盖上去 —— 跟 HUD、门灯面板、地图同一套字，才像同一台设备。

字的位置是从 build_monitor.py 的 3D 坐标直接换算的（1 像素 = 1 毫米，
画布 1400x820 居中）：
    绿色状态灯  x=-0.585 z= 0.347  ->  px (115,  63)
    红色 REC 灯 x= 0.545 z= 0.347  ->  px (1245, 63)
    铭牌        x= 0.050 z=-0.343  ->  px (750, 753)
    青色指示带  x= 0.300 z=-0.343  ->  px (1000, 753)

跑：python art/script/post_monitor.py
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "svg"))
from _post import RENDER, TEXTURE, grain          # noqa: E402
from gen_map import text                          # noqa: E402

W, H = 1400, 820
TEAL = (126, 196, 200)
DIM = (86, 104, 110)
RED = (206, 92, 92)


def main():
    src = os.path.join(RENDER, "ui", "monitor_frame.png")
    im = Image.open(src).convert("RGBA")
    assert im.size == (W, H), "画布尺寸变了，字的位置要跟着重算: %s" % (im.size,)

    # ---- 轻微颗粒，跟其余 UI 同源。只动 RGB，alpha 原样留着
    a = np.asarray(im, dtype=np.float32) / 255.0
    rgb = grain(a[..., :3], 0.012, seed=71)
    out = np.concatenate([np.clip(rgb, 0, 1), a[..., 3:]], axis=-1)
    im = Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")

    d = ImageDraw.Draw(im)
    text(d, "CAM SYSTEM", 140, 54, px=3, col=TEAL)
    text(d, "V1.03", 380, 56, px=2, col=DIM)
    text(d, "REC", 1228, 56, px=3, col=RED, anchor="right")
    text(d, "B1 NIGHT WATCH", 750, 747, px=2, col=DIM, anchor="center")
    text(d, "UPLINK", 872, 747, px=2, col=DIM, anchor="right")
    text(d, "SECURITY LODGE B1.001", 108, 712, px=1, col=DIM)
    text(d, "CH 01-11", 1296, 712, px=1, col=DIM, anchor="right")

    dst = os.path.join(TEXTURE, "ui", "monitor", "frame.png")
    im.save(dst)
    print("  %s  %dx%d  %.1f KB" % (dst, W, H, os.path.getsize(dst) / 1024.0))
    print("  屏幕开口 (103,96)-(1300,701)，正好被 display_room 盖住")


if __name__ == "__main__":
    main()
