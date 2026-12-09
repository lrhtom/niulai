extends Control

## 兼职结算页 —— **shift_win / shift_fail / shift_over 三个场景共用这一个脚本**
## （用户令 2026-09-01：「后面其他楼层可能会复用」）
##
## ## 这一套是**楼层兼职**的，跟值班室那一套是两回事
##
## 用户令 2026-09-02：「值班的游戏结束/胜利和其他楼层的不一样」。所以：
##
## | 场合 | 赢 | 输 | 死 |
## |---|---|---|---|
## | 值班（安防室守夜） | you_win_demo.tscn | —— | game_over.tscn |
## | 楼层兼职（2F 维修室等） | shift_win.tscn | shift_fail.tscn | shift_over.tscn |
##
## 两套别混用。值班那两屏是烤好的 2560x1600 事故单，**带第几夜 + 几点死的**，
## 因为守夜本来就是一场跟钟表赛跑的班；兼职这一套是纯 Label 版面、
## **一个时间都不显示**（用户令同日），因为兼职没有那口钟，显示时间只会误导。
## 值班死了回主菜单（那一趟通关跑完了），兼职死了回楼层走廊（游戏还在继续）。
##
## ## 为什么是三个场景一个脚本
##
## 三个 .tscn 的差别只有根节点上那行 `metadata/kind`（win / fail / dead）。
## 版面、字体、返回逻辑、淡入淡出全一样，所以逻辑只写一份。
##
## 也可以做成一个场景三种状态，但那样调用方就得先写全局变量再切场景、
## 而且**没法从编辑器里直接预览失败页长什么样**。三个场景各自是完整的成品，
## 双击就能看，这在美术反复调版面的时候差别很大。
##
## ## 别的楼层怎么复用
##
## 调用方只要填一个 Global 变量再切过来，一行 `preload` 都不用加：
##
##     Global.shift_report = {
##         "pay": 100,                                  # 显示用；钱应该已经发了
##         "back_scene": "res://floor_scene/floor2.tscn",
##         "back_room": 9,                              # 回去站哪间；-1 = 照常
##     }
##     get_tree().change_scene_to_file("res://shift_win.tscn")
##
## 三项都可以缺：缺了就用下面那套兜底（回 2F 走廊东）。
## **钱不由这一页发** —— 见 code/floor2/days_off.gd 的说明：
## 这一页只报账，玩家在这儿关掉游戏工钱也不该丢。
##
## ## 胜利页没有 body，而且会放烟花（用户令 2026-09-04）
##
## 原来 `SHIFT_WIN_B` 写的是「六个系统全部恢复」—— 那是 **2F 维修室那一班**
## 专用的台词。可这一页是**各楼层共用**的：从 3F 狼的维修室下班也跳这儿，
## 那儿根本没有什么六个系统。跳过来的是哪一页事先并不知道，
## 所以这句话删掉了（`shift_win.tscn` 里连 `body` 节点一起删的）。
##
## 失败 / 被摸到那两页的 body **留着** —— 「活没干完就打卡走人」
## 和「还没打卡就被摸到了」两句跟楼层无关，哪儿来的都成立。
##
## 所以 `_apply()` 里取 body 用的是 `get_node_or_null`：三个场景现在结构不一样了。
##
## 烟花只在**胜利**那一页放，特效复用 `code/fireworks.gd`
## （升职恭喜页和通关屏也是它）。**只放烟花不下碎屑** ——
## 兼职下班是"这一班干完了"，不是通关，纸屑那一档留给真正的大场面。
##
## ## 文案全走 tr()
##
## 见 memory/ui-text-label-i18n。key 在 i18n/ui.csv：
## `SHIFT_WIN_T/B`、`SHIFT_FAIL_T/B`、`SHIFT_DEAD_T/B`、
## `SHIFT_PAY`、`SHIFT_NOPAY`、`SHIFT_BACK`。
##
## ## 2026-09-12：底不再是死的（用户令「全加」动态背景）
##
## 三页的底原来是一块 `bg` 纯色 ColorRect，一动不动。现在压一层
## `code/fx/terminal_fx.gd`：很淡的**网格 + 噪点缓慢漂移**，
## 颜色跟着这一页的主色走（win 绿 / fail 锈红 / dead 更红更慢更颗粒）。
##
## **摆在 bg 之上、所有 Label 之下**，而且数值压到 3% 上下 ——
## 这三页是纯 Label 版面，字是唯一的主角，底噪只是让这块屏别死着。
## 参数一屏一档，全在 terminal_fx.gd 的 PRESETS 里（七块终端屏共用一张表）。

