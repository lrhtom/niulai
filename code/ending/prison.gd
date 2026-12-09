extends Node2D

## 牢房 —— `ending/prison.tscn` 的根
##
## 用户令 2026-09-09：
##
##     「然后渲染监狱 3d 场景 如果角色进监狱那么这个存档只能是在监狱」
##
## 两条路进得来：
##
##   1. 自爆结局演完（`code/ending/boom_end.gd` 的 `back`）；
##   2. **以后每一次从主菜单选到这个号**（`gate.gd` 查 `PlayersData.jailed()`）。
##
## 所以这一屏要经得起反复进来 —— 它不是一段过场，是那个存档剩下的全部内容。
##
## ## 底图是渲出来的 3D
##
## `2d/ending/cell.png`，2560x1600，**跟视口一样大，1:1 不缩放**
## （同 you_win / game_over 那两屏的做法）。管线在
## `art/script/build_ending.py` 的 `build_cell()`。
##
## ## 这一屏**没有打字机**
##
## 打字机是给"演一遍就过去"的东西用的（两个结局）。这一屏每次开游戏
## 都会看见，一句一句点过去会变成每次都要做的杂活。所以字是**印在那儿**的，
## 看一眼就知道，不看也不挡路。
##
## ## 这一屏是**动的**（用户令 2026-09-12「全加」）
##
## 走廊灯管偶尔闪一串、出口牌慢慢脉动、高窗月光像有云飘过、光柱里有灰尘在飘，
## 隔半分来钟还有个警卫的剪影从门口走过去。全在 `code/ending/prison_anim.gd`，
## 那个节点塞在底图**上面**、压暗的黑底 `scrim` **下面** —— 动的是照片，不是字。
##
## 正因为这一屏要反复进来（上面那一条），一张纹丝不动的图看第二遍就读成"卡住了"。
##
## 图层没做好 / 没导入的话那个节点整个不建，这一屏原样静着，不会露怪图。
##
## ## 两颗键：贿赂 / 回主菜单
##
## 用户令 2026-09-12：「监狱场景添加一个按钮 贿赂 点击后会花费全部的钱财
## 然后解除封禁」「出狱的时候有监狱门打开动画+声音 然后黑幕淡入 之后到start场景」。
##
##     贿赂看守（-N 元）   花光身上所有的钱 -> 解除封禁 -> 开门那 1.6 秒 + 那一声
##                         -> 黑幕淡入 -> `start.tscn`（电梯厅）
##     主菜单              换号
##
## **键面上印着要花多少钱**（`PRISON_BRIBE` 带一个 %d）—— 一颗"花光你所有钱"
## 的键不能不告诉人花多少。
##
## **没钱也放人**：判据里没有「钱 > 0」。蹲着监狱挣不到一分钱，要求有钱的话，
## 炸完楼刚好花光的号就永远卡死了，而这颗键存在的意义正是给它出路
## （理由写在 `PlayersData.bribe_out()` 上）。
##
## 原来这一屏只有一颗「主菜单」，文件头那会儿写着「**不做「继续游戏」** ——
## 这个号已经没有游戏可继续了」。贿赂这条令把那句话作废了：现在**真的有**
## 一条路出去，而且它花钱、有代价，不是一颗灰键。

