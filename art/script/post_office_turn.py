"""
post_office_turn.py —— art/render/office_turn/strip.png  →  2d/office/turn_strip.png

用项目 Python 跑：
    python art/script/post_office_turn.py

转身那 0.36 秒用的 360° 长条（怎么渲的见 art/script/build_office_turn.py）。
过的是**跟别的图同一道调色链**（`_post.grade`），只有暗角那一项要单独处理：

## 暗角只留竖着的那一半

`grade()` 里的 `vignette()` 是按**整张图**算的：四角压暗。可这张图是一条 360° 的
筒，玩家看到的永远只是其中一个窗口 —— 照整条算的话，暗角会死死钉在「正前方 ±180°」
那两处，转起来就是「转到某个角度画面自己暗一块」。

拆开看，那个公式里横向那一项本来就几乎不起作用（`aspect_fix` 把横轴压到 0.62，
边缘只暗 2%），起作用的是上下（顶底暗 15%）。而**上下跟看哪个方向无关**。
所以这里只算竖直那一半，横向那 2% 不要了 —— 跟 room.png 摆在一起看不出差别。

## ★ 身后那半边**压成全黑**（用户令 2026-09-12：「回头应该是整个全黑」）

游戏里回头看到的是**一整块黑** —— `code/look_back.gd` 的规矩是"默认全黑，
**按住**左键才用手电挖一个洞看"。可这条长条的身后那半边是**亮着渲**的：
储物间的梯子、椅子、纸箱、锥桶，还有一扇很亮的窗（实测 |150..180| 度那一段
平均亮度 60，跟正前方的 76 一个量级）。于是转身那 0.36 秒会先亮一下储物间、
再"啪"地接到全黑 —— 转过去和转过来都穿帮。

`build_office_turn.py` 当初是故意留的（那边原话「扫过去应该只看见窗户那一块白」），
2026-09-12 用户否掉了这条：回头就该是黑的，什么都不该看见。

**为什么压在这一步、不重渲**：重渲一条 4915x960 的 Cycles 长条要几十分钟，
而这件事就是"把这些列乘以 0"。渲出来的原片留在 `art/render/office_turn/strip.png`
一个像素没动（art 是源、2d 是成品），想要回来把 `BACK_DEG*` 调大就行。

**为什么不在 Godot 那边压**：`turn_anim.gd` 原来有一层整幅的 veil，那个是
**整幅一起暗**，会把还看得见的那半间办公室也一起压灰。这儿按**列**（角度）压，
黑的只有身后那一块，转起来是"暗的那一半滑进来"，办公室该亮的一直亮着。

**接缝挑在最暗的地方**：按角度量过一遍，|90..105| 度那一段最暗（平均 18，
是办公室和储物间之间那道隔墙）。所以从 BACK_DEG0 开始羽化、BACK_DEG1 全黑，
接缝正好藏在那道墙上。
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import TEXTURE, grade, load, save

## 跟 _post.vignette 的默认值一致（strength / radius）
VIG, RADIUS = 0.34, 0.86

## 身后压黑：从多少度开始羽化、到多少度全黑（离正前方的夹角）。
## 长条中间 = 正前方 0 度，两端 = 身后 ±180 度（见 turn_anim.gd 的 center 算法）。
BACK_DEG0 = 92.0
BACK_DEG1 = 108.0


def vignette_v(rgb, strength=VIG, radius=RADIUS):
    """只按纵坐标算的暗角 —— 见文件头。"""
    h = rgb.shape[0]
    ny = (np.arange(h, dtype=np.float32) / (h - 1) - 0.5) * 2.0
    r = np.abs(ny) / radius
    v = np.clip(1.0 - strength * np.clip(r - 0.55, 0.0, None) ** 1.7, 0.0, 1.0)
    return rgb * v[:, None, None]


def back_black(rgb, d0=BACK_DEG0, d1=BACK_DEG1):
    """身后那半边按列压成全黑，接缝羽化 —— 见文件头。"""
    w = rgb.shape[1]
    deg = np.abs((np.arange(w, dtype=np.float32) / w) * 360.0 - 180.0)
    t = np.clip((deg - d0) / max(d1 - d0, 1e-6), 0.0, 1.0)
    k = 1.0 - t * t * (3.0 - 2.0 * t)          # smoothstep，别留一道直的斜坡
    return rgb * k[None, :, None]


def main():
    strip = load("office_turn/strip")
    # seed 跟 office/room 那张错开，免得两张图的颗粒完全一样（叠在一起会看出来）
    out = grade(strip, vig=0.0, seed=41)
    out[..., :3] = vignette_v(out[..., :3])
    out[..., :3] = back_black(out[..., :3])
    p = save(out, "office/turn_strip", rgb_only=True)
    # 按角度报一遍亮度：身后那两段该是 0
    lum = out[..., :3].mean(axis=(0, 2)) * 255.0
    deg = np.abs((np.arange(out.shape[1], dtype=np.float32) / out.shape[1]) * 360.0 - 180.0)
    seg = "  ".join("|%d..%d|=%.1f" % (a, b, lum[(deg >= a) & (deg < b)].mean())
                    for a, b in ((0, 60), (60, 90), (90, 105), (105, 120), (120, 180)))
    print("[turn] ->", p, out.shape)
    print("[turn] 按角度的平均亮度  " + seg)


if __name__ == "__main__":
    main()
