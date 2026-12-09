"""
post_char.py —— 把 art/render/char/<who>/ 的两趟渲染抠成透明底贴图

    v_<room>.png   房间 + 角色（角色身上是房间的光）
    m_<room>.png   holdout 遮罩，alpha = 角色剪影（被家具挡住的部分已挖掉）
        ↓
    2d/char/<who>/<room>.png     裁到包围盒的透明底 PNG
    art/render/char/<who>/_place.json   每张图该摆在房间图的哪个像素

三个必须对齐的点，错一个就穿帮：

1. **整幅先处理再裁切**。cctv() 里的 vignette 是按画幅位置算的，先裁再处理
   角色身上的暗角就错了。而且整幅处理保证角色像素跟"角色烤进房间图"时
   一模一样 —— 用的是同一个 seed、同一套 TUNE。

2. **桶形畸变要对 alpha 做同样的形变**。cctv() 只 warp RGB、alpha 原样带过，
   直接用会导致颜色歪了而遮罩没歪，边缘错开好几个像素。

3. **接触阴影是合成的，不是从渲染里捞的**。本来想用「房间原图 − 带角色的图」
   把真实投影抠出来，实测不行：角色专属的轮廓光/补光会漏到房间上（远离角色
   处的变暗量 95% 分位也有 0.18，`cutoff_distance` 在 EEVEE Next 里不生效），
   差值里全是光照变化不是影子。改成在脚底画一个软椭圆，可控得多。
   脚被家具挡住的房间（遮罩底边是一条平的切口而不是两只脚）自动跳过，
   否则影子会飘在半空。

跑：
    python art/script/post_char.py            # 默认 niulai
    python art/script/post_char.py wolf cats  # 点名，可以一次几只

渲染缺哪间就跳哪间 —— 所以只渲了「走得到的房间」的角色，这里不用改什么。
噪点 seed 按房间在 post_cam.ROOMS 里的**全表序号**算，跟渲了几间无关，
这样同一间屋子的角色抠图和房间底图用的是同一个 seed。
"""

import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import post_cam
from _post import RENDER, TEXTURE, barrel, cctv, feather, load, save

WHO = "niulai"              # 由 main(who) 改写
SRC = "char/" + WHO


def use(who):
    """切角色。SRC 跟着变，别的都不用动。"""
    g = globals()
    g["WHO"] = who
    g["SRC"] = "char/" + who


SH_ALPHA = 0.52             # 接触阴影最深处的 alpha
SH_WIDE = 1.25              # 椭圆宽 = 本体宽 x 这个
SH_FLAT = 0.30              # 椭圆高 = 椭圆宽 x 这个
SH_CUT = 0.60               # 底边宽度超过本体宽的这个比例 = 脚被切掉了，不画影子
PAD = 6                     # 裁切留边


def _contact(a):
    """脚底的软椭圆。a 是角色剪影 alpha。脚被挡住时返回 None。"""
    ys, xs = np.where(a > 0.5)
    if len(xs) < 200:
        return None
    x0, x1, y1 = xs.min(), xs.max(), ys.max()
    w = float(x1 - x0 + 1)
    # 站着的人最下面几行只有两只脚，很窄；要是最下面几行跟身子一样宽，
    # 说明底边是被家具切出来的平口，脚根本不在那儿
    bot = a[max(0, y1 - 2):y1 + 1] > 0.5
    if bot.any(axis=0).sum() > SH_CUT * w:
        return None
    cx = (x0 + x1) / 2.0
    ew, eh = w * SH_WIDE, w * SH_WIDE * SH_FLAT
    H, W = a.shape
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    r = (((xx - cx) / (ew / 2.0)) ** 2 + ((yy - y1) / (eh / 2.0)) ** 2)
    return (np.clip(1.0 - r, 0.0, 1.0) ** 1.6) * SH_ALPHA


def one(name, i):
    v = load(SRC + "/v_" + name)
    m = load(SRC + "/m_" + name)
    base = load("cam/" + name)

    tune = dict(post_cam.TUNE.get(name, {}))
    bar = tune.get("bar", 0.11)
    g = cctv(v, seed=17 + i * 7, **tune)          # 跟 post_cam 完全同一套

    # ---- 遮罩要跟 RGB 走一样的桶形畸变
    a = barrel(m[..., 3][..., None], k=bar)[..., 0]

    # ---- 接触阴影：脚底一个软椭圆
    alpha = feather(a, 1.0)
    sh = _contact(a)
    if sh is not None:
        # 直 alpha 合成：角色在上、影子（纯黑）在下
        out_a = alpha + sh * (1.0 - alpha)
        rgb = g[..., :3] * alpha[..., None] / np.maximum(out_a, 1e-6)[..., None]
        alpha = out_a
    else:
        rgb = g[..., :3]

    out = np.empty_like(g)
    out[..., :3] = rgb
    out[..., 3] = alpha

    ys, xs = np.where(alpha > 0.02)
    if len(xs) == 0:
        print("  %-20s !! 空的" % name)
        return None
    H, W = alpha.shape
    x0, x1 = max(0, xs.min() - PAD), min(W, xs.max() + PAD + 1)
    y0, y1 = max(0, ys.min() - PAD), min(H, ys.max() + PAD + 1)
    crop = out[y0:y1, x0:x1]
    p = save(crop, "char/%s/%s" % (WHO, name))

    print("  %-20s %3dx%-3d @ (%4d,%4d)  本体 %5d px  影子 %s  %5.1f KB"
          % (name, x1 - x0, y1 - y0, x0, y0, int((a > 0.5).sum()),
             "有" if sh is not None else "跳过(脚被挡)",
             os.path.getsize(p) / 1024.0))
    return dict(id=name, x=int(x0), y=int(y0), w=int(x1 - x0), h=int(y1 - y0),
                cx=round((x0 + x1) / 2.0, 1), cy=round((y0 + y1) / 2.0, 1))


def main(who=None):
    if who:
        use(who)
    out = []
    for i, name in enumerate(post_cam.ROOMS):
        if not os.path.exists(os.path.join(RENDER, SRC, "v_%s.png" % name)):
            print("  %-20s 还没渲染，跳过" % name)
            continue
        r = one(name, i)
        if r:
            out.append(r)
    p = os.path.join(RENDER, SRC, "_place.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("\n  落位 ->", p)
    print("  贴图 -> %s/char/%s/" % (TEXTURE, WHO))
    return out


if __name__ == "__main__":
    # python art/script/post_char.py            -> niulai
    # python art/script/post_char.py wolf cats  -> 这两只
    who = sys.argv[1:] or [WHO]
    for w in who:
        print("==== %s ====" % w)
        main(w)
