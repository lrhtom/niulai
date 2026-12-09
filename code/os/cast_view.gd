extends Control

## 角色表 —— **一页一只**（用户令 2026-09-08：「角色表 全部使用全身图 +
## 简介 + 对策 并且有跳杀演示 以及带不带跳杀声音的勾选框」）
##
## 挂在浏览器右半边，跟正文那一摞、三本图集、制作名单轮流显示
## （同 `gallery_view.gd` 的挂法：宿主设 `bus`、调 `build()` / `refresh_lang()`）。
##
## ## 文案一个字都不是新写的
##
## 名字、威胁、看哪、怎么防、失手 —— 全部读 `code/help_book.gd`，
## 也就是**帮助手册那九页用的同一批 key**。start.gd 那边自己写着
## 「同一个角色名在两屏出现，两份译文迟早会走偏」，抄一份过来正好是
## 它警告的那件事。所以那张表从 start.gd 搬进了 help_book.gd，两边都读它。
##
## ## 没解锁的只显示一个问号
##
## 用户令：「没解锁的显示？即可」。牛来爸 / 升级牛来 / agent 牛来三只要在
## 商店买了才算解锁（`help_book.CAST` 的 `lock` 就是存档里那个旗标名，
## 跟自定义夜那张 `LOCKED` 表是同一套判定）。锁着的时候：
## 立绘换成一个大问号、名字和每一行说明都是 `?`（`CN_LOCKED`）、
## 跳杀演示按钮变灰。**页数照旧占一格** —— 藏起来的话玩家根本不知道
## 还有三只没解锁。
##
## ## 跳杀演示
##
## 播的就是游戏里那张雪碧图（4x4 / 16 帧 / 24fps / 单帧 1280x800 x2 =
## 视口原尺寸），一帧不差。声音走 `Global.play_jumpscare_sfx(key, true)` ——
## 素材跟真跳杀是同一条，但**第二个参数 `parallel` 是 true**：
## 演示是一只一只点着看的，上一只那声还没响完不该把这一只憋掉
## （用户令 2026-09-09「跳杀展示的声音应该是并行的」）。正片那边仍然是
## 独占的一个播放器 —— 两只同时抓到人只该响一声。
##
## **勾选框记在存档里**（`js_sound`）：这东西是"我受不受得了这一声"，
## 不该每开一次窗就退回默认开。默认是开的 —— 演示的意义有一半在那一声上。
##
## 演示那一层是 `CanvasLayer`（layer 250）**挂在自己身上**：
## CanvasLayer 画在屏幕空间，不吃父控件的裁剪，所以能盖满整个桌面；
## 而挂在自己身上意味着窗一关它就跟着没了，不会留一层黑幕在桌面上。

const UI := preload("res://code/os/os_ui.gd")
const HB := preload("res://code/help_book.gd")
const IMG_DIR := "res://2d/ui/os/cast/"
const JS_DIR := "res://2d/fx/jumpscare/"
## 最后一帧再定格这么久。跟 cats.gd / mama_caw.gd 的 `JS_HOLD` 同一个数。
const JS_HOLD := 0.40
## 立绘那一栏多宽。720x1200 的原图按高度铺满，这个宽度是给它留的位置。
const ART_W := 420
## 存档里那个"要不要出声"的键。
const SND_KEY := "js_sound"

var bus: Node = null

var _i := 0
var _art: TextureRect
var _q: Label                       ## 锁着时替代立绘的那个大问号
var _name: Label
var _secs: VBoxContainer
var _count: Label
var _prev: Button
var _next: Button
var _demo_btn: Button
var _snd: Button
var _playing := false


func build() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 18)
	add_child(v)

	# ---- 顶上一条：翻页 + 跳杀演示 + 带声音
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	v.add_child(top)
	_prev = _btn(top, "<")
	_prev.pressed.connect(_step.bind(-1))
	_count = Label.new()
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count.custom_minimum_size = Vector2(160, 0)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_count)
	_next = _btn(top, ">")
	_next.pressed.connect(_step.bind(1))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	_demo_btn = _btn(top, "")
	_demo_btn.pressed.connect(_play_demo)
	_snd = _btn(top, "")
	_snd.toggle_mode = true
	_snd.button_pressed = _sound_on()
	_snd.toggled.connect(_on_sound)

	# ---- 下面：左立绘 右说明
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 30)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)

	var art_box := PanelContainer.new()
	art_box.custom_minimum_size = Vector2(ART_W, 0)
	art_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(art_box, 8)
	body.add_child(art_box)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_box.add_child(_art)
	# 锁着的时候顶上去的那个问号。**跟立绘同一个格子**，不另开一栏。
	_q = Label.new()
	_q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	art_box.add_child(_q)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 16)
	body.add_child(right)
	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_name)
	var line := ColorRect.new()
	line.color = UI.C_LO
	line.custom_minimum_size = Vector2(0, 2)
	right.add_child(line)
	var scr := ScrollContainer.new()
	scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scr)
	_secs = VBoxContainer.new()
	_secs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_secs.add_theme_constant_override("separation", 14)
	scr.add_child(_secs)

	refresh_lang()


