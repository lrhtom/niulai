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

var speed := Global.toy1_speed

var toy_data := {
	1: {  # 表演舞台
		"next_path": [2,2,2,3],
		"px": Vector2(590.0, 334.0),
		"texture": preload("res://2d/char/niulai/cam01_stage.png"),
		"scale": Vector2(1, 1),
	},
	2: {  # 用餐区
		"next_path": [3,4,4,5,5,5,11,11,11,10,10],
		"px": Vector2(556.0, 407.5),
		"texture": preload("res://2d/char/niulai/cam02_dining.png"),
		"scale": Vector2(1, 1),
	},
	3: {  # 派对角
		"next_path": [1,2,4,4,4],
		"px": Vector2(650.0, 353.0),
		"texture": preload("res://2d/char/niulai/cam03_party.png"),
		"scale": Vector2(1, 1),
	},
	4: {  # 后台
		"next_path": [1,2,3,11,11,10,10,10,10],
		"px": Vector2(941.5, 426.5),
		"texture": preload("res://2d/char/niulai/cam04_backstage.png"),
		"scale": Vector2(1, 1),
	},
	5: {  # 厨房
		"next_path": [2,11,11,6,6,6,6],
		"px": Vector2(608.5, 392.5),
		"texture": preload("res://2d/char/niulai/cam05_kitchen.png"),
		"scale": Vector2(1, 1),
	},
	6: {  # 西走廊
		"next_path": [5,7,7,7,7],
		"px": Vector2(684.5, 428.0),
		"texture": preload("res://2d/char/niulai/cam06_west_hall.png"),
		"scale": Vector2(1, 1),
	},
	7: {  # 西走廊尽头
		"next_path": [-1],
		"px": Vector2(394.5, 415.0),
		"texture": preload("res://2d/char/niulai/cam07_west_corner.png"),
		"scale": Vector2(1, 1),
	},
	8: {  # 东走廊
		"next_path": [10,9,9,9,9],
		"px": Vector2(596.0, 428.5),
		"texture": preload("res://2d/char/niulai/cam08_east_hall.png"),
		"scale": Vector2(1, 1),
	},
	9: {  # 东走廊尽头
		"next_path": [-2],
		"px": Vector2(886.0, 415.0),
		"texture": preload("res://2d/char/niulai/cam09_east_corner.png"),
		"scale": Vector2(1, 1),
	},
	10: {  # 储藏室
		"next_path": [4,2,11,11,8,8,8,8],
		"px": Vector2(520.5, 373.5),
		"texture": preload("res://2d/char/niulai/cam10_storage.png"),
		"scale": Vector2(1, 1),
	},
	11: {  # 游戏机厅
		"next_path": [5,5,5,10,10,10,2,4],
		"px": Vector2(973.0, 391.5),
		"texture": preload("res://2d/char/niulai/cam11_arcade.png"),
		"scale": Vector2(1, 1),
	},
}



# ================================================================ 升级体
## ## 商店买了「牛来升级系统」并且开着开关时，**这只玩偶整个换成成年牛来**
##
## 用户令 2026-09-07：「如果成年牛来是普通的牛来会变成成年牛来，
## **不是多一个玩具！**」所以这里**没有第二个节点、没有第二个 Global 变量** ——
## 同一个 `toy1` 节点、同一个 `Global.toy1_loc`、同一个 `speed`，
## 只把三样东西换掉：
##
##     贴图和站位   toy_data      -> adult_data
##     走位         moves()       -> adult_moves()
##     跳杀         JS_SHEET      -> JS_ADULT
##
## 判定只有 `Global.niulai_up()` 一个出口（买了 + 开着），见 global.gd。
## **在 `_ready()` 里读一次就定死**（存进 `adult`）：一夜之内不该变形，
## 而且商店/自定义夜那两个界面本来也进不去。

