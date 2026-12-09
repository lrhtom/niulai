extends Node

## 玩家存档 —— 最简版：**一个 Dictionary + 一个 JSON 文件**。
##
## 增删改查全是对 `data` 这个字典操作，改完写盘。够小的存档这样就行，
## 不用上 Resource、不用二进制。
##
## 默认存在 `user://save.json`。**必须是 `user://` 不能是 `res://`** ——
## 导出成 exe 之后 res:// 是只读的 pak，写不进去（编辑器里能写会给你假象）。
## 这台机器上的真实路径用 `OS.get_user_data_dir()` 打出来看。
##
## 2026-09-11 起玩家可以在账号页自己挑存档放哪个文件夹（见「存档放在哪儿」那一段）：
## **所有存档路径都从 `save_root` 拼**，别再写 `"user://save..."` 这种字面量。

# ============================================================================
#  账号（多玩家存档位）—— 用户令 2026-09-08「添加不同玩家的账号管理」
# ============================================================================
## 一共几个存档位。**2026-09-11 用户令从 3 改成 5**（「存档现在最多可以有 5 个」）。
##
## 账号页的规矩没变：**一屏把每个位都摊开**，不做滚动和翻页 —— 为了五张卡放得下，
## 卡片从四行压成了两行（gate_accounts.gd 的 CARD_H 那段）。
## 1 号仍是老的 `save.json`，2..5 号是 `save_N.json`，**全在同一个 user 目录里**
## （用户令「永远永远不要动数据位置」—— 加位是往那个文件夹里加文件，文件夹本身不动）。
## 再要加：改这一个数，再看一眼账号页排不排得下（那一屏的高度是按它算的）。
const SLOTS := 5

## 当前用的是第几号（1..SLOTS）。**运行时的唯一真相来源**：
## 存哪个文件、读哪个文件、头像壁纸放哪儿，全看它。
var slot := 1

## 记"上次玩的是哪个号"。**单独一个文件，不塞进 settings.cfg** ——
## 那个文件是"这台机器怎么用"（语言、音量），账号是"现在谁在玩"。
## 也不能塞进 save.json：那是被选中的那个存档**自己**的内容，
## 鸡生蛋 —— 还没决定读哪个存档的时候就得先知道读哪个。
## 它跟着存档走（玩家换了存档文件夹，它也在那个文件夹里）。
func account_cfg() -> String:
	return _in_root("account.cfg")

## 第 n 号存档的文件。
##
## **1 号就是原来那个 `save.json`，一个字节都不动。**
## 这条是故意设计的：加账号系统之前的存档天然变成 1 号账号，
## 不用写迁移代码、不用备份、也不可能迁移到一半失败。
## 2 号往后才是新文件。
func slot_path(n: int) -> String:
	return _in_root(_slot_file(n))


static func _slot_file(n: int) -> String:
	return "save.json" if n <= 1 else "save_%d.json" % n


## 每个存档位在正本旁边还有三个**旁路文件**（2026-09-11 存档体检加的）：
##
## | 文件 | 什么时候有 | 干什么用 |
## |---|---|---|
## | `save.json.tmp` | 写盘途中 | 先写它、读回来核对完整了，才换名成正本。写到一半崩了 / 断电，坏的只是它 |
## | `save.json.bak` | 每次写盘前 | 旧正本**读得出来**才拷一份过来。正本以后坏了（手改坏、磁盘出错）从这儿救 |
## | `save.json.broken` | 全都救不回来时 | 坏正本原样留底，再退回默认值 —— 不留的话下一次写盘就把它盖掉了 |
##
## 原来是直接 `FileAccess.open(WRITE)` —— 那一下**先把文件清空**再写。
## 中间崩掉，正本就是半截；而读档读坏了会退回默认值，下一次任何写盘
## 都会把那半截连同玩家的进度整个盖成第 1 夜、0 块钱，没有任何救的机会。
##
## 这三个跟正本同生同死：`delete_slot()` 按 `slot_files()` 一起删。
const TMP_EXT := ".tmp"
const BAK_EXT := ".bak"
const BROKEN_EXT := ".broken"


## 第 n 号位在磁盘上的**全部**文件（正本 + 三个旁路）。删号、探针清场都用这张表 ——
## 只删正本的话 .bak 还躺在那儿。
func slot_files(n: int) -> Array[String]:
	var p := slot_path(n)
	var out: Array[String] = [p, p + TMP_EXT, p + BAK_EXT, p + BROKEN_EXT]
	return out

## 玩家的**权限等级**。四档，从低到高。
##
## **这是个有序的等级，不是无序的标签** —— 所以判权限一律用 `>=`
## （`has_rank(Rank.MANAGER)` = 经理和老板都算过），
## 而不是一堆 `if rank == 经理 or rank == 老板`。加第五档时前者不用改。
##
## ## 存盘存的是**数字**，所以顺序不能乱动
##
## JSON 里存的是这个枚举的整数值（实习生 0、正式员工 1、经理 2、老板 3）。
## **只许往后追加，不许在中间插、不许重排** —— 中间插一档的话，
## 老存档里存着的 2 会从"经理"变成别的东西，玩家的权限凭空变了。
## 真要在中间加，就得同时把 load_data 里做一次迁移。
##
## （存字符串名字能免掉这个约束，但等级比较就得先查表，
##   而这个游戏里"够不够级别"才是主要用法，所以选了数字。）
enum Rank { INTERN, STAFF, MANAGER, BOSS }

## 每一档对应的界面文案 key（i18n/ui.csv）。
## **不在这里放中文字面量** —— 界面上的字必须走 tr() 双语，
## 见 memory/ui-text-label-i18n。
const RANK_KEY := {
	Rank.INTERN: "RANK_INTERN",
	Rank.STAFF: "RANK_STAFF",
	Rank.MANAGER: "RANK_MANAGER",
	Rank.BOSS: "RANK_BOSS",
}

