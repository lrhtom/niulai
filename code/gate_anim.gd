extends Node2D

## 主菜单底图上那几件**会动的东西**（用户令 2026-09-08：
## 「将首页的背景 3d 渲染为动态 并且时不时有一辆车经过 + 窗户时不时会开关」；
## 追问确认：窗户 = 窗里的灯亮灭，另加招牌偶尔闪、车经过有声音、
## 路灯和门厅灯轻微呼吸）。
##
## ## 底图还是那张静图，动的只有几块小图层
##
## 那张图一帧要渲两分多钟，整屏循环序列担不起（见 `art/script/post_gate_anim.py`
## 文件头）。所以 Blender 那边多渲了三样：窗灯关掉的一版、招牌灭掉的一版、
## 车那条带子的逐帧；后期跟底板逐像素相减，把变了的地方切成带 alpha 的小图 +
## 一个 `parts.json`。这儿把它们摆回原位淡入淡出。
##
## ## 挂在 `bg` 底下，不是挂在根上
##
## 主菜单的底图有两层位移：8 字飘移 + 轻微跟随鼠标（`gate.gd`）。
## 图层是 `bg` 的**子节点**，父节点的 position 和 scale 天然继承 ——
## 一行同步代码都不用写，怎么飘都严丝合缝。
## （挂在根上的话得每帧把两层位移抄一遍，抄漏一处就是图层在底图上滑动。）
##
## ## 坐标是**底图的像素坐标**
##
## `parts.json` 里的 rect 是 2880x1800 那张图上的像素。`bg` 是
## `centered = true` 的 Sprite2D，所以子节点的局部原点在图的**正中**，
## 摆一块图层要减掉半张图：`rect 中心 - 图 / 2`。
##
## ## 四件事各自的节奏
##
##     窗    每 6~18 秒挑一格换状态，亮的会灭、灭的会亮，持续 8~34 秒
##     招牌  每 22~55 秒抖一串（旧灯管的样子），一串 2~5 下
##     车    每 26~62 秒来一辆，两条道随机，24 fps 播一趟 + 立体声的驶过声
##     呼吸  路灯 / 门厅 / 雨篷底下那摊光，几个正弦叠起来，幅度 ±6%
##
## 车的帧数多（两条道 171 张），所以**后台线程预载**：没载完就先不排车，
## 载完了才开始。主菜单一进来就卡 0.8 秒是最不该有的。

const PARTS_PATH := "res://2d/gate/anim/parts.json"
const ANIM_DIR := "res://2d/gate/anim/"
const SND_L2R := "res://audio/sfx/car_pass_l2r.wav"
const SND_R2L := "res://audio/sfx/car_pass_r2l.wav"

## 窗：同时最多几格处在"另一个状态"。**3 是上限** —— 再多就不像"偶尔有人
## 关灯"，像整栋楼在闪。
const WIN_MAX := 3
const WIN_GAP := Vector2(6.0, 18.0)        ## 隔多久挑一格
const WIN_HOLD := Vector2(8.0, 34.0)       ## 换过去之后保持多久
const WIN_FADE := 0.5                      ## 淡入淡出。**不能是 0**：
                                           ## 硬切读作贴图闪了一下，不是有人按了开关

## 招牌：一串抖动
const SIGN_GAP := Vector2(22.0, 55.0)
const SIGN_BLIPS := Vector2i(2, 5)

## 车
const CAR_GAP := Vector2(26.0, 62.0)
## 车那几张图后期缩了一半存（171 张全尺寸要两百多 MB 显存），这儿放回去
const CAR_SCALE := 2.0

## 呼吸光：哪个点、多大、多亮、几秒一个来回、什么色。
## **色要跟那盏灯对上**：门厅和雨篷是冷白 LED，路灯是橙的 ——
## 全给成暖色的话门厅会莫名其妙泛黄，那是这一屏三光对撞里最不能乱的一路
## （memory/art-style-night-campus）。
const BREATHE := {
	"lamp_l": [520.0, 0.10, 7.3, Color(1.00, 0.80, 0.55)],
	"lamp_r": [360.0, 0.07, 9.1, Color(1.00, 0.82, 0.58)],
	"lobby": [700.0, 0.06, 11.5, Color(0.80, 0.90, 1.00)],
	"porch": [520.0, 0.05, 8.7, Color(0.84, 0.92, 1.00)],
}

var _parts: Dictionary = {}
var _half := Vector2.ZERO

var _wins: Array[Sprite2D] = []
var _win_state: Array[float] = []          ## 每格还要保持多久（<=0 = 没在亮）
var _win_t := 0.0

## 招牌那几块**装在一个组里**：它们永远一起亮一起灭，
## 分开 tween 既要对空 Tween 调 `parallel()`（会警告），又多好几条动画。
var _sign_grp: Node2D
var _sign_t := 0.0

var _car: Sprite2D
var _car_lane := ""
var _car_i := 0
var _car_t := 0.0
var _car_next := 0.0
var _car_tex: Dictionary = {}              ## lane -> Array[Texture2D]
var _car_ready: Dictionary = {}
var _sfx: AudioStreamPlayer

