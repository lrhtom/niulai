extends "res://code/os/os_app.gd"

## 商店（原 `shop.tscn` / `code/shop.gd`，2026-09-07 重写进窗口）
##
## 左边一列商品，右边一块详情（图 / 名字 / 购买权限 / 简介 / 当前档位 /
## 价格 / 购买键）。版面跟老版一样，**变的只是它现在住在一扇窗里**：
## 买完东西不用退回档案页，档案那扇窗上的资金当场就变（`changed()` 广播）。
##
## ## 加一件商品要改哪几处
##
## 1. 这里的 `ITEMS` 加一条
## 2. `players_data.gd` 的 `DEFAULT` 加存档键（等级项还要加进 `LV_RANGE`）
## 3. `i18n/ui.csv` 加名字和简介两条
## 4. `2d/_gen_horror_assets.py` 的 `build_shop()` 加一张图，跑一遍渲染
##
## 老版还有第 5 条「`gen_shop_tscn.py` 的 ROWS 加一行、重新生成 shop.tscn」——
## **没有了**。行是运行时按 `ITEMS` 建的，下标错位那一类 bug 从根上消失了。
##
## ## 这一版只存不用
##
## 买到的等级 / 数量全部只写进存档，**游戏里还没有任何代码读它们**
## （电池除外）。摄像头看得多远、手电光圈多大，是下一步的事。

const PDATA := preload("res://code/players_data.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")

## 记忆消除器「再点一次确认」的有效期（秒）。过了就自己撤销。
const WIPE_ARM := 4.0

## ## 「牛来升级系统」买了之后，那颗购买键变成**开关**（用户令 2026-09-07）
##
## 共享的那个值是存档里的 `niulai_on`。**自定义夜那一屏读的是同一个键** ——
## 两边都只读写它，谁都不许再存一份自己的副本。判定"这一夜算不算升级体"
## 只有 `Global.niulai_up()` 一个出口（买了 + 开着）。
const SWITCH_KEY := "niulai"
const SWITCH_FLAG := "niulai_on"

## 商品类型。
## - `ACT`   一次性动作，不进存档（现在只有记忆消除器）
## - `LV`    等级，范围看 `PlayersData.LV_RANGE`
## - `COUNT` 数量，能一直买（电池）
## - `FLAG`  有 / 无（牛来爸）
enum { ACT, LV, COUNT, FLAG }

