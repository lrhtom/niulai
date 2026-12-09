extends Sprite2D

## 小地图上的「你在这」—— 一个点 + 一个三角视锥（用户令 2026-08-31）
##
## 挂在 `f2_player/phone/map/players_location` 上。父节点 `map` 铺的是
## `2d/ui/monitor/map_2f.png`，所以**本节点的局部坐标就是地图图片的像素坐标**
## （减去半张图，因为 Sprite2D 居中）。
##
## ## 哪间屋 = f2_player 上的 `players_location`
##
## 房号是**一个整数**，存在相机节点的 metadata 里（场景里那行
## `metadata/players_location = 0`）。点门走位时改它一个数，这里下一帧就跟上。
##
## 房号 -> 位置/朝向/画面/门 的对应关系全在下面 `self_location` 一张表里，
## 一间屋一行。**表是唯一来源**：位置不再去 doors.json 现查 —— 那等于有两份
## 数据，早晚对不上。改成 `_audit()` 开局拿 doors.json 复核一遍，只报警不改数。
##
## ## 这张表顺带管了门（2026-08-31 用户令）
##
## `go_next` 就是**一张图**：一间屋一个"这扇门通向几号"的表，跟玩偶那套
## `cats.gd/toy_data.next_path` 是同一种东西 —— 那边是玩偶自己按边随机走，
## 这边是玩家点箭头走，数据形状一样。
##
## 表和场景里的箭头节点是**两份东西**，所以 `_audit()` 逐条对：名字对不上、
## 有门没箭头、有箭头没门、单向边、走不到的孤岛，全在开局报出来。
## 这几种错**画面上都很正常**（箭头就是不见了、或者点了没反应），不报能一直错。
##
## 数据本身由 `art/script/gen_f2_arrows.py` 从 doors.json 生成，可重跑。
## 手改也行，改完让 `_audit()` 过一遍。
##
## ## 三角朝向跟玩家视角一致
##
## 中间隔着两次换算，两次都不能省：
##
##   1. **图上角度 -> 世界方位**。全景不是正对北渲的 —— 每间屋都转了个角度好让
##      接缝避开门（render_f2_eye.best_heading）。所以
##          世界方位 = 图上角度 - heading
##      表里的 `basic_rotations` 存的就是 **-heading**，加上去就完事。
##      漏了这一步，走廊里明明朝东，地图上的三角却指着别处。
##
##   2. **世界方位 -> 屏幕旋转**。方位 0 = 正北 = 地图上的**上**（平面图 y 小的
##      那一侧），顺时针为正。Godot 2D 的 rotation 也是顺时针（y 轴向下），
##      所以只要三角在局部坐标里**画成朝上**，`rotation = 方位` 就直接对上，
##      不用再补角度。
##
## ## 视锥的张角是现算的，不是画死的
##
## 张角 = 相机**当前**在屏幕上看到多少度（`floor2_player.screen_fov()`）。
## 那个数由场景里 `bg` 的缩放决定：缩放 2 是 160 度、缩放 4 是 80 度。
## 画死一个角度的话，玩家把缩放一调，地图上的视锥就开始骗人。
##
## 所以这里**不用贴图，用 `_draw()`**。Sprite2D 的 texture 留空就行 ——
## 想换成美术做的图标也行，那时把 `_draw` 里的三角去掉、只留旋转即可。

## 权限等级的枚举。**preload 类、不走 autoload 名**：`PDATA.Rank.MANAGER`
## 在解析期就定下来了，写错一个字母当场报错；`PlayersData.Rank.MANAGER`
## 要等运行时才查得到，而这张表是成员初始化，出错的位置会很难看。
## 同 shop.gd 的 PDATA。
const PDATA := preload("res://code/players_data.gd")

## doors.json 现在**只用来复核**这张表，不再是位置的来源。见 `_audit()`。
const META := "res://2d/f2/doors.json"
## 房号存在相机节点的 metadata 里（场景里那行 `metadata/players_location = 0`）。
const META_KEY := &"players_location"

## 点和视锥的尺寸，单位是**地图图片的像素**（父节点 map 的缩放会自动作用上去）。
const DOT_R := 5.0
const CONE_LEN := 34.0
## 视锥太宽的话画出来几乎是半个圆盘，把地图糊掉。超过这个角度就按这个画，
## 并且在日志里说一声 —— 宁可标记保守，也不要一块糊住半张图的扇形。
const CONE_MAX_DEG := 120.0

