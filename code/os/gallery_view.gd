extends "res://code/os/os_app.gd"

## 图集看图器 —— **住在浏览器里**（用户令 2026-09-07：「图集放浏览器」）
##
## 三本册子：地图集 / 房间集 / 幕后集。它**不是一个 app** ——
## 没有自己的桌面图标，是 `app_browser.gd` 右半边的一块内容，
## 跟那五页文字轮流出现。
##
## 继承 `os_app.gd` 只是为了白拿 `page()` / `text()` / `say()` 那几件小零件；
## 宿主（浏览器）把自己的 `bus` 递进来、手动调 `build()`，
## 不走 `boot()`（那是给真正的 app 用的）。
##
## ## 图从哪来
##
## 清单 `2d/ui/os/gallery.json`，`art/script/make_os_gallery.py` 生成。
## **幕后集额外在运行时扫一遍 `2d/ui/os/back_stage_img/`** ——
## 那个目录归用户（用户令：「back_stage_img 就是全部幕后集」），
## 丢几张图进去就该能看见，不该还得记得去跑一趟脚本。
## 扫不到（导出成 pck 之后 res:// 只剩 .ctex）才退回清单里那份。
##
## ## 翻页动画（用户明确指定）
##
## 往下一张：**旧的一边淡出一边往左滑走，新的从右边滑进来同时淡入**；
## 往上一张方向反过来。`dir` 就是这个方向：`+1` = 新的从右边来。
## 箭头、滚轮、拖动三种翻法都带方向；拖的时候当前这张实时跟着手走，
## 松手不够远就弹回去。
##
## ## 地图上那些格子（用户令：「地图集需要房间说明并且点击可以直接定位到对应房间集」）
##
## 每张地图带一份 `spots`：这一层每间屋在**图上的像素矩形** + 名字 +
## 对应的房间图。画的时候要把图上像素换算成屏幕像素 —— 图是
## `KEEP_ASPECT_CENTERED` 摆的，所以中间隔着一个"缩放 + 居中偏移"
## （`_fit()`）。**画格子和点格子必须用同一个 `_fit()`**，
## 两边各算一遍迟早会出现"看到的和点到的不是同一块"
## （memory/perspective-pan-hotspots-flat 是同一类教训）。
##
## 3F 那层**只有名字没有跳转**：它是俯视摸黑的平面图，没有一间一张的房间图，
## 所以格子上的 `r` 是空的，点了不动。

## 转场时长。0.26 秒：再快看不出方向，再慢翻一百张会烦。
const T := 0.26
## 拖多远才算翻页（像素）。比这短就当手抖，弹回原位。
const SWIPE := 90.0
## 拖动时当前这张最多淡到多透。**不淡到 0** —— 拖到一半松手要弹回来。
const DRAG_MIN_A := 0.35

const JSON_PATH := "res://2d/ui/os/gallery.json"
## 幕后集的图放在**用户自己建的这个目录**里（用户令 2026-09-07 指名了路径）。
##
## **不在 `2d/` 底下**：`2d/` 是渲染管线的产物（脚本生成、随时会被重跑覆盖），
## 这个目录是用户手放的素材，分开放才不会哪天被某个 `make_*.py` 冲掉。
const BACK_DIR := "res://back_stage_about/back_stage_img"

## 三本册子：`[json 里的键, 名字的翻译 key]`。
const BOOKS := [
	["maps", "OS_G_MAP"],
	["rooms", "OS_G_ROOM"],
	["back", "OS_G_BACK"],
]

## 格子上房名的字号梯子（英文档；中文档由 I18n 换算）。
## **必须都是 7 的倍数**，不然换到中文落不到 12 的倍数上、点阵字会糊。
## 从大往小试，挑第一个塞得进这间屋的 —— 3F 那张图上最窄的屋只有 60 px。
const NAME_SIZES := [28, 21, 14]
## 房名最多折几行。**2 行**：3 行的话 3F 那张图上一堆屋会挤成一坨字。
const NAME_LINES := 2

## 格子的描边 / 底色 / 悬停色。
const C_SPOT := Color(0.588, 0.804, 0.824, 0.55)
const C_SPOT_FILL := Color(0.588, 0.804, 0.824, 0.06)
const C_SPOT_HOT := Color(0.910, 0.659, 0.361, 1.0)
const C_SPOT_HOT_FILL := Color(0.910, 0.659, 0.361, 0.22)
## 点不动的格子（3F 那层）用暗一档，一眼看得出"这个没得点"。
const C_SPOT_DEAD := Color(0.290, 0.408, 0.431, 0.55)

