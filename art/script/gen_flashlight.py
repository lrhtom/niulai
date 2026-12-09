"""
gen_flashlight.py —— 手电筒那两张遮罩（2d/fx/light/torch_*.png）

用项目 Python 跑（不进 Blender —— 这是屏幕空间的图层，按
memory/art-pipeline-blender-first.md 的分工线属于"程序化生成"那一列）：
    python art/script/gen_flashlight.py

产出两张**同尺寸**的图，游戏里是同一个 Sprite2D（player/touch）换 texture：
    2d/fx/light/torch_off.png   100% 不透明的黑 —— 手电筒关着，回头什么都看不见
    2d/fx/light/torch_on.png    中间挖一个软边的洞 —— 就是手电筒那束光

为什么是"挖洞"而不是"画一束光"：回头看那张底图本来就是按
「手电筒从玩家眼睛的位置打出去」渲的（见 build_look_back.flash()），
所以光照方向已经烤进图里了，运行时只需要决定**哪一块给看**。
挖洞比叠加光便宜，也不会把底图的暗部提亮成灰。

尺寸 1408x896：这个节点跟着鼠标跑，所以要按"光标在屏幕角上也盖得住"来定
缩放（见下面那段），算出来 scale=4。软边渐变放大四倍完全看不出来，
没必要按视口 1:1 出图 —— 那是 16 MB 显存。
"""

import os

import numpy as np
from PIL import Image

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "fx", "light")

W, H = 1408, 896

## ── 光斑大小是**反着算**的，别直接调 RX/RY ───────────────────────────────
##
## 这张遮罩在游戏里是 player/touch 那个 Sprite2D 的贴图，而那个节点**跟着鼠标跑**
## （见 code/look_back.gd）。于是有两条互相拉扯的约束：
##
##   盖得住：光标怼到屏幕角上时整张图还得盖满视口 => 半张图 >= 一个视口
##           1408/2 x SCALE >= 2560 x 1.10   ->  SCALE >= 4.00
##            896/2 x SCALE >= 1600 x 1.10   ->  SCALE >= 3.93
##   光斑小：光斑的屏幕半径 = 贴图里的半径 x SCALE
##
## 两条一起意味着 **scale 一动，光斑就跟着变**。所以这里先定"屏幕上想要多大"，
## 再除以 SPRITE_SCALE 折回贴图坐标 —— 想改光斑改 BEAM_PX，不要改 SPRITE_SCALE。
VIEW_W, VIEW_H = 2560, 1600
COVER = 1.10                # stretch/aspect=expand，窗口更宽时可视区会超过 2560
SPRITE_SCALE = 8.0          # 必须跟 look_back.gd 的 SCALE 一致（用户定的 8）
BEAM_PX = 584.0             # 屏幕上"彻底黑掉"的横向半径
##                            注：BEAM_PX / SPRITE_SCALE 才是贴图里的半径。
##                            8.0/584 与 4.0/292 折出来的贴图完全一样 ——
##                            改 SPRITE_SCALE 时要同比例改 BEAM_PX，
##                            否则贴图会跟着变（那才是真的改了光斑）。
BEAM_ASPECT = 1.24          # 光斑横:竖，沿用原来那个椭圆的比例

# 光斑：核心 / 半影 / 全黑 三段。数值是归一化半径 r（下面把 x y 各自
# 按 RX RY 归一化，所以 r=1 就是那个椭圆本身）。
R_CORE = 0.62               # r 小于这个：全透明，看得一清二楚
R_MID = 1.00                # 到这里衰减到 A_MID
R_EDGE = 1.52               # 到这里彻底黑
A_MID = 0.46                # 半影处还能透过多少
WOBBLE = 0.055              # 边缘的低频抖动幅度，免得是个完美的 CG 椭圆
GRAIN = 0.020               # 细颗粒，跟其他图层的噪点对上

# 由上面反解出来的椭圆半轴（占整幅的比例）。别手改这两行。
_BX = BEAM_PX / SPRITE_SCALE
RX = _BX / (R_EDGE * W)
RY = (_BX / BEAM_ASPECT) / (R_EDGE * H)

SEED = 17


def _smooth(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def beam():
    """返回 alpha 图（1 = 全黑挡住，0 = 全透明）。"""
    rng = np.random.default_rng(SEED)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    nx = (xx - (W - 1) / 2.0) / (RX * W)
    ny = (yy - (H - 1) / 2.0) / (RY * H)
    r = np.hypot(nx, ny)

    # 低频抖动：按角度给半径加一点起伏。手电筒的光斑边缘本来就不圆 ——
    # 有反光杯的棱、有灰尘、有墙面的起伏。
    ang = np.arctan2(ny, nx)
    r = r * (1.0 + WOBBLE * (np.sin(ang * 3.0 + 0.7)
                             + 0.6 * np.sin(ang * 5.0 - 1.9)) * 0.5)

    a = np.where(
        r < R_CORE, 0.0,
        np.where(r < R_MID,
                 _smooth((r - R_CORE) / (R_MID - R_CORE)) * A_MID,
                 A_MID + _smooth((r - R_MID) / (R_EDGE - R_MID))
                 * (1.0 - A_MID)))
    a = np.clip(a, 0.0, 1.0)
    if GRAIN:
        a = np.clip(a + rng.normal(0.0, GRAIN, a.shape).astype(np.float32)
                    * (a * (1.0 - a) * 4.0), 0.0, 1.0)
    return a.astype(np.float32)


def _save(alpha, name):
    os.makedirs(OUT, exist_ok=True)
    rgba = np.zeros((H, W, 4), dtype=np.uint8)      # RGB 全 0 = 纯黑
    rgba[..., 3] = (np.clip(alpha, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    p = os.path.join(OUT, name + ".png")
    Image.fromarray(rgba, "RGBA").save(p)
    print("[gen_flashlight] ->", p)
    return p


def _check():
    """盖不盖得住，是能算的 —— 算给自己看，别等游戏里露边才发现。"""
    ok_x = (W / 2.0) * SPRITE_SCALE >= VIEW_W * COVER
    ok_y = (H / 2.0) * SPRITE_SCALE >= VIEW_H * COVER
    print("[gen_flashlight] scale=%.2f 时半张图 %.0f x %.0f，需要 >= %.0f x %.0f  ->  %s"
          % (SPRITE_SCALE, W / 2.0 * SPRITE_SCALE, H / 2.0 * SPRITE_SCALE,
             VIEW_W * COVER, VIEW_H * COVER,
             "盖得住" if (ok_x and ok_y) else "!! 盖不住，光标挪到边上会露边"))
    print("[gen_flashlight] 光斑屏幕半径：全透 %.0f x %.0f / 半影 %.0f x %.0f "
          "/ 全黑 %.0f x %.0f px"
          % (R_CORE * RX * W * SPRITE_SCALE, R_CORE * RY * H * SPRITE_SCALE,
             R_MID * RX * W * SPRITE_SCALE, R_MID * RY * H * SPRITE_SCALE,
             R_EDGE * RX * W * SPRITE_SCALE, R_EDGE * RY * H * SPRITE_SCALE))
    print("[gen_flashlight] main.tscn 里 player/touch 的 scale 要设成 (%.0f, %.0f)"
          % (SPRITE_SCALE, SPRITE_SCALE))


def main():
    _check()
    _save(np.ones((H, W), dtype=np.float32), "torch_off")
    _save(beam(), "torch_on")


if __name__ == "__main__":
    main()
