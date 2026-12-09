extends CanvasLayer

## 结局那几屏的**打字机字幕** —— 一句一句打出来，点一下翻下一句
##
## 用户令 2026-09-09（两个结局都是这一条）：
##
##     「每一句文字是打字机特效 + 点击显示下一句」
##
## 用法（两屏一模一样）：
##
##     const TYPER := preload("res://code/ending/typer.gd")
##     var ty: CanvasLayer = TYPER.new()
##     add_child(ty)
##     ty.finished.connect(_on_done)
##     ty.play(["END_BOSS_01", "END_BOSS_02", …])
##
## ## 一次只显示一句
##
## 不往上堆。这两屏的底是**黑的**（一屏是警灯，一屏是爆炸后的黑），
## 堆成一列日志会让画面重心一直往上跑，而且第八句时前七句还亮着，
## 玩家不知道该看哪一行。一句一句换，注意力永远在同一个位置。
##
## ## 点一下有两种意思
##
##   · 还在打字   -> **立刻打完这一句**（不跳过）
##   · 打完了     -> 下一句
##
## 这是文字冒险游戏的通用手感。少了前一种的话，读得快的人只能干等；
## 而"点一下就跳过整句"会让手快的人错过内容。
##
## ## 字幕自己吃鼠标
##
## 底下那层 `scrim` 是 `MOUSE_FILTER_STOP` 的全屏 Control ——
## 这两屏除了「继续」之外没有别的可点的东西，让点击穿下去只会点到
## 场景里的装饰。它同时也是"点哪儿都算"的实现。

signal finished                     ## 最后一句也翻完了
## 翻到第 `i` 句（0 起）的那一刻。**宿主屏按句子排画面用**：
## 老板结局第三句换成警戒带拉上、第五句切 CEO 办公室 —— 字幕是点着翻的，
## 什么时候到那一句只有这儿知道，按秒数排一定对不上。
signal line_started(i: int)

## 每秒打几个字。
##
## 32 是**按中文那一档定的**：一句 30 字的中文差不多 1 秒打完，
## 读起来跟人念的速度接近。英文一句 120 个字符会到 3.7 秒 ——
## 长了点，但英文本来就是一个字符一个字符地读，而且**点一下就打完**，
## 嫌慢的人不用等。
const CPS := 32.0

## 字号（英文档）。**必须是 7 的倍数** —— 两套字都是点阵字，
## 非整数倍缩放会糊（理由见 code/note.gd 的 FONT_SIZE 那段）。
## 42 -> 中文 72，两边都是原生倍数。
const SZ := 42
const SZ_HINT := 21

## 一行最宽占屏幕多少。0.72 是给 2560 宽留出 1843 px ——
## 再宽的话眼睛从行尾扫回行首要跨太远，长句子会读丢行。
const W_RATIO := 0.72
## 字幕块的**垂直位置**（占屏幕高的比例）。0.62 = 略低于中线：
## 上面那一半留给画面（警灯扫过去、爆炸之后的火光）。
const Y_RATIO := 0.62

## 「点击继续」离屏幕**底边**多远（像素）。
##
## 用户令 2026-09-09：「点击继续的字放最下面」。所以它**不跟着字幕走**，
## 而是钉在屏幕底部 —— 位置固定的好处是：句子长短不一（一行到三行），
## 跟在字幕后面的话它每翻一句就跳一次，眼睛要重新找它在哪儿。
const HINT_BOTTOM := 86.0

const C_INK := Color(0.90, 0.93, 0.96)
## 「点击继续」那一行。**不是灰的** —— 它钉在屏幕最下面（HINT_BOTTOM），
## 而自爆那一屏的火光正好从底下烧上来，灰字压在亮橙上完全读不出来
## （2026-09-09 截图量出来的）。描边比正文还厚一档，两种底都吃得住。
const C_DIM := Color(0.88, 0.90, 0.93)

## 一句打完到「点击继续」浮出来之间停多久。**要有这一下** ——
## 提示跟着最后一个字同时出现的话，会读成句子的一部分。
const HINT_DELAY := 0.35

## 字幕块现在摆在多高（占屏幕高的比例）。默认 `Y_RATIO`；宿主屏可以中途挪
## （`set_y_ratio`）—— 老板结局换到 CEO 办公室之后，0.62 那一行正好压在桌上那块
## 铭牌上，字幕得挪到画面顶上那片暗墙上去。
var y_ratio := Y_RATIO
var _keys := PackedStringArray()
var _i := -1
var _typing := false
var _shown := 0.0                   ## 这一句已经打出来几个字（浮点，好算速度）
var _hint_t := 0.0

var _scrim: ColorRect
var _lbl: Label
var _hint: Label


