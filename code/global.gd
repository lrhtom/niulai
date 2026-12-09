extends Node

#玩具位置
#
# 允许两只同时在一间屋 —— **不重叠是靠站位错开的，不是靠限制走位**：
# build_char.py 里每只角色有自己的 slot_rank（牛来 0 / 豹 1 / 狼 2），
# 同一间屋各站各的槽位，所以同框也不会糊在一起。
# （之前三只共用同一个"最佳"槽位，一同屋就是像素级重合。）
var toy1_loc := 1           # 报告厅
var toy1_speed := 1.0

var cats_loc := 1           # 报告厅 —— 跟牛来同屋，但站位不同
var cats_speed := 1.0

var wolf_loc := 3           # 派对角
var wolf_speed := 1.0

var mama_cow := 3
var mama_speed := 1.0

## 牛来爸（code/cow_father.gd）。**跟牛妈妈是两套变量、两个脚本**，
## 各走各的 moves()，可以同时在场上。
##
## 16 = 「已经从风管爬到你身后」，跟牛妈妈的第 16 档是同一个含义
## （toy_data[16] 的 texture 是 null，靠 background_look_back 底下那张雪碧图显示）。
## 他**走不到 6/7/8/9**（走廊和楼梯厅）—— 用户令"不走两边、不走门"，
## toy_data 里就没有那四间，所以他这辈子不会出现在门口。
var father_cow := 3
var father_speed := 1.0

var snack_is_show := false
var snack_speed :=1.0

## ## 这一夜的牛来是不是**升级体（成年牛来）**（用户令 2026-09-07）
##
## 「买了 **并且** 开着」才算数 —— 两个条件缺一不可，所以判定只有这一个出口，
## 谁都别再去分别读 `PlayersData.get_v("niulai")` / `("niulai_on")`
## （分开读迟早有一处漏判"没买"，那就等于白送）。
##
## 开着的时候，**牛来本人换成成年体**，不是多一只玩偶：
##   贴图和站位  code/toy1.gd 的 `adult_data`（2d/char/niulai_adult/）
##   走位        toy1.gd 的 `adult_moves()`（随机挪 3~5 次后直接顺移到门口）
##   跳杀        toy1.gd 的 `JS_ADULT`
##   头像        custom_night.gd 换成 2d/ui/portrait/niulai_adult.png
##
## **不是 Global 自己的状态**，只是把存档那两个键合起来问一句 ——
## 所以不用担心 start_night() 要不要复位它。
func niulai_up() -> bool:
	return (bool(PlayersData.get_v("niulai"))
			and bool(PlayersData.get_v("niulai_on")))

## 这一夜是不是**自定义夜**。
##
## **两个入口各自设，start_night() 故意不碰它** —— 断电重开会再调一次
## start_night(night)，碰了的话自定义标记就丢了：
##   start.gd::_on_start()        -> false（正片）
##   custom_night.gd::_on_start() -> true （玩家自己调的那套数值）
var custom_night := false

## 下一次进 start.tscn 时**直接站在电梯车厢里**，停在这一层（CODES 里的代号，
## 比如 "2F"）。空串 = 正常进场（站在活动室里）。
##
## ## 为什么要走这么一个全局变量
##
## `change_scene_to_file()` **不能带参数** —— 新场景是引擎自己建的，
## 没有地方塞"我是从哪儿来的"。而这件事又必须跨场景：2F 那边点了电梯箭头，
## 得让 start.tscn 那边知道人是走回来的、不是刚开游戏。
##
## 放 Global（autoload，活得比场景久）是这个工程里唯一现成的通道。
##
## **用完必须由读的那一方清掉**（start.gd 里 `_board()` 读完就置空）——
## 不清的话下次从标题屏正常开局也会被塞进电梯里，而且那时候
## 谁都想不到是几十分钟前从 2F 回来时留下的。
var board_from := ""

## ## 5F 这一趟进去先站在哪间屋（一次性口信）
##
## 跟上面 `board_from` **同一类东西、同一套规矩**：`change_scene_to_file()`
## 带不了参数，而从梦里醒过来得回到 505 梦境测试房 —— 人是躺在那儿做的梦，
## 醒来当然在那儿，不该被扔回大堂。
##
## 值是 `2d/f5/rooms.json` 里的房间 id（`f5_floor.dream_room()` 给的就是它）。
## 空串 = 照常从 `meta.entry` 进（大堂）。
##
## **用完必须由读的那一方清掉**（`f5_floor._ready()` 读完就置空）——
## 不清的话下次坐电梯上 5F 也会直接站在测试房里，而那时候没人想得到
## 是上一场梦留下来的。
var f5_entry := ""

## 6F 进场落在哪间屋（用户令 2026-09-07：从规划沙盒的制作引擎「返回办公室」要回到
## CEO 房，不是前台）。跟 `f5_entry` 同一套规矩：**读的那一方读完立刻清掉**。
var f6_entry := ""

## ## 上一场梦是怎么结束的（一次性口信）
##
## `""` 没做过 / 已经处理掉了 · `"done"` 走到值班室、梦做完了 ·
## `"wake"` 按了「强制唤醒」。
##
## 用户令 2026-09-05：「如果是强制唤醒没有钱拿」「也就是什么都不会发生」。
## 所以 5F 那边只认 `"done"` 发那封赏金信，`"wake"` 什么都不做 ——
## **判定放在 5F**，因为钱是 5F 的事（`f5_floor._roll_pay` / `DREAM_KIND`），
## 梦那边只负责如实报一句"我是怎么醒的"。
##
## 跟 `f5_entry`、`board_from` 同一套规矩：**读的那一方读完立刻清掉**。
## 不清的话下次坐电梯上 5F 会凭空多一封赏金信，而那时候没人想得到
## 是上一场梦留下来的。
var dream_result := ""

## ## 这一趟梦给多少钱（一次性口信）
##
## **梦里摇、5F 照着发**：胜利页（`shift_win.tscn`）上写的数和邮箱里那封信
## 必须是同一个数，两边各摇一次就会对不上。0 = 没摇过，5F 自己摇。
## 跟 `dream_result` 同一套规矩：读的那一方读完清掉。
var dream_pay := 0


## ## 3F 导航箭头指着哪间屋（用户令 2026-09-03）
##
## 值是 `2d/f3/floor3.json` 里房间的 `id`（"ele" / "pantry" / …）。
## 玩家在手机的「房间定位」那页选，`code/floor3/f3_nav.gd` 每帧读它算方向。
##
## ## 跟上面 `board_from` 不是一类东西，别照抄那套规矩
##
## `board_from` 是**一次性口信**，读完必须清掉。这个是**一直有效的偏好** ——
## 读的人不清、也不该清。放 Global 只是为了活过 change_scene：玩家进了
## 狼维修室再回来，箭头还该指着他刚才选的那间屋，重新选一遍很烦。
##
## 默认 "ele"（电梯）：这一层是摸黑的，"怎么出去"永远是第一需求，
## 所以没选过的时候箭头就是指出口 —— 跟 F3_HELP_5 那句话对得上。
const F3_NAV_DEFAULT := "ele"
var f3_nav_target := F3_NAV_DEFAULT

## ## 兼职结算：结算页要显示什么（用户令 2026-09-01）
##
## 跟 `board_from` 同一个理由、同一套规矩：`change_scene_to_file()` 带不了参数，
## 而 shift_win.tscn / shift_fail.tscn 得知道这一趟给了多少钱、结束之后回哪儿。
##
##   {"pay": int, "back_scene": String, "back_room": int}
##
## `pay` 只是**给结算页显示的数字**；钱在按下班那一刻就已经进邮箱了
## （code/floor2/days_off.gd 调 PlayersData.post_mail）—— 结算页只报账，
## 不管账。这样玩家在结算页上直接关掉游戏，工钱也不会丢。
##
## **读的那一方读完就清**（code/shift_result.gd 的 `_ready`）。
var shift_report := {}

## 回 2F 时直接站到哪一间（`player_marker.self_location` 的下标）。
## -1 = 用 floor2.tscn 里存着的那间，也就是"照常开场"。
##
## 同样是一次性的：`code/floor2/walk.gd` 的 `_ready` 读完立刻置回 -1。
## 不清的话，以后任何一次正常进 2F 都会被扔到上一次结算时的那间屋。
var f2_entry := -1

## 每只玩偶的**每夜难度表**。值域跟自定义夜一致（0…20）：
## 0 = 整夜不动，20 = 最凶。
##
## 六行：正片那五只 + 牛来爸（father_speed，商店买的，没买就不上场）。
##
## **这张表是用户手调的平衡数据，不是算出来的。** 列数会变
## （2026-08-30 从 5 列加到 6 列）—— 所以任何地方要知道"有几列"，
## **必须现场读 `NIGHT_SPEED[k].size()`**，别另存一个常量、
## 也别相信这段注释里写的数字（见 set_toy_speed）。
##
## snack（蛇）那一行的 0 跟别人不太一样：snack.gd 的 _ready 里有一道
## `if speed > 0` 的总闸（snack.gd:167），**0 = 这一夜根本不启动** ——
## 不是"启动了但很慢"。非 0 之后它跟别人一样走 `bd = 20 - speed`
## 那套节奏（snack.gd:19），数值大小是真算数的。
## 存档脚本 preload 一份**当类型用**。常量表达式里写不了 `PlayersData.Rank.STAFF`
## —— autoload 是运行时挂在树上的节点，编译期折叠不了。preload 之后
## 就能当普通类访问它的 enum，权限档位仍然只有 players_data.gd 一个出处。
const PDATA := preload("res://code/players_data.gd")

## ---- 经理升职考核（用户令 2026-09-02）----
##
## 自定义夜把五只全调到 20 打通 = 升职考核。给 2000（进邮箱，跟工资一个走法），
## 正式员工那一次还会升成经理并放专属恭喜页（code/promotion.gd）。
const EXAM_LEVEL := 20
const EXAM_PAY := 2000
## 参与判定的五只。**跟 custom_night.gd 的 ROWS 是同一批，但故意少一个**：
## 牛来爸（father_speed）是**商店里买的**，把他算进考核等于把升职锁在付费项
## 后面 —— 没买的人那一格永远是 0，怎么调都过不了。
## 加**非付费**的新玩偶时这边要跟着加，不然新玩偶设成 0 也能算"全 20"。
const EXAM_KEYS := ["toy1_speed", "cats_speed", "wolf_speed",
		"mama_speed", "snack_speed"]
const PROMO_SCENE := "res://promotion.tscn"
## 升职恭喜页这一次演哪一版（一次性口信，promotion.gd 进场读完就清空）：
##   "staff"    第 5 夜打完转正（实习生 -> 正式员工），用户令 2026-09-10
##   "manager"  经理升职考核通过（正式员工 -> 经理），用户令 2026-09-02
## 空串按 "manager" 算 —— 那是这一页原来唯一的用法。
var promo_kind := ""

## ## 两封升职通知的 `kind`（用户令 2026-09-07）
##
## 字符串**只在这里写一次**，`code/os/app_mail.gd` 那边 preload 这个脚本
## 去取 —— 两处各写一个字面量的话，改一个字母就变成一封标题和正文
## 都查不到 key 的信（不报错，屏幕上直接印出 `MAIL_STAFF_T` 那串）。
##
## 命名跟已有的 `wage` / `job` / `exam` / `dream` 一样是小写下划线。
const MAIL_PROMO_STAFF := "promo_staff"
const MAIL_PROMO_MGR := "promo_mgr"

const NIGHT_MAX := 5

## **夜数没有上限**（用户令 2026-08-30）。第 7、8、9… 夜一直往上数，
## 屏幕上的数字跟着变，**难度不再变** —— 封顶在第 6 夜（NIGHT_SPEED
## 最后一列）。封顶这件事在 set_toy_speed() 里完成，这里不需要常量。
##
## **原来这里有个 `NIGHT_TOP := 6`，2026-08-30 删了。** 它把进度夹在 6，
## 于是打完第 6 夜存档还是 6，永远出不了第 7 夜。想重新封顶的话
## 不要把它加回 _advance_night()，那样又会跟难度表的列数纠缠在一起。
##
## 留下的 `NIGHT_MAX` = 5 **只管一件事：打通第几夜转正**（_promote）。
## 它既不是难度表的列数（读 `NIGHT_SPEED[k].size()`），
## 也不是进度上限（没有上限了），三件事历史上碰巧都等于 5，现在分家了。

