extends TextureButton

## 云雀音频探测 —— 听一下通风管里有没有东西（用户令 2026-09-02）
##
## 按钮本体 `yunque_detect_button` **是手摆在 main.tscn 里的**
## （player/cam/display_screen 底下，用的是 2F 音波探测键那套图）。
## `code/cam_map.gd` 负责给它挂这个脚本、跟着地图拖动、以及"只在风管页显示"；
## 场景里要是哪天没有它了，cam_map 会照 ECHO_POS 代码建一个顶上。
## 这个脚本只管**按下之后**。
##
## ## 一次探测
##
##     没买        -> 按钮是灰的，旁边**一直**挂着一行「先去买」（用户令）
##     买了 + 管道里有东西 -> `warning` 图标**挪到那条管子的机位按钮上**，
##                             在那儿淡入淡出 **装备等级** 次，然后挪回来
##                             **有几条管子里有东西就点亮几个**（用户令 2026-09-05）
##     买了 + 管道里没东西 -> 画面上什么都不发生
##
## **两种情况都一样要花那段"听"的时间**（用户令 2026-09-02）：
## 探测本身就是 `等级 x 2 x BLINK_FADE` 秒，这段时间里按钮点不动，
## 探没探到都一样。不然玩家能靠"点下去按钮马上又能点了"反推出管道是空的 ——
## 那等于把这件装备的冷却和结果一起泄了底。
##
## 之后再进冷却：1 级 5 秒 / 2 级 2 秒 / 3 级 0 秒。
##
## **两段是接着走的，不是并行**（2026-09-02 改）。原来并行、锁住的时间取两者
## 较大的那个；改成串行是因为按钮上方那根进度条要表示"还有多久能再用"——
## 条走满 = 能用了，这两件事必须是同一段时间，否则条满了却点不动（或反过来）。
## 一轮总时长 = 探测 + 冷却：1 级 5.68 秒、2 级 3.36 秒、3 级 2.04 秒。
##
## ## 按钮上方那一块：没装是字，装了是进度条
##
##   `hint` Label       未安装时常驻「未安装云雀回声探测系统」
##   `bar`  ProgressBar 装了之后换成它：开局是满的，一按清零，
##                      然后在那一轮总时长里慢慢走回满
##
## 两个都摆在 main.tscn 里（按钮的子节点），代码只管显隐、数值和颜色。
## **没走满时整条压暗、走满了才亮起来** —— 玩家用余光就能知道能不能再按。
##
## ## 一次可以点亮好几个感叹号（用户令 2026-09-05）
##
## 牛来妈和牛来爸**都走风管**，而且各走各的，完全可能同时在两条不同的管子里。
## 原来 `_vent_hit()` 只返回**第一条**、只闪那一个图标 —— 那样后来的那只
## 等于被前一只挡住了，玩家花了一次探测只拿到一半的情报。
##
## 现在 `_vent_hits()` 返回**所有**有东西的管子，`_scan()` 给每一条点一个
## 感叹号，一起同步闪。场景里手摆的那个 `warning` 是第 0 个，
## 不够用时按它的样子**运行时复制**（见 `_warn_slot`）——
## **绝不动手摆的那一个**，它的位置/缩放/层级仍然是唯一的样板。
##
## 两只在**同一条**管子里时只有一个感叹号：那本来就只有一条管子要报。
##
## **颜色分角色**（用户令 2026-09-05）：牛来妈那个还是手摆的正红、一个像素没动，
## 牛来爸的染成暗红（"红黑"，见 WARN_TINT）—— 一眼看得出闪的是哪一只。
##
## ## 闪的是**平板上那个** warning，不是左屏那个
##
## `player/cam/display_screen/warning` —— 手摆在 main.tscn 里，位置和缩放
## 跟这颗按钮一模一样（都是 360.86, 73.26 / 0.5），也就是**直接盖在按钮上**。
##
## 但它不会待在那儿：探到东西时**先挪到那条管子的机位按钮上**再闪
## （用户令 2026-09-02），闪完挪回原位。这样一次探测同时回答了两件事 ——
## "有没有" 和 "在哪条"，玩家不用再一条条点过去找。
##
## 原位是 `arm()` 里记下来的 `_warn_home`，**不是写死的坐标** ——
## 那个位置是手摆的，随时会动。
##
## 左屏 `left_screen_display` 底下另有一个同名的 warning，那是**蛇露头**的告警
## （`Global.snack_is_show`，还带滴滴声），跟这件装备没关系，一个字都别动。
##
## 那个图标在场景里是**默认显示**的，所以 `arm()` 里先把 alpha 压成 0 ——
## 不压的话地图上会一直挂着一个红色警告标。
##
## ## "没东西就什么都不发生"是故意的
##
## 用户给的规则里只有"有东西才闪"。加一句"管道里很安静"看着体贴，实际上
## 会把这件装备的价值抹掉一半 —— **沉默即安全**是这类恐怖游戏的通用语法，
## 玩家学会"没闪 = 没事"只要一次。而且真加了那行字，3 级（0 冷却）的玩家
## 会被一行反复弹出的提示糊住整块屏幕。
##
## ## 等级三处含义各不相同，别合并
##
##   闪几次  = 等级（1/2/3）—— 等级越高，"有东西"这件事越醒目
##   冷却    = 5 / 2 / 0 秒 —— 等级越高，越接近随时能问
##   能不能用 = 等级 > 0
##
## 看着都是"等级越高越好"，但三条是分开写的表，不是一个公式。以后单独调
## 某一档（比如 2 级冷却改成 3 秒）不用动另外两条。

