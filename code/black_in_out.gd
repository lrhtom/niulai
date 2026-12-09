extends Sprite2D

## 全屏黑幕 —— 淡入淡出 + 挡鼠标
##
## 挂在各场景的 black_in_out（Sprite2D，贴图 2d/fx/light/torch_off.png 1408x896，
## scale 2.48 放大成 3491x2222，盖满 2560x1600 的视口还有富余）。
##
## **两件事：**
##   1. black_in() / black_out() 做淡入淡出。
##   2. 只要 visible == true 就把鼠标全吃掉，底下的按钮一律点不到。
##
## **为什么用 Tween 不用 `for` + create_timer(0.01)（旧写法）：**
##   · 定时器最短就是一帧 —— 0.01 秒根本等不到，实测 black_out(1) 跑了 2.74 秒，
##     换台机器帧率一变长度又不一样；
##   · 旧写法里 `i / int(100*times)` 是**整数除法**（调用方传的是 int 1），
##     全程只有 0 和 1 两个值，再乘 255 → alpha 在 255 和 0 之间硬切，从来没淡过；
##   · modulate.a 是 0.0~1.0 的浮点，不是 0~255 的字节，那个 *255 本身就是错的。


## 淡入淡出用的 Tween。存下来是为了**抢占**：淡出还没放完就调淡入，
## 得先把上一条 kill 掉，不然两条 Tween 会同时往 modulate:a 上写，画面抽搐。
var _fade: Tween

## 吃鼠标的那层。**Sprite2D 不是 Control、没有 mouse_filter，光靠它自己挡不住鼠标**
## —— 这条项目里已经踩过三回（cam.gd 的 input_block、四个玩偶的 _js_input_block）。
##
## 建成**自己的子节点**是关键：CanvasItem 的可见性是继承的，父节点 visible = false
## 时子节点跟着不可见，而**不可见的 Control 收不到鼠标事件**。于是"只有 visible=true
## 才挡鼠标"这条不用写任何开关逻辑，靠可见性继承自动成立 ——
## 谁在外面直接写 black_in_out.visible = true 也照样挡得住。
var _block: Control

## 电话稿 —— 五个夜晚，每晚一通。
##
## `word` 里放的是**翻译 key 不是文案**（PH_D<夜>_<行号>，文案在 i18n/ui.csv 的
## en / zh_CN 两列）。理由跟界面文字一样：term5x7 里一个汉字都没有，
## 把英文原句烤在这儿，中文档就只能显示英文。播的时候 `tr(d["word"])`。
##
## **英文行不能有逗号和感叹号**：term5x7.fnt 只有 69 个字形
## （空格 ' - . / 0-9 : ? A-Z a-z），断句只能用句号和破折号。
## 生成这张表的脚本里有断言卡这一条，改文案时别绕过去。
##
## `Audios` 全是 null —— 语音还没录。接播放器时按 key 找
## `audio/phone/ph_d<夜>_<行号>.ogg` 即可，字幕和音频天然对齐。
##
## **一句话一个元素**，没有跨条的半截话 —— 进度条是按「一条 = 一句」走的。
##
## 说话人是公司的**首席研究员**，也是给那批玩偶做训练的人（第 1 夜自报家门、
## 第 4 夜讲清楚身世）。整条剧情线：电影意外暴富 3000 倍 -> 老板雇了世界顶级的
## AI 训练师 -> 给以后的牛来娱乐集团训练乐园玩具 -> **逻辑和权重还没训练完**。
## 最后那句是全作的因果：玩偶不是闹鬼，是没调完的模型。第 5 夜结尾他私下说
## 那片子是靠低质量 + 互联网运气流量炸开的，他到现在也不觉得它配。
##
## 每夜的语气节拍：1 交代规则 / 2 干得不错 / 3 表现不错但别大意 /
## 4 身世 + 明天转正 / 5 恭喜 + 最后一天。**五通全部以「祝你好运」收尾。**
##
## 机制部分只讲两件事：今晚出哪些玩具、怎么防。
##
## **每一句都对着代码核过，不是照 HELP_* 那批文本抄的**（那批本身有错）。
## 登场顺序来自 global.gd 的 `NIGHT_SPEED` —— speed=0 时 `moves()` 里
## `randi_range(1,20) <= speed` 恒假，那个 while 永远不 break，玩偶一步都不走：
##
##     夜        1    2    3    4    5
##     牛来      -    -    1    2    3      第 3 夜才动，11 间全走，两扇门都来
##     豹子      1    2    3    4    5      只走 01 02 05 06 11 -> 07 -> 左门
##     狼        1    2    3    4    5      只走 02 03 04 10 11 -> 08 -> 09 -> 右门
##     牛来妈    -    -    -    1    2      房间 + 风管 12-15；14/15 的下一站只能是窗口
##     蛇        -    1    1    2    3      不上镜不碰门，只偷电；窗外 6 个位置之一
##
## **牛来爸（2026-09-05 加）不在这张表里出现，是有意的。** 他也在 NIGHT_SPEED
## 里（`father_speed`，1~6 夜都是 6），但**要在商店买了才上场** ——
## 没买的玩家整局都碰不到他（cow_father.gd 的 _ready 直接 return）。
## 电话是每个玩家都会听到的，所以那几通不提他；他的走位是
## 1..5/10/11 -> 风管 12..15 -> 身后，**不碰两扇门**，防法跟牛来妈一样
## （回头看 + 点五下）。
##
## 判定在各脚本的 `moves()`：`loc == 7 且左门开着` / `loc == 9 且右门开着`
## -> `jumpscares()`。所以"关门"要在它**坐在那一间的整个周期里**都关着。
## 牛来妈的窗口（loc 16）是 HP=5，点满 5 下才退走；蛇是 HP=randi_range(3,5)。