const ANIM := preload("res://code/ending/prison_anim.gd")
const END := preload("res://code/endings.gd")
## 出狱之后去哪 —— **电梯厅，不是主菜单**（用户令「之后到start场景」）。
## 跟 `gate.gd` 的 `GAME_SCENE` 是同一个场景
const OUT_SCENE := "res://start.tscn"
## 牢门那一声。**用户 2026-09-12 给的素材**（`jail_open.mp3`，原件一个字节没动）——
## 我原来拼的那一条（`art/script/gen_cell_door_sfx.py`：锁栓 + 合成的金属呻吟 + 撞限位）
## 被它换掉了，那个脚本还留着当备份，见 audio/SOURCES.md。
const S_DOOR := preload("res://audio/sfx/cell_door_open.mp3")
## 播多少 dB。**不是随手挑的**：那条素材峰值 -9.2 dBFS，而全作音效的天花板是
## **effective 峰值 -13 dBFS**（= 文件峰值 + 这个数，见 art/script/quiet_sfx.py 文件头），
## 所以差 3.8 dB 由这儿补上。
##
## **为什么在这儿补、不去改文件**：mp3 是有损的，重编码一次就多一次代际损失，
## 而 `quiet_sfx.py` 自己的规矩就是"不到 3 dB 不值得重编码"。这条正好差 3.8，
## 压在边界上 —— 用 volume_db 补等于零损失，而且 quiet_sfx 下次扫过来算出
## effective 正好 -13.0，不会再来动它。
const S_DOOR_DB := -3.8
## 门开完之后再停多久才开始淡黑。**要留一下** —— 门"咣"一声到位那一刻
## 立刻转黑，读起来像被打断，不像走出去
const HOLD := 0.65
const SCENE_FADE := preload("res://code/scene_fade.gd")
const BG_PATH := "res://2d/ending/cell.png"

## 底图的原始尺寸。**图换了这儿要跟着改** —— 按它算缩放，
## 换成别的尺寸而不改这儿的话，图会按错的倍数铺，边上露黑。
const BG_SIZE := Vector2(2560, 1600)

const SZ_TITLE := 63
const SZ_BODY := 35
const SZ_BTN := 35
const C_TITLE := Color(0.95, 0.55, 0.28)      ## 导视橙，同账号页的 C_WARN
const C_INK := Color(0.86, 0.89, 0.92)
const C_DIM := Color(0.58, 0.62, 0.66)

const FADE_IN := 1.4
const FADE_OUT := 2.0

var _bg: TextureRect
var _panel: ColorRect
var _title: Label
var _lines: Array[Label] = []
var _btn: Button
var _bribe: Button
var _anim: Node2D
var _sfx: AudioStreamPlayer
var _leaving := false


