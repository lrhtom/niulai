extends Node2D

## custom_night.tscn 的根 —— 自定义夜晚
##
## 五只玩偶各给一个 0…20 的难度，**直接写进 Global 的五个 *_speed**，
## 然后照常 start_night(1) 进主场景。
##
## 为什么"直接写 Global"就够了：每只玩偶的脚本开头是
## `var speed := Global.<xxx>_speed`，那是**节点初始化时**求值的，
## 而主场景是点了 START 之后才加载的 —— 所以这里写完再切场景，
## 五只拿到的就是这一屏设的值。（反过来，游戏中途改 Global 是没用的。）
##
## 底图 2d/screen/custom_night.png 由 art/svg/gen_custom_night.py 出，
## 上面**除了大标题 CUSTOM NIGHT，一个字都没有** —— 凹槽、卡片框、两条横线
## 而已。屏幕上其余所有的字都是场景里的 Label，全部走 `tr()`
## （2026-08-28 用户令「主界面的字体引擎里面可以编辑的」+ 2026-08-29
## 「任何界面文字都必须是 Label 节点 + tr()，不许烤进 PNG」）：
##
##     五个名字 *_name      CN_NIULAI / CN_LEOPARD / CN_WOLF / CN_LIULAI_MA / CN_SNAKE
##     五个数字 *_num       不翻译（数字没有语言之分），但字体跟着 locale 换
##     副标题   sub         CN_SUBHEAD
##     页脚提示 hint        CN_HINT
##     三颗按钮 */label     CN_BACK / CN_ALL20 / CN_START
##
## 英文那一档用的字体是 art/svg/gen_font.py 从**同一套 5x7 字模**导出的
## res://2d/ui/font/term5x7.fnt，所以字形跟烤进底图的标题完全一致，
## 但文案和位置在编辑器里就能改，不用回 Python 重出图。
##
## **font_size 只能用 56 的整数倍**（56 / 112 / …）：点阵字没有抗锯齿余地，
## 非整数倍缩放会糊。中文那一档（cjk.ttf @96）由 I18n.ui_font_size() 换算。
##
## 行序、坐标、Global 属性名三者都以 gen_custom_night.ROWS 为准 ——
## 那个脚本跑完会把每张卡的槽位坐标和每个 Label 的框打印出来，场景里照抄。
##
## 底下三颗按钮：BACK（放弃）/ ALL 20（一键拉满）/ START NIGHT（写回并开局）。
##
## ## 2026-08-29：中文名字下沉压住数字的那个 bug
##
## 症状：切到中文，五个角色名往下掉，盖住底下的 01 和 -/+ 按钮。
##
## 根因**不在代码里**，在版面上。Godot 的 Label 垂直居中是**按行高居中**的，
## 而两套字的行高差 1.5 倍：
##
##     term5x7.fnt @56 : ascent 56 + descent 8  = 行高 64，墨迹 = 行顶 +0  .. +56
##     cjk.ttf     @96 : ascent 80 + descent 16 = 行高 96，墨迹 = 行顶 +8  .. +96
##
## 旧版名字框只有 56 高（654..710），英文塞得下（墨迹 650..706），
## 中文一行汉字的墨迹是 **642..730、88 px 高**，直接盖到下面 714 起的数字槽上。
##
## **解法是把卡片版面加高重出底图**，不是缩字号 —— 56↔96 是全项目定死的配对档
## （cjk 原生 12px，96/12 = 8 = term5x7 导出时的 SCALE，两者 ASCII 步进都是 48），
## 缩了就跟标题屏 / 帮助页 / 设置页全部对不齐。先量过"光靠代码调框够不够"：
## 头像槽底到中文数字墨迹顶之间只有 78 px，而中文名字要 88 px，**物理上腾不出来**。
## 新版名字框是 96 高（= 中文一行的行高），中英两种字的墨迹都落在框里，
## 场景里那五个框的 offset 是 gen_custom_night.py 算出来打印的，照抄的。
##
## ## 2026-09-12：底板不再是死的（用户令「全加」动态背景）
##
## 底图那张 2560x1600 的凹槽板一动不动，中间还空着一大片。加了两层，
## **都压在 bg 之上、所有字和按钮之下**：
##
##   `code/fx/terminal_fx.gd` 的 `panel` 档 —— 扫描线漂得比别的终端屏快
##   （26 px/s）再加一道循环亮带，读作"数据在过"。参数跟另外六块终端屏
##   共用一张 PRESETS 表，改那一张七屏一起变。
##
##   `code/fx/card_max_fx.gd` —— **某只调到 20 的时候那张卡给反馈**：
##   刚推到顶的那一下头像轻轻抖一下，之后边框一直慢慢红着脉动。
##   能调的那几只全 20 就是「经理升职考核」（`_is_exam_set()`），
##   原来只有底下 ALL 20 那颗键会亮，逐张没有确认；现在到顶当场就说。
##   刷新的入口只有一个：`_refresh()` 末尾（跟 ALL 20 那颗键同一处）。
##
## 两层都只管画面，`_val` / Global / 存档一个字都没碰。

## 难度范围 0…20（2026-08-29 用户令，**推翻了 8-28 那条"下限是 1"**）。
##
## 0 的含义是"这只整晚根本不动"。之所以现在安全：五只的脚本
## （toy1 / cats / wolf / mama_caw / snack）唯一的入口都是 `_ready()` 里的
## `if speed > 0: moves(...)`，speed=0 时那台状态机压根不启动。
## **这条不是巧合、是这次改范围之前逐个核过的**，尤其 mama_caw.moves() 里
## 有一句 `1000/(speed*(1+Global.hour/10.0))` —— 真让 speed=0 走进去就是
## 除零得 INF、while 永远出不来、整个游戏卡死。它在 `if speed>0` 里面，
## 够不着。以后谁要给这五个脚本加新的 moves() 入口，先想一遍 speed=0。
##
## 跟 gen_custom_night.DIFF_MIN/MAX 对齐；屏幕上那两行提示
## （CN_SUBHEAD / CN_HINT）里的 0 和 20 是写死的字面量，改范围要一起改。
const DIFF_MIN := 0
## 离场淡黑用多久。**3.0 跟 start.gd / settings.gd / staff.gd 的 LEAVE_FADE
## 是同一个数**：这一屏进来时是 `black_out(1.0)` 淡入的，出去却硬切，
## 自己跟自己不对称（用户令 2026-09-02 补上）。
const LEAVE_FADE := 3.0