const ECHO_KEY := "echo_lv"

## 探测那一下的声音（用户令 2026-09-04，素材是用户给的）。
##
## **三个场景的回声探测共用这一个**：这儿（值班室的风管探测）、
## 2F 维修室那颗音波探测键（floor2/snack.gd）、3F 的空格回声（floor3/f3_echo.gd）。
## 同一套装备在哪一层按都该是同一个声。
##
## 只在**真的开始探**那一下响：没买（等级 0）和冷却中都被 `_on_press` 前面
## 两道判断挡掉，一声不出 —— 那两种情况下什么都没发生，给声音等于骗人。
const S_ECHO := preload("res://audio/sfx/echo_ping.mp3")

## 冷却秒数，下标 = 等级。0 级用不了，占位。
const COOL := [0.0, 5.0, 2.0, 0.0]

## 进度条两档颜色（只染"已走"那一段，底槽一直是暗的）。
const C_BAR_DIM := Color(0.42, 0.37, 0.28, 1.0)     ## 还没走满
const C_BAR_FULL := Color(1.0, 0.882, 0.655, 1.0)   ## 走满了，跟提示同一个亮琥珀
const C_BAR_BG := Color(0.055, 0.075, 0.090, 1.0)
const C_BAR_EDGE := Color(0.290, 0.408, 0.431, 1.0)

## 风管机位的编号区间（跟 cam_map.VENT_FIRST 是同一件事，这儿只用来判"在不在管里"）。
const VENT_LO := 12
const VENT_HI := 15

## 场上会跑的玩偶的位置变量。**不只查妈妈**：以前只有她钻管道
## （见 i18n 的 PH_D4_03），2026-09-05 加了牛来爸，他也走 12..15。
## 这儿写死一只的话新玩偶会变成"探测不到的隐身怪"，而且不报错。
##
## `father_cow` 没买牛来爸时恒等于 3（cow_father.gd 的 _ready 会把它摆回去），
## 落在 VENT_LO..VENT_HI 之外，所以这里不用再判一次存档。
const LOC_VARS := ["toy1_loc", "cats_loc", "wolf_loc", "mama_cow", "father_cow"]

## 谁的感叹号要**染成另一个颜色**（用户令 2026-09-05：「牛爸的感叹号可以是
## 红黑色的」）。键 = LOC_VARS 里的变量名，值是乘在图标上的 `self_modulate`。
##
## 表里没有的角色用手摆那个 `warning` 自己的颜色（正红），也就是牛来妈那一档
## **一个像素都没动** —— 用户令「不要覆盖牛妈的」。
##
## 为什么用 `self_modulate` 而不是 `modulate`：闪烁那一路 tween 的是
## `modulate:a`，两者共用一个属性的话，染色会被淡出写回去。
## `self_modulate` 只作用于这个节点自己、不传给子节点，正好是"给这张图上色"。
##
## (0.60, 0.14, 0.14) 是**乘法**：图标本来就是红的，乘完变成压得很暗的暗红，
## 在深色地图上读作"红黑"，跟正红那个一眼分得开，又不会黑到看不见。
const WARN_TINT := {
	"father_cow": Color(0.60, 0.14, 0.14, 1.0),
}