## `_audit()` 判「跑偏」的阈值。0 号（前台）那个点是**手摆的**，跟算出来的
## 屋心差 3.2 px —— 那是有意的，不该报。留 8 px 给这类手动微调。
const DRIFT_PX := 8.0


## 箭头底下那行字**默认只写房间编号**（"03"），不写名字。
##
## ## 为什么不写名字
##
## 试过，撞了。门在画面上挨得很近 —— hub 那间四扇门，最近的两扇只隔 15 度
## （画面 240 px）。而 term5x7 在这个字号下一个字符占 24 px，
## "GO TO EAST CORRIDOR" 十九个字符 456 px，两块牌子直接叠在一起。
##
## **这不是调字号能解决的**：中文"去 中央路口"六个字放得下，英文同一句
## 三倍长 —— 缩到放得下的字号，中文那档就糊了（两套点阵字都只能整数倍缩放）。
##
## 编号只有两位，怎么都不会撞，而且**跟手机地图上印的是同一个号**
## （gen_map_2f.CODES），玩家低头看一眼地图就知道 03 是哪间。
## 地图那张图本来也是这个思路：只烤编号，名字留给 Label。
##
## 想要名字就把 `SHOW_DEST_NAME` 打开，其余不用动 —— 名字的翻译 key
## （`name_key` / `F2_N01`..`F2_N12`）一直在表里备着。
## 更好的去处是等点击接上之后做成**悬停才出**的提示，那时候只有一块牌子，
## 撞不着。
const SHOW_DEST_NAME := true

## 门牌上要不要写「去 XXX」，还是只写房间名。
##
## **默认只写名字**，因为英文放不下：箭头本身就是一对朝上的人字，
## "往这边走"这层意思它已经说了；再加 "GO TO " 六个字符 = 144 屏幕像素，
## "GO TO ELEVATOR" 一块就 336 px，而最挤的一间屋（corw）两扇门只隔 280 px ——
## 实测会撞。中文「去 电梯」只有 264 px 放得下，但两种语言不该长得不一样。
##
## 打开的话中文没问题、英文会在 corw / core 那两间叠牌子。
const SHOW_GO_PREFIX := false
const GO_KEY := "F2_GO"
## 电梯不在 self_location 里（它是 start.tscn 那台真 3D 轿厢），
## 所以 `go_next` 里用 -1 表示它，名字单独查这个 key。
const ELE_DEST := -1
const ELE_KEY := "F2_N01"
const ELE_CODE := "01"

## 箭头和地图上的字**两种语言都用 cjk.ttf**，不走 I18n.ui_font()。
##
## 工程的界面字是「英文 term5x7@56 ↔ 中文 cjk.ttf@96」这一对（见 i18n.gd）。
## **这里破例**，因为 term5x7 是位图字、**只有 56 这一档能用**（56 的整数倍，
## 往下缩就糊），而门牌放不下 56：最挤的一间屋（corw）两扇门只隔 280 屏幕像素，
## 56 的字一行只排得下 5 个字母，"MAINTENANCE" 直接盖到隔壁那块牌子上。
##
## cjk.ttf 原生 12 px，12 / 24 / 36 都是整数倍、都清晰，而且带全套 ASCII。
## 换句话说：不是不想守那条配对规则，是那条规则在这个尺寸上无解。
const ARROW_FONT := "res://2d/ui/font/cjk.ttf"

## 箭头上文字的字号。**必须是 12 的整数倍**（cjk.ttf 原生 12 px）。
## 箭头挂在 `bg` 底下、bg 缩放 2，所以屏幕上是 24 x 2 = **48 px**。
## 48 px 一个 ASCII 步进 24 px，280 px 的空隙放得下 11 个字母 ——
## 最长的 "MAINTENANCE" 正好 11 个。
##
## **改 bg 缩放的话这里要跟着改**：`ARROW_FONT_SIZE x bg.scale.x` 得落在
## 12 的整数倍上。
const ARROW_FONT_SIZE := 24

## 进不去的那扇门。**箭头本身褪成半透明、字变红** —— 两样都要：
## 光褪色像"这张图没画好"，光变红在一堆青蓝里又不够显眼。
##
## 用 `self_modulate` 不用 `modulate`：后者会连子节点一起乘，
## 红字也跟着变成半透明，等于把最该看清的那行字弄糊了。
const COL_LOCK_ARROW := Color(1, 1, 1, 0.45)
const COL_LOCK_TEXT := Color(0.85, 0.28, 0.26)          # 同 shop.C_BAD
const COL_INK := Color(0.494, 0.769, 0.784)             # 同 gen_tabbar.INK

