"""
post_office_flicker.py —— 把亮度梯子和扇叶序列打成两张雪碧图

    art/render/office/anim_NN.png       ->  2d/office/room_anim.png
    art/render/office/fan_0..5.png      ->  2d/office/fan_spin.png      (裁到叶片大小)

## 两件必须做对的事

**1. 每一张必须用同一个 grain seed。** grade() 最后那道颗粒是随机的，
每张换个 seed 的话，逐帧播起来颗粒会跳，整幅画面"沙沙"地沸腾 —— 这跟
Blender 那边锁死采样种子是同一个道理，一前一后两道都得锁。
用同一个 seed（跟 room.png 一样是 11），颗粒在所有帧之间是**静止**的，
播出来只有灯在变。

**2. 扇叶叠加层要整幅处理完再裁。** 暗角是按画幅位置算的，先裁再处理，叶子
身上的暗角就错位了。跟 post_char.py 同一个道理。不过颗粒和 bloom 这里要关掉
—— 底图已经有一层颗粒了，叠加层再来一层就是双份。

裁切用**六帧的并集**包围盒，六帧共用一个偏移，Godot 那边摆一次就行。

跑：python art/script/post_office_flicker.py
"""

import io
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import (RENDER, TEXTURE, grade, levels, load, save, saturate,
                   split_tone)

W, H = 2048, 960     # 2026-08-30 从 720 加高（见 art/script/_lib.py 的 SIZES）
N_FAN = 6
SEED = 11               # 必须跟 post_office.py 里 room.png 用的一致
PAD = 4


