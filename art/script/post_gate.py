# -*- coding: utf-8 -*-
"""
post_gate.py —— 把门口那张渲染图搬进 Godot

    python art/script/post_gate.py

    art/render/gate/gate.png   ->   2d/gate/gate.png

## 只做一件事：拷贝 + 校验尺寸

跟 `post_home.py` 那批不一样，这张图**不需要任何后期**：
它不是雪碧图、不用切格、不用抠像、也不叠噪点
（噪点是屏幕空间的，归 `2d/fx/` 那套，见 memory/art-pipeline-blender-first）。

所以这里只把它拷过去，顺手确认两件事：

    尺寸是 2880x1800    —— gate.gd 按"铺满视口再叠 8 字飘移"算缩放，
                           图小了飘移会露边（见 build_gate.py 文件头）
    不是一张全黑的图    —— 渲挂了 / 相机没对上的时候 Blender 照样会写出
                           一张纯黑 PNG 而**不报错**，拷过去之后表现是
                           "主菜单背景没了"，很难往渲染上想

## 拷完记得让 Godot 重新导入

    D:/destop/Godot_v4.7.1-stable_win64.exe --headless --path . --import

**这一步不能省**（memory/godot-verify-loop 第 1.5 条）：Godot 以游戏模式
启动不会重新导入改过的资源，它直接吃 `.godot/imported/*.ctex` 那份缓存 ——
不跑这一步，游戏里看到的还是旧图，而且一声不响。
"""

import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))

SRC = os.path.join(PROJ, "art", "render", "gate", "gate.png")
DST_DIR = os.path.join(PROJ, "2d", "gate")
DST = os.path.join(DST_DIR, "gate.png")

WANT = (2880, 1800)


def main():
    if not os.path.exists(SRC):
        print("[post_gate] 还没渲：%s" % SRC)
        print("            先跑 D:/blender.exe -b --python "
              "art/script/headless.py -- gate")
        return 1
    try:
        from PIL import Image
        import numpy as np
        im = Image.open(SRC)
        if im.size != WANT:
            print("[post_gate] 尺寸不对：%s，应该是 %s" % (im.size, WANT))
            print("            改 build_gate.OUT_W/OUT_H 或者别用 preview 的输出")
            return 2
        a = np.asarray(im.convert("RGB")).astype(float)
        if a.max() < 8:
            print("[post_gate] 这张图几乎全黑（max=%.0f）—— 渲染多半挂了，不拷"
                  % a.max())
            return 3
        print("[post_gate] %s  均值 %.1f  p95 %.0f  max %.0f"
              % (im.size, a.mean(), float(__import__("numpy")
                                          .percentile(a, 95)), a.max()))
    except ImportError:
        print("[post_gate] 没有 PIL/numpy，跳过校验直接拷")

    os.makedirs(DST_DIR, exist_ok=True)
    shutil.copyfile(SRC, DST)
    print("[post_gate] -> %s" % DST)
    print("[post_gate] 别忘了让 Godot 重新导入（见文件头）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
