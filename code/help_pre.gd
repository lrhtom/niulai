extends Node2D
## # 进场前那一页（用户令 2026-09-06）
##
##     「我添加了一个 help_pre.tscn 页面 需要传入字符串 这个页面是给进入一些
##       场景游戏前 给玩家提供帮助的 将 f2-5 里面的兼职场景前都塞入一个这个
##       并且进入这个场景和离开有淡入淡出」
##
## ## 它解决的是"第一次进门什么都不知道"
##
## 四个兼职各有一套自己的规矩（六个小任务要按确定 / 病毒不看也在长 /
## 氧气一直在掉 / 保安轮着看监控），而每一间的入口都是**一扇门、一次点击** ——
## 点进去人就在里面了，规则全靠自己撞。撞明白之前那一班基本是白干的。
##
## 这一页把话在门口讲完。**讲完就走**，进去之后它不再出现。
##
## ## 传什么进来
##
## `change_scene_to_file()` 带不了参数，所以走 `Global.help_pre` 这个一次性口信
## （同 `board_from` / `shift_report` 那套规矩，**读完立刻清掉**）：
##
##     Global.help_pre = {
##         "topic": "DREAM",                                   # 显示哪一页
##         "next":  "res://floor_scene/f5/dream_...tscn",       # 按了开始去哪儿
##     }
##     get_tree().change_scene_to_file("res://help_pre.tscn")
##
## 实际调用方**不用自己填这个字典** —— 四个入口统一走
## `Global.help_pre_for(路径)`：那边有一张"兼职场景 -> 帮助页"的表，
## 查得到就返回这一页的路径并把口信填好，查不到原样返回。
## 于是每个入口只改一行，而"哪些场景要过这一页"只有一处说了算。
##
## ## 文案在 `i18n/ui.csv`
##
## 标题 `HP_<TOPIC>_T`，正文 `HP_<TOPIC>_1` 起往下数，**碰到第一个查不到的就停** ——
## 所以加一行文案只要往 csv 里加一行，这个脚本一个字都不用动。
## 走 Label + `tr()`（memory/ui-text-label-i18n）。
##
## ## 只有一颗「开始」，没有「返回」
##
## 想过给一颗退出去的。没做，因为**这一页并没有新增一个决定** ——
## 2F 那扇门之前就已经问过一次「要不要做例行维修」了，3F/4F/5F 那三个入口
## 本来就是点下去直接进。在这儿再加一次反悔，等于替玩家发明了一个
## 原本不存在的选择，而且"退回去"要还原电梯停在几楼、人站在哪间屋这些状态，
## 每一处都不一样，错一个就是黑屏。
##
## ## 2026-09-12：底不再是死的（用户令「全加」动态背景）
##
## 这一页的底原来是一块 `C_BG` 纯色 ColorRect。现在压两层
## （都出自 `code/fx/terminal_fx.gd`，跟另外六块终端屏同一套语言、同一张参数表）：
##
##     term_fx   `help` 档：很淡的网格 + 噪点缓慢漂移，颜色取 C_LINE。
##               摆在 bg 之上、标题和正文之下 —— 这一页玩家是来**读规矩**的，
##               底噪再淡也不许跟字抢。
##     streak    标题底下那条横线上的一道流光，横着扫，5 秒一趟。
##               它是这一页唯一亮的一笔，正好压在"这是哪一班"和"规矩"的分界上。
##               **[假设]**：用户令说的是"那条分隔线有一点流光"，粗细和节奏
##               （比线粗到 STREAK_H、5 秒一趟）是我定的。
##
## 流光的位置跟着 `_layout()` 走（那条线本来就是按视口现算的），
## 所以窗口改大小两者仍然严丝合缝。

const FADE_IN := 0.55            ## 从黑里淡出来
const FADE_OUT := 0.45           ## 淡黑，然后换场景
## 正文最多找到第几条。够大就行 —— 真正的行数由 csv 决定（见文件头）。
const MAX_LINE := 12

