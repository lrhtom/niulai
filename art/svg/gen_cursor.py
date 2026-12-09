# -*- coding: utf-8 -*-
"""gen_cursor.py —— 全作的鼠标指针（用户令 2026-09-06）

    python art/svg/gen_cursor.py   ->  2d/ui/cursor/*.png

    「搞一个 png 并且替代原本的鼠标指针材质」

## 为什么要换掉系统那支箭

这游戏整屏都是自己画的：青绿的机内 HUD、琥珀的门牌、锈红的警告。中间浮着一支
**操作系统的白箭头** —— 它跟着用户的桌面主题走（Win11 默认是白底黑边，有人还
开着放大或者反色），既不是这套配色里的东西，也不受我们控制。而这游戏是全屏的
夜戏，白箭头在暗画面上是整屏最亮的一块，眼睛会一直被它拽走。

## 五个形状，同一支箭 + 一枚角标

`Control.mouse_default_cursor_shape` 在这个项目里用到五种：

    ARROW           默认
    POINTING_HAND   所有按钮（门、机位、「?」、强制唤醒…）
    MOVE            地图 / 链表 / 帮助面板左上角那个拖动把手
    FDIAGSIZE       帮助面板右下角那个缩放把手
    FORBIDDEN       门关着时值班室那颗按钮

**只换 ARROW 是不行的**：这游戏鼠标几乎一直压在按钮上，一进按钮就跳回系统的
手形，看着像自制光标坏了。五个一起换才是一套。

五个形状**箭身一模一样**，区别只在右下角那枚小角标 —— 于是：
  · 热点（笔尖）在五种形状里**纹丝不动**，切形状的时候指针不会"跳"一下
  · 角标说的是"按下去会发生什么"，不是"这是另一个光标"

## 怎么画才在这游戏里读得清

画面又暗又花（`dream_view.gdshader` 那层扫描线 + 雪花 + 呼吸变形）。所以：
  1. **箭身填近黑**，不是填白。白箭头在暗画面上是最亮的一块，会盖过 HUD；
     近黑的箭身反而是"挖掉一块"，安静。
  2. **一圈青绿的边**（`INK`）—— 这是全作"机器在看"的颜色，光标从此是这套
     界面的一部分，不是外来物。
  3. 青绿边外面**再包一圈黑**。不包的话，光标划过亮画面（后厨的白瓷砖、
     值班室的灯箱）时青绿会糊进背景里，整支箭消失。
     一黑一青一黑，三层，什么底上都还在。

配色跟 `gen_dream_hud.py` 同一套（青绿 + 一档琥珀 + 一档锈红）。

## 尺寸和热点

48x48，箭身约 40 px 高 —— 比系统默认（32）大一圈。这游戏是 2560x1600 全屏、
HUD 的字号动辄 36~60 px，32 px 的光标在里面细得像根针。

**光标是按屏幕真实像素画的，不跟视口缩放** —— 所以别做太大：1920 的屏上
48 px 已经是系统光标的一倍半了。

热点 = 笔尖 `HOTSPOT`。写在这儿，`code/global.gd` 那边 import 不了 Python，
所以那边**抄了一份同样的数**，改这儿要同时改那边（那边有注释指回来）。
"""

import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(PROJ, "2d", "ui", "cursor")

PX = 48                           # 成品边长
SS = 8                            # 超采样：画 8 倍再缩（斜边多，采样要足）

## 配色。跟 gen_dream_hud.py 同一套。
INK = (128, 240, 216)             # 青绿：箭身的边
HOT = (198, 255, 240)             # 高亮青：角标
WARN = (232, 168, 92)             # 琥珀：只给"能点"那一枚
BAD = (208, 96, 74)               # 锈红：只给"进不去"那一枚
BODY = (8, 18, 20)                # 箭身：近黑
EDGE = (0, 0, 0)                  # 最外面那圈黑

## 笔尖。**五个形状共用**，见文件头。
HOTSPOT = (5, 3)

