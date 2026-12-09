# -*- coding: utf-8 -*-
"""
post_boss_end.py —— 老板结局的渲染 -> Godot 图层（`2d/ending/boss/`）

    python art/script/post_boss_end.py

读 `art/render/boss_end/` 底下 build_boss_end / build_cop / build_boss_office 出的东西：

    raid_{off,beam,red,blue}.png   -> rl_beam / rl_red / rl_blue.png   **加法图层**（X - off）
    car/f###.png + meta.json       -> car/f###.png + 帧表               只有车（带 alpha + 灯的光晕）
    tape_{off,beam,red,blue}.png   -> tape.png + tape_{beam,red,blue}.png
    depth_{occ,tape}.png           -> depth.png                          R = 固定遮挡物 / G = 带子
    cop/{amb,key}_d#_*.png         -> cop_amb.png / cop_key.png          8 行 x 17 列的图集
    office_{dim,lit}.png           -> office_dim.jpg... (png)            + 铭牌四角
    layout.json                    -> layout.json                        Godot 只读这一份

## 加法图层为什么是「X - off」而不是 alpha

警灯是**闪**的：Godot 每帧按双闪节奏调它的亮度。加法图层乘一个 0..1 就是
"这盏灯开到几成"，叠在底板上正好是那盏灯照出来的样子；alpha 图层做不到
"开到三成"（它是在两张图之间插值，插出来的是半透明的"亮楼"盖在"暗楼"上，
红蓝两层一叠就互相盖掉）。

## 深度图的编码

0..63.75 米按 0.25 米一档压进 8 位：`值 = 米数 x 4`，0 = 这个像素上没有遮挡物。
Godot 的 shader 里乘回去。0.25 米够用 —— 警察离带子至少 1.2 米（活动区让过了）。
"""

import io
import json
import os
import shutil
import sys

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJ, "art", "render", "boss_end")
DST = os.path.join(PROJ, "2d", "ending", "boss")

## 差值多少以下算噪点（0..255，三通道各自）
NOISE = 2.5
## 开进来那几帧存一半大（跟主菜单的车同一个理由：一闪而过的东西不值那个显存）；
## **停好的最后一帧存原大** —— 它要在画面上待一整段，糊了一眼就看得出。
CAR_SCALE = 0.5
## 警察图集缩一半：成图上他只有一百五十像素高，渲的是三百五十
COP_SCALE = 0.5


def _rgb(p):
    return np.asarray(Image.open(p).convert("RGB")).astype(np.float32)


def _rgba(p):
    return np.asarray(Image.open(p).convert("RGBA")).astype(np.float32)


def _bbox(mask, pad, W, H):
    ys, xs = np.nonzero(mask)
    if len(xs) == 0:
        return None
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(W, int(xs.max()) + 1 + pad)
    y1 = min(H, int(ys.max()) + 1 + pad)
    return [x0, y0, x1 - x0, y1 - y0]


def _save(img, name):
    p = os.path.join(DST, name)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    img.save(p, optimize=True)
    return os.path.getsize(p)


def bloom(rgb, a, strength=0.8, radius=14):
    """灯的光晕（同 post_gate_anim.bloom）：亮的地方糊开加回去，alpha 一起扩。"""
    hot = np.clip((rgb - 185.0) / 70.0, 0.0, 1.0)
    if hot.max() <= 0.0:
        return rgb, a
    im = Image.fromarray((hot * 255.0).astype(np.uint8), "RGB")
    blur = np.asarray(im.filter(ImageFilter.GaussianBlur(radius))).astype(np.float32)
    out = np.clip(rgb + blur * strength, 0, 255)
    ga = np.clip(a + blur.max(axis=2) * 1.6, 0, 255)
    return out, ga


# ================================================================ 光
def plates(lay):
    off = _rgb(os.path.join(SRC, "raid_off.png"))
    H, W = off.shape[:2]
    out = {}
    for nm in ("beam", "red", "blue"):
        alt = _rgb(os.path.join(SRC, "raid_%s.png" % nm))
        d = alt - off
        d[d < NOISE] = 0.0
        # 软一下边：3x3 均值，差值图在窗框边上会有一像素的锯齿
        s = d.sum(axis=2)
        rect = _bbox(s > NOISE * 2, 8, W, H)
        if rect is None:
            print("[post_boss] raid_%s 跟 off 没差别 —— 灯没开？" % nm)
            continue
        x, y, w, h = rect
        img = Image.fromarray(np.clip(d[y:y + h, x:x + w] + 0.5, 0, 255).astype(np.uint8), "RGB")
        sz = _save(img, "rl_%s.png" % nm)
        out[nm] = {"file": "rl_%s.png" % nm, "rect": rect}
        print("[post_boss] 光 %-5s %s  %.1f MB  max %.0f"
              % (nm, rect, sz / 1048576.0, d.max()))
    lay["light"] = out


