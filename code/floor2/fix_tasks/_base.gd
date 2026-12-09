extends Node2D

## 六个维护小任务的**共同壳子**（用户令 2026-09-02 重做）
##
## fix_panel 给每个任务建一个节点、挂上对应脚本、调一次 `build()`，
## 之后每帧问 `is_done()`。玩家按「确定」时才真正判定 + 锁死。
##
## ## 为什么这些界面是**代码建的**
##
## 这一层别处（地图牌子、门控面板）都强调"节点全在场景里、编辑器里看得见"。
## 这六个不一样：接线柱的位置是**每局随机**的、锁有 30 颗、IP 的目标值也是
## 随机的 —— 摆进场景等于把随机数固化成一份迟早对不上的静态版面。
## 所以这儿反过来：位置和数量由数据算，场景里只留一个空的挂载点。
##
## ## 灯灭 = 不能操作（用户令，一直有效）
##
## `set_live(false)` 把这个任务下面**所有**按钮 disabled。子类要是有非按钮的
## 交互（比如重启那关的悬停），得自己再看一眼 `live`。

const PAGES := preload("res://code/floor2/tablet_pages.gd")

## **这几关的通用操作音**（用户令 2026-09-04：总电线 / 通风机 / 水循环 /
## 监控线路 / 网络 全用同一个）。
##
## 门禁锁是唯一的例外，它有自己的锁舌声（locks.gd 的 `S_LOCK`）——
## 那一关的动作是"开锁"，跟"点一下计一次数"不是一回事。
##
## 摆在基类而不是各写一份：五个子类引同一个路径，改素材只改这儿。
const S_TAP := preload("res://audio/ui/wire_link.mp3")

## 任务区（display_screen 局部坐标）。底下 y 250..320 那一条归 fix_panel，
## 摆返回和确定两颗按钮，子类别往那儿画东西。
const AREA := Rect2(-500.0, -280.0, 1120.0, 520.0)

var live := true
var _btns: Array[BaseButton] = []

## 操作音的播放器。见 `beep()`。
var _sfx: AudioStreamPlayer


# ------------------------------------------------------------ 子类要实现的
## 生成/重置这一局。
func build() -> void:
	pass


## 这一关做完没有。**只读，不许有副作用** —— fix_panel 每帧都会问。
func is_done() -> bool:
	return false


## 进度 0..100，给列表那条进度条看。默认只有"没做完/做完了"两档。
func progress() -> int:
	return 100 if is_done() else 0


## 这一关怎么玩，一行字的 i18n key。
func hint_key() -> String:
	return ""


# ------------------------------------------------------------ 公共件
func set_live(on: bool) -> void:
	live = on
	for b in _btns:
		if is_instance_valid(b):
			b.disabled = not on


## 响一声。子类在"这一下算数"的地方调它。
##
## **懒建 + 每次 `is_instance_valid`**：`build()` 头一句 `clear_all()` 会把自己
## 所有子节点 queue_free 掉，在 `_ready` / `build` 里建好的播放器会被那一刀
## 连坐（left_screen_display.gd 的 `_warn_beep` 栽过一样的跤）。
##
## **play() 会掐掉上一声**，这正是想要的：这几关都是连着点很多下（十根线、
## 三十颗锁、IP 一按住就连发），互相截断听着才是"一串"，
## 而不是几十个 AudioStreamPlayer 叠在一起糊成一团。
func beep(st: AudioStream) -> void:
	if not is_instance_valid(_sfx):
		_sfx = AudioStreamPlayer.new()
		_sfx.name = "sfx"
		add_child(_sfx)
	# 只在真换素材时写：AudioStreamPlayer 设 stream 会重置播放位置，
	# 同一个声连播时白写一次没必要。
	if _sfx.stream != st:
		_sfx.stream = st
	_sfx.play()


func clear_all() -> void:
	for c in get_children():
		c.queue_free()
	_btns.clear()


## 建一颗按钮。**位置和大小要在 add_child 之后写** —— 之前写会被
## Control 进树时那一次布局刷掉。
## 摆对了的那一件染成**金色**（用户令 2026-09-09：「风扇和水管 如果对其了
## 会变成金色」）。风扇和水管两关共用，所以放在这个壳子里。
##
## ## 这个倍率是**算出来的**，不是挑的
##
## `modulate` 是**乘法**，而这两张贴图是**暗底 + 青色线稿**：不透明像素均值
## 只有 RGB(28, 43, 47)，最亮的描边约 (140, 216, 220)。
## 所以直接乘项目那个琥珀色 `PAGES.C_TITLE`(0.91, 0.66, 0.36) 是没用的 ——
## 结果是 (25, 28, 17)，**又暗又脏，根本不像金色**。
##
## 要让描边落在金色上，倍率得**大于 1**。按最亮的描边解：
##
##     (140, 216, 220) x (1.75, 0.88, 0.41) = (245, 190, 90)
##
## 出来的 R:G:B = 1 : 0.78 : 0.37，跟 `C_TITLE` 的 1 : 0.72 : 0.40 是同一个
## 色相档，所以它跟这一屏别处的琥珀是一家的；而且没有一个通道超过 255，
## 不会过曝糊成一团白。暗底那部分乘完是 (49, 38, 19)，一点暖褐，正好当底。
##
## 换贴图就要重算：拿不透明像素的**峰值**去解，别拿均值。
const C_OK_MUL := Color(1.75, 0.88, 0.41)


## 这一件摆对了没有。对了染金，没对还原成原色。
##
## **只动 `modulate` 不动贴图** —— 这两关的贴图要跟着 `rotation` 转，
## 再准备一套金色贴图就得连朝向一起做四份，没必要。
func mark_ok(c: CanvasItem, ok: bool) -> void:
	c.modulate = C_OK_MUL if ok else Color.WHITE

func btn(nrm: Texture2D, hov: Texture2D, prs: Texture2D, r: Rect2) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = nrm
	b.texture_hover = hov
	if prs != null:
		b.texture_pressed = prs
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	add_child(b)
	b.position = r.position
	b.size = r.size
	b.pivot_offset = r.size * 0.5      # 转起来绕自己中心（风扇/水管要）
	_btns.append(b)
	return b


func lab(txt: String, r: Rect2, fs: int = -1, col: Color = PAGES.C_BODY) -> Label:
	var l := Label.new()
	l.text = txt
	# 纯显示，不吃鼠标 —— 底下常常压着按钮
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(l)
	l.position = r.position
	l.size = r.size
	PAGES.skin(l, PAGES.SZ_BODY if fs < 0 else fs, col)
	return l


## 鼠标是不是压在某个 Control 上。
##
## **不能用 `get_global_rect()`** —— 它的 size 不含父级缩放，而这块屏是 x1.48
## （详见 fix_panel.gd 文件头那段）。换算到控件自己的局部空间再比才对。
func hovering(c: Control) -> bool:
	if c == null or not c.visible:
		return false
	var inv: Transform2D = c.get_global_transform().affine_inverse()
	return Rect2(Vector2.ZERO, c.size).has_point(inv * c.get_global_mouse_position())
