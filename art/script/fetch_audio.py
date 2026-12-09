"""
fetch_audio.py —— 批量抓 CC0 音效到 art/lib/audio/

跟 fetch_assets.py 同一套规矩：**只用免 API key 的 CC0 源**，下完立刻登记许可。
  · Kenney   https://kenney.nl   全站 CC0，可商用免署名（我们仍然登记）

Freesound 试过了，要 OAuth key（裸请求 401），而且站上大部分是 CC-BY 不是 CC0，
不走它。

用法：
    python art/script/fetch_audio.py list        # 只列包和体积，不下载
    python art/script/fetch_audio.py fetch       # 按 PACKS 下载 + 解压
    python art/script/fetch_audio.py index       # 只重新生成清单/许可登记

产出：
    art/lib/audio/<pack>/**.ogg|wav   下载解压的原件（工程区，不进游戏）
    art/lib/audio/_inventory.txt      全部文件的清单，挑素材时按它翻
    audio/SOURCES.md                  来源 + 许可登记

**下载来的原件不直接进游戏**：按 memory/art-asset-folders.md 的分层，
art/lib/ 是源、audio/ 才是 Godot 引用的成品。挑中哪个再复制/处理进
audio/{sfx,ui,ambience,jumpscare,music}/。

## 覆盖范围说明（重要）

Kenney 的音频是**界面/街机向**的，本作需要的东西它只盖得住一部分：
  ✅ 页签点击、按钮按下、切摄像头的哒声 —— interface-sounds / ui-audio
  ✅ 门到位的闷响、撞击 —— impact-sounds
  🔶 平板伺服、电子嗡鸣 —— sci-fi-sounds / digital-audio 里能挑出勉强能用的
  ❌ 卷帘门的金属滚动、日光灯嗡鸣、CCTV 雪花底噪、地下室房间底噪、
     跳杀尖啸、6 点的收工钟 —— 免 key 的 CC0 源里没有对口的

缺的那一档要么找有 key 的库（Freesound CC0 筛选），要么按本项目一贯的路子
自己合成（UI 图、贴图、模型全是脚本生成的，音频同理可做，而且时长能直接对齐
代码里已经定死的节奏：门 9 帧、平板 0.38/0.30 秒、跳杀 16 帧 @24fps）。
"""

import io
import os
import re
import sys
import urllib.request
import zipfile

PROJ = r"D:/godot/project/exp"
LIB = os.path.join(PROJ, "art", "lib", "audio")
SOURCES = os.path.join(PROJ, "audio", "SOURCES.md")
UA = {"User-Agent": "exp-audio/1.0 (personal game project)"}
TODAY = "2026-08-27"

# 挑过的：只要跟"值班室里的电子设备 + 金属门"沾边的。
# 故意不要 music-jingles / rpg-audio / casino-audio / voiceover-pack ——
# 街机欢快调子和奇幻音效跟夜里的地下值班室完全不搭。
PACKS = [
    ("interface-sounds", "界面音：页签切换、按钮按下、确认/取消"),
    ("ui-audio",         "界面音补充：滴答、开关、面板反馈"),
    ("impact-sounds",    "撞击/闷响：卷帘门到位、重物落地"),
    ("sci-fi-sounds",    "电子嗡鸣、伺服、扫描 —— 平板和监控用得上"),
    ("digital-audio",    "数字故障音、噪点爆音 —— 切画面的干扰"),
]


def _get(url, binary=False):
    with urllib.request.urlopen(
            urllib.request.Request(url, headers=UA), timeout=60) as f:
        b = f.read()
    return b if binary else b.decode("utf-8", "replace")


def zip_url(slug):
    """下载地址藏在资源页里（那个 "Continue without donating" 链接），
    不是可拼的固定路径 —— 中间有一段内容哈希，只能现抓。"""
    h = _get("https://kenney.nl/assets/" + slug)
    m = re.search(r"id='donate-text' href='([^']+\.zip)'", h)
    cc0 = "for free, CC0 licensed" in h
    n = re.search(r"\((\d+) assets\)", h)
    return (m.group(1) if m else None), cc0, int(n.group(1)) if n else 0


def do_list():
    for slug, why in PACKS:
        url, cc0, n = zip_url(slug)
        print("%-18s %-3s 个  CC0=%-5s  %s" % (slug, n or "?", cc0, why))
        print("    %s" % (url or "没找到下载链接"))


