extends "res://code/engine/eng_page.gd"

## 页 5 —— 玩偶（用户令：「地图上一个个点，连接它到保安室；设置去下一个房间的时间 +
## 时间的随机倍数范围；每个节点里是玩偶图集 + 多久播下一张 + 玩偶在房间的 xy 位置
## （可拖动）+ 去下一个房间的权重」）
##
##     左边一列        玩偶列表（新建 / 选中 / 删除在右边）
##     中间的点图      房间 = 圆点（位置跟页 4 一样），保安室 + 左门 / 右门
##                     右键从 A 拖到 B = 这只玩偶的一条**有向**路径边
##                     进左门 / 右门的边只能从页 4 里连了那扇门的房间出发
##     右边            没选东西 = 玩偶本身（起点 / 五夜难度 / 被挡后去哪 / 跳杀）
##                     选了一个点 = 它在这间屋的图集 + 站位（拖）+ 缩放
##                     选了一条边 = 权重 / 时间 / 随机倍数
##
## 难度：每夜一个 0..20。运行时每到「时间 x 随机倍数」秒掷一次 d20，
## 掷出 <= 难度就沿这条边走 —— 20 = 每次必走，0 = 整夜不动。

const GRAPH := preload("res://code/engine/eng_graph.gd")
const ST := preload("res://code/engine/eng_stage.gd")
const INSP := preload("res://code/engine/eng_insp.gd")
const DOOR_OFF := 300.0
## 跳杀图怎么放（eng_model.JS_FITS）-> 下拉里显示的字
const JS_FIT_KEY := {"cover": "FE_JS_FIT_COVER", "center": "FE_JS_FIT_CENTER",
	"custom": "FE_JS_FIT_CUSTOM"}

var _graph: Control
var _right: VBoxContainer
var _tid := ""
var _sel := ""
var _sel_edge := -1
var _edge_ref: Array = []       # 画布边 -> {"kind": "path"|"door", "i"}
var _fitted := false
## 玩偶那一排按钮（运行时按 toy_order 重建）
var _tabs: HBoxContainer


func build() -> void:
	var cols := split(self)
	var mid: VBoxContainer = cols[0]
	_right = cols[1]
	# ## 玩偶那一排按钮（2026-09-08 重置版面时**补回来的**）
	#
	# 跟第 3 步的五夜一样：上一版把这个列表挪进了层级树，而层级树这一版
	# 没有了 —— 不补的话有第二只玩偶也切不过去。
	#
	# 数量不固定（能新建能删），所以是**每次 refresh 重建**，不像五夜那样
	# 建一次就完。
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	mid.add_child(_tabs)
	var bar := toolbar()
	var add := W.button(bar, "FE_NEW_TOY", true)
	add.pressed.connect(new_toy)
	var fit := W.button(bar, "FE_FIT_VIEW", false)
	fit.pressed.connect(func(): _graph.fit())
	var cp := W.button(bar, "FE_COPY_MAP", false)
	cp.pressed.connect(_copy_map)
	W.note(mid, "FE_TOYS_BAR_HINT")
	_graph = GRAPH.new()
	_graph.mode = GRAPH.Mode.DOTS
	_graph.node_selected.connect(_on_node)
	_graph.edge_selected.connect(_on_edge)
	_graph.link_request.connect(_on_link)
	_graph.node_context.connect(_on_node_menu)
	_graph.canvas_context.connect(func(_g: Vector2, at: Vector2): ctx.menu([["FE_NEW_TOY", _new_toy]], at))
	_graph.delete_request.connect(_on_delete)
	mid.add_child(_graph)


func views() -> PackedStringArray:
	return PackedStringArray(["FE_VIEW_PATHS"])


## 层级树点了一只玩偶
func select_object(id: String) -> void:
	if not p()["toys"].has(id):
		return
	_tid = id
	_sel = ""
	_sel_edge = -1
	refresh()


func selected_object() -> String:
	return _tid


func new_toy() -> void:
	_new_toy()


func del_toy(tid: String) -> void:
	if not p()["toys"].has(tid):
		return
	ctx.confirm(tr("FE_CONFIRM_DEL_TOY") % MODEL.toy_name(p(), tid), func():
		MODEL.del_toy(p(), tid)
		if _tid == tid:
			_tid = ""
		dirty()
		refresh())


