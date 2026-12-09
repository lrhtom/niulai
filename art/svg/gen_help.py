"""
gen_help.py —— 标题屏那本可翻页的 HOW TO PLAY，**只出版面，不出一个字**

产出：
    2d/screen/help_1.png … help_6.png            2360x1500  六页底板
    2d/ui/button/hp_{prev,next}_{normal,hover}.png  120x120  翻页箭头

## 2026-08-29：文字全部搬到 Label，这个脚本只画"空的版面"

用户令：**任何界面文字都必须是 Label 节点 + 走 tr() 双语，不许烤进 PNG**。
所以这一版把标题、正文、左栏小标题、页码、页脚提示**全部删掉**，PNG 里只剩
边框 / 内描边 / 两条横线 / 头像凹槽 / 头像本身。文案在 i18n/ui.csv，
摆位在 start.tscn 的 help_layer/text/*，翻页赋值在 code/start.gd 的 _show_page()。

**页码也不再烤了**（旧版是 "PAGE n / 6" 画进图里、脚本只换贴图）。
现在六张图的差别**只剩右上角那张头像** —— 第 1 页没有头像，2~6 页各一张。

## 版面为什么从 1800x1020 涨到 2360x1500

搬成 Label 之后字号被 i18n 那套配对档锁死了：英文 term5x7 只能用 56 的整数倍、
中文 cjk.ttf 必须配 96（96/12=8 = term5x7 的 SCALE，两边 ASCII 步进都是 48px）。
**中文一个汉字 96px 高**，而旧版正文是 px=6 的点阵字、字高才 42、行距 54 ——
按 96 重排，旧版那十几行直接溢出到画外。

于是：行距 54 → **112**，正文 8 行封顶，版面跟着长到 2360x1500
（视口 2560x1600，居中之后四周各剩 100 / 50 px）。
**别再把行距往回压** —— 压到 96 以下中文两行会粘在一起。

## 留白（2026-08-29 用户令：文字不许贴边）

正文区左右各留 **120 px** 净空（要求 ≥60）、标题顶边和页脚底边各留 **40 px**
（要求 ≥40）。这三个数写在 MARGIN_X / 标题框 / 页脚框里，
`main()` 跑完会把实测的"文字盒宽 / 可用净宽 / 留白"打出来对账。

## 头像哪来的

跟自定义夜晚那五张卡同源：art/render/icon/portrait_<who>.png（512x512，
build_icon.portraits() 渲的）。这里**重新裁装**成 300x300，不复用
2d/ui/portrait/ 那批 200x200 的 —— 那是给卡片用的尺寸，放到 2360 宽的
浮层上会糊。裁法一样：裁到 alpha 包围盒再等比装进方框，五张视觉重量才一致。

## 这个脚本现在最重要的活：**替 Label 量宽度**

Label 不会自动换行也不会自动缩字（开了 autowrap 会串到下一行去压别人），
文案排不下的唯一表现就是**糊出框外**。所以 main() 会读 i18n/ui.csv，
按 en / zh_CN 两套字宽把六页每一行量一遍，超限的整行打出来。
右上角有头像的那几行**净宽更窄**（要给头像让路），限宽单独算。

**PAGE_KEYS 是 code/start.gd 里 PAGES 那张表的副本**，两处必须同步 ——
真正跑的是 GDScript 那份，这里这份只为了能离线量宽度。改了一边记得改另一边。

跑：
    python art/svg/gen_help.py
"""

import io
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_gameover as G              # noqa: E402

PROJ = r"D:/godot/project/exp"
OUT_DIR = os.path.join(PROJ, "2d", "screen")
BTN_DIR = os.path.join(PROJ, "2d", "ui", "button")
RENDER_DIR = os.path.join(PROJ, "art", "render", "icon")
CSV_PATH = os.path.join(PROJ, "i18n", "ui.csv")

