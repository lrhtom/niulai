extends Sprite2D

## 挂在 background_front/left_screen_display 上 —— 值班台**左屏**
##
## 结构：
##
##   left_screen_display        <- 就是这个节点。sub_screen.png 底板挂在这儿，
##   |                             self_modulate 把它压暗
##   +- data_display            <- 时间 / 电量 / 用量 / 第几夜（空容器，无贴图）
##        +- clock_icon h10 h01 colon m10 m01 am night
##        +- power  ( power_bar d100 d10 d1 pct )
##        +- usage  ( usage_ubar )
##
## **2026-08-30 两次改动，看清楚是哪一次**：
##   ① 先是「ALL DATA / HOW TO PLAY 栏目条退役」—— 帮助页那一半永久删掉了，
##      怎么玩现在只在开场大厅的 HELP 浮层里（start.gd）。
##   ② 然后栏目条**又加回来**，但第二页换成了**装备等级**：显示四件装备的
##      等级，外加一颗「使用电池」的键（电池补 50 电量，电量高于 50 不给用）。
##
## 所以现在是：`data_display`（数据）+ `gear_display`（装备）两页共用一块屏，
## `tab_bar` 排在最后 = 画在最上面。
##
## **页签这次是 Button + i18n 文字，不是烤好字的贴图。** 原来那套
## pg_data_*/pg_help_* 把 "ALL DATA" 直接烤进了 PNG，只有英文；
## 换成 StyleBox + `tr()` 之后中英文都对，也不用为新页签再画一套图。
##
## `data_display` 为了给 34px 的栏目条腾地方，位置 (0,13.76)、缩放 0.91 ——
## 这是栏目条存在时的老值，退役那一版复位过，加回来又还原了。
##
## **所有 @onready 路径都带一层 data_display/**。以后挪层级只改下面那一撮，
## 逻辑部分一行都不用动。
##
## 2026-08-27 早些时候：POWER LEFT / USAGE 两条从贴图换成了内置 ProgressBar
## 实时绘制。贴图只剩 power_frame / usage_frame 两张底板（外框 + 字 + 凹槽），
## 条子本身是 background + fill 两个 StyleBoxFlat 画的，不再分格、不再按档换
## 贴图。颜色也不再分档，改成连续渐变，全部在 power_display() 里算。

enum Page { DATA, GEAR }

## 「第 n 夜」牌子。**不再是 7 张烤好字的贴图**（2026-08-30）—— 夜数不封顶了，
## 而且那些贴图里的 "NIGHT" 是英文烤进去的。详见 night_badge.gd。
const NIGHT_BADGE := preload("res://code/night_badge.gd")

## 屏幕小，字号只能往小里给。**21 和 14 都是 7 的整数倍** —— term5x7 是
## 7px 字模，非整数倍缩放会糊（见 i18n.gd 的 cjk_font_size 那段）。
## 中文档由 I18n 换算：21 -> 36、14 -> 24，都塞得进 34 单位高的页签条。
const FS_GEAR := 21
const FS_TAB := 14

## 渐变的三个端点。绿直接插到红，中间会发浑（变成橄榄褐），所以垫一档琥珀。
const C_RED := Color(0.85, 0.28, 0.35)
const C_AMBER := Color(0.91, 0.63, 0.23)
const C_GREEN := Color(0.47, 0.77, 0.42)

## 渐变区间（占比）：≤10% 已经是纯红，≥90% 是纯绿，中间线性过渡。
## 电量按这个区间走；usage 反着走 —— 用得越多越红。
const RAMP_LO := 0.10
const RAMP_HI := 0.90

# ---- 两页 + 栏目条
@onready var data_page: Sprite2D = $data_display
@onready var gear_page: Node2D = $gear_display
@onready var gear_txt: Label = $gear_display/txt
@onready var btn_batt: Button = $gear_display/use_batt
@onready var btn_data: Button = $tab_bar/btn_data
@onready var btn_gear: Button = $tab_bar/btn_gear