const DIFF_MAX := 20

## 按住 -/+ 连发。先等 HOLD_DELAY 再开始，之后每 HOLD_RATE 加减一档。
## **必须有那个前摇**：没有的话想点一下加一档，手稍慢就跳了三四档。
## 0.40 / 0.055 => 按住 1.5 秒正好从 0 走到 20（20 档 x 0.055 + 0.40 = 1.50 秒）。
const HOLD_DELAY := 0.40
const HOLD_RATE := 0.055

## 顺序**必须**跟 gen_custom_night.ROWS 一致（底图上的行序就是那个）。
## 每一项：[场景里的节点名前缀, Global 里的属性名, i18n/ui.csv 里的翻译 key]
##
## **第三列跟前两列对不上是故意的**：节点名是按美术那边的角色代号起的
## （`cats` / `cow`），翻译 key 走的是显示名（`CN_LEOPARD` / `CN_LIULAI_MA`）。
## 两套名字历史上就不一样，与其改一边去将就另一边（要动 gen_custom_night.py
## 和一堆贴图文件名），不如在这张表里把对应关系写死一次。
const ROWS := [
	["niulai", "toy1_speed", "CN_NIULAI"],
	["cats", "cats_speed", "CN_LEOPARD"],
	["wolf", "wolf_speed", "CN_WOLF"],
	["cow", "mama_speed", "CN_LIULAI_MA"],
	["snack", "snack_speed", "CN_SNAKE"],
	# **属性名是 `father_speed`，不是 `papa_speed`。** 值班室里读它的是
	# code/cow_father.gd（`var speed := Global.father_speed`），而那个脚本、
	# 那个节点、Global 里那两个变量用的都是"father"这套名字。
	# 一个角色只留一个属性名 —— 两个名字迟早会有一处忘了改。
	["papa", "father_speed", "CN_PAPA"],
]

## **要先在商店买了才能调的行**：ROWS 的节点名前缀 -> PlayersData 里的旗标名
## （用户令 2026-09-05：「如果用户还没有买，那么就不可编辑难度，
## 并且名字和头像都是一个问号」）。
##
## 做成一张表而不是写死一句 `if i == 5`：商店里跟角色挂钩的商品有三件
## （papa / 牛来升级系统 / agent牛来），哪天再有一件解锁一个角色，
## 在这儿加一行就行，别的地方一个字都不用动。
## （2026-09-10 起三件都有正式说明了，没有「???」了 —— 见 ui.csv 的 SHP_D_*。）
const LOCKED := {"papa": "papa"}

## 没解锁时头像换成这张问号。**跟商店那颗占位图同一个画法**
## （琥珀色的钩 + 点），所以"这东西你还没有"在两屏是同一个视觉语言。
const LOCK_FACE := preload("res://2d/ui/portrait/unknown.png")

## 没解锁时名字显示的 key。`?` 在 term5x7.fnt 里是有字模的（char id=63），
## 英文那档不会出豆腐块 —— 这套点阵字只有 69 个字形，加字前得先查。
const LOCK_NAME := "CN_LOCKED"

## ## 牛来升级系统那颗开关（用户令 2026-09-07）
##
## 原话：「如果买了后**自定义夜和商店的升级牛来页面**会有是否打开升级牛来的
## 选择（**并且共享状态，控制同一个值**）」+「自定义夜如果打开了牛来升级系统，
## **头像会变成成年牛来**」。
##
## 共享的那个值是存档里的 `niulai_on`，`code/os/app_shop.gd` 那边读写的是同一个键
## （2026-09-07 商店从 `shop.tscn` 搬进了牛来 OS 的窗口，键没变）；
## 这一屏只是它的第二个入口。判定"这一夜算不算升级体"统一走
## `Global.niulai_up()`（买了 + 开着）。
##
## **它跟这一屏别的东西不是一类**，所以规矩也不一样：
##   · 五只的难度、三条特权、时间法则都是"这一把想怎么玩"，退出即忘、
##     点 BACK 就作废；
##   · 这颗开关是**存档里的设置**，按下去当场写盘，点 BACK 也不会回滚 ——
##     它必须跟商店那一页永远一致，那才叫"共享状态"。
##
## 没买（存档 `niulai` 为 false）时整颗按钮**藏起来**，不是禁用 ——
## 「买了后才会有这个选择」是用户的原话，没买就不该有这一栏。
const UP_FLAG := "niulai_on"
const UP_BOUGHT := "niulai"

## ## 它摆在哪（2026-09-07，第一版摆错过一次）
##
## `up_toggle` 在 .tscn 里占的是**原来页脚提示那条带**（y 1394..1498），
## 页脚提示（`hint`）整体让到最底下 1500..1596。
##
## 第一版是反过来的：开关放最底下 1500..1594、hint 不动。**结果被切了一半** ——
## 中文那档字号是 cjk@96，一行的行高就是 96，而 1600 的视口底下只剩 100 px，
## 加上 StyleBox 的内边距就顶出去了。`hint` 是单行短句、上下居中，
## 挪到那条带里反而放得下（墨迹 88 < 96）。
##
## **hint 的挪动是运行时做的**（`_refresh_up()`），.tscn 里仍然是原来的
## 1402..1498：没买升级系统的玩家看不见那颗开关，页脚也就不该无缘无故
## 掉到屏幕最底下、上面空一条。
const HINT_Y_HIGH := 1402.0    ## 没有开关时：页脚在原位
const HINT_Y_LOW := 1500.0     ## 有开关时：让出 1394..1498 那条带
const HINT_H := 96.0           ## 一行 cjk@96 的行高

## 打开升级之后牛来那张卡的头像。**只换头像，不换名字** ——
## 用户令只说了头像；它本来也还是牛来，不是第六只玩偶。
const FACE_NIULAI := preload("res://2d/ui/portrait/niulai.png")
const FACE_NIULAI_UP := preload("res://2d/ui/portrait/niulai_adult.png")