var phone_data := {
	day1 = [
		{"Audios": null, "word": "PH_D1_01"},
		{"Audios": null, "word": "PH_D1_02"},
		{"Audios": null, "word": "PH_D1_03"},
		{"Audios": null, "word": "PH_D1_04"},
		{"Audios": null, "word": "PH_D1_05"},
		{"Audios": null, "word": "PH_D1_06"},
		{"Audios": null, "word": "PH_D1_07"},
		{"Audios": null, "word": "PH_D1_08"},
		{"Audios": null, "word": "PH_D1_09"},
		{"Audios": null, "word": "PH_D1_10"},
		{"Audios": null, "word": "PH_D1_11"},
		{"Audios": null, "word": "PH_D1_12"},
		{"Audios": null, "word": "PH_D1_13"},
		{"Audios": null, "word": "PH_D1_14"},
		{"Audios": null, "word": "PH_D1_15"},
		{"Audios": null, "word": "PH_D1_16"},
		{"Audios": null, "word": "PH_D1_17"},
		{"Audios": null, "word": "PH_D1_18"},
		{"Audios": null, "word": "PH_D1_19"},
		{"Audios": null, "word": "PH_D1_20"},
		{"Audios": null, "word": "PH_D1_21"},
		{"Audios": null, "word": "PH_D1_22"},
		{"Audios": null, "word": "PH_D1_23"},
		{"Audios": null, "word": "PH_D1_24"},
		{"Audios": null, "word": "PH_D1_25"},
		{"Audios": null, "word": "PH_D1_26"},
		{"Audios": null, "word": "PH_D1_27"},
		{"Audios": null, "word": "PH_D1_28"},
		{"Audios": null, "word": "PH_D1_29"},
		{"Audios": null, "word": "PH_D1_30"},
		{"Audios": null, "word": "PH_D1_31"},
		{"Audios": null, "word": "PH_D1_32"},
		{"Audios": null, "word": "PH_D1_33"},
		{"Audios": null, "word": "PH_D1_34"},
		{"Audios": null, "word": "PH_D1_35"},
		{"Audios": null, "word": "PH_D1_36"},
	],
	day2 = [
		{"Audios": null, "word": "PH_D2_01"},
		{"Audios": null, "word": "PH_D2_02"},
		{"Audios": null, "word": "PH_D2_03"},
		{"Audios": null, "word": "PH_D2_04"},
		{"Audios": null, "word": "PH_D2_05"},
		{"Audios": null, "word": "PH_D2_06"},
		{"Audios": null, "word": "PH_D2_07"},
		{"Audios": null, "word": "PH_D2_08"},
		{"Audios": null, "word": "PH_D2_09"},
		{"Audios": null, "word": "PH_D2_10"},
		{"Audios": null, "word": "PH_D2_11"},
		{"Audios": null, "word": "PH_D2_12"},
	],
	day3 = [
		{"Audios": null, "word": "PH_D3_01"},
		{"Audios": null, "word": "PH_D3_02"},
		{"Audios": null, "word": "PH_D3_03"},
		{"Audios": null, "word": "PH_D3_04"},
		{"Audios": null, "word": "PH_D3_05"},
		{"Audios": null, "word": "PH_D3_06"},
		{"Audios": null, "word": "PH_D3_07"},
		{"Audios": null, "word": "PH_D3_08"},
		{"Audios": null, "word": "PH_D3_09"},
		{"Audios": null, "word": "PH_D3_10"},
		{"Audios": null, "word": "PH_D3_11"},
		{"Audios": null, "word": "PH_D3_12"},
	],
	day4 = [
		{"Audios": null, "word": "PH_D4_01"},
		{"Audios": null, "word": "PH_D4_02"},
		{"Audios": null, "word": "PH_D4_03"},
		{"Audios": null, "word": "PH_D4_04"},
		{"Audios": null, "word": "PH_D4_05"},
		{"Audios": null, "word": "PH_D4_06"},
		{"Audios": null, "word": "PH_D4_07"},
		{"Audios": null, "word": "PH_D4_08"},
		{"Audios": null, "word": "PH_D4_09"},
		{"Audios": null, "word": "PH_D4_10"},
		{"Audios": null, "word": "PH_D4_11"},
		{"Audios": null, "word": "PH_D4_12"},
		{"Audios": null, "word": "PH_D4_13"},
		{"Audios": null, "word": "PH_D4_14"},
		{"Audios": null, "word": "PH_D4_15"},
		{"Audios": null, "word": "PH_D4_16"},
		{"Audios": null, "word": "PH_D4_17"},
		{"Audios": null, "word": "PH_D4_18"},
		{"Audios": null, "word": "PH_D4_19"},
		{"Audios": null, "word": "PH_D4_20"},
		{"Audios": null, "word": "PH_D4_21"},
	],
	day5 = [
		{"Audios": null, "word": "PH_D5_01"},
		{"Audios": null, "word": "PH_D5_02"},
		{"Audios": null, "word": "PH_D5_03"},
		{"Audios": null, "word": "PH_D5_04"},
		{"Audios": null, "word": "PH_D5_05"},
		{"Audios": null, "word": "PH_D5_06"},
		{"Audios": null, "word": "PH_D5_07"},
		{"Audios": null, "word": "PH_D5_08"},
		{"Audios": null, "word": "PH_D5_09"},
		{"Audios": null, "word": "PH_D5_10"},
		{"Audios": null, "word": "PH_D5_11"},
		{"Audios": null, "word": "PH_D5_12"},
		{"Audios": null, "word": "PH_D5_13"},
		{"Audios": null, "word": "PH_D5_14"},
		{"Audios": null, "word": "PH_D5_15"},
		{"Audios": null, "word": "PH_D5_16"},
		{"Audios": null, "word": "PH_D5_17"},
		{"Audios": null, "word": "PH_D5_18"},
	],

	## 第 6 夜**及以后**的那一通（用户令 2026-08-30）。
	##
	## 转正之后剧情就讲完了，首席研究员没什么要交代的了 —— 每晚只有一句固定
	## 问候。**故意不按夜数分档**：夜数现在没有上限（见 global.gd 的
	## _advance_night），一夜一条写不完，也没必要。
	##
	## 键名是 `duty` 不是 `day6`：它对应的是「正式值班」这个身份
	## （PlayersData.DUTY_FROM），不是具体某一夜。
	duty = [
		{"Audios": null, "word": "PH_DUTY_01"},
	],
}

