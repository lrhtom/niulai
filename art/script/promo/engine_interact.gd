extends Node

## 制作引擎的**交互**验收 —— 往 SubViewport 里喂合成鼠标事件，把用户令里的几条核心操作跑一遍：
##
##     左键拖卡片          房间位置跟着变
##     右键房间 -> 房间    地图连线 +1
##     右键房间 -> 保安室  弹「左门 / 右门」菜单 -> 选右门 -> 门线 +1
##     左键点门线          右边检查器切到「门线」
##     Delete              删掉选中的门线
##     玩偶页右键点 -> 点  路径边 +1；连到没有门的那一侧 -> 拒绝、边数不变
##     房间页左键拉框      一次选中好几间，检查器不显示属性，地图一起高亮（用户令 2026-09-11）
##     按住组里一间拖      整组挪同样的距离；Ctrl+Z 一次撤回整组、Ctrl+Y 恢复
##     框选 + Delete       一起删；Ctrl+Z 房间和经过它们的玩偶路径全回来
##     别的页面按 Ctrl+Z   跳回做那一步的那一页；撤回新建房间之后编号不往回退
##
##     Godot --path . --windowed --resolution 1280x800 --audio-driver Dummy \
##           art/script/promo/engine_interact.tscn -- user://enginter
##
## **在示例工程的副本上跑**，跑完把副本删掉 —— 不碰用户自己的项目。
## 退出码 0 = 全过，1 = 有一条没过。

const SCENE := "res://fnaf_engine.tscn"
const SETTLE := 40
const AFTER := 6

var vp: SubViewport
var eng: Node
var out := "user://enginter"
var fails := 0
var copy_pid := ""
## 上一下合成鼠标在哪（_move_held 拿它算 relative）
var _mouse_at := Vector2.ZERO


func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func(): printerr("[interact] 超时"); _finish(3))
	var a := OS.get_cmdline_user_args()
	out = a[0] if a.size() > 0 else "user://enginter"
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	I18n.call("_set_locale_internal", "zh_CN", false)
	vp = SubViewport.new()
	vp.size = Vector2i(2560, 1600)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = true
	vp.gui_embed_subwindows = true
	add_child(vp)
	var ps: PackedScene = load(SCENE)
	eng = ps.instantiate()
	vp.add_child(eng)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	await _frames(SETTLE)
	# ---- 找示例工程，复制一份来玩
	# **优先探针自己那份**（`_probe_sample`）：这个探针会复制、改、删项目，
	# 列表里那份同名的可能是玩家自己的作品，碰都不该碰。
	var src := ""
	var by_name := ""
	for it in eng.STORE.list_projects():
		var id := String(it["id"])
		if id.ends_with("_probe_sample"):
			src = id
			break
		var nm := String(it["name"])
		if by_name.is_empty() and (nm.begins_with("示例") or nm.begins_with("Sample")):
			by_name = id
	if src.is_empty():
		src = by_name
	if src.is_empty():
		printerr("[interact] 没有示例工程，先跑 engine_probe.tscn -- demo")
		_finish(2)
		return
	var cp: Dictionary = eng.STORE.duplicate_project(src)
	copy_pid = String(cp["id"])
	eng.call("_load", copy_pid)
	await _frames(AFTER)
	await _test_rooms()
	await _test_toys()
	await _test_marquee_undo()
	await _test_file_drag()
	print("[interact] 失败 %d 处" % fails)
	_finish(0 if fails == 0 else 1)


func _finish(code: int) -> void:
	if not copy_pid.is_empty():
		eng.set("_dirty", false)      # 别在退出时把副本再写一遍
		# 先把编辑器整个撤掉再删目录，不然缩略图轮播那一帧还会去读已经删掉的图
		var store: GDScript = eng.STORE
		vp.remove_child(eng)
		eng.free()
		await get_tree().process_frame
		store.delete_project(copy_pid, true)
	get_tree().quit(code)