## **`I18N` 是 preload 的脚本，不是那个 autoload。** 常量表达式里写不了
## `I18n.FONT_SIZE_BODY` —— autoload 是运行时挂在场景树上的节点，编译期折叠不了。
## preload 脚本资源之后就能当普通类访问它的 const，字号仍然只有 i18n.gd 一个出处。
## 运行时的方法调用照旧用 autoload `I18n`。跟 settings.gd 一个路子。
const I18N := preload("res://code/i18n.gd")

## 底板上那两层动态（见文件头）。
const TERM_FX := preload("res://code/fx/terminal_fx.gd")
const CARD_FX := preload("res://code/fx/card_max_fx.gd")

## 除了五个角色名之外，这一屏还有的**受管文字**：节点路径 -> i18n/ui.csv 的 key。
##
## 三颗按钮的 Label **挂在按钮里面**（`back/label` 这样），不是并排的兄弟节点 ——
## 按钮一挪字跟着走，改版面不用改两处坐标。范式抄 code/start.gd。
##
## 它们在 .tscn 里全都是 `mouse_filter = 2`（MOUSE_FILTER_IGNORE）。
## **这条不能改**：Label 铺满整颗按钮，只要它不是 IGNORE，鼠标事件就停在 Label 上，
## 底下的 TextureButton 一次都收不到，表现是"按钮画得好好的，点了没反应"。
##
## 副标题和页脚提示的两条 key 是 2026-08-29 新加的（原来烤在底图里）。
## **`CN_HINT` 的英文那一列只用得到 `空格 - 0-9 A-Z`**，都在 term5x7.fnt
## 那 69 个字形里 —— 那套点阵字**没有 `%` 也没有逗号**，英文文案里出现就是豆腐块。
const LABELS := {
	"sub": "CN_SUBHEAD",
	"hint": "CN_HINT",
	"back/label": "CN_BACK",
	"all20/label": "CN_ALL20",
	"start/label": "CN_START",
}

## 按钮文字的两档颜色。字搬到 Label 之后 hover 的高亮**丢了一半**：
## 底板贴图有 normal / hover 两张，会自己换；字不在贴图里了，
## 不手动改就只有框亮、字不亮，看着像只有半边响应。
## 两个值跟 code/start.gd 的 LBL_INK / LBL_HOT 完全一致 —— 同一套按钮，
## 两屏的 hover 手感不该不一样。
## 存档脚本 preload 一份**当类型用**：常量表达式里写不了 `PlayersData.Rank`，
## autoload 是运行时挂在树上的节点，编译期折叠不了。
const PDATA := preload("res://code/players_data.gd")

## 老板视察模式要什么级别（用户令 2026-08-29）。
const BOSS_RANK := PDATA.Rank.BOSS

## 第 1 页那五张卡的全部节点名前缀 —— 翻到第 2 页要整批收起来。
## **从 ROWS 推**而不是再手写一遍五个名字：加一只玩偶时只改 ROWS 一处。
const CARD_PARTS := ["_face", "_name", "_minus", "_num", "_plus"]

## 第 2 页的节点。`all20` 只对第 1 页有意义，所以它跟着第 1 页一起收。
## 第 2 页的节点。`all20` 只对第 1 页有意义，所以它跟着第 1 页一起收。
const P2_NODES := ["boss_state", "perk0", "perk0_val",
		"perk1", "perk1_val", "perk2", "perk2_val",
		"perk3_name", "perk3_sl", "perk3_val"]

## ## 三条特权
##
## **一条一颗开关，各开各的**（用户令 2026-08-29 改的；原来是一颗总开关
## 一次全开）。每条：[名字的翻译 key, Global.cheat 里的键, 做没做]。
##
## 第三列「做没做」是给还没实现的特权留的闸：false 的那条按钮永远是灰的、
## 值写「敬请期待」，而且 _apply_cheat 不会把它漏进 Global.cheat。
## 三条现在都是 true —— `auto_shift`（优秀员工代打）2026-09-10 做出来了，
## 逻辑在 code/auto_shift.gd，由 player.gd 按这个开关代码建。
## 时间法则那根滑条的两头（真实秒 / 一个游戏小时）。**5 秒是下限不是 0**：
## 一小时 0 秒的话 global.gd 里 `while hour_t >= hour_seconds` 会变成死循环，
## 而且 `hour_t / hour_seconds` 直接除零。
const TIME_MIN := 5.0
const TIME_MAX := 60.0

const PERKS := [
	["CN_PERK_POWER", "countless_power", true],
	["CN_PERK_RADAR", "mind_with_toy", true],
	["CN_PERK_AUTO", "auto_shift", true],
]

const LBL_INK := Color(0.5882, 0.8039, 0.8235)      # (150,205,210) 青蓝
const LBL_HOT := Color(1.0, 0.8392, 0.5882)         # (255,214,150) 琥珀
const LBL_DIM := Color(0.2902, 0.4078, 0.4314)      # (74,104,110) 暗青：关着 / 没做
const LBL_BAD := Color(0.85, 0.28, 0.26)            # 红：权限不够

## 每一行当前的难度。**长度跟着 ROWS 走，别手写字面量** ——
## 2026-09-05 加牛来爸时这儿还是 `[1, 1, 1, 1, 1]`，第 6 行一写就
## `Invalid assignment of index '5'`，而且是在 `_ready` 里炸，
## 后面接信号、上锁全都没跑到，界面看着"改了等于没改"。
var _val: Array[int] = []

## 正按着的那一颗：行号 + 方向（+1 / -1）。_dir 为 0 表示没人按着。
## 现在翻到第几页（0 = 五只的难度，1 = 老板视察模式）。
var _page := 0

## 三条特权各自开没开。**不进存档**（跟五只的难度一样，是「这一把想怎么玩」，
## 不是玩家的进度）—— 退出这一屏就忘，下次进来默认全关。
var _perk: Array[bool] = [false, false, false]

## 时间法则：一个游戏小时几秒。**跟三条特权一样不进存档**，退出这一屏就忘。
## 出厂值直接读 Global 的常量，别在这儿再写一个 60。
var _hour_sec := Global.HOUR_SECONDS_DEFAULT

## 正在离场。两颗按钮共用一个闸：黑幕那 3 秒里 black_in_out 自带的
## input_block 已经挡着鼠标了，但键盘和信号还能进来，点两下会淡两次。
var _leaving := false

var _hold_row := -1
var _hold_dir := 0
var _hold_t := 0.0

