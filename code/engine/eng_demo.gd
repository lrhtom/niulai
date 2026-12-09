extends RefCounted

## 用**本作自己的素材**建一份示例工程 —— 办公室 + 11 间监控房 + 三只玩偶
## （牛来 / 豹拉 / 狼，站位表抄 toy1.gd / cats.gd / wolf.gd）+ 跳杀 + 过场 + 电话稿。
##
## 两个用途：
##   · 玩家在项目列表点「示例工程」，拿到一份能立刻导出、立刻能玩的样板；
##   · art/script/promo/engine_probe.gd 拿它做无人值守验收（建 -> 校验 -> 导出）。
##
## 图是从 res:// 的贴图 `get_image()` 再存成 png 进项目目录的 ——
## 打包后的 exe 里没有源 png（只有 .ctex），走贴图这条路两边都通。
## 音频反过来：打包后没有源 .ogg / .mp3，`FileAccess.file_exists` 为假就跳过，
## 运行时会用 WebAudio 合成的替身，游戏不会哑。

const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")

const CAMS: Array[String] = ["cam01_stage", "cam02_dining", "cam03_party", "cam04_backstage",
	"cam05_kitchen", "cam06_west_hall", "cam07_west_corner", "cam08_east_hall",
	"cam09_east_corner", "cam10_storage", "cam11_arcade"]
const NAMES_ZH: Array[String] = ["报告厅", "食堂", "学生活动室", "器材间", "厨房", "西走廊",
	"西走廊尽头", "东走廊", "东走廊尽头", "储藏室", "电竞房"]
const NAMES_EN: Array[String] = ["Lecture Hall", "Canteen", "Activity Room", "Equipment", "Kitchen",
	"West Hall", "West Corner", "East Hall", "East Corner", "Storage", "Arcade"]

## 站位：房间序号 -> 房间图（1280x720）里的中心像素。抄自各玩偶脚本的 `px`。
const NIULAI := {1: Vector2(590, 334), 2: Vector2(556, 407.5), 3: Vector2(650, 353),
	4: Vector2(941.5, 426.5), 5: Vector2(608.5, 392.5), 6: Vector2(684.5, 428),
	7: Vector2(394.5, 415), 8: Vector2(596, 428.5), 9: Vector2(886, 415),
	10: Vector2(1177, 551.5), 11: Vector2(973, 391.5)}
const NIULAI_NEXT := {1: [2, 2, 2, 3], 2: [3, 4, 4, 5, 5, 5, 11, 11, 11, 10, 10], 3: [1, 2, 4, 4, 4],
	4: [1, 2, 3, 11, 11, 10, 10, 10, 10], 5: [2, 11, 11, 6, 6, 6, 6], 6: [5, 7, 7, 7, 7], 7: [-1],
	8: [10, 9, 9, 9, 9], 9: [-2], 10: [4, 2, 11, 11, 8, 8, 8, 8], 11: [5, 5, 5, 10, 10, 10, 2, 4]}
const CATS := {1: Vector2(443.5, 352), 2: Vector2(845.5, 402.5), 5: Vector2(846.5, 460.5),
	6: Vector2(611.5, 345.5), 7: Vector2(929, 509), 11: Vector2(707, 407.5)}
const CATS_NEXT := {1: [2], 2: [5, 5, 5, 5, 11], 5: [6], 6: [7], 7: [-1], 11: [2, 6, 6, 6, 6]}
const WOLF := {2: Vector2(738.5, 347), 3: Vector2(713, 472), 4: Vector2(282.5, 546.5),
	8: Vector2(647.5, 321), 9: Vector2(726.5, 569), 10: Vector2(902, 617.5), 11: Vector2(443, 503)}
const WOLF_NEXT := {2: [3, 11], 3: [4, 4, 2], 4: [10, 10, 3], 8: [9, 9, 10], 9: [-2],
	10: [8, 8, 11, 4], 11: [10, 2]}


