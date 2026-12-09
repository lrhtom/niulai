extends Node2D
## 「回家」那间屋动起来（用户令 2026-09-10）——
##
##     「动态渲染家里面的场景 比如窗口随风随机飘荡和灯光微微呼吸等等
##       上面的烟雾报警器的红光也是一直一闪一闪才比较好」
##
## 挂在 `bg` 底下（home.gd 建的，排在热点按钮前面 = 画在按钮底下）。
## 相机平移、bg 的 2 倍缩放都是父节点的事，这里的坐标一律是**全景图上的像素**
## 减半幅（bg 是 centered 的），跟 home.gd 摆热点同一个换算。
##
## 三样东西，素材和坐标全在 `2d/home/anim/parts.json`（post_home_anim.py 写的，
## 坐标是 build_home.export_anim() 投影算出来的，不是在截图上量的）：
##
##   风     窗户 + 窗帘那一块的 40 帧（一阵风，首尾两帧 = 静止）。
##          **那一块一直盖在底板上**，静止时停在第 0 帧 —— 不是「来风才贴上去」，
##          那样贴上去那一下只要跟底板差一个色阶就会闪一下。
##          来风的时候：隔 GUST_GAP 秒随机来一阵；每阵随机播到整段的某一处
##          （GUST_PEAK）再平滑倒回来，所以一阵大一阵小；帧与帧之间交叉淡化，
##          40 帧撑 3 秒不显得卡。
##   呼吸   底板往「关灯版」挪 0 ~ BREATH_MAX（shader：2d/fx/home_breath.gdshader）。
##          两条周期不一样的正弦叠起来，不是规规矩矩的一呼一吸。
##   烟感灯 天花板上那颗红灯，一直一闪一闪。底图里是熄的，亮的那一拍画在这儿：
##          一颗亮红的芯 + 一圈淡红的晕（叠加混合，照在天花上那一小片）。

const PARTS := "res://2d/home/anim/parts.json"
const DIR := "res://2d/home/anim/"
const SHADER := preload("res://2d/fx/home_breath.gdshader")

## ---- 灯光呼吸
## 最暗那一刻，两盏灯的贡献少多少（0.08 = 百分之八）。「微微」—— 再大就是灯要坏了。
const BREATH_MAX := 0.08
## 两条正弦的周期（秒）。互质的两个数叠起来，要很久才重复一次。
const BREATH_P1 := 3.7
const BREATH_P2 := 6.3

## ---- 风
const GUST_GAP := Vector2(5.0, 13.0)       ## 两阵风之间隔多久（秒）
const GUST_FIRST := Vector2(1.5, 4.0)      ## 进屋之后多久来第一阵
const GUST_PEAK := Vector2(0.40, 1.0)      ## 这一阵播到整段的哪儿（1 = 整阵播完）
const GUST_SPEED := Vector2(0.85, 1.15)    ## 快慢

## ---- 烟感灯
const LED_PERIOD := 1.2                    ## 一闪一个周期（秒）
const LED_ON := 0.22                       ## 其中亮多久
const LED_FADE := 0.04                     ## 亮灭各有这么点渐变，别像开关一样硬
const LED_COLOR := Color(1.0, 0.10, 0.06)
## 芯的半径（全景图像素；bg 放大 2 倍上屏）。烟感那只白圆盘在图上才 20 像素宽，
## 芯要是 7 就快跟盘子一样大了 —— 读成天花板上挂了一颗红灯泡，不是一颗待机灯。
const LED_CORE := 3.0
const LED_HALO := 30.0                     ## 晕的半径（照在天花板上那一小片）
const LED_HALO_A := 0.55                   ## 晕最亮时的不透明度

var parts := {}
var _bg: Sprite2D
var _half := Vector2(1440.0, 480.0)
var _mats: Array[ShaderMaterial] = []

