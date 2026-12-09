"""
post_icon.py —— 把牛来的大头照做成软件图标

    art/render/icon/niulai_head.png   1024x1024 RGBA（build_icon.py 渲的）
        ↓
    icon.png    1024x1024   项目图标（project.godot 的 config/icon）
    icon.ico    多尺寸       Windows 可执行文件图标（导出预设的 application/icon）

三件在小尺寸下才看得出来的事：

1. **重新居中。** 渲染出来的头是按 3D 摆位落在画幅里的，不一定正好在正中。
   按 alpha 包围盒裁掉、再补成正方形留一圈边距，缩到 16x16 时才不会偏。

2. **补一圈暗色描边。** Windows 任务栏 / 资源管理器可能是浅色背景，橙色的牛
   贴在白底上，边缘会糊掉。做法是把 alpha 膨胀几像素、涂深色垫在**下面**，
   等于给剪影镶了一道暗边，深浅底都立得住。

3. **提饱和 + 提对比。** 缩到 16x16 之后所有细节都没了，只剩"一坨橙色 + 中间
   一块白"这个色块关系。原图是按夜景调过的（偏灰），直接缩会变成一坨土色。

.ico 里放 6 档尺寸（16/32/48/64/128/256）—— 这是 **Godot Windows 导出器
点名要的那一组**，缺任何一档它都会报「资源修改: 缺少图标尺寸 N」并且
放弃换图标。顺带也正好是 Windows 按 DPI 挑用的那几档：只塞一张 256 的话，
任务栏那个 16x16 是系统临时缩的，比自己缩的糊。

跑：python art/script/post_icon.py
"""

import os
import sys

import numpy as np
from PIL import Image, ImageEnhance, ImageFilter

PROJ = r"D:/godot/project/exp"
SRC = os.path.join(PROJ, "art", "render", "icon", "niulai_head.png")
OUT_PNG = os.path.join(PROJ, "icon.png")
OUT_ICO = os.path.join(PROJ, "icon.ico")

BASE = 1024
MARGIN = 0.045          # 四周留的边距（占画幅比例）。留太多缩小后主体太小
OUTLINE_PX = 7          # 暗色描边宽度（在 1024 尺度上）
OUTLINE_RGB = (26, 16, 10)
OUTLINE_A = 0.85
SAT, CONTRAST = 1.16, 1.10
# **这六档是 Godot 的 Windows 导出器点名要的**，少一档它就报
# "资源修改: 缺少图标尺寸 N"，然后不给 exe 换图标。24 不在它的清单里、64 在，
# 第一版少了 64 就是这么被拒的。
ICO_SIZES = [16, 32, 48, 64, 128, 256]


def trim_square(im, margin=MARGIN):
    """按 alpha 裁到主体，再补成正方形、留一圈边距。"""
    a = np.asarray(im)[..., 3]
    ys, xs = np.where(a > 8)
    if len(xs) == 0:
        return im
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    cut = im.crop(box)
    side = int(max(cut.size) * (1.0 + margin * 2))
    out = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    out.alpha_composite(cut, ((side - cut.width) // 2,
                              (side - cut.height) // 2))
    return out.resize((BASE, BASE), Image.LANCZOS)


def outline(im, px=OUTLINE_PX):
    """把 alpha 膨胀一圈涂深色垫在下面 —— 浅色背景上剪影才不会糊。

    用 MaxFilter 做膨胀（核必须是奇数），再高斯糊一下让边缘不生硬。
    """
    a = im.split()[3]
    k = px * 2 + 1
    grown = a.filter(ImageFilter.MaxFilter(k)).filter(
        ImageFilter.GaussianBlur(px * 0.5))
    grown = grown.point(lambda v: int(min(255, v * OUTLINE_A)))
    base = Image.new("RGBA", im.size, OUTLINE_RGB + (0,))
    base.putalpha(grown)
    base.alpha_composite(im)        # 原图压在描边上面
    return base


def punch(im):
    """提饱和 + 提对比。只作用在 RGB 上，alpha 原样带过。"""
    rgb = im.convert("RGB")
    rgb = ImageEnhance.Color(rgb).enhance(SAT)
    rgb = ImageEnhance.Contrast(rgb).enhance(CONTRAST)
    out = rgb.convert("RGBA")
    out.putalpha(im.split()[3])
    return out


def main():
    if not os.path.exists(SRC):
        print("!! 没有 %s，先跑：\n"
              "   D:/blender.exe -b --python art/script/headless.py -- icon"
              % SRC)
        return 1
    im = Image.open(SRC).convert("RGBA")
    im = punch(trim_square(im))
    im = outline(im)

    im.save(OUT_PNG)
    # PIL 的 ICO 会把每一档都存成独立位图，Windows 直接按需取
    im.save(OUT_ICO, format="ICO",
            sizes=[(s, s) for s in ICO_SIZES])
    print("[post_icon] %s  %dx%d  %.0f KB"
          % (OUT_PNG, im.width, im.height, os.path.getsize(OUT_PNG) / 1024))
    print("[post_icon] %s  %s  %.0f KB"
          % (OUT_ICO, "/".join(str(s) for s in ICO_SIZES),
             os.path.getsize(OUT_ICO) / 1024))
    return 0


if __name__ == "__main__":
    sys.exit(main())
