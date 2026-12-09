"""
post_fix_anim.py —— 把维修室那 24 帧打成一张雪碧图 + 一份索引 + 一张 GIF 预览

    art/render/f2_eye/fix_anim_NN.png  ->  2d/f2/fix_room_anim.png
    art/render/f2_eye/fix_anim.json    ->  2d/f2/fix_room_anim.json
                                       ->  art/render/f2_eye/fix_anim_preview.gif

跑：python art/script/post_fix_anim.py

## 为什么不调色

`render_fix_room.py` 出的两张静图是**直接拷进 2d/f2 的**，没过任何后期
（跟办公室那套不一样，那边有 grade()）。动图必须跟静图走同一条路，
否则第 0 帧跟 fix_room.png 不是同一张画面，玩家从静图切到动图会闪一下。

顺带也省掉了"两头都要锁同一个 grain seed"那个坑 —— 根本没有 grain。

## 排成网格，不能排成一长条

24 帧 x 960 高 = 23040，**超过 GPU 的 16384 纹理上限**（办公室那套就是这么
炸过一次：Godot 报 Texture dimensions exceed device maximum，整张图加载不出来，
而且 headless 冒烟跑发现不了，因为 dummy 渲染器不上传纹理）。

2 列 x 12 行 = 4096x11520，两边都在限内。

**列数要跟 Godot 那边的 `hframes` 一致**，而且摆放顺序要跟 Sprite2D 的编号
规则对上：`frame = 行 x hframes + 列`（先横后竖）。索引 json 里把 cols/rows
都写出来了，那边照着设就行。
"""

import io
import json
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import RENDER, TEXTURE                 # noqa: E402

SRC_DIR = os.path.join(RENDER, "f2_eye")
META = os.path.join(SRC_DIR, "fix_anim.json")
DST_PNG = os.path.join(TEXTURE, "f2", "fix_room_anim.png")
DST_JSON = os.path.join(TEXTURE, "f2", "fix_room_anim.json")
GIF = os.path.join(SRC_DIR, "fix_anim_preview.gif")

COLS = 2                    # 见文件头；改这个数，Godot 那边的 hframes 要跟着改
GIF_DIV = 4                 # GIF 预览缩到四分之一，只是给人看节奏的


def main():
    if not os.path.exists(META):
        raise SystemExit("!! 没有 %s，先跑 blender 那一趟：headless.py -- fixanim" % META)
    meta = json.load(io.open(META, encoding="utf-8"))
    n, fps = meta["n"], meta["fps"]
    W, H = meta["size"]

    frames = []
    for i in range(n):
        p = os.path.join(SRC_DIR, "fix_anim_%02d.png" % i)
        if not os.path.exists(p):
            raise SystemExit("!! 缺 fix_anim_%02d.png，整趟停下" % i)
        im = Image.open(p).convert("RGB")
        if im.size != (W, H):
            raise SystemExit("!! 第 %d 帧是 %s，应该是 %dx%d" % (i, im.size, W, H))
        frames.append(im)

    rows = (n + COLS - 1) // COLS
    sheet = Image.new("RGB", (W * COLS, H * rows), (0, 0, 0))
    for i, im in enumerate(frames):
        # frame = 行 x COLS + 列 —— 跟 Sprite2D 的编号规则一致（先横后竖）
        sheet.paste(im, ((i % COLS) * W, (i // COLS) * H))
    os.makedirs(os.path.dirname(DST_PNG), exist_ok=True)
    sheet.save(DST_PNG)
    print("  %s  %dx%d（%d 列 x %d 行）  %.1f MB"
          % (DST_PNG, sheet.width, sheet.height, COLS, rows,
             os.path.getsize(DST_PNG) / 1048576.0))

    out = dict(fps=fps, n=n, cols=COLS, rows=rows, frame=[W, H],
               sheet=[sheet.width, sheet.height],
               loop=meta.get("loop"), frames=meta.get("frames"))
    with open(DST_JSON, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("  %s  fps=%d  %d 帧" % (DST_JSON, fps, n))

    small = [im.resize((W // GIF_DIV, H // GIF_DIV), Image.LANCZOS)
             for im in frames]
    small[0].save(GIF, save_all=True, append_images=small[1:],
                  duration=int(round(1000.0 / fps)), loop=0, optimize=True)
    print("  %s  %dx%d  %.1f KB（只是给人看节奏的，游戏不用它）"
          % (GIF, small[0].width, small[0].height,
             os.path.getsize(GIF) / 1024.0))
    return DST_PNG


if __name__ == "__main__":
    main()
