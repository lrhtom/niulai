extends Node2D

## 挂在 `gate.tscn` 的根上 —— **游戏的主菜单**（牛来科技公司门口）
##
## 三颗菜单**各自盖一层，都不换场景**：
##
##     开始游戏  -> 账号页 `gate_accounts.gd`（layer 20），选定账号后才切场景
##     设置      -> 设置面板 `gate_settings.gd`（layer 22），从左边滑进来
##     退出      -> 「确定辞职退出？」确认框（layer 24），确认才真的关游戏
##
## 用户令 2026-09-08：
##
##   「渲染一个牛来公司门口的场景 png 并且设置为起始场景」
##   「一开始页面是全黑 然后牛来游戏标题在中间淡入出现之后平移到左上角
##     （原话是"标题+版本"，2026-09-08 追加「标题下面不需要版本号」，
##       版本号现在只剩左下角那一个）
##     并且背景也跟着淡出 背景里面是 开始游戏 设置 退出
##     左下角版本号 右下角写 create by lrhtom in 2026」
##   「主页面的摄像头会有 8 字移动效果(标题不要跟着动 只动背景)」
##   「现在这个页面是开始主菜单」
##   「start 里面的退出按钮选择退出到这里」
##
## 底图 `2d/gate/gate.png` 由 `art/script/build_gate.py` 渲，2880x1800。
##
## ## 开场那四拍
##
##     0.00              1.30        1.85              3.25        3.95
##     |---- 标题淡入 ---->|-- 停 --->|--- 标题移到左上 -->|- 菜单淡入 ->|
##     |<-------- 全黑 ------------->|<---- 黑幕淡出 ---->|
##
## **标题必须画在黑幕上面**，不然前两拍它是看不见的 —— 靠 CanvasLayer 的
## layer 分：`veil`(5) < `ui`(10)。菜单跟标题同层，但那会儿 alpha 还是 0。
##
## ## 只有背景走 8 字，界面一动不动
##
## 用户令写得很死：「标题不要跟着动 只动背景」。所以飘移**加在 `bg` 这个
## Sprite2D 的 position 上**，不是加在相机上 —— 这一屏根本没有 Camera2D。
## 界面全在 CanvasLayer 里，本来就不吃世界坐标，怎么飘都不会跟着动。
##
## （2F 那批全景屋的 8 字是写在 `Camera2D.offset` 上的，那边界面也在
##   CanvasLayer 上，是同一个道理。两处的曲线一样：横一个周期、纵两个。）
##
## 背景上还叠了**第二层位移：轻微跟着鼠标**（用户令 2026-09-08，
## 见 `MOUSE_X`）。它跟 8 字是相加的，界面同样一动不动。
##
## ## 背景要**比视口大一圈**，那一圈是给飘移的
##
## `_fit_bg()` 先按"铺满"算缩放（长短边取大的那个比值），再乘一个
## `OVERSCAN`。只按铺满算的话画面正好等于视口，一飘就露边。
## 底图渲成 2880x1800（视口基准的 1.125 倍）是为了**放大之后仍然够清晰**，
## 不是为了给飘移留边 —— 那两件事分别由 OVERSCAN 和分辨率负责。

const BG_PATH := "res://2d/gate/gate.png"
## 底图上会动的那几件（窗灯 / 招牌 / 车 / 呼吸光），见 code/gate_anim.gd
const ANIM := preload("res://code/gate_anim.gd")

## 铺满之后再放大多少。0.04 = 四周各多出视口的 2%（2560 宽时是 51 px），
## 兜得住下面那个 26 px 的横向飘移还有富余。
const OVERSCAN := 1.04

## 8 字飘移。**比 2F 那边（16/8）大一档**：那边是"站在屋里的呼吸"，
## 这里是菜单底图，动得太小就等于没动。横纵**必须 2:1** ——
## 8 字是 sin(t) 配 sin(2t)，幅度等大画出来是个立着的窄 8，像在点头。
const IDLE_X := 26.0
const IDLE_Y := 13.0
## 走完一个 8 字要多久（秒）。比 2F 的 5 秒慢 —— 菜单没人催，慢一点更从容。
const IDLE_PERIOD := 8.0

