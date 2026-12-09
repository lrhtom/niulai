"""
fetch_niulai_ref.py —— 抓《牛来》的参考图到 art/lib/ref/niulai/

**这一批跟 art/lib/ 里别的素材不是一回事。**

`art/lib/texture|model|audio` 那几个目录是 **CC0**，逐条登记在
`art/lib/LICENSES.md` / `audio/SOURCES.md`，可以直接进游戏。
这里抓的是电影《牛来》的**海报和剧照，版权属于大连境缘文化传媒 / 信雨萌**。
所以单开 `ref/` 这个目录，跟 CC0 那几个平级但完全隔离。

**2026-08-30 起它们不再只是参考图**：用户明确要求「海报直接贴牛来海报」，
其中 16 张经 `make_niulai_posters.py` 转成 `ref/niulai/png/*.png` 之后，
贴到了 3D 场景的海报上，会被**烤进随游戏分发的**
`2d/office/room.png` / `2d/cam/*.png`。风险和授权见 `art/lib/LICENSES.md`。

`art/.gdignore` 挡着整个 art 目录，所以 Godot 不会把这些 jpg/png 当资源导入 ——
它们是**给 Blender 当贴图用**的，最终只以渲染结果的形式进游戏。

## 抓哪些、不抓哪些

  ✅ 猫眼的官方海报 + 官方剧照（宣传物料，本来就是发出来给人传的）
  ✅ 维基百科条目里那张海报
  ✅ 豆瓣「剧照」分类里的前 N 张
  ❌ **不做全量镜像**。豆瓣那边 type=S 报了 1300 多张，里面大量是观众在
     影院偷拍的画面 —— 维基条目里"大量影院偷拍上传本来有法律问题"说的就是
     这批。参考图取十几二十张就够看清画风了，没有理由把人家整个相册拖下来。

## 两个接口的坑

  · 猫眼返回的剧照 URL 尾巴上挂着 `?imageMogr2/thumbnail/25`，那是 25 像素的
    缩略图。**但不能把 query 整个去掉** —— pipi.cn 那个图床对不带 imageMogr2
    的请求直接回 400。要换成 `?imageMogr2/quality/100`。
  · 豆瓣的 rexxar API 要 `Referer: https://m.douban.com/movie/` 和移动端 UA，
    少一个就 403。

跑：python art/script/fetch_niulai_ref.py
再跑一次会跳过已经下好的，安全。
"""

import io
import json
import os
import urllib.parse
import urllib.request

PROJ = r"D:/godot/project/exp"
DST = os.path.join(PROJ, "art", "lib", "ref", "niulai")

DOUBAN_ID = "38581618"
MAOYAN_ID = "1455644"
MAX_DOUBAN = 18                  # 够看清画风就行，不做全量镜像
MIN_BYTES = 8 * 1024             # 比这还小的基本是图标 / 占位图

UA_M = ("Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 "
        "Chrome/120 Mobile Safari/537.36")
H_DOUBAN = {"User-Agent": UA_M, "Referer": "https://m.douban.com/movie/"}
H_MAOYAN = {"User-Agent": UA_M, "Referer": "https://m.maoyan.com/"}
H_WIKI = {"User-Agent": "exp-ref/1.0 (personal game project reference)"}


def get(url, headers, binary=False, timeout=40):
    with urllib.request.urlopen(
            urllib.request.Request(url, headers=headers), timeout=timeout) as f:
        b = f.read()
    return b if binary else b.decode("utf-8", "replace")


def full(url):
    """把猫眼图床的缩放参数换成"要大图"。

    它返回的 URL 尾巴上挂的是 `?imageMogr2/thumbnail/25`（25 像素宽，
    当参考等于没有）。**不能整个去掉 query** —— pipi.cn 那个图床对没有
    imageMogr2 参数的请求直接回 400。换成 quality/100 才拿得到原图。"""
    base = url.split("?")[0]
    return base + "?imageMogr2/quality/100"


