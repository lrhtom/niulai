extends Node2D

## 电话字幕 —— 挂在 main.tscn 的 `player/phone_caption`
##
## 便条上点 READ（接听）之后由 note.gd 调 `play_night()`，把 black_in_out.gd 里
## `phone_data["day<夜>"]` 那一串逐句念完：**一句一条进度条**，走满就换下一句，
## 全部念完放一声挂断音、淡出收工。
##
## 淡入淡出有两层：整块（接起来/念完，FADE）和逐句（换行时文字自己淡，LINE_FADE）。
## 两层各改各的 alpha —— 整块改 `phone_caption` 这个 Node2D 的 `modulate`，
## 逐句改 Label 自己的 `modulate`，父子相乘，互不干扰。
##
## ## 一句话多长
##
##     时长 = MIN_SEC + 单位数 x PER_UNIT      （1.0 秒打底，每个单位 +0.05 秒）
##
## 「单位」是中文按**字**、英文按**词**（用户令 2026-08-30）。中英混排的行
## （"07 是西楼梯前厅。"）两种都有，所以 `units()` 是逐字符扫的：
## 碰到汉字/全角标点就 +1，碰到连续的非空白拉丁串就整段算 1。
## 光按 `split(" ")` 数是不行的 —— 中文一行里一个空格都没有，会被算成 1 个词、
## 所有中文台词都变成 1.05 秒。
##
## ## 为什么进度条用 Tween 而不是 _process 里自己累加
##
## Tween 的 `tween_callback` 能直接接到下一句，一句念完自动进下一句，
## 不用在 _process 里维护「当前第几句 + 已经过了多久」两个状态。
## 而且 `create_tween()` 是绑在这个节点上的，节点一 free，整条链自己断，
## 不会出现「场景切走了、回调还在往一个已经释放的 Label 上写字」。
##
## ## 画在最上面，所以必须自己躲开跳杀
##
## `phone_caption` 在 main.tscn 里是 `player` 的最后一个子节点，
## 排在 `jumpscare` 和 `black_in_out` 后面 —— 画在它俩**上面**。
## 不管的话，被抓的那一下字幕会浮在跳杀脸上。所以 `_process` 里盯着
## `Global.running`，天亮/断电/跳杀（三种都会把它置 false）一律立刻收掉。
## 这跟 toy_radar.gd 躲跳杀是同一个坑、同一个解法。

const I18N := preload("res://code/i18n.gd")

## 念完最后一句放的「关掉对讲机」音（用户令 2026-08-30）。
## 跟便条上点 IGNORE 用的是同一条 —— 那边是「不接就挂」，这边是「听完了挂」，
## 都是同一台机器被关掉，本来就该是同一个声音。
const S_HANGUP := preload("res://audio/sfx/intercom_hangup.ogg")
const HANGUP_DB := -4.0

## 一句话的时长：打底 1 秒，每个「字/词」再加 0.3 秒。
const MIN_SEC := 2.0
const PER_UNIT := 0.3

## 整块字幕（进度条 + 文字）淡入淡出的时长 —— 接起电话时淡进来、念完淡出去。
const FADE := 0.35

## 逐句换行时文字的淡入/淡出时长（用户令 2026-08-30）。
##
## **淡入淡出是包在这一句的时长里的，不是加在外面**：文字在开头 f 秒淡进来、
## 结尾 f 秒淡出去，中间实打实亮着。这样「进度条走满 = 这句念完」这个对应关系
## 不会被破坏，整通电话的总长也还是 `line_seconds()` 之和。
## 如果改成"淡出完再进下一句"，每句会凭空多出 2f，进度条就不代表真实进度了。
const LINE_FADE := 0.12

## 但短句不能被淡掉太多。最短的一句是 1.05 秒（1 个单位），
## 0.12 + 0.12 已经占掉 23%；这条上限保证任何一句至少有 70% 的时间是全亮的。
const LINE_FADE_MAX_RATIO := 0.15

## 字号。**只能填 7 的倍数**（term5x7 是位图字，非整数倍缩放会糊；
## 28 -> 中文档由 `I18n.ui_font_size()` 换算成 48，两边都落在各自的网格上）。
## 理由和可用档位见 code/note.gd 的 FONT_SIZE。
##
## 这一档会**盖掉场景里 `theme_override_font_sizes/font_size = 30`** ——
## 30 既不是 7 的倍数，中文档也换不了字体。要改字号改这儿。
const FONT_SIZE := 28

var _lines: Array = []
var _i := -1
var _tw: Tween
var _fade_tw: Tween
var _sfx: AudioStreamPlayer
var _hangup: AudioStreamPlayer

var _bar: ProgressBar
var _lb: Label


