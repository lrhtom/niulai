extends Control

## 节点图画布 —— 页 4（房间卡片 + 门线）和页 5（玩偶路径：圆点 + 有向边）**共用**。
##
## 自绘的，不用 GraphEdit：GraphEdit 的连线只能从端口拖、点不到线、主题跟这套
## 界面不是一个色温；这里要的三件事它一件都不顺手：
##
##     左键拖节点 / 左键点线选中线 / 右键从 A 拖到 B 连线（用户令「右键添加连线」）
##
## 别的操作：滚轮缩放（以鼠标为中心）、中键拖 = 平移、
## 右键点节点 = 节点菜单、右键点空白 = 画布菜单、Delete = 删选中的东西。
## 左键拖空白：玩偶页 = 平移；**房间页 = 拉框多选**（`box_select`，用户令 2026-09-11
## 「房间里面鼠标可以直接左键画一个范围选多个房间，属性不会显示，但是可以一起移动」）——
## 那一页平移换成中键拖 / 按住空格拖（照 Godot）；Shift 或 Ctrl 点 = 往组里加 / 从组里拿掉。
## 画布只发信号不改数据 —— 数据在页面的项目字典里，画布每次 `set_data()` 重读。
##
## ## 坐标
##
##     图坐标  = 项目里存的 pos（缩放 1 时的像素）
##     屏幕    = (图 - scroll) * zoom
##
## 卡片模式的保安室有左右两个「门口」小方块（PORT），门线接在那上面；
## 圆点模式里门口是两个独立节点（door_L / door_R），跟着保安室走、不能拖。

signal node_selected(id: String)          ## "" = 取消选择
signal edge_selected(index: int)          ## -1 = 取消
signal node_moved(id: String, pos: Vector2)
signal link_request(a: String, b: String) ## 右键从 a 拖到 b
signal node_context(id: String, at: Vector2)     ## at = 屏幕（全局）坐标
signal canvas_context(gpos: Vector2, at: Vector2)
signal delete_request
## 框选 / Shift 点出来的一组（两个以上）。只有一个的时候照旧走 node_selected
signal nodes_selected(ids: Array)

const UI := preload("res://code/os/os_ui.gd")

enum Mode { CARDS, DOTS }
var mode := Mode.CARDS

## id -> {pos: Vector2, label: String, kind: "office"|"room"|"door", frames: Array[Texture2D],
##        interval: float, sub: String, flags: Dictionary}
var nodes: Dictionary = {}
## {a, b, side("L"/"R" 只有门线有), directed: bool, label: String, kind: "door"|"link"|"path"}
var edges: Array = []
var sel_node := ""
var sel_edge := -1
## 左键拖空白 = 拉框多选。只有房间页开：玩偶页的点全是锁着的，选中一堆也挪不动
var box_select := false
## 选中的一组（两个以上才用它；一个的时候还是 sel_node，页面那套单选的逻辑不用动）
var sel_many: Array[String] = []
var hover_node := ""
var hover_edge := -1
var zoom := 1.0
var scroll := Vector2.ZERO

const CARD := Vector2(300, 240)
const THUMB := Vector2(276, 155)
const OFFICE := Vector2(340, 250)
const DOT_R := 30.0
const PORT := 26.0
const HIT_EDGE := 12.0
const ZOOM_MIN := 0.25
const ZOOM_MAX := 2.5

const C_BG := Color(0.02, 0.03, 0.035)
const C_GRID := Color(0.10, 0.14, 0.15)
const C_LINK := Color(0.36, 0.52, 0.55)
const C_PATH := Color(0.72, 0.84, 0.86)
const C_SEL := Color(1.0, 0.92, 0.72)
const C_DEAD := Color(0.45, 0.30, 0.28)

