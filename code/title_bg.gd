extends Sprite2D

## start.tscn 的 $bg —— 标题屏的动态背景
##
## 2026-08-29 用户令：「主页图片改为动态，动态办公室 + 一个动态牛来，
## 并且不用这么模糊」。
##
## ## 四层
##
##     本节点（room）  办公室，room_0..3.png，4 档灯光亮度 —— 换贴图 = 灯闪
##     $char          牛来，char_0..3.png 四个姿势 + 引擎里的呼吸/微晃/抽搐
##     $over           外框 + 分隔线，静止不动（UI 不该跟着闪）
##     字标辉光         一圈半透明的 Label 副本，见 _make_glow()
##
## **这些子节点都是代码建的，不在 .tscn 里。** 理由：它们必须画在 $bg 之后、
## 又必须画在 $title_name 那几个 Label 之前，而在场景里新建的兄弟节点会
## 排到所有 Label 后面去、把菜单盖住。挂成 $bg 的**子节点**天然满足这个
## 顺序（子节点跟着父节点一起画，父节点画完才轮到下一个兄弟）。
## 同一个路子：look_back.gd / snack.gd 也是自己管自己的贴图。
##
## ## 为什么动效在这里而不是多渲几十帧
##
## 2560x1600 一帧 PNG 就 4~5 MB，Cycles 一帧 100 秒。整幅逐帧做十几帧的
## 全屏动画 = 仓库里多 70 MB、渲两小时。而这一屏真正"像素不一样"的只有
## 两件事：灯的亮度、牛的姿势。呼吸、微晃、抽搐位移这些**连续**的动作
## 用 transform 做是免费的，渲出来反而更僵（帧数有限，动作会一跳一跳）。
##
## 所以：4 + 4 = 8 帧烤好，剩下全在这里算。
##
## ## 试过并撤掉的：照牛妈妈那样做成逐帧循环
##
## 一度改成 12 帧待机循环 + 相邻帧交叉淡入（参照 mama_caw 那边窗口里的
## 20 帧 / 10 fps 图集）。用户看完撤回，恢复现在这套。
##
## ## 试过并否掉的：整幅缓慢漂移
##
## 让房间层用一个很慢的正弦左右上下飘几像素（"手持镜头"），是很便宜的
## "活起来"。但房间贴图正好是 2560x1600、一像素不多，一飘边上就露底，
## 要补就得把它放大 0.8% —— 而这一版的头号诉求是**不许模糊**，
## 为了几像素的漂移去做一次重采样不划算。真想要就回 build_title.py
## 把 SIZE 渲成 2580x1616，那样不用缩放也有余量。

const DIR := "res://2d/screen/title/"

## 房间那四档的**实际灯光倍率**，跟 art/script/build_title.ROOM_K 一一对应。
## 只用来算牛该跟着暗多少，见 _apply()。改那边就得改这边。
const ROOM_K := [0.85, 0.42, 0.14, 1.10]

## 牛来贴图的左上角。gen_title.py 跑完会把这两个数打出来（"照抄这两个数"），
## 它是四个姿势 alpha 的**并集**包围盒 —— 所以四张贴图共用一个坐标，
## 换姿势不用同步改 position。
const CHAR_POS := Vector2(1609, 22)

## ---- 灯闪的节奏
## 常态是 0 档，隔一阵抽一串。CALM 是两串之间的安静时长，
## BURST 是一串抽几下，BEAT 是每下多长。
## **安静期必须够长**（2.6 秒起）：标题屏会一直开着，闪得勤了很烦人。
const CALM := Vector2(2.6, 8.0)
const BURST := Vector2i(2, 6)
const BEAT := Vector2(0.035, 0.170)

## 一串里各档出现的权重。0 档（常态）也在里面 —— 闪的过程中回一下亮，
## 比一路暗下去像"接触不良"。3 档是过曝，压到 1 是因为它太抢眼。
const LVL_W := [3, 5, 4, 1]

## ---- 牛来
const BREATH_A := Vector2(2.2, 3.6)     # 左右 / 上下的呼吸幅度（像素）
const BREATH_HZ := Vector2(0.41, 1.05)  # 对应的频率
const POSE_GAP := Vector2(4.0, 9.5)     # 没在闪的时候，隔多久自己换个姿势
const POSE_HOLD := Vector2(0.45, 1.30)  # 换过去之后停多久再回 0
## 灯一闪就换姿势的概率。**这是这一屏的灵魂** —— FNAF 那套"灯亮的瞬间
## 它已经在别的地方了"，靠的就是把光的变化和形的变化绑在同一帧上。
const POSE_ON_FLICKER := 0.62
## 抽搐：整只瞬移一下，只持续一个 beat。概率低，撞上才吓人。
const GLITCH_P := 0.28
const GLITCH_D := Vector2(7.0, 19.0)