func _ready() -> void:
	# 96：压在结局那一屏的画面（警灯 / 余烬）之上，但**低于黑幕**（sfx 那套是
	# 80/90，见 code/scene_fade.gd）。字幕不该盖住淡入淡出。
	layer = 96
	_scrim = ColorRect.new()
	_scrim.name = "scrim"
	_scrim.color = Color(0, 0, 0, 0)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.gui_input.connect(_on_click)
	add_child(_scrim)

	_lbl = Label.new()
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# 黑底上的白字**要描边**：警灯扫过去的时候底不是纯黑，
	# 蓝红那两下正好会把细笔画吃掉。
	_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_lbl.add_theme_constant_override("outline_size", 8)
	_scrim.add_child(_lbl)

	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_hint.add_theme_constant_override("outline_size", 9)
	_scrim.add_child(_hint)

	get_viewport().size_changed.connect(_layout)
	I18n.locale_changed.connect(_on_locale)
	set_process(false)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 开演。`keys` 是**翻译 key**，不是文案 —— 结局的字也要双语
## （memory/ui-text-label-i18n）。
func play(keys: PackedStringArray) -> void:
	_keys = keys
	_i = -1
	_next()


## 把字幕挪到 `r`（占屏幕高的比例）。当场重排，这一句正在打的字不受影响。
func set_y_ratio(r: float) -> void:
	y_ratio = r
	_layout()


## 有几句。给探针数用。
func line_count() -> int:
	return _keys.size()


## 现在演到第几句（0 起）。
func at() -> int:
	return _i


func _on_locale(_code: String) -> void:
	_face()
	_layout()


## 换到下一句；没有下一句就收工。
func _next() -> void:
	_i += 1
	if _i >= _keys.size():
		set_process(false)
		_typing = false
		# **翻完最后一句就别再吃点击了。**
		#
		# `_scrim` 是一块全屏的 MOUSE_FILTER_STOP，它存在的意义是"点哪儿都算
		# 翻页"。可翻完之后已经没有页可翻了，它还挂在那儿的唯一效果就是
		# **把宿主屏后面放上来的东西全挡住** —— 失踪结局那一屏的「主菜单」
		# 键就是这么按不动的（2026-09-09 用户报「回主菜单是可以按下的」）。
		#
		# 另外两个结局没露馅，是因为它们在 `finished` 里立刻切场景，
		# 屏上根本没有第二个能点的东西。
		#
		# 提示语一起收：字都翻完了还写着"点击继续"是在骗人。
		_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint.visible = false
		finished.emit()
		return
	_lbl.text = tr(String(_keys[_i]))
	_shown = 0.0
	_hint_t = 0.0
	_typing = true
	_lbl.visible_characters = 0
	_hint.modulate.a = 0.0
	_face()
	_layout()
	set_process(true)
	line_started.emit(_i)


func _face() -> void:
	# **不给 max_w**：这两个 Label 是自己折行的（AUTOWRAP），
	# 按宽度降字号那套是给单行控件用的，在这儿会把字缩得莫名其妙的小。
	I18n.apply_font(_lbl, SZ)
	I18n.apply_font(_hint, SZ_HINT)
	_lbl.add_theme_color_override("font_color", C_INK)
	_hint.add_theme_color_override("font_color", C_DIM)
	_hint.text = tr("END_NEXT")


func _layout() -> void:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var w := vp.x * W_RATIO
	_lbl.size = Vector2(w, 0)
	_lbl.position = Vector2((vp.x - w) * 0.5, vp.y * y_ratio)
	# 高度交给引擎算（折了几行只有它知道），算完才好把提示放在下面。
	_lbl.reset_size()
	_lbl.size.x = w
	_hint.size = Vector2(w, 0)
	_hint.reset_size()
	_hint.size.x = w
	# **钉在屏幕最下面**，不跟着字幕走（见 HINT_BOTTOM）。
	_hint.position = Vector2((vp.x - w) * 0.5,
			vp.y - HINT_BOTTOM - _hint.size.y)


func _process(delta: float) -> void:
	if _typing:
		_shown += CPS * delta
		var total := _lbl.text.length()
		_lbl.visible_characters = mini(int(_shown), total)
		if _lbl.visible_characters >= total:
			_typing = false
			_hint_t = 0.0
		# 打字过程中版面可能因为**换行数变化**而抖 —— 不会：
		# `text` 一次就设满了，折行在第一帧就定死，只是"看得见几个字"在变。
		return
	# 打完了：提示淡进来。
	_hint_t += delta
	if _hint_t >= HINT_DELAY:
		_hint.modulate.a = minf(1.0, _hint.modulate.a + delta * 3.0)


func _on_click(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_scrim.accept_event()
	if _typing:
		# 还在打 -> 立刻打完这一句（**不跳过**，见文件头）
		_shown = float(_lbl.text.length())
		_lbl.visible_characters = -1
		_typing = false
		_hint_t = 0.0
		return
	if _i < 0:
		return
	_next()
