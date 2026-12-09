extends Node2D

## B2 · agent 牛来开口的那一段 —— `floor_scene/b2_void.tscn` 的根
##
## 用户令 2026-09-10：
##
##     「现在玩家如果买了牛来 agent 升级系统 并且点击 b2 楼中间的牛来 会跳转到一个完全黑的空间
##       然后播放音频 音频内容是 human cannot replace ai, ai can replace human
##       根据音频一点一点的打出来 然后 2 秒后根据后面 mp3 音频闪烁 然后黑屏」
##     随后更正：「ai can replace human,human cannot replace ai 是对的」
##     2026-09-11：「b2_void 播放完后 2 秒后跳到 agent_boss」（原来是黑 2.4 秒回 B2）
##
## 入口在 `code/floor_b2/b2_floor.gd`（中间那只牛来，要买过 agent 才点得到）；
## 出口是 agent 牛来 boss 战 `floor_scene/boss/agent_boss.tscn`（那边开场一下白 + 雷）。
##
## ## 时间线
##
##     黑        LEAD 秒什么都没有（刚从 B2 淡黑进来，先让眼睛适应"这里什么都没有"）
##     说话      人声一出，字**跟着声音**一个一个冒出来，句尾一个方块光标
##     等        字打完那一刻起 WAIT（2）秒，光标在那儿闪
##     碎        碎裂声：每一下爆点整屏闪一下、字跟着抖、一点点碎没
##     黑        碎裂声放完起 HOLD（2）秒纯黑
##     进 boss 战
##
## ## 字怎么跟着声音走
##
## 不按秒数排，**按人声的播放位置**（`agent_void_data.gd`，由 `art/script/bake_agent_void.py`
## 从音频里切出来的 8 段 —— 正好 8 个词）。卡一帧、声音晚起几十毫秒，字都跟着声音走。
## 两种走法（`_chars_at`）：
##
##   英文  按空格正好 8 个词 -> **一个词对一段**：说 "ai" 那 0.4 秒里只冒 "ai" 两个字母
##   中文  没有空格 -> **按半句**：逗号那段停顿把人声劈成前后两半（`CLAUSE_SPLIT`），
##         第一行跟前半句说到几成、第二行跟后半句 —— 译文不用跟英文一个词一个词对
##
## 两种走法停顿的时候字都停，逗号那段停顿里正好停在逗号上。
##
## ## 闪
##
## 碎裂声二十来下爆点，只闪其中 7 下（两下之间至少 0.34 秒，一秒不超过三次 ——
## 光敏那条线，见 bake 脚本）。闪的时候字反成黑的（白底黑字），读作"屏幕碎了一下"；
## 其余的小爆点只让字抖。
##
## ## 不写盘
##
## 这一屏什么存档都不碰，能反复进。

const DATA := preload("res://code/floor_b2/agent_void_data.gd")
const S_VOICE := preload("res://audio/ending/agent_voice.wav")
const S_BREAK := preload("res://audio/ending/agent_break.mp3")
const NEXT_SCENE := "res://floor_scene/boss/agent_boss.tscn"

## 这句话是 agent 的**介绍**（用户令 2026-09-12「牛来agent的介绍是 ai 可以替代人类
## 人类无法替代 ai」），不只是这一幕的台词 —— 角色页和商店那条简介读的是同一条，
## 所以 key 叫 AGENT_INTRO 不叫 AGENT_VOID_LINE。改文案改一处，三处一起变。
const KEY := "AGENT_INTRO"
## 进来之后黑多久才开口
const LEAD := 1.0
## 字打完到碎裂声（用户令「2 秒后」）
const WAIT := 2.0
## 碎裂声放完之后黑多久再进 boss 战（用户令「播放完后 2 秒后跳到 agent_boss」）。
## **不另做淡出**：这 2 秒本来就是纯黑，boss 战那边第一帧直接白 —— 黑切白才是那一下「劈」
const HOLD := 2.0
## 两段声音都已经在 -3 / -2 dBFS 左右，原样放
const VOICE_DB := 0.0
const BREAK_DB := -1.0
## 字号（英文档，7 的倍数；中文自动换成 96）
const SZ := 56
const C_TEXT := Color(0.92, 0.95, 0.98)
## 两行字之间留多少（行高的几倍）
const LINE_GAP := 0.55
## 光标：宽（字号的几成）/ 高（行高的几成）/ 空闲时每秒闪几次
const CUR_W := 0.55
const CUR_H := 0.82
const CUR_HZ := 1.8
## 闪：最亮那一下整屏到几成 / 每一下褪多快（秒）/ 颜色
const FLASH_A := 0.62
const FLASH_TAU := 0.09
const C_FLASH := Color(0.86, 0.92, 1.0)
## 字抖：最多横着挪几像素 / 响度过了多少开始抖
const JITTER := 16.0
const JITTER_ON := 0.30

