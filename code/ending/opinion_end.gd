extends Node2D

## 舆论结局 —— `ending/opinion.tscn` 的根（2026-09-11 深夜）
##
## 用户令（原话，一句一条）：
##
##     「打过boss后 解锁舆论结局 搞一个报纸上面写 牛来首席ai训练师被指控人工智能伦理罪
##       牛来有限公司陷入大范围与永久的舆论 然后播放滚动列表+感谢游玩」
##     「这个是新场景」
##     「播放完后直接退出到主页面(不是start是start之前)」          -> 演完进 gate.tscn（主菜单），不是 start
##     「打过boss后在新场景播放一段数码世界爆炸+崩塌画面然后在淡入淡出转舆论结局」
##
## 时间线（秒，**全程不用点** [假设]，同失败屏「直接回到游戏」那条的意思）：
##
##     0.0   过载：值班室那张 Blender 底图 + 字流越来越扭、乱码牛来一闪一闪、画面越抖越狠、横着撕
##     2.0   炸：白闪 + 一声爆炸；整张图切成 COLS x ROWS 块，冲击波从走廊口往外推，
##           块飞出去、翻着、往下掉（崩塌），碎成一片往下淌的字流
##     4.8   报纸转着飞进来，跟塌的尾巴**交叉淡化**（用户令「淡入淡出」）
##     6.1   报纸落定（咚一声、震一下），读 T_READ 秒
##     14.1  报纸淡掉，名单从底下滚上来；最后一行「感谢游玩」滚到正中停住，
##           停 THANKS_HOLD 秒 -> 淡黑 -> 主菜单
##
## 进来那一刻记结局（`Endings.OPINION`，账号页上那一行）。
##
## ## 报纸上的字
##
## 报纸是 Blender 渲的（`art/script/build_newspaper.py`），版面上**一个真字都没有**：报头 / 大标题 / 副标题
## 三块留白，这儿用 Label + tr() 盖上去，位置读 `2d/ending/opinion/layout.json`（post_opinion.py 写的）。
## 报纸最后**摆正**（转角归零）：点阵字转个 2° 就糊了。
##
## ## 名单
##
## **跟牛来 OS 浏览器里那份是同一份数据**：`code/credits_data.gd`（用户令 2026-09-12「os里面的制作名单
## 和结局那份名单使用同一份数据」）。职位、署名、收尾那两句全在那儿，这个脚本只管摆 ——
## 这儿滚一遍、「感谢游玩」停在正中；OS 那份循环滚。
##
## 合并之前两份分头长歪过：美术 / 建模 / 动画 / 灯光多署的 claude opus 5（用户令 2026-09-11）
## 只在这份上，收尾一份「感谢游玩」一份「感谢观看」。现在两边都按这份来。
##
## 最后一句是致敬（用户令 2026-09-12「鸣谢字幕最后加一句 向全部给我们带来快乐的游戏作者 致敬」），
## 摆在「感谢游玩」**正下方**。「感谢游玩」照旧停在正中 —— 大字居中、底下一行小字，片尾落版的老样子。

const END := preload("res://code/endings.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")
## 名单数据（跟 OS 浏览器那份共用，见文件头「名单」）
const DATA := preload("res://code/credits_data.gd")
const T_OFFICE := preload("res://2d/boss/office.png")
const T_CORE := preload("res://2d/boss/niulai_core.png")
const T_PAPER := preload("res://2d/ending/opinion/newspaper.png")
const SH_CODE := preload("res://2d/boss/codespace.gdshader")
const SH_GLITCH := preload("res://2d/boss/glitch_niulai.gdshader")
const S_BOOM := preload("res://audio/ending/explosion.wav")
const S_BREAK := preload("res://audio/ending/agent_break.mp3")
const S_THUD := preload("res://audio/ending/thud.wav")
const LAYOUT := "res://2d/ending/opinion/layout.json"


