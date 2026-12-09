"""
gen_title.py —— 标题屏 HUILAI

产出（**分层多帧**，2026-08-29 起；以前是一张 2d/screen/title.png）：
    2d/screen/title/room_0..3.png   2560x1600  办公室，4 档灯光亮度
    2d/screen/title/char_0..3.png    951x1180  牛来，透明底抠像，4 个姿势
    2d/screen/title/over.png        2560x1600  外框 + 分隔线（透明底）
    2d/screen/title_help.png                         1800x1020  HELP 浮层
    2d/ui/button/ti_{start,custom,help,settings,quit}_{normal,hover}.png  680x130

背景是**真的 3D 渲染**：art/script/build_title.py 把牛来摆进办公室场景，
用视口原尺寸 2560x1600 渲一张（先跑那个再跑这个）。这里只负责压暗、加暗幕、
把字叠上去 —— 3D 图直接当底会太亮太花，标题读不出来。

按钮外框复用 gen_gameover.py 的配色和画法，标题屏 / 结算屏是同一套终端语言。
HELP 浮层的文案直接从 gen_screen_tabs.SECTIONS 取，跟左屏那一页同一个来源，
改文案只改一处。

## 2026-08-29 三处改动

1. **加了第五颗 SETTINGS**，五颗重新排布（见 BTN_Y）。
2. **按钮上的字不再烤进贴图**（见 button_plate）—— 要做中英切换，
   烤死的字翻不了。字改由 start.tscn 里每颗按钮挂的 Label 出。
   这里只出空底板，**并且加宽到 680**（见 TI_BTN_W）好让字有留白。
3. **底图上最后三处字也搬走了**（同日晚）：HUILAI / 副标题 / 底部提示
   现在是 start.tscn 里的三个 Label。这张图只剩
   **压暗的 3D 背景 + 上下暗幕 + 外框 + 分隔线 + 字标的辉光底**。
   见「文字版面」一节 —— 那一节的常量和 start.tscn 里三个 Label 的
   offset 是**同一套数**，改一边必须改另一边。

跑：
    D:/blender.exe -b --python art/script/headless.py -- title    # 先出 3D 底
    python art/svg/gen_title.py                                   # 再合成
"""

import csv
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import text, tw
import gen_gameover as G
from gen_screen_tabs import SECTIONS

PROJ = r"D:/godot/project/exp"
RENDER_DIR = os.path.join(PROJ, "art", "render", "screen", "title")
OUT_DIR = os.path.join(PROJ, "2d", "screen", "title")
OUT_HELP = os.path.join(PROJ, "2d", "screen", "title_help.png")
BTN_DIR = os.path.join(PROJ, "2d", "ui", "button")
CSV = os.path.join(PROJ, "i18n", "ui.csv")
W, H = G.W, G.H                       # 2560x1600

# ================================================================= 底图调色
## 2026-08-29 用户令：「不用这么模糊」。
##
## 原来这里是 `GaussianBlur(3.0)` —— 当时的理由是"背景本来就该是虚的，
## 而且办公室里到处是高对比的灯管和显示器，会跟字打架"。3 个像素在
## 2560 宽上不算多，但它把**牛的脸**也糊掉了，而那是这一屏唯一的主体。
##
## 现在 0 = 完全不糊。字的可读性改由另外两样兜：
##   · 字标底下那层辉光（_glow，26px）本来就在，它比背景虚化管用得多；
##   · 上下暗幕（VIG_*）稍微加了一点点，标题和按钮落在暗幕上。
## 真要回到虚化只需把 BLUR 调回去，但请先看一眼牛的眼睛。
BLUR = 0.0
DIM = 0.46           # 整体压暗。比原来的 0.42 亮一点 —— 不糊了就得敢亮一点，
                     # 否则一张锐利的暗图看着像"没渲完"
