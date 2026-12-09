extends Node

## 制作引擎**重置版面之后**的无人值守回归（2026-09-08）。
##
##     Godot --path . --windowed --resolution 900x600 --audio-driver Dummy ##           art/script/promo/_probe_engine_ui.tscn
##
## 退出码 0 = 全过。查的九条都是**截图看不出来**或者**看出来也说不清**的：
##
##   1. 第 6 步「常用在外，高级折叠」：折叠组 7 个、默认全收着、点一下能开
##   2. 第 3 步五夜按钮 5 颗，点第 4 颗真的切到第 4 夜
##      （上一版这个列表在层级树里，重置时差点整个丢掉）
##   3. 第 5 步玩偶按钮跟 toy_order 一样多
##   4. **地图常驻**：切到第 1 步它照样在、照样有尺寸（用户令的那一条）
##   5. 点地图上的保安室 = 跳到第 4 步并选中它
##   6. 左右两列**拖得到没有**（用户令 2026-09-11「移到底直到消失，但是窄到一定程度
##      里面的元素宽度直接固定」）：拖窄一半时里面那一列钉在原来的最小宽、被壳子切掉；
##      拖到底整列没了、分隔条上的抓手常亮；拖回来一切照旧。**中间工作区照样挤不没**。
##   7. **不是玩家亲手拖窄的列不许切着**：存的宽是按中文量的，换成英文字变宽了，
##      步骤列要自己撑开（2026-09-11 走查截图里「1 OPENING」被切成 OPENINC 抓出来的）；
##      玩家亲手拖窄的那一列，换语言也照样窄着。
##
## **要带窗口跑**：headless 下根视口是 64x64，量出来的宽全是错的
## （memory/godot-verify-loop 第 1 条）。

