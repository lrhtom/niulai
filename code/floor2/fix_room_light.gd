extends Sprite2D

## 挂在 fix_room.tscn 的 `bg` 上 —— 维修室背景：**灯亮就循环播那 24 帧，灯灭就不播**
## （用户令 2026-09-01）
##
## 三张图是同一个机位、同一套光渲出来的（art/script/render_fix_room.py +
## build_fix_anim.py），所以来回切不会跳：
##
##   2d/f2/fix_room.png        灯亮，静的      —— 没有动图时的兜底
##   2d/f2/fix_room_anim.png   灯亮，24 帧循环 —— 顶灯抽搐 + 那扇门被风推着晃
##   2d/f2/fix_room_dark.png   停电，几乎全黑  —— 灯关上时停在这张
##
## ## `extends` 从 Node 改成了 Sprite2D
##
## 这个节点本来就是 Sprite2D（`extends Node` 也能挂上，因为 Sprite2D 是 Node 的
## 子类），但那样 `self` 在脚本里只是个 Node，碰不到 texture / hframes / frame。
## 换成 Sprite2D 之后一个类型转换都不用写。节点本身没动。
##
## ## 切贴图不会把子节点挤走
##
## Sprite2D 设了 hframes/vframes 之后，**画出来的还是一格的大小**（2048x960），
## 跟静图一模一样。所以 `bg` 底下那个平板、那个按钮的坐标一个字都不用改。
## 值班室那张闪灯图（global.gd 的 `_lights_ready`）就是这么干的。
##
## ## 灯的开关：`light_button`，**点击**触发（用户令 2026-09-01）
##
## 一下关灯、再一下开灯。它跟平板那两条不一样：
##
##   cam_open_button / cam_close_button   **悬停**（cam_yunque.gd）
##   light_button                         **点击**
##
## 不一致是有意的：举平板是"随手抬一下手"，碰到就该走；拉灯闸是"决定把灯关了"，
## 鼠标扫过去就给关了会很讨厌 —— 尤其这屋关灯之后几乎全黑。
##
## 按钮挂在 `bg` 底下（跟平板那两条一样），也就是**屋里的一个位置**而不是
## 屏幕 UI：bg 局部 x=690，得把视角推到右边才够得着。
##
## ## 为什么灯灭了要换成 fix_room_dark 而不是"停在当前帧"
##
## 停在当前帧 = 屏幕上是一间灯火通明的屋子，而灯的状态是"关着的"。
## 那不读作"停了动画"，读作"这个开关坏了"。灯灭就该看见灯灭的样子。

## 动图和它的索引。**用 load 不用 preload** —— preload 是解析期解析的，
## 美术还没渲出来时整个脚本会编译失败，连带 fix_room.tscn 都打不开。
## 现在没有动图就安静地退回静图，场景照样能跑。
const P_ANIM := "res://2d/f2/fix_room_anim.png"
const P_META := "res://2d/f2/fix_room_anim.json"
const T_LIT := preload("res://2d/f2/fix_room.png")
const T_DARK := preload("res://2d/f2/fix_room_dark.png")

## 开关灯按钮自己的四张图（art/svg/gen_light_btn.py）。
## **显示的是「现在是什么状态」不是「点下去会怎样」** —— 灯泡亮着 = 灯现在开着，
## 同门控面板（gen_ctl_panel）的读法。两种读法混着来是最难查的一类 bug：
## 它不会崩，只会让人点错。
const T_BTN_ON := preload("res://2d/f2/light_on.png")
const T_BTN_ON_H := preload("res://2d/f2/light_on_hover.png")
const T_BTN_OFF := preload("res://2d/f2/light_off.png")
const T_BTN_OFF_H := preload("res://2d/f2/light_off_hover.png")

## 关灯那一下的声音（用户令 2026-09-04，素材是用户给的）。
##
## **只在开 -> 关 那一次响，开灯不响**（用户令）。这段是「跳闸」那种下坠的
## 嗡鸣，倒过来挂在开灯上不对味；而且这屋关灯是为了躲蛇的一个决定动作，
## 开灯只是把状态收回去。跟门那边同一个路子 ——
## cam_doors_and_light_contorl 也是只有关门才有声。
##
## 挂在 `lights_open` 的**跳变**上而不是按钮的 pressed 上：那个变量是个裸开关，
## 剧情 / 停电事件都可能直接改它（见下面那两行的说明）。灯灭了就该有声，
## 不管是谁关的。
const S_OFF := preload("res://audio/sfx/lights_off.mp3")

## 兜底参数：`fix_room_anim.json` 读不到时按这套走。
## **必须跟 art/script/post_fix_anim.py 里的 COLS / build_fix_anim.py 里的
## FPS、N 对得上** —— 对不上就是每一帧都错位（列数错）或者播快播慢（fps 错）。
const DEF_FPS := 12.0
const DEF_COLS := 2
const DEF_N := 24

## 用户建的两个开关，**保持原样**：别处（按钮 / 剧情 / 停电事件）直接改它们就行，
## 这个脚本只负责每帧看一眼、跟着换画面。不改成 setter 是有意的 ——
## setter 会让"谁都能改这个变量"这件事变得有前提，而现在它就是个裸开关。
var cam_open := true
var lights_open := true