func _ready() -> void:
	_bar = get_node_or_null(^"caption_ProgressBar") as ProgressBar
	_lb = get_node_or_null(^"caption") as Label
	if _lb:
		# 文案由这里手动 tr()，别让引擎再自动翻一遍。
		_lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if _bar:
		# 进度按 0..1 走。场景里那个 `value = 2.91` 是编辑器里拖着看效果留下的，
		# 默认 max_value 又是 100 —— 两个都得在代码里定死，否则第一句会从
		# 2.91/100 的位置起步。
		_bar.min_value = 0.0
		_bar.max_value = 1.0
		_bar.value = 0.0
		_bar.show_percentage = false
		# **step 必须显式设 0，否则进度条是一格一格跳的。**
		# Range.step 默认 0.01，配上 max_value = 1.0 就只剩 100 个离散位置；
		# 这条进度条宽 2000 px，一格 20 px —— 看着像帧率掉到了 20 fps，
		# 其实 Tween 每一帧都在写值，是 Range 把写进去的值 snapped() 掉了。
		# step = 0 表示不吸附，值多细就画多细。
		_bar.step = 0.0
	I18n.locale_changed.connect(_on_locale)
	_apply_font()
	modulate.a = 0.0
	visible = false


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _process(_dt: float) -> void:
	# 天亮 / 断电 / 跳杀都会把 running 置 false —— 一句话躲开三种场合，
	# 免得字幕浮在跳杀脸上。理由见文件头。
	#
	# **条件是 `_i >= 0`（正在念）而不是 `visible`**：淡出那 0.35 秒里 visible
	# 还是 true，用 visible 判的话这里会每帧再调一次 stop()、每帧重建一条淡出
	# Tween，透明度永远停在第一帧的位置，字幕就赖在屏幕上不走了。
	if _i >= 0 and not Global.running:
		stop()


# ============================================================================
#  对外
# ============================================================================
## 念第 n 夜的电话。没有这一夜的稿子（比如第 6 夜、自定义夜）就什么都不做。
func play_night(n: int) -> void:
	var data := _phone_data()
	# **第 6 夜起走 `duty` 那一档**（用户令 2026-08-30）：转正之后不再有剧情
	# 台词，每晚都只念一句固定问候。门槛跟人事档案 / 电梯面板共用同一个常量，
	# 三处不会各说各的。
	#
	# 夜数没有上限（第 13 夜、第 40 夜…），所以这里**不能**指望 `day%d` 命中 ——
	# 不这么分档的话第 6 夜起 data.has(key) 永远为假，接起来一句话都不念。
	var key := "duty" if n >= PlayersData.DUTY_FROM else "day%d" % n
	if not data.has(key):
		return
	var lines: Array = data[key]
	if lines.is_empty():
		return
	_lines = lines
	_i = -1
	_show(true)
	_next()


## 中途收掉（被跳杀打断、或者外面要提前结束）。
##
## **不放挂断音** —— 挂断音的意思是"这通电话讲完了"，被跳杀打断时讲完的是你。
## 正常念完走的是 `_finish()`。
func stop() -> void:
	if _tw:
		_tw.kill()
		_tw = null
	_lines = []
	_i = -1
	if is_instance_valid(_sfx):
		_sfx.stop()
	if _lb:
		# 文字的 alpha 归位。不归的话，被打断时它停在半透明上，
		# 下一通电话第一句淡入的起点就是个随机值。
		_lb.modulate.a = 1.0
	_show(false)


## 一句话该显示多久。**公开出来是为了能单测** —— 这是整个文件里唯一有算法的地方。
func line_seconds(s: String) -> float:
	return MIN_SEC + float(units(s)) * PER_UNIT


## 数「字/词」：汉字和全角标点一个算一个，连续的拉丁串整段算一个。
func units(s: String) -> int:
	var n := 0
	var in_word := false
	for i in s.length():
		var c := s.unicode_at(i)
		if _wide(c):
			n += 1
			in_word = false            # 汉字后面紧跟英文，那是新的一个词
		elif c == 32 or c == 9 or c == 10 or c == 13:
			in_word = false
		elif not in_word:
			n += 1
			in_word = true
	return n


# ============================================================================
#  内部
# ============================================================================
## 是不是「占一个全角格」的字符：CJK 标点、汉字、全角 ASCII。
## **标点也算**：「喂。」的句号在中文里就是实打实一格，念的时候也有停顿。
func _wide(c: int) -> bool:
	return ((c >= 0x3000 and c <= 0x303F)      # 中文标点 。，？——
			or (c >= 0x3400 and c <= 0x4DBF)   # 扩展 A
			or (c >= 0x4E00 and c <= 0x9FFF)   # 基本汉字
			or (c >= 0xFF00 and c <= 0xFFEF))  # 全角 ASCII