# ---- 页 1 里面的东西（路径都在 data_display/ 底下）
## HH:MM 四个数字位，都用 ui/seg_strip.png（hframes = 10，直接改 frame）
@onready var clock_digits: Array[Sprite2D] = [
	$data_display/h10, $data_display/h01, $data_display/m10, $data_display/m01,
]
@onready var night_badge: Sprite2D = $data_display/night

## 牌子上现在写的是哪一夜。切语言要重刷牌子，而 locale_changed 不带夜数，
## 所以得自己记一份。**不能现场读 Global.night** —— 这一屏在结算屏上
## 也活着，那时候 Global.night 已经被下一夜改过了。
var _night_shown := 1
@onready var power_bar: ProgressBar = $data_display/power/power_bar
@onready var usage_ubar: ProgressBar = $data_display/usage/usage_ubar
@onready var pct: Sprite2D = $data_display/power/pct
## 个位、十位、百位 —— 右对齐，从个位往左填
@onready var digits: Array[Sprite2D] = [
	$data_display/power/d1, $data_display/power/d10, $data_display/power/d100,
]
## 两条 ProgressBar 的 fill 样式。场景里各挂了一份自己的 StyleBoxFlat（不是
## 共享的默认主题），所以直接改 bg_color 只影响自己那一条；改完 StyleBox 会发
## changed 信号，Control 自动重绘，不用手动 queue_redraw()。
@onready var pfill: StyleBoxFlat = power_bar.get_theme_stylebox("fill")
@onready var ufill: StyleBoxFlat = usage_ubar.get_theme_stylebox("fill")

var page: Page = Page.DATA
## 页签的两种底：待命(青) / 当前页(琥珀)。**从按钮自己身上取**，
## 不在脚本里再复刻一遍颜色 —— 场景里改了样式这边自动跟上。
var _sb_off: StyleBox
var _sb_on: StyleBox
var _clock := ""
var _shown := -1


func _ready() -> void:
	_sb_off = btn_data.get_theme_stylebox("normal")
	_sb_on = btn_data.get_theme_stylebox("pressed")
	btn_data.pressed.connect(show_page.bind(Page.DATA))
	btn_gear.pressed.connect(show_page.bind(Page.GEAR))
	btn_batt.pressed.connect(_on_use_battery)
	I18n.locale_changed.connect(_on_locale)
	Global.night_started.connect(_on_night_started)
	# 自动加载比主场景先 _ready，开局那次信号收不到，所以这里主动读一次当前值
	_on_night_started(Global.night)
	show_page(Page.DATA)              # 里面会刷一遍时间、电量和装备
	warnings()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_c: String) -> void:
	_refresh_tabs()
	_refresh_gear()
	# 牌子现在是 Label 了，切语言要跟着重刷（字体和字号一起换）。
	NIGHT_BADGE.apply(night_badge, _night_shown, Global.custom_night)

## 警告音。播放器代码建、不进 main.tscn —— 跟 cam.gd 的翻转音、
## look_back.gd 的手电筒音一个路子（编辑器回写过场景，能不碰就不碰）。
## 第一次要响的时候才建，这样不用动 _ready。
const S_WARN := preload("res://audio/sfx/warning.ogg")

var _warn_sfx: AudioStreamPlayer


func warnings():
	while true:
		# **只在图标真的亮着的时候响。** warning 的 visible 是在 _process 里按
		# Global.snack_is_show 给的，而这个循环从 _ready 起就一直在转 ——
		# 不加这个判断的话整夜都在滴滴响，屏幕上却什么都没有。
		if Global.snack_is_show:
			_warn_beep()
		$data_display/warning.texture = preload("res://2d/ui/icon/warning.png")
		await get_tree().create_timer(0.25).timeout
		# **两次 await 醒来都要判**（2026-09-10 补）。_warn_beep 里那道护栏只护
		# 得住它自己；这个 while true 醒来时整棵 main.tscn 可能已经换掉了，
		# 下一句 get_tree() 是 null，create_timer 当场报错（换场时真报过）。
		if not is_inside_tree():
			return
		$data_display/warning.texture = null
		await get_tree().create_timer(0.25).timeout
		if not is_inside_tree():
			return