VIG_TOP = 0.74       # 上暗幕最深处（原 0.72）
VIG_BOT = 0.62       # 下暗幕最深处（原 0.60）
## 颗粒。**四张房间帧共用同一个种子** —— 种子不同的话，灯一闪连噪点一起跳，
## 看着像换了个摄像头。现在闪的时候只有光在变，噪点纹丝不动。
## σ 从 3.0 压到 1.8：锐利的图上颗粒更显眼，而且颗粒极吃 PNG 压缩率，
## 四张全屏帧差出来将近 6 MB。
GRAIN = 1.8
GRAIN_SEED = 11

# ================================================================= 文字版面
## 三处文字（字标 / 副标题 / 底部提示）**都是 start.tscn 里的 Label**，
## 这一节的常量只有两个用途：
##
##   1. 算出字标辉光底该糊在哪儿（`_glow` 要跟 Label 的字形严丝合缝地重合）；
##   2. 跑脚本时打一张**留白自检表**，中英两版都核 —— 版面按中文那版排，
##      中文放得下英文一定放得下（cjk@96 一个汉字 96px 高，term5x7@56 才 56px）。
##
## **改这里就得同步改 start.tscn 的三个 Label offset**，反之亦然。
## 自检表会把该填的 offset 直接打出来，照抄即可。

# ---- 两套字体的度量（Godot 里实测，2026-08-29；别凭印象改）
#   term5x7.fnt: size=56 lineHeight=64 base=56 xadvance=48 字形 40x56
#                => 在 font_size=S 下 ascent=S descent=S/7 行高=8S/7 步进=48S/56
#   cjk.ttf    : 12px 原生 => font_size=96 时 ascent=80 descent=16 行高=96，
#                汉字满格 96 宽、ASCII 半角 48 宽
TERM_NATIVE = 56                      # .fnt 里的 size=
TERM_ADV = 48                         # .fnt 里的 xadvance=
TERM_GAP = 8                          # 步进减字宽 = 字后面那道空隙
FS_BODY = 56                          # = I18n.FONT_SIZE_BODY（英文档）
CJK_BODY = 96                         # = I18n.ui_font_size(56)（中文档）
## 中文时整个 Label 框要往上抬这么多 —— **必须跟 start.gd 的 CJK_INK_NUDGE 一致**。
## 两套字在同一个居中的框里墨迹中心差 8px（term5x7 偏高 4、cjk 偏低 4），
## 不补的话中文那行会往按钮那边掉一档。
CJK_BAND_NUDGE = -8

## 字标的字号。**必须是 56 的整数倍**（点阵字非整数倍缩放会糊），
## 224 = 4x：墨迹 1120x224，跟搬走之前烤的那版（px=34 => 1190x238）差 6%，
## 肉眼看不出变化。再大一档（280）会顶到牛的脸上。
##
## 对应的中文档是 224*96/56 = 384（384/12=32，整数倍，合法）——
## **但字标不换字体**，见 start.gd 里的说明，这里记着只是为了万一将来要翻。
TITLE = "HUILAI"
TITLE_SIZE = 224

## 三个 Label 的**框**（start.tscn 里的 offset_top / offset_bottom；
## 横向一律铺满 0..2560 + horizontal_alignment=CENTER，两种语言自动居中）。
##
## 竖向由下往上倒推出来的（**按中文那版排**）：
##   - 按钮块占 690..1420，不许碰；
##   - 副标题中文墨迹 96 高，落在 534..630 —— 离分隔线 44、离按钮 60；
##   - 分隔线 490，离字标墨迹底边（420）70；
##   - 字标框高正好等于行高 256，所以墨迹就从框顶 196 开始，
##     上面离外框线（82）还有 114 的天头。
TITLE_BAND = (196, 452)               # 196 + 8*224/7 = 452
## SUB_BAND / HINT_BAND 已删（2026-08-29）——「删了一些用不到的节点」，
## $title_sub 和 $title_hint 两个 Label 没了。留一句在这里是因为
## RULE1_Y / BTN_Y0 那几个数当初是**按有它们的版面**倒推出来的，
## 谁要重排这一屏得知道下面那块空地是哪儿来的。

