extends Node

## 探针：玩家自己挑存档放哪个文件夹（用户令 2026-09-11「玩家现在可以自定义存档储存位置」）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_saveloc.tscn --headless --audio-driver Dummy -- zh_CN
##     python art/script/run_isolated.py res://art/script/promo/_probe_saveloc.tscn -- en        （带窗口 = 顺便截那个框）
##
## **只在单独的 user 目录里跑**（run_isolated.py 换了 APPDATA）：它要真的搬存档、写指路条。
## 挑的「玩家文件夹」也建在单独目录里（user 目录旁边），跑完全部搬回默认位置、删掉。
##
## 查：
##   A. 默认：存档路径都在 user:// 里
##   B. 搬到一个空文件夹：文件全过去了、一个字节不差；原位置的删了；指路条写了；内存跟着换了；
##      备份里有一份；之后写盘写的是新位置
##   C. 重开游戏（重读指路条）还是新位置；文件夹用不了时这一局退回默认位置、记下来、指路条不改
##   D. 同一个文件夹换个写法（反斜杠 / 大小写）也认得出是同一个；存不进去的文件夹认得出
##   E. 那里已经有存档：move 拒绝（什么都不改）；use 改用那里的、原来的原地不动
##   F. 搬回默认位置：文件回到 user://、指路条删掉
##   G. 账号页：「存档位置」那颗键在；框里写着现在的位置；用自己文件夹时多一颗「恢复默认位置」；
##      走一遍「搬过去」按钮 -> 真搬了、弹「存档现在放在」；指路条指着不在的文件夹时一打开就提醒

const GUARD := "niulai_probe"
const VP := Vector2i(2560, 1600)

var _vp: SubViewport
var _bad := 0
var P: Node


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("[loc] PASS  ", msg)
	else:
		_bad += 1
		printerr("[loc] FAIL  ", msg)


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[loc] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py" % [dir, GUARD])
		get_tree().quit(2)
		return
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("[loc] 超时")
		get_tree().quit(3))
	P = PlayersData
	var a := OS.get_cmdline_user_args()
	var loc := String(a[0]) if a.size() > 0 else "zh_CN"
	I18n.call("_set_locale_internal", loc, false)
	var base := OS.get_user_data_dir().get_base_dir()
	var x := base.path_join("loc_probe_x")
	var y := base.path_join("loc_probe_y")
	var z := base.path_join("loc_probe_z")
	_reset_all([x, y, z])
	_part_a()
	_part_b(x)
	_part_c(x)
	_part_d(x)
	_part_e(x, y)
	_part_f(y)
	await _part_g(z, x, loc)
	_reset_all([x, y, z])
	print("[loc] 不合格 %d 条" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


func _rm_tree(p: String) -> void:
	if not DirAccess.dir_exists_absolute(p):
		return
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p.path_join(f))
	for d in DirAccess.get_directories_at(p):
		_rm_tree(p.path_join(d))
	DirAccess.remove_absolute(p)