## ---- 贴图 ----
##
## **场景里已经摆好的那几张一个都不动**（memory/dont-fix-user-placed-transforms）。
## main.tscn 里那颗 `yunque_detect_button` 用的是 2F 那颗音波探测键的图
## （2d/f2/sonar*.png）—— 同一件事的同一套图标，是有意的，不是随手拿的。
## 下面这三张只在**某一格是空的**时候补上，从不覆盖。
const T_NORMAL := preload("res://2d/f2/sonar.png")
const T_HOVER := preload("res://2d/f2/sonar_hover.png")
const T_OFF := preload("res://2d/f2/sonar_off.png")

## 能用 / 不能用两档**只调 modulate，不换贴图**。
## 换贴图的话就得假设场景里那几张一定是我认识的那几张，而它们是手摆的、
## 随时可能被换成别的；调色对任何一套图都成立。
const C_ON := Color(1, 1, 1, 1)
const C_OFF := Color(0.42, 0.46, 0.49, 1)

## 那行字的颜色。**比这一层通用的琥珀更亮**（用户令 2026-09-02）——
## 原来是 (0.973, 0.690, 0.376)，压在暗底的平面图上偏闷；字号又刚调小了一档，
## 不提亮的话会更不容易被注意到。往白里提，色相不动，仍然读得出是琥珀。
const C_HINT := Color(1.0, 0.882, 0.655)

## 一次淡入淡出用多久（进 / 出各一次）。
const BLINK_FADE := 0.34
## 闪的时候把警告标抬到这一层。机位按钮全是 z_index 0，抬 1 就够；
## 给 20 是留余量，这块屏上别的东西以后要是也抬了层，这个还压得住。
const WARN_Z := 20

## 那行字的字号（英文档；中文档由 I18n.ui_font_size 换算）。
##
## **2026-09-02 用户令：小 20%、更亮。** 但 20% 这个数在中文档上够不着 ——
## cjk.ttf 是 12 px 原生的点阵字，`ui_font_size` 会把换算结果**吸附到 12 的
## 整数倍**（非整数倍缩放会糊成一片，见 i18n.gd 那段）。中文能选的只有：
##
##     HINT_SIZE 18..22  -> 中文 36 px（原样，等于没改）
##     HINT_SIZE 14..17  -> 中文 24 px（-33%）
##
## 中间那档 28.8（正好 -20%）**不存在**。所以取下一档 17：
## 英文 17 px（-23%），中文 24 px（-33%），两边都还是整数倍、都不糊。
## 真要卡死 -20% 的话只能把 Label 的 scale 从 2.0 调到 1.6 —— 那是非整数倍
## 缩放，点阵字会直接糊掉，这个项目别处一律不这么干。
const HINT_SIZE := 17
const HINT_W := 460.0               ## 那行字多宽（屏幕像素）
## 按钮贴图边长（局部像素）。sonar.png 是 222x222，main.tscn 里那颗
## offset 也正好是 222 —— 用来把提示摆到按钮正下方并居中。
const BTN_PX := 222.0

## 这一轮"不能用"还剩多久。`_busy_total <= 0` 就是空闲（进度条满、按钮能点）。
var _busy_t := 0.0
var _busy_total := 0.0
var _armed := false
var _blinking := false
var _hint: Label
var _bar: ProgressBar
var _fill: StyleBoxFlat            ## 进度条"已走"那一段的样式，改颜色靠它
var _warn: Sprite2D
## 全部感叹号。`_warns[0]` 就是上面那个手摆的 `warning`，1 号往后是复制出来的。
## 懒建，见 `_warn_slot()`。
var _warns: Array[Sprite2D] = []
var _warn_home := Vector2.ZERO
var _warn_z0 := 0
## 手摆那个 `warning` 自己的颜色。没在 WARN_TINT 里点名的角色用它，
## 闪完也还原成它 —— **牛来妈走的就是这一档**（用户令：不要覆盖牛妈的）。
var _warn_tint0 := Color(1, 1, 1, 1)
## 探测声的播放器。见 `_beep()`。
var _sfx: AudioStreamPlayer


func _ready() -> void:
	arm()


