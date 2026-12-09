extends CanvasLayer

## 挂在 wolf_fix.tscn 的 `pov` 上 —— **进入狼的机体之后的机器人视角**
##
## ## 三层
##
##   view/shot  `wolf_pov.png` —— 这间屋**从狼的位置往回看**，也就是玩家刚才
##              站的地方。**这张图特意渲得比屏幕大一倍**（5376x3360 铺在
##              2560x1600 的视口上），所以能上下左右滑。
##   fx         `robot_view.gdshader` —— 色差 / 扫描线 / 噪点 / 暗角 / 青绿染色。
##              它读 screen_texture，所以**底下叠什么都会吃这层滤镜**，
##              病毒图标也一样被染成机器视觉的样子，不用单独处理。
##   ui         准星、四角框、单元信息、感染计数。全是 Label + tr()，
##              一个字都不烤进贴图（memory/ui-text-label-i18n）。
##
## ## 转头（用户令 2026-09-03）
##
## 「狼视觉可以上下左右移动，**移动范围是视角大小的 1 倍**」——
## 也就是左右各滑半个屏、上下各滑半个屏，合起来正好走一个视口那么远：
##
##     look.x ∈ [-1280, +1280]   (视口宽 2560 的一半各一边)
##     look.y ∈ [-800,  +800]
##
## **用键盘转头，不用鼠标**。理由是鼠标已经被"点击杀毒"占了：如果鼠标既转头
## 又点击，你朝病毒推过去的同时画面反向滑走，病毒会一直从指针底下溜掉 ——
## 追不上的准星是最糟的手感。键盘转、鼠标点，两件事互不打架。
##
## 「进入的时候视角会归位」也是用户令：每次 `open()` 把 look 清零，
## 不然上一次退出时歪着的角度会带进来，玩家读不出自己在看哪儿。
##
## ## 病毒（用户令 2026-09-03）
##
## 「狼视角里面会随机出现病毒图表（2 张 svg 每秒切换），需要鼠标点击杀毒，
## 如果病毒太多（5 个以上）就会使狼跳杀，每 5-10 秒一个病毒（用户令二次调整，
## 原来是 3-5），只有狼视角看得到」。
##
## **病毒本身不归这个脚本管** —— 它在 `wolf_fix.gd`（屋子）里生成和计时。
## 这条很重要：你退出机体、或者拉起监控的时候，病毒**照样在长**。
## 挂在这儿的话，只要一退出去就等于暂停，"5 个就跳杀"永远不会发生，
## 整个玩法就没有代价了。这儿只负责**画出来**和**收点击**。
##
## 两帧每秒硬切也是全局同一个相位（见 `_frame()`）：一起闪比各闪各的更像
## "系统在刷新"，而且余光更容易察觉。
##
## ## 信号雪花（用户令 2026-09-03）
##
## 「病毒数量 >= 2 就开始有雪花闪耀，数量越多闪得越频、越长。」
## （同日更正：雪花是**这一层**上的，不是控制面板上的。）
##
## 所以雪花是感染数的**体感读数**：屏上那行数字告诉你"几个"，
## 雪花直接糊在你正在找病毒的画面上 —— 越糟越难干活。
##
##   2 个   3-6 秒闪一次，每次 0.20 秒
##   3 个   1.5-3 秒        0.30 秒
##   4 个   1-2 秒          0.40 秒
##   （5 个就跳杀了，没有更糟的档）
##
## 雪花那一层**夹在 view 和 fx 中间**，所以它也吃滤镜 —— 读作"光学信号在坏"，
## 而不是"屏幕上贴了张噪点图"。ui 在 fx 上面，保持干净：坏的是眼睛不是仪表。
##
## ## 抽动
##
## 狼的身体每抽一下，机体里的视角就跟着晃一下（用户令）。晃动量从屋子那边
## 读（`room.jolt()`），**只晃 view 不晃 ui**：HUD 是焊在机体上的，
## 跟着头一起动的话就看不出是"头在抽"，只会觉得整个画面在糊。

## 视口基准尺寸。**不能用 get_viewport_rect()** —— headless 下永远是 64x64
## （memory/godot-verify-loop）。
@onready var VW: float = float(ProjectSettings.get_setting(
		"display/window/size/viewport_width", 2560))
@onready var VH: float = float(ProjectSettings.get_setting(
		"display/window/size/viewport_height", 1600))

## 转头速度（像素/秒）。两次加倍的用户令：
##   2026-09-03「双倍狼转头速度」        900 -> 1800（最左到最右 2.8 -> 1.4 秒）
##   2026-09-08「转头最大速度提升1倍」   1800 -> 3600（1.4 -> 0.7 秒）
## 后一次是三处转头一起翻的（还有 `Global.speed`、`floor2_player.SPEED_X/Y`）。
##
## **夹取范围没变**（还是半个视口），所以只是转得快，不是能看得更远。
const LOOK_SPEED := 3600.0