func shown() -> void:
	refresh()
	if not _fitted:
		_fitted = true
		await get_tree().process_frame
		_graph.fit()


func refresh() -> void:
	var order: Array = p()["toy_order"]
	if not p()["toys"].has(_tid):
		_tid = String(order[0]) if not order.is_empty() else ""
		_sel = ""
		_sel_edge = -1
	_sync_tabs()
	_sync_graph()
	_inspect()
	ctx.sync_outline()


func _toy() -> Dictionary:
	return p()["toys"][_tid] if not _tid.is_empty() and p()["toys"].has(_tid) else {}


func _new_toy() -> void:
	_tid = MODEL.add_toy(p(), "")
	_sel = ""
	_sel_edge = -1
	dirty()
	refresh()


# ================================================================ 画布
func _sync_graph() -> void:
	var P := p()
	var t := _toy()
	var nodes := {}
	var O: Dictionary = P["office"]
	var opos := Vector2(float(O["pos"]["x"]), float(O["pos"]["y"]))
	nodes["office"] = {"pos": opos, "label": tr("FE_OFFICE"), "kind": "office", "locked": true}
	nodes["door_L"] = {"pos": opos + Vector2(-DOOR_OFF, 0), "label": tr("FE_SIDE_L"), "kind": "door", "locked": true}
	nodes["door_R"] = {"pos": opos + Vector2(DOOR_OFF, 0), "label": tr("FE_SIDE_R"), "kind": "door", "locked": true}
	var reach := MODEL.reach(P, _tid) if not t.is_empty() and not String(t["start"]).is_empty() else {"reachable": [], "dead": []}
	var mentioned := {}
	if not t.is_empty():
		for e in t["path"]:
			mentioned[String(e["from"])] = true
			mentioned[String(e["to"])] = true
	for rid in P["room_order"]:
		var r: Dictionary = P["rooms"][rid]
		var nd: Variant = t.get("nodes", {}).get(rid) if not t.is_empty() else null
		var has_img: bool = nd != null and not (nd["images"] as Array).is_empty()
		nodes[rid] = {"pos": Vector2(float(r["pos"]["x"]), float(r["pos"]["y"])),
			"label": String(r["name"]), "kind": "room", "sub": String(r["code"]), "locked": true,
			"flags": {"in_path": mentioned.has(rid), "start": not t.is_empty() and t["start"] == rid,
				"dead": (reach["dead"] as Array).has(rid), "has_img": has_img or not mentioned.has(rid)}}
	for nid in ["door_L", "door_R"]:
		nodes[nid]["flags"] = {"in_path": mentioned.has(nid), "dead": (reach["dead"] as Array).has(nid)}
	var edges: Array = []
	_edge_ref.clear()
	# 页 4 的门线：淡淡地画出来，告诉人哪些房间能进门
	var doors: Array = P["doors"]
	for i in doors.size():
		var d: Dictionary = doors[i]
		edges.append({"a": d["room"], "b": "door_" + String(d["side"]), "directed": false, "kind": "link", "label": ""})
		_edge_ref.append({"kind": "door", "i": i})
	if not t.is_empty():
		var path: Array = t["path"]
		for i in path.size():
			var e: Dictionary = path[i]
			edges.append({"a": e["from"], "b": e["to"], "directed": true, "kind": "path",
				"label": "x%d  %ss" % [int(e["weight"]), String.num(float(e["time"]), 1)]})
			_edge_ref.append({"kind": "path", "i": i})
	_graph.set_data(nodes, edges)


func _on_node(id: String) -> void:
	_sel = id
	_sel_edge = -1
	_inspect()
	ctx.sync_outline()


func _on_edge(i: int) -> void:
	if i >= 0 and i < _edge_ref.size() and _edge_ref[i]["kind"] != "path":
		ctx.say(tr("FE_DOOR_LINE_IS_PAGE4"))
		_graph.clear_selection()
		return
	_sel_edge = i
	_sel = ""
	_inspect()


func _on_link(a: String, b: String) -> void:
	if _tid.is_empty():
		ctx.say(tr("FE_NO_TOY_SELECTED"))
		return
	if a == "office" or b == "office":
		ctx.say(tr("FE_ERR_LINK_OFFICE"))
		return
	var err := MODEL.add_path_edge(p(), _tid, a, b)
	if not err.is_empty():
		ctx.say(tr(err))
		return
	dirty()
	refresh()
	var i := MODEL.find_path_edge(_toy(), a, b)
	for k in _edge_ref.size():
		if _edge_ref[k]["kind"] == "path" and _edge_ref[k]["i"] == i:
			_graph.select_edge(k)
			_on_edge(k)
			break


