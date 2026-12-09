extends TextureButton

## 挂在 fix_room.tscn 的 `bg/days_off` 上 —— 门口那颗**下班**按钮
## （用户令 2026-09-01）
##
## **六条没修满就按不了**（用户令 2026-09-01）。修满了点一下 ->
## 淡黑 -> 胜利页 -> 回 2F 走廊东。
##
## 这推翻了上一版"没修完也能出门、只是跳失败页"。失败页留着没删 ——
## 它本来就是照可复用做的（见 code/shift_result.gd），以后别的失败路径
## / 别的楼层还要用，而且 `_clock_out()` 里那条分支也留着当保险：
## 万一哪天有人绕过 `disabled` 直接调它，也不会把没干完的活当成干成了。
##
## ## 按钮上那两个字是 Label，不是烤在贴图里的
##
## 见 memory/ui-text-label-i18n。贴图（art/svg/gen_f2_panel.py）底下
## 特意空出 80 px 一条，场景里那块 `cap` 就摆在那儿，这儿填 tr("F2_DAYS_OFF")。
##
## ## 钱在这儿就发了，不等结算页
##
## 干成了给 100-200 块（用户令 2026-09-02 从 75-125 提到这个区间），
## `PlayersData.post_mail("job", ...)` 直接进邮箱。
## **发钱和显示分开**：结算页只是把 `Global.shift_report.pay` 念出来。
## 反过来（结算页负责发钱）的话，玩家在那一页直接关掉游戏，这一班就白干了 ——
## 而那一页恰恰是最容易被关掉的地方（内容看完了、没有别的事可做）。
##
## ## 它挂在 `bg` 底下 = 钉在**屋子**里
##
## 跟平板那两条竖条、开关灯那颗一样：得把视角推过去才够得着，
## 不是屏幕上一直挂着的 UI（同 cam_yunque.gd 文件头那段）。
##
## ## 黑幕自己建，而且建在 CanvasLayer 上
##
## 这间屋没有现成的黑幕节点（walk.gd 那块是 floor2.tscn 的）。
## 建在 CanvasLayer 上而不是相机底下：相机在这屋会左右平移、待机还有 8 字飘移
## （floor2_player.gd 的 `_idle`），挂在相机底下的话黑幕会跟着漂，
## 某些站位下边上会露出一条没盖住的缝。CanvasLayer 不吃相机变换。

const FADE := 0.85               ## 淡黑用多久

## 下班那一下的声音（用户令 2026-09-04）：**跟值班室的门共用关门声**
## （cam_doors_and_light_contorl.gd 的 S_DOOR_CLOSE）——「下班」在画面上就是
## 推门出去，同一栋楼里同一种门该是同一个声。
##
## 摆在 `_clock_out()` 最前面，正好压在那 0.85 秒淡黑上：门响 -> 画面黑 ->
## 结算页。素材 0.55 s，比 FADE 短，切场景（本节点连同播放器一起被释放）时
## 它已经放完了，不会被拦腰掐断。**改 FADE 的话记得回来看一眼这句。**
const S_OUT := preload("res://audio/sfx/door_close.mp3")
const WIN_SCENE := "res://shift_win.tscn"
const FAIL_SCENE := "res://shift_fail.tscn"

## 看完结算页回哪儿。**用户令：成功失败都回 2 楼走廊东。**
##
## 9 是 `player_marker.self_location` 里 `core` 的下标（代号 11，走廊东）——
## 那间屋正是维修室门外，人推门出来就该站在那儿。
const BACK_SCENE := "res://floor_scene/floor2.tscn"
const BACK_ROOM := 9

## 维修成功的赏金区间（用户令 2026-09-02：100-200，进邮箱；原来是 75-125）。
## **同一对数字在 ui.csv 的 `F2_ASK_FIX_T` 里也写着**（进屋前那句提示），
## 改这儿记得改那儿 —— 玩家会拿提示里的数字对账。
const PAY_MIN := 100
const PAY_MAX := 200

## 按钮上那两个字的字号（bg 局部；x2 之后上屏 48 px）和两档颜色。
const CAP_SIZE := 24
const CAP_ON := Color(0.973, 0.690, 0.376)     ## 琥珀：能下班了
const CAP_OFF := Color(0.290, 0.408, 0.431)    ## 暗青：活还没干完

var _busy := false
## 关门声的播放器。代码里建、场景里没有 —— 跟 fix_panel / room_gate 同一路子。
var _sfx: AudioStreamPlayer
## 上一帧算出来的"能不能下班"，只在变了的时候动 disabled 和那两个字的颜色。
var _was_ok := true

## 六条进度的家（场景根 FixRoom 上的 mission.gd）。
@onready var _mission: Node = owner if owner else get_tree().current_scene


@onready var cap: Label = get_node_or_null(^"cap")


func _ready() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	_sfx.stream = S_OUT
	add_child(_sfx)
	pressed.connect(_clock_out)
	if _mission == null or not _mission.has_method("all_done"):
		push_error("days_off: 场景根上没有 mission.gd 的 all_done() —— 结算判不了")
	if cap == null:
		push_warning("days_off: 按钮底下没有 cap 那块 Label，「下班」两个字出不来")
	_apply_cap()
	_was_ok = not _all_done()      # 逼 _refresh 第一次一定写一遍颜色
	I18n.locale_changed.connect(_on_locale)
	_refresh()


