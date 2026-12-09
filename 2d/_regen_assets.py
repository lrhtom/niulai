# -*- coding: utf-8 -*-
"""Generate basic 2D game assets (SVG source + transparent PNG) for a Godot project."""
import math, os, sys, io

OUT = r"D:/godot/project/exp/texture"

# ---------- palette (Sweetie-16 flavoured) ----------
DK   = "#1a1c2c"  # outline
NAVY = "#333c57"
SLATE= "#566c86"
STEEL= "#94b0c2"
WHITE= "#f4f4f4"
BLUE = "#41a6f6"
DBLUE= "#3b5dc9"
DEEP = "#29366f"
GRN  = "#38b764"
LGRN = "#a7f070"
TEAL = "#257179"
GOLD = "#ffcd75"
ORNG = "#ef7d57"
RED  = "#b13e53"
BRWN = "#ab5236"
DBRN = "#733e39"
PURP = "#5d275d"
LPURP= "#a663cc"


def poly(cx, cy, r, n, start=-90.0):
    """n-gon point list."""
    return [(cx + r * math.cos(math.radians(start + i * 360.0 / n)),
             cy + r * math.sin(math.radians(start + i * 360.0 / n))) for i in range(n)]


def star_pts(cx, cy, ro, ri, n=5, start=-90.0):
    pts = []
    for i in range(n * 2):
        r = ro if i % 2 == 0 else ri
        a = math.radians(start + i * 180.0 / n)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def pts_str(pts):
    return " ".join("%.2f,%.2f" % p for p in pts)


def gear_path(cx, cy, ro, ri, teeth=8, tw=0.42):
    """Closed path string for a gear outline."""
    d = []
    step = 2 * math.pi / teeth
    for i in range(teeth):
        a0 = i * step
        a1 = a0 + step * tw
        a2 = a0 + step * 0.5
        a3 = a0 + step
        for (r, a) in ((ro, a0), (ro, a1), (ri, a1), (ri, a2 + step * (0.5 - tw)),):
            x, y = cx + r * math.cos(a), cy + r * math.sin(a)
            d.append(("M" if not d else "L") + "%.2f %.2f" % (x, y))
        _ = a2, a3
    return " ".join(d) + " Z"


def svg(w, h, body):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
            'viewBox="0 0 %d %d">\n%s\n</svg>\n' % (w, h, w, h, body))


A = {}   # "folder/name" -> (w, h, svg_string)
PILL = {}  # "folder/name" -> callable(size) -> RGBA image, for gradient FX


def add(key, w, h, body):
    A[key] = (w, h, svg(w, h, body))


# ============================ CHARACTER ============================
add("character/player_idle", 64, 96, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <rect x="10" y="44" width="9" height="26" rx="4.5" fill="%s"/>
    <rect x="45" y="44" width="9" height="26" rx="4.5" fill="%s"/>
    <rect x="21" y="66" width="10" height="25" rx="5" fill="%s"/>
    <rect x="33" y="66" width="10" height="25" rx="5" fill="%s"/>
    <rect x="19" y="40" width="26" height="30" rx="9" fill="%s"/>
    <circle cx="32" cy="26" r="15" fill="%s"/>
    <path d="M17 22a15 15 0 0 1 30 0z" fill="%s"/>
  </g>
  <circle cx="26" cy="27" r="2.5" fill="%s"/>
  <circle cx="38" cy="27" r="2.5" fill="%s"/>''' % (DK, GOLD, GOLD, DBLUE, DBLUE, BLUE, GOLD, DBRN, DK, DK))

add("character/player_run", 64, 96, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <rect x="8" y="46" width="9" height="24" rx="4.5" fill="%s" transform="rotate(-25 12 50)"/>
    <rect x="47" y="42" width="9" height="24" rx="4.5" fill="%s" transform="rotate(30 51 46)"/>
    <rect x="16" y="66" width="10" height="24" rx="5" fill="%s" transform="rotate(-22 21 70)"/>
    <rect x="38" y="66" width="10" height="24" rx="5" fill="%s" transform="rotate(20 43 70)"/>
    <rect x="20" y="40" width="26" height="30" rx="9" fill="%s" transform="rotate(6 33 55)"/>
    <circle cx="34" cy="25" r="15" fill="%s"/>
    <path d="M19 21a15 15 0 0 1 30 0z" fill="%s"/>
  </g>
  <circle cx="30" cy="26" r="2.5" fill="%s"/>
  <circle cx="42" cy="26" r="2.5" fill="%s"/>''' % (DK, GOLD, GOLD, DBLUE, DBLUE, BLUE, GOLD, DBRN, DK, DK))

