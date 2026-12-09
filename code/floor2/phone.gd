extends Sprite2D

## 挂在 f2_player/phone 上 —— 牛来手机：**按空格翻进 / 再按一次翻出**
## （用户令 2026-08-31）
##
## 值班室那台监控平板（code/cam.gd）是鼠标悬停底边横条、从**下面**翻上来的；
## 2F 这台是玩家自己的手机，一个键管进也管出，从**左边**滑进来。
##
## ── 状态机 ────────────────────────────────────────────────────────────
##   OUT       手机停在屏幕左边外头（x = _pos_out），整个 phone 隐藏
##   SLIDE_IN  往右滑进来。phone 可见（看得见机身滑进来），但 map 还没亮 ——
##             「翻到位之后才显示地图」，跟平板一个规矩
##   IN        到位。map 亮
##   SLIDE_OUT 往左滑出去。一开始就把 map 灭掉
##
## ── 从悬停条改成按键，顺带删掉的东西 ──────────────────────────────────
## 原来是屏幕左沿两条**悬停**竖条（tab_in / tab_out，照搬平板那套）。改成空格之后
## 一起没了的有：
##
##   · 两条竖条和它们四张贴图（art/svg/gen_phone_tabs.py 现在没人用了）
##   · 那套「武装」逻辑 —— **悬停触发才需要防抽搐**：鼠标停在条子上不动会被
##     反复触发，所以得等 mouse_exited 才重新认。按键是离散事件，按一下就是
##     一下，没这个问题
##   · `blocks_look()` —— 那是为了躲开"屏幕左沿既是转头触发带、又压着竖条"
##     的冲突。条子撤了，冲突不存在了
##
## 提示写在 `f2_player/phone_hint` 上（屏幕底边正中，场景里摆好的）。
##
## ── 位置是**读**场景的，不是写死的 ──────────────────────────────────────
## `_pos_in` 直接取节点在编辑器里被摆到的 x。那个数（-818）是用眼睛定的
## —— 手机贴左沿、右边留出大半屏看房间 —— 属于作品内容，脚本没资格覆盖。
## 同 memory/dont-fix-user-placed-transforms，也同 floor2_player.gd 读 bg 的路子。
##
## `_pos_out` 反过来是**算**的：往左退到整机完全出画。写死的话，
## 哪天换一张更宽的手机贴图就会露出一条边，而且只在某些分辨率下露。

enum S { OUT, SLIDE_IN, IN, SLIDE_OUT }

## 完全退出画面之后再多留一点余量。
const MARGIN := 40.0
const T_IN := 0.38          ## 翻进来（跟平板上翻同一档）
const T_OUT := 0.30         ## 翻出去，稍快 —— 收起来的动作不该让人等

## 底部那行提示。`F2_KEY_HINT` 里带一个 %s，把当前该做的动作填进去：
##   收着 -> 「[空格]  举起手机」
##   举着 -> 「[空格]  再按一次收起手机」
## **举着时要明说"再按一次"**（用户令）：同一个键管进也管出，不说清楚的话
## 玩家会去找另一个键。
const KEY_HINT := "F2_KEY_HINT"
const TXT_IN := "F2_TAB_IN"
const TXT_OUT := "F2_TAB_OUT"

## 提示那行的字号。这里**没有宽度限制**（占满屏幕底边），所以用工程的标准正文档
## —— 英文 term5x7@56 / 中文 cjk@96，走 `I18n.ui_font()` 那一对。
## 地图和门牌那边破例两种语言都用 cjk，是因为屋子太窄放不下；这里没那个问题，
## 照规矩来。
const HINT_SIZE := 56

## 翻转音效：跟值班室平板共用。两台设备手感一致不是偷懒，是想让玩家觉得
## 「举起东西看」在这个游戏里就是这一个动作。
const S_FLIP := preload("res://audio/sfx/cam_up_down.ogg")

var state: S = S.OUT
var _pos_in := 0.0
var _pos_out := 0.0
var _sfx: AudioStreamPlayer      ## 代码建的，场景里没有
var _tw: Tween

@onready var map: Sprite2D = $map
## 屏幕底边正中那行字。**场景里摆好的**（用户令：label 一开始就放场景里，
## 编辑器里看得见），这里只填文案和字体。
@onready var hint: Label = get_parent().get_node_or_null(^"phone_hint")


