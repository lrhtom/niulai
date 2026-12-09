"""
art/script/_post.py —— Blender 渲染 → texture/ 成品的后期底座

在**项目的 Python**里跑（不是 Blender 内），需要 PIL + numpy。

为什么要有这一层：Blender 出来的图太"干净"了，像 CG 而不像
一栋空教学楼里那台旧监控拍到的东西。这里统一加
色调分离 / 暗角 / 颗粒 / 桶形畸变，并把整幅变体 + 遮罩合成成带 alpha 的叠加层。
"""

import os

import numpy as np
from PIL import Image, ImageFilter

PROJ = r"D:/godot/project/exp"
RENDER = os.path.join(PROJ, "art", "render")
TEXTURE = os.path.join(PROJ, "2d")

# 基调色，跟 memory/art-style-night-campus.md 对齐：
# 亮部是 4000K 冷白 LED，暗部落到偏青绿（应急出口灯的余晖）。
# 旧的钠灯橙版本已作废。
HIGHLIGHT = np.array([0.92, 0.96, 1.00])   # 高光往冷白偏
SHADOW = np.array([0.66, 0.84, 0.88])      # 暗部往青绿偏
SODIUM = HIGHLIGHT                          # 旧名字留个别名，免得别处引用炸掉


# ---------------------------------------------------------------- IO
def load(rel, root=RENDER):
    p = rel if os.path.isabs(rel) else os.path.join(root, rel)
    if not p.lower().endswith(".png"):
        p += ".png"
    return np.asarray(Image.open(p).convert("RGBA"), dtype=np.float32) / 255.0


def save(arr, rel, root=TEXTURE, rgb_only=False):
    p = rel if os.path.isabs(rel) else os.path.join(root, rel)
    if not p.lower().endswith(".png"):
        p += ".png"
    os.makedirs(os.path.dirname(p), exist_ok=True)
    a = np.clip(arr, 0.0, 1.0)
    im = Image.fromarray((a * 255.0 + 0.5).astype(np.uint8), "RGBA")
    if rgb_only:
        im = im.convert("RGB")
    im.save(p)
    return p


# ---------------------------------------------------------------- 调色
def split_tone(rgb, amount=0.16, pivot=0.42):
    """色调分离：亮部推向钠灯橙，暗部推向青。本作最主要的调色手段。"""
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
    t = np.clip((lum - pivot) / max(pivot, 1e-5) * 0.5 + 0.5, 0.0, 1.0)[..., None]
    tint = SHADOW * (1.0 - t) + HIGHLIGHT * t
    return np.clip(rgb * (1.0 - amount) + rgb * tint * amount * 2.0, 0.0, 1.0)


def levels(rgb, lift=0.012, gain=1.0, gamma=1.0):
    out = rgb * gain
    if gamma != 1.0:
        out = np.power(np.clip(out, 0.0, 1.0), gamma)
    return np.clip(lift + out * (1.0 - lift), 0.0, 1.0)


def saturate(rgb, k=1.0):
    lum = (rgb @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    return np.clip(lum + (rgb - lum) * k, 0.0, 1.0)


def vignette(rgb, strength=0.34, radius=0.86, aspect_fix=True):
    h, w = rgb.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx / (w - 1) - 0.5) * 2.0
    ny = (yy / (h - 1) - 0.5) * 2.0
    if aspect_fix:                      # 2048x720 别把暗角压成横条
        nx *= 0.62
    r = np.sqrt(nx * nx + ny * ny) / radius
    v = np.clip(1.0 - strength * np.clip(r - 0.55, 0.0, None) ** 1.7, 0.0, 1.0)
    return rgb * v[..., None]


