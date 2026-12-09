"""preview_models.py —— 把 art/lib/model/ 里每个模型渲一张小图，拼成联系表

为什么要这个：库里现在有 95 个 CC0 模型，光看 id 猜不出长什么样。
`vintage_microwave` 到底有多 vintage？`worn_metal_rack` 是货架还是挂衣架？
猜错了就会往「夜里的新式大学」里塞进一台 1970 年代的收音机。
渲一遍看一眼，比读三行 tag 靠谱。

顺带把每个模型的**原始尺寸**打出来 —— import_model(target_size=) 要用。

    D:/blender.exe -b --python art/script/preview_models.py
    D:/blender.exe -b --python art/script/preview_models.py -- security_camera_01
    python art/script/preview_models.py            # 纯 python：把小图拼成联系表

产出：
    art/render/_lib/<id>.png        每个模型一张 320x320
    art/render/_lib/_sheet_N.png    5x4 的联系表，直接 Read 就能看
    art/render/_lib/_dims.json      原始尺寸表
"""

import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "render", "_lib"))
SIZE = 320
COLS, ROWS = 5, 4


# ============================================================ Blender 侧
def shoot(model_id, samples=48):
    import bpy
    import _lib
    import _kit
    from mathutils import Vector

    _lib.reset()
    sc = _lib.setup((SIZE, SIZE), samples=samples, engine="EEVEE",
                    transparent=False, exposure=0.4)

    # 纯灰背景 + 三点光。**不用房间的 HDRI** —— 这是产品图不是场景图，
    # 要的是"看清形状"，不是"融进夜色"。
    # 新建 world 的背景节点**不一定叫 "Background"**（Blender 5.x 起
    # 名字随本地化/版本变），按类型找才稳
    w = bpy.data.worlds.new("preview")
    w.use_nodes = True
    bg = next((n for n in w.node_tree.nodes
               if n.bl_idname == "ShaderNodeBackground"), None)
    if bg is None:
        bg = w.node_tree.nodes.new("ShaderNodeBackground")
        out = next(n for n in w.node_tree.nodes
                   if n.bl_idname == "ShaderNodeOutputWorld")
        w.node_tree.links.new(bg.outputs[0], out.inputs["Surface"])
    bg.inputs[0].default_value = (0.09, 0.095, 0.10, 1)
    bg.inputs[1].default_value = 1.0
    sc.world = w

    g = _lib.group("prev")
    obj = _kit.import_model(model_id, loc=(0, 0, 0), collection=g,
                            verbose=False)
    if obj is None:
        return None

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        return None
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    xs = [p.x for p in pts]; ys = [p.y for p in pts]; zs = [p.z for p in pts]
    dim = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    R = max(dim) or 1.0
    ctr = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2,
           (min(zs) + max(zs)) / 2)

    # 地面：一块比模型大一圈的板，好让人看出它是站着还是躺着
    _lib.box("grnd", (R * 2.5, R * 2.5, 0.01), loc=(ctr[0], ctr[1], -0.01),
             material=_lib.mat("m_grnd", (0.20, 0.205, 0.21), rough=0.85),
             collection=g)

    d = R * 2.05
    _lib.camera(loc=(ctr[0] + d * 0.72, ctr[1] - d * 0.78, ctr[2] + d * 0.52),
                look_at=ctr, focal=52.0)
    _lib.area("key", (ctr[0] + R, ctr[1] - R * 1.4, ctr[2] + R * 1.8),
              rot=(52, 0, 36), size=(R * 2.4, R * 2.4), energy=R * R * 260,
              collection=g)
    _lib.area("fill", (ctr[0] - R * 1.6, ctr[1] - R * 0.8, ctr[2] + R * 0.6),
              rot=(76, 0, -58), size=(R * 2.4, R * 2.4), energy=R * R * 80,
              color=(0.72, 0.80, 1.0), collection=g)
    _lib.area("rim", (ctr[0] - R * 0.4, ctr[1] + R * 1.9, ctr[2] + R * 1.2),
              rot=(64, 0, 180), size=(R * 2.0, R * 2.0), energy=R * R * 120,
              color=(1.0, 0.86, 0.70), collection=g)

    _lib.render("_lib/" + model_id)
    return dim


def run(only=None):
    sys.path.insert(0, HERE)
    lib = os.path.normpath(os.path.join(HERE, "..", "lib", "model"))
    ids = only or sorted(d for d in os.listdir(lib)
                         if os.path.isdir(os.path.join(lib, d)))
    dims = {}
    for i, mid in enumerate(ids, 1):
        try:
            d = shoot(mid)
            if d:
                dims[mid] = [round(v, 3) for v in d]
                print("[prev] %3d/%d %-34s %.2f x %.2f x %.2f m"
                      % (i, len(ids), mid, d[0], d[1], d[2]))
            else:
                print("[prev] %3d/%d %-34s 导入失败" % (i, len(ids), mid))
        except Exception as e:                                # noqa: BLE001
            print("[prev] !! %s: %s" % (mid, e))
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, "_dims.json")
    old = {}
    if os.path.exists(p):
        old = json.load(open(p, encoding="utf-8"))
    old.update(dims)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(old, f, ensure_ascii=False, indent=1, sort_keys=True)
    print("[prev] 尺寸表 ->", p)


# ============================================================ 纯 python 侧
def sheet():
    """把小图拼成 5x4 的联系表，每格下面压一行 id。"""
    from PIL import Image, ImageDraw
    pngs = sorted(f for f in os.listdir(OUT)
                  if f.endswith(".png") and not f.startswith("_"))
    if not pngs:
        print("!! 还没渲，先用 Blender 跑一遍")
        return
    CELL, LAB = SIZE, 22
    n = 0
    for k in range(0, len(pngs), COLS * ROWS):
        chunk = pngs[k:k + COLS * ROWS]
        sh = Image.new("RGB", (COLS * CELL, ROWS * (CELL + LAB)), (16, 16, 18))
        dr = ImageDraw.Draw(sh)
        for j, f in enumerate(chunk):
            cx, cy = (j % COLS) * CELL, (j // COLS) * (CELL + LAB)
            sh.paste(Image.open(os.path.join(OUT, f)).convert("RGB"), (cx, cy))
            dr.text((cx + 4, cy + CELL + 5), f[:-4], fill=(210, 214, 220))
        p = os.path.join(OUT, "_sheet_%d.png" % (k // (COLS * ROWS) + 1))
        sh.save(p)
        n += 1
        print("  ->", p)
    print("[prev] %d 张联系表，共 %d 个模型" % (n, len(pngs)))


if __name__ == "__main__":
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    if "bpy" in sys.modules:
        run(args or None)
    else:
        sheet()
