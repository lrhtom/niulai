extends Node

## 探针：账号页**五个存档位**一屏放得下（用户令 2026-09-11「存档现在最多可以有 5 个」）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_acc5.tscn --headless --audio-driver Dummy -- zh_CN
##     python art/script/run_isolated.py res://art/script/promo/_probe_acc5.tscn -- en        （带窗口 = 顺便截图）
##
## **只在单独的 user 目录里跑**（run_isolated.py 换了 APPDATA）：它要往五个位上写存档。
## 路径里没有 `/niulai_probe/` 这一段就拒绝跑 —— 那就是玩家的真存档目录。
##
## 摆的是最难排的情况：
##
##     1 号  最长的中文名（16 个字）+ 三个结局 + 服刑中
##     2 号  最宽的英文名（16 个 W）+ 第 20 夜 + 9999999 + 经理     <- 当前号（亮框）
##     3 号  普通
##     4 号  空位
##     5 号  坏档（读不出来的 json）
##
## 查（全部按**摆完之后的实际矩形**量，账号页放在 2560x1600 的 SubViewport 里）：
##
##   · 五张卡都在，外框整个在屏幕里
##   · 卡片之间不重叠
##   · 每一段字都在自己那张卡里，**不压到右边的按钮**
##   · 名字 / 摘要 / 「服刑中」没被切（结局那一段最后一道是切尾巴，切了只报出来）

const GUARD := "niulai_probe"
const VP := Vector2i(2560, 1600)

var _vp: SubViewport
var _bad := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("[acc5] PASS  ", msg)
	else:
		_bad += 1
		printerr("[acc5] FAIL  ", msg)


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[acc5] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py" % [dir, GUARD])
		get_tree().quit(2)
		return
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		printerr("[acc5] 超时")
		get_tree().quit(3))
	var a := OS.get_cmdline_user_args()
	var loc := String(a[0]) if a.size() > 0 else "zh_CN"
	I18n.call("_set_locale_internal", loc, false)
	_seed()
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
	for i in 30:                      # 淡入 0.22 秒 + 排版
		await get_tree().process_frame
	_check(acc)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var png := "user://acc5_%s.png" % loc
		_vp.get_texture().get_image().save_png(png)
		print("[acc5] 截图 ", ProjectSettings.globalize_path(png))
	print("[acc5] 不合格 %d 条" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


## 往五个位上摆最难排的那几种（先清场：单独目录里可能留着上一次的）
func _seed() -> void:
	for i in range(1, PlayersData.SLOTS + 1):
		for f: String in PlayersData.slot_files(i):
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	_ok(PlayersData.SLOTS == 5, "存档位是 5 个（PlayersData.SLOTS = %d）" % PlayersData.SLOTS)
	PlayersData.create_slot(1, "牛来科技的夜班保安队长张三丰先生")
	PlayersData.set_v("night", 6)
	PlayersData.set_v("money", 123456)
	PlayersData.set_v("rank", PlayersData.Rank.BOSS)
	PlayersData.set_v("endings", ["boss", "boom", "missing"])
	PlayersData.set_v("jailed", true)
	PlayersData.save_data()
	PlayersData.create_slot(2, "WWWWWWWWWWWWWWWW")
	PlayersData.set_v("night", 20)
	PlayersData.set_v("money", 9999999)
	PlayersData.set_v("rank", PlayersData.Rank.MANAGER)
	PlayersData.save_data()
	PlayersData.create_slot(3, "Tom")
	PlayersData.set_v("night", 3)
	PlayersData.set_v("money", 850)
	PlayersData.save_data()
	# 5 号坏档：文件在、但不是 json
	var f := FileAccess.open(PlayersData.slot_path(5), FileAccess.WRITE)
	f.store_string("{ this is not json")
	f.close()
	PlayersData.use_slot(2)
	var info: Array = PlayersData.slot_list()
	_ok(info.size() == 5, "slot_list() 给出 5 个位")
	_ok(bool(info[3]["exists"]) == false, "4 号是空位")
	_ok(bool(info[4].get("broken", false)), "5 号认得出是坏档")


func _check(acc: CanvasLayer) -> void:
	var frame: Control = acc.get("_frame")
	var cards: Array = acc.get("_cards")
	var card_h: float = acc.get("CARD_H")
	var fr := Rect2(frame.position, frame.size)
	print("[acc5] 外框 %s（屏幕 %s）" % [fr, VP])
	_ok(Rect2(Vector2.ZERO, Vector2(VP)).encloses(fr), "外框整个在屏幕里")
	_ok(cards.size() == 5, "五张卡都在（%d）" % cards.size())
	var prev_end := -INF
	for card: Control in cards:
		var n := int(card.get_meta(&"slot"))
		var cr := Rect2(card.position, Vector2(card.size.x, card_h))
		_ok(fr.encloses(cr), "%d 号卡在外框里" % n)
		_ok(cr.position.y >= prev_end, "%d 号卡不压上一张" % n)
		prev_end = cr.end.y
		var btn_x := INF
		for c in card.get_children():
			var b := c as Button
			if b != null and b.has_meta(&"role"):
				btn_x = minf(btn_x, b.position.x)
		for c in card.get_children():
			var l := c as Label
			if l == null or not l.has_meta(&"role"):
				continue
			var role := String(l.get_meta(&"role"))
			var lr := Rect2(l.position, l.size)
			var fs := l.get_theme_font_size(&"font_size")
			print("[acc5]   %d 号 %-7s 字号 %3d  %s%s  「%s」" % [n, role, fs, lr,
					"  (切了尾巴)" if l.clip_text else "", l.text])
			_ok(lr.position.y >= 0.0 and lr.end.y <= card_h, "%d 号 %s 上下都在卡里" % [n, role])
			_ok(lr.position.x >= 0.0 and lr.end.x <= btn_x - 8.0,
					"%d 号 %s 不压按钮（右边 %.0f，按钮从 %.0f 开始）" % [n, role, lr.end.x, btn_x])
			if role == "name" or role == "meta" or role == "jail":
				_ok(not l.clip_text, "%d 号 %s 没被切" % [n, role])
		if n == 1:
			_ok(_has_role(card, "jail"), "1 号（服刑中）第一行有「服刑中」")


func _has_role(card: Control, role: String) -> bool:
	for c in card.get_children():
		if c is Control and String((c as Control).get_meta(&"role", "")) == role:
			return true
	return false
