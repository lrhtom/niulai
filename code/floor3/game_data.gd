extends Control

## 训练第一段：**数据准备与处理**（用户令 2026-09-03）
##
## ## 玩法（用户令 2026-09-03 二次调整）
##
##   1. 点「数据收集」—— **一个大方框里**冒出 3-5 张牌，
##      位置随机、样式随机（底板颜色 / 大小 / 倾角都随机），
##      **其中至少一半是还没收满的那几类**（用户令 2026-09-03）
##   2. 把牌**拖**进下面对应的分类框
##   3. **大方框清空之前收集按钮是灰的** —— 这一批处理完才能收下一批
##   4. 每个分类收满 4 张 -> 点「完成分词」-> 这一段标记已完成
##
## ## 「清空才能再收」把 × 变成了必需品
##
## 某一类收满 4 张之后，同类的牌就哪儿也去不了。而收集要等大框清空 ——
## 这些废牌不丢掉就永远收不到下一批，局面直接死在那儿。
## 所以左上角那个 × 是**规则的一部分**，不是顺手加的装饰。
##
## ## 为什么要保底发"还缺的那几类"
##
## 用户令 2026-09-03：「数据收集每次给的卡至少一半是玩具任务里面缺少的卡」。
##
## 纯随机的话末期会**卡死在概率上**：只剩一类没收满时，一批 4 张里平均只有
## 0.8 张有用，剩下的全是废牌 —— 而废牌又必须一张张点掉才能再收集
## （见上一节），于是最后一格要磨很久。这跟难度无关，纯粹是浪费时间。
##
## 所以每批**前一半从"还缺的类"里发**（打乱之后按顺序取，尽量摊开到不同类），
## 后一半照旧全随机。全收满之后没有"缺的类"，退回全随机。
##
## ## 为什么位置要做**不重叠**的随机
##
## 纯随机撒会叠成一摞，压在下面的牌点不着也拖不动 —— 那不是难度，是坏了。
## 落点用拒绝采样：随机试 SPOT_TRIES 次，挑离已有牌最远的那个。
##
## ## 为什么用引擎的拖放
##
## 见 mon_card.gd 的说明：判定归引擎管，框一挪就不会跟画面对不上。
##
## ## 牌是运行时建的，但**牌上没有字**
##
## 工程的死命令是「界面文字一律 Label + 双语」（memory/ui-text-label-i18n）。
## 牌上只有玩具头像和一个 ×，一个字都没有；分类框的名字是场景里写死的 Label，
## 走 `CN_*` 那几个已有的 key。所以运行时建节点不违规。

signal finished

## 五个玩具。**key 是贴图名，显示名走已有的 CN_* key** —— 别新造名字，
## 自定义夜那一页已经把这五只的译名定死了（code/custom_night.gd 的 ROWS）。
const TOYS := ["niulai", "cats", "wolf", "cow", "snack"]
const TOY_KEY := ["CN_NIULAI", "CN_LEOPARD", "CN_WOLF", "CN_LIULAI_MA", "CN_SNAKE"]
const PORTRAIT := "res://2d/ui/portrait/%s.png"

## 每类要收几张。
const NEED := 4
## 一次「数据收集」给几张。用户令 2026-09-03「收集一次给 3-5 张」——
## 所以是**先掷张数再撒**，不是每个位置各掷一次概率（第一版那样最少可能一张都没有，
## 而现在收集要等大框清空才能再按，空转一次就是纯粹的卡壳）。
const BATCH_MIN := 3
const BATCH_MAX := 5
## 牌画多大（正方，屏幕像素）。**每张自己随机** —— 这是"样式随机"的一部分。
## 头像原图 180，200 往上才在 2560 宽的屏上看得清。
const CARD_MIN := 200.0
const CARD_MAX := 272.0
## 随机倾角（度）。再大就会读成"牌掉地上了"，而且转出框外。
const TILT := 10.0
## 落点拒绝采样：试几次、彼此至少隔多远。
const SPOT_TRIES := 24
const SPOT_GAP := 250.0
const X_PX := 62.0                ## 左上角那个 × 的边长
## 底板可选的几种色。**都压得很暗**：头像本身是浅色的，底板一亮就把它盖过去。
const PLATES := [
	Color(0.10, 0.18, 0.21, 0.95),
	Color(0.20, 0.14, 0.10, 0.95),
	Color(0.13, 0.11, 0.21, 0.95),
	Color(0.09, 0.20, 0.15, 0.95),
	Color(0.21, 0.10, 0.13, 0.95),
]

const C_KEY := Color(0.910, 0.659, 0.361)
const C_BODY := Color(0.588, 0.804, 0.824)
const C_DIM := Color(0.290, 0.408, 0.431)
const C_WARN := Color(0.847, 0.243, 0.227)
const C_OK := Color(0.541, 0.804, 0.541)

