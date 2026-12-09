extends "res://code/engine/eng_page.gd"

## 页 4 —— 房间节点图（用户令：「可拖拽的图节点 + 线，点线设置进攻速度；一开始只有
## 保安室 + 一个房间 + 2 条线代表门防御；每个节点里是房间图集 + 多久播下一张；
## 右键添加连线；有地图预览」）
##
##     左键拖卡片      挪房间（位置同时就是地图布局）
##     右键从 A 拖到 B  A、B 都是房间 -> 物理连线（地图上画线 / 可复制成玩偶路径）
##                     一头是保安室   -> 弹出「左门 / 右门」，建一条**门线**
##     左键点一条线    右边出现它的设置：门线 = 到门后多久进攻（进攻速度）+ 随机范围
##     右键点空白      在这里新建房间
##     Delete          删掉选中的房间 / 线
##     左键拖空白      拉一个框，一次选好几间（用户令 2026-09-11）；**属性不显示**，
##                     按住其中一间拖就一起挪，Delete 一起删；Shift / Ctrl 点 = 加选 / 减选
##     中键拖 / 空格+左键拖  挪画面（左键拖空白让给了拉框）
##
## 卡片里那张缩略图就是房间图集，多张会按间隔轮播（跟导出的监控画面一样）。

const GRAPH := preload("res://code/engine/eng_graph.gd")
const INSP := preload("res://code/engine/eng_insp.gd")

var _graph: Control
var _right: VBoxContainer
var _edge_ref: Array = []          # 画布边序号 -> {"kind": "door"|"link", "i": 项目数组下标}
var _sel := ""                     # "office" / 房间 id / ""
var _sel_edge := -1
var _fitted := false
var _pending_link := ""            # 等着选左门右门的那间房


func build() -> void:
	var cols := split(self)
	var left: VBoxContainer = cols[0]
	_right = cols[1]
	# 按钮上视图标题栏那条（Unity 的场景视图工具条就在标签右边）
	var bar := toolbar()
	var add := W.button(bar, "FE_NEW_ROOM", true)
	add.pressed.connect(new_room_center)
	var fit := W.button(bar, "FE_FIT_VIEW", false)
	fit.pressed.connect(func(): _graph.fit())
	# **操作说明（FE_ROOMS_BAR_HINT）2026-09-09 加回来了**，用户令：
	#「引擎房间页面说明 点击节点后右键可以添加路径（在第 4 步页面添加）」。
	#
	# 2026-09-08 撤过一次，理由是「右边『怎么用』还列着五条，三处说同一件事」。
	# **那条理由站不住**：右边那块是检查器，**一选中东西就被顶掉了** ——
	# 截图 10_rooms_office 里点了保安室，整块「怎么用」就没了。
	# 而「右键连线」恰恰是选中一个节点之后才想干的事，那会儿说明已经不在了。
	# 所以这一句要**常驻**在画布上方，不跟着选中状态走。
	#
	# 只写**右键那两个动作**，不写左键拖卡片、也不写点线改设置 ——
	# 那两件一试就会，右键是猜不出来的。少一行就少占一行画布
	#（用户令 2026-09-08「不要显得太拥挤」）。
	#
	# 挂的位置**不是工具条**（bar_root 跟步骤标题同一行，塞长句子会把标题
	# 挤成一条缝 —— 英文档尤其，见 engine.gd 文件头那条「抬头是两行不是两列」），
	# 而是画布**正上方**、页面自己这一列里。
	#
	# 用 `W.note()` 而不是 `W.head()`：它是 TINY + 暗色 + **自动换行**。
	# 自动换行这条同时也是防线 —— engine_walk 的量宽体检会跳过 autowrap 的
	# Label，因为它本来就不会横着溢出（英文那句 128 个字符，不换行必超框）。
	W.note(left, "FE_ROOMS_BAR_HINT")
	_graph = GRAPH.new()
	_graph.mode = GRAPH.Mode.CARDS
	_graph.box_select = true
	_graph.nodes_selected.connect(_on_many)
	_graph.node_selected.connect(_on_node)
	_graph.edge_selected.connect(_on_edge)
	_graph.node_moved.connect(_on_moved)
	_graph.link_request.connect(_on_link)
	_graph.node_context.connect(_on_node_menu)
	_graph.canvas_context.connect(_on_canvas_menu)
	_graph.delete_request.connect(_on_delete)
	left.add_child(_graph)


