# -*- coding: utf-8 -*-
"""
gen_engine_starter.py —— 制作引擎的「默认素材」：每个新作品建出来就自带这一份

    python art/script/gen_engine_starter.py

    -> engine_web/starter/starter.json          清单（引擎建项目时照它拷、照它登记）
    -> engine_web/starter/{menu,scenes,toys,sounds}/...
    -> 每个文件旁边一个 .import（importer="keep"，见下面「为什么是 keep」）

用户令 2026-09-11：「生成一些默认素材 每个项目创建都自带这些素材」。
追问之后定下来的三条：

    · 四类都要：主菜单字图 / 场景图 / 玩偶图 / 声音
    · 场景和玩偶**用本作现成的渲染图**（不重渲一套通用的）
    · **只放进素材库，不装上**：新作品的文档树里看得见，要用就拖到槽上；
      「清理没人用的」不删它们（eng_store.gc_assets 按 `starter` 记号跳过）

## 四类各从哪来

    menu/     按钮字图 x 8（中英各四颗）+ 标题牌 x 2 —— **这里现画**：
              项目自带的 Fusion Pixel 12px（2d/ui/font/cjk.ttf，OFL 1.1）按原生 12px
              无抗锯齿画一遍，再**整数倍**最近邻放大（像素字只有整数倍才不糊）。
              主菜单底图 = 标题屏那张（办公室 room_0 + 探头的牛来 char_0，
              位置抄 code/title_bg.gd 的 CHAR_POS）。
    scenes/   值班室 / 停电 / 左右门关着 / 六间监控房 / 四张过场 / 门按钮图标
              （没有灯：2026-09-11 用户令「删除灯按钮 不需要灯」，开灯图 / 灯按钮图标 / 开关灯声都撤了）
              —— 全是 2d/ 里现成的渲染图，**转 webp**（2048x960 的 PNG 一张 3 MB，
              每个新作品都拷一份的话十几张就是几十 MB；webp q82 一张两三百 KB，
              带 alpha 的关门叠层也一样能压）。
    toys/     牛来：六间房的站位抠图（2d/char/niulai，原样拷）+ 门口站着的全身
              （跳杀雪碧图第 2 帧裁出来）+ 头像（标题屏 char_0 缩小）+ 跳杀 8 帧
              （2d/fx/jumpscare/niulai.png 16 帧里隔一帧取一帧，末帧保留 = 扑脸那一下还在）。
    sounds/   **只用 CC0 的和自己合成的**。本作的跳杀人声（audio/jumpscare/*）
              来源还没核（audio/SOURCES.md 那条 ⚠️），不能跟着玩家做的游戏一起分发 ——
              跳杀尖叫、6 点钟声、菜单底音这三条在这里用 numpy 合成。

## 为什么是 `importer="keep"`

这些文件要**原样**进玩家的项目文件夹，而导出的 exe 里 res:// 底下的 png / ogg
默认只剩导入后的 .ctex / .oggvorbisstr，源文件是不打包的（eng_demo.gd 文件头那段）。
keep = 「不导入、导出时原样带上」：编辑器里 FileAccess 读得到原文件，exe 的 pck 里
也是原文件，拷过去就是一模一样的字节。
（export_presets 的 export_filter 是 all_resources，keep 的文件本来就在资源表里；
include_filter 那条 engine_web/* 顺带也盖住了。）

## 重跑

幂等：整个 engine_web/starter/ 先清空再写。改了哪张源图、哪条参数，重跑就行。
"""

import io
import json
import math
import os
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(PROJ, "engine_web", "starter")
FONT = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")
SR = 44100

# 声音的峰值（dBFS）。音效对齐本作那条 -13 的线（art/script/quiet_sfx.py 文件头）；
# 跳杀设计上就是最响的一下，菜单底音是音乐不按音效的尺子量。
PEAK_SFX = -13.0
PEAK_SCREAM = -3.0
PEAK_MUSIC = -9.0
PEAK_LOOP = -18.0

