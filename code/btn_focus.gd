extends Node

## **全作的按钮一律不拿键盘焦点**（autoload `BtnFocus`）
##
## 用户令 2026-09-12：「空格会把上次点的按钮再按一遍 修复」
## （更早那条只让改 4 楼：「修复 4 楼有些按钮会被空格触发的 bug」）
##
## ## 根因
##
## `Control.focus_mode` 默认是 `FOCUS_NONE`，但 **`BaseButton` 把它覆盖成了
## `FOCUS_ALL`**。鼠标点一下按钮就拿到键盘焦点，之后**每一次 `ui_accept`
## 都会把它再按一遍** —— 工程里没有 `[input]` 段，所以 `ui_accept` 是引擎默认的
## **回车 / 小键盘回车 / 空格**三个键。
##
## 而空格在这栋楼里几乎每层都另有主人：
##
##     值班室  —— （没绑，但回车一样会触发，而左右门被误触**直接改难度**）
##     2F/5F/6F  手机开合
##     3F      回声
##     4F      闪光灯（收着平板）/ 云雀（举着平板）
##     B2/梦境  漫游
##
## 所以"按空格照个亮" = 顺手把上次点的那颗按钮又按了一次。
## 4F 最贵的两颗是「下班」（空格 = 不结算直接收工，这一夜白干）和平板上的
## 「交付」（豹倒下之后可用，空格 = 提前交付当场收工）。
##
## ## 为什么做成 autoload，不是一颗一颗去设
##
## 2026-09-12 扫过一遍：`main` 28 颗、`fix_room` 95 颗、`floor2` 27 颗、
## `floor5` 4 颗、`dream` 3 颗、`floor6` 2 颗、`b2` 1 颗 —— 一百六十来颗，
## 而且**门按钮是运行时按 rooms.json 生成的**，改 `.tscn` 根本盖不住。
##
## 更要命的是：这个坑属于「**下一个加按钮的人不会记得**」那一类。挨个设一遍，
## 下次谁再 `Button.new()` 一颗就又中招，而且中招的表现是"偶尔莫名其妙"，
## 极难查。挂一道全局的闸，以后**新加的按钮自动就是对的**。
##
## ## 规矩：只翻「还是默认值」的那些
##
## 只在 `focus_mode == FOCUS_ALL`（= 没人管过它）时改成 `FOCUS_NONE`。
## 谁显式设过别的值就不碰 —— 引擎沙盒里那几处 `FOCUS_CLICK` 是**文本输入框**
## （`eng_widgets` 的 LineEdit / TextEdit、`eng_insp` 那个可编辑数值格），
## 它们必须能拿焦点才打得了字。那些不是 `BaseButton`，本来也扫不到，
## 但这条规矩让顺序怎么写都安全：
##
##     b.focus_mode = X; add_child(b)   -> 进树时已经不是 ALL，跳过
##     add_child(b); b.focus_mode = X   -> 我先设 NONE，他后设 X，他赢
##
## ## 真要焦点怎么办
##
## `b.set_meta(&"keep_focus", true)` —— 这一颗就不动它。
## （2026-09-12 全项目**一处都没用到**：没有任何地方 `grab_focus()` 一颗按钮，
## 也没有靠 Tab / 方向键在按钮间走的设计。留这个口子是给以后用的。）
##
## ## 验收
##
## `art/script/promo/_probe_btn_focus.gd`：把所有玩家会去的场景挨个实例化、
## **扫全树**断言每一颗 `BaseButton` 都是 `FOCUS_NONE`，再**真喂一下空格和回车**
## （`grab_focus()` -> push `InputEventKey` -> 看 `pressed` 信号响没响）。
##
## **断言要扫全树，不要列名字**（memory/button-space-focus-bug）：列名字的断言
## 对以后新加的按钮永远是绿的，那种断言等于没有。

## 这一颗要留着焦点：`set_meta(&"keep_focus", true)`
const KEEP := &"keep_focus"

## 改过多少颗（探针拿它确认这道闸真的在干活）
var fixed := 0


func _ready() -> void:
	# **autoload 比主场景早进树**，所以正常开局时树里还没有按钮，全靠信号。
	# 但直接跑某个场景（探针、`Godot <场景>.tscn`）时根节点底下可能已经有东西了，
	# 所以进来先扫一遍兜底。
	get_tree().node_added.connect(_on_added)
	_sweep(get_tree().root)


func _on_added(n: Node) -> void:
	if n is BaseButton:
		fix(n as BaseButton)


## 单独一颗。返回真 = 这一颗刚被改过
func fix(b: BaseButton) -> bool:
	if b.focus_mode != Control.FOCUS_ALL or b.has_meta(KEEP):
		return false
	b.focus_mode = Control.FOCUS_NONE
	fixed += 1
	return true


## 把一棵树底下的按钮全过一遍。`node_added` 之前就在树里的才需要这个
func _sweep(n: Node) -> int:
	var k := 0
	if n is BaseButton and fix(n as BaseButton):
		k += 1
	for c in n.get_children():
		k += _sweep(c)
	return k


## 给探针用：数一数这棵树底下还有几颗会被空格按到
func offenders(root: Node) -> Array[BaseButton]:
	var out: Array[BaseButton] = []
	if root is BaseButton and (root as BaseButton).focus_mode != Control.FOCUS_NONE:
		out.append(root as BaseButton)
	for c in root.get_children():
		out.append_array(offenders(c))
	return out