func _ready() -> void:
	_pos_in = position.x                     # 编辑器里摆的那个位置就是「到位」
	_pos_out = -_screen_half_x() - texture.get_width() * absf(scale.x) * 0.5 - MARGIN
	if _pos_out >= _pos_in:
		# 手机比屏幕还宽之类的怪情况：退出去的位置反而在里面，翻了等于没翻
		push_warning("phone: 算出来的收起位置 %.0f 不在举起位置 %.0f 左边，翻转会看不出来"
				% [_pos_out, _pos_in])
	if hint == null:
		push_warning("phone: f2_player 底下没有 phone_hint，玩家不会知道按空格")

	# 播放器代码建、不进场景 —— 同 cam.gd 的理由：场景是手摆的，能不碰就不碰。
	# 普通 AudioStreamPlayer 就够：翻进和翻出在状态机上互斥，本来不会重叠；
	# 万一中途反向，play() 把上一声掐掉正是想要的。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)

	_build_block()
	I18n.locale_changed.connect(_on_locale)
	_enter(S.OUT)
	print("[phone] 空格翻转  举起 x=%.0f  收起 x=%.0f（屏宽 %.0f，机身 %.0f）"
			% [_pos_in, _pos_out, _screen_half_x() * 2.0,
			   texture.get_width() * absf(scale.x)])


## 空格：一个键管进也管出。
##
## **走 `_unhandled_key_input` 不走 `_input`**：这样界面控件拿到焦点时
## （以后手机上放真按钮、或者弹个设置面板）空格先归控件用，轮不到这里。
##
## 工程里**没有 InputMap**（project.godot 没有 [input] 段，roam.gd 也是直接读
## 按键的），所以这里认 keycode，不认 action。
##
## **翻到一半再按一下 = 掉头**（2026-09-08）。
##
## 以前滑动中按空格是吃掉不理的："中途反向要处理 tween 打架，不值当"。
## 但这个动作的典型场景是：刚举起手机、眼角余光看见前面有东西、想立刻放下 ——
## 要等 0.38 秒滑到位再按第二下，那半秒正是最要命的半秒。
## 现在滑动中再按就从**当前位置**往回滑，剩多少路走多少时间
## （`_slide_frac()`），`_move` 里本来就会 kill 掉上一条 tween，没有打架。
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.keycode != KEY_SPACE:
		return
	match state:
		S.OUT:
			_move(S.SLIDE_IN, _pos_in, T_IN, Tween.TRANS_BACK, Tween.EASE_OUT, S.IN)
		S.IN:
			_move(S.SLIDE_OUT, _pos_out, T_OUT, Tween.TRANS_CUBIC, Tween.EASE_IN, S.OUT)
		S.SLIDE_IN:
			_move(S.SLIDE_OUT, _pos_out, T_OUT * _slide_frac(_pos_out),
					Tween.TRANS_CUBIC, Tween.EASE_IN, S.OUT)
		S.SLIDE_OUT:
			_move(S.SLIDE_IN, _pos_in, T_IN * _slide_frac(_pos_in),
					Tween.TRANS_BACK, Tween.EASE_OUT, S.IN)
	get_viewport().set_input_as_handled()


## 从现在的位置到 `to` 还剩整段行程的几成（0.2..1）。
## 下限 0.2：剩一点点路也给最少 0.06 秒，不然掉头那一下是硬切。
func _slide_frac(to: float) -> float:
	var full := absf(_pos_in - _pos_out)
	if full <= 0.001:
		return 1.0
	return clampf(absf(position.x - to) / full, 0.2, 1.0)