## 字标底下那道分隔线。**比原来长了不少**（原来 700..1860）：
## 副标题从烤死的 px=5（墨迹 1045）变成 Label 的 font_size=56（墨迹 1672），
## 线要是不跟着加长，字就会从线的两头戳出去 250px，看着像排错了。
## 现在 1280±900，比最宽的那版（英文副标题墨迹 440..2112）两头各多 60。
RULE1_Y = 490
RULE1_X = 380

## 五颗按钮的英文文案。**这里已经不画它们了**（字在 start.tscn 的 Label 上），
## 留着只为跑本脚本时自检留白够不够 —— 改文案要改 code/start.gd 的
## _refresh_labels()，两处对不上时以那边为准。
LABELS = ("START NIGHT", "CUSTOM NIGHT", "HOW TO PLAY", "SETTINGS", "QUIT")

## 标题屏的按钮**比结算屏的宽**（680 vs G.BTN_W=560），高度还是 130。
##
## 2026-08-29 用户令：「按钮底板和文字之间要有明显留白，文字不能贴着边框」，
## 指标是**左右各至少 40px 净空**。字搬到 Label 之后没法再挑字号来迁就 ——
## term5x7 是点阵字，font_size 只能取 56 的整数倍，56 已经是最小档，
## 一个字符步进 48px。最长的 "CUSTOM NIGHT" 12 个字 = 576px 步进 / 568px 墨迹，
## 560 宽的板子**装都装不下**，更别说留白。所以只能把板子加宽：
##
##     680 - 2*(导光带内缘 8+6) = 净宽 652
##     652 - 568 = 84 → 左右各 42px 净空 ≥ 40  ✅
##
## **加宽换回了 "CUSTOM NIGHT"**：上一版为了塞进 560 把它砍成 "CUSTOM"，
## 现在不用砍了，五颗文案跟贴图时代完全一致。
##
## 为什么不改用小一号的字（比如 font_size=42）：那样 term5x7 和中文 cjk.ttf 的
## 配对档会从 56↔96 掉到 42↔72，而 56↔96 是跟做 i18n 的那边约好的
## （cjk 原生 12px 网格，96/12=8 = term5x7 的 SCALE，两者 ASCII 步进都是 48）。
## 为了留白去动字号，等于把版面问题甩给另一条线，不划算。
##
## 结算屏那颗 MAIN MENU 不受影响：它的字还是烤在贴图里的，560 装得下。
TI_BTN_W, TI_BTN_H = 680, G.BTN_H
## ================================================================= 按钮版面
## **2026-08-29 晚改成「三颗居中一列 + 底部两角各一颗」**（用户令
## 「根据现有的主页按钮布局使其规整+对齐，但不要碰坏整体布局」）。
##
## 在此之前这里是"五颗等距一竖列"（BTN_Y0=690 / BTN_STEP=150），
## 那套数已经跟 start.tscn 里的实际摆法对不上了 —— 自检表和 BTN_BOX
## 都在按一个不存在的版面做断言。现在照实写。
##
## 只修三处**对不齐**，一个都不挪位置：
##   1. 那一列的水平中心是 1290，画布中心是 1280 —— 整列左移 10px 居中。
##      （字标 Label 和分隔线都是按 1280 居中的，差 10px 肉眼看得出来。）
##   2. 竖向间距是 223 / 237，不等。首尾两颗**原地不动**（650 / 1110），
##      中间那颗按等分挪到 880（+7px），间距统一成 230。
##   3. 底部两角边距 110 / 109，差 1px。改成对**画布中心**严格对称。
##
## 外框内沿是 82..2477 / 82..1517（见 gen_gameover.frame 的 inset=82），
## 所以角上那两颗离框线 28px，底下离框线 9px。
COL_X = int(W / 2 - TI_BTN_W / 2)         # 940，跟字标同一条中轴
COL_Y0 = 650
COL_STEP = 230                            # 230 - 130 = 相邻两颗净空 100
CORNER_Y = 1378
CORNER_M = 110                            # 角上那两颗离画布边的距离
BTN_NAMES = ("start", "custom", "help", "settings", "quit")
BTN_SLOTS = {
    "start":    (COL_X, COL_Y0),
    "custom":   (COL_X, COL_Y0 + COL_STEP),
    "help":     (COL_X, COL_Y0 + 2 * COL_STEP),
    "settings": (CORNER_M, CORNER_Y),
    "quit":     (W - CORNER_M - TI_BTN_W, CORNER_Y),
}