ENTRIES = []


def P(*parts):
    return os.path.join(PROJ, *parts)


def add(rel, group, kind, zh, en, for_zh, for_en, w=0, h=0, loop=False, tree=None):
    """`zh` / `en` 是登记进项目的名字（槽里、「素材管理与默认素材」里显示，按**项目**语言取一个）；
    `tree` = (中, 英) 是文档树里那一行的短名（按**界面**语言取）—— 左边那列只有三百来宽，
    「按钮字 · 开始游戏」放不下，而且树里已经有「主菜单」那一层文件夹说明它是什么了。
    不给就用 zh / en。"""
    tz, te = tree if tree else (zh, en)
    ENTRIES.append({"file": rel, "group": group, "kind": kind, "zh": zh, "en": en,
                    "tree_zh": tz, "tree_en": te,
                    "for_zh": for_zh, "for_en": for_en, "w": int(w), "h": int(h),
                    "loop": bool(loop)})


def out_path(rel):
    p = os.path.join(OUT, rel.replace("/", os.sep))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    return p


# ============================================================================
#  图
# ============================================================================
def save_webp(img, rel, q=82):
    img.save(out_path(rel), "WEBP", quality=q, method=6)
    return img.size


def save_png(img, rel):
    img.save(out_path(rel), "PNG", optimize=True)
    return img.size


def webp_from(src, rel, size=None, q=82):
    im = Image.open(P(src))
    im = im.convert("RGBA") if im.mode in ("RGBA", "LA", "P") else im.convert("RGB")
    if size is not None and im.size != size:
        im = im.resize(size, Image.LANCZOS)
    return save_webp(im, rel, q)


def copy_png(src, rel):
    shutil.copyfile(P(src), out_path(rel))
    return Image.open(P(src)).size


def _dilate(m):
    """8 邻域膨胀一格（布尔图）。"""
    out = m.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dx == 0 and dy == 0:
                continue
            sh = np.zeros_like(m)
            ys = slice(max(dy, 0), m.shape[0] + min(dy, 0))
            yd = slice(max(-dy, 0), m.shape[0] + min(-dy, 0))
            xs = slice(max(dx, 0), m.shape[1] + min(dx, 0))
            xd = slice(max(-dx, 0), m.shape[1] + min(-dx, 0))
            sh[ys, xs] = m[yd, xd]
            out |= sh
    return out


def _glyph_mask(txt):
    """原生 12px、无抗锯齿，四周留 2 格（放黑边和影子）。行高 = 字体的 ascent + descent。"""
    f = ImageFont.truetype(FONT, 12)
    asc, desc = f.getmetrics()
    probe = ImageDraw.Draw(Image.new("L", (1, 1)))
    w = int(math.ceil(probe.textlength(txt, font=f)))
    pad = 2
    mask = Image.new("L", (w + pad * 2 + 1, asc + desc + pad * 2 + 1), 0)
    d = ImageDraw.Draw(mask)
    d.fontmode = "1"
    d.text((pad, pad), txt, font=f, fill=255)
    return np.array(mask) > 127


def text_imgs(texts, k):
    """一组字图（同一种语言的四颗按钮 / 一块标题牌），**这一组共用同一个上下裁切**。

    不按各自的包围盒裁：「QUIT」「开始游戏」各裁各的，四张图就高矮不一，
    游戏里都塞进同一个 52 高的框，字就一颗大一颗小。
    也不按字体行高留满：拉丁字母在这套像素字里只有大写那么高（7 格），按汉字的 12 格
    行高留空的话，英文按钮塞进同一个框里只剩中文的一半大。
    所以：一组里所有字的笔画占到哪几行，这一组就统一裁到那几行（上下各留 2 格）。
    """
    masks = [_glyph_mask(t) for t in texts]
    rows = np.zeros(masks[0].shape[0], bool)
    for m in masks:
        rows |= m.any(1)
    ys = np.nonzero(rows)[0]
    top, bot = max(0, ys[0] - 2), min(len(rows), ys[-1] + 3 + 1)
    return [_style(m[top:bot], k) for m in masks]