## `dir` = 建在哪个文件夹（用户令 2026-09-08 起项目绑定磁盘目录）。
## 不给就在默认根目录下找个没被占的名字。**返回空字典 = 那个文件夹里已经有项目了 /
## 建不出来**，调用方要处理。
static func build(name := "", lang := "zh", dir := "") -> Dictionary:
	var en := lang == "en"
	if name.is_empty():
		name = "Sample - Night Shift" if en else "示例 · 牛来夜班"
	if dir.is_empty():
		dir = STORE.unique_dir(STORE.default_root(), STORE.slug(name))
	var p := STORE.create_project(name, lang, dir)
	if p.is_empty():
		return {}
	# create_project 给的是「一间房一只玩偶」的空壳，这里整个重来
	p["rooms"] = {}
	p["room_order"] = []
	p["edges"] = []
	p["doors"] = []
	p["toys"] = {}
	p["toy_order"] = []

	# ---- 房间：位置抄 2d/manifest.json 的平面图格子（460x560 那张，放大 2 倍当节点图坐标）
	var boxes := _map_boxes()
	var rid_of := {}
	for i in CAMS.size():
		var b: Dictionary = boxes.get(CAMS[i], {"x": 40 + i * 40, "y": 40, "w": 60, "h": 40})
		var pos := Vector2((float(b["x"]) + float(b["w"]) * 0.5) * 2.0,
				(float(b["y"]) + float(b["h"]) * 0.5) * 2.0)
		var rid := MODEL.add_room(p, NAMES_EN[i] if en else NAMES_ZH[i], pos)
		rid_of[i + 1] = rid
		var room: Dictionary = p["rooms"][rid]
		room["images"] = _imgs(p, ["res://2d/cam/%s.png" % CAMS[i]])
		room["interval"] = 0.5
	p["rooms"][rid_of[5]]["camera"] = false      # 厨房：只有声音没有画面（跟 FNAF 一样）
	p["office"]["pos"] = {"x": 460.0, "y": 1040.0}
	p["edges"] = [{"a": rid_of[1], "b": rid_of[2]}, {"a": rid_of[2], "b": rid_of[5]},
		{"a": rid_of[5], "b": rid_of[6]}, {"a": rid_of[6], "b": rid_of[7]},
		{"a": rid_of[2], "b": rid_of[3]}, {"a": rid_of[3], "b": rid_of[4]},
		{"a": rid_of[4], "b": rid_of[10]}, {"a": rid_of[10], "b": rid_of[8]},
		{"a": rid_of[8], "b": rid_of[9]}, {"a": rid_of[2], "b": rid_of[11]}]
	var dl := MODEL.add_door(p, rid_of[7], "L")
	dl["wait"] = 6.0
	var dr := MODEL.add_door(p, rid_of[9], "R")
	dr["wait"] = 6.0

	# ---- 办公室
	var o: Dictionary = p["office"]
	o["images"] = _imgs(p, ["res://2d/office/room.png"])
	o["w"] = 2048
	o["h"] = 960
	o["blackout"]["images"] = _imgs(p, ["res://2d/office/blackout.png"])
	# 只有门，没有灯（用户令 2026-09-11「删除灯按钮 不需要灯」）
	o["doors"]["L"]["closed"]["images"] = _imgs(p, ["res://2d/office/door/left_closed.png"])
	o["doors"]["L"]["button"] = {"x": 566.0, "y": 330.0, "w": 110.0, "h": 90.0}
	o["doors"]["R"]["closed"]["images"] = _imgs(p, ["res://2d/office/door/right_closed.png"])
	o["doors"]["R"]["button"] = {"x": 1482.0, "y": 330.0, "w": 110.0, "h": 90.0}

	# ---- 玩偶
	var js := {"images": _imgs(p, ["res://2d/jumpscare/marlow/1.png", "res://2d/jumpscare/marlow/2.png",
		"res://2d/jumpscare/marlow/3.png"]), "interval": 0.1, "duration": 1.4, "sound": null}
	_toy(p, rid_of, "Niulai" if en else "牛来", "niulai", NIULAI, NIULAI_NEXT, 5.0,
			[1, 3, 5, 8, 12], "previous", js, 7, "L")
	_toy(p, rid_of, "Leopard" if en else "豹拉", "cats", CATS, CATS_NEXT, 7.0,
			[0, 2, 4, 6, 10], "start", js, 7, "L")
	_toy(p, rid_of, "Wolf" if en else "狼", "wolf", WOLF, WOLF_NEXT, 6.0,
			[0, 1, 3, 6, 9], "random", js, 9, "R")
	p["power"]["blackout_toy"] = p["toy_order"][0]

	# ---- 标志 / 菜单 / 过场 / 幕后
	p["logo"]["images"] = _imgs(p, ["res://logo/logo_new.png"])
	p["logo"]["effect"] = "static"
	p["logo"]["subtitle"] = "sample export" if en else "示例导出"
	p["menu"]["bg"]["images"] = _imgs(p, ["res://2d/office/room.png"])
	p["screens"]["intro"]["images"] = _imgs(p, ["res://2d/screen/night_intro.png"])
	p["screens"]["six_am"]["images"] = _imgs(p, ["res://2d/screen/win_6am.png"])
	p["screens"]["game_over"]["images"] = _imgs(p, ["res://2d/screen/gameover.png"])
	p["screens"]["ending"]["text"] = "You survived five nights." if en else "你撑过了五夜。"
	p["extras"]["images"] = _imgs(p, ["res://back_stage_about/back_stage_img/1.jpg",
		"res://back_stage_about/back_stage_img/2.png", "res://back_stage_about/back_stage_img/3.png"])
	p["extras"]["texts"] = ["1", "2", "3"]
	p["night"]["hour_seconds"] = 45.0

	# ---- 电话稿：本作第 1~5 夜的前 6 句
	var tr_obj := TranslationServer.get_translation_object("en" if en else "zh_CN")
	var nights: Array = p["phone"]["nights"]
	var effects := ["typewriter", "fade", "glitch", "static", "none"]
	for d in MODEL.NIGHTS:
		var lines: Array = []
		for k in range(1, 7):
			var key := "PH_D%d_%02d" % [d + 1, k]
			var msg := String(tr_obj.get_message(key)) if tr_obj != null else ""
			if msg.is_empty() or msg == key:
				msg = TranslationServer.translate(key)
			if not msg.is_empty() and msg != key:
				lines.append(msg)
		nights[d]["lines"] = lines
		nights[d]["effect"] = effects[d]

	# ---- 音频（只在能拿到源文件时）
	var a: Dictionary = p["audio"]
	a["cam_switch"] = _audio(p, "res://audio/sfx/cam_switch.ogg")
	a["door"] = _audio(p, "res://audio/sfx/door_close.mp3")
	a["cam_open"] = _audio(p, "res://audio/sfx/cam_up.ogg")
	a["phone_ring"] = _audio(p, "res://audio/sfx/intercom_ring.ogg")
	a["blocked"] = _audio(p, "res://audio/sfx/lock_click.mp3")

	MODEL.touch(p)
	STORE.save_project(p)
	return p


