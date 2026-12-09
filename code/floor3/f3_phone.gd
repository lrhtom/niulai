extends Sprite2D

## 挂在 floor3.tscn 的 `hud/phone` 上 —— 3F 那台手机（用户令 2026-09-03）
##
## ## 从 2F 移植过来的只有「机身」
##
## 用户令：只保留手机本身。2F 手机上那张地图、房间名 Label、权限提示、
## 玩家标记全部没搬 —— 3F 的地图就是脚下这一层本身，手机上再放一张是重复的。
## 手机在这层改成**说明书**：怎么玩、哪些屋子进得去。
##
## 状态机、tween、音效、"翻到位才亮屏"照抄 code/floor2/phone.gd，
## 三台设备（值班室平板 / 2F 手机 / 这台）手感一致。
##
## ## 跟 2F 那台的两处不同
##
## 1. **挂在 CanvasLayer 上，不是相机底下**。3F 整层被 `dark`（CanvasModulate）
##    压黑了，挂在同一个画布里的手机也会被一起压黑。CanvasLayer 是另一个画布，
##    不吃那层黑。副作用是坐标直接就是屏幕坐标，`_out_x` 不用换算了。
##
## 2. **开关是鼠标悬停条，不是空格**（用户令 2026-09-03 定案）。中间跟回声
##    抢过空格，定案是空格归探测、手机归鼠标 —— 探测是一秒好几次的高频动作，
##    该占键盘；举手机是偶尔看一眼，鼠标扫过去就行。
##
##    悬停条那套（两条、一次只露一条、要"武装"防抽搐）**照抄 cam_yunque.gd**，
##    连贴图都是工程里现成没人用的 `2d/ui/button/ptab_*`（本来就是给手机做的）。
##
##    ## 为什么要「武装」
##
##    一次滑动结束时如果鼠标正压在刚露出来的那条上，不等它 mouse_exited 就认的话，
##    鼠标一动不动也会被立刻再触发一次，手机会疯狂进出。
##    而且条子重新露出来时**必须重算**：被藏起来时 Godot 会补发一个 mouse_exited
##    （把它武装上了），可鼠标其实一动没动。
##
## ## 页签
##
## 两页，做法照 code/floor2/tablet_pages.gd（ButtonGroup + 只认 toggled(true)）：
##
##   page_help    怎么玩 —— 键位、音波会被墙挡、出口在哪
##   page_rooms   **房间定位**（用户令 2026-09-03，原来是"可进入的房间清单"）——
##                32 间屋一人一颗按钮，点哪间，玩家身边那个导航箭头就指哪间。
##                选中的那间存 `Global.f3_nav_target`，箭头在
##                `code/floor3/f3_nav.gd` 里每帧读它。
##
##                **列的是全部 32 间，不是"进得去的"那几间。** 这一层是摸黑的，
##                找路的需求跟"这屋能不能进"无关 —— 想去茶水间就得能指到茶水间，
##                哪怕它没渲全景、进不去。哪几间进得去，楼层上那两颗常亮标记
##                （btn_ele / btn_wfix）和门口的挡板已经说清楚了。
##
## 文字全部走 tr() + I18n 字体，**一个字都不烤进贴图**（memory/ui-text-label-i18n）。
## Label 节点在场景里摆好（编辑器里看得见），这里只填 text 和字体。

enum S { OUT, SLIDE_IN, IN, SLIDE_OUT }

const T_IN := 0.34
const T_OUT := 0.28
const S_FLIP := preload("res://audio/sfx/cam_up_down.ogg")

const SZ_TITLE := 44
const SZ_BODY := 30
const C_TITLE := Color(0.910, 0.659, 0.361)      ## 琥珀：标题
const C_BODY := Color(0.588, 0.804, 0.824)       ## 青蓝：正文
const C_DIM := Color(0.290, 0.408, 0.431)        ## 暗青：次要

## 帮助页正文。**一行一个 key**，不是一个带换行的长 key ——
## i18n/ui.csv 是逗号分隔、不带引号的，值里塞不进换行。
const HELP_LINES := ["F3_HELP_1", "F3_HELP_2", "F3_HELP_3",
		"F3_HELP_4", "F3_HELP_5"]

