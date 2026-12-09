"""
make_niulai_posters.py —— 把《牛来》的官方海报和剧照转成贴图用的 PNG

    art/lib/ref/niulai/*.jpg  ->  art/lib/ref/niulai/png/*.png

用项目 Python 跑：
    python art/script/make_niulai_posters.py

## 为什么要单独转一道

  · **用户令 2026-08-30「直接 png 贴」** —— 墙上那些海报不再是几何拼的平涂图，
    直接贴电影的官方海报和剧照。
  · 原图最大的一张 3508x4961（3 MB）。墙上那张海报在成图里只占一百多像素，
    留 768 长边已经绰绰有余，而 `save_blend` 会把贴图**打包进 .blend**，
    不缩的话每个 .blend 白白胖几十 MB。
  · JPEG 的块效应在暗场景里会被 EEVEE 的对比度拉出来，转 PNG 顺手断掉这条。

## ⚠️ 版权：这批图跟 art/lib 其它素材**不是一回事**

`art/lib/texture|model|audio` 是 CC0，逐条登记在 `art/lib/LICENSES.md`，随便用。
这里的海报和剧照**版权属于大连境缘文化传媒有限公司 / 信雨萌**，
是用户明确要求贴进游戏的（2026-08-30）。它们会被烤进 `2d/office/room.png`、
`2d/cam/*.png` 这些**随游戏分发**的贴图里。
本作是《牛来》的 FNAF 式同人，这条风险由项目所有者承担；
发行 / 上架前需要另行处理授权。别把这批图当成 CC0 素材复用到别的项目。

## 挑图的原则

猫眼那 5 张标着 "剧照" 的其实全是**官方海报**（水墨风的倒计时系列），
而且 `still_maoyan_04` = `poster_maoyan`、`poster_wikipedia` = `still_maoyan_05`，
两组重复，各只取一张。豆瓣那 18 张才是真剧照，其中 08 和 15 是观众在影院
对着银幕拍的（画面里有座椅和黑边），不要。
"""

import io
import json
import os

from PIL import Image

PROJ = r"D:/godot/project/exp"
SRC = os.path.join(PROJ, "art", "lib", "ref", "niulai")
DST = os.path.join(SRC, "png")

LONG_EDGE = 768           # 长边上限。**别再往上加了**：办公室那张海报在
                          # 2048 宽的成图里只占 135 像素，768 已经是 5.7 倍
                          # 过采样；1280 那版单张 1.8 MB，16 张 19 MB 全要
                          # 打包进 .blend，纯浪费。

## 要转的图 + 一句人话说明它是什么。**顺序就是挑选优先级**，
## detail_niulai.DRESS 按名字点用，不重样。
PICK = [
    # ---- 官方海报（水墨风，竖构图 0.71~0.79）
    ("poster_maoyan",     "官方海报「画见山河 · 美润童心」"),
    ("still_maoyan_05",   "官方海报「牛来」水墨大图"),
    ("still_maoyan_01",   "官方海报 · 倒计时 3 天"),
    ("still_maoyan_02",   "官方海报 · 倒计时 2 天"),
    ("still_maoyan_03",   "官方海报 · 倒计时 1 天"),
    # ---- 片中剧照（横构图 1.33~2.03）
    ("still_douban_01",   "剧照 · 牛来正脸特写"),
    ("still_douban_02",   "剧照 · 黄昏荒漠与枯树"),
    ("still_douban_03",   "剧照 · 洞里两头牛"),
    ("still_douban_04",   "剧照 · 林间湖泊"),
    ("still_douban_06",   "剧照 · 牛妈妈正脸特写"),
    ("still_douban_09",   "剧照 · 白天的树林"),
    ("still_douban_11",   "剧照 · 豹拉正脸特写"),
    ("still_douban_12",   "剧照 · 荒漠上的两个身影"),
    ("still_douban_13",   "剧照 · 暮色林中的豹拉"),
    ("still_douban_14",   "剧照 · 落日下的树丛"),
    ("still_douban_17",   "剧照 · 荒漠上的牛来"),
    # ---- start 场景（B1 活动室）那几张。**跟上面全不重样** ——
    # 用户令「尽可能不重样」，5 张官方海报已经分给夜里那几间房了。
    ("still_douban_07",   "剧照 · 荒漠远景里的牛来"),
    ("still_douban_05",   "剧照 · 雾中的枯树"),
    ("still_douban_10",   "剧照 · 雾黄的林子"),
]

README = """# 《牛来》官方海报 / 剧照 —— **有版权，已按用户要求用进游戏**

版权属于 **大连境缘文化传媒有限公司 / 信雨萌**。

**2026-08-30 规则变更**：用户明确要求「海报直接贴牛来海报」「直接 png 贴」，
所以 `png/` 里这批图会被贴到 3D 场景的海报上、**烤进随游戏分发的贴图**
（`2d/office/room.png`、`2d/cam/*.png`）。

这跟 `art/lib/texture|model|audio` 那几个 **CC0** 目录**不是一回事** ——
那些登记在 `art/lib/LICENSES.md`，任何项目都能用；这里的**一张都不是**。
本作是《牛来》的 FNAF 式同人，这条风险由项目所有者承担，
发行 / 上架前需要另行处理授权。**别把这批图复用到别的项目。**

* `*.jpg` —— 抓下来的原图，来源逐条记在 `_meta.json`（脚本 `fetch_niulai_ref.py`）
* `png/*.png` —— 缩到长边 768 的贴图版，实际贴到墙上的是这一批
  （脚本 `make_niulai_posters.py`，清单在 `png/_posters.json`）

电影本身的资料（剧情、角色、票房）在项目根目录的 `NIULAI.md`。
"""


def main():
    os.makedirs(DST, exist_ok=True)
    out = {}
    for stem, why in PICK:
        src = os.path.join(SRC, stem + ".jpg")
        if not os.path.isfile(src):
            print("  %-20s 源图不在，跳过" % stem)
            continue
        im = Image.open(src).convert("RGB")
        w0, h0 = im.size
        if max(w0, h0) > LONG_EDGE:
            im.thumbnail((LONG_EDGE, LONG_EDGE), Image.LANCZOS)
        p = os.path.join(DST, stem + ".png")
        im.save(p, "PNG", optimize=True)
        w, h = im.size
        out[stem] = dict(w=w, h=h, aspect=round(w / float(h), 4), why=why)
        print("  %-20s %4dx%-4d -> %4dx%-4d  %6.0f KB  %s"
              % (stem, w0, h0, w, h, os.path.getsize(p) / 1024.0, why))
    json.dump(out, io.open(os.path.join(DST, "_posters.json"), "w",
                           encoding="utf-8"), ensure_ascii=False, indent=1)
    io.open(os.path.join(SRC, "README.md"), "w", encoding="utf-8",
            newline="\n").write(README)
    print("共 %d 张 -> %s" % (len(out), DST))


if __name__ == "__main__":
    main()
