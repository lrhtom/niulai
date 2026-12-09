extends Node2D

## 自爆结局 —— `ending/boom.tscn` 的根（2026-09-10：Blender 渲的板子 + 2D 图层）
##
## 用户令 2026-09-09 / 10：
##
##     「播放一段 3d 由下到上的牛来大楼爆炸的动画 然后炸完后整个大楼是着火
##       并且镜头 8 字晃动 然后开始播放字幕」
##     「爆炸特效要真实」
##     「火焰使用真实火焰纹理 并且使用 blender + 2d 场景」
##
## 时间线：**亮 -> 一层一层往上炸 -> 整楼烧着 + 镜头晃 8 字 -> 一句一句字幕 -> 进牢房**。
##
## ## 画面是怎么拼的（全部是 Blender 渲的，这儿只负责叠和摆）
##
##     2d/gate/gate.png            底板 —— 主菜单那张（玩家看了半天的那栋楼）
##     2d/ending/boom/dark_<层>.png  这一层"灭"：灯灭、窗黑（gate_dark 减底板）
##     2d/ending/boom/fire_<层>.png  这一层"烧"：屋里橙光、立面被火照着（gate_fire 减 dark）
##     2d/ending/boom/fire_ground.png 广场被火照亮
##     2d/ending/fx_boom.png       爆炸，8x8 序列帧，一次性（Mantaflow 模拟的）
##     2d/ending/fx_flame.png      火苗，8x8 序列帧，循环（同上）
##     2d/ending/fx_smoke.png      烟团，8x8 序列帧，循环（同上）
##
## 板子那三张的管线在 `art/script/build_gate.py`（`dark` / `fire` 两个变体）+
## `post_gate_boom.py`（按楼层切成横带）；序列帧在 `build_fire_fx.py` +
## `post_fire_fx.py`。每层在底板上占哪条横带、窗带在哪，读 `boom/layout.json`，
## **这儿一个像素坐标都不手敲**。
##
## ## 「由下到上」
##
## 楼层表从下往上一层一个 `_Floor`（1F..6F + 屋面），每隔 `T_STEP` 秒炸上面那层。
## 一层炸 = 这一层的 `dark` 图层一下子盖上（灯灭窗黑）+ 窗带上放三团爆炸序列
## + 碎块往外飞 + 屏幕闪白 + 镜头震 + 一声爆炸。炸过 `FIRE_LAG` 秒之后这一层
## **开始烧**：`fire` 图层带着抖动淡进来（那是 Cycles 真渲的火光照在墙上的样子）、
## 窗带上一排火苗序列帧亮起来、烟从层顶往上冒、火星往上飘。
## 所以楼是从下往上一层一层烧起来的，跟炸的顺序一致。
##
## ## 镜头的 8 字
##
## 跟主菜单同一个做法（gate.gd）：8 字写在底板 `_bg.position` 上，所有图层都是
## 它的子节点，白继承。利萨茹 1:2 —— 横 `sin(wt)`、竖 `sin(2wt)` —— 轨迹就是一个 8。
## 幅度从最后一炸之后 `EIGHT_RISE` 秒内淡进来：爆炸阶段镜头是震的，两种运动
## 叠在一起读不出哪个是哪个。底板比视口大一圈（`OVERSCAN`），晃到头也露不出边。
##
## ## 为什么不是实时 3D
##
## 2026-09-10 上午试过把楼导成 glb 在 Godot 里实时炸（粒子 + 灯）。火用粒子怎么调
## 都是一片发光的泡泡 —— 火的形状只有流体给得出来；而且全作别的画面全是 Blender
## 渲的，一屏实时的跟别处不是一个质感。用户当天否了，那一版删干净了。
##
## ## 存档那两件事仍然在**演完**才做
##
## `go_to_jail()` 放在最后一句翻完之后。引爆到判刑之间隔着一整段叙述，
## 中途退出的话这个号还没被锁死 —— 那是对玩家更宽的一边。

const TYPER := preload("res://code/ending/typer.gd")
const END := preload("res://code/endings.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")

const BG_PATH := "res://2d/gate/gate.png"
const BOOM_DIR := "res://2d/ending/boom/"
const LAYOUT := BOOM_DIR + "layout.json"
const FX_FLAME := "res://2d/ending/fx_flame.png"
const FX_BOOM := "res://2d/ending/fx_boom.png"
const FX_SMOKE := "res://2d/ending/fx_smoke.png"
## 序列图 8x8。**跟 post_fire_fx.GRID 一致**。
const GRID := 8

