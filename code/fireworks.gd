extends Node2D

## 烟花 + 碎屑特效层 —— **代码画的，谁都能挂**
##
## 用在：
##   · `code/promotion.gd`      经理升职考核的恭喜页（烟花 + 碎屑）
##   · `code/you_win_demo.gd`   撑到 6 点的通关屏（只放烟花，用户令 2026-09-02）
##
## 挂法：
##
##     var fx := Node2D.new()
##     fx.set_script(preload("res://code/fireworks.gd"))
##     fx.confetti = true          # 要不要下纸屑，默认不下
##     add_child(fx)
##     move_child(fx, 1)           # **顺序自己排**，见下面
##
## ## 画在哪一层要调用方自己定
##
## CanvasItem 按**子节点顺序**画，后面的盖前面的。`add_child` 是追加到最后 =
## 画在最上面 = 会把字和按钮全埋了。所以挂完记得 `move_child` 挪到该在的位置：
##   · 恭喜页：挪到 0（根节点自己 `_draw()` 画的底色在更下面，字在更上面）
##   · 通关屏：挪到 1（压在底图上，但在时钟和菜单按钮下面）
##
## ## 为什么不用 GPUParticles2D
##
## 得配 ParticleProcessMaterial + 曲线资源，全是 .tres，改一个数就得开编辑器。
## 这个项目别处也一律是代码建界面（见 code/floor2/fix_tasks/_base.gd 文件头）。
## `_draw()` 手画：一屏两百多片碎屑 + 几发烟花，参数全在这个文件里，
## 调手感不用开编辑器，也不产生任何素材文件。
##
## ## 「3D 旋转」是怎么装出来的
##
## 每片碎屑记一个 `spin` 相位，画的时候把**宽度**乘 |cos(spin)|：
## 正对镜头时最宽，转到侧面时收成一条线，再转过去又变宽 —— 这就是一张卡片
## 绕竖轴翻转的投影。cos 变号的那一刻换成"背面"那个更暗的颜色，
## 翻面就看得出来了。再叠一个慢慢变的 `tilt`（画面内的旋转）就是在翻跟头。
##
## 真上 3D（Sprite3D + 四元数）也能做，但为了几百片纸屑请一整套 3D 管线、
## 还要在 2D 界面上处理透视和排序，不划算。

## 烟花 / 碎屑共用的一组亮色。**跟这栋楼的灯是同一套**（青蓝 / 琥珀 / 绿 /
## 锈红 / 白），不用彩虹色 —— 那会让画面看着像是从别的游戏里抠来的。
const PALETTE := [
	Color(0.973, 0.690, 0.376),
	Color(0.494, 0.769, 0.784),
	Color(0.541, 0.855, 0.588),
	Color(0.910, 0.451, 0.427),
	Color(0.933, 0.925, 0.878),
	Color(0.765, 0.612, 0.925),
]

# ---------------------------------------------------------------- 烟花
const BURST_EVERY := 0.34       ## 隔多久放一发（同屏 ~5.6 发）
const RISE_SECS := 0.55         ## 升空用多久
const SPARK_LIFE := 1.35        ## 炸开之后火星活多久
const SPARKS := 58              ## 一发几颗火星
## 初速（像素/秒）。阻尼是指数衰减，火星最远只飞 SPARK_V / SPARK_DRAG
## ≈ 595 像素 —— 在 2560x1600 上这个半径才撑得起一朵烟花；
## 原来 900 时炸开只有 428 像素，远看像一小簇火星。
const SPARK_V := 1250.0
const SPARK_DRAG := 2.1         ## 速度衰减，越大收得越快
const GRAV := 620.0
const FLASH_SECS := 0.10        ## 炸开瞬间那团白光

# ---------------------------------------------------------------- 碎屑
const CONF_N := 240
const CONF_W := 26.0            ## 一片多宽（正对镜头时）
const CONF_H := 40.0
const CONF_FALL := [170.0, 340.0]      ## 下落速度区间
const CONF_DRIFT := 120.0              ## 左右飘的幅度
const CONF_SPIN := [3.0, 7.5]          ## 绕竖轴翻转的角速度
const CONF_TILT := [-2.2, 2.2]         ## 画面内翻跟头的角速度

## 炸开那一声（用户令 2026-09-12「并且烟花爆炸效果你也找相关音效」）。
## 三条都是合成的（`art/script/gen_firework_sfx.py`：炸裂 + 闷响 + 一串火星噼啪 + 回声），
## 每发**随机挑一条、随机变调**—— 0.34 秒一发，同一条原样连放五遍一耳朵就听出来是复制的。
const BURST_SFX: Array[AudioStream] = [
	preload("res://audio/sfx/firework_1.wav"),
	preload("res://audio/sfx/firework_2.wav"),
	preload("res://audio/sfx/firework_3.wav"),
]
## 一发多响 / 上下浮动多少 / 变调范围。
## 文件峰值已经在 -13 dBFS 那条线上（见生成脚本），这儿再压一档：
## 烟花是衬在结算页背后的，不该盖过那声「干得好」
const FIRE_DB := -6.0
const FIRE_DB_JITTER := 2.0
const FIRE_PITCH := Vector2(0.90, 1.15)
## 同屏最多几发在响：0.34 秒一发 x 1.6 秒的尾巴 ≈ 5 发，留点余量
const POLYPHONY := 8