var _glow: Array[Sprite2D] = []
var _glow_cfg: Array = []
var _t := 0.0


func boot() -> void:
	if not ResourceLoader.exists(PARTS_PATH):
		# 还没跑 post_gate_anim.py —— 菜单照常，只是不动
		push_warning("gate_anim: 没有 %s，首页不会动" % PARTS_PATH)
		set_process(false)
		return
	var f := FileAccess.open(PARTS_PATH, FileAccess.READ)
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(j) != TYPE_DICTIONARY:
		push_warning("gate_anim: parts.json 读不出来")
		set_process(false)
		return
	_parts = j
	var sz: Array = _parts.get("size", [2880, 1800])
	_half = Vector2(float(sz[0]), float(sz[1])) * 0.5
	_build_layers("windows", _wins)
	_sign_grp = Node2D.new()
	_sign_grp.name = "sign"
	_sign_grp.modulate.a = 0.0
	add_child(_sign_grp)
	var tmp: Array[Sprite2D] = []
	_build_layers("sign", tmp, _sign_grp)
	for i in _wins.size():
		_win_state.append(0.0)
	_build_glow()
	_build_car()
	_win_t = randf_range(WIN_GAP.x, WIN_GAP.y)
	_sign_t = randf_range(SIGN_GAP.x, SIGN_GAP.y)
	_car_next = randf_range(CAR_GAP.x * 0.4, CAR_GAP.y * 0.6)


## 一块图层：按 rect 摆到底图上对应的位置，一开始全透明。
func _build_layers(key: String, out: Array[Sprite2D],
		host: Node2D = null) -> void:
	for item: Dictionary in _parts.get(key, []):
		var path: String = ANIM_DIR + String(item["file"])
		if not ResourceLoader.exists(path):
			continue
		var s := Sprite2D.new()
		s.texture = load(path)
		s.centered = true
		if host == null:
			s.modulate.a = 0.0
		var r: Array = item["rect"]
		s.position = Vector2(float(r[0]) + float(r[2]) * 0.5,
				float(r[1]) + float(r[3]) * 0.5) - _half
		(host if host != null else self).add_child(s)
		out.append(s)


