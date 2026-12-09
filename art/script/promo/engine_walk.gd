extends Node

## 制作引擎走一遍 —— **进游戏**逐页截图（无人值守验收，跟 os_walk.gd 一个路子）
##
##     Godot --path . --windowed --resolution 1280x800 --audio-driver Dummy \
##           art/script/promo/engine_walk.tscn -- user://engwalk zh_CN [pid]
##
##     参数 1  截图输出目录（user:// 下）
##     参数 2  语言（en / zh_CN），默认 zh_CN。**不写盘**（跟 os_walk 一样临时切）
##     参数 3  打开哪个项目；不给就找名字以「示例 · 」/「Sample - 」开头的那个
##
## 渲到 SubViewport（2560x1600 = 项目基准分辨率），`handle_input_locally = true`：
## 这个场景会写盘（自动保存、导出），**别让主窗口的点击送进来**
## （memory/probe-viewport-eats-clicks）。
##
## 出图：chooser.png + 六页各一张 + 底下那块的两个标签（控制台 / 素材）+
## 从**层级树**跳到一只玩偶 + 房间页的「地图」标签 + 房间页选中保安室 / 一间房 /
## 一条门线 + 玩偶页选中一个点 / 一条边 + 三个对话框 + 项目列表，二十几张。
## 顺手量一遍所有 Label/Button 的字有没有超框。

const SCENE := "res://fnaf_engine.tscn"
const SETTLE := 40
const AFTER := 8

var vp: SubViewport
var eng: Node
var out := "user://engwalk"
var overflow := 0