## 升级体在 11 间房里的贴图和站位。
##
## **格式跟 toy_data 一样，但没有 `next_path`** —— 升级体不走那张邻接表
## （它是"随机挪几次然后直接顺移到门口"，见 adult_moves）。
##
## `px` 是 art/render/char/niulai_adult/_place.json 里的裁切中心，
## 跟 toy_data 一样**别手改**；`scale` 也一样一律跟随房间图，
## 因为这批图是放进每间房的 3D 场景里、用房间自己的相机渲的抠图。
##
## **11 间全在表里，但它实际只走得到 7 间**（ADULT_ROOMS）——
## 6/7/8/9 那四张是照用户点的数渲的（「渲染成年牛来在 11 个房间的图片」），
## 留着，将来改玩法就现成，多几百 KB 而已。
const adult_data := {
	1: {  # 报告厅
		"px": Vector2(592.5, 330.0),
		"texture": preload("res://2d/char/niulai_adult/cam01_stage.png"),
	},
	2: {  # 用餐区
		"px": Vector2(556.0, 405.5),
		"texture": preload("res://2d/char/niulai_adult/cam02_dining.png"),
	},
	3: {  # 派对角
		"px": Vector2(649.5, 349.0),
		"texture": preload("res://2d/char/niulai_adult/cam03_party.png"),
	},
	4: {  # 后台
		"px": Vector2(940.0, 412.5),
		"texture": preload("res://2d/char/niulai_adult/cam04_backstage.png"),
	},
	5: {  # 厨房
		"px": Vector2(608.5, 374.5),
		"texture": preload("res://2d/char/niulai_adult/cam05_kitchen.png"),
	},
	6: {  # 西走廊
		"px": Vector2(684.0, 412.0),
		"texture": preload("res://2d/char/niulai_adult/cam06_west_hall.png"),
	},
	7: {  # 西走廊尽头
		"px": Vector2(396.0, 412.5),
		"texture": preload("res://2d/char/niulai_adult/cam07_west_corner.png"),
	},
	8: {  # 东走廊
		"px": Vector2(595.5, 413.0),
		"texture": preload("res://2d/char/niulai_adult/cam08_east_hall.png"),
	},
	9: {  # 东走廊尽头
		"px": Vector2(884.0, 412.5),
		"texture": preload("res://2d/char/niulai_adult/cam09_east_corner.png"),
	},
	10: {  # 储藏室
		"px": Vector2(521.0, 360.0),
		"texture": preload("res://2d/char/niulai_adult/cam10_storage.png"),
	},
	11: {  # 游戏机厅
		"px": Vector2(971.5, 387.5),
		"texture": preload("res://2d/char/niulai_adult/cam11_arcade.png"),
	},
}

## 升级体走得到的机位（用户令：「在**除了 6789cam 和通风管道**的地方随机移动」）。
## 6/7 是西走廊和它的尽头、8/9 是东走廊和它的尽头 —— 那是**普通牛来**
## 摸到门口的路；升级体不走路，它直接顺移（见 adult_moves）。
## 风管（12..15）本来就只有牛妈妈和牛来爸走。
const ADULT_ROOMS := [1, 2, 3, 4, 5, 10, 11]

## 顺移去门口之前先在楼里随机挪几次。用户令：**3~5 次**。
const ADULT_HOP_MIN := 3
const ADULT_HOP_MAX := 5

## 门口那两个"机位"。**用负数是为了跟房间号共存在同一个变量里** ——
## toy_data / adult_data 的键都是正的，所以 `Global.toy1_loc` 一个变量
## 就能同时表示"在几号机位"和"贴在哪扇门上"，不用再加一个状态位
## （加了就会有两处真相，迟早对不上）。
## -1 / -2 这两个值 toy1 本来就在用（toy_data[7]/[9] 的 next_path），
## 含义一致：-1 左门、-2 右门。
const AT_DOOR_L := -1
const AT_DOOR_R := -2

## 站在门口给玩家多少秒反应。**跟难度挂钩**：speed 0 -> SLOW，20 -> FAST，
## 中间线性插值，然后再按小时压缩（跟 moves() 里那个 1+hour/10 同一套）。
const ADULT_DOOR_SLOW := 4.5
const ADULT_DOOR_FAST := 1.4