const NIGHT_SPEED := {
	"toy1_speed":  [0, 0, 1, 2, 3,6],
	"cats_speed":  [1, 2, 3, 4, 5,6],
	"wolf_speed":  [1, 2, 3, 4, 5,6],
	"mama_speed":  [0, 0, 0, 1, 2,6],
	"snack_speed": [0, 1, 1, 2, 3,6],
	## **键名必须跟 Global 上那个属性同名** —— set_toy_speed() 是
	## `set(k, ...)`，名字对不上时 GDScript 的 set() **不报错、静悄悄什么都不做**。
	## 这一行原来写的是 "father_cow_speed"，而属性叫 father_speed，
	## 于是牛来爸的难度一辈子停在初值 1.0，而且查不出来。
	##
	## 没买牛来爸的玩家不受影响：cow_father.gd 的 _ready() 会先看存档，
	## 没买就直接隐身、连 moves() 都不启动（用户令 2026-09-05）。
	"father_speed":[6, 6, 6, 6, 6, 6],
}
## ## 老板视察模式（开挂）
##
## 自定义夜晚第 2 页那颗开关打开的东西，**要老板权限**。
## 三样：无限电力 / 玩具心灵感应 / 优秀员工代打（2026-09-10 做了）。
##
## **必须是 `var` 不能是 `const`**（2026-08-29 改）。Godot 4 里 const 字典是
## 只读的，`cheat.countless_power = true` 连解析都过不去 ——
## 报 “Cannot assign a new value to a constant”，整个脚本编译失败。
## 原来写成 const 一直没炸，只是因为**从来没有代码写过它**。
##
## 谁来清零：`start_night()`。挂是「这一把想怎么玩」，不是进度，
## 不进存档、也不能跨夜留着 —— 见那边的说明。
var cheat := {
	countless_power = false,   ## 电量永远满
	mind_with_toy = false,     ## 玩具心灵感应：平板上方实时列出五只在几号机位
	auto_shift = false,        ## 优秀员工代打（AI）：code/auto_shift.gd 替你翻监控、关门、闪灯，鼠标整夜锁死
}
## ---- 装备等级（用户令 2026-08-30）
##
## 值班台左屏「装备等级」那一页显示的就是这张表。
##
## **这里的值是一份只给界面看的缓存，不是真相。** 真相在存档里
## （PlayersData 的 cam_lv / torch_lv / power_lv / echo_lv）——
## 商店买完只写存档，不会回来通知 Global。所以：
##   · **玩法代码一律就地读 `PlayersData.level(key)`**，别碰这张表 ——
##     现在 look_back.gd（光圈）/ snack.gd（手电伤害）/ cam.gd（雪花）/
##     power_reduce()（耗电）都是这么写的；
##   · 界面要一整张表（装备页）才走 `get_player_equipment()`，它每次调用
##     都从存档重灌；
##   · **永远别直接读 `equipment`**。
##
## 为什么这么死板：2026-08-30 实测发现这张缓存曾经是**永远错**的 ——
## autoload 是一个一个挂上去、挂完就跑 _ready，而当时 PlayersData 排在
## Global 后面，_ready() 里那一发刷新灌进来的全是出厂值（存档 5 级、
## 字典里 1 级），之后又没人再刷 —— 三项升级全部白升。现在两头都堵了：
## project.godot 里 PlayersData 排到了前面，`start_night()` 每夜再灌一次。
## 初值跟 PlayersData 的出厂值一致（摄像头/手电/电源 1 级，回声 0 = 没买）。
##
## 上限**不放这儿**，在 `PlayersData.LV_RANGE`。抄一份过来的话，以后改了
## 那边却忘了改这边，屏幕上就会出现「Lv 5 / 3」这种自相矛盾的数。
##
## 跟商店的 `shop.gd::ITEMS` 故意分开：那边是"卖什么"（价格 / 权限 /
## 消耗品 / 一次性开关），这边是"身上有什么等级"。电池、擦档、牛来爸
## 那些不是等级，不该出现在装备页上。
var equipment := {
	"cam_lv": 1,
	"torch_lv": 1,
	"power_lv": 1,
	"echo_lv": 0,
}

## 每件装备的显示名（i18n key）。**跟 equipment 分开放** ——
## equipment 里装的是会变的数值，这张是不会变的对照表，混在一起的话
## 每次刷新都要绕开 name 这个键。字典顺序 = 屏幕上从上到下的顺序。
const EQUIP_NAME := {
	"cam_lv": "SCR_G_CAM",
	"torch_lv": "SCR_G_TORCH",
	"power_lv": "SCR_G_POWER",
	"echo_lv": "SCR_G_ECHO",
}


## 从存档刷新并返回当前装备等级：{"cam_lv": 3, "torch_lv": 1, ...}。
##
## 返回的就是 `equipment` 本体（不是副本）—— 界面只读它，不会往里写；
## 真要改等级得走 PlayersData，不然下一次调用就被覆盖回去了。
func get_player_equipment() -> Dictionary:
	for k in equipment:
		equipment[k] = PlayersData.level(k)
	return equipment


## 按夜数把五只的难度摆好。**由 start_night() 调**，别在别处再调一遍。
##
## ## 必须赶在 main.tscn 实例化**之前**跑完
##
## 五只玩具读速度用的是**成员初始化式**（`var speed := Global.toy1_speed`，
## 见 toy1.gd:21 等）—— 那一行在对象被创建那一刻**只跑一次**，
## 之后 Global 里的值再怎么变它们都不看。
## 好在两条进主场景的路都是先 start_night() 再 change_scene_to_file()，
## 来得及。**但反过来说：进了主场景之后再改 Global.*_speed 是没用的。**
func set_toy_speed(n: int) -> void:
	if custom_night:
		# 自定义夜的五个数值是 custom_night.gd 的 _apply() 刚写进来的。
		# **这里什么都不能做** —— 一覆盖玩家白设了。
		return
	# 表里没有的夜数一律按**最后一列**（最难那档）来。
	# 不夹的话 [n-1] 直接数组越界崩掉 —— 而楼层解锁已经能到第 6 夜了。
	#
	# **下标按每一行自己的长度夹，不要拿 NIGHT_MAX 夹。**
	# 那个常量是「打到第几夜转正」的门槛（_advance_night 用它），
	# 跟表有几列本来就是两回事。2026-08-30 用户把表从 5 列加到 6 列，
	# 还拿 NIGHT_MAX - 1 夹的话第 6 列永远取不到 —— 第 6 夜按第 5 夜的
	# 难度打，加的那一列等于白加，而且不报错、不崩溃，只是静悄悄没效果。
	# 读表自身的长度就永远不会失同步，以后再加几列也不用改这里。
	for k in NIGHT_SPEED:
		var col: Array = NIGHT_SPEED[k]
		set(k, float(col[clampi(n - 1, 0, col.size() - 1)]))
# ============================================================================
#  视角
# ============================================================================
enum States { LOOK_NOTHING, LOOK_LEFT, LOOK_RIGHT }

var state: States = States.LOOK_NOTHING

## 值班室左右看的**满速**（像素/秒）—— 鼠标顶到屏幕最边上时的速度。
## 只有 `code/player.gd` 读它。
##
## **用户令 2026-09-08「转头最大速度提升1倍」**：2000 -> 4000。
## 同一条令下三处转头一起翻倍（全景屋 `floor2_player.SPEED_X/Y`、
## 3F 狼视角 `wolf_pov.LOOK_SPEED`）。
##
## 曲线形状没变（`pan_feel.ramp()` 输出 -1..1），所以慢速那一档
## （EDGE_FLOOR x speed）跟着一起翻倍 —— 整体等比例快一倍。
## 到头缓冲是按**时间**折算的（`pan_feel.CUSHION_SEC`），速度翻倍时
## 减速距离自动跟着翻倍，所以刹车手感不变。
var speed := 4000.0

var player_view_cam := 1

## 设置页是从哪一屏进去的 —— 它按「返回」时该回哪儿。
##
## **一次性变量，读完立刻置空**（同 `board_from` / `f2_entry` 的规矩）：
## 不清的话，以后任何一次从电梯大厅进设置，返回时都会被扔回主菜单，
## 而那时候谁都想不到是几十分钟前留下的。
##
## 空串 = 照老样子回 `start.tscn`（电梯大厅）。
var settings_from := ""

## 平板正在翻（上翻或下翻的过程中）。由 cam.gd 的状态机维护。
var cam_busy := false

var player_look := true#true 向前看

## 平板是不是正占着屏幕 —— 举着 **或** 正在翻。
## 转头判断用这个而不是直接看 cam_is_use：cam_is_use 只在完全翻上来之后才是
## true，光看它的话，平板往上翻的那 0.38 秒里视角还会跟着鼠标滑。
## 转身那 0.36 秒（`code/turn_anim.gd` 立着）。跟 cam_busy 一样进 cam_blocking：
## 转到一半不许左右扫视、不许举平板、不许再点转身条、手电筒也别亮
## （用户令 2026-09-12「值班室玩家回头我想添加动画」）
var turn_busy := false

## 转身转到**多接近身后**了，0 = 正朝前、1 = 正朝后。`turn_anim` 每帧写一次，
## 不转的时候停在最后那个状态（回头着 = 1，朝前 = 0）。
##
## 现在只有一个读者：`look_back.gd` 那块黑布靠它**跟着转身慢慢淡进来**
## （用户令 2026-09-12「回头到全黑的时候黑色的笼罩就应该显示」「也就是回头的时候就慢慢淡入」）。
##
## 为什么要这个数、`turn_busy` 不够：`turn_busy` 只有"在转 / 不在转"两档。
## 黑布要是照它来（不转就显示），那就是转身一结束**啪**地出现；而转身盖板
## 在最后 0.06 秒是**淡出**去接实景的 —— 那几十毫秒里露出来的是亮着的储物间，
## 闪一下再变黑（实测那几帧亮度 0.000 -> 0.071 -> 0.000）。
## 有了进度就能让黑布在盖板淡出**之前**就已经不透明了。
var turn_back_k := 0.0


func cam_blocking() -> bool:
	return power_used.cam_is_use.is_use or cam_busy or turn_busy

# ============================================================================
#  电力 —— 数值先放着，掉电逻辑还没写
# ============================================================================
var power := 100.0                  ## 剩余电量 0…100
var usage := 0                      ## 当前耗电档位 = 开着的开关的 weight 之和，0…usage_max()

## 三个耗电开关。
##
## weight = 这一项开着的时候算几格用电；usage 就是所有开着的项的 weight 之和，
## 全开时等于 usage_max()。想调难度直接改 weight，别处一行都不用动。
## 全部设成 1 就退回加 weight 之前的行为（usage = 开着的开关个数）。
##
## 2026-08-27：走廊灯那两项（l_light_is_use / r_light_is_use）删掉了 ——
## 这个玩法不要开关灯。满档从 7 降到 5，进度条自己按 usage_max() 归一化，
## 不用改 left_screen_display.gd。
var power_used = {
	cam_is_use = {is_use = false, weight = 1},
	l_door_is_use = {is_use = false, weight = 2},
	r_door_is_use = {is_use = false, weight = 2},
}


