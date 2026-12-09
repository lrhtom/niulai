"""
fetch_assets.py —— 批量抓开源(CC0)素材到 art/lib/

只用**免 API key** 的库，全部 CC0（可商用、免署名，但我们仍然登记来源）：
  · PolyHaven   https://api.polyhaven.com   贴图 / HDRI / 模型
  · ambientCG   https://ambientcg.com/api/v2  贴图（PolyHaven 缺的补这里）

用法：
    python art/script/fetch_assets.py search      # 只列候选，不下载
    python art/script/fetch_assets.py fetch       # 按 WANT 下载
    python art/script/fetch_assets.py fetch 2k    # 指定分辨率

产出：
    art/lib/texture/<id>/{diffuse,rough,normal,ao,disp}.jpg
    art/lib/hdri/<id>.hdr
    art/lib/model/<id>/...
    art/lib/LICENSES.md        每个素材一行：来源 / 许可 / 下载日期 / 用途
"""

import json
import os
import sys
import urllib.request

PROJ = r"D:/godot/project/exp"
LIB = os.path.join(PROJ, "art", "lib")
UA = {"User-Agent": "marlow-art/1.0 (personal game project)"}
TODAY = "2026-08-26"
TODAY2 = "2026-08-29"    # 第二批（监控房间细节道具）的下载日期

# 贴图要哪几张图：PolyHaven 的键名 -> 我们统一的文件名
MAPS = {"Diffuse": "diffuse", "Rough": "rough", "nor_gl": "normal", "AO": "ao"}
# 不下 Displacement —— EEVEE 里只当 bump 用，法线贴图够了，能省一半流量