func _check(ok: bool, what: String) -> void:
	if ok:
		print("[interact] PASS  ", what)
	else:
		fails += 1
		printerr("[interact] FAIL  ", what)


# ================================================================ 合成输入
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _btn(pos: Vector2, b: int, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	vp.push_input(e)
	await get_tree().process_frame


func _move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = Vector2(1, 1)
	vp.push_input(e)
	_mouse_at = pos
	await get_tree().process_frame


## 按着左键挪（**带 button_mask**）。Godot 自己的拖放（get_drag_data / drop_data）是看
## 「移动事件里左键按着没有」判定开始拖的 —— 不带掩码的移动永远起不了拖（文档树那段栽过：
## 鼠标下面确实是树里那一行，gui_is_dragging 一直 false）。画布那几段是自己记按没按，不吃这个。
## **relative 要是真的位移**：视口把每一下的 relative 累加起来，过了 10 像素才算开始拖 ——
## 写死 (1, 1) 的话挪六下只攒 8 像素，拖到半路还没开始（第二个坑，同一段栽的）。
func _move_held(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = pos - _mouse_at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	vp.push_input(e)
	_mouse_at = pos
	await get_tree().process_frame


## 拖放：按下 -> 带掩码挪过去 -> 松手
func _dnd(from: Vector2, to: Vector2) -> void:
	await _move(from)
	await _btn(from, MOUSE_BUTTON_LEFT, true)
	for i in 8:
		await _move_held(from.lerp(to, float(i + 1) / 8.0))
	await _btn(to, MOUSE_BUTTON_LEFT, false)
	await _frames(AFTER)


func _drag(from: Vector2, to: Vector2, b: int) -> void:
	await _move(from)
	await _btn(from, b, true)
	for i in 8:
		await _move(from.lerp(to, float(i + 1) / 8.0))
	await _btn(to, b, false)
	await _frames(AFTER)


func _click(pos: Vector2, b := MOUSE_BUTTON_LEFT) -> void:
	await _move(pos)
	await _btn(pos, b, true)
	await _btn(pos, b, false)
	await _frames(AFTER)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	vp.push_input(e)
	await get_tree().process_frame
	e = InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = false
	vp.push_input(e)
	await _frames(AFTER)


## 带 Ctrl / Shift 的一下按键（Ctrl+Z / Ctrl+Y）
func _key_mod(code: Key, ctrl: bool, shift := false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		e.pressed = pressed
		vp.push_input(e)
		await get_tree().process_frame
	await _frames(AFTER)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out.path_join(name + ".png"))


## 文档树拖到槽上（用户令 2026-09-11「添加一个文档树可以显示图片和媒体文件」）。
##
## **真的按住树里一行、挪过去、在槽里那颗「选择」按钮上松手** —— 走的是引擎自己的拖放路子：
## 按钮是 MOUSE_FILTER_STOP，拖放只问到它、不往上问槽，全靠 set_drag_forwarding 转给槽。
## 直接调槽的 _fe_drop 测不出这一层（_probe_engine_files 那边是那么测的）。
func _test_file_drag() -> void:
	eng.call("_show_page", "menu")
	await _frames(AFTER + 4)
	var files: Control = eng.get("_files")
	var P: Dictionary = eng.call("project")
	var root_dir := String(P["id"])
	var menu_dir := root_dir.path_join("assets/starter/menu")
	var snd_dir := root_dir.path_join("assets/starter/sounds")
	for d in [menu_dir, snd_dir]:
		var rows0: Dictionary = files.get("_rows")
		_check(rows0.has(d), "树里有 %s 那组" % d.get_file())
		if not rows0.has(d):
			return
		_scroll_into_view(rows0[d])
		await _frames(2)
		await _click((rows0[d] as Control).get_global_rect().get_center())
	var rows: Dictionary = files.get("_rows")
	var src := menu_dir.path_join("btn_start_zh.png")
	var snd := snd_dir.path_join("menu_drone.ogg")
	_check(rows.has(src) and rows.has(snd), "点开两组之后看得见「开始游戏」和「菜单底音」")
	if not rows.has(src) or not rows.has(snd):
		return
	var form: VBoxContainer = (eng.call("page", "menu") as Node).get("_form")
	var slot: Control = null
	var music: Control = null
	for n in _walk(form):
		if not n.has_method("accepts"):
			continue
		if slot == null and String(n.call("accepts")) == "image" and String(n.get("key")) == "icon":
			slot = n                 # 表里第一颗按钮（开始游戏）的「按钮图片」
		if music == null and String(n.call("accepts")) == "audio" and String(n.get("key")) == "music":
			music = n
	_check(slot != null and music != null, "第 2 步的表里找得到「按钮图片」槽和「菜单音乐」槽")
	if slot == null or music == null:
		return
	var want := ""
	var want_snd := ""
	for aid in (P["assets"] as Dictionary).keys():
		if String(P["assets"][aid]["file"]) == "starter/menu/btn_start_zh.png":
			want = aid
		if String(P["assets"][aid]["file"]) == "starter/sounds/menu_drone.ogg":
			want_snd = aid
	var n0 := (P["assets"] as Dictionary).size()
	# ---- 图：拖到「选择」那颗按钮上（STOP 的子控件）松手
	_scroll_into_view(slot)
	_scroll_into_view(rows[src])
	await _frames(AFTER)
	var from := (rows[src] as Control).get_global_rect().get_center()
	var pick: Control = slot.get("_pick")
	var to := pick.get_global_rect().get_center()
	await _move(from)
	await _btn(from, MOUSE_BUTTON_LEFT, true)
	for i in 6:
		await _move_held(from.lerp(to, float(i + 1) / 12.0))
	_check(vp.gui_is_dragging(), "按住树里一行挪开 -> 进了拖动")
	_check(bool(slot.get("_hot")) and not bool(music.get("_hot")), "拖到半路：图片槽亮着、声音槽不亮")
	await _shot("29_file_drag_hot")
	for i in range(6, 12):
		await _move_held(from.lerp(to, float(i + 1) / 12.0))
	await _btn(to, MOUSE_BUTTON_LEFT, false)
	await _frames(AFTER)
	_check(str(P["menu"]["buttons"]["start"].get("icon", "")) == want,
		"在「选择」按钮上松手 -> 开始游戏那颗换成了那张字图（%s）" % str(P["menu"]["buttons"]["start"].get("icon")))
	_check((P["assets"] as Dictionary).size() == n0, "登记过的图不多拷一份")
	_check(not bool(slot.get("_hot")), "松手之后槽灭了")
	# ---- 声音：拖到「菜单音乐」那一行的名字上
	_scroll_into_view(music)
	_scroll_into_view(rows[snd])
	await _frames(AFTER)
	var mfile: Control = music.get("_file")
	await _dnd((rows[snd] as Control).get_global_rect().get_center(), mfile.get_global_rect().get_center())
	_check(str(P["menu"].get("music", "")) == want_snd, "声音拖到「菜单音乐」上 -> 换上了")
	# ---- 图拖到声音槽上：不收
	_scroll_into_view(rows[src])
	await _frames(AFTER)
	from = (rows[src] as Control).get_global_rect().get_center()
	await _dnd(from, mfile.get_global_rect().get_center())
	_check(str(P["menu"].get("music", "")) == want_snd, "图拖到声音槽上 -> 不收，还是原来那段")
	# ---- 点一下（不拖）= 预览；从树里再拖 = 预览自己收起
	await _click((rows[src] as Control).get_global_rect().get_center())
	var fs: Control = eng.get("_file_scroll")
	_check(fs.visible, "点一下树里的图 -> 右边换成预览")
	await _move(from)
	await _btn(from, MOUSE_BUTTON_LEFT, true)
	for i in 4:
		await _move_held(from.lerp(to, float(i + 1) / 12.0))
	_check(not fs.visible, "从树里一开始拖 -> 预览收起、回到这一页的设置")
	await _btn(from.lerp(to, 4.0 / 12.0), MOUSE_BUTTON_LEFT, false)
	await _frames(AFTER)
	await _shot("30_file_drag")


## 让检查器里某个控件滚进可见区（它在一根竖着滚的条里）
func _scroll_into_view(c: Control) -> void:
	var q: Node = c.get_parent()
	while q != null and not (q is ScrollContainer):
		q = q.get_parent()
	if q == null:
		return
	var sc := q as ScrollContainer
	var y := c.global_position.y - sc.global_position.y + float(sc.scroll_vertical)
	sc.scroll_vertical = int(maxf(0.0, y - 40.0))


func _walk(root: Node) -> Array:
	var out_: Array = [root]
	var i := 0
	while i < out_.size():
		out_.append_array((out_[i] as Node).get_children())
		i += 1
	return out_


## 画布上某个节点中心的视口坐标
func _node_screen(graph: Control, id: String) -> Vector2:
	var nodes: Dictionary = graph.get("nodes")
	var sp: Vector2 = graph.call("to_screen", nodes[id]["pos"])
	return graph.global_position + sp


# ================================================================ 房间页
func _test_rooms() -> void:
	eng.call("_show_page", "rooms")
	await _frames(AFTER + 4)
	var page: Node = eng.call("page", "rooms")
	var graph: Control = page.get("_graph")
	# **先 fit 一次再算坐标**（2026-09-08 重置版面之后补的）：中间那块画布
	# 比上一版窄了，不 fit 的话最外圈那几间房的屏幕坐标落在画布外面，
	# 合成的鼠标事件直接被视口丢掉 —— 表现是"右键连线没反应"，
	# 看着像功能坏了，其实是探针在画布外面点。
	graph.call("fit")
	await _frames(4)
	var p: Dictionary = eng.call("project")
	var order: Array = p["room_order"]
	var a := String(order[0])
	# **b 要挑"点得到"的那一间，不能写死 order[2]**（2026-09-08）：
	# 重置版面之后画布窄了，fit 出来的缩放更小，卡片在屏幕上会互相压住 ——
	# order[2] 的中心正好被 order[0] 的卡片盖着，右键拖过去 node_at() 返回的
	# 还是 a，成了自己连自己，被 add_link 拒掉。表现是"连线功能坏了"，
	# 其实是探针点在了别人的卡片上。
	# 挑法：屏幕上离 a 最远、而且 node_at() 真能命中它自己的那一间。
	var b := ""
	var best := 0.0
	var pa0 := _node_screen(graph, a)
	for rid in order:
		if String(rid) == a:
			continue
		var sp := _node_screen(graph, String(rid))
		var d := sp.distance_to(pa0)
		# 还要**没有门线**：后面第 3 步要拿它连一条新门线，示例工程里
		# r8/L 和 r10/R 本来就有 —— 挑中那两间的话门线数不会 +1，
		# 看着像"加门线坏了"（2026-09-08 真被这条骗了一轮）。
		if eng.MODEL.has_door(p, String(rid), "L") or eng.MODEL.has_door(p, String(rid), "R"):
			continue
		if d > best and String(graph.call("node_at", sp - graph.global_position)) == String(rid):
			best = d
			b = String(rid)
	if b.is_empty():
		b = String(order[2])
	# ---- 1. 左键拖卡片
	var before: Vector2 = Vector2(float(p["rooms"][a]["pos"]["x"]), float(p["rooms"][a]["pos"]["y"]))
	var sa := _node_screen(graph, a)
	await _drag(sa, sa + Vector2(160, 90), MOUSE_BUTTON_LEFT)
	var after := Vector2(float(p["rooms"][a]["pos"]["x"]), float(p["rooms"][a]["pos"]["y"]))
	_check(after.distance_to(before) > 40.0, "左键拖卡片 -> 房间位置变了 (%s -> %s)" % [before, after])
	_check(String(page.get("_sel")) == a, "拖过之后这间房是选中状态")
	await _shot("01_dragged")
	# ---- 2. 右键房间 -> 房间：地图连线 +1
	var n_edges: int = (p["edges"] as Array).size()
	await _drag(_node_screen(graph, a), _node_screen(graph, b), MOUSE_BUTTON_RIGHT)
	_check((p["edges"] as Array).size() == n_edges + 1, "右键从房间拖到房间 -> 地图连线 +1")
	# 再拖一次 = 取消
	await _drag(_node_screen(graph, a), _node_screen(graph, b), MOUSE_BUTTON_RIGHT)
	_check((p["edges"] as Array).size() == n_edges, "再拖一次 -> 连线取消")
	# ---- 3. 右键房间 -> 保安室：弹菜单，选右门
	var n_doors: int = (p["doors"] as Array).size()
	await _drag(_node_screen(graph, b), _node_screen(graph, "office"), MOUSE_BUTTON_RIGHT)
	var menu: PopupMenu = eng.get("_menu")
	_check(menu.visible and menu.item_count == 2, "右键拖到保安室 -> 弹出左门/右门菜单")
	menu.id_pressed.emit(1)
	menu.hide()
	await _frames(AFTER)
	_check((p["doors"] as Array).size() == n_doors + 1 and eng.MODEL.has_door(p, b, "R"),
			"选「右门」-> 门线 +1 (%s -> R)" % b)
	_check(int(page.get("_sel_edge")) >= 0, "新门线自动选中")
	await _shot("02_doorline")
	# ---- 4. 左键点这条门线的中点
	graph.call("clear_selection")
	page.set("_sel_edge", -1)
	page.call("_inspect")
	await _frames(AFTER)
	var refs: Array = page.get("_edge_ref")
	var idx := -1
	for i in refs.size():
		if refs[i]["kind"] == "door" and refs[i]["i"] == eng.MODEL.find_door(p, b, "R"):
			idx = i
	# 先把这间房拖到左边的空地上 —— 卡片是画在线上面的，房间挨着保安室的话
	# 整条门线都被卡片盖住，那就没有"线"可点了（2026-09-08 实测过一次）。
	var park := graph.global_position + Vector2(160, graph.size.y * 0.30)
	await _drag(_node_screen(graph, b), park, MOUSE_BUTTON_LEFT)
	var edges: Array = graph.get("edges")
	var pts: PackedVector2Array = graph.call("_edge_points", edges[idx])
	# 沿着线找一个**没被卡片盖住**的点（卡片在线上面，点到卡片就是选卡片，那是对的）
	var hit := Vector2.ZERO
	for k in range(1, 40):
		var t := float(k) / 40.0
		var sp := pts[0].lerp(pts[1], t)
		if String(graph.call("node_at", sp)).is_empty() and int(graph.call("edge_at", sp)) == idx:
			hit = graph.global_position + sp
			break
	_check(hit != Vector2.ZERO, "门线上有没被卡片盖住的一段")
	await _click(hit)
	_check(int(page.get("_sel_edge")) == idx, "左键点门线 -> 选中了那条线")
	# ---- 5. Delete 删掉它
	await _key(KEY_DELETE)
	_check((p["doors"] as Array).size() == n_doors, "Delete -> 门线删掉了")
	eng.call("_close_modal")
	await _frames(AFTER)
	# ---- 6. 右键空白 -> 菜单「在这里新建房间」
	var n_rooms: int = (p["rooms"] as Dictionary).size()
	var empty := graph.global_position + Vector2(60, graph.size.y - 60)
	await _click(empty, MOUSE_BUTTON_RIGHT)
	_check(menu.visible and menu.item_count == 1, "右键空白 -> 一项菜单")
	menu.id_pressed.emit(0)
	menu.hide()
	await _frames(AFTER)
	_check((p["rooms"] as Dictionary).size() == n_rooms + 1, "在这里新建房间 -> 房间 +1")
	await _shot("03_newroom")


# ================================================================ 玩偶页
func _test_toys() -> void:
	eng.call("_show_page", "toys")
	await _frames(AFTER + 4)
	var page: Node = eng.call("page", "toys")
	var graph: Control = page.get("_graph")
	var p: Dictionary = eng.call("project")
	var tid := String(page.get("_tid"))
	var toy: Dictionary = p["toys"][tid]
	var order: Array = p["room_order"]
	# 找两间还没有这条边的房
	var a := ""
	var b := ""
	for x in order:
		for y in order:
			if x != y and eng.MODEL.find_path_edge(toy, String(x), String(y)) < 0 and a.is_empty():
				a = String(x)
				b = String(y)
	var n_path: int = (toy["path"] as Array).size()
	await _drag(_node_screen(graph, a), _node_screen(graph, b), MOUSE_BUTTON_RIGHT)
	_check((toy["path"] as Array).size() == n_path + 1, "玩偶页右键点 -> 点：路径边 +1 (%s -> %s)" % [a, b])
	_check(int(page.get("_sel_edge")) >= 0, "新路径边自动选中")
	# 连到没有门的那一侧：拒绝
	var no_door := ""
	for x in order:
		if not eng.MODEL.has_door(p, String(x), "R"):
			no_door = String(x)
			break
	var n2: int = (toy["path"] as Array).size()
	await _drag(_node_screen(graph, no_door), _node_screen(graph, "door_R"), MOUSE_BUTTON_RIGHT)
	_check((toy["path"] as Array).size() == n2, "连到没有门线的右门 -> 拒绝，边数不变")
	# 拖 toy 页的点：房间点是锁着的，不该动
	var before := Vector2(float(p["rooms"][a]["pos"]["x"]), float(p["rooms"][a]["pos"]["y"]))
	var sa := _node_screen(graph, a)
	await _drag(sa, sa + Vector2(120, 80), MOUSE_BUTTON_LEFT)
	var after := Vector2(float(p["rooms"][a]["pos"]["x"]), float(p["rooms"][a]["pos"]["y"]))
	_check(after.distance_to(before) < 0.5, "玩偶页的点锁着，左键拖不动")
	await _shot("04_toys")


# ================================================================ 框选 + 撤回（用户令 2026-09-11）
func _pos(p: Dictionary, id: String) -> Vector2:
	var d: Dictionary = p["office"]["pos"] if id == "office" else p["rooms"][id]["pos"]
	return Vector2(float(d["x"]), float(d["y"]))


## 找一块能拉框的地方：两间房外接框放大一圈，**起点那个角是空白**（不在卡片上、不在线上），
## 终点是对角。返回 {from, to}（视口坐标），找不到给空字典。
func _find_box(graph: Control) -> Dictionary:
	var nodes: Dictionary = graph.get("nodes")
	var zoom: float = graph.get("zoom")
	var ids: Array = []
	for id in nodes.keys():
		if String(nodes[id].get("kind", "")) == "room":
			ids.append(String(id))
	var area := Rect2(Vector2(8, 8), graph.size - Vector2(16, 16))
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var ra: Rect2 = graph.call("_node_rect", ids[i])
			var rb: Rect2 = graph.call("_node_rect", ids[j])
			var sa := Rect2(graph.call("to_screen", ra.position), ra.size * zoom)
			var sb := Rect2(graph.call("to_screen", rb.position), rb.size * zoom)
			var box := sa.merge(sb).grow(24.0)
			var corners := [box.position, Vector2(box.end.x, box.position.y), box.end,
				Vector2(box.position.x, box.end.y)]
			for k in 4:
				var c: Vector2 = corners[k]
				var o: Vector2 = corners[(k + 2) % 4]
				if not (area.has_point(c) and area.has_point(o)):
					continue
				if String(graph.call("node_at", c)) != "" or int(graph.call("edge_at", c)) != -1:
					continue
				return {"from": graph.global_position + c, "to": graph.global_position + o}
	return {}


## 组里某一间身上一个**真点得到它**的点（卡片会互相压住，中心不一定是它自己）
func _grab_point(graph: Control, ids: Array) -> Vector2:
	var zoom: float = graph.get("zoom")
	for id in ids:
		var r: Rect2 = graph.call("_node_rect", String(id))
		var sr := Rect2(graph.call("to_screen", r.position), r.size * zoom)
		for f in [Vector2(0.5, 0.5), Vector2(0.5, 0.2), Vector2(0.2, 0.5), Vector2(0.8, 0.5), Vector2(0.5, 0.8)]:
			var pt: Vector2 = sr.position + sr.size * (f as Vector2)
			if String(graph.call("node_at", pt)) == String(id) and Rect2(Vector2.ZERO, graph.size).has_point(pt):
				return graph.global_position + pt
	return Vector2.INF


## 对话框里按「确定」
func _modal_ok() -> bool:
	var m: Node = eng.get("_modal")
	if m == null or not is_instance_valid(m):
		return false
	var want := TranslationServer.translate("FE_OK")
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).text == want:
			(n as Button).pressed.emit()
			return true
		stack.append_array(n.get_children())
	return false


func _test_marquee_undo() -> void:
	eng.call("_show_page", "rooms")
	await _frames(AFTER + 4)
	var page: Node = eng.call("page", "rooms")
	var graph: Control = page.get("_graph")
	graph.call("fit")
	await _frames(4)
	var p: Dictionary = eng.call("project")
	# ---- 1. 左键在空白处拉框
	var box := _find_box(graph)
	_check(not box.is_empty(), "画布上找得到一块能拉框的空白")
	if box.is_empty():
		return
	await _drag(box["from"], box["to"], MOUSE_BUTTON_LEFT)
	var many: Array = (graph.get("sel_many") as Array).duplicate()
	_check(many.size() >= 2, "左键拉框 -> 一次选中 %d 个（至少 2 个）" % many.size())
	_check(String(page.get("_sel")) == "" and int(page.get("_sel_edge")) == -1, "框选之后没有单选的那一个")
	var right: Node = page.get("_right")
	_check(right.get_child_count() == 2, "框选之后检查器不显示属性（只剩一句选了几个 + 一句说明，实际 %d 件）"
			% right.get_child_count())
	var map_many: Array = (eng.get("_map") as Node).get("sel_many")
	_check(map_many.size() == many.size(), "地图上这一组一起垫底色（%d / %d）" % [map_many.size(), many.size()])
	await _shot("05_marquee")
	if many.size() < 2:
		return
	# ---- 2. 按住组里一间拖：整组一起挪，挪的距离一样
	var before := {}
	for id in many:
		before[id] = _pos(p, String(id))
	var grab := _grab_point(graph, many)
	_check(grab != Vector2.INF, "组里有一间身上点得到")
	if grab == Vector2.INF:
		return
	await _drag(grab, grab + Vector2(140, 70), MOUSE_BUTTON_LEFT)
	var after := {}
	var d0 := Vector2.ZERO
	var same := true
	for i in many.size():
		var id := String(many[i])
		after[id] = _pos(p, id)
		var d: Vector2 = (after[id] as Vector2) - (before[id] as Vector2)
		if i == 0:
			d0 = d
		elif d.distance_to(d0) > 0.5:
			same = false
	_check(d0.length() > 20.0 and same, "按住一间拖 -> %d 个一起挪了同样的距离 %s" % [many.size(), d0])
	_check((graph.get("sel_many") as Array).size() == many.size(), "拖完还是那一组")
	# ---- 3. Ctrl+Z：整组回原位（拖一次 = 一步）；Ctrl+Y：再回来
	await _key_mod(KEY_Z, true)
	var back := true
	for id in many:
		if _pos(p, String(id)).distance_to(before[id]) > 0.5:
			back = false
	_check(back, "Ctrl+Z -> 这一组全部回到拖之前（一下撤回整组）")
	_check((graph.get("sel_many") as Array).size() == many.size(), "撤回之后还是选着那一组")
	await _key_mod(KEY_Y, true)
	var fwd := true
	for id in many:
		if _pos(p, String(id)).distance_to(after[id]) > 0.5:
			fwd = false
	_check(fwd, "Ctrl+Y -> 又回到拖之后")
	await _key_mod(KEY_Z, true)
	await _key_mod(KEY_Z, true, true)
	var fwd2 := true
	for id in many:
		if _pos(p, String(id)).distance_to(after[id]) > 0.5:
			fwd2 = false
	_check(fwd2, "Ctrl+Shift+Z 也是恢复")
	# ---- 4. 按一下组里的一间、不拖：只选它
	grab = _grab_point(graph, many)
	var hit := String(graph.call("node_at", grab - graph.global_position))
	await _click(grab)
	_check((graph.get("sel_many") as Array).is_empty() and String(page.get("_sel")) == hit,
			"点一下组里的一间（没拖）-> 只选它（%s）" % hit)
	# ---- 5. 框选 + Delete：一起删；Ctrl+Z 房间和经过它们的玩偶路径全回来
	box = _find_box(graph)
	if box.is_empty():
		_check(false, "挪过之后还找得到能拉框的空白")
		return
	await _drag(box["from"], box["to"], MOUSE_BUTTON_LEFT)
	var del_ids: Array = []
	for id in (graph.get("sel_many") as Array):
		if String(id) != "office":
			del_ids.append(String(id))
	var n_rooms: int = (p["rooms"] as Dictionary).size()
	var order_before := JSON.stringify(p["room_order"])
	var toys_before := JSON.stringify(p["toys"])
	var doors_before := JSON.stringify(p["doors"])
	await _key(KEY_DELETE)
	_check(_modal_ok(), "框选 + Delete -> 弹出确认框")
	await _frames(AFTER)
	_check((p["rooms"] as Dictionary).size() == n_rooms - del_ids.size(),
			"确认之后一起删了 %d 间（%d -> %d）" % [del_ids.size(), n_rooms, (p["rooms"] as Dictionary).size()])
	await _key_mod(KEY_Z, true)
	_check((p["rooms"] as Dictionary).size() == n_rooms and JSON.stringify(p["room_order"]) == order_before,
			"Ctrl+Z -> 删掉的房间全回来了，顺序也对")
	_check(JSON.stringify(p["toys"]) == toys_before and JSON.stringify(p["doors"]) == doors_before,
			"Ctrl+Z -> 经过它们的玩偶路径、门线也全回来了")
	await _shot("06_undo_delete")
	# ---- 6. 在别的页面按 Ctrl+Z：跳回做那一步的那一页；撤回新建房间之后编号不往回退
	page.call("new_room_center")
	await _frames(AFTER)
	var n2: int = (p["rooms"] as Dictionary).size()
	var c_room := int(p["counters"].get("room", 0))
	eng.call("_show_page", "toys")
	await _frames(AFTER)
	await _key_mod(KEY_Z, true)
	_check(String(eng.get("_cur")) == "rooms", "在第 5 步按 Ctrl+Z -> 跳回第 4 步（那一步是在那儿做的）")
	_check((p["rooms"] as Dictionary).size() == n2 - 1, "新建的那间房撤掉了")
	_check(int(p["counters"].get("room", 0)) == c_room,
			"撤回之后编号不往回退（%d）：再建一间不会跟撤掉的那间撞号" % int(p["counters"].get("room", 0)))
	# ---- 7. 对话框开着的时候 Ctrl+Z 不动
	# 比整份房间（含位置）：撤回栈顶这会儿是前面那几次挪位置，只数房间数看不出来
	var rooms_now := JSON.stringify(p["rooms"])
	eng.call("confirm", "probe", func(): pass)
	await _frames(2)
	await _key_mod(KEY_Z, true)
	_check(JSON.stringify(p["rooms"]) == rooms_now, "对话框开着时 Ctrl+Z 不撤")
	eng.call("_close_modal")
	await _frames(AFTER)

