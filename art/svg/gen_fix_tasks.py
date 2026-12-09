# -*- coding: utf-8 -*-
"""
gen_fix_tasks.py —— 系统维护页那六个小任务用到的所有零件

产出到 2d/f2/：
    tbtn{,_hover,_off}.png    222x74    确定 / 返回（两颗共用一张底板，字是 Label）
    tnode{,_hover,_on}.png     74x74    连连看的接线柱
    tfan{,_hover}.png         222x222   风扇（机脚朝下，所以"正着"是唯一的）
    tlock{,_hover,_on}.png    111x111   门禁锁（关着 / 开了）
    tpipe{,_hover}.png        148x148   水管（一段带流向箭头的直管）
    tarrow.png                 74x74    水管上方的目标方向标
    tminus{,_hover}.png        74x74    加减按钮
    tplus{,_hover}.png         74x74

## 尺寸都按 x1.48 反推

这些零件全在平板屏幕里：bg(x2) x cam_yunque(x0.74) = **x1.48**。
所以贴图边长 = 节点矩形 x 1.48，节点矩形一律取 25 的倍数，
乘完正好是整数（50->74，75->111，100->148，150->222），上屏 1:1 不糊。

## 一张底板，四种状态

`_tone` 那套（常态 / 悬停 / 不可用）跟 gen_f2_panel 是同一套，
额外多一档 `on`（已完成 / 已点过）用橙 —— 跟门控面板「橙=激活」同源。

## 风扇为什么带机脚

「摆正」得有唯一解。光画三片扇叶的话转 120 度看着一模一样，
玩家没法判断到底正没正。加一个**机脚 + 一根出线管**之后，
四个朝向彼此可分，正着就只有一个。

机脚画在**底边**（用户令 2026-09-02，原来在顶边）。理由是不用教：
真风扇的底座本来就贴着地，「底座朝下」就是正的，没有第二种读法。
朝上的话得先告诉玩家"正着"长什么样，规则凭空多一条。
贴图不转 = 底座朝下 = 正确，所以 fans.gd 里判定仍然是 rotation 0。

跑：python art/svg/gen_fix_tasks.py
"""

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_ctl_panel import (BG_OFF, BG_ON, EDGE_OFF, EDGE_ON, INK_OFF, INK_ON,
                           DIM, LED_OFF)

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "f2")
SS = 4


def _tone(state):
    """常态 / 悬停 / 已完成(on) / 不可用(off) 四档。**只调颜色，形状一个不动。**"""
    if state == "on":
        return EDGE_ON, INK_ON, BG_ON, 215
    if state == "hover":
        return (tuple(min(255, int(c * 1.45)) for c in EDGE_OFF),
                tuple(min(255, int(c * 1.25)) for c in INK_OFF),
                tuple(min(255, int(c * 1.35)) for c in BG_OFF), 232)
    if state == "off":
        return (tuple(int(c * 0.45) for c in EDGE_OFF), DIM,
                tuple(int(c * 0.8) for c in BG_OFF), 150)
    return EDGE_OFF, INK_OFF, BG_OFF, 200


def _new(w, h):
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def _fin(img, w, h, blur):
    img = img.resize((w, h), Image.LANCZOS)
    return Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(blur)), img)


def _plate(d, w, h, r, edge, bg, plate, pad=3, wide=2.5):
    d.rounded_rectangle([pad * SS, pad * SS, (w - pad) * SS, (h - pad) * SS],
                        radius=r * SS, fill=bg + (plate,),
                        outline=edge + (255,), width=int(wide * SS))


# ---------------------------------------------------------------- 确定 / 返回
def tbtn(state):
    w, h = 222, 74
    img, d = _new(w, h)
    edge, ink, bg, plate = _tone(state)
    _plate(d, w, h, 10, edge, bg, plate)
    # 左边一道色带，跟这一层别的按钮同一个记号
    d.rounded_rectangle([7 * SS, 10 * SS, 12 * SS, (h - 10) * SS], radius=2 * SS,
                        fill=edge + (255,))
    return _fin(img, w, h, {"hover": 4.5, "on": 4.0, "normal": 3.0, "off": 1.8}[state])