## ## 全部商品
##
## | 字段 | 含义 |
## |---|---|
## | `key`   | 存档里的键（`ACT` 类没有，填个不会撞的名字） |
## | `img`   | `2d/ui/shop/<img>.png` |
## | `name`  | 翻译 key |
## | `desc`  | 简介的翻译 key |
## | `kind`  | 见上面那个 enum |
## | `rank`  | **购买权限**。一个 Rank = 所有档位都要这一级；一个数组 = 一档一个 |
## | `price` | 一个数 = 每次都这个价；一个数组 = 一档一个 |
##
## 用户只指定了三件事：牛来升级系统要**经理**、牛来爸要**正式工**、
## 记忆消除器**免费**。其余权限档位和全部价格是按「四件基础装备谁都能买 /
## 后三件按职级往上走」排的占位值，要调就改这张表。
const ITEMS := [
	{"key": "wipe", "img": "wipe", "name": "SHP_WIPE", "desc": "SHP_D_WIPE",
		"kind": ACT, "rank": PDATA.Rank.INTERN, "price": 0},
	{"key": "cam_lv", "img": "cam", "name": "SHP_CAM", "desc": "SHP_D_CAM",
		"kind": LV, "rank": PDATA.Rank.INTERN, "price": [100, 200, 350, 550]},
	{"key": "torch_lv", "img": "torch", "name": "SHP_TORCH",
		"desc": "SHP_D_TORCH", "kind": LV, "rank": PDATA.Rank.INTERN,
		"price": [80, 160, 280, 450]},
	{"key": "battery", "img": "battery", "name": "SHP_BATT",
		"desc": "SHP_D_BATT", "kind": COUNT, "rank": PDATA.Rank.INTERN,
		"price": 100},
	{"key": "power_lv", "img": "power", "name": "SHP_POWER",
		"desc": "SHP_D_POWER", "kind": LV, "rank": PDATA.Rank.INTERN,
		"price": [120, 240, 400, 650]},
	# 回声系统：**1 级 1000，2 级 300，3 级 500**（用户令 2026-09-02）。
	# 下标 = 当前等级，也就是"从这一级升上去要花多少"。跟别的装备不一样，
	# 它第一级最贵 —— 那 1000 买的是"能不能用"这件事本身。
	{"key": "echo_lv", "img": "echo", "name": "SHP_ECHO", "desc": "SHP_D_ECHO",
		"kind": LV, "rank": PDATA.Rank.STAFF, "price": [1000, 300, 500]},
	{"key": "papa", "img": "papa", "name": "CN_PAPA", "desc": "SHP_D_PAPA",
		"kind": FLAG, "rank": PDATA.Rank.STAFF, "price": 1000},
	{"key": "niulai", "img": "niulai", "name": "SHP_NIULAI",
		"desc": "SHP_D_NIULAI", "kind": FLAG, "rank": PDATA.Rank.MANAGER,
		"price": 800},
	# 简介 = 它自己那句介绍（用户令 2026-09-12），跟 B2 那一幕、角色页同一条 key
	{"key": "agent", "img": "agent", "name": "CN_AGENT",
		"desc": "AGENT_INTRO", "kind": FLAG, "rank": PDATA.Rank.BOSS,
		"price": 0},
]

## 简介那一档字号，**比正文小一档**。最长的那条（电池 `SHP_D_BATT`）
## 按正文档排会顶破右栏；实测这一档中英都放得下。
const S_DESC := UI.S_TINY

var _m_name: Label
var _m_val: Label
var _list: VBoxContainer
var _rows: Array[Button] = []
var _d_img: TextureRect
var _d_name: Label
var _d_req: Label
var _d_desc: Label
var _d_lv_n: Label
var _d_lv: Label
var _d_price_n: Label
var _d_price: Label
var _buy: Button

var _sel := 0
## 记忆消除器有没有被 armed（点过一次、正在等第二次确认）。
var _armed := false
var _arm_tw: Tween


func build() -> void:
	var v := page()

	# 顶上这一行**只放资金**，不放 app 名字（标题栏已经写着「商店」了）。
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	v.add_child(top)
	spacer(top)
	_m_name = text(top, "", UI.S_BODY, true)
	_m_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_m_val = text(top, "", UI.S_BIG)
	UI.tint(_m_val, UI.C_KEY)
	rule(v)

	# 左栏 820 不是随手挑的：最长那件商品是「燕子管道回声检测系统」，
	# 中文档（cjk@60）排出来 600 px 宽。820 - 图标 104 - 内边距 36 - 间隔 18
	# = 662，放得下。**按中文那一档留**（memory/ui-text-label-i18n）——
	# 英文那句 SWALLOW ECHO SENSOR 才 480，按它留的话中文当场截断。
	var cols := two_cols(v, 820)

	# ---- 左：商品列表
	_list = scroll_well(cols[0], 10)
	_list.add_theme_constant_override("separation", 4)
	for i in ITEMS.size():
		var b := Button.new()
		b.name = "it%d" % i
		b.custom_minimum_size = Vector2(0, 104)
		b.icon = _tex(String(ITEMS[i]["img"]))
		b.expand_icon = true
		b.add_theme_constant_override("h_separation", 18)
		b.clip_text = true
		UI.row(b, false)
		b.pressed.connect(_select.bind(i))
		_list.add_child(b)
		_rows.append(b)

	# ---- 右：详情
	var d := cols[1]
	d.add_theme_constant_override("separation", 16)
	var pic := PanelContainer.new()
	pic.custom_minimum_size = Vector2(0, 300)
	UI.well(pic, 10)
	d.add_child(pic)
	_d_img = TextureRect.new()
	_d_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_d_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_d_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(_d_img)

	_d_name = text(d, "", UI.S_HEAD)
	UI.tint(_d_name, UI.C_KEY)
	_d_req = text(d, "", UI.S_TINY, true)
	_d_desc = text(d, "", S_DESC)
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_desc.custom_minimum_size = Vector2(0, 150)
	_d_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	spacer(d)

	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 12)
	d.add_child(g)
	_d_lv_n = text(g, "", UI.S_BODY, true)
	_d_lv_n.custom_minimum_size = Vector2(280, 0)
	_d_lv = text(g)
	_d_price_n = text(g, "", UI.S_BODY, true)
	_d_price = text(g)
	UI.tint(_d_price, UI.C_KEY)

	_buy = key_button(d, "", true)
	_buy.custom_minimum_size = Vector2(0, 96)
	_buy.pressed.connect(_on_buy)