func _on_node_menu(id: String, at: Vector2) -> void:
	if _tid.is_empty() or id == "office":
		return
	_graph.select_node(id)
	_on_node(id)
	var items: Array = []
	if not MODEL.is_door_node(id):
		items.append(["FE_SET_START", func(): _toy()["start"] = id; dirty(); refresh()])
	items.append(["FE_DEL_NODE_EDGES", func(): _clear_node_edges(id)])
	ctx.menu(items, at)


func _on_delete() -> void:
	if typing():
		return
	if _sel_edge >= 0 and _sel_edge < _edge_ref.size() and _edge_ref[_sel_edge]["kind"] == "path":
		var e: Dictionary = _toy()["path"][int(_edge_ref[_sel_edge]["i"])]
		MODEL.del_path_edge(p(), _tid, String(e["from"]), String(e["to"]))
		_sel_edge = -1
		dirty()
		refresh()
	elif _sel != "" and _sel != "office":
		_clear_node_edges(_sel)


func _clear_node_edges(id: String) -> void:
	var t := _toy()
	if t.is_empty():
		return
	t["path"] = (t["path"] as Array).filter(func(e): return e["from"] != id and e["to"] != id)
	dirty()
	refresh()


func _copy_map() -> void:
	if _tid.is_empty():
		return
	var n := MODEL.copy_map_to_path(p(), _tid)
	ctx.say(tr("FE_COPIED_N_EDGES") % n)
	dirty()
	refresh()


# ================================================================ 检查器
func _inspect() -> void:
	clear(_right)
	var t := _toy()
	if t.is_empty():
		W.head(_right, "FE_TOYS")
		W.note(_right, "FE_TOYS_EMPTY")
		var b := W.button(_right, "FE_NEW_TOY", true)
		b.pressed.connect(new_toy)
		return
	if _sel_edge >= 0 and _sel_edge < _edge_ref.size():
		_inspect_edge(t, int(_edge_ref[_sel_edge]["i"]))
	elif _sel != "" and _sel != "office":
		_inspect_node(t, _sel)
	else:
		_inspect_toy(t)