## 16:9（2026-09-14 用户令「将游戏分辨率写死为 1920x1080」「全部元素也按照 1920x1080 重置」）
const VP := Vector2(2560.0, 1440.0)
## 值班室那张底图还是 2560x1600：**不压扁，上下各裁 80**（整张往上挪 IMG_Y）
const IMG := Vector2(2560.0, 1600.0)
const IMG_Y := (VP.y - IMG.y) * 0.5
## ---- 时间线（秒）
const T_BOOM := 2.0
const T_NEWS := 4.8
const T_CROSS := 1.4                    ## 塌 -> 报纸交叉淡化多久
const T_SPIN := 1.3
const T_READ := 8.0
const T_NEWS_OUT := 1.2
const ROLL_SPEED := 110.0
const THANKS_HOLD := 3.5
## 致敬那句跟「感谢游玩」之间空多少、多大、最宽多宽（超了自动缩字号）
const TRIBUTE_GAP := 40
const TRIBUTE_SIZE := 32
const TRIBUTE_MAX_W := 2200.0
const FADE_IN := 0.6
const FADE_OUT := 1.5
## ---- 碎块
const COLS := 40
const ROWS := 25
## 冲击波从哪儿起：值班室底图正中那条走廊口
const BLAST_AT := Vector2(1280.0, 780.0 + IMG_Y)
const SHOCK := 2600.0                   ## 冲击波每秒往外推多远
const GRAV := 2300.0
## ---- 报纸：页面（不含阴影）在屏幕上多高
const PAGE_H := 1480.0
const C_NEWS_INK := Color(0.09, 0.08, 0.07)
const C_INK := Color(0.502, 0.941, 0.847)
const C_KEY := Color(0.910, 0.659, 0.361)
const C_DIM := Color(0.62, 0.66, 0.68)
const C_RED := Color(0.95, 0.32, 0.28)

## 探针用：true 时演完不换场景，只把 `left` 置真
var test_mode := false
## 探针用：时间倍速
var speed := 1.0
var left := false
var phase := ""
var phases: PackedStringArray = []

var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _sfx: AudioStreamPlayer
var _voices: AudioStreamPlaybackPolyphonic
# ---- 塌
var _world: Control
var _stage: Control
var _rain: ColorRect
var _rain_mat: ShaderMaterial
var _shards: Control
var _code: ColorRect
var _code_mat: ShaderMaterial
var _core: TextureRect
var _core_mat: ShaderMaterial
var _sparks: CPUParticles2D
var _flash: ColorRect
var _src: Array[Rect2] = []
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _rot := PackedFloat32Array()
var _av := PackedFloat32Array()
var _sc := PackedFloat32Array()
var _vs := PackedFloat32Array()
var _delay := PackedFloat32Array()
var _alpha := PackedFloat32Array()
var _hot := PackedFloat32Array()
var _tears: Array = []                  ## 过载时的横撕：[y, 高, 错开多少, 颜色]
var _tear_t := 0.0
var _shake := 0.0
var _boomed := false
# ---- 报纸
var _news: Control
var _paper: Control
var _lbl := {}                          ## "mast" / "head" / "sub" -> Label
var _rect := {}                         ## 同上 -> Rect2（报纸局部，已按显示倍数缩好）
var _landed := false
var _news_shake := 0.0
# ---- 名单
var _roll_bg: ColorRect
var _roll: VBoxContainer
var _roll_rows: Array = []              ## [Label, key, 字号档]
var _thanks: Label
## 最后那句致敬（「感谢游玩」正下方）
var _tribute: Label
var _roll_started := false
var _thanks_t := -1.0
var _finishing := false


func _ready() -> void:
	_rng.seed = 20260911
	_build_audio()
	_build_world()
	_build_news()
	_build_roll()
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")
	# 解锁舆论结局（用户令「打过boss后 解锁舆论结局」）：进来就记，中途退出也算打出来过
	PlayersData.add_ending(END.OPINION)
	_enter("overload")
	if not test_mode:
		SCENE_FADE.play(self, FADE_IN)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _enter(p: String) -> void:
	phase = p
	phases.append(p)


func _build_audio() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 6
	_sfx.stream = poly
	add_child(_sfx)
	_sfx.play()
	_voices = _sfx.get_stream_playback() as AudioStreamPlaybackPolyphonic


