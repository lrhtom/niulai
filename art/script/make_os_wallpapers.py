"""
make_os_wallpapers.py —— 「牛来 OS」的桌面壁纸

    art/lib/ref/niulai/*.jpg  ->  2d/ui/os/wall/*.png   （2560x1600）

用项目 Python 跑（**不是 Blender**，这一趟只有 PIL 在干活）：

    python art/script/make_os_wallpapers.py

## 这是什么

用户令 2026-09-07：「将相关页面全部重写为类似 windows 系统布局，
**背景是牛来的海报**」。壁纸就是这批图。

片源已经在盘上了 —— `art/lib/ref/niulai/` 里那 5 张**官方水墨海报**
（`fetch_niulai_ref.py` 抓的，清单见 `make_niulai_posters.py` 的 PICK）。
那边那一趟是缩到长边 768 贴到 3D 墙上的画框里；这一趟不一样，
**壁纸是全屏的**，得按视口原尺寸出图。

## 只取海报，不取剧照

`PICK` 里还有 11 张豆瓣剧照，这儿一张都没用 —— 用户说的是"牛来的**海报**"，
而且剧照源图只有 1080 宽，铺到 2560 宽是 2.4 倍上采样，糊得能看出来。
5 张官方海报最小的 1728 宽、最大的 3508 宽，缩不放大。

## 版面：模糊铺底 + 海报居中

海报是竖构图（0.71~0.79），桌面是 1.6 —— **直接裁成 1.6 会把海报切掉一多半**，
"背景是海报"这件事就没了（memory/props-must-be-recognizable：
用户验收看的是「这是什么」）。所以走播放器"正在播放"那一套：

    · 底：同一张图裁满全屏 -> 高斯模糊 -> 压暗到 BACKDROP_DIM
    · 面：整张海报按高度 POSTER_H 等比缩放、居中，四周一圈细边 + 投影

这样海报是**完整**的，而模糊底把两侧填满、颜色还跟海报一致。

## 压暗是必须的，不是审美

桌面上要摆图标和任务栏，字是琥珀 / 青蓝那两色。海报本身是浅色水墨，
不压暗的话图标文字在上面几乎看不见。BACKDROP_DIM / POSTER_DIM 两档
分开给 —— 底可以压很狠（反正是糊的），海报本身只压一点点，
不然就成了"一张看不清的海报"。

## 为什么不在引擎里合成

模糊要写 shader、两层要各自算 aspect、还要在每次换壁纸时重跑一遍。
烤成图是一次性的，运行时就是一个 TextureRect 贴一张图。
换一张海报就重跑这个脚本。
"""

import io
import json
import os

from PIL import Image, ImageEnhance, ImageFilter

PROJ = r"D:/godot/project/exp"
SRC = os.path.join(PROJ, "art", "lib", "ref", "niulai")
DST = os.path.join(PROJ, "2d", "ui", "os", "wall")

## 出图尺寸 = 项目视口（project.godot 的 viewport_width/height）。
## 桌面壁纸是全屏铺的，比视口小就等于让引擎上采样。
W, H = 2560, 1600

## 模糊底：先裁满全屏，再糊，再压暗。
BLUR = 56
BACKDROP_DIM = 0.30

## 海报本体占屏幕高度的比例 + 压暗档。
## 0.84 留出上下各 8% 的空当 —— 顶上要透气，底下 96 px 是任务栏。
POSTER_H = 0.84
POSTER_DIM = 0.82

## 海报四周那圈细边（像素）和它的颜色。**不是装饰** ——
## 海报和模糊底是同一张图同样的色，不描边的话边界糊在一起、
## 看不出"这儿摆着一张海报"。
EDGE = 5
EDGE_RGB = (232, 205, 160)

## 投影：往右下偏这么多、糊这么多、这么黑。
SHADOW_OFF = 18
SHADOW_BLUR = 26
SHADOW_A = 150

## ## 壁纸清单
##
## `id` 会写进存档（`PlayersData` 的 `os_wall`），**改名等于把老存档
## 选的那张弄丢**（丢了会退回 DEFAULT_ID，不会崩，但玩家的选择没了）。
##
## 第一条是默认壁纸。顺序 = 设置页里格子的顺序。
WALLS = [
    ("shanhe", "poster_maoyan", "官方海报「画见山河 · 美润童心」"),
    ("shuimo", "still_maoyan_05", "官方海报「牛来」水墨大图"),
    ("d3", "still_maoyan_01", "官方海报 · 倒计时 3 天"),
    ("d2", "still_maoyan_02", "官方海报 · 倒计时 2 天"),
    ("d1", "still_maoyan_03", "官方海报 · 倒计时 1 天"),
]

## 设置页里那排小格子。**单独出一张缩略图**，不要让引擎把 2560x1600 的大图
## 缩到 300 宽去画 —— 五张全屏图同时挂在一个窗口里，显存和解码都不划算。
THUMB_W = 384


