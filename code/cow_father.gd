extends Sprite2D

## 挂在 player/cam/display_screen/cow_father 上 —— 监控画面里的**牛来爸**
##
## ## 他跟牛妈妈哪里一样、哪里不一样（用户令 2026-09-05）
##
##   一样：走风管、爬到你身后、**靠手电筒防御**（回头看，点他，扣 HP）、
##         被点退就重新绕回楼里。
##   不一样：**他不走两边、不碰门。** toy_data 里根本没有 6/7/8/9
##         （西/东走廊、西/东楼梯厅）—— 那四间是通往左右两扇门的必经之路，
##         没有它们，他这辈子不会出现在门口，关门对他也毫无意义。
##         他唯一的进攻路线是 1..5/10/11 -> 风管 12..15 -> 16（你身后）。
##   还不一样：**没买就永远不出现。** 见 _ready() 里那道总闸。
##
## 走位表（`toy_data[*].next_path`）是**用户自己填的平衡数据**，
## 这个脚本只负责按它走 —— 别去"顺手优化"那几串数字。
##
## ## 贴图的规矩（跟另外四只完全一样）
##
## 每个机位的贴图都是**单独渲染的抠图**：玩偶放进房间的 3D 场景里、
## 用房间自己的相机和灯渲的（art/script/build_char.py 的 `cow_father` 那条 +
## post_char.py）。所以：
##   · scale 一律 (1, 1) —— 抠图本来就是房间图的原尺寸，缩放会立刻穿帮
##   · px 是 art/render/char/cow_father/_place.json 里那张图的**中心**
##     （`cx`/`cy`，不是左上角的 `x`/`y`）—— 这个 Sprite2D 是 centered 的。别手改
##   · 每张只在它那一间、那一个站位成立，玩偶不能在房间内移动
##
## px 的单位是**房间图上的像素**（1280x720，原点在左上角），不是节点局部坐标。
## 运行时按 display_room 自己的 position/scale 换算，所以 display_screen / cam
## 怎么挪、怎么缩放，这张表都不用跟着改。
##
## 风管那 4 张（12..15）里他是**爬着**的，贴图本身就是爬姿。

## **这一行在对象被创建那一刻只跑一次**，之后 Global 里的值再怎么变都不看
## —— 所以难度必须在 change_scene_to_file() 之前摆好（见 global.gd 的
## set_toy_speed 那段说明）。
var speed := Global.father_speed


# ============================================================ 没买就不存在
## 商店里那件「牛来爸」买没买（PlayersData 的 `papa` 旗标）。
##
## **用户令 2026-09-05：「玩家如果没有买，那么直接一直不显示」。**
## 所以这不是"难度调成 0"那种软停 —— 是整个角色不存在：
##   · `_ready()` 里直接 return，`moves()` 一次都不启动
##   · `_process()` 关掉，`visible` 钉死 false（不然 Global.father_cow 的初值
##     是 3，玩家翻到 03 号机位就会看见一只没买过的牛）
##   · 身后那张贴图也一并藏起来
##
## 只在 `_ready()` 读一次存盘：一局之内买不了东西（商店在 2F，值班时进不去），
## 每帧去查存档只是白花开销。
var _owned := false


# ============================================================ 身后那只：点一下 -1 HP
## 回头看的时候，站在你身后的那只牛来爸
## （main.tscn: background_look_back/cow_father_in_window）。
##
## **他是另一个节点，不是这个脚本挂着的那个。** 这个脚本挂在平板监控画面上，
## 身后那只挂在回头看的背景底下 —— 同一个角色的两张不同贴图、两个不同图层。
## 所以点击判定要**拿那个节点去算**，不能判自己。
##
## 路径按层级数出来：cow_father -> display_screen -> cam -> player -> 场景根。
const WINDOW_COW := ^"../../../../background_look_back/cow_father_in_window"

## 牛妈妈那只的路径。**只用来错开站位**（见 _pick_x），不碰她的显示。
const MAMA_COW := ^"../../../../background_look_back/mama_cow_in_window"