## 呼吸光：一块加法混合的径向渐变。
##
## **不用贴图**：`GradientTexture2D` 自己就能出一个中心亮、边上透明的圆，
## 省一张图，也省得它跟别的素材一起被缩放。位置是 Blender 渲底板时
## 把灯的世界坐标投影下来的（`build_gate.GLOW_POINTS`），不是在图上点的 ——
## 相机或者楼高一改，点在图上的位置就变了，而这东西太淡，错了也看不出来。
func _build_glow() -> void:
	var pts: Dictionary = _parts.get("points", {})
	for key: String in BREATHE.keys():
		if not pts.has(key):
			continue
		var cfg: Array = BREATHE[key]
		var col: Color = cfg[3]
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([col,
				Color(col.r, col.g, col.b, 0.35),
				Color(col.r, col.g, col.b, 0.0)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 256
		tex.height = 256
		var s := Sprite2D.new()
		s.texture = tex
		s.centered = true
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = mat
		s.scale = Vector2.ONE * (float(cfg[0]) / 256.0)
		var p: Array = pts[key]
		s.position = Vector2(float(p[0]), float(p[1])) - _half
		s.modulate.a = 0.0
		add_child(s)
		_glow.append(s)
		_glow_cfg.append(cfg)


func _build_car() -> void:
	var cars: Dictionary = _parts.get("cars", {})
	if cars.is_empty():
		return
	_car = Sprite2D.new()
	_car.centered = true
	_car.visible = false
	_car.scale = Vector2.ONE * CAR_SCALE
	add_child(_car)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Master"
	add_child(_sfx)
	# **后台线程载**：两条道 171 张图，主线程 load() 一进菜单就是一下卡顿
	for lane: String in cars.keys():
		_car_ready[lane] = false
		_car_tex[lane] = []
		for item: Dictionary in (cars[lane] as Dictionary)["frames"]:
			ResourceLoader.load_threaded_request(ANIM_DIR + String(item["file"]))


func _process(delta: float) -> void:
	_t += delta
	_tick_windows(delta)
	_tick_sign(delta)
	_tick_car(delta)
	_tick_glow()


# ============================================================================
#  窗：亮的会灭，灭的会亮
# ============================================================================
func _tick_windows(delta: float) -> void:
	if _wins.is_empty():
		return
	for i in _wins.size():
		if _win_state[i] > 0.0:
			_win_state[i] -= delta
			if _win_state[i] <= 0.0:
				_fade(_wins[i], 0.0, WIN_FADE + 0.2)
	_win_t -= delta
	if _win_t > 0.0:
		return
	_win_t = randf_range(WIN_GAP.x, WIN_GAP.y)
	var busy := 0
	for v in _win_state:
		if v > 0.0:
			busy += 1
	if busy >= WIN_MAX:
		return
	# 在还没换过去的那些里随便挑一格
	var free: Array[int] = []
	for i in _wins.size():
		if _win_state[i] <= 0.0:
			free.append(i)
	if free.is_empty():
		return
	var pick: int = free[randi() % free.size()]
	_win_state[pick] = randf_range(WIN_HOLD.x, WIN_HOLD.y)
	_fade(_wins[pick], 1.0, WIN_FADE)


# ============================================================================
#  招牌：旧灯管那种抖一串
# ============================================================================
func _tick_sign(delta: float) -> void:
	if _sign_grp == null or _sign_grp.get_child_count() == 0:
		return
	_sign_t -= delta
	if _sign_t > 0.0:
		return
	_sign_t = randf_range(SIGN_GAP.x, SIGN_GAP.y)
	var n := randi_range(SIGN_BLIPS.x, SIGN_BLIPS.y)
	var tw := create_tween()
	for k in n:
		# 一下 = 灭一小会儿再回来。**长短随机**，等长的话读作节拍器不是坏灯管
		var down := randf_range(0.04, 0.13)
		tw.tween_property(_sign_grp, "modulate:a", randf_range(0.65, 1.0),
				down * 0.35)
		tw.tween_interval(down)
		tw.tween_property(_sign_grp, "modulate:a", 0.0, down * 0.5)
		tw.tween_interval(randf_range(0.05, 0.22))
	# 最后压一下长的：老灯管点着之前总要犹豫一下
	if randf() < 0.55:
		tw.tween_property(_sign_grp, "modulate:a", 0.9, 0.05)
		tw.tween_interval(randf_range(0.25, 0.6))
		tw.tween_property(_sign_grp, "modulate:a", 0.0, 0.25)


# ============================================================================
#  车
# ============================================================================
func _tick_car(delta: float) -> void:
	if _car == null:
		return
	_poll_car_load()
	if not _car_lane.is_empty():
		_advance_car(delta)
		return
	_car_next -= delta
	if _car_next > 0.0:
		return
	_car_next = randf_range(CAR_GAP.x, CAR_GAP.y)
	var lanes: Array = []
	for k: String in _car_ready.keys():
		if _car_ready[k]:
			lanes.append(k)
	if lanes.is_empty():
		return
	_start_car(String(lanes[randi() % lanes.size()]))


## 后台载完了就把纹理收起来。**每帧只问一次状态**，问完就不管，
## `load_threaded_get` 拿到之后这一道就结束了。
func _poll_car_load() -> void:
	var cars: Dictionary = _parts.get("cars", {})
	for lane: String in _car_ready.keys():
		if _car_ready[lane]:
			continue
		var frames: Array = (cars[lane] as Dictionary)["frames"]
		var arr: Array = _car_tex[lane]
		var i := arr.size()
		if i >= frames.size():
			_car_ready[lane] = true
			continue
		var path: String = ANIM_DIR + String((frames[i] as Dictionary)["file"])
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			arr.append(ResourceLoader.load_threaded_get(path))
		elif st == ResourceLoader.THREAD_LOAD_FAILED \
				or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			arr.append(null)


func _start_car(lane: String) -> void:
	_car_lane = lane
	_car_i = 0
	_car_t = 0.0
	_car.visible = true
	if _sfx != null:
		var p := SND_L2R if lane == "near" else SND_R2L
		if ResourceLoader.exists(p):
			_sfx.stream = load(p)
			_sfx.play()
	_show_car_frame(0)


func _advance_car(delta: float) -> void:
	var lane: Dictionary = (_parts["cars"] as Dictionary)[_car_lane]
	var fps := float(lane.get("fps", 24))
	_car_t += delta
	var want := int(_car_t * fps)
	if want == _car_i:
		return
	var frames: Array = lane["frames"]
	if want >= frames.size():
		_car.visible = false
		_car_lane = ""
		return
	_car_i = want
	_show_car_frame(want)


func _show_car_frame(i: int) -> void:
	var lane: Dictionary = (_parts["cars"] as Dictionary)[_car_lane]
	var frames: Array = lane["frames"]
	var arr: Array = _car_tex[_car_lane]
	if i >= frames.size() or i >= arr.size() or arr[i] == null:
		return
	var item: Dictionary = frames[i]
	var r: Array = item["rect"]
	_car.texture = arr[i]
	_car.position = Vector2(float(r[0]) + float(r[2]) * 0.5,
			float(r[1]) + float(r[3]) * 0.5) - _half


# ============================================================================
#  呼吸
# ============================================================================
## 三个周期不一样的正弦叠起来 —— 单个正弦读得出节拍，叠三个就读作"随便晃"。
func _tick_glow() -> void:
	for i in _glow.size():
		var cfg: Array = _glow_cfg[i]
		var amp := float(cfg[1])
		var per := float(cfg[2])
		var v := 0.55 + 0.28 * sin(_t * TAU / per) \
				+ 0.12 * sin(_t * TAU / (per * 0.37) + 1.3) \
				+ 0.05 * sin(_t * TAU / (per * 0.13) + 2.7)
		_glow[i].modulate.a = clampf(v, 0.0, 1.0) * amp


func _fade(s: Sprite2D, to: float, sec: float) -> void:
	var tw := create_tween()
	tw.tween_property(s, "modulate:a", to, sec).set_trans(Tween.TRANS_SINE)