## 电话稿在 black_in_out.gd 上（`player/black_in_out` 那个节点）。
## 用 `owner` 找而不是 `get_tree().current_scene` —— main.tscn 被别的节点
## instantiate 出来当子场景时（探针脚本就是这么干的），current_scene 不是它，
## 而 owner 永远是这棵场景的根。
func _phone_data() -> Dictionary:
	var root := owner if owner else get_parent().get_parent()
	if root == null:
		return {}
	var n := root.get_node_or_null(^"player/black_in_out")
	if n == null or not ("phone_data" in n):
		return {}
	return n.phone_data


## 正常念完：先响挂断音，再淡出。
##
## 音效播放器挂在这个节点下面，而淡出改的是 `modulate.a`——
## **那只影响绘制，不影响声音**（AudioStreamPlayer 不是 CanvasItem），
## 所以字幕淡掉的这 0.35 秒里挂断音照样响完。
func _finish() -> void:
	if not is_instance_valid(_hangup):
		_hangup = AudioStreamPlayer.new()
		_hangup.name = "intercom_hangup"
		_hangup.stream = S_HANGUP
		_hangup.volume_db = HANGUP_DB
		add_child(_hangup)
	_hangup.play()
	stop()


func _next() -> void:
	_i += 1
	if _i >= _lines.size():
		_finish()
		return
	var row: Dictionary = _lines[_i]
	var txt := tr(String(row.get("word", "")))
	if _lb:
		_lb.text = txt
		_lb.modulate.a = 0.0        # 先按到全透明，下面那条 Tween 再淡进来
	_play_audio(row.get("Audios"))
	var sec := line_seconds(txt)
	var f := minf(LINE_FADE, sec * LINE_FADE_MAX_RATIO)
	if _tw:
		_tw.kill()
	# 三条并行：进度条走满、文字淡入、文字淡出。**总长仍然是 sec** ——
	# 淡出那条靠 set_delay(sec - f) 卡在结尾，不往后拖。
	_tw = create_tween()
	_tw.set_parallel(true)
	if _bar:
		_tw.tween_property(_bar, "value", 1.0, sec).from(0.0)
	else:
		_tw.tween_interval(sec)
	if _lb:
		_tw.tween_property(_lb, "modulate:a", 1.0, f).from(0.0)
		# 这一条不写 .from()：它要从"淡出开始那一刻的实际值"起算（也就是 1.0）。
		# 写死 .from(1.0) 在被 kill 打断重来时反而会闪一下。
		_tw.tween_property(_lb, "modulate:a", 0.0, f).set_delay(maxf(0.0, sec - f))
	# chain() = 等上面三条全跑完再接下一句，不用在 _process 里数时间。
	_tw.chain().tween_callback(_next)


## `Audios` 现在全是 null（语音还没录）。留这个钩子是因为字段本来就在数据里 ——
## 哪天填了 AudioStream 进去，这里直接就能响。
##
## **时长仍然按 `line_seconds()` 算，不按音频长度**：用户定的是「1 秒打底 +
## 每字 0.05 秒」这条规则，音频只是叠上去，不反过来决定进度条走多久。
func _play_audio(st: Variant) -> void:
	if st == null or not (st is AudioStream):
		return
	if not is_instance_valid(_sfx):
		_sfx = AudioStreamPlayer.new()
		_sfx.name = "phone_voice"
		add_child(_sfx)
	_sfx.stream = st
	_sfx.play()


func _show(on: bool) -> void:
	if _fade_tw:
		_fade_tw.kill()
	if on:
		visible = true
	_fade_tw = create_tween()
	_fade_tw.tween_property(self, "modulate:a", 1.0 if on else 0.0, FADE)
	if not on:
		# 淡完再 hide。**不能先 hide 再淡** —— 不可见的 CanvasItem 不绘制，
		# 那样是"啪"地消失，淡出根本看不见。
		_fade_tw.tween_callback(func(): visible = false)


func _on_locale(_code: String) -> void:
	_apply_font()
	# 正在念的那一句要就地换成新语言，不然要等下一句才切过来。
	if _lb and _i >= 0 and _i < _lines.size():
		_lb.text = tr(String((_lines[_i] as Dictionary).get("word", "")))


## 字体和字号成对换。理由见 i18n.gd 的 CJK_SIZE_RATIO：
## term5x7 里一个汉字都没有，中文档必须换 cjk.ttf，**而且字号要一起换**。
func _apply_font() -> void:
	if _lb == null:
		return
	var f := I18n.ui_font()
	if f:
		_lb.add_theme_font_override("font", f)
	else:
		# 这句 remove 不能省：ui_font() 返回 null 表示"用引擎默认字体"，
		# 只在有字体时 add 的话，上一门语言留下的覆盖会赖着不走。
		_lb.remove_theme_font_override("font")
	_lb.add_theme_font_size_override("font_size", I18n.ui_font_size(FONT_SIZE))