## 换了册子。浏览器接着它去同步左边那一列的高亮和地址栏。
signal book_changed(key: String)

var _data: Dictionary = {}
var _book := 0
var _idx := 0

var _stage: Control
var _a: TextureRect
var _b: TextureRect
var _count: Label
var _cap: Label
var _empty: Label
var _prev: Button
var _next: Button
var _tw: Tween
var _drag := false
var _moved := false
var _grab := 0.0
## 鼠标现在压在第几个格子上（-1 = 没有）。只在地图集里有意义。
var _hot := -1


func build() -> void:
	_data = _read()
	var v := page()

	# ---- 顶上一行：那个数字（用户令：「上面有一个数字」）
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	_cap = text(top, "", UI.S_TINY, true)
	_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# 印的是 `当前 / 一共` —— 3 / 17 是所有相册的读法，
	# 反过来印成 17 / 3 会被当成显示错了。
	_count = text(top, "", UI.S_HEAD)
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.tint(_count, UI.C_KEY)

	# ---- 中间那块画面
	var box := PanelContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(box, 8)
	v.add_child(box)
	_stage = Control.new()
	_stage.name = "stage"
	# **必须夹**：两张图在里面左右滑，不夹的话滑出去的那张会盖到窗框外面。
	_stage.clip_contents = true
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_stage.gui_input.connect(_stage_input)
	_stage.mouse_exited.connect(func() -> void: _set_hot(-1))
	box.add_child(_stage)
	_a = _canvas()
	_b = _canvas()
	_empty = Label.new()
	_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_empty)

	# ---- 底下：左右两颗箭头
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 20)
	v.add_child(bot)
	_prev = _arrow(bot, -1)
	spacer(bot)
	_next = _arrow(bot, 1)

	open_book("maps")


## 一层画布：图 + 一层画格子的透明覆盖。
##
## **覆盖层挂在图身上**，所以翻页时它跟着图一起滑走 ——
## 挂在 `_stage` 上的话格子会钉在原地、跟正在滑动的图错开。
func _canvas() -> TextureRect:
	var t := TextureRect.new()
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# **KEEP_ASPECT_CENTERED**：册子里有 2880x960 的全景、1910x1200 的平面图、
	# 1280x800 的截图，比例差得远。拉满会把全景压扁。
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(t)
	var ov := Control.new()
	ov.name = "spots"
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.draw.connect(_draw_spots.bind(ov, t))
	t.add_child(ov)
	return t


func _arrow(parent: Control, dir: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 84)
	UI.button(b, false, 0)
	# **符号是画的不是写的** —— term5x7 那 69 个字形里没有 `<` `>`。
	b.draw.connect(func() -> void:
		var c: Color = UI.C_DIM if b.disabled else (
				UI.C_KEY if b.is_hovered() else UI.C_INK)
		var m := b.size * 0.5
		var w := 17.0
		b.draw_colored_polygon(PackedVector2Array([
				m + Vector2(-w * dir, -w), m + Vector2(-w * dir, w),
				m + Vector2(w * dir, 0.0)]), c))
	b.pressed.connect(_flip.bind(dir))
	parent.add_child(b)
	return b


# ============================================================================
#  数据
# ============================================================================
func _read() -> Dictionary:
	var d: Dictionary = {}
	if ResourceLoader.exists(JSON_PATH) or FileAccess.file_exists(JSON_PATH):
		var f := FileAccess.open(JSON_PATH, FileAccess.READ)
		if f != null:
			var v: Variant = JSON.parse_string(f.get_as_text())
			if v is Dictionary:
				d = v
	else:
		push_warning("gallery: 没有 %s，跑一趟 art/script/make_os_gallery.py"
				% JSON_PATH)
	var scan := _scan_back()
	if not scan.is_empty():
		d["back"] = scan
	return d


