# -*- coding: utf-8 -*-
"""
gen_ending_sfx.py —— 两个结局那两声（**合成的，不是下的素材**）

    python art/script/gen_ending_sfx.py

    -> audio/ending/police_siren.wav   老板结局：警笛（**能无缝循环**）
    -> audio/ending/explosion.wav      自爆结局：爆炸
    -> audio/ending/fire.wav           自爆结局：楼烧着的时候那一片火声（**能无缝循环**）
    -> audio/ending/police_arrive.wav  老板结局：警车开到楼下刹停（2026-09-10）
    -> audio/ending/car_door.wav       老板结局：警察下车关门
    -> audio/ending/thunder.wav        agent 牛来 boss 战开场：白屏那一下的雷（2026-09-11）

用户令 2026-09-09：
    「这个场景有警车的声音和警车的打光 + 黑色背景」
    「黑屏 + 播放爆炸声」

## 为什么自己合成（同 gen_car_sound.py）

`art/lib/audio/` 那几个包里没有警笛、也没有像样的爆炸
（impact-sounds 那 130 条最长的也只有半秒，是"砸一下"不是"炸掉一栋楼"）。
再去下一个包就要再核一次许可（memory/art-asset-folders），
而这两声都只有一两件事要做，numpy 直接写更省。

## 警笛为什么能无缝循环

音高在 `SIREN_LO..SIREN_HI` 之间按余弦来回扫，**周期 `WAIL` 秒**；
文件长度取 `WAIL` 的整数倍，而且平均频率 `(LO+HI)/2` 乘上总时长
**正好是整数个周期** —— 所以首尾的相位对得上，接头听不出来。
改这三个数的时候要一起验：`_assert_seamless()` 会当场算给你看。

混响尾巴接不上是**故意不管**的：那一路是稳态的糊音，
接头处差那么一点点人耳分辨不出来；为它去做交叉淡化反而会把
扫频的连续性破坏掉。

## 爆炸的四层

    1  crack   零点几毫秒的宽带爆音 —— 「炸」这个字的辅音
    2  body    90 -> 25 Hz 的下行正弦 + 棕噪，1.4 秒 —— 胸口那一下
    3  rumble  低通过的长尾 4 秒 —— 六层楼落进地下室
    4  debris  稀疏的碎块声，随机撒在 0.3~3.5 秒 —— 没有这层就是"一团低音"

**响度不压到 -13 dBFS 那条线上。** 那条线是给界面音效定的
（art/script/quiet_sfx.py），一声炸掉整栋楼的爆炸压到跟点击音一样响
是荒唐的。所以这两个文件放在 `audio/ending/`，而那个脚本的
`SKIP_DIRS` 里有这个目录 —— 重跑它不会把这两声削平。
实际播放音量在 `code/ending/*.gd` 里给（爆炸 -1 dB、警笛 -9 dB）。
"""

import math
import os
import struct
import sys
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(PROJ, "audio", "ending")

SR = 32000

# ---------------------------------------------------------------- 警笛
SIREN_LO = 600.0          ## 扫频下限 Hz
SIREN_HI = 1200.0         ## 扫频上限 Hz
WAIL = 1.4                ## 一个来回多少秒
SIREN_CYCLES = 8          ## 文件里放几个来回 -> 11.2 秒
SIREN_PEAK = 0.55

# ---------------------------------------------------------------- 爆炸
BOOM_DUR = 5.5
BOOM_PEAK = 0.90

# ---------------------------------------------------------------- 重击
## 失踪结局那一下（用户令 2026-09-09：「播放完会有重击的声音然后屏幕变红」）。
## **1.6 秒**：比爆炸短得多。爆炸是一栋楼塌下去，这一下是**一件事发生在你身上**，
## 长了就成了事故现场，短促才读作"被什么东西打到"。
THUD_DUR = 1.60
THUD_PEAK = 0.92

# ---------------------------------------------------------------- 火
## 自爆结局改成实时 3D 之后（用户令 2026-09-09：「炸完后整个大楼是着火」），
## 楼在字幕底下**一直烧着**，字幕翻多久它烧多久 —— 所以这一条必须能循环。
##
## 三层：roar（燃烧的空气，40~260 Hz 的一团低频，慢慢起伏）/
## hiss（800~4000 Hz 的气流声，抖得快一些）/ crackle（噼啪，一两毫秒一下的
## 高频爆点，随机撒）。没有 crackle 就是一台大风扇；没有 roar 就是一张纸在烧。
##
## 循环接头靠**交叉淡化**：把尾巴那 0.6 秒叠到开头上淡过去。
## 噪声没有相位可对（跟警笛那套不一样），淡化是唯一的办法。
FIRE_DUR = 9.0
FIRE_PEAK = 0.60
FIRE_XFADE = 0.6