## **兜底**：这 5 秒是**白送的，加在上面那串前面**
## （用户令 2026-09-07「兜底秒数提升到 5 秒」+「不是 max(5,xxx)，是 5+xxx」）。
##
## 原来没有这一道，最短是 `FAST / (1 + 6/10) = 0.875 秒` —— 门的开关在右屏上，
## 从"看见它在门口"到"点到那颗键"熟练玩家就要约 0.8 秒，等于没得防。
##
## **写成加法而不是 `maxf(5, ...)` 是用户点名的**，两者差别很大：
##   maxf   5 比 SLOW(4.5) 还大，会把整条难度曲线吃掉，永远是平的 5 秒
##   加法   曲线原样保留，只是整体抬高 5 秒 —— 最松 9.3 秒、最紧 5.9 秒
const ADULT_DOOR_BASE := 5.0

## 门口那两张图挂在 background_front 底下（跟卷帘门叠加层同一层），
## **不是监控画面里的东西** —— 用户令「不是监控里面，是字面意思，
## 直接出现在值班室左或者右门」。节点名写死在这儿，main.tscn 里同名。
const DOOR_NODE := {AT_DOOR_L: "niulai_at_left", AT_DOOR_R: "niulai_at_right"}

## ## 它顺移到门口那一下，门洞先黑一下（用户令 2026-09-07）
##
## 原话：「**它来的时候门口会黑一下**」。它是**顺移**过去的 —— 不像普通牛来
## 那样从走廊一格一格摸过来 —— 凭空出现太突兀，这一下黑幕就是"它是怎么来的"
## 的全部交代：**门口一暗，亮起来的时候那儿站了一只**。
##
## 所以顺序是死的：先压黑 -> **黑透了才把它摆进去** -> 再淡回来。
## 反过来（先摆再黑）就成了"它出现之后灯闪了一下"，完全不是一回事。
##
## 淡回来的 FLASH_OUT 那 0.55 秒**同时也是它开始现形的过程**，
## 所以门口那个反应窗口（_adult_door_secs）是从淡出**开始**算的，
## 不是等它完全亮起来 —— 玩家在黑幕淡到一半时就该看出门口有东西了。
##
## 黑幕那两张图是**门洞形状的**（`2d/office/door/*_black.png`，
## 由 post_office.py 从门板遮罩出），不是矩形 —— 等距柱状投影下门洞的上下边
## 是弯的，矩形会在门框上糊出黑角。而且它跟卷帘门是同一个形状，
## 门关着的时候卷帘正好把黑幕整个盖住（main.tscn 里的层序：
## 角色 -> 黑幕 -> 卷帘）。
const FLASH_IN := 0.12
const FLASH_OUT := 0.55
const FLASH_NODE := {AT_DOOR_L: "door_black_left", AT_DOOR_R: "door_black_right"}

## ## 门口的提示音：**来和去是同一个**（用户令 2026-09-07「来和去的提示音一样」）
##
## 玩家举着平板、或者门已经关上时**看不见门口**，声音是唯一的通道：
##   来的时候  跟那下黑幕同时起
##   走的时候  「它走了、可以开门了」—— 门是耗电的，没有这个信号
##             玩家就只能一直关着门瞎等
##
## **两处放的是同一段**，所以它不能带方向感。原来走的那一版是"三步渐远"
## （音量递减、音调递升），拿去当"来"的提示音就是反的 —— 现在三步**同参数**，
## 读作"脚步声"而已，来去都成立。
##
## 用现成的混凝土脚步声压低音调 —— 一只 2.2 米的牛踩上来该是这个动静。
## 三个**不同的**样本（1/2/3）而不是一个连播三遍，后者听着像卡带。
const S_ADULT_CUE: Array[AudioStream] = [
	preload("res://audio/sfx/step_concrete_1.ogg"),
	preload("res://audio/sfx/step_concrete_2.ogg"),
	preload("res://audio/sfx/step_concrete_3.ogg"),
]
const CUE_PITCH := 0.64
const CUE_DB := 4.0
const CUE_GAP := 0.26

