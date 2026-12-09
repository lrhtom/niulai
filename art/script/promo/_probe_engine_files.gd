extends Node

## 文档树 / 默认素材 / 主菜单字换图 的**回归探针**（无人值守，headless）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_engine_files.tscn --headless
##
## **只许在隔离目录里跑**（开头查 user 目录里有没有 /niulai_probe/，没有就退出）：
## 它会新建项目、往项目列表里登记、导出。新建项目的文件夹也显式放在隔离的 user 目录底下 ——
## 不给的话默认是系统「文档」文件夹，那是玩家的真文件夹（APPDATA 换了也管不到它）。
##
## 用户令 2026-09-11 三条对应的检查：
##
##   A 默认素材   新建项目自带清单里的每一个（文件在、字节一样、登记了、带 starter 记号）；
##                清理不删；重复装不装两份；删一条登记再补只补那一条；导出只带用上的那几个
##   B 字换成图   老项目 ensure 补出 title_image / icon（null）；设了图算被引用；导出进 game.js；
##                摆放台上标题 / 按钮的框按图算（不再按字宽）；属性面板多一节「外观」
##   C 文档树     扫出来的数 = 磁盘上的媒体文件数；export/ 不列；没登记的 aN.png 不列；
##                默认素材那几个文件夹换成人话；点文件 = 右边换成预览（图有贴图 / 声音能读长度），
##                换一步 / 撤回 = 预览收起；**一开始拖（force_drag），预览收起、能放的槽全亮**；
##                三种槽收拖放（登记过的不再拷一份，作品文件夹里没登记的先导进来，种类不对的不收）
##
## 退出码：0 = 全过，1 = 有不对的，2 = 没在隔离目录 / 超时。

var MODEL: GDScript
var STORE: GDScript
var STARTER: GDScript
var EXPORT: GDScript
var FILES: GDScript
var W: GDScript
var ST: GDScript