## 到顶那张卡的反馈层（见文件头）。**可能是 null** —— 场景被改坏时
## `_build_card_fx()` 会拿不到节点，后面所有调用都判空。
var _card_fx: Node2D


func _ready() -> void:
	# 进场淡出：标题屏点 CUSTOM 是 3 秒淡入到全黑，这边接上 1 秒淡出。
	# 这一秒里黑幕还挡着鼠标，加减档的按钮点不动 —— 正好，别让人在过场里乱按。
	$black_in_out.black_out(1.0)
	# 底板上那层「数据在过」（见文件头）。**摆在 1 号位** = bg 之上、
	# 所有 Label 和按钮之下；`black_in_out` 是最后一个孩子，照样盖在它上面，
	# 所以开场那 1 秒的淡出仍然是从全黑里出来的。
	TERM_FX.attach(self, "panel", 1)
	# 开屏先把 Global 里现在的值读回来 —— 从主菜单进来是默认的 1，
	# 玩完一局再进来是上次设的，不会被清零。
	_val.resize(ROWS.size())
	for i in ROWS.size():
		_val[i] = clampi(int(round(Global.get(ROWS[i][1]))), DIFF_MIN, DIFF_MAX)
		var minus := _btn(ROWS[i][0] + "_minus")
		var plus := _btn(ROWS[i][0] + "_plus")
		# bind(i) 把行号绑进回调，五行共用同两个函数，不用写十个。
		#
		# **接 button_down / button_up，不接 pressed**：pressed 是"按下再抬起"
		# 才发的，接它就只能点一下加一档，按住没反应。button_down 一按就发，
		# 抬手时 button_up 收尾 —— 而且鼠标滑出按钮外面再松开，button_up 照样
		# 会发（BaseButton 是按"这次按压结束"算的），不会卡在连发状态。
		if minus:
			minus.button_down.connect(_on_press.bind(i, -1))
			minus.button_up.connect(_on_release)
		if plus:
			plus.button_down.connect(_on_press.bind(i, 1))
			plus.button_up.connect(_on_release)
	var back := _btn("back")
	if back:
		back.pressed.connect(_on_back)
	var all20 := _btn("all20")
	if all20:
		all20.pressed.connect(_on_all_max)
	var start := _btn("start")
	if start:
		start.pressed.connect(_on_start)
	# **接完信号再上锁**：`_enforce_locks()` 要把按钮设成 disabled，
	# 而上面那个循环是无差别接信号的。反过来的话锁会被后接的信号覆盖掉。
	_enforce_locks()
	# **排在 `_enforce_locks()` 后面**：锁住的那几行头像已经换成问号了，
	# 这时候量出来的框才是屏上真正的那一张卡。
	_build_card_fx()

	# 三颗底部按钮的 hover：把自己那个 Label 的字色一起点亮。
	# 用 bind 传 Label 而不是写三对函数 —— 三份一样的代码迟早改漏一份。
	# **`_btn()` 可能返回 null**（场景被改坏 / 节点改名），所以逐个判空，
	# 别图省事写成一行 —— 这里崩了整屏就没了。
	for n in ["back", "all20", "start"]:
		var b := _btn(n)
		if b == null:
			continue
		var l := b.get_node_or_null(^"label") as Label
		if l == null:
			continue
		b.mouse_entered.connect(_tint.bind(l, LBL_HOT))
		# **ALL 20 那颗的"移开"要走 `_refresh_all20()`**：它自己有亮 / 不亮
		# 两个常态（见那个函数），无脑退回 LBL_INK 会把亮着的状态擦掉 ——
		# 鼠标划过去一次，那颗按钮就再也不亮了。
		if n == "all20":
			b.mouse_exited.connect(_refresh_all20)
		else:
			b.mouse_exited.connect(_tint.bind(l, LBL_INK))

	# **接单例的信号，而不是只在进场刷一次**：这一屏停留期间别处切了语言
	# （以后要是加了快捷切换），这里得跟着变。范式抄 settings.gd。
	# 牛来升级系统那颗开关。**跟三颗特权一样是 Button 自己带 text**，
	# 所以 hover 变色靠 theme_override 就够了，不用再手动接 mouse_entered。
	var up := _up_btn()
	if up:
		up.pressed.connect(_on_up_toggle)
	_refresh_up()

	var prev := _btn("pg_prev")
	if prev:
		prev.pressed.connect(_flip.bind(-1))
	var nxt := _btn("pg_next")
	if nxt:
		nxt.pressed.connect(_flip.bind(1))
	# 三颗特权开关。字直接写在 Button 自己的 text 上（不像第 1 页那三颗是
	# Button 里套一个 Label），所以 hover 变色靠 theme_override 就够了，
	# 不用像那边一样再手动接 mouse_entered。
	for i in PERKS.size():
		var pb := _perk_btn(i)
		if pb:
			pb.pressed.connect(_on_perk.bind(i))
	var sl := _time_slider()
	if sl:
		sl.min_value = TIME_MIN
		sl.max_value = TIME_MAX
		sl.step = 1.0
		sl.value = _hour_sec
		sl.value_changed.connect(_on_time)

	I18n.locale_changed.connect(_on_locale_changed)
	_refresh_i18n()
	_refresh()
	_show_page()
	_wire_sfx()


## ## 按键音（用户令 2026-09-10）
##
##     「自定义夜晚除了开始按钮全部使用 os_click 音效 开始按钮使用 btn_confirm」
##
## **只管这一屏**，而且只在点下去时响、不接悬停（牛来 OS 那条「只点击使用」同一个
## 意思；全局自动挂按键音被否过，见 memory/ui-hover-sound）。
##
## 这一屏原来一颗按钮都没有声音。现在：
##   · 加减档那十二颗接 `button_down`：它们本来就是按下去就生效、按住连发的，
##     等抬手才响就跟手感对不上了。按住连发只响第一下 —— os_click 有 1 秒的尾巴，
##     每档都响会叠成一片
##   · START 接 `pressed`，响 btn_confirm。后面有 3 秒淡出才换场景，0.29 秒的
##     确定音放得完，不用走 Global.play_oneshot
##   · 其余按钮（BACK / ALL 20 / 翻页 / 三颗特权 / 升级牛来开关）接 `pressed`
##   · 时间法则那根滑条：抓住的那一下响一声（drag_started），拖动过程中不响
## 灰掉的按钮（没解锁 / 权限不够）按下去不发信号，自然不响。
##
## 音量对齐全作 -13 dBFS 那条线（memory/scene-bgm-routing）：
## os_click 原件峰值 0 dB -> 播的时候 -13（跟 os_desktop.CLICK_DB 同一个数）；
## btn_confirm 原件已经压到 -13 -> 原样播。
const S_CLICK := preload("res://audio/ui/os_click.mp3")
const CLICK_DB := -13.0
const S_CONFIRM := preload("res://audio/ui/btn_confirm.ogg")
const CONFIRM_DB := 0.0
var _sfx: AudioStreamPlayer


