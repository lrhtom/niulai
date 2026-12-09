extends Node
## # 梦里那本说明书（用户令 2026-09-06）
##
##     「添加一个可以移动放大缩小的帮助组件（并且说明玩法 机制 任务
##       如何获胜 失败因素」
##
## ## 为什么这一层非有不可
##
## 这一梦是**全作规则最多的一关**：保安一轮看 3–5 个监控、必查两扇门、
## 暴露值涨退两个速率、信号在管子里掉、保安室的电两种烧法、门站上去就关、
## 天亮判输 —— 七八条规则互相咬着。而且它**没有教学关**：`f5_floor` 那边
## 点一下「梦境测试」就直接躺下了。玩家第一次进来时手上一条规则都没有，
## 全靠自己撞出来 —— 撞明白之前那六分钟就是白给的。
##
## ## 五节，一节不多一节不少
##
## 节名是用户点的：**玩法 / 机制 / 任务 / 如何获胜 / 失败因素**。
## 排的顺序换成了「任务 -> 怎么走 -> 他在做什么 -> 怎么赢 -> 怎么输」——
## 先说要干嘛，再说手怎么动，再说对手，最后才是输赢。倒过来（先讲机制）
## 读起来是一堆数字，不知道拿来干什么。
##
## ## 能拖能缩，所以它是**工具**不是**弹窗**
##
## 用户特意点了"可以移动放大缩小"—— 那说明它不是看一眼就该消失的东西，
## 是**打着牌局翻的说明书**：一边玩一边缩到角上留着。所以：
##   · 左上角拖位置、右下角拖大小 —— 跟这一梦里的地图、跟右下角那条链表
##     同一个手势同一个符号（同一栋楼里"能拖的东西"该长一个样）。
##   · 三个角上的把手**不跟着缩放**（`_sync_grips` 里除以 k）：面板缩到三成
##     的时候把手也缩成三成，就再也抓不住了 —— 那等于缩一次就废了。
##
## ## 一进来不弹，**要按右上角那颗「?」才出来**（用户令 2026-09-06）
##
## 早先是"第一趟自动摊开"。用户改掉了 ——「帮助一开始不会再显示 需要玩家点击？按钮」。
##
## 为什么这样反而对：同一天用户还加了 `help_pre.tscn`（**进场前**那一页），
## 兼职场景一律先过那一页再进来。开场该讲的话已经在门口讲完了，
## 进来还糊一屏字，就成了同一件事说两遍。这一块从此是**手册**不是**开场白**：
## 玩到一半忘了某条规则，按一下调出来对一眼。
##
## ## 文案在 `i18n/ui.csv`（`DRM_HELP_*` / `DRM_H_*`）
##
## 一行一个 key，走 Label + `tr()`（`memory/ui-text-label-i18n`）——
## 这一屏字最多，最不能烤进贴图。
##
## ## 挂哪儿
##
## 场景 `floor_scene/f5/dream_you_are_niulai_ma.tscn` 底下一个 Node，
## 跟 `dream_guard` 平级。**不塞进 `dream_floor`** —— 那个文件已经管着
## 走路、过场、跳杀、结算和那口钟了；也**不塞进 `dream_guard`** ——
## 那份「保安操作只能在一个文件」的用户令说的是保安的行为，
## 一块讲字的面板挤进去只会把那份规则冲淡。

## 面板里印什么。`[节标题 key, [正文 key, ...]]`，顺序就是屏幕上的顺序。
const PAGE: Array = [
	["DRM_H_JOB", ["DRM_H_JOB1", "DRM_H_JOB2"]],
	["DRM_H_MOVE", ["DRM_H_MOVE1", "DRM_H_MOVE2", "DRM_H_MOVE3"]],
	["DRM_H_MECH", ["DRM_H_MECH1", "DRM_H_MECH2", "DRM_H_MECH3", "DRM_H_MECH4",
			"DRM_H_MECH5", "DRM_H_MECH6", "DRM_H_MECH7", "DRM_H_MECH8",
			"DRM_H_MECH9", "DRM_H_MECH11", "DRM_H_MECH10"]],
	["DRM_H_WIN", ["DRM_H_WIN1", "DRM_H_WIN2", "DRM_H_WIN3", "DRM_H_WIN4"]],
	["DRM_H_LOSE", ["DRM_H_LOSE1", "DRM_H_LOSE2", "DRM_H_LOSE3", "DRM_H_LOSE4"]],
]

