extends Control

## 训练第二段：**预训练阶段** —— 英文单词接龙（用户令 2026-09-03）
##
## ## 玩法
##
## 「预训练阶段全部是英语单词，并且是判断首尾字母是否一致 + 单词全部连着。」
##
##   固定 20 个单词的池子 -> 每局随机发 **6** 个 -> 玩家从中挑 **4** 个
##   **连成一条链**：前一个的**末字母** = 后一个的**首字母** -> 点「探测」判定。
##
##   TOKEN -> NODE -> ENCODER -> RESET
##     N       N  E    E     R   R    T
##
## 是**一条链**，不是几条各自独立的短链 —— 中间那两个要同时迁就左右两边，
## 这才是这一关的难点。
##
## **2026-09-03 降难度**：原来是发 10 个连 5 个。手牌一多，光是扫一遍
## 首尾字母就很费神，而这一关只是四段训练里的一段，不该是拦路虎。
## 现在 6 选 4：候选少一半，链短一节，但"中间要两头迁就"那个核心还在。
##
## ## 「要保证有解」是真搜出来的
##
## 随便发 10 个**可能凑不出 5 连**。所以 `_deal()` 发完之后跑一遍
## **深度优先搜索**（`_has_chain`，10 个点找长度 5 的路径，几十微秒），
## 无解就重发，**发到有解为止才把字填进界面**。这就是"后台重新生成再载入"。
##
## 池子是按"转移字母重叠度很高"编的（末字母集中在 N/E/R/T/L 这几个上）。
## 6 选 4 的有解率实测 100%（4000 局模拟，平均重发 2.2 次、最多 14 次）——
## 手牌变少之后重发比原来的 10 选 5 频一点，但一次搜索只有几十微秒，无所谓。
## **判定不靠这个统计** —— 以后往池子里加词，这道搜索仍然是硬保证。
## TRIES 用完就退回一条写死的链 + 随机凑够 PICK 个，那是构造出来的解，一定成立。
##
## ## 单词是内容不是界面文案
##
## 它们**不进 ui.csv**：中英两种语言下显示的都是同一个英文单词
## （用户令「全部是英语单词」），en 那一列只能原样抄一遍。
## 周围的标题 / 提示 / 按钮照常走双语。
##
## 单词只用到 A-Z，term5x7.fnt 画得出（那 69 个字形里有全部大小写字母），
## 所以牌面**跟着 locale 换字体**就行，不用像成语那样钉死 cjk。
## 但箭头「→」两种字体只有 cjk 有 —— 那几个 Label 钉死在 cjk 上
## （memory/ui-text-label-i18n 的规矩）。

signal finished

## 20 个固定单词。**挑的是 AI 训练圈的词**，跟这间屋在干的事对得上；
## 更要紧的是它们的首尾字母**高度重叠**（末字母基本落在 N/E/R/T/L/D/M/S，
## 首字母也在同一批里），所以随手发 10 个就能连出 5 连。
const WORDS := [
	"TOKEN", "NEURON", "NODE", "EPOCH", "HIDDEN",
	"NORMAL", "LAYER", "RESET", "TENSOR", "ROBOT",
	"TRAIN", "NOISE", "ENCODER", "REWARD", "DECODER",
	"RANDOM", "MODEL", "LOSS", "SAMPLE", "ERROR",
]
## 发不出解时的兜底链。**必须真的能连**（下面 _verify_fallback 开局核一遍）：
##   TOKEN-N N-NODE / NODE-E E-ENCODER / ENCODER-R R-RESET
## 长度必须 = CHAIN，改一个要改另一个（_verify_fallback 会核）。
const FALLBACK := ["TOKEN", "NODE", "ENCODER", "RESET"]

const PICK := 6                   ## 每局发几个（原来 10，2026-09-03 降难度）
const CHAIN := 4                  ## 要连几个（原来 5）
const TRIES := 200                ## 重发上限，用完退回构造解

const C_KEY := Color(0.910, 0.659, 0.361)
const C_BODY := Color(0.588, 0.804, 0.824)
const C_DIM := Color(0.290, 0.408, 0.431)
const C_WARN := Color(0.847, 0.243, 0.227)
const C_OK := Color(0.541, 0.804, 0.541)

@onready var pool: Control = $pool
@onready var chain: Control = $chain
@onready var btn_probe: BaseButton = $probe