## 响一下。warning.ogg 是 0.168 s，正好塞进图标亮着的那 0.25 s 里，
## 灭的那 0.25 s 是静的 —— 听感就是 2 Hz 的「滴、滴、滴」。
##
## 每次都先确认自己还在场景树里：warnings() 是个 while true 的协程，
## 跳杀结束会把整棵主场景换掉，节点脱离了树但还没 free，协程照样会被唤醒
## （cam.gd 的 _snow_flicker、global.gd 的 power_reduce 都栽过这一跤）。
func _warn_beep() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_warn_sfx):
		_warn_sfx = AudioStreamPlayer.new()
		_warn_sfx.name = "sfx_warning"
		_warn_sfx.stream = S_WARN
		add_child(_warn_sfx)
	_warn_sfx.play()


func _process(_delta: float) -> void:
	$data_display/warning.visible = Global.snack_is_show
	if page == Page.GEAR:
		# 装备页也要每帧刷：电量是一直在掉的，那颗电池键的可用状态
		# 跟着 Global.power 走，不刷的话会停在按下去那一刻的样子。
		_refresh_gear()
		return
	_update_clock()
	power_display()


# ---------------------------------------------------------------- 时间
# ---------------------------------------------------------------- 栏目条
## 切页。真相来源只有 `page` 一个 —— 页签、脚本、调试台谁调都行。
func show_page(p: Page) -> void:
	page = p
	data_page.visible = p == Page.DATA
	gear_page.visible = p == Page.GEAR
	_refresh_tabs()
	if p == Page.DATA:
		# 藏着这段时间没刷，缓存的旧值可能跟真值撞上导致不重画，先作废
		_clock = ""
		_shown = -1
		_update_clock()
		power_display()
	else:
		_refresh_gear()


func _refresh_tabs() -> void:
	for pair in [[btn_data, Page.DATA, "SCR_TAB_DATA"],
			[btn_gear, Page.GEAR, "SCR_TAB_GEAR"]]:
		var b: Button = pair[0]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = tr(String(pair[2]))
		_scr_font(b, FS_TAB)
		# 当前页用琥珀底，别的页用青底。焦点态跟常态一致 ——
		# 点完之后按钮还留着焦点框的话，看着像两页都亮着。
		var on: bool = int(pair[1]) == int(page)
		b.add_theme_stylebox_override("normal", _sb_on if on else _sb_off)
		b.add_theme_stylebox_override("focus", _sb_on if on else _sb_off)