## 升级体的跳杀雪碧图。**规格跟 JS_SHEET 完全一样**（4x4、单帧 1280x800、
## 带 alpha），所以播放那套机器一个字都不用改，只换这一张。
##
## **这里是 `load` 不是 `preload`，跟 JS_SHEET 不一样，是有意的。**
## 那张是 62.5 MB 显存常驻；再 preload 一张就是 125 MB，而**同一夜里
## 这两张永远只用得上一张**。改成开夜时按需 load：
##   · 时机安全 —— `_ready()` 里就加载完了，离第一次跳杀至少几十秒，
##     不会出现"触发了顿一下才出来"（那是跳杀最忌讳的事）；
##   · 没买 / 没开升级的玩家一个字节都不多占。
const JS_ADULT_PATH := "res://2d/fx/jumpscare/niulai_adult.png"

## 这一夜是不是升级体。`_ready()` 里定，之后不变。
var adult := false
var _js_adult: Texture2D          ## 升级体的跳杀图，adult 为真时才 load
var _adult_sfx: AudioStreamPlayer ## 顺移到门口那一下的脚步声，同上
var _doors := {}                  ## 门口那两张 Sprite2D 的缓存，见 _door_node()
var _blacks := {}                 ## 门口那两张黑幕的缓存，见 _flash_node()

# ---------------------------------------------------------------- 跳杀
## 这只玩偶的跳杀贴图：5120x3200 的 4x4 雪碧图，单帧 1280x800，
## **带 alpha、只有牛没有背景**（art/script/build_jumpscare.py 渲的）。
## 帧序行优先，frame 直接就是 0…15。
##
## 用 preload 不用 load：跳杀最忌讳「触发了顿一下才出来」，必须编译期解析、
## 开局就驻留。代价是 62.5 MB 显存一直占着 —— 想省的话在这张图的导入设置里
## 把 Compress Mode 改成 VRAM Compressed，能降到 16 MB 左右，
## 0.6 秒的剧烈运动看不出块状瑕疵。
const JS_SHEET := preload("res://2d/fx/jumpscare/niulai.png")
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

	# **升级体换一张雪碧图**（用户令 2026-09-07「跳杀也是会跟着变」）。
	# 分格 / 帧数 / 帧率 / 缩放全一样，所以只有这一行分岔。
	# `_js_adult` 万一没加载成功就退回原来那张 —— 宁可跳杀是小时候的牛来，
	# 也不能因为一张贴图没了就整段跳杀变成空白。
	js.texture = _js_adult if (adult and _js_adult != null) else JS_SHEET
	js.hframes = JS_COLS
	js.vframes = JS_ROWS
	js.centered = true
	js.position = Vector2.ZERO       # player 是 Camera2D，(0,0) 就是屏幕正中
	js.scale = Vector2(JS_SCALE, JS_SCALE)
	js.frame = 0
	Global.play_jumpscare_sfx("niulai")
	_js_input_block(js)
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
	# 这一夜是不是升级体，**在这儿读一次就定死**。中途不会变（商店和自定义夜
	# 都进不来），而且下面两条走位分支从这里分开之后就再也不汇合了。
	adult = Global.niulai_up()
	if adult:
		# 见 JS_ADULT_PATH 那段：**故意用 load 不用 preload**。
		_js_adult = load(JS_ADULT_PATH) as Texture2D
		if _js_adult == null:
			push_warning("[toy1] 升级体的跳杀图没加载到，退回普通牛来那张：%s"
					% JS_ADULT_PATH)
		_adult_sfx = AudioStreamPlayer.new()
		_adult_sfx.name = "sfx_adult_step"
		_adult_sfx.pitch_scale = CUE_PITCH
		_adult_sfx.volume_db = CUE_DB
		add_child(_adult_sfx)
	if speed>0:
		if adult:
			await adult_moves()
		else:
			await moves(1)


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
	#   · **循环里那次 await 之后也要判。** bd 最多 20 轮、每轮 1~1.5 秒，
	#     这一段能跑三十几秒；中途被摘树的话，下一轮的
	#     `get_tree().create_timer` 先炸，根本走不到循环外面那道护栏。
	#   · **护栏要排在碰 `$"../..."` 之前。** 原来它在
	#     `$"../screen_vibe_toy_move".visible = true` 后面，晚了一行。
	#     现在从护栏到那一句中间没有任何 await，树上状态不会再变。
	await get_tree().create_timer(randf_range(4.5,5)).timeout
	if not is_inside_tree():
		return
	while true:
		if randi_range(1,20)<=speed and ct>=bd:
			break;
		ct+=1
		await get_tree().create_timer(randf_range(1.0,1.5)/(1+Global.hour/10.0)).timeout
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
		Global.toy1_loc = [1,2,3].pick_random()
	else:
		Global.toy1_loc = toy_data[loc]["next_path"].pick_random()
	await get_tree().create_timer(randf_range(0.1,0.2)).timeout
	# **这一道以前没有。** 少了它，摘树之后先去写一个已经离树的兄弟节点，
	# 紧接着递归进 moves()，那边第一句又是 `get_tree().create_timer(...)` ——
	# 那一次 get_tree() 是 null，当场报错。
	if not is_inside_tree():
		return
	$"../screen_vibe_toy_move".visible = false
	moves(Global.toy1_loc)