## **地图不在这一页里了**（2026-09-08 重置版面，用户令「地图是要一直在
## 某个窗口显示的」）：它归 engine.gd，常驻在右边那一列的上半截，
## 六个步骤里都看得见。代码搬去了 `code/engine/eng_map.gd`，
## 这一页改完位置只要喊 `ctx.sync_outline()`，那边就会重画。


## 层级树点了一间房 / 保安室
func select_object(id: String) -> void:
	if id != "office" and not p()["rooms"].has(id):
		return
	_graph.select_node(id)
	_sel = id
	_sel_edge = -1
	_inspect()


func selected_object() -> String:
	return _sel


## 框选的那一组（engine.gd 拿去让地图一起垫底色）
func selected_many() -> Array:
	return _graph.sel_many.duplicate()


## 层级树 / 菜单栏叫的
func new_room_center() -> void:
	_new_room(_graph.to_graph(_graph.size * 0.5))


func del_room(rid: String) -> void:
	_del_room(rid)


func shown() -> void:
	refresh()
	if not _fitted:
		_fitted = true
		# 画布这一帧还没排版（size 是 0），等一帧再 fit
		await get_tree().process_frame
		_graph.fit()


func refresh() -> void:
	_sync_graph()
	_inspect()


# ================================================================ 画布数据
func _frames(set: Dictionary) -> Array:
	var out: Array = []
	var imgs: Array = set.get("images", [])
	for i in mini(imgs.size(), 8):
		out.append(STORE.thumb(p(), String(imgs[i])))
	return out


func _sync_graph() -> void:
	var P := p()
	var nodes := {}
	var O: Dictionary = P["office"]
	nodes["office"] = {"pos": Vector2(float(O["pos"]["x"]), float(O["pos"]["y"])),
		"label": tr("FE_OFFICE"), "kind": "office", "frames": _frames(O),
		"interval": float(O["interval"]),
		"sub": tr("FE_N_DOORS") % (P["doors"] as Array).size()}
	for rid in P["room_order"]:
		var r: Dictionary = P["rooms"][rid]
		var extra := tr("FE_N_IMAGES") % (r["images"] as Array).size()
		if not bool(r["camera"]):
			extra += "  " + tr("FE_NO_CAMERA")
		nodes[rid] = {"pos": Vector2(float(r["pos"]["x"]), float(r["pos"]["y"])),
			"label": String(r["name"]), "kind": "room", "frames": _frames(r),
			"interval": float(r["interval"]), "sub": String(r["code"]), "extra": extra}
	var edges: Array = []
	_edge_ref.clear()
	var links: Array = P["edges"]
	for i in links.size():
		var e: Dictionary = links[i]
		edges.append({"a": e["a"], "b": e["b"], "directed": false, "kind": "link", "label": ""})
		_edge_ref.append({"kind": "link", "i": i})
	var doors: Array = P["doors"]
	for i in doors.size():
		var d: Dictionary = doors[i]
		edges.append({"a": d["room"], "b": "office", "side": d["side"], "directed": false,
			"kind": "door",
			"label": "%s  %s" % [tr("FE_SIDE_" + String(d["side"])), tr("FE_WAIT_S") % float(d["wait"])]})
		_edge_ref.append({"kind": "door", "i": i})
	_graph.set_data(nodes, edges)
	ctx.sync_outline()