var _fps := DEF_FPS
var _cols := DEF_COLS
var _n := DEF_N
var _anim: Texture2D = null       ## 动图；null = 没渲出来，退回静图
var _t := 0.0                     ## 播放游标（秒 x fps，取整就是帧号）
var _was := true                  ## 上一帧的 lights_open，用来只在切换时换贴图

## 关灯声的播放器。代码里建、场景里没有 —— 跟 tablet_pages / room_gate 同一路子。
var _sfx: AudioStreamPlayer

## 灯开关。场景里摆的（`bg/light_button`），这儿只接信号。
@onready var light_button: BaseButton = get_node_or_null(^"light_button")


func _ready() -> void:
	_load_anim()
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	_sfx.stream = S_OFF
	add_child(_sfx)
	# **`_was` 必须在这儿就跟 `lights_open` 对齐**，不然进屋第一帧就是一次
	# "跳变"，会平白响一声关灯。
	_was = lights_open
	_apply()
	if light_button:
		light_button.pressed.connect(_toggle_lights)
	else:
		push_warning("fix_room_light: bg 底下没有 light_button，灯没法开关")


## 一下关、一下开。**只翻这一个 bool** —— 换贴图、停播、重新播全在 `_process`
## 里跟着 `lights_open` 走（见那两行变量的说明：它就是个裸开关，谁都能改）。
func _toggle_lights() -> void:
	lights_open = not lights_open
	print("[fix_room] 灯 %s" % ("开" if lights_open else "关"))


## 灯的开关是**轮询**的，不是信号 —— 见 `lights_open` 那两行的说明。
## 每帧比一个 bool 不贵，换来的是"谁都能改那个变量"。
func _process(delta: float) -> void:
	if lights_open != _was:
		_was = lights_open
		_t = 0.0                  # 每次开灯都从头播，接得干净
		if not lights_open:
			_sfx.play()           # 关灯才响；开灯不响（用户令）
		_apply()
	if not lights_open or _anim == null:
		return
	# 循环：游标一直往前走，取模拿帧号。**不要在到头时清零** ——
	# 那样帧率不是 _fps 的整数倍时会丢一帧，循环处能看出一顿。
	_t += delta * _fps
	frame = int(_t) % _n


## 换贴图 + 分格。灯亮用动图（分成 cols x rows 格），灯灭用停电那张静图（一格）。
## 按钮自己那张图也在这儿换 —— 跟背景同一处翻，两者就不可能各说各话。
func _apply() -> void:
	_apply_button()
	if lights_open:
		texture = _anim if _anim != null else T_LIT
		hframes = _cols if _anim != null else 1
		vframes = int(ceil(_n / float(_cols))) if _anim != null else 1
		frame = 0
	else:
		texture = T_DARK
		hframes = 1
		vframes = 1
		frame = 0


## 把按钮换成当前状态那张。
##
## **要 TextureButton 才吃图**：`Button` 只认 StyleBox，`texture_normal` 那两个
## 属性它根本没有。场景里已经换成 TextureButton 了；这儿留个 null 判断是为了
## 万一有人改回 Button —— 那样按钮会变回一颗没图的方块，但灯照样开得了，
## 不至于连房间都进不去。
func _apply_button() -> void:
	var b := light_button as TextureButton
	if b == null:
		return
	b.texture_normal = T_BTN_ON if lights_open else T_BTN_OFF
	b.texture_hover = T_BTN_ON_H if lights_open else T_BTN_OFF_H


## 读动图和它的索引。任何一步不成就把 `_anim` 留成 null，退回静图。
##
## **参数从 json 读，不写死**：列数、帧数、fps 是 post_fix_anim.py 打出来的，
## 抄一份到这里迟早会对不上（那边改了时间轴，这边还是旧的 24）。
func _load_anim() -> void:
	if not ResourceLoader.exists(P_ANIM):
		push_warning("fix_room_light: 没有 %s，灯亮时用静图 —— 跑 headless.py -- fixanim"
				% P_ANIM)
		return
	var t := load(P_ANIM) as Texture2D
	if t == null:
		push_warning("fix_room_light: %s 加载不出来，退回静图" % P_ANIM)
		return
	_anim = t
	if FileAccess.file_exists(P_META):
		var f := FileAccess.open(P_META, FileAccess.READ)
		var j := JSON.new()
		if f != null and j.parse(f.get_as_text()) == OK and j.data is Dictionary:
			var d: Dictionary = j.data
			_fps = float(d.get("fps", DEF_FPS))
			_cols = maxi(1, int(d.get("cols", DEF_COLS)))
			_n = maxi(1, int(d.get("n", DEF_N)))
		else:
			push_warning("fix_room_light: %s 读不出来，按兜底参数走" % P_META)
	# 分格对不对得上贴图：对不上就是每帧错位，而错位在静止那一帧看不出来
	var rows := int(ceil(_n / float(_cols)))
	var want := Vector2i(t.get_width() / _cols, t.get_height() / rows)
	if want.x <= 0 or want.y <= 0 or t.get_width() % _cols != 0:
		push_error("fix_room_light: %s 是 %dx%d，分不成 %d 列 %d 行"
				% [P_ANIM, t.get_width(), t.get_height(), _cols, rows])
		_anim = null
		return
	print("[fix_room] 动图 %d 帧 @ %.0f fps（%d 列 x %d 行，每格 %dx%d）"
			% [_n, _fps, _cols, rows, want.x, want.y])