def _style(m, k):
    """描一圈黑边 + 往右下落一格暗红影子 + 字身上亮下暗 + 扫描线，再整数倍最近邻放大。"""
    Hn, Wn = m.shape
    pad = 2
    asc = Hn - pad * 2 - 1
    ring = _dilate(m)
    shadow = np.zeros_like(m)
    shadow[1:, 1:] = ring[:-1, :-1]
    rgba = np.zeros((Hn, Wn, 4), np.uint8)
    rgba[shadow] = (70, 10, 12, 255)          # 暗红影子
    rgba[ring] = (6, 6, 8, 255)               # 黑边
    # 字身：上亮下暗两截（像素画的老办法），比一个平色有分量
    rows = np.arange(Hn)[:, None].repeat(Wn, 1)
    top = rows < (pad + asc * 0.55)
    body = m & top
    rgba[body] = (242, 238, 230, 255)
    rgba[m & ~top] = (196, 190, 182, 255)
    big = Image.fromarray(rgba, "RGBA").resize((Wn * k, Hn * k), Image.NEAREST)
    # 扫描线：每个原生像素行最底下那 1/4 暗一点（只压字身，不压黑边和影子）
    a = np.array(big)
    fill = np.array(Image.fromarray(m.astype(np.uint8) * 255).resize((Wn * k, Hn * k), Image.NEAREST)) > 0
    line = (np.arange(Hn * k) % k) >= k - max(1, k // 4)
    sel = fill & line[:, None]
    a[sel, :3] = (a[sel, :3].astype(np.float32) * 0.80).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def build_menu():
    buttons = [("start", "开始游戏", "START"), ("custom", "自定义夜", "CUSTOM NIGHT"),
               ("extras", "幕后", "EXTRAS"), ("quit", "退出", "QUIT")]
    for li, lang in enumerate(("zh", "en")):
        imgs = text_imgs([b[1 + li] for b in buttons], 8)
        for (key, zh, en), im in zip(buttons, imgs):
            txt = (zh, en)[li]
            rel = "menu/btn_%s_%s.png" % (key, lang)
            w, h = save_png(im, rel)
            add(rel, "menu", "image", "按钮字 · " + txt, "Button text · " + txt,
                "第 2 步 · 主菜单 · 点中「%s」按钮 -> 外观 -> 图片" % zh,
                "Step 2 · Menu · pick the %s button -> Look -> Picture" % en, w, h, tree=(txt, txt))
    for lang, txt in (("zh", "五夜后宫"), ("en", "FIVE NIGHTS")):
        rel = "menu/title_%s.png" % lang
        w, h = save_png(text_imgs([txt], 12)[0], rel)
        add(rel, "menu", "image", "标题牌 · " + txt, "Title · " + txt,
            "第 2 步 · 主菜单 · 点中标题 -> 外观 -> 图片",
            "Step 2 · Menu · pick the title -> Look -> Picture", w, h, tree=("标题 " + txt, "Title " + txt))
    # 主菜单底图：标题屏那张（办公室 + 探头的牛来），位置照抄 code/title_bg.gd 的 CHAR_POS
    room = Image.open(P("2d/screen/title/room_0.png")).convert("RGBA")
    char = Image.open(P("2d/screen/title/char_0.png")).convert("RGBA")
    room.alpha_composite(char, (1609, 22))
    bg = room.convert("RGB").resize((1280, 800), Image.LANCZOS)
    w, h = save_webp(bg, "menu/menu_bg.webp")
    add("menu/menu_bg.webp", "menu", "image", "主菜单背景", "Menu background",
        "第 2 步 · 主菜单背景", "Step 2 · Menu background", w, h, tree=("背景", "Background"))


def build_scenes():
    items = [
        ("2d/office/room.png", "scenes/office.webp", "值班室", "Office",
         "第 4 步 · 点保安室 -> 办公室图", "Step 4 · pick the office -> Office picture"),
        ("2d/office/blackout.png", "scenes/office_blackout.webp", "值班室 · 停电", "Office · power out",
         "第 4 步 · 点保安室 -> 停电图", "Step 4 · pick the office -> Power-out picture"),
        ("2d/office/door/left_closed.png", "scenes/door_left_closed.webp", "左门 · 关着", "Left door · closed",
         "第 4 步 · 点保安室 -> 左门 -> 关门图", "Step 4 · pick the office -> Left door -> Closed"),
        ("2d/office/door/right_closed.png", "scenes/door_right_closed.webp", "右门 · 关着", "Right door · closed",
         "第 4 步 · 点保安室 -> 右门 -> 关门图", "Step 4 · pick the office -> Right door -> Closed"),
    ]
    short = {"scenes/office.webp": ("值班室", "Office"), "scenes/office_blackout.webp": ("停电", "Power out"),
             "scenes/door_left_closed.webp": ("左门关", "L door shut"),
             "scenes/door_right_closed.webp": ("右门关", "R door shut")}
    for src, rel, zh, en, fz, fe in items:
        w, h = webp_from(src, rel)
        add(rel, "scenes", "image", zh, en, fz, fe, w, h, tree=short[rel])
    for cam, zh, en in CAMS:
        rel = "scenes/%s.webp" % cam
        w, h = webp_from("2d/cam/%s.png" % cam, rel, q=80)
        add(rel, "scenes", "image", "监控 · " + zh, "Camera · " + en,
            "第 4 步 · 点一间房 -> 画面", "Step 4 · pick a room -> Picture", w, h, tree=(zh, en))
    screens = [
        ("2d/screen/night_intro.png", "scenes/screen_night.webp", "过场 · 每夜开场", "Screen · Night start",
         "第 6 步 · 过场 · 每夜开场", "Step 6 · Screens · night start"),
        ("2d/screen/win_6am.png", "scenes/screen_6am.webp", "过场 · 6 点", "Screen · 6 AM",
         "第 6 步 · 过场 · 6 AM", "Step 6 · Screens · 6 AM"),
        ("2d/screen/game_over.png", "scenes/screen_game_over.webp", "过场 · 被抓了", "Screen · Game over",
         "第 6 步 · 过场 · 游戏结束", "Step 6 · Screens · game over"),
        ("2d/screen/you_win.png", "scenes/screen_the_end.webp", "过场 · 通关", "Screen · The end",
         "第 6 步 · 过场 · 通关", "Step 6 · Screens · the end"),
    ]
    for src, rel, zh, en, fz, fe in screens:
        im = Image.open(P(src))
        size = (1280, 800) if im.size == (2560, 1600) else None
        w, h = webp_from(src, rel, size)
        add(rel, "scenes", "image", zh, en, fz, fe, w, h, tree=(zh.replace("过场 · ", "过场 "), en.replace("Screen · ", "")))
    # 只有门按钮 —— 灯 2026-09-11 整个删了（用户令「删除灯按钮 不需要灯」）
    icons = [("door_off", "门按钮 · 开着", "Door button · open", "图标"),
             ("door_on", "门按钮 · 关上", "Door button · closed", "按下后的图标")]
    for key, zh, en, slot in icons:
        rel = "scenes/btn_%s.png" % key
        w, h = copy_png("2d/ui/button/%s.png" % key, rel)
        add(rel, "scenes", "image", zh, en,
            "第 4 步 · 点保安室 -> 门按钮 -> %s" % slot,
            "Step 4 · pick the office -> door button -> icon",
            w, h, tree=(zh.replace("按钮 · ", ""), en.replace(" button · ", " ")))


# 六间：两条走廊各三间 —— 左门那条走到「西走廊尽头」，右门那条走到「东走廊尽头」，
# 一只玩偶从报告厅出发，左右两扇门都有路可走（eng_demo.gd 的站位表里这六间牛来都有）
CAMS = [("cam01_stage", "报告厅", "Lecture hall"), ("cam02_dining", "食堂", "Canteen"),
        ("cam06_west_hall", "西走廊", "West hall"), ("cam07_west_corner", "西走廊尽头", "West corner"),
        ("cam08_east_hall", "东走廊", "East hall"), ("cam09_east_corner", "东走廊尽头", "East corner")]


def build_toys():
    for cam, zh, en in CAMS:
        rel = "toys/niulai_%s.png" % cam.split("_", 1)[1]
        w, h = copy_png("2d/char/niulai/%s.png" % cam, rel)
        add(rel, "toys", "image", "牛来 · 站在" + zh, "Niulai · in " + en,
            "第 5 步 · 选牛来 -> 点「%s」-> 站位的图" % zh,
            "Step 5 · pick the toy -> click %s -> its picture" % en, w, h, tree=(zh, en))
    sheet = Image.open(P("2d/fx/jumpscare/niulai.png")).convert("RGBA")

    def frame(i):
        return sheet.crop(((i % 4) * 1280, (i // 4) * 800, (i % 4) * 1280 + 1280, (i // 4) * 800 + 800))

    # 门口站着的全身：第 2 帧（第 1 帧太远太小），按 alpha 裁掉空白
    body = frame(1)
    bb = body.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    body = body.crop((max(0, bb[0] - 4), max(0, bb[1] - 4), min(1280, bb[2] + 4), min(800, bb[3] + 4)))
    w, h = save_png(body, "toys/niulai_full.png")
    add("toys/niulai_full.png", "toys", "image", "牛来 · 全身（站门口用）", "Niulai · full body (at the door)",
        "第 5 步 · 选牛来 -> 点「左门 / 右门」-> 站位的图",
        "Step 5 · pick the toy -> click LEFT / RIGHT DOOR -> its picture", w, h, tree=("全身", "Full body"))
    face = Image.open(P("2d/screen/title/char_0.png")).convert("RGBA")
    face = face.resize((400, round(400 * face.height / face.width)), Image.LANCZOS)
    w, h = save_webp(face, "toys/niulai_face.webp")
    add("toys/niulai_face.webp", "toys", "image", "牛来 · 头像", "Niulai · portrait",
        "第 5 步 · 选牛来 -> 头像", "Step 5 · pick the toy -> Icon", w, h, tree=("头像", "Portrait"))
    # 跳杀：16 帧隔一帧取一帧，从第 2 帧取到第 16 帧 —— **末帧（脸糊满屏幕那一下）必须留着**
    for n, i in enumerate(range(1, 16, 2)):
        rel = "toys/niulai_jumpscare_%d.webp" % (n + 1)
        w, h = save_webp(frame(i), rel, q=80)
        add(rel, "toys", "image", "牛来 · 跳杀 %d/8" % (n + 1), "Niulai · jumpscare %d/8" % (n + 1),
            "第 5 步 · 选牛来 -> 跳杀图（8 张按顺序全加上）",
            "Step 5 · pick the toy -> Jumpscare (add all 8 in order)", w, h,
            tree=("跳杀 %d" % (n + 1), "Jumpscare %d" % (n + 1)))


# ============================================================================
#  声音
# ============================================================================
def ff_decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-acodec", "pcm_f32le",
                          "-ac", "2", "-ar", str(SR), "-"], check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()


def ff_encode(x, rel, q=5):
    x = np.asarray(x, np.float32)
    if x.ndim == 1:
        x = np.stack([x, x], 1)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(q), out_path(rel)],
                   input=np.clip(x, -1, 1).tobytes(), check=True)


def peak_db(x):
    p = float(np.max(np.abs(x))) if len(x) else 0.0
    return -120.0 if p <= 0 else 20 * math.log10(p)


def norm(x, db):
    p = float(np.max(np.abs(x)))
    return x if p <= 0 else x * (10 ** (db / 20.0) / p)


def fade(x, a=0.005, b=0.03):
    x = x.copy()
    na, nb = int(SR * a), int(SR * b)
    if na > 0:
        x[:na] *= np.linspace(0, 1, na)[:, None] if x.ndim == 2 else np.linspace(0, 1, na)
    if nb > 0:
        x[-nb:] *= np.linspace(1, 0, nb)[:, None] if x.ndim == 2 else np.linspace(1, 0, nb)
    return x


def copy_audio(src, rel):
    shutil.copyfile(P(src), out_path(rel))


def scream():
    """跳杀尖叫 1.3 s：带通噪声（嘶）+ 两根往下滑的锯齿（吼）+ 过载。"""
    n = int(SR * 1.3)
    t = np.arange(n) / SR
    rng = np.random.default_rng(7)
    noise = rng.standard_normal(n)
    # 频域带通 1.8~6 kHz
    spec = np.fft.rfft(noise)
    fr = np.fft.rfftfreq(n, 1 / SR)
    spec *= np.exp(-((np.log(np.maximum(fr, 1) / 3300.0)) ** 2) / 0.35)
    hiss = np.fft.irfft(spec, n)
    hiss /= np.max(np.abs(hiss))

    def saw(f0, f1, vib):
        f = f0 + (f1 - f0) * (t / t[-1]) ** 0.7 + vib * np.sin(2 * np.pi * 7.3 * t)
        ph = np.cumsum(f) / SR
        return 2 * (ph - np.floor(ph + 0.5))

    roar = 0.55 * saw(240, 150, 9) + 0.45 * saw(128, 92, 5) + 0.25 * saw(361, 230, 14)
    x = 0.65 * hiss + 0.8 * roar
    x = np.tanh(2.6 * x)
    env = np.minimum(1, t / 0.006) * np.where(t < 0.85, 1.0, np.exp(-(t - 0.85) / 0.16))
    return fade(norm(x * env, PEAK_SCREAM), 0.001, 0.05)


def chime():
    """6 点钟声：三下由低到高的钟 + 最后一声和弦，钟声用不和谐泛音（1 / 2.76 / 5.4 倍）才像钟不像电子琴。"""
    n = int(SR * 3.2)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for start, f in ((0.0, 523.25), (0.42, 659.25), (0.84, 783.99), (1.30, 1046.5)):
        tt = t - start
        on = tt >= 0
        for mul, amp, dec in ((1.0, 1.0, 1.4), (2.76, 0.45, 0.6), (5.4, 0.22, 0.25), (0.5, 0.25, 1.9)):
            x[on] += amp * np.sin(2 * np.pi * f * mul * tt[on]) * np.exp(-tt[on] / dec)
    return fade(norm(x, -10.0), 0.002, 0.2)


def drone():
    """主菜单底音 8 s，**首尾无缝**：每个频率在 8 秒里都走整数圈（55 x 8 = 440 圈……），
    噪声那一路用首尾交叉淡化接上。"""
    L = 8.0
    n = int(SR * L)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f, a in ((55.0, 0.5), (55.375, 0.45), (82.5, 0.28), (110.25, 0.12)):
        ph = f * t
        x += a * (2 * (ph - np.floor(ph + 0.5)))            # 锯齿
    # 低通（频域一刀切到 400 Hz 以下，再软一点）
    spec = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1 / SR)
    spec *= 1 / (1 + (fr / 260.0) ** 4)
    x = np.fft.irfft(spec, n)
    lfo = 0.75 + 0.25 * np.sin(2 * np.pi * t / L) * np.sin(2 * np.pi * 2 * t / L + 0.7)
    x *= lfo
    rng = np.random.default_rng(3)
    wind = rng.standard_normal(n + SR)
    spec = np.fft.rfft(wind)
    fr = np.fft.rfftfreq(len(wind), 1 / SR)
    spec *= np.exp(-((np.log(np.maximum(fr, 1) / 700.0)) ** 2) / 0.8)
    wind = np.fft.irfft(spec, len(wind))
    wind /= np.max(np.abs(wind))
    head, tail = wind[:SR], wind[n:n + SR]
    w = np.linspace(0, 1, SR)
    body = wind[:n].copy()
    body[:SR] = head * w + tail * (1 - w)                    # 尾巴接回开头
    swell = 0.5 + 0.5 * np.sin(2 * np.pi * 1 * t / L - 1.2) ** 2
    x = x / np.max(np.abs(x)) + 0.18 * body * swell
    # 右声道晚 12 ms：有点宽度（循环里整体平移，首尾照样对得上）
    r = np.roll(x, int(SR * 0.012))
    return norm(np.stack([x, r], 1), PEAK_MUSIC)


