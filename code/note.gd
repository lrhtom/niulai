extends Node2D

## 桌面便条／新消息提示（main.tscn 里 `background_front/note` 那一小块）。
##
## 这个脚本**只管长相和文字**：把一行 Label 和两颗按钮的字体、字号、描边、
## 文案按当前语言刷一遍。长相是「一行居中的字 + 底下左右两颗按钮」——
## 文字这一行没有底板，按钮有（用户令 2026-08-30：不要背景板、按钮保留背景、
## 版面维持原样、文字始终居中、字号缩小一点）。
##
## 「读了会怎样、忽略了会怎样」还没做 —— 两颗按钮现在是纯装饰，
## 谁要接功能，接 `read_button` / `ignore_button` 的 `pressed` 就行。
##
## ## 为什么要在 note 上反向缩放
##
## 它挂在 `background_front` 底下，而那个 Sprite2D 是 `scale = 2.405`。
## 界面用的 term5x7 是**位图字**，被 2.405 这种非整数倍一放大就糊
## （放大倍数不是整数 = 每个字模像素被摊到 2.405 个屏幕像素上）。
## 所以 .tscn 里给 note 配了 `scale = 1/2.405`，让这一块的世界缩放正好回到 1.0，
## 字就是 1:1 的屏幕像素 —— 于是**版面里所有数字都可以按屏幕像素来想**。
##
## 连带后果：note 的 `position` 仍然是 background_front 的局部坐标（跟着房间走、
## 玩家左右转头时它也跟着平移），但**尺寸不随房间缩放**。这正是提示框该有的行为。
##
## ## 字体为什么必须由脚本设、不能烤进 .tscn
##
## term5x7 里一个汉字都没有，中文档必须换成 cjk.ttf，**而且字号要一起换**
## （理由见 i18n.gd 里 CJK_SIZE_RATIO 的注释）。烤在场景里就只能有一门语言是对的。

const I18N := preload("res://code/i18n.gd")

## 对讲机来电铃。**故意不写 `: AudioStream`** —— 那样静态类型会被钉成基类，
## 底下 `st.loop = true` 就报"AudioStream 没有 loop 这个属性"。
## 不标注时推断出来是 AudioStreamOggVorbis，loop 才在。
const S_RING := preload("res://audio/sfx/intercom_ring.ogg")
## 接听音（上行两声）和挂断音（下行两声）是同一段录音反着切的，见
## art/script/make_intercom.py。这里只用接听那条 —— 挂断分两种场合：
## 不接就挂（下面 `_on_ignore`）、听完了挂（phone_caption 的 `_finish`）。
const S_ANSWER := preload("res://audio/sfx/intercom_answer.ogg")
const S_HANGUP := preload("res://audio/sfx/intercom_hangup.ogg")

## 铃声压得比挂断低一档：它要循环响到玩家去点，跟环境底噪一个量级就够；
## 挂断是一次性的反馈，得听得见。
const RING_DB := -9.0
const HANGUP_DB := -4.0
const ANSWER_DB := -4.0

var _ring: AudioStreamPlayer
var _hangup: AudioStreamPlayer
var _answer: AudioStreamPlayer

## [节点名, 翻译 key]。三个控件字体字号是同一套。
const TEXTS := [
	["Label", "NOTE_TITLE"],
	["read_button", "NOTE_READ"],
	["ignore_button", "NOTE_IGNORE"],
]

## 字号 —— **要调大小就改这一个数**，版面会跟着按比例缩放（见 `_rescale()`）。
##
## **只能填 7 的倍数。** 两套字都是点阵字，非整数倍缩放会糊：
## term5x7 的字模是 8 屏幕像素一格（56 = 1:1），填 7m 就是一格 m 像素，整；
## `I18n.ui_font_size(7m)` 换算成 12m 给中文，也正好是 cjk.ttf 12px 原生的整数倍。
## 实测可用的一串（左英右中）：21/36、28/48、35/60、42/72、49/84、56/96、
## 63/108、70/120、77/132、84/144。
## 填 80 这种非 7 倍数，中文那边靠吸附还能保住（80 -> 132，12 的整数倍），
## **但英文那边 80/56 = 1.43 落在半个像素上，term5x7 会糊**。80 想要的那一档是 77。
const FONT_SIZE := 50