## 爆炸 / 火声。**合成的**，见 art/script/gen_ending_sfx.py。
const S_BOOM := preload("res://audio/ending/explosion.wav")
const S_FIRE := preload("res://audio/ending/fire.wav")
## 全作最响的一下之一，**不压到 -13 dBFS 那条界面音的线上**（quiet_sfx.py 的
## SKIP_DIRS 里有 ending/）。中间几层小一点，最后一层顶格。
const BOOM_DB := -1.0
const BOOM_SMALL_DB := -6.0
const FIRE_DB := -9.0

const KEY_PRE := "END_BOOM"

# ---------------------------------------------------------------- 时间线（秒，从进场算）
const FADE_IN := 0.9
## 第一层什么时候炸。前面这一秒多是**给玩家看清楚这是哪栋楼的**。
const T_FIRST := 1.9
## 逐层往上，一层隔多久。七下（六层 + 屋面）一共 3.3 秒。
const T_STEP := 0.55
## 一层炸完多久起火。
const FIRE_LAG := 0.45
## 火光那一层淡进来要多久。
const FIRE_RISE := 2.4
## 最后一炸之后多久出字幕。
const SUBS_AFTER := 2.8
const FADE_OUT := 2.2

# ---------------------------------------------------------------- 镜头
## 底板比视口大多少。主菜单是 1.04；这儿还要震，给到 1.10。
const OVERSCAN := 1.10
## 8 字：横幅 / 竖幅（视口像素）/ 一圈几秒。竖向频率是横向的两倍 = 8。
const EIGHT_X := 44.0
const EIGHT_Y := 20.0
const EIGHT_T := 7.5
const EIGHT_RISE := 2.5
## 爆炸震动：最大位移（像素）/ 每秒衰掉多少。
const SHAKE_MAX := 42.0
const SHAKE_DECAY := 1.7

# ---------------------------------------------------------------- 图层 / 序列帧
## 序列帧播放速度（帧/秒）。模拟是 24 fps 跑的，火苗按 24 播就是原速；
## 爆炸播快一点 —— 64 帧 2 秒，真实爆炸的火球本来就只有一两秒。
const FLAME_FPS := 24.0
const BOOM_FPS := 26.0
const SMOKE_FPS := 14.0
## 火苗多高（窗带高的几倍）、横向每隔窗带高的几倍一朵。
## **第一版 2.1 / 0.95：整栋楼糊成一堵火墙，楼都看不见了。** 窗口里舔出来的火
## 一两个窗高就够，疏一点楼才露得出来 —— 楼在烧，不是楼没了。
const FLAME_H := 1.3
const FLAME_GAP := 1.6
## 火苗最高多少像素（底板像素）。6F 那片通高玻璃和屋面的"窗带"有四五百像素高，
## 照倍数算火苗六百多像素，楼顶又成一堵火墙 —— 封顶。
const FLAME_MAX := 300.0
## 一层放几团爆炸；屋面少一团。
## **四团、错开、大小不一** —— 三个一样大的圆并排是三个气球，
## 一串大小不一、前后错开二百来毫秒的才是"一层楼炸开"。
const BOOM_N := 4
## 烟：每层同时最多几团 / 多久冒一团 / 活多久 / 每秒往上飘多少像素（底板像素）
const SMOKE_MAX := 3
const SMOKE_EVERY := 0.75
const SMOKE_LIFE := Vector2(5.0, 8.5)
const SMOKE_RISE := Vector2(45.0, 95.0)
const C_SMOKE := Color(0.30, 0.26, 0.24, 0.72)
## 火光那一层抖动的幅度。
const FLICK_A := 0.14
## 屏幕闪白：最亮多白 / 多久褪掉。
const FLASH_WHITE := 0.62
const FLASH_WHITE_TAU := 0.14