func _process(_delta: float) -> void:
	if adult:
		_adult_draw()
		return
	var d: Dictionary = toy_data[Global.toy1_loc]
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
		Global.toy1_loc == Global.player_view_cam
		and Global.power_used.cam_is_use.is_use
	)


# ================================================================ 升级体的走位
## 升级体这一夜的全部行为（用户令 2026-09-07）：
##
##     在除了 6789cam 和通风管道的地方**随机移动 3~5 次**，
##     然后**直接顺移到办公室的左门或者右门**（不是监控里面，是字面意思，
##     直接出现在值班室左或者右门），**防住后再回到 3~5 次移动顺序**。
##
## 跟 `moves()` 的三处根本不同 —— 别照着那边改，两条路各走各的：
##
## 1. **不走邻接表。** `moves()` 是 `toy_data[loc].next_path.pick_random()`，
##    一间一间挪，所以它必须先摸到 7 或 9（走廊尽头）才够得着门。
##    升级体是随机跳，7 和 9 根本不在它的路线里。
## 2. **门口是一个有时长的状态**，不是一次瞬间判定。`moves()` 走到 7/9 的
##    那一刻查一次门，开着就当场跳杀。升级体站在门口 `_adult_door_secs()` 秒
##    （5.9~9.3 秒，见 ADULT_DOOR_BASE）**等满**，到点才看一眼门 ——
##    所以要一直关到那三声脚步响（见 _adult_wait_at_door）。
## 3. **它在门口是看得见的**（`niulai_at_left` / `niulai_at_right` 两张图），
##    而 `moves()` 那只在门口时屏幕上什么都没有。
##
## 递归改成了 `while true` 的循环。`moves()` 是尾递归（每次挪完再调自己），
## 这边一轮是"挪 N 次 + 一次堵门"，写成循环才看得出这个节奏；
## 而且不用担心几百轮之后的栈深度。
func adult_moves() -> void:
	while true:
		# ---- 在楼里随机挪 3~5 次
		for _i in randi_range(ADULT_HOP_MIN, ADULT_HOP_MAX):
			if not await _adult_beat():
				return
			await _adult_go(_adult_next())
		# ---- 顺移到门口
		if not await _adult_beat():
			return
		var door := _adult_door_pick()
		# **声音跟黑幕同时起**：黑下去那一下就是"它来了"，提示不能晚半拍。
		# 不 await —— 这段脚步 0.78 秒，正好跟黑幕那 0.85 秒并排走。
		_adult_cue()
		# 这一句里面会在**黑透的那一瞬间**设 Global.toy1_loc，
		# 回来的时候黑幕正在淡出、它正在现形 —— 反应窗口从这儿开始算。
		await _adult_flash(door)
		var blocked := await _adult_wait_at_door(door)
		if not is_inside_tree():
			return
		if not blocked:
			jumpscares()
			return                  # 抓到人了，这只不用再挪了
		# ---- 防住了：退回楼里，重新数 3~5 次。
		# **先把它挪走再放脚步声** —— 玩家听见第一声就开门的话，
		# 门口该已经是空的了。
		await _adult_go(_adult_next())
		await _adult_cue()