def collect():
    """返回 [(存成什么名字, 图片URL, 来源说明), ...]。"""
    out = []

    # ---- 猫眼：官方海报 + 官方剧照
    try:
        d = json.loads(get("https://m.maoyan.com/ajax/detailmovie?movieId=" + MAOYAN_ID,
                           H_MAOYAN))
        dm = d.get("detailMovie") or d
        if dm.get("img"):
            out.append(("poster_maoyan.jpg", full(str(dm["img"])), "猫眼官方海报"))
        for i, p in enumerate(dm.get("photos") or [], 1):
            out.append(("still_maoyan_%02d.jpg" % i, full(str(p)), "猫眼官方剧照"))
    except Exception as e:
        print("  猫眼取不到：%s" % e)

    # ---- 维基百科条目里那张海报
    try:
        api = ("https://zh.wikipedia.org/w/api.php?action=query&prop=imageinfo"
               "&generator=images&titles=%s&iiprop=url&format=json&gimlimit=50"
               % urllib.parse.quote("牛来"))
        pages = (json.loads(get(api, H_WIKI)).get("query") or {}).get("pages", {})
        for p in pages.values():
            if not str(p.get("title", "")).lower().endswith((".jpg", ".jpeg", ".png")):
                continue        # 页面上那两个 svg 是维基自己的界面图标
            u = (p.get("imageinfo") or [{}])[0].get("url")
            if u:
                out.append(("poster_wikipedia.jpg", u, "维基百科条目配图"))
    except Exception as e:
        print("  维基取不到：%s" % e)

    # ---- 豆瓣剧照，**只取前 MAX_DOUBAN 张**
    try:
        d = json.loads(get(
            "https://m.douban.com/rexxar/api/v2/movie/%s/photos?type=S&start=0&count=%d"
            % (DOUBAN_ID, MAX_DOUBAN), H_DOUBAN))
        print("  豆瓣剧照共 %s 张，按上限只取 %d 张" % (d.get("total"), MAX_DOUBAN))
        for i, p in enumerate(d.get("photos") or [], 1):
            img = p.get("image") or {}
            u = (img.get("large") or img.get("normal") or {}).get("url")
            if u:
                out.append(("still_douban_%02d.jpg" % i, u, "豆瓣剧照"))
    except Exception as e:
        print("  豆瓣取不到：%s" % e)
    return out


## README **不在这儿写**。
##
## 这个目录的 README.md 由 `make_niulai_posters.py` 负责 —— 那边才知道
## 最终有哪几张被贴进了游戏、许可怎么表述。两个脚本都写同一个文件的话，
## 谁后跑谁说了算，先跑的那份说明会被无声地盖掉
## （2026-08-30 差点就这么把"已按用户要求用进游戏"那版说明冲掉）。


def main():
    os.makedirs(DST, exist_ok=True)
    items = collect()
    meta = {"about": "电影《牛来》参考图。版权属大连境缘文化传媒 / 信雨萌，"
                     "仅供美术参考，不得用于游戏。",
            "douban_subject": DOUBAN_ID, "maoyan_movie": MAOYAN_ID, "files": {}}
    mp = os.path.join(DST, "_meta.json")
    if os.path.isfile(mp):
        try:
            meta["files"] = json.load(io.open(mp, encoding="utf-8")).get("files", {})
        except Exception:
            pass
    ok = 0
    for name, url, why in items:
        p = os.path.join(DST, name)
        if os.path.isfile(p) and os.path.getsize(p) >= MIN_BYTES:
            ok += 1
            continue
        try:
            hdr = H_DOUBAN if "doubanio" in url else (
                H_WIKI if "wikimedia" in url or "wikipedia" in url else H_MAOYAN)
            blob = get(url, hdr, binary=True)
        except Exception as e:
            print("  %-24s 失败 %s" % (name, e))
            continue
        if len(blob) < MIN_BYTES:
            print("  %-24s 只有 %d 字节，八成是缩略图/占位图，跳过" % (name, len(blob)))
            continue
        open(p, "wb").write(blob)
        meta["files"][name] = {"url": url, "from": why, "bytes": len(blob)}
        print("  %-24s %7.1f KB  %s" % (name, len(blob) / 1024.0, why))
        ok += 1
    json.dump(meta, io.open(mp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("共 %d 张，落在 %s" % (ok, DST))


if __name__ == "__main__":
    main()
