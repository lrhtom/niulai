extends Node2D

## 挂在 fix_room.tscn 的 `bg/cam_yunque/display_screen` 上 ——
## 云雀监控屏的**三个页签**（用户令 2026-09-01）
##
##   声音探测 tab_sonar -> page_sonar  2F 平面图 + 蛇的位置 + 那颗探测按钮
##   系统维护 tab_fix   -> page_fix    六条进度 + 六颗维护按钮
##   帮助     tab_help  -> page_help   这一班怎么打
##
## ## 互斥靠 ButtonGroup，不靠脚本自己记
##
## 三颗都是 `toggle_mode` 的 TextureButton，共一个 `BG_tabs`（场景里的
## sub_resource）。Godot 自己保证"同一时刻只有一颗按下"，脚本只管
## **按下的那颗对应哪一页可见**。自己拿变量记当前页的话，
## 得在每个 toggled 回调里手动把另外两颗弹起来，多一处能写错的地方。
##
## 选中态的橙色底图也归 Godot：`texture_pressed` 就是 tab_*_on.png。
##
## ## 标题为什么在页面上、不在页签上
##
## 页签只有 100x125（屏幕上 148x185），塞不下两种语言的标题
## （中文 4 个字 x 24px 还行，英文 "ACOUSTIC SCAN" 直接出界）。
## 所以页签只有图标，**标题是每页顶上那块 Label**，这儿用 tr() 填。
## 见 memory/ui-text-label-i18n：界面文字一律 Label + tr()，绝不烤进贴图。
##
## ## 字体：两种语言都用 cjk.ttf，**这是破例**
##
## 工程的界面字是「英文 term5x7@56 ↔ 中文 cjk.ttf@96」这一对。这儿用不了：
## term5x7 是位图字、只有 56 那一档清晰，而这块屏还要再乘 1.48
## （bg x2 x cam_yunque x0.74），56 上屏就是 83 px —— 一行放不下四个词。
## cjk.ttf 原生 12 px，24 / 36 都是整数倍、都清晰，还带全套 ASCII。
## 跟 map_labels.gd 破的是同一个例，理由也一样。

const I18N := preload("res://code/i18n.gd")

## 字号。**乘 1.48 才是屏幕像素**：36 -> 53，24 -> 36。
## 都取 cjk.ttf 原生 12 的整数倍，缩放后不糊。
const SZ_TITLE := 36
const SZ_BODY := 24

## 配色跟这块屏上别的东西同源（gen_ctl_panel / 地图那套青蓝）。
const C_TITLE := Color(0.910, 0.659, 0.361)     ## 琥珀：标题
const C_BODY := Color(0.588, 0.804, 0.824)      ## 青蓝：正文
const C_DIM := Color(0.290, 0.408, 0.431)       ## 暗青：次要

## 页签名 -> [页面节点名, 标题的翻译 key]
const PAGES := {
	"tab_sonar": ["page_sonar", "F2_TAB_SONAR"],
	"tab_fix": ["page_fix", "F2_TAB_FIX"],
	"tab_help": ["page_help", "F2_TAB_HELP"],
}

## 三个页签的按下声（用户令 2026-09-04）。
##
## **用 btn_back 而不是 btn_press**：这块屏上按页签是「翻到另一页」，
## 不是「确认一件事」，back_001 那声短促的下行正是这个意思；而且它只有
## 64 ms，比 btn_press 的 100 ms 更跟得上连点。
## 跟 page_fix 那六颗「打开」共用同一个素材 —— 同一块屏上按东西该是
## 同一个声（room_gate 跟电梯面板共用按键音，是同一条道理）。
const S_TAB := preload("res://audio/ui/btn_back.ogg")

@onready var sidebar: Node = get_node_or_null(^"sidebar")

## 页签声的播放器。**代码里建、场景里没有** —— 跟 cam.gd / room_gate.gd
## 一个路子：这块屏的节点树已经套了四层，再往里摆一个看不见的空节点
## 只会更难找，而且场景文件里多一处要跟脚本对齐的东西。
var _sfx: AudioStreamPlayer


## 给一块 Label 上字体 / 字号 / 颜色。
##
## **static**：page_fix / page_help 那两个脚本 preload 本文件来调它 ——
## 这块屏的字号和配色只该有一处定义，三个脚本各写一份迟早会走偏。
static func skin(c: Control, size: int, col: Color) -> void:
	var f := I18n.cjk_font()
	if f:
		c.add_theme_font_override("font", f)
	else:
		# 这句 remove 不能省：ui_font/cjk_font 返回 null 表示"用引擎默认字体"，
		# 只在有字体时 add 的话，上一次留下的覆盖会赖着不走。
		c.remove_theme_font_override("font")
	c.add_theme_font_size_override("font_size", size)
	c.add_theme_color_override("font_color", col)


func _ready() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	_sfx.stream = S_TAB
	add_child(_sfx)
	if sidebar == null:
		push_error("tablet_pages: 没有 sidebar，三个页签都没接上")
		return
	for tab_name: String in PAGES:
		var b := sidebar.get_node_or_null(NodePath(tab_name)) as BaseButton
		if b == null:
			push_error("tablet_pages: sidebar 底下没有 %s" % tab_name)
			continue
		b.toggled.connect(_on_toggled.bind(tab_name))
		# **声音接 pressed，不接 toggled。** 换页时 ButtonGroup 会给弹起来的
		# 那颗也发一次 toggled(false)，跟着 toggled 走就得再判一次 pressed；
		# 而 pressed 只有**真被点到**的那颗才发 —— 一次点击正好一声，
		# 被动弹起来的那颗不响。点已经选中的那颗也算一次点击，照样响。
		b.pressed.connect(_click)
	_apply()
	I18n.locale_changed.connect(_on_locale)
	_sync()


func _exit_tree() -> void:
	# I18n 是 autoload，活得比场景久；不断开的话下一次有人切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply()


## 响一声。play() 会把上一声掐掉 —— 连点页签时听着是一串短促的「嗒嗒」，
## 正是想要的；素材才 64 ms，真重叠的机会也不多。
func _click() -> void:
	_sfx.play()


func _on_toggled(pressed: bool, tab_name: String) -> void:
	# ButtonGroup 会为**弹起来的那颗**也发一次 toggled(false)，
	# 两颗各发一次、顺序不保证。只认 true 那一次，整棵可见性一次算完，
	# 免得中间出现"两页都可见"或"一页都没有"的那一帧。
	if pressed:
		_sync()


## 按当前按下的那颗页签，决定三页谁可见。
func _sync() -> void:
	var opened := ""
	for tab_name: String in PAGES:
		var b := sidebar.get_node_or_null(NodePath(tab_name)) as BaseButton
		var pg := get_node_or_null(NodePath(String(PAGES[tab_name][0])))
		var on: bool = b != null and b.button_pressed
		if pg:
			pg.visible = on
		if on:
			opened = String(PAGES[tab_name][0])
	if opened.is_empty():
		push_warning("tablet_pages: 一个页签都没按下 —— 屏幕会是空的")


## 三页的标题。
func _apply() -> void:
	for tab_name: String in PAGES:
		var pg := get_node_or_null(NodePath(String(PAGES[tab_name][0])))
		if pg == null:
			continue
		var t := pg.get_node_or_null(^"title") as Label
		if t == null:
			continue
		t.text = tr(String(PAGES[tab_name][1]))
		skin(t, SZ_TITLE, C_TITLE)