## 序列帧精灵：8x8 的一张图逐帧翻；可循环、可一次性、可当烟往上飘。
class _Flip extends Sprite2D:
	var fps := 24.0
	var loop := true
	var t := 0.0
	var dead := false
	var fade_in := 0.0          ## 秒；> 0 = 头这么久淡进来
	var life := 0.0             ## > 0 = 活这么久之后没了（烟）
	var rise := 0.0             ## 烟：每秒往上多少像素
	var grow := 1.0             ## 烟：活到头放大到几倍
	var base := 1.0             ## 起始缩放
	var a0 := 1.0
	var grow_frames := 0.0      ## > 0：播到这一帧时放大到 grow 倍（爆炸越滚越大）
	var pop := false            ## life 那一路用"一出来就最亮、然后散掉"的包络（火球）
	var fade_out_from := -1.0   ## >= 0：从这一帧起线性淡出（加法那层）
	var fade_out_span := 0.0    ## 淡出用几帧；0 = 淡到最后一帧
	var fade_in_to := -1.0      ## >= 0：从 0 到这一帧线性淡进来（混合那层）

	func setup(tex: Texture2D, fps_: float, loop_: bool, grid: int) -> void:
		texture = tex
		hframes = grid
		vframes = grid
		frame = 0
		centered = true
		fps = fps_
		loop = loop_

	func step(delta: float) -> void:
		t += delta
		if t < 0.0:
			return
		var n := hframes * vframes
		var f := int(t * fps)
		if loop:
			frame = f % n
		else:
			if f >= n:
				dead = true
				visible = false
				return
			frame = f
		var a := a0
		if fade_in > 0.0:
			a *= clampf(t / fade_in, 0.0, 1.0)
		var ff := t * fps
		if fade_out_from >= 0.0:
			var span := fade_out_span if fade_out_span > 0.0 else maxf(1.0, float(n) - fade_out_from)
			a *= 1.0 - clampf((ff - fade_out_from) / span, 0.0, 1.0)
		if fade_in_to > 0.0:
			a *= clampf(ff / fade_in_to, 0.0, 1.0)
		if grow_frames > 0.0:
			var g := base * (1.0 + (grow - 1.0) * clampf(ff / grow_frames, 0.0, 1.0))
			scale = Vector2(g, g)
		if life > 0.0:
			var u := t / life
			if u >= 1.0:
				dead = true
				visible = false
				return
			position.y -= rise * delta
			# 火球：胀得先快后慢（sqrt），烟：匀速长
			var g := sqrt(u) if pop else u
			var s := base * (1.0 + (grow - 1.0) * g)
			scale = Vector2(s, s)
			if pop:
				a *= (1.0 - u) * (1.0 - u)
			else:
				# 头 0.6 秒淡进，然后线性淡出
				a *= minf(1.0, t / 0.6) * (1.0 - u)
		modulate.a = a


## 一层的东西。
class _Floor:
	var name := ""
	var rect := Rect2()          ## 这一层在底板上占的横带（底板像素）
	var win := Rect2()           ## 窗带
	var dark: Sprite2D
	var fire: Sprite2D
	var flames: Array[_Flip] = []
	var embers: CPUParticles2D
	var debris: CPUParticles2D
	var blown := false
	var burning := false
	var blast_t := -1.0
	var smoke_t := 0.0           ## 距下一团烟
	var smokes: Array[_Flip] = []


var _floors: Array[_Floor] = []
var _bg: Sprite2D
var _half := Vector2.ZERO           ## 底板半尺寸（底板像素）
var _lay_dark: Node2D
var _lay_fire: Node2D
var _lay_ground: Node2D
var _lay_smoke: Node2D
var _lay_flame: Node2D
var _lay_boom: Node2D
var _lay_fx: Node2D
var _ground: Sprite2D
var _booms: Array[_Flip] = []
var _tex_flame: Texture2D
var _tex_boom: Texture2D
var _tex_smoke: Texture2D
var _add_mat: CanvasItemMaterial
var _white: ColorRect
var _white_a := 0.0
var _fire_sfx: AudioStreamPlayer
var _typer: CanvasLayer
var _t := 0.0
var _next := 0
var _shake := 0.0
var _subs := false
var _leaving := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20260910
	_add_mat = CanvasItemMaterial.new()
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_tex_flame = _load_tex(FX_FLAME)
	_tex_boom = _load_tex(FX_BOOM)
	_tex_smoke = _load_tex(FX_SMOKE)

	_build_bg()
	_build_layers()
	_build_flash()

	_fire_sfx = AudioStreamPlayer.new()
	_fire_sfx.name = "fire"
	# 在这儿开循环，不改 .import（同 boss_end 的警笛）。
	# **`loop_end` 必须给真实的帧数**：0 是空区间 [0, 0)，流一开始就走完了，
	# `playing` 当场变 false，一声都没有（2026-09-10 headless 实测）。
	# 导入后的 wav 是 QOA 压缩的，`data.size()` 不是帧数，要用时长 x 采样率。
	var st := S_FIRE.duplicate() as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = int(st.get_length() * st.mix_rate)
	_fire_sfx.stream = st
	_fire_sfx.volume_db = -60.0
	add_child(_fire_sfx)

	_typer = TYPER.new()
	_typer.name = "typer"
	add_child(_typer)
	_typer.finished.connect(_on_done)

	get_viewport().size_changed.connect(_fit)
	_fit()
	SCENE_FADE.play(self, FADE_IN)