var _drag_node := ""
var _drag_off := Vector2.ZERO
var _drag_moved := false
var _press_sp := Vector2.ZERO
## 拉框：两个角（画布坐标）、拉之前就选着的那几个（Shift 加选时留着）、框住的那几个（边拉边亮）
var _boxing := false
var _box_a := Vector2.ZERO
var _box_b := Vector2.ZERO
var _box_keep: Array[String] = []
var _box_live: Array[String] = []
## 一组一起拖：id -> 按下时鼠标到它中心的偏移（图坐标）；按在哪一个上（松手没拖过 = 只选它）
var _group: Dictionary = {}
var _group_hit := ""
var _pan := false
var _pan_last := Vector2.ZERO
var _rpressed := false
var _rdown := Vector2.ZERO
var _link_from := ""
var _linking := false
var _mouse := Vector2.ZERO
var _t := 0.0
var _anim_acc := 0.0
var _font: Font
var _fs_label := 36
var _fs_chip := 24


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_font = I18n.cjk_font()
	if _font == null:
		_font = ThemeDB.fallback_font
	# 画布上的字全是玩家起的名字，钉死 cjk（term5x7 没汉字）；字号按 cjk 档换算
	_fs_label = I18n.cjk_font_size(21)
	_fs_chip = I18n.cjk_font_size(14)


# ================================================================ 数据
func set_data(n: Dictionary, e: Array) -> void:
	nodes = n
	edges = e
	if not nodes.has(sel_node):
		sel_node = ""
	# 撤回 / 删掉之后那一组里少了几个：剩两个以上照旧是一组，不够两个就不算选中
	var keep: Array[String] = []
	for m in sel_many:
		if nodes.has(m):
			keep.append(m)
	sel_many = keep if keep.size() >= 2 else ([] as Array[String])
	if sel_edge >= edges.size():
		sel_edge = -1
	queue_redraw()


func select_node(id: String, emit := false) -> void:
	sel_node = id if nodes.has(id) else ""
	sel_edge = -1
	sel_many.clear()
	queue_redraw()
	if emit:
		node_selected.emit(sel_node)


func select_edge(i: int, emit := false) -> void:
	sel_edge = i if i >= 0 and i < edges.size() else -1
	sel_node = ""
	sel_many.clear()
	queue_redraw()
	if emit:
		edge_selected.emit(sel_edge)


func clear_selection() -> void:
	sel_node = ""
	sel_edge = -1
	sel_many.clear()
	queue_redraw()


## 现在选中的节点：一组 / 一个 / 没有
func selected_ids() -> Array[String]:
	var out: Array[String] = []
	if not sel_many.is_empty():
		out = sel_many.duplicate()
	elif sel_node != "":
		out.append(sel_node)
	return out


## 把所有节点框进视野。
func fit() -> void:
	if nodes.is_empty() or size.x < 10 or size.y < 10:
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for id in nodes.keys():
		var r := _node_rect(String(id))
		lo = lo.min(r.position)
		hi = hi.max(r.end)
	var pad := 80.0
	var bw := maxf(1.0, hi.x - lo.x + pad * 2)
	var bh := maxf(1.0, hi.y - lo.y + pad * 2)
	zoom = clampf(minf(size.x / bw, size.y / bh), ZOOM_MIN, 1.0)
	var center := (lo + hi) * 0.5
	scroll = center - size * 0.5 / zoom
	queue_redraw()


# ================================================================ 几何
func to_screen(g: Vector2) -> Vector2:
	return (g - scroll) * zoom


func to_graph(s: Vector2) -> Vector2:
	return s / zoom + scroll


func _node_size(id: String) -> Vector2:
	var n: Dictionary = nodes[id]
	var kind := String(n.get("kind", "room"))
	if mode == Mode.CARDS:
		return OFFICE if kind == "office" else CARD
	if kind == "office":
		return Vector2(220, 84)
	if kind == "door":
		return Vector2(120, 56)
	return Vector2(DOT_R * 2, DOT_R * 2)


## 节点在图坐标里的矩形（中心在 pos）。
func _node_rect(id: String) -> Rect2:
	var n: Dictionary = nodes[id]
	var sz := _node_size(id)
	return Rect2((n["pos"] as Vector2) - sz * 0.5, sz)