# ================================================================ 画布事件
func _on_node(id: String) -> void:
	_sel = id
	_sel_edge = -1
	_inspect()
	ctx.sync_outline()


## 框选 / Shift 点出了一组（两个以上）
func _on_many(_ids: Array) -> void:
	_sel = ""
	_sel_edge = -1
	_inspect()
	ctx.sync_outline()


func _on_edge(i: int) -> void:
	_sel_edge = i
	_sel = ""
	_inspect()
	ctx.sync_outline()


func _on_moved(id: String, pos: Vector2) -> void:
	var P := p()
	if id == "office":
		P["office"]["pos"] = {"x": pos.x, "y": pos.y}
	elif P["rooms"].has(id):
		P["rooms"][id]["pos"] = {"x": pos.x, "y": pos.y}
	dirty()
	# 挪一间房 = 地图跟着变，**同一帧就要看见** —— 这是常驻地图最主要的用处。
	ctx.sync_outline()


func _on_link(a: String, b: String) -> void:
	if a == "office" and b == "office":
		return
	if a == "office" or b == "office":
		var room := b if a == "office" else a
		_pending_link = room
		ctx.menu([["FE_LINK_DOOR_L", func(): _add_door(room, "L")],
			["FE_LINK_DOOR_R", func(): _add_door(room, "R")]], get_global_mouse_position())
		return
	var added := MODEL.toggle_edge(p(), a, b)
	ctx.say(tr("FE_LINK_ADDED") if added else tr("FE_LINK_REMOVED"))
	dirty()
	refresh()


func _add_door(room: String, side: String) -> void:
	if MODEL.has_door(p(), room, side):
		ctx.say(tr("FE_DOOR_EXISTS"))
		return
	MODEL.add_door(p(), room, side)
	dirty()
	refresh()
	# 选中刚建的那条线
	for i in _edge_ref.size():
		var r: Dictionary = _edge_ref[i]
		if r["kind"] == "door" and r["i"] == MODEL.find_door(p(), room, side):
			_graph.select_edge(i)
			_on_edge(i)
			break


func _on_node_menu(id: String, at: Vector2) -> void:
	_graph.select_node(id)
	_sel = id
	_sel_edge = -1
	_inspect()
	if id == "office":
		ctx.menu([["FE_NEW_ROOM", func(): _new_room(_graph.to_graph(_graph.size * 0.5))]], at)
		return
	var items: Array = []
	items.append(["FE_LINK_DOOR_L", func(): _add_door(id, "L")])
	items.append(["FE_LINK_DOOR_R", func(): _add_door(id, "R")])
	items.append(["FE_DEL_ROOM", func(): _del_room(id)])
	ctx.menu(items, at)


func _on_canvas_menu(gpos: Vector2, at: Vector2) -> void:
	ctx.menu([["FE_NEW_ROOM_HERE", func(): _new_room(gpos)]], at)


func _on_delete() -> void:
	if typing():
		return
	# 框选的一组：一起删（保安室删不了，跳过它）。只剩一间就走平常那个确认框
	if _graph.sel_many.size() >= 2:
		var rooms: Array[String] = []
		for id in _graph.sel_many:
			if id != "office" and p()["rooms"].has(id):
				rooms.append(id)
		if rooms.size() == 1:
			_del_room(rooms[0])
		elif rooms.size() > 1:
			ctx.confirm(tr("FE_CONFIRM_DEL_ROOMS") % rooms.size(), func():
				for rid in rooms:
					MODEL.del_room(p(), rid)
				_graph.clear_selection()
				_sel = ""
				dirty()
				refresh())
		return
	if _sel != "" and _sel != "office":
		_del_room(_sel)
	elif _sel_edge >= 0:
		_del_edge(_sel_edge)


func _new_room(gpos: Vector2) -> void:
	var rid := MODEL.add_room(p(), "", gpos)
	dirty()
	refresh()
	_graph.select_node(rid)
	_on_node(rid)