const C_BG := Color(0.020, 0.045, 0.050, 1.0)
const C_TITLE := Color(0.910, 0.659, 0.361, 1.0)   ## 琥珀，同全作的标题
const C_BODY := Color(0.588, 0.804, 0.824, 1.0)    ## 青蓝，同结算页正文
const C_DIM := Color(0.290, 0.408, 0.431, 1.0)
const C_LINE := Color(0.360, 0.706, 0.647, 0.55)
const C_BTN := Color(0.502, 0.941, 0.847, 1.0)
const C_BTN_BG := Color(0.04, 0.10, 0.11, 0.75)

const TERM_FX := preload("res://code/fx/terminal_fx.gd")
## 流光那一条比横线本身粗一点、高一点，不然 2 px 高的亮带根本看不出在扫。
const STREAK_H := 10.0

## 版面（按 2560x1600 定，其余分辨率按视口现算）。
const PAD_X := 300.0
const TITLE_Y := 300.0
const TITLE_SIZE := 52
const BODY_TOP := 470.0
const ROW_H := 84.0
const BODY_SIZE := 28
## 每行前面那个记号。**不是项目符号是编号** —— 这几条是"要记住的规矩"，
## 编号让玩家读完之后能在脑子里数得出"一共几条"。
const DOT_W := 76.0
const BTN_SIZE := Vector2(420.0, 96.0)
const BTN_BOTTOM := 260.0
const BTN_TEXT := 32

var _topic := ""
var _next := ""
var _fade: ColorRect
var _title: Label
var _rows: Array[Label] = []
var _nums: Array[Label] = []
var _btn: Button
var _leaving := false
## 横线上那道流光。`_layout()` 每次重排都要把它摆回线上（见文件头）。
var _streak: ColorRect


func _ready() -> void:
	# **口信读完立刻清掉**（同 Global.board_from 那套规矩）：不清的话，
	# 下一次谁不小心切到这一页，会看到上一趟那一页的内容。
	var m: Dictionary = Global.help_pre
	Global.help_pre = {}
	_topic = String(m.get("topic", ""))
	_next = String(m.get("next", ""))
	if _next.is_empty():
		push_error("help_pre: 没人告诉我按了开始该去哪儿（Global.help_pre.next 是空的）")
	_build()
	I18n.locale_changed.connect(_on_locale)
	_fade_in()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_skin()
	_layout()


# ================================================================ 搭
func _build() -> void:
	var lay := CanvasLayer.new()
	lay.name = "ui"
	add_child(lay)

	var bg := ColorRect.new()
	bg.name = "bg"
	bg.color = C_BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(bg)

	# 底噪。**紧接着 bg 建** = 画在 bg 上面、下面这些字全部下面（见文件头）。
	TERM_FX.attach(lay, "help")

	_title = Label.new()
	_title.name = "title"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(_title)

	# 标题底下那道横线 —— 把"这是哪一班"和"规矩"分开。
	var rule := ColorRect.new()
	rule.name = "rule"
	rule.color = C_LINE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(rule)
	# 横线上那道流光。**紧跟着横线建**，位置在 `_layout()` 里摆。
	_streak = TERM_FX.attach(lay, "streak")

	for i in MAX_LINE:
		var n := Label.new()
		n.name = "n%d" % i
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lay.add_child(n)
		_nums.append(n)
		var l := Label.new()
		l.name = "l%d" % i
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lay.add_child(l)
		_rows.append(l)

	_btn = Button.new()
	_btn.name = "go"
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.pressed.connect(_go)
	lay.add_child(_btn)

	# 黑幕**建在最后** = 画在最上面。进场从全黑淡出、离场淡回全黑。
	_fade = ColorRect.new()
	_fade.name = "fade"
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_fade)

	_skin()
	_layout()
	get_viewport().size_changed.connect(_layout)