func _play(st: AudioStream, db := 0.0) -> void:
	if _voices != null:
		_voices.play_stream(st, 0.0, db)


func _layer(nm: String, idx: int) -> CanvasLayer:
	var l := CanvasLayer.new()
	l.name = nm
	l.layer = idx
	add_child(l)
	return l


func _full(nm: String, parent: Node) -> Control:
	var c := Control.new()
	c.name = nm
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = Vector2.ZERO
	c.size = VP
	parent.add_child(c)
	return c


# ============================================================================
#  塌：过载 -> 炸 -> 碎块飞出去往下掉
# ============================================================================
func _build_world() -> void:
	_world = _full("world", _layer("world_layer", 1))
	var void_ := ColorRect.new()
	void_.name = "void"
	void_.color = Color(0, 0, 0, 1)
	void_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	void_.size = VP
	_world.add_child(void_)
	_stage = _full("stage", _world)
	# 塌完之后底下那片往下淌的字流（碎成数据）
	_rain = ColorRect.new()
	_rain.name = "rain"
	_rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rain.size = VP
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = SH_CODE
	_rain_mat.set_shader_parameter("seed", 17.0)
	_rain_mat.set_shader_parameter("density", 70.0)
	_rain_mat.set_shader_parameter("aspect", VP.x / VP.y)
	_rain_mat.set_shader_parameter("speed", 2.6)
	_rain_mat.set_shader_parameter("warp", 1.2)
	_rain_mat.set_shader_parameter("gain", 0.9)
	_rain_mat.set_shader_parameter("accent", C_RED)
	_rain_mat.set_shader_parameter("overlay", 0.0)
	_rain.material = _rain_mat
	_rain.modulate.a = 0.0
	_stage.add_child(_rain)
	_shards = _full("shards", _stage)
	_shards.draw.connect(_draw_shards)
	# 过载时盖在值班室上的字流：越来越扭、越来越亮
	_code = ColorRect.new()
	_code.name = "code"
	_code.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_code.size = VP
	_code_mat = ShaderMaterial.new()
	_code_mat.shader = SH_CODE
	_code_mat.set_shader_parameter("density", 44.0)
	_code_mat.set_shader_parameter("aspect", VP.x / VP.y)
	_code_mat.set_shader_parameter("overlay", 1.0)
	_code_mat.set_shader_parameter("accent", C_RED)
	_code.material = _code_mat
	_stage.add_child(_code)
	# 乱码牛来：过载时在走廊口一闪一闪（agent 最后那几下）
	_core = TextureRect.new()
	_core.name = "core"
	_core.texture = T_CORE
	_core.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ck := 620.0 / float(T_CORE.get_height())
	_core.scale = Vector2(ck, ck)
	_core.position = BLAST_AT - T_CORE.get_size() * ck * 0.5 - Vector2(0.0, 80.0)
	_core_mat = ShaderMaterial.new()
	_core_mat.shader = SH_GLITCH
	_core_mat.set_shader_parameter("hot_mix", 0.9)
	_core_mat.set_shader_parameter("tear", 2.0)
	_core_mat.set_shader_parameter("rate", 16.0)
	_core.material = _core_mat
	_core.visible = false
	_stage.add_child(_core)
	# 炸那一下迸出来的"像素"
	_sparks = CPUParticles2D.new()
	_sparks.name = "sparks"
	_sparks.position = BLAST_AT
	_sparks.one_shot = true
	_sparks.emitting = false
	_sparks.amount = 460
	_sparks.lifetime = 2.4
	_sparks.explosiveness = 0.92
	_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 70.0
	_sparks.direction = Vector2(0.0, -1.0)
	_sparks.spread = 180.0
	_sparks.initial_velocity_min = 380.0
	_sparks.initial_velocity_max = 1800.0
	_sparks.gravity = Vector2(0.0, 1500.0)
	_sparks.scale_amount_min = 4.0
	_sparks.scale_amount_max = 13.0
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 1.0, 1.0, 1.0))
	g.set_color(1, Color(C_RED.r, C_RED.g, C_RED.b, 0.0))
	g.add_point(0.35, Color(C_INK.r, C_INK.g, C_INK.b, 1.0))
	g.add_point(0.7, Color(C_KEY.r, C_KEY.g, C_KEY.b, 0.8))
	_sparks.color_ramp = g
	_stage.add_child(_sparks)
	_flash = ColorRect.new()
	_flash.name = "flash"
	_flash.color = Color(0.86, 0.97, 1.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.size = VP
	_world.add_child(_flash)
	_build_shards()


## 把值班室那张图切成 COLS x ROWS 块，每块记好飞法（炸之前都在原位）
func _build_shards() -> void:
	var bw := IMG.x / COLS
	var bh := IMG.y / ROWS
	var tw := float(T_OFFICE.get_width()) / COLS
	var th := float(T_OFFICE.get_height()) / ROWS
	var maxd := IMG.length() * 0.5
	for j in ROWS:
		for i in COLS:
			var home := Vector2((i + 0.5) * bw, (j + 0.5) * bh + IMG_Y)
			var d := home.distance_to(BLAST_AT)
			var dir := (home - BLAST_AT).normalized() if d > 1.0 else Vector2.UP
			var spd := _rng.randf_range(500.0, 1500.0) * (1.25 - d / maxd * 0.6)
			_src.append(Rect2(i * tw, j * th, tw, th))
			_pos.append(home)
			_vel.append(dir * spd + Vector2(0.0, -_rng.randf_range(0.0, 380.0)))
			_rot.append(0.0)
			_av.append(_rng.randf_range(-6.0, 6.0))
			_sc.append(1.0)
			_vs.append(_rng.randf_range(-0.25, 1.4))       # 大多数往镜头这边飞（越来越大）
			_delay.append(d / SHOCK + _rng.randf_range(0.0, 0.06))
			_alpha.append(1.0)
			_hot.append(0.0)


func _world_tick(dt: float) -> void:
	if _t < T_BOOM:
		# ---- 过载：k 从 0 爬到 1
		var k := _t / T_BOOM
		_code_mat.set_shader_parameter("warp", lerpf(0.4, 1.7, k))
		_code_mat.set_shader_parameter("alpha_mul", lerpf(0.30, 0.85, k))
		_code_mat.set_shader_parameter("gain", lerpf(1.0, 1.8, k))
		_code_mat.set_shader_parameter("flash", 0.5 if _rng.randf() < 0.04 + 0.2 * k * k else 0.0)
		_core.visible = _rng.randf() < 0.08 + 0.45 * k * k
		_core.position.x = BLAST_AT.x - T_CORE.get_width() * _core.scale.x * 0.5 + _rng.randf_range(-20.0, 20.0) * k
		_shake = 18.0 * k * k
		_tear_t -= dt
		if _tear_t <= 0.0:
			_tear_t = 0.07
			_tears.clear()
			for n in int(1 + 7 * k):
				var col := C_RED if _rng.randf() < 0.5 else Color(0.6, 1.0, 1.0)
				_tears.append([_rng.randf_range(0.0, VP.y), _rng.randf_range(8.0, 70.0),
						_rng.randf_range(-120.0, 120.0) * (0.3 + k), col])
	elif not _boomed:
		_boom()
	if _boomed:
		var tb := _t - T_BOOM
		_flash.color.a = maxf(0.0, 0.95 - tb / 0.5)
		_shake = 42.0 * exp(-tb * 2.2)
		_rain.modulate.a = clampf(tb / 0.6, 0.0, 0.55)
		for k in _pos.size():
			if tb < _delay[k] or _alpha[k] <= 0.0:
				continue
			var age := tb - _delay[k]
			var v := _vel[k]
			v.y += GRAV * dt * clampf(age / 0.25, 0.0, 1.0)
			_vel[k] = v
			_pos[k] += v * dt
			_rot[k] += _av[k] * dt
			_sc[k] = maxf(0.05, _sc[k] + _vs[k] * dt)
			_hot[k] = maxf(0.0, 1.0 - age * 2.5)
			var p := _pos[k]
			var off := p.x < -200.0 or p.x > VP.x + 200.0 or p.y > VP.y + 200.0 or _sc[k] > 3.4
			_alpha[k] = maxf(0.0, _alpha[k] - dt * (2.2 if off else 0.22))
	_stage.position = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake
	_shards.queue_redraw()


func _boom() -> void:
	_boomed = true
	_enter("blast")
	_code.visible = false
	_core.visible = false
	_tears.clear()
	_flash.color.a = 0.95
	_sparks.restart()
	_sparks.emitting = true
	_play(S_BOOM, 0.0)
	_play(S_BREAK, -2.0)


func _draw_shards() -> void:
	var on := _shards
	if not _boomed:
		# 还没炸：整张图 + 几条横撕
		on.draw_texture_rect(T_OFFICE, Rect2(Vector2(0.0, IMG_Y), IMG), false)
		var sy := float(T_OFFICE.get_height()) / IMG.y
		for tr_ in _tears:
			var y: float = tr_[0]
			var h: float = tr_[1]
			var dx: float = tr_[2]
			var col: Color = tr_[3]
			on.draw_texture_rect_region(T_OFFICE, Rect2(dx, y, VP.x, h),
					Rect2(0.0, (y - IMG_Y) * sy, T_OFFICE.get_width(), h * sy), Color(col.r * 1.4, col.g * 1.2, col.b * 1.2, 1.0))
		return
	var sz := Vector2(IMG.x / COLS, IMG.y / ROWS)
	for k in _pos.size():
		var a := _alpha[k]
		if a <= 0.01:
			continue
		var h := _hot[k]
		on.draw_set_transform(_pos[k], _rot[k], Vector2(_sc[k], _sc[k]))
		on.draw_texture_rect_region(T_OFFICE, Rect2(-sz * 0.5, sz), _src[k],
				Color(1.0 + h * 1.2, 1.0 + h * 1.4, 1.0 + h * 1.6, a))
		if h > 0.05:
			on.draw_rect(Rect2(-sz * 0.5, sz), Color(0.55, 0.97, 1.0, h * a), false, 3.0)
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ============================================================================
#  报纸
# ============================================================================
func _build_news() -> void:
	_news = _full("news", _layer("news_layer", 2))
	_news.modulate.a = 0.0
	var desk := ColorRect.new()
	desk.name = "desk"
	desk.color = Color(0.045, 0.042, 0.04, 1.0)
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk.size = VP
	_news.add_child(desk)
	# 报纸背后一团暖光（桌上那盏灯）
	var glow := TextureRect.new()
	glow.name = "glow"
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gg := Gradient.new()
	gg.set_color(0, Color(0.55, 0.47, 0.36, 0.55))
	gg.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	gt.gradient = gg
	gt.width = 256
	gt.height = 256
	glow.texture = gt
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.size = Vector2(2200.0, 2200.0)
	glow.position = VP * 0.5 - glow.size * 0.5
	_news.add_child(glow)

	var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var page: Array = lay["page"]
	var k := PAGE_H / (float(page[3]) - float(page[1]))
	var img := T_PAPER.get_size() * k
	_paper = Control.new()
	_paper.name = "paper"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.size = img
	_paper.position = ((VP - img) * 0.5).round()
	_paper.pivot_offset = img * 0.5
	_news.add_child(_paper)
	var tex := TextureRect.new()
	tex.name = "sheet"
	tex.texture = T_PAPER
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_SCALE
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.size = img
	_paper.add_child(tex)
	for key in ["mast", "head", "sub"]:
		var r: Array = lay[key]
		_rect[key] = Rect2(float(r[0]) * k, float(r[1]) * k, (float(r[2]) - float(r[0])) * k, (float(r[3]) - float(r[1])) * k)
		var l := Label.new()
		l.name = key
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", C_NEWS_INK)
		_paper.add_child(l)
		_lbl[key] = l
	_paper.scale = Vector2(0.05, 0.05)


## 一块字塞进一块矩形：从大字号往小试，换行之后装得下为止（大标题中文两行、英文三行）
##
## **先定宽、字号定了再定高**：自动换行的 Label 最小高度是按"当时的宽"算的，一上来就给整块尺寸的话，
## 它会先按 0 宽（一个字一行）把高度撑大、之后不会自己缩回来 —— 竖直居中一算，字整体往下掉一大截
## （2026-09-11 第一版截图里副标题整个压到照片上）。
func _fit(l: Label, r: Rect2, bases: Array) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = r.position
	l.size = Vector2(r.size.x, 1.0)
	for b in bases:
		I18n.apply_font(l, int(b))
		var f := l.get_theme_font(&"font")
		var px := l.get_theme_font_size(&"font_size")
		if f == null:
			break
		var ms := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px)
		if ms.y <= r.size.y and ms.x <= r.size.x + 1.0:
			break
	l.size = Vector2(r.size.x, 1.0)
	l.size = r.size
	l.position = r.position