## 身后那只的贴图**不是一张静帧，是 5x4 的雪碧图**（20 帧循环），
## art/script/build_look_back_char.py 渲的、post_look_back.sheet() 拼的。
## 他一出现就一直循环播，跟牛妈妈同一个规矩。
##
## **他的循环跟她的来路不同**：她那个 glb 自带 4 段骨骼动画，取的是 Idle；
## 他这副骨架是我们自己绑的（art/script/build_papa.py），**一段 action 都没有**，
## 所以那 20 帧是刚体摇摆（绕世界 Y 倾倒 ±2.5 度 + 扭头 ±6 度 + 起伏）渲的。
## 看着都是"站在那儿轻轻晃"，但别拿她那套参数来推他的。
##
## 这四个数必须跟 post_look_back.py 跑完打印出来的那一行一致。
const WIN_COLS := 5
const WIN_ROWS := 4
const WIN_FRAMES := 20
const WIN_FPS := 10.0

## 身后那只的播放头，单位是"帧"。用累加时间而不是每帧加一格 ——
## 后者的播放速度会跟着游戏帧率走。
var _win_t := 0.0

## 判定用的 alpha 阈值。跟牛妈妈同一档：他也是密实的一整只，
## 但外接矩形四角是空的（两只角之间那一块），所以还是按像素判。
## 手电筒的命中判定（**三只共用**，圈的大小跟手电等级走）。
const TORCH := preload("res://code/torch_hit.gd")

## 判定用的 alpha 阈值和圈的大小都在 `code/torch_hit.gd` 里。
## **这里不再留副本** —— 留了就是一份迟早跟真相不同步的数。

## 点几下才退走。**跟牛妈妈一样是 5**（用户令：「手电筒防御和牛妈妈一样」）。
const HP_FULL := 5

var HP := 0

var _win_cow: Sprite2D


## 找身后那只。缓存住；节点被换掉时会自己重新找。
func _window_cow() -> Sprite2D:
	if is_instance_valid(_win_cow):
		return _win_cow
	_win_cow = get_node_or_null(WINDOW_COW) as Sprite2D
	return _win_cow


## 鼠标点在**身后那只**身上才算，扣 1 点 HP。
##
## 用 _unhandled_input 不用 _input：底边那几条横条（tab_raise / tab_lower /
## tab_turn）都是 TextureButton，gui 事件先过它们；走 _input 的话，点"转身"
## 那一下会顺手把他也打一下。
##
## 不用判是不是正回头看：朝前时相机在 y=0，而他挂在 y=2076 的
## background_look_back 底下，get_global_transform_with_canvas() 已经把相机
## 算进去了，屏幕坐标反算回去落在贴图外面，_hit 自然是 false。
## 举着平板时也不用管：player/cam/input_block 那层 Control 把点击全吃了。
##
## 跟手电筒不打架：look_back.gd 是每帧轮询 Input.is_mouse_button_pressed、
## 不吃事件，所以按下这一下**既**点亮手电筒**又**打中他，正是想要的。
##
## **跟牛妈妈同时在场时不会互相偷伤害**：两个脚本各判各的节点，
## 谁的贴图在光标底下、并且那一点不透明，谁才掉血。真叠在一起的那几个像素上
## 两只会一起掉 —— 认了，比"随机只有一只掉"讲得通。
func _unhandled_input(e: InputEvent) -> void:
	if not _owned:
		return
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


