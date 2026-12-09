extends RefCounted

## 制作引擎的**撤回 / 恢复**（用户令 2026-09-11「添加撤回快捷键」）。
## Ctrl+Z 撤回一步；Ctrl+Y 或 Ctrl+Shift+Z 恢复（照 Godot 编辑器的键位）。
##
## ## 整份项目拍快照，不是一条条记"做了什么"
##
## 页面改数据的地方有上百处（每个步进器、开关、拖动、图集 ……），它们都只做一件事：
## 改项目字典，然后喊 `ctx.mark_dirty()`。**在 mark_dirty 这一个口子上记**，一处都漏不掉；
## 一条条记的话，以后每加一个设置都得记得配一条撤回，漏一条就是"这个撤不回来"。
## 项目是纯数据（图和声音只存编号，文件在 assets/ 里），一份快照几十 KB，存 LIMIT 步也就几 MB。
##
## ## 一步有多大
##
##   - 按着鼠标期间的改动算一步，**松手就收**：拖一次卡片 / 拖一次数字 / 框选之后一起挪，
##     各是一步（中间 mark_dirty 喊了几十次也只算一步）；
##   - 没按鼠标的改动（打字、方向键挪）停下来 QUIET 秒才收 —— 一口气打的一串字是一步。
##     正在打字的输入框里按 Ctrl+Z 是那个框自己的撤回（LineEdit / TextEdit 会把键吃掉），
##     点到别处之后再按才是这里。
##
## ## 不算一步的改动（hush）
##
## 切页、撤回之后页面重读时，页面可能顺手把缺的字段补上（也会喊 mark_dirty）。
## 这些不是玩家做的，记成一步的话按 Ctrl+Z 撤了个寂寞，而且撤完页面又补回来 ——
## **永远撤不过去**。engine.gd 在这些地方把 hush 加一，改动直接并进"现在的样子"。

const LIMIT := 100
const QUIET := 0.5
## 不参与比较、也不存进快照的键：每次 mark_dirty 都会刷新的时间戳
const VOLATILE: Array[String] = ["modified"]

## 每一格 = {"state": 那一步**之前**的项目快照, "page": 那一步是在哪一页（页面 id）里做的}
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []
## 上一步收完之后项目的样子
var base: Dictionary = {}
## 有改动还没收成一步
var open := false
## 这一步是在哪一页里改的 —— 撤回时跳回那一页，不然改掉的地方根本看不见
var open_page := ""
## > 0 时 mark_dirty 不记（见文件头「不算一步的改动」）
var hush := 0
var _quiet_t := 0.0
var _held := false


static func snap(p: Dictionary) -> Dictionary:
	var d := p.duplicate(true)
	for k in VOLATILE:
		d.erase(k)
	return d


## 项目现在的样子跟一份快照是不是一样（时间戳不算）。Dictionary 的 == 是逐层比内容的。
static func same(p: Dictionary, s: Dictionary) -> bool:
	var n := 0
	for k in p.keys():
		if VOLATILE.has(String(k)):
			continue
		n += 1
		if not s.has(k) or p[k] != s[k]:
			return false
	return n == s.size()


## 打开一个项目 / 从磁盘上删了文件之后：历史全清，从现在的样子开始记
func reset(p: Dictionary) -> void:
	undo_stack.clear()
	redo_stack.clear()
	rebase(p)


## 不算一步的改动做完之后：把它们并进"现在的样子"
func rebase(p: Dictionary) -> void:
	base = snap(p)
	open = false
	open_page = ""
	_quiet_t = 0.0


## engine.gd 的 mark_dirty 里调。`page` = 现在在哪一页
func changed(page: String) -> void:
	if hush > 0:
		return
	if not open:
		open = true
		open_page = page
	_quiet_t = 0.0
	# 撤回之后又改了别的：那几步「恢复」就接不上了（所有编辑器都是这个规矩）
	redo_stack.clear()


## 每帧调。`held` = 手上是不是按着鼠标
func tick(p: Dictionary, delta: float, held: bool) -> void:
	if held:
		_held = true
		return
	if _held:
		_held = false
		if open:
			close(p)
		return
	if open:
		_quiet_t += delta
		if _quiet_t >= QUIET:
			close(p)


## 把开着的这一步收起来。**真有变化才进撤回栈** —— 点一下卡片没挪，也会喊 mark_dirty。
func close(p: Dictionary) -> void:
	if not open:
		return
	open = false
	if same(p, base):
		return
	undo_stack.push_back({"state": base, "page": open_page})
	if undo_stack.size() > LIMIT:
		undo_stack.pop_front()
	base = snap(p)


## 撤回：返回要换成的那一格（空字典 = 没得撤了）。换完之后 engine.gd 负责 rebase。
func undo(p: Dictionary) -> Dictionary:
	close(p)
	if undo_stack.is_empty():
		return {}
	var e: Dictionary = undo_stack.pop_back()
	redo_stack.push_back({"state": snap(p), "page": e["page"]})
	return e


## 恢复：撤回的反方向
func redo(p: Dictionary) -> Dictionary:
	close(p)
	if redo_stack.is_empty():
		return {}
	var e: Dictionary = redo_stack.pop_back()
	undo_stack.push_back({"state": snap(p), "page": e["page"]})
	return e