## 页签 -> [对应的页, 页标题 key, 页签下面那行小字 key]
const PAGES := {
	"tab_help": ["page_help", "F3_HELP_T", "F3_TAB_HELP"],
	"tab_rooms": ["page_rooms", "F3_ROOMS_T", "F3_TAB_ROOMS"],
}

## 页签名字的字号，比正文再小一档。
const SZ_TAB := 24

## ------------------------------------------------------------ 房间定位那页
## 列出来的是**进得去的房间**（`view` 非空），不是全部 32 间（用户令 2026-09-03）。
## 现在就 2 间：电梯、狼的维修室。以后渲好一间填一次 `view`，这页自己就多一格。
##
## ## 长得跟顶上那两个页签一样：图标框 + 底下一行名字
##
## 图标**直接借楼层上那颗标记的贴图**（`world_hud/btn_<id>` 的 texture_normal）——
## 手机上按的那个图案，跟在黑暗里看到的那颗标记是同一个，不用再学一遍谁是谁。
## 也因此不在这儿再抄一张「房间 -> 图标」的表：标记换图，这页自动跟着换。
const ROOM_COLS := 2
const ROOM_ICON := 120.0                         ## 图标框边长
const ROOM_CELL := Vector2(300.0, 190.0)
const ROOM_STEP := Vector2(330.0, 200.0)
## 网格起点（page_rooms 的局部坐标）。`list` 那个 Label 占 y 90 起、只填一行
## 「当前目标」，所以从 175 开始，正好在它下面。
const ROOM_ORIGIN := Vector2(-330.0, 175.0)
const SZ_ROOM := 20
const C_PICK := Color(0.910, 0.659, 0.361)       ## 琥珀：选中的那间
const C_ROOM := Color(0.588, 0.804, 0.824)       ## 青蓝：其余
## 没选中的那格整体压暗。**用 self_modulate 不用 modulate**：modulate 会传给
## 子节点，底下那行名字也会跟着一起暗，颜色就没法单独定了（yunque 那颗键踩过）。
const A_OFF := 0.45

## 按钮建过没有。**只建一次** —— `_fill_rooms()` 每次举手机都会被调，
## 每次都重建的话，鼠标正压着的那颗会在重建那一帧丢掉 hover 状态。
var _room_btns := {}                             ## 房间 id -> TextureButton

var state: S = S.OUT
var _pos_in := 0.0
var _sfx: AudioStreamPlayer
var _tw: Tween

@onready var tabs: Node2D = $tabs
@onready var page_help: Node2D = $page_help
@onready var page_rooms: Node2D = $page_rooms
## 两条悬停条是**兄弟节点**（都挂在 hud 上），不是手机的子节点 ——
## 子节点会跟着手机滑出屏幕，那"举起"那条就再也够不着了。
@onready var bar_in: BaseButton = get_parent().get_node_or_null(^"ph_open")
@onready var bar_out: BaseButton = get_parent().get_node_or_null(^"ph_close")

var _armed := {}                 ## Button -> 是否已武装


func _ready() -> void:
	_pos_in = position.x                     # 编辑器里摆的那个位置就是「到位」
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)

	for tab_name: String in PAGES:
		var b := tabs.get_node_or_null(NodePath(tab_name)) as BaseButton
		if b == null:
			push_warning("f3_phone: 场景里缺页签 %s" % tab_name)
			continue
		b.toggled.connect(_on_toggled)

	for bar: BaseButton in [bar_in, bar_out]:
		if bar == null:
			push_warning("f3_phone: hud 底下缺 ph_open / ph_close，那一半悬停条不生效")
			continue
		_armed[bar] = true
		bar.mouse_exited.connect(func() -> void: _armed[bar] = true)
	if bar_in:
		bar_in.mouse_entered.connect(_on_hover.bind(true))
	if bar_out:
		bar_out.mouse_entered.connect(_on_hover.bind(false))
	I18n.locale_changed.connect(_on_locale)
	_fill()
	_sync()
	_enter(S.OUT)