## 填字 + 上色。**行数由 csv 决定**：从 1 数上去，第一个查不到的就收工。
func _skin() -> void:
	var f := I18n.ui_font()
	_face(_title, f, TITLE_SIZE, C_TITLE)
	_title.text = _tr_or("HP_%s_T" % _topic, _topic)
	for i in MAX_LINE:
		var key := "HP_%s_%d" % [_topic, i + 1]
		var txt := _tr_or(key, "")
		_rows[i].visible = not txt.is_empty()
		_nums[i].visible = _rows[i].visible
		_rows[i].text = txt
		_nums[i].text = "%d" % (i + 1)
		_face(_rows[i], f, BODY_SIZE, C_BODY)
		_face(_nums[i], f, BODY_SIZE, C_DIM)
	_skin_btn(f)


## `tr()` 查不到会把 key 原样返回 —— 拿它当"没这一条"的信号。
func _tr_or(key: String, fallback: String) -> String:
	var t := tr(key)
	return fallback if t == key else t


func _face(l: Label, f: Font, base: int, col: Color) -> void:
	if f == null:
		l.remove_theme_font_override("font")
	else:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", I18n.ui_font_size(base))
	l.add_theme_color_override("font_color", col)


func _skin_btn(f: Font) -> void:
	if f == null:
		_btn.remove_theme_font_override("font")
	else:
		_btn.add_theme_font_override("font", f)
	_btn.add_theme_font_size_override("font_size", I18n.ui_font_size(BTN_TEXT))
	_btn.text = _tr_or("HP_GO", "START")
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_BTN_BG
	sb.border_color = Color(C_BTN.r, C_BTN.g, C_BTN.b, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	var on := sb.duplicate() as StyleBoxFlat
	on.bg_color = Color(0.10, 0.20, 0.20, 0.9)
	on.border_color = C_BTN
	on.set_border_width_all(3)
	_btn.add_theme_stylebox_override("normal", sb)
	_btn.add_theme_stylebox_override("hover", on)
	_btn.add_theme_stylebox_override("pressed", on)
	_btn.add_theme_stylebox_override("focus", sb)
	_btn.add_theme_color_override("font_color", C_BTN)
	_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))


## 按视口现算位置。**不写死 2560x1600** —— 窗口能改大小。
func _layout() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var s := vp.get_visible_rect().size
	var w := s.x - PAD_X * 2.0
	_title.position = Vector2(PAD_X, TITLE_Y)
	_title.size = Vector2(w, 80.0)
	var rule := get_node_or_null(^"ui/rule") as ColorRect
	if rule != null:
		rule.position = Vector2(PAD_X, TITLE_Y + 96.0)
		rule.size = Vector2(w, 2.0)
		# 流光骑在横线上、上下各多出一点（STREAK_H 比线粗，见那条常量）
		if _streak != null:
			_streak.position = Vector2(PAD_X,
					rule.position.y + 1.0 - STREAK_H * 0.5)
			_streak.size = Vector2(w, STREAK_H)
	for i in MAX_LINE:
		var y := BODY_TOP + ROW_H * float(i)
		_nums[i].position = Vector2(PAD_X, y)
		_nums[i].size = Vector2(DOT_W - 22.0, ROW_H)
		_rows[i].position = Vector2(PAD_X + DOT_W, y)
		_rows[i].size = Vector2(w - DOT_W, ROW_H)
	_btn.size = BTN_SIZE
	_btn.position = Vector2((s.x - BTN_SIZE.x) * 0.5, s.y - BTN_BOTTOM)


# ================================================================ 进 / 出
func _fade_in() -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)


## 按了开始：淡黑，**黑透了才切**。
##
## 没黑透就切，看到的是"闪一下"—— 而这一页的下一站是一个又暗又满的场景，
## 那一闪特别刺眼。（同 `walk._leave_to` / `start._leave` 的理由。）
func _go() -> void:
	if _leaving or _next.is_empty():
		return
	_leaving = true
	_btn.disabled = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(_next)
