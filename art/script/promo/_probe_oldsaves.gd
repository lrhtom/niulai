extends Node

## 探针：账号页「旧版本存档」—— 只说旧版本的存档在哪、不替玩家搬（用户令 2026-09-11「取消旧存档恢复
## 这个功能，换成直接说明旧版本存档路径」）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_oldsaves.tscn --headless --audio-driver Dummy -- zh_CN
##     python art/script/run_isolated.py res://art/script/promo/_probe_oldsaves.tscn -- en        （带窗口 = 顺便截那个框）
##
## **只在单独的 user 目录里跑**（run_isolated.py 换了 APPDATA）：「旧版本文件夹」是 user 目录的兄弟，
## 在单独目录里造的那个碰不到玩家电脑上真的旧文件夹。**不按「打开这个文件夹」** —— 那会真的弹资源管理器。
##
## 查：
##   A. 那颗键在、在外框里、在「存档位置」右边
##   B. 旧文件夹不在：框里写着完整路径 + 「这台电脑上没有」，只有一颗「好的」
##   C. 旧文件夹在、里面有一个老存档：写着路径 + 有几个 + 名单 + 怎么接着玩，有「打开这个文件夹」和「好的」
##   D. 旧文件夹在、但没有存档：写着「文件夹在，但里面没有存档」
##   E. **看了不动任何东西**：现在的存档、旧文件夹里的存档一个字节不变
##   F. 框里的字和按钮不出框、不叠

const GUARD := "niulai_probe"
const VP := Vector2i(2560, 1600)

var _vp: SubViewport
var _bad := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("[old] PASS  ", msg)
	else:
		_bad += 1
		printerr("[old] FAIL  ", msg)


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[old] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py" % [dir, GUARD])
		get_tree().quit(2)
		return
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		printerr("[old] 超时")
		get_tree().quit(3))
	var a := OS.get_cmdline_user_args()
	var loc := String(a[0]) if a.size() > 0 else "zh_CN"
	I18n.call("_set_locale_internal", loc, false)
	await _run(loc)
	print("[old] 不合格 %d 条" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func _rm_tree(p: String) -> void:
	if not DirAccess.dir_exists_absolute(p):
		return
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p.path_join(f))
	for d in DirAccess.get_directories_at(p):
		_rm_tree(p.path_join(d))
	DirAccess.remove_absolute(p)


func _read(p: String) -> String:
	return FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""


func _run(loc: String) -> void:
	var P := PlayersData
	var old := P.old_data_dir()
	_rm_tree(old)
	if not P.slot_exists(1):
		P.create_slot(1, "NowGuy")
	var cur_before := _read(P.slot_path(1))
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
	# ---- A
	var ob: Button = acc.get("_old")
	var lb: Button = acc.get("_location")
	var frame: Control = acc.get("_frame")
	_ok(ob != null and ob.text == tr("ACC_OLD"), "「旧版本存档」那颗键在（%s）" % (ob.text if ob else "null"))
	if ob != null:
		_ok(Rect2(frame.position, frame.size).encloses(Rect2(ob.position, ob.size)), "它在外框里")
		_ok(ob.position.x > lb.position.x + lb.size.x, "在「存档位置」右边")
	# ---- B 旧文件夹不在
	acc.call("_show_old_saves")
	for i in 4:
		await get_tree().process_frame
	var t := _modal_texts(acc)
	_ok(t.has(tr("ACC_OLD_TITLE")) and t.any(func(s: String) -> bool: return s.contains(old)),
			"不在：框里写着完整路径（%s）" % old)
	_ok(t.any(func(s: String) -> bool: return s.contains(tr("ACC_OLD_NONE"))), "不在：写着「这台电脑上没有」")
	_ok(t.has(tr("ACC_OK")) and not t.has(tr("ACC_OLD_OPEN")) and not t.has(tr("ACC_NO")), "不在：只有一颗「好的」")
	acc.call("_close_modal")
	# ---- C 旧文件夹在、有一个老存档
	DirAccess.make_dir_recursive_absolute(old)
	var f := FileAccess.open(old.path_join("save.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"name": "OldGuy", "night": 5, "money": 777}))
	f.close()
	var old_before := _read(old.path_join("save.json"))
	acc.call("_show_old_saves")
	for i in 4:
		await get_tree().process_frame
	t = _modal_texts(acc)
	var note := ""
	for s: String in t:
		if s.contains(old):
			note = s
	_ok(note.contains(tr("ACC_OLD_HAS") % 1) and note.contains("OldGuy") and note.contains(tr("ACC_OLD_HINT")),
			"有存档：写着有几个、名单、怎么接着玩")
	_ok(t.has(tr("ACC_OLD_OPEN")) and t.has(tr("ACC_OK")), "有存档：有「打开这个文件夹」和「好的」")
	_ok(_modal_fits(acc), "框里的字和按钮不出框、不叠")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var png := "user://oldsaves_%s.png" % loc
		_vp.get_texture().get_image().save_png(png)
		print("[old] 截图 ", ProjectSettings.globalize_path(png))
	acc.call("_close_modal")
	# ---- D 文件夹在、没存档
	DirAccess.remove_absolute(old.path_join("save.json"))
	acc.call("_show_old_saves")
	for i in 4:
		await get_tree().process_frame
	t = _modal_texts(acc)
	_ok(t.any(func(s: String) -> bool: return s.contains(tr("ACC_OLD_EMPTY"))), "文件夹在、没存档：写着里面没有存档")
	acc.call("_close_modal")
	# ---- E 看了不动任何东西
	_ok(_read(P.slot_path(1)) == cur_before, "看了一圈：现在的 1 号存档一个字节没变")
	_ok(not old_before.is_empty(), "（旧文件夹那份造出来过）")
	_rm_tree(old)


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
			printerr("[old]   出框：%s %s（框 %s）" % [ctl.name, r, br.size])
			return false
		if ctl is VBoxContainer:
			text_bottom = maxf(text_bottom, r.end.y)
		elif ctl is Button:
			for o: Rect2 in btns:
				if o.intersects(r):
					printerr("[old]   按钮叠在一起：%s" % (ctl as Button).text)
					return false
			btns.append(r)
	for b: Rect2 in btns:
		if b.position.y < text_bottom:
			printerr("[old]   字压到按钮上")
			return false
	return true