func _tex(img: String) -> Texture2D:
	var p := "res://2d/ui/shop/%s.png" % img
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


# ============================================================================
#  查
# ============================================================================
## 这件商品**已经买过几次**了 —— 决定下一次买的价格和要什么权限。
## 等级项是「现在几级 - 起点级」；数量项和动作项永远是 0。
func _step(it: Dictionary) -> int:
	if int(it["kind"]) != LV:
		return 0
	var r: Array = PDATA.LV_RANGE.get(String(it["key"]), [0, 0])
	return PlayersData.level(String(it["key"])) - int(r[0])


## 下一次买要什么级别。数组时按档位取，**越界钳到最后一档** ——
## 满级之后这个值只用来显示，不该崩。
func _need_rank(it: Dictionary) -> int:
	var r: Variant = it["rank"]
	if r is Array:
		var a: Array = r
		return int(a[clampi(_step(it), 0, a.size() - 1)])
	return int(r)


func _price_of(it: Dictionary) -> int:
	var p: Variant = it["price"]
	if p is Array:
		var a: Array = p
		return int(a[clampi(_step(it), 0, a.size() - 1)])
	return int(p)


## 买满了没有。数量项（电池）和动作项（记忆消除器）永远没满。
func _done(it: Dictionary) -> bool:
	match int(it["kind"]):
		LV:
			return PlayersData.is_maxed(String(it["key"]))
		FLAG:
			return bool(PlayersData.get_v(String(it["key"])))
		_:
			return false


## 这件商品现在是不是那颗**开关**（= 牛来升级系统，而且已经买了）。
func _is_switch(it: Dictionary) -> bool:
	return String(it["key"]) == SWITCH_KEY and _done(it)


func _switch_on() -> bool:
	return bool(PlayersData.get_v(SWITCH_FLAG))


## 记忆消除器的确认状态**只在选中它的时候算数**。翻到别的商品就当没按过。
func _armed_here() -> bool:
	return _armed and int(ITEMS[_sel]["kind"]) == ACT


# ============================================================================
#  刷新
# ============================================================================
func refresh_lang() -> void:
	UI.put(_m_name, tr("STF_MONEY"), UI.S_BODY)
	UI.tint(_m_name, UI.C_DIM)
	UI.put(_m_val, str(PlayersData.money()), UI.S_BIG)
	UI.tint(_m_val, UI.C_KEY)

	for i in _rows.size():
		var b := _rows[i]
		var on: bool = i == _sel
		UI.row(b, on)
		UI.put(b, tr(String(ITEMS[i]["name"])), UI.S_BODY)
		# 买满的商品压暗一档 —— **不禁用**，还要能点开看简介。
		if _done(ITEMS[i]) and not on:
			UI.tint(b, UI.C_DIM)
		else:
			UI.tint(b, UI.C_KEY if on else UI.C_INK)
	_detail()