## 字幕什么时候开始（秒，从进场算）。探针按它等。
func subs_at() -> float:
	return last_blast_at() + SUBS_AFTER


## 最后一层什么时候炸。
func last_blast_at() -> float:
	return T_FIRST + float(maxi(0, _floors.size() - 1)) * T_STEP


func _load_tex(p: String) -> Texture2D:
	if not ResourceLoader.exists(p):
		push_warning("boom: 没有 %s —— 先跑 headless -- firefx + post_fire_fx.py" % p)
		return null
	return load(p) as Texture2D


# ============================================================================
#  搭
# ============================================================================
func _build_bg() -> void:
	_bg = Sprite2D.new()
	_bg.name = "bg"
	_bg.centered = true
	if ResourceLoader.exists(BG_PATH):
		_bg.texture = load(BG_PATH) as Texture2D
	else:
		push_warning("boom: 没有 %s" % BG_PATH)
	add_child(_bg)
	var sz := Vector2(_bg.texture.get_size()) if _bg.texture != null else Vector2(2880, 1800)
	_half = sz * 0.5
	# 图层的先后 = 画的先后：灭 < 烧 < 地面火光 < 烟 < 火苗 < 爆炸 < 碎块火星
	_lay_dark = _group("dark")
	_lay_fire = _group("fire")
	_lay_ground = _group("ground")
	_lay_smoke = _group("smoke")
	_lay_flame = _group("flame")
	_lay_boom = _group("boom")
	_lay_fx = _group("fx")


func _group(nm: String) -> Node2D:
	var n := Node2D.new()
	n.name = nm
	_bg.add_child(n)
	return n


## 底板按"铺满 + 过扫"缩放并居中（同 gate.gd 的 _fit_bg）。
func _fit() -> void:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	if _bg == null or _bg.texture == null or vp.x <= 0.0:
		return
	var t := Vector2(_bg.texture.get_size())
	var k: float = maxf(vp.x / t.x, vp.y / t.y) * OVERSCAN
	_bg.scale = Vector2(k, k)
	_bg.set_meta(&"home", vp * 0.5)
	_bg.position = vp * 0.5


## 读 layout.json，每层建：灭 / 烧两块图层 + 火星 + 碎块。
func _build_layers() -> void:
	var j: Dictionary = {}
	var f := FileAccess.open(LAYOUT, FileAccess.READ)
	if f != null:
		var v: Variant = JSON.parse_string(f.get_as_text())
		if v is Dictionary:
			j = v
	if j.is_empty():
		push_warning("boom: 没有 %s —— 先跑 headless -- gate dark / gate fire + post_gate_boom.py" % LAYOUT)
		return
	for d: Dictionary in j.get("floors", []):
		var fl := _Floor.new()
		fl.name = String(d["name"])
		fl.rect = _r(d["rect"])
		fl.win = _r(d["win"])
		fl.dark = _layer(_lay_dark, BOOM_DIR + String(d["dark"]), fl.rect)
		fl.fire = _layer(_lay_fire, BOOM_DIR + String(d["fire"]), fl.rect)
		fl.embers = _embers(fl)
		fl.debris = _debris(fl)
		_floors.append(fl)
	var g: Dictionary = j.get("ground", {})
	if not g.is_empty():
		_ground = _layer(_lay_ground, BOOM_DIR + String(g["fire"]), _r(g["rect"]))