## **默认存档**。第一次玩、存档被删、存档读坏了，都退回这一份。
##
## 它同时是**这个游戏一共存哪些东西**的唯一清单 —— 想加一项就往这里加，
## 别的地方不用动：老存档缺的键会被 _fill() 自动补上（见 load_data）。
##
## 值只能是 JSON 存得下的东西（数字 / 字符串 / bool / 数组 / 字典），
## 别往里塞节点、Vector3、资源引用。
const DEFAULT := {
	"night": 1,                  ## 打到第几夜
	"rank": Rank.INTERN,         ## 权限等级，见上面的 Rank
	## **自定义夜那五只的难度不在这里**（用户令 2026-08-29：不需要长期保存）。
	## 它是"这一把想怎么玩"，不是玩家的进度 —— 存起来反而会让人
	## 下次进自定义夜时莫名其妙带着上次的数值。留在 Global 里，退出即忘。
	"free_mode": false,          ## 电梯里那颗开关：false=自由值班 true=自定义值班
	"money": 0,
	## 玩家名字。默认是**「匿名」的英文**（用户令 2026-08-29）。
	##
	## **不走 tr()、不进 i18n/ui.csv** —— 名字是玩家自己的东西，
	## 不该在切语言那一下从 "Anonymous" 变成「匿名」，那看着像存档被改了。
	## 界面上的**字段名**（"姓名"/"NAME"）才翻译，值不翻译。
	"name": "Anonymous",

	## ## 商店买来的东西（用户令 2026-08-29）
	##
	## 四个**等级** + 一个**数量** + 一个**有/无**。等级的上下限不统一，
	## 见下面的 LV_RANGE —— 摄像头 / 手电 / 电源出厂就是 1 级，
	## 燕子管道回声检测系统是 **0 级 = 还没买**（用户令）。
	##
	## **这一版只存不用**：游戏里还没有任何代码读它们。等级该怎么影响
	## 实际表现（摄像头看得多远、手电光圈多大、电池能撑几分钟）是下一步的事。
	"cam_lv": 1,                 ## 摄像头等级 1..5
	"torch_lv": 1,               ## 手电筒等级 1..5（光圈大小和亮度是同一个等级管的）
	"power_lv": 1,               ## 电源耐用度 1..5
	"echo_lv": 0,                ## 燕子管道回声检测系统 0..3，**0 = 未购买**
	"niulai": false,            ## 牛来升级系统，装没装（要经理权限）
	## 牛来升级系统的**开关**（用户令 2026-09-07）。
	##
	## 跟上面那条是两件事：`niulai` 是"买没买"（不可逆），这条是"这套系统
	## 现在开着没有"（随时可切）。**商店的升级牛来页和自定义夜共用这一个键**
	## —— 用户原话「共享状态，控制同一个值」，所以两边都只读写这里，
	## 谁都不许再存一份自己的副本。
	##
	## 打开之后**牛来本人换成成年体**（贴图 / 走位 / 跳杀全换，
	## 见 code/toy1.gd），不是多出来一只玩偶。
	## 没买（`niulai` 为 false）时这条不算数 —— 判定一律走 `Global.niulai_up()`。
	"niulai_on": false,
	"agent": false,             ## agent 牛来，有没有（要老板权限；免费）
	## 牛来 OS 角色表里那个「跳杀演示带声音」的勾（用户令 2026-09-08）。
	## **默认开** —— 演示的意义有一半在那一声上；关掉的人是主动关的，
	## 所以要记住，不能每开一次窗就退回默认。
	"js_sound": true,
	"battery": 0,                ## 电池**数量**（消耗品，不是等级）
	"papa": false,               ## 牛牛爸，买没买
	## 经理升职考核**通过过没有**（用户令 2026-09-10）。考核奖金 2000 只发这一次，
	## 之后的自定义夜按难度发报酬（Global._pay_custom）。老存档没有这个键，
	## 判定走 `exam_passed()`，那边会从 rank / 旧信里补推。
	"exam_passed": false,

	## ## 邮箱（用户令 2026-08-30）
	##
	## 一个数组，每条是一封信：
	##   {"id": int, "kind": "wage"|"job", "night": int, "amount": int,
	##    "read": bool, "claimed": bool}
	##
	## `id` 是自增的，靠 `mail_next_id` 发；**不用数组下标当 id** ——
	## 以后要是加了"删信"，下标会整体前移，界面上选中的那一封就串行了。
	##
	## `kind` 现在只有 `wage`（夜班工资，通关自动发）和 `job`（其它任务的赏金）。
	## 标题和正文**不存在这里**：它们是 i18n key，按 kind 在 mail.gd 里查表拼，
	## 存中文进存档的话切成英文就露馅了（见 memory/ui-text-label-i18n）。
	##
	## `amount` = 这封信里能领多少钱。`claimed` 之后钱进 money，信留着当记录。
	"mail": [],
	"mail_next_id": 1,

	## 牛来 OS 的桌面壁纸（用户令 2026-09-07：「添加系统设置 可以换背景」）。
	##
	## 存的是 `2d/ui/os/wall/` 下那张图的 **id**，不是路径 —— 路径以后可能改。
	## 空串 = 还没选过，`os_desktop.wall_id()` 会退回第一张。
	## 存档里那个 id 的图没了（改过名 / 删过图）也退回第一张，不会崩。
	##
	## **它跟着存档走，不进 settings.cfg。** 语言和音量在那边，因为那是
	## "这台机器怎么用"；壁纸是玩家在游戏里挑的东西，记忆消除器一按就该
	## 跟名字资金一起归零。
	"os_wall": "",

	## 员工档案上那张照片（用户令 2026-09-07：「员工头像 壁纸都可以自定义」）。
	##
	## 存的是 `2d/ui/portrait/<id>.png` 的 **id**，跟 `os_wall` 一个路子。
	## 空串 = 还没挑过，退回 `os_desktop.FACES[0]`（"unknown" 那张问号）。
	"os_face": "",

	## ## 老板的犯罪记录（用户令 2026-09-09）
	##
	## 五份，散在楼里五个地方。**每份一个键，不用一个数组** ——
	## 键名就是 `os_docs.EVID` 那张表里的 `flag`，那边一条条对着查；
	## 存成数组的话每次判「拿到没有」都得线性找，而且老存档补字段那套
	## （`_fill`）对数组是整体覆盖，加第六份时补不上。
	##
	## **一个存档只能拿一次，拿了世界上那件东西就没了**（用户原话：
	## 「这些东西获得后都是这个存档里面永久消失的物件」）。所以判据只有
	## 这一个 bool：世界那边看它决定还长不长得出来，文件夹那边看它决定
	## 那份文件开没开。**不存拿到的时间、不存拿了几次** —— 都没人问。
	"evid_tax": false,          ## 2F 经理办公室：偷税漏税的归档
	"evid_bribe": false,        ## 5F 员工影厅：买通媒体和院线的付款单
	"evid_log": false,          ## 6F 首席研究员办公室：CEO 无视风险要求修理 AI 的 log
	"evid_will": false,         ## 6F 创始人办公室：创始人遗书
	"evid_weight": false,       ## 值班室 cam01：双击牛来拿到的异常权重表
	"evid_labor": false,        ## start 那面横幅：解散计算机开发部的人事通知

	## 玩家**自己删掉**的文件（用户令 2026-09-09：「文件夹文件可以删除」）。
	##
	## 存的是文件 id。为什么要单开一个名单，而不是把文件本身删掉：
	## 这些「文件」根本不是文件，是 `os_docs` 现算出来的（通话记录接 i18n、
	## 员工卡读存档）。没有东西可删，能记的只有「玩家不想再看见它」。
	##
	## **证据删了就真没了** —— 世界那边的东西已经拿走了（上面那五个 bool
	## 是不可逆的），文件再删掉，这条线就断在这儿。这是用户要的效果，
	## 界面上那颗删除键因此是两下确认的（同邮箱）。
	"doc_del": [],

	## 这个存档达成过哪些结局（用户令 2026-09-09：「存档页码会显示这个
	## 档案达成的结局」）。存的是 `code/endings.gd` 里的 id。
	##
	## **不存名字** —— 名字要跟着语言变（memory/ui-text-label-i18n）。
	"endings": [],

	## 军火广告那封信发过没有。**一个存档只发一封**（用户原话：
	## 「每个存档只有一个的邮件」）。
	##
	## 判据是这个键而**不是「收件箱里有没有这封」** —— 玩家可以把信删掉，
	## 按信去查的话删一次就补发一次，那就成了无限发。
	"arms_sent": false,
	"tnt": false,               ## 买了炸药没有。有了值班室桌上就多一件东西

	## 蹲监狱了没有（用户令 2026-09-09：「如果角色进监狱那么这个存档
	## 只能是在监狱」）。
	##
	## **一旦为真，这个号就只剩牢房那一屏**：主菜单选到它直接进 prison，
	## 不再进游戏。要重新玩得开新号或者用记忆消除器（`reset()` 会把它清掉）。
	"jailed": false,
}



## 全部存档内容。开局先是 DEFAULT 的一份**深拷贝**。
##
## **必须 duplicate(true)**：直接 `data = DEFAULT` 只是取了个别名，
## 之后每次 set_v 都在改那份"常量"（Godot 4 的 const 字典是只读的，会直接报错）；
## 而且 DEFAULT 里以后但凡出现嵌套字典，浅拷贝会让所有存档共用同一个实例。
var data: Dictionary = DEFAULT.duplicate(true)


func _ready() -> void:
	# **先定存档在哪个文件夹，再定用哪个号，最后读存档** —— 顺序反了就会先把
	# 默认位置 / 1 号读进来，玩家看到的是别处的进度，直到他自己再切一次。
	_load_save_root()
	slot = _read_current_slot()
	load_data()


## 从 `account.cfg` 读上次玩的是哪个号。读不到 / 越界一律退回 1。
func _read_current_slot() -> int:
	var cf := ConfigFile.new()
	if cf.load(account_cfg()) != OK:
		return 1
	return clampi(int(cf.get_value("account", "slot", 1)), 1, SLOTS)


func _write_current_slot() -> void:
	var cf := ConfigFile.new()
	cf.set_value("account", "slot", slot)
	cf.save(account_cfg())


# ---------------------------------------------------------------- 账号增删查
## 这个位上有存档吗。
func slot_exists(n: int) -> bool:
	# 正本不在、只剩一份 .tmp = 上次写盘正好停在换名那一瞬（见 save_data）。
	# 那也算「这个位有东西」—— 算成空位的话，玩家一新建就把它盖掉了。
	var p := slot_path(n)
	return FileAccess.file_exists(p) or FileAccess.file_exists(p + TMP_EXT)