def _backdrop(im):
    """裁满全屏 + 模糊 + 压暗的底。"""
    sw, sh = im.size
    s = max(W / float(sw), H / float(sh))
    bd = im.resize((max(1, int(sw * s + 0.5)), max(1, int(sh * s + 0.5))),
                   Image.LANCZOS)
    # 竖构图往上偏一点取景：海报的主体（牛来的脸）一般在上半张，
    # 正中裁会把它裁到模糊底的正中间、正好被前面那张海报盖住，白糊一场。
    x = (bd.size[0] - W) // 2
    y = int((bd.size[1] - H) * 0.34)
    bd = bd.crop((x, y, x + W, y + H))
    bd = bd.filter(ImageFilter.GaussianBlur(BLUR))
    return ImageEnhance.Brightness(bd).enhance(BACKDROP_DIM)


def _poster(im):
    """按高度缩好、压过暗的海报本体。"""
    sw, sh = im.size
    ph = int(H * POSTER_H)
    pw = max(1, int(sw * ph / float(sh) + 0.5))
    # 极端宽图（万一以后往 WALLS 里塞了横构图）也不许压过屏宽的 88%
    if pw > W * 0.88:
        pw = int(W * 0.88)
        ph = max(1, int(sh * pw / float(sw) + 0.5))
    po = im.resize((pw, ph), Image.LANCZOS)
    return ImageEnhance.Brightness(po).enhance(POSTER_DIM)


def _compose(im):
    out = _backdrop(im).convert("RGB")
    po = _poster(im)
    pw, ph = po.size
    px, py = (W - pw) // 2, (H - ph) // 2

    # ---- 投影：单独一层 L 图糊完再贴，别指望 paste 自带柔边
    sh = Image.new("L", (W, H), 0)
    sh.paste(255, (px + SHADOW_OFF - EDGE, py + SHADOW_OFF - EDGE,
                   px + pw + SHADOW_OFF + EDGE, py + ph + SHADOW_OFF + EDGE))
    sh = sh.filter(ImageFilter.GaussianBlur(SHADOW_BLUR))
    sh = sh.point(lambda v: int(v * SHADOW_A / 255.0))
    out = Image.composite(Image.new("RGB", (W, H), (0, 0, 0)), out, sh)

    # ---- 细边 + 海报
    out.paste(Image.new("RGB", (pw + EDGE * 2, ph + EDGE * 2), EDGE_RGB),
              (px - EDGE, py - EDGE))
    out.paste(po, (px, py))
    return out


## ## 浏览器那几页里配的图
##
## `2d/ui/os/img/<名>.png`，由 `code/os/app_browser.gd` 的 `PAGES[i]["img"]` 点用。
## 源可以是电影素材（`art/lib/ref/niulai/*.jpg`），也可以是项目根目录 `promo/`
## 下那批游戏截图 —— 后者本来就是自己渲的，**没有版权问题**。
##
## 单独出一份而不是直接引 `promo/`：那个目录的 png **没有 .import**，
## 也就是引擎根本没导入过它们，运行时 `load()` 拿不到（导出成 pck 之后更没有）。
IMGS = [
    ("poster", "art/lib/ref/niulai/poster_maoyan.jpg", 620,
     "电影官方海报，配在「那部电影」那页"),
]
IMG_DST = os.path.join(PROJ, "2d", "ui", "os", "img")


def _images():
    os.makedirs(IMG_DST, exist_ok=True)
    for name, rel, w, why in IMGS:
        src = os.path.join(PROJ, rel)
        if not os.path.isfile(src):
            print("  img %-8s 源图不在 (%s)，跳过" % (name, rel))
            continue
        im = Image.open(src).convert("RGB")
        h = max(1, int(im.size[1] * w / float(im.size[0]) + 0.5))
        im = im.resize((w, h), Image.LANCZOS)
        p = os.path.join(IMG_DST, name + ".png")
        im.save(p, "PNG", optimize=True)
        print("  img %-8s %4dx%-4d  %6.0f KB  %s"
              % (name, w, h, os.path.getsize(p) / 1024.0, why))


def main():
    os.makedirs(DST, exist_ok=True)
    meta = {"size": [W, H], "default": WALLS[0][0], "walls": []}
    total = 0
    for wid, stem, why in WALLS:
        src = os.path.join(SRC, stem + ".jpg")
        if not os.path.isfile(src):
            print("  %-10s 源图不在 (%s)，跳过" % (wid, stem))
            continue
        im = Image.open(src).convert("RGB")
        big = _compose(im)
        p = os.path.join(DST, wid + ".png")
        big.save(p, "PNG", optimize=True)

        th = big.resize((THUMB_W, int(THUMB_W * H / float(W) + 0.5)),
                        Image.LANCZOS)
        pt = os.path.join(DST, wid + "_t.png")
        th.save(pt, "PNG", optimize=True)

        kb = (os.path.getsize(p) + os.path.getsize(pt)) / 1024.0
        total += kb
        meta["walls"].append({"id": wid, "src": stem, "why": why})
        print("  %-10s <- %-16s %4dx%-4d  %6.0f KB  %s"
              % (wid, stem, im.size[0], im.size[1], kb, why))

    _images()
    json.dump(meta, io.open(os.path.join(DST, "_walls.json"), "w",
                            encoding="utf-8"), ensure_ascii=False, indent=1)
    print("共 %d 张，%.1f MB -> %s" % (len(meta["walls"]), total / 1024.0, DST))
    print("⚠ 版权：这批海报属于大连境缘文化传媒 / 信雨萌，见 NIULAI.md「素材那件事」")


if __name__ == "__main__":
    main()