func _news_tick(dt: float) -> void:
	if _t < T_NEWS:
		return
	var tn := _t - T_NEWS
	# 交叉淡化：塌那一层淡出、报纸这一层淡进（用户令「淡入淡出」）
	var x := clampf(tn / T_CROSS, 0.0, 1.0)
	_news.modulate.a = x
	_world.modulate.a = 1.0 - x
	if phase == "blast":
		_enter("news")
	var p := clampf(tn / T_SPIN, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - p, 3.0)
	_paper.rotation = lerpf(-TAU * 2.25, 0.0, e)
	var s := lerpf(0.05, 1.0, e)
	if p >= 1.0:
		if not _landed:
			_landed = true
			_news_shake = 16.0
			_play(S_THUD, -2.0)
			_enter("read")
		var q := clampf((tn - T_SPIN) / 0.22, 0.0, 1.0)
		s = 1.0 + 0.035 * sin(q * PI)
	_paper.scale = Vector2(s, s)
	_news_shake = maxf(0.0, _news_shake - dt * 60.0)
	_news.position = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _news_shake
	# 读完了：报纸淡掉，名单那层的黑底淡进来
	var t_out := T_NEWS + T_SPIN + T_READ
	if _t >= t_out:
		var o := clampf((_t - t_out) / T_NEWS_OUT, 0.0, 1.0)
		_news.modulate.a = 1.0 - o
		_roll_bg.color.a = o
		if o >= 1.0 and not _roll_started:
			_roll_started = true
			_enter("roll")