func _wire_sfx() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)
	# owned = false：代码建的按钮也要算进来（这一屏现在没有，以后加了不会漏）
	for n in find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b.name == &"start":
			b.pressed.connect(_play_sfx.bind(S_CONFIRM, CONFIRM_DB))
		elif String(b.name).ends_with("_minus") or String(b.name).ends_with("_plus"):
			b.button_down.connect(_play_sfx.bind(S_CLICK, CLICK_DB))
		else:
			b.pressed.connect(_play_sfx.bind(S_CLICK, CLICK_DB))
	var sl := _time_slider()
	if sl:
		sl.drag_started.connect(_play_sfx.bind(S_CLICK, CLICK_DB))


func _play_sfx(st: AudioStream, db: float) -> void:
	if not is_instance_valid(_sfx):
		return
	_sfx.stream = st
	_sfx.volume_db = db
	_sfx.play()


## autoload 活得比场景久。**不断开的话**，这个场景被释放之后 I18n 那边还留着
## 一条指向已释放对象的连接，下次有人切语言就是一次
## "Attempt to call function on a previously freed instance"。
func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale_changed):
		I18n.locale_changed.disconnect(_on_locale_changed)


func _on_locale_changed(_code: String) -> void:
	_refresh_i18n()
	_refresh_page_text()
	# 数字那五个 Label 的字体也得换，而它们的内容由 _refresh() 负责写。
	_refresh()


# ============================================================================
#  多语言
# ============================================================================
## 整屏的文字换语言 + 换字体：五个角色名 + 副标题 + 页脚提示 + 三颗按钮的字。
##
## **只有数字不在这里**：`*_num` 那五个 Label 写的是 00…20，数字没有语言之分，
## 走 tr() 反而要往 ui.csv 里塞二十个没意义的条目。但它们的**字体仍然要跟着换** ——
## term5x7 和 cjk.ttf 两套点阵字的数字步进不一样，不换的话切到中文这一格会变形，
## 那件事在 _refresh() 里做（数字每按一下就要重写，跟字体一起刷正好）。
##
## 2026-08-29：三颗底部按钮的字、副标题、页脚提示**都从贴图里搬出来了**。
## 底板贴图 cn_{back,all20,start}_*.png 现在是**空板**（gen_custom_night.button_plate），
## 而且**从 560 加宽到了 680** —— "START NIGHT" 11 个字符在 font_size 56 下墨迹
## 就有 520 px，560 的板子两条导光带之间只有 516 px 净宽，**字装都装不下**。
## 加宽到 680 之后净宽 652，左右各余 66 px，过 40 px 的门槛。
func _refresh_i18n() -> void:
	_refresh_up()
	for i in ROWS.size():
		var key: String = LOCK_NAME if _locked(i) else String(ROWS[i][2])
		_put(get_node_or_null(NodePath(ROWS[i][0] + "_name")) as Label, key)
	for path in LABELS:
		_put(get_node_or_null(NodePath(path)) as Label, LABELS[path])


## 一个 Label = 一条 key。**这一屏自己负责翻译**，所以要把引擎那套自动重翻关掉
## （auto_translate_mode = DISABLED）—— 否则引擎拿已经翻好的中文再去查一次表，
## 虽然查不到会原样返回（不出错），但"谁在负责这个字符串"就变成两处了，
## 以后排错要多绕一圈。
##
## **传 null 进来是合法的**（场景被改坏 / 节点改名）：静默跳过，别让一个缺失的
## 装饰性 Label 把整屏拖崩。
func _put(l: Label, key: String) -> void:
	if l == null:
		return
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text = tr(key)
	_apply_font(l)


func _tint(l: Label, c: Color) -> void:
	l.add_theme_color_override("font_color", c)


## 给一个控件套上"当前语言"的字体 + 字号。**两件事必须一起做** ——
## term5x7 是 7px 字模、cjk.ttf 是 12px 原生，同一个字号下实际字高差 1.7 倍，
## 只换字体不换字号，切到中文这一行就会突然缩水。
##
## 这一屏的 Label 在 .tscn 里全是 font_size = 56，所以基准档写死 FONT_SIZE_BODY，
## 中文档（96）由 I18n 换算。
func _apply_font(c: Control) -> void:
	var f := I18n.ui_font()
	if f:
		c.add_theme_font_override("font", f)
	else:
		# **这句 remove 不能省**：ui_font() 返回 null 表示"该用引擎默认字体"，
		# 只在有字体时 add 的话，上一门语言留下的覆盖会赖着不走。
		c.remove_theme_font_override("font")
	c.add_theme_font_size_override("font_size", I18n.ui_font_size(I18N.FONT_SIZE_BODY))


func _btn(n: String) -> TextureButton:
	return get_node_or_null(NodePath(n)) as TextureButton


## 第 2 页那三颗特权开关。**不能走 `_btn()`** —— 那个函数把结果强转成
## `TextureButton`，而这三颗是带 StyleBox 的普通 `Button`，强转直接拿到 null。
##
## 2026-08-29 就栽在这儿：`if pb:` 一路静默跳过，表现是**三颗键点了完全
## 没反应、也从来不变灰**，而且一个错都不报。探针绕过按钮直接调 `_on_perk`
## 的时候逻辑全是对的，差点被判成没问题。
## 牛来升级系统那颗开关。**是 Button 不是 TextureButton**，所以不能用 `_btn()`。
func _up_btn() -> Button:
	return get_node_or_null(^"up_toggle") as Button


func _perk_btn(i: int) -> Button:
	return get_node_or_null(NodePath("perk%d" % i)) as Button


func _time_slider() -> HSlider:
	return get_node_or_null(^"perk3_sl") as HSlider


