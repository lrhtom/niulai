"""
post_office.py —— art/render/office/*  →  2d/office/*

用项目 Python 跑：
    python art/script/post_office.py

产出（尺寸全部 2048x720，跟 memory/texture-canonical-sizes.md 对齐）：
    2d/office/room.png                底图
    2d/office/blackout.png            断电
    2d/office/door/left_closed.png    左门关（叠加层，带 alpha）
    2d/office/door/right_closed.png
    2d/office/door/left_open.png      全透明 —— 门开着就是什么都不画
    2d/office/door/right_open.png
    2d/office/door/left_shut.png      卷帘下放 14 帧雪碧图（gen_door_anim.py）
    2d/office/door/right_shut.png
    2d/office/door/left_black.png     门洞形状的**纯黑幕**（见下）
    2d/office/door/right_black.png
    2d/office/light/left.png          左走廊灯开（加光叠加层）
    2d/office/light/right.png
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import (TEXTURE, blank, grade, load, overlay_from_diff,
                   overlay_from_mask, save)

## 「门口黑一下」那层黑幕的羽化。跟门板叠加层同一个数 —— 两张要严丝合缝，
## 不然门关着的时候黑幕会从卷帘边上漏出一圈。
BLACK_FEATHER = 1.1

W, H = 2048, 960     # 2026-08-30 从 720 加高（见 art/script/_lib.py 的 SIZES）


def main():
    room = load("office/room")
    base = grade(room, seed=11)
    save(base, "office/room", rgb_only=True)

    black = load("office/blackout")
    # 断电那张本来就快全黑了，别再压暗；颗粒反而要加重
    save(grade(black, tone=0.10, lift=0.006, gain=1.15, sat=0.9,
               vig=0.20, gr=0.040, bl=0.16, seed=23),
         "office/blackout", rgb_only=True)

    for side in ("left", "right"):
        # ---- 门关上：整幅变体 + 门板遮罩
        v = load("office/v_%s_closed" % side)
        m = load("office/m_%s_door" % side)
        lay = overlay_from_mask(grade(v, seed=31), m, feather_px=1.1)
        save(lay, "office/door/%s_closed" % side)
        save(blank(W, H), "office/door/%s_open" % side)

        # ---- 门洞形状的纯黑幕（用户令 2026-09-07：「它来的时候门口会黑一下」）
        #
        # 成年牛来是**顺移**过去的，凭空出现太突兀；门洞先压黑、黑透的那一瞬间
        # 把它摆进去、再淡回来 —— 玩家看到的是"门口一暗，亮起来那儿站了一只"。
        # 动画在 code/toy1.gd 的 `_adult_flash()` 里。
        #
        # **必须用门板那张遮罩，不能在场景里摆一个 ColorRect。** 等距柱状投影下
        # 门洞的上下边是**弯的**（近侧那个下角在 y=754，远侧只到 690），
        # 矩形黑幕会在门框上糊出黑角。用 m_ 那张 alpha 还有一个好处：
        # 它跟卷帘门叠加层是**同一个形状**，门关着时卷帘正好把黑幕整个盖住。
        save(overlay_from_mask(blank(W, H), m, feather_px=BLACK_FEATHER),
             "office/door/%s_black" % side)

        # ---- 走廊灯打开：跟底图 diff 出加光区域
        v = load("office/v_%s_light" % side)
        lay = overlay_from_diff(grade(v, seed=41), base, k=6.5, floor=0.010,
                                feather_px=3.0)
        save(lay, "office/light/%s" % side)

    # 门的 14 帧开合序列是从上面刚生成的 *_closed.png 切出来的，
    # 必须跟着一起重跑，否则动画末帧跟静态关门图对不上
    import gen_door_anim
    gen_door_anim.main()

    print("[post_office] 2d/office/ 已更新")
    for rel in ("office/room.png", "office/blackout.png",
                "office/door/left_closed.png", "office/door/left_open.png",
                "office/light/left.png"):
        p = os.path.join(TEXTURE, rel)
        print("   %-34s %8d B" % (rel, os.path.getsize(p)))


if __name__ == "__main__":
    main()