func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func(): printerr("[walk] 超时"); get_tree().quit(3))
	var a := OS.get_cmdline_user_args()
	out = a[0] if a.size() > 0 else "user://engwalk"
	var loc: String = a[1] if a.size() > 1 else "zh_CN"
	var pid: String = a[2] if a.size() > 2 else ""
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	I18n.call("_set_locale_internal", loc, false)
	vp = SubViewport.new()
	vp.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = true
	vp.gui_embed_subwindows = true
	add_child(vp)
	var ps: PackedScene = load(SCENE)
	eng = ps.instantiate()
	vp.add_child(eng)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	await _frames(SETTLE)
	await _shot("00_chooser")
	# ---- 打开项目
	if pid.is_empty():
		pid = _find_sample()
	if pid.is_empty():
		printerr("[walk] 没有示例工程，先跑 engine_probe.tscn -- demo")
		get_tree().quit(2)
		return
	eng.call("_load", pid)
	await _frames(AFTER)
	_measure_topbar()
	var pages: Array = ["logo", "menu", "phone", "rooms", "toys", "settings"]
	for i in pages.size():
		eng.call("_show_page", pages[i])
		await _frames(AFTER + 4)
		await _shot("%02d_%s" % [i + 1, pages[i]])
	# ---- 选中摆放台上的一件 = 右边换成它的属性（照 Godot 的检查器；用户令 2026-09-10）
	eng.call("_show_page", "logo")
	await _frames(AFTER)
	var logo_st: Control = (eng.call("page", "logo") as Node).get("_ed").get("stage")
	logo_st.call("select", "image")
	await _measure_page("logo/props")
	await _shot("01b_logo_props")
	logo_st.call("select", "")
	eng.call("_show_page", "settings")
	await _frames(AFTER)
	var hud_st: Control = (eng.call("page", "settings") as Node).get("_hud").get("stage")
	hud_st.call("select", "door_L")
	await _measure_page("settings/door_btn")
	await _shot("06c_settings_door_btn_props")
	hud_st.call("select", "clock")
	await _frames(AFTER)
	await _shot("06d_settings_clock_props")
	hud_st.call("select", "")
	await _frames(AFTER)
	# ---- 第 6 步的夜班画面摆放台：切到「看监控时」（多了地图 / 机位名 / REC）
	#      （用户令 2026-09-10「显示位置 旋转 大小自定义」）
	var set_page: Node = eng.call("page", "settings")
	set_page.set("_hud_cam", true)
	set_page.call("_sync_hud")
	(set_page.get("_hud").get("stage") as Control).call("select", "map")
	await _frames(AFTER)
	await _shot("06b_settings_hud_cam")
	(set_page.get("_hud").get("stage") as Control).call("select", "")
	set_page.set("_hud_cam", false)
	set_page.call("_sync_hud")
	# ---- 文档树 + 文件预览（用户令 2026-09-11「添加一个文档树可以显示图片和媒体文件」）
	await _walk_files()
	# ---- 主菜单的字换成图（同一天的用户令「主菜单的文字比如未命名这些的可以替换图片」）
	await _walk_menu_pictures()
	# ---- 「素材管理与默认素材」（原「图和声音」）是弹窗（2026-09-08 重置版面）
	eng.call("_show_page", "rooms")
	await _frames(AFTER)
	eng.call("_open_assets")
	await _frames(AFTER + 6)
	await _shot("07_assets")
	eng.call("_close_modal")
	await _frames(AFTER)
	# ---- 底条点一条：应该跳页 + 选中那个东西
	var p0: Dictionary = eng.call("project")
	var order: Array = p0["toy_order"]
	if not order.is_empty():
		eng.call("_go", "toy:" + String(order[0]))
		await _frames(AFTER + 6)
		await _shot("08_outline_toy")
	# ---- 常驻地图：随便切到哪一步它都在，而且点得动
	#      （用户令 2026-09-08「地图是要一直在某个窗口显示的」）
	eng.call("_show_page", "phone")
	await _frames(AFTER + 8)
	await _shot("09_map_always_on")
	eng.call("_on_map_pick", "office")
	await _frames(AFTER + 6)
	await _shot("09b_map_pick_office")
	# ---- 房间页：选保安室 / 一间房 / 一条门线
	eng.call("_show_page", "rooms")
	await _frames(AFTER)
	var rooms_page: Node = eng.call("page", "rooms")
	var graph: Node = rooms_page.get("_graph")
	graph.call("select_node", "office", true)
	await _frames(AFTER)
	await _shot("10_rooms_office")
	await _measure_page("rooms/office")
	# 保安室检查器往下翻到左门的门按钮：位置 / 大小 / 旋转 / 图标（用户令 2026-09-10）
	_scroll_insp_to(rooms_page, "FE_KIND_DOOR_BTN")
	await _frames(AFTER)
	await _shot("10b_rooms_door_button")
	_scroll_insp_to(rooms_page, "FE_KIND_PANEL")
	await _frames(AFTER)
	await _shot("10c_rooms_door_panel")
	var p: Dictionary = eng.call("project")
	var first_room := String((p["room_order"] as Array)[0])
	graph.call("select_node", first_room, true)
	await _frames(AFTER)
	await _shot("11_rooms_room")
	var refs: Array = rooms_page.get("_edge_ref")
	for i in refs.size():
		if refs[i]["kind"] == "door":
			graph.call("select_edge", i, true)
			break
	await _frames(AFTER)
	await _shot("12_rooms_doorline")
	# 框选了三间：检查器**不显示属性**，只有一句选了几个（用户令 2026-09-11）
	var trio: Array[String] = []
	for rid in (p["room_order"] as Array).slice(0, 3):
		trio.append(String(rid))
	graph.call("_set_many", trio)
	await _frames(AFTER)
	await _measure_page("rooms/multi")
	await _shot("12b_rooms_multi")
	# 左右两列拖窄 / 拖没（同一天的用户令）：窄了里面钉住不挤、多出去的切掉；拖没了抓手常亮。
	# 只改 split_offset 不发 dragged —— 不往玩家的 settings.cfg 里存
	var sl: SplitContainer = eng.get("_split_l")
	var sr: SplitContainer = eng.get("_split_r")
	var o_l := sl.split_offset
	var o_r := sr.split_offset
	sl.split_offset = 110
	sr.split_offset = -460
	await _frames(AFTER)
	await _shot("12c_panels_narrow")
	sl.split_offset = -4000
	sr.split_offset = 4000
	await _frames(AFTER)
	await _shot("12d_panels_gone")
	sl.split_offset = o_l
	sr.split_offset = o_r
	await _frames(AFTER)
	graph.call("clear_selection")
	# ---- 玩偶页：选一个点 / 一条边
	eng.call("_show_page", "toys")
	await _frames(AFTER)
	var toys_page: Node = eng.call("page", "toys")
	var tgraph: Node = toys_page.get("_graph")
	var tid := String(toys_page.get("_tid"))
	var toy: Dictionary = p["toys"][tid]
	tgraph.call("select_node", String(toy["start"]), true)
	await _frames(AFTER)
	await _shot("13_toys_node")
	# 站位转 30 度 + 翻过来（点检查器里那两个控件本身，走的是真的信号）
	var rbox: Node = _find_class(toys_page.get("insp_root"), "Rot")
	if rbox != null:
		var sp: Object = rbox.get("spin")
		sp.call("_commit_value", 30.0)
		sp.call("_show")
	await _measure_page("toys/node")
	_scroll_insp_to(toys_page, "FE_P_TRANSFORM")
	await _frames(AFTER)
	await _shot("13b_toys_node_turned")
	tgraph.call("select_node", "door_L", true)
	await _frames(AFTER)
	await _shot("14_toys_door")
	# 跳杀图「自己摆」：回到玩偶本身，把 fit 切到 custom，检查器翻到那块摆放台
	tgraph.call("clear_selection")
	toys_page.set("_sel", "")
	toys_page.call("_inspect")
	await _frames(AFTER)
	var tjs: Dictionary = (eng.call("project") as Dictionary)["toys"][tid]["jumpscare"]
	tjs["fit"] = "custom"
	toys_page.call("_inspect")
	await _frames(AFTER)
	await _measure_page("toys/jumpscare")
	_scroll_insp_to(toys_page, "FE_JS_FIT")
	await _frames(AFTER)
	await _shot("14b_toys_js_custom")
	tjs["fit"] = "cover"
	toys_page.call("_inspect")
	var trefs: Array = toys_page.get("_edge_ref")
	for i in trefs.size():
		if trefs[i]["kind"] == "path":
			tgraph.call("select_edge", i, true)
			break
	await _frames(AFTER)
	await _shot("15_toys_edge")
	# ---- 校验框 / 导出框
	eng.call("_on_validate")
	await _frames(AFTER)
	await _shot("16_validate")
	eng.call("_close_modal")
	eng.call("_on_export")
	await _frames(AFTER + 10)
	await _shot("17_export")
	eng.call("_close_modal")
	# ---- 新建项目那个框（要看得见「位置」那一行 —— 用户令 2026-09-08 绑目录）
	eng.call("_ask_new_project")
	await _frames(AFTER + 6)
	await _shot("18_new_project")
	eng.call("_close_modal")
	await _frames(AFTER)
	# ---- 删除那个框（两颗按钮：只移除 / 连文件夹删）
	eng.set("_chooser_sel", String(eng.call("project")["id"]))
	eng.call("_ask_del_project")
	await _frames(AFTER + 6)
	await _shot("19_del_project")
	eng.call("_close_modal")
	await _frames(AFTER)
	# ---- 项目列表（一行两层：名字 + 文件夹）
	eng.call("_open_chooser")
	await _frames(AFTER + 6)
	await _shot("20_chooser_full")
	await _measure_insp()
	_measure(eng)
	print("[walk] 超框 %d 处" % overflow)
	get_tree().quit(0)


