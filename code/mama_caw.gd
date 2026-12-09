extends Sprite2D

## 挂在 player/cam/display_screen/mama_caw 上 —— 监控画面里的牛妈妈
##
## -1 是左门，-2 是右门。
##
## 2026-08-27（下午）：每个机位的贴图都是**单独渲染的抠图**。
## 玩偶是放进房间的 3D 场景里、用房间自己的相机和灯渲的，被家具挡住的部分
## 已经烤进 alpha 里了（见 art/script/build_char.py + post_char.py）。所以：
##   · scale 一律 (1, 1) —— 抠图本来就是房间图的原尺寸，缩放会立刻穿帮
##   · px 是 art/render/char/cow/_place.json 里的裁切中心，别手改
##   · 每张只在它那一间、那一个站位成立，玩偶不能在房间内移动
##
## 2026-08-27：表里的坐标单位改成了**房间图上的像素**（1280x720，原点在左上角），
## 不再是节点局部坐标。运行时按 display_room 自己的 position/scale 换算，
## 所以 display_screen / cam 怎么挪、怎么缩放，这张表都不用跟着改。
## （上一版是 player/cam 的局部坐标，玩偶一挪进 display_screen 就整体偏了。）
##
## 前提：mama_caw 和 display_room 是兄弟节点，都挂在同一个"屏幕"节点下。
##
## 2026-08-28：她是**唯一走风管的角色**（12~15 那四个机位，用户令），
## 所以这张表比另外三只多 4 项。风管里她是**爬着**的，贴图本身就是爬姿，
## scale 照样是 (1,1) —— 抠图是按 1280x720 房间图原尺寸裁的。

var speed := Global.mama_speed

# ============================================================ 窗外那只：点一下 -1 HP
## 回头看的时候，窗户外面站着的那只牛妈妈
## （main.tscn: background_look_back/mama_cow_in_window）。
##
## **她是另一个节点，不是这个脚本挂着的那个。** 这个脚本挂在平板监控画面上的
## player/cam/display_screen/mama_caw，窗外那只挂在回头看的背景底下 ——
## 同一只角色的两张不同贴图、两个不同图层。所以点击判定要**拿那个节点去算**，
## 不能像 snack.gd 那样判自己。
##
## 路径是按层级数出来的：mama_caw -> display_screen -> cam -> player -> 场景根。
const WINDOW_COW := ^"../../../../background_look_back/mama_cow_in_window"

## 窗外那只的贴图**不是一张静帧，是 5x4 的雪碧图**（单格 214x406，20 帧
## 循环待机），art/script/build_look_back_char.py 渲的、post_look_back.sheet()
## 拼的。她在窗口里**一出现就一直循环播**（2026-08-28 用户令）。
##
## 动画来源跟蛇不一样：蛇那个 glb 里 skins=0、一根骨头都没有，只能整只当刚体
## 摇；她自带 4 段骨骼动画，这里用的是 Idle（0..60 帧，首尾顶点差 0.0005 m，
## 本来就接得上）。但 Idle 的幅度很小（逐段最大顶点位移 0.0404 m ≈ 身高的 2%），
## 她在窗口里才一百多像素高，单帧位移不到 3 px、看不出在动 ——
## 所以渲的时候在骨骼动画之上又叠了一层很轻的刚体摇摆。
##
## 这四个数必须跟 post_look_back.py 跑完打印出来的那一行一致。
const WIN_COLS := 5
const WIN_ROWS := 4
const WIN_FRAMES := 20
const WIN_FPS := 10.0

## 窗外那只的播放头，单位是"帧"。用累加时间而不是每帧加一格 ——
## 后者的播放速度会跟着游戏帧率走。
var _win_t := 0.0

## 判定用的 alpha 阈值。她那张抠图 192x397，实心部分约 51% ——
## 比蛇密实得多，但外接矩形四角仍然是空的，还是按像素判。
## 手电筒的命中判定（**三只共用**，圈的大小跟手电等级走）。
const TORCH := preload("res://code/torch_hit.gd")