# ============================================================================
#  名单 + 感谢游玩
# ============================================================================
func _build_roll() -> void:
	var host := _full("roll_host", _layer("roll_layer", 3))
	_roll_bg = ColorRect.new()
	_roll_bg.name = "black"
	_roll_bg.color = Color(0, 0, 0, 0)
	_roll_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll_bg.size = VP
	host.add_child(_roll_bg)
	_roll = VBoxContainer.new()
	_roll.name = "roll"
	_roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll.add_theme_constant_override("separation", 18)
	_roll.position = Vector2(0.0, VP.y)
	_roll.size = Vector2(VP.x, 0.0)
	host.add_child(_roll)
	_row_title("title", 56, C_KEY)
	_row_title("version", 21, C_DIM)
	_gap(90)
	for key: String in DATA.CREW:
		_row_crew(key)
	_gap(160)
	_thanks = _row_title("thanks", 56, C_INK)
	_gap(TRIBUTE_GAP)
	_tribute = _row_title("tribute", TRIBUTE_SIZE, C_INK)


func _row_title(key: String, base: int, col: Color) -> Label:
	var l := Label.new()
	l.name = key
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", col)
	_roll.add_child(l)
	_roll_rows.append([l, key, base])
	return l


## 一行：左边职位右对齐、右边名字左对齐，两栏贴着中线（同 OS 那份的版式）
func _row_crew(key: String) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 40)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll.add_child(h)
	var role := Label.new()
	role.custom_minimum_size = Vector2(DATA.COL_W, 0)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	role.vertical_alignment = VERTICAL_ALIGNMENT_TOP      # 两个名字那几行：职位对齐第一行
	role.mouse_filter = Control.MOUSE_FILTER_IGNORE
	role.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	role.add_theme_color_override("font_color", C_DIM)
	h.add_child(role)
	var who := Label.new()
	who.custom_minimum_size = Vector2(DATA.COL_W, 0)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	who.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# 人名不翻译；美术 / 建模 / 动画 / 灯光四行多署一个 —— 署谁由 credits_data 说了算
	who.text = DATA.names_of(key)
	who.add_theme_color_override("font_color", C_KEY)
	h.add_child(who)
	_roll_rows.append([role, key, 28])
	_roll_rows.append([who, "", 28])