## 一条边在节点这一端的锚点（图坐标）。保安室的门线接在门口小方块上。
func _anchor(id: String, side := "") -> Vector2:
	if not nodes.has(id):
		return Vector2.ZERO
	var n: Dictionary = nodes[id]
	var pos: Vector2 = n["pos"]
	if mode == Mode.CARDS and String(n.get("kind", "")) == "office" and not side.is_empty():
		return pos + Vector2(-OFFICE.x * 0.5 if side == "L" else OFFICE.x * 0.5, 0)
	return pos


## 门口小方块（卡片模式的保安室）在图坐标里的矩形。
func _port_rect(id: String, side: String) -> Rect2:
	var c := _anchor(id, side)
	return Rect2(c - Vector2(PORT, PORT) * 0.5, Vector2(PORT, PORT))


## 有向边为了不跟反向那条重叠，整体往法线方向挪一点（屏幕像素）。
func _edge_points(e: Dictionary) -> PackedVector2Array:
	var a := String(e["a"])
	var b := String(e["b"])
	if not nodes.has(a) or not nodes.has(b):
		return PackedVector2Array()
	var side := String(e.get("side", ""))
	var pa := to_screen(_anchor(a, "" if String(nodes[a].get("kind", "")) != "office" else side))
	var pb := to_screen(_anchor(b, "" if String(nodes[b].get("kind", "")) != "office" else side))
	if bool(e.get("directed", false)):
		var d := (pb - pa)
		if d.length() > 1.0:
			var nrm := Vector2(-d.y, d.x).normalized() * 9.0
			pa += nrm
			pb += nrm
	return PackedVector2Array([pa, pb])


## 线段跟目标节点边界的交点（箭头画在这儿）。
func _clip_to_node(from: Vector2, to: Vector2, id: String) -> Vector2:
	var n: Dictionary = nodes[id]
	var kind := String(n.get("kind", "room"))
	var d := to - from
	if d.length() < 1.0:
		return to
	if mode == Mode.DOTS and kind == "room":
		return to - d.normalized() * (DOT_R * zoom + 2.0)
	var half := _node_size(id) * 0.5 * zoom
	# 矩形：按哪个轴先碰到
	var dn := d.normalized()
	var tx := half.x / maxf(0.001, absf(dn.x))
	var ty := half.y / maxf(0.001, absf(dn.y))
	var t := minf(tx, ty) + 2.0
	return to - dn * t


func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func node_at(sp: Vector2) -> String:
	# 后画的在上面，所以倒着找
	var ids := nodes.keys()
	for i in range(ids.size() - 1, -1, -1):
		var id := String(ids[i])
		var n: Dictionary = nodes[id]
		if mode == Mode.DOTS and String(n.get("kind", "")) == "room":
			if sp.distance_to(to_screen(n["pos"])) <= (DOT_R + 4.0) * zoom:
				return id
		else:
			var r := _node_rect(id)
			var sr := Rect2(to_screen(r.position), r.size * zoom).grow(3.0)
			if sr.has_point(sp):
				return id
	return ""


func edge_at(sp: Vector2) -> int:
	var best := -1
	var best_d := HIT_EDGE
	for i in edges.size():
		var pts := _edge_points(edges[i])
		if pts.size() < 2:
			continue
		var d := _dist_to_segment(sp, pts[0], pts[1])
		if d < best_d:
			best_d = d
			best = i
	return best


## 卡片模式下，鼠标压在保安室哪个门口上（"" = 不在）。
func port_at(sp: Vector2) -> String:
	for id in nodes.keys():
		if String(nodes[id].get("kind", "")) != "office" or mode != Mode.CARDS:
			continue
		for side in ["L", "R"]:
			var r := _port_rect(String(id), side)
			var sr := Rect2(to_screen(r.position), r.size * zoom).grow(6.0)
			if sr.has_point(sp):
				return side
	return ""


