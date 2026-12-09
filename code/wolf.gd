extends Sprite2D

## 挂在 player/cam/display_screen/toy1 上 —— 监控画面里那只玩偶
##
## -1 是左门，-2 是右门。
##
## 2026-08-27（下午）：11 个房间的贴图换成了**每间单独渲染的抠图**。
## 玩偶是放进房间的 3D 场景里、用房间自己的相机和灯渲的，被家具挡住的部分
## 已经烤进 alpha 里了（见 art/script/build_char.py + post_char.py）。所以：
##   · scale 一律 (1, 1) —— 抠图本来就是房间图的原尺寸，缩放会立刻穿帮
##   · px 是 art/render/char/niulai/_place.json 里的裁切中心，别手改
##   · 每张只在它那一间、那一个站位成立，玩偶不能在房间内移动
##
## 2026-08-27：表里的坐标单位改成了**房间图上的像素**（1280x720，原点在左上角），
## 不再是节点局部坐标。运行时按 display_room 自己的 position/scale 换算，
## 所以 display_screen / cam 怎么挪、怎么缩放，这张表都不用跟着改。
## （上一版是 player/cam 的局部坐标，玩偶一挪进 display_screen 就整体偏了。）
##
## 前提：toy1 和 display_room 是兄弟节点，都挂在同一个"屏幕"节点下。

var speed := Global.wolf_speed

var toy_data := {
	2: {  # 用餐区
		"next_path": [11,4,4,4,4],
		"px": Vector2(738.5, 347.0),
		"texture": preload("res://2d/char/wolf/cam02_dining.png"),
		"scale": Vector2(1, 1),
	},
	3: {  # 派对角
		"next_path": [2,4,4,4,4],
		"px": Vector2(713.0, 472.0),
		"texture": preload("res://2d/char/wolf/cam03_party.png"),
		"scale": Vector2(1, 1),
	},
	4: {  # 后台
		"next_path": [10],
		"px": Vector2(282.5, 546.5),
		"texture": preload("res://2d/char/wolf/cam04_backstage.png"),
		"scale": Vector2(1, 1),
	},
	8: {  # 东走廊
		"next_path": [9],
		"px": Vector2(647.5, 321.0),
		"texture": preload("res://2d/char/wolf/cam08_east_hall.png"),
		"scale": Vector2(1, 1),
	},
	9: {  # 东走廊尽头
		"next_path": [-2],
		"px": Vector2(726.5, 569.0),
		"texture": preload("res://2d/char/wolf/cam09_east_corner.png"),
		"scale": Vector2(1, 1),
	},
	10: {  # 储藏室
		"next_path": [8,8,8,8,4],
		"px": Vector2(902.0, 617.5),
		"texture": preload("res://2d/char/wolf/cam10_storage.png"),
		"scale": Vector2(1, 1),
	},
	11: {  # 游戏机厅
		"next_path": [8,2,2,2,2],
		"px": Vector2(443.0, 503.0),
		"texture": preload("res://2d/char/wolf/cam11_arcade.png"),
		"scale": Vector2(1, 1),
	},
}



# ---------------------------------------------------------------- 跳杀
## 这只玩偶的跳杀贴图：5120x3200 的 4x4 雪碧图，单帧 1280x800，
## **带 alpha、只有牛没有背景**（art/script/build_jumpscare.py 渲的）。
## 帧序行优先，frame 直接就是 0…15。
##
## 用 preload 不用 load：跳杀最忌讳「触发了顿一下才出来」，必须编译期解析、
## 开局就驻留。代价是 62.5 MB 显存一直占着 —— 想省的话在这张图的导入设置里
## 把 Compress Mode 改成 VRAM Compressed，能降到 16 MB 左右，
## 0.6 秒的剧烈运动看不出块状瑕疵。
const JS_SHEET := preload("res://2d/fx/jumpscare/wolf.png")
const JS_COLS := 4
const JS_ROWS := 4
const JS_FRAMES := 16
const JS_FPS := 24.0        ## 16 帧 / 24 = 0.667 秒
const JS_HOLD := 0.40       ## 最后一帧再定格这么久
const JS_SCALE := 2.0       ## 单帧 1280x800 x2 = 2560x1600 = 视口原尺寸，不拉伸

var _room: Sprite2D
var _js: Sprite2D
var _js_block: Control
var _js_playing := false