func _r(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


## 底板像素坐标 -> `_bg` 的局部坐标（`centered`，原点在图正中）。
func _at(p: Vector2) -> Vector2:
	return p - _half


## 一块图层：按 rect 摆到底板上，一开始全透明。
func _layer(host: Node2D, path: String, rect: Rect2) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = true
	s.modulate.a = 0.0
	if ResourceLoader.exists(path):
		s.texture = load(path) as Texture2D
	s.position = _at(rect.get_center())
	host.add_child(s)
	return s


## 火星：从这一层的窗带往上飘，加法混合的小点。
func _embers(fl: _Floor) -> CPUParticles2D:
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.4, Color(1, 1, 1, 0.7))
	var dot := GradientTexture2D.new()
	dot.gradient = g
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 16
	dot.height = 16
	var p := CPUParticles2D.new()
	p.name = "embers_" + fl.name
	p.texture = dot
	p.amount = 60
	p.lifetime = 3.6
	p.lifetime_randomness = 0.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = fl.win.size * 0.5
	p.position = _at(fl.win.get_center())
	p.direction = Vector2(0.1, -1)
	p.spread = 28.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 190.0
	p.gravity = Vector2(12.0, -30.0)
	p.damping_min = 8.0
	p.damping_max = 25.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.9
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 1.0))
	sc.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.set_offset(0, 0.0)
	ramp.set_color(0, Color(1.0, 0.92, 0.68))
	ramp.set_offset(1, 1.0)
	ramp.set_color(1, Color(0.55, 0.08, 0.02, 0.0))
	ramp.add_point(0.35, Color(1.0, 0.48, 0.10))
	p.color_ramp = ramp
	p.material = _add_mat
	p.emitting = false
	_lay_fx.add_child(p)
	return p


## 碎块：炸的时候从窗带往外抛、掉下去。
func _debris(fl: _Floor) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "debris_" + fl.name
	var img := Image.create(6, 5, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.06, 0.05, 0.05, 1.0))
	p.texture = ImageTexture.create_from_image(img)
	p.amount = 44
	p.lifetime = 3.2
	p.lifetime_randomness = 0.4
	p.one_shot = true
	p.explosiveness = 0.92
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(fl.win.size.x * 0.5, fl.win.size.y * 0.3)
	p.position = _at(fl.win.get_center())
	p.direction = Vector2(0, -1)
	p.spread = 75.0
	p.initial_velocity_min = 260.0
	p.initial_velocity_max = 720.0
	p.gravity = Vector2(0, 980.0)
	p.angular_velocity_min = -600.0
	p.angular_velocity_max = 600.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 2.2
	p.emitting = false
	_lay_fx.add_child(p)
	return p


func _build_flash() -> void:
	# 压在画面上、字幕（96）和黑幕（80）之下。
	var lay := CanvasLayer.new()
	lay.name = "flash"
	lay.layer = 60
	add_child(lay)
	_white = ColorRect.new()
	_white.color = Color(1.0, 0.96, 0.9, 0.0)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_white)


# ============================================================================
#  炸 / 烧
# ============================================================================
func _blast(i: int) -> void:
	var fl := _floors[i]
	var last: bool = i == _floors.size() - 1
	fl.blown = true
	fl.blast_t = _t
	# 灯灭窗黑：一下子，不淡 —— 炸就是一下子的事
	var tw := create_tween()
	tw.tween_property(fl.dark, "modulate:a", 1.0, 0.10)
	# 几团爆炸沿着窗带排开，前后错开、大小不一
	var n := BOOM_N - (1 if fl.name == "roof" else 0)
	var h := clampf(fl.win.size.y * 2.6, 460.0, 900.0)
	for k in n:
		var u := (float(k) + 0.5) / float(n)
		var x := fl.win.position.x + fl.win.size.x * u + _rng.randf_range(-90.0, 90.0)
		# 右边那一截伸到画外了，别把爆炸放到看不见的地方
		x = minf(x, _half.x * 2.0 - 120.0)
		# 挂在窗带上三分之一处：火球是往上翻的，摆在正中下半截全在窗台底下
		var y := fl.win.position.y + fl.win.size.y * 0.35 + _rng.randf_range(-20.0, 20.0)
		_boom_at(Vector2(x, y), h * _rng.randf_range(0.7, 1.25) * (1.3 if last else 1.0),
				_rng.randf_range(0.0, 0.22))
	fl.debris.restart()
	fl.debris.emitting = true
	_white_a = maxf(_white_a, FLASH_WHITE if (last or i == 0) else FLASH_WHITE * 0.45)
	_shake = minf(1.0, _shake + (0.8 if last else 0.5))
	_boom_sfx(BOOM_DB if last else BOOM_SMALL_DB,
			_rng.randf_range(0.86, 0.96) if last else _rng.randf_range(0.98, 1.16))