## 箭身轮廓（48 空间的多边形，从笔尖开始顺时针）。
## 就是最普通的那支箭 —— 光标这东西**不该有创意**：认不出是光标的光标是坏光标。
## 全作的"设计"只体现在配色和那圈边上。
## **箭尾必须够宽**：三层描边是"同一个多边形画三遍、线宽由粗到细"叠出来的，
## 每一侧要吃掉 2.8 个单位（1.3 黑 + 1.5 青）。第一版箭尾只有 5 个单位宽，
## 两侧一描就吃光了 —— 出图是两根细杆，不是一支箭。现在尾宽 10，
## 描完还剩 4.4 的箭身。
ARROW = [
    (5, 3),
    (5, 37.5),
    (13.5, 28.5),
    (19, 43),
    (29, 39),
    (23, 25.5),
    (30.5, 25),
]

## 角标画在这儿（48 空间的圆心 + 半径）。
## 压在箭尾右下 —— 那一块是箭身的"空档"，压上去不挡笔尖、也不挡箭身。
## 往右下角再挪了一点：第一版压在箭尾上，箭身盖住之后"四向箭头"只剩两向。
BADGE_C = (35.5, 35.5)
BADGE_R = 10.5


def _s(p):
    """48 空间 -> 超采样画布空间。"""
    return (p[0] * SS, p[1] * SS)