# 文档树里的短名（没列的就用登记名，本来就够短）
SOUND_TREE = {
    "sounds/monitor_flip.ogg": ("举放监控", "Monitor"),
    "sounds/room_tone.ogg": ("底噪 循环", "Room tone"),
    "sounds/monitor_hum.ogg": ("嗡嗡声 循环", "Hum"),
    "sounds/menu_drone.ogg": ("菜单底音 循环", "Menu drone"),
    "sounds/cam_switch.ogg": ("切机位", "Cam switch"),
}


def build_sounds():
    lib = "art/lib/audio"
    items = [
        # (输出, 中文名, 英文名, 用在, used for (en), 来源, 做法)
        ("sounds/door_close.ogg", "关门声", "Door slam", "第 6 步 · 声音 · 门", "Step 6 · Sounds · Door",
         lib + "/sci-fi-sounds/doorClose_000.ogg", "norm"),
        ("sounds/door_bang.ogg", "撞门声", "Door bang", "第 6 步 · 声音 · 撞门", "Step 6 · Sounds · Blocked",
         lib + "/impact-sounds/impactMetal_heavy_000.ogg", "norm"),
        ("sounds/monitor_flip.ogg", "举起 / 放下监控", "Monitor up / down",
         "第 6 步 · 声音 · 举起监控 / 放下监控", "Step 6 · Sounds · Monitor up / down",
         "audio/sfx/cam_up_down.ogg", "copy"),
        ("sounds/cam_switch.ogg", "切换机位", "Camera switch", "第 6 步 · 声音 · 切换机位",
         "Step 6 · Sounds · Camera switch", "audio/sfx/cam_switch_alt.ogg", "copy"),
        ("sounds/phone_ring.ogg", "电话铃", "Phone ring", "第 3 步 · 电话 -> 铃声（或第 6 步 · 声音）",
         "Step 3 · Phone -> Ring sound", "audio/sfx/intercom_ring.ogg", "ring"),
        ("sounds/power_out.ogg", "断电", "Power out", "第 6 步 · 声音 · 断电", "Step 6 · Sounds · Power out",
         "audio/sfx/power_out.ogg", "copy"),
        ("sounds/static.ogg", "雪花干扰", "Static", "第 6 步 · 声音 · 雪花", "Step 6 · Sounds · Static",
         "audio/ambience/cam_static.ogg", "static"),
        ("sounds/click.ogg", "点击", "Click", "第 6 步 · 声音 · 点击", "Step 6 · Sounds · Click",
         "audio/ui/btn_press.ogg", "copy"),
        ("sounds/room_tone.ogg", "值班室底噪（循环）", "Office room tone (loop)",
         "第 6 步 · 声音 · 环境音 循环", "Step 6 · Sounds · Ambient loop", "audio/ambience/room_tone.ogg", "loop"),
        ("sounds/monitor_hum.ogg", "机器嗡嗡声（循环）", "Machine hum (loop)",
         "第 6 步 · 声音 · 环境音 循环", "Step 6 · Sounds · Ambient loop", "audio/ambience/monitor_hum.ogg", "loop"),
    ]
    for rel, zh, en, fz, fe, src, how in items:
        loop = how == "loop"
        if how == "copy":
            copy_audio(src, rel)
        else:
            x = ff_decode(P(src))
            if how == "ring":
                # 原件是「响 660 ms + 静音补到 2.4 s」的循环版；引擎每 1.4 s 自己再响一次，
                # 带着那段静音的话两遍会叠在一起 —— 只留响的那一截
                x = norm(fade(x[: int(SR * 0.72)], 0.002, 0.04), PEAK_SFX)
            elif how == "loop":
                # 本作里底噪是按 -18 dB 播的（audio/SOURCES.md「没动」那条），文件本身顶到 -4；
                # 网页运行时按 0.6 倍播，照原件放会比关门声还吵 —— 压到衬底该在的地方
                x = norm(x, PEAK_LOOP)
            elif how == "static":
                x = fade(x[int(SR * 0.5): int(SR * 0.9)], 0.01, 0.06)
                x = norm(x, PEAK_SFX)
            else:
                x = norm(x, PEAK_SFX)
            ff_encode(x, rel)
        add(rel, "sounds", "audio", zh, en, fz, fe, loop=loop, tree=SOUND_TREE.get(rel))
    ff_encode(scream(), "sounds/jumpscare_scream.ogg", q=6)
    add("sounds/jumpscare_scream.ogg", "sounds", "audio", "跳杀尖叫", "Jumpscare scream",
        "第 5 步 · 选玩偶 -> 跳杀声（或第 6 步 · 声音 · 跳杀）",
        "Step 5 · pick a toy -> Jumpscare sound", )
    ff_encode(chime(), "sounds/six_am_chime.ogg")
    add("sounds/six_am_chime.ogg", "sounds", "audio", "6 点钟声", "6 AM chime",
        "第 6 步 · 声音 · 6 AM", "Step 6 · Sounds · 6 AM")
    ff_encode(drone(), "sounds/menu_drone.ogg")
    add("sounds/menu_drone.ogg", "sounds", "audio", "主菜单底音（循环）", "Menu drone (loop)",
        "第 2 步 · 主菜单 -> 菜单音乐", "Step 2 · Menu -> Menu music", loop=True,
        tree=SOUND_TREE["sounds/menu_drone.ogg"])