## 按钮占的总外框 (x0, y0, x1, y1)。字标**一个像素都不许压进来** ——
## 自检表用这一份做重叠断言。
BTN_BOX = (min(v[0] for v in BTN_SLOTS.values()),
           min(v[1] for v in BTN_SLOTS.values()),
           max(v[0] for v in BTN_SLOTS.values()) + TI_BTN_W,
           max(v[1] for v in BTN_SLOTS.values()) + TI_BTN_H)

HELP_W, HELP_H = 1800, 1020


def _vignette():
    """上下暗幕的**衰减系数**（H x 1 x 1），房间层和角色层共用同一份。

    共用是必须的：两层各自调完色再叠在一起，等价于"叠好再统一调色"——
    只要两边用的是同一个逐像素函数。角色贴图是按**绝对位置**裁的，
    所以它那一段暗幕直接从这张全高的表里切，天然对齐。
    """
    y = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None, None]
    top = np.clip((0.46 - y) / 0.46, 0.0, 1.0) ** 1.4      # 上半压得更狠
    bot = np.clip((y - 0.62) / 0.38, 0.0, 1.0) ** 1.4
    return (1.0 - VIG_TOP * top) * (1.0 - VIG_BOT * bot)


_VIG = None
_NOISE = None


def _grade(im):
    """一张 3D 渲染图 -> 标题屏的底。RGB 进 RGB 出；alpha 由调用方保管。

    压暗 + 上下暗幕 + 扫描线 + 颗粒。**不再虚化**（见文件头 BLUR）。
    """
    global _VIG, _NOISE
    if _VIG is None:
        _VIG = _vignette()
        rng = np.random.default_rng(GRAIN_SEED)
        _NOISE = rng.normal(0, GRAIN, (H, W, 1)).astype(np.float32)
    if BLUR > 0:
        im = im.filter(ImageFilter.GaussianBlur(BLUR))
    a = np.asarray(im, dtype=np.float32)[..., :3] * DIM
    a *= _VIG
    a[::3] *= 0.90                      # 扫描线，跟结算屏统一质感
    a += _NOISE
    return np.clip(a, 0, 255)


def _load(rel):
    p = os.path.join(RENDER_DIR, rel + ".png")
    if not os.path.exists(p):
        return None
    im = Image.open(p)
    if im.size != (W, H):
        im = im.resize((W, H), Image.LANCZOS)
    return im


# ---------------------------------------------------------------- Label 几何
## 下面三个函数是**把 Godot 的排版算法抄一遍**，为的是两件事：
## 辉光底要糊得跟 Label 的字形严丝合缝；自检表要算得准。
## 抄错了不会报错，只会"看着有点歪"，所以每一步都把出处写在注释里。


def term_ink(s, size, band, w=W):
    """一行 term5x7 文字在**居中 Label** 里的墨迹盒 (x0, y0, x1, y1)。

    横向：Godot 居中用的是**步进宽**（每字 48*size/56，含字后面那 8 格空隙），
    所以墨迹中心比框中心**偏左半个空隙**（4*size/56）。这一步最容易漏 ——
    漏了辉光就会整体右移半格，糊过之后看着像重影。

    竖向：valign=CENTER 把**行高**（8*size/7）居中；BMFont 的 base=56=ascent、
    yoffset=0，所以字形正好从行顶开始，往下占满 size 个像素，
    剩下的 size/7 是下伸空间（点阵字没有下伸部，那块是空的）。
    """
    adv = len(s) * TERM_ADV * size // TERM_NATIVE
    x0 = (w - adv) / 2.0
    y0 = (band[0] + band[1]) / 2.0 - (size * 8 / 7) / 2.0
    return (x0, y0, x0 + adv - TERM_GAP * size / TERM_NATIVE, y0 + size)