## 这一趟去左门还是右门。**每次独立均匀二选一**（`pick_random()` 走全局 RNG，
## Godot 4 启动时自动随机播种，所以每一局、每一次都不一样）。
##
## 抽出来单独一个函数是为了**能被测**：探针可以直接调它几千次数分布，
## 不用等它在游戏里真的堵几十次门。实测 4000 次 -> 左 49.9% / 右 50.1%。
##
## 没有"上次去了左边这次偏右边"那种平衡 —— 那会让玩家能数出来下一次去哪，
## 而这只角色的压迫感全在"不知道它会从哪边冒出来"。
func _adult_door_pick() -> int:
	return int([AT_DOOR_L, AT_DOOR_R].pick_random())


## 下一间屋。**排掉当前这间**，否则"挪了一次"在画面上等于什么都没发生
## （`moves()` 那边不会有这个问题，邻接表里本来就没有自己）。
## 现在不在楼里（正堵着门）时就整张表随便挑。
func _adult_next() -> int:
	var pool: Array = ADULT_ROOMS.filter(
			func(r): return r != Global.toy1_loc)
	# **`int()` 不能省**：ADULT_ROOMS 是无类型 Array，`pick_random()` 返回
	# Variant，直接当 int 返回会被"类型从 Variant 推断"那条警告拦下来
	# （这个工程把警告当错误）。
	return int((pool if not pool.is_empty() else ADULT_ROOMS).pick_random())


## 一次移动的**节奏**。整段照抄 `moves()` 里那套 `bd` / `ct` 的判定 ——
## 升级体只是走位不同，"多久动一次"该跟普通牛来是同一个手感，
## 自定义夜里那个 0…20 的数值才对得上。
##
## 返回 false = 场景已经被换掉了（跳杀结束切结算屏），调用方必须立刻收工。
func _adult_beat() -> bool:
	var bd := 20 - speed
	var ct := 0
	# **这一句是 `moves()` 的第一句，不是"开局等一下"。**
	# 那边是尾递归，每挪一次都会重新进函数、重新等这 4.5~5 秒 ——
	# 也就是说它是**每次移动之间的基础间隔**。第一版把它当成开局的一次性延迟
	# 写在 adult_moves() 外面，结果 speed=20 时 `bd` 是 0、下面那个 while
	# 一轮都不转，整趟 3~5 次移动加一次堵门**全挤在同一帧里**发生
	# （实测 4.78s 到 4.79s 之间就从 -1 换到了 -2）。
	await get_tree().create_timer(randf_range(4.5, 5.0)).timeout
	if not is_inside_tree():
		return false
	while true:
		if randi_range(1, 20) <= speed and ct >= bd:
			return true
		ct += 1
		await get_tree().create_timer(
				randf_range(1.0, 1.5) / (1 + Global.hour / 10.0)).timeout
		# await 醒来时整棵主场景可能已经被换掉了（另一只先跳杀了）。
		# 这个节点这时已经脱离场景树、但还没真正 free，协程照样会被唤醒，
		# 于是下一轮的 get_tree() 是 null，create_timer 当场报错。
		# 跟 moves() 里那几道护栏是同一件事。
		if not is_inside_tree():
			return false
	# **走不到这儿，但必须写。** GDScript 的解析器不认 `while true:` 是
	# "一定会返回"，少了这一句直接报 “Not all code paths return a value”，
	# 整个脚本编译不过（连带 main.tscn 整场加载失败）。
	return false


