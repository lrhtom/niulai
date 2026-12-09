extends RefCounted

## 制作引擎的**摆放台** —— 把导出游戏那张 1280x720 的画布缩小摆进编辑器，东西直接拖。
##
## 用户令 2026-09-10：「显示位置 旋转 大小自定义」，圈的是这几样：
##
##     第 1 步   标志图 / 标题 / 副标题
##     第 2 步   主菜单的标题 + 四颗按钮
##     第 5 步   跳杀图（选「自己摆」的时候）
##     第 6 步   夜班画面上那几块：时间 / 电量 / 监控条 / 电话字幕 / 地图 / 机位名 / REC
##
## （门按钮、关门暗板、玩偶站位是贴在**办公室 / 房间图片**上的，还是用
## eng_widgets 的 Placer；这里管的是贴在**屏幕**上的东西。）
##
## ## 小孩怎么用
##
##     按住拖            换位置（靠近画面中线 / 别的东西的边会吸过去，吸上时画一条线）
##     点一下            选中，下面那条出现「大小 %」和「放回原处」
##     方向键            选中之后一次挪 1 像素（按住 Shift 一次 10）
##
## ## 跟 engine.js 是**两份画法**，改一处要改两处
##
## 每一件的「锚点是哪一点、多大、字号几号」都照 engine_web/engine.js 抄的，
## 默认值在 eng_model.gd（logo_layout / menu_layout / hud_layout）。
## 这里画错了不影响导出的游戏，但**小孩看到的就跟玩到的对不上**，
## 所以量字宽用的是跟浏览器同一套系统字体（SystemFont：Segoe UI / 微软雅黑）。

const UI := preload("res://code/os/os_ui.gd")
const W := preload("res://code/engine/eng_widgets.gd")
const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")
const MAP := preload("res://code/engine/eng_map.gd")
const INSP := preload("res://code/engine/eng_insp.gd")

const SW := 1280.0
const SH := 720.0
## 吸附距离（画布像素）。再大拖不到想放的地方，再小吸不上。
const SNAP := 10.0
## 大小 % 的范围（默认）。跳杀图单给（它是乘在图片原尺寸上的）。
const SIZE_LO := 30.0
const SIZE_HI := 300.0

## engine.js 自己的几个字（按**导出的语言**，不按编辑器界面的语言）
const STR := {
	"zh": {"night": "第 %d 夜", "power": "剩余电量", "usage": "耗电", "monitor": "▲  监 控  ▲",
		"skip": "挂断", "cam": "CAM", "clicktostart": "点击开始",
		"reset_hint": "按住 R 键 3 秒重置进度", "door": "门", "you": "你"},
	"en": {"night": "Night %d", "power": "Power left", "usage": "Usage", "monitor": "▲  MONITOR  ▲",
		"skip": "Hang up", "cam": "CAM", "clicktostart": "Click to start",
		"reset_hint": "Hold R for 3 s to reset progress", "door": "DOOR", "you": "YOU"},
}
## engine.js 的 C.dim / C.bad / C.good（C.ink / C.key 能被项目 ui 覆盖，见 ink() / key()）
const C_DIM := Color("#8a8a8a")
const C_GOOD := Color("#7fd6a0")
const C_BAD := Color("#d9483f")
## engine.js 的 MAPC
const M_BG := Color(7 / 255.0, 10 / 255.0, 12 / 255.0, 0.88)
const M_INK := Color(150 / 255.0, 205 / 255.0, 210 / 255.0)
const M_WALL := Color(168 / 255.0, 218 / 255.0, 222 / 255.0)
const M_HAIR := Color(44 / 255.0, 74 / 255.0, 80 / 255.0)
const M_DIM := Color(74 / 255.0, 104 / 255.0, 110 / 255.0)
const M_KEY := Color(232 / 255.0, 168 / 255.0, 92 / 255.0)
const M_RED := Color(208 / 255.0, 96 / 255.0, 74 / 255.0)


