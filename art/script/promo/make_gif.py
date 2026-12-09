"""把 shot.gd 连拍出来的一串 PNG 装成一张能循环的 GIF（GameJolt 缩略图用）。

    python art/script/promo/make_gif.py <帧目录/前缀> <输出.gif>
        [--w 1280] [--h 720] [--fps 10] [--every 3] [--tail 0.55]
        [--colors 256] [--shared] [--dither]

## 循环是怎么接上的

第 0 帧就是闪光灯最亮那一下（见 shot.gd `_burst` 的说明），最后一帧是黑的。
所以循环回到开头是一次**硬切** —— 而闪光灯本来就是硬切，那一下读起来正好像
"它又闪了一次"。别去给首尾做交叉淡入，那会把闪光灯变成呼吸灯。

## 三条压体积的路，只有两条该走

GIF 每一帧都是一整张调色板位图，**体积基本上就是"亮帧数 x 每帧大小"**
（实测这段动画每张亮帧约 400 KB，黑帧几乎不占）。所以：

1. **抽帧**（`--every`）—— 唯一真正有效的那条。淡出是连续变化，
   10 fps 和 30 fps 在缩略图上看不出差别，体积却差三倍。
2. **尾巴上那段黑合成一帧** —— 闪光灯淡完之后是一串几乎一样的黑帧，
   合成一帧、把时长挂在它身上，观感完全一样。省得不多但白捡。
3. ~~减色~~ —— **别走**。256 -> 128 只省 20%，但天花板那片大面积渐变
   立刻出色带，豹子身上的斑点也糊掉。实测 128 就能看出来，96 很明显。

## 调色板：默认每帧一张，不抖动

这段动画本质上是"同一间屋越来越暗"，每一帧的色彩范围都很窄。
让每帧用自己的 256 色自适应调色板，等于每帧都拿满 256 级去描它自己那一段，
**灰阶足够细，根本不需要抖动**。抖动是逐像素噪点，开了体积就翻倍。

`--shared` 是另一条路：所有帧共用一张调色板（帧间不会有调色板漂移，
适合画面变化很小的动画）。这里默认不走它，因为它在这段素材上明显更差：
二十张里十几张接近全黑，等权拼出来的马赛克八成是黑的，median-cut 于是
把色位全花在近黑的层次上 —— 最亮那一帧被挤成一片灰褐，豹子的黄和墙上
那盏绿灯全没了。所以 `--shared` 这条路里的马赛克是**按亮度加权**的，
即便如此还是不如每帧各自量化。
"""
import argparse
import glob
import math
import os
import sys

from PIL import Image, ImageChops


def load(prefix, every):
    """`<前缀>_000.png` 那一串。前缀带不带 .png 都行。

    抽帧**从第 0 张开始**：第 0 张是闪光灯最亮那一下，既是循环起点也是
    浏览器不放动画时显示的静帧，丢了就等于换了张缩略图。
    """
    stem = prefix[:-4] if prefix.lower().endswith(".png") else prefix
    files = sorted(glob.glob(stem + "_[0-9][0-9][0-9].png"))
    if not files:
        sys.exit("找不到 %s_000.png 那一串。先跑连拍（gif.sh）。" % stem)
    return files[::max(1, every)]