## 节标题的颜色。**三档，不是五档**：琥珀 = 中性交代，青 = 你要的，锈红 = 要命的。
## 五节各给一个色的话就没有色阶了，只是五个不同的招牌。
const C_HEAD := Color(0.910, 0.659, 0.361, 1.0)          ## 交代事实：琥珀（同门牌）
const C_HEAD_WIN := Color(0.502, 0.941, 0.847, 1.0)      ## 怎么赢：青（同信号、同链表）
const C_HEAD_BAD := Color(0.816, 0.376, 0.290, 1.0)      ## 怎么输：锈红（同值班室）
const SEC_TINT := {
	"DRM_H_WIN": C_HEAD_WIN,
	"DRM_H_LOSE": C_HEAD_BAD,
}

const C_BG := Color(0.030, 0.080, 0.090, 0.92)   ## 比别的面板**实**：这块是要读的
const C_EDGE := Color(0.360, 0.706, 0.647, 0.55)
const C_TITLE := Color(0.776, 1.000, 0.941, 1.0)
const C_BODY := Color(0.720, 0.902, 0.871, 0.95)
const C_GRIP := Color(0.498, 0.839, 0.776, 1.0)
const C_GRIP_ON := Color(0.914, 0.631, 0.231, 1.0)

## 三档字号。**在中英两套字体下都必须分得开**：`I18n.ui_font_size` 会把中文
## 吸附到 12 的整数倍（34->60、28->48、22->36），挑近了两档会撞成同一个值。
const F_TITLE := 34
const F_HEAD := 28
const F_BODY := 22

## 行高 / 缩进（面板自己的坐标，不含缩放）。
## **别再往大调了。** 五节 20 行，行高 44 / 节标题 58 / 节间 18 的时候整块
## 有 1488 px 高，在 2560x1600 上等于顶到天花板 —— 那就不是"摊在正中的一页纸"，
## 是一块挡住整局的幕布。收到 40 / 54 / 16 之后 1374 px，上下各留得出一指宽。
## （中文正文是 36 px，塞进 40 px 的行里刚好；英文 22 px 更宽松。）
const TITLE_TOP := 12.0
const TITLE_H := 64.0
const HEAD_H := 54.0
const ROW_H := 40.0
const SEC_GAP := 16.0
const BOT_PAD := 24.0
const X_HEAD := 34.0
## 正文比节标题往里缩一格 —— 缩进本身就在说"这几行归上面那个标题管"。
const X_ROW := 62.0
## 右边留白：右上角那个 ✕ 和右下角那个缩放把手都占着 GRIP 那么宽。
const X_RIGHT := 34.0

## 面板多宽 —— **量出来的，不是写死的**（见 `_relayout`）。
## 中文一行 30 字和英文一行 61 个字符，宽度差着两倍多，写死一个数必然有一边爆框。
const W_MIN := 900.0
const W_MAX := 1900.0

## 三个角上的把手。跟地图、跟右下角那条链表同一个尺寸同一个符号。
const GRIP := 52.0
const GRIP_PAD := 8.0

## 缩放范围。0.34 是"缩到角上还认得出是哪一节"的下限（再小正文就糊了）；
## 1.15 往上就顶出屏幕了。
## ---- 淡入（用户令 2026-09-06：「帮助有淡入」）----
##
## **为什么这一块是淡入，而不是像那四块仪表那样从铺满全屏收进来**：
## 那四块是**她的装备上线**，从眼前压过来才有"设备启动"的份量；这一块是
## **递上来的一页纸**，飞一趟只会显得吵。
##
## 0.28 秒跟保安那三块的 `INTRO_FLY`（0.30）基本同一档 —— 同一屏上的东西
## 该按同一个节奏出现。关的时候快一点：收东西不用交代那么清楚。
const FADE_IN := 0.28
const FADE_OUT := 0.16

const MIN_SCALE := 0.34
const MAX_SCALE := 1.15
const HOME_SCALE := 1.0