# ---------------------------------------------------------------------------
#  版面常量 —— **必须跟 start.tscn 的 help_layer/text/* 和 code/start.gd 一致**
#
#  贴图是 Sprite2D（centered），摆在 (1280, 790)；Label 那一组挂在一个
#  offset = (100, 40)、大小 2360x1500 的 Control 底下，所以下面这些数
#  既是"画到 PNG 上的像素坐标"，也是"Label 在那个 Control 里的局部坐标"。
# ---------------------------------------------------------------------------
W, H = 2360, 1500

MARGIN_X = 120                        # 正文区左右净空（用户令 ≥60）
CONTENT_L = MARGIN_X                  # 120
CONTENT_R = W - MARGIN_X              # 2240

TITLE_TOP = 40                        # 标题框上沿（= 顶边净空，用户令 ≥40）
TITLE_BOT = 252                       # 标题框下沿；中文 192px 竖直居中后上下各余 10
RULE1_Y = 282

BODY_Y = 300                          # 第一行的框顶
LINE_H = 112                          # 行距。中文字高 96，留 16 的行间
SEC_GAP = 20                          # 段与段之间再加这么多
MAX_LINES = 8                         # 一页最多几行正文（超了就撞页脚线）

KEY_W = 320                           # 左栏（小标题）宽；"怎么防" 288 / "DEFEND" 280
TXT_DX = 350                          # 正文列相对正文区左沿的偏移
TXT_X = CONTENT_L + TXT_DX            # 470

FOOT_RULE_Y = 1310
FOOT_TOP = 1340                       # 页脚框上沿（页码 / 提示 / 两颗箭头同一带）
FOOT_H = 120
FOOT_BOT = FOOT_TOP + FOOT_H          # 1460；离底边 40，跟标题顶边对称

PORT = 300                            # 头像见方
PORT_X = 1928                         # 右上角；凹槽右沿 = 2239 ≈ CONTENT_R
PORT_Y = 310
PORT_PAD = 12                         # 头像凹槽比头像大这么多
PORT_GAP = 60                         # 正文离头像凹槽左沿至少留这么远

BTN_S = 120                           # 翻页箭头边长

# 两套字的度量。**这是全脚本最容易被改坏的两个数** ——
# 它们来自 code/i18n.gd 的 56↔96 配对档：term5x7@56 一个 ASCII 步进 48px，
# cjk.ttf@96 一个汉字 96px、一个 ASCII 仍然是 48px（所以中英混排不跳）。
EN_ADV = 48                           # 英文：每个字符的步进
EN_TRAIL = 8                          # 最后一个字后面那段空隙不算墨迹
CJK_ADV = 96                          # 中文：一个汉字 / 全角标点的步进


## ---- 六页的结构（**code/start.gd 里 PAGES 的副本，只为离线量宽**）-------
## 每页：(标题 key, 头像角色 key 或 None, [(左栏小标题 key, [正文行 key...]), ...])
##
## 角色页的标题**复用自定义夜晚那五个 key**（CN_NIULAI 等），
## 不另起 HELP_P2_TITLE —— 同一个角色名在两屏出现，两份译文迟早会走偏。
## 头像位上的特殊值：**画个问号**，不是去 render 目录找 portrait_<key>.png。
## 用一个不可能跟角色 key 撞名的字符串，别用 None —— None 已经表示
## 「这一页没有头像」（第 1 页那种），两件事不一样。
PORT_Q = "__question__"