## 判定用的 alpha 阈值和圈的大小都在 `code/torch_hit.gd` 里。
## **这里不再留副本** —— 留了就是一份迟早跟真相不同步的数。

var HP := 0

var _win_cow: Sprite2D


## 找窗外那只。缓存住；节点被换掉时会自己重新找。
func _window_cow() -> Sprite2D:
	if is_instance_valid(_win_cow):
		return _win_cow
	_win_cow = get_node_or_null(WINDOW_COW) as Sprite2D
	return _win_cow


## 鼠标点在**窗外那只**身上才算，扣 1 点 HP。
##
## 用 _unhandled_input 不用 _input：底边那几条横条（tab_raise / tab_lower /
## tab_turn）都是 TextureButton，gui 事件先过它们；走 _input 的话，点“转身”
## 那一下会顺手把她也打一下。（跟 snack.gd 同一个理由。）
##
## 不用判是不是正回头看：朝前时相机在 y=0，而她挂在 y=2076 的
## background_look_back 底下，get_global_transform_with_canvas() 已经把相机
## 算进去了，屏幕坐标反算回去落在贴图外面，_hit 自然是 false。
## 举着平板时也不用管：player/cam/input_block 那层 Control 把点击全吃了。
##
## 跟手电筒不打架：look_back.gd 是每帧轮询 Input.is_mouse_button_pressed、
## 不吃事件，所以按下这一下**既**点亮手电筒**又**打中她，正是想要的。
func _unhandled_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var spr := _window_cow()
	if spr == null or not spr.is_visible_in_tree():
		return
	if not _hit(spr, mb.position):
		return
	HP -= 1
	# **不吃这个事件。** 用户令 2026-09-07：「点击后手电筒范围 px 内**都**会有
	# 反应」—— 手电筒照过去是一片光，圈里有几只就该掉几只的血。
	#
	# 原来这儿是 `get_viewport().set_input_as_handled()`，那是个**既有的 bug**：
	# `_unhandled_input` 是按场景树倒序传的（牛妈妈 -> 牛来爸 -> 蛇），
	# 谁先命中谁就把事件吃掉，后面的根本收不到。判定还是"一个点"的时候
	# 几乎碰不上，圈放大到 60 px 之后两只叠在一起是常事。
	#
	# 不吃也没有副作用：main.tscn 里只有这三只在听 `_unhandled_input`，
	# 手电筒是每帧轮询按键状态（look_back.gd）、不走事件。


## 屏幕坐标 pos 周围**那个圈**碰没碰到 spr 不透明的部分。
##
## 2026-09-07 用户令「不再是一个点是一个圈」之后，判定和遮罩缓存整个搬去了
## `code/torch_hit.gd`（蛇 / 牛妈妈 / 牛来爸三只共用一份，圈的大小跟手电等级走）。
## 这里只剩转发 —— 原来那三份 `_hit` + `_mask` 是**逐字节相同**的，
## 别再往回抄。
func _hit(spr: Sprite2D, pos: Vector2) -> bool:
	return TORCH.hit(spr, pos, WIN_COLS)


