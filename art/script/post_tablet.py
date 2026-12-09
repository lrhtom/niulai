"""
post_tablet.py —— art/render/ui/tablet_frame.png -> **2d/f2/tablet.png**

3D 渲出来的是**没有丝印**的机身（Blender 这套没接字体）。丝印用项目里那套
5x7 点阵字后期盖上去 —— 跟 HUD、门灯面板、地图、平板、手机同一套字，
才像同一批设备。

## 丝印为什么可以烤进贴图

「界面文字一律 Label + 双语」那条管的是**界面文案**（按钮、说明、房间名）。
这里印的是**机器外壳上的丝印**：型号、机器名、电源规格 —— 它是这个道具身上的
一部分，跟贴图上的螺丝、散热孔一个性质，现实里也不会因为换语言就重印一台机器。
平板（post_monitor.py）和手机（post_phone.py）都是这么做的，这台是同一批货。

## 只印在下边框上，绝不印进屏幕开口

开口 (100,50)-(1380,770) 那块会被画面整个盖掉，印进去等于白印。
四条边框里能放字的只有下边那条：

    上边框 y 12..50    —— 散热槽（y≈28..34）占满了，剩的缝不够一行 7px 的字
    左右边框 100 宽    —— 竖的，5x7 点阵字没法转 90 度，而且硬件已经排满
    下边框 y 770..808  —— 丝印全在这儿，一行三段

扬声器开孔在 y≈808（下边缘），所以字排在 y=782，两者之间还留 12px。

`check()` 会拿带字/不带字两张图相减，复核没有一个字的像素落进开口里、
也没有落到机身外的透明区。

跑：python art/script/post_tablet.py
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

W, H = 1480, 820
SCR = (100, 50, 1380, 770)          # 屏幕开口，必须跟 build_tablet 的推导一致
TEAL = (126, 196, 200)
DIM = (86, 104, 110)

ROW = 782                           # 下边框那一行字的**顶边**（text() 的 y 是顶不是基线）
DST = os.path.join(TEXTURE, "f2", "tablet.png")
SRC = os.path.join(RENDER, "ui", "tablet_frame.png")


def main():
    im = Image.open(SRC).convert("RGBA")
    assert im.size == (W, H), "画布尺寸变了，丝印位置要跟着重算: %s" % (im.size,)

    # ---- 轻微颗粒，跟其余 UI 同源。**只动 RGB，alpha 原样留着**
    a = np.asarray(im, dtype=np.float32) / 255.0
    rgb = grain(a[..., :3], 0.012, seed=47)
    out = np.concatenate([np.clip(rgb, 0, 1), a[..., 3:]], axis=-1)
    im = Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")

    d = ImageDraw.Draw(im)
    # 型号（左）/ 机器名（中）/ 电源规格（右）。
    # 机器名用青色，另外两段压暗 —— 跟手机那台同一个层次关系。
    text(d, "NL-T2 ISSUE 001", 118, ROW, px=1, col=DIM)
    text(d, "NIULAI FIELD UNIT", 740, ROW, px=1, col=TEAL, anchor="center")
    text(d, "12V 2A", 1362, ROW, px=1, col=DIM, anchor="right")

    os.makedirs(os.path.dirname(DST), exist_ok=True)
    im.save(DST)
    print("  %s  %dx%d  %.1f KB" % (DST, W, H, os.path.getsize(DST) / 1024.0))
    print("  屏幕开口 (%d,%d)-(%d,%d)，1280x720 —— 画面直接铺进去，不用缩放"
          % SCR)


def check(path=None):
    """丝印不许压到屏幕开口里 —— 压进去会被画面盖掉，等于白印。

    做法：把带字和不带字的两张图相减，看差异像素落在哪。
    阈值 24 是为了避开 grain 那层颗粒（它幅度只有 0.012 ≈ 3/255）。
    """
    im = Image.open(path or DST)
    raw = Image.open(SRC)
    a = np.asarray(im.convert("RGB"), dtype=np.int16)
    b = np.asarray(raw.convert("RGB"), dtype=np.int16)
    diff = np.abs(a - b).max(axis=-1) > 24
    x0, y0, x1, y1 = SCR
    inside = diff[y0:y1, x0:x1]
    n = int(inside.sum())
    if n:
        ys, xs = np.nonzero(inside)
        print("  !! 有 %d 个字的像素压进了屏幕开口，最左上在 (%d,%d)"
              % (n, x0 + xs.min(), y0 + ys.min()))
    else:
        print("  丝印全部落在边框上，屏幕开口干净")
    # 顺便复核字没有出血到机身外面（alpha=0 的地方不该有字）
    alpha = np.asarray(im.convert("RGBA"))[..., 3]
    off = int((diff & (alpha < 8)).sum())
    if off:
        print("  !! 有 %d 个字的像素落在机身外的透明区" % off)
    else:
        print("  丝印没有出血到机身外")
    return n + off


if __name__ == "__main__":
    main()
    check()
