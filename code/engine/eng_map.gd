extends Control

## **常驻地图**（用户令 2026-09-08：「地图是要一直在某个窗口显示的」）。
##
## 原来它是房间那一页里的第二个标签（`page_rooms` 的 `MapPreview`），
## 切去别的步骤就看不见了。现在它归 `engine.gd` 管，**挂在右边那一列的上半截，
## 六个步骤里都在**：改一个房间的位置、连一条走廊、加一扇门，扭头就能看见结果。
##
## ## 它画的就是玩家在监控里看到的那张图
##
## 布局**唯一来源**是项目里每间房的 `pos`（跟房间页那些卡片是同一个坐标），
## 所以"摆卡片"和"画地图"永远是一回事，不存在两份布局要对齐的问题。
##
## 画法照 6F 那张手机地图：先按 `pos` 摆矩形（房间 / 保安室）+ 走廊带子，
## 栅格化成掩码，再沿"一边有一边没有"的格线描墙 —— 描出来的是**连续的墙线**，
## 不是一堆矩形边框，这样两间挨着的屋子会自己并成一间大屋。
##
## ## 它还是个**选择器**
##
## 点地图上的房间 = 选中它（跳到第 4 步并选中）。对小孩来说这是最直觉的入口：
## 看着图上那一块，点它，右边就出来它的设置 —— 不需要先懂"层级树"是什么。

signal picked(id: String)

const UI := preload("res://code/os/os_ui.gd")
const STORE := preload("res://code/engine/eng_store.gd")

const C_BG := Color(7 / 255.0, 10 / 255.0, 12 / 255.0)
const C_INK := Color(150 / 255.0, 205 / 255.0, 210 / 255.0)
const C_WALL := Color(168 / 255.0, 218 / 255.0, 222 / 255.0)
const C_HAIR := Color(44 / 255.0, 74 / 255.0, 80 / 255.0)
const C_DIM := Color(74 / 255.0, 104 / 255.0, 110 / 255.0)
const C_KEY := Color(232 / 255.0, 168 / 255.0, 92 / 255.0)
const C_RED := Color(208 / 255.0, 96 / 255.0, 74 / 255.0)
## 选中那一间垫一层底色。**只垫底不描粗边** —— 墙线本身是地图的骨架，
## 把它加粗会让人以为那间屋变大了。
const C_SEL := Color(232 / 255.0, 168 / 255.0, 92 / 255.0, 0.16)
## 机位按钮（用户令 2026-09-12「每个监控地图每个房间应该是都有一个按钮 并且可以自定义材质」）。
## **跟 engine.js 的 CAMBTN / camBtnRect / drawCamBtn 逐句对应，改一处要改两处。**
const BTN_MAX := Vector2(52.0, 20.0)
const BTN_PAD := 3.0
const BTN_BAR := 4.0
const BTN_R := 3.0
const C_BTN_BG := Color(14 / 255.0, 28 / 255.0, 36 / 255.0)
const C_BTN_BG_SEL := Color(18 / 255.0, 48 / 255.0, 40 / 255.0)
const C_BTN_BG_OFF := Color(24 / 255.0, 26 / 255.0, 28 / 255.0)
const C_BTN_LINE := Color(52 / 255.0, 112 / 255.0, 112 / 255.0)
const C_BTN_LINE_SEL := Color(120 / 255.0, 205 / 255.0, 120 / 255.0)
const C_BTN_LINE_OFF := Color(66 / 255.0, 70 / 255.0, 72 / 255.0)

const K_CORR := 1
const K_DOOR := 2
const K_ROOM := 3
const K_OFFICE := 4

## 谁在用它。engine.gd 给，取项目字典用。
var ctx: Node = null
## 现在选中的是哪一间（"office" / 房间 id / ""）。engine.gd 每次选择变化都会写。
var sel := ""
## 第 4 步框选的一组（两个以上）。跟 sel 一样只垫底色
var sel_many: Array = []

var _hit: Dictionary = {}          ## id -> Rect2，点击命中用；每次 _draw 更新


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func refresh() -> void:
	queue_redraw()


func set_selected(id: String) -> void:
	if sel == id:
		return
	sel = id
	queue_redraw()


func set_selected_many(ids: Array) -> void:
	if sel_many == ids:
		return
	sel_many = ids.duplicate()
	queue_redraw()