## 起停平滑 + 到头缓冲跟值班室 / 全景屋那套共用（2026-09-08），见 pan_feel.gd。
## 以前按下去当帧就是 1800 px/s、松开当帧归零，机体里的画面每次起停都是一顿；
## 现在按键给的是推力（-1..1），速度由 `step()` 朝目标逼近，到头前一百多像素
## 先减速再钉住。满速和夹取范围都没变，只是那两下"顿"没了。
const PanFeel := preload("res://code/pan_feel.gd")
var _feel: RefCounted = PanFeel.new()
## 病毒图标画多大（屏幕像素，正方）。贴图是 256 的，这儿是显示尺寸。
## 200 是量出来的：图里真正不透明的刺尖只占贴图的 ~78%，剩下是外发光，
## 所以看着比这个数小一圈。再小就该在滑动的大画面里找不着了。
const VIRUS_PX := 200.0
## 两帧切换周期（秒）。用户令「每秒切换」。
const BLINK := 1.0

const C_KEY := Color(0.910, 0.659, 0.361)     ## 琥珀：标题
const C_BODY := Color(0.588, 0.804, 0.824)    ## 青蓝：正文
const C_DIM := Color(0.290, 0.408, 0.431)     ## 暗青：次要
const C_WARN := Color(0.847, 0.243, 0.227)    ## 红：警告

const VIRUS_A := preload("res://2d/f3/virus_a.png")
const VIRUS_B := preload("res://2d/f3/virus_b.png")

## 打爆病毒那一声**像素爆破**（用户令 2026-09-12「第3夜里面狼修理室打爆病毒会有像素爆破的声音」）。
## 合成的，照红白机噪声通道的做法（`art/script/gen_virus_pop_sfx.py`）。三条随机挑一条再随机变调 ——
## 玩家常常连着戳好几个，同一条连放三遍一耳朵就听出来是复制的。
## 文件峰值已经是 -13 dBFS，这儿不再加减。
const POP_SFX := [
	preload("res://audio/sfx/virus_pop_1.wav"),
	preload("res://audio/sfx/virus_pop_2.wav"),
	preload("res://audio/sfx/virus_pop_3.wav"),
]
const POP_PITCH := Vector2(0.94, 1.08)
## 最多同时响几声。连点四个病毒，四声叠着响、互不掐断（同 fireworks.gd 那块复音播放器）
const POP_POLYPHONY := 6

## 雪花那四张。**跟值班室平板共用**（2d/fx/static/heavy_*）——
## 同一家公司的破设备，信号坏起来该长一个样。
const SNOW := [
	preload("res://2d/fx/static/heavy_00.png"),
	preload("res://2d/fx/static/heavy_01.png"),
	preload("res://2d/fx/static/heavy_02.png"),
	preload("res://2d/fx/static/heavy_03.png"),
]
## 到几个病毒开始闪（用户令「大于等于 2」）。
const SNOW_AT := 2
## 基准间隔（秒），会被 k = 感染数 - 1 除掉：越多越频。
const SNOW_IV := Vector2(3.0, 6.0)
## 每一档加多长（秒）：k=1 -> 0.20，k=3 -> 0.40。
const SNOW_DUR := 0.10
## 雪花本身换一张的间隔。**要够快** —— 慢了就成了"闪了张图"而不是雪花。
const SNOW_STEP := 0.05
## 不该闪的时候多久回来看一眼感染数。
const SNOW_IDLE := 0.5

@onready var view: Control = $view
@onready var pool: Control = $view/virus
@onready var ui: Control = $ui
## 雪花层：夹在 view 和 fx 中间的一张皮（理由见文件头）。
@onready var snow: TextureRect = $snow
@onready var exit_btn: BaseButton = $ui/exit

## 头朝哪（像素）。0 = 正前方。范围见文件头。
var look := Vector2.ZERO
var _t := 0.0
var _btn: Array[TextureButton] = []      ## 病毒按钮池，按需增删
var _pop: AudioStreamPlayer               ## 打爆病毒那一声（复音）
var _pop_voices: AudioStreamPlaybackPolyphonic
var _pops := 0                            ## 响过几声（探针拿它判断「杀一个真的响了一声」）


func _ready() -> void:
	visible = false
	if exit_btn:
		exit_btn.pressed.connect(_disconnect)
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")
	_build_pop_audio()
	_build_rig()
	# **必须是最后一句**：里面是 while true，返回不了（同 cam.gd 的雪花循环）。
	_snow_loop()