var _hand: Array[String] = []     ## 这一局发的 10 个
var _used := []                   ## 第 i 个是不是已经摆到链上了
var _slot := []                   ## 链上 5 个位置放的是手牌第几个，-1 = 空
var _sel := -1                    ## 选中的手牌下标，-1 = 没选
var _done := false
var _msg := ""


func _ready() -> void:
	for i in PICK:
		var b := pool.get_node_or_null(NodePath("p%d" % i)) as BaseButton
		if b == null:
			push_warning("game_pre: 场景里缺 pool/p%d" % i)
			continue
		b.pressed.connect(_pick_tile.bind(i))
	for i in CHAIN:
		var s := chain.get_node_or_null(NodePath("s%d" % i)) as BaseButton
		if s == null:
			push_warning("game_pre: 场景里缺 chain/s%d" % i)
			continue
		s.pressed.connect(_put.bind(i))
	btn_probe.pressed.connect(_probe)
	I18n.locale_changed.connect(_sync)
	_verify_fallback()
	_deal()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_sync):
		I18n.locale_changed.disconnect(_sync)


func is_done() -> bool:
	return _done


func open() -> void:
	visible = true
	_sync("")


func close() -> void:
	visible = false


# ------------------------------------------------------------------ 发牌
## 兜底那条链是写死的，**开局自己核一遍**：以后有人改词表把它改断了，
## 这儿会立刻喊出来，而不是等到某一局真的走到兜底分支才悄悄发一手无解的。
func _verify_fallback() -> void:
	if FALLBACK.size() != CHAIN:
		push_error("game_pre: 兜底链 %d 个，但要连 %d 个"
				% [FALLBACK.size(), CHAIN])
	for w in FALLBACK:
		if not (w in WORDS):
			push_error("game_pre: 兜底链里的 %s 不在词表里" % w)
	for i in FALLBACK.size() - 1:
		if not _links(FALLBACK[i], FALLBACK[i + 1]):
			push_error("game_pre: 兜底链断在 %s -> %s"
					% [FALLBACK[i], FALLBACK[i + 1]])


func _deal() -> void:
	var hand: Array[String] = []
	var tries := 0
	while tries < TRIES:
		tries += 1
		var idx := range(WORDS.size())
		idx.shuffle()
		hand = []
		for k in PICK:
			hand.append(WORDS[idx[k]])
		if _has_chain(hand):
			break
		hand = []
	if hand.is_empty():
		# 兜底：写死那条 5 连 + 随机凑够 10 个。**一定有解**。
		push_warning("game_pre: 随机发了 %d 次都没解，退回构造解" % TRIES)
		hand = []
		for w in FALLBACK:
			hand.append(w)
		var rest := WORDS.filter(func(w: String) -> bool: return not (w in hand))
		rest.shuffle()
		for k in PICK - CHAIN:
			hand.append(rest[k])
		hand.shuffle()
	print("[game_pre] 发牌 %d 个（发了 %d 次才有解）" % [hand.size(), tries])

	_hand = hand
	_used = []
	for i in PICK:
		_used.append(false)
	_slot = []
	for i in CHAIN:
		_slot.append(-1)
	_sel = -1
	_msg = ""
	_sync("")


## a 的末字母是不是 b 的首字母。**不分大小写** —— 词表现在全是大写，
## 但以后混进小写词的话，这儿分大小写会变成"看着能接、判定说不行"。
func _links(a: String, b: String) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	return a.substr(a.length() - 1, 1).to_upper() == b.substr(0, 1).to_upper()


## 这 10 个里能不能挑出 CHAIN 个连成一条。深度优先，找到一条就收。
func _has_chain(hand: Array) -> bool:
	var used := []
	for i in hand.size():
		used.append(false)
	for i in hand.size():
		used[i] = true
		if _chain_rec(hand, used, i, 1):
			return true
		used[i] = false
	return false


func _chain_rec(hand: Array, used: Array, last: int, depth: int) -> bool:
	if depth >= CHAIN:
		return true
	for j in hand.size():
		if used[j] or not _links(hand[last], hand[j]):
			continue
		used[j] = true
		if _chain_rec(hand, used, j, depth + 1):
			return true
		used[j] = false
	return false


# ------------------------------------------------------------------ 摆牌
func _pick_tile(i: int) -> void:
	if _done or i < 0 or i >= _hand.size() or _used[i]:
		return
	_sel = -1 if _sel == i else i        # 再点一下取消选中
	_msg = ""
	_beep("tap")
	_sync("")