## 配色跟监控地图同一套（art/svg/gen_map.py）。
## **玩家用琥珀**：整张图上的青蓝是墙、锈红是电梯，琥珀只有标题用过 ——
## 给玩家留一个没人抢的颜色，一眼就能找到自己。
const COL_DOT := Color(0.910, 0.659, 0.361)          # KEY 232,168,92
const COL_CONE := Color(0.910, 0.659, 0.361, 0.22)
const COL_EDGE := Color(0.910, 0.659, 0.361, 0.55)

var _cam: Node = null            # floor2_player.gd 那个 Camera2D
var _room := -1                  # 当前房号；-1 = 还没进过任何一间
var _base := 0.0                 # 这间屋的朝向零点，= -heading
var _fov := 90.0
## 起手给 INF，保证第一帧一定会算一次朝向。给 0.0 的话，玩家正好停在
## 图上 0 度时第一帧会被判成「没变」，三角就一直保持编辑器里那个角度。
var _yaw := INF
var _arrows: Node = null         # bg/arrow_group，可能没有（别的楼层复用时）
var _gate: Node = null           # f2_player/gate（门禁 + 弹框），可能没有

## 一间屋一行，key 就是房号。**电梯不在表里** —— 2F 的电梯是 start.tscn 里
## 那台真 3D 轿厢，不是全景，没有「在地图上站着」这回事。
##
## · `locations`       在地图图片里的位置。父节点 `map` 铺的是 map_2f.png，
##                     Sprite2D 居中，所以 = 屋心像素 - 半张图 (460,280)。
## · `basic_rotations` 这间屋的**朝向零点**，等于 `-heading`（见文件头）。
##                     全景是转过角度渲的，不补这个数三角就指错。
## · `anime`           这间屋的画面。**现在先占位一张普通全景 PNG**；以后换成
##                     动态房间（视频 / 序列帧）只改这一个字段，表结构不动。
##
## 除 0 号外的数都是 doors.json 导出来的（那份是渲染时实测的），不是手敲的。
## 改完让 `_audit()` 跑一遍别报警。
var self_location = {
	0: {  # lobby 前台 / 电梯厅
		locations = Vector2(-8.696, -151.553),
		basic_rotations = 136.61,
		anime = "res://2d/f2/lobby.png",
		code = "02",
		name_key = "F2_N02",
		arrows = "lobby_01",
		go_next = {
			"go_to_elvt": -1,   # 电梯
			"go_02": 1,  # 中央路口
		},
	},
	1: {  # hub   中央路口
		locations = Vector2(-6.7, 28.1),
		basic_rotations = 103.97,
		anime = "res://2d/f2/hub.png",
		code = "03",
		name_key = "F2_N03",
		arrows = "hub_02",
		go_next = {
			"go_01": 0,  # 前台 / 电梯厅
			"go_06": 5,  # 走廊 西
			"go_10": 9,  # 走廊 东
			"go_03": 2,  # 休息室
		},
	},
	2: {  # rest  休息室
		locations = Vector2(-6.7, 193.7),
		basic_rotations = 0.0,
		anime = "res://2d/f2/rest.png",
		code = "04",
		name_key = "F2_N04",
		arrows = "rest_03",
		go_next = {
			"go_02": 1,  # 中央路口
		},
	},
	3: {  # offw  集团员工办公室 西
		locations = Vector2(-279.2, 0.5),
		basic_rotations = -123.12,
		anime = "res://2d/f2/offw.png",
		code = "05",
		name_key = "F2_N05",
		arrows = "offw_04",
		go_next = {
			"go_06": 5,  # 走廊 西
			"go_05": 4,  # 经理办公室
		},
	},
	4: {  # mgr   经理办公室
		locations = Vector2(-98.7, 0.5),
		basic_rotations = 132.6,
		anime = "res://2d/f2/mgr.png",
		code = "06",
		name_key = "F2_N06",
		arrows = "mgr_05",
		## **要经理权限才进得去**（用户令 2026-09-01）。
		##
		## 规矩只写在这儿一处：`room_gate.can_enter()` 读它判能不能过，
		## `_label()` 读它把进不去的箭头染红。判权限走 `PlayersData.has_rank()`
		## 那个唯一入口（>= 比较），所以老板也进得去。
		need_rank = PDATA.Rank.MANAGER,
		go_next = {
			"go_06": 5,  # 走廊 西
			"go_04": 3,  # 集团员工办公室
		},
	},
	5: {  # corw  走廊 西
		locations = Vector2(-186, 108.6),
		basic_rotations = -1.39,
		anime = "res://2d/f2/corw.png",
		code = "07",
		name_key = "F2_N07",
		arrows = "corw_06",
		go_next = {
			"go_02": 1,  # 中央路口
			"go_04": 3,  # 集团员工办公室（关着的门）
			"go_05": 4,  # 经理办公室（关着的门）
			"go_07": 6,  # 西楼梯厅
		},
	},
	6: {  # stw   西楼梯厅 新增
		locations = Vector2(-366.6, 133.9),
		basic_rotations = -58.57,
		anime = "res://2d/f2/stw.png",
		code = "08",
		name_key = "F2_N08",
		arrows = "stw_07",
		go_next = {
			"go_06": 5,  # 走廊 西（关着的门）
		},
	},
	7: {  # fix   楼层维修室
		locations = Vector2(88.8, 0.5),
		basic_rotations = -133.08,
		anime = "res://2d/f2/fix.png",
		code = "09",
		name_key = "F2_N09",
		arrows = "fix_08",
		## **点了这扇门就问一句**（用户令 2026-09-01）：要不要做例行维修。
		## 答"是"淡黑换到 `scene`，答"否"留在原地 —— **人不会走进这间屋**。
		##
		## 所以维修室在玩法上不是"一间全景屋"，是**一道通往另一个场景的门**。
		## 下面 locations / basic_rotations / anime / go_next 那几项现在没人读了，
		## 留着是为了随时能改回"先站进来再问"（把 walk.gd 里的 `_ask` 挪回
		## `_go` 的收尾即可），也为了 `_audit()` 那几条图论自检还能查这一格。
		##
		## 四个 key 是标题 / 正文 / 两颗按钮的文案，界面在 `room_gate.gd`。
		ask = {
			title = "F2_ASK_FIX_T",
			body = "F2_ASK_FIX_B",
			yes = "F2_ASK_YES",
			no = "F2_ASK_NO",
			scene = "res://floor_scene/fix_room.tscn",
		},
		go_next = {
			"go_10": 9,  # 走廊 东
			"go_09": 8,  # 集团员工办公室
		},
	},
	8: {  # offe  集团员工办公室 东
		locations = Vector2(231.4, 0.5),
		basic_rotations = 135.8,
		anime = "res://2d/f2/offe.png",
		code = "10",
		name_key = "F2_N10",
		arrows = "offe_09",
		go_next = {
			"go_10": 9,  # 走廊 东
			"go_08": 7,  # 楼层维修室
		},
	},
	9: {  # core  走廊 东
		locations = Vector2(176.2, 108.6),
		basic_rotations = 1.35,
		anime = "res://2d/f2/core.png",
		code = "11",
		name_key = "F2_N11",
		arrows = "core_10",
		go_next = {
			"go_02": 1,  # 中央路口
			"go_08": 7,  # 楼层维修室（关着的门）
			"go_09": 8,  # 集团员工办公室
			"go_11": 10,  # 东楼梯厅
		},
	},
	10: {  # ste   东楼梯厅 新增
		locations = Vector2(360.2, 133.9),
		basic_rotations = 58.57,
		anime = "res://2d/f2/ste.png",
		code = "12",
		name_key = "F2_N12",
		arrows = "ste_11",
		go_next = {
			"go_10": 9,  # 走廊 东
		},
	},
}