add("character/player_run_b", 64, 96, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <rect x="8" y="44" width="9" height="24" rx="4.5" fill="%s" transform="rotate(28 12 48)"/>
    <rect x="47" y="44" width="9" height="24" rx="4.5" fill="%s" transform="rotate(-24 51 48)"/>
    <rect x="17" y="64" width="10" height="24" rx="5" fill="%s" transform="rotate(22 22 68)"/>
    <rect x="37" y="64" width="10" height="24" rx="5" fill="%s" transform="rotate(-20 42 68)"/>
    <rect x="20" y="38" width="26" height="30" rx="9" fill="%s" transform="rotate(6 33 53)"/>
    <circle cx="34" cy="23" r="15" fill="%s"/>
    <path d="M19 19a15 15 0 0 1 30 0z" fill="%s"/>
  </g>
  <circle cx="30" cy="24" r="2.5" fill="%s"/>
  <circle cx="42" cy="24" r="2.5" fill="%s"/>''' % (DK, GOLD, GOLD, DBLUE, DBLUE, BLUE, GOLD, DBRN, DK, DK))

add("character/player_jump", 64, 96, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <rect x="6" y="24" width="9" height="26" rx="4.5" fill="%s" transform="rotate(-35 10 37)"/>
    <rect x="49" y="24" width="9" height="26" rx="4.5" fill="%s" transform="rotate(35 53 37)"/>
    <rect x="20" y="64" width="10" height="20" rx="5" fill="%s" transform="rotate(-35 25 74)"/>
    <rect x="34" y="64" width="10" height="20" rx="5" fill="%s" transform="rotate(35 39 74)"/>
    <rect x="19" y="38" width="26" height="30" rx="9" fill="%s"/>
    <circle cx="32" cy="24" r="15" fill="%s"/>
    <path d="M17 20a15 15 0 0 1 30 0z" fill="%s"/>
  </g>
  <circle cx="26" cy="24" r="2.5" fill="%s"/>
  <circle cx="38" cy="24" r="2.5" fill="%s"/>''' % (DK, GOLD, GOLD, DBLUE, DBLUE, BLUE, GOLD, DBRN, DK, DK))

add("character/enemy_slime", 64, 48, '''  <path d="M6 45c0-21 8-35 26-35s26 14 26 35z" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>
  <path d="M18 22c2-6 6-9 10-9" fill="none" stroke="%s" stroke-width="4" stroke-linecap="round"/>
  <circle cx="24" cy="30" r="4" fill="%s"/>
  <circle cx="40" cy="30" r="4" fill="%s"/>
  <path d="M28 38q4 4 8 0" fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round"/>''' % (GRN, DK, LGRN, DK, DK, DK))

add("character/enemy_bat", 64, 40, '''  <g fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round">
    <path d="M24 18 5 8l4 12-6 6 21 6z"/>
    <path d="M40 18 59 8l-4 12 6 6-21 6z"/>
    <circle cx="32" cy="20" r="12"/>
    <path d="M22 12 24 3l7 6zM42 12 40 3l-7 6z"/>
  </g>
  <circle cx="27" cy="19" r="2.5" fill="%s"/>
  <circle cx="37" cy="19" r="2.5" fill="%s"/>''' % (PURP, DK, ORNG, ORNG))