def cjk_ink(s, size, band, w=W):
    """同上，但走 cjk.ttf：**汉字满格 size 宽、ASCII 半角 size/2 宽**。

    竖向：cjk@96 实测 ascent=80 descent=16 行高=96，**但汉字的墨迹不铺满行高** ——
    从行顶往下 size/12 才开始，只有 size*11/12 高（12px 原生字模里字形占 11 格）。
    这一格差就是 start.gd 里 CJK_INK_NUDGE 要补的那 8px 的一半，
    数是 2026-08-29 用 numpy 量真截图的包围盒量出来的，别凭猜改。

    `band` 传的是**英文那版**的框（.tscn 里写的那个），中文实际会被
    start.gd 的 `_nudge()` 整体抬 8px，所以这里也先抬再算。
    """
    adv = sum(size if ord(ch) > 0x2E80 else size / 2.0 for ch in s)
    x0 = (w - adv) / 2.0
    yc = (band[0] + band[1]) / 2.0 + CJK_BAND_NUDGE
    return (x0, yc - size / 2.0 + size / 12.0, x0 + adv,
            yc + size / 2.0)


def _csv_text(key):
    """从 i18n/ui.csv 取一条 key 的中英两版。

    **不在这个脚本里另抄一份译文** —— 抄了就有两个出处，改一边忘一边，
    自检表会照着一份过期的文案核一个不存在的版面。
    """
    with open(CSV, encoding="utf-8", newline="") as f:
        for row in csv.reader(f):
            if row and row[0] == key:
                return row[1], row[2]
    raise KeyError("i18n/ui.csv 里没有 %s" % key)


def rooms():
    """办公室那一层：art/render/screen/title/room_N.png -> 2d/screen/title/room_N.png"""
    out = []
    for i in range(16):
        im = _load("room_%d" % i)
        if im is None:
            break
        a = _grade(im.convert("RGB"))
        p = os.path.join(OUT_DIR, "room_%d.png" % i)
        Image.fromarray(a.astype(np.uint8), "RGB").save(p)
        out.append((p, a.mean()))
    return out


def chars():
    """牛来那一层：**RGB 取 v_ 正片、alpha 取 m_ 遮罩**，两张合成一张 RGBA。

    为什么分两张见 build_title.chars() 的注释 —— 一句话：holdout 能给出
    正确的遮挡 alpha，但它会顺手改掉光照（房间不再挡冷调轮廓光、也不再往
    牛身上弹暖色，实测亮 11%、暖度 R-B 从 +0.242 掉到 +0.158）。
    所以颜色只能从"房间照常"那一遍拿。build_char.shoot() 是同一套路。

    **边缘那一像素会轻微双记房间色**：v_ 在半透明边上本来就是
    room*(1-a) + char*a，再按 a 叠到房间上等于房间算了两次。
    1 像素宽，看不出来；build_char 那边也是这么过的。

    统一按并集包围盒裁切，不是各裁各的：四个姿势的包围盒差几十像素，
    各裁各的就得给每一帧配一个偏移量，引擎里换贴图时还要同步改 position
    —— 多一个能对错的东西。统一裁之后 GDScript 里只有一个坐标。
    """
    vs, ms = [], []
    for i in range(16):
        v, m = _load("v_%d" % i), _load("m_%d" % i)
        if v is None or m is None:
            break
        vs.append(np.asarray(v.convert("RGB"), np.float32))
        ms.append(np.asarray(m.convert("RGBA"), np.float32)[..., 3])
    if not vs:
        return [], None

    al = np.stack(ms).max(axis=0)
    ys, xs = np.where(al > 2)
    if len(xs) == 0:
        return [], None
    PAD = 4
    x0, x1 = max(0, xs.min() - PAD), min(W, xs.max() + PAD + 1)
    y0, y1 = max(0, ys.min() - PAD), min(H, ys.max() + PAD + 1)

    # 全透明区域的 RGB 清零。v_ 那一遍是整幅不透明的，所以牛以外的地方
    # 存的是**整间办公室**；alpha=0 时它一个像素都用不上，却让 PNG 大了 39%
    # （954 -> 1325 KB x4）。**留一圈 1 像素的边**：Godot 采样时会取到相邻
    # 纹素，紧贴轮廓的那一圈直接抹黑会让边缘发暗。
    keep = np.stack(ms).max(axis=0) > 0.5
    ring = keep.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            ring |= np.roll(np.roll(keep, dy, 0), dx, 1)

    out = []
    for i, (v, m) in enumerate(zip(vs, ms)):
        rgb = _grade(Image.fromarray(v.astype(np.uint8), "RGB"))
        rgb = rgb * ring[..., None]
        px = np.dstack([rgb, m]).astype(np.uint8)
        p = os.path.join(OUT_DIR, "char_%d.png" % i)
        Image.fromarray(px[y0:y1, x0:x1], "RGBA").save(p)
        out.append(p)
    return out, (x0, y0, x1 - x0, y1 - y0)