# ============================================================================
#  背景音 —— **哪一屏放什么，只有下面这张表说了算**
# ============================================================================
## 播放器挂在 Global（autoload）上、不挂在各屏自己的场景里：autoload 不随场景
## 释放，所以**同一条背景音能跨场景连着放**。跳杀切到结算屏、RETRY 再切回值班室，
## 底噪全程不断一下 —— 挂在场景节点上就会每次切场景重来一遍。
##
## 2026-09-08 之前这儿只有一条值班室底噪，`_ready()` 里开一次就一直放、
## **不分场景**：主菜单、2-6 楼、结算屏，放的全是值班室那条底噪。
## 用户令 2026-09-08：
##
##     「gate 场景使用背景音乐 gate.mp3 循环播放
##       floor2-6 楼相关场景背景音先取消」
##     「家里面的声音也暂时取消掉」
##     「只有值班室和 start 场景播放 room_tone」   ← 最后这句把规则**反过来**了
##
## 于是改成一张**按场景路由**的表（`_bgm_for_scene()`）。
##
## ## 这张表是**白名单**，不是黑名单
##
##     res://gate.tscn                    主菜单那首 gate.mp3
##     res://home-behind_the_screen.tscn  同一首 gate.mp3（用户令 2026-09-10）
##     res://main.tscn                    值班室底噪 room_tone
##     res://start.tscn                   值班室底噪 room_tone
##     res://floor_scene/boss/agent_boss.tscn  代码流 code_flow（用户令 2026-09-12「boss战背景音效使用代码流」）
##     其它任何一屏                        **没有背景音**
##
## 头两句用户令是一屏一屏地"取消"，所以第一版写成了黑名单（列出哪几屏要静音、
## 其余照放底噪）。第三句「**只有**值班室和 start 播 room_tone」把默认值整个
## 翻过来了 —— 再往黑名单里补路径就是跟规则本身对着干：**新加的屏会默认有
## 底噪**，而用户要的默认是"没有"。所以这里改成白名单，两条老规则
## （2-6 楼、家）自动落进"其它"那一档，不用再单独点名。
##
## 用户前两句说的是**暂时**（"先取消" / "暂时取消掉"）—— 素材和结构都留着，
## 将来给某一屏配上音乐，往这张表里加一行就行。
##
## 路由每帧查一次（`_route_bgm()`，挂在 `_process` 里），但**只在"该放的那条
## 换了"的时候才碰播放器** —— 比的是**流本身**而不是场景路径，所以
## `main → game_over → main` 这种前后都该放底噪的切换，一个音符都不会重来，
## 开头那条"跨场景连续"的性质原样保住了。
const S_ROOM_TONE := preload("res://audio/ambience/room_tone.ogg")
## 底噪要压得很低 —— 它是"衬底"不是"音效"，压不住会盖过门和界面音。
## 这个数拿耳朵调，不是算出来的。
const ROOM_TONE_DB := -18.0

## 主菜单那首（用户给的素材，89 秒立体声）
const S_GATE_BGM := preload("res://audio/scene_audio/gate.mp3")
## **这个起点是量出来的，不是拍脑袋**：`ffmpeg -af volumedetect` 测得
## gate.mp3 均方 -29.7 dB / 峰值 -7.6 dB，room_tone.ogg 均方 -7.7 dB。
## 底噪按 -18 dB 放，落到耳朵里是 -25.7 dB；这里 +4 dB 让 gate.mp3 的均方也
## 落在 -25.7 dB 附近（音乐有结构，同样的均方会比噪声底显得更"在"），
## 峰值到 -3.6 dB，离削顶还有富余。**想再调大先看峰值**：+7.6 dB 就削顶了。
## 跟 ROOM_TONE_DB 一样，最后一步是拿耳朵定。
const GATE_BGM_DB := 4.0

## 哪几屏放主菜单那首（gate.mp3）。
##
## 家是 2026-09-10 加的（用户令「家里面的背景音乐使用和主页一样的 bgm」）——
## 2026-09-08 那句「家里面的声音也暂时取消掉」说的是**暂时**，这条就是那个"以后"。
## 路由比的是流：从 start（底噪）进家会淡进这首、从家去牛来 OS（静音）会淡出，
## 从 OS 回家再淡进来，都是现成的那套淡入淡出，不用另写。
const GATE_BGM_SCENES: PackedStringArray = [
	"res://gate.tscn",
	"res://home-behind_the_screen.tscn",
]

## 哪几屏放值班室底噪（用户令 2026-09-08：「只有值班室和 start 场景播放
## room_tone」）。**没列在这儿的一律没有背景音**，包括 2-6 楼、
## 结算屏、断电屏、牛来 OS、商店、帮助页……
##
## `start.tscn` 也在里面是用户点的名 —— 它是进值班室前那一屏，
## 跟值班室是同一段"上夜班"的气口，底噪连着才不会在门口断一下。
##
## 2F 蛇那间维修室（fix_room）和 3F 狼的维修室（wolf_fix）是 2026-09-10 加的
## （用户令「3 楼狼的维修室和 2 楼蛇的房间背景音乐使用和监控室一样的声音」）。
## 这两屏都是「坐在一个屋里、盯着一块屏、等玩偶来」—— 跟值班室是同一种夜班，
## 底噪也就是同一条。它们所在的楼层（floor2 / floor3 的走廊）照旧没有背景音：
## 从走廊进维修室淡进来、出来淡掉，这一进一出本身就是「进屋了」的提示。
const ROOM_TONE_SCENES: PackedStringArray = [
	"res://main.tscn",
	"res://start.tscn",
	"res://floor_scene/fix_room.tscn",
	"res://floor_scene/f3/wolf_fix.tscn",
]

## 换背景音时的淡入淡出。给半秒：切场景那一下硬切听得出"咔"的一声。
## agent boss 战那一屏：**代码流**（用户令 2026-09-12「boss战背景音效使用代码流」）。
## 自己合成的、24 秒无缝循环（`art/script/gen_codeflow_bgm.py`）：底噪 + 数据流 + 一格格的"字粒" + 换行的啾 ——
## 就是 `codespace.gdshader` 那片往下淌的伪字形的声音版。
## （当天中途换成过用户给的一条现成素材，用户看过之后说「改回之前的」，于是换回这一条。）
const S_CODE_FLOW := preload("res://audio/ambience/code_flow.ogg")
## **这个数是量出来的起点，最后一步该拿耳朵定**（同 GATE_BGM_DB 那条）：
## code_flow 均方 -26.1 dB / 峰值 -16.1；room_tone 均方 -7.7 按 -18 放 = 落到 -25.7。
## 要落在同一处得 +0.4，但这条里有"字粒"那种短促的响（比平铺的噪声底显眼得多），所以再压 3 dB。
const CODE_FLOW_DB := -3.0
## 哪几屏放代码流。boss 战那一屏本来没有背景音（不在白名单里），这是给它加的第一条。
const CODE_FLOW_SCENES: PackedStringArray = [
	"res://floor_scene/boss/agent_boss.tscn",
]

const BGM_FADE := 0.5

var _bgm: AudioStreamPlayer
## 当前这条的**淡入** tween。换歌时要先把它 kill 掉，否则它会跟紧接着开始的
## 淡出抢同一个 `volume_db`，听感是音量自己抽一下。
var _bgm_tw: Tween


## 把两条背景音都设成循环。**在 `_ready()` 里做一次**，不放路由里。
##
## 两个坑叠在一起：
##
## 1. 必须先接到局部变量再改 —— GDScript 不许给 const 的属性赋值，直接写
##    `S_ROOM_TONE.loop = true` 是**解析错误**（Cannot assign a new value to a
##    constant），整个 global.gd 都加载不了，Global 变成 null，全项目一起炸。
## 2. 局部变量**不能标注类型**，要靠 `:=` 推断成各自的真实类型
##    （AudioStreamOggVorbis / AudioStreamMP3）。标成基类 `AudioStream` 就报
##    "AudioStream 没有 loop 这个属性" —— 基类上确实没有。同 note.gd 里
##    `S_RING` 那条注释。路由函数拿到的正是基类，所以循环不能在那儿开。
##
## **循环在代码里开、不靠导入面板**：mp3 的 `.import` 默认是 `loop=false`，
## 放完一遍就没了。写在这儿的好处是谁重新导入一次都不会把循环弄丢，
## 而且看 global.gd 就知道它是循环的。
## （两个文件的**导入面板里也都写了 `loop=true`** —— room_tone.ogg 一直就是，
##   gate.mp3 是 2026-09-08 一起改的。这儿是第二道保险，不是唯一一道。）
##
## ## ⚠️ 验收的时候**别内联读 `Global.S_GATE_BGM.loop`**
##
## 那样读回来的是 **parse 时**的值 —— GDScript 把"常量 . 属性"整个当常量
## 表达式折叠掉了，看不见这个函数在 `_ready()` 里做的赋值。2026-09-08 写
## `_probe_bgm.gd` 时就这么误报过一次「gate.mp3 没设成循环」，查了三轮才发现
## 是**读法**错了：同一帧里先接局部变量再读、或者读 `播放器.stream.loop`，
## 都是 true。room_tone 那条之所以没露馅，是因为它的 `.import` 本来就是
## `loop=true`，折叠出来的值碰巧是对的。
func _loop_bgm_streams() -> void:
	var tone := S_ROOM_TONE
	tone.loop = true
	var bgm := S_GATE_BGM
	bgm.loop = true
	var flow := S_CODE_FLOW
	flow.loop = true


## 这一屏该放哪条？返回 `null` = 这一屏不要背景音。
func _bgm_for_scene(path: String) -> AudioStream:
	if GATE_BGM_SCENES.has(path):
		return S_GATE_BGM
	if ROOM_TONE_SCENES.has(path):
		return S_ROOM_TONE
	if CODE_FLOW_SCENES.has(path):
		return S_CODE_FLOW
	return null


## 每条背景音自己的音量
func _bgm_db(st: AudioStream) -> float:
	if st == S_GATE_BGM:
		return GATE_BGM_DB
	if st == S_CODE_FLOW:
		return CODE_FLOW_DB
	return ROOM_TONE_DB


## 每帧从 `_process` 调一次。**该放的那条没变就立刻返回**，一个属性都不碰。
func _route_bgm() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return                          # 还没进场景，别急着开声
	var want := _bgm_for_scene(tree.current_scene.scene_file_path)
	var now: AudioStream = _bgm.stream if is_instance_valid(_bgm) else null
	if want == now:
		return                          # 同一条（含"两边都没有"），接着放
	# 旧的那条**先从 `_bgm` 上摘下来**再交给淡出：摘掉之后它跟下面新建的那条
	# 互不认识，连着切两次场景也不会两个 tween 抢同一个播放器。
	if is_instance_valid(_bgm):
		var old := _bgm
		_bgm = null
		# **先改名再往下走。** 淡出要花 `BGM_FADE` 秒，这期间它还挂在 Global 底下；
		# 下面新建的那条也叫 `bgm`，重名时 `add_child()` 会**把新来的**改成
		# `@AudioStreamPlayer@244` 这种自动名（Godot 4 的行为，`force_readable_name`
		# 默认 false）。于是切过一次场景之后 `/root/Global/bgm` 就再也指不到正在
		# 放的那条了 —— 调试时看远程场景树、探针按名字数播放器全会被骗
		# （2026-09-08 `_probe_bgm` 就这么误报过一次"一条都没有"）。
		# 让**要走的那条**改名，正在放的那条就永远是干干净净的 `bgm`。
		old.name = "bgm_out"
		if _bgm_tw != null and _bgm_tw.is_valid():
			_bgm_tw.kill()              # 淡入还没跑完就换歌了
		_bgm_tw = null
		var out := create_tween()
		out.tween_property(old, "volume_db", -60.0, BGM_FADE)
		out.tween_callback(old.queue_free)
	if want == null:
		return                          # 这一屏就是要静
	_bgm = AudioStreamPlayer.new()
	_bgm.name = "bgm"
	_bgm.stream = want
	_bgm.volume_db = -60.0
	add_child(_bgm)
	_bgm.play()
	_bgm_tw = create_tween()
	_bgm_tw.tween_property(_bgm, "volume_db", _bgm_db(want), BGM_FADE)