# ============================================================================
def write_imports():
    """每个文件旁边一个 keep 的 .import：不导入、导出原样带上（文件头那段）。"""
    for e in ENTRIES:
        p = out_path(e["file"]) + ".import"
        with open(p, "w", encoding="utf-8", newline="\n") as f:
            f.write('[remap]\n\nimporter="keep"\n')
    # 清单本身 Godot 不认识后缀（.json 会被当成 JSON 资源导入），也标 keep
    with open(os.path.join(OUT, "starter.json.import"), "w", encoding="utf-8", newline="\n") as f:
        f.write('[remap]\n\nimporter="keep"\n')


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    build_menu()
    build_scenes()
    build_toys()
    build_sounds()
    for e in ENTRIES:
        e["bytes"] = os.path.getsize(out_path(e["file"]))
    man = {"version": 1, "groups": ["menu", "scenes", "toys", "sounds"], "files": ENTRIES}
    with open(os.path.join(OUT, "starter.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(man, f, ensure_ascii=False, indent=1)
    write_imports()
    total = sum(e["bytes"] for e in ENTRIES)
    for g in man["groups"]:
        es = [e for e in ENTRIES if e["group"] == g]
        print("%-7s %2d files  %7.1f KB" % (g, len(es), sum(e["bytes"] for e in es) / 1024))
    print("total   %2d files  %7.1f KB" % (len(ENTRIES), total / 1024))
    for e in ENTRIES:
        if e["kind"] == "audio":
            x = ff_decode(out_path(e["file"]))
            print("  %-32s %5.2f s  peak %6.1f dBFS" % (e["file"], len(x) / SR, peak_db(x)))


if __name__ == "__main__":
    sys.exit(main())