## 初始化。**必须能被外面手动调一次**（`cam_map._setup_echo_btn`）。
##
## 踩过的坑：给一个**已经在场景树里**的节点 `set_script()`，Godot 只会跑脚本的
## `_init`，**不会补一次 `_ready`** —— 贴图和 `pressed.connect` 一个都不会发生，
## 按钮画得好好的、点了完全没反应，而且不报任何错。
## 所以初始化全放这儿，`_ready` 只是其中一条入口，重复调也安全。
func arm() -> void:
	if _armed:
		return
	_armed = true
	# 只补空位，不覆盖场景里摆好的
	if texture_normal == null:
		texture_normal = T_NORMAL
	if texture_hover == null:
		texture_hover = T_HOVER
	if texture_pressed == null:
		texture_pressed = texture_hover
	if texture_disabled == null:
		texture_disabled = T_OFF
	if not pressed.is_connected(_on_press):
		pressed.connect(_on_press)
	# 平板上那个警告标：跟这颗按钮是兄弟节点（都挂在 display_screen 底下）。
	_warn = get_parent().get_node_or_null(^"warning") as Sprite2D
	if _warn:
		_warn_home = _warn.position   # 手摆的原位，闪完要还回去
		_warn_z0 = _warn.z_index
		_warn_tint0 = _warn.self_modulate
		_warn.modulate.a = 0.0        # 场景里它默认是显示的，先压掉
	else:
		push_warning("echo: display_screen 底下没有 warning，探到了也闪不出来")
	_build_hint()
	_build_bar()
	I18n.locale_changed.connect(_on_locale)
	_refresh()


func _exit_tree() -> void:
	# I18n 是 autoload，活得比场景久 —— 不断开的话下一次切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply_hint_style()
	_refresh()


## 没买的时候**不 disable**，只调暗。
##
## `disabled = true` 的 BaseButton 收不到 pressed —— 那样"点了提示去买"
## 就永远不会发生，玩家看到的是一颗彻底的死键。冷却中才真 disable，
## 因为那时候不需要解释，等一下就好了。
func _refresh() -> void:
	var lv := _level()
	# **一轮 = 探测 + 冷却，中间不解锁**。用同一个 `_busy_total` 判，
	# 跟按钮上方那根进度条读的是同一个数 —— 条走满和按钮解锁必须同时发生。
	var busy := _busy_total > 0.0
	disabled = busy
	# **必须是 self_modulate 不是 modulate**（2026-09-02 踩过）：
	# `modulate` 会往下传给子节点，而那行提示正是这颗按钮的子节点 ——
	# 没买时按钮调暗，提示跟着被乘暗一遍（0.42 倍），刚调亮的字反而更看不清。
	# `self_modulate` 只作用于节点自己，子节点不受影响。
	self_modulate = C_ON if (lv > 0 and not busy) else C_OFF
	# **没买就一直挂着那行字**（用户令 2026-09-02，原来是点一下弹 2.6 秒）。
	# 常驻的好处：玩家翻到风管页就知道这颗键要花钱买，不用先点一下才知道；
	# 买了之后它自己消失，不用额外通知。
	# 没装是那行字，装了是进度条 —— 同一块地方，只露一个。
	if _hint:
		_hint.text = tr("ECHO_NEED")
		_hint.visible = lv <= 0
	if _bar:
		_bar.visible = lv > 0
		_sync_bar()


func _level() -> int:
	return int(PlayersData.level(ECHO_KEY))


func _on_press() -> void:
	# 冷却中 / 正在闪都不受理。`disabled` 已经挡住了鼠标，这一句挡的是
	# 代码或键盘直接触发 pressed 的路子。
	if _busy_total > 0.0:
		return
	var lv := _level()
	if lv <= 0:
		# 没买。**这儿什么都不用做** —— 那行「先去买」是常驻的（见 _refresh），
		# 翻到这一页就看得见，不需要点一下才告诉他。
		return
	var hits := _vent_hits()
	print("[echo] 探测：等级 %d  %s" % [lv,
			("有东西：%s" % str(hits)) if not hits.is_empty() else "管道里没东西"])
	# 进度条**当场清零**，然后在这一轮总时长里走回满（用户令 2026-09-02）。
	# 总时长 = 探测 + 冷却，跟按钮解锁是同一段时间 —— 见文件头。
	_beep()
	_busy_t = 0.0
	var scan := float(lv) * 2.0 * BLINK_FADE
	_busy_total = scan + COOL[clampi(lv, 0, COOL.size() - 1)]
	_refresh()
	# **不管探没探到都要走一遍**：没探到时只是不显示图标，时间照花。
	_scan(lv, hits)