# ---------------------------------------------------------------- 接线柱
def tnode(state):
    w = 74
    img, d = _new(w, w)
    edge, ink, bg, plate = _tone(state)
    c = w * SS / 2.0
    r = 30 * SS
    d.ellipse([c - r, c - r, c + r, c + r], fill=bg + (plate,),
              outline=edge + (255,), width=int(2.5 * SS))
    # 中间那颗压接点
    r2 = 11 * SS
    d.ellipse([c - r2, c - r2, c + r2, c + r2], fill=ink + (255,))
    return _fin(img, w, w, {"hover": 5.0, "on": 4.5, "normal": 3.0, "off": 1.8}[state])


# ---------------------------------------------------------------- 风扇
def tfan(hover):
    w = 222
    img, d = _new(w, w)
    edge, ink, bg, plate = _tone("hover" if hover else "normal")
    c = w * SS / 2.0
    _plate(d, w, w, 14, edge, bg, plate)
    # 机脚：**朝下**那一块 + 一根出线管。「摆正」的唯一解全靠它。
    # 朝下不朝上（用户令 2026-09-02）：真风扇的底座就在地上，
    # 「底座向下 = 摆正」不用教，玩家看一眼就知道该转到哪儿。
    d.rounded_rectangle([c - 26 * SS, (w - 34) * SS, c + 26 * SS, (w - 12) * SS],
                        radius=4 * SS, fill=edge + (255,))
    d.line([(c, (w - 52) * SS), (c, (w - 34) * SS)], fill=edge + (255,),
           width=int(6 * SS))
    # 外壳
    r = 62 * SS
    d.ellipse([c - r, c - r, c + r, c + r], outline=ink + (200,),
              width=int(4 * SS))
    # 三片扇叶
    for k in range(3):
        a0 = math.radians(k * 120 - 90)
        pts = [(c, c)]
        for t in range(0, 13):
            a = a0 + math.radians(t * 5)
            rr = (18 + t * 3.4) * SS
            pts.append((c + math.cos(a) * rr, c + math.sin(a) * rr))
        for t in range(12, -1, -1):
            a = a0 + math.radians(t * 5 - 26)
            rr = (18 + t * 3.4) * SS
            pts.append((c + math.cos(a) * rr, c + math.sin(a) * rr))
        d.polygon(pts, fill=ink + (235,))
    r2 = 15 * SS
    d.ellipse([c - r2, c - r2, c + r2, c + r2], fill=edge + (255,),
              outline=ink + (255,), width=int(2 * SS))
    return _fin(img, w, w, 5.0 if hover else 3.2)


# ---------------------------------------------------------------- 门禁锁
def tlock(state):
    w = 111
    img, d = _new(w, w)
    edge, ink, bg, plate = _tone(state)
    _plate(d, w, w, 9, edge, bg, plate)
    cx = w * SS / 2.0
    # 锁体
    d.rounded_rectangle([cx - 24 * SS, 56 * SS, cx + 24 * SS, 92 * SS],
                        radius=5 * SS, fill=ink + (235,))
    d.ellipse([cx - 5 * SS, 68 * SS, cx + 5 * SS, 78 * SS], fill=bg + (255,))
    # 锁梁：开了就往上弹一截、往右歪
    if state == "on":
        d.arc([cx - 12 * SS, 22 * SS, cx + 30 * SS, 64 * SS], 180, 20,
              fill=ink + (255,), width=int(6 * SS))
    else:
        d.arc([cx - 18 * SS, 30 * SS, cx + 18 * SS, 66 * SS], 180, 360,
              fill=ink + (255,), width=int(6 * SS))
        d.line([(cx - 18 * SS, 48 * SS), (cx - 18 * SS, 58 * SS)],
               fill=ink + (255,), width=int(6 * SS))
        d.line([(cx + 18 * SS, 48 * SS), (cx + 18 * SS, 58 * SS)],
               fill=ink + (255,), width=int(6 * SS))
    return _fin(img, w, w, {"hover": 4.5, "on": 4.0, "normal": 2.6, "off": 1.6}[state])