const CARD_SCRIPT := preload("res://code/floor3/mon_card.gd")
const BIN_SCRIPT := preload("res://code/floor3/mon_bin.gd")
const X_TEX := preload("res://2d/f3/card_x.png")

## 牌全撒在这一个大方框里（用户令 2026-09-03）。
## 它的子节点**只有牌** —— 底板是它的兄弟节点，不是子节点，
## 因为 `board.get_child_count() == 0` 就是"这一批处理完了"的判据。
@onready var board: Control = $board
@onready var bins: Control = $bins
@onready var btn_collect: BaseButton = $collect
@onready var btn_finish: BaseButton = $finish

var _count := {}                  ## 玩具 key -> 已收几张
var _tex := {}                    ## 玩具 key -> 头像贴图
var _done := false


func _ready() -> void:
	for t in TOYS:
		_count[t] = 0
		_tex[t] = load(PORTRAIT % t)
	for i in TOYS.size():
		var b := bins.get_node_or_null(NodePath("b%d" % i)) as Control
		if b == null:
			push_warning("game_data: 场景里缺 bins/b%d" % i)
			continue
		if b.get_script() == null:
			b.set_script(BIN_SCRIPT)
		b.set("kind", TOYS[i])
		b.set("host", self)
		var ic := b.get_node_or_null(^"icon") as TextureRect
		if ic:
			ic.texture = _tex[TOYS[i]]
	btn_collect.pressed.connect(collect)
	btn_finish.pressed.connect(_finish)
	I18n.locale_changed.connect(_sync)
	_sync("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_sync):
		I18n.locale_changed.disconnect(_sync)


func is_done() -> bool:
	return _done


func need() -> int:
	return NEED


func open() -> void:
	visible = true
	_sync("")


func close() -> void:
	visible = false


# ------------------------------------------------------------------ 收集
## 大方框空着才收得了（用户令）。
func can_collect() -> bool:
	return not _done and board != null and board.get_child_count() == 0


## 还差哪几类（一类都还没收满就算缺）。
func missing() -> Array[String]:
	var out: Array[String] = []
	for t in TOYS:
		if int(_count[t]) < NEED:
			out.append(t)
	return out


## 撒一批：3-5 张。**前一半保底是还缺的类**（理由见文件头）。
func collect() -> void:
	if not can_collect():
		return
	_beep("tap")
	var n := randi_range(BATCH_MIN, BATCH_MAX)
	var need := missing()
	need.shuffle()
	# 向上取整：3 张也要保底 2 张有用的，宁可多给不少给
	var must: int = int(ceil(float(n) / 2.0))
	var made := 0
	for i in n:
		var kind := ""
		if i < must and not need.is_empty():
			# 按打乱后的顺序取，取完再绕回来 —— 这样尽量摊开到不同的类，
			# 而不是一批里全是同一类（随机抽会那样）
			kind = need[i % need.size()]
		else:
			kind = TOYS[randi() % TOYS.size()]
		_make_card(kind)
		made += 1
	print("[game_data] 收集：撒了 %d 张（保底 %d 张来自还缺的 %s）"
			% [made, mini(must, need.size() * 99 if need.size() else 0),
			need])
	_sync("")


## 挑一个落点。拒绝采样：随机试几次，够远就用；一直挤就取"离最近的牌最远"的那个。
## **不能纯随机** —— 叠成一摞的话下面那张点不着也拖不动。
func _spot(sz: float) -> Vector2:
	var lim := board.size - Vector2(sz, sz)
	lim.x = maxf(lim.x, 0.0)
	lim.y = maxf(lim.y, 0.0)
	var best := Vector2.ZERO
	var best_d := -1.0
	for _t in SPOT_TRIES:
		var p := Vector2(randf() * lim.x, randf() * lim.y)
		var d := 1.0e9
		for c in board.get_children():
			var o := c as Control
			if o:
				d = minf(d, (o.position + o.size * 0.5
						- (p + Vector2(sz, sz) * 0.5)).length())
		if d >= SPOT_GAP:
			return p
		if d > best_d:
			best_d = d
			best = p
	return best


func _make_card(kind: String) -> void:
	# 样式随机：大小、倾角、底板颜色各掷一次
	var sz := randf_range(CARD_MIN, CARD_MAX)
	var c := Control.new()
	c.set_script(CARD_SCRIPT)
	c.size = Vector2(sz, sz)
	c.position = _spot(sz)
	c.pivot_offset = c.size * 0.5          # 绕自己中心转，不绕左上角
	c.rotation_degrees = randf_range(-TILT, TILT)
	# STOP：IGNORE 的 Control 拿不到 `_get_drag_data`，拖不动而且不报错。
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.set("kind", kind)
	c.set("tex", _tex[kind])
	c.set("host", self)
	board.add_child(c)

	var bg := ColorRect.new()
	bg.color = PLATES[randi() % PLATES.size()]
	bg.size = c.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bg)

	var img := TextureRect.new()
	img.texture = _tex[kind]
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_SCALE
	img.position = Vector2(14, 14)
	img.size = c.size - Vector2(28, 28)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(img)

	var x := TextureButton.new()
	x.texture_normal = X_TEX
	x.ignore_texture_size = true
	x.stretch_mode = TextureButton.STRETCH_SCALE
	x.size = Vector2(X_PX, X_PX)
	x.position = Vector2(-X_PX * 0.35, -X_PX * 0.35)   # 咬在牌的左上角外沿
	x.focus_mode = Control.FOCUS_NONE
	# 挂在牌**里面**：牌一动 × 跟着动；而且它排在最后 = 画在最上面 =
	# 先拿到点击，所以点 × 不会误触发拖拽。
	c.add_child(x)
	x.pressed.connect(c.discard)