const I18N := preload("res://code/i18n.gd")
const FX := preload("res://code/fireworks.gd")
const RESULT_SFX := preload("res://code/result_sfx.gd")
const TERM_FX := preload("res://code/fx/terminal_fx.gd")

const FADE_IN := 0.7             ## 进这一页时从黑里淡出来
const FADE_OUT := 0.6            ## 点一下之后淡黑，再切回去
const C_WIN := Color(0.541, 0.804, 0.541)      ## 绿：干成了
const C_FAIL := Color(0.792, 0.318, 0.353)     ## 锈红：没干成
## 死了那一档更红一点 —— 跟值班那张事故单里 CAUSE 那行是同一个红
## （art/svg/gen_gameover.py 的 RED）。两套屏各画各的，但"出人命了"该是同一个颜色。
const C_DEAD := Color(0.776, 0.290, 0.243)
const C_BODY := Color(0.588, 0.804, 0.824)     ## 青蓝：正文
const C_DIM := Color(0.290, 0.408, 0.431)      ## 暗青：提示

## 兜底的返回目标。**跟 days_off.gd 里那两个常量是同一件事** ——
## 那边是正常路径，这边是"调用方什么都没填"时的保险。
const DEF_SCENE := "res://floor_scene/floor2.tscn"
const DEF_ROOM := 9              ## player_marker.self_location 里的走廊东

## "win" / "fail" / "dead"。见文件头那张表。
var _kind := "win"
var _pay := 0
var _back_scene := DEF_SCENE
var _back_room := DEF_ROOM
var _armed := false
var _leaving := false
var _fade: ColorRect


func _ready() -> void:
	# 哪一页由**场景自己**说了算，不由 Global 说了算：
	# 调用方已经用 change_scene_to_file 选过 win 还是 fail 了，
	# 再让 Global 里的一个字段推翻它，就会出现"打开的是胜利页、显示的是失败"。
	#
	# 老的 `metadata/ok`（布尔）留着当兜底：加 dead 这一档之前，别处/别人
	# 照着 win 和 fail 复制出去的场景只有那一行，没有 kind。
	_kind = String(get_meta(&"kind", "win" if bool(get_meta(&"ok", true)) else "fail"))
	if not (_kind in ["win", "fail", "dead"]):
		push_error("shift_result: 不认识的 metadata/kind = '%s'，按 fail 处理" % _kind)
		_kind = "fail"

	var rep: Dictionary = Global.shift_report
	_pay = int(rep.get("pay", 0))
	_back_scene = String(rep.get("back_scene", DEF_SCENE))
	_back_room = int(rep.get("back_room", DEF_ROOM))
	# **读完就清**：不清的话下一次别的地方切到这一页，会拿到上一趟的钱数
	# （同 Global.board_from 的规矩，见那边的注释）。
	Global.shift_report = {}

	_build_fade()
	# 干成了 / 没干成各一声（用户令 2026-09-12；`shift_over`「还没打卡就被摸到」也算没干成）。
	# **转到这一屏才播**，挂在这一页身上：点一下走人的时候声音跟着停
	RESULT_SFX.play(self, _kind == "win")
	# 底噪先挂到 1 号位（bg 之上、click 和所有 Label 之下）。
	# **要排在 `_add_fireworks()` 前面**：那边也是 move_child(fx, 1)，
	# 于是烟花插进来会把底噪顶到 2 号位 —— bg / 烟花 / 底噪 / 字，
	# 正好是想要的次序（扫描线连烟花一起罩住），两处都不用改。
	TERM_FX.attach(self, _kind, 1)
	if _kind == "win":
		_add_fireworks()
	# 「点哪儿都行」用一层**铺满全屏的透明 TextureButton**，不用 _unhandled_input。
	#
	# 两个理由：
	#   · `_unhandled_input` 只在**没人吃掉**这个事件时才被调用。这一页现在所有
	#     Control 都是 IGNORE 所以能到，但以后随手往上加一个按钮 / 一块能选的
	#     文字，鼠标就再也到不了这儿 —— 而且不会报错，只是"点了没反应"。
	#   · TextureButton 一张贴图都不给就什么都不画，判定却是完整的矩形
	#     （没有 click_mask 时退回 Control.has_point）。既隐形又可靠。
	var click := get_node_or_null(^"click") as BaseButton
	if click:
		click.pressed.connect(_go_back)
	else:
		push_error("shift_result: 场景里少了那层 click —— 点哪儿都回不去")
	_apply()
	I18n.locale_changed.connect(_on_locale)
	# **淡入演完才认点击**。结算页是接在一段淡黑之后出现的，玩家的手指
	# 可能还压在刚才那颗下班按钮上；不设这道门槛，这一页会在出现的同一帧
	# 就被"点掉"，读作"卡了一下直接回去了"。FADE_IN 那 0.7 秒正好当门槛，
	# 不用再单独记一个计时器。
	await _fade_from_black()
	_armed = true


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply()