## .tscn 里那套 offset 是**按 42 量出来的**。改 FONT_SIZE 之后版面得跟着缩，
## 否则往上调会顶破框（49 那一档 IGNORE 要 252+32，而框只有 252，
## Control 会自己往右长，直接压到 READ 上）。
const AUTHORED_AT := 42

## 按钮四个状态的底板。缩放版面时它们的内边距也要一起缩 ——
## 只缩框不缩内边距的话，小字号那几档 min_size 反而会顶破框。
const BTN_STATES := ["normal", "hover", "pressed", "focus"]

## 缩放过的底板缓存。**两颗按钮共用同一批 StyleBox 资源**，
## 不缓存就会被缩两遍（第二颗按钮拿到的是第一颗已经缩过的那个）。
var _scaled: Dictionary = {}

## 描边**只给 Label 用** —— 它没有底板，字直接压在房间照片上，
## 压到浅色柜门或亮着的门口就糊成一团；两颗按钮有底板，再加描边只会把小字糊住。
const OUTLINE_NODE := "Label"


## 描边粗细。写成算的而不是查表：字号是可调的（见 FONT_SIZE），
## 查表就意味着每换一档都要回来补一行，漏补就掉回默认值、粗细跟着变。
## 1/7 是从 42->6、72->10 这两档反推出来的比例。
func _outline_of(fs: int) -> int:
	return maxi(2, roundi(fs / 7.0))


func _ready() -> void:
	self.visible = false
	# **自定义夜不响对讲机**（用户令 2026-08-30）。自定义夜是玩家自己摆的
	# 沙盒，不是剧情里的第几夜 —— custom_night.gd 调的是 start_night(1)，
	# 照常走的话会把第 1 夜那通电话再念一遍。
	#
	# **整块便条都不出**，不是只把铃声静音：便条就是对讲机的界面，
	# READ / IGNORE = 接听 / 不接。只静音的话玩家还能点 READ，
	# 第 1 夜的台词照样念出来。
	#
	# **早退在 await 前面**：写在后面的话这个协程会先挂 5~10 秒，
	# 玩家在那段时间里退回标题再进正片，就会拿着上一屏的旗子判。
	#
	# custom_night 这个标记两个入口各自显式设（见 global.gd 的注释），
	# start_night() 故意不碰它，所以断电重开也还是对的。
	if Global.custom_night:
		return
	await get_tree().create_timer(randf_range(5,10)).timeout
	# 文案由这里手动 `tr()`，就别让引擎再自动翻一遍 —— 否则切语言那一下
	# 引擎会拿**已经翻好的中文**再去查一次表，查不到就原样留着，
	# 看着像"切了一半没切干净"。
	for row in TEXTS:
		var n := get_node_or_null(NodePath(String(row[0]))) as Control
		if n:
			n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_rescale()
	I18n.locale_changed.connect(_on_locale)
	_apply()
	var ig := get_node_or_null(^"ignore_button") as Button
	if ig and not ig.pressed.is_connected(_on_ignore):
		ig.pressed.connect(_on_ignore)
	var rd := get_node_or_null(^"read_button") as Button
	if rd and not rd.pressed.is_connected(_on_read):
		rd.pressed.connect(_on_read)
	self.visible = true
	_start_ring()


# ============================================================================
#  对讲机
# ============================================================================
## 起铃声。两个播放器都是**代码建的、不进场景** —— 跟 look_back.gd 的手电筒音、
## global.gd 的底噪一个路子。
##
## 播放器是 `note` 的子节点，而 `_on_ignore()` 会把 note 整个 `visible = false`。
## **这不会把声音一起关掉**：visible 只沿着 CanvasItem 那条链走，
## AudioStreamPlayer 是普通 Node，不吃这一套。所以挂断音在便条消失之后照样响完。
func _start_ring() -> void:
	if is_instance_valid(_ring):
		return                          # 已经在响了，别叠第二条
	# **循环在代码里开，不靠导入面板**：ogg 的导入默认 loop=false，
	# 放完 2.4 秒就没了。跟 global.gd 的底噪同一个理由和同一种写法 ——
	# 必须先接到局部变量再改，直接写 `S_RING.loop = true` 是解析错误
	# （Cannot assign a new value to a constant），整个脚本都加载不了。
	var st := S_RING
	st.loop = true
	_ring = AudioStreamPlayer.new()
	_ring.name = "intercom_ring"
	_ring.stream = st
	_ring.volume_db = RING_DB
	add_child(_ring)
	_ring.play()


