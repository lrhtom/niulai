import re, io
from PIL import Image

s = io.open("main.tscn", encoding="utf-8").read()
ROOMS = {"cam01":(34,46,214,142),"cam03":(224,46,428,142),"cam02":(34,146,302,256),
         "cam04":(312,146,428,256),"cam05":(34,280,152,348),"cam11":(162,280,304,348),
         "cam10":(314,280,428,348),"cam06":(62,378,190,434),"cam08":(270,378,398,434),
         "cam07":(62,448,190,506),"cam09":(270,448,398,506)}

def parse():
    out = {}
    for b in re.split(r'\n(?=\[node )', s):
        mm = re.match(r'\[node name="(cam\d\d)" type="TextureButton" parent="player/cam/cam_map"', b)
        if not mm:
            continue
        g = dict(re.findall(r'^(offset_\w+|scale) = ([^\n]+)', b, re.M))
        ol, ot = float(g['offset_left']), float(g['offset_top'])
        orr, ob = float(g['offset_right']), float(g['offset_bottom'])
        sc = g.get('scale', '')
        n = re.findall(r'-?\d+\.\d+|-?\d+', sc.replace('Vector2', ''))
        sx, sy = (float(n[0]), float(n[1])) if len(n) >= 2 else (1.0, 1.0)
        out[mm.group(1)] = (ol + 230, ot + 280, (orr - ol) * sx, (ob - ot) * sy)
    return out

if __name__ == "__main__":
    for k in sorted(parse()):
        x, y, w, h = parse()[k]
        rx0, ry0, rx1, ry1 = ROOMS[k]
        fits = x >= rx0 and y >= ry0 and x + w <= rx1 and y + h <= ry1
        print("%-6s btn=(%3d,%3d) %3dx%-3d room=%3dx%-3d 占比 %2.0f%%x%2.0f%% %s" % (
            k, x, y, w, h, rx1 - rx0, ry1 - ry0,
            100 * w / (rx1 - rx0), 100 * h / (ry1 - ry0), "OK" if fits else "!!越界"))
