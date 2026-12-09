extends Node

## 挂在 background_front 上 —— 左右两道卷帘门的开关和动画
##
## 2026-08-27 改版：门的按钮从散在办公室背景上，搬到了**右边那块屏幕**
## （background_front/control_display，一块 PERIMETER CONTROL 面板）。
## 左屏是 left_screen_display（时间/电量/用量/夜数），右屏是这两个开关，
## 两边共用同一张 ui/monitor/sub_screen.png 底板，看起来是一套系统。
##
## 2026-08-27（晚）：**走廊开关灯整套删掉了** —— 这个玩法不要它。
## 一并删的有：ctl_*_light_* 八张按钮贴图、office/light 那两张加光叠加层、
## Global.power_used 里的 l_light_is_use / r_light_is_use。
## 文件名里的 "light" 是历史遗留，改名会连带断掉 .uid 和场景引用，不值当。

# ---- 右屏按钮贴图：常态 / 悬停，各分开关两态
const LD_OFF   := preload("res://2d/ui/button/ctl_l_door_off.png")
const LD_ON    := preload("res://2d/ui/button/ctl_l_door_on.png")
const LD_OFF_H := preload("res://2d/ui/button/ctl_l_door_off_hover.png")
const LD_ON_H  := preload("res://2d/ui/button/ctl_l_door_on_hover.png")
const RD_OFF   := preload("res://2d/ui/button/ctl_r_door_off.png")
const RD_ON    := preload("res://2d/ui/button/ctl_r_door_on.png")
const RD_OFF_H := preload("res://2d/ui/button/ctl_r_door_off_hover.png")
const RD_ON_H  := preload("res://2d/ui/button/ctl_r_door_on_hover.png")

# ---- 门的叠加层：9 帧横向雪碧图，第 0 帧全开（空），第 8 帧全关
#
# 由 art/script/gen_door_anim.py 从原来那张 *_closed.png 切出来：卷帘门是
# 从上往下放的，帘布又是等距横向百叶，所以「半关」在画面上就是「全关」的
# 上半截 —— 一张图能切出整条序列，不用另渲 18 张。切口按逐列的真实透视边界
# 走（帘布顶边从 y=118 斜到 184），不是一条水平线。
#
# 裁切原点由生成脚本打印，已经写进 main.tscn：
#     left_door   position = (-972, -252)   centered = false
#     right_door  position = ( 613, -252)   centered = false
# 重跑生成脚本后若尺寸变了，照它打印的数字同步过去。
const DOOR_L_SHEET := preload("res://2d/office/door/left_shut.png")
const DOOR_R_SHEET := preload("res://2d/office/door/right_shut.png")
const DOOR_FRAMES  := 9

## 关门声（用户令 2026-08-30）。
##
## **只在"开 -> 关"那一下响**，不是每帧、也不是关着的时候一直响。
## 判据是目标标志位的**跳变**而不是 `spr.frame == 8`：门从按下到落到底
## 只有 9 个游戏帧（60 Hz 约 150 ms），等落到底再响的话，声音比动作晚半拍；
## 而且玩偶贴在门口时门可能还没走完就又被开了，那一下就彻底没声了。
const S_DOOR_CLOSE := preload("res://audio/sfx/door_close.mp3")
const DOOR_DB := -3.0

## 左右各一个播放器。共用一个的话两道门同时关（很常见 —— 两边都有东西）
## 后一个 play() 会把前一个截断，听起来只关了一道。
var _sfx_l: AudioStreamPlayer
var _sfx_r: AudioStreamPlayer

## 上一帧的目标状态。**在 _ready 里按当前状态初始化**，
## 否则开局第一帧会被当成一次跳变，白响一声。
var _was_shut_l := false
var _was_shut_r := false

@onready var left_door: Sprite2D = $left_door
@onready var right_door: Sprite2D = $right_door
@onready var left_door_button: TextureButton = $control_display/left_door_button
@onready var right_door_button: TextureButton = $control_display/right_door_button


func left_door_button_clikced() :
	Global.power_used.l_door_is_use.is_use = !Global.power_used.l_door_is_use.is_use
	left_door_button.texture_normal = LD_ON if Global.power_used.l_door_is_use.is_use else LD_OFF
	left_door_button.texture_hover = LD_ON_H if Global.power_used.l_door_is_use.is_use else LD_OFF_H
	left_door_button.texture_pressed = left_door_button.texture_hover

func right_door_button_clikced() :
	Global.power_used.r_door_is_use.is_use = !Global.power_used.r_door_is_use.is_use
	right_door_button.texture_normal = RD_ON if Global.power_used.r_door_is_use.is_use else RD_OFF
	right_door_button.texture_hover = RD_ON_H if Global.power_used.r_door_is_use.is_use else RD_OFF_H
	right_door_button.texture_pressed = right_door_button.texture_hover