func _detail() -> void:
	var it: Dictionary = ITEMS[_sel]
	_d_img.texture = _tex(String(it["img"]))
	UI.put(_d_name, tr(String(it["name"])), UI.S_HEAD)
	UI.tint(_d_name, UI.C_KEY)
	UI.put(_d_desc, tr(String(it["desc"])), S_DESC)
	UI.tint(_d_desc, UI.C_INK)

	# 购买权限。**够不够用红字标**：光写「权限 经理」看不出自己够没够。
	var need := _need_rank(it)
	var ok_rank := PlayersData.has_rank(need)
	UI.put(_d_req, tr("SHP_REQ") % PlayersData.rank_text_of(need), UI.S_TINY)
	UI.tint(_d_req, UI.C_DIM if ok_rank else UI.C_BAD)

	# 当前档位
	var kind := int(it["kind"])
	var lv_txt := ""
	match kind:
		LV:
			lv_txt = "%d / %d" % [PlayersData.level(String(it["key"])),
					PlayersData.lv_max(String(it["key"]))]
		COUNT:
			lv_txt = str(PlayersData.battery())
		FLAG:
			# 没买就是一条横杠。**别印问号** —— 问号是牛来爸那件商品的梗
			# （它的图和简介都是问号），套到别的商品上只会让人看不懂。
			lv_txt = tr("SHP_OWNED") if _done(it) else "-"
			# 升级系统买了之后这一行改成**开关状态**，不再是「已持有」——
			# 那三个字在这儿没信息量了（下面那颗键就是开关）。
			if _is_switch(it):
				lv_txt = tr("SHP_UP_YES" if _switch_on() else "SHP_UP_NO")
	# 「档位」这一行**没内容就整行藏起来** —— 记忆消除器是一次性动作，
	# 它没有档位，留一个空值在那儿只会让人以为是没加载出来。
	_d_lv_n.visible = lv_txt != ""
	_d_lv.visible = lv_txt != ""
	UI.put(_d_lv_n, tr("SHP_LEVEL"), UI.S_BODY)
	UI.tint(_d_lv_n, UI.C_DIM)
	UI.put(_d_lv, lv_txt, UI.S_BODY)
	UI.tint(_d_lv, UI.C_INK)

	# 价格。免费 / 满级 / 已持有各有各的字，剩下才印数字。
	var done := _done(it)
	var price := _price_of(it)
	var p_txt := ""
	if done:
		p_txt = tr("SHP_OWNED") if kind == FLAG else tr("SHP_MAX")
	elif price <= 0:
		p_txt = tr("SHP_FREE")
	else:
		# **只印数字，不加货币符号**：term5x7 那 69 个字形里没有 `$` `¥` `,`。
		p_txt = str(price)
	UI.put(_d_price_n, tr("SHP_PRICE"), UI.S_BODY)
	UI.tint(_d_price_n, UI.C_DIM)
	UI.put(_d_price, p_txt, UI.S_BODY)
	UI.tint(_d_price, UI.C_KEY)

	# 购买键。armed 状态下换成「再点一次」，一眼看出这一下不是普通的买。
	var label := tr("SHP_WIPE_ASK") if _armed_here() else tr("SHP_BUY")
	if _is_switch(it):
		# 键面写**按下去会发生什么**（开着就写「关闭升级」），不是当前状态 ——
		# 当前状态已经印在上面那一行了，两处都写状态就分不清哪个是按钮。
		label = tr("SHP_UP_TURN_OFF" if _switch_on() else "SHP_UP_TURN_ON")
	UI.put(_buy, label, UI.S_BODY)
	# **禁用只用于两种「永远按不动」的情况**：买满了、权限不够。
	# 钱不够**不禁用** —— 那是暂时的，而且按下去要能弹一句「资金不足」告诉人
	# 为什么。权限不够则不同：原因已经用红字写在上面那行了。
	_buy.disabled = done or not ok_rank
	# 开关那一颗**永远按得动** —— 它已经买满了（done），但按下去是"切开关"
	# 不是"再买一次"。不放这一句的话上面那行判定会把它锁死。
	if _is_switch(it):
		_buy.disabled = false
	UI.button(_buy, true)
	UI.tint(_buy, UI.C_KEY if (_armed_here() or (_is_switch(it)
			and _switch_on())) else UI.C_INK)