## ---- 落在**画面正中**（用户令 2026-09-06：「并且在中间」）----
##
## 没有 HOME_PAD 那种固定坐标了：正中是**算出来**的
## （`_home_pos()`），因为面板自己的宽是量出来的（见 `W_MIN`），
## 中英两套字体下宽度差着两百多像素，写死一个左上角必然有一边偏。
##
## 只要玩家**没动过它**（`_moved`），换语言、重排版之后都会重新回到正中。
## 一旦拖过或缩过，就再也不自动摆位 —— 那是他放的地方
## （memory/dont-fix-user-placed-transforms 同一个道理）。

## 「?」那颗按钮，摆在「强制唤醒」左边（两颗同一条基线、同一个高度）。
const DreamFloorScript := preload("res://code/dream/dream_floor.gd")
const BTN := 62.0
const BTN_GAP := 14.0
const C_BTN := Color(0.502, 0.941, 0.847, 1.0)
const C_BTN_BG := Color(0.04, 0.10, 0.11, 0.66)

var dream: Node
var _panel: Control
var _title: Label
var _heads: Array[Label] = []
var _rows: Array[Label] = []
var _btn: Button
var _grip: Control                  ## 左上：拖位置
var _size_grip: Control             ## 右下：等比缩放
var _close: Control                 ## 右上：关掉
var _drag := false
var _sizing := false
## 玩家亲手拖过或缩过了没有。见 `_home_pos()` 那段。
var _moved := false
## 面板**应该**是开着的。`_panel.visible` 在淡出那零点一六秒里还是 true，
## 拿它当开关的话，淡出途中再点一下「?」会判成"再关一次"—— 面板就再也回不来。
var _shown := false
var _fade: Tween
var _anchor := Vector2.ZERO
var _hot := {"grip": false, "size": false, "close": false}


func _ready() -> void:
	dream = get_parent()
	_build_panel()
	_build_btn()
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_skin()


# ================================================================ 搭面板
func _build_panel() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_help"
	# 119：压在保安那三块（116/117/118）上面 —— 它是**你主动叫出来的东西**，
	# 叫出来了就该盖住读数；但比「强制唤醒」（120）和那口钟（121）低，
	# 那两个任何时候都不该被挡住。
	lay.layer = 119
	_panel = Control.new()
	_panel.name = "help"
	# **STOP**：面板底下压着门按钮。IGNORE 的话你一边读说明书一边就走出去了。
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# 从**自己的左上角**缩放，不是从中心 —— 右下角拖大小时左上角要钉住。
	_panel.pivot_offset = Vector2.ZERO
	_panel.visible = false
	_panel.draw.connect(_draw_panel)
	lay.add_child(_panel)

	_title = Label.new()
	_title.name = "title"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 从 GRIP 之后起：0..52 那一块是左上角的把手，压上去括号和字会糊在一起。
	_title.position = Vector2(GRIP + 14.0, TITLE_TOP)
	_panel.add_child(_title)

	for sec in PAGE:
		var h := Label.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.set_meta("key", String(sec[0]))
		_panel.add_child(h)
		_heads.append(h)
		for key in (sec[1] as Array):
			var r := Label.new()
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.set_meta("key", String(key))
			_panel.add_child(r)
			_rows.append(r)

	_grip = _corner("grip", Control.CURSOR_MOVE, _on_grip)
	_close = _corner("close", Control.CURSOR_POINTING_HAND, _on_close_input)
	_size_grip = _corner("size", Control.CURSOR_FDIAGSIZE, _on_size_input)

	add_child(lay)
	_skin()
	_panel.scale = Vector2.ONE * HOME_SCALE
	_panel.position = _home_pos()


## 三个角上的把手长得一样、做法一样，只是干的事不同。
func _corner(id: String, cursor: Control.CursorShape, cb: Callable) -> Control:
	var c := Control.new()
	c.name = id
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = cursor
	c.gui_input.connect(cb)
	c.mouse_entered.connect(func() -> void:
		_hot[id] = true
		_panel.queue_redraw())
	c.mouse_exited.connect(func() -> void:
		_hot[id] = false
		_panel.queue_redraw())
	_panel.add_child(c)
	return c


