"""
install_audio.py —— 从 art/lib/audio/ 挑素材装进 audio/

按 memory/art-asset-folders.md 的分层：`art/lib/` 是下载来的原件（工程区，
被 art/.gdignore 挡着不进 Godot），`audio/` 才是游戏引用的成品。这个脚本就是
两者之间那一步「挑 + 改名 + 登记」。

**挑的依据是时长对得上代码里已经定死的节奏**，不是听感拍脑袋：
    门 9 帧 @60Hz  ≈ 150ms   -> impactMetal_heavy_000 = 168ms
    平板上翻 0.38s（cam.gd T_RAISE）-> maximize_006    = 380ms
    平板下翻 0.30s（cam.gd T_LOWER）-> switch11        = 297ms
时长是解析 Ogg 最后一页的 granule position 量出来的，不是估的。

跑：python art/script/install_audio.py
再跑一次会覆盖，安全。

## 名字里带 _placeholder_ 的是占位

免 key 的 CC0 源里没有真正对口的素材（跳杀尖啸、卷帘门金属滚动、日光灯嗡鸣），
拿气质最近的先顶上，方便先把播放链路搭通。缺口清单在 audio/SOURCES.md。
"""

import io
import os
import shutil
import struct

PROJ = r"D:/godot/project/exp"
LIB = os.path.join(PROJ, "art", "lib", "audio")
DST = os.path.join(PROJ, "audio")
TODAY = "2026-08-27"

# (目标相对路径, 源包/源文件, 用途说明)
PICKS = [
    # ---- 界面
    ("ui/tab_switch.ogg",     "interface-sounds/select_001",  "左屏页签 ALL DATA / HOW TO PLAY 切换"),
    ("ui/btn_hover.ogg",      "interface-sounds/tick_001",    "按钮悬停，极短的一下"),
    ("ui/btn_press.ogg",      "interface-sounds/click_001",   "通用按钮按下"),
    ("ui/btn_confirm.ogg",    "interface-sounds/confirmation_001", "结算屏 RETRY NIGHT"),
    ("ui/btn_back.ogg",       "interface-sounds/back_001",    "返回 / 取消"),
    ("ui/btn_error.ogg",      "interface-sounds/error_001",   "点了没用的东西"),

    # ---- 玩法
    ("sfx/door_close.ogg",    "sci-fi-sounds/doorClose_000",  "卷帘门放下（动画 9 帧，声音可以更长，尾音继续）"),
    ("sfx/door_open.ogg",     "sci-fi-sounds/doorOpen_000",   "卷帘门升起"),
    ("sfx/door_thud.ogg",     "impact-sounds/impactMetal_heavy_000", "门到位的金属闷响，168ms ≈ 9 帧动画时长"),
    ("sfx/cam_up.ogg",        "interface-sounds/maximize_006", "备用：只给上翻用的 380ms 版，当前没接"),
    ("sfx/cam_up_down.ogg",   "ui-audio/switch11",            "平板翻转，上下共用这一个（cam.gd 的 S_FLIP）"),
    ("sfx/cam_switch.ogg",    "interface-sounds/glitch_001",  "切摄像头的瞬间干扰，20ms"),
    ("sfx/cam_switch_alt.ogg", "interface-sounds/scratch_001", "切摄像头备选，更粗糙"),
    ("sfx/step_concrete_1.ogg", "impact-sounds/footstep_concrete_000", "玩偶脚步（混凝土）"),
    ("sfx/step_concrete_2.ogg", "impact-sounds/footstep_concrete_001", "同上，轮换用"),
    ("sfx/step_concrete_3.ogg", "impact-sounds/footstep_concrete_002", "同上，轮换用"),
    # 手电筒：按下 / 松开各一个，**不共用**。挑的时候量的是波形不是听感，
    # 三条硬指标（顺序就是重要性）：
    #   1. **起始时刻 < 6ms** —— 这条把大半个 ui-audio/switch* 家族刷掉了：
    #      switch17 前面有整整 102ms 静音，按下去要过 0.1 秒才响；
    #      switch20/23/25 更夸张，120~140ms。量"有声段多长"是看不出这个的，
    #      得量"从第几毫秒开始响"。
    #   2. **单个瞬态** —— interface-sounds/switch_00X 那一族全是"一来一回"
    #      （按下…静音…抬起两段咔哒烤在一个文件里），当单次按键会多响一下；
    #      ui-audio/click2 是一串连响；toggle_00X 是电子哔声不是机械声。
    #   3. **谱心低** —— 越暗越像手里的机械开关，越亮越像界面提示音。
    # 最后这一对：同一族、都从 0.0ms 起响、都是单瞬态，按下比松开更响更实。
    #   click4  38ms 峰值0.82 谱心5249Hz  -> 按下
    #   click1  44ms 峰值0.71 谱心3765Hz  -> 松开（回弹，更轻更闷）
    ("sfx/torch_on.ogg",      "ui-audio/click4",              "手电筒按下（按住才亮，见 look_back.gd）"),
    ("sfx/torch_off.ogg",     "ui-audio/click1",              "手电筒松开，回弹那一下，比按下轻"),
    ("sfx/power_warn.ogg",    "interface-sounds/bong_001",    "低电量提示"),
    ("sfx/power_out.ogg",     "digital-audio/lowDown",        "电量见底、系统掉电"),

    # ---- 环境（都要在导入面板勾 Loop）
    ("ambience/room_tone.ogg",  "sci-fi-sounds/spaceEngineLow_000", "值班室底噪，5 秒可循环"),
    ("ambience/monitor_hum.ogg", "sci-fi-sounds/computerNoise_002", "显示器/机柜嗡鸣，5 秒可循环"),
    ("ambience/cam_static.ogg", "sci-fi-sounds/computerNoise_000",  "监控画面雪花底噪，5 秒可循环"),

    # ---- 跳杀（**占位**，不是真尖啸）
    ("jumpscare/_placeholder_screech.ogg", "digital-audio/zap1",
     "占位：CC0 源里没有真尖啸，先拿它顶着把链路搭通"),
]