## ## 背景**轻微跟着鼠标**（用户令 2026-09-08）
##
##   「背景页面会轻微跟随鼠标（如果鼠标在很边界」
##
## 鼠标在画面正中时不动，越往边上推得越多，顶到屏幕边缘时到满量。
## 这是叠在 8 字飘移**上面**的第二层位移，两者相加。
##
## **方向是反的**（`-`）：鼠标往右，背景往左 —— 那是"往右边看过去"的读法，
## 跟视差窗口一个道理。同号的话画面会跟着手跑，读作"图被拖着走"。
##
## 幅度只比 8 字大一点点（38 / 19，8 字是 26 / 13）。加起来最大 64 / 32，
## 仍然远小于 OVERSCAN 留出的余量（2560 宽时四周各 51 px）——
## **改大这两个数之前先回头看 OVERSCAN**，超了就会露边，
## 而且只在鼠标顶到角上时露，平时测不出来。
const MOUSE_X := 38.0
const MOUSE_Y := 19.0
## 跟手的平滑（秒）。**不能是 0** —— 直接把鼠标位置赋上去，画面会随着
## 手的抖动一起抖；而且鼠标事件本来就是一顿一顿的。0.35 读起来是
## "画面慢慢荡过去"，不是"粘在光标上"。
const MOUSE_EASE := 0.35

## 离场淡黑用多久（秒）。**比开场那几拍短** —— 走的时候没人想等，
## 而对面 `start.tscn` 一进去还有三秒淡入（`start.gd` 的 `fade.black_out(3.0)`），
## 两头加起来已经够长了。
const FADE_OUT := 0.6

## 开场四拍的时长（秒），见文件头那张时间轴。
const T_FADE_IN := 1.30
const T_HOLD := 0.55
const T_MOVE := 1.40
const T_MENU := 0.70

## 字号基准，填的一律是**英文那一档**（term5x7 的尺度），
## 中文档由 `I18n.ui_font_size()` 换算（memory/ui-text-label-i18n）。
const SZ_TITLE := 112
const SZ_MENU := 56
const SZ_CORNER := 35

## 标题落位之后离屏幕左上角多远（视口像素）。
const TITLE_PAD := Vector2(130.0, 96.0)
## 菜单第一行离标题块底下多远，以及行距。
const MENU_TOP := 86.0
const MENU_GAP := 30.0
## 四角文字离边多远。
const CORNER_PAD := Vector2(120.0, 84.0)

## 右下角那行署名（用户令逐字给的）。
##
## **不进 i18n/ui.csv、不走 tr()**：这是作者签名，中英文界面下印的是同一行字
## （同 `dream_floor.CLOCK_AM` 那两个字母的处理）。进翻译表只会多一行
## 两边一模一样的条目。
##
## 全是 term5x7 画得出的字符（空格 + 小写 + 数字）—— 那套字有 a-z 和 0-9，
## 但**没有逗号、没有叹号**（memory/i18n-glyph-check），所以这行只能这么写。
const CREDIT := "create by lrhtom in 2026"

## 三颗菜单项：i18n key -> 按下去干什么。
## **顺序就是屏幕上的顺序**，改这张表就改了菜单。
const ITEMS: Array = [
	{"key": "MENU_PLAY", "act": "play"},
	# 「设置 / 语言」（用户令 2026-09-08「主页的 setting 改为 setting/language」）。
	# 文案改在 `i18n/ui.csv` 的 `MENU_SETTINGS` 那一行，不在这儿写死 ——
	# 这个 key **现在只有主菜单这一处在用**（start 里那块设置牌子已经删了），
	# 所以直接改那一行最省事，不用另起一个 key。
	# 滑进来那块面板的标题仍然是 `SET_TITLE`（「设置」），是两个不同的 key。
	{"key": "MENU_SETTINGS", "act": "settings"},
	{"key": "MENU_QUIT", "act": "quit"},
]

## 选好账号之后进哪儿 —— 电梯大厅（原来的 start.tscn）。
const GAME_SCENE := "res://start.tscn"
const LOADER := preload("res://code/scene_loader.gd")

## 进存档那一声（用户令 2026-09-11「当玩家进入存档的时候 使用音频 os_close.mp3」）。
## 跟牛来 OS 关机是同一条素材、同一个音量（`os_desktop.OS_CLOSE_DB`），
## 那边用户已经听过了；原件峰值 -15.3 dBFS，本来就在 -13 那条线底下，不用再压。
##
## **走 `Global.play_oneshot()`**：这条 3.34 秒，而这边淡黑 0.6 秒就换场景了，
## 挂在这一屏上会被掐掉五分之四。Global 是 autoload，不随场景释放，
## 尾巴会一直响进大厅（或牢房）那三秒淡入里。
const S_ENTER := preload("res://audio/ui/os_close.mp3")
const ENTER_DB := 0.0