func _ready() -> void:
	var lay := CanvasLayer.new()
	lay.name = "ui"
	add_child(lay)

	_bg = TextureRect.new()
	_bg.name = "cell"
	_bg.texture = load(BG_PATH) as Texture2D
	# **COVER 不是 SCALE**：视口比例跟 2560x1600 不一致时（玩家拉窗口），
	# SCALE 会把牢房拉扁。宁可裁掉一点边，也不能变形。
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_bg)

	# 动态图层：**紧跟在底图后面**，所以画在照片上、压暗的黑底和字下面
	_anim = ANIM.new()
	lay.add_child(_anim)

	# 字压在照片上读不清 —— 底下垫一层半透明的黑（同账号页的 C_DIM_BG）。
	_panel = ColorRect.new()
	_panel.name = "scrim"
	_panel.color = Color(0, 0, 0, 0.62)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(_panel)

	_title = _label(lay, SZ_TITLE, C_TITLE)
	for k: String in END.lines("PRISON_B"):
		var l := _label(lay, SZ_BODY, C_INK)
		l.set_meta(&"key", k)
		_lines.append(l)

	_bribe = Button.new()
	_bribe.name = "bribe"
	_bribe.focus_mode = Control.FOCUS_NONE
	_bribe.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bribe.pressed.connect(_on_bribe)
	lay.add_child(_bribe)

	_btn = Button.new()
	_btn.name = "menu"
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_btn.pressed.connect(_on_menu)
	lay.add_child(_btn)

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx_door"
	_sfx.stream = S_DOOR
	_sfx.volume_db = S_DOOR_DB
	add_child(_sfx)

	get_viewport().size_changed.connect(_layout)
	I18n.locale_changed.connect(_on_locale)
	_face()
	_layout()
	SCENE_FADE.play(self, FADE_IN)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _label(parent: Node, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta(&"sz", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 7)
	parent.add_child(l)
	return l


func _on_locale(_code: String) -> void:
	_face()
	_layout()


func _face() -> void:
	_title.text = tr("PRISON_T")
	I18n.apply_font(_title, SZ_TITLE)
	for l: Label in _lines:
		l.text = tr(String(l.get_meta(&"key")))
		I18n.apply_font(l, SZ_BODY)
	_btn.text = tr("PRISON_MENU")
	I18n.apply_font(_btn, SZ_BTN)
	# 键面上印着这一下要花多少钱 —— 见文件头
	# **带 %d 的翻译要防一手**：ui.csv 改完没跑 `--import` 的话 `tr()` 会把 key
	# 原样吐回来（"PRISON_BRIBE"），那串里没有格式符，`%` 会当场报错 ——
	# 一颗按钮的文案把整屏搞崩不值得
	var bt := tr("PRISON_BRIBE")
	_bribe.text = (bt % PlayersData.money()) if bt.contains("%d") else bt
	I18n.apply_font(_bribe, SZ_BTN)
	for b: Button in [_btn, _bribe]:
		b.add_theme_color_override("font_color", C_DIM)
		b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
		b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	# 贿赂那颗用琥珀 —— 这一屏唯一"能做点什么"的键，跟「主菜单」分开
	_bribe.add_theme_color_override("font_color", C_TITLE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.025, 0.03, 0.72)
	sb.border_color = C_DIM
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 30.0
	sb.content_margin_right = 30.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	var hot := sb.duplicate() as StyleBoxFlat
	hot.bg_color = Color(0.10, 0.12, 0.14, 0.88)
	for b2: Button in [_btn, _bribe]:
		for st: String in ["normal", "focus", "disabled"]:
			b2.add_theme_stylebox_override(st, sb)
		for st2: String in ["hover", "pressed"]:
			b2.add_theme_stylebox_override(st2, hot)


## 版面：**按实测高度往下堆**，不手写 y。
## 中文那一档的行高是 `I18n.ui_font_size()` 换算出来的，字号一改就变
## （账号页那张卡为这条改过两版，见 gate_accounts.CARD_H）。
func _layout() -> void:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	const PAD := 64.0
	const GAP := 14.0
	var x := vp.x * 0.085
	var w := vp.x * 0.52

	var rows: Array[Control] = [_title]
	for l: Label in _lines:
		rows.append(l)
	rows.append(_bribe)
	rows.append(_btn)
	var total := 0.0
	for r: Control in rows:
		r.size = Vector2.ZERO
		r.reset_size()
		total += r.size.y
	total += GAP * float(rows.size() - 1) + 26.0     # 按钮上面多留一点

	var y := vp.y * 0.5 - total * 0.5
	_panel.position = Vector2(x - PAD, y - PAD)
	_panel.size = Vector2(w + PAD * 2.0, total + PAD * 2.0)
	if _anim != null:
		_anim.call(&"fit")
	for i in rows.size():
		var r2: Control = rows[i]
		# 正文和第一颗键之间多留一口气；两颗键之间留小一点
		if r2 == _bribe:
			y += 26.0
		r2.position = Vector2(x, y)
		y += r2.size.y + GAP


func _on_menu() -> void:
	if _leaving:
		return
	_leaving = true
	await SCENE_FADE.play_out(self, FADE_OUT)
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(END.MENU_SCENE)


## 贿赂看守。**顺序不能换**：先动存档，再演。
##
## 存档写在前面，是因为后面要等一秒多（开门 + 停一下 + 淡黑）。那一秒里
## 玩家完全可能 Alt+F4 —— 先写盘的话人已经放出来了，没写的话钱也没花、
## 人也没出来，两种都是自洽的；反过来先演后写，中途退出就是"门开了钱花了
## 但下次进来还在牢里"。
func _on_bribe() -> void:
	if _leaving:
		return
	_leaving = true
	var paid := PlayersData.bribe_out()
	_bribe.disabled = true
	_btn.disabled = true
	print("[prison] 贿赂：交出去 %d 元，解除封禁" % maxi(paid, 0))
	_sfx.play()
	var wait := HOLD
	if _anim != null and bool(_anim.call(&"play_door")):
		wait += float(_anim.call(&"door_sec"))
	else:
		# 那批帧没渲 / 没导入：不演动画也得走完流程，别把玩家卡在牢里
		push_warning("[prison] 没有开门那一段逐帧，直接淡黑出去")
	await get_tree().create_timer(wait).timeout
	if not is_inside_tree():
		return
	await SCENE_FADE.play_out(self, FADE_OUT)
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(OUT_SCENE)