func _gap(px: int) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll.add_child(c)


func _roll_tick(dt: float) -> void:
	if not _roll_started:
		return
	_roll.size.x = VP.x
	# 「感谢游玩」滚到正中就停
	var stop_y := VP.y * 0.5 - (_thanks.position.y + _thanks.size.y * 0.5)
	_roll.position.y = maxf(stop_y, _roll.position.y - ROLL_SPEED * dt)
	if _roll.position.y <= stop_y + 0.01 and _thanks_t < 0.0 and _thanks.size.y > 1.0:
		_thanks_t = 0.0
		_enter("thanks")
	if _thanks_t >= 0.0:
		_thanks_t += dt
		if _thanks_t >= THANKS_HOLD and not _finishing:
			_finish()


## 演完：淡黑 -> 主菜单（用户令「播放完后直接退出到主页面(不是start是start之前)」= gate.tscn）
func _finish() -> void:
	_finishing = true
	_enter("out")
	if test_mode:
		left = true
		return
	await SCENE_FADE.play_out(self, FADE_OUT)
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(END.MENU_SCENE)


# ============================================================================
#  每帧 / 语言
# ============================================================================
func _process(delta: float) -> void:
	var dt := delta * speed
	_t += dt
	_world_tick(dt)
	_news_tick(dt)
	_roll_tick(dt)