## 加减一档。夹在 0…20，**不回绕** —— 回绕的话按住 + 一路加到 20 会突然掉回 0。
func _on_step(row: int, delta: int) -> void:
	_val[row] = clampi(_val[row] + delta, DIFF_MIN, DIFF_MAX)
	_refresh()


## 按下：先立刻走一档（点一下就有反应），再进入"等前摇"状态。
## 这一行是不是锁着的（商店里还没买）。
func _locked(i: int) -> bool:
	var flag: String = String(LOCKED.get(ROWS[i][0], ""))
	return flag != "" and not bool(PlayersData.get_v(flag))


## 把锁的效果落到界面上：难度归 0、加减键点不动并压暗、头像换成问号。
##
## **难度强制 0 而不是保留原值**：用户令说的是"不可编辑"，而一个改不动的
## 非零难度意味着这只会照那个数出场 —— 那等于没买也能用，说不通。
## 0 在这个工程里本来就是"这只整晚不动"的合法档位（DIFF_MIN 就是 0）。
##
## 名字不在这儿改，在 `_refresh_i18n()` 里换 key —— 那边每次切语言都会重跑，
## 在这儿写死的话一切语言就被覆盖回真名了。
func _enforce_locks() -> void:
	for i in ROWS.size():
		if not _locked(i):
			continue
		_val[i] = 0
		for suffix in ["_minus", "_plus"]:
			var b := _btn(ROWS[i][0] + suffix)
			if b:
				b.disabled = true
				b.modulate = Color(1.0, 1.0, 1.0, 0.35)
		var face := get_node_or_null(NodePath(ROWS[i][0] + "_face")) as Sprite2D
		if face:
			face.texture = LOCK_FACE


func _on_press(row: int, delta: int) -> void:
	# 按键已经 disabled 了，这儿再拦一道是给**别的调用路径**留的保险
	# （长按的 _process、以后可能的键盘快捷键）。
	if _locked(row):
		return
	_on_step(row, delta)
	_hold_row = row
	_hold_dir = delta
	_hold_t = HOLD_DELAY


func _on_release() -> void:
	_hold_dir = 0


## 连发。用累加时间而不是每帧走一档 —— 后者的速度会跟着游戏帧率变。
## while 而不是 if：万一某一帧卡了很久，该补的档一次补齐，不会"吞掉"。
func _process(delta: float) -> void:
	if _hold_dir == 0:
		return
	_hold_t -= delta
	while _hold_t <= 0.0:
		_hold_t += HOLD_RATE
		_on_step(_hold_row, _hold_dir)


## 一键全 20。**只改数值不切场景** —— 拉满之后还能再各自调回来。
func _on_all_max() -> void:
	for i in _val.size():
		_val[i] = DIFF_MAX
	# **锁着的行拉不动。** 不补这一句的话，一键拉满会把没买的牛来爸也设成 20，
	# 而 `_apply()` 是照 `_val` 写 Global 的 —— 等于绕过了购买这道门。
	_enforce_locks()
	_refresh()


## 把五个数写进凹槽里的 Label。
##
## **补前导 0**（"00"…"20"）。这套点阵字每个字符等宽，补零之后数字块的宽度
## 固定，跳档时不会左右抖；而且这一屏本来就是终端界面，补零跟左屏那个时钟
## 是一个语气。
## 到顶反馈那一层：一张卡一条登记，范围由 `card_max_fx` 按传进去的节点量
## （不写死六个矩形 —— 美术挪版面或者以后加一只玩偶，这儿一个数都不用改）。
##
## **摆在 2 号位** = bg / 底噪之上，头像和字之下：它画的是卡片框，
## 压在头像上面就成了一个罩子。
func _build_card_fx() -> void:
	_card_fx = CARD_FX.attach(self, 2)
	if _card_fx == null:
		return
	for r in ROWS:
		var nm := String(r[0])
		var parts: Array = []
		for part in ["_name", "_minus", "_num", "_plus"]:
			var c := get_node_or_null(NodePath(nm + part)) as Control
			if c != null:
				parts.append(c)
		_card_fx.call("add_card",
				get_node_or_null(NodePath(nm + "_face")) as Sprite2D, parts)


func _refresh() -> void:
	for i in ROWS.size():
		# 到顶了就让那张卡自己说一声（见文件头）。**锁着的那行不算** ——
		# 它的值被 `_enforce_locks()` 强制成 0，本来就到不了顶；
		# 判据跟 `_is_exam_set()` 保持一致，两处不一致是最难查的那种 bug。
		if _card_fx != null:
			_card_fx.call("set_max", i, _val[i] >= DIFF_MAX and not _locked(i))
		var lb := get_node_or_null(NodePath(ROWS[i][0] + "_num")) as Label
		if lb:
			lb.text = "%02d" % _val[i]
			# 数字不翻译，但**字体要跟着语言换**：两套点阵字的数字步进不一样，
			# 不换的话切到中文这一格会变形。放在这里而不是 _refresh_i18n() 里，
			# 是因为数字每按一下就重写一次，跟字体一起刷省一次遍历。
			lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_apply_font(lb)
	_refresh_all20()


## 这一局**算不算经理升职考核** —— 也就是六只是不是全拉到了 20。
##
## 用户令 2026-09-09：「自定义夜如果检测到 6 个角色全 20 那么经理升职考核
## 按钮会亮起来，如果不是那么就不亮（同时也不算经理视察），响应式检测」。
##
## **没买的那只不参与**（`_locked(i)` 跳过）。牛来爸是商店里买的，把他算进来
## 等于把升职锁在付费项后面 —— 没买的人那一格永远是 0，怎么调都过不了。
## 所以判据是"**能调的那几只全 20**"：没买牛来爸就是五只，买了就是六只。
## Global 那边 `_is_manager_exam()` 用的是同一条规矩，两处必须一致，
## 否则会出现"按钮亮着但升职信不来"这种最难查的不一致。
func _is_exam_set() -> bool:
	for i in ROWS.size():
		if _locked(i):
			continue
		if _val[i] < DIFF_MAX:
			return false
	return true