enum St { LEAD, VOICE, WAIT, BREAK, BLACK, OUT }

var _st := St.LEAD
var _t := 0.0                   ## 这一状态里过了多久
var _vt := 0.0                  ## 人声的时钟（按播放位置）
var _bt := 0.0                  ## 碎裂声的时钟
var _lay: CanvasLayer
var _bg: ColorRect
var _flash: ColorRect
var _box: Control
var _lines: Array[Label] = []
var _texts := PackedStringArray()
var _n := 0
## 按词走的时候：第 i 个词在两行拼起来之后占哪一截字 [从, 到)（"从"含它前面那个空格）。
## 空 = 对不上人声那 8 段，按半句走（见 `_chars_at`）
var _words: Array[Vector2i] = []
var _shown := 0
var _cursor: ColorRect
var _voice: AudioStreamPlayer
var _break: AudioStreamPlayer
var _fi := 0
var _flash_a := 0.0
var _typing_until := -1.0       ## 光标"实心"到什么时候（刚冒过字）
var _rng := RandomNumberGenerator.new()
var _mouse_was := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	_rng.seed = 20260910
	# 「完全黑的空间」：连鼠标指针都收起来，走的时候还回去（`_exit_tree`）
	_mouse_was = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

	_lay = CanvasLayer.new()
	_lay.name = "void"
	add_child(_lay)
	_bg = _rect("black", Color(0, 0, 0, 1))
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash = _rect("flash", Color(C_FLASH.r, C_FLASH.g, C_FLASH.b, 0.0))
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box = Control.new()
	_box.name = "text"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lay.add_child(_box)
	for i in 2:
		var l := Label.new()
		l.name = "line%d" % i
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.visible_characters = 0
		_box.add_child(l)
		_lines.append(l)
	_cursor = ColorRect.new()
	_cursor.name = "cursor"
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.color = C_TEXT
	_cursor.visible = false
	_box.add_child(_cursor)

	_voice = AudioStreamPlayer.new()
	_voice.name = "voice"
	_voice.stream = S_VOICE
	_voice.volume_db = VOICE_DB
	add_child(_voice)
	_break = AudioStreamPlayer.new()
	_break.name = "break"
	var bs := S_BREAK.duplicate() as AudioStreamMP3
	bs.loop = false
	_break.stream = bs
	_break.volume_db = BREAK_DB
	add_child(_break)

	_set_text()
	get_viewport().size_changed.connect(_layout)
	_layout()


func _exit_tree() -> void:
	Input.mouse_mode = _mouse_was


