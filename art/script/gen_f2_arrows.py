# -*- coding: utf-8 -*-
"""
gen_f2_arrows.py —— 2F 每扇门一个「走过去」箭头：场景节点 + 房间图

    python art/script/gen_f2_arrows.py            只打印，不落盘
    python art/script/gen_f2_arrows.py --write     写 floor2.tscn / player_marker.gd

## 为什么要生成，不手摆

箭头必须**正对着门**。门在全景图上的像素位置已经在 `2d/f2/doors.json` 里了
（渲染时实测出来的，每扇门都有 `px` / `py`），手摆等于把同一个数字抄第二遍 ——
抄错了的表现是"箭头飘在墙上"，画面上不报错，只是看着有点怪。

25 扇门（11 间屋，每对门两边各记一次）全部由这里生成。

## 坐标怎么换

箭头挂在 `bg` 底下，`bg` 是**居中的** Sprite2D（2880x960 的全景）：

    bg 局部坐标 = 全景像素 - (1440, 480)

`bg` 自己 scale=(2,2)，子节点跟着一起放大 —— 所以箭头贴图按**全景 1x 像素**
做就行，屏幕上会是两倍大。别在这里补偿那个 2，补了以后换缩放就全乱。

## 命名（沿用用户在 floor2.tscn 里起的头）

    arrow_group/<rid>_<NN>/go_<MM>        NN、MM 是**房号+1**（两位）
    arrow_group/lobby_01/go_to_elvt       电梯是特例：它不在 self_location 里

房号 = `player_marker.self_location` 的 key（0..10，电梯不占号）。
+1 之后正好等于监控地图上印的编号减一 —— 地图上电梯是 01，表里没有它。
"""

import io
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(PROJ, "art", "svg"))

DOORS = os.path.join(PROJ, "2d", "f2", "doors.json")
TSCN = os.path.join(PROJ, "floor_scene", "floor2.tscn")
MARKER = os.path.join(PROJ, "code", "floor2", "player_marker.gd")

## 箭头贴图。`gen_f2_arrow_tex.py` 出的，挂在每个箭头 Sprite2D 上。
ARROW_TEX = "res://2d/f2/arrow.png"
ARROW_TEX_HOVER = "res://2d/f2/arrow_hover.png"
ARROW_SIZE = 96.0

## 监控地图上印的房间编号。**直接问 gen_map_2f 要**，别抄一份 ——
## 玩家在手机上看到的就是那个编号，这里的翻译 key 必须跟它对得上。
from gen_map_2f import CODES                                    # noqa: E402

## Label 相对箭头中心的框（箭头贴图 96x96，所以中心 +-48 就是牌子边缘）。
##
## **横着占满整块牌子**：文字居中对齐，框不对称的话字就偏一边。
## 用户原来那两个草稿框是 (-16.5, 17, 31.5, 40) —— 中心在 +7.5，字会往右歪；
## 而且那是按小字号摆的，字号提到原生档（28，屏幕上 56）之后字会挂到牌子外面去。
## 数字落在纹理的 56..86 那一段（牌子内框 6..90，人字箭头让到 13..51）。
##
## **这是相对按钮左上角的**，不是相对中心。箭头从 Sprite2D 改成 TextureButton
## 之后坐标系换了：Sprite2D 居中（原点在图心），Control 的原点在**左上角**。
## 照抄居中那版的负数，Label 会跑到牌子外面左上方去。
LABEL_RECT = (0.0, 56.0, 96.0, 86.0)


def load():
    d = json.load(io.open(DOORS, encoding="utf-8"))
    # 房号顺序 = doors.json 里房间的顺序去掉电梯，跟 player_marker 那张表一致
    order = [k for k in d["rooms"] if k != "ele"]
    idx = {rid: i for i, rid in enumerate(order)}
    return d, order, idx


def arrow_name(to, idx):
    """箭头节点名。电梯没有房号，只能按名字来 —— 用户起的头就是这么写的。"""
    return "go_to_elvt" if to == "ele" else "go_%02d" % (idx[to] + 1)