func _ready() -> void:
	_make_block()
	modulate.a = 0.0
	visible = false


# ============================================================================
#  挡鼠标
# ============================================================================
func _make_block() -> void:
	if is_instance_valid(_block):
		return
	_block = get_node_or_null(^"input_block") as Control
	if _block == null:
		_block = Control.new()
		_block.name = "input_block"
		add_child(_block)
	# STOP：事件落到它身上就停，不再往下传。
	# GUI 事件按**绘制顺序从上往下**发，而 black_in_out 在各场景里都是最后一个节点
	# （main.tscn 里是 player 的最后一个子节点，player 又是最后一个顶层节点），
	# 画在最上面 → 事件最先给它 → 底下的 TextureButton 一个都轮不到。
	#
	# 顺带也挡住了 snack / mama_caw 那两个 _unhandled_input：GUI 阶段被吃掉的事件
	# 不会走到 _unhandled_input。
	#
	# **挡不住的只有一样：look_back.gd 的手电筒。** 它每帧轮询
	# Input.is_mouse_button_pressed，根本不走事件分发，谁也拦不住。
	_block.mouse_filter = Control.MOUSE_FILTER_STOP
	# top_level = true：**不继承父节点的变换**。black_in_out 自己带着 scale 2.48，
	# 在 main.tscn 里还挂在会平移的 Camera2D 底下；不脱开的话这层的坐标要跟着一起
	# 缩放平移，尺寸得反算，改个 scale 就得回来改数。脱开之后它就是纯视口坐标。
	#
	# top_level 只脱变换，**不脱可见性** —— 父节点 visible = false 时它照样跟着
	# 不可见，所以"只有 visible=true 才挡鼠标"这条不受影响。
	_block.top_level = true
	# **不能用 set_anchors_preset(PRESET_FULL_RECT)**：锚点是相对"父级可锚定矩形"
	# 算的，而这层的父节点是 Sprite2D 不是 Control，取不到矩形，算出来 size = (0,0)，
	# 等于没挡。top_level 之后坐标已经是视口坐标了，直接写死。
	_fit_block()
	if not get_viewport().size_changed.is_connected(_fit_block):
		get_viewport().size_changed.connect(_fit_block)