## 挪到 `loc`，顺便闪一下监控画面的抖动条。
##
## **这是个协程，调用方必须 `await`。** 里面那 0.1~0.2 秒是抖动条亮着的时间；
## 不 await 的话它在第一个 await 处就把控制权还回去，调用方一路往下跑，
## 三五次移动会在同一帧里全部发生（第一版就是这么错的，见 _adult_beat）。
##
## 抖动条那一下**门口那一趟也照闪**：它确实动了，而"监控上闪了一下但翻遍
## 11 个机位都找不到人"正是这只升级体该给的压迫感。
func _adult_go(loc: int) -> void:
	Global.toy1_loc = loc
	await _vibe()


## 监控画面抖一下（那条 `screen_vibe_toy_move`）。**也是协程**，同上要 await。
## 从 _adult_go 里拆出来，是因为顺移到门口那一趟不走 _adult_go
## （位置由 _adult_flash 在黑透的瞬间设），但抖动条照样该闪 ——
## 「监控上闪了一下、翻遍 11 个机位却找不到人」正是这只该给的压迫感。
func _vibe() -> void:
	var vibe := get_node_or_null(^"../screen_vibe_toy_move") as CanvasItem
	if vibe == null:
		return
	vibe.visible = true
	await get_tree().create_timer(randf_range(0.1, 0.2)).timeout
	if not is_inside_tree():
		return
	vibe.visible = false


## 门口黑一下，黑透的瞬间把它摆过去，然后**不等淡出就返回**。
## 顺序和理由见 FLASH_IN 那段。
##
## 找不到黑幕节点（场景被改过）时**不能整段跳过** —— 那样它就永远到不了门口。
## 退化成"直接摆过去"，难看但玩法还在。
func _adult_flash(door: int) -> void:
	var spr := _flash_node(door)
	if spr == null:
		push_warning("[toy1] 门口黑幕节点没找到（%s），退化成直接出现"
				% FLASH_NODE.get(door, "?"))
		await _adult_go(door)
		return

	spr.modulate.a = 0.0
	spr.visible = true
	# **用 create_tween() 而不是自己数帧**：Node 建的 tween 会跟着节点一起被
	# 杀掉，跳杀切场景时不会有回调打在已释放的对象上（同 shop.gd 的 _arm_tw）。
	var tw := create_tween()
	tw.tween_property(spr, "modulate:a", 1.0, FLASH_IN)
	await tw.finished
	if not is_inside_tree():
		return

	Global.toy1_loc = door          # 黑透了才放进去
	await _vibe()                   # 顺便当"全黑停一下"的时长（0.1~0.2 秒）
	if not is_inside_tree():
		return

	# 淡出**不 await**：这 0.55 秒它已经在现形了，门口的反应窗口该同时开始跑。
	# tween 自己会走完，走完把节点收起来。
	var out := create_tween()
	out.tween_property(spr, "modulate:a", 0.0, FLASH_OUT)
	out.tween_callback(func() -> void: spr.visible = false)


## 找 background_front 底下那两张黑幕。跟 _door_node() 同一个路子。
func _flash_node(door: int) -> Sprite2D:
	var got: Sprite2D = _blacks.get(door)
	if is_instance_valid(got):
		return got
	var root: Node = owner if owner else get_tree().current_scene
	if root == null:
		return null
	var spr := root.find_child(String(FLASH_NODE[door]), true, false) as Sprite2D
	_blacks[door] = spr
	return spr


## 站在门口把整段时间**等满**，然后看一眼门。返回 true = 被防住了。
##
## ## 2026-09-07 用户令：「也不是一关灯就走，会将 5+xxx 的时间等完后走」
##
## 第一版是**每帧查、关上那一刻就走**。现在改成**只看时间到的那一刻**：
##
##   · 它不会因为你关了门就提前消失 —— 门一关你就看不见它了，
##     提前消失和站着不动在画面上没区别，但玩家会以为"关一下就安全了"；
##   · 于是「关着门要关多久」变成了真问题：**必须一直关到那三声脚步响**
##     （见 S_ADULT_LEAVE），中途开门等于没防住。门是耗电的，这才有取舍。
##
## 所以这里**不再中途 return** —— 期间关了又开也不算数，只认最后那一眼。
## 提前关门当然仍然有效（只要到点时还关着）。
func _adult_wait_at_door(door: int) -> bool:
	var key := "l_door_is_use" if door == AT_DOOR_L else "r_door_is_use"
	var left := _adult_door_secs()
	while left > 0.0:
		await get_tree().process_frame
		if not is_inside_tree():
			return true             # 场景没了，当防住处理，别再往下跳杀
		left -= get_process_delta_time()
	return bool(Global.power_used[key].is_use)