## 顶条：最右那颗（回办公室，唯一的出口）必须整颗在画面里；顺带报一下作品名还剩多宽。
##
## 顶条是一排不换行的按钮，只有标题会让地方（EXPAND + clip）。按钮的字一变长
## （2026-09-11「图和声音」改成「素材管理与默认素材」，中文多 5 个字），挤掉的先是标题；
## 标题挤没了还不够，最右那颗就被推出窗外 —— 按钮本身不超框，_measure 量不出来。
func _measure_topbar() -> void:
	var btns: Array = eng.get("_tool_btns")
	if btns.is_empty():
		return
	var last: Button = btns[btns.size() - 1]
	var right := last.get_global_rect().end.x
	var vw := float(vp.size.x)
	var title: Label = eng.get("_title")
	print("[walk] 顶条：最右那颗右边 %.0f / 画面 %.0f，作品名那格宽 %.0f" % [right, vw, title.size.x])
	if right > vw - 4.0:
		overflow += 1
		print("[walk] 顶条挤出画面：「%s」右边在 %.0f > %.0f" % [last.text, right, vw])
	# 标题让地方是**故意的**（engine.gd _build_topbar 那段），所以只报数、不算超框。
	# 2026-09-11 改名之后：中文 264（只剩「游戏工坊 ···」），英文 48（只剩「GA」，改名前也只剩「GAME」）
	if title.size.x < 200.0:
		print("[walk] （提示）顶条上作品名只剩 %.0f 宽，名字基本看不见了" % title.size.x)