## 铺满视口。**故意铺成视口的三倍、往左上各退一屏**：这层是看不见的，多大都不花钱，
## 但小了就会漏。不敢只信 get_viewport_rect() —— 它在某些时机拿到的不是最终尺寸，
## 拉伸模式 canvas_items + expand 下也会随窗口变。拿它和项目设置里的基准分辨率
## 取大的那个再乘三，怎么都盖得住。
func _fit_block() -> void:
	if not is_instance_valid(_block):
		return
	var vp := get_viewport_rect().size
	var w := maxf(vp.x, float(ProjectSettings.get_setting(
		"display/window/size/viewport_width", 1152)))
	var h := maxf(vp.y, float(ProjectSettings.get_setting(
		"display/window/size/viewport_height", 648)))
	_block.position = Vector2(-w, -h)
	_block.size = Vector2(w * 3.0, h * 3.0)


## 每次变可见时再对一次尺寸。兜底用：_ready 那一帧视口尺寸有可能还没定下来。
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		_fit_block()


# ============================================================================
#  淡入淡出
# ============================================================================
func _kill_fade() -> void:
	if _fade and _fade.is_valid():
		_fade.kill()


## 淡入黑幕：alpha 0 → 1，用时 times 秒。放完屏幕全黑，鼠标仍然被挡着。
##
## **切场景前必须 `await`**，不然 change_scene_to_file 立刻就执行，黑幕还没黑完
## 这个场景就被释放了，等于没淡：
##     await $black_in_out.black_in(3.0)
##     get_tree().change_scene_to_file("res://main.tscn")
func black_in(times: float) -> void:
	_kill_fade()
	modulate.a = 0.0
	visible = true
	if times <= 0.0:
		modulate.a = 1.0
		return
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, times)
	await _fade.finished


## 淡出黑幕：alpha 1 → 0，用时 times 秒，放完自己隐藏（顺带解除鼠标遮挡）。
## 进场用，一般在场景根的 _ready 里调，不用 await。
func black_out(times: float) -> void:
	_kill_fade()
	modulate.a = 1.0
	visible = true
	if times <= 0.0:
		modulate.a = 0.0
		visible = false
		return
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, times)
	await _fade.finished
	modulate.a = 0.0
	visible = false