# ---------------------------------------------------------------- 清单
# PolyHaven 偏户外/风化，自动打分挑不准，所以**手挑**。
# 基调见 memory/art-style-night-campus.md：楼是新的，只要干净、平整、现代的材质。
PICKS = {
 "textures": [
  # 清水混凝土 / 预制墙板
  ("concrete_wall_001",        "清水混凝土墙 白涂装带分格缝"),
  ("concrete_wall_004",        "清水混凝土墙 平整"),
  ("concrete_wall_005",        "清水混凝土墙 柱面"),
  ("concrete_panels",          "预制混凝土挂板 有分格"),
  ("patterned_concrete_wall",  "模板纹混凝土"),
  ("preconcrete_wall_001",     "预制墙板 米色"),
  # 白墙 / 石膏
  ("white_plaster_02",         "白色涂料墙 平滑"),
  ("plaster_grey_04",          "灰涂料墙"),
  ("grey_plaster",             "灰涂料 备用"),
  ("plastered_wall_04",        "灰抹灰墙"),
  # 地面
  ("large_floor_tiles_02",     "大规格地砖 门厅/走廊"),
  ("tiled_floor_001",          "地砖 干净"),
  ("large_square_pattern_01",  "大方格地坪"),
  ("rubber_tiles",             "橡胶地板 楼梯/走廊"),
  ("laminate_floor_02",        "木纹强化地板 活动室"),
  ("laminate_floor_03",        "木纹地板 备用"),
  ("herringbone_parquet",      "人字拼木地板 报告厅"),
  ("marble_01",                "石材地面 门厅"),
  ("floor_tiles_08",           "米色方砖 后厨/卫生间"),
  ("interior_tiles",           "室内地砖"),
  # 木饰面（新式大学最标志的材料）
  ("plywood",                  "★桦木胶合板 主力木饰面"),
  ("oak_veneer_01",            "橡木饰面"),
  ("white_oak_veneer",         "白橡饰面 浅色"),
  ("white_maple_veneer",       "枫木饰面 浅色"),
  # 金属
  ("metal_plate",              "金属板 门/机柜"),
  ("blue_metal_plate",         "涂装金属板"),
  ("metal_grate_rusty",        "金属格栅（当穿孔板用，后期去锈色）"),
  # 织物 / 吸音
  ("poly_wool_herringbone",    "★灰羊毛呢 吸音板/软包"),
  ("fabric_pattern_07",        "素色织物"),
  ("cotton_jersey",            "米色针织 座椅"),
  ("rough_linen",              "蓝亚麻 吸音"),
  ("dirty_carpet",             "地毯砖（会调色去脏）"),
  # 其它
  ("long_white_tiles",         "白色长条砖 卫生间"),
  ("asphalt_02",               "沥青（窗外）"),
  ("hexagonal_concrete_paving","六角铺装（窗外庭院）"),
  ("red_brick",                "红砖 局部装饰墙"),
 ],
 "hdris": [
  ("modern_evening_street",    "★夜晚城市街道 路灯 —— 落地玻璃外面就用它"),
  ("evening_museum_courtyard", "夜晚庭院 建筑立面"),
  ("dikhololo_night",          "无月夜空"),
  ("satara_night",             "夜空带路灯"),
  ("satara_night_no_lamps",    "纯夜空 无灯"),
  ("solitude_night",           "月夜 开阔"),
  ("pond_bridge_night",        "夜晚树林 路灯"),
  ("clarens_night_02",         "夜晚山景"),
 ],
 "models": [
  ("SchoolDesk_01",            "★课桌"),
  ("SchoolChair_01",           "★课椅"),
  ("plastic_monobloc_chair_01","塑料叠放椅"),
  ("modern_arm_chair_01",      "现代扶手椅 讨论区"),
  ("GreenChair_01",            "彩色单椅"),
  ("sofa_02",                  "沙发 学生活动室"),
  ("sofa_03",                  "沙发 备用"),
  ("Ottoman_01",               "软凳"),
  ("wooden_table_02",          "木桌"),
  ("round_wooden_table_01",    "圆桌 食堂"),
  ("modern_coffee_table_01",   "矮桌"),
  ("side_table_01",            "边几"),
  ("steel_frame_shelves_01",   "★钢架货架 储藏室"),
  ("drawer_cabinet",           "抽屉柜"),
  ("cardboard_box_01",         "纸箱 储藏室"),
  ("plastic_crate_01",         "塑料周转箱"),
  ("power_box_01",             "★配电箱"),
  ("WetFloorSign_01",          "★小心地滑立牌 —— 夜间保洁的痕迹"),
  ("Television_01",            "显示屏 数字导视"),
  ("decorative_book_set_01",   "书堆"),
  ("book_encyclopedia_set_01", "书架书"),
  ("potted_plant_01",          "盆栽"),
  ("potted_plant_02",          "盆栽"),
  ("potted_plant_04",          "多肉/小盆栽"),
  ("desk_lamp_arm_01",         "夹式台灯"),
  ("modular_industrial_pipes_01","★裸露管线 天花"),
  ("CoffeeCart_01",            "咖啡车 食堂"),
  ("Camera_01",                "相机（改作监控探头）"),

  # ================= 2026-08-29 第二批：监控房间细节道具 =================
  # 用户令：「柜子上的物品不一定全是正方形，可以是其他；一些模型直接抓符合
  # 风格的开源模型；电脑、椅子、桌子等等全部符合我们当前风格的」。
  #
  # PolyHaven 的模型库整体偏 vintage / industrial（project_lighthouse、
  # the_shed 那几个合集），跟「夜里的新式大学」这个基调是有距离的。所以这批
  # **只挑那些"放在任何一栋楼里都成立"的东西**：安全设备、后勤器具、周转箱、
  # 清洁用品、厨房锅具。明显复古的（老式电话、油灯、铜器摆件）一律不要。
  #
  # 第三个元素是下载日期，用来在 LICENSES.md 里区分两批。
  # ---- 安全 / 建筑设备（所有房间通用）
  ("security_camera_01",       "★监控探头 —— 这是个监控游戏 屋里看得见摄像头才对味", TODAY2),
  ("security_camera_02",       "监控探头 另一款", TODAY2),
  ("fire_alarm",               "★手动火警报警器 墙上", TODAY2),
  ("korean_fire_extinguisher_01", "灭火器 比程序化那个圆柱像得多", TODAY2),
  ("medical_box",              "急救箱 墙上", TODAY2),
  ("utility_box_01",           "墙上弱电/配电箱", TODAY2),
  ("mounted_fluorescent_lights", "★吊装荧光灯管 走廊/储藏室", TODAY2),
  ("modular_airduct_rectangular_01", "★方形风管 天花 —— 跟 cam12..15 那几段管道呼应", TODAY2),
  ("modular_airduct_circular_01", "圆形风管 天花", TODAY2),
  ("modular_pipes",            "管束 天花", TODAY2),
  ("modular_electric_cables",  "线束 桥架上", TODAY2),
  ("wall_clock",               "挂钟", TODAY2),
  ("metal_trash_can",          "金属垃圾桶", TODAY2),
  # ---- 桌面 / 办公杂物（报告厅、后台、储藏室的工作台）
  ("office_notepads",          "★便签本堆 —— 桌面杂物 不是方块", TODAY2),
  ("clipboard",                "写字夹板", TODAY2),
  ("stationery_supplies",      "★文具一堆", TODAY2),
  ("binder_notebook",          "活页夹", TODAY2),
  ("metal_office_desk",        "金属办公桌 后台/储藏", TODAY2),
  ("projector_screen",         "★投影幕 报告厅", TODAY2),
  ("classic_laptop",           "笔电 —— CCTV 分辨率下够用", TODAY2),
  # ---- 座椅 / 架子
  ("metal_stool_01",           "金属圆凳", TODAY2),
  ("metal_stool_02",           "金属圆凳 另一款", TODAY2),
  ("bar_chair_round_01",       "吧凳 食堂高台", TODAY2),
  ("dining_chair_02",          "餐椅", TODAY2),
  ("mid_century_lounge_chair", "休闲椅 活动室", TODAY2),
  ("Shelf_01",                 "开放层架", TODAY2),
  ("steel_frame_shelves_02",   "钢架货架 第二款 —— 储藏室别三排一模一样", TODAY2),
  ("worn_metal_rack",          "旧金属架", TODAY2),
  # ---- 周转 / 搬运（储藏室、后台、后厨）
  ("plastic_crate_02",         "★塑料周转箱 第二款", TODAY2),
  ("plastic_crate_03",         "塑料周转箱 第三款", TODAY2),
  ("plastic_container",        "塑料收纳箱", TODAY2),
  ("industrial_pastic_container", "工业塑料箱", TODAY2),
  ("metal_toolbox",            "★金属工具箱", TODAY2),
  ("hand_truck",               "★手推车（两轮）", TODAY2),
  ("industrial_storage_cart",  "★平板推车", TODAY2),
  ("tool_cart",                "工具车", TODAY2),
  ("wooden_ladder",            "梯子", TODAY2),
  ("ladder_sectioned_01",      "★铝合金伸缩梯 靠墙", TODAY2),
  ("cement_bag",               "袋装物 堆角落", TODAY2),
  ("trashbag",                 "★垃圾袋 —— 软的 一眼不是方块", TODAY2),
  ("wicker_basket_01",         "藤筐", TODAY2),
  # ---- 清洁（夜班保洁刚走的叙事）
  ("plastic_broom",            "★扫帚", TODAY2),
  ("dustpan",                  "簸箕", TODAY2),
  ("multi_cleaner_bottle",     "清洁剂瓶", TODAY2),
  ("all_purpose_cleaner",      "清洁剂瓶 另一款", TODAY2),
  ("bleach_bottle",            "漂白剂瓶", TODAY2),
  # ---- 后厨
  ("electric_stove",           "★电灶", TODAY2),
  ("vintage_microwave",        "微波炉", TODAY2),
  ("wooden_cutting_board",     "★砧板", TODAY2),
  ("wooden_bowl_01",           "碗", TODAY2),
  ("pot_enamel_01",            "★搪瓷锅", TODAY2),
  ("brass_pan_01",             "平底锅", TODAY2),
  ("jug_01",                   "水壶", TODAY2),
  ("plastic_bottle_gallon",    "大桶", TODAY2),
  ("long_life_food",           "罐头/长保食品 货架上", TODAY2),
  ("CashRegister_01",          "★收银机 食堂取餐台", TODAY2),
  # ---- 活动室 / 电竞房
  ("throw_pillows_01",         "★抱枕 沙发上", TODAY2),
  ("dartboard",                "★飞镖靶 墙上", TODAY2),
  ("chess_set",                "棋盘 矮桌上", TODAY2),
  ("football",                 "足球 角落", TODAY2),
  ("Ukulele_01",               "尤克里里 沙发边", TODAY2),
  ("boombox",                  "音箱", TODAY2),
  ("gamepad",                  "★手柄 桌上", TODAY2),
  ("gaming_console",           "★游戏主机", TODAY2),
  ("television_02",            "显示屏 第二款", TODAY2),
  ("wheelchair_01",            "轮椅 —— 无障碍设施 走廊角落", TODAY2),
  ("alarm_clock_01",           "小闹钟", TODAY2),
 ],
}


