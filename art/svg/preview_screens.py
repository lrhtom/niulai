"""
preview_screens.py —— 把 main.tscn 里两块屏幕的 UI 合成到办公室底图上

不用开 Godot 就能看到运行时长什么样，也能当"UI 有没有摆出屏幕外"的自检。
读的是 main.tscn 的真实坐标，不是手抄的。

    python art/svg/preview_screens.py            # 默认全关
    python art/svg/preview_screens.py on         # 两道门都关上的样子
    python art/svg/preview_screens.py help       # 左屏切到帮助页

输出 art/render/_preview/screens.png
"""

import io
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw

PROJ = r"D:/godot/project/exp"
STYLES = {}
OUT = os.path.join(PROJ, "art", "render", "_preview", "screens.png")


def _col(v, default=(1.0, 1.0, 1.0, 1.0)):
    """self_modulate = Color(r, g, b, a) -> 四元组；没写就是白。"""
    if not v:
        return default
    m = re.search(r"Color\(([^)]+)\)", v)
    if not m:
        return default
    n = [float(x) for x in m.group(1).split(",")]
    return tuple(n[:4]) if len(n) >= 4 else default


def _tint(img, col):
    """按 self_modulate 压色。Godot 里 self_modulate 只作用在节点自己身上，
    不往子节点传（那是 modulate 干的事），所以这里也只乘这一张。"""
    if col == (1.0, 1.0, 1.0, 1.0):
        return img
    a = np.array(img).astype(float)
    for i in range(4):
        a[..., i] *= col[i]
    return Image.fromarray(a.clip(0, 255).astype("uint8"), "RGBA")


def _sub(v):
    if not v:
        return None
    m = re.search(r'SubResource\("([^"]+)"\)', v)
    return STYLES.get(m.group(1)) if m else None


def _res(res, v):
    if not v:
        return None
    m = re.search(r'ExtResource\("([^"]+)"\)', v)
    return res.get(m.group(1)) if m else None


def parse_styleboxes(s):
    """[sub_resource type="StyleBoxFlat"] -> {id: (rgba, 圆角)}"""
    out = {}
    for m in re.finditer(r'\[sub_resource type="StyleBoxFlat" id="([^"]+)"\]\n'
                         r'((?:(?!\[)[\s\S])*)', s):
        sid, body = m.groups()
        c = re.search(r'bg_color = Color\(([^)]+)\)', body)
        rgba = ((255, 0, 255, 255) if not c else
                tuple(int(round(float(v) * 255)) for v in c.group(1).split(",")))
        r = re.search(r'corner_radius_top_left = (\d+)', body)
        out[sid] = (rgba, int(r.group(1)) if r else 0)
    return out


def parse_scene():
    s = io.open(os.path.join(PROJ, "main.tscn"), encoding="utf-8").read()
    globals()["STYLES"] = parse_styleboxes(s)
    res = {}
    for m in re.finditer(r'\[ext_resource type="Texture2D"[^\]]*?'
                         r'path="res://([^"]+)"[^\]]*?id="([^"]+)"\]', s):
        res[m.group(2)] = m.group(1)

    nodes = {}
    for m in re.finditer(r'\[node name="([^"]+)" type="([^"]+)" '
                         r'parent="([^"]*)"[^\]]*\]\n((?:(?!\[node )[\s\S])*)',
                         s):
        name, typ, parent, body = m.groups()
        full = name if parent in (".", "") else parent + "/" + name

        def val(k, default=None):
            mm = re.search(r'^%s = (.+)$' % k, body, re.M)
            return mm.group(1).strip() if mm else default

        def vec(k, default=(0.0, 0.0)):
            v = val(k)
            if not v:
                return default
            nums = re.findall(r'-?\d+\.?\d*(?:e-?\d+)?', v.replace("Vector2", ""))
            return (float(nums[0]), float(nums[1])) if len(nums) >= 2 else default

        tex = val("texture")
        texid = re.search(r'ExtResource\("([^"]+)"\)', tex).group(1) if tex else None
        nodes[full] = dict(
            name=name, type=typ, parent=parent, tex=res.get(texid),
            pos=vec("position"), scale=vec("scale", (1.0, 1.0)),
            hframes=int(float(val("hframes", "1"))),
            frame=int(float(val("frame", "0"))),
            offs=tuple(float(val("offset_" + k, "0"))
                       for k in ("left", "top", "right", "bottom")),
            tex_normal=_res(res, val("texture_normal")),
            tex_prog=_res(res, val("texture_progress")),
            tex_under=_res(res, val("texture_under")),
            value=float(val("value", "100")),
            max_value=float(val("max_value", "100")),
            sb_bg=_sub(val("theme_override_styles/background")),
            sb_fill=_sub(val("theme_override_styles/fill")),
            selfmod=_col(val("self_modulate")),
            visible=val("visible", "true") != "false",
        )
    return nodes


def load(rel):
    p = os.path.join(PROJ, "2d", rel[3:] if rel.startswith("2d/") else rel)
    p = os.path.join(PROJ, rel)
    return Image.open(p).convert("RGBA") if os.path.exists(p) else None