var _frames: Array[Texture2D] = []
var _a: Sprite2D                           ## 当前帧
var _b: Sprite2D                           ## 下一帧（交叉淡化用）
var _fps := 12.0
var _n := 0

## 风的状态。_gust_t < 0 = 这会儿没风（停在第 0 帧，数着 _wait）
var _wait := 0.0
var _gust_t := -1.0
var _gust_len := 0.0
var _peak := 0.0
var _full := false
## 当前停在第几帧（小数），给探针看
var pos := 0.0

var _led: Node2D
var _led_core: Sprite2D
var _led_halo: Sprite2D
var _led_phase := 0.0
var _clock := 0.0
## 当前的呼吸量和烟感灯亮度，给探针看
var breath := 0.0
var led_level := 0.0


func _ready() -> void:
	_bg = get_parent() as Sprite2D
	if _bg == null or _bg.texture == null:
		push_warning("[home_anim] 不在 bg 底下，不动了")
		set_process(false)
		return
	_half = _bg.texture.get_size() * 0.5
	parts = _read(PARTS)
	if parts.is_empty():
		push_warning("[home_anim] 没有 %s，屋里不动（跑 post_home_anim.py）" % PARTS)
		set_process(false)
		return
	_setup_breath()
	_setup_gust()
	_setup_led()
	_wait = randf_range(GUST_FIRST.x, GUST_FIRST.y)
	_led_phase = randf() * LED_PERIOD


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return j if j is Dictionary else {}


