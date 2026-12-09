extends Node2D

## power_out.tscn 的根 —— 电用光之后的那一段
##
## 电量归零 -> Global 把场景切到这里（见 global.gd 的 power_reduce）。
##
## 底图是 build_office_flicker.power_out_pass 渲的**真断电**：主灯灭、
## 显示器也灭、风扇停，屋里只剩应急灯那点绿和门缝里漏进来的走廊灯。
## 跟 blackout.png 不是一回事 —— 那张只是主灯跳闸，两块屏还亮着，
## 所以它能当闪灯序列的最暗档，但当不了"没电了"。
##
## 然后静静等 5…10 秒，牛来跳杀，完了进结算屏。
## 那段静默才是最难熬的：太短没压迫感，太长玩家以为卡死了。
##
## 跳杀这段是**自带的**，没复用 toy1.gd —— 那个挂在监控画面里的玩偶身上，
## 依赖 display_room / screen_vibe_toy_move 这些只有主场景才有的节点。

const JS_SHEET := preload("res://2d/fx/jumpscare/niulai.png")
const JS_COLS := 4
const JS_ROWS := 4
const JS_FRAMES := 16
const JS_FPS := 24.0        ## 16 帧 / 24 = 0.667 秒
const JS_HOLD := 0.40       ## 最后一帧再定格这么久
const JS_SCALE := 2.0       ## 单帧 1280x800 x2 = 2560x1600 = 视口原尺寸，不拉伸

## 黑屏里干等多久。随机，免得玩家第二次就掐着秒数等。
const WAIT := Vector2(5.0, 10.0)

@onready var jump: Sprite2D = $jumpscare


func _ready() -> void:
	jump.visible = false

	# 钟停在断电这一刻 —— 结算屏要显示几点没的电。
	# 门和平板的开关也一并归位：不归的话 Global.usage 还挂着非零，
	# power_reduce 会继续把电量往负数里减。
	Global.running = false
	for k in Global.power_used:
		Global.power_used[k].is_use = false
	Global.cam_busy = false

	await get_tree().create_timer(randf_range(WAIT.x, WAIT.y)).timeout
	if not is_inside_tree():
		return
	await _play_jumpscare()
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file("res://game_over.tscn")


## 一帧一个 create_timer，**不按游戏帧走**。
## 跟 toy1.gd 里那套同一个道理：必须是固定时长（音效要跟它对齐、后面还接结算屏），
## 1/24 = 41.7ms 比任何正常刷新率的一帧都长，所以不会被压帧；
## 真掉到 24fps 以下时整段会变慢，不会跳帧。
func _play_jumpscare() -> void:
	jump.texture = JS_SHEET
	jump.hframes = JS_COLS
	jump.vframes = JS_ROWS
	jump.centered = true
	jump.scale = Vector2(JS_SCALE, JS_SCALE)
	jump.frame = 0
	# **断电之后扑上来的就是牛来本人**（贴图是 niulai.png），
	# 所以显式传 key —— 不传也会走兜底那条同样是牛来，但那是"碰巧对"，
	# 以后兜底换成别的就悄悄错了。
	Global.play_jumpscare_sfx("niulai")
	jump.visible = true
	for i in JS_FRAMES:
		jump.frame = i
		await get_tree().create_timer(1.0 / JS_FPS).timeout
		if not is_inside_tree():
			return
	await get_tree().create_timer(JS_HOLD).timeout