func _put(path: String, txt: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(txt)
	f.close()


func _read(p: String) -> String:
	return FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""


## 清场：回到默认位置、删掉默认位置里的存档、指路条、两个玩家文件夹、备份
func _reset_all(dirs: Array) -> void:
	if FileAccess.file_exists(P.SAVE_DIR_CFG):
		DirAccess.remove_absolute(_abs(P.SAVE_DIR_CFG))
	P.call("_load_save_root")
	for i in range(1, P.SLOTS + 1):
		for f: String in P.slot_files(i) + [P.face_file(i), P.wall_file(i)]:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(_abs(f))
	if FileAccess.file_exists(P.account_cfg()):
		DirAccess.remove_absolute(_abs(P.account_cfg()))
	for d in dirs:
		_rm_tree(String(d))
	_rm_tree(_abs(P.BACKUP_DIR))
	P.slot = 1
	P.load_data()


func _part_a() -> void:
	print("[loc] --- A. 默认位置 ---")
	_ok(P.uses_default_dir(), "一开始用的是默认位置")
	_ok(P.slot_path(1) == "user://save.json" and P.slot_path(3) == "user://save_3.json"
			and P.account_cfg() == "user://account.cfg" and P.face_file(2) == "user://os_face_2.png",
			"存档路径都在 user:// 里（%s / %s）" % [P.slot_path(1), P.account_cfg()])
	_ok(P.current_dir() == OS.get_user_data_dir().replace("\\", "/").rstrip("/"),
			"current_dir() 就是 user 目录（%s）" % P.current_dir())


func _part_b(x: String) -> void:
	print("[loc] --- B. 搬到一个空文件夹 ---")
	P.create_slot(1, "Alpha")
	P.set_v("night", 4)
	_put(P.face_file(1), "ALPHA-FACE")
	P.create_slot(2, "Beta")
	P.set_v("night", 8)
	var before := {}
	for f: String in ["user://save.json", "user://save_2.json", "user://account.cfg", "user://os_face.png"]:
		before[f.get_file()] = _read(f)
	var info: Dictionary = P.inspect_save_dir(x)
	_ok(String(info["err"]).is_empty() and (info["saves"] as Array).is_empty(), "那个文件夹能用、里面没存档")
	var err: String = P.move_save_dir(x)
	_ok(err.is_empty(), "move_save_dir() 成了（%s）" % err)
	var same := true
	for k: String in before:
		if _read(x.path_join(k)) != String(before[k]):
			same = false
			printerr("[loc]   %s 不一样" % k)
	_ok(same, "四个文件都在新位置、一个字节不差")
	_ok(not FileAccess.file_exists("user://save.json") and not FileAccess.file_exists("user://save_2.json")
			and not FileAccess.file_exists("user://os_face.png") and not FileAccess.file_exists("user://account.cfg"),
			"原位置的删了（只留一份，搬回来不会撞上过期的）")
	var cf := ConfigFile.new()
	_ok(cf.load(P.SAVE_DIR_CFG) == OK and String(cf.get_value("save", "dir", "")) == x.replace("\\", "/"),
			"指路条写的是新位置（%s）" % cf.get_value("save", "dir", ""))
	_ok(not P.uses_default_dir() and P.current_dir() == x.replace("\\", "/"), "现在用的是新位置（%s）" % P.current_dir())
	_ok(P.slot == 2 and P.player_name() == "Beta", "当前号和内存跟着换过去了（%d 号 %s）" % [P.slot, P.player_name()])
	var bdirs := DirAccess.get_directories_at(_abs(P.BACKUP_DIR))
	_ok(bdirs.size() == 1 and String(bdirs[0]).ends_with("-move")
			and FileAccess.file_exists(_abs(P.BACKUP_DIR).path_join(bdirs[0]).path_join("save.json")),
			"备份里有一份（%s）" % [bdirs])
	P.set_v("money", 4321)
	_ok(_read(x.path_join("save_2.json")).contains("4321") and not FileAccess.file_exists("user://save_2.json"),
			"之后写盘写的是新位置")


func _part_c(x: String) -> void:
	print("[loc] --- C. 重开游戏 / 文件夹用不了 ---")
	P.call("_load_save_root")
	_ok(P.current_dir() == x.replace("\\", "/") and P.save_dir_missing.is_empty(), "重读指路条：还是新位置")
	var moved := x + "_away"
	DirAccess.rename_absolute(x, moved)
	P.call("_load_save_root")
	_ok(P.uses_default_dir() and P.save_dir_missing == x.replace("\\", "/"),
			"文件夹不在了：这一局用默认位置，记着那个文件夹（%s）" % P.save_dir_missing)
	_ok(not DirAccess.dir_exists_absolute(x), "不会自己建一个空文件夹顶上（那样看着就是存档全没了）")
	var cf := ConfigFile.new()
	cf.load(P.SAVE_DIR_CFG)
	_ok(String(cf.get_value("save", "dir", "")) == x.replace("\\", "/"), "指路条没改（盘插回来就又好了）")
	DirAccess.rename_absolute(moved, x)
	P.call("_load_save_root")
	P.slot = P.call("_read_current_slot")
	P.load_data()
	_ok(P.current_dir() == x.replace("\\", "/") and P.player_name() == "Beta", "文件夹回来了：又是新位置、又是 Beta")


func _part_d(x: String) -> void:
	print("[loc] --- D. 同一个文件夹换个写法 / 存不进去 ---")
	var alt := x.replace("/", "\\").to_upper()
	_ok(String(P.inspect_save_dir(alt)["err"]) == "ACC_LOC_SAME", "反斜杠 + 大写也认得出是同一个（%s）" % alt)
	_ok(String(P.inspect_save_dir(x)["err"]) == "ACC_LOC_SAME", "原样再挑一次：就是现在这儿")
	var bad := x.path_join("save.json").path_join("sub")
	_ok(String(P.inspect_save_dir(bad)["err"]) == "ACC_LOC_BAD", "文件底下的「文件夹」认得出存不进去")


func _part_e(x: String, y: String) -> void:
	print("[loc] --- E. 那里已经有存档 ---")
	DirAccess.make_dir_recursive_absolute(y)
	_put(y.path_join("save.json"), JSON.stringify({"name": "OtherPC", "night": 12}))
	var x_before := _info_of(x.path_join("save_2.json"))
	var info: Dictionary = P.inspect_save_dir(y)
	_ok((info["saves"] as Array).size() == 1 and String((info["saves"] as Array)[0]["name"]) == "OtherPC",
			"看得见那里已经有 OtherPC")
	_ok(P.move_save_dir(y) == "ACC_LOC_HAS" and P.current_dir() == x.replace("\\", "/")
			and _read(y.path_join("save.json")).contains("OtherPC"), "move 拒绝盖掉那边的，什么都没改")
	_ok(String(P.use_save_dir(y)).is_empty() and P.current_dir() == y.replace("\\", "/")
			and P.player_name() == "OtherPC", "use 改用那里的（%s）" % P.player_name())
	_ok(_info_of(x.path_join("save_2.json")) == x_before, "原来那个文件夹的存档原地没动（%s）" % x_before)


## 存档里跟人有关的那几项（名字 / 夜 / 钱）。**不比字节**：换位置之前会先把当前号存一次盘，
## 读回来的数字是 8.0、写出去就是 "8.0"，内容一样字节不一样
func _info_of(path: String) -> String:
	var j := JSON.new()
	if j.parse(_read(path)) != OK or not (j.data is Dictionary):
		return ""
	var d: Dictionary = j.data
	return "%s/%d/%d" % [d.get("name", ""), int(d.get("night", 0)), int(d.get("money", 0))]


func _part_f(y: String) -> void:
	print("[loc] --- F. 搬回默认位置 ---")
	var info: Dictionary = P.inspect_save_dir("")
	_ok(String(info["err"]).is_empty() and (info["saves"] as Array).is_empty(), "默认位置现在是空的，可以搬回去")
	_ok(String(P.move_save_dir("")).is_empty(), "move_save_dir(\"\") 成了")
	_ok(P.uses_default_dir() and not FileAccess.file_exists(P.SAVE_DIR_CFG), "用回默认位置、指路条删了")
	_ok(_read("user://save.json").contains("OtherPC") and not FileAccess.file_exists(y.path_join("save.json")),
			"存档回到 user://，那个文件夹里的搬走了")


## z = 空文件夹（走「搬过去」）；x = 里面有存档的文件夹（走「改用那里的」）
func _part_g(z: String, x: String, loc: String) -> void:
	print("[loc] --- G. 账号页 ---")
	_vp = SubViewport.new()
	_vp.size = VP
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = true
	add_child(_vp)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08)
	bg.size = Vector2(VP)
	_vp.add_child(bg)
	var acc: CanvasLayer = load("res://code/gate_accounts.gd").new()
	_vp.add_child(acc)
	for i in 30:
		await get_tree().process_frame
	var lb: Button = acc.get("_location")
	var mb: Button = acc.get("_old")
	var back: Button = acc.get("_back")
	_ok(lb != null and lb.visible and lb.text == tr("ACC_LOC"), "「存档位置」那颗键在")
	if lb != null:
		_ok(lb.position.x > back.position.x + back.size.x and lb.position.x + lb.size.x < mb.position.x,
				"在「返回」和「旧版本存档」中间")
	# 用的是默认位置：框里写着默认位置的路径，没有「恢复默认位置」
	acc.call("_ask_location")
	for i in 4:
		await get_tree().process_frame
	var t := _modal_texts(acc)
	_ok(t.has(tr("ACC_LOC_TITLE")) and t.any(func(s: String) -> bool: return s.contains(P.current_dir())),
			"框里写着现在的位置")
	_ok(t.has(tr("ACC_LOC_PICK")) and not t.has(tr("ACC_LOC_RESET")), "默认位置时没有「恢复默认位置」")
	acc.call("_close_modal")
	# 挑一个有存档的文件夹：问的是「改用那里的」，不是「搬过去」
	acc.call("_try_location", x)
	for i in 4:
		await get_tree().process_frame
	t = _modal_texts(acc)
	_ok(t.has(tr("ACC_LOC_HAS")) and t.has(tr("ACC_LOC_USE_YES")) and not t.has(tr("ACC_LOC_MOVE_YES")),
			"有存档的文件夹：问「改用那里的」，不给「搬过去」")
	acc.call("_close_modal")
	# 走一遍「搬过去」：挑 z（空的）-> 确认框 -> 按确认键 -> 真搬了 + 提示
	acc.call("_try_location", z)
	for i in 4:
		await get_tree().process_frame
	t = _modal_texts(acc)
	_ok(t.has(tr("ACC_LOC_MOVE_ASK")) and t.has(tr("ACC_LOC_MOVE_YES")), "空文件夹：问「把存档搬到这个文件夹？」")
	_ok(_modal_fits(acc), "那个框里的字和按钮不出框、不叠")
	_press(acc, tr("ACC_LOC_MOVE_YES"))
	for i in 6:
		await get_tree().process_frame
	t = _modal_texts(acc)
	_ok(P.current_dir() == z.replace("\\", "/") and t.has(tr("ACC_LOC_DONE")), "按下去真搬了，弹「存档现在放在」")
	acc.call("_close_modal")
	# 用自己的文件夹时：多一颗「恢复默认位置」
	acc.call("_ask_location")
	for i in 4:
		await get_tree().process_frame
	t = _modal_texts(acc)
	_ok(t.has(tr("ACC_LOC_RESET")) and t.any(func(s2: String) -> bool: return s2.contains(tr("ACC_LOC_IS_CUSTOM"))),
			"自己的文件夹时多一颗「恢复默认位置」、写着是自己选的")
	_ok(_modal_fits(acc), "三颗键的那个框也不出框、不叠")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var png := "user://saveloc_%s.png" % loc
		_vp.get_texture().get_image().save_png(png)
		print("[loc] 截图 ", _abs(png))
	_press(acc, tr("ACC_LOC_RESET"))
	for i in 6:
		await get_tree().process_frame
	t = _modal_texts(acc)
	_ok(t.has(tr("ACC_LOC_BACK_ASK")), "按「恢复默认位置」：问「把存档搬回默认位置？」")
	_press(acc, tr("ACC_LOC_MOVE_YES"))
	for i in 6:
		await get_tree().process_frame
	_ok(P.uses_default_dir(), "搬回默认位置了")
	acc.call("_close_modal")
	acc.queue_free()
	await get_tree().process_frame
	# 指路条指着一个不在的文件夹：账号页一打开就提醒
	var cf := ConfigFile.new()
	cf.set_value("save", "dir", x.path_join("gone"))
	cf.save(P.SAVE_DIR_CFG)
	P.call("_load_save_root")
	var acc2: CanvasLayer = load("res://code/gate_accounts.gd").new()
	_vp.add_child(acc2)
	for i in 30:
		await get_tree().process_frame
	t = _modal_texts(acc2)
	_ok(t.has(tr("ACC_LOC_MISSING_TITLE")), "文件夹不在：账号页一打开就弹「找不到存档文件夹」")
	acc2.call("_close_modal")
	acc2.queue_free()
	DirAccess.remove_absolute(_abs(P.SAVE_DIR_CFG))
	P.call("_load_save_root")


