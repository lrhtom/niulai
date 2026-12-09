extends Object

## **结局一共有哪几个** —— 这张表是唯一出处
##
## 用户令 2026-09-09（分两条给的）：
##
##     「点击举报后会跳转一个场景 …… 达成了 老板结局」
##     「爆炸完后每一句文字是打字机特效 + 点击显示下一句 达成自爆结局」
##     「存档页码会显示这个档案达成的结局」
##
## ## 一个结局 = 一行
##
##     id      存进存档的东西（`PlayersData.endings()`）。**定了就别改** ——
##             改一个字母，老存档里那条记录就永远对不上，账号页上原样印 id。
##     name    界面上的名字（翻译 key）。名字要跟着语言变，所以不存进存档。
##     scene   演这个结局的那一屏。
##     back    演完之后回哪儿。
##
## `back` 两个结局不一样，是有理由的：
##
##   · 老板结局是**在牛来 OS 里点举报触发的**，演完回 OS —— 那封 114514
##     的信正躺在收件箱里等着领，回菜单的话玩家得自己再走一遍回家、开电脑。
##   · 自爆结局是**在值班室按下去的**，人没了，直接进牢房。那个号紧接着
##     被标成蹲监狱（`PlayersData.jailed`），下次从主菜单选到它也照样进牢房。
##
## ## 这个文件是 static 的，别在里面 `tr()`
##
## `tr()` 是 Object 的实例方法。同 `os_docs.gd`：一律走
## `TranslationServer.translate()`，查不到 key 时原样吐回来。

const BOSS := "boss"
const BOOM := "boom"
## 失踪结局（用户令 2026-09-09）。B2 那台录音机放完之后达成。
const MISSING := "missing"
## 舆论结局（用户令 2026-09-11「打过boss后 解锁舆论结局」）。agent 牛来 boss 战撑到 06:00 之后达成。
const OPINION := "opinion"

## **结局之间的互斥**：`要达成的 id -> 挡住它的那个结局`。存档里有后者，前者就再也达不成了。
##
## 用户令 2026-09-11：「如果达成舆论结局 那么无法达成失踪结局」—— 舆论结局是打赢 agent、
## 整件事捅出去了，那之后这个人不会再"失踪"。
##
## 判在两处（双保险）：B2 那台录音机**没有热区**（`b2_floor`，进都进不去），
## `PlayersData.add_ending()` 也不记（万一从别处进了那一屏）。
## **已经记下的不动** —— 这条只管"以后达不成"，不回头抹掉老记录。
##
## `players_data.gd` 在最底下那一层、不能 preload 这个文件，所以那边抄了一份
## （`END_LOCKED_BY`）；两份对不对得上由 `art/script/promo/_probe_ending.tscn` 盯着（同 END_BOSS / END_BOOM）。
const LOCKED_BY := {MISSING: OPINION}

const OS_SCENE := "res://niulai_os.tscn"
const MENU_SCENE := "res://gate.tscn"
## 牢房那一屏（用户令 2026-09-09：「渲染监狱 3d 场景 如果角色进监狱
## 那么这个存档只能是在监狱」）。**自爆结局演完直接进这儿**，
## 之后主菜单选到这个号也一样进这儿（`gate.gd` 查 `PlayersData.jailed()`）。
const PRISON_SCENE := "res://ending/prison.tscn"

## **文件名里那个空格是用户建场景时起的，不改。**
## Godot 读得了（`audio/ui/delete mail.mp3` 同）—— 改名反而会让用户
## 在编辑器里找不到自己建的那个场景。
const ALL := [
	{
		"id": BOSS,
		"name": "END_BOSS",
		"scene": "res://ending/you are boss.tscn",
		"back": OS_SCENE,
	},
	{
		"id": BOOM,
		"name": "END_BOOM",
		"scene": "res://ending/boom.tscn",
		"back": PRISON_SCENE,
	},
	## 失踪结局。**back 是主菜单，不是监狱** —— 用户明说了
	## 「这个结局可以反复刷 没关系」，所以它不锁存档：演完回菜单，
	## 想再听一遍就再坐一趟电梯下 B2。
	{
		"id": MISSING,
		"name": "END_MISSING",
		"scene": "res://ending/missing.tscn",
		"back": MENU_SCENE,
	},
	## 舆论结局：数码世界炸塌 -> 报纸 -> 滚动名单 -> 感谢游玩。**back 是主菜单**
	## （用户令「播放完后直接退出到主页面(不是start是start之前)」）。
	{
		"id": OPINION,
		"name": "END_OPINION",
		"scene": "res://ending/opinion.tscn",
		"back": MENU_SCENE,
	},
]


## 一段**一句一行**的正文有哪几条 key：接 `<pre>_01`、`_02`…
## **碰到第一个查不到的就停**。
##
## 跟 `os_docs._evid_body()` / `_call_body()` 是同一个路子，理由也一样：
## `i18n/ui.csv` 一行是一条，跨行的正文塞不进去（字形体检也认不出来）。
## 写死句数一定会漏 —— 改文案的人只会去 csv 里加一行，不会回来改常量。
static func lines(pre: String) -> PackedStringArray:
	var out := PackedStringArray()
	var i := 1
	while true:
		var k := "%s_%02d" % [pre, i]
		if String(TranslationServer.translate(k)) == k:
			break
		out.append(k)
		i += 1
	return out


## 一个结局那一行。查不到返回空字典。
static func of(id: String) -> Dictionary:
	for e: Dictionary in ALL:
		if String(e["id"]) == id:
			return e
	return {}


## 结局的界面名字。**认不出来的 id 原样吐回去** —— 老存档里可能记着
## 这一版已经删掉的结局，界面上印个 id 也比空着强（同 `os_docs.name_of`）。
static func name_of(id: String) -> String:
	var e := of(id)
	if e.is_empty():
		return id
	return String(TranslationServer.translate(String(e["name"])))


## 一串结局 id 连成一行给界面用（账号页那张卡）。空的返回空串，
## 由界面决定要不要印「还没有结局」。
static func names_of(ids: Array) -> String:
	var out := PackedStringArray()
	for v in ids:
		out.append(name_of(String(v)))
	return "  ".join(out)