# ---------------------------------------------------------------- 装备页
## 四行装备等级 + 一颗电池键。
##
## **装备清单不在这儿定义**，来自 `Global.get_player_equipment()` ——
## 这一页只管排版，加装备只改 Global 那张表（见那边的注释）。
func _refresh_gear() -> void:
	var rows: Array = []
	# `get_player_equipment()` 返回 {装备键: 当前等级}，**每次调用都从存档重灌**，
	# 所以在商店里升完级回来这一页立刻是新的。
	# 显示名走 Global.EQUIP_NAME，上限走 PlayersData.lv_max —— 三样东西各有
	# 各的出处，这一页一个都不复刻（理由见 global.gd 那段注释）。
	var eq := Global.get_player_equipment()
	for k in eq:
		rows.append("%s  %s / %d"
			% [tr(String(Global.EQUIP_NAME.get(k, k))),
			   tr("SCR_G_LV") % int(eq[k]), PlayersData.lv_max(String(k))])
	# 电池单独一行，**不并进 equipment** —— 它是消耗品数量不是等级，
	# 混进去的话 Global 那张表就得为它开一个"没有上限"的特例
	# （见 global.gd 里 equipment 那段）。所以格式也不一样：
	# 等级行是「名称  N 级 / M」，电池行是「电池: N」。
	rows.append("%s: %d" % [tr("SCR_G_BATT"), PlayersData.battery()])
	gear_txt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	gear_txt.text = "\n".join(rows)
	_scr_font(gear_txt, FS_GEAR)
	# **行距不写死，按框高把这几行摊开。** 框是 180 高（-118..62，见
	# main.tscn），行数会变（加一件装备就多一行），两套字的行高又差一倍：
	#   中文 cjk.ttf@36 行高 36 -> 180/5 - 36 = 0，本来就顶满，摊不开；
	#   英文 term5x7@21 行高 24 -> 180/5 - 24 = 12，5 行只占 120，
	#     不摊的话字挤在上半截、下面空一大块（2026-09-09 截图）。
	# 所以这里现算：每行分到 框高/行数，减掉字体自己的行高就是要补的行距。
	# 取整往下取 + 不给负值 —— 补出来的高度只会 <= 框高，绝不会把
	# Label 的最小尺寸顶过 62 那条线（顶过去就压到电池键上了）。
	#
	# **负行距一次都别试。** term5x7 在 21 号下字高 21、行高才 24，
	# 减 3 就等于行高等于字高，上下两行直接叠一起（第一版两档一起收，
	# 数值检查还是「没溢出」，截图里英文已经糊成一团）；中文更狠，
	# 行高本来就等于字高，再收就是啃掉上一行的下半截。
	#
	# **2026-09-09 真正翻车的那处不在行距上**：上面那句 join 的分隔符
	# 当时是源码里直接敲的换行（字符串字面量跨了一行），而这个文件存的是
	# CRLF —— 分隔符于是成了 CR + LF 两个字符，Godot 的文本服务器两个都
	# 当断行：5 行变 9 行，txt.size.y 量出来 300（中）/ 216（英），
	# 双双越过 62 那条线，第 4、5 行正好压在电池键上。分隔符必须写成
	# 转义的 "\n"，别再让字符串跨行：跨行本身 GDScript 不报错，
	# 而它是 CR 还是 CRLF 完全看文件怎么存，看代码是看不出来的。
	# 体检探针：art/script/promo/_probe_gear.gd（中英两门，出图 + 判定）。
	var box_h := gear_txt.offset_bottom - gear_txt.offset_top
	var fnt := gear_txt.get_theme_font(&"font")
	var lh := 0.0
	if fnt != null:
		lh = fnt.get_height(gear_txt.get_theme_font_size(&"font_size"))
	gear_txt.add_theme_constant_override(&"line_spacing",
			maxi(int(floor(box_h / float(rows.size()) - lh)), 0))


	# 电池键。**四态的判定顺序有讲究**，从"最没得商量"往"最好办"排：
	#
	#   全 20      这一夜根本不给用（用户令 2026-09-07）—— 等电量、去买
	#              都没有用，所以必须排在最前面。放在"没有电池"后面的话，
	#              一个身上没电池的玩家会先看见"没有电池"、跑去商店买一节，
	#              回来发现还是按不动。
	#   没有电池   去商店买
	#   电量过高   等电量掉下来
	#
	# 一节都没有的时候提示"电量过高"是答非所问，所以"没有电池"要在它前面。
	var n := PlayersData.battery()
	btn_batt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if Global.all_max_night():
		btn_batt.text = tr("SCR_BATT_MAX")
	elif n <= 0:
		btn_batt.text = tr("SCR_BATT_NONE")
	elif not Global.can_use_battery():
		btn_batt.text = tr("SCR_BATT_FULL")
	else:
		btn_batt.text = tr("SCR_BATT_USE") % n
	btn_batt.disabled = not Global.can_use_battery()
	_scr_font(btn_batt, FS_GEAR)


