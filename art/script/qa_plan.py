# -*- coding: utf-8 -*-
"""qa_plan.py —— 读 `art/plan/f6_qa.json`，画每间屋的**平面图** + 出一份体检报告。

    D:/blender.exe -b --python art/script/headless.py -- f6qa     先量
    python art/script/qa_plan.py                                  再看

输出：

    art/plan/f6_qa/<rid>.png    这间屋的平面：家具足迹 + 门 + 相机
    art/plan/f6_qa/_all.png     13 间拼一张
    终端                        每间屋的问题清单 + 空屋排名

## 判据（都是"读起来不对"，不是"数学上不对"）

    [撞相机] 家具的水平投影盖住原点。玩家眼睛就在原点上 ——
             会议桌铺满下半屏、脸贴在柜门上，全是这一条。
    [挡门]   压住门口那块净空（门宽 x 进屋 0.9 m）。门读作打不开。
    [穿墙]   伸到墙外面去了。挂墙的东西给 0.25 m 豁免。
    [悬空]   离地 0.3 m 以上、脚下方圆内什么都托不住、又不贴墙不贴顶。
    [空屋]   大件（足迹 >= 0.18 m^2）太少，或者家具占地率太低。

**一条都不自动改**：这里只负责指出来，改在 f6_props.py 手里。
"""

import json
import math
import os
import sys

from PIL import Image, ImageDraw

ROOT = r"D:/godot/project/exp"
QA = os.path.join(ROOT, "art/plan/f6_qa.json")
OUTDIR = os.path.join(ROOT, "art/plan/f6_qa")

PPM = 46                      # 平面图比例：像素 / 米
PAD = 26
DOOR_KEEP_D = 0.90            # 门口往屋里留多深算"净空"
WALL_TOL = 0.25               # 挂墙的东西允许探进墙里多少
BIG = 0.18                    # 足迹多大算"大件"（m^2）
CAM_R = 0.34                  # 玩家自己占的那一圈

## 判"悬空"时脚下要有支撑的范围。抽屉柜的把手、桌上的杯子都靠这个豁免。
SUP_GAP = 0.10

## 整间借 5F 的房间。报告里只标不算 —— 在这儿改等于改 5F。
BORROWED = ("stw", "ste", "ele")


def _rect(o):
    a = o["aabb"]
    return a[0], a[1], a[3], a[4]


def _foot(o):
    x0, y0, x1, y1 = _rect(o)
    return max(0.0, x1 - x0) * max(0.0, y1 - y0)


def _door_clear(d, W, D):
    """门口那块净空的矩形（屋内一侧）。"""
    w, at = d["w"] / 2.0, d["at"]
    k = DOOR_KEEP_D
    if d["wall"] == "N":
        return (at - w, D / 2 - k, at + w, D / 2)
    if d["wall"] == "S":
        return (at - w, -D / 2, at + w, -D / 2 + k)
    if d["wall"] == "W":
        return (-W / 2, at - w, -W / 2 + k, at + w)
    return (W / 2 - k, at - w, W / 2, at + w)


def _ov(a, b):
    return not (a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1])


def check(room):
    W, D, H = room["size"]
    props = [o for o in room["objs"]
             if not o["shell"] and o["type"] == "MESH"]
    doors = [_door_clear(d, W, D) for d in room["doors"]]
    bad = []

    for o in props:
        a = o["aabb"]
        r = _rect(o)
        nm = o["name"]
        # ---- 撞相机：水平投影盖住原点，而且高度跨过人站着的那一段
        if (r[0] < CAM_R and r[2] > -CAM_R and r[1] < CAM_R and r[3] > -CAM_R
                and a[2] < 1.75 and a[5] > 0.05):
            bad.append(("撞相机", nm, "足迹盖住原点，z %.2f~%.2f" % (a[2], a[5])))
        # ---- 挡门
        for k, dc in enumerate(doors):
            if _ov(r, dc) and a[2] < 2.0 and a[5] > 0.10:
                bad.append(("挡门", nm, "压住 %s 墙那扇门的净空"
                            % room["doors"][k]["wall"]))
                break
        # ---- 穿墙
        out = max(-W / 2 - r[0], -D / 2 - r[1], r[2] - W / 2, r[3] - D / 2)
        if out > WALL_TOL:
            bad.append(("穿墙", nm, "探出墙面 %.2f m" % out))

    # ---- 悬空：脚下方圆内谁都托不住，**而且**也没长在别的东西身上
    #
    # 第一版只查"脚下有没有东西托着"，于是柜门拉手、抽屉面板、机柜指示灯、
    # 吊灯的灯罩、桌面下那圈围板 —— 全被报成悬空（一轮 90 多条，
    # 真的问题反而淹了）。这些东西是**长在**别的物体身上的：
    # 水平投影重叠、高度区间也重叠，只是脚下没有支撑面。
    # 所以判据加第二条：跟谁在三维上叠着，就算它挂在那儿。
    for o in props:
        a, r = o["aabb"], _rect(o)
        if a[2] <= 0.30 or a[5] > H - 0.55:
            continue
        if min(r[0] + W / 2, r[1] + D / 2,
               W / 2 - r[2], D / 2 - r[3]) < 0.30:
            continue                       # 贴墙的：挂上去的，不算悬空
        h = max(0.02, a[5] - a[2])
        ok = False
        for q in props:
            if q is o:
                continue
            b, s2 = q["aabb"], _rect(q)
            if not _ov(r, s2):
                continue
            if a[2] - SUP_GAP <= b[5] <= a[2] + 0.02:
                ok = True                  # 托在它上面
                break
            if min(a[5], b[5]) - max(a[2], b[2]) > h * 0.30:
                ok = True                  # 长在它身上（高度区间叠了三成以上）
                break
        if not ok:
            bad.append(("悬空", o["name"], "底面在 %.2f m，脚下没东西" % a[2]))

    big = [o for o in props if _foot(o) >= BIG]
    cover = sum(_foot(o) for o in big) / (W * D)
    return bad, dict(n=len(props), big=len(big), cover=cover,
                     lights=sum(1 for o in room["objs"]
                                if o["type"] == "LIGHT"
                                and o.get("energy", 0) > 0.01))


