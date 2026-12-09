extends Node2D

## 探针：主菜单 `gate.tscn` 的开场四拍 + 账号页，逐张截图。
##
##     Godot --path <项目> --resolution 1280x800 --position 0,0 \
##           res://art/script/promo/_probe_gate.tscn
##
## 图落在 `user://gate_shot_*.png`（目录名是**项目名**不是工程文件夹名，
## 见 memory/godot-verify-loop）。
##
## **必须带窗口跑**：headless 是 dummy 渲染器，截出来是空的。
##
## ## 这个探针**不碰存档**
##
## 它只把账号页 `new()` 出来看一眼版面，**一颗按钮都不点** ——
## 账号页上的按钮会真的建号/删号/切号，那是用户的数据
## （memory/probe-viewport-eats-clicks 那次就是这么把赏金领掉的）。
## 同理没有开 `handle_input_locally`：这里根本不喂输入事件。

const SCENE := "res://gate.tscn"

var _gate: Node


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(60.0).timeout.connect(func() -> void:
			print("[probe] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	# `-- en` / `-- zh` 强制一门语言。**字形错误只在英文下看得见**
	# （term5x7 只有 69 个字形，中文走 cjk.ttf 什么都画得出来），
	# 所以验收版面一定要两门都拍一遍。
	for a in OS.get_cmdline_user_args():
		if a == "en" or a == "zh":
			I18n.set_locale("en" if a == "en" else "zh_CN")
	_gate = (load(SCENE) as PackedScene).instantiate()
	add_child(_gate)
	# 开场时间轴（gate.gd）：1.30 淡入 -> 0.55 停 -> 1.40 平移 -> 0.70 菜单
	# 各拍中间取一张，收尾多等一拍确保 tween 走完。
	await _shot("01_black", 0.35)
	await _shot("02_title_center", 1.35)
	await _shot("03_moving", 2.45)
	await _shot("04_menu_in", 3.55)
	await _shot("05_done", 1.20)
	_report()
	# 账号页：**只建出来看版面，不点任何按钮**（见文件头）
	_gate.call("_open_accounts")
	await _shot("06_accounts", 0.60)
	# **再画一遍**：`refresh()` 第二次跑才会暴露"旧卡片没当场摘出树"那个 bug
	# （点卡片/新建/删除之后走的就是这条路）。第一次永远是好的，
	# 所以只拍开场那一张等于没测。**不调 `_on_card`** —— 那个会真的写盘换账号。
	var acc: Node = _gate.get("_acc")
	if acc != null:
		acc.call("refresh")
		acc.call("refresh")
	await _shot("06b_accounts_refreshed", 0.35)
	# 取名弹框：看输入框的皮和光标提示（不按「创建」，不会建号）
	if acc != null:
		acc.call("_ask_new", 2)
	await _shot("06c_name_input", 0.45)
	# 输入指针提示这三样**截图里看不出来**（自定义光标是 OS 层的，
	# 截图里永远没有光标；caret 又在闪）—— 只能读属性。
	var ed: LineEdit = acc.get("_name_edit") if acc != null else null
	if ed != null:
		print("[probe] 输入框  IBEAM=%s  闪烁=%s  有焦点=%s  字体=%s"
				% [ed.mouse_default_cursor_shape == Control.CURSOR_IBEAM,
				   ed.caret_blink, ed.has_focus(),
				   "cjk" if ed.get_theme_font("font") == I18n.cjk_font() else "?"])
	print("[probe] 光标表里有 IBEAM：%s（共 %d 个形状）"
			% [Global.CURSORS.has(Input.CURSOR_IBEAM), Global.CURSORS.size()])
	if acc != null:
		acc.call("_close_modal")
	# 删除确认框：英文那句最长，最容易顶出框（2026-09-08 用户截图报的就是它）
	if acc != null:
		acc.call("_ask_del", 1)
	await _shot("06d_del_confirm", 0.45)
	if acc != null:
		acc.call("_close_modal")
	_gate.call("_on_accounts_closed")
	# 设置面板：从左边滑进来，等滑完再拍
	_gate.call("_open_settings")
	await _shot("07_settings", 0.60)
	_gate.call("_on_settings_closed")
	# 辞职确认框
	_gate.call("_ask_quit")
	await _shot("08_quit_ask", 0.40)
	_gate.call("_close_quit_ask")

	# ---- 转场黑幕要**盖得住账号页**（layer 30 vs 20）
	#
	# 不调 `_pick()` —— 那个会 `PlayersData.use_slot()` 真的写盘、换账号，
	# 而这是用户的数据（memory/probe-deleted-user-save）。
	# 这里只把黑幕半开着，看它压在卡片上面还是下面 —— 层级对不对，看一眼就知道。
	_gate.call("_open_accounts")
	await get_tree().create_timer(0.5).timeout
	var tr := _gate.get("_trans") as ColorRect
	if tr != null:
		tr.visible = true
		tr.color.a = 0.55
	await _shot("09_trans_over_accounts", 0.20)
	get_tree().quit()


func _shot(nm: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://gate_shot_%s_%s.png" % [I18n.current_locale(), nm])
	print("[probe] shot %s" % nm)


## 把关键控件的位置打出来 —— 图上看不出"标题到底落在左上角没有"，
## 数字能。顺便验一下底图有没有被撑到盖满视口。
func _report() -> void:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var ui := _gate.get_node_or_null(^"ui")
	var bg := _gate.get_node_or_null(^"bg") as Sprite2D
	print("[probe] viewport %s" % vp)
	if bg != null and bg.texture != null:
		var cover: Vector2 = Vector2(bg.texture.get_size()) * bg.scale
		print("[probe] bg scale %.4f  cover %s  (>= viewport? %s)"
				% [bg.scale.x, cover, cover.x >= vp.x and cover.y >= vp.y])
	if ui == null:
		return
	var root := ui.get_child(0) as Control
	for nm: String in ["title", "menu"]:
		var c := root.get_node_or_null(NodePath(nm)) as Control
		if c != null:
			print("[probe] %-6s pos %s  size %s  alpha %.2f"
					% [nm, c.position, c.size, c.modulate.a])
	for c2 in root.get_children():
		var l := c2 as Label
		if l != null:
			print("[probe] label '%s' pos %s size %s"
					% [l.text, l.position, l.size])
