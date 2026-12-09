extends RefCounted

## **角色资料的唯一一份** —— 帮助手册（`start.gd` 那九页）和牛来 OS 里的
## 角色表（`code/os/cast_view.gd`）都读这儿。
##
## 原来这张表长在 `start.gd` 里。角色表要用同一批文案，而 start.gd 那边
## 自己就写着「同一个角色名在两屏出现，两份译文迟早会走偏」—— 抄一份过去
## 正好是它警告的那件事，所以整张表搬出来，两边都 preload 这个文件。
##
## `PAGES` 每页：[标题 key, [ [左栏小标题 key, [正文行 key…] ], … ]]
## 行数上限 8（帮助手册的版面到页脚线只放得下这么多，gen_help.py 会核）。


const PAGES := [
	["HELP_P1_TITLE", [
		["HELP_K_GOAL", ["HELP_P1_L1", "HELP_P1_L2"]],
		["HELP_K_LOOK", ["HELP_P1_L3", "HELP_P1_L4"]],
		["HELP_K_CAMS", ["HELP_P1_L5", "HELP_P1_L6"]],
		["HELP_K_DOORS", ["HELP_P1_L7"]],
		["HELP_K_POWER", ["HELP_P1_L8"]],
	]],
	["CN_NIULAI", [
		["HELP_K_THREAT", ["HELP_P2_L1", "HELP_P2_L2"]],
		["HELP_K_WATCH", ["HELP_P2_L3", "HELP_P2_L4"]],
		["HELP_K_DEFEND", ["HELP_P2_L5", "HELP_P2_L6", "HELP_P2_L7"]],
		["HELP_K_IFNOT", ["HELP_P2_L8"]],
	]],
	["CN_LEOPARD", [
		["HELP_K_THREAT", ["HELP_P3_L1", "HELP_P3_L2"]],
		["HELP_K_WATCH", ["HELP_P3_L3", "HELP_P3_L4"]],
		["HELP_K_DEFEND", ["HELP_P3_L5", "HELP_P3_L6"]],
		["HELP_K_IFNOT", ["HELP_P3_L7"]],
	]],
	["CN_WOLF", [
		["HELP_K_THREAT", ["HELP_P4_L1", "HELP_P4_L2"]],
		["HELP_K_WATCH", ["HELP_P4_L3", "HELP_P4_L4"]],
		["HELP_K_DEFEND", ["HELP_P4_L5", "HELP_P4_L6"]],
		["HELP_K_IFNOT", ["HELP_P4_L7"]],
	]],
	["CN_LIULAI_MA", [
		["HELP_K_THREAT", ["HELP_P5_L1", "HELP_P5_L2"]],
		["HELP_K_WATCH", ["HELP_P5_L3", "HELP_P5_L4"]],
		["HELP_K_DEFEND", ["HELP_P5_L5", "HELP_P5_L6", "HELP_P5_L7"]],
		["HELP_K_IFNOT", ["HELP_P5_L8"]],
	]],
	["CN_SNAKE", [
		["HELP_K_THREAT", ["HELP_P6_L1", "HELP_P6_L2"]],
		["HELP_K_WATCH", ["HELP_P6_L3", "HELP_P6_L4"]],
		["HELP_K_DEFEND", ["HELP_P6_L5", "HELP_P6_L6", "HELP_P6_L7"]],
		["HELP_K_IFNOT", ["HELP_P6_L8"]],
	]],
	# 后三页：**还没做的东西**（用户令 2026-08-29）。头像槽里是一个问号
	#（gen_help.py 的 PORT_Q），正文除了 agent 牛来那一句之外全是问号。
	# 以后真做出来了，把 HELP_Q 换成正经的行 key 就行，版面不用动。
	["CN_PAPA", [
		["HELP_K_WHAT", ["HELP_Q"]],
		["HELP_K_THREAT", ["HELP_Q"]],
	]],
	["CN_ADULT", [
		["HELP_K_WHAT", ["HELP_Q"]],
		["HELP_K_THREAT", ["HELP_Q"]],
	]],
	["CN_AGENT", [
		# 第一行是它的**介绍**（用户令 2026-09-12），第二行才是它能干什么。
		# 这条 key 跟 B2 那一幕它自己说的那句是同一条（code/floor_b2/agent_void.gd）
		["HELP_K_WHAT", ["AGENT_INTRO", "HELP_P9_L1"]],
		["HELP_K_THREAT", ["HELP_Q"]],
	]],
]


## ## 角色表（牛来 OS 的浏览器里那一页，用户令 2026-09-08）
##
## 一只一条，**顺序就是翻页的顺序**：
##
##     page  第几页 PAGES（0 是玩法说明，所以角色从 1 开始）
##     img   全身立绘 `2d/ui/os/cast/<img>.png`（art/script/build_cast.py 渲的）
##     lock  存档里哪个旗标为真才算解锁；空字符串 = 一开始就有
##     js    跳杀雪碧图 `2d/fx/jumpscare/<js>.png`（4x4 / 16 帧 / 24fps）
##     sfx   跳杀音效的键（`Global.S_JUMPSCARE`）
##
## **agent 牛来什么都没有**：没模型、没跳杀图、帮助手册那页也只有一句话。
## 它在表里是为了"锁着的东西也要占一页"，解锁之后要补的是美术不是代码。
const CAST := [
	{"id": "niulai", "page": 1, "img": "niulai", "lock": "",
		"js": "niulai", "sfx": "niulai"},
	{"id": "cats", "page": 2, "img": "cats", "lock": "",
		"js": "cats", "sfx": "cat"},
	{"id": "wolf", "page": 3, "img": "wolf", "lock": "",
		"js": "wolf", "sfx": "wolf"},
	{"id": "cow", "page": 4, "img": "cow", "lock": "",
		"js": "cow", "sfx": "mama"},
	{"id": "snack", "page": 5, "img": "snack", "lock": "",
		"js": "snack", "sfx": "snake"},
	{"id": "papa", "page": 6, "img": "papa", "lock": "papa",
		"js": "cow_father", "sfx": "father"},
	{"id": "adult", "page": 7, "img": "niulai_adult", "lock": "niulai",
		"js": "niulai_adult", "sfx": "niulai"},
	{"id": "agent", "page": 8, "img": "", "lock": "agent",
		"js": "", "sfx": ""},
]

## 跳杀雪碧图的分格。**全作七张一模一样**（5120x3200 / 4x4 / 单帧 1280x800），
## 逐个核过 cats.gd / snack.gd / mama_caw.gd / cow_father.gd。
const JS_COLS := 4
const JS_ROWS := 4
const JS_FRAMES := 16
const JS_FPS := 24.0