## 结局表。**蹲监狱的号进不去 GAME_SCENE**，改进牢房那一屏
## （用户令 2026-09-09：「如果角色进监狱那么这个存档只能是在监狱」）。
const END := preload("res://code/endings.gd")

const ACCOUNTS := preload("res://code/gate_accounts.gd")
## 设置**不再是一个场景**（用户令 2026-09-08「设置页面也不再需要
## 改为点击设置后左滑进入」）。老的 `settings.tscn` / `code/settings.gd`
## 从那天起就没有任何入口，2026-09-12 按用户令「清除开发残留」删掉了 ——
## 别再照着它写第二套设置界面，这一份（左滑那一层）是唯一的一份。
const SETTINGS := preload("res://code/gate_settings.gd")

## 菜单文字的颜色。底图那一块是暗的（实测均值 19/255），所以字要亮、
## 而且要带投影 —— 描边对 term5x7 这种点阵字是不生效的（没有轮廓可以扩），
## 只有投影两种字体都吃（同 home.gd 的处理）。
const C_TEXT := Color(0.90, 0.93, 0.96)
const C_DIM := Color(0.62, 0.66, 0.70)
## 悬停时换成导视青蓝 —— 全作的强调色，招牌上那块也是它。
const C_HOT := Color(0.42, 0.86, 0.95)

var _bg: Sprite2D
var _veil: ColorRect                ## 开场那块黑幕（layer 5，**在标题底下**）
## 换场景专用的黑幕（layer 30，**在所有面板之上**）。
##
## **不能复用 `_veil`**：那一块的 layer 是 5，比账号页(20)、设置(22)、
## 确认框(24) 都低 —— 拿它淡黑的话，黑幕在账号页**底下**铺开，
## 屏幕上看到的是"卡片还在，背景黑了"，然后场景硬切。
## 用户令 2026-09-08「选择完存档后有淡入淡出效果」要的就是这一下。
var _trans: ColorRect
var _root: Control                  ## ui 层里那个铺满全屏的容器
var _title_box: Control             ## 标题那一块，整块一起平移
var _title_lb: Label
var _menu_box: Control
var _btns: Array[Button] = []
var _ver_lb: Label
var _credit_lb: Label
var _acc: Node = null               ## 账号页（开始游戏时才建）
var _set: Node = null               ## 设置面板（点设置时才建）
var _quit_ask: Node = null          ## 「确定辞职退出？」那个框

var _idle_t := 0.0
var _intro_done := false
## 鼠标那一路的当前位移（像素），朝目标平滑逼近。见 MOUSE_X 那段。
var _mouse_off := Vector2.ZERO


func _ready() -> void:
	# 鼠标**无条件放开**。从 start.tscn 那边过来时 roam.gd 是 CAPTURED 的，
	# 而 `Input.mouse_mode` 挂在 DisplayServer 上、换场景不重置 ——
	# 不放的话这一屏三颗按钮一个都点不着，症状跟"按钮坏了"一模一样
	# （同 home.gd / staff 那几屏开头那一句）。
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_bg()
	_build_ui()
	_build_veil()
	_build_trans()
	I18n.locale_changed.connect(_on_locale)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_intro()


func _exit_tree() -> void:
	# **必须断开** —— I18n 是 autoload，活得比这个场景久；不断的话下次切语言
	# 就是 "Attempt to call function on a previously freed instance"
	# （memory/ui-text-label-i18n）。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


# ================================================================ 搭
func _build_bg() -> void:
	_bg = Sprite2D.new()
	_bg.name = "bg"
	_bg.centered = true
	# 图还没渲出来的时候不崩，只是没有底图 —— 菜单照样能用。
	if ResourceLoader.exists(BG_PATH):
		_bg.texture = load(BG_PATH) as Texture2D
	else:
		push_warning("gate: 没有 %s —— 先跑 build_gate.py + post_gate.py" % BG_PATH)
	add_child(_bg)
	# ---- 底图上那几件会动的东西（用户令 2026-09-08「背景 3d 渲染为动态」）
	#
	# **挂在 `_bg` 底下**：8 字飘移和跟随鼠标都写在 `_bg.position` 上，
	# 子节点白继承，一行同步代码都不用写。挂在根上就得每帧把两层位移
	# 抄一遍，抄漏一处图层就在底图上滑。
	var anim: Node2D = ANIM.new()
	anim.name = "anim"
	_bg.add_child(anim)
	anim.call("boot")


