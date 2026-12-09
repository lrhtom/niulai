extends Sprite2D
const S_CAM_SWITCH := preload("res://audio/sfx/cam_switch.ogg")

var sfx: AudioStreamPlayer                       # 不再是 @onready $sfx
var _voices: AudioStreamPlaybackPolyphonic
## 挂在 player/cam/display_screen/cam_map 上
##
## 监控画面完全绑定 Global.player_view_cam（1…11）：
##   · 点按钮      -> 改 Global.player_view_cam -> 换画面 + 按钮高亮
##   · 别的脚本直接写 Global.player_view_cam = 7 -> 同样立刻生效
## 也就是说「显示哪个房间」只有 player_view_cam 一个真相来源。
##
## 2026-08-27：地图能拖了。左上角有个青绿色的直角括号 = 抓手，按住它拖动整张
## 地图，双击它回出厂位置。细节见文件末尾的「拖动」一节。

signal cam_selected(n: int)

const BTN_DIR := "res://2d/ui/button/cam/"
const ROOM_DIR := "res://2d/cam/"
const STATES := ["normal", "hover", "active", "off"]

## 左上角抓手的边长，单位是**地图贴图像素**。
##
## **2026-09-07 贴图从 460x560 变成 920x1120，这一节的数全部乘 2。**
## 这些值都活在 Sprite2D 的局部坐标系里，也就是贴图像素；节点 scale 同时
## 减半（0.909 -> 0.4545），所以不跟着翻倍的话抓手和括号在屏幕上会缩水一半。
## 96 贴图像素 x 0.4545 = 43.6 个 display_screen 像素，跟改之前一模一样 ——
## 而那个数是有上限的：地图左边缘在 display_screen 的 x=201.7，最靠左的机位
## 按钮从 x=248.2 起，中间只有 46.5 的空档，再大就会被那颗按钮抢走点击。
const GRIP := 96.0
const GRIP_PAD := 14.0                 ## 括号离角的内缩，纯粹为了好看

## 抓手配色，取自 map.svg 自己的调色板：平时青绿 #7fd6c6，抓住/悬停琥珀 #e9a13b。
## 节点 modulate 的 alpha 是 0.61，画出来还要再乘一道，所以这里一律给满。
const C_GRIP := Color(0.498, 0.839, 0.776, 1.0)
const C_GRIP_ON := Color(0.914, 0.631, 0.231, 1.0)

## 下标 = player_view_cam - 1。
## **11 个房间 + 4 个风管，共用一套编号**（1..15）—— 不分两个命名空间。
## 切换按钮切的只是"哪一批按钮看得见"，player_view_cam 依然是唯一真相来源，
## 别的脚本（toy1/cats/wolf 拿它判玩偶露不露脸）一行都不用改。
const ROOMS: Array[String] = [
	"cam01_stage", "cam02_dining", "cam03_party", "cam04_backstage",
	"cam05_kitchen", "cam06_west_hall", "cam07_west_corner",
	"cam08_east_hall", "cam09_east_corner", "cam10_storage", "cam11_arcade",
	"cam12_vent_nw", "cam13_vent_ne", "cam14_vent_sw", "cam15_vent_se",
]

## 从这个编号起是风管。
const VENT_FIRST := 12

enum Mode { ROOM, VENT }

## 风管那 4 个按钮在 display_screen 里的落位。
## **这几个数是 art/svg/gen_map.py 算出来的**（跑一次那个脚本，它会把 15 个
## 按钮的 offset 连同这张表一起打出来），改地图要回去重跑，别在这里手调。
##
## 2026-09-07：从"压在房间按钮上"改成**骑在自己那段干管上** ——
## cam12/13 在**顶部**干管（01/03 两间屋头顶）的西/东，cam14/15 在中央带
## 那道的西/东。顶上那一对的 x 是被右上角的切换键和左上角的 B1 图签卡出来的，
## 别手调（gen_map.check_vents 会当场报重叠）。
const VENT_BTN: Array[Vector2] = [
	Vector2(312.8, -85.8), Vector2(432.8, -85.8),      # cam12/13 顶部干管   西/东
	Vector2(248.2, 184.0), Vector2(500.1, 184.0),      # cam14/15 中央带干管 西/东
]
const VENT_BTN_SCALE := 0.3167          # 跟 cam06/07/08/09 那四个小按钮一样

