# -*- coding: utf-8 -*-
"""
把**在游戏里响得过大**的音效文件直接改小声（用户令 2026-09-08）。

    python quiet_sfx.py            # 只报告，不动文件
    python quiet_sfx.py --write    # 真的重新编码

## 判据不是"文件有多响"，是"**在游戏里**有多响"

同一个文件，代码里给多少 dB 差很多：脚步文件峰值 -0.9 dB，但播的时候是
STEP_DB = -7，落到耳朵里是 -7.9。所以这里算的是

    effective = 文件峰值 + 代码里那个 volume_db

只有 effective 超过天花板的才压，压的量正好是超出的那部分。
本来就在天花板以下的（车流、echo_ping、lights_off、wire_link…）一个字节不动。

## 天花板取 -13 dBFS，这个数**不是我挑的**

界面悬停音是用户自己按耳朵调过的（很轻的素材 +10 dB，见 global.gd 里那段
"音量要加不是减"），它的 effective 峰值是 **-12.9 dBFS**。
拿这个当基准，等于"全部音效对齐到那颗已经调好的按钮音"，
比我凭空定一个数有依据得多。

## 不碰的三类

· **底噪 room_tone**：effective -19，本来就在天花板下面，而且它是衬底不是音效。
· **主菜单音乐 gate.mp3**：音乐不按音效的尺子量（峰值 -3.6 但平均只有 -25.7）。
· **跳杀那一声**：`JUMPSCARE_DB = 0` 边上写着"全作最响的一下，不压"——
  那是有人拍过板的设计决定，压它得先问过用户（memory/design-is-users-call）。
  它现在正好顶在 0.0 dBFS，要不要一起压**报告里单独点出来**。
"""

import io
import os
import re
import subprocess
import sys

ROOT = "D:/godot/project/exp/audio"

## effective 峰值的天花板，dBFS。见文件头。
CEILING = -13.0

## 小于这个量就不值得为它重新编码一遍。
## ogg/mp3 是有损的，压一次就多一次代际损失 —— 为了 1~3 dB 去换一次重编码
## 是亏的，那点差别耳朵基本听不出来，损失却是真的。
MIN_GAIN = 3.0

## 每个文件在代码里**主要**是按多少 dB 播的。没列的按 0.0（AudioStreamPlayer
## 的默认值）——全项目大多数音效都是这样，这也正是它们过大的原因。
##
## 一个文件被好几处用、dB 又不一样时，填**最常见**的那个：
## 脚步有 6 处，5 处是 STEP_DB=-7，另有 roam 的 -9 和 toy1 的 +4，取 -7。
## （toy1 那个 +4 配 -0.9 的峰值本来会削顶到 +3.1；文件压下来之后
##   它自然落回 -2.9，不用再去动那个常量。）
PLAY_DB = {
    # 喘气：**音量是活的**（-80 一路涨到 BREATH_DB=-6，跟着氧气走），
    # 填最响那一档 —— 要量的是"最吵的时候多吵"。见 f4_floor.breath_at()
    # 进值班室前那一页的打字声（night_card.TYPE_DB）
    "ui/type_1.ogg": -2.0,
    "ui/type_2.ogg": -2.0,
    "ui/type_3.ogg": -2.0,
    "sfx/breath.ogg": -6.0,             # BREATH_DB（氧气见底那一刻）
    "sfx/balloon_fill.ogg": -9.0,      # O2_DB（4F 吸氧，f4_fill）
    "sfx/step_concrete_1.ogg": -7.0,
    "sfx/step_concrete_2.ogg": -7.0,
    "sfx/step_concrete_3.ogg": -7.0,
    "sfx/elevator.mp3": -3.72,          # RUN_DB
    "sfx/elevator-button-press.mp3": -5.0,   # BTN_DB
    "sfx/warning.ogg": -4.0,            # WARN_DB / BEEP_DB
    "sfx/intercom_ring.ogg": -9.0,      # RING_DB
    "sfx/intercom_answer.ogg": -4.0,    # ANSWER_DB
    "sfx/intercom_hangup.ogg": -4.0,    # HANGUP_DB
    "sfx/system start.mp3": -3.0,       # BOOT_DB
    "sfx/door_close.mp3": 0.0,          # DOOR_DB=-3 只是其中一处，别处是 0
    "ui/lesiakower-minimalist-button-hover-sound-effect-399749.mp3": 10.0,
    "ui/freesound_community-goodresult-82807.mp3": -12.0,   # code/result_sfx.gd 的 DB_OK
    "sfx/firework_1.wav": -6.0,         # code/fireworks.gd 的 FIRE_DB（三条同一个数）
    "sfx/firework_2.wav": -6.0,
    "sfx/firework_3.wav": -6.0,
}