## 一团爆炸：`h` 是它在底板上多高（像素）。
##
## **同一段序列帧叠两层**：底下一层普通混合（后半段的黑烟靠它，加法画不出暗的
## 东西），上面一层**加法混合**、只在头十几帧亮着 —— 火球阶段是"光"，加在
## 楼上才像一下炸开的闪，混合模式画出来是一块贴在墙上的橙饼（第一版截图）。
## 再加一片径向渐变的闪光盘，头 0.25 秒把这一块整个照白。
func _boom_at(p: Vector2, h: float, delay: float) -> void:
	if _tex_boom == null:
		return
	var px := float(_tex_boom.get_height()) / float(GRID)
	# ---- 火球本体：**拿烟的序列帧染成火色**（用户令 2026-09-10「不要太突兀 /
	# 不透明度从中间四散开」）。爆炸那个模拟出来的火球是一个光溜溜的球，贴多大
	# 都是个橙气球；烟的序列帧有真的翻滚结构，染橙 + 加法混合 + 从一个点胀开
	# 再散掉，才是"轰"的那一团。两团错开叠着，轮廓就不是圆的。
	if _tex_smoke != null:
		var spx := float(_tex_smoke.get_height()) / float(GRID)
		for k in 2:
			var f := _Flip.new()
			f.setup(_tex_smoke, 30.0, true, GRID)
			f.frame = _rng.randi_range(0, GRID * GRID - 1)
			f.position = _at(p + Vector2(_rng.randf_range(-h * 0.18, h * 0.18),
					_rng.randf_range(-h * 0.1, h * 0.1)))
			f.rotation = _rng.randf_range(-PI, PI)
			f.flip_h = _rng.randf() < 0.5
			f.base = h / spx * 0.3
			f.scale = Vector2(f.base, f.base)
			f.grow = 3.4
			f.pop = true
			f.life = _rng.randf_range(0.7, 1.0)
			f.rise = 40.0
			f.a0 = 1.0
			f.t = -delay - float(k) * 0.05
			f.visible = false
			f.material = _add_mat
			# 头上更黄更亮，散开的时候由 pop 那条包络自己暗下去
			f.modulate = Color(1.0, 0.70, 0.28, 0.0)
			_lay_boom.add_child(f)
			_booms.append(f)
		# ---- 炸完那团黑烟：同一张序列图、普通混合、压暗，慢慢往上飘散
		var sm := _Flip.new()
		sm.setup(_tex_smoke, SMOKE_FPS, true, GRID)
		sm.frame = _rng.randi_range(0, GRID * GRID - 1)
		sm.position = _at(p)
		sm.flip_h = _rng.randf() < 0.5
		sm.base = h / spx * 0.55
		sm.scale = Vector2(sm.base, sm.base)
		sm.grow = 2.4
		sm.life = _rng.randf_range(3.0, 4.2)
		sm.rise = 55.0
		sm.a0 = 0.7
		sm.t = -delay - 0.25
		sm.visible = false
		sm.modulate = Color(0.22, 0.19, 0.18, 0.0)
		_lay_boom.add_child(sm)
		_booms.append(sm)
	# ---- 中心那一下亮核：爆炸模拟的序列帧，小一号、只亮头十几帧
	var b := _Flip.new()
	b.setup(_tex_boom, BOOM_FPS, false, GRID)
	b.position = _at(p)
	b.rotation = _rng.randf_range(-0.35, 0.35)
	b.flip_h = _rng.randf() < 0.5
	var s := h * 0.95 / px
	b.base = s * 0.5
	b.scale = Vector2(s * 0.5, s * 0.5)
	b.grow = 2.4
	b.grow_frames = 20.0
	b.t = -delay
	b.visible = false
	b.material = _add_mat
	b.a0 = 1.0
	b.fade_out_from = 4.0
	b.fade_out_span = 12.0
	_lay_boom.add_child(b)
	_booms.append(b)
	# 闪光盘
	var fl := _Flip.new()
	fl.texture = _flash_tex()
	fl.centered = true
	fl.hframes = 1
	fl.vframes = 1
	fl.loop = false
	fl.fps = 1.0 / 0.28          # 一帧 = 整段，0.28 秒后 dead
	fl.position = _at(p)
	var fs := h * 1.25 / 128.0
	fl.scale = Vector2(fs, fs)
	fl.material = _add_mat
	fl.modulate = Color(1.0, 0.85, 0.6, 0.5)
	fl.fade_out_from = 0.0
	fl.t = -delay
	fl.visible = false
	_lay_boom.add_child(fl)
	_booms.append(fl)