add("character/npc_merchant", 64, 96, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <path d="M14 91 20 46h24l6 45z" fill="%s"/>
    <rect x="12" y="48" width="9" height="24" rx="4.5" fill="%s"/>
    <rect x="43" y="48" width="9" height="24" rx="4.5" fill="%s"/>
    <circle cx="32" cy="30" r="14" fill="%s"/>
    <path d="M12 22h40l-6-9H18z" fill="%s"/>
    <path d="M24 38q8 10 16 0z" fill="%s"/>
  </g>
  <circle cx="26" cy="30" r="2.5" fill="%s"/>
  <circle cx="38" cy="30" r="2.5" fill="%s"/>''' % (DK, LPURP, GOLD, GOLD, GOLD, DBRN, WHITE, DK, DK))

# ============================ TILES ============================
add("tiles/tile_grass", 64, 64, '''  <rect width="64" height="64" fill="%s"/>
  <rect width="64" height="18" fill="%s"/>
  <rect y="18" width="64" height="4" fill="%s" opacity="0.4"/>
  <g stroke="%s" stroke-width="3" stroke-linecap="round">
    <path d="M6 18v-6M18 18v-9M30 18v-5M44 18v-8M56 18v-6"/>
  </g>
  <g fill="%s">
    <circle cx="14" cy="38" r="3"/><circle cx="44" cy="30" r="2.5"/>
    <circle cx="34" cy="52" r="3.5"/><circle cx="55" cy="46" r="2"/>
  </g>''' % (BRWN, GRN, TEAL, LGRN, DBRN))

add("tiles/tile_dirt", 64, 64, '''  <rect width="64" height="64" fill="%s"/>
  <g fill="%s">
    <circle cx="12" cy="14" r="3"/><circle cx="40" cy="10" r="2.5"/>
    <circle cx="52" cy="28" r="3.5"/><circle cx="20" cy="36" r="2.5"/>
    <circle cx="34" cy="48" r="3"/><circle cx="8" cy="54" r="2.5"/>
    <circle cx="56" cy="56" r="3"/>
  </g>''' % (BRWN, DBRN))

add("tiles/tile_stone", 64, 64, '''  <rect width="64" height="64" fill="%s"/>
  <g fill="none" stroke="%s" stroke-width="2.5">
    <path d="M0 22h64M0 44h64M22 0v22M44 22v22M14 44v20M40 44v20"/>
  </g>
  <g fill="%s" opacity="0.45">
    <rect x="3" y="3" width="16" height="6"/><rect x="26" y="26" width="14" height="5"/>
    <rect x="18" y="48" width="16" height="5"/>
  </g>''' % (SLATE, NAVY, STEEL))

add("tiles/tile_brick", 64, 64, '''  <rect width="64" height="64" fill="%s"/>
  <g fill="none" stroke="%s" stroke-width="3">
    <path d="M0 16h64M0 32h64M0 48h64M32 0v16M16 16v16M48 16v16M32 32v16M16 48v16M48 48v16"/>
  </g>''' % (RED, PURP))

add("tiles/platform_wood", 128, 32, '''  <rect x="1.5" y="1.5" width="125" height="29" rx="4" fill="%s" stroke="%s" stroke-width="3"/>
  <g stroke="%s" stroke-width="2">
    <path d="M3 11h122M3 21h122M32 3v26M64 3v26M96 3v26"/>
  </g>
  <rect x="4" y="4" width="120" height="5" rx="2.5" fill="%s" opacity="0.28"/>''' % (BRWN, DK, DBRN, GOLD))

add("tiles/ladder", 64, 64, '''  <g stroke="%s" stroke-width="8" stroke-linecap="round">
    <path d="M14 2v60M50 2v60"/>
  </g>
  <g stroke="%s" stroke-width="7" stroke-linecap="round">
    <path d="M14 12h36M14 32h36M14 52h36"/>
  </g>''' % (DBRN, BRWN))

add("tiles/spike", 64, 32, '''  <g fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round">
    <path d="M2 30 9 4l7 26z"/><path d="M18 30 25 4l7 26z"/>
    <path d="M34 30 41 4l7 26z"/><path d="M50 30 57 4l6 26z"/>
  </g>''' % (STEEL, DK))

add("tiles/water", 64, 64, '''  <rect width="64" height="64" fill="%s"/>
  <rect width="64" height="34" fill="%s"/>
  <path d="M0 8q8-6 16 0t16 0 16 0 16 0" fill="none" stroke="%s" stroke-width="3"/>
  <path d="M0 26q8-6 16 0t16 0 16 0 16 0" fill="none" stroke="%s" stroke-width="2.5" opacity="0.7"/>
  <path d="M0 46q8-6 16 0t16 0 16 0 16 0" fill="none" stroke="%s" stroke-width="2" opacity="0.4"/>''' % (DEEP, DBLUE, BLUE, BLUE, BLUE))

# ============================ ITEMS ============================
add("items/coin", 48, 48, '''  <circle cx="24" cy="24" r="21" fill="%s" stroke="%s" stroke-width="3"/>
  <circle cx="24" cy="24" r="14" fill="none" stroke="%s" stroke-width="3"/>
  <path d="M24 13 29 24 24 35 19 24z" fill="%s"/>
  <path d="M13 17a13 13 0 0 1 8-7" fill="none" stroke="%s" stroke-width="3" stroke-linecap="round" opacity="0.8"/>''' % (GOLD, DK, ORNG, ORNG, WHITE))

add("items/gem", 48, 48, '''  <path d="M24 3 45 19 24 45 3 19z" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>
  <g fill="none" stroke="%s" stroke-width="2.5" stroke-linejoin="round">
    <path d="M3 19h42M24 3 14 19l10 26M24 3l10 16-10 26"/>
  </g>
  <path d="M12 15 20 8" stroke="%s" stroke-width="3" stroke-linecap="round"/>''' % (BLUE, DK, WHITE, WHITE))

add("items/key", 48, 48, '''  <g fill="none" stroke="%s" stroke-width="11" stroke-linecap="round" stroke-linejoin="round">
    <circle cx="15" cy="15" r="9"/><path d="M21 21 40 40M32 38l6-6M27 33l6-6"/>
  </g>
  <g fill="none" stroke="%s" stroke-width="6" stroke-linecap="round" stroke-linejoin="round">
    <circle cx="15" cy="15" r="9"/><path d="M21 21 40 40M32 38l6-6M27 33l6-6"/>
  </g>''' % (DK, GOLD))

HEART = "M16 28.5 5 17.5C-0.5 12 3.5 4 9.5 4c3 0 5.3 1.8 6.5 4 1.2-2.2 3.5-4 6.5-4 6 0 10 8 4.5 13.5z"
add("items/heart_full", 32, 32, '''  <path d="%s" fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round"/>
  <path d="M9 9.5a4 4 0 0 1 3.5-2.5" fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round" opacity="0.85"/>''' % (HEART, RED, DK, WHITE))
add("items/heart_empty", 32, 32, '''  <path d="%s" fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round"/>''' % (HEART, NAVY, DK))

add("items/star", 48, 48, '''  <polygon points="%s" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>''' % (
    pts_str(star_pts(24, 25, 21, 9)), GOLD, DK))

add("items/potion_red", 48, 48, '''  <rect x="18" y="2" width="12" height="7" rx="2" fill="%s" stroke="%s" stroke-width="2.5"/>
  <path d="M20 9h8v8l6 6a13 13 0 1 1 -20 0l6-6z" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>
  <circle cx="24" cy="31" r="11" fill="%s"/>
  <path d="M15 27q9 4 18 0" fill="none" stroke="%s" stroke-width="2.5" opacity="0.7"/>
  <path d="M17 34a8 8 0 0 1 3-6" fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round" opacity="0.6"/>''' % (DBRN, DK, WHITE, DK, RED, ORNG, WHITE))

add("items/potion_blue", 48, 48, '''  <rect x="18" y="2" width="12" height="7" rx="2" fill="%s" stroke="%s" stroke-width="2.5"/>
  <path d="M20 9h8v8l6 6a13 13 0 1 1 -20 0l6-6z" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>
  <circle cx="24" cy="31" r="11" fill="%s"/>
  <path d="M15 27q9 4 18 0" fill="none" stroke="%s" stroke-width="2.5" opacity="0.7"/>
  <path d="M17 34a8 8 0 0 1 3-6" fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round" opacity="0.6"/>''' % (DBRN, DK, WHITE, DK, DBLUE, BLUE, WHITE))

add("items/chest_closed", 64, 48, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <path d="M4 22a28 12 0 0 1 56 0z" fill="%s"/>
    <rect x="4" y="22" width="56" height="23" rx="3" fill="%s"/>
  </g>
  <g fill="%s" stroke="%s" stroke-width="2">
    <rect x="27" y="10" width="10" height="35" rx="2"/>
    <rect x="26" y="26" width="12" height="10" rx="2"/>
  </g>
  <circle cx="32" cy="31" r="2" fill="%s"/>''' % (DK, DBRN, BRWN, GOLD, DK, DK))

add("items/chest_open", 64, 48, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <rect x="7" y="3" width="50" height="15" rx="6" fill="%s" transform="rotate(-10 32 11)"/>
    <rect x="4" y="20" width="56" height="25" rx="3" fill="%s"/>
    <rect x="7" y="22" width="50" height="9" rx="4" fill="%s"/>
  </g>
  <g fill="%s" stroke="%s" stroke-width="1.5">
    <circle cx="19" cy="27" r="4"/><circle cx="32" cy="25" r="5"/><circle cx="45" cy="27" r="4"/>
  </g>''' % (DK, DBRN, BRWN, NAVY, GOLD, DBRN))

add("items/bomb", 48, 48, '''  <path d="M30 14q4-10 12-9" fill="none" stroke="%s" stroke-width="4" stroke-linecap="round"/>
  <circle cx="22" cy="30" r="16" fill="%s" stroke="%s" stroke-width="3"/>
  <rect x="26" y="10" width="9" height="8" rx="2" fill="%s" stroke="%s" stroke-width="2.5" transform="rotate(25 30 14)"/>
  <path d="M12 26a11 11 0 0 1 7-7" fill="none" stroke="%s" stroke-width="3.5" stroke-linecap="round" opacity="0.55"/>
  <circle cx="43" cy="5" r="4" fill="%s"/>
  <circle cx="43" cy="5" r="2" fill="%s"/>''' % (DBRN, DK, NAVY, SLATE, DK, WHITE, ORNG, GOLD))

add("items/sword", 48, 48, '''  <g stroke="%s" stroke-width="3" stroke-linejoin="round">
    <path d="M24 2 31 14v16l-7 6-7-6V14z" fill="%s"/>
    <rect x="9" y="30" width="30" height="6" rx="3" fill="%s"/>
    <rect x="20" y="36" width="8" height="8" fill="%s"/>
    <circle cx="24" cy="45" r="3.5" fill="%s"/>
  </g>
  <path d="M24 8v20" stroke="%s" stroke-width="2" opacity="0.8"/>''' % (DK, STEEL, GOLD, DBRN, GOLD, WHITE))

add("items/shield", 48, 48, '''  <path d="M24 3 43 9v13c0 12-10 20-19 23-9-3-19-11-19-23V9z" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>
  <path d="M24 9v27" stroke="%s" stroke-width="4"/>
  <path d="M10 18h28" stroke="%s" stroke-width="4"/>
  <path d="M11 12 18 9" stroke="%s" stroke-width="3" stroke-linecap="round" opacity="0.8"/>''' % (BLUE, DK, WHITE, WHITE, WHITE))

# ============================ FX ============================
add("fx/particle_dot", 32, 32, '''  <defs>
    <radialGradient id="g" cx="50%%" cy="50%%" r="50%%">
      <stop offset="0%%" stop-color="#ffffff" stop-opacity="1"/>
      <stop offset="55%%" stop-color="#ffffff" stop-opacity="0.55"/>
      <stop offset="100%%" stop-color="#ffffff" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <circle cx="16" cy="16" r="16" fill="url(#g)"/>''')

add("fx/particle_glow", 64, 64, '''  <defs>
    <radialGradient id="g" cx="50%%" cy="50%%" r="50%%">
      <stop offset="0%%" stop-color="#ffffff" stop-opacity="1"/>
      <stop offset="25%%" stop-color="%s" stop-opacity="0.75"/>
      <stop offset="100%%" stop-color="%s" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <circle cx="32" cy="32" r="32" fill="url(#g)"/>''' % (GOLD, ORNG))

add("fx/spark", 32, 32, '''  <polygon points="%s" fill="%s"/>
  <polygon points="%s" fill="#ffffff"/>''' % (
    pts_str(star_pts(16, 16, 16, 3.2, n=4)), GOLD,
    pts_str(star_pts(16, 16, 8, 1.8, n=4))))

add("fx/smoke_puff", 64, 64, '''  <g fill="%s" opacity="0.85">
    <circle cx="22" cy="38" r="15"/><circle cx="40" cy="40" r="13"/>
    <circle cx="31" cy="26" r="14"/><circle cx="46" cy="28" r="10"/><circle cx="16" cy="27" r="9"/>
  </g>
  <g fill="#ffffff" opacity="0.45">
    <circle cx="27" cy="26" r="8"/><circle cx="40" cy="34" r="6"/>
  </g>''' % (STEEL))

add("fx/explosion_ring", 64, 64, '''  <circle cx="32" cy="32" r="26" fill="none" stroke="%s" stroke-width="7" opacity="0.9"/>
  <circle cx="32" cy="32" r="19" fill="none" stroke="%s" stroke-width="5" opacity="0.75"/>
  <circle cx="32" cy="32" r="12" fill="%s" opacity="0.55"/>''' % (ORNG, GOLD, GOLD))

add("fx/hit_flash", 64, 64, '''  <polygon points="%s" fill="%s"/>
  <polygon points="%s" fill="%s"/>
  <polygon points="%s" fill="#ffffff"/>''' % (
    pts_str(star_pts(32, 32, 31, 9, n=6)), ORNG,
    pts_str(star_pts(32, 32, 22, 6, n=6)), GOLD,
    pts_str(star_pts(32, 32, 11, 3.5, n=6))))

# ============================ UI ============================
def button(fill, top, off):
    return ('  <rect x="2" y="%d" width="92" height="26" rx="7" fill="%s" stroke="%s" stroke-width="3"/>\n'
            '  <rect x="7" y="%d" width="82" height="6" rx="3" fill="%s" opacity="0.30"/>' % (off, fill, DK, off + 4, top))

add("ui/button_normal", 96, 32, '''  <rect x="2" y="6" width="92" height="24" rx="7" fill="%s"/>
%s''' % (DEEP, button(DBLUE, WHITE, 2)))
add("ui/button_hover", 96, 32, '''  <rect x="2" y="6" width="92" height="24" rx="7" fill="%s"/>
%s''' % (DEEP, button(BLUE, WHITE, 2)))
add("ui/button_pressed", 96, 32, '''  <rect x="2" y="4" width="92" height="24" rx="7" fill="%s"/>
%s''' % (DEEP, button(DEEP, WHITE, 4)))

add("ui/panel", 128, 96, '''  <rect x="2" y="2" width="124" height="92" rx="12" fill="%s" stroke="%s" stroke-width="4"/>
  <rect x="8" y="8" width="112" height="80" rx="8" fill="none" stroke="%s" stroke-width="2"/>''' % (NAVY, SLATE, SLATE))

add("ui/bar_bg", 128, 16, '''  <rect x="1.5" y="1.5" width="125" height="13" rx="6.5" fill="%s" stroke="%s" stroke-width="3"/>''' % (NAVY, DK))
add("ui/bar_fill", 128, 16, '''  <rect x="1.5" y="1.5" width="125" height="13" rx="6.5" fill="%s" stroke="%s" stroke-width="3"/>
  <rect x="6" y="4" width="116" height="4" rx="2" fill="#ffffff" opacity="0.30"/>''' % (GRN, DK))

add("ui/checkbox_off", 32, 32, '''  <rect x="3" y="3" width="26" height="26" rx="6" fill="%s" stroke="%s" stroke-width="3"/>''' % (NAVY, SLATE))
add("ui/checkbox_on", 32, 32, '''  <rect x="3" y="3" width="26" height="26" rx="6" fill="%s" stroke="%s" stroke-width="3"/>
  <path d="M9 16 14 22 24 10" fill="none" stroke="%s" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>''' % (NAVY, GRN, LGRN))

add("ui/icon_play", 32, 32, '''  <path d="M9 5 26 16 9 27z" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>''' % (WHITE, DK))
add("ui/icon_pause", 32, 32, '''  <g fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round">
    <rect x="7" y="6" width="7" height="20" rx="2"/><rect x="18" y="6" width="7" height="20" rx="2"/>
  </g>''' % (WHITE, DK))
add("ui/icon_settings", 32, 32, '''  <path d="%s" fill="%s" stroke="%s" stroke-width="2" stroke-linejoin="round"/>
  <circle cx="16" cy="16" r="5" fill="%s" stroke="%s" stroke-width="2.5"/>''' % (
    gear_path(16, 16, 14, 9.5, 8), WHITE, DK, NAVY, DK))
add("ui/icon_sound_on", 32, 32, '''  <path d="M4 12h5l7-6v20l-7-6H4z" fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round"/>
  <g fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round">
    <path d="M20 12a6 6 0 0 1 0 8M24 8a12 12 0 0 1 0 16"/>
  </g>''' % (WHITE, DK, WHITE))
add("ui/icon_sound_off", 32, 32, '''  <path d="M4 12h5l7-6v20l-7-6H4z" fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round"/>
  <g fill="none" stroke="%s" stroke-width="3" stroke-linecap="round">
    <path d="M21 12 29 20M29 12 21 20"/>
  </g>''' % (WHITE, DK, RED))
add("ui/arrow_right", 32, 32, '''  <path d="M4 12h13V5l11 11-11 11v-7H4z" fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round"/>''' % (WHITE, DK))
add("ui/crosshair", 32, 32, '''  <circle cx="16" cy="16" r="11" fill="none" stroke="%s" stroke-width="2.5"/>
  <g stroke="%s" stroke-width="2.5" stroke-linecap="round">
    <path d="M16 1v7M16 24v7M1 16h7M24 16h7"/>
  </g>
  <circle cx="16" cy="16" r="2" fill="%s"/>''' % (WHITE, WHITE, RED))
add("ui/cursor", 32, 32, '''  <path d="M6 3 6 25 12 19 16 28 21 26 17 17 25 16z" fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round"/>''' % (WHITE, DK))

# ============================ SHAPES ============================
add("shapes/square", 64, 64, '''  <rect x="3" y="3" width="58" height="58" rx="6" fill="%s" stroke="%s" stroke-width="4"/>''' % (WHITE, DK))
add("shapes/circle", 64, 64, '''  <circle cx="32" cy="32" r="29" fill="%s" stroke="%s" stroke-width="4"/>''' % (WHITE, DK))
add("shapes/triangle", 64, 64, '''  <polygon points="%s" fill="%s" stroke="%s" stroke-width="4" stroke-linejoin="round"/>''' % (
    pts_str(poly(32, 35, 29, 3)), WHITE, DK))
add("shapes/capsule", 48, 96, '''  <rect x="3" y="3" width="42" height="90" rx="21" fill="%s" stroke="%s" stroke-width="4"/>''' % (WHITE, DK))
add("shapes/ring", 64, 64, '''  <circle cx="32" cy="32" r="25" fill="none" stroke="%s" stroke-width="8"/>''' % (WHITE))
add("shapes/dot_white", 16, 16, '''  <circle cx="8" cy="8" r="7" fill="#ffffff"/>''')
add("shapes/placeholder_grid", 64, 64, '''  <rect width="64" height="64" fill="%s"/>
  <g fill="%s">
    <rect x="0" y="0" width="32" height="32"/><rect x="32" y="32" width="32" height="32"/>
  </g>
  <g fill="none" stroke="%s" stroke-width="2">
    <path d="M0 0h64v64H0z"/><path d="M32 0v64M0 32h64"/>
  </g>''' % (SLATE, STEEL, WHITE))


# ============================ WRITE + RASTERIZE ============================
def main():
    import resvg_py
    from PIL import Image

    n_svg = n_png = 0
    for key, (w, h, text) in sorted(A.items()):
        folder, name = key.split("/")
        d = os.path.join(OUT, folder)
        if not os.path.isdir(d):
            os.makedirs(d)
        svg_path = os.path.join(d, name + ".svg")
        with open(svg_path, "w", encoding="utf-8") as f:
            f.write(text)
        n_svg += 1

        try:
            raw = resvg_py.svg_to_bytes(svg_string=text, width=w, height=h)
            if isinstance(raw, list):
                raw = bytes(raw)
            img = Image.open(io.BytesIO(raw)).convert("RGBA")
            if img.size != (w, h):
                img = img.resize((w, h), Image.LANCZOS)
            img.save(os.path.join(d, name + ".png"))
            n_png += 1
        except Exception as e:
            print("  ! PNG failed for %s: %s" % (key, e))

    print("SVG written: %d   PNG written: %d" % (n_svg, n_png))


if __name__ == "__main__":
    main()