def canvas():
    im = Image.new("RGBA", (PX * SS, PX * SS), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def arrow(d):
    """三层描边的箭身：黑（外）-> 青（中）-> 近黑（填）。

    PIL 的 `polygon(outline=, width=)` 是**往内**画线的，所以三层是靠
    **同一个多边形画三遍、线宽由粗到细**叠出来的，不是三个不同的多边形。
    """
    pts = [_s(p) for p in ARROW]
    d.polygon(pts, fill=EDGE, outline=EDGE, width=int(2.8 * SS))
    d.polygon(pts, fill=BODY, outline=INK, width=int(1.5 * SS))


def _ring(d, col, w=2.0, r=None):
    r = BADGE_R if r is None else r
    cx, cy = BADGE_C
    box = [_s((cx - r, cy - r)), _s((cx + r, cy + r))]
    box = [box[0][0], box[0][1], box[1][0], box[1][1]]
    # 先描一圈黑，理由同箭身：亮底上不描黑就没了
    d.ellipse(box, outline=EDGE, width=int((w + 1.6) * SS))
    d.ellipse(box, outline=col, width=int(w * SS))


def _line(d, a, b, col, w=2.0):
    d.line([_s(a), _s(b)], fill=EDGE, width=int((w + 1.6) * SS))
    d.line([_s(a), _s(b)], fill=col, width=int(w * SS))


def badge_hand(d):
    """能点：一圈 + 正中一个实心点。**不画手形** —— 一只手挤在 22 px 里
    只会糊成一团肉色；圆环加圆心是"瞄准了、按下去"，跟满屏的准星同一个语汇。"""
    _ring(d, WARN, 2.4)
    cx, cy = BADGE_C
    r = 3.6
    d.ellipse([_s((cx - r, cy - r))[0], _s((cx - r, cy - r))[1],
               _s((cx + r, cy + r))[0], _s((cx + r, cy + r))[1]],
              fill=WARN, outline=EDGE, width=int(1.0 * SS))


def _tri(d, tip, back, wing, col):
    """一个实心小三角（箭头端点）。tip 是尖，back 是尾，wing 是半宽方向。"""
    import math
    dx, dy = tip[0] - back[0], tip[1] - back[1]
    L = math.hypot(dx, dy) or 1.0
    ux, uy = dx / L, dy / L
    px, py = -uy * wing, ux * wing
    pts = [tip, (back[0] + px, back[1] + py), (back[0] - px, back[1] - py)]
    d.polygon([_s(p) for p in pts], fill=col, outline=EDGE, width=int(0.9 * SS))


def badge_move(d):
    """能拖：四向箭头。杆短、头大 —— 22 px 里一根长杆加个小尖读作"一根针"。"""
    cx, cy = BADGE_C
    a = 9.0
    _line(d, (cx - a * 0.62, cy), (cx + a * 0.62, cy), HOT, 2.4)
    _line(d, (cx, cy - a * 0.62), (cx, cy + a * 0.62), HOT, 2.4)
    for tip, back in [((cx - a, cy), (cx - a + 5.0, cy)),
                      ((cx + a, cy), (cx + a - 5.0, cy)),
                      ((cx, cy - a), (cx, cy - a + 5.0)),
                      ((cx, cy + a), (cx, cy + a - 5.0))]:
        _tri(d, tip, back, 4.2, HOT)


def badge_size(d):
    """能缩：一根左上-右下的双头箭。方向跟把手所在的角（右下）对得上。

    第一版两个尖太小，整枚读作一支铅笔 —— 双头箭全靠**两头的三角比杆粗**
    才认得出是"箭"而不是"线"。"""
    cx, cy = BADGE_C
    a = 8.0
    _line(d, (cx - a * 0.45, cy - a * 0.45), (cx + a * 0.45, cy + a * 0.45), HOT, 2.4)
    _tri(d, (cx - a, cy - a), (cx - a + 4.4, cy - a + 4.4), 4.2, HOT)
    _tri(d, (cx + a, cy + a), (cx + a - 4.4, cy + a - 4.4), 4.2, HOT)


def badge_no(d):
    """进不去：一圈加一道斜杠，锈红。全作"别过去"就是这个色。"""
    _ring(d, BAD, 2.4)
    cx, cy = BADGE_C
    a = BADGE_R * 0.62
    _line(d, (cx - a, cy + a), (cx + a, cy - a), BAD, 2.4)


def badge_text(d):
    """能输入：一枚 I 形梁（上下横 + 中间一竖）。

    **仍然是"箭身 + 角标"，不是一支真的 I 形光标**（用户令 2026-09-08
    「输入玩家名字的时候应该有输入指针提示」）。

    真 I 形光标的笔尖在**正中**，而这一套六个形状的热点全钉在 (5, 3) 的箭尖上
    —— 换一个热点，鼠标一进输入框指针就会"跳"一下，正是这套自绘光标
    当初统一热点要避免的事（见 memory/custom-mouse-cursor）。
    而且这游戏里输入框只有取名字这一个，为它破掉全局不变量不划算。

    所以照 hand / move / size / no 的路子：箭身不动，右下角换一枚角标。
    颜色用 HOT（高亮青），跟 move 一档 —— 它跟 hand 那枚琥珀色是两回事：
    琥珀是"能点"，青是"能操作"。
    """
    cx, cy = BADGE_C
    h = 8.2                        # 竖梁半高
    w = 5.0                        # 上下横梁半宽
    _line(d, (cx, cy - h), (cx, cy + h), HOT, 2.4)
    _line(d, (cx - w, cy - h), (cx + w, cy - h), HOT, 2.4)
    _line(d, (cx - w, cy + h), (cx + w, cy + h), HOT, 2.4)


SHAPES = [
    ("cur_arrow", None),
    ("cur_hand", badge_hand),
    ("cur_move", badge_move),
    ("cur_size", badge_size),
    ("cur_no", badge_no),
    ("cur_text", badge_text),
]


def main():
    os.makedirs(OUT, exist_ok=True)
    print("[cursor] %dx%d  热点 %s" % (PX, PX, HOTSPOT))
    for name, badge in SHAPES:
        im, d = canvas()
        # **角标先画、箭身后画** —— 角标压在箭尾右下，两者有一点点重叠，
        # 箭身盖住角标才对（光标的主体永远是那支箭）。
        if badge is not None:
            badge(d)
        arrow(d)
        p = os.path.join(OUT, name + ".png")
        im.resize((PX, PX), Image.LANCZOS).save(p)
        print("   %-12s -> %s" % (name + ".png", os.path.relpath(p, PROJ)))


if __name__ == "__main__":
    main()