## 响一声。播放器**懒建**、每次 `is_instance_valid` 过一遍 —— 这颗按钮是
## cam_map 用 `set_script` 挂上来的，甚至可能是它代码新建的，生命周期不归自己管
## （见文件头）。同 left_screen_display.gd 的 `_warn_beep`。
func _beep() -> void:
	if not is_instance_valid(_sfx):
		_sfx = AudioStreamPlayer.new()
		_sfx.name = "sfx"
		_sfx.stream = S_ECHO
		add_child(_sfx)
	_sfx.play()


## 管道里有东西的全部机位 —— 每项是 `[机位号(12..15), LOC_VARS 里的变量名]`，
## 没有就是空数组。变量名是用来查 `WARN_TINT` 的（谁的感叹号是什么颜色）。
##
## **去重按机位**：两只挤在同一条管子里时那条只报一次 —— 一条管子一个感叹号，
## 颜色归先扫到的那只（LOC_VARS 顺序，牛来妈在前）。
func _vent_hits() -> Array:
	var out: Array = []
	var seen: Array[int] = []
	for k in LOC_VARS:
		var n := int(Global.get(k))
		if n >= VENT_LO and n <= VENT_HI and not seen.has(n):
			seen.append(n)
			out.append([n, k])          # [机位号, 是谁] —— 颜色按后者查
	return out


## 第 i 个感叹号。第 0 个**就是场景里手摆的那个** `warning`，
## 之后的按它的样子现场复制。
##
## ## 为什么复制而不是在场景里多摆几个
##
## 那个 warning 是手摆的（位置 / 缩放 / 层级都跟这颗按钮对过），
## 在 main.tscn 里再摆三个一模一样的，等于把同一份数据抄四遍 ——
## 以后调一个忘了调另外三个，屏幕上就会出现大小不一的感叹号。
## 复制则天然跟着样板走：改手摆那一个，四个一起变。
## **复制品从不改样板本身**（memory/dont-fix-user-placed-transforms）。
##
## 懒建：绝大多数时候管里最多一只，第二个图标一辈子不会被建出来。
func _warn_slot(i: int) -> Sprite2D:
	if _warn == null:
		return null
	if _warns.is_empty():
		_warns.append(_warn)
	while _warns.size() <= i:
		var d := Sprite2D.new()
		d.name = "warning_echo_%d" % _warns.size()
		# 逐项照抄，不用 duplicate()：那个会把脚本、分组、信号连接一起带过来，
		# 而这只是一张图。
		d.texture = _warn.texture
		d.centered = _warn.centered
		d.offset = _warn.offset
		d.scale = _warn.scale
		d.hframes = _warn.hframes
		d.vframes = _warn.vframes
		d.frame = _warn.frame
		d.self_modulate = _warn_tint0
		d.modulate = _warn.modulate
		d.modulate.a = 0.0
		d.position = _warn_home
		d.z_index = _warn_z0
		d.visible = false
		_warn.get_parent().add_child(d)
		_warns.append(d)
	return _warns[i]


## 一次探测。`cams` 非空就是探到了（每条管子上点一个感叹号、一起闪 `times` 次），
## 空数组是没探到 —— **一样占满同样长的时间，只是不显示图标**。
##
## 正在闪的时候再叫一次直接忽略 —— 3 级是 0 冷却，玩家可以连点，
## 不挡的话两条协程会抢同一批 modulate.a，图标会抽。
func _scan(times: int, hits: Array) -> void:
	if _blinking or times <= 0:
		return
	_blinking = true
	# 探到几条就取几个图标，摆到各自那颗机位按钮上。
	var marks: Array[Sprite2D] = []
	for i in hits.size():
		var m := _warn_slot(i)
		if m == null:
			break                     # 场景里根本没有 warning，只能空等
		# **每次都重新上色**：同一个图标这一轮给牛来爸、下一轮可能给牛来妈，
		# 不重设的话上一轮的暗红会赖着不走。
		m.self_modulate = WARN_TINT.get(String(hits[i][1]), _warn_tint0)
		m.position = _btn_center(int(hits[i][0]))
		# **必须抬到机位按钮上面**。风管那 4 颗按钮是 cam_map 代码建的，
		# 进场景树比 `warning` 晚 = 画在它上面；不抬的话警告标整个躲在按钮
		# 底板后面，alpha 明明是 1、屏幕上什么都看不见（第一版就是这样）。
		m.z_index = WARN_Z
		m.visible = true
		marks.append(m)
	for i in times * 2:               # 一次淡入 + 一次淡出 = 两段
		if not is_inside_tree():
			_blinking = false
			return
		if marks.is_empty():
			# 没探到就只是等同样久。**不能直接 return** —— 那样"按下去马上又能点"
			# 本身就成了一条信息：管道是空的。
			await get_tree().create_timer(BLINK_FADE).timeout
			continue
		# 几个图标**同步**闪：一个 Tween 开并行，而不是一个图标一个 Tween
		# 各自 await —— 那样第二个会等第一个走完，两个感叹号就错拍了。
		var tw := create_tween()
		tw.set_parallel(true)
		var a := 1.0 if i % 2 == 0 else 0.0
		for m in marks:
			if is_instance_valid(m):
				tw.tween_property(m, "modulate:a", a, BLINK_FADE) 						.set_trans(Tween.TRANS_SINE)
		await tw.finished
	for m in marks:
		if not is_instance_valid(m):
			continue
		m.modulate.a = 0.0            # 闪完必须归零，不然它会一直挂在地图上
		m.position = _warn_home       # 挪回手摆的那个位置
		m.z_index = _warn_z0          # 层级也还回去，不留痕迹
		m.self_modulate = _warn_tint0 # 颜色也还原，别把暗红留给下一轮
	_blinking = false