## 切换按钮：地图右上角那块空地（贴图像素 692..854 x 17..69），
## 建筑外轮廓从 y=76 才开始，压不到任何东西。
## **图上的"15 CAM / REV.F"因此排在右下角**，不像 5F / B1 那两张排在右上 ——
## 右上这块地是这颗按钮的（见 gen_map.py 的 draw_chrome）。
const MODE_POS := Vector2(516.0, -102.0)
const MODE_SCALE := 0.553
const MODE_DIR := "res://2d/ui/button/map_mode_"

## **云雀音频探测**那颗键（用户令 2026-09-02）。逻辑在 code/yunque_detect.gd，
## 这儿只负责建出来、摆好、跟着地图拖动、以及**只在风管页显示**。
##
## 摆在切换键左边同一行、隔 8 像素：这两颗是"这一页专属的操作键"，
## 排成一排才读得出是一组。
##
## **ECHO_POS 这个常量是过时的兜底，别照着摆。** 真正在用的是场景里
## `main.tscn` 手摆的那颗（用户摆的，`_setup_echo_btn` 优先用它、不去动它）。
## 常量这一档摆出来会同时压到两样东西：
##   · map_mode 切换键（516..589）—— 这颗贴图 222x222，缩放后 122.8 见方，
##     根本不是"跟切换键排成一排"的小方块，往左摆 81 像素照样够得着；
##   · cam13（432.8..508.8, -85.8..-61.7，见上面 VENT_BTN）。
## 两颗按钮叠在一起，点谁全看谁后进场景树。哪天场景里那颗没了、非要走
## 代码建这条路，先把这个数重算一遍再说。
const ECHO_POS := Vector2(435.0, -102.0)
const ECHO_SCALE := MODE_SCALE          ## 跟切换键同一档，两颗一样大
const ECHO_SCRIPT := preload("res://code/yunque_detect.gd")

@onready var display: Sprite2D = _find("display_room") as Sprite2D

var mode: Mode = Mode.ROOM             ## 现在露的是房间那批还是风管那批
var _mode_btn: TextureButton           ## 切换按钮，代码建的
var _mode_off := Vector2.ZERO          ## 它相对地图中心的偏移（拖动时跟着走）
var _echo_btn: TextureButton           ## 云雀音频探测，代码建的
var _echo_off := Vector2.ZERO

var _shown := -1                       ## 当前已经画出来的编号，用来判断要不要刷新
var _btn: Array[TextureButton] = []    ## 下标 = n - 1
var _tex: Array[Dictionary] = []       ## 下标 = n - 1，{状态: 贴图}

# ---- 拖动用的一撮，见文件末尾
var _grip: Control                     ## 左上角抓手，代码建的，场景里看不到
var _btn_off: Array[Vector2] = []      ## 每个按钮相对地图中心的偏移，下标同 _btn
var _home := Vector2.ZERO              ## 出厂位置，双击复位用
var _anchor := Vector2.ZERO            ## 按下那一刻的 position - 鼠标，拖动全程不变
var _dragging := false
var _hover := false


func _ready() -> void:
	sfx = AudioStreamPlayer.new()
	sfx.name = "sfx"
	add_child(sfx)
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 8
	sfx.stream = poly
	sfx.play()
	_voices = sfx.get_stream_playback() as AudioStreamPlaybackPolyphonic
	# ... 你原来 _ready 里的东西
	for n in range(1, ROOMS.size() + 1):
		var bn := btn_name(n)
		var b := _find(bn) as TextureButton
		# 风管那 4 个场景里没有，代码建 —— 但**不能在这里建**：
		# _ready 跑的时候父节点 display_screen 正在初始化自己的子节点，
		# 这时候 add_child 会直接失败（"Parent node is busy setting up children"）。
		# 统一挪到 _setup_extras()，靠 call_deferred 等这一帧的树建完。
		_btn.append(b)
		_tex.append({})
		for st: String in STATES:
			_tex[n - 1][st] = load("%s%s_%s.png" % [BTN_DIR, bn, st])
		if b:
			b.pressed.connect(_on_button.bind(n))
	_apply(Global.player_view_cam)
	# 见上面那段：加兄弟节点必须等树建完
	_setup_extras.call_deferred()