func _inspect_toy(t: Dictionary) -> void:
	W.head(_right, "FE_TOY")
	var name := W.TextBox.new(String(t["name"]))
	name.changed.connect(func(v: String): t["name"] = v; dirty())
	W.row(_right, "FE_TOY_NAME", name)
	var icon := W.ImageSlot.new(ctx, t, "icon", "FE_TOY_ICON")
	icon.changed.connect(dirty)
	_right.add_child(icon)
	var rooms: Array = []
	var keys := {}
	for rid in p()["room_order"]:
		rooms.append(rid)
		keys[rid] = MODEL.room_name(p(), rid)
	if rooms.is_empty():
		rooms.append("")
		keys[""] = "FE_NONE"
	var start := W.Cycler.new(rooms, String(t["start"]), keys)
	start.changed.connect(func(v: String): t["start"] = v; dirty(); _sync_graph())
	W.row(_right, "FE_TOY_START", start, "FE_TOY_START_HELP")
	gap(_right)
	W.head(_right, "FE_TOY_LEVELS")
	W.note(_right, "FE_TOY_LEVELS_NOTE")
	var lv: Array = t["levels"]
	for i in MODEL.NIGHTS:
		var s := W.Stepper.new(float(lv[i]), 0, 20, 1, 0)
		s.changed.connect(func(v: float): lv[i] = int(v); dirty())
		var row := W.row(_right, "FE_NIGHT_N", s)
		var lab := row.get_node(^"lab") as Label
		UI.put(lab, tr("FE_NIGHT_N") % (i + 1), UI.S_TINY)
		UI.tint(lab, UI.C_DIM)
		row.remove_meta(&"i18n_key")
		lab.set_meta(&"night_n", i + 1)
	var custom := W.Toggle.new(bool(t["custom"]))
	custom.changed.connect(func(v: bool): t["custom"] = v; dirty())
	W.row(_right, "FE_TOY_CUSTOM", custom, "FE_TOY_CUSTOM_HELP")
	gap(_right)
	W.head(_right, "FE_TOY_BEHAVIOUR")
	var blocked := W.Cycler.new(MODEL.BLOCKED_MODES, String(t["blocked"]), MODEL.FX_KEY)
	blocked.changed.connect(func(v: String): t["blocked"] = v; dirty())
	W.row(_right, "FE_TOY_BLOCKED", blocked, "FE_TOY_BLOCKED_HELP")
	var mv := W.Cycler.new(MODEL.MOVE_EFFECTS, String(t["move_effect"]), MODEL.FX_KEY)
	mv.changed.connect(func(v: String): t["move_effect"] = v; dirty())
	W.row(_right, "FE_TOY_MOVE_FX", mv, "FE_TOY_MOVE_FX_HELP")
	gap(_right)
	W.head(_right, "FE_TOY_JUMPSCARE")
	W.note(_right, "FE_TOY_JUMPSCARE_NOTE")
	var JS: Dictionary = t["jumpscare"]
	var box := W.ImageSetBox.new(ctx, JS, true, "close-up jumpscare of a horror animatronic mascot lunging at the camera, screaming")
	_right.add_child(box)
	# ---- 跳杀图怎么放（用户令 2026-09-10）：铺满 / 原大放中间 / 自己摆
	#
	# 原来一律铺满再裁边：小孩传一张去了背景的玩偶 PNG，会被放大到糊、头被裁掉。
	# 下面那块摆放台三种都画给人看，只有「自己摆」能拖、能改大小。
	var fit := W.Cycler.new(MODEL.JS_FITS, String(JS.get("fit", "cover")), JS_FIT_KEY)
	W.row(_right, "FE_JS_FIT", fit, "FE_JS_FIT_HELP")
	W.note(_right, "FE_JS_FIT_NOTE")
	var ed := ST.StageEditor.new("FE_STAGE_HINT_JS")
	ed.show_reset_all = false
	ed.inline_props = true
	ed.ctx = ctx
	ed.project = p()
	ed.edited.connect(dirty)
	_right.add_child(ed)
	var P := p()
	var sync := func():
		ed.stage.decor = func(st): ST.js_decor(st, P, JS)
		ed.stage.animate = (JS["images"] as Array).size() > 1
		ed.set_items(ST.js_items(P, JS))
		ed.visible = not (JS["images"] as Array).is_empty()
		if String(JS.get("fit", "cover")) == "custom":
			ed.stage.select("js")
	sync.call()
	fit.changed.connect(func(v: String): JS["fit"] = v; dirty(); sync.call())
	box.changed.connect(func(): dirty(); sync.call())
	var dur := W.Stepper.new(float(JS["duration"]), 0.3, 10.0, 0.1, 1)
	dur.changed.connect(func(v: float): JS["duration"] = v; dirty())
	W.row(_right, "FE_JS_DURATION", dur)
	var snd := W.AudioSlot.new(ctx, JS, "sound", "FE_JS_SOUND")
	snd.changed.connect(dirty)
	_right.add_child(snd)
	gap(_right)
	W.head(_right, "FE_TOY_PATH")
	var r := MODEL.reach(p(), _tid) if not String(t["start"]).is_empty() else {"to_office": false, "reachable": [], "dead": []}
	var st := Label.new()
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ok: bool = r["to_office"]
	UI.put(st, tr("FE_PATH_OK") if ok else tr("FE_PATH_BAD"), UI.S_TINY)
	UI.tint(st, UI.C_INK if ok else UI.C_BAD)
	_right.add_child(st)
	W.note(_right, "FE_TOY_PATH_NOTE")
	var cp := W.button(_right, "FE_COPY_MAP", false)
	cp.pressed.connect(_copy_map)
	var clr := W.button(_right, "FE_CLEAR_PATH", false)
	clr.pressed.connect(func(): t["path"] = []; dirty(); refresh())
	gap(_right)
	var del := W.button(_right, "FE_DEL_TOY", false)
	del.pressed.connect(func(): ctx.confirm(tr("FE_CONFIRM_DEL_TOY") % String(t["name"]), func():
			MODEL.del_toy(p(), _tid)
			_tid = ""
			dirty()
			refresh()))