## 某个机位按钮的**中心**在 display_screen 里的坐标。
##
## 读按钮节点当场的位置，不读 cam_map.VENT_BTN 那张表 —— 地图是能拖的，
## 拖完按钮全都跟着走了，读表的话警告标会飞到地图原来在的地方。
##
## 按钮是 Control（原点在左上角），警告标是 Sprite2D（原点在中心），
## 所以要补半个按钮的偏移；`size` 是贴图原始尺寸，得再乘按钮自己的 scale。
func _btn_center(cam: int) -> Vector2:
	var b := get_parent().get_node_or_null(NodePath("cam%02d" % cam)) as Control
	if b == null:
		push_warning("echo: 找不到 cam%02d 那颗按钮，警告标只好留在原位" % cam)
		return _warn_home
	var sz := b.size
	if sz.x < 1.0 or sz.y < 1.0:
		# 风管那 4 颗是 cam_map 代码建的，贴图是后来才塞进去的 ——
		# 布局还没跑过的时候 `size` 是 (0,0)，直接用的话警告标会钉在
		# 按钮**左上角**而不是中心（第一版就是这样，偏了半颗按钮）。
		# 退回按贴图算：TextureButton 没 ignore_texture_size 时尺寸就是贴图尺寸。
		var t := (b as TextureButton).texture_normal if b is TextureButton else null
		sz = t.get_size() if t != null else Vector2.ZERO
	return b.position + sz * b.scale * 0.5


## 进度条 + 解锁**由这一个计时推着走**，不再用协程等冷却。
##
## 一个来源好过两个：原来"能不能点"归 `_cooldown` 的协程管、进度条要另算一份，
## 两边的时长只要有一处对不上就会出现"条满了却点不动"。现在两者读同一个数。
func _process(dt: float) -> void:
	if _busy_total <= 0.0:
		return
	_busy_t += dt
	if _busy_t >= _busy_total:
		_busy_t = 0.0
		_busy_total = 0.0
		_refresh()                    # 走满：解锁 + 进度条亮起来
		return
	_sync_bar()


## 把当前进度写进条里，并按"满没满"换颜色。
func _sync_bar() -> void:
	if _bar == null:
		return
	var k := 1.0 if _busy_total <= 0.0 else clampf(_busy_t / _busy_total, 0.0, 1.0)
	_bar.value = k
	if _fill:
		_fill.bg_color = C_BAR_FULL if k >= 1.0 else C_BAR_DIM