# ============================================================================
#  跳杀那一声
# ============================================================================
## 全作十处跳杀都走这一个函数，**声音按角色查表**（见下面 `S_JUMPSCARE`）：
## 值班室五只（toy1 / cats / wolf / mama_caw / cow_father）、断电那一段
## （power_out）、5F 梦境的牛来妈、2F 的蛇、3F 那两只狼。
##
## **播放器挂在 Global 上，不挂在各自的场景里。** 跳杀最后一句就是
## `change_scene_to_file()` —— 挂在场景节点上的 AudioStreamPlayer 会跟着
## 整棵树一起释放，声音正好在最响的那一下被掐断。Global 是 autoload、
## 不随场景走，所以这一声能盖过切场景那一刻，一直响到结算屏。
## （同背景音路由那一节的理由，底噪也是为了跨场景连续才放这儿的。）
##
## ## 一只一条，**按角色分**（2026-09-08 用户换上了真素材）
##
## 在此之前全作八处跳杀共用一条占位音 `_placeholder_screech.ogg`
## （digital-audio/zap1，`audio/SOURCES.md` 里写着"CC0 源里没有真尖啸，
## 先拿它顶着把链路搭通"）。用户把那个文件删了、放进两条真的录音，
## 所以这里从"一条常量"改成"一张按角色查的表"。
##
## 素材是 `.m4a` 进来的，**Godot 4 读不了 m4a/AAC**（只认 wav / ogg / mp3），
## 已经转成 ogg；源文件 `.m4a` 原样留在旁边没删。
##
## ## 六只**各有各的声音**（2026-09-08 用户把素材配齐了）
##
## 全作**一共十处跳杀**，现在一处不借：
##
##     niulai   值班室的牛来（含成年体）+ 断电那一段            toy1 / power_out
##     mama     B1 的牛来妈 + 5F 梦境里那只                     mama_caw / dream_floor
##     father   牛来爸                                          cow_father
##     cat      豹拉                                            cats
##     wolf     值班室的狼 + 3F 巡逻的狼 + 3F 机体里那只        wolf / f3_wolf / wolf_fix
##     snake    蛇                                              floor2/snack
##
## 后缀不统一是**故意的**：用户给 ogg 就存 ogg、给 mp3 就存 mp3。
## Godot 4 两种都读得了（读不了的是 m4a/AAC，那两条进来时转过），
## 为了对齐后缀再转一道只会白掉一次质量。
const S_JUMPSCARE := {
	"niulai": preload("res://audio/jumpscare/niulai.ogg"),
	"mama": preload("res://audio/jumpscare/mama_niulai.ogg"),
	"father": preload("res://audio/jumpscare/niulai_father.mp3"),
	## 豹拉。**文件本身被提过一倍**（用户令 2026-09-08「源头上大小提升一倍」）：
	## 原件峰值只有 -15.9 dBFS，是六条里最闷的一条，跟牛来那条 -12.2 摆在一起
	## 明显小半截。+6 dB 之后是 -10.2，原件留在 art/lib/audio/user/ 那份
	## `cat_jumpscare_original.mp3` 里，要回退直接拷回来。
	"cat": preload("res://audio/jumpscare/cat.mp3"),
	## 狼。**开头 0.95 秒剪掉了**（用户 2026-09-09 问「是不是没有立刻嚎叫」）——
	## 原件前面有约 1 秒的低吼垫底，真正的嚎叫 1.05 秒才起来：到「峰值 -6dB」
	## 要 1165 ms，而其余五条是 78 / 101 / 308 / 316 / 337 ms。跳杀是画面和声音
	## 必须同一下的东西，慢一秒就成了"图先糊脸、狼后叫"。
	## 剪完 215 ms，跟别的排在一起了。切口加了 8 ms 淡入防爆音。
	## 原件在 scratchpad 的 jump_bak/ 和 art/lib/audio/user/（同 cat 那条的规矩）。
	##
	## ⚠️ **它还是六条里最轻的**：峰值 -19.1 dBFS，蛇是 0.0、牛来爸 -0.7。
	## 豹拉当初 -15.9 就被判"明显小半截"提了 +6 dB，按同一把尺子这条也该提，
	## 但**没动** —— 响度是听感的事，等用户拍板（memory/design-is-users-call）。
	"wolf": preload("res://audio/jumpscare/wolf.mp3"),
	"snake": preload("res://audio/jumpscare/snake.mp3"),
}
## 表里查不到的角色用哪一条。**现在十处跳杀全都传了 key，兜底路走不到了** ——
## 留着是为了以后加第七只玩偶时，忘了配音也不会变成"没有声音"。
const JUMPSCARE_FALLBACK := "niulai"
## 跳杀是全作最响的一下，不压。
##
## 用户这两条素材本身就不冲：峰值 -12.2（牛来）/ -13.9（牛来妈），
## 0 dB 播出来正好落在别的音效那条 -13 dBFS 的线附近
## （见 art/script/quiet_sfx.py 那次统一压音）。底噪是 -18 dB，
## 两者的差就是"惊"的幅度 —— 要更吓人就往上加这个数，**别去改文件**。
const JUMPSCARE_DB := 0.0

var _js_sfx: AudioStreamPlayer
## 并行那条路建过几个一次性播放器 —— 只用来起个不重的名字，会一直往上加。
var _js_once_n := 0


## 放一条**跨得过切场景**的一次性音。
##
## 挂在 Global（autoload）底下，所以 `change_scene_to_file()` 不会把它掐掉 ——
## 跟跳杀那一声同一个理由。放完自己 `queue_free`，不在 Global 底下攒播放器。
##
## **什么时候才需要它：声音比它那一屏活得久。**
## 牛来 OS 的关机音 3.34 秒，而关机流程是「淡出 0.8 秒 -> 换场景」，
## 挂在场景里会在 0.8 秒被切断、只听见四分之一。
## 反过来，本屏内就响完的（开机 0.55 秒、开关窗 0.08 秒）用场景自己的
## 播放器就行，别往 Global 上堆。
##
## 名字不叫 `bgm` 开头 —— `_probe_bgm` 数背景音播放器时按那个前缀过滤。
func play_oneshot(st: AudioStream, db := 0.0) -> void:
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.name = "oneshot"
	p.stream = st
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## 跳杀开演的同一帧调。**先调它再让 Sprite 显出来** —— 反过来的话
## 画面已经糊到脸上了声音才起，慢半帧就听得出来。
##
## `who` 是角色 key，见 `S_JUMPSCARE`。不传 / 传了表里没有的，走兜底那条。
## ## 两种放法，`parallel` 挑一种
##
##     false（默认，**正片**）  全作只有一个播放器，正响着就不许打断
##     true （**演示**）        一次一个一次性播放器，几声可以叠着响
##
## 正片要"只响一声"：两只在同一瞬间跳杀是真会发生的（toy1.gd 里那段
## "另一只可能已经先把人抓走了"说的就是它），不拦的话第二只会把已经
## 响到一半的那声掐掉重来，听感是"卡了一下"。
##
## **角色表的跳杀演示反过来**（用户令 2026-09-09「跳杀展示的声音应该是
## 并行的」）：那儿是玩家自己一只一只点着看的，画面只有 1.07 秒
## （16 帧 + 定格），而声音最长 4.33 秒（牛来那条）——
## 用正片那套的话，连点两只**第二只是哑的**，看着像素材没配上。
## 所以演示走一次性播放器：点一只响一只，叠着也无所谓，
## 播完 `finished` 自己 free 掉，不留节点。
func play_jumpscare_sfx(who: String = "", parallel := false) -> void:
	var st: AudioStream = S_JUMPSCARE.get(who, S_JUMPSCARE[JUMPSCARE_FALLBACK])
	if parallel:
		var one := AudioStreamPlayer.new()
		# **必须各叫各的名字。** 重名的话 Godot 不是在后面加个数字，而是
		# 把整个名字换掉（第二个直接叫 `@AudioStreamPlayer@2`）——
		# 那样按名字就再也认不出它们是同一批，调试和探针都抓瞎。
		_js_once_n += 1
		one.name = "js_once_%d" % _js_once_n
		one.stream = st
		one.volume_db = JUMPSCARE_DB
		add_child(one)
		# **挂在 Global 上而不是调用方身上**：演示那一层 1.07 秒就 queue_free 了，
		# 挂在它身上的话声音会跟着被掐断（剩下 3 秒听不到）。
		one.finished.connect(one.queue_free)
		one.play()
		return
	if not is_instance_valid(_js_sfx):
		_js_sfx = AudioStreamPlayer.new()
		_js_sfx.name = "jumpscare_sfx"
		_js_sfx.volume_db = JUMPSCARE_DB
		add_child(_js_sfx)
	# 这一判**必须在换 stream 之前**：给 AudioStreamPlayer 赋 stream 会把
	# 播放位置清零，先换再判等于已经把上一声掐了。
	if _js_sfx.playing:
		return
	_js_sfx.stream = st
	_js_sfx.play()



# ============================================================================
#  值班室的"活气" —— 主灯闪烁 + 桌面风扇 + 浮尘
# ============================================================================
## 为什么写在 Global 里：这跟背景音 (_route_bgm) 是同一类东西 ——
## **跨场景的环境状态**，而不是某个节点自己的行为。而且 background_front 上
## 已经挂着 cam_doors_and_light_contorl.gd，一个节点挂不了第二个脚本；
## 与其为了闪灯再往场景里拆节点，不如让 Global 直接驱动它，main.tscn 一行不用改。
##
## **闪灯的节奏不是这里算出来的，是 Blender 烤出来的。**
## art/script/build_office_flicker.py 里有两条手写的时间轴，4 秒 @ 24fps，
## 逐帧渲成真实 3D 光照 —— 灯暗下去的时候地面高光、墙上反弹、桌子投影是
## 一起变的，不是整幅图乘一个暗系数。两条分别是：
##
##   EVENTS    天花灯带 + 走廊夜灯（"上面的大灯"）
##   LAMP_MUL  桌上那盏台灯，**在主灯基础上再乘一层**
##
## 分两路是因为它们该长得不一样：楼里掉电两盏一起黑（台灯乘上去自然跟着掉），
## 但屋子好好亮着的时候，桌上那盏可以自己嗡嗡地抽两下 —— 那比两盏一起闪
## 吓人得多。窗外路灯和显示器反光**不归这两路管**，一直亮着：它们跟着灭的话，
## 闪的就不是"灯"而是整幅图的曝光。
##
## 96 帧里有七十多帧两路亮度都不变（常亮段），所以按 (主灯, 台灯) 这一对
## 去重成 19 张，下面 FLICK_INDEX 就是"第几帧用第几张"的索引表。
## 这里只做**播放**。
##
## 随机只保留很轻的一点（见 _update_lights）：循环之间随机停几秒、
## 偶尔单帧轻抖一下、停的时候台灯自己再抽两下。
## 用的还是烤出来的那几张，不凭空造亮度。
const T_ROOM_ANIM := preload("res://2d/office/room_anim.png")

## 闪灯雪碧图排了几列。**必须跟 art/script/post_office_flicker.py 里的
## `COLS` 一致** —— 那边摆图、这边分格，对不上就是每一帧都错位。
const ANIM_COLS := 2
const T_FAN := preload("res://2d/office/fan_spin.png")
const T_DUST := preload("res://2d/fx/prop/dust.png")

## 以下五行由 art/script/post_office_flicker.py 打印，改了时间轴要**整块**重新贴。
## 别只贴前三行 —— 时间轴上多插一档亮度，后面所有帧号就整体后移，
## BLIP_FRAMES / LAMP_BLIP_FRAMES 手抄的旧帧号会静默指到别的亮度上。
const FLICK_FPS := 24.0
const FLICK_INDEX: PackedByteArray = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 3, 4, 5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 6, 6, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7, 0, 0, 6, 0, 0, 0, 8, 8, 8, 9, 9, 10, 10, 11, 11, 12, 13, 13, 14, 14, 15, 15, 15, 7, 7, 16, 16, 16, 17, 17, 17, 0, 0, 0, 0, 0, 18, 0, 0]
## 每一张对应的主灯亮度 0…1，风扇和浮尘跟着它一起明暗
const FLICK_LIT: PackedFloat32Array = [1.000, 1.000, 0.080, 0.050, 0.860, 0.100, 1.000, 0.550, 0.030, 0.020, 0.060, 0.040, 0.140, 0.090, 0.300, 0.220, 0.440, 0.820, 0.620]

## 主灯"熄灭程度" 0…1（= 1 - 当前那一张的亮度）。公开给别处用。
var light_out := 0.0

# ---- 轻度随机。**只动节奏，不动亮度** —— 亮度只能取 FLICK_LIT 里烤好的那几档。
const HOLD_BETWEEN := Vector2(2.5, 8.0)   ## 两轮之间停在常亮帧上多久
const BLIP_EVERY := Vector2(3.0, 9.0)     ## 多久来一次单帧轻抖
const BLIP_LEN := Vector2(0.04, 0.10)
## 轻抖只用中等亮度那几张（0.25…0.70），不用全黑的 —— "轻度"
const BLIP_FRAMES: PackedByteArray = [7, 14, 16, 18]

# ---- 台灯单飞：主灯常亮、只有桌上那盏在抽的那几张。
## 这几张的主灯亮度是 1.000，所以插进来的时候风扇、浮尘、light_out 都不动 ——
## 天花板上什么都没发生，动的只有你手边这一盏。
## 专门用在两轮之间"停住"的那几秒：那段原本除了风扇什么都不动。
const LAMP_BLIP_FRAMES: PackedByteArray = [1, 6]
const LAMP_BLIP_EVERY := Vector2(1.4, 4.5)
const LAMP_BLIP_LEN := Vector2(0.05, 0.20)

# ---- 桌面风扇。6 帧 = 120 度 = 三片叶子转一整圈，取模就无缝。
const FAN_STEPS := 6
const FAN_POS := Vector2(520.0, 91.0)     ## post_office_flicker.py 算的落位
const FAN_FPS := 30.0
const FAN_DARK := 0.16                    ## 灯全灭时叶片压到多暗