def draw(room, bad):
    W, D, H = room["size"]
    w = int(W * PPM) + PAD * 2
    h = int(D * PPM) + PAD * 2
    im = Image.new("RGB", (w, h), (16, 18, 22))
    dr = ImageDraw.Draw(im)

    def P(x, y):
        return (PAD + (x + W / 2) * PPM, PAD + (D / 2 - y) * PPM)

    dr.rectangle([P(-W / 2, D / 2), P(W / 2, -D / 2)],
                 outline=(120, 130, 145), width=3)
    for d in room["doors"]:                       # 门：亮绿一段
        c = _door_clear(d, W, D)
        dr.rectangle([P(c[0], c[3]), P(c[2], c[1])],
                     outline=(60, 200, 110), width=2)

    flag = {}
    for tag, nm, _ in bad:
        flag.setdefault(nm, tag)
    COL = {"撞相机": (255, 70, 70), "挡门": (255, 160, 40),
           "穿墙": (210, 80, 220), "悬空": (90, 190, 255)}

    for o in sorted((o for o in room["objs"]
                     if not o["shell"] and o["type"] == "MESH"),
                    key=lambda o: -_foot(o)):
        x0, y0, x1, y1 = _rect(o)
        a = o["aabb"]
        tag = flag.get(o["name"])
        if tag:
            col = COL[tag]
        else:                                     # 越高越亮，一眼分出桌面和地面
            t = min(1.0, a[5] / 2.2)
            col = (int(70 + 120 * t), int(90 + 110 * t), int(100 + 90 * t))
        dr.rectangle([P(x0, y1), P(x1, y0)], outline=col,
                     width=(3 if tag else 1))

    cx, cy = P(0, 0)                              # 相机（玩家站的地方）
    dr.ellipse([cx - CAM_R * PPM, cy - CAM_R * PPM,
                cx + CAM_R * PPM, cy + CAM_R * PPM],
               outline=(255, 235, 90), width=3)
    dr.line([cx - 9, cy, cx + 9, cy], fill=(255, 235, 90), width=2)
    dr.line([cx, cy - 9, cx, cy + 9], fill=(255, 235, 90), width=2)
    dr.text((6, 4), "%s  %.1f x %.1f m" % (room["id"], W, D),
            fill=(235, 240, 250))
    return im


def main(argv):
    with open(QA, encoding="utf-8") as f:
        qa = json.load(f)
    os.makedirs(OUTDIR, exist_ok=True)
    only = set(argv) or None
    tiles, rank = [], []
    for room in qa["rooms"]:
        if only and room["id"] not in only:
            continue
        bad, st = check(room)
        im = draw(room, bad)
        im.save(os.path.join(OUTDIR, room["id"] + ".png"))
        tiles.append((room["id"], im))
        rank.append((st["cover"], st["big"], room["id"], st))
        head = ("%-8s 物体 %3d  大件 %2d  占地 %4.1f%%  亮灯 %2d"
                % (room["id"], st["n"], st["big"], st["cover"] * 100,
                   st["lights"]))
        # 楼梯厅 / 电梯是**整间借 5F 的**（f6_props.f6_stair / f6_ele 直接调
        # f5_props）。它们那几条"撞相机 / 挡门"是 5F 本来就有的：
        # 楼梯的扶手确实从房间正中穿过（人就站在梯段边上扶着），
        # 消防栓确实在门边。**在这儿改等于改 5F**，所以只标不算。
        borrowed = room["id"] in BORROWED
        if bad and borrowed:
            print(head + "   ~ %d 处（借 5F 的，不算）" % len(bad))
            continue
        print(head + ("   ✅" if not bad else "   ❌ %d 处" % len(bad)))
        for tag, nm, why in bad:
            print("        [%s] %-22s %s" % (tag, nm, why))

    if tiles:
        cw = max(im.width for _, im in tiles)
        ch = max(im.height for _, im in tiles)
        cols = 5
        rows = (len(tiles) + cols - 1) // cols
        sheet = Image.new("RGB", (cw * cols, ch * rows), (8, 9, 11))
        for i, (_rid, im) in enumerate(tiles):
            sheet.paste(im, ((i % cols) * cw, (i // cols) * ch))
        sheet.save(os.path.join(OUTDIR, "_all.png"))
        print("\n平面图 -> %s" % OUTDIR)

    print("\n---- 空屋排名（占地率从低到高）----")
    for cov, big, rid, _st in sorted(rank):
        # 电梯轿厢和楼梯厅本来就该只有几件东西，别拿房间的尺子量它们
        note = ("" if rid in ("ele", "stw", "ste")
                else ("  <- 简陋" if (cov < 0.10 or big < 6) else ""))
        print("  %-8s 占地 %4.1f%%  大件 %2d%s" % (rid, cov * 100, big, note))


if __name__ == "__main__":
    main(sys.argv[1:])