var _flash_cache: Texture2D


## 闪光盘：一张 128 的径向渐变，中心白、边上透明。代码生成，不进 2d/。
func _flash_tex() -> Texture2D:
	if _flash_cache != null:
		return _flash_cache
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.3, Color(1, 1, 1, 0.6))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	_flash_cache = t
	return t


func _ignite(fl: _Floor) -> void:
	fl.burning = true
	fl.embers.emitting = true
	# 火苗沿窗带排一排，每朵起始帧随机、大小随机、都从零淡进来
	if _tex_flame != null:
		var px := float(_tex_flame.get_height()) / float(GRID)
		var fh := minf(fl.win.size.y * FLAME_H, FLAME_MAX)
		var gap := minf(fl.win.size.y, FLAME_MAX / FLAME_H) * FLAME_GAP * (1.8 if fl.name == "roof" else 1.0)
		var xmax := minf(fl.win.end.x, _half.x * 2.0 - 40.0)
		var x := fl.win.position.x + gap * 0.5
		while x < xmax:
			var fm := _Flip.new()
			fm.setup(_tex_flame, FLAME_FPS * _rng.randf_range(0.85, 1.15), true, GRID)
			var s := fh / px * _rng.randf_range(0.75, 1.15)
			fm.scale = Vector2(s * _rng.randf_range(0.8, 1.1), s)
			# 脚落在窗台上：序列图里火从帧的底边长起来
			fm.position = _at(Vector2(x + _rng.randf_range(-gap * 0.2, gap * 0.2),
					fl.win.end.y - px * s * 0.36))
			fm.t = _rng.randf() * 2.6
			fm.fade_in = _rng.randf_range(0.5, 1.2)
			fm.a0 = _rng.randf_range(0.7, 0.92)
			fm.material = _add_mat
			fm.modulate = Color(1.0, 0.93, 0.82, 0.0)
			_lay_flame.add_child(fm)
			fl.flames.append(fm)
			x += gap
	if not _fire_sfx.playing:
		_fire_sfx.play()
		var tw := create_tween()
		tw.tween_property(_fire_sfx, "volume_db", FIRE_DB, 3.0)


## 一团烟：从这一层顶上冒出来往上飘。
func _puff(fl: _Floor) -> void:
	if _tex_smoke == null:
		return
	var sm := _Flip.new()
	sm.setup(_tex_smoke, SMOKE_FPS, true, GRID)
	var px := float(_tex_smoke.get_height()) / float(GRID)
	var h := fl.rect.size.y * _rng.randf_range(1.2, 2.0)
	sm.base = h / px
	sm.scale = Vector2(sm.base, sm.base)
	sm.grow = _rng.randf_range(1.8, 2.6)
	sm.life = _rng.randf_range(SMOKE_LIFE.x, SMOKE_LIFE.y)
	sm.rise = _rng.randf_range(SMOKE_RISE.x, SMOKE_RISE.y)
	sm.t = 0.0
	sm.frame = _rng.randi_range(0, GRID * GRID - 1)
	var xmax := minf(fl.win.end.x, _half.x * 2.0 - 40.0)
	sm.position = _at(Vector2(_rng.randf_range(fl.win.position.x, xmax),
			fl.rect.position.y + _rng.randf_range(-10.0, 30.0)))
	sm.modulate = Color(C_SMOKE.r, C_SMOKE.g, C_SMOKE.b, 0.0)
	sm.a0 = C_SMOKE.a
	sm.flip_h = _rng.randf() < 0.5
	_lay_smoke.add_child(sm)
	fl.smokes.append(sm)


