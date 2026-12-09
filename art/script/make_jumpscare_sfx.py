"""
make_jumpscare_sfx.py —— 把 BigSoundBank 那几条 CC0 候选切成"跳杀那一声"

    python art/script/make_jumpscare_sfx.py            # 出全部候选，供试听
    python art/script/make_jumpscare_sfx.py js_lynx_reverse   # 定稿，写进 audio/

## 为什么要切

原件是完整录音（猞猁那条 11 秒、丧尸那条 20 多秒），直接当跳杀音会
**跟画面对不上**：跳杀是 16 帧 @ 24fps = 0.667 秒动画 + 0.40 秒定格，
一共约 1.07 秒，之后立刻切结算屏。声音比它长一大截的话，玩家看到的是
"脸糊上来 -> 黑屏 -> 声音还在响"，惊吓感全泄在结算屏上。

所以每条都按同一套规矩处理：

    1. 解码成单声道 44.1k                （原件有立体声也有单声道）
    2. 找**能量最大的那 1.10 秒窗口**      （录音前面往往有一段安静的起手）
    3. 头 8 ms 淡入 / 尾 90 ms 淡出        （不淡的话切口是一声"啪"）
    4. 峰值归一到 -1 dBFS                  （六条素材响度差很大，不归一没法比较）
    5. 编码成 Ogg Vorbis q5

**每一条都走同一套参数**，试听的时候比的才是音色，不是谁录得响。

## 产出

    art/lib/audio/_js_cut/<name>.ogg     候选（工程区，不进游戏）
    audio/jumpscare/screech.ogg          定稿（带参数 <name> 时才写）

定稿之后还要改一行：`code/global.gd` 的 `S_JUMPSCARE` 指到 screech.ogg
（现在指着 `_placeholder_screech.ogg`），并按新素材重调 `JUMPSCARE_DB`。
`audio/SOURCES.md` 的成品对照表也补一行。

依赖 ffmpeg（`D:/py/Scripts/ffmpeg`，已在 PATH 里）。
"""

import os
import subprocess
import sys
import wave

PROJ = r"D:/godot/project/exp"
SRC = os.path.join(PROJ, "art", "lib", "audio", "bigsoundbank")
CUT_DIR = os.path.join(PROJ, "art", "lib", "audio", "_js_cut")
FINAL = os.path.join(PROJ, "audio", "jumpscare", "screech.ogg")

## 跳杀动画 16 帧 / 24fps = 0.667 s，再加 0.40 s 定格。切 1.10 s：
## 比画面**略长一点点**，让最后一帧定格时声音还没完全收干净。
CUT = 1.10
FADE_IN = 0.008
FADE_OUT = 0.090
PEAK_DB = -1.0
SR = 44100

CANDIDATES = ["js_lynx_reverse", "js_piha_scream", "js_zombie_2",
              "js_zombie_6", "js_horrible_laugh", "js_girl_howl"]


def _run(args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL)


def _decode(src, tmp):
    _run(["ffmpeg", "-y", "-i", src, "-ac", "1", "-ar", str(SR),
          "-f", "wav", tmp])


def _best_window(tmp):
    """能量最大的那 CUT 秒从哪儿开始（秒）。

    按 25 ms 一格算平方和，再对连续 CUT 秒的格子求滑动窗口和 —— 前缀和
    一遍过，几十兆的素材也是毫秒级。**不用 ffmpeg 的 silencedetect**：
    那个给的是"哪儿有声音"，不是"哪儿最响"，遇到前面有一段中等音量的
    起手时会选错。
    """
    with wave.open(tmp, "rb") as w:
        n, sw, sr = w.getnframes(), w.getsampwidth(), w.getframerate()
        raw = w.readframes(n)
    if n <= int(CUT * sr):
        return 0.0
    import array
    a = array.array("h")
    a.frombytes(raw[:len(raw) // sw * sw])
    step = int(sr * 0.025)
    cells = [sum(v * v for v in a[i:i + step]) for i in range(0, len(a), step)]
    win = max(1, int(CUT / 0.025))
    if len(cells) <= win:
        return 0.0
    pre = [0]
    for c in cells:
        pre.append(pre[-1] + c)
    best, best_i = -1, 0
    for i in range(len(cells) - win + 1):
        s = pre[i + win] - pre[i]
        if s > best:
            best, best_i = s, i
    return best_i * 0.025


def cut_one(name, dst):
    src = os.path.join(SRC, name + ".ogg")
    if not os.path.isfile(src):
        print("  %-20s 源文件不在：%s" % (name, src))
        return False
    tmp = os.path.join(CUT_DIR, "_tmp.wav")
    os.makedirs(CUT_DIR, exist_ok=True)
    _decode(src, tmp)
    at = _best_window(tmp)
    # 淡出从"末尾往前 FADE_OUT"开始；loudnorm 不用（它是响度归一，会把
    # 短促的尖叫压扁），要的是峰值归一 = 单纯把整条往上抬到 -1 dBFS。
    flt = ("afade=t=in:st=0:d=%g,afade=t=out:st=%g:d=%g,"
           "dynaudnorm=f=500:g=3:p=0.95:m=1,alimiter=limit=%gdB"
           % (FADE_IN, CUT - FADE_OUT, FADE_OUT, PEAK_DB))
    _run(["ffmpeg", "-y", "-ss", "%g" % at, "-t", "%g" % CUT, "-i", tmp,
          "-af", flt, "-c:a", "libvorbis", "-q:a", "5", dst])
    os.remove(tmp)
    print("  %-20s 取 %5.2f s 起的 %.2f s -> %s (%d B)"
          % (name, at, CUT, os.path.basename(dst), os.path.getsize(dst)))
    return True


def main():
    pick = sys.argv[1] if len(sys.argv) > 1 else ""
    if pick:
        if pick not in CANDIDATES:
            print("不认识的候选：%s\n可选：%s" % (pick, " ".join(CANDIDATES)))
            return 1
        os.makedirs(os.path.dirname(FINAL), exist_ok=True)
        ok = cut_one(pick, FINAL)
        if ok:
            print("\n定稿写到 %s" % FINAL)
            print("还差两步：global.gd 的 S_JUMPSCARE 指过来 + "
                  "audio/SOURCES.md 补一行。")
        return 0 if ok else 1
    os.makedirs(CUT_DIR, exist_ok=True)
    for nm in CANDIDATES:
        cut_one(nm, os.path.join(CUT_DIR, nm + ".ogg"))
    print("\n候选在 %s，试听完拿名字再跑一次定稿。" % CUT_DIR)
    return 0


if __name__ == "__main__":
    sys.exit(main())