## 字体 / 字号 / 颜色，然后**重新量一遍尺寸**。
## 换语言会走这儿：中英两套字体的行宽差得远，量完再排才不会爆框。
func _skin() -> void:
	var f := I18n.ui_font()
	_face(_title, f, F_TITLE, C_TITLE)
	_title.text = tr("DRM_HELP_T")
	for h in _heads:
		var key := String(h.get_meta("key", ""))
		_face(h, f, F_HEAD, SEC_TINT.get(key, C_HEAD) as Color)
		h.text = tr(key)
	for r in _rows:
		_face(r, f, F_BODY, C_BODY)
		r.text = tr(String(r.get_meta("key", "")))
	if _btn != null:
		if f == null:
			_btn.remove_theme_font_override("font")
		else:
			_btn.add_theme_font_override("font", f)
		_btn.add_theme_font_size_override("font_size", I18n.ui_font_size(30))
		_btn.text = tr("DRM_HELP_BTN")
	_relayout()


func _face(l: Label, f: Font, base: int, col: Color) -> void:
	if f == null:
		l.remove_theme_font_override("font")
	else:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", I18n.ui_font_size(base))
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)


## 排版。**先量最宽的那一行，再定面板多宽** —— 见 `W_MIN` 那段。
##
## 高度是数出来的：标题 + 每节（标题 + n 行 + 一个空档）+ 底边。
## 写死一个高度的话，改一句文案就要回来改一个数，迟早对不上。
func _relayout() -> void:
	var w := W_MIN
	w = maxf(w, GRIP + 14.0 + _title.get_minimum_size().x)
	for h in _heads:
		w = maxf(w, X_HEAD + h.get_minimum_size().x)
	for r in _rows:
		w = maxf(w, X_ROW + r.get_minimum_size().x)
	w = clampf(w + X_RIGHT + GRIP, W_MIN, W_MAX)

	var y := TITLE_TOP + TITLE_H
	var ri := 0
	for i in _heads.size():
		_heads[i].position = Vector2(X_HEAD, y)
		_heads[i].size = Vector2(w - X_HEAD - GRIP, HEAD_H)
		_heads[i].vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		y += HEAD_H
		for _k in (PAGE[i][1] as Array):
			_rows[ri].position = Vector2(X_ROW, y)
			_rows[ri].size = Vector2(w - X_ROW - X_RIGHT, ROW_H)
			_rows[ri].vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			y += ROW_H
			ri += 1
		y += SEC_GAP
	_title.size = Vector2(w - GRIP * 2.0 - 28.0, TITLE_H - TITLE_TOP)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.size = Vector2(w, y - SEC_GAP + BOT_PAD)
	_sync_grips()
	# 尺寸刚变过 —— 没被玩家动过的话重新居中（换语言会走到这儿）。
	_panel.position = _clamp(_home_pos() if not _moved else _panel.position)
	_panel.queue_redraw()


## 正中那个左上角。**每次现算**：面板的宽是量出来的、窗口尺寸也可能变。
func _home_pos() -> Vector2:
	var vp := get_viewport()
	var s := vp.get_visible_rect().size if vp != null else Vector2(2560, 1600)
	return (s - _panel.size * _panel.scale) * 0.5


## 三个把手**不跟着面板缩放**：本地尺寸除以 k，屏幕上就永远是 GRIP 那么大。
## （同 `dream_map._sync_grips` 的理由 —— 缩小之后还得抓得住。）
func _sync_grips() -> void:
	var k := maxf(_panel.scale.x, 0.01)
	var g := Vector2(GRIP, GRIP) / k
	_grip.position = Vector2.ZERO
	_grip.size = g
	_close.position = Vector2(_panel.size.x - g.x, 0.0)
	_close.size = g
	_size_grip.position = _panel.size - g
	_size_grip.size = g