func _del_room(rid: String) -> void:
	ctx.confirm(tr("FE_CONFIRM_DEL_ROOM") % MODEL.room_name(p(), rid), func():
		MODEL.del_room(p(), rid)
		_sel = ""
		dirty()
		refresh())


func _del_edge(i: int) -> void:
	if i < 0 or i >= _edge_ref.size():
		return
	var r: Dictionary = _edge_ref[i]
	var P := p()
	if r["kind"] == "door":
		var d: Dictionary = P["doors"][int(r["i"])]
		MODEL.del_door(P, String(d["room"]), String(d["side"]))
	else:
		(P["edges"] as Array).remove_at(int(r["i"]))
	_sel_edge = -1
	dirty()
	refresh()


# ================================================================ 检查器
func _inspect() -> void:
	clear(_right)
	if _graph.sel_many.size() >= 2:
		_inspect_many()
	elif _sel == "office":
		_inspect_office()
	elif _sel != "" and p()["rooms"].has(_sel):
		_inspect_room(_sel)
	elif _sel_edge >= 0 and _sel_edge < _edge_ref.size():
		_inspect_edge(_sel_edge)
	else:
		_inspect_none()


## 框选了好几间：**不显示属性**（用户令 2026-09-11「属性不会显示，但是可以一起移动」）。
## 只说一句选了几个、能拿它们干什么 —— 这一块要是空着，小孩会以为框选没成功。
func _inspect_many() -> void:
	var t := Label.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put_fit(t, tr("FE_MULTI_N") % _graph.sel_many.size(), UI.S_BODY)
	UI.tint(t, UI.C_KEY)
	_right.add_child(t)
	W.note(_right, "FE_MULTI_NOTE")


func _inspect_none() -> void:
	W.head(_right, "FE_ROOMS_HOWTO")
	for k in ["FE_ROOMS_HOWTO_1", "FE_ROOMS_HOWTO_2", "FE_ROOMS_HOWTO_3", "FE_ROOMS_HOWTO_4",
			"FE_ROOMS_HOWTO_5", "FE_ROOMS_HOWTO_6"]:
		W.note(_right, k)
	gap(_right)
	var b := W.button(_right, "FE_NEW_ROOM", true)
	b.pressed.connect(func(): _new_room(_graph.to_graph(_graph.size * 0.5)))


func _inspect_office() -> void:
	var O: Dictionary = p()["office"]
	W.head(_right, "FE_OFFICE")
	W.note(_right, "FE_OFFICE_NOTE")
	var box := W.ImageSetBox.new(ctx, O, true, "security office interior seen from the guard's chair, wide panorama, night")
	box.changed.connect(func(): dirty(); _sync_graph())
	_right.add_child(box)
	var pan := W.Toggle.new(bool(O["pan"]))
	pan.changed.connect(func(v: bool): O["pan"] = v; dirty())
	W.row(_right, "FE_OFFICE_PAN", pan, "FE_OFFICE_PAN_HELP")
	gap(_right)
	W.head(_right, "FE_OFFICE_BLACKOUT")
	W.note(_right, "FE_OFFICE_BLACKOUT_NOTE")
	var bo := W.ImageSetBox.new(ctx, O["blackout"], true, "the same security office with all lights off, pitch dark")
	bo.changed.connect(dirty)
	_right.add_child(bo)
	for side in MODEL.SIDES:
		gap(_right)
		W.head(_right, "FE_DOOR_" + side)
		var D: Dictionary = O["doors"][side]
		# 这两句说明**要自动换行**：「关门图」那句不换行是 1008 宽，比检查器宽，
		# 整根竖条被它撑出去、右边一截全切掉（2026-09-10 走查按选中保安室量出来的）
		var lab1 := Label.new()
		lab1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab1.set_meta(&"i18n_key", "FE_DOOR_CLOSED_IMG")
		UI.put(lab1, tr("FE_DOOR_CLOSED_IMG"), UI.S_TINY)
		UI.tint(lab1, UI.C_INK)
		_right.add_child(lab1)
		var closed := W.ImageSetBox.new(ctx, D["closed"], true, "transparent png overlay of a closed metal door shutter")
		closed.changed.connect(dirty)
		_right.add_child(closed)
		# 「开灯时叠的图」和「灯按钮」2026-09-11 删了（用户令「删除灯按钮 不需要灯」）
		_area_placer(D, side)
		_button_placer(D, "button", "FE_KIND_DOOR_BTN", side)