## 文档树：展开「默认素材 · 主菜单」点一张图、展开「声音」点一段，各拍一张；量预览那块。
func _walk_files() -> void:
	eng.call("_show_page", "menu")
	await _frames(AFTER)
	var files: Control = eng.get("_files")
	var root_dir := String((eng.call("project") as Dictionary)["id"])
	var en := I18n.current_locale().begins_with("en")
	var menu_dir := root_dir.path_join("assets/starter/menu")
	var snd_dir := root_dir.path_join("assets/starter/sounds")
	for d in [menu_dir, snd_dir]:
		var rows: Dictionary = files.get("_rows")
		if rows.has(d):
			(rows[d] as Button).emit_signal("pressed")
			await _frames(2)
	await _frames(AFTER + 30)       # 缩略图每帧出两张，二十来张要十几帧
	var rows2: Dictionary = files.get("_rows")
	var pic := menu_dir.path_join("title_en.png" if en else "title_zh.png")
	if rows2.has(pic):
		(rows2[pic] as Button).emit_signal("pressed")
	else:
		printerr("[walk] 文档树里没有 %s" % pic)
	await _frames(AFTER + 6)
	await _measure_files("files/image")
	await _shot("21_files_image")
	var snd := snd_dir.path_join("door_close.ogg")
	if rows2.has(snd):
		(rows2[snd] as Button).emit_signal("pressed")
	await _frames(AFTER + 6)
	await _measure_files("files/audio")
	await _shot("21b_files_audio")
	eng.call("hide_file")
	await _frames(AFTER)


## 主菜单：标题和四颗按钮换成默认素材里的字图，拍一张；选中标题看属性面板的「外观」，再拍一张。
## 拍完换回字（后面几张图照老样子）。
func _walk_menu_pictures() -> void:
	var P: Dictionary = eng.call("project")
	var lang := "en" if I18n.current_locale().begins_with("en") else "zh"
	var by_file := {}
	for aid in (P["assets"] as Dictionary).keys():
		by_file[String(P["assets"][aid]["file"])] = String(aid)
	var M: Dictionary = P["menu"]
	M["title_image"] = by_file.get("starter/menu/title_%s.png" % lang)
	for k in ["start", "custom", "extras", "quit"]:
		M["buttons"][k]["icon"] = by_file.get("starter/menu/btn_%s_%s.png" % [k, lang])
	var menu_page: Node = eng.call("page", "menu")
	eng.call("_show_page", "menu")
	menu_page.call("refresh")
	await _frames(AFTER + 4)
	await _shot("02b_menu_pictures")
	var st: Control = menu_page.get("_ed").get("stage")
	st.call("select", "title")
	await _frames(AFTER)
	await _measure_page("menu/title_pic")
	await _shot("02c_menu_title_pic_props")
	st.call("select", "")
	M["title_image"] = null
	for k in ["start", "custom", "extras", "quit"]:
		M["buttons"][k]["icon"] = null
	menu_page.call("refresh")
	await _frames(AFTER)


## 文件预览那块（右边「在这里改」里）放不放得下：跟 _measure_page 一个量法（按该有的宽）；
## 顺带查文档树自己的最小宽不会把左边那列撑宽（那一列的宽是按六颗步骤按钮的字量的）。
func _measure_files(tag: String) -> void:
	await _frames(4)
	var fv: Control = eng.get("_file_view")
	var host: Control = eng.get("_inspector_host")
	var room := minf(host.size.x, float(eng.RIGHT_W)) - 40.0
	_measure_labs(tag, fv)
	for n in fv.get_children():
		if not (n is Control) or not (n as Control).is_visible_in_tree():
			continue
		var need := (n as Control).get_combined_minimum_size().x
		if need > room:
			overflow += 1
			var who := String(n.get_meta(&"i18n_key")) if n.has_meta(&"i18n_key") else n.get_class()
			print("[walk] 预览放不下 %s / %s  要 %.0f > %.0f" % [tag, who, need, room])
	var files: Control = eng.get("_files")
	var fw := files.get_combined_minimum_size().x
	if fw > float(eng.STEP_W):
		overflow += 1
		print("[walk] 文档树撑宽了步骤列 %s  要 %.0f > %d" % [tag, fw, eng.STEP_W])