func _inspect_node(t: Dictionary, nid: String) -> void:
	var P := p()
	var is_door := MODEL.is_door_node(nid)
	if not t["nodes"].has(nid):
		t["nodes"][nid] = MODEL.new_toy_node(360.0 if nid == "door_L" else (920.0 if nid == "door_R" else 640.0), 420.0)
	var nd: Dictionary = t["nodes"][nid]
	# 抬头照 Godot 的检查器：■ 名字 + 它是什么
	INSP.header(_right, "%s  @  %s" % [String(t["name"]), MODEL.node_label(P, nid)], "FE_KIND_SPOT")
	W.note(_right, "FE_TOY_DOOR_NOTE" if is_door else "FE_TOY_ROOM_NOTE")
	var hint := "the animatronic %s standing in a doorway, transparent background" % String(t["name"]) if is_door \
			else "the animatronic %s standing in the room seen from a security camera, transparent background" % String(t["name"])
	var box := W.ImageSetBox.new(ctx, nd, true, hint)
	_right.add_child(box)
	# ---- 摆位：一节「变换」（用户令 2026-09-10「会有地方显示这些 ui 的属性，布局参考 godot」）
	var sec := INSP.Section.new("FE_P_TRANSFORM")
	_right.add_child(sec)
	var pl := W.Placer.new()
	pl.custom_minimum_size = Vector2(INSPECTOR_W - 80, 360)
	var bg_set: Dictionary = P["office"] if is_door else P["rooms"][nid]
	var bimgs: Array = bg_set["images"]
	pl.bg = STORE.texture(P, String(bimgs[0])) if not bimgs.is_empty() else null
	pl.fallback_size = Vector2(float(P["office"]["w"]), float(P["office"]["h"])) if is_door else Vector2(1280, 720)
	pl.marker_scale = float(nd["scale"])
	pl.interval = float(nd["interval"])
	# 转和翻都绕站位中心，跟 engine.js 的 drawTurned 一样。玩偶在游戏里不能点，转了不影响点击。
	pl.rot = float(nd.get("rot", 0.0))
	pl.flip = bool(nd.get("flip", false))
	var refresh_marker := func():
		var fr: Array = []
		for aid in nd["images"]:
			fr.append(STORE.texture(P, String(aid)))
		pl.frames = fr
		pl.marker = fr[0] if not fr.is_empty() else null
		pl.marker_size = Vector2(180, 300)
		pl.interval = float(nd["interval"])
		pl.queue_redraw()
	refresh_marker.call()
	box.changed.connect(func(): dirty(); refresh_marker.call(); _sync_graph())
	pl.set_marker_pos(float(nd["x"]), float(nd["y"]))
	sec.body.add_child(pl)
	W.note(sec.body, "FE_PLACER_NOTE")
	var pos := INSP.Vec2.new(float(nd["x"]), float(nd["y"]), Vector2(-4000, -4000), Vector2(8000, 8000))
	pos.changed.connect(func(x: float, y: float):
		nd["x"] = x
		nd["y"] = y
		pl.set_marker_pos(x, y)
		dirty())
	INSP.row(sec.body, "FE_P_POS", pos, "FE_P_POS_SPOT_HELP")
	pl.moving.connect(func(x: float, y: float): pos.set_values(x, y))
	pl.moved.connect(func(x: float, y: float): nd["x"] = x; nd["y"] = y; pos.set_values(x, y); dirty())
	var sc := INSP.Spin.new(float(nd["scale"]), 0.05, 10.0, 0.05, 2, "", 6.0)
	sc.changed.connect(func(v: float): nd["scale"] = v; pl.marker_scale = v; pl.queue_redraw(); dirty())
	INSP.row(sec.body, "FE_P_SCALE", sc, "FE_TOY_SCALE_HELP")
	var rot := INSP.Rot.new(float(nd.get("rot", 0.0)))
	rot.changed.connect(func(v: float): nd["rot"] = v; pl.rot = v; pl.queue_redraw(); dirty())
	INSP.row(sec.body, "FE_P_ROT", rot)
	var fl := W.Toggle.new(bool(nd.get("flip", false)))
	fl.changed.connect(func(v: bool): nd["flip"] = v; pl.flip = v; pl.queue_redraw(); dirty())
	INSP.row(sec.body, "FE_FLIP", fl, "FE_FLIP_HELP")
	gap(_right)
	if not is_door:
		var b := W.button(_right, "FE_SET_START", false)
		b.pressed.connect(func(): t["start"] = nid; dirty(); refresh())
	var outs := (t["path"] as Array).filter(func(e): return e["from"] == nid)
	if not outs.is_empty():
		W.head(_right, "FE_OUT_EDGES")
		for e in outs:
			var l := Label.new()
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.put_fit(l, "-> %s   x%d   %ss" % [MODEL.node_label(P, String(e["to"])), int(e["weight"]), String.num(float(e["time"]), 1)], UI.S_TINY)
			UI.tint(l, UI.C_INK)
			_right.add_child(l)
	var back := W.button(_right, "FE_BACK_TO_TOY", false)
	back.pressed.connect(func(): _sel = ""; _graph.clear_selection(); _inspect())