def anim():
    """把时间轴上用到的每一档亮度打成一张竖条雪碧图，并输出 GDScript 用的索引表。"""
    tl = os.path.join(RENDER, "office", "anim_timeline.json")
    if not os.path.exists(tl):
        print("  !! 没有 anim_timeline.json，先跑 blender 那一趟")
        return None
    meta = json.load(io.open(tl, encoding="utf-8"))
    levels, index, fps = meta["levels"], meta["index"], meta["fps"]
    lamp = meta.get("lamp") or list(levels)

    frames = []
    for i in range(len(levels)):
        src = os.path.join(RENDER, "office", "anim_%02d.png" % i)
        if not os.path.exists(src):
            print("  !! 缺 anim_%02d，跳过整趟" % i)
            return None
        # 跟 post_office.py 的底图完全同一道调色（含同一个 seed）
        frames.append(grade(load("office/anim_%02d" % i), seed=SEED))

    # **排成网格，不能再排成一长条**（2026-08-30）。
    #
    # 底图从 720 加高到 960 之后，19 帧竖着叠 = 2048x18240，
    # 超过 GPU 的 16384 纹理上限 —— Godot 直接报
    # 「Texture dimensions exceed device maximum」，整张图加载不出来。
    #
    # 2 列 x 10 行 = 4096x9600，两边都在限内。
    # **列数和 global.gd 的 `_bg.hframes` 必须一致**，而且摆放顺序要跟
    # Sprite2D 的编号规则对上：frame = 行 * hframes + 列（先横后竖）。
    COLS = 2
    rows = (len(frames) + COLS - 1) // COLS
    sheet = Image.new("RGB", (W * COLS, H * rows))
    for i, f in enumerate(frames):
        im = Image.fromarray(
            (np.clip(f[..., :3], 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
        sheet.paste(im, ((i % COLS) * W, (i // COLS) * H))
    out = os.path.join(TEXTURE, "office", "room_anim.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("  ** global.gd 里 _bg 的 hframes=%d vframes=%d **" % (COLS, rows))
    print("[anim] %s  %dx%d (%d 张)  %.1f MB"
          % (out, sheet.width, sheet.height, len(frames),
             os.path.getsize(out) / 1048576.0))
    print("  时间轴 %d 帧 @ %d fps = %.2f 秒" % (len(index), fps, len(index) / float(fps)))

    # ---- 两张查表**必须在这里算，不能手抄**。
    # 时间轴上多插一档亮度，后面所有帧号就整体后移；手抄的话
    # "轻抖用中等亮度那几张" 会悄悄变成 "用快全黑的那几张"，不报错、
    # 只是效果不对。（加台灯那一路时就撞上过：[5,12,16] 原本是
    # 0.55/0.30/0.62，插了 2 张之后指到了 0.10/0.14/0.44。）
    solo = [j for j in range(len(levels))
            if levels[j] >= 0.999 and lamp[j] < 0.999]
    mild = [j for j in range(len(levels))
            if 0.25 <= levels[j] <= 0.70 and abs(lamp[j] - levels[j]) < 1e-6]
    print()
    print("  ---- 贴进 global.gd 的五行 ----")
    print("const FLICK_FPS := %d.0" % fps)
    print("const FLICK_INDEX: PackedByteArray = [%s]"
          % ", ".join(str(v) for v in index))
    print("const FLICK_LIT: PackedFloat32Array = [%s]"
          % ", ".join("%.3f" % v for v in levels))
    print("const BLIP_FRAMES: PackedByteArray = [%s]"
          % ", ".join(str(v) for v in mild))
    print("const LAMP_BLIP_FRAMES: PackedByteArray = [%s]"
          % ", ".join(str(v) for v in solo))
    print("  ------------------------------")
    print("  轻抖用的中等亮度帧 %s -> 主灯 %s"
          % (mild, ["%.2f" % levels[j] for j in mild]))
    print("  台灯单飞帧 %s -> 主灯常亮、台灯 %s"
          % (solo, ["%.2f" % lamp[j] for j in solo]))
    return out


def power_out():
    """断电底图。比 blackout 还暗一档 —— 这一屏要的是"几乎全黑，只露一点点光"。"""
    src = os.path.join(RENDER, "office", "power_out.png")
    if not os.path.exists(src):
        print("  !! 没有 power_out.png，先跑：headless.py -- flicker powerout")
        return None
    img = load("office/power_out")
    # 本来就快全黑了，别再压暗；颗粒加重、暗角收紧，把视线逼到中间那点绿光上
    out = grade(img, tone=0.08, lift=0.004, gain=1.05, sat=0.85,
                vig=0.52, gr=0.046, bl=0.10, seed=SEED)
    p = save(out, "office/power_out", rgb_only=True)
    import numpy as _np
    lum = float(_np.asarray(out)[..., :3].mean())
    print("[power_out] %s  平均亮度 %.4f（越小越黑）  %.0f KB"
          % (p, lum, os.path.getsize(p) / 1024.0))
    return p


def fan():
    raw = []
    for i in range(N_FAN):
        src = os.path.join(RENDER, "office", "fan_%d.png" % i)
        if not os.path.exists(src):
            print("  !! 缺 fan_%d，跳过整趟" % i)
            return None
        raw.append(load("office/fan_%d" % i))

    # 整幅调色（只做色调，不做颗粒/bloom/暗角 —— 底图已经有了）
    done = []
    for f in raw:
        rgb = saturate(split_tone(levels(f[..., :3], 0.012, 1.0, 1.0), 0.16),
                       1.06)
        o = f.copy()
        o[..., :3] = rgb
        done.append(o)

    # 六帧并集包围盒 —— 共用一个偏移，Godot 那边只摆一次
    acc = np.zeros((H, W), dtype=np.float32)
    for f in done:
        acc = np.maximum(acc, f[..., 3])
    ys, xs = np.where(acc > 0.02)
    if len(xs) == 0:
        print("  !! 扇叶遮罩是空的 —— 是不是被 holdout 全挖掉了")
        return None
    x0, x1 = max(0, xs.min() - PAD), min(W, xs.max() + PAD + 1)
    y0, y1 = max(0, ys.min() - PAD), min(H, ys.max() + PAD + 1)
    cw, ch = x1 - x0, y1 - y0

    sheet = Image.new("RGBA", (cw, ch * N_FAN), (0, 0, 0, 0))
    for i, f in enumerate(done):
        crop = f[y0:y1, x0:x1]
        im = Image.fromarray(
            (np.clip(crop, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
        sheet.paste(im, (0, i * ch))
    out = os.path.join(TEXTURE, "office", "fan_spin.png")
    sheet.save(out)

    # background_front 是居中的 Sprite2D，本地坐标 (-1024,-360)…(1024,360)。
    # 叠加层也居中摆，所以位置 = 裁切中心 - 画幅中心。
    px = x0 + cw / 2.0 - W / 2.0
    py = y0 + ch / 2.0 - H / 2.0
    print("[fan] %s  %dx%d (%d 帧, 单帧 %dx%d)  %.0f KB"
          % (out, sheet.width, sheet.height, N_FAN, cw, ch,
             os.path.getsize(out) / 1024.0))
    print("  ** global.gd 里的 FAN_POS 用这个：Vector2(%.1f, %.1f) **"
          % (px, py))
    print("  叶片实心像素: %d" % int((acc > 0.5).sum()))
    return out


if __name__ == "__main__":
    anim()
    fan()
    power_out()