func _p() -> Dictionary:
	if ctx == null:
		return {}
	return ctx.call("project")


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		for id: String in _hit:
			if (_hit[id] as Rect2).has_point(mb.position):
				picked.emit(id)
				accept_event()
				return
	var mm := e as InputEventMouseMotion
	if mm != null:
		var on := false
		for id: String in _hit:
			if (_hit[id] as Rect2).has_point(mm.position):
				on = true
				break
		# **光标形状是唯一的"这儿能点"的提示** —— 地图上没有按钮的样子，
		# 不给光标反馈的话小孩不会想到去点它。
		mouse_default_cursor_shape = (Control.CURSOR_POINTING_HAND if on
				else Control.CURSOR_ARROW)


## 布局 + 栅格化。返回 {"nodes": {id: Rect2}, "segs": [[Vector2, Vector2, kind]], "cell": px}
##
## 从 `page_rooms.MapPreview` 原样搬过来的（2026-09-08 重置版面时），
## 一行没改 —— 那套"融合范围 / 直角走廊 / 描墙"的取值是调出来的，别重推。
static func layout(P: Dictionary, box: Rect2) -> Dictionary:
	var pts: Array = []
	var O: Dictionary = P["office"]
	pts.append(["office", Vector2(float(O["pos"]["x"]), float(O["pos"]["y"]))])
	for rid in P["room_order"]:
		var r: Dictionary = P["rooms"][rid]
		pts.append([rid, Vector2(float(r["pos"]["x"]), float(r["pos"]["y"]))])
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for it in pts:
		lo = lo.min(it[1])
		hi = hi.max(it[1])
	var bw := maxf(1.0, hi.x - lo.x)
	var bh := maxf(1.0, hi.y - lo.y)
	var nn: Array[float] = []
	for i in pts.size():
		var best := INF
		for j in pts.size():
			if i != j:
				best = minf(best, (pts[i][1] as Vector2).distance_to(pts[j][1]))
		if is_finite(best):
			nn.append(best)
	nn.sort()
	var cell := 200.0
	if not nn.is_empty():
		cell = minf(nn[nn.size() / 2], nn[0] * 1.6)
	if not (cell > 1.0):
		cell = 200.0
	# 房间块的尺寸 = **融合范围**：两块碰上了就并成一间大屋。
	# 用户令 2026-09-08 两道：先「扩大一倍」（1.0/0.74 -> 2.0/1.48），
	# 再「减小 20%」（x0.8 -> 1.60/1.184）。办公室那块同步。
	var rwU := cell * 1.60
	var rhU := cell * 1.184
	var owU := cell * 1.84
	var ohU := cell * 1.36
	var corU := cell * 0.30
	var pad := 22.0
	var s := minf((box.size.x - pad * 2) / (bw + owU), (box.size.y - pad * 2) / (bh + ohU))
	var ox := box.position.x + (box.size.x - bw * s) * 0.5
	var oy := box.position.y + (box.size.y - bh * s) * 0.5
	var nodes := {}
	for it in pts:
		var is_o: bool = it[0] == "office"
		var c := Vector2(ox + ((it[1] as Vector2).x - lo.x) * s, oy + ((it[1] as Vector2).y - lo.y) * s)
		var sz := Vector2((owU if is_o else rwU) * s, (ohU if is_o else rhU) * s)
		nodes[it[0]] = Rect2(c - sz * 0.5, sz)
	# ---- 栅格
	var gs := maxf(3.0, cell / 6.0 * s)
	var nx := maxi(1, int(ceil(box.size.x / gs)))
	var ny := maxi(1, int(ceil(box.size.y / gs)))
	var mask := PackedByteArray()
	mask.resize(nx * ny)
	var fill_rect := func(r: Rect2, k: int) -> void:
		var i0 := maxi(0, int(floor((r.position.x - box.position.x) / gs)))
		var i1 := mini(nx - 1, int(floor((r.end.x - box.position.x) / gs)))
		var j0 := maxi(0, int(floor((r.position.y - box.position.y) / gs)))
		var j1 := mini(ny - 1, int(floor((r.end.y - box.position.y) / gs)))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var c := Vector2(box.position.x + (i + 0.5) * gs, box.position.y + (j + 0.5) * gs)
				if r.has_point(c) and mask[j * nx + i] < k:
					mask[j * nx + i] = k
	var fill_span := func(x0: float, y0: float, x1: float, y1: float, k: int) -> void:
		var i0 := maxi(0, int(floor((minf(x0, x1) - box.position.x) / gs)))
		var i1 := mini(nx - 1, int(floor((maxf(x0, x1) - box.position.x) / gs)))
		var j0 := maxi(0, int(floor((minf(y0, y1) - box.position.y) / gs)))
		var j1 := mini(ny - 1, int(floor((maxf(y0, y1) - box.position.y) / gs)))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				if mask[j * nx + i] < k:
					mask[j * nx + i] = k
	## 走廊：**横一段 + 竖一段**，拐点上只有一个直角（用户令 2026-09-08）。
	## 斜带子栅格化出来的墙是一级一级的台阶 —— 那就是"锯齿"。全走水平/垂直就没有了。
	var fill_band := func(a: Rect2, b: Rect2, width: float, k: int) -> void:
		var ca := a.get_center()
		var cb := b.get_center()
		var hw := width * 0.5
		var horiz_first := absf(cb.x - ca.x) >= absf(cb.y - ca.y)
		var ex := cb.x if horiz_first else ca.x
		var ey := ca.y if horiz_first else cb.y
		fill_span.call(ca.x - hw, ca.y - hw, ex + hw, ey + hw, k)
		fill_span.call(ex - hw, ey - hw, cb.x + hw, cb.y + hw, k)
	for e in P["edges"]:
		if nodes.has(e["a"]) and nodes.has(e["b"]):
			fill_band.call(nodes[e["a"]], nodes[e["b"]], corU * s, K_CORR)
	for d in P["doors"]:
		if nodes.has(d["room"]) and nodes.has("office"):
			fill_band.call(nodes[d["room"]], nodes["office"], corU * s, K_DOOR)
	for rid in P["room_order"]:
		if nodes.has(rid):
			fill_rect.call(nodes[rid], K_ROOM)
	fill_rect.call(nodes["office"], K_OFFICE)
	# ---- 描墙：网格线两侧一边有一边没有就是墙，颜色跟着有的那一侧；同色连续段合并
	var segs: Array = []
	for j in range(0, ny + 1):
		var run := -1
		var run_k := 0
		for i in range(0, nx + 1):
			var a := int(mask[(j - 1) * nx + i]) if (j > 0 and i < nx) else 0
			var b := int(mask[j * nx + i]) if (j < ny and i < nx) else 0
			var k := (a if a > 0 else b) if ((a > 0) != (b > 0)) else 0
			if k != run_k:
				if run_k > 0:
					segs.append([Vector2(box.position.x + run * gs, box.position.y + j * gs),
						Vector2(box.position.x + i * gs, box.position.y + j * gs), run_k])
				run = i
				run_k = k
	for i in range(0, nx + 1):
		var run := -1
		var run_k := 0
		for j in range(0, ny + 1):
			var a := int(mask[j * nx + i - 1]) if (i > 0 and j < ny) else 0
			var b := int(mask[j * nx + i]) if (i < nx and j < ny) else 0
			var k := (a if a > 0 else b) if ((a > 0) != (b > 0)) else 0
			if k != run_k:
				if run_k > 0:
					segs.append([Vector2(box.position.x + i * gs, box.position.y + run * gs),
						Vector2(box.position.x + i * gs, box.position.y + j * gs), run_k])
				run = j
				run_k = k
	return {"nodes": nodes, "segs": segs, "cell": cell * s}