def do_fetch():
    os.makedirs(LIB, exist_ok=True)
    got = []
    for slug, why in PACKS:
        dst = os.path.join(LIB, slug)
        url, cc0, n = zip_url(slug)
        if url is None:
            print("  %-18s 没找到下载链接，跳过" % slug)
            continue
        if not cc0:
            # 许可不是 CC0 就不下 —— 宁可少一个包，也不给项目埋许可雷
            print("  %-18s 许可不是 CC0，跳过" % slug)
            continue
        if os.path.isdir(dst) and os.listdir(dst):
            print("  %-18s 已存在，跳过" % slug)
            got.append((slug, why, url))
            continue
        blob = _get(url, binary=True)
        with zipfile.ZipFile(io.BytesIO(blob)) as z:
            names = [x for x in z.namelist()
                     if x.lower().endswith((".ogg", ".wav", ".mp3"))]
            for name in names:
                out = os.path.join(dst, os.path.basename(name))
                os.makedirs(os.path.dirname(out), exist_ok=True)
                with open(out, "wb") as f:
                    f.write(z.read(name))
        print("  %-18s %5.1f MB -> %d 个音频" % (slug, len(blob) / 1048576.0,
                                                len(names)))
        got.append((slug, why, url))
    return got


def do_index():
    """扫一遍 art/lib/audio/，出清单 + 写许可登记。"""
    lines, total = [], 0
    for slug, why in PACKS:
        d = os.path.join(LIB, slug)
        if not os.path.isdir(d):
            continue
        fs = sorted(f for f in os.listdir(d)
                    if f.lower().endswith((".ogg", ".wav", ".mp3")))
        total += len(fs)
        lines.append("# %s  (%d)  %s" % (slug, len(fs), why))
        lines += ["    " + f for f in fs]
        lines.append("")
    with io.open(os.path.join(LIB, "_inventory.txt"), "w",
                 encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))

    md = ["# 音效来源与许可登记", "",
          "本文件跟 `art/lib/LICENSES.md` 一个作用：**每下一个素材，同一次操作里就登记**，",
          "别攒着以后补。约定见 memory/art-asset-folders.md。", "",
          "原件在 `art/lib/audio/<pack>/`（工程区，不进游戏）；挑中的才处理进",
          "`audio/{sfx,ui,ambience,jumpscare,music}/`。全部文件清单见",
          "`art/lib/audio/_inventory.txt`。", "",
          "| 包 | 来源 | 许可 | 下载日期 | 文件数 | 用途 |",
          "|---|---|---|---|---|---|"]
    for slug, why in PACKS:
        d = os.path.join(LIB, slug)
        if not os.path.isdir(d):
            continue
        cnt = len([f for f in os.listdir(d)
                   if f.lower().endswith((".ogg", ".wav", ".mp3"))])
        md.append("| %s | https://kenney.nl/assets/%s | CC0 1.0 | %s | %d | %s |"
                  % (slug, slug, TODAY, cnt, why))
    md += ["", "CC0 1.0 可商用、免署名。这里登记是为了自查来源，不是许可要求。", "",
           "## 还缺的（免 key 的 CC0 源里没有对口素材）", "",
           "| 需要 | 用在哪 | 时长要求 |",
           "|---|---|---|",
           "| 卷帘门金属滚动 + 到位闷响 | 左右门开关 | 9 帧，60Hz 下约 150ms |",
           "| 平板举起/放下的伺服声 | 监控平板 | 0.38s / 0.30s，见 cam.gd |",
           "| CCTV 雪花底噪（可循环） | 监控画面常驻 | 循环 |",
           "| 日光灯嗡鸣 + 地下室房间底噪 | 办公室常驻 | 循环 |",
           "| 跳杀尖啸 | toy1.jumpscares() | 0.667s + 0.4s 定格 |",
           "| 整点报时 / 6 点收工钟 | Global.hour_changed | 一次性 |",
           "| 低电量警告 | 电量见底 | 一次性/循环 |", ""]
    os.makedirs(os.path.dirname(SOURCES), exist_ok=True)
    with io.open(SOURCES, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(md))
    print("[fetch_audio] 共 %d 个音频文件" % total)
    print("  清单 art/lib/audio/_inventory.txt")
    print("  许可 audio/SOURCES.md")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "list":
        do_list()
    elif cmd == "fetch":
        do_fetch()
        do_index()
    elif cmd == "index":
        do_index()
    else:
        print("用法: fetch_audio.py [list|fetch|index]")