func _ready() -> void:
	# 相机是祖先：players_location <- map <- phone <- f2_player
	_cam = _find_cam()
	if _cam == null:
		push_error("player_marker: 往上找不到带 floor2_player.gd 的 Camera2D")
		set_process(false)
		return
	# 箭头组挂在 bg 底下（跟着全景一起缩放平移，才能钉在门上）
	_arrows = _cam.get_parent().get_node_or_null(^"bg/arrow_group")
	if _arrows == null:
		push_warning("player_marker: 没有 bg/arrow_group，这一层没有走位箭头")
	# 门禁挂在相机底下。**问它、不自己算** —— "够不够权限"这条规矩只该有一处，
	# 这边再写一遍 has_rank 比较，改规则时必定漏掉一边，而漏掉的表现是
	# "箭头是红的但点进去了"或者反过来，最难自圆其说。
	_gate = _cam.get_node_or_null(^"gate")
	if _gate == null:
		push_warning("player_marker: 没有 f2_player/gate，权限门禁不生效")
	_enter(int(_cam.get_meta(META_KEY, 0)))
	I18n.locale_changed.connect(_on_locale)
	_audit()
	set_process(true)


## 往上爬找那台看图相机。**不写死 `../../..`** —— 场景层级是手摆的，
## 以后在中间插一层容器（比如给手机加个倾斜的父节点）路径就断了，
## 而且断得很安静：get_node 返回 null，标记不动，看着像忘了写。
func _find_cam() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n is Camera2D and n.has_method("current_yaw"):
			return n
		n = n.get_parent()
	return null