## 某个位的概要，给主菜单那张账号页画卡片用。
##
## **直接读那个文件，不缓存**：账号页一共就五个位、一次读五个小 json，
## 便宜得很；缓存反而会在删号/改名之后显示旧数据。
##
## 返回的字典**永远有全部字段**（空位也有，`exists` 为 false）——
## 界面那边就不用到处判 null 了。
func slot_info(n: int) -> Dictionary:
	var out := {
		"slot": n, "exists": false,
		"name": String(DEFAULT["name"]), "night": 1, "money": 0,
		"rank": int(DEFAULT["rank"]), "current": n == slot,
		## 达成过的结局 id + 蹲没蹲监狱（用户令 2026-09-09）。
		## **空位也带这两项**，界面那边就不用判有没有这个键了。
		"endings": [], "jailed": false,
		## 文件在、但正本 / .tmp / .bak 一份都读不出来。
		"broken": false,
	}
	if not slot_exists(n):
		return out
	# 文件在但读不出来（被改坏了）。**仍然报 exists=true**，另带 `broken` ——
	# 界面上要显示"这个位有东西但坏了"，而不是显示成空位；
	# 显示成空位的话玩家会以为可以随便建号，一建就把坏档盖掉了。
	#
	# 2026-09-11 存档体检抓到：这里原来是**先 return、后置 exists**，
	# 代码做的跟上面这段注释正相反。坏档于是画成了空位，那颗「新建」
	# 又被 create_slot 拒掉（文件在），删除键也不给 —— 这个位永远卡死。
	out["exists"] = true
	var got: Variant = _read_slot(n)["data"]
	if got == null:
		out["broken"] = true
		return out
	var d: Dictionary = got
	out["name"] = String(d.get("name", DEFAULT["name"]))
	out["night"] = int(d.get("night", 1))
	out["money"] = int(d.get("money", 0))
	out["rank"] = int(d.get("rank", DEFAULT["rank"]))
	# 结局名单。**照读不做校验** —— 里面万一有个这一版不认识的 id，
	# 是 `endings.gd` 那边按 id 查名字时退回原文，不该在这儿丢掉：
	# 丢了的话玩家降级回旧版本再升级上来，达成记录就没了。
	var e: Variant = d.get("endings", [])
	out["endings"] = e if e is Array else []
	out["jailed"] = bool(d.get("jailed", false))
	return out


## 每个位的概要，按 1..SLOTS 顺序。
func slot_list() -> Array:
	var out: Array = []
	for i in range(1, SLOTS + 1):
		out.append(slot_info(i))
	return out


## 切到某个号。**先把当前这个号存下来再切** —— 不存的话，
## 玩家这一局赚的钱会在切号那一下丢掉，而且完全看不出为什么。
##
## 返回是否真的切了（号码越界 / 已经是这个号就不动）。
func use_slot(n: int) -> bool:
	if n < 1 or n > SLOTS or n == slot:
		return false
	_save_if_real()
	slot = n
	_write_current_slot()
	load_data()
	print("[account] 切到 %d 号：%s" % [n, player_name()])
	return true


## 在某个位上开一个新号。**位上已经有存档就拒绝**（返回 false）——
## 覆盖是不可逆的，必须先显式删。
func create_slot(n: int, nm: String) -> bool:
	if n < 1 or n > SLOTS or slot_exists(n):
		return false
	# **先验重名，再动任何东西**（用户令 2026-09-09「存档玩家不可以同名」）。
	# 验在后面的话撞名时这个位已经建出来了，回滚要删文件 —— 比不建麻烦得多，
	# 而且删到一半失败就留下一个空壳存档。
	var want := nm.strip_edges()
	if want.is_empty():
		want = unique_name(String(DEFAULT["name"]), n)   # 空名也不许撞
	elif name_taken(want, n):
		return false
	_save_if_real()                   # 当前这个号先落盘，同 use_slot
	slot = n
	_write_current_slot()
	data = DEFAULT.duplicate(true)
	set_player_name(want)             # 里面会截长度、空名退回默认名
	save_data()
	print("[account] 新建 %d 号：%s" % [n, player_name()])
	return true


## 切号 / 建号之前，把**当前这个号**落盘 —— 但**只在它本来就存在时**。
##
## 直接 `save_data()` 有个很隐蔽的坑：全新装机时一个存档都没有，
## 玩家在 2 号位点「新建玩家」，这一句会把内存里那份默认数据写进
## **1 号位**，于是 1 号位凭空多出一个叫 Anonymous 的账号 ——
## 玩家从没建过它，却删不掉的感觉最莫名其妙。
##
## 判据是"这个位的文件在不在"，不是"数据是不是默认值"：
## 玩家完全可能刚开局什么都没干就去切号，那时候数据确实等于默认值，
## 但那个号是他建的，该存。
func _save_if_real() -> void:
	if slot_exists(slot):
		save_data()


## 删掉某个号：存档 + 它自己那两张图。**不可逆。**
##
## 删的是当前正在玩的那个号时，删完立刻退回一份干净的默认存档
## （但**不写盘**）—— 不这么做的话内存里还留着刚被删掉那个号的数据，
## 下一次任何一处 `save_data()` 都会把它整个写回来，等于没删。
func delete_slot(n: int) -> bool:
	if n < 1 or n > SLOTS or not slot_exists(n):
		return false
	# 旁路文件也要删（`slot_files`）—— 只删正本的话 .bak 留着，
	# 那是一份删不掉的上一条命。
	for f: String in slot_files(n) + [face_file(n), wall_file(n)]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	if n == slot:
		data = DEFAULT.duplicate(true)
	print("[account] 删掉 %d 号" % n)
	return true


# ================================================================ 存档放在哪儿
## 用户令 2026-09-11「玩家现在可以自定义存档储存位置」。
##
## **默认位置永远不动**（同一天的用户令「永远永远不要动数据位置」）：`user://`
## = %APPDATA%/Godot/app_userdata/Five night's at NIULAI。只有玩家在账号页自己挑了文件夹，
## 存档（save*.json 连旁路文件、account.cfg、各号的头像壁纸）才去那儿；随时能搬回默认位置。
## settings.cfg 是「这台机器怎么用」，不跟着搬。
##
## 挑的那个文件夹记在 **SAVE_DIR_CFG 这张指路条**上 —— 指路条自己永远在 user://，
## 不然存档搬走之后，下次启动连「存档在哪」都不知道。
const SAVE_DIR_CFG := "user://save_dir.cfg"
const DEFAULT_ROOT := "user://"
## 现在存档放在哪（`user://` 或者玩家挑的那个绝对路径）。所有存档路径都从它拼。
var save_root := DEFAULT_ROOT
## 指路条指的文件夹这一次**用不了**（U 盘拔了、文件夹被删了）：这一局先用默认位置，
## 这里记着那个文件夹，账号页一打开就告诉玩家。**指路条不改** —— 盘插回去、重开游戏就又好了。
## 不自动重建那个文件夹：建出一个空的，玩家看到的就是「存档全没了」。
var save_dir_missing := ""


func _in_root(file: String) -> String:
	return save_root.path_join(file)


## 默认位置在这台机器上的绝对路径（给界面显示）
static func default_dir() -> String:
	return ProjectSettings.globalize_path(DEFAULT_ROOT).rstrip("/")


## 现在存档所在的绝对路径（给界面显示）
func current_dir() -> String:
	return ProjectSettings.globalize_path(save_root).rstrip("/")


func uses_default_dir() -> bool:
	return save_root == DEFAULT_ROOT


func _load_save_root() -> void:
	save_root = DEFAULT_ROOT
	save_dir_missing = ""
	var cf := ConfigFile.new()
	if cf.load(SAVE_DIR_CFG) != OK:
		return
	var d := String(cf.get_value("save", "dir", "")).strip_edges()
	if d.is_empty():
		return
	if _dir_writable(d, false):
		save_root = d
	else:
		save_dir_missing = d
		push_warning("存档文件夹 %s 这一次用不了，先用默认位置" % d)