## 要不要下纸屑。**在 add_child 之前设**（`_ready` 里才会去铺那 240 片）。
var confetti := false
## 要不要响。**在 add_child 之前设**。想要一屏安静的烟花就关掉它
var sound := true

var _t := 0.0
var _burst_t := 0.0
var _vp := Vector2(2560, 1600)
var _bursts: Array = []
var _sfx: AudioStreamPlayer
var _voices: AudioStreamPlaybackPolyphonic
var _conf: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# **不能用 get_viewport_rect()**：headless 下它永远返回 64x64
	# （见 memory/godot-verify-loop），烟花会全挤在左上角一小块。
	_vp = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	_rng.randomize()
	if sound:
		_build_audio()
	if confetti:
		_seed_confetti()
	# 开场先放三发，别让人进来先看半秒空屏
	for i in 3:
		_add_burst(_rng.randf_range(0.0, 0.30))


## 一个复音播放器管全部发数（同 boss 战那块）：一发一条，叠着响也不互相掐
func _build_audio() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "burst_sfx"
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = POLYPHONY
	_sfx.stream = poly
	add_child(_sfx)
	_sfx.play()
	_voices = _sfx.get_stream_playback() as AudioStreamPlaybackPolyphonic


## 炸开那一下的声音。**跟画面同一刻**：`_add_burst` 记的 t0 是升空那一刻，
## 炸开是 t0 + RISE_SECS，所以这儿按同一个数判，声画不会各走各的
func _boom() -> void:
	if _voices == null:
		return
	var st: AudioStream = BURST_SFX[_rng.randi() % BURST_SFX.size()]
	_voices.play_stream(st, 0.0,
			FIRE_DB + _rng.randf_range(-FIRE_DB_JITTER, FIRE_DB_JITTER),
			_rng.randf_range(FIRE_PITCH.x, FIRE_PITCH.y))


func _process(dt: float) -> void:
	_t += dt
	_burst_t += dt
	while _burst_t >= BURST_EVERY:
		_burst_t -= BURST_EVERY
		_add_burst(0.0)
	# 炸开的那一发：响一声（一发只响一次，靠 `snd` 记）
	for b in _bursts:
		var d: Dictionary = b
		if not bool(d["snd"]) and _t - float(d["t0"]) >= RISE_SECS:
			d["snd"] = true
			_boom()
	# 烧完的整发丢掉。**倒着删**，正着删会把后面的下标全挪一格。
	for i in range(_bursts.size() - 1, -1, -1):
		var d: Dictionary = _bursts[i]
		if _t - float(d["t0"]) > RISE_SECS + SPARK_LIFE:
			_bursts.remove_at(i)
	if confetti:
		_step_confetti(dt)
	queue_redraw()


func _draw() -> void:
	if confetti:
		_draw_confetti()
	_draw_bursts()


# ============================================================ 烟花
func _add_burst(delay: float) -> void:
	var target := Vector2(_rng.randf_range(_vp.x * 0.14, _vp.x * 0.86),
			_rng.randf_range(_vp.y * 0.10, _vp.y * 0.46))
	var dirs := PackedVector2Array()
	for i in SPARKS:
		# 角度均分再抖一下：纯随机会结块，均分又太像车轮
		var a := TAU * float(i) / float(SPARKS) + _rng.randf_range(-0.06, 0.06)
		# 速度开方分布 —— 让火星铺满整个球面而不是挤在最外圈
		var v := SPARK_V * sqrt(_rng.randf_range(0.12, 1.0))
		dirs.append(Vector2(cos(a), sin(a) * 0.88) * v)
	_bursts.append({
		"from": Vector2(target.x + _rng.randf_range(-90.0, 90.0), _vp.y + 40.0),
		"to": target,
		"t0": _t + delay,
		"col": PALETTE[_rng.randi() % PALETTE.size()],
		"dirs": dirs,
		"snd": false,
	})


func _draw_bursts() -> void:
	for b in _bursts:
		var d: Dictionary = b
		var age: float = _t - float(d["t0"])
		if age < 0.0:
			continue
		var col: Color = d["col"]
		if age < RISE_SECS:
			_draw_rise(d, age, col)
		else:
			_draw_sparks(d, age - RISE_SECS, col)


## 升空：一颗带拖尾的亮点，越往上越慢（减速上升，到顶正好停住再炸）。
func _draw_rise(d: Dictionary, age: float, col: Color) -> void:
	var k := age / RISE_SECS
	var e := 1.0 - (1.0 - k) * (1.0 - k)          # ease-out：到顶前明显变慢
	var from: Vector2 = d["from"]
	var to: Vector2 = d["to"]
	var p := from.lerp(to, e)
	var k0 := maxf(0.0, k - 0.10)
	var p0 := from.lerp(to, 1.0 - (1.0 - k0) * (1.0 - k0))
	draw_line(p0, p, Color(col.r, col.g, col.b, 0.55), 5.0, true)
	draw_circle(p, 7.0, col)