# ================================================================ 输入
func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null:
		_mouse = mb.position
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					grab_focus()
					_left_down(mb.position, mb.shift_pressed or mb.ctrl_pressed)
				else:
					_left_up()
				accept_event()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_rpressed = true
					_rdown = mb.position
					_link_from = node_at(mb.position)
					_linking = false
				else:
					_right_up(mb.position)
				accept_event()
			MOUSE_BUTTON_MIDDLE:
				_pan = mb.pressed
				_pan_last = mb.position
				accept_event()
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_at(mb.position, 1.12)
				accept_event()
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(mb.position, 1.0 / 1.12)
				accept_event()
		return
	var mm := e as InputEventMouseMotion
	if mm != null:
		_mouse = mm.position
		if _boxing:
			_box_b = mm.position
			_box_live = _box_result()
			queue_redraw()
		elif not _group.is_empty():
			# 一组一起拖。过了 4 像素才算拖 —— 手抖一下不算，松手还是「只选它」
			if _drag_moved or mm.position.distance_to(_press_sp) > 4.0:
				_drag_moved = true
				var g := to_graph(mm.position)
				for m: String in _group:
					if nodes.has(m):
						nodes[m]["pos"] = g - (_group[m] as Vector2)
				queue_redraw()
		elif _drag_node != "" and nodes.has(_drag_node) and not bool(nodes[_drag_node].get("locked", false)):
			nodes[_drag_node]["pos"] = to_graph(mm.position) - _drag_off
			_drag_moved = true
			queue_redraw()
		elif _pan:
			scroll -= (mm.position - _pan_last) / zoom
			_pan_last = mm.position
			queue_redraw()
		elif _rpressed and _link_from != "":
			if mm.position.distance_to(_rdown) > 6.0:
				_linking = true
			queue_redraw()
		else:
			var hn := node_at(mm.position)
			var he := -1 if hn != "" else edge_at(mm.position)
			if hn != hover_node or he != hover_edge:
				hover_node = hn
				hover_edge = he
				queue_redraw()
		accept_event()
		return
	var k := e as InputEventKey
	if k != null and k.pressed and (k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE):
		if sel_node != "" or sel_edge >= 0 or not sel_many.is_empty():
			delete_request.emit()
			accept_event()


func _left_down(sp: Vector2, add := false) -> void:
	_press_sp = sp
	# 按住空格拖 = 挪画面（照 Godot）。房间页左键拖空白成了拉框，平移靠这个和中键
	if box_select and Input.is_key_pressed(KEY_SPACE):
		_pan = true
		_pan_last = sp
		return
	var id := node_at(sp)
	if id != "":
		if box_select and add:
			_toggle(id)
			return
		if sel_many.has(id):
			# 按在选中的那一组里 = 整组一起拖；松手时没拖过就只选它（照 Godot）
			_group.clear()
			var g := to_graph(sp)
			for m in sel_many:
				if nodes.has(m) and not bool(nodes[m].get("locked", false)):
					_group[m] = g - (nodes[m]["pos"] as Vector2)
			_group_hit = id
			_drag_moved = false
			return
		sel_many.clear()
		sel_node = id
		sel_edge = -1
		_drag_node = id
		_drag_off = to_graph(sp) - (nodes[id]["pos"] as Vector2)
		_drag_moved = false
		queue_redraw()
		node_selected.emit(id)
		return
	var ei := edge_at(sp)
	if ei >= 0:
		sel_edge = ei
		sel_node = ""
		sel_many.clear()
		queue_redraw()
		edge_selected.emit(ei)
		return
	if box_select:
		# 空白处按下 = 开始拉框。不按 Shift 的话先把原来选的清掉（跟 Godot 一样）
		_boxing = true
		_box_a = sp
		_box_b = sp
		_box_keep = selected_ids() if add else ([] as Array[String])
		_box_live = _box_keep.duplicate()
		if not add:
			var was := sel_node != "" or sel_edge >= 0 or not sel_many.is_empty()
			sel_node = ""
			sel_edge = -1
			sel_many.clear()
			if was:
				node_selected.emit("")
		queue_redraw()
		return
	var had := sel_node != "" or sel_edge >= 0
	sel_node = ""
	sel_edge = -1
	_pan = true
	_pan_last = sp
	queue_redraw()
	if had:
		node_selected.emit("")


