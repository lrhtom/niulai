extends CanvasLayer

## 挂在 wolf_fix.tscn 的 `mon` 上 —— 狼的维修室那台**监控**（用户令 2026-09-03）
##
## ## 它是这屋的第四台同款设备
##
##   值班室平板  code/cam.gd           悬停两条横条，从**下面**翻上来
##   牛来手机    code/floor2/phone.gd  按空格，从**左边**滑进来（竖着）
##   云雀平板    code/floor2/cam_yunque.gd  悬停两条竖条，从左边滑进来（横着）
##   这一台                            悬停底边一条，从**下面**升上来
##
## 状态机、「升到位才亮屏」、那套「武装」防抽搐，全部照抄 cam.gd ——
## 四台设备手感该是一样的：在这个游戏里「举起东西看」就是同一个动作。
##
## **抄一份而不是抽公共基类**，跟前三台是同一个决定：每台的父节点、坐标系、
## 触发方式都不一样（有的钉在相机上、有的钉在屋子里、这台钉在 CanvasLayer 上），
## 硬抽出来的基类会全是 if。
##
## ## 为什么升起来就进不了机体（用户令 2026-09-03「监控打开不可以进去狼视角」）
##
## 这是这屋的**取舍**：
##
##   看监控   -> 知道感染到几个了、抽搐多快，但**这段时间病毒照样在长**，
##              而且你进不去机体，杀不掉任何一个
##   进机体   -> 能杀毒，但看不见外面
##
## 判定写在 `wolf_fix._enter_wolf()` 里（问这儿的 `is_busy()`），
## 不是靠机身挡住狼 —— 换一张更窄的贴图就会变成「隔着屏幕点到了狼」。
##
## 反过来也拦：人在机体里的时候两条悬停条都收起来（`_sync_bars`），
## 因为那会儿你根本不在自己身体里，够不着工位上这台机器。
##
## ## 屏上的内容不归这个脚本管
##
## 这儿只管**机器**：升降、亮不亮屏、两条悬停条、锁不锁机体。
## 屏上那三页（任务描述 / 训练任务 / 下班）和四段训练小游戏在
## `mon_pages.gd`（挂在 `panel/body/screen` 上）。
##
## 分开的理由很实在：设备这一套是**照抄前三台**的，改动风险低；
## 页面那一套是这一屋独有的玩法，还在长。混在一个文件里，
## 以后改玩法就得在状态机中间穿针。
##
## ## 出口在屏上
##
## HUD 上的「离开」按钮被取消了（用户令 2026-09-03），下班按钮在「下班」那一页，
## 而且**四段训练全做完才点得动**。顺带一个后果：下班这个动作也要
## 先把监控拉起来，也就是也有代价。

enum S { OUT, UP, IN, DOWN }

const T_IN := 0.42          ## 升起来
const T_OUT := 0.34         ## 收下去，稍快 —— 收起来的动作不该让人等

## 翻转音效：**跟前三台设备共用同一个文件**（理由见文件头）。
const S_FLIP := preload("res://audio/sfx/cam_up_down.ogg")

## 屏幕效果那一层（细扫描线 / 循环亮带 / 暗角 / 玻璃反光）。
## 装配和"为什么要自己补 BackBufferCopy"在 code/screen_crt.gd，
## 效果本身和"一个像素都不许挪"的理由在 2d/fx/screen_crt.gdshader。
const CRT := preload("res://code/screen_crt.gd")

## 玻璃在 `screen` 局部坐标里的矩形。**是量出来的，不是估的**：
## 机身贴图 2d/f3/mon_frame.png 是 1400x820，沿中心行/列扫亮度跳变，
## 玻璃内沿在 x 108..1296、y 102..696；`body` 把这张图拉成 2639x1545.7
## （正好 1.885 倍），于是玻璃在 body 局部是 203.6..2443.0 x 192.3..1312.0；
## `screen` 在 body 里的原点是 (234.5, 220.8)，减掉就是下面这个数。
##
## 比 `screen` 本身**大一圈**是故意的：扫描线要铺满整块玻璃，
## 只铺内容区的话玻璃上会浮着一个带纹路的方框。
const CRT_RECT := Rect2(-30.9, -28.5, 2239.4, 1119.7)