## 进一间屋：摆过去，记下这间屋的朝向零点。
##
## **房号查不到就原地不动**，不猜也不归零 —— 猜错的表现是「点跑到别的屋里」，
## 看着像坐标算错了，比不动难查得多。
func _enter(i: int) -> void:
	# 先记下房号：查不到会 return，不先记就会每帧重报一次错
	_room = i
	if not self_location.has(i):
		push_error("player_marker: 表里没有 %d 号屋（self_location 只有 %d 间），点留在原地"
				% [i, self_location.size()])
		return
	var r: Dictionary = self_location[i]
	position = r["locations"]
	_base = float(r["basic_rotations"])
	_sync_arrows(r)
	_sync_here(r)
	print("[marker] 进 %d 号  %s  局部 (%.0f,%.0f)  朝向零点 %+.2f°  %d 扇门"
			% [i, String(r["anime"]).get_file(), position.x, position.y, _base,
			   (r.get("go_next", {}) as Dictionary).size()])


## 只让当前这间屋的箭头露出来，别的全收起来。
##
## **全收再开一组**，不是"关上一组开下一组" —— 后者在房号跳变（读档、作弊
## 跳房间）时会留下上一间的箭头挂在画面上，而且那个箭头还是能点的。
func _sync_arrows(r: Dictionary) -> void:
	if _arrows == null:
		return
	var want := String(r.get("arrows", ""))
	for g: Node in _arrows.get_children():
		if g is CanvasItem:
			(g as CanvasItem).visible = (g.name == want)
	if want == "":
		return
	var grp := _arrows.get_node_or_null(NodePath(want)) as Node
	if grp == null:
		push_error("player_marker: 场景里没有箭头组 %s（%d 号屋）" % [want, _room])
		return
	var gn: Dictionary = r.get("go_next", {})
	for a: Node in grp.get_children():
		_label(a, int(gn.get(a.name, ELE_DEST)))


## 箭头底下那行字。**只填文案和字体，版面不碰** —— Label 的框是
## gen_f2_arrows.py 写进场景的，那是版面，归生成器管。
func _label(arrow: Node, dest: int) -> void:
	var lb := arrow.get_node_or_null(^"Label") as Label
	if lb == null:
		return
	# 手动 tr()，别让引擎再自动翻一遍 —— 否则切语言那一下引擎会拿**已经翻好的
	# 中文**再去查一次表，查不到就原样留着。同 note.gd / phone.gd。
	lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 框是生成器写进场景的（版面归它管），这里只保证**居中对齐** ——
	# 不设的话默认左上角对齐，框占满牌子宽度时字会贴到左边去。
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# **不走 I18n.ui_font()**：那个会在英文下给 term5x7，而 term5x7 只有 56
	# 这一档能用，门牌放不下。理由见 ARROW_FONT 的说明。
	var f: Font = load(ARROW_FONT)
	if f:
		lb.add_theme_font_override("font", f)
	lb.add_theme_font_size_override("font_size", ARROW_FONT_SIZE)
	# **不换行**：门牌一行读起来才像门牌。名字都压在 11 个字母以内
	# （见 ARROW_FONT_SIZE），最挤的空隙也够；宽出牌子那点由居中对齐
	# 两边匀着溢出，压在房间画面上照样看得清。
	lb.autowrap_mode = TextServer.AUTOWRAP_OFF
	# 进不去的门**在点之前**就该看得出来 —— 点了才知道等于让玩家白跑一趟。
	var lock := _locked(dest)
	(arrow as CanvasItem).self_modulate = COL_LOCK_ARROW if lock else Color.WHITE
	lb.add_theme_color_override("font_color", COL_LOCK_TEXT if lock else COL_INK)
	if not SHOW_DEST_NAME:
		lb.text = _dest_code(dest)
		return
	var who := tr(_dest_key(dest))
	if not SHOW_GO_PREFIX:
		lb.text = who
		return
	# **不能直接 `tr(GO_KEY) % ...`**：翻译没导入时 tr() 原样吐出 key，
	# 而 "F2_GO" 里没有 %s，取模会直接抛 "not all arguments converted"，
	# 一个箭头崩掉整个 _enter。缺翻译只该少几个字，不该让房间进不去。
	var fmt := tr(GO_KEY)
	lb.text = (fmt % who) if fmt.contains("%s") else who