## 建风管按钮 + 切换按钮，然后才轮到抓手（抓手要记每个按钮的偏移，
## 得等按钮都在了才算得对）。
func _setup_extras() -> void:
	for n in range(VENT_FIRST, ROOMS.size() + 1):
		if _btn[n - 1] == null:
			_btn[n - 1] = _make_vent_btn(n)
			_btn[n - 1].pressed.connect(_on_button.bind(n))
	_setup_mode_btn()
	_setup_echo_btn()
	_setup_grip()
	set_mode(Mode.VENT if Global.player_view_cam >= VENT_FIRST else Mode.ROOM)
	_apply(Global.player_view_cam)


func _process(_delta: float) -> void:
	# 谁改了 player_view_cam 都能被接住（按钮、键盘、AI、调试台…）
	if Global.player_view_cam != _shown:
		_apply(Global.player_view_cam)


# ------------------------------------------------------------------ 对外
func cam_count() -> int:
	return ROOMS.size()


func btn_name(n: int) -> String:
	return "cam%02d" % n


func room_file(n: int) -> String:
	return ROOM_DIR + ROOMS[clampi(n, 1, ROOMS.size()) - 1] + ".png"


## 上一台 / 下一台。**只在当前露出来的那一批里绕** ——
## 房间模式下按到 11 就回 1，不会悄悄跳进风管里（那批按钮这会儿是隐藏的，
## 跳过去玩家会看到一个没有任何按钮高亮的画面）。
func next_cam() -> void:
	_step(1)


func prev_cam() -> void:
	_step(-1)


func _step(d: int) -> void:
	var lo := VENT_FIRST if mode == Mode.VENT else 1
	var hi := ROOMS.size() if mode == Mode.VENT else VENT_FIRST - 1
	var n := hi - lo + 1
	# posmod 而不是 %：GDScript 的 % 对负数返回负值
	Global.player_view_cam = lo + posmod(Global.player_view_cam - lo + d, n)


# ------------------------------------------------------------------ 房间 / 风管
## 切到某一批。露哪一批只有 mode 一个真相来源，跟 player_view_cam 一样。
func set_mode(m: Mode) -> void:
	mode = m
	var want_vent := (m == Mode.VENT)
	for i in _btn.size():
		if _btn[i]:
			_btn[i].visible = ((i + 1) >= VENT_FIRST) == want_vent
	var k := "vent" if want_vent else "room"
	if _mode_btn:
		# 贴图上写的是**点了会去哪**，不是现在在哪 —— 见 gen_vent_buttons.py。
		# 所以在房间模式下要用 map_mode_room_*（那张写着 "VENTS"）。
		_mode_btn.texture_normal = load(MODE_DIR + k + "_normal.png")
		_mode_btn.texture_hover = load(MODE_DIR + k + "_hover.png")
		_mode_btn.texture_pressed = load(MODE_DIR + k + "_hover.png")
	# **只在风管页露脸**（用户令 2026-09-02）：它探的就是风管，
	# 挂在房间页上只会让人以为房间也能探。
	if _echo_btn:
		_echo_btn.visible = want_vent
	# 切过去之后当前频道要是不在这一批里，就跳到这一批的第一个。
	# 不跳的话按钮全是暗的、画面还停在另一批那间屋子上，看着像切换坏了。
	if (Global.player_view_cam >= VENT_FIRST) != want_vent:
		_on_button(VENT_FIRST if want_vent else 1)


func toggle_mode() -> void:
	set_mode(Mode.ROOM if mode == Mode.VENT else Mode.VENT)