const C_KEY := Color(0.910, 0.659, 0.361)     ## 琥珀：标题 / 数值
const C_BODY := Color(0.588, 0.804, 0.824)    ## 青蓝：正文
const C_DIM := Color(0.290, 0.408, 0.431)     ## 暗青：次要
const C_WARN := Color(0.847, 0.243, 0.227)    ## 红：警告
## 机身丝印那几行的颜色。**照抄 post_monitor.py 里烤字用的那三个**
## （TEAL 126,196,200 / DIM 86,104,110 / RED 206,92,92）——
## 两台是同一款机器，丝印该是同一个色。
const C_SILK := Color(0.494, 0.769, 0.784)
const C_SILK_DIM := Color(0.337, 0.408, 0.431)
const C_SILK_RED := Color(0.808, 0.361, 0.361)

@onready var panel: Control = $panel
## 屏 —— 上面挂着 mon_pages.gd，三页和四段训练都归它。
@onready var screen: Control = $panel/body/screen
@onready var bar_up: BaseButton = $bars/bar_up
@onready var bar_dn: BaseButton = $bars/bar_dn
## 机身上那几行丝印。**是 Label 不是烤进贴图的**（memory/ui-text-label-i18n）——
## 机身贴图用的是 2d/f3/mon_frame.png，一个字都没有。
@onready var body: Control = $panel/body

var state: S = S.OUT
var _y_in := 0.0            ## 升到位时 panel 的 y（场景里摆的那个数）
var _y_out := 0.0           ## 完全退到画面外的 y
var _tw: Tween
var _sfx: AudioStreamPlayer
var _armed := {}            ## Button -> 是否已武装


func _ready() -> void:
	_y_in = panel.position.y
	# 退到画面外 = 整个视口高度往下推一屏。**按 ProjectSettings 算，
	# 不用 get_viewport_rect()** —— headless 下那个永远返回 64x64
	# （memory/godot-verify-loop），算出来会停在画面里。
	_y_out = _y_in + float(ProjectSettings.get_setting(
			"display/window/size/viewport_height", 1600))

	for b: BaseButton in [bar_up, bar_dn]:
		if b == null:
			push_warning("wolf_mon: 场景里缺 bar_up / bar_dn，那一半悬停条不生效")
			continue
		_armed[b] = true
		b.mouse_exited.connect(func() -> void: _armed[b] = true)
	if bar_up:
		bar_up.mouse_entered.connect(_on_hover.bind(true))
	if bar_dn:
		bar_dn.mouse_entered.connect(_on_hover.bind(false))

	# 播放器代码建、不进场景 —— 同前三台设备的理由。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)

	CRT.attach(screen, CRT_RECT)

	I18n.locale_changed.connect(_on_locale)
	_enter(S.OUT)
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


# ------------------------------------------------------------------ 状态机
func _on_hover(want_in: bool) -> void:
	var b: BaseButton = bar_up if want_in else bar_dn
	if b == null or not _armed.get(b, false):
		return                       # 还没武装：鼠标从上次滑动结束起就没离开过
	if want_in and state == S.OUT:
		_move(S.UP, _y_in, T_IN, Tween.TRANS_BACK, Tween.EASE_OUT, S.IN)
	elif not want_in and state == S.IN:
		_move(S.DOWN, _y_out, T_OUT, Tween.TRANS_CUBIC, Tween.EASE_IN, S.OUT)