# ============================================================================
#  摆放台本体
# ============================================================================
## 一件东西 = 一个字典：
##
##     id     这一件叫什么（"title" / "start" / "clock" ……）
##     name   选中时下面那条显示的名字（i18n key，tr 不认识就原样显示）
##     data   项目里那个 {x, y, s} —— **直接改它**
##     def    默认的 {x, y, s}（「放回原处」用）
##     rect   Callable(stage, data) -> Rect2   画布像素里占多大（点中 / 选中框 / 吸附都用它）
##     paint  Callable(stage, data)            怎么画（用下面那几个画布坐标的画图函数）
##     lo/hi  大小 % 的范围（可不给）
##     kind   属性面板抬头右边那行小字（i18n key）：它是什么
##     props  属性面板长什么样："lay"（位置 + 大小 %，默认）/ "button"（门按钮）
##     xf     {k, ox, oy}（可不给）：data 的 x / y **不是画布坐标**时怎么换算 ——
##            画布 = (ox + x * k, oy + y * k)。门按钮存的是办公室图片像素，就靠它。
##     shape  Callable(stage, data) -> {c, size, rot}（可不给）：转过的东西按这个点中、描框
class Stage extends Control:
	signal selected(id: String)
	## 拖完 / 键盘挪完一件（数据已经写回 data 了）
	signal edited(id: String)
	## 正在拖（每挪一下发一次）—— 属性面板里的 x / y 跟着跳
	signal moving(id: String)

	var bg: Texture2D = null
	## cover = 铺满（标志页 / 主菜单）；contain = 整张放进来（监控画面）；
	## height = 按高铺满、左右居中（办公室，跟 engine.js 的 officeGeom 一样）
	var bg_mode := "cover"
	var items: Array = []
	## 不能拖的参考物：先画（背景之后、东西之前）
	var decor: Callable = Callable()
	var sel := ""
	var hover := ""
	var snap := true
	var t := 0.0
	## 有东西在轮播（多张图）时每帧重画
	var animate := false
	var font_b: Font
	var font_n: Font

	var _drag := ""
	var _grab := Vector2.ZERO
	var _moved := false
	var _guides: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(480, 270)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_CLICK
		clip_contents = true
		font_b = _sys_font(700)
		font_n = _sys_font(400)

	## **跟浏览器同一套字体**：engine.js 的 FONT 是 "Segoe UI", "Microsoft YaHei" ……
	## 不用 term5x7 / cjk.ttf —— 那两个是编辑器界面的字，量出来的宽跟游戏里对不上，
	## 选中框就会比字宽一截或窄一截。
	static func _sys_font(weight: int) -> Font:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Microsoft YaHei", "PingFang SC",
				"Noto Sans CJK SC", "sans-serif"])
		f.font_weight = weight
		return f

	func _process(delta: float) -> void:
		t += delta
		if animate and is_visible_in_tree():
			queue_redraw()

	# ---------------------------------------------------------------- 坐标
	## 画布在控件里的矩形（16:9 等比、居中）
	func view() -> Rect2:
		var kk := minf(size.x / SW, size.y / SH)
		var d := Vector2(SW, SH) * kk
		return Rect2(((size - d) * 0.5).floor(), d)

	func k() -> float:
		return view().size.x / SW

	func to_ctl(p: Vector2) -> Vector2:
		var v := view()
		return v.position + p * (v.size.x / SW)

	func to_stage(q: Vector2) -> Vector2:
		var v := view()
		return (q - v.position) / maxf(0.0001, v.size.x / SW)

	func r_ctl(r: Rect2) -> Rect2:
		return Rect2(to_ctl(r.position), r.size * k())

	func item(id: String) -> Dictionary:
		for it: Dictionary in items:
			if String(it["id"]) == id:
				return it
		return {}

	func rect_of(it: Dictionary) -> Rect2:
		return (it["rect"] as Callable).call(self, it["data"])

	## data 的锚点在画布上的哪儿（见上面 xf）
	func anchor_of(it: Dictionary) -> Vector2:
		var d: Dictionary = it["data"]
		var xf: Dictionary = it.get("xf", {})
		var kk := float(xf.get("k", 1.0))
		return Vector2(float(xf.get("ox", 0.0)) + float(d["x"]) * kk,
				float(xf.get("oy", 0.0)) + float(d["y"]) * kk)

	## 把画布上的点写回 data（换回 data 自己的坐标，取整）。
	## **不叫 set_anchor**：Control 自己有个 set_anchor(side, ...)，同名会被当成覆盖它。
	func place(it: Dictionary, p: Vector2) -> void:
		var d: Dictionary = it["data"]
		var xf: Dictionary = it.get("xf", {})
		var kk := maxf(0.0001, float(xf.get("k", 1.0)))
		d["x"] = roundf((p.x - float(xf.get("ox", 0.0))) / kk)
		d["y"] = roundf((p.y - float(xf.get("oy", 0.0))) / kk)

	## 点 sp 在不在这一件上：转过的按转过的形状算（跟 engine.js 的 inRot 一样），
	## 没转的按框算（多给 4 像素好点中）
	func hits(it: Dictionary, sp: Vector2) -> bool:
		if it.has("shape"):
			var sh: Dictionary = (it["shape"] as Callable).call(self, it["data"])
			var c: Vector2 = sh["c"]
			var half: Vector2 = (sh["size"] as Vector2) * 0.5 + Vector2(4, 4)
			var lp := (sp - c).rotated(-deg_to_rad(float(sh["rot"])))
			return absf(lp.x) <= half.x and absf(lp.y) <= half.y
		return rect_of(it).grow(4.0).has_point(sp)

	# ---------------------------------------------------------------- 画图（画布坐标）
	## 这几句字用哪套字体画。null = 界面自己那套（engine.js 那边是 withFont 改全局 FONT）。
	## **画完要还回去** —— 它是 Stage 的状态，不是参数
	var font_over: Font = null

	## 一行字。`pos` 是锚点，y 是**中线**（engine.js 的 textBaseline = 'middle'）。
	func text(s: String, pos: Vector2, px: float, col: Color, align := "left",
			bold := true, alpha := 1.0) -> void:
		if s.is_empty():
			return
		var f: Font = font_over if font_over != null else (font_b if bold else font_n)
		var fs := maxi(1, roundi(px * k()))
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := to_ctl(pos)
		var x := p.x
		if align == "right":
			x -= w
		elif align == "center":
			x -= w * 0.5
		var base := p.y + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5
		# engine.js 的 text() 带一圈黑影（shadowBlur 6），这里拿一道错位的暗字意思一下
		var off := maxf(1.0, fs * 0.06)
		draw_string(f, Vector2(x + off, base + off), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(0, 0, 0, 0.75 * alpha))
		draw_string(f, Vector2(x, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(col.r, col.g, col.b, col.a * alpha))

	## 字宽（画布像素）。**按原字号量**，不按缩小后的量 —— 小字号的字宽不是线性的。
	func text_w(s: String, px: float, bold := true) -> float:
		var f: Font = font_over if font_over != null else (font_b if bold else font_n)
		var fs := maxi(1, roundi(px))
		return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * (px / float(fs))

	## 折行 —— engine.js 的 wrapText 原样搬过来：中文按字、英文按词。
	func wrap(s: String, px: float, max_w: float, bold := true) -> PackedStringArray:
		var out := PackedStringArray()
		for line: String in s.split("\n"):
			var cjk := false
			for i in line.length():
				var c := line.unicode_at(i)
				if c >= 0x3400 and c <= 0x9FFF:
					cjk = true
					break
			var has_space := line.contains(" ") and not cjk
			var units := PackedStringArray()
			if has_space:
				units = line.split(" ")
			else:
				for i in line.length():
					units.append(line[i])
			var cur := ""
			for u: String in units:
				var cand := u if cur.is_empty() else (cur + " " + u if has_space else cur + u)
				if text_w(cand, px, bold) > max_w and not cur.is_empty():
					out.append(cur)
					cur = u
				else:
					cur = cand
			out.append(cur)
		return out

	func box(r: Rect2, col: Color, filled := true, width := 1.0, rot_deg := 0.0) -> void:
		var rc := r_ctl(r)
		if is_zero_approx(rot_deg):
			draw_rect(rc, col, filled, -1.0 if filled else maxf(1.0, width))
			return
		draw_set_transform(rc.get_center(), deg_to_rad(rot_deg), Vector2.ONE)
		draw_rect(Rect2(-rc.size * 0.5, rc.size), col, filled, -1.0 if filled else maxf(1.0, width))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## 圆角框（engine.js 的 roundRect）
	func rbox(r: Rect2, radius: float, fill: Color, stroke: Color, lw := 1.0, rot_deg := 0.0) -> void:
		var rc := r_ctl(r)
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill
		sb.border_color = stroke
		sb.set_border_width_all(maxi(1, roundi(lw * k())) if stroke.a > 0.0 else 0)
		sb.set_corner_radius_all(maxi(0, roundi(radius * k())))
		sb.anti_aliasing = true
		if is_zero_approx(rot_deg):
			draw_style_box(sb, rc)
			return
		draw_set_transform(rc.get_center(), deg_to_rad(rot_deg), Vector2.ONE)
		draw_style_box(sb, Rect2(-rc.size * 0.5, rc.size))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## 一张图（画布坐标里的矩形），可绕中心转、可左右翻
	func image(tex: Texture2D, r: Rect2, rot_deg := 0.0, flip := false, alpha := 1.0) -> void:
		if tex == null:
			return
		var rc := r_ctl(r)
		if is_zero_approx(rot_deg) and not flip:
			draw_texture_rect(tex, rc, false, Color(1, 1, 1, alpha))
			return
		draw_set_transform(rc.get_center(), deg_to_rad(rot_deg), Vector2(-1.0 if flip else 1.0, 1.0))
		draw_texture_rect(tex, Rect2(-rc.size * 0.5, rc.size), false, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func circle(c: Vector2, radius: float, col: Color) -> void:
		draw_circle(to_ctl(c), maxf(1.0, radius * k()), col)

	## 转过的框里居中写一行字（门按钮上那个字）
	func label_in(s: String, r: Rect2, px: float, col: Color, rot_deg := 0.0) -> void:
		var rc := r_ctl(r)
		var f: Font = font_b
		var fs := maxi(1, roundi(px * k()))
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := (f.get_ascent(fs) - f.get_descent(fs)) * 0.5
		draw_set_transform(rc.get_center(), deg_to_rad(rot_deg), Vector2.ONE)
		draw_string(f, Vector2(-w * 0.5, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# ---------------------------------------------------------------- 画
	func _draw() -> void:
		var v := view()
		draw_rect(Rect2(Vector2.ZERO, size), UI.C_WELL)
		draw_rect(v, Color.BLACK)
		if bg != null:
			_draw_bg()
		if decor.is_valid():
			decor.call(self)
		for it: Dictionary in items:
			(it["paint"] as Callable).call(self, it["data"])
		# 画出画面外的部分：盖一层，看得见但一看就知道「这儿玩的时候看不到」
		var veil := Color(UI.C_WELL, 0.82)
		draw_rect(Rect2(0, 0, size.x, v.position.y), veil)
		draw_rect(Rect2(0, v.end.y, size.x, size.y - v.end.y), veil)
		draw_rect(Rect2(0, v.position.y, v.position.x, v.size.y), veil)
		draw_rect(Rect2(v.end.x, v.position.y, size.x - v.end.x, v.size.y), veil)
		draw_rect(v, UI.C_DIM, false, 2.0)
		for it: Dictionary in items:
			var id := String(it["id"])
			if id != sel and id != hover:
				continue
			var col := UI.C_KEY if id == sel else Color(UI.C_INK, 0.7)
			var lw := 3.0 if id == sel else 2.0
			var r := r_ctl(rect_of(it)).grow(4.0)
			if it.has("shape"):
				# 转过的：沿着它自己的边描（描成外接框的话，看着像选中了一大块空地）
				var sh: Dictionary = (it["shape"] as Callable).call(self, it["data"])
				var sz: Vector2 = (sh["size"] as Vector2) * k() + Vector2(8, 8)
				draw_set_transform(to_ctl(sh["c"]), deg_to_rad(float(sh["rot"])), Vector2.ONE)
				draw_rect(Rect2(-sz * 0.5, sz), col, false, lw)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				draw_rect(r, col, false, lw)
			if id == sel:
				_tag(tr(String(it["name"])), r)
		for g: Array in _guides:
			draw_line(to_ctl(g[0]), to_ctl(g[1]), Color(UI.C_KEY, 0.9), 2.0)

	func _draw_bg() -> void:
		var ts := Vector2(bg.get_size())
		if ts.x <= 0.0 or ts.y <= 0.0:
			return
		var r: Rect2
		if bg_mode == "contain":
			var s := minf(SW / ts.x, SH / ts.y)
			r = Rect2((Vector2(SW, SH) - ts * s) * 0.5, ts * s)
		elif bg_mode == "height":
			var s2 := SH / ts.y
			var dw := ts.x * s2
			var ox := (SW - dw) * 0.5 if dw <= SW else -(dw - SW) * 0.5
			r = Rect2(ox, 0.0, dw, SH)
		else:
			var s3 := maxf(SW / ts.x, SH / ts.y)
			r = Rect2((Vector2(SW, SH) - ts * s3) * 0.5, ts * s3)
		# 只画画布里那一块（图比画布大的时候别画到外面去）
		var v := view()
		var rc := r_ctl(r)
		var vis := rc.intersection(v)
		if vis.size.x <= 0.0 or vis.size.y <= 0.0:
			return
		var src := Rect2((vis.position - rc.position) / rc.size * ts, vis.size / rc.size * ts)
		draw_texture_rect_region(bg, vis, src)

	## 选中那一件头上挂个名字
	func _tag(s: String, r: Rect2) -> void:
		var f := UI.font(true)
		if f == null:
			f = ThemeDB.fallback_font
		var fs := 26
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y := r.position.y - fs - 10.0
		if y < 2.0:
			y = r.end.y + 4.0
		var x := clampf(r.position.x, 2.0, maxf(2.0, size.x - w - 14.0))
		draw_rect(Rect2(x, y, w + 12.0, fs + 8.0), Color(UI.C_KEY, 0.92))
		draw_string(f, Vector2(x + 6.0, y + fs * 0.92), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.C_WELL)

	# ---------------------------------------------------------------- 输入
	func _hit(sp: Vector2) -> String:
		for i in range(items.size() - 1, -1, -1):
			var it: Dictionary = items[i]
			if hits(it, sp):
				return String(it["id"])
		return ""

	func select(id: String) -> void:
		if sel == id:
			return
		sel = id
		queue_redraw()
		selected.emit(id)

	func _gui_input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				grab_focus()
				var sp := to_stage(mb.position)
				var id := _hit(sp)
				select(id)
				if not id.is_empty():
					_drag = id
					_moved = false
					_grab = sp - anchor_of(item(id))
			else:
				if not _drag.is_empty() and _moved:
					edited.emit(_drag)
				_drag = ""
				_guides.clear()
				queue_redraw()
			accept_event()
			return
		var mm := e as InputEventMouseMotion
		if mm != null:
			var sp2 := to_stage(mm.position)
			if not _drag.is_empty():
				_drag_to(sp2)
				accept_event()
				return
			var h := _hit(sp2)
			if h != hover:
				hover = h
				queue_redraw()
			mouse_default_cursor_shape = Control.CURSOR_MOVE if not h.is_empty() else Control.CURSOR_ARROW
			return
		var kb := e as InputEventKey
		if kb != null and kb.pressed and not sel.is_empty():
			var step := 10.0 if kb.shift_pressed else 1.0
			var dv := Vector2.ZERO
			match kb.keycode:
				KEY_LEFT: dv = Vector2(-step, 0)
				KEY_RIGHT: dv = Vector2(step, 0)
				KEY_UP: dv = Vector2(0, -step)
				KEY_DOWN: dv = Vector2(0, step)
			if dv != Vector2.ZERO:
				var it2 := item(sel)
				var xf: Dictionary = it2.get("xf", {})
				# 一次挪 data 自己的 1 个单位（按钮是办公室图片的 1 像素）
				var a := anchor_of(it2) + dv * float(xf.get("k", 1.0))
				place(it2, Vector2(clampf(a.x, 0.0, SW), clampf(a.y, 0.0, SH)))
				queue_redraw()
				moving.emit(sel)
				edited.emit(sel)
				accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and _drag.is_empty() and not hover.is_empty():
			hover = ""
			queue_redraw()

	func _drag_to(sp: Vector2) -> void:
		var it := item(_drag)
		if it.is_empty():
			return
		# 在画布坐标里拖、吸附，最后一步才换回 data 自己的坐标
		var a := sp - _grab
		a = Vector2(clampf(a.x, 0.0, SW), clampf(a.y, 0.0, SH))
		place(it, a)
		_guides.clear()
		if snap and not Input.is_key_pressed(KEY_ALT):
			var r := rect_of(it)
			var bx := _snap_x(r, _drag)
			if not bx.is_empty():
				a.x += float(bx[0])
				_guides.append([Vector2(float(bx[1]), 0.0), Vector2(float(bx[1]), SH)])
			var by := _snap_y(r, _drag)
			if not by.is_empty():
				a.y += float(by[0])
				_guides.append([Vector2(0.0, float(by[1])), Vector2(SW, float(by[1]))])
			place(it, a)
		_moved = true
		queue_redraw()
		moving.emit(_drag)

	## 横向吸附：返回 [要挪多少, 吸到的那条线的 x]，吸不上返回 []。
	## 能吸的线：画面竖中线（对这一件的中心）+ 别的每一件的左边 / 中线 / 右边（对这一件的同一条）。
	func _snap_x(r: Rect2, self_id: String) -> Array:
		var cand: Array = [[r.get_center().x, SW * 0.5]]
		for o: Dictionary in items:
			if String(o["id"]) == self_id:
				continue
			var q := rect_of(o)
			cand.append([r.position.x, q.position.x])
			cand.append([r.get_center().x, q.get_center().x])
			cand.append([r.end.x, q.end.x])
		return _best(cand)

	func _snap_y(r: Rect2, self_id: String) -> Array:
		var cand: Array = [[r.get_center().y, SH * 0.5]]
		for o: Dictionary in items:
			if String(o["id"]) == self_id:
				continue
			var q := rect_of(o)
			cand.append([r.position.y, q.position.y])
			cand.append([r.get_center().y, q.get_center().y])
			cand.append([r.end.y, q.end.y])
		return _best(cand)

	static func _best(cand: Array) -> Array:
		var best: Array = []
		var bd := SNAP
		for c: Array in cand:
			var dd := float(c[1]) - float(c[0])
			if absf(dd) < bd:
				bd = absf(dd)
				best = [dd, float(c[1])]
		return best


# ============================================================================
#  摆放台 + 下面那一条（选中了谁 / 全部放回原处）
# ============================================================================
## **属性不在这一条里**（用户令 2026-09-10「会有地方显示这些 ui 的属性，布局参考 godot」）：
## 选中一件，页面把右边「在这里改」换成它的属性面板（下面的 Props，照 Godot 的检查器排），
## 就像 Godot 里点一个节点、检查器就是它。点画面空白处 = 取消选中，右边回到这一页的设置。
##
## 跳杀图那块摆放台本身就挂在检查器里，`inline_props = true` 让属性面板直接接在画布下面。
class StageEditor extends VBoxContainer:
	## 挪了 / 改大小了 / 放回原处了
	signal edited

	var stage: Stage
	var show_reset_all := true
	var inline_props := false
	## 建属性面板要用：engine.gd（选图标文件）和项目字典
	var ctx: Node = null
	var project: Dictionary = {}
	var _hint: Label = null
	var _bar: HFlowContainer
	## 把多出来的高度吃掉的空白 —— 画布**不**跟着拉高（它是 16:9，拉高了也只是
	## 上下两截黑边），这样下面那一条才能紧贴着画布，不会被挤到最底下。
	var _spacer: Control
	var _name: Label
	var _reset_all: Button
	var _inline: VBoxContainer
	var _props: Props = null

	## `hint_key` 给空串就不要顶上那句说明（页面自己已经说过了的时候）。
	func _init(hint_key := "FE_STAGE_HINT") -> void:
		add_theme_constant_override("separation", 10)
		if not hint_key.is_empty():
			_hint = W.note(self, hint_key)
		stage = Stage.new()
		stage.size_flags_vertical = Control.SIZE_FILL
		add_child(stage)
		_bar = HFlowContainer.new()
		_bar.add_theme_constant_override("h_separation", 14)
		_bar.add_theme_constant_override("v_separation", 8)
		add_child(_bar)
		# 名字那格**按字长**，不钉宽也不切：「先在上面点一个东西」九个字 432 宽，
		# 钉 300 的话后半截就没了。太长（玩家自己写的按钮字）就缩字号，见 _sync_bar。
		_name = Label.new()
		_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_name.custom_minimum_size = Vector2(0, W.ROW_H - 8)
		_bar.add_child(_name)
		_reset_all = W.button(_bar, "FE_RESET_ALL", false)
		_reset_all.pressed.connect(_on_reset_all)
		_inline = VBoxContainer.new()
		_inline.add_theme_constant_override("separation", 10)
		add_child(_inline)
		_spacer = Control.new()
		_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(_spacer)
		stage.selected.connect(func(_id: String): _sync_bar(); _build_inline())
		stage.edited.connect(func(_id: String): _sync_bar(); sync_props(); edited.emit())
		stage.moving.connect(func(_id: String): sync_props())
		_sync_bar()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			# 等这一帧排完版再量（自动换行那句说明的高度要先按新宽度算出来）
			_fit_stage.call_deferred()

	## 画布高 = 宽 x 9/16，但不超过「总高 - 说明 - 下面那一条」。
	## 挂在检查器里（inline_props）的那块不封顶：检查器是竖着滚的，要多高给多高。
	func _fit_stage() -> void:
		if not is_inside_tree():
			return
		var want := size.x * SH / SW
		if not inline_props:
			var sep := float(get_theme_constant("separation"))
			var used := sep * 3.0 + _bar.get_combined_minimum_size().y
			if _hint != null and _hint.visible:
				used += _hint.get_combined_minimum_size().y
			want = minf(want, size.y - used)
		var h := clampf(want, 160.0, 4000.0)
		if absf(stage.custom_minimum_size.y - h) > 0.5:
			stage.custom_minimum_size.y = h

	## 换一批东西（切页 / 数据变了）。选中的那件还在就接着选着；
	## 不在了（比如切到「看办公室时」，地图没了）就当成取消选中 —— 发 selected("")，
	## 页面好把右边换回这一页的设置。
	func set_items(list: Array) -> void:
		var had := stage.sel
		stage.items = list
		if stage.item(stage.sel).is_empty():
			stage.sel = ""
		stage.hover = ""
		stage.queue_redraw()
		_sync_bar()
		if had != stage.sel:
			stage.selected.emit(stage.sel)
		elif inline_props:
			_build_inline()

	func refresh_lang() -> void:
		_sync_bar()
		stage.queue_redraw()

	## 属性面板里的数跟着画布上的东西走（拖动的每一下都来）
	func sync_props() -> void:
		if _props != null and is_instance_valid(_props):
			_props.sync()

	func _build_inline() -> void:
		if not inline_props:
			return
		for c in _inline.get_children():
			_inline.remove_child(c)
			c.queue_free()
		_props = null
		var it := stage.item(stage.sel)
		if it.is_empty():
			return
		_props = Props.new(self, it, project, ctx, false)
		_inline.add_child(_props)

	func _sync_bar() -> void:
		var it := stage.item(stage.sel)
		var has := not it.is_empty()
		var nm := tr(String(it["name"])) if has else tr("FE_STAGE_NONE")
		UI.put_fit(_name, nm, UI.S_TINY, 560.0)
		UI.tint(_name, UI.C_KEY if has else UI.C_DIM)
		_reset_all.visible = show_reset_all and stage.items.size() > 1

	## 一件放回原处（属性面板里那颗按钮叫的）
	func reset_one(it: Dictionary) -> void:
		_put_back(it)
		stage.queue_redraw()
		sync_props()
		edited.emit()

	func _on_reset_all() -> void:
		for it: Dictionary in stage.items:
			if String(it.get("props", "lay")) == "button":
				continue
			_put_back(it)
		stage.queue_redraw()
		sync_props()
		_sync_bar()
		edited.emit()

	## 只放回「摆放」那几项（位置 / 大小 / 宽高 / 旋转），**图标不动** ——
	## 图标是作者挑的图，不是摆放；点「放回原处」把图也清掉会吓人一跳。
	static func _put_back(it: Dictionary) -> void:
		var d: Dictionary = it["data"]
		var df: Dictionary = it["def"]
		for key in ["x", "y", "s", "w", "h", "rot"]:
			if df.has(key):
				d[key] = df[key]


# ============================================================================
#  属性面板（照 Godot 的检查器）
# ============================================================================
## 一件东西的属性：抬头（名字 + 它是什么）+ ▾ 变换 + （按钮才有）▾ 外观 + 两颗按钮。
##
##     props = "lay"      位置 x/y（画布像素）+ 大小 %
##     props = "button"   位置 x/y（办公室图片像素）+ 尺寸 w/h + 旋转 + 图标 / 按下后的图标
##
## **改这里 = 改画布上那一件**，拖画布上那一件 = 这里的数跟着跳（sync）。
class Props extends VBoxContainer:
	signal back
	var ed: StageEditor
	var it: Dictionary
	var P: Dictionary
	var ctx: Node
	var _pos: INSP.Vec2
	var _size: INSP.Spin = null
	var _wh: INSP.Vec2 = null
	var _rot: INSP.Rot = null

	func _init(editor: StageEditor, item_: Dictionary, project: Dictionary, c: Node,
			with_back := true) -> void:
		ed = editor
		it = item_
		P = project
		ctx = c
		add_theme_constant_override("separation", 10)
		INSP.header(self, tr(String(it["name"])), String(it.get("kind", "")))
		var d: Dictionary = it["data"]
		var sec := INSP.Section.new("FE_P_TRANSFORM")
		add_child(sec)
		if String(it.get("props", "lay")) == "button":
			_build_button(sec, d)
		else:
			_pos = INSP.Vec2.new(float(d["x"]), float(d["y"]), Vector2.ZERO, Vector2(SW, SH))
			_pos.changed.connect(func(x: float, y: float): d["x"] = x; d["y"] = y; _touch())
			INSP.row(sec.body, "FE_P_POS", _pos, "FE_P_POS_HELP")
			_size = INSP.Spin.new(_sc(d) * 100.0, float(it.get("lo", SIZE_LO)), float(it.get("hi", SIZE_HI)),
					1.0, 0, "%", 2.0)
			_size.changed.connect(func(v: float): d["s"] = v / 100.0; _touch())
			INSP.row(sec.body, "FE_P_SIZE", _size)
			# 主菜单的标题 / 四颗按钮：**用一张图代替字**（用户令 2026-09-11）。
			# 跟门按钮的图标一个排法（▾ 外观 + 图片槽），槽也收文档树拖过来的图
			if it.has("img") and ctx != null:
				var look := INSP.Section.new("FE_P_LOOK")
				add_child(look)
				var im: Dictionary = it["img"]
				var slot := W.ImageSlot.new(ctx, im["holder"], String(im["key"]), "FE_P_PIC")
				slot.changed.connect(_touch)
				INSP.image_row(look.body, slot)
				W.note(look.body, "FE_P_PIC_NOTE")
		# ▾ 声音：主菜单四颗按钮 / 门按钮自己的声音（用户令 2026-09-12「自定义点击或者交互效果音效」）。
		# 件上带 `snd = {holder, slots: [[键, 标签], ...]}` 的才有这一节（menu_items / door_items 挂的）
		if it.has("snd") and ctx != null:
			_build_sound(it["snd"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		add_child(row)
		var rst := W.button(row, "FE_RESET_ONE", false)
		rst.pressed.connect(func(): ed.reset_one(it); sync())
		if with_back:
			var bk := W.button(row, "FE_P_BACK", false)
			bk.pressed.connect(func(): back.emit())

	## 门按钮：位置和尺寸都是**办公室图片像素**（跟第 4 步的摆位器是同一份数）
	func _build_button(sec: INSP.Section, d: Dictionary) -> void:
		_pos = INSP.Vec2.new(float(d["x"]), float(d["y"]), Vector2(-4000, -4000), Vector2(8000, 8000))
		_pos.changed.connect(func(x: float, y: float): d["x"] = x; d["y"] = y; _touch())
		INSP.row(sec.body, "FE_P_POS", _pos, "FE_P_POS_BTN_HELP")
		_wh = INSP.Vec2.new(float(d["w"]), float(d["h"]), Vector2(20, 20), Vector2(800, 800), 1.0, 0,
				PackedStringArray(["w", "h"]))
		_wh.changed.connect(func(w: float, h: float): d["w"] = w; d["h"] = h; _touch())
		INSP.row(sec.body, "FE_P_WH", _wh)
		_rot = INSP.Rot.new(float(d.get("rot", 0.0)))
		_rot.changed.connect(func(v: float): d["rot"] = v; _touch())
		INSP.row(sec.body, "FE_P_ROT", _rot)
		if ctx == null:
			return
		var look := INSP.Section.new("FE_P_LOOK")
		add_child(look)
		var ic := W.ImageSlot.new(ctx, d, "icon", "FE_BTN_ICON")
		ic.changed.connect(func():
			# 换了图标：**高按图标的比例重算**（宽不动），不然图会被拉扁 / 拉长
			var aid: Variant = d.get("icon")
			var tex: Texture2D = STORE.texture(P, String(aid)) if aid is String and not String(aid).is_empty() else null
			if tex != null and tex.get_width() > 0:
				d["h"] = clampf(roundf(float(d["w"]) * tex.get_height() / tex.get_width()), 20.0, 800.0)
			sync()
			_touch())
		INSP.image_row(look.body, ic)
		var ic2 := W.ImageSlot.new(ctx, d, "icon_on", "FE_BTN_ICON_ON")
		ic2.changed.connect(_touch)
		INSP.image_row(look.body, ic2)
		W.note(look.body, "FE_BTN_ICON_NOTE")

	func _build_sound(snd: Dictionary) -> void:
		var sec := INSP.Section.new("FE_P_SOUND")
		add_child(sec)
		var holder: Dictionary = snd["holder"]
		for pair: Array in snd["slots"]:
			var a := W.AudioSlot.new(ctx, holder, String(pair[0]), String(pair[1]))
			a.changed.connect(_touch)
			INSP.image_row(sec.body, a)
		W.note(sec.body, "FE_P_SOUND_NOTE")

	func _touch() -> void:
		ed.stage.queue_redraw()
		ed.edited.emit()

	## 大小倍数（内部类叫不到外面那个 _s()，这里单写一份）
	static func _sc(d: Dictionary) -> float:
		var v := float(d.get("s", 1.0))
		return v if v > 0.0 else 1.0

	func sync() -> void:
		var d: Dictionary = it["data"]
		_pos.set_values(float(d["x"]), float(d["y"]))
		if _size != null:
			_size.set_value(_sc(d) * 100.0)
		if _wh != null:
			_wh.set_values(float(d["w"]), float(d["h"]))
		if _rot != null:
			_rot.set_value(float(d.get("rot", 0.0)))


# ============================================================================
#  小工具
# ============================================================================
static func item(id: String, name: String, data: Dictionary, def: Dictionary,
		rect: Callable, paint: Callable, lo := SIZE_LO, hi := SIZE_HI, kind := "") -> Dictionary:
	return {"id": id, "name": name, "data": data, "def": def, "rect": rect, "paint": paint,
		"lo": lo, "hi": hi, "kind": kind, "props": "lay"}


static func _pt(d: Dictionary) -> Vector2:
	return Vector2(float(d["x"]), float(d["y"]))


static func _s(d: Dictionary) -> float:
	var s := float(d.get("s", 1.0))
	return s if s > 0.0 else 1.0


static func S(P: Dictionary, key: String) -> String:
	var lang := "en" if String(P.get("lang", "zh")) == "en" else "zh"
	return String(STR[lang].get(key, key))


## 项目自己的字色（engine.js 的 C.ink / C.key，项目 ui 里能改）
static func ink(P: Dictionary) -> Color:
	var s := String((P.get("ui", {}) as Dictionary).get("ink", "#e8e8e8"))
	return Color.html(s) if Color.html_is_valid(s) else Color("#e8e8e8")


static func key(P: Dictionary) -> Color:
	var s := String((P.get("ui", {}) as Dictionary).get("key", "#e9a85c"))
	return Color.html(s) if Color.html_is_valid(s) else Color("#e9a85c")


static func textures(P: Dictionary, ids: Array) -> Array:
	var out: Array = []
	for aid in ids:
		var tex: Texture2D = STORE.texture(P, String(aid))
		if tex != null:
			out.append(tex)
	return out


static func first_tex(P: Dictionary, set_ref: Dictionary) -> Texture2D:
	var imgs: Array = set_ref.get("images", [])
	return STORE.texture(P, String(imgs[0])) if not imgs.is_empty() else null


## 图集此刻该显示哪一张（engine.js 的 frameImg）
static func frame(frames: Array, interval: float, t: float) -> Texture2D:
	if frames.is_empty():
		return null
	if frames.size() == 1:
		return frames[0]
	var iv := maxf(0.02, interval)
	return frames[int(maxf(0.0, t) / iv) % frames.size()]


## 居中 / 左 / 右对齐的一行字占多大（画布像素，y 按中线上下各半个字高）
static func text_rect(st: Stage, s: String, d: Dictionary, px: float, align: String,
		bold := true) -> Rect2:
	var sc := _s(d)
	var w := maxf(8.0, st.text_w(s, px * sc, bold))
	var h := px * sc * 1.25
	var x := float(d["x"])
	if align == "right":
		x -= w
	elif align == "center":
		x -= w * 0.5
	return Rect2(x, float(d["y"]) - h * 0.5, w, h)


## engine.js 的 fitRect
static func fit_rect(ts: Vector2, box: Rect2) -> Rect2:
	if ts.x <= 0.0 or ts.y <= 0.0:
		return box
	var s := minf(box.size.x / ts.x, box.size.y / ts.y)
	var d := ts * s
	return Rect2(box.position + (box.size - d) * 0.5, d)


# ============================================================================
#  第 1 步：标志页（engine.js 的 Logo）
# ============================================================================
static func _logo_title(P: Dictionary) -> String:
	var L: Dictionary = P["logo"]
	var t := String(L.get("title", ""))
	if t.is_empty():
		t = String(P.get("name", ""))
	return t if not t.is_empty() else "FNAF"


## 标志图：原来那块 W*0.6 x H*0.56 的框，按 s 缩放、中心在锚点，图 contain 进去
static func _logo_img_rect(tex: Texture2D, d: Dictionary) -> Rect2:
	var sc := _s(d)
	var bw := SW * 0.6 * sc
	var bh := SH * 0.56 * sc
	var ts := Vector2(tex.get_size()) if tex != null else Vector2(bw, bh)
	return fit_rect(ts, Rect2(float(d["x"]) - bw * 0.5, float(d["y"]) - bh * 0.5, bw, bh))


static func logo_items(P: Dictionary) -> Array:
	var L: Dictionary = P["logo"]
	var LY: Dictionary = L["layout"]
	var D := MODEL.logo_layout()
	var out: Array = []
	var frames := textures(P, L["images"])
	if not frames.is_empty():
		# 有标志图就画图，**不画标题**（engine.js 原来就是二选一）
		out.append(item("image", "FE_LAY_LOGO_IMG", LY["image"], D["image"],
			func(_st, d): return _logo_img_rect(frames[0], d),
			func(st, d): _paint_logo_img(st, frames, L, d)))
	else:
		out.append(item("title", "FE_LAY_TITLE", LY["title"], D["title"],
			func(st, d): return text_rect(st, _logo_title(P), d, 72.0, "center"),
			func(st, d): st.text(_logo_title(P), _pt(d), 72.0 * _s(d), ink(P), "center")))
	if not String(L.get("subtitle", "")).is_empty():
		out.append(item("subtitle", "FE_LAY_SUBTITLE", LY["subtitle"], D["subtitle"],
			func(st, d): return text_rect(st, String(L["subtitle"]), d, 26.0, "center", false),
			func(st, d): st.text(String(L["subtitle"]), _pt(d), 26.0 * _s(d), C_DIM, "center", false)))
	for it: Dictionary in out:
		it["kind"] = "FE_KIND_PIC" if String(it["id"]) == "image" else "FE_KIND_TEXT"
	return out


static func _paint_logo_img(st: Stage, frames: Array, L: Dictionary, d: Dictionary) -> void:
	var tex := frame(frames, float(L["interval"]), st.t)
	st.image(tex, _logo_img_rect(tex, d))


## 不能拖的：「点击开始」那行（运行时第一次点之前一直在）
static func logo_decor(st: Stage, P: Dictionary) -> void:
	st.text(S(P, "clicktostart"), Vector2(SW * 0.5, SH * 0.9), 22.0, C_DIM, "center", false, 0.8)


# ============================================================================
#  第 2 步：主菜单（engine.js 的 Menu）
# ============================================================================
static func _menu_title(P: Dictionary) -> String:
	var n := String(P.get("name", ""))
	return n if not n.is_empty() else "FNAF"


static func _menu_title_lines(st: Stage, P: Dictionary, d: Dictionary) -> PackedStringArray:
	var sc := _s(d)
	var tw := maxf(120.0, minf(SW * 0.55 * sc, SW - float(d["x"]) - 20.0))
	return st.wrap(_menu_title(P), 54.0 * sc, tw)


static func _menu_title_rect(st: Stage, P: Dictionary, d: Dictionary) -> Rect2:
	var tex := _menu_title_tex(P)
	if tex != null:
		return _menu_title_img_rect(tex, d)
	var sc := _s(d)
	var lines := _menu_title_lines(st, P, d)
	var w := 8.0
	for l in lines:
		w = maxf(w, st.text_w(l, 54.0 * sc))
	var half := 54.0 * sc * 0.625
	return Rect2(float(d["x"]), float(d["y"]) - half, w, (lines.size() - 1) * 62.0 * sc + half * 2.0)


static func _paint_menu_title(st: Stage, P: Dictionary, d: Dictionary) -> void:
	var tex := _menu_title_tex(P)
	if tex != null:
		st.image(tex, _menu_title_img_rect(tex, d))
		return
	var lines := _menu_title_lines(st, P, d)
	var sc := _s(d)
	for i in lines.size():
		st.text(lines[i], Vector2(float(d["x"]), float(d["y"]) + i * 62.0 * sc), 54.0 * sc, ink(P), "left")


## ## 用图代替字（用户令 2026-09-11「主菜单的文字比如未命名这些的可以替换图片」）
##
## 放了图就**只画图不画字**，锚点不变：**图的左边中点 = 原来那行字的左端中线**，
## 所以字换成图、图换回字，左边和上下都还在原处。图按比例塞进一个框（不拉扁）：
##   标题  宽 = 原来折行那个宽（W*0.55*s，别伸出画布右边），高 160*s
##   按钮  宽 480*s，高 52*s（= 按钮能点的那一条的高）
## 按钮能点的那一块照旧是整条 52 高，宽 = 图的宽（至少 52*s，太窄的图也点得中）。
## engine.js 的 Menu（titleRect / layout）逐句同一套，**改一处要改两处**。
static func _menu_title_tex(P: Dictionary) -> Texture2D:
	var aid: Variant = (P["menu"] as Dictionary).get("title_image")
	return STORE.texture(P, String(aid)) if aid is String and not String(aid).is_empty() else null


static func _menu_title_img_rect(tex: Texture2D, d: Dictionary) -> Rect2:
	var sc := _s(d)
	var tw := maxf(120.0, minf(SW * 0.55 * sc, SW - float(d["x"]) - 20.0))
	var sz := _fit_in(Vector2(tex.get_size()), tw, 160.0 * sc)
	return Rect2(float(d["x"]), float(d["y"]) - sz.y * 0.5, sz.x, sz.y)


static func _btn_tex(P: Dictionary, k: String) -> Texture2D:
	var aid: Variant = (P["menu"]["buttons"][k] as Dictionary).get("icon")
	return STORE.texture(P, String(aid)) if aid is String and not String(aid).is_empty() else null


## 图按比例塞进 bw x bh 的框，返回画出来多大
static func _fit_in(ts: Vector2, bw: float, bh: float) -> Vector2:
	if ts.x <= 0.0 or ts.y <= 0.0:
		return Vector2(bw, bh)
	var k := minf(bw / ts.x, bh / ts.y)
	return ts * k


static func _btn_img_size(tex: Texture2D, d: Dictionary) -> Vector2:
	var sc := _s(d)
	return _fit_in(Vector2(tex.get_size()), 480.0 * sc, 52.0 * sc)


static func _btn_label(P: Dictionary, k: String, defs: Dictionary) -> String:
	var s := String(P["menu"]["buttons"][k].get("label", "")).strip_edges()
	return s if not s.is_empty() else String(defs.get(k, k))


## 按钮能点的那一块（engine.js 的 layout()：至少 240 宽，52 高，锚在字的左端中线）。
## 放了图：宽 = 图画出来的宽（至少 52），高照旧 52。
static func _menu_btn_rect(st: Stage, P: Dictionary, k: String, label: String, d: Dictionary) -> Rect2:
	var sc := _s(d)
	var tex := _btn_tex(P, k)
	var w := 0.0
	if tex != null:
		w = maxf(_btn_img_size(tex, d).x, 52.0 * sc)
	else:
		w = maxf(240.0 * sc, st.text_w(label, 40.0 * sc) + 60.0 * sc)
	return Rect2(float(d["x"]), float(d["y"]) - 26.0 * sc, w, 52.0 * sc)


static func _paint_menu_btn(st: Stage, P: Dictionary, k: String, label: String, d: Dictionary) -> void:
	var tex := _btn_tex(P, k)
	if tex != null:
		var sz := _btn_img_size(tex, d)
		st.image(tex, Rect2(float(d["x"]), float(d["y"]) - sz.y * 0.5, sz.x, sz.y))
		return
	st.text(label, _pt(d), 40.0 * _s(d), ink(P), "left")


## `names` = 按钮 id -> 选中时显示的名字（i18n key）；`defs` = 没填字时的默认字。
## 每一件多带一个 `img`：{holder, key} —— 属性面板「外观」那一节拿它放「用图代替字」的图片槽。
static func menu_items(P: Dictionary, names: Dictionary, defs: Dictionary) -> Array:
	var ML: Dictionary = P["menu"]["layout"]
	var D := MODEL.menu_layout()
	var out: Array = []
	var t := item("title", "FE_LAY_TITLE", ML["title"], D["title"],
		func(st, d): return _menu_title_rect(st, P, d),
		func(st, d): _paint_menu_title(st, P, d))
	t["img"] = {"holder": P["menu"], "key": "title_image"}
	out.append(t)
	for k: String in MODEL.MENU_BTNS:
		var b := item(k, String(names.get(k, k)), ML[k], D[k],
			func(st, d): return _menu_btn_rect(st, P, k, _btn_label(P, k, defs), d),
			func(st, d): _paint_menu_btn(st, P, k, _btn_label(P, k, defs), d))
		b["img"] = {"holder": P["menu"]["buttons"][k], "key": "icon"}
		b["snd"] = {"holder": P["menu"]["buttons"][k],
			"slots": [["sound", "FE_P_SND_CLICK"], ["sound_hover", "FE_P_SND_HOVER"]]}
		out.append(b)
	for it: Dictionary in out:
		it["kind"] = "FE_KIND_TEXT" if String(it["id"]) == "title" else "FE_KIND_MENU_BTN"
	if _menu_title_tex(P) != null:
		t["kind"] = "FE_KIND_PIC"
	return out


static func menu_decor(st: Stage, P: Dictionary) -> void:
	st.text(S(P, "reset_hint"), Vector2(30.0, SH - 30.0), 16.0, Color("#555555"), "left", false)


# ============================================================================
#  第 6 步：夜班画面（engine.js 的 Night.drawHUD / drawCamera / Phone）
# ============================================================================
static func _hour0(P: Dictionary) -> String:
	var hl: Array = (P.get("night", {}) as Dictionary).get("hour_labels", [])
	return String(hl[0]) if not hl.is_empty() else "12 AM"


static func _night1(P: Dictionary) -> String:
	return S(P, "night") % 1


# ---------------------------------------------------------------- 画字还是画图
## 用户令 2026-09-12。**跟 engine.js 的 hudSt / stPic / stIcon / withFont 逐句对应** ——
## 那边怎么画这边就怎么画，不然摆放台上看到的和做出来的游戏里不是一回事。
static func _hs(P: Dictionary, k: String) -> Dictionary:
	var hs: Variant = P.get("hud_style", {})
	if hs is Dictionary and (hs as Dictionary).get(k) is Dictionary:
		return (hs as Dictionary)[k]
	return {}


static func _st_pic(P: Dictionary, st: Dictionary, i: int) -> Texture2D:
	if String(st.get("mode", "text")) != "image":
		return null
	var pics: Array = st.get("pics", [])
	if i < 0 or i >= pics.size():
		return null
	var e: Variant = pics[i]
	var id: Variant = (e as Dictionary).get("icon") if e is Dictionary else e
	return STORE.texture(P, String(id)) if id is String and not String(id).is_empty() else null


static func _st_icon(P: Dictionary, st: Dictionary) -> Texture2D:
	if String(st.get("mode", "text")) != "image":
		return null
	var id: Variant = st.get("icon")
	return STORE.texture(P, String(id)) if id is String and not String(id).is_empty() else null


static func _st_font(P: Dictionary, st: Dictionary) -> Font:
	var id: Variant = st.get("font")
	return STORE.font(P, String(id)) if id is String and not String(id).is_empty() else null


## 高度钉死、按原比例的一张图（engine.js 的 imgH）。返回画出来有多宽。
static func _img_h(st: Stage, tex: Texture2D, x: float, y: float, h: float, align: String) -> float:
	if tex == null or tex.get_height() <= 0:
		return 0.0
	var w := tex.get_width() * (h / float(tex.get_height()))
	st.image(tex, Rect2(x - (w if align == "right" else 0.0), y - h * 0.5, w, h))
	return w


## 高度钉死时这张图有多宽（量框用，不画）
static func _img_w(tex: Texture2D, h: float) -> float:
	if tex == null or tex.get_height() <= 0:
		return 0.0
	return tex.get_width() * (h / float(tex.get_height()))


static func _power_pct(P: Dictionary) -> int:
	return int(clampf(float(P["power"].get("start", 100.0)), 1.0, 100.0))


static func _clock_rect(st: Stage, P: Dictionary, d: Dictionary) -> Rect2:
	var sc := _s(d)
	var style := _hs(P, "clock")
	var pic := _st_pic(P, style, 0)
	var hw := _img_w(pic, 44.0 * sc) if pic != null else st.text_w(_hour0(P), 44.0 * sc)
	var w := maxf(hw, st.text_w(_night1(P), 22.0 * sc, false))
	var top := float(d["y"]) - 44.0 * sc * 0.625
	var bot := float(d["y"]) + 46.0 * sc + 22.0 * sc * 0.625
	return Rect2(float(d["x"]) - w, top, w, bot - top)


static func _power_text(P: Dictionary) -> String:
	return "%s: %d%%" % [S(P, "power"), int(clampf(float(P["power"].get("start", 100.0)), 1.0, 100.0))]


static func _power_rect(st: Stage, P: Dictionary, d: Dictionary) -> Rect2:
	var sc := _s(d)
	var w := maxf(st.text_w(_power_text(P), 22.0 * sc, false), (80.0 + 4 * 22.0 + 16.0) * sc)
	var top := float(d["y"]) - 22.0 * sc * 0.625
	var bot := float(d["y"]) + 42.0 * sc
	return Rect2(float(d["x"]), top, w, bot - top)


static func _mon_rect(d: Dictionary) -> Rect2:
	var sc := _s(d)
	return Rect2(float(d["x"]) - 260.0 * sc, float(d["y"]) - 15.0 * sc, 520.0 * sc, 30.0 * sc)


static func _phone_rect(d: Dictionary) -> Rect2:
	var sc := _s(d)
	return Rect2(float(d["x"]) - 440.0 * sc, float(d["y"]) - 59.0 * sc, 880.0 * sc, 118.0 * sc)


static func _map_rect(d: Dictionary) -> Rect2:
	var sc := _s(d)
	return Rect2(float(d["x"]) - 188.0 * sc, float(d["y"]) - 135.0 * sc, 376.0 * sc, 270.0 * sc)


static func _phone_sample(P: Dictionary) -> String:
	var nights: Array = P["phone"]["nights"]
	if not nights.is_empty():
		for l in (nights[0] as Dictionary).get("lines", []):
			if not String(l).strip_edges().is_empty():
				return String(l)
	return TranslationServer.translate("FE_HUD_PHONE_SAMPLE")


## 监控画面上显示的是第一个有摄像头的房间（engine.js 的 firstCam）
static func first_cam(P: Dictionary) -> String:
	for rid in P["room_order"]:
		if bool(P["rooms"][rid].get("camera", true)):
			return String(rid)
	var order: Array = P["room_order"]
	return String(order[0]) if not order.is_empty() else ""


static func _cam_label(P: Dictionary) -> String:
	var rid := first_cam(P)
	if rid.is_empty():
		return ""
	var room: Dictionary = P["rooms"][rid]
	return ("%s %s" % [S(P, "cam"), String(room.get("code", ""))]).strip_edges() + "  " + String(room.get("name", ""))


## 摆放台上画的是**0 点**那一格（`_hour0`）—— 图片模式就画 0 点那张
static func _paint_clock(st: Stage, P: Dictionary, d: Dictionary) -> void:
	var sc := _s(d)
	var style := _hs(P, "clock")
	st.font_over = _st_font(P, style)
	var pic := _st_pic(P, style, 0)
	if pic != null:
		_img_h(st, pic, float(d["x"]), float(d["y"]), 44.0 * sc, "right")
	else:
		st.text(_hour0(P), _pt(d), 44.0 * sc, ink(P), "right")
	st.text(_night1(P), _pt(d) + Vector2(0.0, 46.0 * sc), 22.0 * sc, C_DIM, "right", false)
	st.font_over = null


static func _paint_power(st: Stage, P: Dictionary, d: Dictionary) -> void:
	var sc := _s(d)
	var x := float(d["x"])
	var y := float(d["y"])
	var pw := _hs(P, "power")
	st.font_over = _st_font(P, pw)
	var pi := _st_icon(P, pw)
	if pi != null:
		# 百分数照样画字：图换掉的只是它前面那几个字（同 engine.js）
		var w := _img_h(st, pi, x, y, 22.0 * sc, "left")
		st.text(" %d%%" % _power_pct(P), Vector2(x + w, y), 22.0 * sc, ink(P), "left", false)
	else:
		st.text(_power_text(P), _pt(d), 22.0 * sc, ink(P), "left", false)
	var ug := _hs(P, "usage")
	st.font_over = _st_font(P, ug)
	var gi := _st_icon(P, ug)
	if gi != null:
		_img_h(st, gi, x, y + 32.0 * sc, 18.0 * sc, "left")
	else:
		st.text(S(P, "usage") + ":", Vector2(x, y + 32.0 * sc), 18.0 * sc, C_DIM, "left", false)
	st.font_over = null
	# 摆放台上电量是满的 = 只耗 1 格，所以画的是**耗 1 格**那张
	var bar := _st_pic(P, _hs(P, "usage_icon"), 0)
	if bar != null:
		_img_h(st, bar, x + 80.0 * sc, y + 32.0 * sc, 20.0 * sc, "left")
	else:
		for i in 5:
			var col := C_GOOD if i < 1 else Color(1, 1, 1, 0.12)
			st.box(Rect2(x + (80.0 + i * 22.0) * sc, y + 22.0 * sc, 16.0 * sc, 20.0 * sc), col)


static func _paint_mon(st: Stage, P: Dictionary, d: Dictionary) -> void:
	var r := _mon_rect(d)
	st.rbox(r, 4.0 * _s(d), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.35), 1.0)
	st.text(S(P, "monitor"), r.get_center(), 18.0 * _s(d), ink(P), "center", false)


static func _paint_phone(st: Stage, P: Dictionary, d: Dictionary) -> void:
	var sc := _s(d)
	var b := _phone_rect(d)
	st.rbox(b, 6.0 * sc, Color(0, 0, 0, 0.62), Color(1, 1, 1, 0.18), 1.0)
	var lines := st.wrap(_phone_sample(P), 22.0 * sc, b.size.x - 60.0 * sc, false)
	for i in mini(3, lines.size()):
		st.text(lines[i], b.position + Vector2(30.0 * sc, 36.0 * sc + i * 30.0 * sc), 22.0 * sc, ink(P), "left", false)
	st.text("× " + S(P, "skip"), Vector2(b.end.x - 20.0 * sc, b.position.y + 16.0 * sc), 15.0 * sc, C_DIM, "right", false)


## 地图框：底 + 边 + 真的那张平面图（eng_map.layout，跟右上角那张同一份布局）
static func _paint_map(st: Stage, P: Dictionary, d: Dictionary) -> void:
	var box := _map_rect(d)
	st.box(box, M_BG)
	st.box(box, M_HAIR, false, 1.0)
	if (P["room_order"] as Array).is_empty():
		return
	var inner := st.r_ctl(box.grow(-6.0))
	if inner.size.x < 20.0 or inner.size.y < 20.0:
		return
	var lay := MAP.layout(P, inner)
	var style := {MAP.K_CORR: [M_INK, 1.0], MAP.K_DOOR: [M_KEY, 1.5], MAP.K_ROOM: [M_WALL, 1.5],
		MAP.K_OFFICE: [M_RED, 2.0]}
	for sg: Array in lay["segs"]:
		var stl: Array = style[int(sg[2])]
		st.draw_line(sg[0], sg[1], stl[0], float(stl[1]))
	var N: Dictionary = lay["nodes"]
	var f: Font = st.font_n
	for rid in P["room_order"]:
		if not N.has(rid):
			continue
		var room: Dictionary = P["rooms"][rid]
		var r: Rect2 = N[rid]
		var fs := maxi(6, roundi(clampf(r.size.y * 0.4, 9.0 * st.k(), 14.0 * st.k())))
		var code := String(room.get("code", ""))
		var w := f.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		st.draw_string(f, Vector2(r.get_center().x - w * 0.5, r.get_center().y + fs * 0.35), code,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, M_INK if bool(room.get("camera", true)) else M_DIM)


static func _paint_cam(st: Stage, P: Dictionary, d: Dictionary) -> void:
	st.text(_cam_label(P), _pt(d), 26.0 * _s(d), ink(P), "left")


static func _rec_rect(st: Stage, d: Dictionary) -> Rect2:
	var sc := _s(d)
	var tw := st.text_w("REC", 18.0 * sc)
	return Rect2(float(d["x"]) - 18.0 * sc - tw, float(d["y"]) - 12.0 * sc, tw + 26.0 * sc, 24.0 * sc)


static func _paint_rec(st: Stage, P: Dictionary, d: Dictionary) -> void:
	var sc := _s(d)
	st.circle(_pt(d), 8.0 * sc, Color("#ee3333"))
	st.text("REC", _pt(d) - Vector2(18.0 * sc, 0.0), 18.0 * sc, ink(P), "right")


## `cam_view` = 看监控时（多了地图 / 机位名 / REC 三样）。时间、电量、监控条、电话字幕
## 两种画面都有（engine.js 的 drawHUD 不管在看什么都画），**两边挪的是同一份数据**。
static func hud_items(P: Dictionary, cam_view: bool) -> Array:
	var HL: Dictionary = P["hud"]
	var D := MODEL.hud_layout()
	var out: Array = []
	if cam_view:
		out.append(item("map", "FE_HUD_MAP", HL["map"], D["map"],
			func(_st, d): return _map_rect(d),
			func(st, d): _paint_map(st, P, d)))
		out.append(item("cam_label", "FE_HUD_CAM", HL["cam_label"], D["cam_label"],
			func(st, d): return text_rect(st, _cam_label(P), d, 26.0, "left"),
			func(st, d): _paint_cam(st, P, d)))
		out.append(item("rec", "FE_HUD_REC", HL["rec"], D["rec"],
			func(st, d): return _rec_rect(st, d),
			func(st, d): _paint_rec(st, P, d)))
	out.append(item("clock", "FE_HUD_CLOCK", HL["clock"], D["clock"],
		func(st, d): return _clock_rect(st, P, d),
		func(st, d): _paint_clock(st, P, d)))
	out.append(item("power", "FE_HUD_POWER", HL["power"], D["power"],
		func(st, d): return _power_rect(st, P, d),
		func(st, d): _paint_power(st, P, d)))
	out.append(item("phone", "FE_HUD_PHONE", HL["phone"], D["phone"],
		func(_st, d): return _phone_rect(d),
		func(st, d): _paint_phone(st, P, d)))
	out.append(item("monitor", "FE_HUD_MONITOR", HL["monitor"], D["monitor"],
		func(_st, d): return _mon_rect(d),
		func(st, d): _paint_mon(st, P, d)))
	for it: Dictionary in out:
		it["kind"] = "FE_KIND_HUD"
	# 看办公室时，门按钮也是能选的（用户令 2026-09-10「灯和门也是可选中的元素」；
	# 2026-09-11 用户令「删除灯按钮 不需要灯」之后只剩门按钮）。
	# **放在最前面**：先画、压在时间电量那几块底下，点重叠处时后者先被点中 ——
	# 跟游戏里一样（按钮在办公室图上，HUD 浮在最上面）。
	if not cam_view:
		out = button_items(P) + out
	return out


## 办公室图片像素 -> 画布（跟 engine.js 的 officeGeom 一样：按高铺满，宽出来的居中）。
## 游戏里办公室宽过屏幕时会跟着鼠标左右转，这里固定看正中间那一截。
static func office_xf(P: Dictionary) -> Dictionary:
	var O: Dictionary = P["office"]
	var tex := first_tex(P, O)
	var iw := float(O.get("w", 1280))
	var ih := float(O.get("h", 720))
	if tex != null:
		iw = tex.get_width()
		ih = tex.get_height()
	var sc := SH / maxf(1.0, ih)
	var dw := iw * sc
	var ox := (SW - dw) * 0.5 if dw <= SW else -(dw - SW) * 0.5
	return {"k": sc, "ox": ox, "oy": 0.0}


## 一颗按钮在画布上：中心 / 宽高 / 转角（engine.js 的 btnRect）
static func _btn_shape(xf: Dictionary, B: Dictionary) -> Dictionary:
	var kk := float(xf["k"])
	return {"c": Vector2(float(xf["ox"]) + float(B.get("x", 0.0)) * kk, float(B.get("y", 0.0)) * kk),
		"size": Vector2(float(B.get("w", 110.0)) * kk, float(B.get("h", 90.0)) * kk),
		"rot": float(B.get("rot", 0.0))}


## 转过的框的外接框（吸附、名字标签用它）
static func _shape_aabb(sh: Dictionary) -> Rect2:
	var half: Vector2 = (sh["size"] as Vector2) * 0.5
	var r := deg_to_rad(float(sh["rot"]))
	var ex := absf(half.x * cos(r)) + absf(half.y * sin(r))
	var ey := absf(half.x * sin(r)) + absf(half.y * cos(r))
	var c: Vector2 = sh["c"]
	return Rect2(c - Vector2(ex, ey), Vector2(ex, ey) * 2.0)


## 画一颗按钮：有图标画图标，没有就是红底写字的那块（跟游戏里没按下时一样）
static func _paint_btn(st: Stage, P: Dictionary, B: Dictionary, xf: Dictionary, word: String) -> void:
	var sh := _btn_shape(xf, B)
	var sz: Vector2 = sh["size"]
	var r := Rect2((sh["c"] as Vector2) - sz * 0.5, sz)
	var rot := float(sh["rot"])
	var icon: Variant = B.get("icon")
	var itex: Texture2D = STORE.texture(P, String(icon)) if icon is String and not String(icon).is_empty() else null
	if itex != null:
		st.image(itex, r, rot)
	else:
		st.rbox(r, 8.0, Color("#a83232"), Color(0, 0, 0, 0.6), 3.0, rot)
		st.label_in(S(P, word), r, maxf(14.0, sz.y * 0.3), Color("#111111"), rot)


## 两扇门各一颗门按钮。数据就是 office.doors.L/R.button，跟第 4 步保安室里那个摆位器
## 改的是**同一份**。（原来每扇门还有一颗灯按钮，2026-09-11 用户令「删除灯按钮 不需要灯」删了。）
static func button_items(P: Dictionary) -> Array:
	var xf := office_xf(P)
	var DEF: Dictionary = MODEL.defaults()["office"]["doors"]
	var out: Array = []
	for side: String in MODEL.SIDES:
		var Dd: Dictionary = P["office"]["doors"][side]
		if not Dd.has("button"):
			continue
		var B: Dictionary = Dd["button"]
		var dB: Dictionary = DEF[side]["button"]
		var def := {"x": dB["x"], "y": dB["y"], "w": dB["w"], "h": dB["h"], "rot": 0.0}
		var it := item("door_%s" % side, "FE_LAY_DOOR_%s" % side, B, def,
			func(_st, d): return _shape_aabb(_btn_shape(xf, d)),
			func(st, d): _paint_btn(st, P, d, xf, "door"))
		it["xf"] = xf
		it["shape"] = func(_st, d): return _btn_shape(xf, d)
		it["props"] = "button"
		it["kind"] = "FE_KIND_DOOR_BTN"
		it["snd"] = {"holder": B, "slots": [["sound", "FE_P_SND_SHUT"], ["sound_open", "FE_P_SND_OPEN"]]}
		out.append(it)
	return out


# ============================================================================
#  第 5 步：跳杀图（engine.js 的 Jumpscare）
# ============================================================================
## custom：图的中心在 (x, y)，大小 = 原尺寸 x s
static func _js_rect(tex: Texture2D, d: Dictionary) -> Rect2:
	var ts := Vector2(tex.get_size()) if tex != null else Vector2(400, 400)
	var sz := ts * _s(d)
	return Rect2(_pt(d) - sz * 0.5, sz)


## 能拖的只有「自己摆」那一种；铺满 / 原大居中是画在参考层里给人看的
static func js_items(P: Dictionary, JS: Dictionary) -> Array:
	if String(JS.get("fit", "cover")) != "custom":
		return []
	var frames := textures(P, JS.get("images", []))
	if frames.is_empty():
		return []
	var def := {"x": SW * 0.5, "y": SH * 0.5, "s": 1.0}
	return [item("js", "FE_LAY_JS", JS, def,
		func(_st, d): return _js_rect(frames[0], d),
		func(st, d): _paint_js(st, frames, JS, d), 10.0, 500.0, "FE_KIND_JS")]


static func _paint_js(st: Stage, frames: Array, JS: Dictionary, d: Dictionary) -> void:
	var tex := frame(frames, float(JS.get("interval", 0.1)), st.t)
	st.image(tex, _js_rect(tex, d))


static func js_decor(st: Stage, P: Dictionary, JS: Dictionary) -> void:
	var fit := String(JS.get("fit", "cover"))
	if fit == "custom":
		return
	var frames := textures(P, JS.get("images", []))
	var tex := frame(frames, float(JS.get("interval", 0.1)), st.t)
	if tex == null:
		return
	var ts := Vector2(tex.get_size())
	if fit == "center":
		st.image(tex, Rect2(Vector2(SW, SH) * 0.5 - ts * 0.5, ts))
	else:
		# 铺满：跟 engine.js 的 drawCover 一样，多出来的边裁掉（画布外那层纱会盖住）
		var s := maxf(SW / ts.x, SH / ts.y)
		st.image(tex, Rect2((Vector2(SW, SH) - ts * s) * 0.5, ts * s))
