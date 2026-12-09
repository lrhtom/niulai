extends Control

## 挂在 `f2_player/gate` 上 —— 2F 的**门禁 + 进门问一句**（用户令 2026-09-01）
##
## 两条规矩，规矩本身**不写在这儿**，写在 `player_marker.self_location` 那张表里：
##
##   · `need_rank`  这间屋要什么权限。不够就进不去 —— 点了只出一行红字 + 两声嘀。
##                  现在只有 4 号经理室要经理权限。
##   · `ask`        进屋之后弹一个是/否。答"是"就换场景。
##                  现在只有 7 号维修室：问要不要做例行维修，答是跳 fix_room。
##
## **规矩进表、界面进这儿**，是因为「哪间屋要什么」跟「怎么问」变化的频率完全不同：
## 以后 B2 顶级研发部、3F 以上开放时，加的是表里一行，不是这个脚本。
##
## ## 谁调它
##
## `walk.gd`（场景根，管走位）。走位是它的事，"能不能走"和"走完要不要问一句"
## 是这儿的事，两边通过三个函数对接：
##
##     can_enter(r) -> bool      进得去吗（只查，不出声）
##     deny(r)                   出声：红字 + 双嘀
##     ask(a) -> bool            弹框，await 到玩家点了才返回
##
## 拆开成 can_enter / deny 两个而不是一个「试着进」，是因为 `player_marker`
## 也要问同一个问题 —— 它要把进不去的那扇门的箭头染红，**在玩家点之前**就说清楚。
## 那时候不该出声。
##
## ## 节点全在场景里（用户令：label 一开始就放场景里，编辑器里看得见）
##
## 这个脚本一个节点都不建。位置、大小、颜色、底板贴图都是 floor2.tscn 里摆的，
## 这儿只填文案、换字体、管显隐。唯一例外是声音播放器 —— 同 phone.gd / walk.gd。

## 弹框的答案。`ask()` 内部 await 它，外面不用接。
signal answered(yes: bool)

## 权限不够时那行红字。带一个 %s，填**要求的**级别（不是玩家自己的）。
const DENY_KEY := "F2_DENY"
## 红字停留多久（秒）。跟电梯那边 `_say("EL_DENIED", 2.6)` 取同一个数 ——
## 同一个游戏里"权限不足"这件事该停一样久。
const DENY_SECS := 2.6
## 红字淡出用多久。
const DENY_FADE := 0.45

## 拒绝音：**两声短嘀**。warning.ogg 只有 0.168 s，一声听着像"收到"，
## 两声才是刷卡机不让过的那个意思。间隔比素材本身长一点，两声之间要有缝。
const S_BEEP := preload("res://audio/sfx/warning.ogg")
const BEEP_GAP := 0.22
const BEEP_DB := -4.0
## 弹框上按钮的按下声，跟电梯面板共用 —— 同一个楼里按东西该是同一个声。
const S_BTN := preload("res://audio/sfx/elevator-button-press.mp3")

## 字号的基准档。走 `I18n.ui_font_size()` 换算：英文 term5x7 用原数，
## 中文 cjk 乘 96/56。**这里能用标准档**，因为框够宽 —— 地图和门牌那边
## 破例统一用 cjk 是被宽度逼的（见 player_marker.ARROW_FONT），这儿没那个问题。
const SIZE_TITLE := 56
const SIZE_BODY := 56
const SIZE_BTN := 56
## 正文最小能降到多少（见 `_fit_body`）。再小就该改文案了，不该继续缩。
const BODY_MIN := 48
## 正文和按钮之间至少留这么多，别贴着。
const GAP_PAD := 10.0

## 红字的颜色，跟商店"权限不够"那一行同色（shop.C_BAD）。
const COL_BAD := Color(0.85, 0.28, 0.26)

@onready var toast: Label = $toast
@onready var box: Control = $box
@onready var title: Label = $box/panel/title
@onready var body: Label = $box/panel/body
@onready var btn_yes: BaseButton = $box/panel/yes
@onready var btn_no: BaseButton = $box/panel/no