## 把一扇门**设成**关 / 开（幂等：已经是那样就什么都不做）。
## 给代打 AI（auto_shift.gd）用的 —— 它每一拍说的是"门该是什么样"，
## 不是"按一下"；按一下那两个函数是给按钮的，连按两次会翻回去。
## 走同一条按钮路径，右屏按钮贴图和关门声一个都不少。
func set_shut(left: bool, shut: bool) -> void:
	var key := "l_door_is_use" if left else "r_door_is_use"
	if bool(Global.power_used[key].is_use) == shut:
		return
	if left:
		left_door_button_clikced()
	else:
		right_door_button_clikced()


## 卷帘门：每 DOOR_TICK 秒朝目标走一格。
##
## 不用 Tween 了。Tween 是按真实时间插值的，掉帧时会一次跳好几格；
## 这里是按时间**攒格**（`_process` 里那个 `_door_acc`）。
##
## **2026-09-08 改成按时间，不再按游戏帧**。以前一帧一格、项目又没锁帧率
## （run/max_fps 缺省 = 跟着 vsync），门速就跟着显示器走：60 Hz 150 ms、
## 144 Hz 只有 63 ms —— 这是玩家挡跳杀的核心操作，同一份存档换台显示器
## 就是两种难度。现在一格 1/60 秒，9 格 = 150 ms，跟 60 Hz 那版一模一样，
## 在别的刷新率上也是这个数。
##
## 一帧最多补 DOOR_MAX_STEPS 格：小卡顿照常补齐，真掉帧掉狠了只会整体变慢，
## 不会"啪"地一下从全开跳到全关 —— 保住了原来"不跳格"的那条好处。
##
## 目标只认 Global.power_used.*_door_is_use 这一个真相来源，所以按钮、AI、
## 调试台谁改了标志位门都会跟着走 —— 跟 cam_map 盯 player_view_cam 一个路子。
const DOOR_TICK := 1.0 / 60.0
const DOOR_MAX_STEPS := 3
var _door_acc := 0.0


func _step_door(spr: Sprite2D, shut: bool) -> void:
	var to := DOOR_FRAMES - 1 if shut else 0
	if spr.frame < to:
		spr.frame += 1
	elif spr.frame > to:
		spr.frame -= 1


func _ready() -> void:
	$control_display/left_door_button.pressed.connect(left_door_button_clikced)
	$control_display/right_door_button.pressed.connect(right_door_button_clikced)

	# 贴图以脚本为准，场景里那两个 ExtResource 只是给编辑器看的
	left_door.texture = DOOR_L_SHEET
	right_door.texture = DOOR_R_SHEET

	# 开局按当前状态刷一遍贴图，免得数据和画面对不上
	left_door_button.texture_normal = LD_ON if Global.power_used.l_door_is_use.is_use else LD_OFF
	left_door_button.texture_hover = LD_ON_H if Global.power_used.l_door_is_use.is_use else LD_OFF_H
	right_door_button.texture_normal = RD_ON if Global.power_used.r_door_is_use.is_use else RD_OFF
	right_door_button.texture_hover = RD_ON_H if Global.power_used.r_door_is_use.is_use else RD_OFF_H
	left_door.hframes = DOOR_FRAMES        # 跟贴图对齐，免得场景里改漏
	right_door.hframes = DOOR_FRAMES
	left_door.frame = DOOR_FRAMES - 1 if Global.power_used.l_door_is_use.is_use else 0
	right_door.frame = DOOR_FRAMES - 1 if Global.power_used.r_door_is_use.is_use else 0

	# 关门声：播放器代码里建，场景里没有（跟 cam.gd 的 _sfx 一个路子）
	_sfx_l = _mk_sfx("sfx_door_l")
	_sfx_r = _mk_sfx("sfx_door_r")
	_was_shut_l = Global.power_used.l_door_is_use.is_use
	_was_shut_r = Global.power_used.r_door_is_use.is_use


func _mk_sfx(nm: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.name = nm
	a.stream = S_DOOR_CLOSE
	a.volume_db = DOOR_DB
	add_child(a)
	return a


func _process(delta: float) -> void:
	var l: bool = Global.power_used.l_door_is_use.is_use
	var r: bool = Global.power_used.r_door_is_use.is_use
	# 开 -> 关 的那一下才响。反过来（关 -> 开）不响 —— 用户只要了关门声。
	if l and not _was_shut_l:
		_sfx_l.play()
	if r and not _was_shut_r:
		_sfx_r.play()
	_was_shut_l = l
	_was_shut_r = r
	# 两道门都停在目标上就不攒时间 —— 攒着的话下一次按下去第一帧会连跳几格
	if _door_at(left_door, l) and _door_at(right_door, r):
		_door_acc = 0.0
		return
	# 按时间攒格，一格 DOOR_TICK；一帧最多补 DOOR_MAX_STEPS 格（见 _step_door 那段）
	_door_acc = minf(_door_acc + delta, DOOR_TICK * float(DOOR_MAX_STEPS))
	while _door_acc >= DOOR_TICK:
		_door_acc -= DOOR_TICK
		_step_door(left_door, l)
		_step_door(right_door, r)


func _door_at(spr: Sprite2D, shut: bool) -> bool:
	return spr.frame == (DOOR_FRAMES - 1 if shut else 0)