## 走位表。**next_path 那几串是用户填的，别动**（用户令 2026-09-05）。
##
## 注意这里**没有 6/7/8/9** —— 走廊和楼梯厅是通往两扇门的路，他不走门。
## 14/15（风管南段）的下一站只能是 16 = 你身后，这跟牛妈妈是同一个收口。
var toy_data := {
	1: {  # 报告厅讲台
		"next_path": [2,3,12,12,12],
		"px": Vector2(344.5, 361.5),
		"texture": preload("res://2d/char/cow_father/cam01_stage.png"),
		"scale": Vector2(1, 1),
	},
	2: {  # 食堂
		"next_path": [3,4,5,11,10],
		"px": Vector2(470.0, 414.0),
		"texture": preload("res://2d/char/cow_father/cam02_dining.png"),
		"scale": Vector2(1, 1),
	},
	3: {  # 学生活动室
		"next_path": [1,2,4,13,13,13],
		"px": Vector2(574.5, 354.0),
		"texture": preload("res://2d/char/cow_father/cam03_party.png"),
		"scale": Vector2(1, 1),
	},
	4: {  # 后台/器材间
		"next_path": [2,3,10],
		"px": Vector2(800.5, 400.0),
		"texture": preload("res://2d/char/cow_father/cam04_backstage.png"),
		"scale": Vector2(1, 1),
	},
	5: {  # 后厨
		"next_path": [2,11,14,14,14],
		"px": Vector2(704.0, 432.5),
		"texture": preload("res://2d/char/cow_father/cam05_kitchen.png"),
		"scale": Vector2(1, 1),
	},
	10: {  # 储藏室
		"next_path": [4,2,11,15,15,15,15],
		"px": Vector2(431.5, 369.5),
		"texture": preload("res://2d/char/cow_father/cam10_storage.png"),
		"scale": Vector2(1, 1),
	},
	11: {  # 电竞/休闲房
		"next_path": [2,4,5,10,14,14,14,14,15,15,15,15],
		"px": Vector2(616.0, 396.5),
		"texture": preload("res://2d/char/cow_father/cam11_arcade.png"),
		"scale": Vector2(1, 1),
	},
	12: {  # 风管 西北段
		"next_path": [1,5,11,14,14,14,14,14],
		"px": Vector2(635.0, 357.0),
		"texture": preload("res://2d/char/cow_father/cam12_vent_nw.png"),
		"scale": Vector2(1, 1),
	},
	13: {  # 风管 东北段
		"next_path": [2,10,11,15,15,15,15,15],
		"px": Vector2(648.0, 357.5),
		"texture": preload("res://2d/char/cow_father/cam13_vent_ne.png"),
		"scale": Vector2(1, 1),
	},
	14: {  # 风管 西南段
		"next_path": [16],
		"px": Vector2(638.0, 348.5),
		"texture": preload("res://2d/char/cow_father/cam14_vent_sw.png"),
		"scale": Vector2(1, 1),
	},
	15: {  # 风管 东南段
		"next_path": [16],
		"px": Vector2(636.0, 328.5),
		"texture": preload("res://2d/char/cow_father/cam15_vent_se.png"),
		"scale": Vector2(1, 1),
	},
	16: {  # **不是机位** —— 已经爬到你身后了，监控上看不见（texture = null），
		   # 靠 background_look_back 底下那张雪碧图显示。
		"next_path": [],
		"px": Vector2(636.0, 328.5),
		"texture": null,
		"scale": Vector2(1, 1),
	}
}


# ---------------------------------------------------------------- 跳杀
## 这只玩偶的跳杀贴图：5120x3200 的 4x4 雪碧图，单帧 1280x800，
## **带 alpha、只有牛没有背景**（art/script/build_jumpscare.py 渲的，
## 角色 key 是 cow_father —— `headless.py -- jumpscare cow_father`
## + `post_jumpscare.py cow_father`）。帧序行优先，frame 直接就是 0…15。
##
## 用 preload 不用 load：跳杀最忌讳"触发了顿一下才出来"，必须编译期解析、
## 开局就驻留。**代价是没买他的玩家也白占这份显存**（20 MB 上下）。
## 想省的话把这张图的导入设置改成 VRAM Compressed（0.6 秒的剧烈运动看不出
## 块状瑕疵），别改成运行时 load()。
const JS_SHEET := preload("res://2d/fx/jumpscare/cow_father.png")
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
## 以脚本为准，场景里的属性只是给编辑器看的，免得两边对不上。
##
## **几只共用 player/jumpscare 一个节点。** 谁先抓到人谁先设贴图；
## `_js_playing` 只挡得住自己重入，挡不住别人 —— 但那一刻 Global.running
## 已经是 false、场景马上要换掉，另一只再触发也没有实际后果。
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
	Global.play_jumpscare_sfx("father")
	js.visible = true

	# 锁视角。cam_blocking() 已经把 cam_busy 算进去了，player.gd 会立刻停止转头。
	Global.cam_busy = true
	# 钟停在死亡这一刻。Global 是 autoload，切到结算屏之后它的 _process 照样在跑，
	# 不停的话结算屏上那个"几点死的"会自己往前走。
	Global.running = false

	# 一帧一个 create_timer，**不按游戏帧走** —— 必须是固定时长，
	# 因为音效要跟它对齐、后面还接 game over。
	# 1/24 = 41.7ms 比任何正常刷新率的一帧都长，所以 create_timer 不会被压帧。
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
	# 主场景一起被释放 —— 所以它**必须是最后一句**。
	get_tree().change_scene_to_file("res://game_over.tscn")


