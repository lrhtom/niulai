"""
gen_screen_tabs.py —— 值班台**左屏**的栏目条 + 帮助页

左屏 (background_front/left_screen_display) 从「只有一页数据」改成了两页，
顶上加一条栏目条 (tab bar)，两个页签切换：

    ALL DATA     -> data_display   时间 / 电量 / 用量 / 第几夜
    HOW TO PLAY  -> help_display   这一页

产出：
    2d/ui/hud/screen_tabbar.png          508x34    栏目条背板
    2d/ui/hud/help_page.png              508x236   帮助页正文
    2d/ui/button/pg_data_{normal,hover,active}.png   248x34
    2d/ui/button/pg_help_{normal,hover,active}.png   248x34

坐标系是 520x283 的 sub_screen 面板局部坐标（原点在中心，跟
gen_ctl_panel.py 一个约定）。面板内框去掉 6px 边框后是 508x271：

    y -135 .. -101   栏目条（高 34）
    y -101 ..  135   页面区（高 236）

按钮命名前缀用 pg_（page tab），别跟平板那两条 tab_raise / tab_lower 混了 ——
那两个是「举起/放下监控」的悬停条，跟这里的页签没关系。

配色沿用 gen_ctl_panel.py：青蓝 = 待命，琥珀橙 = 当前页。

跑：python art/svg/gen_screen_tabs.py
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import text, tw          # 复用那套 5x7 点阵字

PROJ = r"D:/godot/project/exp"
BTN_DIR = os.path.join(PROJ, "2d", "ui", "button")
HUD_DIR = os.path.join(PROJ, "2d", "ui", "hud")
SS = 4                                # 线稿超采样；文字最后在 1x 上画，保持锐利

# ---------------------------------------------------------------- 版面
BAR_W, BAR_H = 508, 34                # 栏目条
TAB_W, TAB_H = 248, 34                # 单个页签
PAGE_W, PAGE_H = 508, 236             # 帮助页

# ---------------------------------------------------------------- 配色
BAR_BG   = (11, 15, 18)
TAB_OFF  = (16, 21, 25)
TAB_ON   = (34, 22, 13)
EDGE_OFF = (44, 96, 104)              # 青蓝
EDGE_ON  = (196, 96, 34)              # 琥珀橙
INK_OFF  = (110, 170, 176)
INK_ON   = (248, 176, 96)
DIM      = (58, 74, 80)
HAIR     = (38, 66, 72)               # 分隔细线，跟 ctl_title/footer 同色
PAGE_BG  = (9, 13, 16)
PAGE_INK = (150, 205, 210)
PAGE_KEY = (232, 168, 92)


def rr(d, box, r, fill=None, outline=None, w=1):
    d.rounded_rectangle([c * SS for c in box], radius=r * SS, fill=fill,
                        outline=outline, width=w * SS)


# ================================================================ 图标
def icon_data(d, cx, cy, col, dim):
    """柱状图 —— 三根高矮不一的条，一眼是「数据」。"""
    for i, h in enumerate((7, 12, 17)):
        x = cx - 9 + i * 7
        d.rectangle([x * SS, (cy + 9 - h) * SS, (x + 4) * SS, (cy + 9) * SS],
                    fill=col if i == 2 else dim)
    d.line([((cx - 11) * SS, (cy + 10) * SS), ((cx + 11) * SS, (cy + 10) * SS)],
           fill=dim, width=SS)


def icon_help(d, cx, cy, col, dim):
    """圆圈 —— 里面的问号最后在 1x 上用点阵字补，这里只画圈。"""
    r = 11
    d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
              outline=col, width=2 * SS)


# ================================================================ 页签
def tab(kind, state):
    """一个页签。state = normal / hover / active

    形状是真的「页签」：上面两角圆、下边不封口，视觉上跟下面那一页连成一体。
    所以当前页 = 下边开口 + 琥珀顶边，待命页 = 下边有细线把它跟页面隔开。
    """
    on = state == "active"
    edge = EDGE_ON if on else EDGE_OFF
    ink = INK_ON if on else INK_OFF
    bg = TAB_ON if on else TAB_OFF
    if state == "hover":
        edge = tuple(min(255, int(c * 1.5)) for c in edge)
        ink = tuple(min(255, int(c * 1.3)) for c in ink)
        bg = tuple(min(255, int(c * 1.6)) for c in bg)

    big = Image.new("RGBA", (TAB_W * SS, TAB_H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)

    # 圆角矩形画完，再用一个直角矩形盖住下半截 —— 只留上面两个圆角
    rr(d, (0, 0, TAB_W - 1, TAB_H + 10), 8, fill=bg, outline=edge, w=2)
    d.rectangle([0, (TAB_H - 2) * SS, TAB_W * SS, TAB_H * SS], fill=bg)
    if on:
        # 当前页：顶上压一条粗的琥珀边，下边彻底开口
        d.rectangle([0, 0, TAB_W * SS, 3 * SS], fill=edge)
        d.rectangle([0, 0, 2 * SS, TAB_H * SS], fill=edge)
        d.rectangle([(TAB_W - 2) * SS, 0, TAB_W * SS, TAB_H * SS], fill=edge)
    else:
        # 待命页：下边封一条细线，把它跟页面隔开
        d.rectangle([0, (TAB_H - 2) * SS, TAB_W * SS, (TAB_H - 1) * SS],
                    fill=HAIR)

    img = big.resize((TAB_W, TAB_H), Image.LANCZOS)
    if on:                                        # 当前页给一圈辉光
        img = Image.alpha_composite(
            img.filter(ImageFilter.GaussianBlur(2.5)), img)

    # 图标 + 文字整组居中：先算总宽，再定左边界
    label = "ALL DATA" if kind == "data" else "HOW TO PLAY"
    px = 3
    grp = 24 + 10 + tw(label, px)
    x0 = (TAB_W - grp) / 2.0
    cy = TAB_H // 2 - 1

    big2 = Image.new("RGBA", (TAB_W * SS, TAB_H * SS), (0, 0, 0, 0))
    d2 = ImageDraw.Draw(big2)
    (icon_data if kind == "data" else icon_help)(
        d2, int(x0 + 12), cy, ink, DIM if not on else (120, 78, 40))
    img = Image.alpha_composite(img, big2.resize((TAB_W, TAB_H), Image.LANCZOS))

    d = ImageDraw.Draw(img)
    if kind == "help":                            # 圈里的问号
        text(d, "?", x0 + 12, cy - 6, px=2, col=ink, anchor="center")
    text(d, label, x0 + 34, cy - (7 * px) // 2 + 1, px=px, col=ink)
    return img


# ================================================================ 栏目条背板
def tabbar():
    """页签之间和两侧的缝，用它填成暗底，页签的圆角才不会漏出屏幕底色。"""
    big = Image.new("RGBA", (BAR_W * SS, BAR_H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rectangle([0, 0, BAR_W * SS, BAR_H * SS], fill=BAR_BG)
    d.rectangle([0, (BAR_H - 1) * SS, BAR_W * SS, BAR_H * SS], fill=HAIR)
    return big.resize((BAR_W, BAR_H), Image.LANCZOS)


# ================================================================ 帮助页
# 每段：(关键词, [正文行...])。正文一行最多 32 字符 —— px=2 时字距 12px，
# 从 x=96 起画，32 字 = 382px，右边还留 30px。
SECTIONS = [
    # 玩法 + 角色名册。**两屏共用这一份**：左屏这一页和标题屏的 HELP 浮层
    # （gen_title.help_panel）都读它，改文案只改这儿。
    #
    # 每行最多 32 个字符（PAGE_W 508 - KEY_X 22 - TXT_X 96，px=2 下 12 px/字）。
    # 键名列只有 74 px = 6 个字符，所以角色名**不能当键名**（LIULAI MA 有 9 个）——
    # 五只统一挂在 WHO 底下，名字排进正文列。
    ("GOAL", ["LAST TO 06:00AM ON YOUR POWER"]),
    ("LOOK", ["MOUSE TO A SCREEN EDGE TURNS"]),
    # 拖地图那句删了：地图自己左上角现在有一个放大标亮的 DRAG CORNER + 箭头
    # （gen_map.py），这儿再说一遍是浪费一行。
    ("CAMS", ["HOVER BOTTOM BAR - CAM 01-15"]),
    ("DOORS", ["RIGHT SCREEN SHUTS BOTH DOORS"]),
    ("WHO", ["NIULAI - BOTH DOORS",
             "LEOPARD - WEST DOOR",
             "WOLF - EAST DOOR",
             "LIULAI MA - DOORS AND VENTS",
             "SNAKE - DRAINS POWER FROM BEHIND"]),
    # 故意**不写"点几下"**：蛇是 randi_range(3,5) 每次随机 3~5 下，
    # 牛妈妈是固定 5 下（mama_caw.gd 的 HP=5）。写死一个数字对其中一只就是错的。
    ("BACK", ["TURN AROUND - CLICK TO DRIVE OFF"]),
]
# 点阵字 px=2 正好 14px 高，行距必须大于它，不然上下两行会糊在一起。
# 版面预算：抬头 8..34，页脚 218..230，正文只剩 42..214 = 172px。
# 现在是 **10 行 x 16 + 5 个段间距 x 2 = 170**，还剩 2px。
# 加了角色名册（WHO 那 5 行）之后段数从 5 涨到 6，SEC_GAP 从 3 压到 2 才塞得下；
# 再想加行只能从别处砍。
LINE_H = 16
SEC_GAP = 2
KEY_X, TXT_X = 22, 96


def help_page():
    big = Image.new("RGBA", (PAGE_W * SS, PAGE_H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    rr(d, (0, 0, PAGE_W - 1, PAGE_H - 1), 5, fill=PAGE_BG, outline=HAIR, w=1)
    img = big.resize((PAGE_W, PAGE_H), Image.LANCZOS)

    d = ImageDraw.Draw(img)
    # 抬头
    text(d, "HOW TO PLAY", KEY_X, 8, px=3, col=PAGE_KEY)
    text(d, "SECURITY LODGE B1.001", PAGE_W - KEY_X, 14, px=1, col=DIM,
         anchor="right")
    d.line([(KEY_X, 34), (PAGE_W - KEY_X, 34)], fill=HAIR)

    y = 42
    for i, (key, lines) in enumerate(SECTIONS):
        if i:
            y += SEC_GAP
        text(d, key, KEY_X, y, px=2, col=PAGE_KEY)
        for ln in lines:
            text(d, ln, TXT_X, y, px=2, col=PAGE_INK)
            y += LINE_H

    d.line([(KEY_X, 218), (PAGE_W - KEY_X, 218)], fill=HAIR)
    text(d, "THE TABLET DRAWS POWER TOO - DO NOT SIT ON IT", PAGE_W / 2, 223,
         px=1, col=DIM, anchor="center")
    return img


# ================================================================
if __name__ == "__main__":
    os.makedirs(BTN_DIR, exist_ok=True)
    os.makedirs(HUD_DIR, exist_ok=True)
    n = 0
    for kind in ("data", "help"):
        for state in ("normal", "hover", "active"):
            tab(kind, state).save(
                os.path.join(BTN_DIR, "pg_%s_%s.png" % (kind, state)))
            n += 1
    tabbar().save(os.path.join(HUD_DIR, "screen_tabbar.png"))
    help_page().save(os.path.join(HUD_DIR, "help_page.png"))
    print("[gen_screen_tabs] %d 个页签贴图 + 栏目条 %dx%d + 帮助页 %dx%d"
          % (n, BAR_W, BAR_H, PAGE_W, PAGE_H))