func _on_use_battery() -> void:
	# 成不成都重刷一遍：成了数量少一节、电量跳一截；没成（比如按下去
	# 那一帧电量刚好越过 50）键会立刻变灰，玩家看得见为什么没生效。
	Global.use_battery()
	_refresh_gear()


## 屏幕上的字：字体和字号成对换（理由见 i18n.gd 的 CJK_SIZE_RATIO）。
func _scr_font(c: Control, base: int) -> void:
	var f := I18n.ui_font()
	if f:
		c.add_theme_font_override("font", f)
	else:
		c.remove_theme_font_override("font")
	c.add_theme_font_size_override("font_size", I18n.ui_font_size(base))


func _update_clock() -> void:
	var t := Global.time_text()          # "00:00" / "01:37" / "06:00"
	if t == _clock:
		return                            # 这一秒没变就别刷
	_clock = t
	clock_digits[0].frame = t[0].to_int()
	clock_digits[1].frame = t[1].to_int()
	clock_digits[2].frame = t[3].to_int()
	clock_digits[3].frame = t[4].to_int()


## **自定义夜只印「夜班」，不印第几夜**（用户令 2026-09-02）。
##
## `Global.custom_night` 在切进主场景**之前**就写好了（custom_night.gd 的
## `_on_start()` 先置 true 再 `start_night()`），所以 `_ready` 里主动补的
## 那一发和后面信号来的那一发，读到的都是对的。
func _on_night_started(n: int) -> void:
	_night_shown = n
	NIGHT_BADGE.apply(night_badge, n, Global.custom_night)


# ---------------------------------------------------------------- 电力
## 两条进度条 + 百分比读数，一次全刷。
func power_display() -> void:
	# ---- 电量：越低越红，数字读数跟条子同色
	power_bar.value = Global.power
	var c := _ramp(_norm(Global.power / 100.0))
	if pfill.bg_color != c:
		pfill.bg_color = c
		pct.modulate = c
		for d in digits:
			d.modulate = c
	_set_percent(int(round(Global.power)))

	# ---- 用电量：几个开关开着 / 一共几个开关，越高越红，跟电量反着来
	#
	# 这里必须套 float()：GDScript 的 int / int 是**整除**，
	# Global.usage 和 usage_max() 都是 int，2 / 7 会算成 0，条子只会在 0 和 1 之间跳。
	# 分母用 usage_max() 不是 power_used.size()：加了 weight 之后满档是 7 不是 5。
	var n: int = maxi(1, Global.usage_max())
	var r := float(Global.usage) / float(n)
	usage_ubar.value = r
	var uc := _ramp(1.0 - _norm(r))
	if ufill.bg_color != uc:
		ufill.bg_color = uc


## 占比 0…1 映射到渐变区间 0…1：≤RAMP_LO 归 0，≥RAMP_HI 归 1
func _norm(v: float) -> float:
	return clampf(inverse_lerp(RAMP_LO, RAMP_HI, v), 0.0, 1.0)


## t = 0 红 → 0.5 琥珀 → 1 绿
func _ramp(t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	if t < 0.5:
		return C_RED.lerp(C_AMBER, t / 0.5)
	return C_AMBER.lerp(C_GREEN, (t - 0.5) / 0.5)


## 把 0…100 显示成 "100%" / "87%" / "5%"，右对齐、前导位隐藏
func _set_percent(v: int) -> void:
	v = clampi(v, 0, 100)
	if v == _shown:
		return
	_shown = v
	var s := str(v)
	for i in digits.size():
		var slot := digits[i]                    # i=0 个位, 1 十位, 2 百位
		if i < s.length():
			slot.visible = true
			slot.frame = s[s.length() - 1 - i].to_int()
		else:
			slot.visible = false