## 某台摄像头坏掉：按钮变灰且点不动
func set_offline(n: int, off: bool) -> void:
	var b := _btn[clampi(n, 1, ROOMS.size()) - 1]
	if b:
		b.disabled = off


## 把地图挪到 display_screen 局部坐标 p（会自动夹回屏幕内），11 个按钮跟着走。
## 外面想用代码摆地图就调这个，别直接写 position —— 直接写按钮不会跟。
func move_map(p: Vector2) -> void:
	p = _clamp_pos(p)
	if p == position:
		return
	position = p
	for i in _btn.size():
		if _btn[i]:
			_btn[i].position = p + _btn_off[i]
	if _mode_btn:
		_mode_btn.position = p + _mode_off
	if _echo_btn:
		_echo_btn.position = p + _echo_off


## 回到 main.tscn 里摆的那个位置
func reset_map() -> void:
	move_map(_home)


# ------------------------------------------------------------------ 内部
## 找兄弟/子节点。
##
## 2026-08-27：cam01..cam11 和 display_room 从 cam_map 的子节点挪成了
## player/cam 下的兄弟节点，写死 $name 或 $"../name" 都会随时再断一次。
## 这里按「自己 -> 兄弟 -> 整棵 player/cam 递归」三级找，以后再挪也不用改脚本。
func _find(n: String) -> Node:
	var hit := get_node_or_null(NodePath(n))
	if hit:
		return hit
	var par := get_parent()
	if par == null:
		return null
	hit = par.get_node_or_null(NodePath(n))
	return hit if hit else par.find_child(n, true, false)


## 静静地切到第 n 台：不响切台声、不抖画面。给代打 AI（auto_shift.gd）
## 一口气扫 15 个机位用的 —— 十五声切台音挤在一帧里只是噪音。
## 玩家点按钮走的仍是 _on_button（有声有抖）。
func show_cam(n: int) -> void:
	Global.player_view_cam = n
	_apply(n)


func _on_button(n: int) -> void:
	_voices.play_stream(S_CAM_SWITCH)
	Global.player_view_cam = n
	_apply(n)                          # 立刻生效，不等下一帧
	$"../screen_vibe_turn".visible = true
	await get_tree().create_timer(0.1).timeout
	$"../screen_vibe_turn".visible = false


func _apply(n: int) -> void:
	n = clampi(n, 1, ROOMS.size())
	if Global.player_view_cam != n:
		Global.player_view_cam = n     # 有人写了越界值，纠正回来
	_shown = n

	if display:
		display.texture = load(room_file(n))

	for i in _btn.size():
		var b := _btn[i]
		if b == null:
			continue
		var on: bool = (i == n - 1)
		b.texture_normal = _tex[i]["active" if on else "normal"]
		b.texture_hover = _tex[i]["active" if on else "hover"]
		b.texture_pressed = _tex[i]["active"]
		b.texture_disabled = _tex[i]["off"]

	cam_selected.emit(n)


# ================================================================== 拖动
## 抓左上角把整张地图拖着走。
##
## 麻烦的点在于 **cam01..cam11 那 11 个按钮不是 cam_map 的子节点**，是它在
## display_screen 底下的兄弟（见上面 _find 的注释）。所以光挪 cam_map 只会把
## 底图挪走、热区留在原地。这里在 _setup_grip() 里把每个按钮相对地图中心的偏移
## 记一份，之后每次移动都按偏移重摆一遍 —— 图和热区绑死，不会走散。
##
## 抓手是代码建的 Control（场景里看不到），不是贴图：
##   · Sprite2D 是居中的，所以贴图左上角就是局部坐标 -texture_size / 2
##   · Control 挂在 Sprite2D 底下会继承它的 scale，尺寸直接按贴图像素给
##   · 按下之后 Viewport 会把后续的移动和抬起都锁给它（gui 的 mouse_focus），
##     鼠标拖出抓手范围也不会掉线，不用自己做捕获
## 括号本身画在 cam_map 自己的 _draw() 里（Sprite2D 的贴图先画，_draw 叠在上面）。
## 风管按钮：main.tscn 里没有，代码建。
## 跟 cam.gd 的音效播放器、cam_map 自己的抓手一个路子 —— 编辑器回写过场景，
## 能不碰就不碰。要在编辑器里也看得见，照 VENT_BTN 的坐标手摆四个
## TextureButton、名字叫 cam12..cam15 即可，_find 会优先用场景里的那个。
func _make_vent_btn(n: int) -> TextureButton:
	var b := TextureButton.new()
	b.name = btn_name(n)
	b.position = VENT_BTN[n - VENT_FIRST]
	b.scale = Vector2(VENT_BTN_SCALE, VENT_BTN_SCALE)
	b.visible = false                  # 开局是房间模式
	get_parent().add_child(b)
	return b