func _build_veil() -> void:
	# 黑幕的 layer 比 ui 小 = 画在界面**底下**，所以标题在全黑那两拍里看得见。
	var lay := CanvasLayer.new()
	lay.name = "veil"
	lay.layer = 5
	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 1)
	# 开场那三秒把鼠标吃掉：这会儿点什么都不该有反应。淡完放回 IGNORE。
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_veil)
	add_child(lay)


## 换场景用的黑幕。理由见 `_trans` 那段。
##
## 平时 `visible = false` —— 一个铺满屏幕的 Control 就算 alpha 是 0，
## 只要 `mouse_filter` 不是 IGNORE 就照样吃鼠标；这里干脆整块藏起来，
## 要用的时候才拿出来，不可能误挡。
func _build_trans() -> void:
	var lay := CanvasLayer.new()
	lay.name = "trans"
	lay.layer = 30
	_trans = ColorRect.new()
	_trans.color = Color(0, 0, 0, 0)
	_trans.mouse_filter = Control.MOUSE_FILTER_STOP
	_trans.set_anchors_preset(Control.PRESET_FULL_RECT)
	_trans.visible = false
	lay.add_child(_trans)
	add_child(lay)


func _build_ui() -> void:
	var lay := CanvasLayer.new()
	lay.name = "ui"
	lay.layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(_root)
	add_child(lay)

	# ---- 标题块：**整块一起平移**（居中 -> 左上角）
	_title_box = Control.new()
	_title_box.name = "title"
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.modulate.a = 0.0
	_root.add_child(_title_box)
	# 标题块里**只有标题一行**。版本号只留左下角那个
	# （用户令 2026-09-08：「标题下面不需要版本号」）。
	_title_lb = _mk_label(_title_box, "", SZ_TITLE, C_TEXT)

	# ---- 三颗菜单
	_menu_box = Control.new()
	_menu_box.name = "menu"
	_menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_box.modulate.a = 0.0
	_root.add_child(_menu_box)
	for it: Dictionary in ITEMS:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta(&"key", String(it["key"]))
		b.set_meta(&"act", String(it["act"]))
		b.pressed.connect(_on_item.bind(String(it["act"])))
		_menu_box.add_child(b)
		_btns.append(b)

	# ---- 左下版本 / 右下署名
	_ver_lb = _mk_label(_root, "", SZ_CORNER, C_DIM)
	_credit_lb = _mk_label(_root, CREDIT, SZ_CORNER, C_DIM)
	_ver_lb.modulate.a = 0.0
	_credit_lb.modulate.a = 0.0

	_refresh()


func _mk_label(parent: Node, txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta(&"sz", sz)
	l.add_theme_color_override("font_color", col)
	# 投影不描边：`outline_size` 对 term5x7 这种点阵字不生效（没有轮廓可扩），
	# 而这一屏中英文各用一套字，只有投影两边都吃。同 home.gd。
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.78))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_outline_size", 6)
	parent.add_child(l)
	return l


# ================================================================ 文案 / 排版
## 版本号从 project.godot 读，**不写死** —— 写死的话发版时会忘了改，
## 而主菜单左下角那个数正是玩家报 bug 时会念的那个。
func _version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "0"))


func _refresh() -> void:
	_title_lb.text = tr("GATE_TITLE")
	_ver_lb.text = "v" + _version()
	_credit_lb.text = CREDIT
	for b: Button in _btns:
		b.text = tr(String(b.get_meta(&"key")))
	_style()
	_layout()


## 字体和字号**必须一起换**：term5x7 是 7px 字模、cjk.ttf 是 12px 原生，
## 同一个字号下实际字高差 1.7 倍（memory/ui-text-label-i18n）。
func _style() -> void:
	# **全部走 `I18n.apply_font()`**，它同时管"用哪套字"和"塞不下就缩"
	# （用户令 2026-09-08：全项目 2D 字体自适应文本框大小）。
	#
	# 这一屏能给出的宽度上限：标题和菜单都从左边距起、到屏幕右边留一段；
	# 四角那两行各占半屏。视口是会变的（stretch/aspect=expand），
	# 所以宽度**每次排版现算**，不写死。
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var w_main: float = maxf(200.0, vp.x - TITLE_PAD.x * 2.0)
	var w_corner: float = maxf(200.0, vp.x * 0.5 - CORNER_PAD.x)
	I18n.apply_font(_title_lb, SZ_TITLE, w_main)
	I18n.apply_font(_ver_lb, SZ_CORNER, w_corner)
	I18n.apply_font(_credit_lb, SZ_CORNER, w_corner)
	for b: Button in _btns:
		I18n.apply_font(b, SZ_MENU, w_main)
		for cn: String in ["font_color", "font_focus_color"]:
			b.add_theme_color_override(cn, C_TEXT)
		for cn2: String in ["font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(cn2, C_HOT)
		# Button 默认那套灰底 StyleBox 跟这张夜景照片完全不搭；
		# flat=true 已经跳过 StyleBox，这里只把内边距摆正。
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 0.0
		sb.content_margin_right = 0.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, sb)