static func _toy(p: Dictionary, rid_of: Dictionary, name: String, key: String, table: Dictionary,
		nxt: Dictionary, time: float, levels: Array, blocked: String, js: Dictionary,
		door_room: int, side: String) -> String:
	var tid := MODEL.add_toy(p, name)
	var t: Dictionary = p["toys"][tid]
	t["levels"] = levels
	t["blocked"] = blocked
	t["jumpscare"] = js.duplicate(true)
	var first := -1
	for room_i in table.keys():
		var rid: String = rid_of[room_i]
		var ids := _imgs(p, ["res://2d/char/%s/%s.png" % [key, CAMS[room_i - 1]]])
		var px: Vector2 = table[room_i]
		t["nodes"][rid] = {"images": ids, "interval": 0.3, "x": px.x, "y": px.y, "scale": 1.0}
		if first < 0 or room_i < first:
			first = room_i
	t["start"] = rid_of[first]
	# 门口：拿走廊尽头那张放大 3 倍凑数
	var door_ids := _imgs(p, ["res://2d/char/%s/%s.png" % [key, CAMS[door_room - 1]]])
	t["nodes"]["door_" + side] = {"images": door_ids, "interval": 0.3,
		"x": 330.0 if side == "L" else 1720.0, "y": 560.0, "scale": 3.0}
	if not t["nodes"].has(rid_of[door_room]):
		t["nodes"][rid_of[door_room]] = MODEL.new_toy_node(640.0, 400.0)
	for a_i in nxt.keys():
		var counts := {}
		for b_i in nxt[a_i]:
			counts[b_i] = int(counts.get(b_i, 0)) + 1
		for b_i in counts.keys():
			var to: String = "door_L" if b_i == -1 else ("door_R" if b_i == -2 else rid_of[b_i])
			var err := MODEL.add_path_edge(p, tid, rid_of[a_i], to)
			if not err.is_empty():
				push_warning("eng_demo: %s %s->%s: %s" % [name, rid_of[a_i], to, err])
				continue
			var e: Dictionary = t["path"][MODEL.find_path_edge(t, rid_of[a_i], to)]
			e["weight"] = counts[b_i]
			e["time"] = time
	t["icon"] = door_ids[0] if not door_ids.is_empty() else null
	return tid


static func _imgs(p: Dictionary, paths: Array) -> Array:
	var out: Array = []
	for path in paths:
		var aid := _img(p, String(path))
		if not aid.is_empty():
			out.append(aid)
	return out


static func _img(p: Dictionary, res_path: String) -> String:
	if not ResourceLoader.exists(res_path):
		push_warning("eng_demo: 没有 %s" % res_path)
		return ""
	var tex := load(res_path) as Texture2D
	if tex == null:
		return ""
	var img := tex.get_image()
	if img == null:
		return ""
	return STORE.import_image(p, img, res_path.get_file().get_basename() + ".png")


static func _audio(p: Dictionary, res_path: String) -> Variant:
	if not FileAccess.file_exists(res_path):
		return null
	var aid := STORE.import_asset(p, ProjectSettings.globalize_path(res_path))
	return aid if not aid.is_empty() else null


static func _map_boxes() -> Dictionary:
	var out := {}
	if not FileAccess.file_exists("res://2d/manifest.json"):
		return out
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://2d/manifest.json"))
	if j is Dictionary and j.has("map"):
		for b in (j["map"] as Dictionary).get("boxes", []):
			out[String(b["id"])] = b
	return out