# ================================================================ 画
func _draw_panel() -> void:
	var sz := _panel.size
	var k := maxf(_panel.scale.x, 0.01)
	_panel.draw_rect(Rect2(Vector2.ZERO, sz), C_BG, true)
	_panel.draw_rect(Rect2(Vector2.ZERO, sz), C_EDGE, false, 2.0 / k)
	# 标题下面一道横线，把"这是什么"和"内容"分开
	var ty := TITLE_TOP + TITLE_H - 8.0
	_panel.draw_line(Vector2(X_HEAD, ty), Vector2(sz.x - X_HEAD, ty),
			Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.45), 2.0 / k)
	# 每节标题左边一根短竖条 —— 一眼数得出有几节
	for h in _heads:
		var c: Color = SEC_TINT.get(String(h.get_meta("key", "")), C_HEAD)
		_panel.draw_rect(Rect2(Vector2(X_HEAD - 16.0, h.position.y + 12.0),
				Vector2(5.0, HEAD_H - 24.0)), c, true)
	_draw_bracket(_grip, "grip", false)
	_draw_bracket(_size_grip, "size", true)
	_draw_close()


## 直角括号：左上那个开口朝右下，右下那个开口朝左上。跟地图上那两个一模一样。
func _draw_bracket(node: Control, id: String, flip: bool) -> void:
	var k := maxf(_panel.scale.x, 0.01)
	var pad := GRIP_PAD / k
	var l := (GRIP - GRIP_PAD * 2.0) / k
	var on: bool = bool(_hot.get(id, false)) or (_drag if id == "grip" else _sizing)
	var c := C_GRIP_ON if on else C_GRIP
	var w := (5.0 if on else 3.0) / k
	var o := node.position + (Vector2(pad, pad) if not flip
			else Vector2(node.size.x - pad, node.size.y - pad))
	var s := -1.0 if flip else 1.0
	_panel.draw_line(o + Vector2(0.0, l * s), o, c, w)
	_panel.draw_line(o, o + Vector2(l * s, 0.0), c, w)


func _draw_close() -> void:
	var k := maxf(_panel.scale.x, 0.01)
	var pad := (GRIP_PAD + 6.0) / k
	var r := Rect2(_close.position + Vector2(pad, pad),
			_close.size - Vector2(pad, pad) * 2.0)
	var on: bool = bool(_hot.get("close", false))
	var c := C_GRIP_ON if on else C_GRIP
	var w := (5.0 if on else 3.0) / k
	_panel.draw_line(r.position, r.position + r.size, c, w)
	_panel.draw_line(r.position + Vector2(r.size.x, 0.0),
			r.position + Vector2(0.0, r.size.y), c, w)