def grain(rgb, amount=0.022, seed=7, mono=True):
    rng = np.random.default_rng(seed)
    h, w = rgb.shape[:2]
    n = rng.normal(0.0, 1.0, (h, w, 1 if mono else 3)).astype(np.float32)
    # 暗部颗粒重、亮部轻 —— 真实胶片/低照度相机就是这样
    lum = (rgb @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    return np.clip(rgb + n * amount * (1.15 - lum), 0.0, 1.0)


def bloom(rgb, thresh=0.72, radius=9, amount=0.28):
    """高光溢出 —— 钠灯管周围要有一圈脏脏的光晕。"""
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
    mask = np.clip((lum - thresh) / max(1e-5, 1.0 - thresh), 0.0, 1.0)[..., None]
    hi = Image.fromarray((np.clip(rgb * mask, 0, 1) * 255).astype(np.uint8))
    hi = hi.filter(ImageFilter.GaussianBlur(radius))
    return np.clip(rgb + np.asarray(hi, dtype=np.float32) / 255.0 * amount, 0.0, 1.0)


def grade(rgba, tone=0.16, lift=0.012, gain=1.0, gamma=1.0, sat=1.06,
          vig=0.34, gr=0.022, bl=0.28, seed=7):
    """本作的标准调色链。所有 Blender 出的图都过这一道。"""
    rgb = rgba[..., :3].copy()
    rgb = levels(rgb, lift, gain, gamma)
    rgb = split_tone(rgb, tone)
    rgb = saturate(rgb, sat)
    if bl:
        rgb = bloom(rgb, amount=bl)
    if vig:
        rgb = vignette(rgb, vig)
    if gr:
        rgb = grain(rgb, gr, seed)
    out = rgba.copy()
    out[..., :3] = rgb
    return out


# ---------------------------------------------------------------- alpha
def feather(alpha, px=1.5):
    """遮罩边缘羽化一点，免得叠上去有锯齿硬边。"""
    im = Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8), "L")
    im = im.filter(ImageFilter.GaussianBlur(px))
    return np.asarray(im, dtype=np.float32) / 255.0


def overlay_from_mask(variant, mask, feather_px=1.2):
    """整幅变体 + alpha 遮罩 → 可以直接叠在底图上的 RGBA 层。"""
    out = variant.copy()
    out[..., 3] = feather(mask[..., 3], feather_px)
    return out


def overlay_from_diff(variant, base, k=5.0, floor=0.015, feather_px=2.5,
                      max_alpha=1.0):
    """整幅变体 − 底图 → 差异区域的 alpha。用于"开灯"这种加光叠加层。"""
    d = np.abs(variant[..., :3] - base[..., :3]).max(axis=-1)
    a = np.clip((d - floor) * k, 0.0, max_alpha)
    out = variant.copy()
    out[..., 3] = feather(a, feather_px)
    return out


def blank(w, h):
    """全透明图 —— 门"开着"就是什么都不画。"""
    return np.zeros((h, w, 4), dtype=np.float32)


# ================================================================ 镜头畸变
def barrel(rgb, k=0.12, k2=0.0):
    """桶形畸变 —— 监控探头都是广角，边缘会往外鼓。
    这是少数几个必须烤进图里的效果（运行时的 overlay 图层做不了几何变形）。"""
    h, w = rgb.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = (w - 1) / 2.0, (h - 1) / 2.0
    nx = (xx - cx) / cx
    ny = (yy - cy) / cy * (h / float(w))     # 保持圆形，别拉成椭圆
    r2 = nx * nx + ny * ny
    f = 1.0 + k * r2 + k2 * r2 * r2
    sx = np.clip(cx + nx / f * cx, 0, w - 1)
    sy = np.clip(cy + ny / f * cy * (w / float(h)), 0, h - 1)
    x0 = np.floor(sx).astype(np.int32); x1 = np.minimum(x0 + 1, w - 1)
    y0 = np.floor(sy).astype(np.int32); y1 = np.minimum(y0 + 1, h - 1)
    fx = (sx - x0)[..., None]; fy = (sy - y0)[..., None]
    a = rgb[y0, x0] * (1 - fx) + rgb[y0, x1] * fx
    b = rgb[y1, x0] * (1 - fx) + rgb[y1, x1] * fx
    return a * (1 - fy) + b * fy


def chroma(rgb, amount=0.0018):
    """色差 —— 廉价镜头边缘的红蓝分离。"""
    h, w = rgb.shape[:2]
    out = rgb.copy()
    for ch, k in ((0, amount), (2, -amount)):
        out[..., ch] = barrel(rgb[..., ch:ch + 1], k=k)[..., 0]
    return out


def cctv(rgba, tone=0.10, gain=1.0, gamma=0.94, sat=0.86, lift=0.020,
         vig=0.46, gr=0.030, bl=0.22, bar=0.11, ca=0.0016, seed=3):
    """监控画面的标准处理链。
    **不含扫描线/雪花/撕裂** —— 那些是运行时叠的 fx/overlay 图层，
    烤进来会跟运行时的再叠一次，变成一团糊。"""
    rgb = rgba[..., :3].copy()
    if bar:
        rgb = barrel(rgb, k=bar)
    if ca:
        rgb = chroma(rgb, ca)
    rgb = levels(rgb, lift, gain, gamma)
    rgb = split_tone(rgb, tone)
    rgb = saturate(rgb, sat)
    if bl:
        rgb = bloom(rgb, thresh=0.66, radius=7, amount=bl)
    if vig:
        rgb = vignette(rgb, vig, radius=0.94, aspect_fix=False)
    if gr:
        rgb = grain(rgb, gr, seed)
    out = rgba.copy()
    out[..., :3] = rgb
    return out
