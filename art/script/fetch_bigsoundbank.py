"""
fetch_bigsoundbank.py —— 从 BigSoundBank 抓 CC0 音效到 art/lib/audio/bigsoundbank/

跟 fetch_audio.py（Kenney）同一套规矩：**只用免 API key 的 CC0 源**，
下完立刻登记许可（audio/SOURCES.md）。

## 为什么要多一个源

Kenney 音频类一共 13 个包，跟本作沾边的 5 个 fetch_audio.py 已经全下了，
**里面没有任何电话 / 对讲机 / 门口对讲的东西** —— 它那批是界面音和街机音。
BigSoundBank（作者 Joseph SARDIN）逐条标 "CC0 (public domain): Free and
royalty-free"，免注册、有直链，正好补上这一档。

OpenGameArt 也试过：它的 advanced-search 用脚本拿不到结果页（返回的 HTML
里只有 FAQ 链接），要人工翻，先不走。Freesound / Pixabay 都要 key。

## 直链规律

    音频   https://bigsoundbank.com/UPLOAD/ogg/<4位ID>.ogg
    页面   https://bigsoundbank.com/sound-<4位ID>.html

**ID 两处都要 4 位补零**（`0589` 不是 `589`），而且页面前缀是 `sound-`。
写成 `s589.html` 会 404 —— 站上还有 `<slug>-s2373.html` 和
`detail-2373-<slug>.html` 两种能用的写法，但它们都要知道标题 slug，
只有 `sound-<ID>.html` 是光凭 ID 就能拼出来的。

`wav` 那个目录不存在（试过 404），能直接拿的是 ogg / mp3 / m4a / flac 等；
取 ogg —— 工程里 audio/ 全是 Ogg Vorbis，少一次转码。

跑：python art/script/fetch_bigsoundbank.py
再跑一次会跳过已下好的，安全。
"""

import io
import json
import os
import re
import urllib.request

PROJ = r"D:/godot/project/exp"
DST = os.path.join(PROJ, "art", "lib", "audio", "bigsoundbank")
UA = {"User-Agent": "Mozilla/5.0 (exp-audio/1.0; personal game project)"}

# (4位ID, 存成什么名字, 为什么要它)
PICKS = [
    # ---- 门口对讲机来电铃（电子双音 1615/1254 Hz），三条选一条做循环铃声
    ("2373", "intercom_ringtone_1", "门口对讲机来电铃 #1，有声段 420ms"),
    ("2374", "intercom_ringtone_2", "门口对讲机来电铃 #2，有声段 460ms"),
    ("2375", "intercom_ringtone_3", "★门口对讲机来电铃 #3，有声段 660ms —— 铃声用它"),
    # ---- 手持对讲机（Midland G7）自己的声音
    ("0589", "wt_start", "对讲机开机音，10.6s"),
    ("0590", "wt_keypad_tones", "★对讲机按键音 13 段（12 段 650Hz + 1 段 1950Hz）—— 挂断音用它"),
    ("0591", "wt_conversation", "对讲机通话底噪，26s"),
    ("0593", "wt_buzzer_low", "对讲机震动在木桌上（低频 147Hz），不是铃声，备着"),
    ("0594", "wt_buzzer_high", "对讲机震动在木桌上（高频 138Hz），同上"),
    # ---- 挂断候选：公用电话听筒摔回挂钩的机械咔哒
    ("3353", "phone_hung_up_1", "电话挂机 #1"),
    ("3354", "phone_hung_up_2", "电话挂机 #2"),
    ("3355", "phone_hung_up_3", "电话挂机 #3"),
    ("3356", "phone_hung_up_4", "电话挂机 #4"),
    ("3368", "booth_hung_up_1", "公用电话挂机 #1，单个干净瞬态 220ms"),
    ("3369", "booth_hung_up_2", "公用电话挂机 #2"),
    ("3370", "booth_hung_up_3", "公用电话挂机 #3"),
    ("3371", "booth_hung_up_4", "公用电话挂机 #4"),
    # ---- 跳杀那一声的候选（2026-09-08）。链路已经接通（global.play_jumpscare_sfx），
    #      现在响的是占位的 zap1，缺的就是这一条真素材。六条不同路子，挑一条。
    ("1626", "js_lynx_reverse", "倒放的猞猁嘶叫，11s —— 兽类嘶吼，跟五只玩偶最搭"),
    ("1762", "js_piha_scream", "尖叫伞鸟，极亮极尖的一声"),
    ("2107", "js_zombie_2", "丧尸低吼 #2，短促带喉音"),
    ("2111", "js_zombie_6", "丧尸低吼 #6"),
    ("0475", "js_horrible_laugh", "恐怖笑声 #1"),
    ("1662", "js_girl_howl", "女孩尖叫 #1 —— 最经典的那一档"),
]


def _get(url, binary=False, timeout=60):
    with urllib.request.urlopen(
            urllib.request.Request(url, headers=UA), timeout=timeout) as f:
        b = f.read()
    return b if binary else b.decode("utf-8", "replace")


def check_license(sid):
    """逐条回页面核许可。**不信任"整站 CC0"这种说法** —— 站点政策会变，
    而且我们要的是"下载这一天，这一条确实写着 CC0"这个留痕。
    返回 (许可原文, 页面标题, 页面URL)。"""
    url = "https://bigsoundbank.com/sound-%s.html" % sid
    try:
        h = _get(url, timeout=30)
    except Exception as e:
        return ("取页面失败：%s" % e, "", url)
    m = re.search(r"(CC0[^<]{0,60})", h)
    t = re.search(r"<title>([^<]+)</title>", h)
    return (m.group(1).strip() if m else "页面上没写 CC0",
            (t.group(1).strip() if t else ""), url)


def main():
    os.makedirs(DST, exist_ok=True)
    meta = {}
    mp = os.path.join(DST, "_meta.json")
    if os.path.isfile(mp):
        meta = json.load(io.open(mp, encoding="utf-8"))
    for sid, name, why in PICKS:
        lic, title, page = check_license(sid)
        if not lic.startswith("CC0"):
            # 许可不是 CC0 就不下 —— 宁可少一条，也不给项目埋许可雷
            print("  %-22s 许可核不过（%s），跳过" % (name, lic[:40]))
            continue
        out = os.path.join(DST, name + ".ogg")
        if os.path.isfile(out) and os.path.getsize(out) > 0:
            n = os.path.getsize(out)
        else:
            try:
                blob = _get("https://bigsoundbank.com/UPLOAD/ogg/%s.ogg" % sid,
                            binary=True)
            except Exception as e:
                print("  %-22s 下载失败 %s" % (name, e))
                continue
            open(out, "wb").write(blob)
            n = len(blob)
        meta[sid] = {"name": name, "why": why, "license": lic,
                     "title": title, "page": page, "bytes": n}
        print("  %-22s %6d B  %s" % (name, n, lic))
    json.dump(meta, io.open(mp, "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)
    print("共 %d 条，元数据写到 %s" % (len(meta), mp))


if __name__ == "__main__":
    main()