func _left_up() -> void:
	if _boxing:
		_boxing = false
		var ids := _box_result()
		_box_live.clear()
		_set_many(ids)
		return
	if not _group.is_empty():
		var moved := _drag_moved
		var ids: Array = _group.keys()
		_group.clear()
		_drag_moved = false
		if moved:
			for m in ids:
				if nodes.has(m):
					node_moved.emit(String(m), nodes[m]["pos"])
		else:
			select_node(_group_hit, true)
		return
	if _drag_node != "":
		if _drag_moved and nodes.has(_drag_node):
			node_moved.emit(_drag_node, nodes[_drag_node]["pos"])
		_drag_node = ""
		_drag_moved = false
	_pan = false


## 框里压着哪些节点 + 加选时原来那几个。**碰到就算**，不用整个框进去 —— 小孩拉框拉不准。
func _box_result() -> Array[String]:
	var out: Array[String] = _box_keep.duplicate()
	var r := Rect2(_box_a, Vector2.ZERO).expand(_box_b)
	# 没真拉开（就是点了一下空白）：不算框
	if r.size.x < 4.0 and r.size.y < 4.0:
		return out
	for id in nodes.keys():
		var nr := _node_rect(String(id))
		var sr := Rect2(to_screen(nr.position), nr.size * zoom)
		if sr.intersects(r) and not out.has(String(id)):
			out.append(String(id))
	return out


## Shift / Ctrl + 点一个：加进这一组，或者从组里拿掉
func _toggle(id: String) -> void:
	var cur := selected_ids()
	if cur.has(id):
		cur.erase(id)
	else:
		cur.append(id)
	_set_many(cur)


## 把选中换成这几个，**变了**才告诉页面：两个以上 = 一组（nodes_selected），一个 = 平常的单选。
func _set_many(ids: Array[String]) -> void:
	var before := selected_ids()
	# 原来选着一条线的话，这一下把它顶掉了 —— 也得告诉页面（不然检查器还停在那条线上）
	var had_edge := sel_edge >= 0
	sel_edge = -1
	if ids.size() >= 2:
		sel_many = ids.duplicate()
		sel_node = ""
	else:
		sel_many.clear()
		sel_node = ids[0] if ids.size() == 1 else ""
	queue_redraw()
	if selected_ids() == before and not had_edge:
		return
	if sel_many.size() >= 2:
		nodes_selected.emit(sel_many.duplicate())
	else:
		node_selected.emit(sel_node)


func _right_up(sp: Vector2) -> void:
	var was_link := _linking
	var from := _link_from
	_rpressed = false
	_linking = false
	_link_from = ""
	queue_redraw()
	if was_link and from != "":
		var to := node_at(sp)
		if to != "" and to != from:
			link_request.emit(from, to)
		return
	if sp.distance_to(_rdown) > 6.0:
		return
	var id := node_at(sp)
	if id != "":
		node_context.emit(id, get_global_transform() * sp)
	else:
		canvas_context.emit(to_graph(sp), get_global_transform() * sp)


func _zoom_at(sp: Vector2, f: float) -> void:
	var g := to_graph(sp)
	zoom = clampf(zoom * f, ZOOM_MIN, ZOOM_MAX)
	scroll = g - sp / zoom
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	_anim_acc += delta
	if _anim_acc < 0.05:
		return
	_anim_acc = 0.0
	for id in nodes.keys():
		var fr: Array = nodes[id].get("frames", [])
		if fr.size() > 1:
			queue_redraw()
			return