## 一间房那颗按钮摆在哪（塞进那一格里，留 BTN_PAD 边，最大 BTN_MAX）。
## **engine.js 的 camBtnRect 是同一份算法**
static func btn_rect(r: Rect2) -> Rect2:
	var w := minf(BTN_MAX.x, maxf(16.0, r.size.x - BTN_PAD * 2.0))
	var h := minf(BTN_MAX.y, maxf(10.0, r.size.y - BTN_PAD * 2.0))
	return Rect2((r.get_center() - Vector2(w, h) * 0.5).round(), Vector2(w, h).round())


## 画一颗机位按钮：有自定义图就画图，没有就画默认那颗（深底 + 左边色条 + 编号）。
## 编辑器这边**不分"正在看"**（那是游戏里的事），选中的那间当高亮画
func _draw_cam_btn(b: Rect2, room: Dictionary, f: Font, hot: bool) -> void:
	var has_cam := bool(room["camera"])
	var mb: Dictionary = room.get("map_button", {}) if room.get("map_button") is Dictionary else {}
	var tex := _btn_tex(mb, hot)
	if tex != null:
		draw_texture_rect(tex, _fit(b, tex.get_size()), false,
				Color(1, 1, 1, 0.45) if not has_cam else Color(1, 1, 1, 1))
		return
	var bg := C_BTN_BG_OFF if not has_cam else (C_BTN_BG_SEL if hot else C_BTN_BG)
	var line := C_BTN_LINE_OFF if not has_cam else (C_BTN_LINE_SEL if hot else C_BTN_LINE)
	draw_rect(b, bg, true)
	draw_rect(b, line, false, 1.0)
	draw_rect(Rect2(b.position + Vector2(1, 1), Vector2(BTN_BAR, b.size.y - 2)), line, true)
	var code := String(room["code"])
	if code.is_empty():
		return
	var fs := int(clampf(b.size.y * 0.62, 8.0, 12.0))
	draw_string(f, Vector2(b.position.x + BTN_BAR + 4.0, b.get_center().y + fs * 0.35), code,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_DIM if not has_cam else C_INK)