var _bad := 0
var _n := 0
var _t0 := 0
var _done_all := false


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	if not OS.get_user_data_dir().replace("\\", "/").contains("/niulai_probe/"):
		printerr("[files] 不在隔离目录里（%s），拒绝跑 —— 走 run_isolated.py" % OS.get_user_data_dir())
		get_tree().quit(2)
		return
	await get_tree().process_frame
	MODEL = load("res://code/engine/eng_model.gd")
	STORE = load("res://code/engine/eng_store.gd")
	STARTER = load("res://code/engine/eng_starter.gd")
	EXPORT = load("res://code/engine/eng_export.gd")
	FILES = load("res://code/engine/eng_files.gd")
	W = load("res://code/engine/eng_widgets.gd")
	ST = load("res://code/engine/eng_stage.gd")
	for pair in [[FILES, "eng_files"], [STARTER, "eng_starter"], [W, "eng_widgets"], [ST, "eng_stage"]]:
		if pair[0] == null or not (pair[0] as GDScript).can_instantiate():
			_ok(false, "%s.gd 载不进来（有解析错误）" % pair[1])
	var base := OS.get_user_data_dir().path_join("fe_files_probe")
	STORE.rm_rf(base)
	DirAccess.make_dir_recursive_absolute(base)
	var p: Dictionary = await _check_starter(base)
	if not p.is_empty():
		_check_menu_image(p, base)
		await _check_tree_ui(p, base)
	_ok(_done_all, "最后一段跑到头了（没跑到 = 中途脚本报错，往上翻错误）")
	print("[files] %d 项，%d 处不对" % [_n, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _process(_d: float) -> void:
	if Time.get_ticks_msec() - _t0 > 120000:
		printerr("[files] 超时")
		get_tree().quit(2)


func _ok(cond: bool, msg: String) -> void:
	_n += 1
	if cond:
		print("  ok   ", msg)
	else:
		_bad += 1
		printerr("  BAD  ", msg)


# ============================================================================
#  A 默认素材
# ============================================================================
func _check_starter(base: String) -> Dictionary:
	print("[files] A 默认素材")
	var man: Dictionary = STARTER.manifest()
	var entries: Array = man.get("files", [])
	_ok(entries.size() >= 40, "清单读得到（%d 个）" % entries.size())
	var groups := {}
	for e in entries:
		groups[String(e["group"])] = int(groups.get(String(e["group"]), 0)) + 1
	_ok(groups.has("menu") and groups.has("scenes") and groups.has("toys") and groups.has("sounds"),
		"四类都有：%s" % str(groups))
	var dir := base.path_join("proj_zh")
	var p: Dictionary = STORE.create_project("探针作品", "zh", dir)
	_ok(not p.is_empty(), "新建项目")
	if p.is_empty():
		return {}
	var starters := 0
	var same := 0
	for aid in (p["assets"] as Dictionary).keys():
		var a: Dictionary = p["assets"][aid]
		if String(a.get("starter", "")).is_empty():
			continue
		starters += 1
		var mine := FileAccess.get_file_as_bytes(STORE.asset_abs(p, aid))
		var src := FileAccess.get_file_as_bytes("res://engine_web/starter/" + String(a["file"]).substr(8))
		if not mine.is_empty() and mine == src:
			same += 1
	_ok(starters == entries.size(), "新项目自带 %d 个默认素材（清单 %d）" % [starters, entries.size()])
	_ok(same == starters, "拷进项目的字节跟源一样（%d/%d）" % [same, starters])
	_ok(MODEL.referenced_assets(p).is_empty(), "只放进素材库、一个都没装到槽上")
	var sample := ""
	for aid in (p["assets"] as Dictionary).keys():
		if String(p["assets"][aid]["file"]) == "starter/menu/btn_start_zh.png":
			sample = aid
	_ok(sample != "" and String(p["assets"][sample]["name"]) == "按钮字 · 开始游戏",
		"中文项目用中文名（%s）" % (String(p["assets"][sample]["name"]) if sample != "" else "没找到"))
	# 存盘再读回来还在
	var back: Dictionary = STORE.load_project(dir)
	_ok((back["assets"] as Dictionary).size() == (p["assets"] as Dictionary).size(), "存盘读回来还是那么多")
	# 清理不删默认素材
	var n_gc: int = STORE.gc_assets(p)
	_ok(n_gc == 0 and STARTER.count_in(p) == entries.size(), "「清理没人用的」不删默认素材（删了 %d）" % n_gc)
	# 重复装不装两份；删一条登记再补只补那一条
	_ok(STARTER.install(p) == 0, "重复装 = 0 个")
	(p["assets"] as Dictionary).erase(sample)
	_ok(STARTER.missing_in(p) == 1, "删一条登记 -> 缺 1 个")
	_ok(STARTER.install(p) == 1 and STARTER.missing_in(p) == 0, "补回来 1 个、不缺了")
	# 旧清单建的作品：清单里已经没有的默认素材（2026-09-11 撤掉的开灯图）打开时摘掉记号
	p["assets"]["a9990"] = {"file": "starter/scenes/light_left.webp", "name": "左门口 · 开灯", "kind": "image",
		"w": 2048, "h": 960, "starter": "scenes"}
	var pruned: int = STARTER.prune(p)
	_ok(pruned == 1 and not (p["assets"]["a9990"] as Dictionary).has("starter")
			and STARTER.count_in(p) == entries.size(), "清单里没有了的默认素材摘掉记号（摘了 %d 个），现有的不动" % pruned)
	(p["assets"] as Dictionary).erase("a9990")
	# 英文项目用英文名
	var pe: Dictionary = STORE.create_project("probe en", "en", base.path_join("proj_en"))
	var en_ok := false
	for aid in (pe.get("assets", {}) as Dictionary).keys():
		if String(pe["assets"][aid]["file"]) == "starter/menu/btn_start_zh.png":
			en_ok = String(pe["assets"][aid]["name"]) == "Button text · 开始游戏"
	_ok(en_ok, "英文项目用英文名")
	# 没清单时不崩（exe 里文件缺了之类）：换一个空项目手装
	var q: Dictionary = MODEL.new_project("x", "zh")
	q["id"] = ""
	_ok(STARTER.install(q) == 0, "没有 id 的项目装 0 个、不崩")
	return p


# ============================================================================
#  B 主菜单的字换成图
# ============================================================================
func _aid_of(p: Dictionary, file: String) -> String:
	for aid in (p["assets"] as Dictionary).keys():
		if String(p["assets"][aid]["file"]) == file:
			return aid
	return ""


func _check_menu_image(p: Dictionary, base: String) -> void:
	print("[files] B 主菜单字换图")
	var old: Dictionary = MODEL.defaults()
	(old["menu"] as Dictionary).erase("title_image")
	for k in MODEL.MENU_BTNS:
		(old["menu"]["buttons"][k] as Dictionary).erase("icon")
	old["menu"]["buttons"]["start"]["label"] = "GO"
	MODEL.ensure(old)
	_ok(old["menu"].has("title_image") and old["menu"]["title_image"] == null, "老项目 ensure 补出 title_image = null")
	_ok(old["menu"]["buttons"]["start"].has("icon") and old["menu"]["buttons"]["start"]["label"] == "GO",
		"补出按钮的 icon，已有的字不动")
	var t_aid := _aid_of(p, "starter/menu/title_zh.png")
	var b_aid := _aid_of(p, "starter/menu/btn_start_zh.png")
	p["menu"]["title_image"] = t_aid
	p["menu"]["buttons"]["start"]["icon"] = b_aid
	var refs: Dictionary = MODEL.referenced_assets(p)
	_ok(refs.has(t_aid) and refs.has(b_aid), "标题图 / 按钮图算被引用")
	var uses: Array = MODEL.asset_uses(p, t_aid)
	_ok(uses.size() == 1 and uses[0] == ["menu", "title_image"], "用在哪：%s" % str(uses))
	var lab: Dictionary = FILES.Lib.use_label(p, uses[0])
	_ok(String(lab["go"]) == "page:menu", "「用在」跳去第 2 步（%s）" % String(lab["text"]))
	# 背景音乐（2026-09-12）：说得出是第几夜那首 / 哪一屏那首，而不是光秃秃一句「第 6 步」
	var lb_n: Dictionary = FILES.Lib.use_label(p, ["bgm", "night_3"])
	var lb_go: Dictionary = FILES.Lib.use_label(p, ["bgm", "game_over"])
	_ok(String(lb_n["go"]) == "page:settings" and String(lb_n["text"]).contains(tr("FE_BGM_NIGHT_N") % 3)
			and String(lb_go["text"]).contains(tr("FE_BGM_GAME_OVER")),
			"背景音乐的「用在」说得出是哪一首（%s / %s）" % [lb_n["text"], lb_go["text"]])
	# 摆放台：框按图算
	var stage = ST.Stage.new()
	var items: Array = ST.menu_items(p, {}, {"start": "开始游戏", "custom": "自定义夜", "extras": "幕后", "quit": "退出"})
	var t_it: Dictionary = items[0]
	var s_it: Dictionary = items[1]
	var tr_: Rect2 = (t_it["rect"] as Callable).call(stage, t_it["data"])
	var tex: Texture2D = STORE.texture(p, t_aid)
	_ok(tex != null and absf(tr_.size.x / tr_.size.y - float(tex.get_width()) / tex.get_height()) < 0.02,
		"标题框按图的比例（%s）" % str(tr_.size))
	_ok(tr_.size.y <= 160.001 and absf(tr_.position.x - 80.0) < 0.01, "标题框高不过 160、左边还在锚点 x=80")
	var sr: Rect2 = (s_it["rect"] as Callable).call(stage, s_it["data"])
	_ok(absf(sr.size.y - 52.0) < 0.01 and sr.size.x >= 52.0, "按钮能点的那条照旧 52 高（%s）" % str(sr.size))
	_ok(t_it.has("img") and s_it.has("img"), "标题 / 按钮都带 img（属性面板「外观」那一节）")
	p["menu"]["buttons"]["start"]["icon"] = null
	var sr2: Rect2 = (s_it["rect"] as Callable).call(stage, s_it["data"])
	_ok(sr2.size.x >= 240.0, "清掉图 -> 按钮框回到按字算（%.0f 宽）" % sr2.size.x)
	p["menu"]["buttons"]["start"]["icon"] = b_aid
	stage.free()
	# 导出
	var out := base.path_join("export_probe")
	var r: Dictionary = EXPORT.export_project(p, out)
	_ok(bool(r["ok"]), "导出成功")
	var js := FileAccess.get_file_as_string(out.path_join("game.js"))
	_ok(js.contains("\"title_image\":\"%s\"" % t_aid), "game.js 里有 title_image")
	_ok(js.contains("assets/starter/menu/title_zh.png") and FileAccess.file_exists(out.path_join("assets/starter/menu/title_zh.png")),
		"标题图拷进导出目录的 assets/starter/menu/")
	_ok(not FileAccess.file_exists(out.path_join("assets/starter/scenes/office.webp")),
		"没用上的默认素材不导出")
	var eng := FileAccess.get_file_as_string(out.path_join("engine.js"))
	_ok(eng.contains("titleIm") and eng.contains("img(B.start && B.start.icon)"), "导出的 engine.js 是新的（认 title_image / icon）")
	# 再导一份「标题 + 四颗按钮全换成图、背景用默认素材」的，给浏览器看（路径打出来）
	for k in MODEL.MENU_BTNS:
		p["menu"]["buttons"][k]["icon"] = _aid_of(p, "starter/menu/btn_%s_zh.png" % k)
	p["menu"]["bg"]["images"] = [_aid_of(p, "starter/menu/menu_bg.webp")]
	var out2 := base.path_join("export_menu_pics")
	var r2: Dictionary = EXPORT.export_project(p, out2)
	_ok(bool(r2["ok"]) and FileAccess.file_exists(out2.path_join("assets/starter/menu/btn_quit_zh.png")),
		"主菜单全换成图的那份也导出了：%s" % out2.path_join("index.html"))
	p["menu"]["bg"]["images"] = []
	for k in MODEL.MENU_BTNS:
		p["menu"]["buttons"][k]["icon"] = null
	p["menu"]["buttons"]["start"]["icon"] = b_aid


# ============================================================================
#  C 文档树 + 预览 + 拖放
# ============================================================================
func _check_tree_ui(p: Dictionary, base: String) -> void:
	print("[files] C 文档树")
	STORE.save_project(p)
	var dir := String(p["id"])
	# 盘上多放几样：玩家自己丢进作品文件夹的一张图、一段声音；一个撤回留下的 a999.png；导出目录
	DirAccess.make_dir_recursive_absolute(dir.path_join("my_pics"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://engine_web/starter/menu/btn_quit_en.png"),
		dir.path_join("my_pics/quit.png"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://engine_web/starter/sounds/click.ogg"),
		dir.path_join("my_pics/click.ogg"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://engine_web/starter/menu/btn_quit_en.png"),
		dir.path_join("assets/a999.png"))
	EXPORT.export_project(p)
	var root: Dictionary = FILES.Lib.scan(p)
	var media := (p["assets"] as Dictionary).size() + 2
	_ok(int(root["n"]) == media, "扫出来 %d 个媒体文件（登记的 %d + 自己丢的 2）" % [int(root["n"]), media - 2])
	var names := []
	for k in root["kids"]:
		names.append(String(k["name"]))
	_ok(not names.has("export"), "export/ 不列（%s）" % str(names))
	_ok(not _find(root, "a999.png"), "没登记的 a999.png 不列")
	var st := _find_node(root, "assets/starter/menu")
	_ok(not st.is_empty() and FILES.Lib.label_of(p, st) == tr("FE_ST_MENU"), "默认素材的文件夹换成人话")
	# ---- 引擎界面
	var eng: Control = (load("res://fnaf_engine.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(eng)
	for i in 4:
		await get_tree().process_frame
	eng.call("_load", dir)
	for i in 4:
		await get_tree().process_frame
	var files: Control = eng.get("_files")
	var rows: Dictionary = files.get("_rows")
	_ok(rows.size() >= 5, "树画出来了（%d 行）" % rows.size())
	var menu_dir := dir.path_join("assets/starter/menu")
	_ok(not rows.has(dir.path_join("assets/starter/menu/btn_start_zh.png")), "默认素材那几组默认收着")
	# 展开「主菜单」
	(rows[menu_dir] as Button).emit_signal("pressed")
	await get_tree().process_frame
	rows = files.get("_rows")
	var img_path := menu_dir.path_join("title_zh.png")
	_ok(rows.has(img_path), "点「主菜单」就展开")
	# 点文件 -> 预览
	eng.call("_show_page", "menu")
	await get_tree().process_frame
	(rows[img_path] as Button).emit_signal("pressed")
	await get_tree().process_frame
	var fs: ScrollContainer = eng.get("_file_scroll")
	var page_insp: Control = (eng.call("page", "menu") as Node).get("insp_root")
	_ok(fs.visible and not page_insp.visible, "点一张图 -> 右边换成预览、这一页的设置藏起来")
	var fv: Control = eng.get("_file_view")
	var has_pic := false
	for ch in fv.get_children():
		if ch.get("tex") is Texture2D:
			has_pic = true
	_ok(has_pic, "预览里有那张图")
	# 换一步 -> 收起
	eng.call("_show_page", "rooms")
	await get_tree().process_frame
	_ok(not fs.visible and (eng.call("page", "rooms") as Node).get("insp_root").visible, "换一步 -> 预览收起")
	# 声音预览
	var snd := dir.path_join("assets/starter/sounds/door_close.ogg")
	eng.call("show_file", snd)
	await get_tree().process_frame
	_ok(float(fv.get("_len")) > 0.3, "声音预览读得出长度（%.2f 秒）" % float(fv.get("_len")))
	# 一开始拖 -> 预览收起、能放的槽亮
	eng.call("_show_page", "menu")
	await get_tree().process_frame
	var menu_page: Node = eng.call("page", "menu")
	var form: VBoxContainer = menu_page.get("_form")
	var img_slots: Array = []
	var aud_slots: Array = []
	for n in _walk(form):
		if n.has_method("accepts"):
			(img_slots if String(n.call("accepts")) == "image" else aud_slots).append(n)
	_ok(img_slots.size() >= 5 and aud_slots.size() >= 1, "第 2 步的表里有图片槽 %d 个、声音槽 %d 个" % [img_slots.size(), aud_slots.size()])
	eng.call("show_file", img_path)
	await get_tree().process_frame
	var data := {"fe_file": img_path, "kind": "image"}
	(rows[img_path] as Control).force_drag(data, null)
	await get_tree().process_frame
	_ok(not fs.visible, "一开始拖 -> 预览自己收起")
	var hot := 0
	for s in img_slots:
		if bool(s.get("_hot")):
			hot += 1
	var cold := true
	for s in aud_slots:
		if bool(s.get("_hot")):
			cold = false
	_ok(hot == img_slots.size() and cold, "拖图的时候图片槽全亮（%d/%d）、声音槽不亮" % [hot, img_slots.size()])
	get_viewport().gui_cancel_drag()
	await get_tree().process_frame
	var still := 0
	for s in img_slots:
		if bool(s.get("_hot")):
			still += 1
	_ok(still == 0, "拖完灭掉")
	# 拖放：登记过的直接用
	var n0 := (p["assets"] as Dictionary).size()
	var P: Dictionary = eng.call("project")
	var slot = W.ImageSlot.new(eng, P["menu"], "title_image", "FE_P_PIC")
	_ok(bool(slot.call("_fe_can", Vector2.ZERO, data)), "图片槽收图")
	_ok(not bool(slot.call("_fe_can", Vector2.ZERO, {"fe_file": snd, "kind": "audio"})), "图片槽不收声音")
	slot.call("_fe_drop", Vector2.ZERO, data)
	_ok(String(P["menu"]["title_image"]) == _aid_of(P, "starter/menu/title_zh.png")
			and (P["assets"] as Dictionary).size() == n0, "拖登记过的图 -> 直接用那个 id、不多拷一份")
	# 拖作品文件夹里没登记的 -> 先导进来
	var mine := dir.path_join("my_pics/quit.png")
	slot.call("_fe_drop", Vector2.ZERO, {"fe_file": mine, "kind": "image"})
	var new_aid := String(P["menu"]["title_image"])
	_ok((P["assets"] as Dictionary).size() == n0 + 1 and FileAccess.file_exists(STORE.asset_abs(P, new_aid))
			and String(P["assets"][new_aid]["name"]) == "quit.png", "拖没登记的图 -> 拷进 assets/ 登记（%s）" % new_aid)
	slot.free()
	var aslot = W.AudioSlot.new(eng, P["audio"], "door", "FE_AUDIO_DOOR")
	aslot.call("_fe_drop", Vector2.ZERO, {"fe_file": snd, "kind": "audio"})
	_ok(String(P["audio"]["door"]) == _aid_of(P, "starter/sounds/door_close.ogg"), "声音槽收声音")
	aslot.free()
	var box = W.ImageSetBox.new(eng, P["menu"]["bg"], true, "")
	box.call("_fe_drop", Vector2.ZERO, {"fe_file": dir.path_join("assets/starter/menu/menu_bg.webp"), "kind": "image"})
	_ok((P["menu"]["bg"]["images"] as Array).size() == 1, "图集框收图 -> 加在最后")
	box.free()
	# 预览里「用在」那几条
	eng.call("show_file", dir.path_join("assets/starter/sounds/door_close.ogg"))
	await get_tree().process_frame
	var has_use := false
	for n in _walk(fv):
		if n is Button and String((n as Button).text).contains(tr("FE_TAB_SETTINGS")):
			has_use = true
	_ok(has_use, "声音预览里写着「用在第 6 步」")
	# 撤回 -> 预览收起（先记一步：上面几下拖放是直接调的槽，没经过页面的 mark_dirty）
	eng.call("hide_file")
	P["menu"]["music"] = _aid_of(P, "starter/sounds/menu_drone.ogg")
	eng.call("mark_dirty")
	await get_tree().create_timer(0.8).timeout
	eng.call("show_file", dir.path_join("assets/starter/sounds/door_close.ogg"))
	await get_tree().process_frame
	_ok(fs.visible, "（撤回之前预览开着）")
	eng.call("_history", false)
	await get_tree().process_frame
	_ok(not fs.visible, "撤回 -> 预览收起")
	eng.queue_free()
	await get_tree().process_frame
	_done_all = true


func _find(node: Dictionary, file: String) -> bool:
	for k in node.get("kids", []):
		if String(k["name"]) == file or (bool(k["dir"]) and _find(k, file)):
			return true
	return false


func _find_node(node: Dictionary, rel: String) -> Dictionary:
	if String(node["rel"]) == rel:
		return node
	for k in node.get("kids", []):
		if bool(k["dir"]):
			var r := _find_node(k, rel)
			if not r.is_empty():
				return r
	return {}


func _walk(root: Node) -> Array:
	var out: Array = [root]
	var i := 0
	while i < out.size():
		out.append_array((out[i] as Node).get_children())
		i += 1
	return out