def _blit(base, t, cx, cy, w, h):
    base.alpha_composite(t.resize((max(1, int(w)), max(1, int(h))),
                                  Image.LANCZOS),
                         (int(cx - w / 2), int(cy - h / 2)))


def _children(base, nodes, parent_path, ox, oy, sx, sy, states):
    """递归画子节点。ox/oy 是父节点原点的画布坐标，sx/sy 是累计缩放。"""
    for path, n in nodes.items():
        if n["parent"] != parent_path or not n["visible"]:
            continue
        csx, csy = n["scale"]
        cx = ox + n["pos"][0] * sx
        cy = oy + n["pos"][1] * sy

        if n["type"] == "Sprite2D":
            t = load(n["tex"]) if n["tex"] else None
            if t is not None:
                if n["hframes"] > 1:
                    fw = t.width // n["hframes"]
                    t = t.crop((n["frame"] * fw, 0, (n["frame"] + 1) * fw,
                                t.height))
                _blit(base, _tint(t, n["selfmod"]), cx, cy,
                      t.width * csx * sx, t.height * csy * sy)

        elif n["type"] == "TextureButton":
            rel = states.get(n["name"], n["tex_normal"]) if states else n["tex_normal"]
            t = load(rel) if rel else None
            if t is not None:
                l, tp, r, b = n["offs"]
                _blit(base, t, ox + (l + r) / 2 * sx, oy + (tp + b) / 2 * sy,
                      (r - l) * sx, (b - tp) * sy)

        elif n["type"] == "ProgressBar":
            l, tp, r, b = n["offs"]
            x0, y0 = ox + l * sx, oy + tp * sy
            w, h = (r - l) * sx, (b - tp) * sy
            d = ImageDraw.Draw(base)
            for sb, frac in ((n["sb_bg"], 1.0),
                             (n["sb_fill"],
                              n["value"] / max(1e-6, n["max_value"]))):
                if sb is None or frac <= 0.0:
                    continue
                (rgba, rad) = sb
                ww = max(2 * rad, w * frac)
                d.rounded_rectangle([x0, y0, x0 + ww - 1, y0 + h - 1],
                                    rad * min(sx, sy), fill=tuple(rgba))

        elif n["type"] == "TextureProgressBar":
            l, tp, r, b = n["offs"]
            w, h = (r - l) * sx, (b - tp) * sy
            x0, y0 = ox + l * sx, oy + tp * sy
            for rel, frac in ((n["tex_under"], 1.0),
                              (n["tex_prog"],
                               n["value"] / max(1e-6, n["max_value"]))):
                t = load(rel) if rel else None
                if t is None:
                    continue
                full = t.resize((max(1, int(w)), max(1, int(h))), Image.LANCZOS)
                if frac < 1.0:
                    full = full.crop((0, 0, max(1, int(w * frac)), full.height))
                base.alpha_composite(full, (int(x0), int(y0)))

        # 递归：这个节点自己也可能有子节点（比如 power/bar、power/d100）
        _children(base, nodes, path, cx, cy, sx * csx, sy * csy, states)


def draw_panel(base, nodes, panel_path, on=False, states=None):
    """把一块面板（Sprite2D）连同它整棵子树合成到 base（办公室底图）上。"""
    pn = nodes[panel_path]
    sx, sy = pn["scale"]
    ox, oy = 1024 + pn["pos"][0], 360 + pn["pos"][1]   # background_front 原点在图中心
    tex = load(pn["tex"]) if pn["tex"] else None
    if tex:
        _blit(base, _tint(tex, pn["selfmod"]), ox, oy,
              tex.width * sx, tex.height * sy)
    _children(base, nodes, panel_path, ox, oy, sx, sy, states)


def main(on=False, page="data"):
    nodes = parse_scene()
    # 左屏两页互斥，场景里存的是开局状态（DATA），预览时可以强切
    L = "background_front/left_screen_display/"
    if L + "help_display" in nodes:
        nodes[L + "help_display"]["visible"] = page == "help"
        nodes[L + "data_display"]["visible"] = page != "help"
    base = load("2d/office/room.png")
    states = None
    if on:
        states = {
            "left_door_button": "2d/ui/button/ctl_l_door_on.png",
            "right_door_button": "2d/ui/button/ctl_r_door_on.png",
        }
        for side in ("left", "right"):
            lay = load("2d/office/door/%s_closed.png" % side)
            if lay:
                base.alpha_composite(lay)

    draw_panel(base, nodes, "background_front/left_screen_display")
    draw_panel(base, nodes, "background_front/control_display", on, states)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    # 只截屏幕那一带，看得清
    crop = base.crop((560, 300, 1440, 580))
    out = Image.new("RGBA", (crop.width, crop.height * 2 + 8), (14, 14, 16, 255))
    out.alpha_composite(crop, (0, 0))
    out.alpha_composite(base.resize((crop.width, int(720 * crop.width / 2048)),
                                    Image.LANCZOS), (0, crop.height + 8))
    out.convert("RGB").save(OUT)
    print("[preview_screens] ->", OUT, "  门:", "关" if on else "开",
          "  左屏:", page)


if __name__ == "__main__":
    a = sys.argv[1:]
    main("on" in a, "help" if "help" in a else "data")