## 这个去向现在进不进得去。**转给 `room_gate.can_enter()`** —— 规矩在那儿，
## 这边只负责画。没有 gate 节点（别的楼层复用）时一律当成能进：
## 门禁不生效的时候不该顺手把箭头全染红。
func _locked(dest: int) -> bool:
	if _gate == null or dest == ELE_DEST or not self_location.has(dest):
		return false
	return not bool(_gate.call("can_enter", self_location[dest]))


## 某个去向该显示哪个名字。电梯是特例：它不在表里，只有 key。
func _dest_key(dest: int) -> String:
	if dest == ELE_DEST or not self_location.has(dest):
		return ELE_KEY
	return String((self_location[dest] as Dictionary).get("name_key", ELE_KEY))


## 某个去向在手机地图上印的编号。**数字不翻译**（没有语言之分），
## 所以这个不走 tr()。
func _dest_code(dest: int) -> String:
	if dest == ELE_DEST or not self_location.has(dest):
		return ELE_CODE
	return String((self_location[dest] as Dictionary).get("code", ELE_CODE))


func _on_locale(_code: String) -> void:
	if self_location.has(_room):
		_sync_arrows(self_location[_room])
		_sync_here(self_location[_room])


## 告诉地图「现在在哪间屋」，那行大字由 map_labels.gd 出。
##
## **不在这儿建 Label**。本节点是 `map` 的子节点，而 `_ready` 跑的时候
## map 正忙着安置自己的孩子 —— 这时候往 map 上 add_child 会被引擎挡回来：
##     "Parent node is busy setting up children, add_child() failed"
## 而且只在开局那一次失败，后面切语言再调就成功了，所以表现是
## **"第一次进屋没有那行字，切一次语言就出来了"**，极难往这上面想。
##
## 交给 map 自己建就没这个问题：节点给自己加孩子任何时候都合法。
func _sync_here(r: Dictionary) -> void:
	var mp := get_parent()
	if mp != null and mp.has_method(&"set_here"):
		mp.call("set_here", String(r.get("name_key", "")))


## 拿 doors.json 复核这张表 —— **只报警，不改数**。
##
## 表是手能改的，doors.json 是渲染时实测导出来的。两边一旦对不上，点就会在
## 错的位置、或者三角指错方向 —— 这两种错**画面上都很正常**，不报出来能一直
## 错下去。所以宁可开局多打几行字。
##
## 顺带查一件更容易犯的错：**bg 挂的图跟房号对不对得上**。这俩在两个地方填
## （场景里换贴图 / metadata 改数字），改一个忘一个，结果就是「人在走廊、
## 点画在前台」。
func _audit() -> void:
	var meta := _read_meta()
	if meta.is_empty():
		return
	var rooms: Dictionary = meta.get("rooms", {})
	var m: Dictionary = meta.get("map", {})
	var half := Vector2(float(m.get("w", 920)), float(m.get("h", 560))) * 0.5
	var bad := 0
	for i: int in self_location:
		var r: Dictionary = self_location[i]
		var rid := String(r["anime"]).get_file().get_basename()
		if not rooms.has(rid):
			push_warning("player_marker: %d 号的 anime 指向 %s，doors.json 里没这间屋"
					% [i, rid])
			bad += 1
			continue
		var g: Dictionary = rooms[rid]
		var mp: Array = g.get("map_px", [])
		if mp.size() != 2:
			continue
		var dp: float = (r["locations"] as Vector2).distance_to(
				Vector2(float(mp[0]), float(mp[1])) - half)
		# 差角要绕一圈归一化：+179 和 -179 只差 2 度，直接相减是 358
		var dr: float = absf(wrapf(
				float(r["basic_rotations"]) + float(g["heading"]), -180.0, 180.0))
		if dp > DRIFT_PX or dr > 0.5:
			push_warning("player_marker: %d 号(%s) 跟 doors.json 对不上 —— 位置差 %.1f px、朝向差 %.2f°"
					% [i, rid, dp, dr])
			bad += 1
	print("[marker] 复核 %d 间屋：%s" % [self_location.size(),
			"全部跟 doors.json 一致" if bad == 0 else "%d 间对不上（见上面警告）" % bad])
	_audit_rules()
	_audit_graph()

	# bg 挂的图跟房号对不对得上
	var bg := _cam.get_parent().get_node_or_null(^"bg") as Sprite2D
	if bg == null or bg.texture == null or not self_location.has(_room):
		return
	var shown := bg.texture.resource_path.get_file().get_basename()
	var want := String(self_location[_room]["anime"]).get_file().get_basename()
	if shown != want:
		push_warning("player_marker: 房号 %d 是 %s，可 bg 挂的是 %s —— 点会画在另一间屋里"
				% [_room, want, shown])


