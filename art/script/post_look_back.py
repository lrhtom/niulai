"""
post_look_back.py —— art/render/look_back/*  →  2d/office/look_back*.png

用项目 Python 跑（不是 Blender 里）：
    python art/script/post_look_back.py

产出：
    2d/office/look_back.png          房间 + 杂物，**三格窗玻璃挖空**（RGBA，2048x960）
    2d/char/<who>/look_back.png      角色，裁到包围盒的透明底（跟 2d/char/<who>/ 一路）
                                     渲了动画帧的（蛇）出的是**雪碧图**，见 sheet()
    art/render/look_back/_place.json 每只角色该摆在底图的哪个像素

只重做角色那一层、不动房间：
    python art/script/post_look_back.py cow

## 2026-08-28：窗户改成挖空，window 那一层作废

用户令「look_back 中间窗户改为挖空，三格都挖，后面纯透明什么都不放」。
所以：

  · 房间层从 RGB 改成 **RGBA**，三格玻璃的位置 alpha=0 —— 是真的洞，
    不是画一块黑色。洞的形状直接拿 window 那一遍渲染的 alpha 当模板
    （那一遍只有玻璃可见、房间全设 holdout，它的 alpha 就是三格玻璃的
    精确剪影，连抗锯齿边都是现成的），所以铝框和两道竖中挺原样保留。
  · **不再产出 2d/office/look_back_window.png**（那块发白的玻璃 + 外扩辉光）。
    洞后面什么都不放，就没有"玻璃"这一层了。

art/render/look_back/window.png 这一遍**照样要渲**：它现在的用途从"出一张
玻璃贴图"变成"给房间层提供挖洞的模板"。
"""

import io
import json
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import RENDER, TEXTURE, feather, grade, load, save   # noqa: E402

W, H = 2048, 960     # 2026-08-30 从 720 加高（见 art/script/_lib.py 的 SIZES）
PAD = 6                     # 裁切留边，跟 post_char 一致

## 房间那一遍的调色参数。**抽成常量是因为蛇必须用一模一样的一套**（含 seed）——
## 蛇是单独渲的抠像，要跟背景严丝合缝地贴在一起，调色差一点点、颗粒 seed 差一个数，
## 叠上去就看得出是两张图。
ROOM_GRADE = dict(tone=0.14, lift=0.010, gain=1.06, sat=1.02,
                  vig=0.28, gr=0.026, bl=0.22, seed=53)

# 光晕颜色 = 窗户本身的冷白压暗一档。别用纯白：纯白的光晕在黑底上会显得像
# 没做完的 alpha 边，带一点点蓝才像光。
HALO_RGB = np.array([0.60, 0.68, 0.82], dtype=np.float32)


def _blur(a, px):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L")
    return np.asarray(im.filter(ImageFilter.GaussianBlur(px)),
                      dtype=np.float32) / 255.0


def halo(win, tight=(9, 0.55), wide=(38, 0.28)):
    """给窗户层补一圈往外扩的辉光。

    **2026-08-28 起没人调它了** —— 窗户改成挖空，玻璃那一层
    （2d/office/look_back_window.png）作废了。留着这个函数是因为它记着
    "怎么在黑底上把一条白做成像光"的做法：糊两遍取大值、只往外扩、
    边界按原 alpha 混色。哪天窗户又要亮起来，照着用。

    做法：把 alpha 糊两遍（近处紧一点亮一点、远处松一点淡一点），
    取两者的大值当作"光晕 alpha"，再只在原 alpha 之外的地方生效。
    """
    a = win[..., 3]
    g = np.maximum(_blur(a, tight[0]) * tight[1], _blur(a, wide[0]) * wide[1])
    g = np.clip(g * (1.0 - a), 0.0, 1.0)          # 只往外扩，不动玻璃本身

    out = win.copy()
    out[..., 3] = np.clip(a + g, 0.0, 1.0)
    # 玻璃那块保留自己的颜色，光晕那圈用 HALO_RGB —— 按原 alpha 混合，
    # 边界上是连续的，不会出现一圈突变的色环。
    k = a[..., None]
    out[..., :3] = win[..., :3] * k + HALO_RGB[None, None, :] * (1.0 - k)
    return out


## 判定"这块 alpha 是不是一格窗玻璃"的面积下限（像素）。
## 三格玻璃各约 3 万像素；同一遍渲染里还混着一个约 400 像素的应急出口指示灯
## （它也是自发光的，所以一起被渲进了 window 那一层）—— 挖洞只要玻璃，
## 不能顺手把指示灯也挖掉，所以按连通域面积筛。
PANE_MIN_PX = 4000


