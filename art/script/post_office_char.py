"""
post_office_char.py —— 把「站在值班室门口」那两趟渲染抠成透明底叠加层

    art/render/char/<who>/v_office_<side>.png   办公室 + 角色（家具对相机隐身）
    art/render/char/<who>/m_office_<side>.png   holdout 遮罩，alpha = 角色剪影
        ↓
    2d/char/<who>/office_<side>.png             裁到包围盒的透明底 PNG
    art/render/char/<who>/_office_place.json    该贴在全景图的哪个像素

跟 `post_char.py` 是**同一件事的另一档**，两处不同都写在这儿：

1. **过 `grade()` 不过 `cctv()`。** 门口这两张是玩家自己的眼睛看到的，
   跟 `2d/office/room.png` 是同一幅画面 —— 那张走的就是
   `post_office.py` 里的 `grade(room, seed=11)`。套 `cctv()` 会给它加上
   桶形畸变和监控味的暗角，贴回去边缘立刻错开好几个像素。
2. **不做桶形畸变，所以遮罩也不用跟着形变**（`post_char` 那条第 2 点）。

接触阴影照旧 —— 直接借 `post_char._contact()`，脚底一个软椭圆。
两处用同一个函数，免得两张图的影子看着不是一回事。

跑：
    python art/script/post_office_char.py niulai_adult
"""

import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import post_char
from _post import RENDER, TEXTURE, feather, grade, load, save

SIDES = ("left", "right")
PAD = 6                     # 裁切留边，跟 post_char 一致

## 跟 `post_office.main()` 里给 room.png 那一行完全一致 —— 这两张要跟
## 底图是同一套颗粒和同一种色调，换个 seed 只会让门口那一块看着"贴上去的"。
GRADE_SEED = 11


def one(who, side):
    v = load("char/%s/v_office_%s" % (who, side))
    m = load("char/%s/m_office_%s" % (who, side))

    g = grade(v, seed=GRADE_SEED)
    a = m[..., 3]
    alpha = feather(a, 1.0)

    sh = post_char._contact(a)
    if sh is not None:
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
        print("  %-14s !! 空的" % side)
        return None
    H, W = alpha.shape
    x0, x1 = max(0, xs.min() - PAD), min(W, xs.max() + PAD + 1)
    y0, y1 = max(0, ys.min() - PAD), min(H, ys.max() + PAD + 1)
    p = save(out[y0:y1, x0:x1], "char/%s/office_%s" % (who, side))

    # **这两个数要抄进 main.tscn**（跟 left_door / right_door 一个规矩）：
    # background_front 是居中的 2048x960 Sprite2D，子节点 centered=false 时
    # position = (x0 - 1024, y0 - 480) 就把它的左上角钉在全景图的 (x0, y0)。
    print("  %-14s %3dx%-3d @ (%4d,%4d)   main.tscn position = (%d, %d)"
          "   本体 %5d px  影子 %s  %5.1f KB"
          % (side, x1 - x0, y1 - y0, x0, y0, x0 - W // 2, y0 - H // 2,
             int((a > 0.5).sum()), "有" if sh is not None else "跳过(脚被挡)",
             os.path.getsize(p) / 1024.0))
    return dict(id="office_" + side, side=side,
                x=int(x0), y=int(y0), w=int(x1 - x0), h=int(y1 - y0),
                tscn=[int(x0 - W // 2), int(y0 - H // 2)])


def main(who):
    out = []
    for side in SIDES:
        if not os.path.exists(os.path.join(
                RENDER, "char", who, "v_office_%s.png" % side)):
            print("  %-14s 还没渲染，跳过" % side)
            continue
        r = one(who, side)
        if r:
            out.append(r)
    p = os.path.join(RENDER, "char", who, "_office_place.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("\n  落位 ->", p)
    print("  贴图 -> %s/char/%s/office_*.png" % (TEXTURE, who))
    return out


if __name__ == "__main__":
    for w in (sys.argv[1:] or ["niulai_adult"]):
        print("==== %s ====" % w)
        main(w)