## 门按钮：一节能折的属性（照 Godot 的检查器），里面是摆位器 + 位置 / 尺寸 / 旋转 + 图标。
##
## 用户令 2026-09-10：「关门开门按钮可以显示位置 旋转 大小 图标自定义」「会有地方显示
## 这些 ui 的属性，并且布局参考 godot」。（原来还有一颗同样画法的灯按钮，2026-09-11 删了。）
## 第 6 步夜班画面上也能直接点中这几颗按钮，改的是**同一份数**（office.doors.*）。
##
## **转过的按钮点起来也是转过的**：engine.js 按转过的矩形算命中（inRot），
## 看到的就是点得到的 —— 不会出现值班室转头透视那种「看到的 ≠ 点到的」。
func _button_placer(D: Dictionary, key: String, kind_key: String, side: String) -> void:
	var B: Dictionary = D[key]
	var sec := INSP.Section.new(kind_key, tr("FE_DOOR_" + side))
	_right.add_child(sec)
	var pl := W.Placer.new()
	pl.custom_minimum_size = Vector2(INSPECTOR_W - 80, 300)
	var O: Dictionary = p()["office"]
	var imgs: Array = O["images"]
	pl.bg = STORE.texture(p(), String(imgs[0])) if not imgs.is_empty() else null
	pl.fallback_size = Vector2(float(O["w"]), float(O["h"]))
	pl.marker_size = Vector2(float(B["w"]), float(B["h"]))
	# 有图标就把图标画进按钮那一块（拉满宽高 —— 游戏里就是这么画的）
	pl.stretch = true
	pl.marker = _icon_tex(B)
	pl.rot = float(B.get("rot", 0.0))
	pl.set_marker_pos(float(B["x"]), float(B["y"]))
	sec.body.add_child(pl)
	var pos := INSP.Vec2.new(float(B["x"]), float(B["y"]), Vector2(-4000, -4000), Vector2(8000, 8000))
	pos.changed.connect(func(x: float, y: float):
		B["x"] = x
		B["y"] = y
		pl.set_marker_pos(x, y)
		dirty())
	INSP.row(sec.body, "FE_P_POS", pos, "FE_P_POS_BTN_HELP")
	pl.moving.connect(func(x: float, y: float): pos.set_values(x, y))
	pl.moved.connect(func(x: float, y: float): B["x"] = x; B["y"] = y; pos.set_values(x, y); dirty())
	var wh := INSP.Vec2.new(float(B["w"]), float(B["h"]), Vector2(20, 20), Vector2(800, 800), 1.0, 0,
			PackedStringArray(["w", "h"]))
	wh.changed.connect(func(w: float, h: float):
		B["w"] = w
		B["h"] = h
		pl.marker_size = Vector2(w, h)
		pl.queue_redraw()
		dirty())
	INSP.row(sec.body, "FE_P_WH", wh)
	var rot := INSP.Rot.new(float(B.get("rot", 0.0)))
	rot.changed.connect(func(v: float): B["rot"] = v; pl.rot = v; pl.queue_redraw(); dirty())
	INSP.row(sec.body, "FE_P_ROT", rot)
	var ic := W.ImageSlot.new(ctx, B, "icon", "FE_BTN_ICON")
	ic.changed.connect(func():
		var tex := _icon_tex(B)
		pl.marker = tex
		# 换了图标：**高按图标的比例重算**（宽不动），不然图会被拉扁 / 拉长
		if tex != null and tex.get_width() > 0:
			B["h"] = clampf(roundf(float(B["w"]) * tex.get_height() / tex.get_width()), 20.0, 800.0)
			wh.set_values(float(B["w"]), float(B["h"]))
			pl.marker_size.y = float(B["h"])
		pl.queue_redraw()
		dirty())
	INSP.image_row(sec.body, ic)
	var ic2 := W.ImageSlot.new(ctx, B, "icon_on", "FE_BTN_ICON_ON")
	ic2.changed.connect(dirty)
	INSP.image_row(sec.body, ic2)
	W.note(sec.body, "FE_BTN_ICON_NOTE")
	# 这扇门自己的关门音 / 开门音（用户令 2026-09-12）。第 6 步画面上点中门按钮时属性面板里
	# 也有同样两个槽，改的是同一份数（office.doors.*.button）
	for pair: Array in [["sound", "FE_P_SND_SHUT"], ["sound_open", "FE_P_SND_OPEN"]]:
		var snd := W.AudioSlot.new(ctx, B, String(pair[0]), String(pair[1]))
		snd.changed.connect(dirty)
		INSP.image_row(sec.body, snd)
	W.note(sec.body, "FE_P_SOUND_NOTE")


