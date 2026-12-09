# -*- coding: utf-8 -*-
"""post_wolf_mon_frame.py —— 3F 狼维修台那台监控的机身（**一个字都不烤**）

    art/render/ui/monitor_frame.png  ->  2d/f3/mon_frame.png

跑：python art/script/post_wolf_mon_frame.py

## 为什么另出一张，而不是直接用 2d/ui/monitor/frame.png

值班室那台的机身上后期烤了六行丝印（post_monitor.py）：

    CAM SYSTEM / V1.03 / REC / B1 NIGHT WATCH / UPLINK
    SECURITY LODGE B1.001 / CH 01-11

拿到 3F 来有两个问题：

1. **`B1` 在 3F 是错的** —— 这台在三楼制作部的狼维修台上，不在 B1 值班室。
2. **烤字违反死命令**（memory/ui-text-label-i18n）：界面文字一律 Label + 双语。
   烤进贴图的字改不了也翻不了，切成中文那一版还是这几行英文。

好在**字不是 3D 渲进去的** —— `build_monitor.py` 出的
`art/render/ui/monitor_frame.png` 本来就是干净机身，字是 post 阶段画上去的。
所以这儿只需要**把那一步跳过**：同一张渲染、同一道颗粒、同一个 seed，
出一张纯机身，字改由 wolf_fix.tscn 里的 Label 来写（走 tr()，中英各一套）。

**不动 2d/ui/monitor/frame.png** —— 值班室那台照旧，那是它自己的事。

## 颗粒的 seed 必须跟 post_monitor 一样

两台是同一家公司的同一款机器，摆在一起时颗粒图案对不上会很怪。
seed=71 是从 post_monitor.py 抄的，改一处要改两处。
"""

import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from _post import RENDER, TEXTURE, grain          # noqa: E402

W, H = 1400, 820
GRAIN = 0.012
SEED = 71                                          # 跟 post_monitor.py 同一个


def main():
    src = os.path.join(RENDER, "ui", "monitor_frame.png")
    if not os.path.isfile(src):
        raise SystemExit(
            "没有 %s —— 先跑 `headless.py -- monitor` 出干净机身" % src)
    im = Image.open(src).convert("RGBA")
    if im.size != (W, H):
        raise SystemExit("机身是 %s，跟约定的 %dx%d 对不上 —— "
                         "屏幕开口的换算会全错" % (im.size, W, H))

    # 轻微颗粒，跟其余 UI 同源。**只动 RGB，alpha 原样留着** ——
    # 机身是透明底的，把 alpha 一起加噪会在边缘出一圈毛。
    a = np.asarray(im, dtype=np.float32) / 255.0
    rgb = grain(a[..., :3], GRAIN, seed=SEED)
    out = np.concatenate([np.clip(rgb, 0, 1), a[..., 3:]], axis=-1)
    im = Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")

    dst = os.path.join(TEXTURE, "f3", "mon_frame.png")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    im.save(dst)
    print("  %s  %dx%d  %.1f KB（无丝印）"
          % (os.path.relpath(dst, TEXTURE), W, H,
             os.path.getsize(dst) / 1024.0))
    print("  屏幕开口 (103,96)-(1300,701)，跟值班室那台一模一样")
    print("  铭牌那几行字改由 wolf_fix.tscn 的 Label 写（走 tr()）")


if __name__ == "__main__":
    main()