# ================================================================ 车
def car(lay):
    src = os.path.join(SRC, "car")
    m = json.load(io.open(os.path.join(src, "meta.json"), encoding="utf-8"))
    frames = []
    total = 0
    last = m["frames"][-1]["i"] if m["frames"] else -1
    for f in m["frames"]:
        p = os.path.join(src, f["file"])
        if not os.path.exists(p):
            print("[post_boss] 缺 %s" % p)
            continue
        a = _rgba(p)
        rgb, al = bloom(a[..., :3], a[..., 3])
        img = Image.fromarray(np.dstack([rgb, al]).astype(np.uint8), "RGBA")
        k = 1.0 if f["i"] == last else CAR_SCALE
        if k != 1.0:
            img = img.resize((max(1, int(img.width * k)), max(1, int(img.height * k))),
                             Image.LANCZOS)
        total += _save(img, "car/" + f["file"])
        frames.append({"i": f["i"], "file": "car/" + f["file"], "rect": f["rect"],
                       "scale": 1.0 / k, "bar_r": f["bar_r"], "bar_b": f["bar_b"]})
    lay["car"] = {"fps": m["fps"], "last": m["last"], "frames": frames,
                  "park": m["park"]}
    print("[post_boss] 车 %d 帧  %.1f MB（最后一帧 #%d 存原大）"
          % (len(frames), total / 1048576.0, last))


# ================================================================ 带子
def tape(lay):
    r = json.load(io.open(os.path.join(SRC, "tape_rect.json"), encoding="utf-8"))
    off = _rgba(os.path.join(SRC, "tape_off.png"))
    _save(Image.fromarray(off.astype(np.uint8), "RGBA"), "tape.png")
    pm_off = off[..., :3] * (off[..., 3:4] / 255.0)
    out = {"rect": r["rect"], "base": "tape.png", "light": {}}
    for nm in ("beam", "red", "blue"):
        alt = _rgba(os.path.join(SRC, "tape_%s.png" % nm))
        pm = alt[..., :3] * (alt[..., 3:4] / 255.0)
        d = pm - pm_off
        d[d < NOISE] = 0.0
        _save(Image.fromarray(np.clip(d + 0.5, 0, 255).astype(np.uint8), "RGB"),
              "tape_%s.png" % nm)
        out["light"][nm] = "tape_%s.png" % nm
    lay["tape"] = out
    print("[post_boss] 带子 %s  alpha>0 %.1f%%"
          % (r["rect"], (off[..., 3] > 8).mean() * 100.0))


# ================================================================ 深度
def _decode_depth(p, dmax):
    """16 位 PNG（PIL 读成 8 位也行）-> 米。Blender 那边是 Standard 视图变换，
    存的是 sRGB 编码过的 `距离 / dmax`，这里反解回线性。"""
    a = np.asarray(Image.open(p)).astype(np.float64)
    if a.ndim == 3:
        a = a[..., 0]
    mx = 65535.0 if a.max() > 255.0 else 255.0
    v = a / mx
    lin = np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)
    return lin * dmax


def depth(lay):
    dmax = float(lay["depth_max"])
    y0, y1 = lay["depth_rows"]
    occ = _decode_depth(os.path.join(SRC, "depth_occ.png"), dmax)
    tp = _decode_depth(os.path.join(SRC, "depth_tape.png"), dmax)
    enc = np.zeros(occ.shape + (3,), dtype=np.uint8)
    enc[..., 0] = np.clip(np.round(occ * 4.0), 0, 255).astype(np.uint8)
    enc[..., 1] = np.clip(np.round(tp * 4.0), 0, 255).astype(np.uint8)
    enc = enc[y0:y1]
    _save(Image.fromarray(enc, "RGB"), "depth.png")
    lay["depth"] = {"file": "depth.png", "rect": [0, y0, enc.shape[1], y1 - y0],
                    "scale": 0.25}
    print("[post_boss] 深度 行 %d..%d  遮挡物 %.1f%%  带子 %.2f%% 的像素"
          % (y0, y1, (enc[..., 0] > 0).mean() * 100, (enc[..., 1] > 0).mean() * 100))


