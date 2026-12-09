# -*- coding: utf-8 -*-
"""
post_fire_fx.py —— 把 Mantaflow 渲出来的火 / 爆炸 / 烟序列帧拼成 8x8 的序列图

    python art/script/post_fire_fx.py            # 三张全拼
    python art/script/post_fire_fx.py flame      # 只拼一张

    art/render/fx/flame/f000..f079.png   ->  2d/ending/fx_flame.png   (2048x2048, 64 帧, 循环)
    art/render/fx/boom/f000..f063.png    ->  2d/ending/fx_boom.png    (2048x2048, 64 帧, 一次)
    art/render/fx/smoke/f000..f079.png   ->  2d/ending/fx_smoke.png   (2048x2048, 64 帧, 循环)

帧从哪来见 `build_fire_fx.py`。Godot 那边 `code/ending/boom_end.gd` 用
`Sprite2D.hframes/vframes = 8` 逐帧翻。

## 循环那两张：尾巴淡进开头

火苗和烟是要**循环播**的，而流体模拟不会自己回到起点。多渲了 16 帧，
这里把第 64..79 帧按线性权重淡进第 0..15 帧 —— 第 63 帧接第 0 帧时，
第 0 帧里已经有八成是第 64 帧的内容，接头看不出来。爆炸不循环，原样拼。

## alpha 三张各算各的（见 `_frame()`）

火在黑底上渲，alpha 按亮度来（火是发光的，本来就该按光合上去）；烟用透明底
渲出来的密度；爆炸两者取大。另外把 alpha < 2/255 的像素的颜色清零 —— 不清的话
序列图边角散落着颜色极亮、alpha 极小的像素，Godot 线性过滤一糊，边缘一圈脏光。

## 拼完记得让 Godot 重新导入

    D:/destop/Godot_v4.7.1-stable_win64.exe --headless --path . --import
"""

import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJ, "art", "render", "fx")
DST = os.path.join(PROJ, "2d", "ending")

GRID = 8
FRAMES = GRID * GRID
XFADE = 16
## 名字 -> 要不要循环
SHEETS = {"flame": True, "boom": False, "smoke": True}


def _load(name, tag, i):
    p = os.path.join(SRC, name, "%s%03d.png" % (tag, i))
    if not os.path.exists(p):
        return None
    return np.asarray(Image.open(p).convert("RGBA")).astype(np.float32) / 255.0


def _frame(name, i):
    """一帧的 RGBA。三张各自的来路见 build_fire_fx._render_frames 的说明：

        flame   黑底那张的 RGB，alpha = 亮度
        boom    黑底那张的 RGB，alpha = max(透明底那张的 alpha, 亮度)
        smoke   透明底那张原样
    """
    if name == "smoke":
        return _load(name, "a", i)
    f = _load(name, "f", i)
    if f is None:
        return None
    # **黑底不是纯黑**：Cycles 黑底上渲出来的"黑"约是 sRGB 57/255（Standard
    # 那一档下的底噪 / 抖动），不减掉的话整张序列图 alpha 全是 0.3、
    # 每颗粒子都是一块灰方板。取画框边上 8 像素的中位数当底色，减掉再拉伸。
    edge = np.concatenate([f[:8, :, :3].reshape(-1, 3), f[-8:, :, :3].reshape(-1, 3),
                           f[:, :8, :3].reshape(-1, 3), f[:, -8:, :3].reshape(-1, 3)])
    floor = float(np.median(edge.max(axis=1)))
    rgb = np.clip((f[..., 0:3] - floor) / max(1e-6, 1.0 - floor), 0.0, 1.0)
    lum = np.clip(rgb.max(axis=2) * 1.45, 0.0, 1.0)
    if name == "flame":
        # 火苗底边是发射口那条平平的亮线，贴到窗台上就是一道硬边 ——
        # 底下 14% 的高度把 alpha 淡出去
        h = lum.shape[0]
        y = np.arange(h, dtype=np.float32)[:, None]
        fade = np.clip((h - 1 - y) / (0.14 * h), 0.0, 1.0)
        lum = lum * (fade * fade * (3.0 - 2.0 * fade))
    out = f.copy()
    out[..., 0:3] = rgb
    out[..., 3] = lum
    if name == "boom":
        a = _load(name, "a", i)
        if a is not None:
            out[..., 3] = np.maximum(lum, a[..., 3])
        # **不透明度从中间往四周散开**（用户令 2026-09-10「爆炸纹理不要太突兀
        # 应该是不透明度从中间四散开」）：模拟出来的火球边是硬的（域里密度到哪儿
        # 就断在哪儿），贴到楼上是一块圆饼。乘一层径向衰减 —— 中心实、越往边越透，
        # 颜色也一起压，加法混合下边缘就化进背景里了。
        # 衰减的尺子是**这一帧火球自己的半径**，不是画框：火球从一个点胀到半个画框，
        # 按画框算的话小的时候整个球都落在"全实"的区里，还是一块饼。
        h = out.shape[0]
        yy, xx = np.mgrid[0:h, 0:h]
        r = np.sqrt((xx + 0.5 - h / 2.0) ** 2 + (yy + 0.5 - h / 2.0) ** 2)
        solid = out[..., 3] > 0.2
        if solid.any():
            rb = float(np.percentile(r[solid], 95)) + 1.0
            u = np.clip((rb * 1.05 - r) / (rb * 0.75), 0.0, 1.0)      # 边上 0，三成半径处 1
            fall = u * u * (3.0 - 2.0 * u)
            out[..., 3] *= fall
            out[..., 0:3] *= fall[..., None] * 0.5 + 0.5
    return out


def pack(name, loop):
    frames = []
    for i in range(FRAMES + (XFADE if loop else 0)):
        f = _frame(name, i)
        if f is None:
            print("[fx] %s 缺第 %d 帧，先跑 firefx %s" % (name, i, name))
            return False
        frames.append(f)
    px = frames[0].shape[0]
    if loop:
        for k in range(XFADE):
            w = (k + 1) / float(XFADE + 1)          # 第 0 帧几乎全是尾巴，第 15 帧几乎全是自己
            frames[k] = frames[k] * w + frames[FRAMES + k] * (1.0 - w)
        frames = frames[:FRAMES]
    sheet = np.zeros((GRID * px, GRID * px, 4), dtype=np.float32)
    for i, f in enumerate(frames):
        r, c = divmod(i, GRID)
        sheet[r * px:(r + 1) * px, c * px:(c + 1) * px] = f
    # 清掉几乎透明的像素上的颜色（见文件头）
    faint = sheet[..., 3] < (2.0 / 255.0)
    sheet[faint, 0:3] = 0.0
    out = os.path.join(DST, "fx_%s.png" % name)
    os.makedirs(DST, exist_ok=True)
    Image.fromarray(np.clip(sheet * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(out)
    cover = float((sheet[..., 3] > 0.05).mean())
    print("[fx] %-6s -> %s  %dx%d  %d 帧  %.0f KB  非空像素 %.0f%%"
          % (name, os.path.relpath(out, PROJ).replace("\\", "/"), sheet.shape[1],
             sheet.shape[0], FRAMES, os.path.getsize(out) / 1024.0, cover * 100.0))
    if cover < 0.02:
        print("[fx] !! %s 几乎是空的 —— 模拟没跑起来或者相机没对上" % name)
    return True


def main():
    want = set(sys.argv[1:])
    ok = True
    for nm, loop in SHEETS.items():
        if want and nm not in want:
            continue
        ok = pack(nm, loop) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