# ================================================================ 拖 / 缩 / 关
## 左上角：拖位置。记的是「面板位置 - 鼠标」而不是每帧位移 ——
## 中途丢一两个移动事件、或者被 `_clamp` 夹住，都不会累积出偏移
## （同地图、同链表的做法）。双击回出厂位置和出厂大小。
func _on_grip(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null:
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.double_click:
			_drag = false
			_moved = false                    # 双击 = "放回你摆的地方"
			_resize_to(HOME_SCALE)
			_panel.position = _clamp(_home_pos())
		else:
			_drag = mb.pressed
			if _drag:
				_moved = true
				_anchor = _panel.position - _at(_grip, mb)
		_panel.queue_redraw()
		_grip.accept_event()
	elif _drag and e is InputEventMouseMotion:
		_panel.position = _clamp(_anchor + _at(_grip, e as InputEventMouse))
		_grip.accept_event()


## 右下角：等比缩放，**左上角钉住**。
##
## 等比是故意的：只有一个系数同时乘 x 和 y。非等比会把字压扁 ——
## 这一块全是要读的字，压扁了就废了。
func _on_size_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null:
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.double_click:
			_sizing = false
			_moved = false
			_resize_to(HOME_SCALE)
			_panel.position = _clamp(_home_pos())
		else:
			_sizing = mb.pressed
			if _sizing:
				_moved = true
		_panel.queue_redraw()
		_size_grip.accept_event()
	elif _sizing and e is InputEventMouseMotion:
		# 鼠标现在在屏幕上的位置 = 新的右下角；左上角是钉住的那一点。
		# 两者之差除以面板原始尺寸 = 新倍数，x/y 取平均 = 等比。
		var br := _at(_size_grip, e as InputEventMouse)
		var d := br - _panel.position
		var ms := _panel.size
		_resize_to((d.x / maxf(ms.x, 1.0) + d.y / maxf(ms.y, 1.0)) * 0.5)
		_size_grip.accept_event()


func _on_close_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_open(false)
		_close.accept_event()


## `pivot_offset = 0` 已经保证了从左上角长，所以这儿只改 scale ——
## 不用像地图那样把 position 补回去（那张图是居中的 Sprite2D）。
func _resize_to(k: float) -> void:
	_panel.scale = Vector2.ONE * clampf(k, MIN_SCALE, MAX_SCALE)
	_sync_grips()
	_panel.position = _clamp(_panel.position)
	_panel.queue_redraw()


## 事件自带的坐标 -> 跟 `position` 同一个坐标系（CanvasLayer 的屏幕空间）。
## 用 `e.position` 而不是 `get_global_mouse_position()`：gui_input 给的是把手的
## 局部坐标，顺着 `get_global_transform()` 换回去是精确的，也不用管缩放了多少。
func _at(node: Control, e: InputEventMouse) -> Vector2:
	return node.get_global_transform() * e.position


## **整块不许拖出屏幕**（同地图、同链表那条用户令）。按缩放后的尺寸夹。
func _clamp(p: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return p
	var s := vp.get_visible_rect().size
	var sz := _panel.size * _panel.scale
	return Vector2(
		clampf(p.x, 0.0, maxf(0.0, s.x - sz.x)),
		clampf(p.y, 0.0, maxf(0.0, s.y - sz.y)))


# ================================================================ 「?」那颗
func _build_btn() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_help_btn"
	# 120：跟「强制唤醒」同一层 —— 这两颗是这一屏上仅有的两颗常驻按钮，
	# 谁都不该被面板或地图盖住。
	lay.layer = 120
	_btn = Button.new()
	_btn.name = "help_btn"
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_btn.size = Vector2(BTN, BTN)
	# **摆在「强制唤醒」左边**，两颗同一条基线。位置从那颗自己的常量算 ——
	# 在这儿再抄一份 (36, 30) 和 228x62，那边一改这颗就飘了。
	var pad: Vector2 = DreamFloorScript.WAKE_BTN_PAD
	var wsz: Vector2 = DreamFloorScript.WAKE_BTN_SIZE
	_btn.position = Vector2(-(pad.x + wsz.x + BTN_GAP + BTN), pad.y)
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_BTN_BG
	sb.border_color = Color(C_BTN.r, C_BTN.g, C_BTN.b, 0.7)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	var sb_on := sb.duplicate() as StyleBoxFlat
	sb_on.bg_color = Color(0.10, 0.20, 0.20, 0.85)
	sb_on.border_color = C_BTN
	sb_on.set_border_width_all(3)
	_btn.add_theme_stylebox_override("normal", sb)
	_btn.add_theme_stylebox_override("hover", sb_on)
	_btn.add_theme_stylebox_override("pressed", sb_on)
	_btn.add_theme_stylebox_override("focus", sb)
	_btn.add_theme_color_override("font_color", C_BTN)
	_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	_btn.pressed.connect(_toggle)
	lay.add_child(_btn)
	add_child(lay)
	_skin()


func _toggle() -> void:
	_open(not _shown)


## 开 / 关，都走淡（见 FADE_IN 那段）。
func _open(on: bool) -> void:
	_shown = on
	if _fade != null and _fade.is_valid():
		_fade.kill()                  # 上一段还没淡完就被翻牌了 —— 从当前透明度接着走
	if on:
		# 每次叫出来都**重新摆一次**：没动过的回正中，动过的按他放的地方
		# 再夹一遍（上一趟可能拖到了屏幕边上，而这一趟窗口大小未必一样）。
		_panel.position = _clamp(_home_pos() if not _moved else _panel.position)
		if not _panel.visible:
			_panel.modulate.a = 0.0   # **只有原本就藏着的时候才从 0 起**
		_panel.visible = true
		_panel.queue_redraw()
		_fade = create_tween()
		_fade.tween_property(_panel, "modulate:a", 1.0, FADE_IN) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_fade = create_tween()
		_fade.tween_property(_panel, "modulate:a", 0.0, FADE_OUT) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		# 淡完才真的收起来 —— 提前 hide 就没有淡出可言了。
		_fade.tween_callback(func() -> void: _panel.visible = false)