func _inspect_edge(t: Dictionary, i: int) -> void:
	var path: Array = t["path"]
	if i < 0 or i >= path.size():
		_inspect_toy(t)
		return
	var e: Dictionary = path[i]
	var P := p()
	W.head(_right, "FE_PATH_EDGE")
	var who := Label.new()
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.put_fit(who, "%s  ->  %s" % [MODEL.node_label(P, String(e["from"])), MODEL.node_label(P, String(e["to"]))], UI.S_TINY)
	UI.tint(who, UI.C_KEY)
	_right.add_child(who)
	W.note(_right, "FE_PATH_EDGE_NOTE")
	var w := W.Stepper.new(float(e["weight"]), 0, 100, 1, 0)
	w.changed.connect(func(v: float): e["weight"] = int(v); dirty(); _sync_graph())
	W.row(_right, "FE_EDGE_WEIGHT", w, "FE_EDGE_WEIGHT_HELP")
	var tm := W.Stepper.new(float(e["time"]), 0.3, 120.0, 0.5, 1)
	tm.changed.connect(func(v: float): e["time"] = v; dirty(); _sync_graph())
	W.row(_right, "FE_EDGE_TIME", tm, "FE_EDGE_TIME_HELP")
	var rr: Array = e["rand"]
	var lo := W.Stepper.new(float(rr[0]), 0.1, 5.0, 0.1, 2)
	lo.changed.connect(func(v: float): rr[0] = v; dirty())
	W.row(_right, "FE_RAND_LO", lo, "FE_RAND_HELP")
	var hi := W.Stepper.new(float(rr[1]), 0.1, 5.0, 0.1, 2)
	hi.changed.connect(func(v: float): rr[1] = v; dirty())
	W.row(_right, "FE_RAND_HI", hi, "FE_RAND_HELP")
	gap(_right)
	var rev := W.button(_right, "FE_ADD_REVERSE", false)
	rev.disabled = MODEL.is_door_node(String(e["to"])) or MODEL.find_path_edge(t, String(e["to"]), String(e["from"])) >= 0
	rev.pressed.connect(func():
		var err := MODEL.add_path_edge(p(), _tid, String(e["to"]), String(e["from"]))
		if not err.is_empty():
			ctx.say(tr(err))
		dirty()
		refresh())
	var del := W.button(_right, "FE_DEL_LINE", false)
	del.pressed.connect(func():
		MODEL.del_path_edge(p(), _tid, String(e["from"]), String(e["to"]))
		_sel_edge = -1
		dirty()
		refresh())
	var back := W.button(_right, "FE_BACK_TO_TOY", false)
	back.pressed.connect(func(): _sel_edge = -1; _graph.clear_selection(); _inspect())


## 重画玩偶那一排。**旧按钮当场摘出树再 free** ——
## queue_free 是帧末才真删，同一帧里 get_children() 会返回新旧两套，
## 这一排就会变成双份（memory/main-menu-and-accounts 那条踩过）。
func _sync_tabs() -> void:
	if _tabs == null:
		return
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	var P := p()
	for tid in P["toy_order"]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var on: bool = String(tid) == _tid
		UI.row(b, on)
		UI.put_fit(b, MODEL.toy_name(P, tid), UI.S_TINY)
		UI.tint(b, UI.C_KEY if on else UI.C_INK)
		var id := String(tid)
		b.pressed.connect(func(): select_object(id))
		_tabs.add_child(b)


func refresh_lang() -> void:
	super.refresh_lang()
	# 「第 N 夜」那几行的字段名带数字，refresh_tree 不会填参数，这里补
	for n in W._walk(self):
		if n is Label and n.has_meta(&"night_n"):
			UI.put(n, tr("FE_NIGHT_N") % int(n.get_meta(&"night_n")), UI.S_TINY)
			UI.tint(n, UI.C_DIM)