func _icon_tex(B: Dictionary) -> Texture2D:
	var aid: Variant = B.get("icon")
	if not (aid is String) or String(aid).is_empty():
		return null
	return STORE.texture(p(), String(aid))


## 关门暗板：没放「关门图」的时候，关门就在门口画一块暗板（engine.js 的 `d.area`）。
##
## 运行时一直读着 `doors.L/R.area`，但编辑器里从来没给过这一项（2026-09-10 接上）。
## **area 是 null = 按办公室大小自动算**（旧项目都是这样），一动它才存成具体的数；
## 「放回原处」再清回 null。它**不是**夜班画面上能点中的东西（用户令 2026-09-10
## 「灯和门按钮是可选中元素，灯和门不是」），只在这里摆。灯 2026-09-11 整个删了。
func _area_placer(D: Dictionary, side: String) -> void:
	var O: Dictionary = p()["office"]
	var imgs: Array = O["images"]
	var bg: Texture2D = STORE.texture(p(), String(imgs[0])) if not imgs.is_empty() else null
	var isz := Vector2(bg.get_size()) if bg != null else Vector2(float(O["w"]), float(O["h"]))
	# 跟 engine.js 的兜底一模一样：左门在 16%、右门在 84%，宽 16%、高 80%
	var auto := {"x": isz.x * (0.16 if side == "L" else 0.84), "y": isz.y * 0.5,
		"w": isz.x * 0.16, "h": isz.y * 0.8}
	var cur: Dictionary = D["area"] if D.get("area") is Dictionary else auto
	var sec := INSP.Section.new("FE_KIND_PANEL", tr("FE_DOOR_" + side))
	_right.add_child(sec)
	W.note(sec.body, "FE_DOOR_PANEL_NOTE")
	var pl := W.Placer.new()
	pl.custom_minimum_size = Vector2(INSPECTOR_W - 80, 300)
	pl.bg = bg
	pl.fallback_size = isz
	pl.marker_size = Vector2(float(cur["w"]), float(cur["h"]))
	pl.fill = Color(20 / 255.0, 20 / 255.0, 24 / 255.0, 0.9)
	pl.set_marker_pos(float(cur["x"]), float(cur["y"]))
	sec.body.add_child(pl)
	var own := func() -> Dictionary:
		if not (D.get("area") is Dictionary):
			D["area"] = auto.duplicate()
		return D["area"]
	var pos := INSP.Vec2.new(float(cur["x"]), float(cur["y"]), Vector2(-8000, -8000), Vector2(16000, 16000))
	pos.changed.connect(func(x: float, y: float):
		var a: Dictionary = own.call()
		a["x"] = x
		a["y"] = y
		pl.set_marker_pos(x, y)
		dirty())
	INSP.row(sec.body, "FE_P_POS", pos)
	pl.moving.connect(func(x: float, y: float): pos.set_values(x, y))
	pl.moved.connect(func(x: float, y: float):
		var a: Dictionary = own.call()
		a["x"] = x
		a["y"] = y
		pos.set_values(x, y)
		dirty())
	var wh := INSP.Vec2.new(float(cur["w"]), float(cur["h"]), Vector2(10, 10), Vector2(8000, 8000), 1.0, 0,
			PackedStringArray(["w", "h"]))
	wh.changed.connect(func(w: float, h: float):
		var a: Dictionary = own.call()
		a["w"] = w
		a["h"] = h
		pl.marker_size = Vector2(w, h)
		pl.queue_redraw()
		dirty())
	INSP.row(sec.body, "FE_P_WH", wh)
	var rst := W.button(sec.body, "FE_RESET_ONE", false)
	rst.pressed.connect(func():
		D["area"] = null
		pl.marker_size = Vector2(float(auto["w"]), float(auto["h"]))
		pl.set_marker_pos(float(auto["x"]), float(auto["y"]))
		pos.set_values(float(auto["x"]), float(auto["y"]))
		wh.set_values(float(auto["w"]), float(auto["h"]))
		dirty())