## 查 `need_rank` / `ask` 两条规矩本身写没写对。
##
## 这两样错了**开局一点征兆都没有** —— 权限档位写越界，判出来是"谁都进不去"；
## `ask.scene` 路径打错一个字母，要等玩家真的点了"开始"才发现换不过去，
## 而那时候画面已经黑了，看着像卡死。所以宁可开局报出来。
func _audit_rules() -> void:
	for i: int in self_location:
		var r: Dictionary = self_location[i]
		if r.has("need_rank"):
			var need := int(r["need_rank"])
			if need < PDATA.Rank.INTERN or need > PDATA.Rank.BOSS:
				push_warning("player_marker: %d 号的 need_rank=%d 不是合法档位（0..%d）"
						% [i, need, PDATA.Rank.BOSS])
		if not r.has("ask"):
			continue
		var a: Dictionary = r["ask"]
		var sc := String(a.get("scene", ""))
		if sc.is_empty():
			push_warning("player_marker: %d 号有 ask 但没写 scene，答『是』之后没地方去" % i)
		elif not ResourceLoader.exists(sc):
			push_warning("player_marker: %d 号 ask.scene 指向 %s，这个场景不存在" % [i, sc])
		for k: String in ["title", "body", "yes", "no"]:
			if String(a.get(k, "")).is_empty():
				push_warning("player_marker: %d 号 ask 缺 %s，弹框上会空一块" % [i, k])


## 图论自检 —— 跟 `gen_f2_arrows.check()` 同样那几条，但查的是**运行时的表 +
## 真实的场景节点**。生成器只能保证它自己写出来的那一版对；表是手能改的，
## 场景里的节点也是手能删的，两边错开了只有这里能发现。
##
## 五条，全是「画面上看不出来」的错：
##   1. 去向的房号在不在表里     -> 点了跳到不存在的屋，下一帧整个标记崩
##   2. 表里的箭头名场景里有没有 -> 那扇门点不动，看着像忘了做
##   3. 场景里的箭头表里有没有   -> 箭头亮着但点了没反应
##   4. 边对不对称               -> 走进去出不来
##   5. 有没有走不到的孤岛       -> 那间屋做了也进不去
func _audit_graph() -> void:
	var bad := 0
	var edges := {}                       # "a>b" -> true
	for i: int in self_location:
		var r: Dictionary = self_location[i]
		var gn: Dictionary = r.get("go_next", {})
		# 1. 去向必须存在
		for nm: String in gn:
			var dest: int = int(gn[nm])
			if dest != ELE_DEST and not self_location.has(dest):
				push_warning("player_marker: %d 号的 %s 指向 %d 号，表里没这间屋"
						% [i, nm, dest])
				bad += 1
			elif dest != ELE_DEST:
				edges["%d>%d" % [i, dest]] = true
		# 2/3. 表和场景两边的箭头名必须一一对上
		if _arrows == null:
			continue
		var grp := _arrows.get_node_or_null(NodePath(String(r.get("arrows", "")))) as Node
		if grp == null:
			push_warning("player_marker: %d 号的箭头组 %s 场景里没有"
					% [i, r.get("arrows", "")])
			bad += 1
			continue
		var have := {}
		for a: Node in grp.get_children():
			have[a.name] = true
			if not gn.has(a.name):
				push_warning("player_marker: 场景里 %s/%s 这个箭头，表里没写去哪 —— 点了不会有反应"
						% [grp.name, a.name])
				bad += 1
		for nm2: String in gn:
			if not have.has(nm2):
				push_warning("player_marker: %d 号表里有 %s，场景里没这个箭头 —— 那扇门点不动"
						% [i, nm2])
				bad += 1
	# 4. 边对称
	for e: String in edges:
		var ab := e.split(">")
		var back := "%s>%s" % [ab[1], ab[0]]
		if not edges.has(back):
			push_warning("player_marker: 单向边 %s 号 -> %s 号，走进去出不来" % [ab[0], ab[1]])
			bad += 1
	# 5. 从 0 号能不能走到全部
	var seen := {0: true}
	var stack: Array[int] = [0]
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		if not self_location.has(cur):
			continue
		for nm3: String in (self_location[cur] as Dictionary).get("go_next", {}):
			var nb: int = int((self_location[cur] as Dictionary)["go_next"][nm3])
			if nb != ELE_DEST and not seen.has(nb):
				seen[nb] = true
				stack.push_back(nb)
	var miss: Array[int] = []
	for i2: int in self_location:
		if not seen.has(i2):
			miss.append(i2)
	if not miss.is_empty():
		push_warning("player_marker: 从 0 号走不到这几间：%s" % str(miss))
		bad += 1
	print("[marker] 图：%d 间屋 / %d 条边 / %s"
			% [self_location.size(), edges.size(),
			   "对称连通，箭头对得上" if bad == 0 else "%d 处有问题（见上面警告）" % bad])