# ---- 浮尘：一层很淡的颗粒慢慢飘，让常亮那几十帧也不至于完全静止。
const DUST_A := 0.051                     ## 2026-08-27 用户说太多了，砍到原来的 30%
const DUST_VEL := Vector2(-9.0, -5.0)     ## 像素/秒，往左上飘

var _amb_t := 0.0
var _flick_f := 0.0
var _flick_hold := 0.0
var _blip_at := 2.0
var _blip_until := 0.0
var _blip_idx := 5
var _lamp_at := 1.0
var _lamp_until := 0.0
var _lamp_idx := 1
var _bg: Sprite2D
var _fan: Sprite2D
var _dust: Sprite2D


## 找到 background_front 并把风扇 / 浮尘两层叠上去（只建一次）。
## 不在主场景（标题屏 / 结算屏 / 通关屏）时返回 false，什么都不做。
func _lights_ready() -> bool:
	if is_instance_valid(_bg) and is_instance_valid(_fan) 			and is_instance_valid(_dust):
		return true
	if get_tree() == null or get_tree().current_scene == null:
		return false
	var bg := get_tree().current_scene.find_child(
		"background_front", true, false) as Sprite2D
	if bg == null:
		return false
	_bg = bg

	# **贴图和分格以脚本为准**，场景里那张 room.png 只是给编辑器看的 ——
	# 跟门的雪碧图一个路子。Sprite2D 设了 vframes 之后画出来还是 2048x720，
	# 子节点（门、左右屏）的坐标一点都不用改。
	_bg.texture = T_ROOM_ANIM
	# **雪碧图是 2 列的网格，不是一长条**（2026-08-30）。
	#
	# 底图从 720 加高到 960 之后，19 帧竖着叠 = 2048x18240，超过 GPU 的
	# 16384 上限 —— Godot 报「Texture dimensions exceed device maximum」，
	# 整张图加载不出来、屋子直接消失。排成 2x10 = 4096x9600 就在限内。
	#
	# Sprite2D 的编号规则是 **frame = 行 * hframes + 列**（先横后竖），
	# 跟 post_office_flicker.py 摆放的顺序一致，所以帧号照旧当下标用。
	_bg.hframes = ANIM_COLS
	_bg.vframes = ceili(FLICK_LIT.size() / float(ANIM_COLS))

	# 扇叶排**第一个**子节点：画在房间上面、门和左右屏下面。
	# 排最后的话它会盖在左屏的读数上 —— 风扇在桌上，不该挡 UI。
	_fan = bg.get_node_or_null("fan") as Sprite2D
	if _fan == null:
		_fan = Sprite2D.new()
		_fan.name = "fan"
		_fan.texture = T_FAN
		_fan.hframes = 1
		_fan.vframes = FAN_STEPS
		bg.add_child(_fan)
		bg.move_child(_fan, 0)
	_fan.position = FAN_POS

	# 浮尘排最后，画在最上面 —— 灰尘飘在整个屋子前面。
	# region + texture_repeat 把 512 的图平铺到整幅，滚 region 就是无限滚动，
	# 不用写 shader 也不用摆粒子。
	_dust = bg.get_node_or_null("dust") as Sprite2D
	if _dust == null:
		_dust = Sprite2D.new()
		_dust.name = "dust"
		_dust.texture = T_DUST
		_dust.region_enabled = true
		_dust.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		bg.add_child(_dust)
	# **底图尺寸从贴图上现读，别写死**：2026-08-30 办公室从 2048x720 加高到
	# 2048x960，写死的 720 会让灰尘那层只铺住上面四分之三。
	var _bgt := _bg.texture
	# 横竖**都要除**：现在是网格不是竖条。
	var _bgsz := (Vector2(_bgt.get_width() / maxi(1, _bg.hframes),
			_bgt.get_height() / maxi(1, _bg.vframes))
			if _bgt else Vector2(2048, 960))
	_dust.region_rect = Rect2(Vector2.ZERO, _bgsz)
	return true


func _update_lights(delta: float) -> void:
	if not _lights_ready():
		return
	_amb_t += delta

	# ---- 播 Blender 烤出来的那条时间轴
	var idx := 0
	if _flick_hold > 0.0:
		_flick_hold -= delta          # 两轮之间停在常亮帧上，免得 4 秒一轮太机械
	else:
		_flick_f += delta * FLICK_FPS
		if int(_flick_f) >= FLICK_INDEX.size():
			_flick_f = 0.0
			_flick_hold = randf_range(HOLD_BETWEEN.x, HOLD_BETWEEN.y)
		else:
			idx = FLICK_INDEX[int(_flick_f)]

	# ---- 停住的那几秒里，让台灯自己抽两下。
	# 只在 idx 还是 0（主灯稳稳常亮）时插入 —— 主灯自己的时间轴正在走的时候
	# 不去掺和，两套节奏打架会闪得很脏。
	if _amb_t >= _lamp_at:
		_lamp_at = _amb_t + randf_range(LAMP_BLIP_EVERY.x, LAMP_BLIP_EVERY.y)
		_lamp_until = _amb_t + randf_range(LAMP_BLIP_LEN.x, LAMP_BLIP_LEN.y)
		_lamp_idx = LAMP_BLIP_FRAMES[randi() % LAMP_BLIP_FRAMES.size()]
	if idx == 0 and _amb_t < _lamp_until:
		idx = _lamp_idx

	# ---- 轻度随机：偶尔单帧抖一下。用的还是烤好的那几张中等亮度。
	if _amb_t >= _blip_at:
		_blip_at = _amb_t + randf_range(BLIP_EVERY.x, BLIP_EVERY.y)
		_blip_until = _amb_t + randf_range(BLIP_LEN.x, BLIP_LEN.y)
		_blip_idx = BLIP_FRAMES[randi() % BLIP_FRAMES.size()]
	if _amb_t < _blip_until:
		idx = _blip_idx

	_bg.frame = idx
	var lit := FLICK_LIT[idx]
	light_out = 1.0 - lit

	# ---- 风扇一直在转
	_fan.frame = int(fposmod(_amb_t * FAN_FPS, float(FAN_STEPS)))
	# 叶片是在满灯下渲的，灯暗了得跟着暗，不然停电时桌上飘着一片亮叶子
	var fv := lerpf(FAN_DARK, 1.0, lit)
	_fan.modulate = Color(fv, fv, fv, 1.0)

	# ---- 浮尘：灯灭了它也该跟着没（尘是被主灯照亮才看得见的）
	_dust.modulate.a = DUST_A * lit
	var r := _dust.region_rect
	var t := T_DUST.get_size()
	r.position = Vector2(fposmod(r.position.x + DUST_VEL.x * delta, t.x),
		fposmod(r.position.y + DUST_VEL.y * delta, t.y))
	_dust.region_rect = r


# ============================================================================
#  时间 —— 12AM 撑到 6AM 就算过关
# ============================================================================
signal hour_changed(hour: int)      ## 0 = 12AM，1…5 = 1AM…5AM，6 = 天亮
signal night_started(night: int)
signal night_cleared(night: int)

const HOUR_MAX := 6                 ## 到 6 点收工

## 一个游戏小时 = 多少真实秒（6 小时 = 一夜）。
##
## **老板视察模式里的「时间法则」可以把它改成 5..60**（用户令 2026-08-30，
## custom_night.gd 的 _apply_cheat 写）。所以出厂值要单独留一个常量，
## start_night() 每次开夜先归位 —— 不然开着挂调成 5 秒打完一把自定义夜，
## 回去打正常夜班一晚上只要 30 秒，而且存档里查不到任何痕迹。
const HOUR_SECONDS_DEFAULT := 60.0
var hour_seconds := HOUR_SECONDS_DEFAULT
var midnight_as_12 := false         ## true => 0 点显示 12:00AM；false => 00:00AM
var night := 1                     ## 第几夜
var hour := 0                       ## 当前整点，0 => 12 AM
var hour_t := 0.0                   ## 本小时已经过去多少秒
var running := false                ## 夜班进行中

## ---- 备用电池（用户令 2026-08-30）
##
## 值班台左屏「装备」页那颗键用的就是这两个函数。
## 规则：**电量高于 50 就不给用** —— 不拦的话满电时按一下，电池没了、
## 电量还是 100，玩家花的钱直接蒸发。拦在这里而不是只把按钮画灰，
## 是因为按钮状态是每帧刷的，中间隔着一帧就可能按进来。
const BATTERY_GAIN := 50.0

## ## 全 20 那一档**不给用电池**（用户令 2026-09-07）
##
## 自定义夜把六只全拉到 20，那就是这游戏最硬的一档。电池是补 50 电量的
## 保命道具 —— 留着它，最硬的一档就还有一条外面买来的退路，那一档就不叫
## 最硬了。所以**检测到全 20 就把电池关掉**。
##
## `MAX_SPEED` 必须跟 `custom_night.DIFF_MAX` 是同一个数。
## 这边不 import 那个场景脚本（Global 是自动加载的，反过来依赖界面场景
## 会绕成环），所以两处各写一份、靠这行注释挂钩。
##
## **要六只全部到 20**，包括商店买的牛来爸 —— 他没买的话 `custom_night`
## 那边会把他的难度压回去（`_enforce_locks()`），也就永远凑不齐全 20。
## 这是想要的：没集齐角色就不算真·全 20，电池照用。
##
## 遍历 `NIGHT_SPEED` 的键而不是另写一份名单：那张表的键**就是**这六个属性名
## （见它自己那段注释），另写一份迟早有一处漏掉新角色。
## 正常夜班难度表封顶在 6，永远凑不出 20，所以这条只会在自定义夜生效。
const MAX_SPEED := 20.0


func all_max_night() -> bool:
	for k in NIGHT_SPEED:
		if float(get(k)) < MAX_SPEED - 0.01:
			return false
	return true


func can_use_battery() -> bool:
	return (running and not all_max_night()
			and power <= BATTERY_GAIN and PlayersData.battery() > 0)


## 用一节电池：扣数量、补电量。返回成功没有。
## **先扣数量再加电** —— 反过来的话 use_battery() 万一失败（并发/存档只读），
## 电就白加了。
func use_battery() -> bool:
	if not can_use_battery():
		return false
	if not PlayersData.use_battery():
		return false
	power = minf(100.0, power + BATTERY_GAIN)
	return true


## 掉电基准：**一秒当多少个 tick 算**。
##
## 掉电现在是按真实时间算的（见 `power_reduce()`），这个数就是那把尺子 ——
## 它让「每 tick 掉 usage/360」这套原有配平在**任何帧率下**都得到同一个结果。
## 60 = 按 60 Hz 的手感锚（用户令 2026-09-06）。
##
## 换算：usage=1、power_lv=1 时，满电能撑 `100 * 360 / 60 = 600` 秒；
## 一夜是 `HOUR_MAX * hour_seconds = 6 * 60 = 360` 秒。
## **想整体调紧就只改这一个数** —— 改成 100 就是「满电正好撑一夜」，
## 五档电池的相对差距（360/390/420/450/500）不受影响。
const DRAIN_TICKS_PER_SEC := 60.0

## 电量每 0.01 秒掉一点。循环永不主动返回，所以只能靠 is_inside_tree() 收尾。
##
## 2026-08-27：main.tscn 的**根节点也挂着 global.gd**，跟自动加载的 Global 是
## 两份不同的实例。跳杀之后切到 game_over.tscn，那一份被移出场景树、协程却照样
## 被唤醒 —— 这时 get_tree() 是 null，下一句 create_timer 直接报
## "Cannot call method 'create_timer' on a null value"。
## 跟 cam.gd 的 _snow_flicker 一个套路：每次 await 醒来都先确认自己还在树上。
## 电量归零之后有没有已经切过断电屏。start_night() 会清掉，所以重开一夜还能再触发。
var _po_fired := false