const SCENE := "res://fnaf_engine.tscn"
const MODEL := preload("res://code/engine/eng_model.gd")
## 探针自己那份示例工程（engine_probe.tscn -- demo 建的）。**不碰玩家的项目。**
const SAMPLE := "user://fnaf_engine/_probe_sample"


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func(): printerr("[chk] 超时"); get_tree().quit(3))
	var vp := SubViewport.new()
	vp.size = Vector2i(2560, 1600)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = true
	add_child(vp)
	var eng: Node = (load(SCENE) as PackedScene).instantiate()
	vp.add_child(eng)
	for i in 40:
		await get_tree().process_frame
	var dir := SAMPLE
	eng.call("_load", dir)
	for i in 20:
		await get_tree().process_frame
	var bad := 0

	# ---- 第 6 步
	eng.call("_show_page", "settings")
	for i in 20:
		await get_tree().process_frame
	var sp: Node = eng.call("page", "settings")
	var form: Node = sp.get("_form")
	var folds := 0
	var opened := 0
	var kids := form.get_children()
	for i in kids.size():
		var n: Node = kids[i]
		if n is Button and n.has_meta(&"fold"):
			folds += 1
			var box: Node = kids[i + 1] if i + 1 < kids.size() else null
			if box is VBoxContainer and (box as VBoxContainer).visible:
				opened += 1
			elif not (box is VBoxContainer):
				printerr("[chk] 折叠按钮后面不是盒子: ", n.get_meta(&"i18n_key"))
				bad += 1
	# 10 组：2026-09-12 加了「时间怎么显示」「电量怎么显示」两组（原来 7），同一天又加了「背景音乐」
	print("[chk] 折叠组 %d 个，默认展开 %d 个（应该 10 / 0）" % [folds, opened])
	if folds != 10 or opened != 0:
		bad += 1
	# ---- 声音 / 背景音乐（用户令 2026-09-12「自定义点击或者交互效果音效 以及背景音乐」）：
	# 槽建出来了、**槽手上攥着的就是项目里那张表**（攥着一份副本的话，拖进去的声音存不下来，
	# 截图上看着好好的）。第 3 夜那个槽的名字里要真有个 3（label_arg 没填就是「第 %d 夜」原样）
	var PS: Dictionary = eng.call("project")
	var n_sfx := 0
	var n_bgm := 0
	var old_menu_slot := false
	var n3_ok := false
	var wired := true
	for nd in _walk_nodes(form):
		var lk2: Variant = nd.get("label_key")
		if not (lk2 is String) or nd.get("holder") == null:
			continue
		var key2 := String(lk2)
		if key2 == "FE_AUDIO_MENU_MUSIC":
			old_menu_slot = true
		elif key2.begins_with("FE_AUDIO_"):
			n_sfx += 1
			wired = wired and is_same(nd.get("holder"), PS["audio"])
		elif key2.begins_with("FE_BGM_"):
			n_bgm += 1
			wired = wired and is_same(nd.get("holder"), PS["bgm"])
			if String(nd.get("key")) == "night_3":
				n3_ok = (nd.get("_name") as Label).text.contains("3")
		elif key2 == "FE_MENU_MUSIC":
			n_bgm += 1
			wired = wired and is_same(nd.get("holder"), PS["menu"])
	print("[chk] 音效槽 %d（要 %d）、背景音乐槽 %d（要 13）、老的菜单音乐槽 %s、第 3 夜那格写着 3 %s、槽接的是项目本体 %s" % [
			n_sfx, MODEL.AUDIO_SLOTS.size(), n_bgm, old_menu_slot, n3_ok, wired])
	if n_sfx != MODEL.AUDIO_SLOTS.size() or n_bgm != 13 or old_menu_slot or not n3_ok or not wired:
		bad += 1
	# 展开一组再收回去
	for n in kids:
		if n is Button and n.has_meta(&"fold"):
			(n as Button).pressed.emit()
			break
	await get_tree().process_frame
	var now_open := 0
	for i in form.get_children().size():
		var n: Node = form.get_children()[i]
		if n is VBoxContainer and (n as VBoxContainer).visible:
			now_open += 1
	print("[chk] 点一下之后展开 %d 组（应该 1）" % now_open)
	if now_open != 1:
		bad += 1

	# ---- 监控那一组新加的两行（用户令 2026-09-12「添加监控上下翻动触发条件」）：
	# 行在不在 + **拨一下真的写回项目** —— 只建出来不接线的话，选了没反应，截图也看不出来
	var flip_row: Node = null
	var key_row: Node = null
	for nd in _walk_nodes(form):
		if not nd.has_meta(&"i18n_key"):
			continue
		var mk := String(nd.get_meta(&"i18n_key"))
		if mk == "FE_S_FLIP_BY":
			flip_row = nd
		elif mk == "FE_S_FLIP_KEY":
			key_row = nd
	print("[chk] 监控翻动两行：怎么翻 %s，键盘 %s" % [flip_row != null, key_row != null])
	if flip_row == null or key_row == null:
		bad += 1
	else:
		var cam: Dictionary = (eng.call("project") as Dictionary)["camera"]
		var cyc: Node = flip_row.get_child(1)
		var modes: Array = MODEL.FLIP_BYS
		for i in modes.size():
			cyc.call("_shift", 1)
			await get_tree().process_frame
			var want := String(modes[(i + 1) % modes.size()])
			if String(cam["flip_by"]) != want:
				printerr("[chk] 拨到第 %d 下应该是 %s，项目里是 %s" % [i + 1, want, cam["flip_by"]])
				bad += 1
		if String(cam["flip_by"]) != "click":
			printerr("[chk] 拨一圈没回到 click：%s" % cam["flip_by"])
			bad += 1
		var tog: Button = key_row.get_child(1) as Button
		var was: bool = bool(cam["flip_key"])
		tog.pressed.emit()
		await get_tree().process_frame
		if bool(cam["flip_key"]) == was:
			printerr("[chk] 键盘那颗开关没写回项目")
			bad += 1
		tog.pressed.emit()          # 拨回去，别把示例工程改了
		await get_tree().process_frame

	# ---- 时间 / 电量「画字还是画图」那两组（用户令 2026-09-12）：
	# 四个「怎么显示」+ 三个字体槽 + 每个整点一个图槽 + 每档耗电一个图槽，
	# 而且**拨一下真的写回项目**
	var mode_rows: Array[Node] = []
	var look_slots := {"FE_S_HOUR_PIC": 0, "FE_S_LOOK_BAR_N": 0, "FE_S_LOOK_PIC": 0, "FE_S_LOOK_FONT": 0}
	for nd in _walk_nodes(form):
		if nd.has_meta(&"i18n_key") and String(nd.get_meta(&"i18n_key")) == "FE_S_LOOK_MODE":
			mode_rows.append(nd)
		var lk: Variant = nd.get("label_key")
		if lk is String and look_slots.has(String(lk)):
			look_slots[String(lk)] += 1
	var P2: Dictionary = eng.call("project")
	var want_hours: int = int(P2["night"]["hours"]) + 1
	print("[chk] 怎么显示 %d 行（要 4），整点图槽 %d（要 %d），耗电格子图槽 %d（要 5），"
			% [mode_rows.size(), look_slots["FE_S_HOUR_PIC"], want_hours, look_slots["FE_S_LOOK_BAR_N"]]
			+ "那几个字的图 %d（要 2），字体槽 %d（要 3）" % [look_slots["FE_S_LOOK_PIC"], look_slots["FE_S_LOOK_FONT"]])
	if mode_rows.size() != 4 or look_slots["FE_S_HOUR_PIC"] != want_hours \
			or look_slots["FE_S_LOOK_BAR_N"] != 5 or look_slots["FE_S_LOOK_PIC"] != 2 \
			or look_slots["FE_S_LOOK_FONT"] != 3:
		bad += 1
	if not mode_rows.is_empty():
		var cam_st: Dictionary = P2["hud_style"]["clock"]
		var was := String(cam_st["mode"])
		(mode_rows[0].get_child(1) as Node).call("_shift", 1)
		await get_tree().process_frame
		if String(cam_st["mode"]) == was:
			printerr("[chk] 时间那行「怎么显示」没写回项目")
			bad += 1
		(mode_rows[0].get_child(1) as Node).call("_shift", -1)
		await get_tree().process_frame

	# ---- 第 2 步：点中「开始游戏」那颗 -> 属性面板里有 ▾声音 两个槽，接的是那颗按钮的数据
	eng.call("_show_page", "menu")
	for i in 12:
		await get_tree().process_frame
	var menu_pg: Node = eng.call("page", "menu")
	var med: Node = menu_pg.get("_ed")
	(med.get("stage") as Node).call("select", "start")
	for i in 6:
		await get_tree().process_frame
	var snd_keys: Array[String] = []
	var snd_wired := true
	var start_btn: Dictionary = eng.call("project")["menu"]["buttons"]["start"]
	for nd in _walk_nodes(menu_pg.get("_form")):
		var lk3: Variant = nd.get("label_key")
		if lk3 is String and String(lk3).begins_with("FE_P_SND_"):
			snd_keys.append(String(nd.get("key")))
			snd_wired = snd_wired and is_same(nd.get("holder"), start_btn)
	print("[chk] 选中开始键：声音槽 %s，接的是那颗按钮 %s（要 sound + sound_hover）" % [snd_keys, snd_wired])
	if not (snd_keys.has("sound") and snd_keys.has("sound_hover")) or not snd_wired:
		bad += 1
	(med.get("stage") as Node).call("select", "")
	await get_tree().process_frame

	# ---- 第 3 步
	eng.call("_show_page", "phone")
	for i in 12:
		await get_tree().process_frame
	var pp: Node = eng.call("page", "phone")
	var tabs: Array = pp.get("_tabs")
	print("[chk] 五夜按钮 %d 颗（应该 5）" % tabs.size())
	if tabs.size() != 5:
		bad += 1
	# 点第 4 夜，看它有没有真的切过去
	(tabs[3] as Button).pressed.emit()
	await get_tree().process_frame
	print("[chk] 点第 4 夜之后 selected_object = %s（应该 3）" % pp.call("selected_object"))
	if String(pp.call("selected_object")) != "3":
		bad += 1

	# ---- 第 5 步
	eng.call("_show_page", "toys")
	for i in 12:
		await get_tree().process_frame
	var tp: Node = eng.call("page", "toys")
	var tt: Node = tp.get("_tabs")
	var P: Dictionary = eng.call("project")
	var want: int = (P["toy_order"] as Array).size()
	print("[chk] 玩偶按钮 %d 颗（应该 %d）" % [tt.get_child_count(), want])
	if tt.get_child_count() != want:
		bad += 1

	# ---- 地图常驻：切到第 1 步它也还在，而且看得见
	eng.call("_show_page", "logo")
	for i in 8:
		await get_tree().process_frame
	var mp: Node = eng.get("_map")
	print("[chk] 第 1 步时地图 visible=%s size=%s" % [mp.visible, mp.size])
	if not mp.visible or mp.size.x < 200.0:
		bad += 1
	# 点地图上的保安室 -> 应该跳到第 4 步并选中它
	eng.call("_on_map_pick", "office")
	await get_tree().process_frame
	var cur := String(eng.get("_cur"))
	var sel := String((eng.call("page", "rooms") as Node).call("selected_object"))
	print("[chk] 点地图之后：在第 %s 步，选中 %s（应该 rooms / office）" % [cur, sel])
	if cur != "rooms" or sel != "office":
		bad += 1
	# 保安室：左右两扇门各一对「关门音 / 开门音」
	for i in 4:
		await get_tree().process_frame
	var shut := 0
	var opn := 0
	for nd in _walk_nodes((eng.call("page", "rooms") as Node).get("_right")):
		var lk4: Variant = nd.get("label_key")
		if lk4 is String and String(lk4) == "FE_P_SND_SHUT":
			shut += 1
		elif lk4 is String and String(lk4) == "FE_P_SND_OPEN":
			opn += 1
	print("[chk] 保安室：关门音槽 %d、开门音槽 %d（都要 2）" % [shut, opn])
	if shut != 2 or opn != 2:
		bad += 1

	# ---- 选中一间房：右边有「地图上的按钮」那一段 + 两个图槽（用户令 2026-09-12「每个房间都有一个按钮
	# 并且可以自定义材质」）。**截图看不出来**：那一列是可以滚的，走查那张正好滚到底
	var rooms_page: Node = eng.call("page", "rooms")
	var rid := ""
	for r in (eng.call("project")["room_order"] as Array):
		rid = String(r)
		break
	if rid.is_empty():
		printerr("[chk] 示例工程里一间房都没有")
		bad += 1
	else:
		eng.call("_on_map_pick", rid)
		for i in 6:
			await get_tree().process_frame
		var right_col: Node = rooms_page.get("_right")
		var labs: Array[String] = []
		var slots := 0
		var sw_slot := false
		for nd in _walk_nodes(right_col):
			if nd is Label:
				labs.append((nd as Label).text)
			# 图槽认的是它的 label_key（AudioSlot / ImageSlot 都有这个字段）
			var lk: Variant = nd.get("label_key")
			if lk is String and String(lk) in ["FE_BTN_ICON", "FE_ROOM_MAPBTN_ON"]:
				slots += 1
			if lk is String and String(lk) == "FE_P_SND_SWITCH":
				sw_slot = is_same(nd.get("holder"), eng.call("project")["rooms"][rid]["map_button"])
		var head_ok := labs.has(tr("FE_ROOM_MAPBTN"))
		var mb: Dictionary = eng.call("project")["rooms"][rid].get("map_button", {})
		print("[chk] 选中房间 %s：小标题「%s」%s，图槽 %d 个，数据里 map_button=%s" % [
				rid, tr("FE_ROOM_MAPBTN"), "在" if head_ok else "**没有**", slots, mb.keys()])
		if not head_ok:
			bad += 1
		if slots < 2:
			printerr("[chk] 「地图上的按钮」那两个图槽没建出来")
			bad += 1
		if not (mb.has("icon") and mb.has("icon_on")):
			printerr("[chk] 房间数据里没有 map_button.icon / icon_on")
			bad += 1
		print("[chk] 选中房间 %s：切换音槽在、接的是这间房的 map_button %s" % [rid, sw_slot])
		if not sw_slot:
			bad += 1

	# ---- 左右两列拖得到没有；窄的时候里面钉住不挤；中间工作区挤不没
	# **只改 split_offset、不发 dragged**：发了会把这几个极端位置存进玩家的 settings.cfg
	var sl: SplitContainer = eng.get("_split_l")
	var sr: SplitContainer = eng.get("_split_r")
	var steps: Control = sl.get_child(0)
	var right: Control = sr.get_child(1)
	var steps_body: Control = steps.get("body")
	var right_body: Control = right.get("body")
	var keep_l := float(eng.get("STEP_MIN_W"))
	var keep_r := float(eng.get("RIGHT_W"))
	var o_l := sl.split_offset
	var o_r := sr.split_offset
	# 1) 拖到只剩一半宽：壳子跟着窄，里面那一列钉在原来的最小宽（多出去的切掉）
	sl.split_offset = int(keep_l * 0.5)
	sr.split_offset = -int(keep_r * 0.5)
	for i in 4:
		await get_tree().process_frame
	print("[chk] 拖到一半：步骤列 %d（里面 %d，钉在 %d）、右列 %d（里面 %d，钉在 %d）" % [
			int(steps.size.x), int(steps_body.size.x), int(keep_l),
			int(right.size.x), int(right_body.size.x), int(keep_r)])
	if not (steps.size.x < keep_l - 20.0 and right.size.x < keep_r - 20.0):
		printerr("[chk] 两列拖不到比原来的最小宽更窄")
		bad += 1
	if steps_body.size.x < keep_l - 1.0 or right_body.size.x < keep_r - 1.0:
		printerr("[chk] 窄了之后里面那一列被挤窄了（应该钉住）")
		bad += 1
	if not (steps.clip_contents and right.clip_contents):
		printerr("[chk] 壳子没切：钉住的那一列会画到隔壁去")
		bad += 1
	# 2) 拖到底：整列没了，里面藏起来，分隔条上的抓手常亮
	sl.split_offset = -4000
	sr.split_offset = 4000
	for i in 4:
		await get_tree().process_frame
	print("[chk] 拖到底：步骤列 %d、右列 %d，抓手 autohide = %d / %d" % [int(steps.size.x),
			int(right.size.x), sl.get_theme_constant("autohide"), sr.get_theme_constant("autohide")])
	if steps.size.x > 1.0 or right.size.x > 1.0:
		printerr("[chk] 拖到底了还剩一截")
		bad += 1
	if steps_body.visible or right_body.visible:
		printerr("[chk] 整列没了，里面的东西还开着（看不见的输入框还能被打字）")
		bad += 1
	if sl.get_theme_constant("autohide") != 0 or sr.get_theme_constant("autohide") != 0:
		printerr("[chk] 整列没了，分隔条上的抓手不常亮（找不到从哪儿拖回来）")
		bad += 1
	# 3) 反着拖到底：中间工作区照样挤不没
	sl.split_offset = 4000
	sr.split_offset = -4000
	for i in 4:
		await get_tree().process_frame
	var work: Control = sr.get_child(0)
	print("[chk] 反着拖：工作区 %d（下限 %d）" % [int(work.size.x), eng.get("WORK_MIN_W")])
	if int(work.size.x) < int(eng.get("WORK_MIN_W")):
		bad += 1
	# 4) 拖回原位：一切照旧
	sl.split_offset = o_l
	sr.split_offset = o_r
	for i in 4:
		await get_tree().process_frame
	print("[chk] 拖回来：步骤列 %d、右列 %d，里面 visible = %s / %s，抓手 autohide = %d / %d" % [
			int(steps.size.x), int(right.size.x), steps_body.visible, right_body.visible,
			sl.get_theme_constant("autohide"), sr.get_theme_constant("autohide")])
	if not (steps_body.visible and right_body.visible) or steps.size.x < 1.0 or right.size.x < 1.0:
		printerr("[chk] 拖回来之后列没回来")
		bad += 1
	if sl.get_theme_constant("autohide") != 1 or sr.get_theme_constant("autohide") != 1:
		printerr("[chk] 拖回来之后抓手还常亮着")
		bad += 1

	# ---- 7. 换语言：没被亲手拖窄的列自己撑开；亲手拖窄的照样窄着
	# 换语言走 _set_locale_internal(…, false)：**不存盘**，不动玩家 settings.cfg 里的语言
	var loc0 := String(I18n.current_locale())
	var cut: Dictionary = eng.get("_cut")
	cut["l"] = false
	I18n.call("_set_locale_internal", "zh_CN", false)
	for i in 6:
		await get_tree().process_frame
	var need_zh: float = steps.call("need")
	sl.split_offset = ceili(need_zh)
	for i in 4:
		await get_tree().process_frame
	I18n.call("_set_locale_internal", "en", false)
	for i in 12:
		await get_tree().process_frame
	var need_en: float = steps.call("need")
	print("[chk] 换英文：步骤列要 %d（中文要 %d），实际 %d" % [int(need_en), int(need_zh), int(steps.size.x)])
	if need_en <= need_zh:
		print("[chk] （英文按钮字不比中文宽，这一条等于没测）")
	if steps.size.x < need_en - 0.5:
		printerr("[chk] 换成英文后步骤列没撑开，按钮上的字被切了")
		bad += 1
	# 亲手拖窄（_on_dragged 会把 _cut 记成 true）之后换语言：不许自己撑开
	cut["l"] = true
	sl.split_offset = 100
	for i in 4:
		await get_tree().process_frame
	I18n.call("_set_locale_internal", "zh_CN", false)
	for i in 12:
		await get_tree().process_frame
	print("[chk] 亲手拖窄到 100 之后换中文：步骤列 %d" % int(steps.size.x))
	if absf(steps.size.x - 100.0) > 2.0:
		printerr("[chk] 玩家亲手拖窄的列，换语言之后被自己撑开了")
		bad += 1
	cut["l"] = false
	sl.split_offset = o_l
	I18n.call("_set_locale_internal", loc0, false)
	for i in 6:
		await get_tree().process_frame

	print("[chk] 不合格 %d 条" % bad)
	get_tree().quit(1 if bad > 0 else 0)


## 把一棵子树摊平（找标签 / 图槽用）
func _walk_nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_walk_nodes(c))
	return out
