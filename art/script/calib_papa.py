"""量牛来爸该压多少饱和 / 多少明度（build_char.SAT_PAPA / VAL_PAPA）。

    D:/blender.exe -b --python art/script/headless.py -- char cow_father cam02_dining
    python art/script/calib_papa.py

## 为什么要量，不能手调

监控画面本来就暗（cam02_dining 平均亮度 0.24 上下）。角色是**单独渲的抠图**，
渲完直接叠回房间图 —— 亮一档就像贴纸，暗一档就是一团看不出形状的黑。
CHARS 里另外四只的 sat/val 全是这么量出来的（见 build_char.CHARS["cow"] 的注释），
这个脚本把那套手工量法固定下来。

## 对齐的靶子是牛来，不是"好看"

牛来（niulai）那批图已经进游戏、用户看过认过，所以它就是基准：
角色区域平均亮度 ≈ 房间平均亮度的 LUMA_K 倍，平均饱和 ≈ SAT_TARGET。
这个脚本先用中性值（sat=val=1）渲一张，量出实际值，再按线性关系反解 ——
HueSaturation 的 Value 是乘法、Saturation 也基本是线性的，所以一次就够，
不用来回试。

反解出来的两个数**手动填回 build_char.py 的 SAT_PAPA / VAL_PAPA**，
然后重渲全部机位。不自动改源码：那两个数是要被人看见、被人推翻的。
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import RENDER, load

ROOM = "cam02_dining"
## 默认量牛来爸；**命令行第一个参数可以换成别的角色 key**
## （2026-09-07 加，量成年牛来时用的）——「量法」跟角色无关，
## 一只一只复制这个脚本只会让靶子四散在几份文件里。
WHO = sys.argv[1] if len(sys.argv) > 1 else "cow_father"

## 牛来那一档的靶子。**不是拍脑袋的**：拿 2d/char/niulai/ 那批已经进游戏的
## 图在同一间屋子上量出来的（亮度 1.50 倍 / 饱和 0.356）。
LUMA_K = 1.50
SAT_TARGET = 0.356


def _stats(rgb, mask):
    px = rgb[mask]
    if not len(px):
        return None, None
    luma = float((px * [0.2126, 0.7152, 0.0722]).sum(axis=1).mean())
    mx, mn = px.max(axis=1), px.min(axis=1)
    sat = float(np.where(mx > 1e-6, (mx - mn) / np.maximum(mx, 1e-6), 0.0).mean())
    return luma, sat


def main() -> int:
    v = load("char/%s/v_%s" % (WHO, ROOM))
    m = load("char/%s/m_%s" % (WHO, ROOM))
    base = load("cam/" + ROOM)
    a = m[..., 3]
    mask = a > 0.5
    if mask.sum() < 200:
        print("[calib] 遮罩几乎是空的（%d px）—— 先渲染" % mask.sum())
        return 2

    # 房间基准亮度：**用整幅、去掉角色那块**。只量角色附近的一小圈的话，
    # 站在灯下和站在角落会给出完全不同的基准。
    room_luma, room_sat = _stats(base[..., :3], ~mask)
    ch_luma, ch_sat = _stats(v[..., :3], mask)

    want_luma = room_luma * LUMA_K
    val = want_luma / max(ch_luma, 1e-6)
    sat = SAT_TARGET / max(ch_sat, 1e-6)

    print("[calib] 房间 %-14s 平均亮度 %.4f  平均饱和 %.4f" % (ROOM, room_luma, room_sat))
    print("[calib] 角色 %-14s 平均亮度 %.4f  平均饱和 %.4f  （%d px）"
          % (WHO, ch_luma, ch_sat, int(mask.sum())))
    print("[calib] 现在是房间的 %.2f 倍，靶子 %.2f 倍" % (ch_luma / room_luma, LUMA_K))
    print()
    print("[calib] 填回 build_char.CHARS[%r]：sat=%.2f, val=%.2f" % (WHO, sat, val))
    print("[calib] （这一趟必须是在 sat=val=1.00 下渲的，否则解出来的是增量不是绝对值）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