func _read_meta() -> Dictionary:
	if not FileAccess.file_exists(META):
		push_error("player_marker: 没有 %s，先跑 art/script/export_f2_meta.py" % META)
		return {}
	var f := FileAccess.open(META, FileAccess.READ)
	var j := JSON.new()
	if f == null or j.parse(f.get_as_text()) != OK or not (j.data is Dictionary):
		push_error("player_marker: %s 读不出来" % META)
		return {}
	return j.data


func _process(_dt: float) -> void:
	var i: int = int(_cam.get_meta(META_KEY, _room))
	var yaw: float = _cam.call("current_yaw")
	var fov: float = _cam.call("screen_fov")
	# 只在真的变了才重画。`_draw` 每帧跑一遍不贵，但 queue_redraw 会让整个
	# CanvasItem 重新提交，鼠标不动的时候没必要。
	#
	# **房号也得参与判断**：换屋时朝向零点变了，哪怕视角一动没动三角也要重算 ——
	# 只比 yaw 的话，玩家不碰鼠标走进新屋，三角还指着上一间屋的北。
	if i == _room and is_equal_approx(yaw, _yaw) and is_equal_approx(fov, _fov):
		return
	if i != _room:
		_enter(i)
	_yaw = yaw
	_fov = fov
	# 图上角度 + 朝向零点(-heading) = 世界方位，直接当顺时针旋转用（见文件头）
	rotation = deg_to_rad(_base + yaw)
	queue_redraw()


## 局部坐标里**三角朝上**（-Y）。旋转交给 `rotation`，这里只管形状。
func _draw() -> void:
	var half := deg_to_rad(minf(_fov, CONE_MAX_DEG) * 0.5)
	# 扇形用折线逼近：11 段够圆了，再多在这个尺寸下看不出来
	var pts := PackedVector2Array([Vector2.ZERO])
	for i in 12:
		var a := -half + half * 2.0 * i / 11.0
		# a=0 朝上：(sin, -cos)
		pts.append(Vector2(sin(a), -cos(a)) * CONE_LEN)
	draw_colored_polygon(pts, COL_CONE)
	# 两条边缘线 + 一段弧，把扇形的边界描出来 —— 纯半透明色块在
	# 深色地图上边界很糊，描一下才看得出"视野到这儿为止"
	draw_polyline(pts.slice(1), COL_EDGE, 1.5)
	draw_line(Vector2.ZERO, pts[1], COL_EDGE, 1.5)
	draw_line(Vector2.ZERO, pts[pts.size() - 1], COL_EDGE, 1.5)
	# 点画在最后，盖在扇形顶上
	draw_circle(Vector2.ZERO, DOT_R, COL_DOT)