func power_reduce() -> void:
	var last := Time.get_ticks_usec()
	while is_inside_tree():
		await get_tree().create_timer(0.01).timeout
		# **按真实流逝的时间掉电，不按 tick 数。**（2026-09-06）
		#
		# 原来是每醒一次固定掉 `usage / 360`。但 SceneTreeTimer 是每帧减一次
		# delta 的，**一帧最多响一次** —— 0.01 秒的定时器在 60 Hz 上就是
		# 60 次/秒，在 100 Hz 上才是名义上的 100 次/秒。于是掉电速度跟着
		# 玩家显示器的刷新率走，而时钟那头 `hour_t += delta` 是恒定的：
		#
		#     60 Hz  -> 60 tick/s  -> usage=1 满电撑 600 秒
		#     100 Hz -> 100 tick/s -> 撑 360 秒
		#     144 Hz -> ~72 tick/s -> 撑 500 秒     （一夜恒定 360 秒）
		#
		# 同一把游戏在不同机器上难度不一样，高刷屏反而更难。
		#
		# `DRAIN_TICKS_PER_SEC = 60` 是**按 60 Hz 的手感锚的**（用户令
		# 2026-09-06）：开发和 playtest 都在 60 Hz 上做的，所以这个值让
		# 60 Hz 玩家一点变化都感觉不到，高刷玩家从"偏难"回到这个手感。
		# 想整体调紧就改这一个数（改成 100 就是"满电正好撑一夜"）。
		var now := Time.get_ticks_usec()
		# **夹住 dt**：窗口最小化 / 断点停住 / 掉帧卡一下之后，两次醒来之间可能
		# 隔了好几秒，不夹的话一下就把电清零、当场弹断电屏。
		var dt := minf(float(now - last) / 1_000_000.0, 0.25)
		last = now
		# 老板视察模式：电量钉在满格。**写在掉电这一句的前面并且 continue** ——
		# 让它掉完再补回 100 的话，下面那个 `power <= 0` 的断电分支会在两次补
		# 之间被撞上（usage 高的时候一次掉 0.3%），开着挂照样弹断电屏。
		#
		# `last` 已经在上面更新过了，所以这条 continue 不会把跳过的这段时间
		# 攒到下一次去 —— 关掉挂之后不会突然多掉一大块。
		if cheat.countless_power:
			power = 100.0
			continue
		# **走 PlayersData.level()，不读 equipment**：那张表只是给装备页看的
		# 缓存（详见它自己的注释）。这里读它的话，**商店最贵的那件
		# 升级完全不生效** —— 除数永远是 1 级的 360。
		# level() 还会把值夹到 1..5：不夹的话 0 减 1 得 -1，
		# GDScript 的负索引取的是**最后一个**，0 级反而最耐用。
		power -= usage * dt * DRAIN_TICKS_PER_SEC / (
			[360.0,390.0,420.0,450.0,500.0][PlayersData.level("power_lv") - 1]
		)
		if power <= 0.0:
			power = 0.0                 # 夹住，别掉成负数
			# **不能在这里 return 退出循环** —— 退了之后 start_night() 也不会
			# 重新把它跑起来，重开一夜电量就永远不掉了。用一个标志位挡重入。
			if not _po_fired and _in_main():
				_po_fired = true
				get_tree().change_scene_to_file("res://power_out.tscn")

func _ready() -> void:
	apply_cursor()          # **放最前** —— 后面 power_reduce() 是死循环，走不出去
	# **只有 autoload 那一份能往下走。** main.tscn 的根节点（名字就叫 `global`）
	# 也挂着 global.gd，所以游戏里同时活着两份实例 —— 这件事本来只在
	# `_in_main()` / `_go_win()` 里防了"别切两次场景"，但 `_ready()` 里这几个
	# 副作用同样是各做一遍的，2026-09-06 实测到三个后果：
	#
	#   1. **底噪叠成两条。** 当时是 `_ready()` 里 `start_ambience()` 直接开的，
	#      开头那句"已经在放了，别叠第二条"判的是 `is_instance_valid(_amb)`，
	#      而 `_amb` 是**实例变量** —— 两份各有各的 null，谁也拦不住谁。跑起来
	#      /root/Global/ambience 和 /root/global/ambience 同时在放同一条
	#      room tone，值班室这一屏比别的屏响约 6 dB，而且只有这一屏是双份。
	#      （2026-09-08 改成按场景路由之后，开声那一步挪进了 `_process` 里的
	#        `_route_bgm()`，底下那句 `set_process(false)` 顺手也把这条堵上了；
	#        `_ready()` 现在只剩 `_loop_bgm_streams()`，做两遍也没有副作用。
	#        这条留着是因为下面第 2、3 条还要靠同一个判据。）
	#   2. **两个 100 Hz 掉电协程。** 第二份掉的是它自己那个 `power`，没人读，
	#      纯烧 CPU；切场景那一步有 `_in_main()` 挡着，所以只是白跑。
	#   3. **闪烁时间轴打架。** `_update_lights()` 找灯用的是
	#      `current_scene.find_child("background_front")`，**不是相对 self** ——
	#      两份都能找到同一个 `_bg`，然后各拿一套自己的随机相位
	#      （`_amb_t` / `_flick_f` / `_blip_*`）往同一个 `frame` 上写。
	#
	# 判据跟 `_in_main()` 第一句是同一条：`self != Global`。
	# 顺带 `set_process(false)`，把第 3 条那半也关掉 —— 光 return 只挡得住 _ready。
	#
	# **没有把脚本从 main.tscn 根节点上摘掉**，是因为那是场景文件里用户摆的东西；
	# 真要清理的话摘掉更干净，但那一步留给用户决定。
	if self != Global:
		set_process(false)
		return
	wire_hover()
	night = maxi(1, int(PlayersData.get_v("night")))
	get_player_equipment()
	_loop_bgm_streams()         # 只是把两条流设成循环；真正开声在 _route_bgm()
	start_night(night)          # 里面会调 set_toy_speed()
	power_reduce()          # 里面是 while true，放最后


# ================================================================ 进场前那一页
## ## 哪些兼职进门前要先过一页帮助（用户令 2026-09-06）
##
##     「将 f2-5 里面的兼职场景前都塞入一个这个」
##
## 表在这儿、不在四个入口各写一遍：**"哪些场景要过这一页"只该有一处说了算**。
## 四个入口（2F 走廊那扇门、3F 那颗房间按钮、电梯到 4F、5F 的梦境测试）
## 各自只改一行 —— 把 `change_scene_to_file(path)` 换成
## `change_scene_to_file(Global.help_pre_for(path))`。
##
## 查不到的场景**原样返回**，所以在任何一处换场景的地方套上它都是安全的：
## 2F 的 `walk._leave_to()` 管着整层十几扇门，套上去只有维修室那一扇会改道。
##
## `topic` 对应 `i18n/ui.csv` 里的 `HP_<topic>_T` / `HP_<topic>_1..n`，
## 页面本身见 `code/help_pre.gd`。
const HELP_PRE_SCENE := "res://help_pre.tscn"
## 进值班室之前那一页：黑底打字机「第 N 夜 / 00:00 AM」（自定义夜是「值班」），停 2 秒再退回去。
## 用户令 2026-09-13。**进 main.tscn 的两条路都先到这儿**（start._on_start / custom_night._on_start），
## 它演完自己切 main.tscn。详见 code/night_card.gd 文件头。
const NIGHT_CARD_SCENE := "res://night_card.tscn"
const HELP_PRE := {
	"res://floor_scene/fix_room.tscn": "FIX",
	"res://floor_scene/f3/wolf_fix.tscn": "WOLF",
	"res://floor_scene/f4/floor4.tscn": "LEOPARD",
	"res://floor_scene/f5/dream_you_are_niulai_ma.tscn": "DREAM",
}

## 一次性口信，读的那一方（`help_pre.gd`）读完立刻清掉 ——
## 同 `board_from` / `shift_report` 那套规矩。
var help_pre := {}


## 要去 `path`，先问一句：这一站要不要过帮助页？
##
## 要 -> 填好口信，返回帮助页的路径；不要 -> 原样返回 `path`。
## 调用方**照常做自己的淡出**，这儿只换一个目的地。
func help_pre_for(path: String) -> String:
	var topic := String(HELP_PRE.get(path, ""))
	if topic.is_empty():
		return path
	help_pre = {"topic": topic, "next": path}
	return HELP_PRE_SCENE


# ================================================================ 鼠标指针
## ## 全作换掉系统那支白箭头（用户令 2026-09-06：「搞一个 png 并且替代原本的
## 鼠标指针材质」）
##
## 图是 `python art/svg/gen_cursor.py` 出的，五张：默认 / 能点 / 能拖 / 能缩 /
## 进不去。为什么要五张、为什么长这样，全写在那个脚本的文件头里。
##
## ## 为什么放在 Global 的 `_ready()`
##
## `Input.set_custom_mouse_cursor()` 改的是 **DisplayServer 上的全局状态** ——
## 设一次管整个进程，`change_scene_to_file()` 不会把它重置（跟
## `Input.mouse_mode` 同一回事，见 `roam.gd` 那段注释）。所以它属于"开机做一次"
## 的事，而 Global 是全作唯一一个从头活到尾的自动加载。
##
## 摆在 `_ready()` 的**第一行**：这个函数最后那句 `power_reduce()` 里是
## `while is_inside_tree()` 的死循环、从来不返回，写在它后面的代码等于没写
## （2026-08-29 那个 `cheating()` 协程就是这么死的，见下面那段注释）。
##
## ## 热点必须跟画图那边对上
##
## `(5, 3)` 是笔尖在这张 48x48 图里的像素坐标，跟 `gen_cursor.py` 的 `HOTSPOT`
## 是**同一个数抄了两份**（GDScript import 不了 Python）。改图形要两边一起改，
## 只改一边的后果是"点到的地方跟看到的尖不是一处"—— 而这游戏满屏都是
## 112 px 的门按钮和 48 px 的把手，差几个像素就点不中。
const CUR_HOTSPOT := Vector2(5, 3)
const CURSORS := {
	Input.CURSOR_ARROW: preload("res://2d/ui/cursor/cur_arrow.png"),
	Input.CURSOR_POINTING_HAND: preload("res://2d/ui/cursor/cur_hand.png"),
	Input.CURSOR_MOVE: preload("res://2d/ui/cursor/cur_move.png"),
	Input.CURSOR_FDIAGSIZE: preload("res://2d/ui/cursor/cur_size.png"),
	Input.CURSOR_BDIAGSIZE: preload("res://2d/ui/cursor/cur_size.png"),
	Input.CURSOR_FORBIDDEN: preload("res://2d/ui/cursor/cur_no.png"),
	## 文本输入（用户令 2026-09-08「输入玩家名字的时候应该有输入指针提示」）。
	## 全作只有账号页取名字那一个输入框会用到它 —— 但**不能不给**：
	## 少一个形状，鼠标一进输入框就跳回系统的白色 I 形，
	## 跟自绘光标并排看着像光标坏了（同下面那段"少换一个就露馅"）。
	Input.CURSOR_IBEAM: preload("res://2d/ui/cursor/cur_text.png"),
}


## 六个形状一起换。**少换一个就露馅**：这游戏鼠标几乎一直压在按钮上，
## 只换 ARROW 的话一进按钮就跳回系统的白手形，看着像自制光标坏了。
##
## 六张图的**箭身完全一样、热点全是 (5, 3)**，区别只在右下角那枚角标 ——
## 所以切形状时指针不会"跳"。新加形状必须守住这条：
## 画一支真的 I 形光标（笔尖在正中）会让鼠标一进输入框就位移一下。
##
## 两条对角缩放（F/BDIAGSIZE）共用一张图 —— 角标画的是"能缩"这件事，
## 不是"往哪个方向缩"；为了另一条对角再出一张镜像图，在 22 px 的角标里
## 根本看不出区别。
func apply_cursor() -> void:
	for shape in CURSORS:
		Input.set_custom_mouse_cursor(CURSORS[shape], shape, CUR_HOTSPOT)


## 退出前把六张图**还给引擎**。
##
## 不还的话关游戏时控制台会喷一串：
##
##     ERROR: 6 RID allocations of type '...Texture' were leaked at exit.
##     ERROR: Parameter "RenderingServer::get_singleton()" is null.   x6
##
## 原因是自定义光标的贴图被 **DisplayServer** 拿着，而 DisplayServer 比
## RenderingServer 活得久 —— 关闭时它再去释放那 5 个 RID，渲染服务器已经没了。
## 传 `null` 等于"这个形状恢复系统默认"，DisplayServer 当场松手，
## 那时候 RenderingServer 还在，就干净了。
##
## （纯属退出时的噪声，不影响玩；但一串红字会盖住真正该看的日志。）
func _exit_tree() -> void:
	for shape in CURSORS:
		Input.set_custom_mouse_cursor(null, shape)