## 丢掉一张（× 按钮走这儿）。
func drop_card(card: Node) -> void:
	_beep("tap")
	_kill(card)
	_sync("")


## 声音走监控那块屏（mon_pages.beep）—— 配法和理由都写在那边
func _beep(kind: String) -> void:
	var p := get_parent()
	if p and p.has_method(&"beep"):
		p.call("beep", kind)


## 让一张牌立刻离场。
##
## **只 queue_free 是不够的**：它要等这一帧结束才真的删，在那之前
## `槽位.get_child_count()` 还算它一个 —— 同一帧里再点「数据收集」，
## 那个槽位就仍然被判成"有牌"，补不进新的。先 remove_child 摘掉父子关系，
## 槽位当场就空了。
func _kill(card: Variant) -> void:
	if card == null or not is_instance_valid(card):
		return
	var n := card as Node
	if n.get_parent():
		n.get_parent().remove_child(n)
	n.queue_free()


## 分类框收下一张。
func accept(card: Variant, kind: String) -> void:
	if _done or card == null or not is_instance_valid(card):
		return
	if _count.get(kind, 0) >= NEED:
		return
	_count[kind] = int(_count[kind]) + 1
	_beep("tap")
	_kill(card)
	print("[game_data] %s -> %d/%d" % [kind, _count[kind], NEED])
	_sync("")


func bin_count(kind: String) -> int:
	return int(_count.get(kind, 0))


func all_full() -> bool:
	for t in TOYS:
		if int(_count[t]) < NEED:
			return false
	return true


func _finish() -> void:
	if _done or not all_full():
		return
	_done = true
	print("[game_data] 分词完成")
	_sync("")
	finished.emit()


# ------------------------------------------------------------------ 界面
func _sync(_code: String = "") -> void:
	_skin($title as Label, tr("GD_T"), 34, C_KEY)
	# 提示走**正文色和正文档**，不是暗青 24 ——
	# 暗青压在这块深灰屏上左半边几乎读不出来（截图量过）。
	_skin($hint as Label, tr("GD_HINT"), 26, C_BODY)
	_skin(btn_collect.get_node_or_null(^"cap") as Label, tr("GD_COLLECT"), 26, C_KEY)
	_skin(btn_finish.get_node_or_null(^"cap") as Label, tr("GD_FINISH"), 26, C_KEY)
	_skin($back/cap as Label, tr("WM_G_BACK"), 26, C_KEY)
	for i in TOYS.size():
		var b := bins.get_node_or_null(NodePath("b%d" % i)) as Control
		if b == null:
			continue
		var n := int(_count[TOYS[i]])
		_skin(b.get_node_or_null(^"nm") as Label, tr(TOY_KEY[i]), 26, C_BODY)
		_skin(b.get_node_or_null(^"cnt") as Label, "%d / %d" % [n, NEED], 30,
				C_OK if n >= NEED else C_KEY)
	var ok := all_full()
	btn_finish.disabled = not ok or _done
	btn_finish.modulate = Color(1, 1, 1, 1.0 if ok else 0.45)
	# 收集按钮：大框里还有牌就是灰的（用户令「只有大方框没有卡片才能继续收集」）
	var cc := can_collect()
	btn_collect.disabled = not cc
	btn_collect.modulate = Color(1, 1, 1, 1.0 if cc else 0.45)
	_skin($msg as Label, tr("WM_G_DONE") if _done else
			("" if cc else tr("GD_BUSY")), 26, C_OK if _done else C_KEY)


func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