def pane_mask(win):
    """从 window 那一遍的 alpha 里取出**三格玻璃**的剪影，当挖洞模板。

    直接用整张 alpha 是不行的：那一遍是"只留自发光的东西"，除了三格玻璃
    还有走廊那盏应急出口灯。按连通域筛一遍，只留大块的。
    """
    from scipy import ndimage
    lab, n = ndimage.label(win[..., 3] > 0.5)
    keep = np.zeros(lab.shape, dtype=bool)
    kept = 0
    for i in range(1, n + 1):
        m = lab == i
        if m.sum() >= PANE_MIN_PX:
            keep |= m
            kept += 1
    print("  [window] 连通域 %d 个，其中 %d 个够大（当作窗玻璃）" % (n, kept))
    # 用原始 alpha 而不是二值掩码，把抗锯齿的软边一起带上 ——
    # 拿硬边去挖，窗框内沿会出现一圈锯齿。
    return win[..., 3] * keep


def main():
    room = load("look_back/room")
    # 这间屋子本来就是"手电筒照出来的样子"，不能再压暗（压了洞里就什么都看不见）。
    # 暗角**故意比 office/room 轻**：光束的衰减由 fx/light/torch_on.png 那张
    # 遮罩负责，这里再压一道边缘会叠成两层暗角，光斑外沿糊成一坨。
    out = grade(room, **ROOM_GRADE)

    # ---- 三格窗玻璃挖空（2026-08-28 用户令）
    # 先调色再挖，顺序不能反：grade 的暗角/颗粒是按画幅坐标算的，
    # 挖完再调的话洞边那一圈会被当成"有内容"一起处理。
    win = load("look_back/window")
    hole = pane_mask(win)
    out[..., 3] = np.clip(1.0 - hole, 0.0, 1.0)
    # RGB 原样留着，**不清零**。洞里本来就是黑的（那一遍窗玻璃是隐藏的，
    # 窗外什么都没建），而洞边那一圈是半透明的抗锯齿像素 —— 直 alpha 的 PNG
    # 在这些像素上要靠 RGB 参与插值，清零反而会镶一圈黑边。
    save(out, "office/look_back")          # **RGBA**，不再是 rgb_only
    print("  [window] 挖空 %d 像素（三格玻璃）" % int((hole > 0.5).sum()))

    _drop_window_layer()

    for who in CHARS:
        cutout(who)
    print("[post_look_back] 2d/office/look_back.png 已更新（窗户挖空）")


def _drop_window_layer():
    """删掉作废的 2d/office/look_back_window.png（连 .import 一起）。

    洞后面什么都不放 => 没有"玻璃"这一层了。留着的话下次谁看见这个文件
    又会把它挂回场景里，那就等于把挖开的洞重新糊上。
    """
    for ext in (".png", ".png.import"):
        p = os.path.join(TEXTURE, "office", "look_back_window" + ext)
        if os.path.exists(p):
            os.remove(p)
            print("  [window] 删掉作废的 %s" % os.path.basename(p))


## 这间屋子里可能出现的角色，跟 build_look_back_char.CHARS 对齐。
## 渲了哪只就处理哪只，没渲的自动跳过。
CHARS = ("snack", "cow", "cow_father")


def cutout(who):
    """堆物间里的角色 → 2d/char/<who>/look_back.png

    **整幅先调色再裁切**，顺序不能反。grade 里的暗角是按画幅位置算的、
    颗粒是按画幅坐标撒的 —— 先裁再调，蛇身上的暗角和颗粒就跟背景对不上，
    叠回去边缘会浮出来。跟 post_char 那边同一个道理。

    用的是 ROOM_GRADE 那一套原封不动（**含 seed=53**）：蛇是单独渲的抠像，
    要跟房间底图严丝合缝，调色和颗粒必须同源。

    **不加接触阴影。** post_char 给三只玩偶在脚底合成了一个软椭圆，因为它们
    是站着的、脚下需要一点暗影把人钉在地面上。蛇不一样：它的尾巴本来就
    平铺在地板上，剪影自己就是接触面；再在下面糊一个椭圆，等于给一条贴地的
    尾巴凭空加个影子，反而穿帮。
    """
    anim = sheet(who)          # 有动画帧就出雪碧图，没有才落回单张静帧
    if anim is not None:
        return anim
    src = os.path.join(RENDER, "look_back", who + ".png")
    if not os.path.exists(src):
        print("  [%s] 没渲，跳过（先跑 headless.py -- lookbackchar %s）"
              % (who, who))
        return None
    a = load("look_back/" + who)
    g = grade(a, **ROOM_GRADE)
    g[..., 3] = feather(a[..., 3], 1.0)     # 边缘羽化一点，免得叠上去有锯齿

    alpha = g[..., 3]
    ys, xs = np.where(alpha > 0.02)
    if not len(xs):
        print("  [%s] !! 渲出来是空的" % who)
        return None
    x0, x1 = max(0, xs.min() - PAD), min(W, xs.max() + PAD + 1)
    y0, y1 = max(0, ys.min() - PAD), min(H, ys.max() + PAD + 1)
    p = save(g[y0:y1, x0:x1], "char/%s/look_back" % who)

    place = dict(id="look_back", who=who, x=int(x0), y=int(y0),
                 w=int(x1 - x0), h=int(y1 - y0),
                 cx=round((x0 + x1) / 2.0, 1), cy=round((y0 + y1) / 2.0, 1))
    _write_place(place)
    print("  [%s] %dx%d @ (%d,%d)  本体 %d px  %.0f KB"
          % (who, place["w"], place["h"], x0, y0, int((a[..., 3] > 0.5).sum()),
             os.path.getsize(p) / 1024.0))
    print("  [%s] 摆位：Sprite2D centered=true 时 position = 中心 (%.1f, %.1f)"
          % (who, place["cx"], place["cy"]))
    print("  [%s] 若挂在 居中的底图（2048x960）下面，局部坐标 = (%.1f, %.1f)"
          % (who, place["cx"] - W / 2.0, place["cy"] - H / 2.0))
    return place