# ============================================================================
#  交互
# ============================================================================
func _select(i: int) -> void:
	if i == _sel:
		return
	# **换商品就撤销确认**：点了「记忆消除器」又翻去看别的，回来时那一下
	# 不该还算在确认里。
	_disarm()
	_sel = i
	refresh_lang()


func _on_buy() -> void:
	var it: Dictionary = ITEMS[_sel]
	# **开关要排在"买满了就别管"那道判定前面** —— 它正是买满了才出现的。
	if _is_switch(it):
		var on := not _switch_on()
		PlayersData.set_v(SWITCH_FLAG, on)
		say(tr("SHP_UP_YES" if on else "SHP_UP_NO"))
		changed()
		refresh_lang()
		return
	if _done(it) or not PlayersData.has_rank(_need_rank(it)):
		return              # 按钮本来就是禁用的，这里只是第二道
	if int(it["kind"]) == ACT:
		_wipe()
		return
	var key := String(it["key"])
	var next: Variant
	match int(it["kind"]):
		LV:
			next = PlayersData.level(key) + 1
		COUNT:
			next = PlayersData.battery() + 1
		_:
			next = true
	# **一次买卖只写一次盘**，钱够不够也在里面判 —— 见 players_data.purchase()。
	if not PlayersData.purchase(_price_of(it), key, next):
		say(tr("SHP_POOR"))
		return
	say(tr("SHP_DONE"))
	# **只有真的买下来才响。** 上面三条提前 return 的路都不算「买东西」：
	# 升级开关是拨一下设置、钱不够是没买成、记忆消除器是清档不是购买。
	sfx(S_BUY, BUY_DB)
	changed()
	refresh_lang()


# ============================================================================
#  记忆消除器
# ============================================================================
## **点两下才真的清档。**
##
## 用户令是「点击后直接将游戏数据归零并且重启游戏」。这里仍然是「点了就清」，
## 只是要点两下 —— 因为这一下**不可逆**：名字、职位、资金、夜数、买过的装备
## 全没，而且它就摆在商品列表第一行、紧挨着别的正常商品。
##
## 第一下把状态 armed 起来（键面换成「再点一次，一切归零」），4 秒不点就自己
## 撤销；翻到别的商品也撤销。
func _wipe() -> void:
	if not _armed:
		_armed = true
		say(tr("SHP_WIPE_ASK"))
		# **用 create_tween() 而不是 SceneTreeTimer**：Node 建的 tween 会跟着
		# 节点一起被杀掉。计时器那条路要是玩家在这 4 秒里把窗关了，
		# 回调会打到一个已经释放的对象上。
		if _arm_tw != null and _arm_tw.is_valid():
			_arm_tw.kill()
		_arm_tw = create_tween()
		_arm_tw.tween_interval(WIPE_ARM)
		_arm_tw.tween_callback(_disarm)
		refresh_lang()
		return

	_disarm()
	PlayersData.reset()
	await SCENE_FADE.play_out(self, 0.9)
	# **整个进程重启**，不是切回标题屏。
	#
	# 存档是清了，但 `Global` 那个 autoload 还揣着这一局的 night / rank /
	# 玩具速度 —— 它的 _ready() 早就跑完了，切场景不会再跑一次。
	# 只切场景的话，界面显示第 1 夜、内存里还是第 6 夜，属于最难查的那种不一致。
	# 重启进程是唯一能把 autoload 一起归零的办法，也正是用户说的「重启游戏」。
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func _disarm() -> void:
	if _arm_tw != null and _arm_tw.is_valid():
		_arm_tw.kill()
	if not _armed:
		return
	_armed = false
	refresh_lang()