func _inspect_room(rid: String) -> void:
	var R: Dictionary = p()["rooms"][rid]
	W.head(_right, "FE_ROOM")
	var name := W.TextBox.new(String(R["name"]))
	name.changed.connect(func(t: String): R["name"] = t; dirty(); _sync_graph())
	W.row(_right, "FE_ROOM_NAME", name)
	var code := Label.new()
	code.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put(code, String(R["code"]), UI.S_TINY)
	UI.tint(code, UI.C_KEY)
	W.row(_right, "FE_ROOM_CODE", code, "FE_ROOM_CODE_HELP")
	var cam := W.Toggle.new(bool(R["camera"]))
	cam.changed.connect(func(v: bool): R["camera"] = v; dirty(); _sync_graph())
	W.row(_right, "FE_ROOM_CAMERA", cam, "FE_ROOM_CAMERA_HELP")
	gap(_right)
	W.head(_right, "FE_ROOM_IMAGES")
	W.note(_right, "FE_ROOM_IMAGES_NOTE")
	var box := W.ImageSetBox.new(ctx, R, true, "security camera view of a room in a closed building at night, empty")
	box.changed.connect(func(): dirty(); _sync_graph())
	_right.add_child(box)
	gap(_right)
	# 地图上那颗机位按钮（用户令 2026-09-12「每个监控地图每个房间应该是都有一个按钮 并且可以自定义材质」）：
	# 一间房一颗，不放图就画默认那颗。放了图**地图上当场就换**（`_sync_graph` 会让 MapView 重画）
	W.head(_right, "FE_ROOM_MAPBTN")
	W.note(_right, "FE_ROOM_MAPBTN_NOTE")
	var MB: Dictionary = MODEL.map_button_of(R)
	var mb1 := W.ImageSlot.new(ctx, MB, "icon", "FE_BTN_ICON")
	mb1.changed.connect(func(): dirty(); _sync_graph())
	_right.add_child(mb1)
	var mb2 := W.ImageSlot.new(ctx, MB, "icon_on", "FE_ROOM_MAPBTN_ON")
	mb2.changed.connect(func(): dirty(); _sync_graph())
	_right.add_child(mb2)
	# 点这颗、切到这一台时那一声（空着 = 第 6 步「音效」里的「切换机位」）
	var mb3 := W.AudioSlot.new(ctx, MB, "sound", "FE_P_SND_SWITCH")
	mb3.changed.connect(dirty)
	_right.add_child(mb3)
	gap(_right)
	W.head(_right, "FE_ROOM_DOORS")
	W.note(_right, "FE_ROOM_DOORS_NOTE")
	for side in MODEL.SIDES:
		var t := W.Toggle.new(MODEL.has_door(p(), rid, side))
		t.changed.connect(func(v: bool):
			if v:
				MODEL.add_door(p(), rid, side)
			else:
				MODEL.del_door(p(), rid, side)
			dirty()
			refresh())
		W.row(_right, "FE_LINK_DOOR_" + side, t)
	gap(_right)
	# 挪顺序（机位编号跟着顺序走）
	var order: Array = p()["room_order"]
	var idx := order.find(rid)
	var ord := HBoxContainer.new()
	ord.add_theme_constant_override("separation", 10)
	var up := W.button(ord, "FE_ORDER_UP", false)
	up.disabled = idx <= 0
	up.pressed.connect(func(): _reorder(rid, -1))
	var down := W.button(ord, "FE_ORDER_DOWN", false)
	down.disabled = idx >= order.size() - 1
	down.pressed.connect(func(): _reorder(rid, 1))
	W.row(_right, "FE_ROOM_ORDER", ord, "FE_ROOM_ORDER_HELP")
	gap(_right)
	var del := W.button(_right, "FE_DEL_ROOM", false)
	del.pressed.connect(func(): _del_room(rid))