var _sfx: AudioStreamPlayer
var _tw: Tween
var _asking := false
## 现在弹的这一框的文案 key，切语言时要按它重填。
var _ask_now: Dictionary = {}
## 红字现在写的是"差哪一级"。**也要记**：红字停 2.6 秒，玩家完全来得及在
## 这期间去设置里切语言，切完那行字还是上一门语言的，看着像没生效。
var _deny_now := -1


func _ready() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)
	# 开局一定收着。场景里存的可见性是给编辑器看的（摆版面时得看得见），
	# **不能指望它是 false** —— 摆完忘了收起来，游戏一进 2F 就糊一块黑板。
	toast.visible = false
	box.visible = false
	toast.modulate.a = 1.0
	_style()
	I18n.locale_changed.connect(_on_locale)
	btn_yes.pressed.connect(_answer.bind(true))
	btn_no.pressed.connect(_answer.bind(false))


# ------------------------------------------------------------------ 门禁
## 这间屋要什么权限。没写 `need_rank` 就是谁都能进，返回 -1。
static func need_rank(r: Dictionary) -> int:
	return int(r.get("need_rank", -1))


## 进得去吗。**只查不出声** —— player_marker 拿它染箭头，那时候不该有反应。
##
## 表里没写 `need_rank` 的屋一律放行；写了就走 `PlayersData.has_rank()`，
## 那是判权限的唯一入口（见 players_data.gd），别在这儿写 == 比较。
func can_enter(r: Dictionary) -> bool:
	var need := need_rank(r)
	return need < 0 or PlayersData.has_rank(need)


## 拒绝：屏幕下方一行红字 + 两声嘀。
##
## **要说清楚缺的是哪一级**，不能只写"权限不足" —— 玩家得知道自己差多远，
## 不然只会以为这扇门坏了。
func deny(r: Dictionary) -> void:
	var need := need_rank(r)
	_deny_now = need
	_fill_deny()
	if _tw and _tw.is_valid():
		_tw.kill()
	toast.modulate.a = 1.0
	toast.visible = true
	_tw = create_tween()
	_tw.tween_interval(DENY_SECS)
	_tw.tween_property(toast, "modulate:a", 0.0, DENY_FADE)
	_tw.tween_callback(func() -> void: toast.visible = false)
	_beep()
	print("[gate] 拦下：需要 %s，玩家是 %s"
			% [PlayersData.rank_text_of(need), PlayersData.rank_text()])


func _fill_deny() -> void:
	if _deny_now < 0:
		return
	var fmt := tr(DENY_KEY)
	var who := PlayersData.rank_text_of(_deny_now)
	# 翻译没导入时 tr() 原样吐 key，而 "F2_DENY" 里没有 %s，直接取模会抛
	# "not all arguments converted" —— 缺翻译只该少几个字，不该崩。同 phone.gd。
	toast.text = (fmt % who) if fmt.contains("%s") else who


func _beep() -> void:
	_sfx.stream = S_BEEP
	_sfx.volume_db = BEEP_DB
	_sfx.play()
	await get_tree().create_timer(BEEP_GAP).timeout
	if is_inside_tree():
		_sfx.play()


# ------------------------------------------------------------------ 弹框
## 弹一个是/否，**await 到玩家点了才返回**。
##
## `a` 就是表里 `ask` 那个字典：title / body / yes / no 四个翻译 key。
## 场景路径由调用方（walk.gd）自己从表里取 —— 这儿只负责问，不负责跳。
##
## 重入保护：已经在问了就直接返回 false。正常玩不会发生（弹框是模态的，
## 底下的箭头点不着），但读档 / 调试跳房间能造出来，那时候两个 await
## 会抢同一个信号，先返回的那个把框收了，后一个永远等不到。
func ask(a: Dictionary) -> bool:
	if _asking:
		return false
	_asking = true
	_ask_now = a
	_fill()
	box.visible = true
	var yes: bool = await answered
	box.visible = false
	_asking = false
	_ask_now = {}
	return yes


func is_asking() -> bool:
	return _asking