## 按当前这六个数把「经理升职考核」那颗按钮点亮 / 压暗。
##
## **每改一个数就刷一次**（`_refresh()` 末尾调）—— 这就是"响应式"：
## 玩家把最后一只拉到 20 的那一下，按钮当场亮起来，不用点任何东西确认。
func _refresh_all20() -> void:
	var b := _btn("all20")
	if b == null:
		return
	var on := _is_exam_set()
	# 压暗到 0.55 而不是变灰：这颗按钮**任何时候都能点**（它是"一键拉满"），
	# 亮不亮说的是"现在这局算不算考核"，不是"能不能按"。
	b.modulate.a = 1.0 if on else 0.55
	var l := b.get_node_or_null(^"label") as Label
	if l != null:
		_tint(l, LBL_HOT if on else LBL_INK)


# ============================================================================
#  翻页 / 老板视察模式
# ============================================================================
## 翻页（用户令 2026-08-29「在自定义夜里面翻页就是老板值班开关」）。
## 只有两页，**夹住而不是循环** —— 循环的话点到底还会跳回第一页，
## 那两颗箭头就没有「到头了」这个状态可给，跟帮助浮层的手感也不一致。
func _flip(d: int) -> void:
	var n := clampi(_page + d, 0, 1)
	if n == _page:
		return
	_page = n
	_show_page()


## 按当前页把两批节点开关掉，再把随页变的文案刷一遍。
func _show_page() -> void:
	var p1: bool = _page == 0
	for r in ROWS:
		for part in CARD_PARTS:
			var c := get_node_or_null(NodePath(String(r[0]) + String(part)))
			if c != null:
				(c as CanvasItem).visible = p1
	# ALL 20 只对第 1 页有意义。**back / start 两页都留着** ——
	# 翻到第 2 页开完挂，应该能直接开夜班，不用再翻回去。
	var a20 := _btn("all20")
	if a20:
		a20.visible = p1
	# 到顶那几个红框跟着第 1 页一起收 —— 第 2 页那五张卡都藏起来了，
	# 框还留在原地就是屏幕中间凭空几个红方框。
	if _card_fx != null:
		_card_fx.visible = p1
	# 升级开关跟着第 1 页走 —— 它管的是牛来那张卡（第 1 页），
	# 跟第 2 页那套老板挂没有关系。**显不显示由 _refresh_up() 说了算**
	# （没买就一直藏着），这里只负责"翻到第 2 页先收起来"。
	_refresh_up()
	for n in P2_NODES:
		var c2 := get_node_or_null(NodePath(String(n)))
		if c2 != null:
			(c2 as CanvasItem).visible = not p1
	# 到头的箭头压暗一档，不然「点了没反应」会被当成 bug（抄帮助浮层）。
	for nm in ["pg_prev", "pg_next"]:
		var b := _btn(nm)
		if b == null:
			continue
		b.disabled = (_page == 0) if nm == "pg_prev" else (_page == 1)
		b.modulate.a = 0.35 if b.disabled else 1.0
	_refresh_page_text()


## 随页变的那几行字：副标题、页脚提示、第 2 页那三行开关。
func _refresh_page_text() -> void:
	# **「老板视察模式」写在副标题上**（用户令 2026-08-29）——
	# 总开关删掉之后，没有别的地方交代这一页是干什么的了。
	_put(get_node(^"sub") as Label,
			"CN_SUBHEAD" if _page == 0 else "CN_BOSS")
	_put(get_node(^"hint") as Label,
			"CN_HINT" if _page == 0 else "CN_BOSS_HINT")
	if _page == 0:
		return
	var can: bool = PlayersData.has_rank(BOSS_RANK)
	# 告示行：够权限就写「需要老板权限」当说明，不够就红字「权限不足」。
	var st := get_node_or_null(^"boss_state") as Label
	if st:
		_put(st, "CN_BOSS_SUB" if can else "EL_DENIED")
		_tint(st, LBL_DIM if can else LBL_BAD)
	for i in PERKS.size():
		var ready: bool = bool(PERKS[i][2])
		var on: bool = _perk[i] and ready
		var b := _perk_btn(i)
		if b:
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			b.text = tr(String(PERKS[i][0]))
			_apply_font(b)
			# **禁用只用于两种「永远按不动」的情况**：够不到老板级、这一条还没做。
			# 两个原因都已经写在别处（上面那行红字 / 右边那句「敬请期待」），
			# 留一颗按得动但什么都不会发生的键只会让人反复试。
			b.disabled = not can or not ready
			b.add_theme_color_override("font_color",
					LBL_HOT if on else LBL_INK)
		var vl := get_node_or_null(NodePath("perk%d_val" % i)) as Label
		if vl == null:
			continue
		if not ready:
			_put(vl, "CN_SOON")
			_tint(vl, LBL_DIM)
		else:
			_put(vl, "CN_BOSS_ON" if on else "CN_BOSS_OFF")
			_tint(vl, LBL_HOT if on else LBL_DIM)

	# 第 4 行：时间法则。它不是开关，是一根 5..60 的滑条。
	var tn := get_node_or_null(^"perk3_name") as Label
	if tn:
		_put(tn, "CN_PERK_TIME")
		_tint(tn, LBL_INK if can else LBL_DIM)
	var ts := _time_slider()
	if ts:
		# 够不到老板级就拖不动。**editable 而不是 disabled** —— Range 系没有
		# disabled，editable=false 是「看得见拖不动」，正是要的。
		ts.editable = can
		ts.modulate.a = 1.0 if can else 0.45
	var tv := get_node_or_null(^"perk3_val") as Label
	if tv:
		# **只印数字加一个 s，不写「秒」**：那个单位在两种语言下都得看得懂，
		# 而中文的「秒」在英文档要用 cjk 字体、又得多钉一处字体。
		# s / 数字全在 term5x7 那 69 个字形里。
		tv.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tv.text = "%ds" % int(_hour_sec)
		_apply_font(tv)
		_tint(tv, LBL_HOT if not is_equal_approx(_hour_sec,
				Global.HOUR_SECONDS_DEFAULT) else LBL_DIM)


# ============================================================================
#  牛来升级系统（跟商店那一页共用同一个存档键）
# ============================================================================
## 现在开着没有。**只问存档这一个键**，别在这一屏另存一份状态 ——
## 见 UP_FLAG 那段（用户令「共享状态，控制同一个值」）。
func _up_on() -> bool:
	return bool(PlayersData.get_v(UP_FLAG))