# ================================================================ 呼吸
func _make_mat(region: Rect2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("lamp_l", load(DIR + String(parts.get("lamp", "lamp_l.png"))))
	m.set_shader_parameter("region", Vector4(region.position.x, region.position.y,
			region.size.x, region.size.y))
	m.set_shader_parameter("breath", 0.0)
	_mats.append(m)
	return m


func _setup_breath() -> void:
	if not parts.has("lamp"):
		return
	_bg.material = _make_mat(Rect2(0, 0, 1, 1))


func _breath_at(t: float) -> float:
	# 0..1：两条正弦叠起来再压回 0..1
	var s := 0.6 * sin(TAU * t / BREATH_P1) + 0.4 * sin(TAU * t / BREATH_P2 + 1.3)
	return BREATH_MAX * (0.5 + 0.5 * s)


# ================================================================ 风
func _setup_gust() -> void:
	var g: Dictionary = parts.get("gust", {})
	_n = int(g.get("frames", 0))
	if _n < 2:
		return
	for i in _n:
		var tex := load(DIR + String(g.get("files", "gust_%02d.png")) % i) as Texture2D
		if tex == null:
			push_warning("[home_anim] 风那一块少了第 %d 帧，风不动了" % i)
			_frames.clear()
			return
		_frames.append(tex)
	_fps = float(_n - 1) / maxf(0.1, float(g.get("dur", 3.2)))
	var r: Array = g.get("rect", [0, 0, 1, 1])
	var pano := _half * 2.0
	var reg := Rect2(float(r[0]) / pano.x, float(r[1]) / pano.y,
			float(r[2]) / pano.x, float(r[3]) / pano.y)
	var at := Vector2(float(r[0]), float(r[1])) - _half
	_a = _gust_sprite("gust_a", at, reg)
	_b = _gust_sprite("gust_b", at, reg)
	_b.modulate.a = 0.0
	_show(0.0)


func _gust_sprite(nm: String, at: Vector2, reg: Rect2) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = nm
	s.centered = false
	s.position = at
	s.texture = _frames[0]
	if parts.has("lamp"):
		s.material = _make_mat(reg)
	add_child(s)
	return s


## 摆到第 p 帧（小数）：A 是整数那一帧，B 是下一帧、按小数部分淡上来。
func _show(p: float) -> void:
	pos = clampf(p, 0.0, float(_n - 1))
	var k := int(floor(pos))
	var f := pos - float(k)
	_a.texture = _frames[k]
	if f > 0.001 and k + 1 < _n:
		_b.texture = _frames[k + 1]
		_b.modulate.a = f
	else:
		_b.modulate.a = 0.0


func _start_gust() -> void:
	var top := float(_n - 1)
	_peak = randf_range(GUST_PEAK.x, GUST_PEAK.y) * top
	_full = _peak >= top * 0.95
	var spd := randf_range(GUST_SPEED.x, GUST_SPEED.y)
	# 整阵：按帧率一路播到底（帧里自己带了起风和停风）。
	# 半阵：播到 _peak 再倒回来，一去一回各用 _peak / fps 秒。
	_gust_len = (top if _full else 2.0 * _peak) / (_fps * spd)
	_gust_t = 0.0


func _step_gust(dt: float) -> void:
	if _frames.is_empty():
		return
	if _gust_t < 0.0:
		_wait -= dt
		if _wait <= 0.0:
			_start_gust()
		return
	_gust_t += dt
	var u := clampf(_gust_t / _gust_len, 0.0, 1.0)
	if _full:
		_show(u * float(_n - 1))
	else:
		# 余弦包一下：起步、折返、落回去都是平滑的，折返那一下不会「顿」
		_show(_peak * 0.5 * (1.0 - cos(TAU * u)))
	if u >= 1.0:
		_show(0.0)
		_gust_t = -1.0
		_wait = randf_range(GUST_GAP.x, GUST_GAP.y)


## 马上来一阵（探针用，也方便以后接一扇门「砰」一下之类的事件）。
func gust_now(peak := 1.0) -> void:
	if _frames.is_empty():
		return
	_start_gust()
	var top := float(_n - 1)
	_peak = clampf(peak, 0.05, 1.0) * top
	_full = _peak >= top * 0.95
	_gust_len = (top if _full else 2.0 * _peak) / _fps


func gusting() -> bool:
	return _gust_t >= 0.0


# ================================================================ 烟感灯
func _dot_tex(size: int, soft: float) -> GradientTexture2D:
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gr.add_point(soft, Color(1, 1, 1, 0.85))
	var t := GradientTexture2D.new()
	t.gradient = gr
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = size
	t.height = size
	return t


func _setup_led() -> void:
	var p: Array = parts.get("led", [])
	if p.size() < 2:
		return
	_led = Node2D.new()
	_led.name = "smoke_led"
	_led.position = Vector2(float(p[0]), float(p[1])) - _half
	add_child(_led)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_led_halo = Sprite2D.new()
	_led_halo.name = "halo"
	_led_halo.texture = _dot_tex(128, 0.25)
	_led_halo.scale = Vector2.ONE * (LED_HALO * 2.0 / 128.0)
	_led_halo.material = add
	_led_halo.modulate = Color(LED_COLOR, 0.0)
	_led.add_child(_led_halo)
	_led_core = Sprite2D.new()
	_led_core.name = "core"
	_led_core.texture = _dot_tex(32, 0.55)
	_led_core.scale = Vector2.ONE * (LED_CORE * 2.0 / 32.0)
	_led_core.material = add
	_led_core.modulate = Color(1.0, 0.35, 0.28, 0.0)   # 芯偏亮一点、不那么纯红
	_led.add_child(_led_core)


func _led_at(t: float) -> float:
	var u := fmod(t + _led_phase, LED_PERIOD)
	if u < LED_FADE:
		return u / LED_FADE
	if u < LED_ON:
		return 1.0
	if u < LED_ON + LED_FADE:
		return 1.0 - (u - LED_ON) / LED_FADE
	return 0.0


# ================================================================ 每帧
func _process(dt: float) -> void:
	_clock += dt
	breath = _breath_at(_clock)
	for m in _mats:
		m.set_shader_parameter("breath", breath)
	_step_gust(dt)
	if _led != null:
		led_level = _led_at(_clock)
		_led_core.modulate.a = led_level
		_led_halo.modulate.a = led_level * LED_HALO_A