## ---- 字标辉光
## 2026-08-29 用户令「牛来的这个文字阴影变成 label」。
##
## 以前这层辉光是**烤在 title.png 里**的：gen_title.py 把 HUILAI 按
## term5x7@224 的字形画一遍、高斯糊 26px、加进底图。烤的东西有三个毛病 ——
## 翻不了译、改不了字号、字标一挪它就对不上，而且它把"背景"和"文字"焊死了。
## 跟项目里那条「任何界面文字都必须是 Label + tr()，不许烤进贴图」是同一条。
##
## Label 做不了高斯模糊，所以用**一圈偏移的副本**堆：每一圈 GLOW_DIRS 份，
## 半径越大 alpha 越低。叠加后的不透明度是 1-(1-a)^n，四圈合起来在字缘约 0.61
## —— 正好是烤那版的 0.62，观感对得上。
##
## 位图字（BMFont）用不了 Godot 自带的 outline_size / font_outline_color，
## 那两个参数要字体本身带描边字形，点阵图集里没有。native shadow
## （font_shadow_color）倒是能用，但它只给一个方向的硬投影，不是辉光；
## **想要单向投影的话把 GLOW_DIRS 设成 1** 就退化成那个。
const GLOW_DIRS := 12
const GLOW_RING := [
	[9.0, 0.030], [19.0, 0.022], [31.0, 0.015], [46.0, 0.010],
]

var _room: Array[Texture2D] = []
var _face: Array[Texture2D] = []
var _char: Sprite2D
var _over: Sprite2D

var _lvl := 0
var _pose := 0
var _queue: Array = []           # [[档位, 秒], ...] —— 当前这一串还剩几下
var _wait := 0.0                 # 当前这一下还剩多久
var _pose_back := 0.0            # >0 表示"到点把姿势收回 0"
var _pose_next := 0.0
var _glitch := Vector2.ZERO
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	centered = false
	position = Vector2.ZERO
	_room = _load_seq("room_%d.png")
	_face = _load_seq("char_%d.png")
	if _room.is_empty():
		# 贴图没生成过就安静地退回静态 —— 标题屏不该因为缺素材整个黑掉。
		# 补齐：blender -b --python art/script/headless.py -- title
		#       python art/svg/gen_title.py
		push_warning("title: 没找到 %sroom_0.png，标题屏退回静态底" % DIR)
		return
	texture = _room[0]

	if not _face.is_empty():
		_char = Sprite2D.new()
		_char.name = "char"
		_char.centered = false
		_char.position = CHAR_POS
		_char.texture = _face[0]
		add_child(_char)

	var ov := load(DIR + "over.png") as Texture2D
	if ov != null:
		_over = Sprite2D.new()
		_over.name = "over"
		_over.centered = false
		_over.texture = ov
		add_child(_over)

	# **延到下一帧**：Label 的 position/size 是引擎排完版才填的，
	# 而子节点的 _ready() 跑在父节点之前。在这里直接读有可能拿到 (0,0)，
	# 一圈辉光会全糊在画面左上角。菜单本来就有黑幕淡入，晚一帧看不出来。
	_make_glow.call_deferred()

	_rng.randomize()
	_wait = _rng.randf_range(CALM.x, CALM.y)
	_pose_next = _rng.randf_range(POSE_GAP.x, POSE_GAP.y)


## 字标辉光：照着 $title_name 复制一圈半透明副本，摆在它后面。
##
## **一切都从那个 Label 上读**（文字、字体、字号、颜色、位置、对齐），
## 不在这里重写一份。这样在编辑器里改字标 —— 换文案、挪位置、调字号 ——
## 辉光自动跟着走，不用回 Python 重出图。这正是把它从贴图里搬出来的意义。
func _make_glow() -> void:
	var src := get_parent().get_node_or_null("title_name") as Label
	if src == null:
		return
	var f := src.get_theme_font("font")
	var fs := src.get_theme_font_size("font_size")
	var col := src.get_theme_color("font_color")
	for ring in GLOW_RING:
		var rad: float = ring[0]
		var a: float = ring[1]
		for k in GLOW_DIRS:
			var ang := TAU * float(k) / float(GLOW_DIRS)
			var g := Label.new()
			g.text = src.text
			g.horizontal_alignment = src.horizontal_alignment
			g.vertical_alignment = src.vertical_alignment
			# 位置和大小直接抄 —— 字标的锚点全是 0，所以 position/size
			# 就是 .tscn 里那四个 offset 算出来的矩形
			g.size = src.size
			g.position = src.position + Vector2(cos(ang), sin(ang)) * rad
			g.z_index = src.z_index
			if f != null:
				g.add_theme_font_override("font", f)
			g.add_theme_font_size_override("font_size", fs)
			g.add_theme_color_override("font_color",
					Color(col.r, col.g, col.b, a))
			# 不吃鼠标（它铺满整幅宽，挡住就麻烦了）；不自动翻译
			# （万一 ui.csv 里出现一条叫 HUILAI 的 key）
			g.mouse_filter = Control.MOUSE_FILTER_IGNORE
			g.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			add_child(g)