var toy_data := {
	1: {  # 报告厅讲台
		"next_path": [2,2,2,3,12],
		"px": Vector2(698.5, 319.0),
		"texture": preload("res://2d/char/cow/cam01_stage.png"),
		"scale": Vector2(1, 1),
	},
	2: {  # 食堂
		"next_path": [3,4,4,5,5,5,11,11,11,10,10],
		"px": Vector2(289.5, 561.5),
		"texture": preload("res://2d/char/cow/cam02_dining.png"),
		"scale": Vector2(1, 1),
	},
	3: {  # 学生活动室
		"next_path": [1,2,4,4,4,13],
		"px": Vector2(1107.5, 454.0),
		"texture": preload("res://2d/char/cow/cam03_party.png"),
		"scale": Vector2(1, 1),
	},
	4: {  # 后台/器材间
		"next_path": [1,2,3,11,11,10,10,10,10],
		"px": Vector2(611.0, 466.0),
		"texture": preload("res://2d/char/cow/cam04_backstage.png"),
		"scale": Vector2(1, 1),
	},
	5: {  # 后厨
		"next_path": [2,11,11,6,6,6,6,14],
		"px": Vector2(495.0, 390.5),
		"texture": preload("res://2d/char/cow/cam05_kitchen.png"),
		"scale": Vector2(1, 1),
	},
	6: {  # 西走廊
		"next_path": [5,7,7,7,7,14],
		"px": Vector2(632.5, 316.5),
		"texture": preload("res://2d/char/cow/cam06_west_hall.png"),
		"scale": Vector2(1, 1),
	},
	7: {  # 西楼梯厅
		"next_path": [-1],
		"px": Vector2(546.5, 580.0),
		"texture": preload("res://2d/char/cow/cam07_west_corner.png"),
		"scale": Vector2(1, 1),
	},
	8: {  # 东走廊
		"next_path": [10,9,9,9,9,15],
		"px": Vector2(668.5, 344.5),
		"texture": preload("res://2d/char/cow/cam08_east_hall.png"),
		"scale": Vector2(1, 1),
	},
	9: {  # 东楼梯厅
		"next_path": [-2],
		"px": Vector2(332.0, 495.5),
		"texture": preload("res://2d/char/cow/cam09_east_corner.png"),
		"scale": Vector2(1, 1),
	},
	10: {  # 储藏室
		"next_path": [4,2,11,11,8,8,8,8,15],
		"px": Vector2(759.0, 418.0),
		"texture": preload("res://2d/char/cow/cam10_storage.png"),
		"scale": Vector2(1, 1),
	},
	11: {  # 电竞/休闲房
		"next_path": [5,5,10,10,2,4,14,15],
		"px": Vector2(874.0, 387.0),
		"texture": preload("res://2d/char/cow/cam11_arcade.png"),
		"scale": Vector2(1, 1),
	},
	12: {  # 风管 西北段
		"next_path": [1,5,5,11,11,14,14,14,14,14],
		"px": Vector2(632.0, 357.5),
		"texture": preload("res://2d/char/cow/cam12_vent_nw.png"),
		"scale": Vector2(1, 1),
	},
	13: {  # 风管 东北段
		"next_path": [2,10,10,11,11,15,15,15,15,15],
		"px": Vector2(645.0, 358.0),
		"texture": preload("res://2d/char/cow/cam13_vent_ne.png"),
		"scale": Vector2(1, 1),
	},
	14: {  # 风管 西南段
		"next_path": [16],
		"px": Vector2(635.5, 350.0),
		"texture": preload("res://2d/char/cow/cam14_vent_sw.png"),
		"scale": Vector2(1, 1),
	},
	15: {  # 风管 东南段
		"next_path": [16],
		"px": Vector2(632.0, 327.5),
		"texture": preload("res://2d/char/cow/cam15_vent_se.png"),
		"scale": Vector2(1, 1),
	},
	16:{
		"next_path": [],
		"px": Vector2(632.0, 327.5),
		"texture": null,
		"scale": Vector2(1, 1),
	}
}