func _exit_tree() -> void:
	# I18n 是 autoload，活得比场景久；不断开的话下一次切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply_cap()


## 按钮上那两个字。
##
## **字体用 cjk.ttf、两种语言都用**，跟 map_labels / map_marks 破同一个例：
## 这块字条在 `bg`（x2）底下只有 40 局部像素高 = 80 屏幕像素，
## 而中文的标准档是 96 —— 放不下。cjk 原生 12 px，24 是整数倍，
## 上屏 48 px，中英都塞得进去。
func _apply_cap() -> void:
	if cap == null:
		return
	cap.text = tr("F2_DAYS_OFF")
	var f := I18n.cjk_font()
	if f:
		cap.add_theme_font_override("font", f)
	else:
		cap.remove_theme_font_override("font")
	cap.add_theme_font_size_override("font_size", CAP_SIZE)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## 六条修满了没有 -> 能不能按。**每帧问一次**：进度是别处（fix_panel）
## 随时在改的裸数组，没有信号可接（见 mission.gd 的说明）。
func _process(_dt: float) -> void:
	_refresh()


func _refresh() -> void:
	var ok := _all_done()
	# `_busy` 期间也保持禁用：淡黑那 0.85 秒里别让人再点第二下。
	disabled = (not ok) or _busy
	if cap and ok != _was_ok:
		# 只在真的变了的时候写 —— add_theme_color_override 每帧调一次
		# 会让 Label 每帧重排一次版面。
		cap.add_theme_color_override("font_color", CAP_ON if ok else CAP_OFF)
	_was_ok = ok


## 六条是不是都满了。判定本身在 mission.gd —— 那六个数是它的。
func _all_done() -> bool:
	if _mission == null or not _mission.has_method("all_done"):
		return false
	return bool(_mission.call("all_done"))


func _clock_out() -> void:
	if _busy:
		return
	_busy = true
	_sfx.play()                      # 关门声，盖住下面那 0.85 秒淡黑
	disabled = true                  # 淡黑那 0.85 秒里别让人再点第二下

	var ok: bool = _mission != null and _mission.has_method("all_done") \
			and bool(_mission.call("all_done"))
	var pay := 0
	if ok:
		pay = randi_range(PAY_MIN, PAY_MAX)
		# `kind` 用 "job"（任务赏金），标题正文走 MAIL_JOB_T / MAIL_JOB_B，
		# 已经在 i18n 里了，不用新加 key。
		PlayersData.post_mail("job", Global.night, pay)
	Global.shift_report = {
		"pay": pay,
		"back_scene": BACK_SCENE,
		"back_room": BACK_ROOM,
	}
	print("[days_off] 六条%s  赏金 %d -> 邮箱" % ["全满" if ok else "没满", pay])

	var lay: CanvasLayer = await _fade_out()
	# **切场景之前必须自己把黑幕收掉**（2026-09-02 修，跟 snack.gd 那处同一个坑）。
	#
	# 它挂在 `get_tree().root` 上，而 `change_scene_to_file` 只释放 current_scene。
	# 不收的话这块**不透明的黑**会一直压在结算页上面（layer 100，比谁都高），
	# 玩家看到的是一整块黑屏；而且它 `mouse_filter = STOP`，
	# 结算页「点击任意处返回」也点不动 —— 等于干成了活反而卡死。
	#
	# 这一刀不会露馅：结算页自己的 `_fade` 在 `_ready` 里就建好、初始就是全黑
	# （见 code/shift_result.gd/_build_fade），而 `_ready` 跟这次 queue_free
	# 同在帧末发生，中间没有绘制，所以黑是连着的。
	if lay != null:
		lay.queue_free()
	# **黑幕全黑之后才切场景**：不等的话这个场景连同黑幕一起被释放，
	# 看到的是"突然闪一下"（同 walk.gd/_go 和 start.gd/_leave 的处理）。
	get_tree().change_scene_to_file(WIN_SCENE if ok else FAIL_SCENE)


## 盖一层黑，淡到全黑为止。**把那一层还给调用方** —— 它挂在 root 上，
## 换场景不会带走它，得由调用方在切场景那一刻收掉（见 _clock_out）。
func _fade_out() -> CanvasLayer:
	var lay := CanvasLayer.new()
	lay.name = "days_off_fade"
	lay.layer = 100                  # 压在跳杀、平板、一切之上
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	# 从这一刻起吃掉所有鼠标事件：淡黑期间平板那两条悬停竖条还在，
	# 不挡的话画面在黑，平板却在底下滑进滑出。
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(rect)
	# **挂到场景树的根，不是挂到自己底下**：自己是 `bg` 的子节点，
	# 而 bg 会换贴图（fix_room_light 的灯效），层级里多一个全屏 Control
	# 只会让那边更难想。CanvasLayer 挂哪儿都一样画在最上面，
	# 挂根上最不容易被别人的逻辑碰到。
	get_tree().root.add_child(lay)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 1.0, FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	return lay