## 自定义图：正在看那张优先（编辑器里 = 选中的那间），没有就用平时那张
func _btn_tex(mb: Dictionary, hot: bool) -> Texture2D:
	if ctx == null:
		return null
	for key in (["icon_on", "icon"] if hot else ["icon"]):
		var aid: Variant = mb.get(key)
		if aid is String and not String(aid).is_empty():
			var t: Texture2D = STORE.texture(_p(), String(aid))
			if t != null:
				return t
	return null


## 按比例塞进框里（同 engine.js 的 drawFit）
static func _fit(box: Rect2, src: Vector2) -> Rect2:
	if src.x <= 0.0 or src.y <= 0.0:
		return box
	var k := minf(box.size.x / src.x, box.size.y / src.y)
	var sz := src * k
	return Rect2(box.get_center() - sz * 0.5, sz)


func _draw() -> void:
	_hit.clear()
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	draw_rect(Rect2(Vector2.ZERO, size).grow(-0.5), C_HAIR, false, 1.0)
	var P := _p()
	var f: Font = I18n.cjk_font()
	if f == null:
		f = ThemeDB.fallback_font
	var fs := I18n.cjk_font_size(14)
	var small := I18n.cjk_font_size(7)
	if P.is_empty():
		return
	# **一间房都没有的时候画一句话**，不是画一张空图 ——
	# 空白会被读成"地图坏了"，一句"先去第 4 步加房间"读成"还没到时候"。
	if (P["room_order"] as Array).is_empty():
		var msg := tr("FE_MAP_EMPTY")
		var mw := f.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2((size.x - mw) * 0.5, size.y * 0.5), msg,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_DIM)
		return
	var lay := layout(P, Rect2(Vector2(6, 6), size - Vector2(12, 12)))
	var N: Dictionary = lay["nodes"]
	_hit = N.duplicate()
	# 选中那一间垫底色（画在墙线之前，不然会盖住墙）
	# **先调成不透明的颜色再画**（底下只有纯色背景，看起来跟半透明一模一样）：
	# 框选的几间连成一片大屋时矩形会互相叠，半透明的话叠上的地方深一道一道的
	var hi := Color(C_BG.lerp(Color(C_SEL, 1.0), C_SEL.a), 1.0)
	if not sel.is_empty() and N.has(sel):
		draw_rect(N[sel], hi)
	for id in sel_many:
		if id != sel and N.has(id):
			draw_rect(N[id], hi)
	# 角标：房间数 + 比例尺（照 6F 那张的排法）
	var cnt := "%d ROOM" % (P["room_order"] as Array).size()
	var cw_ := f.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	draw_string(f, Vector2(size.x - 10 - cw_, 10 + small), cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, small, C_DIM)
	var sx := 12.0
	var sy := size.y - 12.0
	var sl := clampf(float(lay["cell"]), 24.0, 60.0)
	draw_line(Vector2(sx, sy), Vector2(sx + sl, sy), C_HAIR, 1.0)
	for k in 5:
		var x := sx + sl * k / 4.0
		draw_line(Vector2(x, sy - 3), Vector2(x, sy + 3), C_HAIR, 1.0)
	# 墙：按颜色分四批
	var style := {K_CORR: [C_INK, 1.0], K_DOOR: [C_KEY, 1.5], K_ROOM: [C_WALL, 1.5], K_OFFICE: [C_RED, 2.0]}
	for sg in lay["segs"]:
		var st: Array = style[int(sg[2])]
		draw_line((sg[0] as Vector2).round() + Vector2(0.5, 0.5), (sg[1] as Vector2).round() + Vector2(0.5, 0.5),
				st[0], float(st[1]))
	# 每间房一颗机位按钮（编号印在按钮上）。玩家在游戏里点的就是它
	for rid in P["room_order"]:
		if not N.has(rid):
			continue
		var room: Dictionary = P["rooms"][rid]
		_draw_cam_btn(btn_rect(N[rid]), room, f, rid == sel)
	if N.has("office"):
		var o: Rect2 = N["office"]
		var you := tr("FE_MAP_YOU")
		var yw := f.get_string_size(you, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(o.get_center().x - yw * 0.5, o.get_center().y + fs * 0.35), you,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_RED)
