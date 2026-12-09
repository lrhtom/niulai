# -*- coding: utf-8 -*-
"""
rec_gate_mp4.py —— 把 `_rec_gate.tscn` 录下来的帧压成 MP4，放到桌面

    D:/destop/Godot_v4.7.1-stable_win64.exe --path . --resolution 1280x800 \
        --position 0,0 --fixed-fps 30 res://art/script/promo/_rec_gate.tscn
    python art/script/rec_gate_mp4.py

用户令 2026-09-08：「顺便帮我导出 MP4 到桌面」。

## 声音是**这儿拼出来的**，不是录进去的

Godot 那一路没法把混音直接写进文件（要么装第三方录屏，要么走 movie writer 那套，
后者又跟 `--fixed-fps` 和自己 `save_png` 的做法打架）。而这段片子里到底哪一秒
该有什么声音，`_rec_gate.CUES` 里写得清清楚楚 —— 直接按那张表把
`car_pass_*.wav` 摆进一条静音轨就完了。

**对齐点是"车离镜头最近的那一刻"**，不是"车进画的那一刻"：
`gen_car_sound.py` 合成的那一声，最响的地方在文件正中（DUR/2）；
画面上车最近的一刻是那一趟的正中。两个中点对上，声音才跟画面同步。

## 老 ffmpeg 的两个坑

这台机器上的 ffmpeg 是 2013 年那版（N-55702）：

  · **没有 `-c:a aac`**（那时候还叫 experimental），要用 `libvo_aacenc`
  · `-pix_fmt yuv420p` 不能省，否则 Windows 自带的播放器打不开
"""

import io
import os
import shutil
import subprocess
import sys
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
## Godot 的 user:// 落在**项目名**那个目录下（不是工程文件夹名）。
##
## **别把名字写死**：project.godot 的 `config/name` 是会改的 ——
## 2026-09-08 这天它在 NUILAI / NIULAI 之间来回改过几次（**正确的是
## `Five night's at NIULAI`**），每改一次 `user://` 就整个换一个目录，
## 写死路径的脚本当场找不到东西，而且报出来的是"还没录"这种误导人的话。
## 所以先读 project.godot 的 `config/name`，那儿没有帧图再扫一遍 app_userdata。
APPDATA = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata")


def find_frames():
    cands = []
    pg = os.path.join(PROJ, "project.godot")
    if os.path.exists(pg):
        for line in io.open(pg, encoding="utf-8", errors="replace"):
            if line.startswith("config/name="):
                cands.append(line.split("=", 1)[1].strip().strip('"'))
                break
    if os.path.isdir(APPDATA):
        cands += sorted(os.listdir(APPDATA))
    for nm in cands:
        d = os.path.join(APPDATA, nm, "rec_gate")
        if os.path.isdir(d) and any(f.endswith(".png") for f in os.listdir(d)):
            return d
    return os.path.join(APPDATA, cands[0] if cands else "", "rec_gate")


FRAMES = find_frames()
DESKTOP = os.path.join(os.path.expanduser("~"), "Desktop")
OUT = os.path.join(DESKTOP, "niulai_gate_bg.mp4")

FPS = 30
## 跟 `_rec_gate.CUES` 对齐：[车声文件, 那一趟从第几秒开始, 一趟多少帧]
CARS = [
    ("car_pass_l2r.wav", 10.0, 83),
    ("car_pass_r2l.wav", 17.5, 88),
]
CAR_FPS = 24.0


def build_audio(path, seconds):
    """把两声"车驶过"摆进一条静音轨。"""
    import numpy as np
    sr = None
    tracks = []
    for name, t0, frames in CARS:
        p = os.path.join(PROJ, "audio", "sfx", name)
        if not os.path.exists(p):
            print("[rec] 少了 %s，这一声跳过" % name)
            continue
        with wave.open(p, "rb") as w:
            sr = w.getframerate()
            ch = w.getnchannels()
            raw = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
        a = raw.reshape(-1, ch).astype(np.float32) / 32768.0
        # 画面上车最近的一刻 = 这一趟的正中；声音最响的一刻 = 文件正中
        mid_pic = t0 + frames / CAR_FPS * 0.5
        start = mid_pic - (len(a) / float(sr)) * 0.5
        tracks.append((max(0.0, start), a))
    if sr is None:
        return False
    n = int(seconds * sr)
    mix = np.zeros((n, 2), dtype=np.float32)
    for start, a in tracks:
        i = int(start * sr)
        j = min(n, i + len(a))
        if j > i:
            mix[i:j] += a[:j - i]
    mix = np.clip(mix, -1.0, 1.0)
    out = (mix * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(out.tobytes())
    print("[rec] 音轨 %s  %.1f 秒  %d 声车" % (path, seconds, len(tracks)))
    return True


def main():
    if not os.path.isdir(FRAMES):
        print("[rec] 还没录：%s" % FRAMES)
        print("      先跑 _rec_gate.tscn（见文件头，**要带 --fixed-fps 30**）")
        return 1
    pngs = sorted(f for f in os.listdir(FRAMES) if f.endswith(".png"))
    if not pngs:
        print("[rec] %s 里一张图都没有" % FRAMES)
        return 1
    seconds = len(pngs) / float(FPS)
    print("[rec] %d 帧 / %d fps = %.1f 秒" % (len(pngs), FPS, seconds))
    wav = os.path.join(FRAMES, "_track.wav")
    has_audio = build_audio(wav, seconds)
    os.makedirs(DESKTOP, exist_ok=True)
    base = ["ffmpeg", "-y", "-framerate", str(FPS),
            "-i", os.path.join(FRAMES, "f%05d.png")]
    if has_audio:
        base += ["-i", wav]
    base += ["-c:v", "libx264", "-preset", "slow", "-crf", "18",
             "-pix_fmt", "yuv420p"]
    if has_audio:
        # 2013 年那版 ffmpeg 没有内建 aac 编码器，只有 libvo_aacenc
        base += ["-c:a", "libvo_aacenc", "-b:a", "160k", "-shortest"]
    base += [OUT]
    print("[rec] " + " ".join(base))
    r = subprocess.run(base, capture_output=True, text=True, errors="replace")
    if r.returncode != 0:
        print(r.stderr[-2500:])
        if has_audio:
            print("[rec] 带音频那次挂了，退回**只压画面**再试一遍")
            r2 = subprocess.run(
                ["ffmpeg", "-y", "-framerate", str(FPS), "-i",
                 os.path.join(FRAMES, "f%05d.png"), "-c:v", "libx264",
                 "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", OUT],
                capture_output=True, text=True, errors="replace")
            if r2.returncode != 0:
                print(r2.stderr[-2000:])
                return 2
        else:
            return 2
    print("[rec] -> %s  %.1f MB" % (OUT, os.path.getsize(OUT) / 1048576.0))
    # 帧图几百 MB，压完就删 —— 它们只是中间产物
    shutil.rmtree(FRAMES, ignore_errors=True)
    print("[rec] 帧图已清掉（%s）" % FRAMES)
    return 0


if __name__ == "__main__":
    sys.exit(main())