## 直接扫 `back_stage_img/`。
##
## 用户往那个目录里丢完图**不该还得记得去跑生成脚本**（用户令：
## 「back_stage_img 就是全部幕后集」）。从源码跑的时候这一趟就够了；
## 导出成 pck 之后 `res://` 下只剩 `.ctex`、名字对不上，这时候返回空，
## 让 `_read()` 退回清单里那份。
##
## `.import` 后缀要剥掉：编辑器里那个目录下是 `a.png` + `a.png.import` 两个文件。
func _scan_back() -> Array:
	var d := DirAccess.open(BACK_DIR)
	if d == null:
		return []
	var seen: Dictionary = {}
	var out: Array = []
	for f in d.get_files():
		var name := f
		if name.ends_with(".import"):
			name = name.substr(0, name.length() - 7)
		if name.get_extension().to_lower() not in ["png", "jpg", "jpeg", "webp"]:
			continue
		if seen.has(name):
			continue
		seen[name] = true
		var p := BACK_DIR + "/" + name
		if not ResourceLoader.exists(p):
			continue
		out.append({"f": p, "n": name.get_basename().replace("_", " ").to_upper()})
	# **自然排序，不是字符串排序**（2026-09-12）：文件名是 1、2 … 这种编号，
	# 按字符串比的话 "10" < "2"，第 10 张会插到第 1 和第 2 张中间。
	# 原来只有 5 张没暴露；加到两位数当场就乱。make_os_gallery.py 的 back() 同一处也改了。
	out.sort_custom(func(x, y): return String(x["n"]).naturalnocasecmp_to(String(y["n"])) < 0)
	return out


func _list() -> Array:
	var v: Variant = _data.get(String(BOOKS[_book][0]), [])
	return v if v is Array else []


func _cur() -> Dictionary:
	var l := _list()
	return l[_idx] if _idx >= 0 and _idx < l.size() else {}


func _tex(i: int) -> Texture2D:
	var l := _list()
	if i < 0 or i >= l.size():
		return null
	var p := String((l[i] as Dictionary).get("f", ""))
	if p == "" or not ResourceLoader.exists(p):
		return null
	return load(p) as Texture2D


func book_key() -> String:
	return String(BOOKS[_book][0])


# ============================================================================
#  翻页
# ============================================================================
## 打开某一本。`key` 是 `maps` / `rooms` / `back`。
func open_book(key: String) -> void:
	var want := _book
	for i in BOOKS.size():
		if String(BOOKS[i][0]) == key:
			want = i
			break
	# **已经在这一本里就什么都不做**（除了再喊一声）。
	# 不早退的话会把 `_idx` 打回 0 —— 而地图上点一间屋跳过来的那一路
	# 正是"先 open_book(rooms) 再 _show(第 n 张)"，宿主收到信号又调一次
	# open_book，那一下就把刚跳到的位置抹掉了。
	if want == _book and _a != null and _a.texture != null:
		book_changed.emit(book_key())
		return
	_book = want
	_idx = 0
	_set_hot(-1)
	# 换册子**不做左右滑** —— 那个动画表达的是"同一本里翻了一页"。
	_show(0, 0)
	book_changed.emit(book_key())


## 跳到房间集里的某一张（地图上点了一间屋）。找不到就不动。
func jump_to(path: String) -> void:
	open_book("rooms")
	var l := _list()
	for i in l.size():
		if String((l[i] as Dictionary).get("f", "")) == path:
			_show(i, 0)
			return


func _flip(step: int) -> void:
	var l := _list()
	if l.size() < 2:
		_settle()
		return
	_show(wrapi(_idx + step, 0, l.size()), signi(step))


## 换到第 i 张。`dir` 0 = 不做动画，+1 = 新的从右边来，-1 = 从左边来。
func _show(i: int, dir: int) -> void:
	var l := _list()
	if l.is_empty():
		_a.texture = null
		_b.texture = null
		_idx = 0
		_paint()
		return
	i = wrapi(i, 0, l.size())

	if _tw != null and _tw.is_valid():
		_tw.kill()
	# **上一次的动画要收干净再开下一次。** 连点两下时 `_a` 可能停在半路、
	# 半透明；不归位的话新动画会从那个奇怪的位置起步。
	_a.position = Vector2.ZERO
	_a.modulate.a = 1.0

	var tex := _tex(i)
	if dir == 0 or _a.texture == null:
		_a.texture = tex
		_set_spots(_a, i)
		_b.texture = null
		_b.modulate.a = 0.0
	else:
		var w := maxf(_stage.size.x, 1.0)
		_b.texture = tex
		_set_spots(_b, i)
		_b.position = Vector2(dir * w, 0.0)
		_b.modulate.a = 0.0
		_tw = create_tween().set_parallel(true)
		_tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		# 旧的：淡出 + 往反方向滑走
		_tw.tween_property(_a, "position:x", -dir * w, T)
		_tw.tween_property(_a, "modulate:a", 0.0, T)
		# 新的：滑到正中 + 淡入
		_tw.tween_property(_b, "position:x", 0.0, T)
		_tw.tween_property(_b, "modulate:a", 1.0, T)
		# **当场对调**：从这一刻起 `_a` 就是新的那张。
		var t := _a
		_a = _b
		_b = t
	_idx = i
	_set_hot(-1)
	_paint()