## 一个字节都不动的
SKIP = {
    "ambience/room_tone.ogg",       # 衬底，播的时候 -18
    "ambience/cam_static.ogg",      # 代码里没人引用
    "ambience/monitor_hum.ogg",     # 同上
    "scene_audio/gate.mp3",         # 音乐，不按音效的尺子量
    "ambience/code_flow.ogg",       # boss 战那一屏的背景音（自制），播的时候 -3
}

## 整个目录都不动。**按前缀而不是列文件名**：
## `jumpscare/` 里的东西会换（2026-09-08 用户就把占位音删了、换成两条真录音），
## 写死文件名的话，换进来的新素材会**悄悄落进"要压"那一档** ——
## 而跳杀边上明写着"全作最响的一下，不压"，那是拍过板的设计决定。
SKIP_DIRS = ("jumpscare/", "ending/")


def rel(p):
    return os.path.relpath(p, ROOT).replace("\\", "/")


def measure(path):
    """返回 (峰值 dB, 平均 dB, 码率 kb/s)。量不出来返回 None。"""
    out = subprocess.run(["ffmpeg", "-i", path, "-af", "volumedetect", "-f", "null", "-"],
                         stderr=subprocess.PIPE, stdout=subprocess.PIPE).stderr.decode(
                                 "utf-8", "replace")
    mx = re.search(r"max_volume: (-?[\d.]+) dB", out)
    mn = re.search(r"mean_volume: (-?[\d.]+) dB", out)
    br = re.search(r"Duration:.*?bitrate: (\d+) kb/s", out, re.S)
    if not mx:
        return None
    return (float(mx.group(1)), float(mn.group(1)) if mn else 0.0,
            int(br.group(1)) if br else 0)


def encode(path, gain_db, bitrate):
    """就地重新编码，音量降 gain_db（负数）。保持原格式和大致码率。"""
    ext = os.path.splitext(path)[1].lower()
    tmp = path + ".tmp" + ext
    if ext == ".wav":
        codec = ["-c:a", "pcm_s16le"]
    elif ext == ".mp3":
        codec = ["-c:a", "libmp3lame", "-b:a", "%dk" % max(128, bitrate)]
    else:
        # vorbis 走**质量档**不走码率：这些音效短到 0.02 秒，
        # 探出来的"码率"没有意义（除以极短的时长会得到很离谱的数）。
        # q7 ≈ 224 kbps，比源文件那几个只高不低。
        codec = ["-c:a", "libvorbis", "-q:a", "7"]
    cmd = (["ffmpeg", "-y", "-i", path, "-af", "volume=%.2fdB" % gain_db]
           + codec + [tmp])
    r = subprocess.run(cmd, stderr=subprocess.PIPE, stdout=subprocess.PIPE)
    if r.returncode != 0 or not os.path.exists(tmp):
        print("    !! 编码失败：" + r.stderr.decode("utf-8", "replace")[-300:])
        return False
    os.replace(tmp, path)
    return True


def main():
    write = "--write" in sys.argv
    rows = []
    for dp, _, fns in os.walk(ROOT):
        for fn in sorted(fns):
            if os.path.splitext(fn)[1].lower() not in (".ogg", ".mp3", ".wav"):
                continue
            p = os.path.join(dp, fn)
            r = rel(p)
            m = measure(p)
            if m is None:
                print("量不出来，跳过：" + r)
                continue
            peak, mean, br = m
            if r in SKIP or r.startswith(SKIP_DIRS):
                rows.append((r, peak, PLAY_DB.get(r, 0.0), 0.0, "不动（见 SKIP）"))
                continue
            db = PLAY_DB.get(r, 0.0)
            eff = peak + db
            gain = min(0.0, CEILING - eff)
            note = ""
            if -gain < MIN_GAIN:
                gain = 0.0
                note = "已经够小"
            rows.append((r, peak, db, gain, note))
            if gain < 0.0 and write:
                encode(p, gain, br)

    print("\n%-52s %7s %7s %8s %8s  %s"
          % ("文件", "峰值", "播放dB", "在游戏里", "要压", ""))
    n = 0
    for r, peak, db, gain, note in rows:
        eff = peak + db
        if gain < 0.0:
            n += 1
        print("%-52s %6.1f  %6.1f  %7.1f  %7.1f  %s"
              % (r, peak, db, eff, gain, note))
    print("\n%s：%d 个文件要压（共 %d 个）"
          % ("已重新编码" if write else "只是报告，没动文件", n, len(rows)))


if __name__ == "__main__":
    main()
