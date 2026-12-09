# -*- coding: utf-8 -*-
"""
post_ending.py —— 把结局那三张图从 art/render/ 搬进游戏目录

    python art/script/post_ending.py

    art/render/ending/cell.png    ->  2d/ending/cell.png     2560x1600 RGB
    art/render/ending/tnt.png     ->  2d/ending/tnt.png      512x512  RGBA
    art/render/ending/laptop.png  ->  2d/ending/laptop.png   512x512  RGBA

`art/` 是**源**，`2d/` 是**成品**（memory/art-asset-folders）。

## 三件顺手做的事

1. **牢房那张转成 RGB**：EEVEE 出的图带一个全 255 的 alpha，白占几 MB。
   两件小道具**必须留 alpha** —— 它们要盖在别的画面上。
2. **核对尺寸**：牢房 2560x1600（= 视口原尺寸，1:1 铺满不缩放）；
   道具 512x512。不对就报错，不搬 —— 尺寸错了在游戏里表现为
   "图小了一圈边上露黑"，而且只在特定分辨率下露。
3. **道具要裁到实际内容**：`frame_all()` 之后物体只占画面中间一小块，
   四周全是透明像素。不裁的话 Godot 那边给的 `scale` 是按 512 算的，
   实际看到的东西只有一半大，摆位数就全对不上了。裁完打印真实尺寸。

## 改完图别忘了补一次导入

Godot 以游戏模式启动**不会**重新导入改过的资源
（memory/godot-verify-loop 第 1.5 条）：

    & "D:\\destop\\Godot_v4.7.1-stable_win64.exe" --headless --path "D:\\godot\\project\\exp" --import
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
SRC_DIR = os.path.join(PROJ, "art", "render", "ending")
DST_DIR = os.path.join(PROJ, "2d", "ending")

## 文件名 -> (要求尺寸, 留不留 alpha, 裁不裁透明边)
JOBS = {
    "cell.png": ((2560, 1600), False, False),
    "tnt.png": ((512, 512), True, True),
    "laptop.png": ((512, 512), True, True),
}


def main():
    try:
        from PIL import Image
    except ImportError:
        print("[post_ending] 需要 Pillow")
        return 1
    if not os.path.isdir(DST_DIR):
        os.makedirs(DST_DIR)
    bad = 0
    for name, (want, keep_a, crop) in JOBS.items():
        src = os.path.join(SRC_DIR, name)
        if not os.path.isfile(src):
            print("[post_ending] 缺 %s —— 先跑 headless.py -- ending" % name)
            bad += 1
            continue
        im = Image.open(src)
        if im.size != want:
            print("[post_ending] %s 尺寸 %s，应为 %s —— 不搬"
                  % (name, im.size, want))
            bad += 1
            continue
        if keep_a:
            im = im.convert("RGBA")
            if crop:
                box = im.getbbox()          # 非透明内容的外接框
                if box is not None:
                    im = im.crop(box)
        else:
            im = im.convert("RGB")
        dst = os.path.join(DST_DIR, name)
        im.save(dst)
        print("[post_ending] %s -> 2d/ending/%s  %dx%d"
              % (name, name, im.size[0], im.size[1]))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