func _answer(yes: bool) -> void:
	if not _asking:
		return
	_sfx.stream = S_BTN
	_sfx.volume_db = 0.0
	_sfx.play()
	answered.emit(yes)


## 填当前这一框的文案。**手动 tr()**，并且节点上 auto_translate 是关的 ——
## 否则切语言那一下引擎会拿**已经翻好的中文**再去查一次表，查不到就原样留着。
## 同 note.gd / phone.gd / player_marker.gd。
func _fill() -> void:
	if _ask_now.is_empty():
		return
	title.text = tr(String(_ask_now.get("title", "")))
	body.text = tr(String(_ask_now.get("body", "")))
	_btn_text(btn_yes, String(_ask_now.get("yes", "F2_ASK_YES")))
	_btn_text(btn_no, String(_ask_now.get("no", "F2_ASK_NO")))


func _btn_text(b: BaseButton, key: String) -> void:
	var lb := b.get_node_or_null(^"Label") as Label
	if lb:
		lb.text = tr(key)


## 换字体 / 字号。**版面不碰** —— 框、颜色、对齐都是场景里摆的。
func _style() -> void:
	var f := I18n.ui_font()
	_font(toast, f, SIZE_TITLE)
	_font(title, f, SIZE_TITLE)
	_fit_body(f)
	for b: BaseButton in [btn_yes, btn_no]:
		var lb := b.get_node_or_null(^"Label") as Label
		if lb:
			_font(lb, f, SIZE_BTN)
	toast.add_theme_color_override("font_color", COL_BAD)


## 正文**放不下就往下降一档**（2026-09-01）。
##
## 起因：`F2_ASK_FIX_B` 从「现在做例行维修吗？」加长成带赏金的一整句之后，
## 中文那版在框里放不下 —— body 的矩形是 1400x120，而中文的标准档是 96 px，
## 一折行就是两行 220 px，下半截直接被下面那两颗按钮盖住。
##
## 不去改场景里的框（那是手摆的版面，而且上下都被 title / 按钮夹死了），
## 而是让字号自己适应。这样以后任何一句变长的文案都只是"字小一点"，
## 不会再出现"看不见了"。
##
## **英文那档不降**：term5x7 是位图字，只有 56 那一档清晰，往下缩就糊
## （见 map_labels 的同一条）。所以只在中文（cjk.ttf，真 TTF）上降，
## 而且按原生 12 px 的整数倍降，缩完照样锐。
func _fit_body(f: Font) -> void:
	var base := I18n.ui_font_size(SIZE_BODY)
	_font(body, f, SIZE_BODY)
	if f == null or not I18n.is_cjk():
		return
	# **不能拿 `body.size.y` 当上限** —— Label 的 size 会被自己的
	# 最小尺寸顶大（96 px 两行时它从 120 长到 195），拿它当上限等于自己跟
	# 自己比，永远"放得下"，而字早就压到下面那两颗按钮上了。
	# 真正的上限是**到按钮为止那段距离**，从场景现算。
	var room: float = float(btn_yes.offset_top - body.offset_top) - GAP_PAD
	var fs := base
	while fs > BODY_MIN:
		var h: float = f.get_multiline_string_size(
				body.text, body.horizontal_alignment, body.offset_right
				- body.offset_left, fs).y
		if h <= room:
			break
		fs -= 12                     # cjk.ttf 原生 12 px，按整数倍降才不糊
	if fs != base:
		print("[gate] 正文放不下 %d，降到 %d" % [base, fs])
	body.add_theme_font_size_override("font_size", fs)


func _font(lb: Label, f: Font, base: int) -> void:
	# **null 要走 remove 而不是 override(null)**：I18n.ui_font() 返回 null
	# 表示"该用引擎默认字体"，override 一个 null 会被当成"没有字体"。同 phone.gd。
	if f:
		lb.add_theme_font_override("font", f)
	else:
		lb.remove_theme_font_override("font")
	lb.add_theme_font_size_override("font_size", I18n.ui_font_size(base))


func _on_locale(_code: String) -> void:
	_style()
	_fill()
	_fill_deny()