func _setup_mode_btn() -> void:
	var found := _find("map_mode") as TextureButton
	if found != null:
		_mode_btn = found
	else:
		_mode_btn = TextureButton.new()
		_mode_btn.name = "map_mode"
		_mode_btn.position = MODE_POS
		_mode_btn.scale = Vector2(MODE_SCALE, MODE_SCALE)
		get_parent().add_child(_mode_btn)
	# **两条路都得接这一下**（踩过 2026-09-02）：原先场景里没有 map_mode，
	# 只有代码建的那条路接了 pressed；把它摆进 main.tscn 之后上面那个分支
	# 直接 return 了 —— 按钮画得好好的、贴图也会跟着 set_mode 换，
	# 就是点了没反应，而且不报任何错（同 yunque 那颗 set_script 的坑）。
	#
	# 场景里也**不要**用编辑器连这个信号：连了这儿就成了第二次连接，
	# 一次点击切两回 = 看着没切。真要在编辑器里连，就把下面这段删掉。
	if not _mode_btn.pressed.is_connected(toggle_mode):
		_mode_btn.pressed.connect(toggle_mode)


## 云雀音频探测。**正常路径是场景里那颗**（main.tscn 的
## `player/cam/display_screen/yunque_detect_button`，脚本也挂在场景里了）——
## 这儿只负责让它跟着地图拖动、以及只在风管页显示。
## 场景里要是没有了才代码建一个顶上，那时候才需要在这儿补挂脚本。
func _setup_echo_btn() -> void:
	var found := _find("yunque_detect_button") as TextureButton
	if found != null:
		_echo_btn = found
		if _echo_btn.get_script() == null:
			_echo_btn.set_script(ECHO_SCRIPT)
			# **必须手动补一次初始化**：给已经在树里的节点 set_script()，
			# Godot 不会再叫一次 `_ready`。不补的话贴图和 pressed 都没接上，
			# 按钮点了没反应且不报错（见 yunque_detect.gd/arm 的说明）。
			_echo_btn.call("arm")
	else:
		_echo_btn = TextureButton.new()
		_echo_btn.name = "yunque_detect_button"
		# **脚本必须在 add_child 之前挂**（踩过）：`set_script()` 只会跑脚本的
		# `_init`，**不会补一次 `_ready`**。先进树再挂脚本的话，
		# yunque_detect.gd 的 `_ready`（贴图 + `pressed.connect`）一次都不跑，
		# 按钮画得好好的、点了完全没反应，而且不报任何错。
		_echo_btn.set_script(ECHO_SCRIPT)
		_echo_btn.position = ECHO_POS
		_echo_btn.scale = Vector2(ECHO_SCALE, ECHO_SCALE)
		get_parent().add_child(_echo_btn)
	# 开局是房间模式，先藏着；set_mode() 之后才由它决定露不露。
	_echo_btn.visible = (mode == Mode.VENT)
	print("[cam_map] 云雀音频探测键：%s  位置 %s  缩放 %.3f"
			% ["场景里的" if found != null else "代码建的",
					_echo_btn.position, _echo_btn.scale.x])