func _settle() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_a, "position:x", 0.0, T * 0.7)
	_tw.tween_property(_a, "modulate:a", 1.0, T * 0.7)


# ============================================================================
#  地图上的格子
# ============================================================================
## 这张图**画在屏幕上的那一块**：`KEEP_ASPECT_CENTERED` 之后的缩放和偏移。
## 返回 `[缩放, 偏移]`。**画格子和点格子共用它**，见文件头。
func _fit(t: TextureRect) -> Array:
	if t.texture == null:
		return [1.0, Vector2.ZERO]
	var iw := float(t.texture.get_width())
	var ih := float(t.texture.get_height())
	if iw <= 0.0 or ih <= 0.0:
		return [1.0, Vector2.ZERO]
	var s := minf(t.size.x / iw, t.size.y / ih)
	return [s, (t.size - Vector2(iw, ih) * s) * 0.5]


## 把这一张的格子挂到那层画布上（只有地图集有）。
func _set_spots(t: TextureRect, i: int) -> void:
	var l := _list()
	var sp: Array = []
	if book_key() == "maps" and i >= 0 and i < l.size():
		var v: Variant = (l[i] as Dictionary).get("spots", [])
		if v is Array:
			sp = v
	var ov := t.get_node_or_null(^"spots") as Control
	if ov != null:
		ov.set_meta("spots", sp)
		ov.queue_redraw()


func _spots() -> Array:
	var ov := _a.get_node_or_null(^"spots") as Control
	if ov == null:
		return []
	var v: Variant = ov.get_meta("spots", [])
	return v if v is Array else []


## 这个格子叫什么。有翻译 key 就现 `tr()`，没有的用清单里那个推出来的大写名。
func _spot_name(s: Dictionary) -> String:
	var k := String(s.get("k", ""))
	if k != "":
		var txt := tr(k)
		if txt != k:
			return txt
	return String(s.get("n", ""))


func _draw_spots(ov: Control, t: TextureRect) -> void:
	var sp: Array = ov.get_meta("spots", [])
	if sp.is_empty():
		return
	var fit := _fit(t)
	var s: float = fit[0]
	var off: Vector2 = fit[1]
	var f := UI.font()
	for i in sp.size():
		var d: Dictionary = sp[i]
		var r := Rect2(off + Vector2(float(d["x"]), float(d["y"])) * s,
				Vector2(float(d["w"]), float(d["h"])) * s)
		var live: bool = String(d.get("r", "")) != ""
		var on: bool = i == _hot and live
		ov.draw_rect(r, C_SPOT_HOT_FILL if on else C_SPOT_FILL)
		ov.draw_rect(r, (C_SPOT_HOT if on else
				(C_SPOT if live else C_SPOT_DEAD)), false, 3.0 if on else 2.0)
		if f == null:
			continue
		# 字号梯子：从大往小试，挑第一个塞得进这间屋的（同 f6_map.gd 的做法）。
		var txt := _spot_name(d)
		if txt == "":
			continue
		# ## 房名怎么排：**先试单行，实在放不下再考虑折行**
		#
		# 字号梯子从大往小试，挑第一个一整行塞得进这间屋的。
		# 都塞不进的时候才看要不要折 —— 而且**只在这间屋够高的时候折**：
		# 梦境那张图上的格子又小又矮，硬折会把「报告厅」排成竖着的
		# 一列单字，比截断还难看（试过一版就是这样）。
		var col: Color = C_SPOT_HOT if on else (UI.C_INK if live else UI.C_DIM)
		var w := maxf(r.size.x - 8.0, 8.0)
		var last: int = NAME_SIZES[NAME_SIZES.size() - 1]
		var done := false
		for base: int in NAME_SIZES:
			var fs := UI.fsize(base)
			var one := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER,
					-1.0, fs)
			if one.x <= w and one.y <= r.size.y - 2.0:
				ov.draw_string(f, r.position + Vector2(4.0,
						r.size.y * 0.5 + one.y * 0.32), txt,
						HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)
				done = true
				break
		if done:
			continue
		var fs2 := UI.fsize(last)
		var two := f.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER,
				w, fs2, NAME_LINES)
		if two.y <= r.size.y - 4.0:
			ov.draw_multiline_string(f, r.position + Vector2(4.0,
					(r.size.y - two.y) * 0.5 + fs2 * 0.86), txt,
					HORIZONTAL_ALIGNMENT_CENTER, w, fs2, NAME_LINES, col)
		else:
			# 折也放不下：最小号单行，多出来的由 `draw_string` 的宽度限制切掉。
			# 全名点开就在下面那行标题里。
			ov.draw_string(f, r.position + Vector2(4.0,
					r.size.y * 0.5 + fs2 * 0.32), txt,
					HORIZONTAL_ALIGNMENT_CENTER, w, fs2, col)