## 检查器翻到带某个 i18n_key 的那一行（让它顶到可见区最上面）。
func _scroll_insp_to(page: Node, key: String) -> void:
	var root: Control = page.get("insp_root")
	if root == null:
		return
	for n in _walk(root):
		var hit: bool = (n.has_meta(&"i18n_key") and String(n.get_meta(&"i18n_key")) == key) \
				or (n.has_meta(&"sec_key") and String(n.get_meta(&"sec_key")) == key)
		if n is Control and hit:
			var sc: ScrollContainer = null
			var q: Node = n
			while q != null and q != root:
				if q is ScrollContainer:
					sc = q
					break
				q = q.get_parent()
			if sc != null:
				var y := (n as Control).global_position.y - sc.global_position.y + float(sc.scroll_vertical)
				sc.scroll_vertical = int(maxf(0.0, y - 8.0))
			return


## 检查器翻到第一个摆位器（W.Placer）那儿
func _scroll_insp_to_placer(page: Node) -> void:
	var root: Control = page.get("insp_root")
	if root == null:
		return
	for n in _walk(root):
		if n is Control and n.has_signal("moved") and n.has_method("set_marker_pos"):
			var q: Node = n
			while q != null and q != root:
				if q is ScrollContainer:
					var sc := q as ScrollContainer
					var y := (n as Control).global_position.y - sc.global_position.y + float(sc.scroll_vertical)
					sc.scroll_vertical = int(maxf(0.0, y - 8.0))
					return
				q = q.get_parent()
			return


## 子树里第一个脚本内部类名叫 `cls` 的节点（INSP.Rot 这种没有全局名字，只能按它有什么认）
func _find_class(root: Node, cls: String) -> Node:
	if root == null:
		return null
	for n in _walk(root):
		# INSP.Rot 是内部类，没有全局名字：按它独有的那两样认（一个 spin + set_value）
		if cls == "Rot" and n is HBoxContainer and n.get("spin") != null and n.has_method("set_value"):
			return n
	return null


## 拿探针自己那份示例（`_probe_sample`）；没有再退回按名字找。
##
## **顺序不能反**：列表里可能还有玩家自己那份同名的示例，而这个探针会往打开的
## 项目里写盘（自动保存 + 导出），绝不能写到玩家的作品上。
func _find_sample() -> String:
	var by_name := ""
	for it in eng.STORE.list_projects():
		var id := String(it["id"])
		if id.ends_with("_probe_sample"):
			return id
		var nm := String(it["name"])
		if by_name.is_empty() and (nm.begins_with("示例") or nm.begins_with("Sample")):
			by_name = id
	return by_name


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("[walk] ", ProjectSettings.globalize_path(path))


## 检查器**放不下**的行。
##
## 检查器是一根竖着滚的条（横向滚动关掉了），一行的最小宽超过它，
## 右半截就永远够不着 —— 而且不报错，只有盯着截图才看得出来
## （2026-09-08 主菜单那四颗按钮就是这么被切掉半个特效框的）。
func _measure_insp() -> void:
	var host: Control = eng.get("_inspector_host")
	if host == null:
		return
	# **按该有的宽量**，不是按现在这个宽 —— 一行太宽会把整块检查器撑出窗外，
	# 那时候拿现在的宽去比，永远比得过（2026-09-08 英文档就是这么漏掉的）
	for pid in ["logo", "menu", "phone", "rooms", "toys", "settings"]:
		eng.call("_show_page", pid)
		await _frames(6)
		await _measure_page(pid)