## 那一套机器视觉仪表（准星 / 四角框 / 水准线 / 跟着鼠标的那一组）。
## 用户令 2026-09-05：「将里面的的鼠标 ui 中心 ui 水准线 和边框 ui
## 移植 3 楼的狼视角」—— 实现在 `code/floor3/wolf_hud.gd`。
##
## **代码建，不进 .tscn**：这几件全靠 rotation / scale / position 每帧在动，
## 摆进场景只会在编辑器里挡着一整块，而且它们的位置本来就是按视口算的。
## （同梦里那份的做法。）
##
## 场景里原来那对**静止的十字**（`cross_h`/`cross_v`）和**四角直角框**
## （`br0h`..`br3v`）就是这次要换掉的东西 —— 藏起来，别跟新的叠一层。
## **只藏不删**：那几个节点是用户在编辑器里摆的（memory/
## dont-fix-user-placed-transforms），万一要回退，改一行就回来了。
func _build_rig() -> void:
	if ui == null:
		return
	for nm in ["cross_h", "cross_v",
			"br0h", "br0v", "br1h", "br1v", "br2h", "br2v", "br3h", "br3v"]:
		var old := ui.get_node_or_null(NodePath(nm)) as CanvasItem
		if old != null:
			old.visible = false
	var rig := Control.new()
	rig.name = "rig"
	rig.set_script(load("res://code/floor3/wolf_hud.gd"))
	ui.add_child(rig)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 进机体。**视角归位**（用户令）：上一次退出时歪着的角度不带进来。
func open() -> void:
	visible = true
	look = Vector2.ZERO
	_feel.stop()                     # 归位就是归位，别带着上次的速度滑出去
	_apply()
	_sync()


func close() -> void:
	visible = false
	if snow:
		snow.visible = false          # 出了机体，别把雪花留在那儿


# ------------------------------------------------------------------ 雪花
## 现在感染几个。屋子没接上（单独打开这个场景调试）就当 0。
func _infection() -> int:
	var room := get_parent()
	if room and room.has_method(&"infection"):
		return int(room.call("infection"))
	return 0


## 雪花循环。**每次 await 醒来都要确认自己还在场景树里** ——
## 跳杀结束会切场景，这个节点脱离树但还没 free，协程照样会被唤醒；
## 那时候 `get_tree()` 是 null，下一句 create_timer 直接报空引用
## （cam.gd 的同一段循环里踩过，注释也留着）。
func _snow_loop() -> void:
	while is_inside_tree():
		var k := _infection() - SNOW_AT + 1
		if k <= 0:
			await get_tree().create_timer(SNOW_IDLE).timeout
			continue
		await get_tree().create_timer(
				randf_range(SNOW_IV.x, SNOW_IV.y) / float(k)).timeout
		if not is_inside_tree():
			return
		# **等完之后重新读一次感染数**。上面那个 k 是等待**之前**的，
		# 而这一等最长 6 秒 —— 这段时间里你完全可能已经把病毒点光了。
		# 拿旧的 k 去闪，就是"都杀干净了画面还在雪花"，时长还按当时的档给。
		k = _infection() - SNOW_AT + 1
		# 病毒清掉了、或者人根本不在机体里，这一次就跳过
		if k <= 0 or not visible or snow == null:
			continue
		var left := SNOW_DUR * (1.0 + float(k))
		snow.visible = true
		while left > 0.0 and is_inside_tree():
			snow.texture = SNOW[randi() % SNOW.size()]
			await get_tree().create_timer(SNOW_STEP).timeout
			left -= SNOW_STEP
		if not is_inside_tree():
			return
		snow.visible = false


func _disconnect() -> void:
	var root := get_parent()
	if root and root.has_method(&"exit_wolf"):
		root.call("exit_wolf")
	else:
		close()


# ------------------------------------------------------------------ 每帧
func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta

	# ---- 转头。WASD 和方向键都收：这层没有别的按键玩法，两套都给不冲突。
	var d := Vector2(
			float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))
			- float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
			- float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	# 夹在半个视口以内 —— "移动范围 = 视角大小的 1 倍"（用户令）。
	# 斜着按是 normalized 之后的推力，合速度还是 LOOK_SPEED，不会斜着更快。
	# 平滑、缓冲、夹取全在 step() 里（见 PanFeel 那段）。
	look = _feel.step(look, d.normalized(), Vector2(LOOK_SPEED, LOOK_SPEED),
			Rect2(-VW * 0.5, -VH * 0.5, VW, VH), delta)
	_apply()
	_sync()