# ================================================================ 警察
def cop(lay):
    src = os.path.join(SRC, "cop")
    mp = os.path.join(src, "meta.json")
    if not os.path.exists(mp):
        print("[post_boss] 还没渲警察（headless -- cop），跳过")
        return
    m = json.load(io.open(mp, encoding="utf-8"))
    fw, fh = m["size"]
    cols = ["w%02d" % i for i in range(m["walk"])] + ["idle"]
    tw, th = int(fw * COP_SCALE), int(fh * COP_SCALE)
    for pas in ("amb", "key"):
        sheet = Image.new("RGBA", (tw * len(cols), th * m["dirs"]), (0, 0, 0, 0))
        for d in range(m["dirs"]):
            for c, nm in enumerate(cols):
                p = os.path.join(src, "%s_d%d_%s.png" % (pas, d, nm))
                im = Image.open(p).convert("RGBA").resize((tw, th), Image.LANCZOS)
                sheet.paste(im, (c * tw, d * th))
        sz = _save(sheet, "cop_%s.png" % pas)
        print("[post_boss] 警察 %s 图集 %dx%d  %.1f MB"
              % (pas, sheet.width, sheet.height, sz / 1048576.0))
    tips = {}
    for k, v in m["tip"].items():
        tips[k] = [v[0] * COP_SCALE, v[1] * COP_SCALE]
    lay["cop"] = {"amb": "cop_amb.png", "key": "cop_key.png", "cols": len(cols),
                  "rows": m["dirs"], "frame": [tw, th], "walk": m["walk"],
                  "anchor": [m["anchor"][0] * COP_SCALE, m["anchor"][1] * COP_SCALE],
                  "head": [m["head"][0] * COP_SCALE, m["head"][1] * COP_SCALE],
                  "tip": tips}


# ================================================================ 办公室
def office(lay):
    mp = os.path.join(SRC, "office.json")
    if not os.path.exists(mp):
        print("[post_boss] 还没渲办公室（headless -- bossoffice），跳过")
        return
    m = json.load(io.open(mp, encoding="utf-8"))
    for nm in ("dim", "lit"):
        shutil.copyfile(os.path.join(SRC, "office_%s.png" % nm),
                        os.path.join(DST, "office_%s.png" % nm))
    # 铭牌那一块在两张图上各自多亮：Godot 拿它调字的颜色（灯亮之前字也暗）
    pts = np.array(m["plate"])
    x0, y0 = pts.min(axis=0).astype(int)
    x1, y1 = pts.max(axis=0).astype(int)
    lum = {}
    for nm in ("dim", "lit"):
        a = _rgb(os.path.join(SRC, "office_%s.png" % nm))[y0:y1, x0:x1]
        lum[nm] = round(float(a.mean()) / 255.0, 3)
    lay["office"] = {"dim": "office_dim.png", "lit": "office_lit.png",
                     "size": m["size"], "plate": m["plate"], "plate_lum": lum}
    print("[post_boss] 办公室  铭牌 %s  亮度 %s" % (m["plate"], lum))


def main():
    lp = os.path.join(SRC, "layout.json")
    if not os.path.exists(lp):
        print("[post_boss] 缺 %s —— 先跑 headless -- bossend layout" % lp)
        return 1
    lay = json.load(io.open(lp, encoding="utf-8"))
    os.makedirs(DST, exist_ok=True)
    only = sys.argv[1:]
    for nm, fn in (("plates", plates), ("car", car), ("tape", tape),
                   ("depth", depth), ("cop", cop), ("office", office)):
        if only and nm not in only:
            # 没点名的那几样沿用上一次的 layout 条目
            old = os.path.join(DST, "layout.json")
            if os.path.exists(old):
                prev = json.load(io.open(old, encoding="utf-8"))
                for k in {"plates": ["light"], "car": ["car"], "tape": ["tape"],
                          "depth": ["depth"], "cop": ["cop"],
                          "office": ["office"]}[nm]:
                    if k in prev:
                        lay[k] = prev[k]
            continue
        fn(lay)
    with io.open(os.path.join(DST, "layout.json"), "w", encoding="utf-8") as f:
        json.dump(lay, f, ensure_ascii=False, indent=1)
    total = 0
    for root, _, files in os.walk(DST):
        for x in files:
            if x.endswith(".png"):
                total += os.path.getsize(os.path.join(root, x))
    print("[post_boss] -> %s  共 %.1f MB" % (DST, total / 1048576.0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