func _load_seq(fmt: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for i in 32:
		var p := DIR + (fmt % i)
		if not ResourceLoader.exists(p):
			break
		out.append(load(p) as Texture2D)
	return out


func _process(delta: float) -> void:
	if _room.is_empty():
		return
	_t += delta
	_tick_light(delta)
	_tick_char(delta)


## 灯。一串闪完就排下一段安静，安静完再抽一串。
func _tick_light(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	# **清位移要在开新一串之前**：_start_burst() 有可能顺手设一个抽搐位移，
	# 写在它后面就会立刻被抹掉，抽搐永远不出现。
	_glitch = Vector2.ZERO
	if _queue.is_empty():
		_start_burst()
	var step: Array = _queue.pop_front()
	_wait = step[1]
	_lvl = step[0]
	_apply()


func _start_burst() -> void:
	var n := _rng.randi_range(BURST.x, BURST.y)
	for i in n:
		# **最后一下必须回 0 档**，否则安静期会停在一个暗档上，
		# 看着不像"闪了一下"，像"灯坏了"。
		var lv := 0 if i == n - 1 else _pick_lvl()
		_queue.append([lv, _rng.randf_range(BEAT.x, BEAT.y)])
	# 串与串之间的安静，挂在最后一下后面
	_queue.append([0, _rng.randf_range(CALM.x, CALM.y)])

	if _char != null and _rng.randf() < POSE_ON_FLICKER:
		_set_pose(_pick_pose())
	if _char != null and _rng.randf() < GLITCH_P:
		_glitch = Vector2(_rng.randf_range(-GLITCH_D.y, GLITCH_D.y),
				_rng.randf_range(-GLITCH_D.x, GLITCH_D.x))


func _pick_lvl() -> int:
	var tot := 0
	for w in LVL_W:
		tot += w
	var r := _rng.randi_range(0, tot - 1)
	for i in LVL_W.size():
		r -= LVL_W[i]
		if r < 0:
			return mini(i, _room.size() - 1)
	return 0


func _pick_pose() -> int:
	if _face.size() < 2:
		return 0
	var p := _pose
	while p == _pose:
		p = _rng.randi_range(0, _face.size() - 1)
	return p


func _set_pose(p: int) -> void:
	_pose = p
	_char.texture = _face[p]
	# 0 号是常态，不用收回；其余的停一会儿就归位
	_pose_back = 0.0 if p == 0 else _rng.randf_range(POSE_HOLD.x, POSE_HOLD.y)


## 牛。呼吸和微晃是连续的（免费），姿势和抽搐是离散的。
func _tick_char(delta: float) -> void:
	if _char == null:
		return
	if _pose_back > 0.0:
		_pose_back -= delta
		if _pose_back <= 0.0:
			_set_pose(0)
	else:
		_pose_next -= delta
		if _pose_next <= 0.0:
			_pose_next = _rng.randf_range(POSE_GAP.x, POSE_GAP.y)
			_set_pose(_pick_pose())

	# 两个频率不成整数比（0.41 / 1.05），合出来的轨迹不会几秒就重复一圈 ——
	# 肉眼对"周期性的晃"特别敏感，一看就知道是脚本在动它。
	_char.position = CHAR_POS + _glitch + Vector2(
			sin(_t * TAU * BREATH_HZ.x) * BREATH_A.x,
			sin(_t * TAU * BREATH_HZ.y) * BREATH_A.y)


## 把当前档位落到房间贴图和角色亮度上。
##
## 牛的贴图是在 ROOM_K[0] 那一档渲的，而他身上主要是 key/rim 两盏
## "打在角色身上的光"（见 build_title._light），房间灯闪的时候那两盏不灭。
## 所以他**不能跟房间一样暗**：取一半，房间掉到 0.14 时他掉到 0.58。
func _apply() -> void:
	texture = _room[mini(_lvl, _room.size() - 1)]
	if _char != null:
		# **要除以 0 档**，不能直接拿 ROOM_K 当倍率：那张贴图就是在 0 档
		# （0.85）渲的，所以 0 档对应的 modulate 必须正好是 1.0。
		# 写成 lerpf(1.0, ROOM_K[lvl], 0.5) 的话，常态下牛会白白暗掉 7.5%。
		var rel: float = ROOM_K[mini(_lvl, ROOM_K.size() - 1)] / ROOM_K[0]
		var k := lerpf(1.0, rel, 0.5)
		_char.modulate = Color(k, k, k, 1.0)