## 挡住机身底下的鼠标。
##
## **必须有这一层**：举着手机照样能点箭头走位（用户令），可 2F 的箭头是铺在
## 全景上的 TextureButton，手机是 Sprite2D —— **Sprite2D 挡不住鼠标**，
## 不加这层的话隔着手机也能点到背后的门，看着像点了机身却走掉了。
##
## 跟值班室平板底下那个 input_block 是同一招（见 cam.gd 文件头），区别是
## 那边盖满 4000x4000（举着平板时整屏都不该能点），这边**只盖机身**：
## 右边大半屏的箭头要留着能点。
##
## 挂在 phone 底下 = 跟着手机一起 visible/移动，收起来自动失效，不用维护状态。
func _build_block() -> void:
	var b := Control.new()
	b.name = "input_block"
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	var t: Vector2 = texture.get_size() * scale.abs() * 0.5
	b.offset_left = -t.x
	b.offset_top = -t.y
	b.offset_right = t.x
	b.offset_bottom = t.y
	# **插在最前面**：Godot 按绘制顺序**从上往下**挑控件，同一个父节点下
	# 后面的画在上面。地图那几层不是 Control 不参与挑选，但以后往手机上加
	# 真按钮（比如切楼层）时，那些按钮必须排在这层后面才点得着。
	add_child(b)
	move_child(b, 0)


## 底部那行提示：填文案 + 按当前语言换字体。
##
## **版面不碰** —— 框、颜色、对齐都是场景里摆的。
func _sync_hint() -> void:
	if hint == null:
		return
	# 手动 tr()，别让引擎再自动翻一遍 —— 否则切语言那一下引擎会拿**已经翻好的
	# 中文**再去查一次表，查不到就原样留着。同 note.gd。
	var fmt := tr(KEY_HINT)
	# **按去向判，不按当前状态判**：正在往外滑的那 0.3 秒里，手机已经在收了，
	# 提示却还写着"再按一次收起" —— 读起来像没按上。SLIDE_OUT 的去向是 OUT，
	# 所以那一段就该显示"举起手机"。
	var up := state == S.IN or state == S.SLIDE_IN
	var act := tr(TXT_OUT if up else TXT_IN)
	# 翻译没导入时 tr() 原样吐 key，而 "F2_KEY_HINT" 里没有 %s，
	# 直接取模会抛 "not all arguments converted" —— 缺翻译只该少几个字，
	# 不该让这一屏崩掉。
	hint.text = (fmt % act) if fmt.contains("%s") else act
	# **null 要走 remove 而不是 override(null)**：I18n.ui_font() 返回 null
	# 表示"该用引擎默认字体"，override 一个 null 会被当成"没有字体"。
	var f := I18n.ui_font()
	if f:
		hint.add_theme_font_override("font", f)
	else:
		hint.remove_theme_font_override("font")
	hint.add_theme_font_size_override("font_size", I18n.ui_font_size(HINT_SIZE))


func _on_locale(_code: String) -> void:
	_sync_hint()


## 基准视口的半宽。**不能用 get_viewport_rect()** —— 那在 headless 下永远返回
## 64x64（见 memory/godot-verify-loop），算出来的收起位置会在屏幕里头。
## 走 ProjectSettings，跟 floor2_player.gd / player.gd 一个路子。
func _screen_half_x() -> float:
	return float(ProjectSettings.get_setting(
			"display/window/size/viewport_width", 2560)) * 0.5


# ------------------------------------------------------------------ 状态机
func _move(during: S, to_x: float, dur: float, trans: Tween.TransitionType,
		eas: Tween.EaseType, done: S) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_enter(during)
	# 放在 _move 里而不是 _enter 里：_enter 还会被 _ready 的初始化和 tween
	# 结束时各调一次，搁那儿会在开局和每次翻完再响一遍。
	_sfx.stream = S_FLIP
	_sfx.play()
	_tw = create_tween()
	_tw.tween_property(self, "position:x", to_x, dur).set_trans(trans).set_ease(eas)
	_tw.finished.connect(_enter.bind(done))


## 进入某个状态：显示、地图亮不亮、底部提示，一处全定。
func _enter(s: S) -> void:
	state = s
	visible = s != S.OUT
	map.visible = s == S.IN

	# 停下来的两个状态把位置钉死，免得 tween 被中途 kill 之后停在半路
	if s == S.OUT:
		position.x = _pos_out
	elif s == S.IN:
		position.x = _pos_in

	_sync_hint()


# ------------------------------------------------------------------ 给别人读
## 手机是不是正占着屏幕（举着 **或** 正在翻）。
##
## **走位不看这个**（用户令：举着手机照样能走）—— 挡鼠标是 `input_block`
## 在几何上干的事，见 `_build_block()`。别再拿它当"能不能操作"的总开关。
func is_busy() -> bool:
	return state != S.OUT