PAGE_KEYS = [
    ("HELP_P1_TITLE", None, [
        ("HELP_K_GOAL", ["HELP_P1_L1", "HELP_P1_L2"]),
        ("HELP_K_LOOK", ["HELP_P1_L3", "HELP_P1_L4"]),
        ("HELP_K_CAMS", ["HELP_P1_L5", "HELP_P1_L6"]),
        ("HELP_K_DOORS", ["HELP_P1_L7"]),
        ("HELP_K_POWER", ["HELP_P1_L8"]),
    ]),
    ("CN_NIULAI", "niulai", [
        ("HELP_K_THREAT", ["HELP_P2_L1", "HELP_P2_L2"]),
        ("HELP_K_WATCH", ["HELP_P2_L3", "HELP_P2_L4"]),
        ("HELP_K_DEFEND", ["HELP_P2_L5", "HELP_P2_L6", "HELP_P2_L7"]),
        ("HELP_K_IFNOT", ["HELP_P2_L8"]),
    ]),
    ("CN_LEOPARD", "cats", [
        ("HELP_K_THREAT", ["HELP_P3_L1", "HELP_P3_L2"]),
        ("HELP_K_WATCH", ["HELP_P3_L3", "HELP_P3_L4"]),
        ("HELP_K_DEFEND", ["HELP_P3_L5", "HELP_P3_L6"]),
        ("HELP_K_IFNOT", ["HELP_P3_L7"]),
    ]),
    ("CN_WOLF", "wolf", [
        ("HELP_K_THREAT", ["HELP_P4_L1", "HELP_P4_L2"]),
        ("HELP_K_WATCH", ["HELP_P4_L3", "HELP_P4_L4"]),
        ("HELP_K_DEFEND", ["HELP_P4_L5", "HELP_P4_L6"]),
        ("HELP_K_IFNOT", ["HELP_P4_L7"]),
    ]),
    ("CN_LIULAI_MA", "cow", [
        ("HELP_K_THREAT", ["HELP_P5_L1", "HELP_P5_L2"]),
        ("HELP_K_WATCH", ["HELP_P5_L3", "HELP_P5_L4"]),
        ("HELP_K_DEFEND", ["HELP_P5_L5", "HELP_P5_L6", "HELP_P5_L7"]),
        ("HELP_K_IFNOT", ["HELP_P5_L8"]),
    ]),
    ("CN_SNAKE", "snack", [
        ("HELP_K_THREAT", ["HELP_P6_L1", "HELP_P6_L2"]),
        ("HELP_K_WATCH", ["HELP_P6_L3", "HELP_P6_L4"]),
        ("HELP_K_DEFEND", ["HELP_P6_L5", "HELP_P6_L6", "HELP_P6_L7"]),
        ("HELP_K_IFNOT", ["HELP_P6_L8"]),
    ]),
    # 后三页：还没做的东西。头像槽里放问号（见 PORT_Q），
    # 正文除了 agent 牛来那一句之外全是问号 —— 用户令。
    ("CN_PAPA", PORT_Q, [
        ("HELP_K_WHAT", ["HELP_Q"]),
        ("HELP_K_THREAT", ["HELP_Q"]),
    ]),
    ("CN_ADULT", PORT_Q, [
        ("HELP_K_WHAT", ["HELP_Q"]),
        ("HELP_K_THREAT", ["HELP_Q"]),
    ]),
    ("CN_AGENT", PORT_Q, [
        ("HELP_K_WHAT", ["HELP_P9_L1"]),
        ("HELP_K_THREAT", ["HELP_Q"]),
    ]),
]


# ===========================================================================
#  量宽度
# ===========================================================================
def load_csv():
    """i18n/ui.csv -> {key: (en, zh_CN)}。手写解析而不是 csv 模块：
    这张表约定**字段里不许出现半角逗号**（中文一律用全角 ，），
    所以 split(",", 2) 就够，还能顺手把"谁偷偷加了逗号"暴露出来。"""
    out = {}
    with io.open(CSV_PATH, "r", encoding="utf-8", newline="") as f:
        # **必须 rstrip 掉 \r**：文件是 CRLF，而这里只按 \n 切 ——
        # 不剥的话每一行的最后一列都会多带一个回车符，被 ink_cjk() 当成一个
        # 半角字符多算 48 px。表现是「左栏 怎么防 336 > 320」这种**假超限**
        # （真实 288，运行时量过），而且正文每一行也都被多算 48，自检整体偏保守。
        lines = [l.rstrip("\r") for l in f.read().split("\n") if l.strip()]
    for l in lines[1:]:
        parts = l.split(",")
        if len(parts) != 3:
            print("  !! ui.csv 这一行不是 3 列（字段里混了半角逗号？）：%s" % l)
            continue
        out[parts[0]] = (parts[1], parts[2])
    return out