func _on_locale(_c: String) -> void:
	(_lbl["mast"] as Label).text = tr("END_OP_MAST")
	(_lbl["head"] as Label).text = tr("END_OP_HEAD")
	(_lbl["sub"] as Label).text = tr("END_OP_SUB")
	var m: Label = _lbl["mast"]
	m.position = (_rect["mast"] as Rect2).position
	m.size = (_rect["mast"] as Rect2).size
	I18n.apply_font(m, 56, (_rect["mast"] as Rect2).size.x)
	_fit(_lbl["head"], _rect["head"], [56, 49, 42, 35])
	_fit(_lbl["sub"], _rect["sub"], [35, 28, 21])
	var ver := String(ProjectSettings.get_setting("application/config/version", ""))
	for row: Array in _roll_rows:
		var l: Label = row[0]
		var key: String = row[1]
		match key:
			"title": l.text = tr("GATE_TITLE")
			"version": l.text = ver
			"thanks": l.text = tr(DATA.THANKS)
			"tribute": l.text = tr(DATA.TRIBUTE)
			"": pass
			_: l.text = tr(key)
		if key == "tribute":
			# 英文那句 52 个字符，限宽自动缩（全项目「字号跟着框走」那条规矩）
			I18n.apply_font(l, int(row[2]), TRIBUTE_MAX_W)
		else:
			I18n.apply_font(l, int(row[2]))


## 探针用
func state() -> Dictionary:
	var moving := 0
	for k in _pos.size():
		if _boomed and _t - T_BOOM >= _delay[k] and _alpha[k] > 0.0:
			moving += 1
	return {"t": _t, "phase": phase, "phases": phases, "left": left, "moving": moving,
			"mast": (_lbl["mast"] as Label).text, "head": (_lbl["head"] as Label).text,
			"sub": (_lbl["sub"] as Label).text, "thanks": _thanks.text, "tribute": _tribute.text,
			"rot": _paper.rotation, "scale": _paper.scale.x}