func _exit_tree() -> void:
	# autoload 活得比场景久，不断开的话下次切语言就是一次
	# "call on a previously freed instance"
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_fill()


# ------------------------------------------------------------------ 开关
## 鼠标扫到条子上就翻。**只有 OUT / IN 两个稳定态收输入** ——
## 滑到一半反向要处理 tween 打架，而这个动作只有 0.3 秒，不值当。
func _on_hover(want_in: bool) -> void:
	var b: BaseButton = bar_in if want_in else bar_out
	if b == null or not _armed.get(b, false):
		return                       # 还没武装：鼠标从上次滑动结束起就没离开过
	if want_in and state == S.OUT:
		_move(S.SLIDE_IN, _pos_in, T_IN, Tween.TRANS_BACK, Tween.EASE_OUT, S.IN)
	elif not want_in and state == S.IN:
		_move(S.SLIDE_OUT, _out_x(), T_OUT, Tween.TRANS_CUBIC, Tween.EASE_IN,
				S.OUT)


## 武装一条刚露出来的条子：鼠标已经压在上面就先不认，等它 mouse_exited 再说。
func _arm(b: BaseButton) -> void:
	if b == null:
		return
	_armed[b] = not b.get_global_rect().has_point(b.get_global_mouse_position())


## 开条只在收着时露、关条只在举着时露。**滑动中两条都收起来** ——
## 滑到一半鼠标扫过某条又触发一次，会打断这一次滑动。
func _show_bar(b: BaseButton, want: bool) -> void:
	if b == null or b.visible == want:
		return
	b.visible = want
	if want:
		_arm(b)


func _move(during: S, to_x: float, dur: float, trans: Tween.TransitionType,
		eas: Tween.EaseType, done: S) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_enter(during)
	# 放在 _move 而不是 _enter：_enter 还会被 _ready 和 tween 结束各调一次，
	# 搁那儿会在开局和每次翻完再响一遍
	_sfx.stream = S_FLIP
	_sfx.play()
	_tw = create_tween()
	_tw.tween_property(self, "position:x", to_x, dur).set_trans(trans).set_ease(eas)
	_tw.finished.connect(_enter.bind(done))


func _enter(s: S) -> void:
	state = s
	visible = s != S.OUT
	if s == S.OUT:
		position.x = _out_x()
	elif s == S.IN:
		position.x = _pos_in
		_fill_rooms()                        # 每次举起来都现算一遍清单
	_show_bar(bar_in, s == S.OUT)
	_show_bar(bar_out, s == S.IN)


## 收起时停在哪。**每次现算**：机身宽度、屏幕宽度都可能变，
## 写死的话换一张更宽的贴图就会露出一条边（而且只在某些分辨率下露）。
func _out_x() -> float:
	var half: float = 0.0
	if texture:
		half = texture.get_width() * absf(scale.x) * 0.5
	return -half - 80.0


# ------------------------------------------------------------------ 给别人读
## 举着手机时不许走、不许探测。`f3_player` / `f3_echo` 每帧问一次 ——
## 跟 2F 的 `blocks_look()` 同一套约定，所以那两个脚本一行都不用为这台手机改。
func blocks_look() -> bool:
	return state != S.OUT


func is_busy() -> bool:
	return state != S.OUT


# ------------------------------------------------------------------ 页签
func _on_toggled(pressed: bool) -> void:
	# ButtonGroup 会给弹起来的那颗也发一次 toggled(false)，两颗各发一次、
	# 顺序不保证。只认 true 那一次，整棵可见性一次算完。
	if pressed:
		_sync()