## 找 player/jumpscare。
##
## 不写死 "../../../jumpscare"：这个项目里监控那几个节点已经被挪过两次层级，
## 写死路径每次都得跟着断。从场景根按名字找，缓存住。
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
## 跳杀正演着，玩家把鼠标挪到屏幕底部那两条悬停条上，平板照样会翻上来。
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
	# ---- 总闸：没买就整个人不存在（用户令 2026-09-05）----
	# 放在**最前面**，任何别的初始化之前。
	_owned = PlayersData.has_papa()
	var w := _window_cow()
	if not _owned:
		visible = false
		if w != null:
			w.visible = false
		# **return 之前先把 Global 那个位置摆回"不在场"。**
		# father_cow 是 toy_radar / yunque_detect 在读的公共状态，
		# 留着 16 会让面板报"他在你身后"。
		Global.father_cow = 3
		set_process(false)
		return

	# **网格以脚本为准**，场景里那两个值只是给编辑器预览用的。
	if w != null:
		w.hframes = WIN_COLS
		w.vframes = WIN_ROWS
		w.frame = 0
		w.visible = false
	if speed > 0:
		# 起点跟 global.gd 的 start_night() 里 `father_cow = 3` 一致 ——
		# 不一致的话，从结算屏 RETRY 回来他会接着上一局死掉时的位置继续走。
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


## 他站到你身后的哪个横向位置。**跟牛妈妈错开**。
##
## 她那句是 `randf_range(-250, 250)`（background_look_back 的局部像素）。
## 他要是也这么摇一次，两只有相当概率落在同一片，看着像一个人长了两对角。
## 所以：她**正在**身后的话，就取她那一侧的对面 —— 她在左他就在右。
## 她不在，整条都归他。
##
## 用 signf 而不是"她的 x 减一个固定值"：后者在她靠边站时会把他推出画外。
const WIN_X := 250.0        ## 横向可摆范围（局部像素，±这个数）
const WIN_X_MIN := 90.0     ## 让开她时至少离中线这么远，免得还是贴在一起
const WIN_Y := Vector2(52.0, 74.0)   ## 纵向抖一点点，别每次都站同一条线


func _pick_x() -> float:
	var mama := get_node_or_null(MAMA_COW) as Sprite2D
	if mama == null or not mama.visible:
		return randf_range(-WIN_X, WIN_X)
	# 她在左（x<0）他就去右半边，反之亦然。她正好在 0 时 signf 给 0 ——
	# 那就随便挑一边，别让区间塌成一个点。
	var side := signf(mama.position.x)
	if side == 0.0:
		side = -1.0 if randf() < 0.5 else 1.0
	return randf_range(WIN_X_MIN, WIN_X) * -side