## 炸开：每颗火星走"初速 + 阻尼 + 重力"，画一小段拖尾。
func _draw_sparks(d: Dictionary, age: float, col: Color) -> void:
	var to: Vector2 = d["to"]
	var dirs: PackedVector2Array = d["dirs"]
	var fade := clampf(1.0 - age / SPARK_LIFE, 0.0, 1.0)
	# 炸开那一瞬间的白光
	if age < FLASH_SECS:
		var f := 1.0 - age / FLASH_SECS
		draw_circle(to, 26.0 + 150.0 * (1.0 - f), Color(1, 1, 1, 0.55 * f))
	var w := 1.0 + 4.0 * fade
	for v in dirs:
		var p := to + _spark_at(v, age)
		var p0 := to + _spark_at(v, maxf(0.0, age - 0.055))
		# 尾巴比头暗一截，看着才有速度感
		draw_line(p0, p, Color(col.r, col.g, col.b, fade * 0.45), w, true)
		draw_circle(p, w * 0.9, Color(col.r, col.g, col.b, fade))


## 火星在炸开后 t 秒的位移。速度按 e^(-kt) 衰减，重力单独叠。
## 闭式解，不做逐帧积分 —— 这样任何一帧都能独立算出位置，掉帧不会让烟花变形。
func _spark_at(v0: Vector2, t: float) -> Vector2:
	var s := (1.0 - exp(-SPARK_DRAG * t)) / SPARK_DRAG
	return v0 * s + Vector2(0.0, 0.5 * GRAV * t * t)


# ============================================================ 碎屑
func _seed_confetti() -> void:
	_conf.clear()
	for i in CONF_N:
		var c: Color = PALETTE[_rng.randi() % PALETTE.size()]
		_conf.append({
			# 一开始就铺满整屏（含屏幕上方一段），不然进来前两秒是空的
			"p": Vector2(_rng.randf_range(0.0, _vp.x),
					_rng.randf_range(-_vp.y, _vp.y)),
			"fall": _rng.randf_range(CONF_FALL[0], CONF_FALL[1]),
			"dph": _rng.randf_range(0.0, TAU),      ## 左右飘的相位
			"dsp": _rng.randf_range(0.6, 1.6),      ## 飘的快慢
			"spin": _rng.randf_range(0.0, TAU),
			"sspd": _rng.randf_range(CONF_SPIN[0], CONF_SPIN[1]),
			"tilt": _rng.randf_range(0.0, TAU),
			"tspd": _rng.randf_range(CONF_TILT[0], CONF_TILT[1]),
			"sz": _rng.randf_range(0.7, 1.35),
			"front": c,
			# 背面：同色压暗 —— 翻过去那一下能看出是同一片纸，不是换了一片
			"back": Color(c.r * 0.42, c.g * 0.42, c.b * 0.42, 1.0),
		})


func _step_confetti(dt: float) -> void:
	for c in _conf:
		var d: Dictionary = c
		var p: Vector2 = d["p"]
		d["dph"] = float(d["dph"]) + dt * float(d["dsp"])
		p.y += float(d["fall"]) * dt
		p.x += sin(float(d["dph"])) * CONF_DRIFT * dt
		d["spin"] = float(d["spin"]) + dt * float(d["sspd"])
		d["tilt"] = float(d["tilt"]) + dt * float(d["tspd"])
		# 落到底下就从头顶回收。x 重新随机，不然会看出是同一片在循环。
		if p.y > _vp.y + CONF_H * 2.0:
			p.y = -CONF_H * 2.0 - _rng.randf_range(0.0, _vp.y * 0.5)
			p.x = _rng.randf_range(0.0, _vp.x)
		d["p"] = p


func _draw_confetti() -> void:
	for c in _conf:
		var d: Dictionary = c
		var p: Vector2 = d["p"]
		var sz: float = d["sz"]
		var cs := cos(float(d["spin"]))
		# **宽度乘 |cos|**：正对最宽，侧过去收成一条线 —— 绕竖轴翻转的投影
		var hw := CONF_W * 0.5 * sz * maxf(0.06, absf(cs))
		var hh := CONF_H * 0.5 * sz
		var tl: float = d["tilt"]
		var ax := Vector2(cos(tl), sin(tl)) * hw
		var ay := Vector2(-sin(tl), cos(tl)) * hh
		var col: Color = d["front"] if cs >= 0.0 else d["back"]
		# 越侧过去越暗，像在接光
		col = col.darkened(0.45 * (1.0 - absf(cs)))
		draw_colored_polygon(PackedVector2Array([
				p - ax - ay, p + ax - ay, p + ax + ay, p - ax + ay]), col)