## 这个文件夹能不能放存档：在（`create` = 没有就建）、而且真写得进去（写一个小文件再删掉）。
static func _dir_writable(d: String, create: bool) -> bool:
	if not DirAccess.dir_exists_absolute(d):
		if not create or DirAccess.make_dir_recursive_absolute(d) != OK:
			return false
	var t := d.path_join(".niulai_write_test")
	var f := FileAccess.open(t, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("ok")
	f.close()
	DirAccess.remove_absolute(t)
	return true


## 界面给的文件夹 -> 存档根：空串 / 默认位置的绝对路径都当默认位置（`user://`）
func _norm_root(dir: String) -> String:
	var d := dir.strip_edges().replace("\\", "/").rstrip("/")
	if d.is_empty() or d.to_lower() == default_dir().replace("\\", "/").to_lower():
		return DEFAULT_ROOT
	return d


## 两个根是不是同一个文件夹。**不能只比字符串**：大小写、反斜杠、快捷方式 / 联接点
## 都能让两个写法不同的路径指着同一处 —— 那种情况「搬过去再删原来的」就是把唯一一份删了。
## 所以往 a 里放一个记号文件，看 b 里能不能看见它。
func _same_root(a: String, b: String) -> bool:
	var pa := ProjectSettings.globalize_path(a).replace("\\", "/").rstrip("/").to_lower()
	var pb := ProjectSettings.globalize_path(b).replace("\\", "/").rstrip("/").to_lower()
	if pa == pb:
		return true
	if not (DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(a))
			and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(b))):
		return false
	var mark := ".niulai_same_%d" % randi()
	var fa := ProjectSettings.globalize_path(a).path_join(mark)
	var f := FileAccess.open(fa, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	var seen := FileAccess.file_exists(ProjectSettings.globalize_path(b).path_join(mark))
	DirAccess.remove_absolute(fa)
	return seen


## 看一眼某个文件夹能不能换过去，**什么都不改**。给界面决定问玩家哪一句：
##   {"root": 规整过的根, "err": "" 或错误 key, "saves": 那里已经有的存档（saves_in 的格式）}
## 错误 key：ACC_LOC_SAME（就是现在这儿）/ ACC_LOC_BAD（建不出来 / 写不进去）
func inspect_save_dir(dir: String) -> Dictionary:
	var root := _norm_root(dir)
	var out := {"root": root, "err": "", "saves": []}
	if _same_root(root, save_root):
		out["err"] = "ACC_LOC_SAME"
	elif not _dir_writable(ProjectSettings.globalize_path(root), true):
		out["err"] = "ACC_LOC_BAD"
	else:
		out["saves"] = saves_in(ProjectSettings.globalize_path(root))
	return out


## 现在这个根里所有跟存档有关的文件（在的才算）
func _my_files() -> Array[String]:
	var out: Array[String] = []
	var all: Array[String] = [account_cfg()]
	for n in range(1, SLOTS + 1):
		all.append_array(slot_files(n))
		all.append(face_file(n))
		all.append(wall_file(n))
	for f: String in all:
		if FileAccess.file_exists(f):
			out.append(f)
	return out


func _write_save_dir(root: String) -> void:
	if root == DEFAULT_ROOT:
		if FileAccess.file_exists(SAVE_DIR_CFG):
			DirAccess.remove_absolute(_abs(SAVE_DIR_CFG))
		return
	var cf := ConfigFile.new()
	cf.set_value("save", "dir", root)
	cf.save(SAVE_DIR_CFG)


## 把存档**搬**到 dir（"" = 搬回默认位置）。返回 "" = 成了，否则是给界面用的错误 key：
##   ACC_LOC_SAME / ACC_LOC_BAD   见 inspect_save_dir
##   ACC_LOC_HAS                  那里已经有存档 —— **不许搬过去盖掉**，界面问玩家要不要改用那里的
##   ACC_LOC_FAIL                 拷的时候出错了（什么都没改）
##
## 顺序是硬的：当前号先落盘 -> 全部拷过去 -> **逐个读回来比对** -> 全对了才改指路条 ->
## 最后才删原来位置的文件（删之前再拷一份进 user://save_backup/<时间>-move/）。
## 中间任何一步不对就停，指路条不动、原来的文件一个不删。
## 是「搬」不是「拷」：两边各留一份的话，下次搬回来会撞上一份过期的存档。
func move_save_dir(dir: String) -> String:
	var info := inspect_save_dir(dir)
	if not String(info["err"]).is_empty():
		return String(info["err"])
	if not (info["saves"] as Array).is_empty():
		return "ACC_LOC_HAS"
	var to_root := String(info["root"])
	_save_if_real()
	var files := _my_files()
	var copied: Array[String] = []
	for f: String in files:
		var dst := to_root.path_join(f.get_file())
		var ok := (DirAccess.copy_absolute(_abs(f), _abs(dst)) == OK
				and FileAccess.get_file_as_bytes(f) == FileAccess.get_file_as_bytes(dst))
		if not ok:
			for c: String in copied:
				DirAccess.remove_absolute(_abs(c))
			push_warning("存档搬到 %s 的时候 %s 没拷成，什么都没改" % [to_root, f])
			return "ACC_LOC_FAIL"
		copied.append(dst)
	var bak := BACKUP_DIR.path_join(_stamp() + "-move")
	DirAccess.make_dir_recursive_absolute(_abs(bak))
	for f2: String in files:
		DirAccess.copy_absolute(_abs(f2), _abs(bak.path_join(f2.get_file())))
	var from := current_dir()
	_write_save_dir(to_root)
	save_root = to_root
	save_dir_missing = ""
	for f3: String in files:
		DirAccess.remove_absolute(_abs(f3))
	slot = _read_current_slot()
	load_data()
	print("[account] 存档从 %s 搬到 %s（%d 个文件，原来的另拷在 %s）" % [from, current_dir(), files.size(), bak])
	return ""


## **改用** dir 里已经有的存档：不搬、不拷，现在的存档原地留着。返回同 move_save_dir。
func use_save_dir(dir: String) -> String:
	var info := inspect_save_dir(dir)
	if not String(info["err"]).is_empty():
		return String(info["err"])
	_save_if_real()
	var from := current_dir()
	_write_save_dir(String(info["root"]))
	save_root = String(info["root"])
	save_dir_missing = ""
	slot = _read_current_slot()
	load_data()
	print("[account] 存档改用 %s 里的（原来 %s 的留在原地）" % [current_dir(), from])
	return ""


static func _stamp() -> String:
	return Time.get_datetime_string_from_system().replace(":", "-")


# ================================================================ 旧版本的存档在哪
## 账号页「旧版本存档」那颗键用（用户令 2026-09-11：先是「添加数据迁移」，同一天改成
## 「取消旧存档恢复这个功能，换成直接说明旧版本存档路径」—— **只说在哪、不替玩家搬**。
## 想接着玩那边的，走「存档位置 -> 换个文件夹」选它：那条路只会问「改用那里的」，不会盖掉任何一边）。
##
## **旧版本的存档在另一个文件夹里。** user 目录的文件夹名就是项目名（config/name），
## 2026-09-08 项目名从 `Five night's at NUILAI` 改成了 `Five night's at NIULAI`
## （中间两个字母调了个个儿）—— 那之前的版本（GameJolt 上 9 月 7 日那版就是）
## 存档全留在旧名字的文件夹里。9-08 到 9-10 的版本用的就是现在这个文件夹。
##
## 旧文件夹跟现在的 user 目录是**兄弟**（同一个 app_userdata 底下），按现在的目录现推，
## 不写死盘符 —— 探针在单独的 APPDATA 里跑的时候，找的也是那个单独目录里的「旧文件夹」。
const OLD_DIR_NAME := "Five night's at NUILAI"
## 搬存档位置（move_save_dir）删掉原位置的文件之前，先整份拷到这儿（一次一个带时间的子目录）。
## 界面上不提 —— 只是给手工抢救留的后路（这个工程丢过两次存档）。永远在默认位置里。
const BACKUP_DIR := "user://save_backup"


func old_data_dir() -> String:
	return OS.get_user_data_dir().get_base_dir().path_join(OLD_DIR_NAME)


## 旧文件夹里**读得出来**的存档：[{slot, name, night}]，按位号排。空 = 没有（或者文件夹就不在）。
## 老版本没有账号系统，一般只有 1 号（save.json）；2..5 号也照同样的文件名找。
func old_saves() -> Array:
	var dir := old_data_dir()
	if dir == OS.get_user_data_dir() or not DirAccess.dir_exists_absolute(dir):
		return []
	return saves_in(dir)


## 某个文件夹里**读得出来**的存档：[{slot, name, night}]，按位号排。
func saves_in(dir: String) -> Array:
	var out: Array = []
	for n in range(1, SLOTS + 1):
		var d: Variant = _read_dict(dir.path_join(_slot_file(n)))
		if d is Dictionary:
			var dd: Dictionary = d
			out.append({"slot": n, "name": String(dd.get("name", DEFAULT["name"])),
				"night": int(dd.get("night", DEFAULT["night"]))})
	return out


# ================================================================ 查
## 读一个键。fallback 不给就自动用 DEFAULT 里那一项。
func get_v(key: String, fallback: Variant = null) -> Variant:
	if fallback == null:
		fallback = DEFAULT.get(key)
	return data.get(key, fallback)


# ================================================================ 增 / 改
## 增和改是**同一件事**：有就覆盖，没有就新增。
func set_v(key: String, value: Variant) -> void:
	data[key] = value
	save_data()


# ================================================================ 删
func del_v(key: String) -> void:
	data.erase(key)          # 键不存在也不报错
	save_data()


# ================================================================ 权限
## 当前等级。**要 int() 包一下** —— JSON 读回来的数字全是 float，
## 直接拿去跟枚举比较（`3.0 == Rank.BOSS`）在 GDScript 里侥幸成立，
## 但拿去当字典键、做 match、当数组下标就会静默不匹配。
func rank() -> Rank:
	return clampi(int(get_v("rank")), Rank.INTERN, Rank.BOSS) as Rank


func set_rank(r: Rank) -> void:
	set_v("rank", int(r))


## 够不够 `need` 这一级。**这是判权限的唯一入口**，别在别处写 == 比较。
func has_rank(need: Rank) -> bool:
	return rank() >= need


## **任意**一档的界面文案。商店那一屏要显示「这件商品需要什么级别」，
## 显示的不是玩家自己的级别，所以不能用下面那个 rank_text()。
## 越界的值夹回合法档位，宁可显示错一档也不要 tr(null) 崩掉。
func rank_text_of(r: int) -> String:
	return tr(RANK_KEY[clampi(r, Rank.INTERN, Rank.BOSS)])


## 当前等级的界面文案（已 tr()，可以直接塞 Label）。
func rank_text() -> String:
	return tr(RANK_KEY[rank()])


# ================================================================ 商店货
## 每个可升级项的 **[最低级, 最高级]**。
##
## **下限不都是 1**：燕子管道回声检测系统的 0 级是「还没买」这个状态本身
## （用户令 2026-08-29），而摄像头 / 手电 / 电源出厂就带 1 级。
## 所以不能拿一个全局的 LV_MIN 去夹 —— 那会把「没买」悄悄升成「1 级」。
##
## **加新商品就往这里加一行**：商店那一屏的等级显示、满级判断、买入之后
## 存什么值，全是读这张表算的，别处不用改。
const LV_RANGE := {
	"cam_lv": [1, 5],
	"torch_lv": [1, 5],
	"power_lv": [1, 5],
	"echo_lv": [0, 3],
}


## 某一项现在几级。**夹在合法区间里**：存档被人手改过、或者以后调低了上限，
## 都不该让界面拿到一个画不出来的数（比如 7 / 5）。
##
## **要 int() 包一下**：JSON 读回来的数字全是 float（理由同 rank()）。
func level(key: String) -> int:
	var r: Array = LV_RANGE.get(key, [0, 0])
	return clampi(int(get_v(key)), int(r[0]), int(r[1]))


func lv_max(key: String) -> int:
	return int((LV_RANGE.get(key, [0, 0]) as Array)[1])


func is_maxed(key: String) -> bool:
	return level(key) >= lv_max(key)


## 电池数量。负数是 bug，但**不在这里藏**（clamp 到 0 会让「哪里扣多了」
## 更难查）—— 只保证读出来是个整数。
func battery() -> int:
	return int(get_v("battery"))


## 用掉一节电池，返回用掉了没有。**只管数量，不管电量** ——
## 加电那一步在 Global.use_battery() 里，因为 power 是它的。
## 这边立刻落盘：电池是花钱买的消耗品，用了没记上等于白花钱。
func use_battery() -> bool:
	var n := battery()
	if n <= 0:
		return false
	set_v("battery", n - 1)
	save_data()
	return true


func money() -> int:
	return int(get_v("money"))


## 牛牛爸买没买。**bool 不用 int()** —— JSON 的 true/false 读回来还是 bool。
func has_papa() -> bool:
	return bool(get_v("papa"))


## **一次买卖**：查钱够不够 -> 扣钱 -> 改那一项 -> **只写一次盘**。
##
## 为什么要有这个函数，而不是让商店自己 `set_v("money", ...)` 再 `set_v(key, ...)`：
##
## 1. **两次 set_v 就是两次写盘**，中间那一瞬间存档是「钱扣了、货没到」。
##    正常退出看不出来，但那一帧崩了 / 断电，玩家的钱就白花了。
## 2. 「钱够不够」这条规则只该有一处。散在各个按钮回调里，迟早有一个忘了查，
##    于是能买出负数余额。
##
## 返回 false = 没买成（钱不够 / 价格是负的），**这时候一个字节都没动**。
func purchase(cost: int, key: String, value: Variant) -> bool:
	if cost < 0 or money() < cost:
		return false
	data["money"] = money() - cost
	data[key] = value
	save_data()
	return true


# ================================================================ 名字
## 名字最长几个字。**按中文那一档定的**：员工页那一行的框宽 940 像素，
## cjk@96 一个汉字 96 像素，16 个字 = 1536 像素就顶出框了 ——
## 实际能塞下的是 9 个汉字左右，留 16 是给英文名（term5x7@56 一个字符 48
## 像素，16 个字符 = 768 像素，还在框里）。
##
## **必须在存进去之前截**，不能只在显示时截：存了 200 个字的名字，
## 下次进来 LineEdit 里还是 200 个字，玩家会以为自己改的没生效。
## ## 玩家自己传进来的两张图（用户令 2026-09-07：「自定义是可以上传照片」）
##
## 存档里 `os_face` / `os_wall` 记的是 id；id 是 `"custom"` 时读的就是这两个文件。
##
## **必须放 `user://`**：导出成 exe 之后 `res://` 是只读的 pak，写进去会静默失败。
## 路径写在这儿而不是 `os_desktop.gd`，是因为 `reset()`（记忆消除器）要删它们——
## 两边各写一个字面量的话，改一次路径就会漏删一个文件。
## 1 号位的文件名是老的 `os_face.png` / `os_wall.png`（同 `slot_path()` 那条：老存档原地变 1 号），
## 2 号往后带号码。都跟着存档放在 `save_root` 里。


## 当前账号（或指定账号）传上来的头像 / 壁纸。
##
## **头像壁纸必须跟着账号走。** 它们是"这个玩家长什么样"，
## 不是机器设置；共用一份的话，换个号进去还顶着上一个人的脸。
func face_file(n: int = 0) -> String:
	var k := slot if n <= 0 else n
	return _in_root("os_face.png" if k <= 1 else "os_face_%d.png" % k)


func wall_file(n: int = 0) -> String:
	var k := slot if n <= 0 else n
	return _in_root("os_wall.png" if k <= 1 else "os_wall_%d.png" % k)

const NAME_MAX := 16


## 玩家名字。**空白一律退回默认名** —— LineEdit 允许清空，
## 清空之后员工页上就是一片空白，看着像存档坏了。
# ================================================================ 夜班与工资
## 每夜工资（用户令 2026-08-30）。下标 0 是第 1 夜。
##
## 第 6 夜起不再按表走，一律 `WAGE_DUTY` —— 那时候你已经是正式工了，
## 拿的是月薪不是考核补贴。
const WAGE := [100, 200, 300, 400, 500]
const WAGE_DUTY := 1000

## 第几夜之后界面上从「第 n 夜」改口径叫「正式值班 n」。
## 跟 `Global.NIGHT_MAX`（转正门槛 = 5）对齐：打通第 5 夜转正，
## 第 6 夜就是第一个正式班。
##
## **两个 key 都带 %d**（EL_NIGHT / EL_DUTY）—— 所以调用方不用分峐，
## 一律 `tr(night_key(n)) % n` 就完事。
##
## 2026-08-30 之前 EL_DUTY 是不带数字的，因为那时进度卡在 6、
## 写个永远不变的 6 没意义。现在夜数无上限地往上跑（难度封顶在
## 第 6 夜，只有数字在变），数字就是玩家唯一能看到的进度，必须印出来。
const DUTY_FROM := 6


## 第 n 夜发多少钱。
func wage_for(n: int) -> int:
	if n >= DUTY_FROM:
		return WAGE_DUTY
	return WAGE[clampi(n - 1, 0, WAGE.size() - 1)]


## 第 n 夜在界面上怎么写。返回 [翻译key, 是否要把 %d 填进去]。
##
## **不在这里 tr()**：这个文件是纯数据层，不碰界面；调用方自己 tr()。
func night_key(n: int) -> String:
	return "EL_DUTY" if n >= DUTY_FROM else "EL_NIGHT"


func is_duty(n: int) -> bool:
	return n >= DUTY_FROM


## 经理升职考核通过过没有。存档里的 `exam_passed` 是正主；
## 加这个键之前的老存档从两处补推（都只可能是考核给的）：
##   · rank 正好是经理 —— 经理只有考核这一条来路（老板是结局给的，不算）
##   · 邮箱里有一封考核奖金信（"exam"）—— 信被删过就推不出来，那就再考一次
func exam_passed() -> bool:
	if bool(get_v("exam_passed", false)):
		return true
	if rank() == Rank.MANAGER:
		return true
	for m in mail_list():
		if String(m.get("kind", "")) == "exam":
			return true
	return false


# ================================================================ 邮箱
## 全部信件。**返回的是存档里那个数组本身**，改它就是改存档
## （改完记得 save_data）—— 拷一份出去的话，界面上标已读会写不回来。
func mail_list() -> Array:
	var m = data.get("mail")
	if not (m is Array):
		m = []
		data["mail"] = m
	return m


## 发一封信。返回新信的 id。**立刻落盘** —— 发信这件事发生在通关那一刻，
## 那之后玩家随时可能直接关游戏，不写盘工资就没了。
func post_mail(kind: String, night_no: int, amount: int) -> int:
	var id := int(data.get("mail_next_id", 1))
	data["mail_next_id"] = id + 1
	mail_list().append({
		"id": id, "kind": kind, "night": night_no,
		"amount": amount, "read": false, "claimed": false,
		# **收件人写死在信里**（用户令 2026-09-07：邮件要有收件人和发件人名字）。
		#
		# 不在显示的时候现查 `player_name()` —— 那样玩家一改名，
		# 三个月前那封转正通知的抬头也跟着变。信是**当时**寄出的文件，
		# 抬头该是当时的名字。
		#
		# 老存档里的信没有这个字段；界面那边 `m.get("to", player_name())`
		# 会退回当前名字，不会空着。
		"to": player_name(),
	})
	save_data()
	return id


## 这一夜的工资信发过没有。
##
## **必须有这一条**：`_advance_night()` 在第 6 夜之后不再推进 night，
## 而正式值班每通关一次都要发工资 —— 光看 night 分不出"第几次通关第 6 夜"。
## 所以工资信按 (kind, night) 去重是不行的，得由调用方决定发不发；
## 这个函数只给"考核期那五夜"用，防止 RETRY 反复刷同一夜的工资。
func has_wage_for(night_no: int) -> bool:
	for m in mail_list():
		if String(m.get("kind", "")) == "wage" and int(m.get("night", 0)) == night_no:
			return true
	return false


## 删掉一封信（用户令 2026-08-30「已经阅读的邮件可以删除」）。
## 返回真的删掉了没有。
##
## 两道门槛，缺一不可：
##   1) **必须已读** —— 用户明说的条件。
##   2) **赏金必须已领** —— 这条是我加的。删掉一封钱还没领的信，等于
##      静悄悄把玩家挣到的钱销毁，而且没有任何找回途径（信没了，
##      has_wage_for 也就查不到那一夜发过工资，连补发都补不了）。
##      界面上那颗删除键在这种信上是禁用的，并写明「先领赏金」。
##
## **mail_next_id 不回退**：删了 3 号信，下一封仍然是 5 号。
## 回退的话新信会顶掉旧 id，存档里可能出现两封同号的信。
func delete_mail(id: int) -> bool:
	var lst := mail_list()
	for i in lst.size():
		var m: Dictionary = lst[i]
		if int(m.get("id", -1)) != id:
			continue
		if not bool(m.get("read", false)):
			return false
		if int(m.get("amount", 0)) > 0 and not bool(m.get("claimed", false)):
			return false
		lst.remove_at(i)
		save_data()
		return true
	return false


## 这封信能不能删。界面拿它决定那颗键是亮是灰。
func can_delete(m: Dictionary) -> bool:
	if not bool(m.get("read", false)):
		return false
	return int(m.get("amount", 0)) <= 0 or bool(m.get("claimed", false))


## 有几封没读的。员工档案入口那个感叹号看的就是它。
func unread_count() -> int:
	var n := 0
	for m in mail_list():
		if not bool(m.get("read", false)):
			n += 1
	return n


## 有几封钱还没领的。
func unclaimed_count() -> int:
	var n := 0
	for m in mail_list():
		if int(m.get("amount", 0)) > 0 and not bool(m.get("claimed", false)):
			n += 1
	return n


func has_unread() -> bool:
	return unread_count() > 0


## 标已读。没变就一个字节都不写。
func mark_read(id: int) -> void:
	for m in mail_list():
		if int(m.get("id", -1)) == id and not bool(m.get("read", false)):
			m["read"] = true
			save_data()
			return


## 领钱。返回领到了多少；领不到（没这封 / 已经领过 / 金额为 0）返回 0。
##
## **钱和 claimed 一次写盘**，跟 purchase() 一个路子 —— 分两次写的话，
## 中间崩一下就会出现"钱到账了但信还能再领"或者反过来。
func claim_mail(id: int) -> int:
	for m in mail_list():
		if int(m.get("id", -1)) != id:
			continue
		var amt := int(m.get("amount", 0))
		if amt <= 0 or bool(m.get("claimed", false)):
			return 0
		m["claimed"] = true
		m["read"] = true
		data["money"] = money() + amt
		save_data()
		return amt
	return 0


## ## 自己写一封信寄出去（用户令 2026-09-09：「邮件添加写的部分 并且可以选择文件」）
##
## 寄出去的信跟收到的信**存在同一个数组里**，靠 `box` 分开
## （`out` = 已发送，没这个字段 = 收件箱）。分成两个数组的话 id 要发两套、
## 删信要写两遍、未读计数要合并两处 —— 一个字段便宜得多。
##
## 跟收到的信不一样的几个字段：
##   · `to_key`   收件人是**联系人的翻译 key**（`app_mail.CONTACTS`），
##                不是玩家名字 —— 这封是寄给别人的。
##   · `from`     落款存**寄出那一刻**的玩家名字。理由同 `post_mail` 的 `to`：
##                信是当时寄出的文件，以后改名不该改掉旧信的落款。
##   · `subj`/`body`  玩家自己敲的字。**不走 i18n** —— 跟 `name` 一样原样存、
##                原样显示，切语言不动它（界面上的**字段名**才翻译）。
##   · `att`      挑的附件，存的是**文件 id**（见 code/os/os_docs.gd），
##                不是名字也不是正文：名字要跟着语言变，正文以后还会长。
##
## 标成已读、金额 0：托盘那个未读角标不会因为自己寄了封信就亮，
## 而 `can_delete()` 天然就允许把它删掉。
func send_mail(to_key: String, subj: String, body: String, att: Array) -> int:
	var id := int(data.get("mail_next_id", 1))
	data["mail_next_id"] = id + 1
	mail_list().append({
		"id": id, "kind": "out", "box": "out",
		"night": int(get_v("night")), "amount": 0,
		"read": true, "claimed": false,
		"to_key": to_key, "from": player_name(),
		"subj": subj.strip_edges(), "body": body,
		"att": att.duplicate(),
	})
	save_data()
	return id


## 收件箱 / 已发送。**老存档里的信没有 `box` 字段**，一律算收件箱。
func mail_in(box: String) -> Array:
	var out: Array = []
	for m in mail_list():
		if String((m as Dictionary).get("box", "in")) == box:
			out.append(m)
	return out


## 给某个联系人寄过信没有（`to_key` 是联系人那条的翻译 key）。
##
## 现在只用来在联系人列表上标一句「已寄出」。**它同时是留给"变成 boss"
## 那条线的口子**（用户令 2026-09-09：「我们后面收集现任 boss 的犯罪记录
## 然后给市场局写邮件」）—— 举报寄没寄出去查这一个函数就够了，
## 不用再往存档里加键。寄出去之后发生什么由用户定。
func has_sent_to(to_key: String) -> bool:
	for m in mail_in("out"):
		if String((m as Dictionary).get("to_key", "")) == to_key:
			return true
	return false


# ================================================================ 证据 / 文件 / 结局
## 一份文件被玩家删掉了没有（用户令 2026-09-09：「文件夹文件可以删除」）。
static func _in(lst: Array, id: String) -> bool:
	for v in lst:
		if String(v) == id:
			return true
	return false


func doc_deleted(id: String) -> bool:
	return _in(get_v("doc_del", []) as Array, id)


## 删一份文件。返回**这一下是不是真删了**（已经删过的返回 false，
## 免得白写一次盘、白广播一次）。
##
## **不可逆，也不该可逆**：这些文件是现算出来的，`doc_del` 里的 id
## 就是它们唯一的墓碑。界面那颗键是两下确认的（同邮箱那颗）。
func delete_doc(id: String) -> bool:
	if id.is_empty() or doc_deleted(id):
		return false
	var lst: Array = get_v("doc_del", []) as Array
	lst.append(id)
	data["doc_del"] = lst
	save_data()
	return true


## 这个存档达成过的结局 id（`code/endings.gd` 那张表里的）。
func endings() -> Array:
	var v: Variant = get_v("endings", [])
	return v as Array if v is Array else []


func has_ending(id: String) -> bool:
	return _in(endings(), id)


## 记一个结局。返回**这一下是不是新的** —— 同一个结局打第二遍不重复记，
## 账号页那一行也就不会印两次。
func add_ending(id: String) -> bool:
	if id.is_empty() or has_ending(id):
		return false
	# 被别的结局挡住了就不记（`END_LOCKED_BY`；用户令「如果达成舆论结局 那么无法达成失踪结局」）。
	# 入口那边也挡着一道（B2 那台录音机没热区），这儿是万一从别处进了那一屏的双保险
	var by := String(END_LOCKED_BY.get(id, ""))
	if not by.is_empty() and has_ending(by):
		return false
	var lst := endings()
	lst.append(id)
	data["endings"] = lst
	save_data()
	return true


## 这个号蹲监狱了没有。**主菜单选号那一下要查它**（`gate.gd`）——
## 查晚了玩家会先看见值班室再被踢进牢房。
func jailed() -> bool:
	return bool(get_v("jailed", false))


# ================================================================ 军火广告 / 炸药
## 那封广告的 kind。**信的标题正文不存在存档里**，按 kind 查 i18n
## （同工资信和升职通知），见 code/os/app_mail.gd 的 `_title_of`。
const ARMS_KIND := "arms"
## 一件炸药多少钱（用户令 2026-09-09：「购买炸药按钮 2000块」）。
const TNT_COST := 2000


## 那封军火广告**发过没有就发一封**（用户令：「每个存档只有一个的邮件」）。
##
## 返回这一下是不是真发了。判据是 `arms_sent` 这个键，**不是**
## 「收件箱里有没有这封」—— 玩家可以把信删掉，按信查的话删一次补一封，
## 那就成了无限发（而且钱还能一直花在同一件货上）。
##
## **什么时候调**：邮箱那个 app 一开就调（`app_mail._reload()`）。
## 挂在通关、进楼之类的时点上都会漏 —— 玩家完全可能一直不打那些关。
func ensure_arms_mail() -> bool:
	if bool(get_v("arms_sent", false)):
		return false
	data["arms_sent"] = true
	# 金额 0：这封信不是发钱的，是卖东西的。挂个金额上去托盘那个
	# 「有赏金没领」的角标会亮，而它根本领不到钱。
	post_mail(ARMS_KIND, int(get_v("night")), 0)
	return true


func has_tnt() -> bool:
	return bool(get_v("tnt", false))


## 买那件炸药。返回买成了没有（钱不够 / 已经有一件了都返回 false，
## **这时候一个字节都没动**）。
##
## 走 `purchase()` 而不是自己扣钱：扣钱和记账必须一次写盘，
## 理由见那个函数（钱扣了货没到，那一帧崩了钱就白花）。
func buy_tnt() -> bool:
	if has_tnt():
		return false
	return purchase(TNT_COST, "tnt", true)


# ================================================================ 举报成功 / 进监狱
## 市场局回的两封信（用户令 2026-09-09）。
const AMR_THX_KIND := "amr_thx"     ## 感谢你伸张正义
const AMR_PAY_KIND := "amr_pay"     ## 公司财产继承
## 继承多少（用户原话就是这个数）。
const BOSS_PAY := 114514


## 举报成功之后这个号发生的**全部**变化。
##
## 放在存档层而不是放在结局那一屏里，是因为这里有四件必须一起发生的事：
## 升职、两封信、记结局。散在界面代码里的话，以后从别的入口再触发一次
## 老板结局（比如做个跳过动画的调试键），就只会发生其中几件。
##
## **幂等**：结局记过一次就直接返回，不会发第二遍钱。
func win_boss() -> bool:
	if has_ending(END_BOSS):
		return false
	set_rank(Rank.BOSS)
	# 感谢信在前、继承款在后 —— 收件箱是**新的在最上面**，
	# 所以玩家先看见的是钱那封，点开上一封才是「谢谢你」。
	# 顺序反过来的话，最上面那封是道谢，钱要往下翻，读起来像没给。
	post_mail(AMR_THX_KIND, int(get_v("night")), 0)
	post_mail(AMR_PAY_KIND, int(get_v("night")), BOSS_PAY)
	add_ending(END_BOSS)
	return true


## 炸楼之后这个号发生的全部变化：记结局 + **这个号从此只在监狱里** + 炸药用掉。
##
## 用户令 2026-09-09：「如果角色进监狱那么这个存档只能是在监狱」。
## 主菜单选到它时 `gate.gd` 查 `jailed()` 直接进牢房那一屏。
##
## ## `tnt` 要清掉（2026-09-12 改的）
##
## 原来是**故意留着 `true`** 的，那会儿的理由写着「这个号也不会再进值班室，
## 留不留看不见」。**用户令 2026-09-12 加了「贿赂出狱」之后这个前提就不成立了**
## —— 出得来就会回值班室，而炸药已经炸掉了：
##
##     「并且记住办公室里面也不要出现炸药 炸药用完了毕竟」
##
## 桌上那件东西读的就是 `has_tnt()`（`code/evidence/desk_tnt.gd`），
## 所以清掉这一个键，桌子自己就空了。
##
## 连带的后果要知道：军火那封广告靠 `has_tnt()` 判「已购买」，清掉之后
## 出狱的玩家**可以再买一件**（2000 块）再炸一次。自爆结局已经记上了，
## `add_ending` 是幂等的，不会记第二次。
func go_to_jail() -> bool:
	if jailed():
		return false
	data["jailed"] = true
	data["tnt"] = false
	add_ending(END_BOOM)
	save_data()
	return true


## **贿赂看守出狱**：花光身上所有的钱，解除封禁。返回交出去多少钱
## （`-1` = 本来就没蹲监狱，一个字节都没动）。
##
## 用户令 2026-09-12：「监狱场景添加一个按钮 贿赂 点击后会花费全部的钱财
## 然后解除封禁」。
##
## ## 没钱也放人
##
## 判据里**没有**「钱得大于 0」。不是漏了：蹲着监狱的号进不了游戏、
## 一分钱也挣不到，要是「贿赂」还要求有钱，那炸完楼刚好花光的号
## 就**永远卡死**了 —— 而这个按钮存在的意义正是给它一条出路。
## 所以 0 块也放（用户原话就是"花费全部的钱财"，全部可以是 0）。
##
## ## 结局记录不动
##
## 只解除封禁。自爆结局该留在案卷里 —— 放出来不等于没炸过。
##
## ## 顺手把 `tnt` 也清掉
##
## 现在炸楼那一下就清了（见 `go_to_jail`），但**这一改之前存的号**
## 里 `tnt` 还是 true。那种号一出狱，值班室桌上就又摆着一件已经炸掉的炸药。
## 在这儿补一刀，老存档也对。
func bribe_out() -> int:
	if not jailed():
		return -1
	var paid := money()
	data["money"] = 0
	data["jailed"] = false
	data["tnt"] = false
	save_data()
	return paid


## 这两个 id 跟 `code/endings.gd` 是同一份。**在这儿抄一份常量**
## 是因为 players_data 是最底下那一层：反过来 preload endings.gd 的话，
## endings.gd 里又要用 PlayersData（autoload），成了循环依赖。
## 两处对不上会被探针当场抓出来（_probe_ending.gd 第一条就是查这个）。
const END_BOSS := "boss"
const END_BOOM := "boom"
const END_MISSING := "missing"
const END_OPINION := "opinion"
## 结局互斥（跟 `endings.gd` 的 `LOCKED_BY` 同一份，理由同上）：
## 存档里有后者，前者就再也记不上了。用户令 2026-09-11「如果达成舆论结局 那么无法达成失踪结局」
const END_LOCKED_BY := {END_MISSING: END_OPINION}


func player_name() -> String:
	var s := String(get_v("name")).strip_edges()
	return s if not s.is_empty() else String(DEFAULT["name"])


## 改名。**改成别的号已经在用的名字会被拒**（用户令 2026-09-09
## 「存档玩家不可以同名」），返回 false，存档一个字节都不动。
##
## 返回值从 void 改成 bool 是有代价的（两处调用方都要接），但值得：
## 界面必须能说出"为什么没改成"，而不是让玩家看着名字自己弹回去。
func set_player_name(v: String) -> bool:
	var s := v.strip_edges()
	if s.length() > NAME_MAX:
		s = s.substr(0, NAME_MAX)
	if s.is_empty():
		# 空名退回默认名 —— 但**默认名也不许撞**：几个位都留空的话
		# 就会有好几个 Anonymous，那正是这条规则要挡的东西。
		s = unique_name(String(DEFAULT["name"]))
	elif name_taken(s):
		return false
	set_v("name", s)
	return true


## 这个名字**别的号已经在用**了吗。
##
## `except_slot` 传自己那一位（0 = 拿当前位），免得"改成自己现在的名字"
## 被自己挡下来。
##
## ## 比较前先 strip + 折叠大小写
##
## "Tom" / "tom " / "TOM" 在玩家眼里就是同一个人，存档列表上并排放着
## 只有大小写差别的两行，跟同名没有区别。**这条比"字节相等"严**，
## 是故意的 —— 规则是给人看的，不是给字符串比较用的。
func name_taken(nm: String, except_slot: int = 0) -> bool:
	var want := nm.strip_edges().to_lower()
	if want.is_empty():
		return false
	var mine: int = except_slot if except_slot > 0 else slot
	for i in range(1, SLOTS + 1):
		if i == mine or not slot_exists(i):
			continue
		# **读文件不读内存**：别的号的数据这会儿不在 `data` 里。
		var info: Dictionary = slot_info(i)
		# 坏档读不出名字，slot_info 给的是默认名 —— 拿它去撞的话，
		# 「Anonymous」会被一个谁都看不见的名字平白占掉。
		if bool(info.get("broken", false)):
			continue
		var other := String(info.get("name", ""))
		if other.strip_edges().to_lower() == want:
			return true
	return false


## 给一个不撞车的名字：没人用就原样返回，撞了就在后面接 2 / 3 / 4…
##
## 只给**玩家自己没挑名字**的那条路用（留空 -> 默认名）。玩家真敲了一个
## 名字却被悄悄改成"Tom 2"是更坏的体验 —— 那条路一律拒绝 + 报原因。
func unique_name(nm: String, except_slot: int = 0) -> String:
	var base := nm.strip_edges()
	if base.is_empty():
		base = String(DEFAULT["name"])
	if not name_taken(base, except_slot):
		return base
	for k in range(2, SLOTS + 2):
		var try_ := "%s %d" % [base, k]
		if try_.length() <= NAME_MAX and not name_taken(try_, except_slot):
			return try_
	return base


## 整份打回出厂设置 —— "新游戏"按钮用这个。
##
## **传上来的两张图也要删。** 记忆消除器写的是"把一切归零"，
## 只清 json 的话玩家换过的头像还躺在 user:// 里，设置页照样多出一格
## 「我的照片」—— 那是上一条命的东西。
## 把**当前这个号**打回出厂设置 —— 商店那台「记忆消除器」按的就是它。
##
## ## 是**清零**，不是**删号**（用户令 2026-09-08）
##
## 原话：「记忆消除器现在会直接清零当前存档 不是删除」。
##
## 所以这个函数结束时，那个存档位**仍然存在**（`save_data()` 把默认值写回
## 同一个文件），账号页上那张卡还在、只是进度回到第 1 夜、钱归零。
## 要真的抹掉一个号得走 `delete_slot()`，那是账号页上「删除」那颗按钮的事。
##
## ## 名字**保留**
##
## 名字是这个账号的身份，不是进度。三个号叫 A/B/C，在 B 上按一下消除器，
## 列表变成 A / Anonymous / C 的话，玩家根本认不出自己抹的是哪一个 ——
## 那读起来像"账号被删了又重建了一个"，正是用户说的**不要**的那种效果。
##
## **只清当前这个号。** 别的号一个字不动。删的两张图也要走 `face_file()`
## 那对方法而不是写死的路径，不然在 2/3 号上按一下，
## 抹掉的是 1 号的头像（那才是最难查的一种 bug）。
func reset() -> void:
	var keep_name := player_name()
	data = DEFAULT.duplicate(true)
	for f: String in [face_file(), wall_file()]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	set_player_name(keep_name)
	save_data()


# ================================================================ 落盘
## 落盘到**当前账号**那个文件。写死 PATH 的话，2/3 号玩的东西
## 全会盖到 1 号头上 —— 而且是静默的。
##
## ## 先写 .tmp、核对、再换名（2026-09-11 存档体检）
##
## 原来是直接 `open(WRITE)` 写正本 —— 那一下**先把文件清空**。写到一半
## 崩了 / 被任务管理器杀了 / 断电，正本就是半截；下次读档读不出来退回默认值，
## 紧接着任何一次写盘都把它盖成第 1 夜、0 块钱，玩家的进度一个字节都不剩。
##
## 现在四步：
##   1. 写 `.tmp`，**读回来逐字对一遍**（磁盘满、被杀软拦了，store_string 不报错）
##   2. 旧正本**读得出来**就拷成 `.bak` —— 读不出来的不拷，拿坏档顶掉好的 .bak 就真没救了
##   3. `.tmp` 换名成正本
##   4. 换名失败（杀软 / 同步盘一时锁着文件）退回老办法直接写正本，至少这一笔落了盘
func save_data() -> void:
	var path := slot_path(slot)
	# 第二个参数是缩进，给了就是人能读的多行 JSON，方便直接打开看
	var txt := JSON.stringify(data, "\t")
	var tmp := path + TMP_EXT
	if not _write_text(tmp, txt) or FileAccess.get_file_as_string(tmp) != txt:
		push_warning("存档写不进去：%s" % path)
		return
	if _read_dict(path) != null:
		DirAccess.copy_absolute(_abs(path), _abs(path + BAK_EXT))
	if DirAccess.rename_absolute(_abs(tmp), _abs(path)) == OK:
		return
	if _write_text(path, txt):
		# 正本已经是新的了，.tmp 必须删 —— 留着的话它会被当成
		# 「换名停在半路的那一份」，而它跟正本一样新，下次换名又撞同一把锁。
		DirAccess.remove_absolute(_abs(tmp))
	else:
		# 正本也写不进去：**.tmp 留着**，它是这一笔唯一完整的拷贝。
		push_warning("存档换名、直写都失败，新数据留在 %s" % tmp)


## 把一段字写进文件。返回写成了没有。
static func _write_text(path: String, txt: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(txt)
	f.close()                # **必须 close**，不然数据可能还在缓冲里没落盘
	return ok


static func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)


## 读一个 json 文件，得是个字典。不在 / 空的 / 读坏了一律 null，**不喷报错**
## （理由见 load_data 里 JSON.new() 那段）。
static func _read_dict(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return null
	var j := JSON.new()
	if j.parse(txt) != OK or not (j.data is Dictionary):
		return null
	return j.data


## 读第 n 号存档，**带兜底**。返回 `{"data": 字典或 null, "from": 读的是哪个文件}`。
##
## 顺序：正本 -> .tmp -> .bak
##   · 正本读得出来就用正本。同时在的 .tmp 是某次写到一半崩掉的半截，不理它
##   · 正本读不出来 / 不在，而 .tmp 读得出来 = 上次写盘停在换名那一步。
##     那份 .tmp 核对过是完整的，而且比 .bak 新
##   · 正本**在**但读不出来，才去翻 .bak（上一份好档）
##
## **正本不在时不翻 .bak**：玩家自己删掉 save.json 想从头来，不该被悄悄救回去。
func _read_slot(n: int) -> Dictionary:
	var p := slot_path(n)
	for f: String in [p, p + TMP_EXT]:
		var d: Variant = _read_dict(f)
		if d != null:
			return {"data": d, "from": f}
	if FileAccess.file_exists(p):
		var b: Variant = _read_dict(p + BAK_EXT)
		if b != null:
			return {"data": b, "from": p + BAK_EXT}
	return {"data": null, "from": ""}


func load_data() -> void:
	# 先铺一层默认值，再拿存档往上盖。这样**三种情况共用一条路径**：
	# 文件不存在（第一次玩）/ 文件读坏了 / 文件是老版本缺字段。
	data = DEFAULT.duplicate(true)
	var path := slot_path(slot)
	if not slot_exists(slot):
		return                              # 第一次玩，**不是错误**，别报错
	# **用 JSON 实例的 parse() 而不是 JSON.parse_string()**（在 _read_dict 里）：
	# 后者解析失败会自己往控制台喷一条红色报错 + 调用栈。
	# 存档被人改坏是我们**预期内并且已经处理了**的情况（退回默认值），
	# 不该看着像出了事故。parse() 只返回错误码，安静。
	var r := _read_slot(slot)
	if r["data"] == null:
		# 一份都救不回来。**先把坏正本原样留底** —— 下一次写盘就会盖掉它，
		# 留一份 .broken 至少还能手工抢救。只留第一次坏的那份，不叠。
		var bad := path + BROKEN_EXT
		if FileAccess.file_exists(path) and not FileAccess.file_exists(bad):
			DirAccess.copy_absolute(_abs(path), _abs(bad))
		push_warning("存档读不出来，已退回默认值（坏档留在 %s）：%s" % [bad, path])
		return
	_fill(data, r["data"])
	if String(r["from"]) != path:
		# 从 .tmp / .bak 救回来的：**当场写成正本**，不然磁盘上的正本
		# 还是坏的 / 缺的，账号页照样读不出来。
		push_warning("存档正本读不出来，已从 %s 救回：%s" % [r["from"], path])
		save_data()


## 把 `over` 里的值盖到 `base` 上，**`over` 没有的键保留 base 的**。
##
## 递归是为了**嵌套字典**：假如以后 DEFAULT 里有 `{"audio": {"bgm": 1, "sfx": 1}}`，
## 后来又加了 `"voice"`，老存档的 audio 只有两项 —— 用 Dictionary.merge()
## 那种浅合并的话，整个 audio 会被老的两项**整块换掉**，voice 就没了。
func _fill(base: Dictionary, over: Dictionary) -> void:
	for k in over:
		if base.has(k) and base[k] is Dictionary and over[k] is Dictionary:
			_fill(base[k], over[k])
		else:
			base[k] = over[k]