func _move(during: S, to_y: float, dur: float, trans: Tween.TransitionType,
		eas: Tween.EaseType, done: S) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_enter(during)
	# 放在 _move 里而不是 _enter 里：_enter 还会被 _ready 和 tween 结束时各调
	# 一次，搁那儿会在开局和每次滑完再响一遍。
	_sfx.stream = S_FLIP
	_sfx.play()
	_tw = create_tween()
	_tw.tween_property(panel, "position:y", to_y, dur).set_trans(trans).set_ease(eas)
	_tw.finished.connect(_enter.bind(done))


## 进入某个状态：显示、屏幕亮不亮、两条条子的可见性与武装，一处全定。
func _enter(s: S) -> void:
	state = s
	panel.visible = s != S.OUT
	if screen:
		screen.visible = s == S.IN      # 「升到位之后才显示监控」，跟平板一个规矩
	# 停下来的两个状态把位置钉死，免得 tween 被中途 kill 之后停在半路
	if s == S.OUT:
		panel.position.y = _y_out
	elif s == S.IN:
		panel.position.y = _y_in
	_sync_bars()


func _sync_bars() -> void:
	# 人在机体里就两条都收起来 —— 那会儿你不在自己身上，够不着这台机器。
	var away := false
	var room := get_parent()
	if room and room.has_method(&"in_wolf"):
		away = room.call("in_wolf")
	# 升条只在收着时露出、收条只在升着时露出。**滑动中两条都收起来** ——
	# 滑到一半鼠标扫过某条又触发一次，会打断这一次滑动。
	_show(bar_up, not away and state == S.OUT)
	_show(bar_dn, not away and state == S.IN)


func _show(b: BaseButton, want: bool) -> void:
	if b == null or b.visible == want:
		return
	b.visible = want
	if want:
		_arm(b)


## 武装一条刚露出来的条子：鼠标已经压在上面就先不认，等它 mouse_exited 再说。
## 不这么做的话，一次滑动刚结束、鼠标一动不动也会被立刻再触发，监控会疯狂上下抽。
func _arm(b: BaseButton) -> void:
	_armed[b] = not b.get_global_rect().has_point(b.get_global_mouse_position())


# ------------------------------------------------------------------ 给别人读
## 监控是不是正占着屏幕。`wolf_fix._enter_wolf()` 每次点狼都问一次。
## **滑动中也算占着** —— 不然滑到一半点狼，机器人视角会盖在半路的机身上。
func is_busy() -> bool:
	return state != S.OUT


# ------------------------------------------------------------------ 每帧
func _process(_delta: float) -> void:
	# 条子的可见性要跟着「人在不在机体里」变，而那是别人改的，只能每帧问。
	_sync_bars()
	if state != S.IN:
		return                       # 屏是灭的，没必要刷
	# 读数（感染数 / 抽搐频率）随时在变，交给屏自己刷。
	if screen and screen.has_method(&"refresh"):
		screen.call("refresh")


# ------------------------------------------------------------------ 界面
func _on_locale(_code: String) -> void:
	# 屏上的字归 mon_pages 管，这儿管两条悬停条 + 机身上那几行丝印。
	_skin($bars/bar_up/cap as Label, tr("WM_BAR_UP"), 26, C_KEY)
	_skin($bars/bar_dn/cap as Label, tr("WM_BAR_DN"), 26, C_KEY)
	# 丝印**跟着机身走、不跟着屏走**：屏灭了机身还在，字也该还在。
	_skin(body.get_node_or_null(^"f_sys") as Label, tr("WM_F_SYS"), 20, C_SILK)
	_skin(body.get_node_or_null(^"f_rec") as Label, tr("WM_F_REC"), 20,
			C_SILK_RED)
	_skin(body.get_node_or_null(^"f_plate") as Label, tr("WM_F_PLATE"), 20,
			C_SILK_DIM)
	_skin(body.get_node_or_null(^"f_ch") as Label, tr("WM_F_CH"), 14,
			C_SILK_DIM)


func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