func _rect(nm: String, c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.name = nm
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lay.add_child(r)
	return r


## 那句话按**第一个逗号**劈成两行（中英逗号都认），逗号留在上一行。
func _set_text() -> void:
	var s := tr(KEY)
	var k := -1
	for i in s.length():
		if s[i] == "," or s[i] == "，":
			k = i
			break
	if k < 0:
		_texts = PackedStringArray([s, ""])
	else:
		_texts = PackedStringArray([s.substr(0, k + 1), s.substr(k + 1).strip_edges()])
	_n = _texts[0].length() + _texts[1].length()
	# 按空格切词，数得上人声那 8 段才按词走
	var ranges: Array[Vector2i] = []
	var off := 0
	for li in 2:
		var s2: String = _texts[li]
		var i := 0
		while i < s2.length():
			while i < s2.length() and s2[i] == " ":
				i += 1
			if i >= s2.length():
				break
			var j := i
			while j < s2.length() and s2[j] != " ":
				j += 1
			ranges.append(Vector2i(off + i, off + j))
			i = j
		off += s2.length()
	_words.clear()
	if ranges.size() == (DATA.VOICE_SEGS as Array).size():
		var prev := 0
		for r in ranges:
			_words.append(Vector2i(prev, r.y))
			prev = r.y
	var f := I18n.ui_font()
	var sz := I18n.ui_font_size(SZ)
	for i in 2:
		var l := _lines[i]
		l.text = _texts[i]
		if f != null:
			l.add_theme_font_override(&"font", f)
		l.add_theme_font_size_override(&"font_size", sz)
		l.add_theme_color_override(&"font_color", C_TEXT)


func _font() -> Font:
	return _lines[0].get_theme_font(&"font")


func _size() -> int:
	return _lines[0].get_theme_font_size(&"font_size")


## 两行**左对齐**、整块居中 —— 像一行一行往外吐的输出，不是居中的标题。
## 块的宽度按两行**打完之后**的全宽算，打字过程中字头不会左右跳。
func _layout() -> void:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	# 黑底和闪光那两块**自己量尺寸**，不靠锚点：直接挂在 CanvasLayer 底下的 Control
	# 光设 `set_anchors_preset(FULL_RECT)` 在 SubViewport 里量出来是 0x0 ——
	# 第一版探针报"闪了"（alpha 0.41），截图上背景却一个色阶都没亮，就是这个。
	for r: ColorRect in [_bg, _flash]:
		r.position = Vector2.ZERO
		r.size = vp
	var f := _font()
	if f == null or vp.x <= 0.0:
		return
	var sz := _size()
	var lh := f.get_height(sz)
	var w := 0.0
	for s in _texts:
		w = maxf(w, f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
	var gap := lh * LINE_GAP
	var h := lh * 2.0 + gap
	var x0 := (vp.x - w) * 0.5
	var y0 := (vp.y - h) * 0.5
	for i in 2:
		_lines[i].position = Vector2(x0, y0 + i * (lh + gap))
		_lines[i].size = Vector2(w + sz, lh)
	_cursor.size = Vector2(float(sz) * CUR_W, lh * CUR_H)
	_place_cursor()


## 光标跟在最后一个露出来的字后面。
func _place_cursor() -> void:
	var f := _font()
	if f == null:
		return
	var sz := _size()
	var n0 := _texts[0].length()
	var line := 0 if _shown <= n0 or _texts[1].is_empty() else 1
	var k := _shown if line == 0 else _shown - n0
	var l := _lines[line]
	var w := f.get_string_size(_texts[line].substr(0, k), HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var lh := f.get_height(sz)
	_cursor.position = l.position + Vector2(w + float(sz) * 0.12, (lh - _cursor.size.y) * 0.5)


# ============================================================================
#  每帧
# ============================================================================
func _process(delta: float) -> void:
	_t += delta
	match _st:
		St.LEAD:
			if _t >= LEAD:
				_voice.play()
				_go(St.VOICE)
		St.VOICE:
			_vt = _clock(_voice, _vt, delta)
			_type_to(_chars_at(_vt))
			if _vt >= DATA.last_word_end():
				_type_to(_n)
				_go(St.WAIT)
		St.WAIT:
			if _t >= WAIT:
				_break.play()
				_go(St.BREAK)
		St.BREAK:
			_bt = _clock(_break, _bt, delta)
			_step_break(delta)
			if _bt >= DATA.BREAK_DUR:
				_to_black()
		St.BLACK:
			if _t >= HOLD:
				_go(St.OUT)
				get_tree().change_scene_to_file(NEXT_SCENE)
	_step_cursor()


func _go(s: St) -> void:
	_st = s
	_t = 0.0


## 按播放位置走的时钟。**Dummy 音频驱动下播放位置可能不走**（探针就是这么跑的）——
## 那时候退回按帧累加，不然字永远打不出来。
func _clock(p: AudioStreamPlayer, cur: float, delta: float) -> float:
	var own := cur + delta
	if p.playing:
		var pos := p.get_playback_position() + AudioServer.get_time_since_last_mix()
		if pos > 0.02 and absf(pos - own) < 0.5:
			return maxf(cur, pos)
	return own


## 人声第 `t` 秒时该露出几个字。两种走法：
##
##   · **按词**：这句话按空格正好劈成 8 个词、跟人声那 8 段一一对上（英文就是）——
##     第 i 个词（连同它前面那个空格）只在第 i 段里一个字母一个字母地冒。
##     说 "ai" 那 0.4 秒里只出 "ai" 两个字母，不会像按比例那样多带出一个 "c"。
##   · **按半句**：对不上（中文没有空格）就退回按比例 —— 第一行跟前半句、第二行跟后半句，
##     停顿里照样停在逗号上（`DATA.clause_progress`）。
func _chars_at(t: float) -> int:
	var segs: Array = DATA.VOICE_SEGS
	if _words.size() == segs.size():
		var k := 0
		for i in segs.size():
			var s0 := float((segs[i] as Array)[0])
			var s1 := float((segs[i] as Array)[1])
			var w: Vector2i = _words[i]
			if t >= s1:
				k = w.y
			elif t > s0:
				k = w.x + int(floor((t - s0) / maxf(0.01, s1 - s0) * float(w.y - w.x) + 0.0001))
				break
			else:
				break
		return k
	return int(floor(DATA.clause_progress(t, 0) * _texts[0].length() + 0.0001)) \
			+ int(floor(DATA.clause_progress(t, 1) * _texts[1].length() + 0.0001))


func _type_to(k: int) -> void:
	k = clampi(k, 0, _n)
	if k == _shown:
		return
	if k > _shown:
		_typing_until = Time.get_ticks_msec() / 1000.0 + 0.18
	_shown = k
	var n0 := _texts[0].length()
	_lines[0].visible_characters = mini(k, n0)
	_lines[1].visible_characters = maxi(0, k - n0)
	_place_cursor()


func _step_cursor() -> void:
	match _st:
		St.LEAD, St.BLACK, St.OUT:
			_cursor.visible = false
		St.VOICE, St.WAIT:
			var now := Time.get_ticks_msec() / 1000.0
			# 刚冒过字 = 实心；停下来 = 一闪一闪（在"想"）
			_cursor.visible = now < _typing_until or fmod(now * CUR_HZ, 1.0) < 0.55
		St.BREAK:
			pass        # 碎的时候跟字一起抖，`_step_break` 管


## 碎：整屏闪那 7 下 + 字跟着响度抖、一点点碎没。
func _step_break(delta: float) -> void:
	var fl: Array = DATA.FLASHES
	while _fi < fl.size() and _bt >= float((fl[_fi] as Array)[0]):
		_flash_a = maxf(_flash_a, FLASH_A * float((fl[_fi] as Array)[1]))
		_fi += 1
	_flash_a *= exp(-delta / FLASH_TAU)
	_flash.color.a = _flash_a
	var e := DATA.env_at(_bt)
	var u := clampf(_bt / DATA.BREAK_DUR, 0.0, 1.0)
	# 越到后面字越少：整条碎裂声放完时一个都不剩
	var keep := 1.0 - u * u
	var on := e < JITTER_ON or _rng.randf() < 0.55 * keep + 0.25
	var dx := 0.0
	if e >= JITTER_ON:
		dx = _rng.randf_range(-JITTER, JITTER) * e
	# 闪的那一下字反成黑的（白底黑字）
	var ink := C_TEXT.lerp(Color(0, 0, 0), clampf(_flash_a * 1.6, 0.0, 1.0))
	for l in _lines:
		l.visible = on and keep > 0.04
		l.add_theme_color_override(&"font_color", Color(ink.r, ink.g, ink.b, keep))
	_box.position = Vector2(dx, 0.0)
	_cursor.visible = on and keep > 0.04
	_cursor.color = Color(ink.r, ink.g, ink.b, keep)


func _to_black() -> void:
	_flash.color.a = 0.0
	for l in _lines:
		l.visible = false
	_cursor.visible = false
	_box.position = Vector2.ZERO
	_go(St.BLACK)


## 探针用：现在在哪一步、打出几个字了。
func state() -> Dictionary:
	return {"st": _st, "shown": _shown, "n": _n, "vt": _vt, "bt": _bt,
			"flash": _flash_a, "flashes": _fi, "text": _texts}