def overlay():
    """最上面那一层：**只有外框和分隔线**。透明底。

    ## 2026-08-29：字标的辉光也搬走了

    这里原来还烤着一层"糊了 26px 的 HUILAI"当底光。用户令
    「牛来的这个文字阴影变成 label」—— 跟「界面文字一律 Label 节点、
    不许烤进 PNG」是同一条：只要字是烤的，就翻不了译、改不了字号、
    调不了位置，而这一层辉光是**按 term5x7@224 的字形位置**烤的，
    字标一动它就对不上。

    现在辉光由 code/title_bg.gd 用一圈偏移的 Label 副本堆出来，
    跟着 $title_name 的文字/字体/颜色/位置自动走。
    代价是边缘没有真高斯那么柔（每一份都是清晰的字形），
    但在这么暗的底上、又压在实心字后面，看不出来。

    **term_ink() 那几个函数因此也不再被 overlay 用到了**，但留着 ——
    自检表还要用它算字标版面，而且它是"把 Godot 的排版抄一遍"的唯一一份。
    """
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # **原来这里有个"缺口"**：底部框线要给那行提示字让路，先把那块背景抠下来、
    # 画完框再贴回去。提示行（$title_hint）已经随副标题一起被删掉了，
    # 缺口没有对象可让，去掉 —— 留着只会在框底留一段无缘无故的断线。
    G.frame(d)
    d.line([(RULE1_X, RULE1_Y), (W - RULE1_X, RULE1_Y)], fill=G.HAIR)
    p = os.path.join(OUT_DIR, "over.png")
    img.save(p)
    return p


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    rr = rooms()
    cc, box = chars()
    if not rr:
        print("  !! 没有 3D 底图。先跑："
              "blender -b --python art/script/headless.py -- title")
        return
    ov = overlay()

    print("[gen_title] -> %s" % OUT_DIR)
    for p, m in rr:
        print("    %-14s %6.0f KB   平均亮度 %.4f"
              % (os.path.basename(p), os.path.getsize(p) / 1024, m / 255.0))
    for p in cc:
        print("    %-14s %6.0f KB" % (os.path.basename(p),
                                      os.path.getsize(p) / 1024))
    print("    %-14s %6.0f KB" % (os.path.basename(ov),
                                  os.path.getsize(ov) / 1024))
    tot = sum(os.path.getsize(x) for x in
              [p for p, _ in rr] + list(cc) + [ov])
    print("    合计 %.1f MB（虚化 BLUR=%.1f / 压暗 %.2f / 颗粒 σ=%.1f）"
          % (tot / 1048576.0, BLUR, DIM, GRAIN))
    if box:
        print("  code/title_bg.gd 里照抄这两个数："
              "CHAR_POS = Vector2(%d, %d)   （贴图 %dx%d）"
              % (box[0], box[1], box[2], box[3]))
    print("  按钮槽位（start.tscn 里照抄；按钮 %dx%d，列间距 %d）："
          % (TI_BTN_W, TI_BTN_H, COL_STEP))
    for name in BTN_NAMES:
        x, y = BTN_SLOTS[name]
        print("    %-8s offset_left %4d  top %4d  right %4d  bottom %4d"
              "    中心 (%4d, %4d)"
              % (name, x, y, x + TI_BTN_W, y + TI_BTN_H,
                 x + TI_BTN_W / 2, y + TI_BTN_H / 2))
    cs, cq = BTN_SLOTS["settings"], BTN_SLOTS["quit"]
    print("    对称性自检：底部两颗中心 %d 和 %d，关于画布中心 %d 对称？%s"
          % (cs[0] + TI_BTN_W / 2, cq[0] + TI_BTN_W / 2, W / 2,
             "是" if abs((cs[0] + cq[0] + TI_BTN_W) - W) < 1 else "否"))
    _text_selfcheck()


