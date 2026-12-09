"""在代打探针的截图上标出手电筒瞄准点。

    python art/script/promo/mark_aim.py <探针日志> <截图目录> <输出目录>

读日志里的 `[shotaim] <名字> new=x,y old=x,y view=W,H`（视口坐标），
按截图实际尺寸缩放后画两个标记：
    绿色十字 = 现在瞄的点（露出来的身体上）
    红色叉   = 第一版会瞄的点（整张图的重心，不管遮挡 —— 牛妈妈 / 牛来爸是墙后面的胸口）
"""
import re, sys, os
from PIL import Image, ImageDraw

log, shots, out = sys.argv[1:4]
os.makedirs(out, exist_ok=True)
pat = re.compile(r"\[shotaim\] (\S+) new=([\d.-]+),([\d.-]+) old=([\d.-]+),([\d.-]+) view=(\d+),(\d+)")
for line in open(log, encoding="utf-8", errors="ignore"):
    m = pat.search(line)
    if not m:
        continue
    name = m.group(1)
    nx, ny, ox, oy, vw, vh = map(float, m.groups()[1:])
    src = os.path.join(shots, name + ".png")
    if not os.path.exists(src):
        continue
    im = Image.open(src).convert("RGB")
    sx, sy = im.width / vw, im.height / vh
    d = ImageDraw.Draw(im)
    def cross(x, y, col, r=18, w=4):
        d.line([(x - r, y), (x + r, y)], fill=col, width=w)
        d.line([(x, y - r), (x, y + r)], fill=col, width=w)
        d.ellipse([x - r, y - r, x + r, y + r], outline=col, width=2)
    def xmark(x, y, col, r=14, w=4):
        d.line([(x - r, y - r), (x + r, y + r)], fill=col, width=w)
        d.line([(x - r, y + r), (x + r, y - r)], fill=col, width=w)
    cross(nx * sx, ny * sy, (60, 255, 90))
    if name != "06_flash_on_snake":
        xmark(ox * sx, oy * sy, (255, 60, 60))
    dist = ((nx - ox) ** 2 + (ny - oy) ** 2) ** 0.5
    d.rectangle([0, 0, im.width, 34], fill=(0, 0, 0))
    txt = f"{name}   green = AI aim now   red = old aim ({dist:.0f} px away in 2560x1600)"
    if name == "06_flash_on_snake":
        txt = f"{name}   green = AI aim (snake is drawn above the wall, nothing hides it)"
    d.text((10, 10), txt, fill=(255, 255, 255))
    dst = os.path.join(out, name + "_marked.png")
    im.save(dst)
    print(dst)