def _write(path, left, right, np):
    """写一个 16 位立体声 wav。"""
    n = len(left)
    data = np.empty(n * 2, dtype=np.float64)
    data[0::2] = left
    data[1::2] = right
    pcm = np.clip(data, -1.0, 1.0)
    pcm = (pcm * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print("  -> %s  %.2f s  峰值 %.1f dBFS"
          % (os.path.relpath(path, PROJ).replace("\\", "/"),
             n / float(SR), 20.0 * math.log10(max(1e-9, float(np.abs(pcm).max()) / 32767.0))))


def _lowpass(x, cut, np):
    """一阶低通。够用了 —— 这两声都不需要陡峭的边沿。"""
    a = math.exp(-2.0 * math.pi * cut / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1.0 - a) * x[i] + a * acc
        y[i] = acc
    return y


def _lowpass_fast(x, cut, np):
    """低通的向量化版本 —— 用 lfilter；没有 scipy 就退回上面那个循环。"""
    try:
        from scipy.signal import lfilter
    except ImportError:
        return _lowpass(x, cut, np)
    a = math.exp(-2.0 * math.pi * cut / SR)
    return lfilter([1.0 - a], [1.0, -a], x)


def _assert_seamless():
    """首尾相位对不对得上 —— 对不上就别写文件，接头会「啪」一声。"""
    dur = WAIL * SIREN_CYCLES
    mean_f = 0.5 * (SIREN_LO + SIREN_HI)
    turns = mean_f * dur
    assert abs(turns - round(turns)) < 1e-6, (
        "警笛接不上：平均频率 %.1f Hz x %.2f s = %.4f 圈，不是整数。"
        "改 WAIL / SIREN_CYCLES / 上下限，让这个数是整数。" % (mean_f, dur, turns))
    return dur


def siren(np):
    """警笛：扫频号角 + 一点混响 + 左右微微摆。"""
    dur = _assert_seamless()
    n = int(SR * dur)
    t = np.arange(n) / float(SR)

    # 音高：余弦来回扫。相位是**积分出来的**，不是 sin(2*pi*f*t) ——
    # 后者在 f 随时间变时相位是错的（那是最常见的一个扫频 bug）。
    half = 0.5 * (SIREN_HI - SIREN_LO)
    mid = 0.5 * (SIREN_HI + SIREN_LO)
    f = mid - half * np.cos(2.0 * math.pi * t / WAIL)
    ph = 2.0 * math.pi * np.cumsum(f) / float(SR)

    # 号角是**有谐波的**，纯正弦听着像测试音。1/k 衰减 = 锯齿。
    tone = np.zeros(n)
    for k in range(1, 7):
        tone += np.sin(k * ph) / float(k)
    tone = _lowpass_fast(tone, 3200.0, np)

    # 街上那点空间感：两条延迟 + 低通。没有这一层它像贴着耳朵响。
    def tap(sig, secs, g):
        d = int(secs * SR)
        out = np.zeros(n)
        out[d:] = sig[:n - d] * g
        return _lowpass_fast(out, 1400.0, np)

    wet = tap(tone, 0.085, 0.34) + tap(tone, 0.163, 0.21) + tap(tone, 0.241, 0.12)
    mix = tone + wet

    # 车在慢慢过，声像跟着轻轻摆。**周期取 dur 的整数分之一**，
    # 不然摆动本身会在接头处跳。
    pan = 0.22 * np.sin(2.0 * math.pi * t / (dur / 2.0))
    left = mix * (1.0 - pan)
    right = mix * (1.0 + pan)

    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    g = SIREN_PEAK / max(1e-9, m)
    return left * g, right * g


def explosion(np):
    """爆炸：爆音 + 胸口那一下 + 长尾 + 碎块。四层见文件头。"""
    n = int(SR * BOOM_DUR)
    t = np.arange(n) / float(SR)
    rng = np.random.default_rng(20260909)
    noise = rng.standard_normal(n)

    # ---- 1 crack：8 毫秒的宽带爆音
    crack = noise * np.exp(-t / 0.008)

    # ---- 2 body：90 -> 25 Hz 下行 + 棕噪，1.4 秒
    #
    # 频率下行同样要**积分相位**（理由见 siren）。
    fb = 25.0 + 65.0 * np.exp(-t / 0.35)
    body = np.sin(2.0 * math.pi * np.cumsum(fb) / float(SR)) * np.exp(-t / 0.45)
    brown = _lowpass_fast(noise, 120.0, np)
    brown /= max(1e-9, float(np.abs(brown).max()))
    body = body * 0.9 + brown * np.exp(-t / 0.60) * 0.8

    # ---- 3 rumble：4 秒的低频长尾。**衰减比 body 慢一个量级** ——
    # 楼塌下去那一段比爆炸本身长得多。
    rum = _lowpass_fast(noise, 70.0, np)
    rum /= max(1e-9, float(np.abs(rum).max()))
    rum = rum * (np.exp(-t / 1.9) * 0.75)

    # ---- 4 debris：稀疏的碎块。没有这一层，前三层加起来只是"一团低音"。
    deb = np.zeros(n)
    for _ in range(140):
        at = float(rng.uniform(0.25, 3.6))
        i0 = int(at * SR)
        ln = int(rng.uniform(0.004, 0.03) * SR)
        if i0 + ln >= n:
            continue
        env = np.exp(-np.arange(ln) / (0.004 * SR))
        deb[i0:i0 + ln] += (rng.standard_normal(ln) * env
                            * float(rng.uniform(0.05, 0.30))
                            * math.exp(-at / 1.6))
    deb = _lowpass_fast(deb, 5200.0, np)

    mix = crack * 0.9 + body + rum + deb

    # 立体声：低频保持在中间（听起来才重），高频左右错开一点点。
    d = int(0.011 * SR)
    hi = mix - _lowpass_fast(mix, 260.0, np)
    lo = mix - hi
    hl = np.zeros(n)
    hr = np.zeros(n)
    hl[:] = hi
    hr[d:] = hi[:n - d]
    left = lo + hl * 0.9
    right = lo + hr * 0.9

    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    g = BOOM_PEAK / max(1e-9, m)
    return left * g, right * g


def thud(np):
    """重击：接触的脆响 + 质量的闷响 + 肉声 + 短尾。

    跟爆炸共用一套写法，但**每一层都短一个量级**，而且**没有碎块层** ——
    碎块是"东西碎了"，这一下不该有东西碎，只该有一件事结束了。
    """
    n = int(SR * THUD_DUR)
    t_ = np.arange(n) / float(SR)
    rng = np.random.default_rng(20260910)
    noise = rng.standard_normal(n)

    # ---- 1 click：3 毫秒的接触脆响，**去掉低频** —— 低频归下面那层，
    # 两层都占低频的话合起来是"噗"不是"砰"。
    click = noise * np.exp(-t_ / 0.003)
    click = click - _lowpass_fast(click, 900.0, np)

    # ---- 2 slam：70 -> 38 Hz 下行正弦，0.22 秒。相位要积分（同 siren / explosion）。
    fb = 38.0 + 32.0 * np.exp(-t_ / 0.12)
    slam = np.sin(2.0 * math.pi * np.cumsum(fb) / float(SR)) * np.exp(-t_ / 0.22)

    # ---- 3 body：900 Hz 以下的噪声爆，0.09 秒 —— 「肉」的那一部分
    body = _lowpass_fast(noise, 900.0, np)
    body /= max(1e-9, float(np.abs(body).max()))
    body = body * np.exp(-t_ / 0.09)

    # ---- 4 tail：低频短尾 0.55 秒。屋子在响，但只响一下。
    tail = _lowpass_fast(noise, 80.0, np)
    tail /= max(1e-9, float(np.abs(tail).max()))
    tail = tail * np.exp(-t_ / 0.55) * 0.55

    mix = click * 0.55 + slam * 1.0 + body * 0.7 + tail

    # **左右一模一样**：这一下要正对着脸砸下来。爆炸那边把高频错开
    # 是为了"炸在远处、声音绕过来"，这一下不是。
    m = float(np.abs(mix).max())
    g = THUD_PEAK / max(1e-9, m)
    return mix * g, mix * g


## ---------------------------------------------------------------- 警车开到楼下
## 用户令 2026-09-10「警车停在楼下」。车从画面右边开进来、匀减速刹停，
## 时长 = `build_boss_end.path()` 的刹停时间（2.72 秒）+ 回弹那半秒。
## **跟画面对得上的只有一件事：刹停那一刻**（ARRIVE_STOP）。
ARRIVE_DUR = 3.6
ARRIVE_STOP = 2.72
ARRIVE_PEAK = 0.55
DOOR_DUR = 0.55
DOOR_PEAK = 0.38


def arrive(np):
    """警车开进来刹停：引擎 + 胎噪跟着车速走，最后半秒一点刹车尖 + 车身一沉。

    车速是 `V0 (1 - t/T)`（build_boss_end 的匀减速）—— 胎噪的响度和亮度、
    引擎的转速都按它走，所以**声音自己就在"慢下来"**，不用另外做包络。
    声像从右往中间偏右挪：车停在画面 68% 宽的地方。
    """
    n = int(SR * ARRIVE_DUR)
    t_ = np.arange(n) / float(SR)
    rng = np.random.default_rng(20260911)
    T = ARRIVE_STOP
    v = np.clip(1.0 - t_ / T, 0.0, 1.0)            # 0..1 的相对车速
    # ---- 引擎：38 -> 26 Hz 的基频 + 谐波（怠速的"突突"），相位积分
    f0 = 26.0 + 14.0 * v
    ph = 2.0 * math.pi * np.cumsum(f0) / float(SR)
    eng = np.zeros(n)
    for k, g in ((1, 1.0), (2, 0.55), (3, 0.32), (4, 0.18), (6, 0.08)):
        eng += np.sin(k * ph) * g
    eng = _lowpass_fast(eng, 420.0, np) * (0.45 + 0.35 * v)
    # ---- 胎噪：宽带噪声低通，截止频率和响度都跟车速走
    noise = rng.standard_normal(n)
    road = _lowpass_fast(noise, 900.0, np) * (0.10 + 1.1 * v ** 1.3)
    road += (noise - _lowpass_fast(noise, 2400.0, np)) * 0.05 * v ** 2
    # ---- 刹车：停之前 0.45 秒一点点尖（很短、很轻 —— 这不是追车戏）
    sq = np.sin(2.0 * math.pi * np.cumsum(2150.0 + 90.0 * np.sin(t_ * 31.0)) / float(SR))
    w = np.clip((t_ - (T - 0.45)) / 0.25, 0.0, 1.0) * np.clip((T - t_) / 0.08, 0.0, 1.0)
    squeal = sq * w * 0.10
    # ---- 停住那一下：车身往前一沉（低频闷响，同 thud 的 slam 那层但轻得多）
    tt = np.clip(t_ - T, 0.0, None)
    clunk = np.sin(2.0 * math.pi * 55.0 * tt) * np.exp(-tt / 0.08) * (t_ >= T) * 0.5
    mix = eng * 0.8 + road + squeal + clunk
    # 开头 0.5 秒淡进来：车是从画外开过来的，不是凭空响起
    mix *= np.clip(t_ / 0.5, 0.0, 1.0)
    # 最后 0.4 秒引擎降到怠速之后淡掉（熄火）
    mix *= np.clip((ARRIVE_DUR - t_) / 0.4, 0.0, 1.0)
    pan = 0.85 - 0.50 * np.clip(t_ / T, 0.0, 1.0)  # 右 0.85 -> 0.35
    left = mix * (1.0 - pan * 0.8)
    right = mix * (1.0 + pan * 0.4)
    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    g = ARRIVE_PEAK / max(1e-9, m)
    return left * g, right * g


def door(np):
    """车门关上：一记低频闷响 + 一声短促的"咔" + 一点车身的颤。离镜头十几米，所以不响。"""
    n = int(SR * DOOR_DUR)
    t_ = np.arange(n) / float(SR)
    rng = np.random.default_rng(20260912)
    noise = rng.standard_normal(n)
    thump = np.sin(2.0 * math.pi * np.cumsum(62.0 + 40.0 * np.exp(-t_ / 0.03)) / float(SR))
    thump *= np.exp(-t_ / 0.075)
    clack = _lowpass_fast(noise, 2200.0, np) - _lowpass_fast(noise, 350.0, np)
    clack *= np.exp(-t_ / 0.012) * 0.9
    rattle = _lowpass_fast(noise, 1200.0, np) * np.exp(-t_ / 0.16) * 0.12
    mix = thump + clack + rattle
    mix = _lowpass_fast(mix, 3000.0, np)             # 隔着十几米，高频先没了
    m = float(np.abs(mix).max())
    g = DOOR_PEAK / max(1e-9, m)
    # 声像：车在画面偏右
    return mix * g * 0.85, mix * g * 1.1


## ---------------------------------------------------------------- 雷
## 用户令 2026-09-11「b2_void 播放完后 2 秒后跳到 agent_boss 并且 agent_boss 开场是
## 突然白一下伴随雷声 然后白色去掉淡出」。
##
## 画面是整屏一下白 = **近处**劈下来的一道，所以雷跟白同时到（远雷才是先闪、
## 隔几秒再响）：开头就是那一记炸裂，后面是一阵一阵滚过去的长尾。
##
##     1  rip     前 25 毫秒一串越来越密的细碎撕裂 —— 近雷那声「咔啦」的「咔」
##     2  bang    第 25 毫秒的主爆：宽带一记 + 500 Hz 以下的闷响 + 80 -> 35 Hz 下行正弦
##     3  sizzle  0.03~0.6 秒稀疏的噼啪，越来越少 —— 通道上其余几段
##     4  rolls   十来次延迟的低频「滚」，撒在 0.2~4.6 秒，越晚越闷越轻 ——
##                一道闪电几公里长，各段离你远近不一，声音一段一段到，所以雷是一阵一阵的
##     5  bed     90 Hz 以下的底，两秒量级衰减 —— 胸口那一片
##
## 左右声道的 rolls / bed 各用各的噪声（不相关）= 整片天在响；
## rip / bang 两边一样 = 砸在正前方。
##
## **最后过一道 tanh 软削**：主爆那十几毫秒的峰比滚雷高一大截，只按峰值归一的话
## 滚雷被压得很轻，听着是"咔一声 + 远处嘟囔"。削掉峰顶，滚雷才跟那一记一样重
## （真的近雷录音也基本都是削顶的）。
##
## 响度跟前面那段碎裂声（agent_break 峰值 -2 dBFS）一个量级，放在 `audio/ending/`，
## 不进 -13 那条线（理由同爆炸，见文件头）。
THUNDER_DUR = 7.0
THUNDER_PEAK = 0.89
THUNDER_BANG = 0.025       ## 主爆在第几秒（前面是 rip）
THUNDER_DRIVE = 2.2        ## tanh 软削的推力；越大滚雷越"满"


def _lp2(x, cut, np):
    """两道一阶低通 = 12 dB/倍频程。雷的「闷」要比一阶陡，不然高频漏得像风声。"""
    return _lowpass_fast(_lowpass_fast(x, cut, np), cut, np)


def thunder(np):
    """近雷：撕裂 + 主爆 + 噼啪 + 一阵一阵的滚 + 低频底。五层见上面那段。"""
    n = int(SR * THUNDER_DUR)
    t_ = np.arange(n) / float(SR)
    rng = np.random.default_rng(20260914)
    T = THUNDER_BANG

    def norm(x):
        return x / max(1e-9, float(np.abs(x).max()))

    # ---- 1 rip：越靠近主爆越密、越响；只留 1.2 kHz 以上（低频归 bang）
    rip = np.zeros(n)
    for _ in range(46):
        at = T * math.sqrt(float(rng.uniform(0.0, 1.0)))
        i0 = int(at * SR)
        ln = int(rng.uniform(0.0003, 0.0016) * SR) + 2
        env = np.exp(-np.arange(ln) / (0.0004 * SR))
        rip[i0:i0 + ln] += rng.standard_normal(ln) * env * (0.25 + 0.75 * at / T)
    rip = rip - _lowpass_fast(rip, 1200.0, np)

    # ---- 2 bang：宽带一记 + 闷响 + 下行正弦。正弦的相位从主爆那一刻才开始积分
    # （乘 on 再 cumsum），起点是 0，不会在主爆前"啪"一下。
    noise = rng.standard_normal(n)
    on = (t_ >= T).astype(np.float64)
    tb = np.clip(t_ - T, 0.0, None)
    crack = noise * np.exp(-tb / 0.016) * on
    boom = norm(_lp2(noise, 500.0, np)) * np.exp(-tb / 0.18) * on
    fb = 35.0 + 45.0 * np.exp(-tb / 0.16)
    thump = np.sin(2.0 * math.pi * np.cumsum(fb * on) / float(SR)) * np.exp(-tb / 0.40) * on

    # ---- 3 sizzle：主爆之后稀疏的噼啪，按指数分布撒（越往后越少）
    siz = np.zeros(n)
    for _ in range(120):
        at = T + float(rng.exponential(0.14))
        if at > 0.6:
            continue
        i0 = int(at * SR)
        ln = int(rng.uniform(0.0005, 0.004) * SR) + 2
        env = np.exp(-np.arange(ln) / (0.0008 * SR))
        siz[i0:i0 + ln] += (rng.standard_normal(ln) * env * float(rng.uniform(0.2, 1.0))
                            * math.exp(-(at - T) / 0.18))
    siz = siz - _lowpass_fast(siz, 900.0, np)

    # ---- 4 rolls + 5 bed
    #
    # **「一阵一阵」要排出来，不能随手撒**：第一版 12 阵在 0.2~4.6 秒里均匀随机撒、
    # 每阵又都拖得长，叠起来就是一条光滑的指数衰减 —— 频谱图上跟爆炸一个样，
    # 听着是"炸了一下"不是"打雷"。现在大阵按**间隔**排（每隔 0.45~0.95 秒一阵，
    # 起得慢、收得快，阵与阵之间有谷），小阵才随机撒在中间补颗粒。
    # 大阵的时刻左右**共用**（同一段闪电通道传来的，两只耳朵同时听到），
    # 噪声左右各用各的（不相关 = 声场宽）。
    big = []
    at = 0.30
    while at < 4.4:
        big.append((at, float(rng.uniform(0.65, 1.0)) * math.exp(-at / 3.2)))
        at += float(rng.uniform(0.45, 0.95))
    small = [(float(rng.uniform(0.2, 5.0)), float(rng.uniform(0.18, 0.40)))
             for _ in range(10)]

    def roll_env(at, att, dec):
        tt = np.clip(t_ - at, 0.0, None)
        # 起：smoothstep 式的慢起（不是一下顶满）；收：指数
        rise = np.clip(tt / att, 0.0, 1.0)
        rise = rise * rise * (3.0 - 2.0 * rise)
        return rise * np.exp(-np.clip(tt - att, 0.0, None) / dec) * (t_ >= at)

    def sky(seed):
        r = np.random.default_rng(seed)
        nz = r.standard_normal(n)
        # 滚的「颗粒」：4~10 Hz 的随机起伏（0.25..1）—— 没有这层每一阵都是光滑的鼓包
        wob = _lowpass_fast(r.standard_normal(n), 10.0, np) - _lowpass_fast(r.standard_normal(n), 4.0, np) * 0.3
        wob = (wob - wob.min()) / max(1e-9, float(wob.max() - wob.min()))
        wob = 0.25 + 0.75 * wob
        rolls = np.zeros(n)
        for (at, amp), big_one in [(b, True) for b in big] + [(s, False) for s in small]:
            cut = 90.0 + 400.0 * math.exp(-at / 1.4)            # 越晚越闷
            src = norm(_lp2(np.roll(nz, int(r.integers(0, n))), cut, np))
            att = float(r.uniform(0.10, 0.24)) if big_one else float(r.uniform(0.05, 0.12))
            dec = (float(r.uniform(0.28, 0.55)) if big_one else float(r.uniform(0.15, 0.3))) \
                * (1.0 + 0.2 * at)
            rolls += src * roll_env(at, att, dec) * amp
        rolls *= wob
        bed = norm(_lp2(r.standard_normal(n), 90.0, np))
        bed *= (1.0 - np.exp(-t_ / 0.12)) * np.exp(-t_ / 1.9)
        return rolls, bed

    rl, bl = sky(20260915)
    rr, br = sky(20260916)
    center = rip * 0.55 + crack * 0.85 + boom * 0.9 + thump * 0.8 + siz * 0.4
    left = center + rl * 2.2 + bl * 0.7
    right = center + rr * 2.2 + br * 0.7
    # 最后 1 秒淡掉 —— 别在第 7 秒整整齐齐断掉
    fade = np.clip((THUNDER_DUR - t_) / 1.0, 0.0, 1.0)
    left *= fade
    right *= fade
    # 软削（理由见上面那段）：先归一到 1，过 tanh，再归一到目标峰值
    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    left = np.tanh(THUNDER_DRIVE * left / m)
    right = np.tanh(THUNDER_DRIVE * right / m)
    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    g = THUNDER_PEAK / max(1e-9, m)
    return left * g, right * g


def _loop_xfade(x, fade, np):
    """把尾巴叠到开头上淡过去，返回**短了 fade 个采样**的可循环片段。"""
    n = len(x)
    y = x[:n - fade].copy()
    r = np.linspace(0.0, 1.0, fade)
    y[:fade] = x[:fade] * r + x[n - fade:] * (1.0 - r)
    return y


def fire(np):
    """火：roar + hiss + crackle，见文件头「火」那一段。"""
    n = int(SR * FIRE_DUR)
    t_ = np.arange(n) / float(SR)
    rng = np.random.default_rng(20260911)
    noise = rng.standard_normal(n)

    # ---- 1 roar：40~260 Hz，包络是一条 1.2 Hz 以下的随机慢波（0.55~1.0）
    roar = _lowpass_fast(noise, 260.0, np) - _lowpass_fast(noise, 40.0, np)
    roar /= max(1e-9, float(np.abs(roar).max()))
    env = _lowpass_fast(rng.standard_normal(n), 1.2, np)
    env = (env - env.min()) / max(1e-9, float(env.max() - env.min()))
    roar *= 0.55 + 0.45 * env

    # ---- 2 hiss：800~4000 Hz，包络抖得快（6 Hz 以下），整体比 roar 轻
    hiss = _lowpass_fast(noise, 4000.0, np) - _lowpass_fast(noise, 800.0, np)
    hiss /= max(1e-9, float(np.abs(hiss).max()))
    env2 = _lowpass_fast(rng.standard_normal(n), 6.0, np)
    env2 = (env2 - env2.min()) / max(1e-9, float(env2.max() - env2.min()))
    hiss *= (0.35 + 0.65 * env2) * 0.30

    # ---- 3 crackle：每秒二十几下，1~8 毫秒一下，去掉 1.5 kHz 以下
    crk = np.zeros(n)
    for _ in range(int(FIRE_DUR * 24)):
        i0 = int(rng.uniform(0.0, FIRE_DUR) * SR)
        ln = int(rng.uniform(0.001, 0.008) * SR)
        if i0 + ln >= n:
            continue
        envc = np.exp(-np.arange(ln) / (0.0015 * SR))
        crk[i0:i0 + ln] += rng.standard_normal(ln) * envc * float(rng.uniform(0.15, 0.9))
    crk = crk - _lowpass_fast(crk, 1500.0, np)

    mix = roar * 1.0 + hiss + crk * 0.55
    left = _loop_xfade(mix, int(FIRE_XFADE * SR), np)
    # 右声道的 hiss 和 crackle 错开 9 毫秒 —— 一片火不是一个点
    d = int(0.009 * SR)
    hi = mix - _lowpass_fast(mix, 300.0, np)
    lo = mix - hi
    hr = np.zeros(n)
    hr[d:] = hi[:n - d]
    right = _loop_xfade(lo + hr, int(FIRE_XFADE * SR), np)

    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    g = FIRE_PEAK / max(1e-9, m)
    return left * g, right * g


def main():
    try:
        import numpy as np
    except ImportError:
        print("[ending_sfx] 需要 numpy")
        return 1
    if not os.path.isdir(OUT_DIR):
        os.makedirs(OUT_DIR)
    # 带参数就只出那一条。**默认全出是幂等的**（三个 rng 都写死了种子），
    # 但已经进过 .import 的文件能不动就不动。
    want = set(sys.argv[1:])
    for nm, fn in (("siren", siren), ("explosion", explosion), ("thud", thud),
                   ("fire", fire), ("arrive", arrive), ("door", door),
                   ("thunder", thunder)):
        if want and nm not in want:
            continue
        print("[ending_sfx] %s" % nm)
        l, r = fn(np)
        out = {"siren": "police_siren.wav", "explosion": "explosion.wav",
               "thud": "thud.wav", "fire": "fire.wav",
               "arrive": "police_arrive.wav", "door": "car_door.wav",
               "thunder": "thunder.wav"}[nm]
        _write(os.path.join(OUT_DIR, out), l, r, np)
    return 0


if __name__ == "__main__":
    sys.exit(main())