# ================================================================ 悬停音
## ## 鼠标扫到**门标**、或者准星锁上目标，滴一声（用户令 2026-09-06）
##
##     「lesiakower-minimalist-button-hover-sound-effect-399749
##       当鼠标或者中间的准星锁定的时候 播放这个」
##
## ## 这儿只有播放器，**不负责挂给谁**
##
## 第一版在这儿盯着场景树的"有新节点"信号，任何 `BaseButton` 一进树就自动接上，
## 于是全作每一颗按钮（商店、菜单、平板机位、强制唤醒……）都会响。
## **用户当天就否掉了**：「你怎么把 hover 音效全部都部署到全部按钮了
## 目前只部署我当时任务指定的按钮」。
##
## 那条用户令是在梦境那一屏下达的，说的是**那一屏里鼠标扫过的东西和中间那个
## 准星** —— 不是"全作所有按钮"。自动挂省的是接线的事，代价是把一条局部规则
## 悄悄改成了全局规则，而那不是该替用户做的决定。
##
## 所以现在：**谁要响谁自己接**。目前三处：
##   · `code/dream/dream_doors.gd`  门标按钮的 `mouse_entered`
##   · `code/dream/dream_hud.gd`    准星咬上新目标
##   · `code/floor3/wolf_hud.gd`    同上（两处准星是同一套 HUD）
##
## 以后想给别的按钮加，就在那颗按钮那儿接一句
## `b.mouse_entered.connect(Global.ui_hover)` —— 一处一处地加，不再一网打尽。
##
## ## 一个播放器 + 一道冷却
##
## **共用一个 `AudioStreamPlayer`**：鼠标扫过一排门标时 `play()` 是重新起播，
## 不会叠成一片。冷却 `HOVER_GAP` 挡的是另一件事 —— 同一帧里两条路都命中
## （鼠标压在门标上、准星正好也对着它），那会连响两声。
##
## ## 音量要**加**不是减
##
## 这个素材本身很轻：峰值 -22.9 dB、平均 -45 dB（ffmpeg volumedetect 量的）。
## 原样播在这游戏里基本听不见，所以推 +10 dB —— 推完峰值约 -13 dB，
## 还留着足够的余量，不会削顶。
const S_HOVER := preload(
		"res://audio/ui/lesiakower-minimalist-button-hover-sound-effect-399749.mp3")
const HOVER_DB := 10.0
const HOVER_GAP := 0.09

var _hover_sfx: AudioStreamPlayer
var _hover_t := -1.0


func wire_hover() -> void:
	_hover_sfx = AudioStreamPlayer.new()
	_hover_sfx.name = "sfx_ui_hover"
	_hover_sfx.stream = S_HOVER
	_hover_sfx.volume_db = HOVER_DB
	add_child(_hover_sfx)


## 滴一声。**要响的地方自己调**（见上面那段）。
func ui_hover() -> void:
	if _hover_sfx == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	if _hover_t >= 0.0 and t - _hover_t < HOVER_GAP:
		return
	_hover_t = t
	_hover_sfx.play()



## **原来这里还有一个 cheating() 协程，2026-08-29 删了。** 它有两个毛病：
##
## 1. **永远跑不到。** 它写在 `power_reduce()` 后面，而那个函数里是
##    `while is_inside_tree()` 的死循环、**从来不返回** —— _ready() 走到
##    power_reduce() 就再也没往下走过。
## 2. **真跑到就是卡死。** 它的 `while true` 里 `await` 在 `if` 里面：
##    开关关着的时候一圈一次 await 都不做，整帧被这个循环吃掉，游戏当场僵住。
##    （开关默认就是关的，所以只要它被调到就必死。）
##
## 无限电力现在直接做在 `power_reduce()` 的掉电那一句里 —— 本来就是
## 「这一档不掉电」，不需要另开一个协程去跟它抢着写同一个变量。
func _process(delta: float) -> void:
	
	usage = 0
	for k in power_used:
		if power_used[k].is_use:
			usage += int(power_used[k].weight)
	#print_debug(usage)
	# 放在 running 之前：死了那一下、天亮那一下，灯该照闪不误
	_update_lights(delta)
	# 同理放在 running 之前 —— 主菜单、结算屏、2-6 楼，`running` 都可能是 false，
	# 但每一屏该放什么背景音照样得跟着换。**没变就是一次比较**，很便宜。
	_route_bgm()
	if not running:
		return
	hour_t += delta
	while hour_t >= hour_seconds:
		hour_t -= hour_seconds
		hour += 1
		hour_changed.emit(hour)
		if hour >= HOUR_MAX:
			running = false
			night_cleared.emit(night)
			_go_win()
			return


## 只有 autoload 那一份、而且正在主场景里，才允许切场景。
##
## 两层判断缺一不可：
##   · self != Global —— main.tscn 的根节点也挂着 global.gd（见 power_reduce
##     的注释），游戏里同时跑着两份实例，不判就会连着切两次。
##   · 场景必须是 main.tscn —— 标题屏/结算屏/通关屏上时钟和电量照样在跑，
##     不判的话人在菜单上会被莫名其妙拽进通关屏或断电屏。
func _in_main() -> bool:
	if self != Global or get_tree() == null:
		return false
	var cur := get_tree().current_scene
	return cur != null and cur.scene_file_path == "res://main.tscn"


## 天亮了 —— 切通关屏。
##
## **只让 autoload 那一份切场景。** main.tscn 的根节点也挂着 global.gd
## （见 power_reduce() 的注释），所以游戏里同时跑着**两份** global.gd 实例，
## 两份的 _process 都会走到 6 点。不判一下的话 change_scene_to_file 会被
## 连着调两次；而且被跳杀打断时只有 autoload 那份的 running 被置了 false，
## 场景那份照样会走到点 —— 死了反而弹通关屏。
##
## 这里也不判"是不是已经死了"：跳杀会把 Global.running 设成 false，
## 上面的 `if not running: return` 早就把这条路堵死了。
func _go_win() -> void:
	if not _in_main():
		return
	# **推进度要放在 _in_main() 之后**：main.tscn 的根节点也挂着这个脚本，
	# 两份实例的 _process 都会走到 6 点。放前面的话一晚上会加两次。
	# **发工资在推进度之前**：`_advance_night()` 的守卫会在第 6 夜提前 return，
	# 而正式值班每上一班都要发钱 —— 塞进那个函数里的话第 6 夜起一分钱拿不到。
	_pay_night()
	# 第 5 夜打完、刚好转正 -> 这一次也走升职恭喜页（用户令 2026-09-10
	# 「如果第 5 夜完成后转正也使用特殊胜利画面」）
	var to_staff := _advance_night()
	# **赢了就一定落盘**，不管夜数有没有变（用户令 2026-08-29）。
	#
	# 不这么写的话有个坑：通过第 5 夜、或者通过自定义夜，_advance_night()
	# 会提前 return —— 那两条路**一个字节都不会写盘**。现在没别的东西要存
	# 所以看不出来，但以后一旦在通关时发工资 / 升职，那些改动就会在
	# 这两种情况下悄悄丢掉。统一在这儿存一次，加新东西不用再想起来补 save。
	# 经理升职考核（用户令 2026-09-02）：自定义夜五只全 20 打通。
	# **放在 save_data() 之前**，跟发工资/推夜数一样只改内存，统一由下面那一句落盘。
	# **考核之前先记下"之前考过没有"**：这一局要是正好第一次考过，
	# 它拿的是 2000 那封，不该再按自定义夜报酬多发一份（用户令 2026-09-10）。
	var passed_before: bool = PlayersData.exam_passed()
	var promoted := _settle_exam()
	_pay_custom(passed_before)
	PlayersData.save_data()
	# 升上去的**那一次**才放专属恭喜页；已经是经理（或老板）再打，
	# 走的还是带时间的普通通关屏（用户令 2026-09-02）。
	# 转正和升经理不会撞在同一夜：转正只在正片，考核只在自定义夜。
	if to_staff or promoted:
		promo_kind = "staff" if to_staff else "manager"
		get_tree().change_scene_to_file(PROMO_SCENE)
	else:
		get_tree().change_scene_to_file("res://you_win_demo.tscn")


## 经理升职考核 —— 自定义夜把五只全拉到 20 打通（用户令 2026-09-02）。
##
## ## 判定为什么读 Global 的五个 speed，而不是记一个"点过考核按钮"的标记
##
## 自定义夜那一屏的「经理升职考核」按钮只是**一键把五个数拉到 20**，
## 玩家照样可以手动一个个调到 20 —— 那也该算数。记标记的话，
## 手调到全 20 的人打通了什么都拿不到，而且他没法知道为什么。
## 直接看开局那五个数值，规则就只有一条："五只都是最难"。
##
## ## 钱和升职分开
##
## 2000 **只发第一次**（用户令 2026-09-10：「当完成第一次经理考核后的自定义夜
## 给钱的算法是……」—— 考过之后的自定义夜，全 20 的也算，一律按难度发，
## 见 `_pay_custom()`）。之前那条是「每次打通都发」（2026-09-02），被这条盖掉了。
## 升职也只有一次，因为 rank 是单调的。
##
## **作弊不算**（用户令 2026-09-10「作弊不给钱」）：开着老板视察模式里任何一样
## （见 `cheating()`）打通的全 20，不给钱、不记"考过"、也不升职。
## 正式员工本来就开不了那一页，所以升职这一条实际上碰不到。
##
## 返回值 = 这一次是不是真的把人从正式员工升成了经理，
## 也就是"要不要放专属恭喜页"。
func _settle_exam() -> bool:
	if not _is_manager_exam() or cheating():
		return false
	if not PlayersData.exam_passed():
		PlayersData.data["exam_passed"] = true
		PlayersData.post_mail("exam", _progress_night(), EXAM_PAY)
	else:
		PlayersData.data["exam_passed"] = true   # 老存档是推出来的，这一次顺手落成键
	# **只升不降**，同 _promote()：以后要是有降级剧情，别让打一把考核就升回去。
	if PlayersData.rank() == PDATA.Rank.STAFF:
		PlayersData.data["rank"] = int(PDATA.Rank.MANAGER)
		# 升职通知（用户令 2026-09-07）。落款是**老板** —— 升经理是老板的事，
		# 首席研究员管不着（他自己也只是个研究员）。
		# 同样不带钱：奖金那 2000 已经在上面那封 exam 信里了。
		#
		# **发在 rank 写完之后**：信里那句"你现在是经理"是这一刻才成立的。
		PlayersData.post_mail(MAIL_PROMO_MGR, _progress_night(), 0)
		return true
	return false


## 自定义夜里发的信印哪一夜（2026-09-11 存档体检）。
##
## **不能用 `night`**：自定义夜开局走的是 `start_night(1)`（拿第 1 夜当难度基准），
## `night` 在这一局里恒为 1 —— 考核奖金、升经理通知、自定义夜报酬于是全印成
## 「第 1 夜」，打到第 7 夜的人看着像一封几个礼拜前的旧信。三个存档里的
## exam / promo_mgr 信当时查出来全是 night 1。
##
## 印存档里的进度夜数，跟军火广告、市场局那几封（`PlayersData.get_v("night")`）
## 一个口径。**只给自定义夜那几封用** —— 正片的工资 / 转正信印的是刚打完的
## 那一夜，那边 `night` 是对的。
func _progress_night() -> int:
	return int(PlayersData.get_v("night"))


## ## 自定义夜报酬（用户令 2026-09-10）
##
##     「当完成第一次经理考核后的自定义夜给钱的算法是 蛇是一个难度一块钱
##       其他一个难度给 2 块 然后乘以随机范围 1.0-1.5」「并且底薪是 50」
##     「作弊不给钱」
##
##     报酬 = 50 + round( (蛇 x 1 + 其余每只 x 2) x rand(1.0, 1.5) )
##
## **底薪不乘随机数** —— 底薪就是保底的那一块，随机的是按难度给的那一块。
## 要连底薪一起乘，把 CN_BASE_PAY 挪进括号里。
##
## 「其余」= 牛来 / 豹拉 / 狼 / 牛妈妈，外加**买了的**牛来爸（没买他不上场，
## 自定义夜那一行是锁着的，Global 里却可能留着上一把的数 —— 同代打的倍速）。
## 全 20 = 50 + 180 x 随机（没买牛来爸）/ 50 + 220 x 随机（买了）。
##
## 三道闸，缺一不发：自定义夜、没作弊、**这一局开打之前**就已经考过经理
## （第一次考过的那一局拿的是 2000，不叠这一份）。
## 跟工资一样是**一封信**，在牛来 OS 的邮箱里领；输了什么都没有。
const CN_BASE_PAY := 50
const CN_PAY_RAND := Vector2(1.0, 1.5)
const CN_PAY_KIND := "cn_pay"
## 每只每一级难度给几块。键就是 Global 里的属性名。
const CN_PAY_RATE := {
	"toy1_speed": 2, "cats_speed": 2, "wolf_speed": 2, "mama_speed": 2,
	"father_speed": 2, "snack_speed": 1,
}