def ink_en(s):
    """term5x7 @56 的墨迹宽。等宽点阵字，步进 48，末尾那 8px 空隙不算。"""
    return max(0, len(s) * EN_ADV - EN_TRAIL)


def ink_cjk(s):
    """cjk.ttf @96 的墨迹宽。ASCII 仍走 48（跟英文那档同步进），
    汉字和全角标点走 96。0x2E80 这个界是把 CJK 部首起点以上全算宽字符 ——
    U+FF0C（，）、U+3001（、）都在界内，够用。"""
    w = 0
    for ch in s:
        w += CJK_ADV if ord(ch) >= 0x2E80 else EN_ADV
    return w


def row_tops(secs):
    """按段落结构算出每一行的框顶 y。跟 code/start.gd 的 _show_page() 同一套算法 ——
    两边算得不一样的话，这里量出来的"这行会不会撞头像"就是错的。"""
    ys = []
    y = BODY_Y
    for j, (_k, lines) in enumerate(secs):
        if j:
            y += SEC_GAP
        for _ln in lines:
            ys.append(y)
            y += LINE_H
    return ys


def line_right(y, who):
    """这一行的正文最右能排到哪。

    没头像 => 排到正文区右沿。撞上头像那一带的行 => 退到凹槽左沿再让 PORT_GAP。
    判据用**整个行框**（y … y+LINE_H）跟头像凹槽的竖直区间求交，
    而不是只看基线 —— 中文字高 96，只看基线会漏判最后一行。
    """
    if not who:
        return CONTENT_R
    top = PORT_Y - PORT_PAD
    bot = PORT_Y + PORT + PORT_PAD
    if y < bot and (y + LINE_H) > top:
        return PORT_X - PORT_PAD - PORT_GAP
    return CONTENT_R


def check_widths(tab):
    """把六页每一行按中英两套字宽量一遍。返回 (超限行数, 最紧的一行的余量)。"""
    bad = 0
    tight = 10 ** 9
    tight_note = ""
    for i, (title_key, who, secs) in enumerate(PAGE_KEYS):
        ys = row_tops(secs)
        n = 0
        # 标题：框宽 CONTENT_L … 1900（右边给 HELP_SUBHEAD 留位）
        for lang, fn, size in (("en", ink_en, 112), ("zh", ink_cjk, 192)):
            s = tab.get(title_key, ("?", "?"))[0 if lang == "en" else 1]
            # 标题字号是正文的两倍，墨迹宽也翻倍
            w = fn(s) * (2 if lang == "en" else 2)
            avail = 1900 - CONTENT_L
            if w > avail:
                bad += 1
                print("    !! p%d 标题[%s] %d > %d：%s" % (i + 1, lang, w, avail, s))
            tight = min(tight, avail - w)
        for key, lines in secs:
            # 左栏小标题
            for lang, fn in (("en", ink_en), ("zh", ink_cjk)):
                s = tab.get(key, ("?", "?"))[0 if lang == "en" else 1]
                if fn(s) > KEY_W:
                    bad += 1
                    print("    !! p%d 左栏[%s] %d > %d：%s"
                          % (i + 1, lang, fn(s), KEY_W, s))
                if KEY_W - fn(s) < tight:
                    tight = KEY_W - fn(s)
                    tight_note = "p%d 左栏 %s[%s] 余 %d px" % (
                        i + 1, key, lang, tight)
            for lk in lines:
                y = ys[n]
                n += 1
                avail = line_right(y, who) - TXT_X
                for lang, fn in (("en", ink_en), ("zh", ink_cjk)):
                    s = tab.get(lk, ("?", "?"))[0 if lang == "en" else 1]
                    w = fn(s)
                    if w > avail:
                        bad += 1
                        print("    !! p%d %s[%s] y=%d  %d px > 净宽 %d px：%s"
                              % (i + 1, lk, lang, y, w, avail, s))
                    if avail - w < tight:
                        tight = avail - w
                        tight_note = "p%d %s[%s] 余 %d px" % (
                            i + 1, lk, lang, avail - w)
        if n > MAX_LINES:
            bad += 1
            print("    !! p%d 正文 %d 行 > 上限 %d 行" % (i + 1, n, MAX_LINES))
        end = ys[-1] + LINE_H if ys else BODY_Y
        flag = "" if end <= FOOT_RULE_Y else "  !! 压到页脚线 %d px" % (
            end - FOOT_RULE_Y)
        print("  p%-2d %-14s %d 行  正文排到 y=%d / 页脚线 %d%s"
              % (i + 1, title_key, n, end, FOOT_RULE_Y, flag))
    return bad, tight, tight_note


