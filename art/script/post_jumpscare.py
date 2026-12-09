"""
post_jumpscare.py —— 跳杀 16 帧的后期 + 打包成雪碧图

    art/render/jumpscare/<char>/f00..f15.png   1280x800 各一张
        -> 2d/fx/jumpscare/<char>.png           5120x3200，4x4 网格

为什么打成一张：Godot 里一个 Sprite2D 配 hframes/vframes 就能放，跟门那套
(gen_door_anim.py 出的 9 帧横条) 一个路子 —— 一张贴图 = 一次加载、一个
draw call，触发时不会有任何加载卡顿。跳杀最忌讳的就是「按下去顿一下才出来」。

**带 alpha 的抠像**：只有牛，没有背景，贴到游戏里现成的画面上。

## 滤镜必须在预乘空间做

直 alpha 的 PNG，透明区的 RGB 是黑的（未定义）。直接对 RGB 做模糊，
边缘会把这些黑吸进来，抠出来的牛周围镶一圈黑边。正确顺序：

    预乘 -> 模糊(RGB 和 alpha 用同一个核) -> 反预乘 -> 调色 -> 存直 alpha

调色（levels/gamma）是非线性的，不能在预乘值上做，所以放在反预乘之后。

## 抠像版**不做**屏幕级效果

暗角、桶形畸变、色差、辉光都是"镜头/屏幕"层面的东西，属于最终合成的画面，
不属于这只牛。整幅版本里它们是对的；抠成透明底之后：暗角会莫名其妙压暗牛
的四肢，桶形畸变会让牛跟没畸变的背景对不上，辉光会往透明区糊。
留下的只有真正属于主体的：拖影（是牛在动）、调色、高光肩部、轻噪点。
要那些氛围效果的话，在游戏里对**合成之后**的整幅画面加。

逐帧加料：
  · **变焦拖影**：这 16 帧是离散摆拍，不加拖影就是幻灯片。扑面而来对应的
    正好是径向 zoom blur，不是横向拖影。
  · **横向拖影**：相机抖动那部分，按相邻两帧的 sx 差算。
  · 颗粒跟着 KEYS 里的 fl（闪光强度）走 —— 闪的那几帧噪点被冲淡。

跑：
    python art/script/post_jumpscare.py            # 默认 niulai
    python art/script/post_jumpscare.py wolf cats  # 点名，可以一次几只
"""

import importlib
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _post
importlib.reload(_post)
from _post import RENDER, grain, levels, saturate, split_tone

PROJ = r"D:/godot/project/exp"
CHAR = "niulai"             # 由 main(who) 改写
N = 16
COLS, ROWS = 4, 4                  # 4x4 = 16。5120x3200 远在 16384 的贴图上限内

# ---- 调色。跳杀不是监控画面，没有扫描线；是你自己的眼睛，所以要"过曝 + 脏"
# GAIN 别超过 1.0：牛的白口鼻在原始渲染里已经到 230/255，再提亮就顶到 253，
# 接着被 bloom 一糊，整张脸变成一坨发光的白斑，五官全没了。对比靠 GAMMA 给。
LIFT, GAIN, GAMMA = 0.004, 1.00, 0.94
TONE, SAT = 0.08, 0.96
GRAIN_LO, GRAIN_HI = 0.018, 0.040

# ---- 拖影
# 变焦拖影强度系数，乘在 |Δ(1/d)| 上。d 从 2.6 掉到 0.46，逐帧 |Δ(1/d)|
# 实际落在 0.09…0.21 之间，所以 0.26 刚好把最快那几帧顶到 ZOOM_MAX。
# 第一版写 0.85，结果 16 帧里 15 帧全被钳在上限 —— 那就不是"按速度拖影"，
# 是从头到尾糊一样多，白算。
# 拖影只是"卖速度"的佐料，不是主菜 —— 脸必须看得清。
# 0.055 那档在 1280 宽上等于边缘拖 45 像素，整幅糊成一团；0.022 刚好。
ZOOM_K = 0.10
ZOOM_MAX = 0.022       # 单帧最多放大这么多做拖影（2.2%）
SHIFT_K = 90.0         # 横向拖影：米 -> 像素（相机最大抖 0.10m -> 9px）
STEPS = 6              # 拖影采样数，再多也看不出来，纯浪费


def _lerp(a, b, t):
    return a + (b - a) * t


KNEE = 0.82            # 高光拐点，超过这里开始软压


def knee(rgb, k=KNEE):
    """高光软过渡（Reinhard 肩部），把 [k, inf) 平滑压回 [k, 1)。

    直接 clip 的话，闪光那几帧牛的白口鼻会拍成一整块死白 —— 实测原始渲染
    99 分位才 245、**一个像素都没到 255**，全是后期把它推爆的：bloom 在
    fl=2.2 时加了 0.32 倍高光，245 + 0.32*240 早就溢出了。压回来之后
    口鼻还能看出转折和鼻孔，而不是一坨发光的白斑。
    """
    hi = np.maximum(rgb - k, 0.0)
    return np.minimum(rgb, k) + (1.0 - k) * (hi / (hi + (1.0 - k)))