## 进度条：场景里有就用场景里的（main.tscn 的 `yunque_detect_button/bar`），
## 没有才代码建。**样式一律代码给** —— StyleBox 写进 .tscn 要拖一串 sub_resource，
## 改个颜色还得开编辑器；而这条的颜色本来就是跟着状态变的（同 fix_tasks/reboot.gd）。
func _build_bar() -> void:
	_bar = get_node_or_null(^"bar") as ProgressBar
	if _bar == null:
		_bar = ProgressBar.new()
		_bar.name = "bar"
		add_child(_bar)
		# 跟按钮**同宽**、摆在它正上方。
		# 不跟提示那行同宽（460）：那一条比按钮宽一倍多，做成进度条上屏
		# 有 810 像素，比整张平面图还长，一眼看不出它属于这颗键。
		var sc: float = scale.x if absf(scale.x) > 0.01 else 1.0
		_bar.scale = Vector2(1.0 / sc, 1.0 / sc)
		# **左右跟按钮对齐**：条自己缩放了 1/sc，所以局部宽给 BTN_PX * sc
		# 之后画出来正好是 BTN_PX，跟按钮同宽同起点（用户令 2026-09-02）。
		_bar.size = Vector2(BTN_PX * sc, 10.0)
		_bar.position = Vector2(0.0, -30.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.show_percentage = false
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.0                   # 不吸附，走起来才是连续的
	_bar.add_theme_stylebox_override("background", _sb(C_BAR_BG, C_BAR_EDGE))
	_fill = _sb(C_BAR_FULL, Color(0, 0, 0, 0))
	_bar.add_theme_stylebox_override("fill", _fill)


func _sb(fill: Color, edge: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(3)
	if edge.a > 0.0:
		b.set_border_width_all(2)
		b.border_color = edge
	return b


# ============================================================ 那行提示
## 那行「未安装…」。
##
## **场景里有就用场景里的**（main.tscn 里 `yunque_detect_button/hint`，
## 摆在按钮**上方**）—— 用户令 2026-09-02「挂到 godot 里面」，
## 这样版面在编辑器里看得见、拖得动，不用回来改代码。
## 找不到才代码建一个顶上（比如有人把它删了）。
##
## 场景里那块**位置和缩放一个字都不改**：它是手摆的
## （见 memory/dont-fix-user-placed-transforms）。代码只管文字、显隐和字体。
func _build_hint() -> void:
	var found := get_node_or_null(^"hint") as Label
	if found != null:
		_hint = found
		_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_apply_hint_style()
		return
	_hint = Label.new()
	_hint.name = "hint"
	_hint.visible = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 挂在按钮底下 = 跟着按钮一起动、一起显示/隐藏，不用再记一份坐标。
	# 比按钮宽一大截、摆在它下面：这行字比按钮长得多，跟按钮同宽会挤成三行。
	add_child(_hint)
	# **反向抵消按钮自己的缩放**。场景里那颗是 scale 0.5 摆的（手摆的，不动它），
	# 子节点会继承 —— 不抵消的话这行字上屏只有一半大，实测糊成一条看不清的灰线。
	# 抵消之后 size / font_size 都按**屏幕像素**给，跟按钮摆多大无关。
	var s: float = scale.x if absf(scale.x) > 0.01 else 1.0
	_hint.scale = Vector2(1.0 / s, 1.0 / s)
	# **高度只留一行**。这行字挂在按钮正下方，而按钮（手摆的）就落在平面图
	# 中间，再往下 60 像素就压到 CAM 14 / CAM 15 那两颗风管键上了 ——
	# 折成两行的话第二行正好盖住它们，那两颗是能点的。
	# 文案也跟着收短到一行放得下（ui.csv 的 ECHO_NEED）。
	_hint.size = Vector2(HINT_W, 34.0)
	# 摆在按钮**上方**、左右居中（用户令 2026-09-02，原来在下方）。
	# 下方那条空当被 CAM 14 / CAM 15 两颗风管键占着，字压上去会挡住能点的东西。
	# 按钮上屏是 BTN_PX * s 宽，这行字是 HINT_W 宽，差值折半再除以 s 换回局部坐标。
	_hint.position = Vector2((BTN_PX * s - HINT_W) * 0.5 / s,
			-(34.0 + 6.0) / s)
	_apply_hint_style()


## 字体 / 字号 / 颜色。**切语言要重新调一次** —— 两套字体的字号不一样。
func _apply_hint_style() -> void:
	if _hint == null:
		return
	var f := I18n.ui_font()
	if f:
		_hint.add_theme_font_override("font", f)
	else:
		# ui_font() 返回 null 表示"用引擎默认字体"，override 一个 null
		# 会被当成"没有字体"（同 staff.gd / night_badge.gd）。
		_hint.remove_theme_font_override("font")
	_hint.add_theme_font_size_override("font_size", I18n.ui_font_size(HINT_SIZE))
	_hint.add_theme_color_override("font_color", C_HINT)
