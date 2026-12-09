"""
gen_custom_night.py —— 自定义夜晚（CUSTOM NIGHT）

产出：
    2d/screen/custom_night.png                        2560x1600  底图（**一个字都不烤，除了大标题**）
    2d/ui/button/cn_{minus,plus}_{normal,hover}.png   80x80      每行的 -/+
    2d/ui/button/cn_{back,all20,start}_{normal,hover}.png  680x130  底下三颗（**空底板**）

**只画不会变的东西。** 这一屏的文字**全部**是 custom_night.tscn 里的 Label：
五个名字、五个数字、副标题、页脚提示、三颗按钮的字。它们走 `tr()` 双语，
字体由 code/i18n.gd 按 locale 给（英文 term5x7.fnt@56 / 中文 cjk.ttf@96）。
这里给它们留的是凹槽、卡片外框和空按钮板。

版面语言跟标题屏 / 结算屏一套（gen_gameover 的 frame / 配色），
三屏看着像同一台终端的三个界面。

坐标是**这里算、这里打印**的：跑完会把每一行的槽位坐标和每个 Label 的框印出来，
custom_night.tscn 直接照抄。改了版面就重跑一遍再抄，别两头手对。

跑：
    python art/svg/gen_custom_night.py

================================================================================
2026-08-29 大改：**整屏为中文重排 + 剩下的烤字全部搬成 Label**
================================================================================

## 1. 为什么卡片必须加高

Godot 的 Label 垂直居中是**按行高居中**，而两套字的行高差 1.5 倍：

    term5x7.fnt @56 : ascent 56 + descent 8  = 行高 64，字形墨迹 = 行顶 +0  .. +56
    cjk.ttf     @96 : ascent 80 + descent 16 = 行高 96，汉字墨迹 = 行顶 +8  .. +96
                                                        数字墨迹 = 行顶 +16 .. +80

旧版名字框是 56 高（654..710），英文塞得下（墨迹 650..706），
中文一行汉字的墨迹却是 **642..730 —— 88 px 高**，直接盖住底下 714 起的数字槽，
连加减按钮（716..796）都压住了。**这不是 bug，是 CJK 天生比 5x7 拉丁字模高。**

**不许缩字号**：56↔96 是全项目定死的配对档（cjk 原生 12px，96/12 = 8 =
term5x7 导出时的 SCALE，两者 ASCII 步进都是 48px），改了会跟标题屏 / 帮助页 /
设置页全部对不齐。

先量了"光靠代码调框够不够"：头像槽底 646 到中文数字墨迹顶 724 之间只有 **78 px**，
而中文名字墨迹要 88 px —— **物理上就腾不出来**，所以只能加高卡片重出底图。

新的卡内节奏（相对卡片顶边，见下面 PAD_TOP / PORT / NAME_* / NUM_* 那几个常量）：

    10    留白
    180   头像槽                       （旧版 200，缩 20 px 换出名字要的高度）
    ~10   缝
    96    名字**行框**（中文墨迹落在 +8..+96，正好占满这一段）
    ~10   缝
    84    数字槽（中文数字墨迹 64 px，上下各余 10 px）
    10    留白
    ---
    392   CARD_H（旧版 370）

## 2. 剩下三处烤字搬成 Label

- 副标题 `SET EACH ANIMATRONIC 1 TO 20` -> Label `sub`，key `CN_SUBHEAD`
- 页脚提示 `1 - BARELY MOVES ... 20 - ...` -> Label `hint`，key `CN_HINT`
- 三颗按钮的 `BACK` / `ALL 20` / `START NIGHT` -> 每颗按钮里挂一个 Label，
  key `CN_BACK` / `CN_ALL20` / `CN_START`

副标题和提示原来是 px=5 / px=3 的小字（35 / 21 px 高）。搬成 Label 之后
**只能是 56（英）/ 96（中）**，因为 term5x7.fnt 是位图字，font_size 只有 56 的
整数倍不糊。所以这两行会明显变大 —— 版面按 96 的行框重新分配过了，不是漏算。

## 3. 三颗按钮为什么从 560 加宽到 680

`gen_gameover.button()` 那套 560 宽的板子，两条导光带之间净宽只有 516 px，
而 "START NIGHT" 11 个字符在 font_size 56 下墨迹就有 **520 px** —— 字装都装不下，
更别说留白。（原来能塞是因为字是烤进去的，用的是 px=6 的小字。）

所以这里跟标题屏一样：**自己出一块 680 宽的空底板**（button_plate），
导光带外移到 8，净宽 652 px；最长的英文 "START NIGHT" 墨迹 520，左右各余 66 px，
达标（2026-08-29 用户令：文字左右至少留 40 px）。

**没有改 gen_gameover.py** —— 那个文件在这次的改动范围外，而且结算屏那颗
MAIN MENU 的字还是烤的，560 装得下，不该被牵连。
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import text, tw          # noqa: E402  复用那套 5x7 点阵字
import gen_gameover as G              # noqa: E402

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "screen", "custom_night.png")
BTN_DIR = os.path.join(PROJ, "2d", "ui", "button")
W, H = G.W, G.H                       # 2560x1600

# ============================================================================
#  字体度量 —— 下面所有版面数都是从这几个数推出来的，别手改推导结果
# ============================================================================
## Godot 的 Label 在 `vertical_alignment = CENTER` 下的排版模型：
##     行顶 = 框顶 + (框高 - 行高) / 2
##     基线 = 行顶 + ascent
## 两套字在各自的配对档下：
EN_LINE, EN_ASC = 64, 56              # term5x7.fnt @56（.fnt 里 lineHeight=64 base=56）
ZH_LINE, ZH_ASC = 96, 80              # cjk.ttf @96（实测 ascent 80 / descent 16）
## 墨迹相对**行顶**的范围（实测，PIL 直接量 cjk.ttf 的 getbbox）：
ZH_HAN_INK = (8, 96)                  # 汉字：吃满整个行框，还压到 descent 里
ZH_NUM_INK = (16, 80)                 # 半角数字：坐在基线上，64 px 高
EN_INK = (0, 56)                       # 点阵字没有下伸部，yoffset=0

## 一个字符的水平步进。**两套字在配对档下 ASCII 步进都是 48**，
## 所以英文文案换成中文之后左右不会突然跳一格。汉字是全角 96。
ADV_ASCII = 48
ADV_HAN = 96


def ink_v(rect_top, rect_h, kind):
    """某个 Label 的**墨迹**上下边（不是控件框）。kind: en / zh_han / zh_num。

    自检表和场景坐标都用它算 —— 版面挤不挤要看墨迹，看控件框会得出错的结论
    （中文行高 96 比 56 的框还高，框根本框不住它）。
    """
    if kind == "en":
        o = (rect_h - EN_LINE) / 2.0
        return (rect_top + o + EN_INK[0], rect_top + o + EN_INK[1])
    o = (rect_h - ZH_LINE) / 2.0
    lo, hi = ZH_HAN_INK if kind == "zh_han" else ZH_NUM_INK
    return (rect_top + o + lo, rect_top + o + hi)


def ink_w(s, cjk=False):
    """一行字的墨迹宽度。最后一个字后面那 8 px（点阵字的字间隙）不算进去。"""
    if not cjk:
        return len(s) * ADV_ASCII - 8
    return sum(ADV_HAN if ord(c) > 0x2E7F else ADV_ASCII for c in s)


# ============================================================================
#  版面
# ============================================================================
TITLE = "CUSTOM NIGHT"
TITLE_PX = 16                         # 12 字 x 16 => 1136x112
## **大标题仍然是烤进底图的**：这一轮只搬了副标题 / 页脚 / 三颗按钮的字
## （用户列的就是这三处）。标题要搬得连 gen_title 的 HUILAI 一起搬，另开一轮。
TITLE_Y = 140                         # 140..252

RULE1_Y = 276

## 副标题 Label `sub` 的框。**整幅宽 + 水平居中**，所以中英两种长度都不用改框。
## 高度取 96 = 中文一行的行高：中文墨迹正好落在 298+8 .. 298+96 = 306..394。
SUB_Y, SUB_H = 298, ZH_LINE

## 五行。key 要跟 Global 里的变量名对上（custom_night.gd 照这个顺序读写）。
## 中间那一列是**英文文案，只用来跑自检**；真正显示的文字走 i18n/ui.csv 的
## CN_NIULAI / CN_LEOPARD / ... 由 Label 出，改文案改那边，不用回来重跑。
ROWS = [
    ("niulai",  "NIULAI",      "toy1_speed"),
    ("cats",    "LEOPARD",     "cats_speed"),
    ("wolf",    "WOLF",        "wolf_speed"),
    ("cow",     "LIULAI MA",   "mama_speed"),
    ("snack",   "SNAKE",       "snack_speed"),
    # 2026-09-05 用户令：加牛来爸。**没买的时候这张卡是锁着的**
    # （名字和头像都显示问号、加减键点不动）—— 那是运行时的事，
    # 底图这边照常画第六个凹槽，跟另外五个一模一样。
    ("papa",    "NIULAI PAPA", "papa_speed"),
]

## ---- 版式：**上 3 下 2 的卡片阵**（2026-08-28 用户令）----
## 每张卡从上到下是：头像 / 名字 / 难度。名字和难度是场景里的 Label，
## 头像是 Sprite2D，这里只画卡片外框和两个凹槽。
## 2026-09-05：加了牛来爸之后从 [3,2] 变成 [3,3] —— 六张正好排满两行，
## 而且下面那行不再是"两张居中、左右空一块"，版面反而比五张时齐整。
## `card_centers()` 每行各自居中，所以这一改不用动别的坐标。
GRID = [3, 3]                         # 两行各 3 张
## 2026-08-28：卡片从 420 加宽到 460。**是被文案逼的** ——
## "LIULAI MA" 9 个字符在 font_size 56 下是 424 px，420 宽的卡片左右各越界 2 px，
## 正好压在卡片边框上。加到 460 之后两边各留 18 px。
## 中文最长的是"牛来妈" 3 个全角 = 288 px，宽度上完全不紧张。
CARD_W = 460
COL_GAP = 180                         # 卡与卡的水平间距
ROW_GAP = 16                          # 上下两行卡片的间距

## ---- 卡内的纵向节奏（都相对卡片顶边）----
## **这一段是这次改动的核心**，每个数的来历见文件头第 1 节。
PAD_TOP = 10
PORT = 180                            # 头像见方（旧版 200，缩 20 换名字的高度）
PORT_CY = PAD_TOP + PORT // 2         # 头像中心 = 100

## 名字 Label 的框：高度就是中文一行的行高，中文墨迹刚好占满它。
## 顶边 = 头像槽底 + 缝。缝取 2 是因为**中文墨迹自己还在框内缩了 8 px**
## （ZH_HAN_INK 从 +8 起），所以视觉上的缝是 2 + 8 = 10 px。
NAME_TOP = PAD_TOP + PORT + 2         # 192
NAME_H = ZH_LINE                      # 96
NAME_CY = NAME_TOP + NAME_H // 2      # 240

## 难度槽：顶边 = 名字墨迹底 + 10。中文数字墨迹 64 px 高，槽 84 高，上下各余 10。
NUM_TOP = NAME_TOP + NAME_H + 10      # 298
NUM_H = 84                            # **凹槽**的高度
NUM_CY = NUM_TOP + NUM_H // 2         # 340
NUM_W = 200                           # 数字 Label / 凹槽的宽度

## 数字 **Label 的框**。跟凹槽同心，但高度必须是 96 而不是槽的 84。
##
## **踩过的坑（2026-08-29 实测）**：Godot 的 Control 会被撑到
## `get_combined_minimum_size()`，而 Label 的最小高度就是**一行的行高**。
## 框写 84 高的话，中文档（行高 96）下引擎会把它**从顶边往下撑到 96**，
## `vertical_alignment = CENTER` 等于白设 —— 中文数字比英文数字低一截，
## 而且框底会捅出卡片外框 2 px。
##
## 框高 = 行高 96 之后：中文那档框刚好等于行高（不再被撑），
## 中英两版的数字墨迹**顶边完全对齐**（都在槽顶 +10），槽里上下各余 10 px。
NUMLAB_H = ZH_LINE                    # 96
NUMLAB_TOP = NUM_CY - NUMLAB_H // 2   # 292

BTN_S = 80                            # -/+ 按钮边长
BTN_DX = 130                          # -/+ 相对卡片中心的水平偏移

PAD_BOT = 10
CARD_H = NUM_TOP + NUM_H + PAD_BOT    # 392

## 两行卡片的**顶边**。往回算的：第二行底边要落在 1210（给底下的横线 / 按钮 /
## 提示行留够位置，见文件头），所以 ROW_TOP[1] = 1210 - CARD_H。
ROW_TOP = [410, 410 + CARD_H + ROW_GAP]        # [410, 818]

RULE2_Y = 1232

## ---- 底下三颗按钮 ----
## 680 宽的空底板，理由见文件头第 3 节。三颗并排，间距 740 => 缝 60 px；
## 外沿落在 200 和 2360，还在外框（inset 82 的内线）里面，两边各余 118 px。
CN_BTN_W, CN_BTN_H = 680, G.BTN_H     # 680x130
BTN_GAP = 740
BTN_Y = 1252                          # 三颗按钮的**顶边**
BACK_X = W // 2 - BTN_GAP             # 540
ALL20_X = W // 2                      # 1280
START_X = W // 2 + BTN_GAP            # 2020
STRIP_X = 8                           # 导光带左边界；右边对称
STRIP_W = 6                           # 导光带宽度
## 两条导光带之间的净宽 —— Label 的字必须落在这里面，且左右各 >= 40 px
CLEAR_W = CN_BTN_W - 2 * (STRIP_X + STRIP_W)   # 652

## 页脚提示 Label `hint` 的框。跟副标题一样：整幅宽 + 水平居中 + 96 高。
HINT_Y, HINT_H = 1402, ZH_LINE        # 中文墨迹 1410..1498，离内框线 1517 还有 19 px

PORT_DIR = os.path.join(PROJ, "2d", "ui", "portrait")
RENDER_DIR = os.path.join(PROJ, "art", "render", "icon")


def card_centers():
    """每张卡的中心 x 和顶边 y，按 GRID 排。**每行各自居中**，
    所以下面那行 2 张不会贴着左边，而是对称落在中间。"""
    out = []
    i = 0
    for r, n in enumerate(GRID):
        span = n * CARD_W + (n - 1) * COL_GAP
        x0 = (W - span) // 2
        for c in range(n):
            out.append((ROWS[i][0], x0 + c * (CARD_W + COL_GAP) + CARD_W // 2,
                        ROW_TOP[r]))
            i += 1
    return out


## 难度范围 0…20（2026-08-29 用户令，推翻了 8-28 那条"下限是 1"）。
## 0 = 这只整晚不动；五只的 AI 入口都在 `if speed > 0` 里，所以是安全的空档。
##
## **这两个数现在只管代码那一侧**（custom_night.gd 的 DIFF_MIN/MAX）——
## 本文件已经不用它们画任何东西了，留着是为了让两边一眼能对上。
## 屏幕上那两行提示（"SET EACH ANIMATRONIC 0 TO 20" / "0 - NEVER MOVES ..."）
## 在 i18n/ui.csv 的 CN_SUBHEAD / CN_HINT，里面的 0 和 20 是**写死的字面量**
## —— 改这里的范围要连那两条译文一起改（中英两列都要）。
DIFF_MIN, DIFF_MAX = 0, 20


def bg():
    """底：跟结算屏同一张渐变 + 扫描线，不另起一套。

    转成 RGBA —— G.bg() 出的是 RGB，而 _glow 要走 alpha_composite。
    """
    return G.bg().convert("RGBA")


def _glow(img, draw_fn, blur, amount):
    """把某一笔先画在空层上糊开当辉光，再把原笔画叠回去。
    跟 gen_title 里那个同名函数一样 —— 点阵字本身很硬，不加这层像贴纸。"""
    lay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(lay))
    lay = lay.filter(ImageFilter.GaussianBlur(blur))
    lay.putalpha(lay.getchannel("A").point(lambda a: int(a * amount)))
    return Image.alpha_composite(img, lay)


def slot(d, cx, cy, w, h):
    """内凹的方框。**里面什么都不画** —— 头像是 Sprite2D、数字是 Label。"""
    x0, y0, x1, y1 = cx - w // 2, cy - h // 2, cx + w // 2, cy + h // 2
    d.rounded_rectangle([x0, y0, x1, y1], radius=8, fill=(7, 10, 13),
                        outline=G.HAIR)
    # 上/左两条压暗 = 凹进去
    d.line([(x0 + 2, y0 + 2), (x1 - 2, y0 + 2)], fill=(18, 30, 33))
    d.line([(x0 + 2, y0 + 2), (x0 + 2, y1 - 2)], fill=(18, 30, 33))


def card(d, cx, top):
    """一张卡的外框。四角切一小段亮色，跟整屏那个大外框（G.frame）同一种语言。"""
    x0, y0 = cx - CARD_W // 2, top
    x1, y1 = cx + CARD_W // 2, top + CARD_H
    d.rounded_rectangle([x0, y0, x1, y1], radius=12, outline=G.HAIR)
    c = 34
    for px, py, dx, dy in ((x0, y0, 1, 1), (x1, y0, -1, 1),
                           (x0, y1, 1, -1), (x1, y1, -1, -1)):
        d.line([(px, py), (px + dx * c, py)], fill=G.KEY)
        d.line([(px, py), (px, py + dy * c)], fill=G.KEY)


def small_button(glyph, hover=False):
    """每行那两颗 -/+。跟 G.button 同一套外观，只是方的、里面是一个符号。"""
    ss = 3
    edge = G.KEY if hover else (120, 176, 182)
    ink = (255, 214, 150) if hover else G.INK
    bg_c = (44, 28, 16) if hover else (14, 19, 22)
    big = Image.new("RGBA", (BTN_S * ss, BTN_S * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([2 * ss, 2 * ss, (BTN_S - 3) * ss, (BTN_S - 3) * ss],
                        radius=10 * ss, fill=bg_c, outline=edge, width=3 * ss)
    img = big.resize((BTN_S, BTN_S), Image.LANCZOS)
    if hover:
        img = Image.alpha_composite(
            img.filter(ImageFilter.GaussianBlur(4.0)), img)
    d = ImageDraw.Draw(img)
    # 符号是画出来的，不走点阵字：'-' 和 '+' 在 5x7 字模里又细又偏，
    # 而这两颗按钮是全屏最常点的东西，要一眼看清。
    cx = cy = BTN_S // 2
    ln, th = 30, 6
    d.rectangle([cx - ln // 2, cy - th // 2, cx + ln // 2, cy + th // 2],
                fill=ink)
    if glyph == "+":
        d.rectangle([cx - th // 2, cy - ln // 2, cx + th // 2, cy + ln // 2],
                    fill=ink)
    return img


def button_plate(hover=False):
    """底下三颗那种**空底板**（680x130，不画字）。字在 Label 上，理由见文件头第 3 节。

    画法跟 gen_title.button_plate 一模一样（配色常量都从 G 取），
    所以标题屏和这一屏的按钮看着还是同一套系统。
    """
    ss = 3                             # 3 倍超采样再缩，圆角才不会有锯齿
    edge = G.KEY if hover else (120, 176, 182)
    bg_c = (44, 28, 16) if hover else (14, 19, 22)
    big = Image.new("RGBA", (CN_BTN_W * ss, CN_BTN_H * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([2 * ss, 2 * ss,
                         (CN_BTN_W - 3) * ss, (CN_BTN_H - 3) * ss],
                        radius=10 * ss, fill=bg_c, outline=edge, width=3 * ss)
    for x in (STRIP_X, CN_BTN_W - STRIP_X - STRIP_W):
        d.rounded_rectangle([x * ss, 26 * ss,
                             (x + STRIP_W) * ss, (CN_BTN_H - 26) * ss],
                            radius=3 * ss, fill=edge)
    img = big.resize((CN_BTN_W, CN_BTN_H), Image.LANCZOS)
    if hover:
        # hover 态整块糊一层再叠回自己 —— 边框和导光带就带上一圈辉光
        img = Image.alpha_composite(
            img.filter(ImageFilter.GaussianBlur(4.0)), img)
    return img


def portraits():
    """art/render/icon/portrait_<who>.png -> 2d/ui/portrait/<who>.png

    **裁到 alpha 包围盒再等比装进 PORT 见方**。不裁的话五张的取景各不相同
    （蛇是退到 2.6 倍距离渲的，本体只占画幅一小块），并排放会一大一小、
    左右还不对齐；裁完再装，五张在卡片里的视觉重量才一致。
    """
    os.makedirs(PORT_DIR, exist_ok=True)
    for key, _label, _g in ROWS:
        src = os.path.join(RENDER_DIR, "portrait_%s.png" % key)
        if not os.path.exists(src):
            print("  [%s] 头像还没渲，跳过（headless.py -- icon portrait %s）"
                  % (key, key))
            continue
        im = Image.open(src).convert("RGBA")
        bb = im.getbbox()
        if bb:
            im = im.crop(bb)
        k = min((PORT - 16) / im.width, (PORT - 16) / im.height)
        im = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))),
                       Image.LANCZOS)
        out = Image.new("RGBA", (PORT, PORT), (0, 0, 0, 0))
        out.paste(im, ((PORT - im.width) // 2, (PORT - im.height) // 2), im)
        p = os.path.join(PORT_DIR, "%s.png" % key)
        out.save(p)
        print("  [%s] 头像 -> 2d/ui/portrait/%s.png  %dx%d" % (key, key,
                                                             PORT, PORT))


# ============================================================================
#  自检 —— 跑完打一张表，一眼看出中英两种语言挤不挤
# ============================================================================
## 每条：[Label 名, 框顶, 框高, 框宽, 英文文案, 中文文案, 墨迹种类]
## 文案要跟 i18n/ui.csv 里那两列**一字不差**，不然自检的是个假版面。
CHECK_TEXT = [
    ("sub", SUB_Y, SUB_H, W,
     "SET EACH ANIMATRONIC 1 TO 20", "把每只玩偶设成 1 到 20", "zh_han"),
    ("hint", HINT_Y, HINT_H, W,
     "1 - BARELY MOVES    20 - AS FAST AS IT GETS",
     "1 - 几乎不动    20 - 快到极限", "zh_han"),
    ("back/label", BTN_Y, CN_BTN_H, CLEAR_W, "BACK", "返回", "zh_han"),
    ("all20/label", BTN_Y, CN_BTN_H, CLEAR_W, "ALL 20", "全部 20", "zh_han"),
    ("start/label", BTN_Y, CN_BTN_H, CLEAR_W,
     "START NIGHT", "开始夜班", "zh_han"),
]


def selfcheck():
    print("  ---- Label 自检（框宽 / 墨迹宽 / 左右留白，门槛 40 px）----")
    for name, top, h, boxw, en, zh, _kind in CHECK_TEXT:
        we, wz = ink_w(en), ink_w(zh, cjk=True)
        pe, pz = (boxw - we) // 2, (boxw - wz) // 2
        flag = "OK" if min(pe, pz) >= 40 else "!! 留白不够"
        print("    %-12s 框 %4d   en %4d px 余 %4d   zh %4d px 余 %4d   %s"
              % (name, boxw, we, pe, wz, pz, flag))
    print("  ---- 纵向墨迹（卡内，相对卡片顶边）----")
    for kind, label in (("en", "英文"), ("zh_han", "中文")):
        n0, n1 = ink_v(NAME_TOP, NAME_H, kind)
        d0, d1 = ink_v(NUMLAB_TOP, NUMLAB_H,
                       "en" if kind == "en" else "zh_num")
        print("    %s  头像槽 %d..%d | 名字墨迹 %.0f..%.0f | 数字槽 %d..%d "
              "(墨迹 %.0f..%.0f) | 卡底 %d"
              % (label, PAD_TOP, PAD_TOP + PORT, n0, n1,
                 NUM_TOP, NUM_TOP + NUM_H, d0, d1, CARD_H))
        assert n0 >= PAD_TOP + PORT, "%s 名字压到头像槽了" % label
        assert n1 <= NUM_TOP, "%s 名字压到数字槽了" % label
        assert d0 >= NUM_TOP and d1 <= NUM_TOP + NUM_H, "%s 数字溢出槽" % label
        # Label 的**框**（不只是墨迹）也得整个待在卡片里 —— 中文档下框高就是
        # 行高 96，框捅出卡片外框的话，以后谁把 clip_text 打开就会切字。
        assert NUMLAB_TOP + NUMLAB_H <= CARD_H, "数字 Label 的框捅出卡片"
    print("  ---- 纵向墨迹（整屏）----")
    for kind, label in (("en", "英文"), ("zh_han", "中文")):
        s0, s1 = ink_v(SUB_Y, SUB_H, kind)
        h0, h1 = ink_v(HINT_Y, HINT_H, kind)
        print("    %s  标题 %d..%d | 横线 %d | 副标题墨迹 %.0f..%.0f | "
              "卡片 %d..%d | 横线 %d | 按钮 %d..%d | 提示墨迹 %.0f..%.0f | "
              "内框线 %d"
              % (label, TITLE_Y, TITLE_Y + TITLE_PX * 7, RULE1_Y, s0, s1,
                 ROW_TOP[0], ROW_TOP[1] + CARD_H, RULE2_Y,
                 BTN_Y, BTN_Y + CN_BTN_H, h0, h1, H - 1 - 82))
        assert s0 > RULE1_Y, "%s 副标题压到上横线" % label
        assert s1 < ROW_TOP[0], "%s 副标题压到第一行卡片" % label
        assert ROW_TOP[1] + CARD_H < RULE2_Y, "卡片压到下横线"
        assert h0 > BTN_Y + CN_BTN_H, "%s 提示压到按钮" % label
        assert h1 < H - 1 - 82, "%s 提示压到内框线" % label


def main():
    img = bg()
    img = _glow(img, lambda d: text(d, TITLE, W / 2, TITLE_Y, px=TITLE_PX,
                                    col=G.KEY, anchor="center"), 22, 0.55)
    d = ImageDraw.Draw(img)
    G.frame(d)
    text(d, TITLE, W / 2, TITLE_Y, px=TITLE_PX, col=G.KEY, anchor="center")

    # 两条分隔线之间的所有字**一个都不烤**（2026-08-29 用户令「任何界面文字
    # 都必须是 Label + tr()」）：副标题、五个名字、五个数字、页脚提示、
    # 三颗按钮的字，全在 custom_night.tscn 里。这里只画不会变的：
    # 卡片外框、头像凹槽、难度凹槽、两条横线。
    d.line([(G.COL_K - 130, RULE1_Y), (W - G.COL_K + 130, RULE1_Y)],
           fill=G.HAIR)

    rows_out = []
    for (key, cx, top) in card_centers():
        card(d, cx, top)
        slot(d, cx, top + PORT_CY, PORT, PORT)
        slot(d, cx, top + NUM_CY, NUM_W, NUM_H)
        rows_out.append((key, cx, top))

    d.line([(G.COL_K - 130, RULE2_Y), (W - G.COL_K + 130, RULE2_Y)],
           fill=G.HAIR)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT)
    print("[gen_custom_night] %s  %dx%d  %.0f KB  （标题 %d px 宽，**只烤标题**）"
          % (OUT, W, H, os.path.getsize(OUT) / 1024,
             tw(TITLE, TITLE_PX, 1)))

    os.makedirs(BTN_DIR, exist_ok=True)
    for glyph, name in (("-", "minus"), ("+", "plus")):
        for hov in (False, True):
            small_button(glyph, hov).save(os.path.join(
                BTN_DIR, "cn_%s_%s.png" % (name, "hover" if hov else "normal")))
    for name in ("back", "all20", "start"):
        for hov in (False, True):
            button_plate(hov).save(os.path.join(
                BTN_DIR, "cn_%s_%s.png" % (name, "hover" if hov else "normal")))
    print("  按钮 cn_{minus,plus}_*.png %dx%d   "
          "cn_{back,all20,start}_*.png %dx%d（**空底板，不含文字**）"
          % (BTN_S, BTN_S, CN_BTN_W, CN_BTN_H))

    # ---- 把坐标印出来给 custom_night.tscn 抄。**别手对**：改了上面的常量
    #      这里的数字会跟着变，场景里照抄就永远对得上。
    portraits()
    print("  卡片槽位（Sprite2D 用 centered=true 填 position；Label 填 offset）：")
    for key, cx, top in rows_out:
        print("    %-7s face pos (%d, %d)   %s_name %d..%d, %d..%d   "
              "%s_num %d..%d, %d..%d   minus %d..%d, %d..%d   "
              "plus %d..%d, %d..%d"
              % (key, cx, top + PORT_CY,
                 key, cx - CARD_W // 2 + 10, cx + CARD_W // 2 - 10,
                 top + NAME_TOP, top + NAME_TOP + NAME_H,
                 key, cx - NUM_W // 2, cx + NUM_W // 2,
                 top + NUMLAB_TOP, top + NUMLAB_TOP + NUMLAB_H,
                 cx - BTN_DX - BTN_S // 2, cx - BTN_DX + BTN_S // 2,
                 top + NUM_CY - BTN_S // 2, top + NUM_CY + BTN_S // 2,
                 cx + BTN_DX - BTN_S // 2, cx + BTN_DX + BTN_S // 2,
                 top + NUM_CY - BTN_S // 2, top + NUM_CY + BTN_S // 2))
    print("    %-7s 0..%d, %d..%d" % ("sub", W, SUB_Y, SUB_Y + SUB_H))
    print("    %-7s 0..%d, %d..%d" % ("hint", W, HINT_Y, HINT_Y + HINT_H))
    for name, cx in (("back", BACK_X), ("all20", ALL20_X), ("start", START_X)):
        print("    %-7s rect %d..%d, %d..%d   （里面挂 label，铺满，"
              "mouse_filter = 2）"
              % (name, cx - CN_BTN_W // 2, cx + CN_BTN_W // 2,
                 BTN_Y, BTN_Y + CN_BTN_H))
    selfcheck()


if __name__ == "__main__":
    main()