## 播这只玩偶的跳杀。**触发由别处调，这里只管播。**
##
## 贴图、分格、缩放全在这里设，场景里那个 player/jumpscare 空着就行 ——
## 跟 cam_doors_and_light_contorl.gd 里门的雪碧图一个路子：以脚本为准，
## 场景里的属性只是给编辑器看的，免得两边对不上。
func jumpscares() -> void:
	var js := _jumpscare_node()
	if js == null or _js_playing:
		return                       # 没这个节点 / 已经在播了，别叠第二遍
	_js_playing = true

	js.texture = JS_SHEET
	js.hframes = JS_COLS
	js.vframes = JS_ROWS
	js.centered = true
	js.position = Vector2.ZERO       # player 是 Camera2D，(0,0) 就是屏幕正中
	js.scale = Vector2(JS_SCALE, JS_SCALE)
	js.frame = 0
	_js_input_block(js)
	Global.play_jumpscare_sfx("wolf")
	js.visible = true

	# 锁视角。cam_blocking() 已经把 cam_busy 算进去了，player.gd 会立刻停止转头，
	# 不用改 global.gd。
	Global.cam_busy = true
	# 钟停在死亡这一刻。Global 是 autoload，切到结算屏之后它的 _process 照样在跑，
	# 不停的话结算屏上那个"几点死的"会自己往前走。
	Global.running = false

	# 一帧一个 create_timer，**不按游戏帧走**。
	# 门那套是每游戏帧一格（掉帧只变慢、不跳格）；跳杀正好反过来 —— 必须是
	# 固定时长，因为音效要跟它对齐、后面还接 game over。
	# 1/24 = 41.7ms 比任何正常刷新率的一帧都长，所以 create_timer 不会被压帧
	# （它一帧最多只能触发一次）。真掉到 24fps 以下时整段会变慢，不会跳帧。
	for i in JS_FRAMES:
		js.frame = i
		await get_tree().create_timer(1.0 / JS_FPS).timeout
		# 同上：另一只先切了场景的话，下一轮的 get_tree() 就是 null。
		if not is_inside_tree():
			return
	await get_tree().create_timer(JS_HOLD).timeout
	# **另一只可能已经先把人抓走了。**（2026-09-06 补）
	# 两只在同一瞬间跳杀时，先跑完的那只 change_scene_to_file 会把整棵主场景
	# 拆掉。这一只要是正好在"已经摘出场景树、但还没真正 free"那个窗口里醒来，
	# 最后那句 `get_tree().change_scene_to_file(...)` 就是对着 null 调用，报
	# "Cannot call method 'change_scene_to_file' on a null value"。
	# （被真正 free 掉那条路 Godot 会自己取消协程，不会报错。）
	#
	# 直接 return 不会留下脏状态：cam_busy / running 都由 start_night() 复位，
	# 而结算屏本来就是另一只切过去的，这一只不需要再切一次。
	if not is_inside_tree():
		return

	js.visible = false
	Global.cam_busy = false
	_js_playing = false

	# 直接进结算屏。change_scene_to_file 延迟到帧末执行，之后这个节点连同整棵
	# 主场景一起被释放 —— 所以它**必须是最后一句**，后面再写代码会跑在已释放的
	# 实例上。
	get_tree().change_scene_to_file("res://game_over.tscn")


## 找 player/jumpscare。
##
## 不写死 "../../../jumpscare"：这个项目里监控那几个节点已经被挪过两次层级，
## 写死路径每次都得跟着断（cam_map.gd 的 _find 就是为这个加的）。
## 从场景根按名字找，缓存住；节点被换掉时会自己重新找。
func _jumpscare_node() -> Sprite2D:
	if is_instance_valid(_js):
		return _js
	var root: Node = owner if owner else get_tree().current_scene
	if root:
		_js = root.find_child("jumpscare", true, false) as Sprite2D
	return _js


## 跳杀期间盖一层吸走鼠标的 Control，建在 jumpscare 底下跟着它显示/隐藏
## （隐藏的 Control 收不到鼠标事件，所以不用单独开关）。
##
## Sprite2D 不是 Control、没有 mouse_filter，光靠它挡不住鼠标。不加这层的话，
## 跳杀正演着，玩家把鼠标挪到屏幕底部那两条悬停条上，平板照样会翻上来 ——
## 而且 cam.gd 的状态机会跟这里抢 Global.cam_busy，演完视角可能解不了锁。
func _js_input_block(js: Sprite2D) -> Control:
	if is_instance_valid(_js_block):
		return _js_block
	_js_block = js.get_node_or_null("input_block") as Control
	if _js_block == null:
		_js_block = Control.new()
		_js_block.name = "input_block"
		js.add_child(_js_block)
	_js_block.mouse_filter = Control.MOUSE_FILTER_STOP
	# js 自己 scale=2，这里是它的局部坐标，±1600 折算到屏幕是 ±3200，
	# 盖住 2560x1600 的视口还有富余
	_js_block.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_js_block.offset_left = -1600.0
	_js_block.offset_top = -1600.0
	_js_block.offset_right = 1600.0
	_js_block.offset_bottom = 1600.0
	return _js_block