func _press(acc: Node, label: String) -> void:
	var m: Node = acc.get("_modal")
	if m == null:
		printerr("[loc]   没有弹框，按不了「%s」" % label)
		return
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).text == label:
			(n as Button).pressed.emit()
			return
		stack.append_array(n.get_children())
	printerr("[loc]   弹框里没有「%s」" % label)


func _modal_texts(acc: Node) -> Array:
	var out: Array = []
	var m: Node = acc.get("_modal")
	if m == null:
		return out
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label or n is Button:
			out.append(String(n.get("text")))
		stack.append_array(n.get_children())
	return out


## 弹框里的每一件都在框里，字的底边不压到按钮，按钮之间不重叠
func _modal_fits(acc: Node) -> bool:
	var m: Node = acc.get("_modal")
	if m == null:
		return false
	var box := m.get_node_or_null(^"box") as Control
	if box == null:
		return false
	var br := Rect2(Vector2.ZERO, box.size)
	var text_bottom := 0.0
	var btns: Array[Rect2] = []
	for c in box.get_children():
		var ctl := c as Control
		if ctl == null or ctl is Panel:
			continue
		var r := Rect2(ctl.position, ctl.get_combined_minimum_size().max(ctl.size))
		if not br.encloses(r):
			printerr("[loc]   出框：%s %s（框 %s）" % [ctl.name, r, br.size])
			return false
		if ctl is VBoxContainer:
			text_bottom = maxf(text_bottom, r.end.y)
		elif ctl is Button:
			for o: Rect2 in btns:
				if o.intersects(r):
					printerr("[loc]   按钮叠在一起：%s" % (ctl as Button).text)
					return false
			btns.append(r)
	for b: Rect2 in btns:
		if b.position.y < text_bottom:
			printerr("[loc]   字压到按钮上")
			return false
	return true