func _setup_grip() -> void:
	_home = position
	_btn_off.clear()
	for b in _btn:
		_btn_off.append(b.position - position if b else Vector2.ZERO)
	if _mode_btn:
		_mode_off = _mode_btn.position - position
	if _echo_btn:
		_echo_off = _echo_btn.position - position

	_grip = Control.new()
	_grip.name = "drag_grip"
	_grip.position = -_map_size() * 0.5          # 贴图左上角
	_grip.size = Vector2(GRIP, GRIP)
	_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	_grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_grip.gui_input.connect(_on_grip_input)
	_grip.mouse_entered.connect(_set_hover.bind(true))
	_grip.mouse_exited.connect(_set_hover.bind(false))
	add_child(_grip)


func _on_grip_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb:
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.double_click:
			_dragging = false
			reset_map()
		else:
			_dragging = mb.pressed
			if _dragging:
				# 记的是「地图中心 - 鼠标」而不是每帧的位移量：中途丢一两个
				# 移动事件、或者位置被 _clamp_pos 夹住，都不会累积出偏移。
				_anchor = position - _at(mb)
		queue_redraw()
		_grip.accept_event()
	elif _dragging and e is InputEventMouseMotion:
		move_map(_anchor + _at(e as InputEventMouse))
		_grip.accept_event()


func _set_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


## 把事件自带的坐标换算成 display_screen 局部坐标 —— 跟 position 同一个坐标系。
##
## 用 e.position 而不是 get_local_mouse_position()：gui_input 收到的坐标已经是
## 抓手的局部坐标，顺着 get_global_transform() 换回去是精确的，也不用管 cam
## 缩放到多少、平板翻到哪一帧、Camera2D 横着挪到了哪。
func _at(e: InputEventMouse) -> Vector2:
	return (get_parent() as Node2D).to_local(_grip.get_global_transform() * e.position)


func _map_size() -> Vector2:
	return texture.get_size() if texture else Vector2.ZERO


## 把地图中心夹回屏幕内，四条边都不许越出去。
## 屏幕矩形按 display_room 算 —— 它才是「监控画面」那块地方，而且跟地图是
## 兄弟，坐标系一样，不用做任何换算。
## 地图比屏幕还大的那个轴上 lo 会大于 hi，夹不住，就退化成「屏幕必须被盖满」。
func _clamp_pos(p: Vector2) -> Vector2:
	if display == null or display.texture == null:
		return p
	var half_screen := display.texture.get_size() * display.scale * 0.5
	var half_map := _map_size() * scale * 0.5
	var lo := display.position - half_screen + half_map
	var hi := display.position + half_screen - half_map
	# 出厂位置本来就压着屏幕下边缘 1.6px（地图 470.7 高，屏幕 720，中心摆在
	# y=126.3 而上限是 124.7）。把它并进范围里，免得第一次抓上去就先跳一下。
	lo = lo.min(_home)
	hi = hi.max(_home)
	return Vector2(
		clampf(p.x, minf(lo.x, hi.x), maxf(lo.x, hi.x)),
		clampf(p.y, minf(lo.y, hi.y), maxf(lo.y, hi.y)),
	)


## 左上角那个直角括号 + 三道斜杠。Sprite2D 先把贴图画完才轮到 _draw()，
## 所以这里画的东西是叠在地图上面的。
## 线宽和斜杠间距**跟 GRIP 一样是贴图像素，所以 2026-09-07 也一起乘了 2**
## （贴图翻倍 + 节点 scale 减半 = 屏幕上没变）。忘了乘的话括号会细成一根发丝。
func _draw() -> void:
	var o := -_map_size() * 0.5 + Vector2(GRIP_PAD, GRIP_PAD)
	var l := GRIP - GRIP_PAD * 2.0
	var live := _dragging or _hover
	var c := C_GRIP_ON if live else C_GRIP
	var w := 10.0 if live else 6.0
	draw_line(o + Vector2(0.0, l), o, c, w)
	draw_line(o, o + Vector2(l, 0.0), c, w)
	for i in 3:
		var d := 24.0 + i * 14.0
		draw_line(o + Vector2(0.0, d), o + Vector2(d, 0.0), c, 4.0)