func _boom_sfx(db: float, pitch: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = S_BOOM
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


# ============================================================================
#  每帧
# ============================================================================
func _process(delta: float) -> void:
	_t += delta
	while _next < _floors.size() and _t >= T_FIRST + float(_next) * T_STEP:
		_blast(_next)
		_next += 1

	var burning := 0.0
	for fl in _floors:
		if fl.blown and not fl.burning and _t - fl.blast_t >= FIRE_LAG:
			_ignite(fl)
		if not fl.burning:
			continue
		var since := _t - fl.blast_t - FIRE_LAG
		var u: float = clampf(since / FIRE_RISE, 0.0, 1.0)
		u = u * u * (3.0 - 2.0 * u)
		burning += u
		# 火光抖：两个不搭界的频率叠起来，单一正弦会读成「在呼吸」
		var seed := fl.rect.position.y * 0.011
		var flick: float = 1.0 - FLICK_A * 0.5 + FLICK_A * 0.5 * (
				sin(TAU * 1.9 * _t + seed) * 0.6 + sin(TAU * 0.61 * _t + seed * 2.1) * 0.4)
		fl.fire.modulate.a = u * flick
		for fm in fl.flames:
			fm.step(delta)
		# 烟
		fl.smoke_t -= delta
		var alive := 0
		for sm in fl.smokes:
			if not sm.dead:
				alive += 1
		if fl.smoke_t <= 0.0 and alive < SMOKE_MAX:
			_puff(fl)
			fl.smoke_t = SMOKE_EVERY * _rng.randf_range(0.6, 1.4)
		for sm in fl.smokes:
			if not sm.dead:
				sm.step(delta)
	# 死掉的烟收掉
	for fl in _floors:
		for k in range(fl.smokes.size() - 1, -1, -1):
			if fl.smokes[k].dead:
				fl.smokes[k].queue_free()
				fl.smokes.remove_at(k)
	# 广场上的火光跟着楼一起亮
	if _ground != null and not _floors.is_empty():
		_ground.modulate.a = clampf(burning / float(_floors.size()) * 1.6, 0.0, 1.0)
	# 爆炸序列帧
	for k in range(_booms.size() - 1, -1, -1):
		var b := _booms[k]
		b.step(delta)
		if b.t >= 0.0 and not b.dead:
			b.visible = true
		if b.dead:
			b.queue_free()
			_booms.remove_at(k)
	# 闪白褪掉
	_white_a *= exp(-delta / FLASH_WHITE_TAU)
	_white.color.a = _white_a

	_move_camera(delta)

	if not _subs and _next >= _floors.size() and _t >= subs_at():
		_subs = true
		_typer.call("play", END.lines(KEY_PRE))


## 镜头：震（爆炸）+ 8 字（烧着以后），都写在底板的位置上。
func _move_camera(delta: float) -> void:
	if _bg == null:
		return
	_shake = maxf(0.0, _shake - delta * SHAKE_DECAY)
	var s2 := _shake * _shake
	var shake := Vector2(sin(_t * 37.0) * 0.7 + sin(_t * 53.0) * 0.3,
			sin(_t * 41.0 + 1.3) * 0.7 + sin(_t * 61.0) * 0.3) * s2 * SHAKE_MAX
	var eight := Vector2.ZERO
	if _next >= _floors.size() and not _floors.is_empty():
		var since := _t - last_blast_at()
		var wgt: float = clampf(since / EIGHT_RISE, 0.0, 1.0)
		wgt = wgt * wgt * (3.0 - 2.0 * wgt)
		var ph := TAU * since / EIGHT_T
		eight = Vector2(EIGHT_X * sin(ph), EIGHT_Y * sin(2.0 * ph)) * wgt
	var home: Vector2 = _bg.get_meta(&"home", Vector2.ZERO)
	_bg.position = home + shake + eight


## 最后一句翻完了 —— **判决在这一刻生效**。
##
## `go_to_jail()` 一次做两件事：记下自爆结局、把这个号标成蹲监狱。
## 它是幂等的，重复调不会出第二条记录。
func _on_done() -> void:
	if _leaving:
		return
	_leaving = true
	PlayersData.go_to_jail()
	var tw := create_tween()
	tw.tween_property(_fire_sfx, "volume_db", -60.0, FADE_OUT)
	await SCENE_FADE.play_out(self, FADE_OUT)
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(
			String((END.of(END.BOOM) as Dictionary)["back"]))