func _sync() -> void:
	var any := false
	for tab_name: String in PAGES:
		var b := tabs.get_node_or_null(NodePath(tab_name)) as BaseButton
		var pg := get_node_or_null(NodePath(String(PAGES[tab_name][0])))
		var on: bool = b != null and b.button_pressed
		if pg:
			pg.visible = on
		if b != null:
			# 名字跟着按下态换色（图标有按下态贴图，小字也得跟上）
			var cap := b.get_node_or_null(^"cap") as Label
			if cap:
				cap.add_theme_color_override("font_color", C_TITLE if on else C_DIM)
		any = any or on
	if not any:
		# ButtonGroup 保证有且只有一颗按下；真走到这儿说明场景里
		# 页签没进同一个组（第一版就漏过这个，表现是两页同时显示）
		push_warning("f3_phone: 一个页签都没按下 —— 检查 button_group 是不是漏了")


# ------------------------------------------------------------------ 文字
func _fill() -> void:
	for tab_name: String in PAGES:
		var pg := get_node_or_null(NodePath(String(PAGES[tab_name][0])))
		if pg != null:
			_skin(pg.get_node_or_null(^"title") as Label,
					tr(String(PAGES[tab_name][1])), SZ_TITLE, C_TITLE)
		# 页签自己那行小字。按下的那颗用琥珀、没按下的用暗青 —— 图标本身
		# 已经有按下态贴图了，但小字也跟着变才一眼看得出当前在哪一页
		var b := tabs.get_node_or_null(NodePath(tab_name)) as BaseButton
		if b != null:
			_skin(b.get_node_or_null(^"cap") as Label,
					tr(String(PAGES[tab_name][2])), SZ_TAB,
					C_TITLE if b.button_pressed else C_DIM)
	var body := page_help.get_node_or_null(^"body") as Label
	if body:
		var lines: PackedStringArray = []
		for k: String in HELP_LINES:
			lines.append(tr(k))
		_skin(body, "\n".join(lines), SZ_BODY, C_BODY)
	_fill_rooms()


## 让楼层在读完 JSON 之后叫一声（f3_floor._ready 末尾）。
## 手机自己的 _ready 比楼层早，那时候房间表还是空的。
func refresh_rooms() -> void:
	_fill_rooms()


## 房间定位：进得去的房间一间一格，点哪间箭头指哪间（用户令 2026-09-03）。
##
## **房间表从楼层现拿**，不在这儿抄第二份 —— 抄了的话改几何、重导 json，
## 手机上还是老的那套房间名，而且不会报错。
func _fill_rooms() -> void:
	var lst := page_rooms.get_node_or_null(^"list") as Label
	var f3 := _floor_node()
	if f3 == null:
		# 楼层还没读完 json —— 手机的 _ready 比楼层早（Godot 自底向上跑）。
		# f3_floor._ready 末尾会再叫一次 refresh_rooms()，那时候就有了。
		return
	var listed: Array = f3.call("open_rooms")
	if listed.is_empty():
		if lst:
			_skin(lst, tr("F3_ROOMS_NONE"), SZ_BODY, C_DIM)
		return
	_build_room_btns(f3, listed)
	_sync_pick(f3, listed, lst)


## 往上找那个带房间表的祖先。**不用 get_tree().current_scene** —— 这个场景
## 被别人 instantiate 进去时 current_scene 就不是 Floor3 了，表会静静地空掉。
func _floor_node() -> Node:
	var n: Node = get_parent()
	while n != null and not n.has_method(&"open_rooms"):
		n = n.get_parent()
	return n