## 鼠标在图上这一点，压中第几个格子。没有就 -1。
func _spot_at(p: Vector2) -> int:
	if book_key() != "maps":
		return -1
	var fit := _fit(_a)
	var s: float = fit[0]
	var off: Vector2 = fit[1]
	var sp := _spots()
	for i in sp.size():
		var d: Dictionary = sp[i]
		var r := Rect2(off + Vector2(float(d["x"]), float(d["y"])) * s,
				Vector2(float(d["w"]), float(d["h"])) * s)
		if r.has_point(p - _a.position):
			return i
	return -1


func _set_hot(i: int) -> void:
	if _hot == i:
		return
	_hot = i
	var ov := _a.get_node_or_null(^"spots") as Control
	if ov != null:
		ov.queue_redraw()


# ============================================================================
#  输入
# ============================================================================
func _stage_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null:
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_flip(1)
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_flip(-1)
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_drag = true
			_moved = false
			_grab = mb.position.x
			if _tw != null and _tw.is_valid():
				_tw.kill()
		elif _drag:
			_drag = false
			var dx := mb.position.x - _grab
			if absf(dx) >= SWIPE:
				_flip(1 if dx < 0 else -1)
				return
			_settle()
			# **没拖动就当成一次点击** —— 点在地图的某间屋上 = 跳到那间屋的照片。
			# 拖过一段再松手不算点击，不然每次滑动都会顺手跳走。
			if not _moved:
				var i := _spot_at(mb.position)
				if i >= 0:
					var d: Dictionary = _spots()[i]
					var path := String(d.get("r", ""))
					if path != "":
						jump_to(path)
						say(_spot_name(d))
		return
	var mm := e as InputEventMouseMotion
	if mm == null:
		return
	if _drag:
		var dx := mm.position.x - _grab
		if absf(dx) > 4.0:
			_moved = true
		# 拖的时候**当前这张实时跟着手走**，还按拖了多远淡一点。
		_a.position.x = dx
		_a.modulate.a = clampf(1.0 - absf(dx) / maxf(_stage.size.x, 1.0),
				DRAG_MIN_A, 1.0)
	else:
		_set_hot(_spot_at(mm.position))


# ============================================================================
#  刷新
# ============================================================================
## **切语言、翻页、换册子共用这一个出口** ——
## 分开写迟早有一条路忘了刷（页签高亮就这么漏过一次）。
func refresh_lang() -> void:
	_paint()
	# 换语言之后格子上的房名要重画
	for t: TextureRect in [_a, _b]:
		var ov := t.get_node_or_null(^"spots") as Control
		if ov != null:
			ov.queue_redraw()


func _paint() -> void:
	var l := _list()
	var n := l.size()
	_empty.visible = n == 0
	if n == 0:
		# 幕后集空着是**正常状态**（那个目录归用户）—— 说清楚往哪儿放图。
		UI.put(_empty, tr("OS_G_EMPTY_BACK" if book_key() == "back"
				else "OS_G_EMPTY"), UI.S_BODY)
		UI.tint(_empty, UI.C_DIM)
		UI.put(_count, "", UI.S_HEAD)
		UI.put(_cap, "", UI.S_TINY)
	else:
		UI.put(_count, "%d / %d" % [_idx + 1, n], UI.S_HEAD)
		UI.put(_cap, String(_cur().get("n", "")), UI.S_TINY)
	UI.tint(_count, UI.C_KEY)
	UI.tint(_cap, UI.C_DIM)
	_prev.disabled = n < 2
	_next.disabled = n < 2
	_prev.queue_redraw()
	_next.queue_redraw()