## 老板视察模式里开没开任何一样（用户令「作弊不给钱」）。
##
## 三条特权（cheat 字典）之外，**时间法则也算**：它在同一页上，而且只有
## 一个方向 —— 滑条最长就是出厂的 60 秒，动了就是把夜班缩短。
## 一夜 30 秒的全 20 跟一夜 6 分钟的全 20 不是一回事；不算的话，
## 缩到最短就能 30 秒领一份报酬。要把时间法则排除在外，删掉最后那一行。
func cheating() -> bool:
	for k in cheat:
		if cheat[k]:
			return true
	return not is_equal_approx(hour_seconds, HOUR_SECONDS_DEFAULT)


## 按难度给的那一块（乘随机数之前）。
func custom_bonus() -> float:
	var sum := 0.0
	for k: String in CN_PAY_RATE:
		if k == "father_speed" and not bool(PlayersData.get_v("papa")):
			continue
		sum += maxf(0.0, float(get(k))) * float(CN_PAY_RATE[k])
	return sum


## 给定随机系数时的报酬（拆出来是为了能测：随机数从外面传进来）。
func custom_pay(roll: float) -> int:
	return CN_BASE_PAY + int(round(custom_bonus() * roll))


func _pay_custom(passed_before: bool) -> void:
	if not custom_night or cheating() or not passed_before:
		return
	PlayersData.post_mail(CN_PAY_KIND, _progress_night(),
			custom_pay(randf_range(CN_PAY_RAND.x, CN_PAY_RAND.y)))


## 这一局是不是"五只全 20 的自定义夜"。
##
## 用 `>=` 不用 `==`：speed 是 float，而且以后要是有别的地方把某只调到 21，
## 那只有更难，没道理反而不算通过考核。
func _is_manager_exam() -> bool:
	if not custom_night:
		return false
	for k in exam_keys():
		if float(get(k)) < float(EXAM_LEVEL):
			return false
	return true


## 这一局要核对哪几只。**买了牛来爸就把他也算上**（用户令 2026-09-09
## 「6 个角色全 20」）—— 但只在买了的时候：没买那一格永远是 0，
## 算进去等于把升职锁死在一个付费项后面（EXAM_KEYS 那段注释说的就是这个）。
##
## `custom_night.gd` 的 `_is_exam_set()` 用的是同一条规矩（它那边是按
## "这一行锁没锁"判的，等价）。**两处必须一致**，否则会出现"按钮亮着
## 但升职信不来"。
func exam_keys() -> Array:
	var ks: Array = EXAM_KEYS.duplicate()
	if bool(PlayersData.get_v("papa")):
		ks.append("father_speed")
	return ks


## 通关发工资 —— 往邮箱里塞一封工资单（用户令 2026-08-30）。
##
## **钱不直接进账**，只发信；玩家得去员工档案 → 邮箱里自己领。
## 这样"有钱没领"是一个看得见的状态（档案入口那个感叹号），
## 比默默加一笔数字有反馈得多。
##
## 两条路分开写：
##   · **考核期（第 1..5 夜）** 按 `has_wage_for()` 去重。电梯的自由值班能回头
##     打已经通过的夜，不去重的话第 1 夜可以无限刷 100 块。
##   · **正式值班（第 6 夜起）** 不去重，每上一班发一次 —— 它本来就是可重复的班。
##     （2026-08-30 前还多一条理由：那时 `night` 卡在 6 不再变，用夜数去重
##     等于只发一次。现在夜数会一直往上跑，去重也能工作了，
##     但正式班本来就该每班都发，行为不变。）
##
## 自定义夜不发钱：那是自己调着玩的，不算工。
func _pay_night() -> void:
	if custom_night:
		return
	if not PlayersData.is_duty(night) and PlayersData.has_wage_for(night):
		return
	PlayersData.post_mail("wage", night, PlayersData.wage_for(night))


## 通关之后推进度（用户令 2026-08-29）。三个条件缺一不可：
##
## | 条件 | 为什么 |
## |---|---|
## | 不是自定义夜 | 自定义夜是自己调着玩的，不算进度 |
## | 确实赢了 | 只有 _go_win() 会走到这儿，输了走的是 game_over |
## | 夜数 >= 1 | 傅健式防御；**上限已经没有了**（2026-08-30） |
##
## ## 只写存档，**不动 Global.night**
##
## 这两个是不同的东西：
##   · `Global.night`          = 现在正在打的是第几夜（运行时）
##   · `PlayersData["night"]`  = 打到第几夜了（进度，要活过关掉游戏）
##
## 通关屏 you_win_demo.gd 显示的是 `Global.night` —— 在这儿把它加 1 的话，
## 刚通过第 1 夜，屏幕上会显示"第 2 夜"，等于告诉玩家他通的是下一夜。
##
## 而电梯面板的「第 n 夜」和 2F..6F 的解锁读的都是存档，所以写存档就够了：
## 玩家回到标题屏看到的是新进度，点 START 时 start.gd 会拿存档里那一夜开局。
## 返回真 = 这一夜打完**刚好转正**（给 _go_win 挑结算屏用）。
func _advance_night() -> bool:
	if custom_night:
		return false
	# **不再卡上限**（2026-08-30 用户令）。第 7、8、9… 夜一直往上记，
	# 屏幕上的数字跟着变；难度封顶在第 6 夜，那是 set_toy_speed() 的事。
	# 旧版写的是 `night >= NIGHT_TOP`（=6），打完第 6 夜存档还是 6。
	if night < 1:
		return false
	# **只改内存不落盘** —— 落盘统一交给上面 _go_win() 那一句，
	# 免得一次通关写两遍文件。
	PlayersData.data["night"] = night + 1
	return _promote(night)


## 通关之后升职。现在只有一条规则（用户令 2026-08-29）：
## **打通第 5 夜 -> 转正（实习生 → 正式员工）**。
##
## 这一条同时把好几件事一起解锁，是故意的：
##   · 电梯里那颗「自由值班」开关要正式工才按得动（elevator.gd 的 SW_RANK）
##   · 商店里的牛牛爸 / 燕子管道回声检测系统也要正式工
## 也就是说「通关第 5 夜」是这个游戏的第一道分水岭。
##
## **只升不降**（`rank() < 目标` 才写）：以后要是加了「降级」的剧情，
## 通关一次就把人升回去，那个剧情等于白做。
##
## 跟 _advance_night() 一样**只改内存不落盘**，落盘统一交给 _go_win()。
## 返回真 = 这一次真的把实习生升成了正式员工（一个存档只会有一次）。
func _promote(cleared: int) -> bool:
	if cleared == NIGHT_MAX and PlayersData.rank() < PDATA.Rank.STAFF:
		PlayersData.data["rank"] = int(PDATA.Rank.STAFF)
		# **发一封转正通知**（用户令 2026-09-07）。抬头是玩家自己的名字，
		# 落款是首席研究员 —— 开场那通电话里就是他说的"连上五个夜班，
		# 转正考核就算过了"（i18n 的 PH_D1_02 / PH_D1_04），
		# 这封信是那句话的兑现，别换成别人。
		#
		# **不带钱**（amount 0）：第 5 夜的工资信已经在 `_pay_night()` 里发过了，
		# 再塞一笔就成了打一夜拿两份。这封是通知，不是奖金。
		#
		# 排在 `_pay_night()` 之后发 —— 邮箱是新的在最上面，
		# 玩家进去先看见"转正了"，工资单在它下面。
		PlayersData.post_mail(MAIL_PROMO_STAFF, cleared, 0)
		return true
	return false


## 开一夜（过关后调 start_night(night + 1) 进下一夜，重开本夜就传同一个 n）。
##
## 2026-08-27：**per-night 的状态全部在这里归位**。加了结算屏的 RETRY 之后
## 这一点才要紧 —— 死的时候门可能是关着的、玩偶停在某个房间、平板还举着，
## 只重置电量和时间的话重开一夜会带着上一局的残留状态进去。
func start_night(n: int) -> void:
	night = n
	# 把装备缓存从存档重灌一遍。**这是它唯一靠谱的刷新点** ——
	# 买升级只能在商店，而从商店回来开夜必经这里。
	# _ready() 里那一发指望不上：autoload 是一个一个挂上去的，
	# 挂完就立刻跑 _ready，排在后面的 PlayersData 那时还没读档。
	get_player_equipment()
	# **每次开夜先把挂全关掉。** 挂只在自定义夜晚那一屏打开（custom_night.gd
	# 的 _apply() 会在这之后立刻写回来），所以正常夜班、以及从结算屏 RETRY
	# 回来重开的那一次，都会干干净净。
	#
	# 不清的话：开着挂打完一把自定义夜，回大厅点 START 打正常夜班，
	# 电量还是不掉 —— 而且存档里查不到任何痕迹，纯靠内存里赖着。
	for k in cheat:
		cheat[k] = false
	# 时间法则不在 cheat 那个字典里（那里面全是 bool），单独归位。
	hour_seconds = HOUR_SECONDS_DEFAULT
	# **每夜都要重摆**：从结算屏 RETRY 回来、或者过关进下一夜，
	# 都会再走这里。放在 _ready() 里的话一辈子只摆一次。
	set_toy_speed(n)
	hour = 0
	hour_t = 0.0
	power = 100.0
	usage = 1
	running = true
	for k in power_used:                # 门全开、平板放下
		power_used[k].is_use = false
	cam_busy = false
	_po_fired = false
	# **视角必须扳回朝前。** player_look 只在 player.gd 的 _on_turn_pressed 里被
	# 翻过，没有任何地方复位 —— 在回头看的时候被抓（牛来妈趴窗那一下就是这样），
	# 它会一直留着 false，**下一夜一进场镜头就是对着身后那面墙的**。
	# 实测：不加这句，start_night 之后进 main，相机 y 会朝 2064 那一端跑。
	player_look = true
	turn_busy = false
	# **蛇的"冒头没冒头"也要复位。** 只有 snack.gd 的 move() 写它；夜班在它
	# 冒着头的时候结束（天亮 / 断电 / 跳杀），这个 true 就跨夜留下来了。
	# 后果是下一夜从第 0 帧起：左屏 warning 图标亮着、身后那条蛇画着、
	# 心灵感应面板报"在身后"，而 snack.gd 那边的 HP 是新节点的 0 —— 状态对不上。
	snack_is_show = false
	# 三只各自归位。数值要跟各自 _ready() 里 moves(n) 的起点一致，
	# 否则从结算屏 RETRY 回来，它们会接着上一局死掉时的位置继续走。
	toy1_loc = 1
	cats_loc = 1
	wolf_loc = 3
	mama_cow = 3
	# 牛来爸也要归位。**哪怕玩家没买他也得复位** —— 这个变量是
	# toy_radar / yunque_detect 在读的，留着上一局的 16（"在你身后"）
	# 会让下一夜一开局面板上就报"他在你背后"，而实际上他根本没上场。
	father_cow = 3
	
	player_view_cam = 1
	night_started.emit(night)
	hour_changed.emit(hour)


## 全开时的 usage。进度条拿它把 usage 归一化成 0…1。
##
## 注意不能再用 power_used.size() —— 那是「有几个开关」，加了 weight 之后
## 跟「满档是多少」不再相等（现在满档 1+2+2 = 5，开关只有 3 个）。
func usage_max() -> int:
	var n := 0
	for k in power_used:
		n += int(power_used[k].weight)
	return n


## 当前分钟 0…59（从这一小时已过去的秒数推出来）
func minute() -> int:
	if hour >= HOUR_MAX:
		return 0
	return clampi(int(hour_t / hour_seconds * 60.0), 0, 59)


## "00:00" / "01:37" / "06:00"，给 UI 用
func time_text() -> String:
	var h := hour
	if midnight_as_12 and h == 0:
		h = 12
	return "%02d:%02d" % [h, minute()]


## 这一夜已经过去的比例 0…1，做进度条 / 难度曲线用
func night_progress() -> float:
	return clampf((hour + hour_t / hour_seconds) / float(HOUR_MAX), 0.0, 1.0)