## 买了没有。没买的话整颗开关藏起来，牛来那张卡的头像也保持原样。
func _up_bought() -> bool:
	return bool(PlayersData.get_v(UP_BOUGHT))


## 把开关的状态落到界面上：按钮文字 / 显不显示 / 牛来那张卡的头像。
##
## **头像是这个函数管的，不是 `_enforce_locks()`** —— 那边只处理"没买所以是
## 问号"的行，牛来永远不在那张表里。两处分开，改一处不会踩另一处。
func _refresh_up() -> void:
	var on := _up_on()
	var b := _up_btn()
	if b != null:
		# 只在第 1 页、而且买过了，才有这一栏。
		b.visible = _page == 0 and _up_bought()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = tr("CN_UP_ON" if on else "CN_UP_OFF")
		_apply_font(b)
		b.add_theme_color_override("font_color", LBL_HOT if on else LBL_INK)
	# 页脚提示给开关让位（见 HINT_Y_HIGH 那段）。**两个方向都写** ——
	# 只写"往下挪"的话，切语言 / 翻页重刷时它会一路往下累加。
	var hint := get_node_or_null(^"hint") as Label
	if hint != null:
		var shown: bool = b != null and b.visible
		hint.offset_top = HINT_Y_LOW if shown else HINT_Y_HIGH
		hint.offset_bottom = hint.offset_top + HINT_H
	var face := get_node_or_null(^"niulai_face") as Sprite2D
	if face != null:
		# **没买的时候一律用原来那张**：`_up_on()` 读的是存档里那个键，
		# 而存档可能留着上一轮（记忆消除器之前）的 true —— 光看它会让
		# 没买的人也看见成年体的头像。
		face.texture = (FACE_NIULAI_UP if (on and _up_bought())
				else FACE_NIULAI)


## 点那颗开关。**当场写盘**（PlayersData.set_v 自己会存）——
## 商店那一页读的就是这个键，两边必须马上一致；点 BACK 也不回滚，
## 理由见 UP_FLAG 那段。
func _on_up_toggle() -> void:
	if not _up_bought():
		return                  # 按钮本来就藏着，这里是第二道
	PlayersData.set_v(UP_FLAG, not _up_on())
	_refresh_up()


## 点一条特权。按钮在够不到权限 / 这一条没做的时候本来就是禁用的，
## 这里那两句是第二道 —— 信号连着不代表状态一定合法（比如以后加键盘切换）。
## 拖时间法则那根滑条。**权限不够根本拖不动**（editable=false），
## 所以这里不用再判一次权限。
func _on_time(v: float) -> void:
	_hour_sec = clampf(v, TIME_MIN, TIME_MAX)
	_refresh_page_text()


func _on_perk(i: int) -> void:
	if not PlayersData.has_rank(BOSS_RANK) or not bool(PERKS[i][2]):
		return
	_perk[i] = not _perk[i]
	_refresh_page_text()

## 把挂写进 Global。**必须在 start_night() 之后调** ——
## start_night() 开头会把 cheat 整个清零（那是为了让正常夜班不带挂），
## 先写的话立刻被它抹掉。
func _apply_cheat() -> void:
	for i in PERKS.size():
		# **`and PERKS[i][2]` 不能省**：还没做的那条哪怕状态被弄成 true，
		# 也不许写进 Global。
		Global.cheat[String(PERKS[i][1])] = _perk[i] and bool(PERKS[i][2])
	# 时间法则不在 cheat 字典里（那里面全是 bool），单独写。
	# **够不到老板级就一个字都不写** —— start_night() 刚把它归位成 60，
	# 保持那样就对了。
	if PlayersData.has_rank(BOSS_RANK):
		Global.hour_seconds = _hour_sec


## 写回 Global。**这是这一屏唯一的产出** —— 别的什么都不改。
func _apply() -> void:
	for i in ROWS.size():
		Global.set(ROWS[i][1], float(_val[i]))


func _on_start() -> void:
	if _leaving:
		return
	_leaving = true
	# **先淡黑，再开夜**（用户令 2026-09-02 补淡出时定的顺序）。
	#
	# 反过来写（照抄 start.gd 的顺序：先 start_night 再淡）会白扔 3 秒 ——
	# `start_night()` 里把 `Global.running` 置成 true，而 Global 是 autoload，
	# 它的 `_process` 不管当前是哪个场景都在推时钟和掉电（只看 running）。
	# 于是这一夜会在还没进值班室的时候就先跑掉 3 秒。
	#
	# start.gd 的正片入口原来是反过来写的（白扔 3 秒）；2026-09-13 加提醒页时
	# 顺序改成跟这边一样了（`_leave(path, after_black)` 那个钩子），见 night_card.gd 文件头。
	await $black_in_out.black_in(LEAVE_FADE)
	if not is_inside_tree():
		return
	_apply()
	# **标记这一夜是自定义的**。不打的话 Global.start_night() 里的
	# set_toy_speed() 会拿每夜难度表把 _apply() 刚写进去的五个数值覆盖掉，
	# 玩家在这一屏调的东西等于白调。
	Global.custom_night = true
	# start_night() 只归位电量 / 时间 / 门 / 玩偶位置，**不碰 speed**，
	# 所以放在 _apply() 后面调是安全的，顺序反过来也一样。
	Global.start_night(1)
	# **放在 start_night() 后面**：那个函数开头会把 cheat 全清零。
	_apply_cheat()
	# 先过提醒页（用户令 2026-09-13「自定义夜就显示值班+00：00AM」），它演完自己进 main.tscn。
	# **开夜 / 写挂都留在这儿做完再切**：提醒页不能自己再 start_night() —— 那会把刚写的挂清掉；
	# 它演的那几秒会冻住钟和电，见 night_card.gd 文件头。
	get_tree().change_scene_to_file(Global.NIGHT_CARD_SCENE)


## 返回标题。**不写回 Global** —— 点了 BACK 就是放弃这次改动。
func _on_back() -> void:
	if _leaving:
		return
	_leaving = true
	# **必须 await**：不等黑幕黑完就 change_scene_to_file，这个场景连同黑幕
	# 一起被释放，看到的是"突然闪一下"（同 settings.gd / staff.gd 的处理）。
	await $black_in_out.black_in(LEAVE_FADE)
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file("res://start.tscn")