def build(d, order, idx):
    """返回 (tscn 片段, go_next 片段, 统计)。"""
    pw, ph = d["pano"]["w"], d["pano"]["h"]
    tscn = ['[node name="arrow_group" type="Node2D" parent="bg" unique_id=783000053]']
    gonext = {}
    n_door = 0
    uid = 783000100
    for rid in order:
        r = d["rooms"][rid]
        grp = "%s_%02d" % (rid, idx[rid] + 1)
        uid += 1
        tscn.append("")
        tscn.append('[node name="%s" type="Node2D" parent="bg/arrow_group" '
                    'unique_id=%d]' % (grp, uid))
        # 只有当前所在那间屋的箭头该露出来，别的全收着 —— 默认全 false，
        # 运行时由 player_marker._enter() 只打开一组。
        tscn.append("visible = false")
        rows = []
        for door in r["doors"]:
            to = door["to"]
            nm = arrow_name(to, idx)
            x = round(door["px"] - pw / 2.0, 1)
            y = round(door["py"] - ph / 2.0, 1)
            uid += 1
            tscn.append("")
            # **TextureButton 不是 Sprite2D**：要能点就得是 Control。
            # Control 用 offset_* 定左上角，所以门的中心要减半个牌子。
            tscn.append('[node name="%s" type="TextureButton" '
                        'parent="bg/arrow_group/%s" unique_id=%d]'
                        % (nm, grp, uid))
            h = ARROW_SIZE / 2.0
            tscn.append("offset_left = %g" % (x - h))
            tscn.append("offset_top = %g" % (y - h))
            tscn.append("offset_right = %g" % (x + h))
            tscn.append("offset_bottom = %g" % (y + h))
            tscn.append('texture_normal = ExtResource("20_arrow")')
            tscn.append('texture_hover = ExtResource("21_arrowh")')
            tscn.append('texture_pressed = ExtResource("21_arrowh")')
            uid += 1
            tscn.append("")
            tscn.append('[node name="Label" type="Label" '
                        'parent="bg/arrow_group/%s/%s" unique_id=%d]'
                        % (grp, nm, uid))
            for k, v in zip(("offset_left", "offset_top",
                             "offset_right", "offset_bottom"), LABEL_RECT):
                tscn.append("%s = %g" % (k, v))
            # 文案**不写进场景**：运行时由 player_marker 按 i18n 填（用户令）
            rows.append((nm, -1 if to == "ele" else idx[to], to, door["shut"]))
            n_door += 1
        gonext[rid] = rows
    return "\n".join(tscn), gonext, n_door


def gdscript(gonext, d, idx, order):
    """每间屋的 arrows / go_next 两行，插进 self_location。"""
    out = {}
    for rid in order:
        rows = gonext[rid]
        # 房间名的翻译 key。**名字不写进场景、也不烤进贴图**（用户令：
        # 界面文字一律 Label + 双语），箭头上那行字运行时按这个 key 查。
        lines = ['\t\tcode = "%s",' % CODES[rid],
                 '\t\tname_key = "F2_N%s",' % CODES[rid],
                 '\t\tarrows = "%s_%02d",' % (rid, idx[rid] + 1),
                 "\t\tgo_next = {"]
        for nm, dest, to, shut in rows:
            note = d["rooms"][to]["name"] if to in d["rooms"] else to
            lines.append('\t\t\t"%s": %d,%s  # %s%s'
                         % (nm, dest, "" if dest >= 0 else " " * 1,
                            note, "（关着的门）" if shut else ""))
        lines.append("\t\t},")
        out[rid] = "\n".join(lines)
    return out


def check(d, order, idx, gonext):
    """图论自检。**只报，不改** —— 三条都是画面上看不出来的错。"""
    bad = []
    # 1. 边必须对称：A 能走到 B，B 就必须能走回 A。不对称的表现是"走进去出不来"
    edge = set()
    for rid in order:
        for nm, dest, to, _shut in gonext[rid]:
            edge.add((rid, to))
    for a, b in sorted(edge):
        if b != "ele" and (b, a) not in edge:
            bad.append("单向边 %s -> %s（走进去出不来）" % (a, b))
    # 2. 每间屋的箭头名不能重名 —— 重名的话 go_next 只剩一条，另一扇门点不动
    for rid in order:
        names = [nm for nm, _d, _t, _s in gonext[rid]]
        if len(names) != len(set(names)):
            bad.append("%s 里箭头重名：%s" % (rid, names))
    # 3. 从 0 号出发必须能走到所有屋 —— 走不到的屋等于做了也进不去
    adj = {}
    for rid in order:
        adj[rid] = [t for _n, _d, t, _s in gonext[rid] if t != "ele"]
    seen, stack = {order[0]}, [order[0]]
    while stack:
        for nb in adj[stack.pop()]:
            if nb not in seen:
                seen.add(nb)
                stack.append(nb)
    miss = [r for r in order if r not in seen]
    if miss:
        bad.append("从 %s 走不到：%s" % (order[0], " ".join(miss)))
    return bad