def _overlap(a, b):
    return not (a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1])


def _text_selfcheck():
    """字标版面自检。

    ## 只剩字标一行了

    副标题（$title_sub）和底部提示（$title_hint）2026-08-29 被删掉了
    ——「删了一些用不到的节点」。所以 SUB_BAND / HINT_BAND 那两组框、
    以及框底给提示行让路的那个缺口，全都没有对象了，一起去掉。
    ui.csv 里的 TITLE_SUB / TITLE_HINT 两条译文**故意留着**：删掉它们
    只省两行，而将来想把副标题加回来时，那两句话就得重写。
    """
    ink = term_ink(TITLE, TITLE_SIZE, TITLE_BAND)
    print("  字标版面自检：")
    print("    框 y %d..%d  墨迹 %d,%d .. %d,%d  宽 %d 高 %d  %s"
          % (TITLE_BAND[0], TITLE_BAND[1], ink[0], ink[1], ink[2], ink[3],
             ink[2] - ink[0], ink[3] - ink[1],
             "!!压住按钮" if _overlap(ink, BTN_BOX) else "OK"))
    print("    上下留白：外框 82 →字标 %d｜字标→分隔线 %d｜分隔线→按钮 %d"
          % (ink[1] - 82, RULE1_Y - ink[3], BTN_BOX[1] - RULE1_Y))


# ---------------------------------------------------------------- 按钮底板
## 2026-08-29 用户要加中英切换，**按钮上的字必须能翻译**。
## 原来 gen_gameover.button 是把字逐像素烤进 PNG 的 —— 那样换语言得回 Python
## 重出整批贴图，`tr()` 根本插不进去。所以标题屏这五颗改成：
##
##     贴图只出底板（圆角机壳 + 边框 + 两条导光带 + hover 高亮）
##     字由 start.tscn 里挂在每颗按钮下的 Label 出（term5x7.fnt，font_size=56）
##
## 底板的画法是 gen_gameover.button 去掉最后那行 text()，配色常量照旧从 G 取，
## 所以标题屏和结算屏的按钮看着还是同一套系统 —— 只是标题屏那批的字是活的。
##
## **导光带往外挪了（原来 16 / BTN_W-22 → 现在 8 / BTN_W-14）**：
## 导光带是文字左右的硬边界，往外贴一点净宽就多一点。板子加宽到 680 之后
## 净宽 652，最长的 "CUSTOM NIGHT" 墨迹 568，左右各余 42px —— 达标。
##
## **五张底板现在是一模一样的图**（字没了就没区别了）。仍然按名字各存一份，
## 是因为 start.tscn 里五颗按钮各自引一份贴图，将来某颗想单独换样式
## （比如 QUIT 描红）不用动场景结构。
STRIP_X = 8                            # 导光带左边界；右边对称
STRIP_W = 6                            # 导光带宽度
## 两条导光带之间的净宽 —— Label 的字必须落在这里面，且左右各 ≥40px
CLEAR_W = TI_BTN_W - 2 * (STRIP_X + STRIP_W)