def zoom_blur(x, amount, steps=STEPS):
    """径向变焦拖影 —— 把图按 1.0…1+amount 放大若干份叠加。

    扑面而来在画面上就是「整幅从中心往外冲」，所以是变焦拖影，
    不是方向性拖影。中心（脸）几乎不动，边缘拉得最长，正好。

    三通道和单通道都吃 —— alpha 必须跟 RGB 走**完全一样**的形变，
    不然抠像的轮廓和内容会错开。注意 Image.fromarray 不接受 (h,w,1)，
    单通道得先压成 (h,w) 走 "L" 模式再还原。
    """
    if amount <= 1e-4:
        return x
    h, w, c = x.shape
    src = x[..., 0] if c == 1 else x
    base = Image.fromarray((np.clip(src, 0, 1) * 255).astype(np.uint8),
                           "L" if c == 1 else "RGB")
    acc = np.zeros((h, w) if c == 1 else (h, w, c), dtype=np.float32)
    for k in range(steps):
        s = 1.0 + amount * (k / float(steps - 1))
        nw, nh = max(1, int(round(w * s))), max(1, int(round(h * s)))
        big = base.resize((nw, nh), Image.BILINEAR)
        x0, y0 = (nw - w) // 2, (nh - h) // 2
        acc += np.asarray(big.crop((x0, y0, x0 + w, y0 + h)),
                          dtype=np.float32) / 255.0
    acc /= steps
    return acc[..., None] if c == 1 else acc


def shift_blur(rgb, px, steps=STEPS):
    """横向拖影 —— 相机抖动那一份。px 是这一帧相对上一帧横移了多少像素。"""
    if abs(px) < 0.7:
        return rgb
    acc = np.zeros_like(rgb, dtype=np.float32)
    for k in range(steps):
        d = int(round(px * (k / float(steps - 1) - 0.5)))
        acc += np.roll(rgb, d, axis=1)
    return acc / steps


def one(i, keys):
    """单帧后期，进出都是直 alpha 的 RGBA。keys 用来算速度和闪光强度。"""
    rgba = _post.load("jumpscare/%s/f%02d" % (CHAR, i))
    rgb, a = rgba[..., :3].copy(), rgba[..., 3:].copy()
    t = i / float(N - 1)

    d, sx, fl = keys[i][1], keys[i][6], keys[i][8]
    pd, psx = (keys[i - 1][1], keys[i - 1][6]) if i else (d, sx)
    # 视觉速度 ~ |Δ(1/d)| —— 同样走 0.1 米，在 0.4 米处比在 2.5 米处快得多
    z = min(ZOOM_MAX, ZOOM_K * abs(1.0 / d - 1.0 / pd))
    px = (sx - psx) * SHIFT_K

    # 预乘之后再模糊，RGB 和 alpha 走同一个核；否则边缘会把透明区的黑吸进来
    pm = rgb * a
    pm = shift_blur(zoom_blur(pm, z), px)
    a = shift_blur(zoom_blur(a, z), px)
    rgb = np.clip(pm / np.maximum(a, 1e-4), 0.0, 1.0)      # 反预乘回直 alpha

    rgb = levels(rgb, LIFT, GAIN * (0.94 + 0.10 * min(fl, 1.6)), GAMMA)
    rgb = split_tone(rgb, TONE)
    rgb = saturate(rgb, SAT)
    rgb = knee(rgb)
    # 闪光那几帧亮、噪点被冲淡；暗的那几帧噪点最重
    rgb = grain(rgb, _lerp(GRAIN_LO, GRAIN_HI, t) / max(0.5, fl),
                seed=101 + i * 13)
    return np.concatenate([np.clip(rgb, 0.0, 1.0),
                           np.clip(a, 0.0, 1.0)], axis=2)


def main(who=None):
    if who:
        globals()["CHAR"] = who
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    # 只为了拿 KEYS 表。build_jumpscare 顶上 import 的是 bpy，纯 Python 跑不了，
    # 所以不 import 模块，直接把那张表抠出来执行。
    src = open(os.path.join(PROJ, "art/script/build_jumpscare.py"),
               encoding="utf-8").read()
    ns = {}
    exec(src[src.index("KEYS = ["):src.index("]\n", src.index("KEYS = ["))
             + 2], ns)
    keys = ns["KEYS"]

    frames = []
    for i in range(N):
        p = os.path.join(RENDER, "jumpscare/%s/f%02d.png" % (CHAR, i))
        if not os.path.exists(p):
            print("  缺 f%02d，跳过" % i)
            frames.append(None)
            continue
        frames.append(one(i, keys))
        print("  f%02d 后期完成" % i)

    got = [f for f in frames if f is not None]
    if not got:
        print("[post_jumpscare] 一帧都没有，先跑 blender 渲染")
        return
    h, w = got[0].shape[:2]
    sheet = Image.new("RGBA", (w * COLS, h * ROWS), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        if f is None:
            continue
        im = Image.fromarray((np.clip(f, 0, 1) * 255 + 0.5).astype(np.uint8),
                             "RGBA")
        # paste 不是 alpha_composite —— 后者在低 alpha 处会丢 RGB 精度，
        # 门那套雪碧图上踩过一次，最后一帧跟原图差了 248
        sheet.paste(im, ((i % COLS) * w, (i // COLS) * h))

    out = os.path.join(PROJ, "2d/fx/jumpscare/%s.png" % CHAR)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    cov = [float((f[..., 3] > 0.5).mean()) for f in got]
    print("[post_jumpscare] %s  %dx%d (%dx%d 网格, 单帧 %dx%d, RGBA)  %.1f MB"
          % (out, sheet.width, sheet.height, COLS, ROWS, w, h,
             os.path.getsize(out) / 1048576.0))
    print("  角色占画幅: 最少 %.0f%% (f00) -> 最多 %.0f%%"
          % (min(cov) * 100, max(cov) * 100))


if __name__ == "__main__":
    # python art/script/post_jumpscare.py            -> niulai
    # python art/script/post_jumpscare.py wolf cats  -> 点名，可以一次几只
    for w in (sys.argv[1:] or [CHAR]):
        print("==== %s ====" % w)
        main(w)