def main():
    d, order, idx = load()
    tscn, gonext, n_door = build(d, order, idx)
    gd = gdscript(gonext, d, idx, order)
    bad = check(d, order, idx, gonext)

    print("[f2arrows] %d 间屋 / %d 个箭头" % (len(order), n_door))
    for rid in order:
        print("   %-6s %-10s %s" % (
            rid, "%s_%02d" % (rid, idx[rid] + 1),
            "  ".join("%s->%s" % (n, t) for n, _dd, t, _s in gonext[rid])))
    if bad:
        print("\n!! 图有问题：")
        for b in bad:
            print("   " + b)
        return 1
    print("\n   边对称 / 无重名 / 从 %s 能走到全部 %d 间" % (order[0], len(order)))

    if "--write" not in sys.argv:
        print("\n（没加 --write，什么都没写）")
        return 0

    # ---------------- floor2.tscn：整棵 arrow_group 换掉
    s = io.open(TSCN, encoding="utf-8", newline="").read()
    nl = "\r\n" if "\r\n" in s else "\n"
    if "21_arrowh" not in s:
        last = s.rindex("[ext_resource")
        end = s.index("\n", last)
        add = ""
        if "20_arrow" not in s:
            add += ('[ext_resource type="Texture2D" path="%s" id="20_arrow"]' % ARROW_TEX
                    + nl)
        add += ('[ext_resource type="Texture2D" path="%s" id="21_arrowh"]'
                % ARROW_TEX_HOVER)
        s = s[:end + 1] + add + nl + s[end + 1:]
    # 旧的 arrow_group 子树 = 从它那一行到下一个不属于它的 [node
    i0 = s.index('[node name="arrow_group"')
    i1 = i0
    for m in re.finditer(r"^\[node ", s[i0:], re.M):
        p = i0 + m.start()
        if p == i0:
            continue
        head = s[p:s.index("]", p)]
        if 'parent="bg/arrow_group' not in head:
            i1 = p
            break
    s = s[:i0] + tscn.replace("\n", nl) + nl + nl + s[i1:]
    io.open(TSCN, "w", encoding="utf-8", newline="").write(s)
    print("\n-> %s" % TSCN)

    # ---------------- player_marker.gd：每间屋补 arrows / go_next
    m = io.open(MARKER, encoding="utf-8", newline="").read()
    mnl = "\r\n" if "\r\n" in m else "\n"
    n = 0
    for rid in order:
        anchor = '\t\tanime = "res://2d/f2/%s.png",' % rid
        assert m.count(anchor) == 1, (rid, m.count(anchor))
        # **先剥掉上一次生成的三样再插**。生成器必须能反复跑 —— 平面图一改
        # 就得重来，不能要求人先手动把上一版清干净（我自己就在这上面栽过一次：
        # 忘了剥，跑三遍就变成三份 go_next，而 GDScript 后一个键覆盖前一个，
        # **不报错**，只是编辑器里那张表看着莫名其妙地长）。
        pat = (re.escape(anchor)
               + r"(?:\r?\n(?:[ \t]*(?:code|name_key|arrows) = [^\r\n]*"
                 r"|[ \t]*go_next = \{(?:[^{}]|\{[^{}]*\})*\},))*")
        m = re.sub(pat, lambda _mm: anchor.replace("\\", "\\\\"), m, count=1)
        m = m.replace(anchor, anchor + mnl + gd[rid].replace("\n", mnl), 1)
        n += 1
    io.open(MARKER, "w", encoding="utf-8", newline="").write(m)
    print("-> %s（%d 间屋补上 arrows / go_next）" % (MARKER, n))
    return 0


if __name__ == "__main__":
    sys.exit(main())