def button_plate(hover=False):
    """空底板。**不画字** —— 字在 Label 上，见本节顶上的注释。"""
    ss = 3                             # 3 倍超采样再缩，圆角才不会有锯齿
    edge = G.KEY if hover else (120, 176, 182)
    bg_c = (44, 28, 16) if hover else (14, 19, 22)
    big = Image.new("RGBA", (TI_BTN_W * ss, TI_BTN_H * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([2 * ss, 2 * ss,
                         (TI_BTN_W - 3) * ss, (TI_BTN_H - 3) * ss],
                        radius=10 * ss, fill=bg_c, outline=edge, width=3 * ss)
    for x in (STRIP_X, TI_BTN_W - STRIP_X - STRIP_W):
        d.rounded_rectangle([x * ss, 26 * ss,
                             (x + STRIP_W) * ss, (TI_BTN_H - 26) * ss],
                            radius=3 * ss, fill=edge)
    img = big.resize((TI_BTN_W, TI_BTN_H), Image.LANCZOS)
    if hover:
        # hover 态整块糊一层再叠回自己 —— 边框和导光带就带上一圈辉光，
        # 光靠换颜色在这么暗的底上"亮起来"的感觉不够
        img = Image.alpha_composite(
            img.filter(ImageFilter.GaussianBlur(4.0)), img)
    return img


# ---------------------------------------------------------------- HELP 浮层
KEY_X, TXT_X = 110, 400
BODY_Y = 268
LINE_H = 54                # px=6 的点阵字高 42，行距要大于它
SEC_GAP = 18


def help_panel():
    """标题屏的 HELP 浮层。文案跟左屏 HOW TO PLAY 同一个来源
    （gen_screen_tabs.SECTIONS），只是字大了三倍。"""
    img = Image.new("RGBA", (HELP_W, HELP_H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, HELP_W - 1, HELP_H - 1], radius=14,
                        fill=(7, 10, 13, 246), outline=G.KEY, width=3)
    d.rounded_rectangle([9, 9, HELP_W - 10, HELP_H - 10], radius=10,
                        outline=(30, 50, 55, 255))

    text(d, "HOW TO PLAY", KEY_X, 92, px=10, col=G.KEY)
    text(d, "SECURITY LODGE B1.001", HELP_W - KEY_X, 120, px=3, col=G.DIM,
         anchor="right")
    d.line([(KEY_X, 226), (HELP_W - KEY_X, 226)], fill=G.HAIR)

    y = BODY_Y
    for i, (key, lines) in enumerate(SECTIONS):
        if i:
            y += SEC_GAP
        text(d, key, KEY_X, y, px=6, col=G.KEY)
        for ln in lines:
            text(d, ln, TXT_X, y, px=6, col=G.INK)
            y += LINE_H

    d.line([(KEY_X, HELP_H - 116), (HELP_W - KEY_X, HELP_H - 116)], fill=G.HAIR)
    text(d, "CLICK ANYWHERE TO CLOSE", HELP_W / 2, HELP_H - 88, px=4,
         col=G.DIM, anchor="center")
    return img


if __name__ == "__main__":
    main()
    os.makedirs(BTN_DIR, exist_ok=True)
    for name in BTN_NAMES:
        for hov in (False, True):
            button_plate(hov).save(os.path.join(
                BTN_DIR, "ti_%s_%s.png" % (name, "hover" if hov else "normal")))
    print("  按钮底板 ti_{%s}_{normal,hover}.png  %dx%d  （**不含文字**）"
          % (",".join(BTN_NAMES), TI_BTN_W, TI_BTN_H))
    # 字在 Label 上，这里把每条文案在 font_size=56 下的宽度算出来，
    # 好一眼看出留白够不够。步进 48 = 字宽 40 + 间隙 8（term5x7.fnt 的
    # xadvance），最后一个字后面那 8px 是空的，所以墨迹宽 = 48n - 8。
    # **门槛 40px** 是 2026-08-29 用户令定的（文字不能贴着边框）。
    print("  Label 留白自检（导光带之间净宽 %dpx，要求左右各 ≥40px）：" % CLEAR_W)
    for name, label in zip(BTN_NAMES, LABELS):
        ink = 48 * len(label) - 8
        pad = (CLEAR_W - ink) // 2
        print("    %-8s %-16s 墨迹 %3dpx  左右各 %3dpx  %s"
              % (name, '"%s"' % label, ink, pad,
                 "OK" if pad >= 40 else "!!留白不够"))
    help_panel().save(OUT_HELP)
    print("  HELP 浮层 %s  %dx%d" % (OUT_HELP, HELP_W, HELP_H))