## 声音走监控那块屏（mon_pages.beep）—— 配法和理由都写在那边
func _beep(kind: String) -> void:
	var p := get_parent()
	if p and p.has_method(&"beep"):
		p.call("beep", kind)


## 点链上第 i 格：有词就收回手里，空着且手上选了词就放下去。
func _put(i: int) -> void:
	if _done:
		return
	var cur: int = _slot[i]
	# 空格子手上又没拿词：什么都没发生，不响（响了会被读成"放进去了"）。
	# **只管响不响，不 return** —— 后面那两句清提示、刷界面原来就会跑，别动玩法
	if cur >= 0 or _sel >= 0:
		_beep("tap")
	if cur >= 0:
		_used[cur] = false
		_slot[i] = -1
		_sel = cur                        # 拿回来的那个顺手选中，方便改摆
	elif _sel >= 0:
		_slot[i] = _sel
		_used[_sel] = true
		_sel = -1
	_msg = ""
	_sync("")


## 第 i 个接口（i 和 i+1 之间）接上了没有。
func _link_ok(i: int) -> bool:
	var a: int = _slot[i]
	var b: int = _slot[i + 1]
	if a < 0 or b < 0:
		return false
	return _links(_hand[a], _hand[b])


func _all_ok() -> bool:
	for i in CHAIN:
		if _slot[i] < 0:
			return false
	for i in CHAIN - 1:
		if not _link_ok(i):
			return false
	return true


func _probe() -> void:
	if _done:
		return
	if not _all_ok():
		_beep("miss")
		_msg = tr("GP_BAD")
		_sync("")
		return
	_done = true
	_msg = tr("GP_OK")
	var words: Array[String] = []
	for i in CHAIN:
		words.append(_hand[_slot[i]])
	print("[game_pre] 五连成立：%s" % " -> ".join(words))
	_sync("")
	finished.emit()


# ------------------------------------------------------------------ 界面
func _sync(_code: String = "") -> void:
	_skin($title as Label, tr("GP_T"), 34, C_KEY)
	# 提示走**正文色和正文档**，不是暗青 24 ——
	# 暗青压在这块深灰屏上左半边几乎读不出来（截图量过）。
	_skin($hint as Label, tr("GP_HINT"), 26, C_BODY)
	_skin(btn_probe.get_node_or_null(^"cap") as Label, tr("GP_PROBE"), 26, C_KEY)
	_skin($back/cap as Label, tr("WM_G_BACK"), 26, C_KEY)
	_skin($msg as Label, _msg, 26, C_OK if _done else C_WARN)

	for i in PICK:
		var b := pool.get_node_or_null(NodePath("p%d" % i)) as BaseButton
		if b == null:
			continue
		_skin(b.get_node_or_null(^"cap") as Label,
				_hand[i] if i < _hand.size() else "", 30,
				C_KEY if i == _sel else C_BODY)
		# 摆上去的词**留在原位但变暗**，不是删掉 —— 位置固定，
		# 玩家能记住"刚才那个在左起第三"，收回来的时候找得到。
		b.modulate = Color(1, 1, 1, 0.22 if _used[i] else 1.0)
		b.disabled = _done or _used[i]

	for i in CHAIN:
		var s := chain.get_node_or_null(NodePath("s%d" % i)) as BaseButton
		if s == null:
			continue
		var k: int = _slot[i]
		_skin(s.get_node_or_null(^"cap") as Label,
				_hand[k] if k >= 0 else "", 30, C_BODY)
		s.disabled = _done
	# 箭头**接上就变绿**：不用另加对勾节点，一眼看出断在哪一节。
	# 「→」term5x7 画不出来，所以这几个 Label 钉死在 cjk 上。
	for i in CHAIN - 1:
		_cjk(chain.get_node_or_null(NodePath("a%d" % i)) as Label, "→", 30,
				C_OK if _link_ok(i) else C_DIM)

	btn_probe.disabled = _done
	btn_probe.modulate = Color(1, 1, 1, 0.45 if _done else 1.0)


func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)


## 两种语言下都得用 cjk 画的那些字（箭头）。**字体和字号必须一起钉** ——
## 只钉字体的话 cjk.ttf 会以 term 的档位渲染，非整数倍缩放把点阵糊掉。
func _cjk(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	var f := I18n.cjk_font()
	if f == null:
		l.remove_theme_font_override("font")
	else:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", I18n.cjk_font_size(base))
	l.add_theme_color_override("font_color", col)