# ---------------------------------------------------------------- 水管
def tpipe(hover):
    w = 148
    img, d = _new(w, w)
    edge, ink, bg, plate = _tone("hover" if hover else "normal")
    _plate(d, w, w, 10, edge, bg, plate)
    c = w * SS / 2.0
    # 一段横着的管子，中间一个朝右的流向箭头 —— 转九十度就是别的方向
    d.rounded_rectangle([10 * SS, c - 26 * SS, (w - 10) * SS, c + 26 * SS],
                        radius=6 * SS, outline=edge + (255,), width=int(4 * SS))
    d.line([(24 * SS, c), (94 * SS, c)], fill=ink + (255,), width=int(7 * SS))
    d.polygon([(94 * SS, c - 18 * SS), (128 * SS, c), (94 * SS, c + 18 * SS)],
              fill=ink + (255,))
    # 两头的法兰
    for x in (10 * SS, (w - 10) * SS):
        d.line([(x, c - 26 * SS), (x, c + 26 * SS)], fill=edge + (255,),
               width=int(5 * SS))
    return _fin(img, w, w, 4.5 if hover else 3.0)


def tarrow():
    """水管上方的目标方向标。朝右，靠节点自己的 rotation 转到别的方向。"""
    w = 74
    img, d = _new(w, w)
    c = w * SS / 2.0
    d.line([(16 * SS, c), (44 * SS, c)], fill=INK_ON + (255,), width=int(6 * SS))
    d.polygon([(42 * SS, c - 14 * SS), (62 * SS, c), (42 * SS, c + 14 * SS)],
              fill=INK_ON + (255,))
    return _fin(img, w, w, 3.0)


# ---------------------------------------------------------------- 加 / 减
def tpm(plus, hover):
    w = 74
    img, d = _new(w, w)
    edge, ink, bg, plate = _tone("hover" if hover else "normal")
    _plate(d, w, w, 9, edge, bg, plate)
    c = w * SS / 2.0
    t = 5 * SS
    d.rounded_rectangle([c - 20 * SS, c - t, c + 20 * SS, c + t], radius=t,
                        fill=ink + (255,))
    if plus:
        d.rounded_rectangle([c - t, c - 20 * SS, c + t, c + 20 * SS], radius=t,
                            fill=ink + (255,))
    return _fin(img, w, w, 4.5 if hover else 3.0)


def main():
    os.makedirs(OUT, exist_ok=True)
    n = 0
    for state, suf in (("normal", ""), ("hover", "_hover"), ("off", "_off")):
        _save("tbtn" + suf, tbtn(state)); n += 1
    for state, suf in (("normal", ""), ("hover", "_hover"), ("on", "_on")):
        _save("tnode" + suf, tnode(state)); n += 1
        _save("tlock" + suf, tlock(state)); n += 1
    for hov, suf in ((False, ""), (True, "_hover")):
        _save("tfan" + suf, tfan(hov)); n += 1
        _save("tpipe" + suf, tpipe(hov)); n += 1
        _save("tminus" + suf, tpm(False, hov)); n += 1
        _save("tplus" + suf, tpm(True, hov)); n += 1
    _save("tarrow", tarrow()); n += 1
    print("  共 %d 张 -> 2d/f2/" % n)
    print("  节点矩形：tbtn 150x50  tnode 50  tfan 150  tlock 75  tpipe 100"
          "  tarrow 50  tminus/tplus 50")


def _save(name, img):
    f = os.path.join(OUT, name + ".png")
    img.save(f)
    print("  %-16s %dx%d  %.1f KB" % (name + ".png", img.size[0], img.size[1],
                                      os.path.getsize(f) / 1024.0))


if __name__ == "__main__":
    main()