## 量**当前这一页、当前这个选中状态**的检查器（不切页）。
##
## 检查器里放什么跟着选中的东西变（选中保安室 / 一个站位 / 玩偶本身……），
## 只在走完之后每页量一次的话，中途那几种状态永远量不到 ——
## 2026-09-10 保安室的门按钮「宽高」那行撑破了检查器，就是这么漏掉的。
func _measure_page(tag: String) -> void:
	await _frames(4)
	var host: Control = eng.get("_inspector_host")
	if host == null:
		return
	var pid := tag.get_slice("/", 0)
	var room := minf(host.size.x, float(eng.RIGHT_W)) - 40.0
	var root: Control = (eng.call("page", pid) as Node).get("insp_root")
	if root == null:
		return
	# 第 6 步有九组默认**折着**，折着的量不到（is_visible_in_tree = false）——
	# 量之前全展开。2026-09-12 加「时间 / 电量怎么显示」两组时发现的：
	# 新加的行全在折着的那一半里，「0 处超框」是白量的
	if pid == "settings":
		var kids: Array = ((eng.call("page", pid) as Node).get("_form") as Node).get_children()
		for i in kids.size():
			var b := kids[i] as Button
			if b == null or not b.has_meta(&"fold"):
				continue
			var box := (kids[i + 1] if i + 1 < kids.size() else null) as VBoxContainer
			if box != null and not box.visible:
				b.pressed.emit()
		await _frames(8)
	_measure_labs(tag, root)
	_measure_labs(tag, eng.call("page", pid))
	# **量检查器那根竖条里的每一件**，不只是 W.row 那种带 i18n_key 的行 ——
	# 图集框（ImageSetBox）里那排缩略图 + 按钮也会把整块撑出去。
	for box in _walk(root):
		if not (box is VBoxContainer) or box.get_parent() is not ScrollContainer:
			continue
		for n in (box as Control).get_children():
			if not (n is Control) or not (n as Control).is_visible_in_tree():
				continue
			var need := (n as Control).get_combined_minimum_size().x
			if need > room:
				overflow += 1
				var who := String(n.get_meta(&"i18n_key")) if n.has_meta(&"i18n_key") 							else n.get_class()
				print("[walk] 检查器放不下 %s / %s  要 %.0f > %.0f"
						% [tag, who, need, room])


## **字段名那一列**（`W.row` 里那个 lab）宽是钉死的 420，装不下就 clip 掉后半截 ——
## 不报错、不换行，只是看不见（2026-09-08 英文档「LEADS TO LEFT DOOR」切成了 DOOI）。
func _measure_labs(pid: String, root: Node) -> void:
	for n in _walk(root):
		var l := n as Label
		if l == null or l.name != "lab" or l.text.is_empty():
			continue
		if not l.is_visible_in_tree() or l.custom_minimum_size.x <= 0.0:
			continue
		var f := l.get_theme_font("font")
		var fs := l.get_theme_font_size("font_size")
		var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > l.custom_minimum_size.x - 6.0:
			overflow += 1
			print("[walk] 字段名切了 %s / '%s'  %.0f > %.0f"
					% [pid, l.text, w, l.custom_minimum_size.x])


## 量字：Label / Button 的文字按当前字体算宽，比控件宽就报。
func _measure(root: Node) -> void:
	for n in _walk(root):
		if not (n is Control) or not (n as Control).is_visible_in_tree():
			continue
		if n is Label:
			var l := n as Label
			# 字段名那一列由 _measure_labs 单独查（要每一页都查，不只是最后停的那页）
			if l.name == "lab":
				continue
			if l.autowrap_mode != TextServer.AUTOWRAP_OFF or l.clip_text or l.text.is_empty():
				continue
			var f := l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if w > l.size.x + 2 and l.size.x > 0:
				overflow += 1
				print("[walk] 超框 Label %s  '%s'  %.0f > %.0f" % [l.get_path(), l.text.left(30), w, l.size.x])
		elif n is Button:
			var b := n as Button
			if b.text.is_empty() or b.clip_text:
				continue
			var f := b.get_theme_font("font")
			var fs := b.get_theme_font_size("font_size")
			var w := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var sb := b.get_theme_stylebox("normal")
			var pad := sb.get_content_margin(SIDE_LEFT) + sb.get_content_margin(SIDE_RIGHT)
			if w + pad > b.size.x + 2 and b.size.x > 0:
				overflow += 1
				print("[walk] 超框 Button %s  '%s'  %.0f > %.0f" % [b.get_path(), b.text.left(30), w + pad, b.size.x])


func _walk(root: Node) -> Array:
	var out_: Array = [root]
	var i := 0
	while i < out_.size():
		for c in (out_[i] as Node).get_children():
			out_.append(c)
		i += 1
	return out_
