# -*- coding: utf-8 -*-
"""post_wolf_fix_anim.py —— 把狼的维修室那 16 帧打成一张雪碧图 + 一份索引

    art/render/f3/wfix_anim_NN.png  ->  2d/f3/wolf_fix_anim.png
    art/render/f3/wfix_anim.json    ->  2d/f3/wolf_fix_anim.json
                                    ->  art/render/f3/wfix_anim_preview.gif

跑：python art/script/post_wolf_fix_anim.py

## 不调色

`render_wolf_fix.py` 出的三张静图是**直接拷进 2d/f3 的**，没过任何后期。
动图必须走同一条路，否则跟那张独立渲的狼不是同一种色调，
玩家会看出狼是贴上去的。

## 导入失败之后 `--import` 不会自己重试

这张 30 MB 的雪碧图导入失败过一次（原因没查出来，多半是上一版的 .ctex
和新 md5 撞了）。**Godot 会把 `valid=false` 写进 .import，之后再跑多少次
`--import` 都直接跳过**，而场景里那个 `texture` 就是 null ——
表现是"背景整个不见了"，但一句错误都不报（只在 --import 时闪一行
Failed loading resource）。

碰上就这么修：

    rm 2d/f3/wolf_fix_anim.png.import .godot/imported/wolf_fix_anim.png-*
    Godot --headless --path . --import

删掉 .import 之后是**全新导入**，不走那条 valid=false 的短路。

## 排成网格，不能排成一长条

16 帧 x 960 高 = 15360，**逼近 GPU 的 16384 纹理上限**（2F 那套 24 帧就是
这么炸过一次：Godot 报 Texture dimensions exceed device maximum，
整张图加载不出来，而且 headless 冒烟跑发现不了，因为 dummy 渲染器不上传纹理）。

2 列 x 8 行 = 4096x7680，两边都在限内，离上限也还有一半余量。

**列数要跟 Godot 那边的 `hframes` 一致**，而且摆放顺序要跟 Sprite2D 的编号
规则对上：`frame = 行 x hframes + 列`（先横后竖）。索引 json 里把 cols/rows
都写出来了，wolf_fix.gd 照着读，两头就不可能各说各话。
"""

import io
import json
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import RENDER, TEXTURE                 # noqa: E402

SRC_DIR = os.path.join(RENDER, "f3")
META = os.path.join(SRC_DIR, "wfix_anim.json")
DST_PNG = os.path.join(TEXTURE, "f3", "wolf_fix_anim.png")
DST_JSON = os.path.join(TEXTURE, "f3", "wolf_fix_anim.json")
GIF = os.path.join(SRC_DIR, "wfix_anim_preview.gif")

COLS = 2                    # 见文件头；改这个数，Godot 那边的 hframes 要跟着改
GIF_DIV = 4                 # GIF 预览缩到四分之一，只是给人看节奏的
MAX_DIM = 16384             # GPU 纹理上限，两边都不能超


def main():
    if not os.path.exists(META):
        raise SystemExit("!! 没有 %s，先跑 blender 那一趟：headless.py -- wfixanim"
                         % META)
    meta = json.load(io.open(META, encoding="utf-8"))
    n, fps = meta["n"], meta["fps"]
    W, H = meta["size"]

    frames = []
    for i in range(n):
        p = os.path.join(SRC_DIR, "wfix_anim_%02d.png" % i)
        if not os.path.exists(p):
            raise SystemExit("!! 缺第 %d 帧 %s" % (i, p))
        im = Image.open(p).convert("RGBA")
        if im.size != (W, H):
            raise SystemExit("!! 第 %d 帧是 %s，跟 json 里的 %s 对不上"
                             % (i, im.size, (W, H)))
        frames.append(im)

    rows = (n + COLS - 1) // COLS
    sw, sh = W * COLS, H * rows
    if sw > MAX_DIM or sh > MAX_DIM:
        raise SystemExit("!! 雪碧图 %dx%d 超过 %d 的纹理上限 —— 加列数或减帧数"
                         % (sw, sh, MAX_DIM))
    sheet = Image.new("RGBA", (sw, sh), (0, 0, 0, 255))
    for i, im in enumerate(frames):
        sheet.paste(im, ((i % COLS) * W, (i // COLS) * H))
    os.makedirs(os.path.dirname(DST_PNG), exist_ok=True)
    sheet.save(DST_PNG)

    idx = {"n": n, "fps": fps, "cols": COLS, "rows": rows, "frame": [W, H]}
    with io.open(DST_JSON, "w", encoding="utf-8", newline="\n") as fp:
        json.dump(idx, fp, ensure_ascii=False, indent=1)

    small = [im.convert("RGB").resize((W // GIF_DIV, H // GIF_DIV),
                                      Image.LANCZOS) for im in frames]
    small[0].save(GIF, save_all=True, append_images=small[1:],
                  duration=int(1000.0 / fps), loop=0)

    print("  %s  %dx%d（%d 列 x %d 行，%d 帧 @ %d fps）  %.1f MB"
          % (os.path.relpath(DST_PNG, TEXTURE), sw, sh, COLS, rows, n, fps,
             os.path.getsize(DST_PNG) / 1048576.0))
    print("  %s" % os.path.relpath(DST_JSON, TEXTURE))
    print("  预览 %s" % GIF)


if __name__ == "__main__":
    main()