## 把 look + 抽动量落到节点上。
##
## `view.position = -look`：往右看 = 画面往左滑。加号写反的话按右会往左看，
## 而且因为是对称的，光看截图看不出来 —— 只有拿键盘试才发现。
func _apply() -> void:
	var j := _jolt()
	view.position = -look + j
	# HUD 只跟四分之一。焊在机体上的东西跟着头动，但幅度比外面的世界小得多，
	# 才读得出"是头在抽，不是屏幕在坏"。
	ui.position = j * 0.25


## 从屋子那边读这一瞬的抽动偏移。屋子没接上（单独打开这个场景调试）就当没有。
func _jolt() -> Vector2:
	var room := get_parent()
	if room and room.has_method(&"jolt"):
		return room.call("jolt")
	return Vector2.ZERO


# ------------------------------------------------------------------ 病毒
## 当前该显示哪一帧。**全局同相位**：所有病毒一起闪（理由见文件头）。
func _frame() -> Texture2D:
	return VIRUS_B if fmod(_t, BLINK * 2.0) >= BLINK else VIRUS_A


## 按屋子那边的病毒表刷按钮。数量变了才增删节点，位置每帧更新。
func _sync() -> void:
	var room := get_parent()
	var list: Array = room.call("virus_list") if room and room.has_method(&"virus_list") else []

	while _btn.size() < list.size():
		var b := TextureButton.new()
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_SCALE
		b.focus_mode = Control.FOCUS_NONE
		b.size = Vector2(VIRUS_PX, VIRUS_PX)
		# **绑索引会错**：杀掉中间一个之后后面的索引全变了，再点就杀错人。
		# 所以按节点自己在池子里的名次现场反查（见 _kill）。
		b.pressed.connect(_kill.bind(b))
		pool.add_child(b)
		_btn.append(b)
	while _btn.size() > list.size():
		var b2: TextureButton = _btn.pop_back()
		b2.queue_free()

	var tex := _frame()
	for i in list.size():
		var p: Vector2 = list[i]
		var b3: TextureButton = _btn[i]
		b3.texture_normal = tex
		# 画布坐标：屏幕中心 + 病毒在图上的偏移 - 头转过去的量。
		# （view 已经带了 -look，所以这儿只加 p；两处都减就会滑两倍）
		b3.position = Vector2(VW, VH) * 0.5 + p - b3.size * 0.5

	var st := $ui/status as Label
	if st:
		var n := list.size()
		var cap: int = room.call("kill_at") if room and room.has_method(&"kill_at") else 5
		_skin(st, "%s  %d / %d" % [tr("RV_INFECT"), n, cap], 30,
				C_BODY if n < cap - 1 else C_WARN)


func _kill(b: TextureButton) -> void:
	var i := _btn.find(b)
	if i < 0:
		return
	var room := get_parent()
	if room and room.has_method(&"kill_virus"):
		room.call("kill_virus", i)
	_play_pop()
	_sync()


## 复音播放器建一次、一直开着，每杀一个往里塞一条（`play_stream` 不会掐掉前一条）
func _build_pop_audio() -> void:
	_pop = AudioStreamPlayer.new()
	_pop.name = "sfx_virus_pop"
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = POP_POLYPHONY
	_pop.stream = poly
	add_child(_pop)
	_pop.play()
	_pop_voices = _pop.get_stream_playback() as AudioStreamPlaybackPolyphonic


## 响一声像素爆破。返回塞进去的是哪一条（探针用；没响返回 null）
func _play_pop() -> AudioStream:
	if _pop_voices == null:
		return null
	# **复音播放器停了就重开**：节点被藏起来（visible=false）不会停它，
	# 但场景切走再切回来、或者有人对它调过 stop()，playback 就作废了，塞进去的声音没地方放
	if not _pop.playing:
		_pop.play()
		_pop_voices = _pop.get_stream_playback() as AudioStreamPlaybackPolyphonic
	var st: AudioStream = POP_SFX[randi() % POP_SFX.size()]
	_pop_voices.play_stream(st, 0.0, 0.0, randf_range(POP_PITCH.x, POP_PITCH.y))
	_pops += 1
	return st


# ------------------------------------------------------------------ 界面
func _on_locale(_code: String) -> void:
	_skin($ui/title as Label, tr("RV_TITLE"), 46, C_KEY)
	_skin($ui/unit as Label, tr("RV_UNIT"), 26, C_BODY)
	_skin($ui/optic as Label, tr("RV_OPTIC"), 24, C_DIM)
	_skin($ui/warn as Label, tr("RV_WARN"), 24, C_WARN)
	_skin($ui/hint as Label, tr("RV_HINT"), 26, C_BODY)
	_skin(exit_btn.get_node_or_null(^"cap") as Label if exit_btn else null,
			tr("RV_EXIT"), 28, C_KEY)
	_sync()


func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
