"""
gen_door_anim.py —— 把「门关上」的静态叠加层拆成卷帘下放的逐帧序列

为什么不重新渲染 14 帧：
    卷帘门是**从上往下卷出来**的，帘布是一排等距横向百叶。
    门半关时露出的那半截，跟全关时上半截**在画面上是同一批像素**
    （等距柱状投影里经度只跟 x/y 有关、跟高度 z 无关，所以门洞左右边界
     不随高度变化，帘布下放就是纯粹的「从上往下揭开」）。
    所以一张全关图就够切出全序列，省掉 2 侧 x 14 帧的 Cycles 渲染。

唯一要小心的是**切口不是水平线**：门在侧墙上斜着退进画面，
帘布顶边从 y=118 一路斜到 y=184（起伏 66 px）。所以这里逐列取
真实的 t(x)/b(x)，切口按 cut(x) = t + f*(b-t) 走，跟着透视歪。

每帧另外合成两样东西：
    · 底梁     —— 把全关图里真实渲染出来的橡胶底封条整条按列平移到切口处
    · 落影     —— 切口下方一道渐隐的暗带，卖「帘布把光挡掉了」

产出 2d/office/door/{left,right}_shut.png（横向雪碧图，14 帧）
以及 art/render/_preview/door_anim_{side}.png 供肉眼检查。

跑：python art/script/gen_door_anim.py
"""

import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _post import TEXTURE

PROJ = r"D:/godot/project/exp"
PREVIEW = os.path.join(PROJ, "art", "render", "_preview")

N = 9           # 帧数。第 0 帧全开（空帧），第 N-1 帧全关
PAD = 10        # 裁切留边
EDGE = 1.6      # 切口羽化（px）
RAIL = 11.0     # 底梁厚度（px）—— 对应 3D 里 4.4 cm 的橡胶封条
SHADOW = 26.0   # 切口下方落影长度（px）
SH_MAX = 0.50   # 落影最深处的 alpha


def edges(alpha):
    """逐列量出帘布的顶边 t(x) 和底边 b(x)；空列用最近的实心列补上。"""
    h, w = alpha.shape
    solid = (alpha > 0.5).sum(axis=0)
    cols = np.where(solid > 60)[0]
    if len(cols) == 0:
        raise RuntimeError("这张叠加层里没找到帘布")
    t = np.full(w, np.nan)
    b = np.full(w, np.nan)
    for x in cols:
        nz = np.where(alpha[:, x] > 0.5)[0]
        t[x], b[x] = nz[0], nz[-1]
    # 往两边按最近值外推，让羽化边那几列也有 t/b
    idx = np.where(~np.isnan(t))[0]
    t = np.interp(np.arange(w), idx, t[idx])
    b = np.interp(np.arange(w), idx, b[idx])
    return t, b, cols[0], cols[-1]


def over(dst, src_rgb, src_a):
    """直alpha 合成 src 到 dst 之上，两者都是 (h,w,·) 的 float。"""
    da = dst[..., 3]
    oa = src_a + da * (1.0 - src_a)
    safe = np.maximum(oa, 1e-6)[..., None]
    rgb = (src_rgb * src_a[..., None]
           + dst[..., :3] * da[..., None] * (1.0 - src_a[..., None])) / safe
    out = np.empty_like(dst)
    out[..., :3] = rgb
    out[..., 3] = oa
    return out


def _base_half():
    """底图的一半尺寸（Sprite2D 居中时，图左上角就在 -half 处）。"""
    im = Image.open(os.path.join(TEXTURE, "office", "room.png"))
    return im.size[0] // 2, im.size[1] // 2