## 按当前视口重新摆一遍。**视口一变就要重来** —— 项目开了
## `stretch/aspect="expand"`，视口尺寸会跟着屏幕比例变，写死坐标必错。
func _layout() -> void:
	if _root == null:
		return
	var vp := Vector2(get_viewport().get_visible_rect().size)
	_fit_bg(vp)

	for l: Label in [_title_lb, _ver_lb, _credit_lb]:
		l.size = Vector2.ZERO
		l.reset_size()
	# 标题块 = 标题这一行，**不再含版本号**（用户令 2026-09-08）。
	# 尺寸跟着标题走：中英文标题宽度差很多，写死的话左上角落位会飘。
	_title_box.size = _title_lb.size

	# 标题块**只有两个落点**：开场在正中，落位在左上角。
	# 两个都存下来，`_intro()` 直接在它们之间 tween。
	_title_box.set_meta(&"home", TITLE_PAD)
	_title_box.set_meta(&"center",
			Vector2((vp.x - _title_box.size.x) * 0.5, vp.y * 0.40))
	_title_box.position = (_title_box.get_meta(&"home") if _intro_done
			else _title_box.get_meta(&"center"))

	# 菜单：跟标题左对齐，摆在标题块底下
	var y := TITLE_PAD.y + _title_box.size.y + MENU_TOP
	for b: Button in _btns:
		b.size = Vector2.ZERO
		b.reset_size()
		b.position = Vector2(TITLE_PAD.x, y)
		y += b.size.y + MENU_GAP
	_menu_box.position = Vector2.ZERO

	_ver_lb.position = Vector2(CORNER_PAD.x,
			vp.y - CORNER_PAD.y - _ver_lb.size.y)
	_credit_lb.position = Vector2(vp.x - CORNER_PAD.x - _credit_lb.size.x,
			vp.y - CORNER_PAD.y - _credit_lb.size.y)


## 底图按"铺满 + 过扫"缩放并居中。理由见文件头最后那段。
func _fit_bg(vp: Vector2) -> void:
	if _bg == null or _bg.texture == null:
		return
	var t := Vector2(_bg.texture.get_size())
	if t.x <= 0.0 or t.y <= 0.0:
		return
	# **取大的那个比值**（cover 不是 contain）：取小的话短边会留黑边。
	var k: float = maxf(vp.x / t.x, vp.y / t.y) * OVERSCAN
	_bg.scale = Vector2(k, k)
	_bg.set_meta(&"home", vp * 0.5)


# ================================================================ 开场
func _intro() -> void:
	_intro_done = false
	_title_box.modulate.a = 0.0
	_menu_box.modulate.a = 0.0
	_ver_lb.modulate.a = 0.0
	_credit_lb.modulate.a = 0.0
	_veil.color.a = 1.0
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP

	var tw := create_tween()
	# 1) 标题在全黑上淡入
	tw.tween_property(_title_box, "modulate:a", 1.0, T_FADE_IN) \
			.set_trans(Tween.TRANS_SINE)
	# 2) 停一拍 —— 没有这一拍，"淡入"和"平移"会连成一个动作，读不出是两件事
	tw.tween_interval(T_HOLD)
	# 3) 标题移到左上角，**同时**黑幕淡出、底图露出来
	tw.tween_property(_title_box, "position",
			_title_box.get_meta(&"home"), T_MOVE) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(_veil, "color:a", 0.0, T_MOVE) \
			.set_trans(Tween.TRANS_SINE)
	# 4) 菜单和四角文字最后淡进来
	tw.tween_property(_menu_box, "modulate:a", 1.0, T_MENU) \
			.set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(_ver_lb, "modulate:a", 1.0, T_MENU)
	tw.parallel().tween_property(_credit_lb, "modulate:a", 1.0, T_MENU)
	await tw.finished
	if not is_inside_tree():
		return
	_intro_done = true
	# 黑幕淡完**必须放回 IGNORE**：一个盖满屏幕的 STOP 控件常驻的话，
	# 三颗菜单一个都点不着（同 walk.gd 那层 `_fade` 的规矩）。
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ================================================================ 每帧
func _process(delta: float) -> void:
	if _bg == null:
		return
	# 8 字：横一个周期、纵两个（李萨如），画出来是躺着的 ∞。
	# 相位**一直走**，不暂停 —— 停了再动会从任意角度弹一下。
	_idle_t += delta
	var w := TAU / IDLE_PERIOD
	var home: Vector2 = _bg.get_meta(&"home", Vector2.ZERO)
	var fig8 := Vector2(sin(_idle_t * w) * IDLE_X,
			sin(_idle_t * w * 2.0) * IDLE_Y)
	_bg.position = home + fig8 + _mouse_step(delta)