## 建那几格。**只建一次**（见 `_room_btns` 的说明）。
##
## 排成顶上页签那个样子：图标框在上、名字在下，一行两个。
func _build_room_btns(f3: Node, listed: Array) -> void:
	if not _room_btns.is_empty():
		return
	var pad := (ROOM_CELL.x - ROOM_ICON) * 0.5
	for i in listed.size():
		var r: Dictionary = listed[i]
		var id := String(r.get("id", ""))
		if id.is_empty():
			continue
		var b := TextureButton.new()
		b.name = "rm_" + id
		# 图标借楼层上那颗标记的贴图（见常量那段的说明）
		var mk := f3.get_node_or_null(
				NodePath("world_hud/btn_" + id)) as TextureButton
		if mk != null:
			b.texture_normal = mk.texture_normal
			b.texture_hover = mk.texture_hover
		else:
			# 这间屋能进去、楼层上却没有标记 —— 那玩家在黑暗里根本找不到它，
			# 是 export_f3_meta.py 的 VIEWS 表漏了一半，值得吭一声
			push_warning("f3_phone: %s 进得去但楼层上没有标记，定位页那一格是空的" % id)
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.size = Vector2(ROOM_ICON, ROOM_ICON)
		# **每一行按这一行实际有几个来居中**。写死从 -330 起排的话，
		# 一行只有 1 个（或者以后是奇数间）时整排会明显偏左 ——
		# 2 个的时候就已经差 15 px 了。
		var col := i % ROOM_COLS
		var row := i / ROOM_COLS
		var n_row: int = mini(ROOM_COLS, listed.size() - row * ROOM_COLS)
		var row_w := float(n_row - 1) * ROOM_STEP.x + ROOM_CELL.x
		b.position = Vector2(
				-row_w * 0.5 + float(col) * ROOM_STEP.x + pad,
				ROOM_ORIGIN.y + float(row) * ROOM_STEP.y)
		b.pressed.connect(_on_room_pick.bind(id))
		# 名字挂成子节点：跟着按钮一起摆位，但颜色由 _sync_pick 单独定
		# （按钮压暗走 self_modulate，传不到这儿来 —— 见 A_OFF）
		var c := Label.new()
		c.name = "cap"
		c.position = Vector2(-pad, ROOM_ICON + 10.0)
		c.size = Vector2(ROOM_CELL.x, 44.0)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(c)
		page_rooms.add_child(b)
		_room_btns[id] = b


## 刷新选中态 + 顶上那行「当前目标」。举手机、点选各走一遍。
func _sync_pick(f3: Node, listed: Array, lst: Label) -> void:
	var pick := String(Global.f3_nav_target)
	var f := I18n.ui_font()
	var fs := I18n.ui_font_size(SZ_ROOM)
	for r: Dictionary in listed:
		var id := String(r.get("id", ""))
		var b := _room_btns.get(id) as TextureButton
		if b == null:
			continue
		var on := id == pick
		# **self_modulate**：用 modulate 的话底下那行名字也会跟着一起暗
		b.self_modulate = Color(1.0, 1.0, 1.0, 1.0 if on else A_OFF)
		var c := b.get_node_or_null(^"cap") as Label
		if c == null:
			continue
		c.text = tr(String(r.get("name_key", "")))
		# null 要 remove 不是 override(null)（同 _skin 里那段说明）
		if f == null:
			c.remove_theme_font_override("font")
		else:
			c.add_theme_font_override("font", f)
		c.add_theme_font_size_override("font_size", fs)
		c.add_theme_color_override("font_color", C_PICK if on else C_ROOM)
	if lst:
		# 名字从**全表**查，不是从露出来那几间查：目标万一被别的代码设成一间
		# 进不去的屋，顶上这行也该说得出它叫什么
		var pick_key := ""
		var full = f3.get("rooms")
		if full is Array:
			for r: Dictionary in full:
				if String(r.get("id", "")) == pick:
					pick_key = String(r.get("name_key", ""))
					break
		# **先 tr 再取模**：模板里的 %s 要靠这一步填掉，顺序反了就是拿
		# 已经翻好的中文再查一次表（mail.gd / shift_result.gd 踩过）
		_skin(lst, tr("F3_NAV_NOW") % tr(pick_key), SZ_BODY, C_PICK)


## 点了某间屋。**只改 Global**，箭头自己下一帧就跟上（f3_nav 每帧读它）——
## 手机不直接去戳箭头，两边就不用互相知道对方在树里的哪个位置。
func _on_room_pick(id: String) -> void:
	if String(Global.f3_nav_target) == id:
		return
	Global.f3_nav_target = id
	_fill_rooms()
	print("[f3] 导航目标 -> %s" % id)


## 一处设字体 + 字号 + 颜色。**字体跟着语言换**（中文 cjk / 英文 term），
## 字号也是 —— 两者是配对档，只换一个就会糊或者溢出（memory/ui-text-label-i18n）。
func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