## 点了 READ（接听）：铃声停、放一声接听音、便条消失、字幕开始念今晚这一通。
##
## **放的是接听音不是挂断音** —— 挂断音由 phone_caption 在念完最后一句时放
## （见 phone_caption.gd 的 `_finish()`），这样「关掉对讲机」那一声
## 落在电话真正结束的那一刻，而不是刚接起来的时候。
func _on_read() -> void:
	if is_instance_valid(_ring):
		_ring.stop()                # 先停铃再放接听音，否则两条会叠在一起
	if not is_instance_valid(_answer):
		_answer = AudioStreamPlayer.new()
		_answer.name = "intercom_answer"
		_answer.stream = S_ANSWER
		_answer.volume_db = ANSWER_DB
		add_child(_answer)
	_answer.play()
	visible = false
	# 用 `owner` 找而不是写死相对路径：便条在 background_front 底下、
	# 字幕在 player 底下，两棵子树之间爬 `../../` 又长又脆。
	# owner 永远是 main.tscn 这棵场景的根，不管它是被直接跑还是被 instantiate。
	var root: Node = owner if owner else get_tree().current_scene
	if root == null:
		return
	var cap := root.get_node_or_null(^"player/phone_caption")
	if cap and cap.has_method("play_night"):
		cap.play_night(Global.night)


## 点了 IGNORE：铃声停、便条整块消失、放挂断音。
##
## 顺序不能反 —— 先 `stop()` 再放挂断，否则铃声正响到一半时两条会叠在一起。
func _on_ignore() -> void:
	if is_instance_valid(_ring):
		_ring.stop()
	visible = false
	if not is_instance_valid(_hangup):
		_hangup = AudioStreamPlayer.new()
		_hangup.name = "intercom_hangup"
		_hangup.stream = S_HANGUP
		_hangup.volume_db = HANGUP_DB
		add_child(_hangup)
	_hangup.play()


func _exit_tree() -> void:
	# I18n 是 autoload，活得比这个场景久。不断开的话，下一屏切语言时
	# 它会往一个已经 free 掉的实例上发信号。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply()


## 把 .tscn 里那套按 42 量的 offset 整体缩到当前字号上。
##
## **只在 _ready 跑一次**，不能放 _apply()（那个切一次语言就跑一次，
## 乘出来的版面会一轮比一轮小）。
##
## 按比例缩是站得住的：两套字的字宽和行高都跟字号**严格线性**
## （实测 "1 NEW MESSAGE" 在 21/28/35/42/49/56 六档下是 234/312/390/468/546/624，
## 正好是 78m），所以框、字、内边距同乘一个 k，松紧关系一点不变。
func _rescale() -> void:
	var k := float(FONT_SIZE) / float(AUTHORED_AT)
	if is_equal_approx(k, 1.0):
		return
	for row in TEXTS:
		var n := get_node_or_null(NodePath(String(row[0]))) as Control
		if n == null:
			continue
		n.offset_left *= k
		n.offset_top *= k
		n.offset_right *= k
		n.offset_bottom *= k
		if n is Button:
			for st in BTN_STATES:
				var sb := n.get_theme_stylebox(st)
				if sb == null:
					continue
				if not _scaled.has(sb):
					var d: StyleBox = sb.duplicate()
					for side in 4:
						d.set_content_margin(side, sb.get_content_margin(side) * k)
					_scaled[sb] = d
				n.add_theme_stylebox_override(st, _scaled[sb])


func _apply() -> void:
	var f := I18n.ui_font()
	var fs := I18n.ui_font_size(FONT_SIZE)
	for row in TEXTS:
		var nm := String(row[0])
		var n := get_node_or_null(NodePath(nm)) as Control
		if n == null:
			continue
		n.set("text", tr(String(row[1])))
		if f:
			n.add_theme_font_override("font", f)
		else:
			# 这句 remove 不能省：`ui_font()` 返回 null 表示"用引擎默认字体"，
			# 只在有字体时 add 的话，上一门语言留下的覆盖会赖着不走。
			n.remove_theme_font_override("font")
		n.add_theme_font_size_override("font_size", fs)
		if nm == OUTLINE_NODE:
			n.add_theme_constant_override("outline_size", _outline_of(fs))