# ================================================================ 绘制
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	_draw_grid()
	for i in edges.size():
		_draw_edge(i)
	# 拖连线的橡皮筋
	if _linking and _link_from != "" and nodes.has(_link_from):
		var a := to_screen(nodes[_link_from]["pos"])
		draw_line(a, _mouse, UI.C_KEY, 3.0, true)
		draw_circle(_mouse, 7.0, UI.C_KEY)
	for id in nodes.keys():
		_draw_node(String(id))
	# 拉框
	if _boxing:
		var br := Rect2(_box_a, Vector2.ZERO).expand(_box_b)
		draw_rect(br, Color(C_SEL, 0.08))
		draw_rect(br, Color(C_SEL, 0.85), false, 2.0)
	# 焦点框：告诉人 Delete 键会打到这里
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size).grow(-1.5), Color(UI.C_KEY, 0.35), false, 3.0)


func _draw_grid() -> void:
	var step := 60.0 * zoom
	if step < 14.0:
		return
	var ox := fposmod(-scroll.x * zoom, step)
	var oy := fposmod(-scroll.y * zoom, step)
	var x := ox
	while x < size.x:
		var y := oy
		while y < size.y:
			draw_rect(Rect2(x - 1, y - 1, 2, 2), C_GRID)
			y += step
		x += step


func _draw_edge(i: int) -> void:
	var e: Dictionary = edges[i]
	var pts := _edge_points(e)
	if pts.size() < 2:
		return
	var kind := String(e.get("kind", "link"))
	var col := C_LINK
	var width := 3.0
	match kind:
		"door":
			col = UI.C_KEY
			width = 4.0
		"path":
			col = C_PATH
			width = 3.0
	if i == sel_edge:
		col = C_SEL
		width += 2.0
	elif i == hover_edge:
		col = col.lightened(0.3)
	var a := pts[0]
	var b := pts[1]
	var directed := bool(e.get("directed", false))
	var b2 := _clip_to_node(a, b, String(e["b"])) if directed else b
	draw_line(a, b2, col, width, true)
	if directed:
		var d := (b2 - a).normalized()
		var n := Vector2(-d.y, d.x)
		var tip := b2
		var arrow := PackedVector2Array([tip, tip - d * 16.0 + n * 8.0, tip - d * 16.0 - n * 8.0])
		draw_colored_polygon(arrow, col)
	var label := String(e.get("label", ""))
	if not label.is_empty():
		var mid := (a + b2) * 0.5
		var sz := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, _fs_chip)
		var pad := Vector2(14, 6)
		var r := Rect2(mid - (sz + pad * 2) * 0.5, sz + pad * 2)
		draw_rect(r, Color(0.04, 0.06, 0.07, 0.92))
		draw_rect(r, col, false, 2.0)
		draw_string(_font, Vector2(r.position.x + pad.x, r.position.y + pad.y + _font.get_ascent(_fs_chip)),
				label, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs_chip, col)