## 鼠标那一路的位移。返回这一帧该叠多少像素。
##
## `k` 是鼠标相对画面中心的归一化位置（-1..1，顶到屏幕边就是 ±1），
## 所以**正中不动、越靠边越多**，正是用户要的那句
## 「轻微跟随鼠标（如果鼠标在很边界」。
##
## 指数逼近而不是直接赋值，理由见 MOUSE_EASE。
func _mouse_step(delta: float) -> Vector2:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var want := Vector2.ZERO
	if vp.x > 0.0 and vp.y > 0.0:
		var m := get_viewport().get_mouse_position()
		# **夹到 -1..1**：窗口模式下光标划出画面时这个比值会超过 1，
		# 不夹的话背景会被推出 OVERSCAN 的余量、露出边。
		var k := Vector2(clampf(m.x / vp.x * 2.0 - 1.0, -1.0, 1.0),
				clampf(m.y / vp.y * 2.0 - 1.0, -1.0, 1.0))
		want = Vector2(-k.x * MOUSE_X, -k.y * MOUSE_Y)
	_mouse_off += (want - _mouse_off) * (1.0 - exp(-delta / MOUSE_EASE))
	return _mouse_off


# ================================================================ 三颗菜单
func _on_item(act: String) -> void:
	if not _intro_done or _acc != null or _set != null or _quit_ask != null:
		return                      # 开场没演完 / 已经有一层盖着的时候不接
	match act:
		"play": _open_accounts()
		"settings": _open_settings()
		"quit": _ask_quit()


## 开始游戏 -> 先选玩家。**账号页是盖在主菜单上的一层**，不是另一个场景：
## 选完账号才切场景，选一半反悔就直接关掉，主菜单还在原地、底图还在飘。
## 做成两个场景的话，"返回"要把整段开场再演一遍，那三秒每次都得等。
func _open_accounts() -> void:
	if _acc != null:
		return
	_acc = ACCOUNTS.new()
	_acc.closed.connect(_on_accounts_closed)
	_acc.picked.connect(_on_account_picked)
	add_child(_acc)


func _on_accounts_closed() -> void:
	if _acc != null:
		_acc.queue_free()
		_acc = null


func _on_account_picked() -> void:
	# 账号已经由 `gate_accounts` 切好了（PlayersData.use_slot / create_slot），
	# 这里只负责换场景。
	#
	# **蹲监狱的号只有牢房那一屏**（用户令 2026-09-09）。判在这儿而不是
	# 判在 start.tscn 里：那样玩家会先看见活动室、下一帧被踢进牢房，
	# 读起来像 bug。这儿判的时候屏幕还是黑的。
	#
	# 已经在淡黑了（同一帧里连点了两下「继续游戏」）就什么都不做：
	# 不拦的话会叠着响两声、切两次场景。
	if _trans.visible:
		return
	Global.play_oneshot(S_ENTER, ENTER_DB)
	_fade_to(END.PRISON_SCENE if PlayersData.jailed() else GAME_SCENE)


## 设置 -> **从左边滑进来一层**，不换场景（用户令 2026-09-08）。
##
## 原来是切到 `settings.tscn`：淡黑三秒、加载、改完音量再原路走一遍。
## 那一屏一共只有语言和音量两项，而且都是改完立刻生效立刻存盘 ——
## 为这么点东西换一次场景是纯粹的等待，还把背景那张图和它的飘移一起卸掉了。
func _open_settings() -> void:
	if _set != null:
		return
	_set = SETTINGS.new()
	_set.closed.connect(_on_settings_closed)
	add_child(_set)