def dur_ms(path):
    """解析 Ogg Vorbis 头拿时长，不装任何库。

    时长 = 最后一个 Ogg page 的 granule position / 采样率。granule 就是
    已解码的采样数，所以这个值对 Vorbis 是精确的，不是按码率估的。
    """
    try:
        with open(path, "rb") as f:
            head = f.read(4096)
            i = head.find(b"\x01vorbis")
            if i < 0:
                return -1
            rate = struct.unpack("<I", head[i + 12:i + 16])[0]
            f.seek(0, 2)
            end = f.tell()
            f.seek(max(0, end - 65536))
            tail = f.read()
            j = tail.rfind(b"OggS")
            if j < 0:
                return -1
            gran = struct.unpack("<q", tail[j + 6:j + 14])[0]
            return gran * 1000.0 / rate
    except Exception:
        return -1


def main():
    rows, missing = [], []
    for rel, src, why in PICKS:
        s = os.path.join(LIB, src + ".ogg")
        if not os.path.exists(s):
            missing.append(src)
            continue
        d = os.path.join(DST, rel)
        os.makedirs(os.path.dirname(d), exist_ok=True)
        shutil.copyfile(s, d)
        rows.append((rel, src, dur_ms(d), why))

    for rel, src, ms, why in rows:
        print("  %-38s %6.0f ms   <- %s" % (rel, ms, src))
    if missing:
        print("  缺源文件（先跑 fetch_audio.py fetch）：", missing)
    print("[install_audio] 装了 %d 个到 audio/" % len(rows))
    _append_sources(rows)
    return rows


def _append_sources(rows):
    """把「成品文件 <- 哪个原件」这张对照表追加进 audio/SOURCES.md。

    许可登记的意义在于**能倒查**：光记"用了 Kenney 某个包"不够，
    得能从游戏里的 audio/sfx/door_thud.ogg 一路查回它是哪个包的哪个文件。
    """
    p = os.path.join(DST, "SOURCES.md")
    base = io.open(p, encoding="utf-8").read() if os.path.exists(p) else ""
    mark = "## 成品对照表"
    base = base.split(mark)[0].rstrip() + "\n\n"
    md = [mark, "",
          "`audio/` 里每个文件是从 `art/lib/audio/` 的哪个原件来的。全部 CC0 1.0。",
          "时长是解析 Ogg granule 量出来的，不是估的。", "",
          "| 成品 | 时长 | 原件 | 用途 |", "|---|---|---|---|"]
    for rel, src, ms, why in rows:
        md.append("| `audio/%s` | %.0f ms | %s | %s |" % (rel, ms, src, why))
    md += ["", "带 `_placeholder_` 前缀的是占位，等真素材到位要换掉。", ""]
    io.open(p, "w", encoding="utf-8", newline="\n").write(base + "\n".join(md))
    print("  对照表已写入 audio/SOURCES.md")


if __name__ == "__main__":
    main()