def crop_resize(im, w, h):
    """居中裁到目标宽高比再缩放。

    渲染出来是 16:10（2560x1600），缩略图要 16:9 —— 直接 resize 会压扁，
    所以先按目标比例居中裁掉上下，再等比缩。
    """
    want = w / h
    if im.width / im.height > want:          # 太宽，裁两边
        nw = int(round(im.height * want))
        box = ((im.width - nw) // 2, 0, (im.width - nw) // 2 + nw, im.height)
    else:                                    # 太高，裁上下
        nh = int(round(im.width / want))
        box = (0, (im.height - nh) // 2, im.width, (im.height - nh) // 2 + nh)
    return im.crop(box).resize((w, h), Image.LANCZOS)


def rms_diff(a, b):
    """两帧的均方根差（0..255）。用来认出"尾巴上那串一样的黑帧"。

    走直方图不逐像素：`histogram()` 是 C 实现，768 个桶（RGB 各 256），
    第 i 个桶的数量乘上 (i % 256)² 就是那一档差值的平方和。
    """
    hist = ImageChops.difference(a, b).histogram()
    sq = sum(count * (i % 256) ** 2 for i, count in enumerate(hist))
    return math.sqrt(sq / float(a.size[0] * a.size[1] * 3))


def weighted_palette(frames, w, h, cols):
    """`--shared` 那条路：按亮度加权拼一张马赛克，量化出共用调色板。

    每帧占的面积按它自己的平均亮度给（1..6 档边长）。亮帧占大块，黑帧只占
    一小条 —— 暗部因此少分到几个色位，但暗部本来就看不清，而静帧的颜色
    是这张缩略图的全部。
    """
    lum = [max(1.0, sum(f.convert("L").resize((32, 18)).getdata()) / (32.0 * 18.0))
           for f in frames]
    top = max(lum)
    tiles = [(f, max(1, int(round((l / top) ** 0.5 * 6)))) for f, l in zip(frames, lum)]
    unit = 64
    side = int(math.ceil(math.sqrt(sum(k * k for _, k in tiles)))) * unit
    mosaic = Image.new("RGB", (side, side))
    x = y = row_h = 0
    for f, k in sorted(tiles, key=lambda t: -t[1]):
        s = k * unit
        if x + s > side:
            x, y, row_h = 0, y + row_h, 0
        if y + s > side:
            break
        mosaic.paste(f.resize((s, s), Image.LANCZOS), (x, y))
        x += s
        row_h = max(row_h, s)
    return mosaic.quantize(colors=cols, method=Image.MEDIANCUT)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("prefix")
    ap.add_argument("out")
    ap.add_argument("--w", type=int, default=1280)
    ap.add_argument("--h", type=int, default=720)
    ap.add_argument("--fps", type=float, default=10.0,
                    help="**抽帧之后**的帧率。渲的时候是 --fixed-fps N，这里填 N/every")
    ap.add_argument("--every", type=int, default=3,
                    help="每 N 张取一张。体积几乎跟帧数成正比，这是唯一有效的减肥手段")
    ap.add_argument("--tail", type=float, default=0.55,
                    help="尾巴那段黑保留多久（秒）。0 = 不合并")
    ap.add_argument("--tail-eps", type=float, default=2.0,
                    help="尾巴合并的判据：跟末帧的 RMS 差小于这个数就当成一样")
    ap.add_argument("--colors", type=int, default=256,
                    help="别往下调，见文件头第 3 条")
    ap.add_argument("--shared", action="store_true",
                    help="所有帧共用一张调色板（默认是每帧一张）")
    ap.add_argument("--dither", action="store_true",
                    help="抖动。每帧各自量化时不需要，开了只是体积翻倍")
    a = ap.parse_args()

    files = load(a.prefix, a.every)
    frames = [crop_resize(Image.open(f).convert("RGB"), a.w, a.h) for f in files]
    per = int(round(1000.0 / a.fps))
    print("读到 %d 帧（每 %d 张取一张）-> %dx%d @ %.0f fps（每帧 %d ms）"
          % (len(frames), a.every, a.w, a.h, a.fps, per))

    # ---- 尾巴上那串几乎一样的黑帧合成一帧 -------------------------------
    delays = [per] * len(frames)
    if a.tail > 0 and len(frames) > 2:
        keep = len(frames)
        while keep > 2 and rms_diff(frames[keep - 2], frames[-1]) < a.tail_eps:
            keep -= 1
        if keep < len(frames):
            print("尾巴 %d 帧几乎一模一样 -> 合成 1 帧，挂 %d ms"
                  % (len(frames) - keep + 1, int(a.tail * 1000)))
            frames = frames[:keep]
            delays = [per] * keep
            delays[-1] = int(round(a.tail * 1000))

    # ---- 量化 -----------------------------------------------------------
    cols = max(2, min(256, a.colors))
    d = Image.Dither.FLOYDSTEINBERG if a.dither else Image.Dither.NONE
    if a.shared:
        pal = weighted_palette(frames, a.w, a.h, cols)
        q = [f.quantize(palette=pal, dither=d) for f in frames]
    else:
        q = [f.quantize(colors=cols, method=Image.MEDIANCUT, dither=d) for f in frames]

    q[0].save(a.out, save_all=True, append_images=q[1:], duration=delays,
              loop=0, optimize=True, disposal=1)
    kb = os.path.getsize(a.out) / 1024.0
    print("%s\n  %d 帧  %.2f 秒一圈  %d 色  调色板=%s  抖动=%s  %.0f KB (%.2f MB)"
          % (a.out, len(q), sum(delays) / 1000.0, cols,
             "共用" if a.shared else "每帧",
             "开" if a.dither else "关", kb, kb / 1024.0))


if __name__ == "__main__":
    main()