# ---------------------------------------------------------------- 跳杀
## 这只玩偶的跳杀贴图：5120x3200 的 4x4 雪碧图，单帧 1280x800，
## **带 alpha、只有牛没有背景**（art/script/build_jumpscare.py 渲的，
## 角色 key 是 cow —— `headless.py -- jumpscare cow` + `post_jumpscare.py cow`）。
## 帧序行优先，frame 直接就是 0…15。
##
## 用 preload 不用 load：跳杀最忌讳「触发了顿一下才出来」，必须编译期解析、
## 开局就驻留。代价是 62.5 MB 显存一直占着 —— 想省的话在这张图的导入设置里
## 把 Compress Mode 改成 VRAM Compressed，能降到 16 MB 左右，
## 0.6 秒的剧烈运动看不出块状瑕疵。
const JS_SHEET := preload("res://2d/fx/jumpscare/cow.png")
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
	Global.play_jumpscare_sfx("mama")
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
	# **网格以脚本为准**，场景里那两个值只是给编辑器预览用的 ——
	# 跟 snack.gd / cam.gd 的门雪碧图一个路子。
	var w := _window_cow()
	if w != null:
		w.hframes = WIN_COLS
		w.vframes = WIN_ROWS
		w.frame = 0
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
	if loc==16:
		$"../../../../background_look_back/mama_cow_in_window".position = Vector2(randf_range(-250.0,250.0),randf_range(60.0,80.0))
		HP=5
		$"../../../../background_look_back/mama_cow_in_window".visible = true
		var ct2=0
		while ct2 <= 500+1000/(speed*(1+Global.hour/10.0)) :
			await get_tree().create_timer(0.02).timeout
			# **这道护栏原来是没有的**（2026-09-06 补，抄 cow_father.gd 那份）。
			# 这个循环按 speed 能跑 10~30 秒，是她整套状态机里最长的一段
			# await —— 中途被摘树的话，下一轮 `get_tree().create_timer` 就报
			# "Cannot call method 'create_timer' on a null value"。
			# 双胞胎实现 cow_father.gd 的同一个循环里一直有这一句，只有这边漏了。
			if not is_inside_tree():
				return
			if HP<=0:
				$"../../../../background_look_back/mama_cow_in_window".visible = false
				# **走之前把位置写回去**（2026-09-10 补，抄 cow_father.gd 那份）。
				# 不写的话 mama_cow 一直停在 16、贴图却已经藏了 —— 心灵感应、
				# 回声探测、代打 AI 全会一直当她还在你身后（AI 会对着空窗口
				# 一拍接一拍闪灯），直到下一步走完（好几秒，speed 低时更久）。
				Global.mama_cow = [1, 2, 3].pick_random()
				moves(Global.mama_cow)
				return
			ct2+=1
		jumpscares()
		return
	# await 醒来时整棵主场景可能已经被换掉了（跳杀结束会切到结算屏）。
	# 节点这时已经脱离场景树、但还没真正 free，协程照样会被唤醒，
	# 于是 get_tree() 是 null，下一句 create_timer 直接报
	# "Cannot call method 'create_timer' on a null value"。
	#
	# 2026-09-06 补齐两处，对齐 cow_father.gd 的写法：
	#   · **循环里那次 await 之后也要判。** bd 最多 20 轮、每轮 1~2 秒，
	#     这一段能跑四十秒上下；中途被摘树的话，下一轮的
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
		await get_tree().create_timer(randf_range(1.0,2.0)/(1+Global.hour/10.0)).timeout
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
		# 门口扑空了，退回楼里随便一间重新绕。
		# randi() 是**不带参数**的（返回一个随机 32 位整数），
		# 写成 randi(1,11) 是解析错误，整个脚本都编译不过。
		# 要闭区间随机得用 randi_range —— 1…11 正好覆盖 toy_data 的房间号。
		Global.mama_cow = [1,2,3].pick_random()
	else:
		Global.mama_cow = toy_data[loc]["next_path"].pick_random()
	await get_tree().create_timer(randf_range(0.1,0.2)).timeout
	# **这一道以前没有。** 少了它，摘树之后先去写一个已经离树的兄弟节点，
	# 紧接着递归进 moves()，那边第一句又是 `get_tree().create_timer(...)` ——
	# 那一次 get_tree() 是 null，当场报错。
	if not is_inside_tree():
		return
	$"../screen_vibe_toy_move".visible = false
	moves(Global.mama_cow)


func _process(delta: float) -> void:
	# ---- 窗外那只：**只要她在窗口里就一直循环播**，不重置播放头。
	# 每次现身都从第 0 帧开始的话，会看出"她是刚被打开的"；接着上次的相位
	# 继续摆才像她一直在那儿。visible 由 moves() 的 loc==16 那一支开关。
	var w := _window_cow()
	if w != null and w.visible:
		_win_t = fmod(_win_t + delta * WIN_FPS, float(WIN_FRAMES))
		w.frame = int(_win_t)

	var d: Dictionary = toy_data[Global.mama_cow]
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
		Global.mama_cow == Global.player_view_cam
		and Global.power_used.cam_is_use.is_use
	)