# ---------------------------------------------------------------- HTTP
def get_json(url):
    r = urllib.request.Request(url, headers=UA)
    return json.load(urllib.request.urlopen(r, timeout=60))


def download(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 1024:
        return os.path.getsize(dest), True
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    r = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(r, timeout=300) as f, open(dest, "wb") as o:
        data = f.read()
        o.write(data)
    return len(data), False


# ---------------------------------------------------------------- 搜索
_CACHE = {}


def catalog(kind):
    if kind not in _CACHE:
        _CACHE[kind] = get_json("https://api.polyhaven.com/assets?t=" + kind)
    return _CACHE[kind]


def score(aid, meta, want):
    """名字命中权重最高，其次分类，再次标签；命中排除词直接淘汰。"""
    name = (aid + " " + meta.get("name", "")).lower()
    cats = " ".join(meta.get("categories", [])).lower()
    tags = " ".join(meta.get("tags", [])).lower()
    hay = name + " " + cats + " " + tags
    for w in BAD + want.get("no", []):
        if w in hay:
            return 0
    s = 0
    for w in want.get("name", []):
        if w in name:
            s += 30
    for w in want.get("cat", []):
        if w in cats:
            s += 12
    for w in want.get("name", []):
        if w in tags:
            s += 6
    return s


def pick(kind, want, taken):
    cands = []
    for aid, meta in catalog(kind).items():
        if aid in taken:
            continue
        sc = score(aid, meta, want)
        if sc > 0:
            cands.append((sc, meta.get("download_count", 0), aid, meta))
    # 先按相关度，再按下载热度 —— 热门的通常质量更好
    cands.sort(key=lambda t: (-t[0], -t[1]))
    return cands[:want["n"]]


def do_search(verbose=True):
    plan = {k: [dict(id=t[0], use=t[1], name=t[0],
                     date=(t[2] if len(t) > 2 else TODAY)) for t in v]
            for k, v in PICKS.items()}
    if verbose:
        for kind, items in plan.items():
            print("")
            print("=== %s (%d) ===" % (kind, len(items)))
            for it in items:
                print("   %-30s %s" % (it["id"], it["use"]))
    return plan


# ---------------------------------------------------------------- 下载
def fetch_texture(aid, res="2k"):
    files = get_json("https://api.polyhaven.com/files/" + aid)
    out, total = {}, 0
    for key, short in MAPS.items():
        node = files.get(key)
        if not node:
            continue
        r = node.get(res) or node.get("2k") or node.get("1k")
        if not r:
            continue
        fmt = r.get("jpg") or r.get("png") or next(iter(r.values()))
        ext = "jpg" if "jpg" in r else ("png" if "png" in r else "bin")
        dest = os.path.join(LIB, "texture", aid, "%s.%s" % (short, ext))
        n, cached = download(fmt["url"], dest)
        total += n
        out[short] = dest
    return out, total


def fetch_hdri(aid, res="2k"):
    files = get_json("https://api.polyhaven.com/files/" + aid)
    node = files.get("hdri", {})
    r = node.get(res) or node.get("2k") or node.get("1k")
    if not r:
        return None, 0
    fmt = r.get("hdr") or next(iter(r.values()))
    dest = os.path.join(LIB, "hdri", aid + ".hdr")
    n, _ = download(fmt["url"], dest)
    return dest, n


def fetch_model(aid, res="1k"):
    files = get_json("https://api.polyhaven.com/files/" + aid)
    node = files.get("gltf", {})
    r = node.get(res) or (next(iter(node.values())) if node else None)
    if not r:
        return None, 0
    ent = r.get("gltf") or next(iter(r.values()))
    total = 0
    dest = os.path.join(LIB, "model", aid, os.path.basename(ent["url"]))
    n, _ = download(ent["url"], dest)
    total += n
    # gltf 的贴图是分开的，一并拉下来
    for rel, info in (ent.get("include") or {}).items():
        p = os.path.join(LIB, "model", aid, rel.replace("\\", "/"))
        n, _ = download(info["url"], p)
        total += n
    return dest, total


def do_fetch(res="2k"):
    plan = do_search(verbose=False)
    log = []
    grand = 0
    for kind, fn, r in (("textures", fetch_texture, res),
                        ("hdris", fetch_hdri, res),
                        ("models", fetch_model, "1k")):
        print("\n=== %s (%d) ===" % (kind, len(plan[kind])))
        for i, a in enumerate(plan[kind], 1):
            try:
                _, n = fn(a["id"], r)
                grand += n
                print("  %2d/%d  %-28s %-22s %7.1f KB"
                      % (i, len(plan[kind]), a["id"], a["use"], n / 1024.0))
                log.append((kind, a["id"], a["name"], a["use"], n, a["date"]))
            except Exception as e:
                print("  !! %s 失败: %s" % (a["id"], e))
    write_licenses(log)
    print("\n合计 %.1f MB -> %s" % (grand / 1048576.0, LIB))


def write_licenses(log):
    p = os.path.join(LIB, "LICENSES.md")
    lines = ["# `art/lib/` 开源素材来源与许可",
             "",
             "全部 **CC0 1.0**（公共领域，可商用、无需署名）。仍然逐条登记，",
             "是为了以后能查证任何一张贴图从哪来 —— 见 memory/art-asset-folders.md。",
             "",
             "| 类型 | ID | 名称 | 用途 | 来源 | 许可 | 下载日期 | 大小 |",
             "|---|---|---|---|---|---|---|---|"]
    for kind, aid, name, use, n, date in log:
        url = "https://polyhaven.com/a/" + aid
        lines.append("| %s | `%s` | %s | %s | [PolyHaven](%s) | CC0 | %s | %.0f KB |"
                     % (kind, aid, name, use, url, date, n / 1024.0))
    lines += ["", "## 备用库（同为 CC0，免 key）",
              "- ambientCG  https://ambientcg.com/api/v2/full_json  贴图，PolyHaven 缺的补这里",
              "- OpenGameArt https://opengameart.org  音效（另见 audio/SOURCES.md）",
              "- Kenney     https://kenney.nl  UI/音效",
              ""]
    with open(p, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print("许可登记 ->", p)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "search"
    if cmd == "search":
        do_search()
    else:
        do_fetch(sys.argv[2] if len(sys.argv) > 2 else "2k")