func _btn(parent: Control, txt: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.row(b, false)
	if txt != "":
		UI.put(b, txt, UI.S_BODY)
	parent.add_child(b)
	return b


# ============================================================================
#  翻页
# ============================================================================
func _step(d: int) -> void:
	# **绕回去**：翻到最后一只再按下一页就回到第一只。8 页而已，
	# 让它到头就卡住只会让人以为按钮坏了。
	_i = wrapi(_i + d, 0, HB.CAST.size())
	refresh_lang()


func _row() -> Dictionary:
	return HB.CAST[clampi(_i, 0, HB.CAST.size() - 1)]


## 这一只解锁了没有。`lock` 空的就是一开始就有。
func _unlocked(r: Dictionary) -> bool:
	var k := String(r.get("lock", ""))
	return k == "" or bool(PlayersData.get_v(k))


func refresh_lang() -> void:
	if _name == null:
		return
	var r := _row()
	var on := _unlocked(r)
	var page: Array = HB.PAGES[int(r["page"])]

	UI.put(_count, "%d / %d" % [_i + 1, HB.CAST.size()], UI.S_BODY)
	UI.tint(_count, UI.C_DIM)
	UI.put(_prev, "<", UI.S_BODY)
	UI.put(_next, ">", UI.S_BODY)
	UI.put(_demo_btn, tr("OS_C_DEMO"), UI.S_BODY)
	UI.put(_snd, tr("OS_C_SOUND"), UI.S_BODY)
	UI.row(_snd, _snd.button_pressed)
	UI.tint(_snd, UI.C_KEY if _snd.button_pressed else UI.C_DIM)

	# ---- 名字。锁着就是一个问号。
	UI.put_fit(_name, tr(String(page[0])) if on else tr("CN_LOCKED"), UI.S_BIG)
	UI.tint(_name, UI.C_KEY)

	# ---- 立绘 / 问号
	var img := IMG_DIR + String(r["img"]) + ".png"
	var has := on and String(r["img"]) != "" and ResourceLoader.exists(img)
	_art.visible = has
	_q.visible = not has
	_art.texture = load(img) if has else null
	if not has:
		# **要大**。这一格有 420x1000，摆一个正文档的问号进去像是没加载出来。
		# 147 = 21 x 7：字号一律填七的倍数（英文那一档），中文那档由
		# `I18n.ui_font_size()` 换算（memory/ui-text-label-i18n）。
		UI.put(_q, tr("CN_LOCKED"), 147)
		UI.tint(_q, UI.C_DIM)

	# ---- 四段说明。锁着的话每段只有一个问号。
	for c in _secs.get_children():
		c.queue_free()
	for sec: Array in page[1]:
		var h := Label.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.put(h, tr(String(sec[0])), UI.S_TINY)
		UI.tint(h, UI.C_DIM)
		_secs.add_child(h)
		for k: String in sec[1]:
			var l := Label.new()
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			UI.put(l, tr(k) if on else tr("CN_LOCKED"), UI.S_BODY)
			UI.tint(l, UI.C_INK)
			_secs.add_child(l)

	# ---- 跳杀演示：锁着的、或者压根没图的（agent 牛来）都点不了
	var js := String(r.get("js", ""))
	_demo_btn.disabled = (not on) or js == "" \
			or not ResourceLoader.exists(JS_DIR + js + ".png")
	UI.tint(_demo_btn, UI.C_DIM if _demo_btn.disabled else UI.C_INK)


# ============================================================================
#  跳杀演示
# ============================================================================
func _sound_on() -> bool:
	var v: Variant = PlayersData.get_v(SND_KEY)
	return true if v == null else bool(v)


func _on_sound(on: bool) -> void:
	PlayersData.set_v(SND_KEY, on)
	UI.row(_snd, on)
	UI.tint(_snd, UI.C_KEY if on else UI.C_DIM)


func _play_demo() -> void:
	if _playing:
		return
	var r := _row()
	var path := JS_DIR + String(r.get("js", "")) + ".png"
	if not ResourceLoader.exists(path):
		return
	_playing = true
	var lay := CanvasLayer.new()
	lay.name = "demo"
	lay.layer = 250
	add_child(lay)
	# 黑幕：既是背景（跳杀图只有玩偶没有背景），也把这一秒的点击全吃掉。
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 1)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	lay.add_child(back)

	var spr := Sprite2D.new()
	spr.texture = load(path)
	spr.hframes = HB.JS_COLS
	spr.vframes = HB.JS_ROWS
	spr.centered = true
	spr.position = get_viewport_rect().size * 0.5
	# 单帧 1280x800 x2 = 2560x1600 = 视口基准分辨率，**不拉伸**。
	spr.scale = Vector2(2, 2)
	spr.frame = 0
	lay.add_child(spr)

	if _sound_on():
		# **并行**（用户令 2026-09-09）：一只一只点着看的时候，
		# 上一只那声还没响完不该把这一只憋掉 —— 牛来那条 4.33 秒，
		# 而画面只有 1.07 秒，不并行的话连点两只第二只是哑的。
		Global.play_jumpscare_sfx(String(r.get("sfx", "")), true)

	# 一帧一个 create_timer，**不按游戏帧走** —— 跟真跳杀同一个理由：
	# 音效要跟画面对齐，掉帧时宁可整段变慢也不许跳帧。
	for i in HB.JS_FRAMES:
		if not is_instance_valid(spr):
			break
		spr.frame = i
		await get_tree().create_timer(1.0 / HB.JS_FPS).timeout
		if not is_inside_tree():
			return
	await get_tree().create_timer(JS_HOLD).timeout
	if is_instance_valid(lay):
		lay.queue_free()
	_playing = false