func _reorder(rid: String, d: int) -> void:
	var order: Array = p()["room_order"]
	var i := order.find(rid)
	var j := i + d
	if i < 0 or j < 0 or j >= order.size():
		return
	order[i] = order[j]
	order[j] = rid
	MODEL.renumber_codes(p())
	dirty()
	refresh()


func _inspect_edge(i: int) -> void:
	var r: Dictionary = _edge_ref[i]
	var P := p()
	if r["kind"] == "door":
		var d: Dictionary = P["doors"][int(r["i"])]
		W.head(_right, "FE_DOOR_LINE")
		var who := Label.new()
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.put_fit(who, "%s  ->  %s" % [MODEL.room_name(P, String(d["room"])), tr("FE_SIDE_" + String(d["side"]))], UI.S_TINY)
		UI.tint(who, UI.C_KEY)
		_right.add_child(who)
		W.note(_right, "FE_DOOR_LINE_NOTE")
		var wait := W.Stepper.new(float(d["wait"]), 0.5, 120.0, 0.5, 1)
		wait.changed.connect(func(v: float): d["wait"] = v; dirty(); _sync_graph())
		W.row(_right, "FE_DOOR_WAIT", wait, "FE_DOOR_WAIT_HELP")
		var rr: Array = d["wait_rand"]
		var lo := W.Stepper.new(float(rr[0]), 0.1, 5.0, 0.1, 2)
		lo.changed.connect(func(v: float): rr[0] = v; dirty())
		W.row(_right, "FE_RAND_LO", lo, "FE_RAND_HELP")
		var hi := W.Stepper.new(float(rr[1]), 0.1, 5.0, 0.1, 2)
		hi.changed.connect(func(v: float): rr[1] = v; dirty())
		W.row(_right, "FE_RAND_HI", hi, "FE_RAND_HELP")
	else:
		var e: Dictionary = P["edges"][int(r["i"])]
		W.head(_right, "FE_LINK_LINE")
		var who := Label.new()
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UI.put_fit(who, "%s  --  %s" % [MODEL.room_name(P, String(e["a"])), MODEL.room_name(P, String(e["b"]))], UI.S_TINY)
		UI.tint(who, UI.C_KEY)
		_right.add_child(who)
		W.note(_right, "FE_LINK_LINE_NOTE")
	gap(_right)
	var del := W.button(_right, "FE_DEL_LINE", false)
	del.pressed.connect(func(): _del_edge(i))
