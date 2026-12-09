"""
post_phone.py —— art/render/ui/phone_frame.png -> **2d/<楼层>/phone.png**（用户令）

    python art/script/post_phone.py          # 2F（默认）
    python art/script/post_phone.py f5       # 5F

3D 渲出来的是**没有丝印**的机身（Blender 这套没接字体）。丝印用项目里那套
5x7 点阵字后期盖上去 —— 跟 HUD、门灯面板、地图、平板同一套字，才像同一批设备。

## 丝印为什么可以烤进贴图

「界面文字一律 Label + 双语」那条管的是**界面文案**（按钮、说明、房间名）。
这里印的是**机器外壳上的丝印**：型号、频道范围、REC —— 它是这个道具身上的
一部分，跟贴图上的螺丝、散热孔一个性质，现实里也不会因为换语言就重印一台机器。
平板（post_monitor.py）就是这么做的，这台跟它是同一批货，保持一致。

## 只印在边框上，绝不印进屏幕开口

开口那块会被画面整个盖掉，印进去等于白印。竖版的开口是 (50,80)-(770,1360)，
上下剩的地方是：

    额头 y 15..80    —— 摄像头 / 听筒 / 状态灯已经占满了，**不放字**
    下巴 y 1360..1465 —— 丝印全在这儿，分上下两行绕开中间那排硬件

下巴那排硬件（渲染时定的）在 y≈1408：红灯 x≈270、牛头 x≈410、青条 x≈550。
所以字排在 y=1368（硬件上方）和 y=1430（硬件下方）两行。

`check()` 会拿带字/不带字两张图相减，复核没有一个字的像素落进开口里。

## 为什么一层一张图（2026-09-05 用户令：「手机机身上丝印改5楼」）

丝印上印着**楼层**和**频道范围**，这两样一层一个值。而 3D 机身
（`art/render/ui/phone_frame.png`）是同一台机器 —— 所以底图只渲一次，
丝印在这儿按楼层盖，出成 `2d/f2/phone.png` / `2d/f5/phone.png`。

**不能就地改那张 f2 的**：floor2 / floor3 / floor5 三个场景当时都直接引用了
`res://2d/f2/phone.png`，改一个字三层一起变 —— 2 楼的手机会写着 5F。

代价是每层多一张 1.6 MB 的图。可以接受：一层光全景就有 21 张 x 2.8 MB。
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

W, H = 820, 1480
SCR = (50, 80, 770, 1360)           # 屏幕开口，必须跟 build_phone 的推导一致
TEAL = (126, 196, 200)
DIM = (86, 104, 110)
RED = (206, 92, 92)

ROW_HI, ROW_LO = 1368, 1430         # 下巴上下两行字的基线

## 每层楼印什么。`ch` = 这一层有几个点位（跟对应的 floorNf_geom 的 ROOMS 对齐）。
## 机型号 `NL-P2 ISSUE 001` **各层一样** —— 那是同一台配发机，不是一层一台。
FLOORS = {
    "f2": dict(tag="2F", ch=12),
    "f5": dict(tag="5F", ch=21),
    "f6": dict(tag="6F", ch=13),
}


def main(floor="f2"):
    if floor not in FLOORS:
        raise SystemExit("post_phone: 不认识楼层 %r（有 %s）"
                         % (floor, "/".join(FLOORS)))
    cfg = FLOORS[floor]
    src = os.path.join(RENDER, "ui", "phone_frame.png")
    im = Image.open(src).convert("RGBA")
    assert im.size == (W, H), "画布尺寸变了，丝印位置要跟着重算: %s" % (im.size,)

    # ---- 轻微颗粒，跟其余 UI 同源。**只动 RGB，alpha 原样留着**
    a = np.asarray(im, dtype=np.float32) / 255.0
    rgb = grain(a[..., :3], 0.012, seed=93)
    out = np.concatenate([np.clip(rgb, 0, 1), a[..., 3:]], axis=-1)
    im = Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")

    d = ImageDraw.Draw(im)
    # 上行：型号（左）+ 频道范围（右）。点位数见对应的 floorNf_geom
    text(d, "NL-P2 ISSUE 001", 58, ROW_HI, px=1, col=DIM)
    text(d, "CH 01-%02d" % cfg["ch"], 762, ROW_HI, px=1, col=DIM,
         anchor="right")
    # 下行：给下巴那排硬件各标一下是什么，中间是机器名，右边是楼层
    text(d, "REC", 270, ROW_LO, px=1, col=RED, anchor="center")
    text(d, "NIULAI PHONE", 410, ROW_LO, px=1, col=TEAL, anchor="center")
    text(d, cfg["tag"], 550, ROW_LO, px=1, col=DIM, anchor="center")

    dst = os.path.join(TEXTURE, floor, "phone.png")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    im.save(dst)
    print("  %s  %dx%d  %.1f KB" % (dst, W, H, os.path.getsize(dst) / 1024.0))
    print("  屏幕开口 (%d,%d)-(%d,%d)，720x1280 —— 画面直接铺进去，不用缩放"
          % SCR)


def check(path=None, floor="f2"):
    """丝印不许压到屏幕开口里 —— 压进去会被画面盖掉，等于白印。

    做法：把带字和不带字的两张图相减，看差异像素落在哪。
    阈值 24 是为了避开 grain 那层颗粒（它幅度只有 0.012 ≈ 3/255）。
    """
    im = Image.open(path or os.path.join(TEXTURE, floor, "phone.png"))
    raw = Image.open(os.path.join(RENDER, "ui", "phone_frame.png"))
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
    return n + off


if __name__ == "__main__":
    _floor = sys.argv[1] if len(sys.argv) > 1 else "f2"
    main(_floor)
    check(floor=_floor)