## 一步走位。`loc` = 他**现在在哪**；这个函数负责等一会儿，然后挪到下一站。
##
## 递归调用自己，没有出口 —— 靠场景被释放来结束（跳杀 / 天亮 / 断电都会切场景）。
## 这是这个工程里几只玩偶共同的写法，别改成 while 循环：中间那几处 await
## 醒来时节点可能已经脱离场景树了，靠 `is_inside_tree()` 逐个挡住才是安全的。
func moves(loc):
	var bd = 20 - speed
	var ct = 0
	if loc == 16:
		# ---- 已经爬到你身后。回头看 + 点他 HP_FULL 下才退走 ----
		var w := _window_cow()
		if w == null:
			# 场景里没有那张贴图（比如被改名了）——**别在这儿卡死**，
			# 直接当作被赶走，退回楼里重绕。
			Global.father_cow = [1, 2, 3].pick_random()
			moves(Global.father_cow)
			return
		w.position = Vector2(_pick_x(), randf_range(WIN_Y.x, WIN_Y.y))
		HP = HP_FULL
		w.visible = true
		var ct2 = 0
		# 撑住的时长跟难度反比：speed 越大给的窗口越短。
		# `Global.hour` 那一项让后半夜更急 —— 跟另外几只同一套节奏公式。
		while ct2 <= 500 + 1000 / (speed * (1 + Global.hour / 10.0)):
			await get_tree().create_timer(0.02).timeout
			if not is_inside_tree():
				return
			if HP <= 0:
				w.visible = false
				# **走之前把位置写回去。** 不写的话 father_cow 会一直停在 16，
				# 而贴图已经藏了 —— 心灵感应面板和回声探测会一直报"他在你身后"，
				# 直到下一步走完（好几秒）。
				Global.father_cow = [1, 2, 3].pick_random()
				moves(Global.father_cow)
				return
			ct2 += 1
		jumpscares()
		return

	await get_tree().create_timer(randf_range(4.5, 5)).timeout
	# 这一道其实被下面那道盖住了（中间没有 await），但五只写成一模一样，
	# 省得以后谁改这段还得重新推一遍"哪次 await 由哪道护栏兜着"。
	if not is_inside_tree():
		return
	while true:
		if randi_range(1, 20) <= speed and ct >= bd:
			break
		ct += 1
		await get_tree().create_timer(
				randf_range(1.0, 2.0) / (1 + Global.hour / 10.0)).timeout
		# **循环里这次 await 之后也要判**（2026-09-06 补）。原来只有循环外面
		# 那一道 —— 但 bd 最多 20 轮、每轮 1~2 秒，这一段能跑四十秒上下，
		# 中途被摘树的话下一轮的 `get_tree().create_timer` 先炸，
		# 根本走不到循环外面。另外四只是照这个文件抄的，一起补齐了。
		if not is_inside_tree():
			return
	# await 醒来时整棵主场景可能已经被换掉了（跳杀结束会切到结算屏）。
	# 节点这时已经脱离场景树、但还没真正 free，协程照样会被唤醒，
	# 于是 get_tree() 是 null，下一句 create_timer 直接报
	# "Cannot call method 'create_timer' on a null value"。
	if not is_inside_tree():
		return
	$"../screen_vibe_toy_move".visible = true

	# **这里没有 loc==7 / loc==9 那两支。** 那是"蹲在门口，门开着就进来抓人"，
	# 而他根本走不到 7/9（toy_data 里没有那两间）——
	# 用户令：牛来爸不走两边、不走门。他只有风管这一条路。
	Global.father_cow = toy_data[loc]["next_path"].pick_random()
	await get_tree().create_timer(randf_range(0.1, 0.2)).timeout
	if not is_inside_tree():
		return
	$"../screen_vibe_toy_move".visible = false
	moves(Global.father_cow)


func _process(delta: float) -> void:
	if not _owned:
		return                       # 没买 —— 一帧都不画（_ready 里也关了 _process）

	# ---- 身后那只：**只要他在那儿就一直循环播**，不重置播放头。
	# 每次现身都从第 0 帧开始的话，会看出"他是刚被打开的"；接着上次的相位
	# 继续摆才像他一直在那儿。visible 由 moves() 的 loc==16 那一支开关。
	var w := _window_cow()
	if w != null and w.visible:
		_win_t = fmod(_win_t + delta * WIN_FPS, float(WIN_FRAMES))
		w.frame = int(_win_t)

	var d: Dictionary = toy_data[Global.father_cow]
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
		Global.father_cow == Global.player_view_cam
		and Global.power_used.cam_is_use.is_use
	)