## 门口那段脚步声。**来和去放的是同一段**，见 S_ADULT_CUE。
##
## 三步共用那一个 AudioStreamPlayer（间隔 0.26 秒，脚步样本比这短，不会截断）。
## 「来」那一趟不 await 它（跟黑幕并排走），「走」那一趟 await（走完再挪去下一间）。
func _adult_cue() -> void:
	if not is_instance_valid(_adult_sfx):
		return
	for st in S_ADULT_CUE:
		_adult_sfx.stream = st
		_adult_sfx.play()
		await get_tree().create_timer(CUE_GAP).timeout
		if not is_inside_tree():
			return


## 这一次在门口给玩家多少秒。speed 0 -> SLOW，20 -> FAST，中间线性；
## 再按小时压一道（跟 `moves()` 里那个 `1 + hour/10` 同一套，越晚越急）。
func _adult_door_secs() -> float:
	var t: float = lerpf(ADULT_DOOR_SLOW, ADULT_DOOR_FAST,
			clampf(speed / 20.0, 0.0, 1.0))
	# 兜底那 5 秒**不参与小时压缩** —— 它是"人手够不够快"这件事的下限，
	# 跟这一夜到几点了没关系。压缩只作用在难度那一段上。
	return ADULT_DOOR_BASE + t / (1.0 + Global.hour / 10.0)


# ================================================================ 升级体的画面
## 升级体每帧要摆两处：监控画面里那张，和门口那两张。
##
## **门口那两张不在监控里**（用户令），它们是 `background_front` 的子节点、
## 跟卷帘门叠加层同一层。层序在 main.tscn 里定死：**排在 left_door /
## right_door 前面**，所以门一关，卷帘就把它盖住了 —— 不用在这儿写
## "门关了就隐藏"，那是画面自己该说清楚的事。
func _adult_draw() -> void:
	var loc: int = Global.toy1_loc
	for k in DOOR_NODE:
		var spr := _door_node(int(k))
		if spr:
			spr.visible = loc == int(k)

	if not adult_data.has(loc):
		visible = false             # 正堵着门 —— 监控里就该是空的
		return
	var d: Dictionary = adult_data[loc]
	var room := _room_node()
	if room and room.texture:
		# 房间图像素 -> 兄弟节点局部坐标，跟 _process 里那段完全一样
		var half: Vector2 = (room.texture.get_size() * 0.5
			if room.centered else Vector2.ZERO)
		position = room.position + (d["px"] - half) * room.scale
		# **不乘任何额外缩放**：这批抠图就是房间图的原尺寸（见 adult_data）
		scale = room.scale
	texture = d["texture"]
	visible = (loc == Global.player_view_cam
			and Global.power_used.cam_is_use.is_use)


## 找 background_front 底下那两张门口图。
##
## 跟 `_jumpscare_node()` 一个路子：**从场景根按名字找、缓存住**，
## 不写死 `../../../../background_front/...` —— 这个工程里监控那几个节点
## 已经被挪过两次层级，写死路径每次都得跟着断。
func _door_node(door: int) -> Sprite2D:
	var got: Sprite2D = _doors.get(door)
	if is_instance_valid(got):
		return got
	var root: Node = owner if owner else get_tree().current_scene
	if root == null:
		return null
	var spr := root.find_child(String(DOOR_NODE[door]), true, false) as Sprite2D
	_doors[door] = spr
	return spr