func _on_settings_closed() -> void:
	if _set != null:
		_set.queue_free()
		_set = null


## 退出 -> **先问一句「确定辞职退出？」**（用户令 2026-09-08）。
##
## 这一颗是真的关游戏（大厅里那颗只是退回主菜单），关掉就没了 ——
## 而它就排在「设置」下面一行，手滑点到的代价太大。
##
## 用「辞职」不用「退出」是这个游戏自己的说法：玩家在牛来科技上夜班，
## 关游戏就是不干了。框里第二行明写进度已经保存，免得有人以为辞职会清档。
func _ask_quit() -> void:
	if _quit_ask != null:
		return
	_quit_ask = _mk_confirm(tr("GATE_QUIT_ASK"), tr("GATE_QUIT_NOTE"),
			tr("GATE_QUIT_YES"), tr("ACC_NO"))
	add_child(_quit_ask)


## 一个最小的确认框：压暗全屏 + 一块面板 + 两颗按钮，整块挂在自己的
## CanvasLayer 上（layer 24，比设置和账号页都高）。
##
## **不复用账号页那套弹框** —— 那边的框长在 `gate_accounts` 里、跟卡片逻辑
## 绑在一起，为了一个两行的确认框把它抽出来是过度设计。
##
## 版面全部**按实测行高现摆**，不手算中文那一档
## （账号页为这个改过两版，见 `gate_accounts.CARD_H` 那段）。
func _mk_confirm(title: String, note: String, yes: String, no: String) -> Node:
	var lay := CanvasLayer.new()
	lay.name = "confirm"
	lay.layer = 24
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.72)
	# STOP：框开着的时候底下什么都不该能点
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(back)

	var vp := Vector2(get_viewport().get_visible_rect().size)
	var w: float = minf(1180.0, vp.x - 380.0)
	# **420 不是 360**：中文那档标题 96 + 间距 20 + 说明 60 = 176，
	# 上边距 56、按钮那行连内边距约 90 —— 360 那版说明和按钮几乎贴上了。
	var h := 420.0
	var box := Panel.new()
	box.position = Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5)
	box.size = Vector2(w, h)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.042, 0.050, 0.96)
	sb.border_color = C_HOT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	box.add_theme_stylebox_override("panel", sb)
	lay.add_child(box)

	# ---- 两行字放进 VBoxContainer，**不自己算 y**
	#
	# 第一版是「`reset_size()` 量一下标题多高，再把说明摆到它下面」——
	# 两行字直接叠在了一起。原因：`add_theme_font_override()` 那一下
	# **不会当场更新字体度量**，紧接着的 `reset_size()` 量到的还是默认字体的
	# 高度（几十像素），而中文那档实际是 96。
	#
	# 容器没有这个问题：它在最小尺寸变化时自己重排，字体什么时候生效都对。
	# 凡是"一行摞一行"的地方都该这么写。
	var col_box := VBoxContainer.new()
	col_box.position = Vector2(50.0, 56.0)
	col_box.size = Vector2(w - 100.0, 0.0)
	col_box.add_theme_constant_override("separation", 20)
	col_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(col_box)
	for spec2: Array in [[title, SZ_MENU, C_TEXT], [note, SZ_CORNER, C_DIM]]:
		var l := Label.new()
		l.text = String(spec2[0])
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", spec2[2])
		# **按框内宽缩**：英文那句「RESIGN AND QUIT?」比中文宽得多，
		# 写死字号的话会顶出框（账号页那个删除确认就是这么翻的）。
		I18n.apply_font(l, int(spec2[1]), w - 100.0)
		col_box.add_child(l)

	# [文案, 是不是"确认"那一颗]。**确认在右、取消在左** ——
	# 破坏性的那颗离常用手位远一点。
	#
	# ## 这两颗**必须交给容器摆**，不能自己算 x/y
	#
	# 原来是「`reset_size()` 量一下这颗多宽，再拿 `w - 50 - size.x` 摆到
	# 右下角」。成图上「辞职」整颗探出面板右边框、还压在下边框上 ——
	# 跟上面那两行字曾经叠在一起是**同一个病**：`apply_font()` 里那句
	# `add_theme_font_override()` **不会当场更新字体度量**，紧接着的
	# `reset_size()` 量到的还是默认字体（16px）那点尺寸，而中文那档是
	# 60px 加上下内边距。量小了，`w - 50 - size.x` 自然把它推出界，
	# `h - 50 - size.y` 同理把它压到框底。
	#
	# 容器没有这个问题：最小尺寸什么时候变，它什么时候重排。中间塞一个
	# 会撑开的 spacer，取消贴左、辞职贴右，**一个坐标都不用算**。
	var row := HBoxContainer.new()
	# 贴着面板底边的一条：左右各留 50、底下留 46，高 130 ——
	# 装得下中文那档 60px 的字加上下内边距 20，还有富余。
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 50.0
	row.offset_right = -50.0
	row.offset_top = -176.0
	row.offset_bottom = -46.0
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	# 顺序就是屏幕上的顺序：取消 -> 撑开的空档 -> 辞职
	for spec: Array in [[no, false], [yes, true]]:
		if bool(spec[1]):
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(gap)
		var b := Button.new()
		b.text = String(spec[0])
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		I18n.apply_font(b, SZ_CORNER, (w - 140.0) * 0.5)
		# 辞职那颗用导视橙（同账号页的「删除」）；这一屏是夜景冷调，
		# 纯红会跳成整屏最扎眼的东西。
		var col: Color = Color(0.95, 0.55, 0.28) if bool(spec[1]) else C_DIM
		for cn: String in ["font_color", "font_focus_color"]:
			b.add_theme_color_override(cn, col)
		for cn2: String in ["font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(cn2, Color(1, 1, 1))
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(col.r, col.g, col.b, 0.14)
		bs.border_color = col
		bs.set_border_width_all(2)
		bs.set_corner_radius_all(6)
		bs.content_margin_left = 26.0
		bs.content_margin_right = 26.0
		bs.content_margin_top = 10.0
		bs.content_margin_bottom = 10.0
		var bh := bs.duplicate() as StyleBoxFlat
		bh.bg_color = Color(col.r, col.g, col.b, 0.34)
		for st: String in ["normal", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, bs)
		for st2: String in ["hover", "pressed"]:
			b.add_theme_stylebox_override(st2, bh)
		# **别让容器把它拉满一整行高**：竖向居中、保持自己的高度。
		# 拉满的话点击范围会变成 130 高的一大块，那两块 StyleBox
		# （现在被 flat 跳过了）将来要是启用也会长成大方块。
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		if bool(spec[1]):
			b.pressed.connect(_do_quit)
		else:
			b.pressed.connect(_close_quit_ask)
	return lay


## 真的关游戏。**先把当前账号落盘** —— 玩家在主菜单待着的时候一般没什么
## 可存的，但万一是刚从大厅退回来的，那一趟的进度就在内存里。
func _do_quit() -> void:
	PlayersData.save_data()
	get_tree().quit()


func _close_quit_ask() -> void:
	if _quit_ask != null:
		_quit_ask.queue_free()
		_quit_ask = null


## 淡黑再换场景。**必须等黑透**：不等的话当前场景连同黑幕一起被释放，
## 看到的是"突然闪一下"（同 start.gd/_leave、walk.gd/_leave_to）。
func _fade_to(path: String) -> void:
	_intro_done = false              # 顺手把菜单封住，防连点两次切两次场景
	# 走 `_trans`（layer 30）不走 `_veil`（layer 5）：要盖住账号页和设置面板。
	_trans.visible = true
	_trans.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_trans, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if is_inside_tree():
		# 走加载页（用户令 2026-09-13）：大厅 start.tscn 读 + 首帧要一秒多，
		# 原来这一秒是一张不动的黑；读得慢才露「加载中」，快机器上跟原来一样
		await LOADER.change_scene(self, path)


## ESC：把最上面那一层关掉。账号页和设置面板各自接了自己的 ESC，
## 这儿只管确认框（它是现建的，没有自己的输入处理）。
func _unhandled_input(e: InputEvent) -> void:
	if not e.is_action_pressed(&"ui_cancel"):
		return
	if _quit_ask != null:
		get_viewport().set_input_as_handled()
		_close_quit_ask()


func _on_locale(_code: String) -> void:
	_refresh()
	if _acc != null and _acc.has_method(&"refresh"):
		_acc.call("refresh")
	# 设置面板自己接了 `locale_changed`，不用在这儿再叫它一遍
	# —— 而且切语言这个动作本来就是在那块面板上发生的。
	#
	# 确认框开着时**故意什么都不做**：玩家正对着它做决定，
	# 这会儿把框拆了重建（哪怕只是为了换字体）都像是点击被吞了。