def frames(side):
    src = os.path.join(TEXTURE, "office", "door", "%s_closed.png" % side)
    img = np.asarray(Image.open(src).convert("RGBA"), dtype=np.float32) / 255.0
    t, b, xa, xb = edges(img[..., 3])

    H, W = img.shape[:2]
    X0, X1 = max(0, xa - PAD), min(W, xb + PAD + 1)
    Y0 = max(0, int(t[xa:xb + 1].min()) - PAD)
    Y1 = min(H, int(b[xa:xb + 1].max()) + PAD + 1)
    sub = img[Y0:Y1, X0:X1].copy()
    tc, bc = t[X0:X1] - Y0, b[X0:X1] - Y0
    h, w = sub.shape[:2]

    yy = np.arange(h, dtype=np.float32)[:, None]
    curtain = sub[..., 3] > 0.5              # 「全关时这里是帘布」
    cix = np.arange(w)[None, :].repeat(h, 0)

    out = []
    for i in range(N):
        f = i / float(N - 1)
        if i == 0:                            # 全开 = 完全不画
            out.append(np.zeros((h, w, 4), np.float32))
            continue
        if i == N - 1:
            # 全关就是原图本身。走一遍切口会把 b(x) 以下那圈羽化尾巴削掉，
            # 于是「关着的门」跟改版前对不上 —— 直接原样返回最省事也最准。
            out.append(sub.copy())
            continue

        cut = (tc + f * (bc - tc)).astype(np.float32)   # (w,)
        u = cut[None, :] - yy                            # >0 在切口之上

        # ---- 帘布：切口以上原样，以下切掉
        fr = sub.copy()
        fr[..., 3] = sub[..., 3] * np.clip(u / EDGE, 0.0, 1.0)

        # ---- 落影：切口下方一道渐隐暗带（只在门洞范围内）
        sh = (SH_MAX * np.clip(1.0 + u / SHADOW, 0.0, 1.0)
              * (u < 0) * curtain * (yy <= bc[None, :]))
        fr = over(fr, np.zeros((h, w, 3), np.float32), sh.astype(np.float32))

        # ---- 底梁：把全关图底部那条封条整条按列平移到切口
        #      d(x) 逐列不同，正好就是透视的前缩量
        d = bc - cut
        band = np.clip(np.minimum(u + 1.0, RAIL - u + 1.0) / 1.5, 0.0, 1.0)
        if i < N - 1:            # 中间帧给底梁一点竖向拖影，卖速度感
            # 拖影长度跟着单帧位移走 —— 帧数砍到 5 以后每帧要走 100+ px，
            # 再用固定 5 px 的拖影就等于没有，动画会一格一格地蹦
            step = (bc - tc) / float(N - 1)
            smear = np.clip(0.22 * step, 2.0, 22.0)          # (w,)
            acc = np.zeros((h, w, 4), np.float32)
            tot = 0.0
            for k, wgt in ((0.0, 0.40), (0.25, 0.25), (0.5, 0.17),
                           (0.75, 0.11), (1.0, 0.07)):
                r = np.clip(np.round(yy + d[None, :] + k * smear[None, :]),
                            0, h - 1).astype(int)
                acc += sub[r, cix] * wgt
                tot += wgt
            rail = acc / tot
        else:
            r = np.clip(np.round(yy + d[None, :]), 0, h - 1).astype(int)
            rail = sub[r, cix]
        fr = over(fr, rail[..., :3], (rail[..., 3] * band).astype(np.float32))

        out.append(np.clip(fr, 0.0, 1.0))
    return out, (X0, Y0, w, h)


def main():
    os.makedirs(PREVIEW, exist_ok=True)
    box = {}
    for side in ("left", "right"):
        fs, (X0, Y0, w, h) = frames(side)
        box[side] = (X0, Y0, w, h)

        sheet = Image.new("RGBA", (w * N, h), (0, 0, 0, 0))
        for i, f in enumerate(fs):
            # 用 paste 不用 alpha_composite —— 后者会在低 alpha 处丢 RGB 精度，
            # 末帧就跟原本那张 *_closed.png 对不上了
            sheet.paste(Image.fromarray((f * 255.0 + 0.5).astype(np.uint8),
                                        "RGBA"), (i * w, 0))
        p = os.path.join(TEXTURE, "office", "door", "%s_shut.png" % side)
        sheet.save(p)
        print("  %-6s %d 帧  裁切 x=%d y=%d %dx%d  ->  %.0f KB"
              % (side, N, X0, Y0, w, h, os.path.getsize(p) / 1024.0))

        # 预览：把每帧压在办公室底图上，隔 3 帧取一张排成一行
        room = Image.open(os.path.join(TEXTURE, "office", "room.png"))
        # 预览最多排 8 张，帧数多就均匀抽样，首末两帧一定在里面
        pick = (list(range(N)) if N <= 8 else
                sorted({round(k * (N - 1) / 7.0) for k in range(8)}))
        pv = Image.new("RGB", (w * len(pick) + 6 * (len(pick) - 1), h),
                       (18, 18, 22))
        for j, i in enumerate(pick):
            c = room.crop((X0, Y0, X0 + w, Y0 + h)).convert("RGBA")
            c.alpha_composite(Image.fromarray(
                (fs[i] * 255.0 + 0.5).astype(np.uint8), "RGBA"))
            pv.paste(c.convert("RGB"), (j * (w + 6), 0))
        pv.save(os.path.join(PREVIEW, "door_anim_%s.png" % side))

    print("\n  贴到 cam_doors_and_light_contorl.gd 的常量（相对 2048x720 底图左上角）：")
    for side in ("left", "right"):
        X0, Y0, w, h = box[side]
        print("      %-6s ORIGIN = Vector2(%d, %d)   FRAME = %dx%d"
              % (side, X0, Y0, w, h))
    # 底图的一半，用来把"图左上角坐标"换成"居中 Sprite 的局部坐标"。
    # **要从图上现读，不能写死** —— 2026-08-30 底图从 2048x720 加高到
    # 2048x960，写死的 360 会让这行提示报出偏 120 的位置。
    hw, hh = _base_half()
    print("      background_front 里子节点局部坐标 = (X0 - %d, Y0 - %d)"
          % (hw, hh))
    for side in ("left", "right"):
        X0, Y0, w, h = box[side]
        print("      %-6s position = Vector2(%d, %d)  centered = false  hframes = %d"
              % (side, X0 - hw, Y0 - hh, N))


if __name__ == "__main__":
    main()