def sheet(who):
    """把 <who>_f00..fNN.png 拼成一张雪碧图 -> 2d/char/<who>/look_back.png

    两个不能省的点：

    1. **所有帧裁到同一个矩形**（各帧 alpha 包围盒的并集）。逐帧各裁各的话，
       每帧的裁切原点都不一样，而 Godot 那边一个 Sprite2D 只有一个 position ——
       播起来会自己抖，抖幅正好等于包围盒的变化量。
    2. **调色用跟房间同一套 ROOM_GRADE、同一个 seed**。颗粒是按画幅坐标撒的，
       每帧换 seed 的话噪点会自己跳；固定 seed 之后噪点是"贴在画面上"的，
       跟静止的背景对得上（相机不动，本来就该这样）。

    帧数/行列数从 art/render/look_back/<who>_anim.json 读 —— 那是 Blender 那边
    CHARS 里的规格落地的，别在这儿再抄一份。
    """
    j = os.path.join(RENDER, "look_back", "%s_anim.json" % who)
    if not os.path.exists(j):
        return None
    with io.open(j, encoding="utf-8") as f:
        spec = json.load(f)
    n, cols, rows = spec["frames"], spec["cols"], spec["rows"]
    src = [os.path.join(RENDER, "look_back", "%s_f%02d.png" % (who, i))
           for i in range(n)]
    if not all(os.path.exists(q) for q in src):
        print("  [%s] 帧不全，跳过雪碧图" % who)
        return None

    frames = []
    x0 = y0 = 10 ** 9
    x1 = y1 = -1
    for q in src:
        a = load(q)
        g = grade(a, **ROOM_GRADE)
        g[..., 3] = feather(a[..., 3], 1.0)
        frames.append(g)
        ys, xs = np.where(g[..., 3] > 0.02)
        if len(xs):
            x0, x1 = min(x0, xs.min()), max(x1, xs.max())
            y0, y1 = min(y0, ys.min()), max(y1, ys.max())
    if x1 < 0:
        print("  [%s] !! 每一帧都是空的" % who)
        return None
    x0, y0 = max(0, x0 - PAD), max(0, y0 - PAD)
    x1, y1 = min(W, x1 + PAD + 1), min(H, y1 + PAD + 1)
    cw, ch = x1 - x0, y1 - y0

    out = np.zeros((ch * rows, cw * cols, 4), dtype=np.float32)
    for i, g in enumerate(frames):
        r, c = divmod(i, cols)
        out[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw] = g[y0:y1, x0:x1]
    p = save(out, "char/%s/look_back" % who)

    place = dict(id="look_back", who=who, x=int(x0), y=int(y0),
                 w=int(cw), h=int(ch),
                 cx=round((x0 + x1) / 2.0, 1), cy=round((y0 + y1) / 2.0, 1),
                 frames=n, cols=cols, rows=rows, fps=spec["fps"])
    _write_place(place)
    print("  [%s] 雪碧图 %dx%d = %d格 x %dx%d  裁切原点 (%d,%d)  %.0f KB"
          % (who, cw * cols, ch * rows, n, cw, ch, x0, y0,
             os.path.getsize(p) / 1024.0))
    print("  [%s] snack.gd 里要对上：ANIM_COLS=%d ANIM_ROWS=%d ANIM_FRAMES=%d "
          "ANIM_FPS=%.1f" % (who, cols, rows, n, spec["fps"]))
    print("  [%s] 摆位：挂在 居中的底图（2048x960）下面时，局部坐标 = (%.1f, %.1f)"
          % (who, place["cx"] - W / 2.0, place["cy"] - H / 2.0))
    return place


def _write_place(place):
    """把这只的落位并进 _place.json，**不要覆盖别只的**。

    以前这里是 `json.dumps([place])` 直接砸一个单元素列表 —— 只有蛇一只时
    没问题，两只之后跑谁谁就把另一只的记录抹掉。按 who 合并。
    """
    j = os.path.join(RENDER, "look_back", "_place.json")
    rows = []
    if os.path.exists(j):
        try:
            with io.open(j, encoding="utf-8") as f:
                rows = [r for r in json.load(f)
                        if r.get("who") != place["who"]]
        except Exception:
            rows = []
    rows.append(place)
    with io.open(j, "w", encoding="utf-8") as f:
        f.write(json.dumps(rows, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    # 不带参数 = 房间两张 + 全部角色；带角色名 = 只重做那几只的抠像
    argv = sys.argv[1:]
    if argv:
        for w in argv:
            cutout(w)
    else:
        main()