func _draw_node(id: String) -> void:
	var n: Dictionary = nodes[id]
	var kind := String(n.get("kind", "room"))
	var flags: Dictionary = n.get("flags", {})
	var selected := id == sel_node or sel_many.has(id) or (_boxing and _box_live.has(id))
	var hovered := id == hover_node or (_linking and id == node_at(_mouse) and id != _link_from)
	var border := UI.C_DIM
	if bool(flags.get("dead", false)):
		border = C_DEAD
	elif bool(flags.get("in_path", false)):
		border = UI.C_KEY
	if selected:
		border = C_SEL
	elif hovered:
		border = UI.C_INK
	var bw := 4.0 if selected else 3.0
	var label := String(n.get("label", id))
	if mode == Mode.DOTS and kind == "room":
		var c := to_screen(n["pos"])
		var r := DOT_R * zoom
		var fill := UI.C_FACE
		if bool(flags.get("in_path", false)):
			fill = Color(0.16, 0.13, 0.08)
		draw_circle(c, r, fill)
		draw_arc(c, r, 0.0, TAU, 48, border, bw, true)
		if bool(flags.get("start", false)):
			draw_arc(c, r + 7.0, 0.0, TAU, 48, UI.C_KEY, 3.0, true)
		if not bool(flags.get("has_img", true)):
			# 这只玩偶在这间屋没图：画个空心问号感的小点
			draw_circle(c, 5.0 * zoom, C_DEAD)
		var code := String(n.get("sub", ""))
		if not code.is_empty():
			_text_center(code, c, _fs_chip, UI.C_INK)
		_text_center(label, c + Vector2(0, r + 6 + _fs_chip), _fs_chip, border if selected else UI.C_INK)
		return
	var rect := _node_rect(id)
	var sr := Rect2(to_screen(rect.position), rect.size * zoom)
	var fill2 := UI.C_FACE
	if kind == "office":
		fill2 = Color(0.06, 0.09, 0.11)
	draw_rect(sr, fill2)
	draw_rect(sr, border, false, bw)
	if mode == Mode.DOTS:
		_text_center(label, sr.get_center(), _fs_chip if kind == "door" else _fs_label, UI.C_KEY if kind == "office" else UI.C_INK)
		return
	# ---- 卡片：缩略图 + 名字
	var frames: Array = n.get("frames", [])
	var thumb_r := Rect2(sr.position + Vector2(12, 12) * zoom, THUMB * zoom)
	if kind == "office":
		thumb_r = Rect2(sr.position + Vector2(32, 44) * zoom, Vector2(276, 140) * zoom)
	draw_rect(thumb_r, UI.C_WELL)
	if not frames.is_empty():
		var iv := maxf(0.02, float(n.get("interval", 0.2)))
		var idx := int(_t / iv) % frames.size() if frames.size() > 1 else 0
		var tex: Texture2D = frames[idx]
		if tex != null:
			var ts := tex.get_size()
			var s := minf(thumb_r.size.x / ts.x, thumb_r.size.y / ts.y)
			var d := ts * s
			draw_texture_rect(tex, Rect2(thumb_r.get_center() - d * 0.5, d), false)
	else:
		_text_center(tr("FE_NO_IMAGE"), thumb_r.get_center(), _fs_chip, UI.C_DIM)
	var ly := sr.position.y + (THUMB.y + 12 + 8) * zoom + _fs_label * 0.5 * zoom
	if kind == "office":
		_text_center(label, sr.position + Vector2(sr.size.x * 0.5, 24 * zoom), _fs_label, UI.C_KEY)
		# 两个门口
		for side in ["L", "R"]:
			var pr := _port_rect(id, side)
			var psr := Rect2(to_screen(pr.position), pr.size * zoom)
			var on: bool = port_at(_mouse) == side
			draw_rect(psr, UI.C_KEY if on else Color(0.16, 0.13, 0.08))
			draw_rect(psr, UI.C_KEY, false, 2.0)
			_text_center(side, psr.get_center(), _fs_chip, Color.BLACK if on else UI.C_KEY)
		var sub := String(n.get("sub", ""))
		if not sub.is_empty():
			_text_center(sub, Vector2(sr.get_center().x, sr.end.y - 22 * zoom), _fs_chip, UI.C_DIM)
	else:
		var code := String(n.get("sub", ""))
		var name := (code + "  " if not code.is_empty() else "") + label
		_text_center(name, Vector2(sr.get_center().x, ly), _fs_label, border if selected else UI.C_INK)
		var extra := String(n.get("extra", ""))
		if not extra.is_empty():
			_text_center(extra, Vector2(sr.get_center().x, ly + _fs_chip * zoom + 6 * zoom), _fs_chip, UI.C_DIM)


func _text_center(s: String, c: Vector2, fs: int, col: Color) -> void:
	# 字号跟着缩放走，但别小到糊：低于 0.6 时钉在 0.6
	var z := maxf(0.6, zoom)
	var size_px := int(fs * z)
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, -1, size_px).x
	draw_string(_font, Vector2(c.x - w * 0.5, c.y + _font.get_ascent(size_px) * 0.5 - _font.get_descent(size_px) * 0.5),
			s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)