func _ready() -> void:
	if speed>0:
		await moves(3)


## 找同级的 display_room。缓存住，但节点被换掉时会自己重新找。
func _room_node() -> Sprite2D:
	if is_instance_valid(_room):
		return _room
	var par := get_parent()
	if par == null:
		return null
	_room = par.get_node_or_null("display_room") as Sprite2D
	if _room == null:
		_room = par.find_child("display_room", true, false) as Sprite2D
	return _room


func moves(loc):
	var bd=20-speed
	var ct=0
	# await 醒来时整棵主场景可能已经被换掉了（跳杀结束会切到结算屏）。
	# 节点这时已经脱离场景树、但还没真正 free，协程照样会被唤醒，
	# 于是 get_tree() 是 null，下一句 create_timer 直接报
	# "Cannot call method 'create_timer' on a null value"。
	#
	# 2026-09-06 补齐两处，对齐 cow_father.gd 的写法：
	#   · **循环里那次 await 之后也要判。** bd 最多 20 轮、每轮 0.8~1 秒，
	#     这一段能跑二十秒上下；中途被摘树的话，下一轮的
	#     `get_tree().create_timer` 先炸，根本走不到循环外面那道护栏。
	#   · **护栏要排在碰 `$"../..."` 之前。** 原来它在
	#     `$"../screen_vibe_toy_move".visible = true` 后面，晚了一行。
	await get_tree().create_timer(randf_range(4.5,5)).timeout
	if not is_inside_tree():
		return
	while true:
		if randi_range(1,20)<=speed and ct>=bd:
			break;
		ct+=1
		await get_tree().create_timer(randf_range(0.8,1.0)/(1+Global.hour/10.0)).timeout
		if not is_inside_tree():
			return
	$"../screen_vibe_toy_move".visible = true

	# 7 = 西走廊尽头（贴着左门），9 = 东走廊尽头（贴着右门）。
	# 蹲到门口的时候门还开着 -> 进来抓人。
	#
	# **必须比 .is_use**：power_used.l_door_is_use 是个字典
	# {is_use=..., weight=...}，字典跟 false 比永远不相等，
	# 原来那句 `== false` 恒假，跳杀一次都不会触发。
	if loc == 7 and Global.power_used.l_door_is_use.is_use == false:
		jumpscares()
		return                          # 被抓了就别再挪了
	if loc == 9 and Global.power_used.r_door_is_use.is_use == false:
		jumpscares()
		return
	if loc == 9 or loc == 7:
		# 门口扑空了，退回**自己这条线上**随便一间重新绕。
		#
		# 不能写 randi_range(1, 11)：那是牛来那版留下的，它 11 间全走得到所以
		# 没事；这只只走东线 2/3/4/8/9/10/11，11 间里随机会挑到 1/5/6/7 ——
		# 那几间它 toy_data 里根本没有，下一帧 _process 的 toy_data[loc]
		# 直接报 "Invalid access to key"。从 keys() 里挑就永远越不了界。
		Global.wolf_loc = [3,2].pick_random()
	else:
		Global.wolf_loc = toy_data[loc]["next_path"].pick_random()
	await get_tree().create_timer(randf_range(0.1,0.2)).timeout
	# **这一道以前没有。** 少了它，摘树之后先去写一个已经离树的兄弟节点，
	# 紧接着递归进 moves()，那边第一句又是 `get_tree().create_timer(...)` ——
	# 那一次 get_tree() 是 null，当场报错。
	if not is_inside_tree():
		return
	$"../screen_vibe_toy_move".visible = false
	moves(Global.wolf_loc)


func _process(_delta: float) -> void:
	var d: Dictionary = toy_data[Global.wolf_loc]
	var room := _room_node()
	if room and room.texture:
		# 房间图像素 -> 兄弟节点局部坐标。
		# display_room 居中时图左上角在它局部空间的 -half 处，不居中就是原点。
		var half: Vector2 = (room.texture.get_size() * 0.5
			if room.centered else Vector2.ZERO)
		position = room.position + (d["px"] - half) * room.scale
		scale = d["scale"] * room.scale
	texture = d["texture"]
	visible = (
		Global.wolf_loc == Global.player_view_cam
		and Global.power_used.cam_is_use.is_use
	)