# ===========================================================================
#  画图
# ===========================================================================
def question_portrait():
    """头像槽里的一个问号。**画出来而不是打字** —— 这个脚本没有加载字体，
    而且点阵字放到 300px 会变成一堆大方块。三笔：一段 270 度的弧、一竖、一点。"""
    im = Image.new("RGBA", (PORT, PORT), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    col = G.KEY
    r, cx, cy, w = PORT * 0.23, PORT * 0.5, PORT * 0.36, int(PORT * 0.085)
    d.arc([cx - r, cy - r, cx + r, cy + r], 180, 90, fill=col, width=w)
    d.line([(cx, cy + r), (cx, cy + r + PORT * 0.10)], fill=col, width=w)
    dot = PORT * 0.055
    dy = cy + r + PORT * 0.22
    d.ellipse([cx - dot, dy - dot, cx + dot, dy + dot], fill=col)
    return im


def portrait(key):
    """裁到 alpha 包围盒再等比装进 PORT 见方。跟自定义夜晚那五张卡同一个裁法 ——
    五张渲染的取景各不相同（蛇是退到 2.6 倍距离拍的），不裁就一大一小。"""
    src = os.path.join(RENDER_DIR, "portrait_%s.png" % key)
    if not os.path.exists(src):
        return None
    im = Image.open(src).convert("RGBA")
    bb = im.getbbox()
    if bb:
        im = im.crop(bb)
    k = min((PORT - 24) / im.width, (PORT - 24) / im.height)
    im = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))),
                   Image.LANCZOS)
    out = Image.new("RGBA", (PORT, PORT), (0, 0, 0, 0))
    out.paste(im, ((PORT - im.width) // 2, (PORT - im.height) // 2), im)
    return out


def page(i):
    """一页底板。**里面一个字都不画** —— 文字全在 start.tscn 的 Label 上。"""
    _title, who, _secs = PAGE_KEYS[i]
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, W - 1, H - 1], radius=14,
                        fill=(7, 10, 13, 246), outline=G.KEY, width=3)
    d.rounded_rectangle([9, 9, W - 10, H - 10], radius=10,
                        outline=(30, 50, 55, 255))

    # 左栏那条**竖的分隔发丝线**：字搬走之后版面只剩两条横线，空得发虚；
    # 沿着正文列左沿点一条，把"小标题 / 正文"两栏的关系重新交代出来。
    # 只画正文那一段（不越过两条横线），免得跟标题、页脚打架。
    d.line([(TXT_X - 30, BODY_Y - 6), (TXT_X - 30, FOOT_RULE_Y - 26)],
           fill=(24, 42, 46))

    d.line([(CONTENT_L, RULE1_Y), (CONTENT_R, RULE1_Y)], fill=G.HAIR)
    d.line([(CONTENT_L, FOOT_RULE_Y), (CONTENT_R, FOOT_RULE_Y)], fill=G.HAIR)

    # 头像。**凹槽先画、头像后贴**，跟自定义夜晚那五张卡一个语言。
    # 正文不许压上去 —— 由 line_right() 收窄那几行的净宽来保证，
    # check_widths() 会把超的行全部打出来。
    if who:
        p = question_portrait() if who == PORT_Q else portrait(who)
        if p is not None:
            d.rounded_rectangle([PORT_X - PORT_PAD, PORT_Y - PORT_PAD,
                                 PORT_X + PORT + PORT_PAD - 1,
                                 PORT_Y + PORT + PORT_PAD - 1],
                                radius=10, fill=(4, 7, 9), outline=G.HAIR)
            img.alpha_composite(p, (PORT_X, PORT_Y))
    return img