## 键盘。鼠标不走这儿 —— 见 `click` 那一层的说明。
func _unhandled_input(e: InputEvent) -> void:
	if not _armed or _leaving:
		return
	if e.is_action_pressed("ui_accept") or e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


func _go_back() -> void:
	_leaving = true
	# 回 2F 站哪间。change_scene_to_file 带不了参数，走 Global 那个一次性变量
	# （walk.gd 的 _ready 读完立刻置回 -1）。
	Global.f2_entry = _back_room
	print("[shift] %s  赏金 %d  -> %s 第 %d 间"
			% [{"win": "成功", "fail": "失败", "dead": "被摸到"}[_kind], _pay,
					_back_scene.get_file(), _back_room])
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	# **全黑之后才切**：不等的话这个场景连同黑幕一起被释放，看到的是闪一下。
	get_tree().change_scene_to_file(_back_scene)


# ============================================================ 版面
func _apply() -> void:
	var f := I18n.ui_font()
	var key: String = {"win": "SHIFT_WIN", "fail": "SHIFT_FAIL",
			"dead": "SHIFT_DEAD"}[_kind]
	var col: Color = {"win": C_WIN, "fail": C_FAIL, "dead": C_DEAD}[_kind]
	_put($title, key + "_T", f, I18n.ui_font_size(I18N.FONT_SIZE_TITLE), col)
	# **胜利页没有 body**（见文件头）—— 三个场景现在结构不一样，所以要判空。
	var body := get_node_or_null(^"body") as Label
	if body:
		_put(body, key + "_B", f, I18n.ui_font_size(I18N.FONT_SIZE_BODY), C_BODY)
	# 金额那一行**先 tr 再 %**：key 里的 `%d` 在 term5x7 里没有字形，
	# 原样上屏就是个豆腐块（同 mail.gd 的 MAIL_WAGE_T、elevator.gd 的 EL_NIGHT）。
	var pay_txt := tr("SHIFT_PAY") % _pay if _pay > 0 else tr("SHIFT_NOPAY")
	$pay.text = pay_txt
	_font($pay, f, I18n.ui_font_size(I18N.FONT_SIZE_BODY))
	$pay.add_theme_color_override("font_color",
			Color(0.910, 0.659, 0.361) if _pay > 0 else C_DIM)
	_put($hint, "SHIFT_BACK", f, I18n.ui_font_size(I18N.FONT_SIZE_BODY), C_DIM)


func _put(c: Label, key: String, f: Font, fs: int, col: Color) -> void:
	c.text = tr(key)
	_font(c, f, fs)
	c.add_theme_color_override("font_color", col)


func _font(c: Control, f: Font, fs: int) -> void:
	if f:
		c.add_theme_font_override("font", f)
	else:
		# 这句 remove 不能省：ui_font() 返回 null 表示"该用引擎默认字体"，
		# 只在有字体时 add 的话，上一门语言留下的覆盖会赖着不走。
		c.remove_theme_font_override("font")
	c.add_theme_font_size_override("font_size", fs)


## 黑幕。代码建、不进场景 —— 场景是手摆的版面，能不碰就不碰
## （同 walk.gd/_build_fade 的理由）。
func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.name = "fade"
	_fade.color = Color(0, 0, 0, 1)          # 一开始全黑：上一段淡黑接得上
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)                          # 最后一个子节点 = 画在最上面


## 胜利页的烟花。**在 _build_fade 之后建、再挪到第 1 位**：
##   · 挪到 1 = 压在 bg 上面、字和按钮下面（CanvasItem 按子节点顺序画）
##   · 而黑幕是 _build_fade 追加在最后的，所以仍然盖在烟花上面 ——
##     开场那 0.7 秒的淡入才还是从全黑里浮出来，不会先看见烟花
##
## **建在 _ready 不建在 _apply**：_apply 每次切语言都会跑一遍，
## 搁那儿会每切一次语言多一层烟花。
func _add_fireworks() -> void:
	var fx := Node2D.new()
	fx.name = "fx"
	fx.set_script(FX)
	add_child(fx)
	move_child(fx, 1)


func _fade_from_black() -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	await tw.finished