def arrow_button(direction, hover=False):
    """翻页箭头。跟自定义夜晚那两颗 -/+ 同一套外观（gen_custom_night），
    里面换成三角。符号自己画不走字模 —— 那套 5x7 里没有箭头。"""
    ss = 3
    edge = G.KEY if hover else (120, 176, 182)
    ink = (255, 214, 150) if hover else G.INK
    bg_c = (44, 28, 16) if hover else (14, 19, 22)
    big = Image.new("RGBA", (BTN_S * ss, BTN_S * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([2 * ss, 2 * ss, (BTN_S - 3) * ss, (BTN_S - 3) * ss],
                        radius=12 * ss, fill=bg_c, outline=edge, width=3 * ss)
    img = big.resize((BTN_S, BTN_S), Image.LANCZOS)
    if hover:
        img = Image.alpha_composite(
            img.filter(ImageFilter.GaussianBlur(4.0)), img)
    d = ImageDraw.Draw(img)
    c, r = BTN_S // 2, 22
    if direction == "prev":
        d.polygon([(c - r, c), (c + r // 2, c - r), (c + r // 2, c + r)],
                  fill=ink)
    else:
        d.polygon([(c + r, c), (c - r // 2, c - r), (c - r // 2, c + r)],
                  fill=ink)
    return img


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(BTN_DIR, exist_ok=True)
    for i in range(len(PAGE_KEYS)):
        page(i).save(os.path.join(OUT_DIR, "help_%d.png" % (i + 1)))
    for dr in ("prev", "next"):
        for hov in (False, True):
            arrow_button(dr, hov).save(os.path.join(
                BTN_DIR, "hp_%s_%s.png" % (dr, "hover" if hov else "normal")))
    print("[gen_help] %d 页 %dx%d（**无文字**）+ hp_{prev,next}_{normal,hover}.png %dx%d"
          % (len(PAGE_KEYS), W, H, BTN_S, BTN_S))

    print("\n-- 版面留白（用户令：左右 >=60，上下 >=40）--")
    print("  正文区      x %d … %d   左留白 %d px  右留白 %d px"
          % (CONTENT_L, CONTENT_R, CONTENT_L, W - CONTENT_R))
    print("  标题框顶    y %d        顶留白 %d px" % (TITLE_TOP, TITLE_TOP))
    print("  页脚框底    y %d       底留白 %d px" % (FOOT_BOT, H - FOOT_BOT))
    print("  正文列      x %d … %d  净宽 %d px  = 英文 %d 字 / 中文 %d 字"
          % (TXT_X, CONTENT_R, CONTENT_R - TXT_X,
             (CONTENT_R - TXT_X + EN_TRAIL) // EN_ADV,
             (CONTENT_R - TXT_X) // CJK_ADV))
    narrow = PORT_X - PORT_PAD - PORT_GAP
    print("  撞头像的行  x %d … %d  净宽 %d px  = 英文 %d 字 / 中文 %d 字"
          % (TXT_X, narrow, narrow - TXT_X,
             (narrow - TXT_X + EN_TRAIL) // EN_ADV,
             (narrow - TXT_X) // CJK_ADV))
    print("  左栏        宽 %d px            = 英文 %d 字 / 中文 %d 字"
          % (KEY_W, (KEY_W + EN_TRAIL) // EN_ADV, KEY_W // CJK_ADV))

    print("\n-- 文案宽度自检（读 i18n/ui.csv，en / zh_CN 两套字各量一遍）--")
    tab = load_csv()
    bad, tight, note = check_widths(tab)
    print("  超限：%s" % ("无" if not bad else "%d 处（见上）" % bad))
    print("  最紧的一行还余 %d px（%s）" % (tight, note))


if __name__ == "__main__":
    main()
