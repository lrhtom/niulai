extends Node3D

## 电梯厅（start.tscn）**动起来**（用户令 2026-09-12：给全项目的静态画面加动态背景）
##
## 这一屏是全作**唯一的实时 3D**：一间活动室 + 一部能走进去的电梯。
## 原来一盏灯都不动，站在屋里跟看一张截图没区别。好在实时 3D 不用回
## Blender 重渲 —— 直接在 Godot 里动光就行，是全项目最省事的一处。
##
## 三样，都要**克制**：这是主流程每次开局必经的屏，闪得烦人比不动还糟。
##
##   楼层指示   门楣上方那块 `ele_ind` 小屏（`build_beginning_floor.elevator()`
##              早就建好了，只是**一直没人点亮**）。现在它跟着电梯状态机走：
##              停着显示当前层，跑起来数字一层层跳 + 上/下箭头亮。
##   呼吸       六根日光灯 + 电梯口筒灯 + 轿厢灯 + 回家那盏暖灯，
##              能量按几条不同周期的正弦**往下压** 0~6%，各盏相位错开。
##              另外**很偶尔**挑一根管子抖一两下（老日光灯）。
##   人影       隔很久有一条人影 + 一块光斑从后墙那头（安全出口这一侧）扫过。
##
## ## 为什么"指示屏"不是自己编一套计时
##
## `code/elevator.gd` 是一台状态机（CLOSED/OPENING/OPEN/CLOSING/RIDING/
## MOVING/ARRIVED），楼层读数、运行耗时、到站那一刻全在它手里。**这边只读，
## 不算**：自己再数一遍秒必然跟车厢里那块屏对不上，一屏之内两个楼层数字打架。
## 读的东西一共四样，全是公开的：`state` / `floor_at` / `CODES` /
## `target_floor()`（那个 getter 是 2026-09-12 为这块屏加的，只读、两行、
## 不改任何行为，见 elevator.gd 里的注释）。
##
## ## 门外这块屏上的字为什么不走 tr()
##
## 上面写的是楼层号（B2 / B1 / 1F…6F），**两种语言一模一样**，
## 跟车厢里那块 `panel/disp` 是同一件东西。照 elevator.gd 的先例：
## 钉死 term5x7 + `AUTO_TRANSLATE_MODE_DISABLED`，跟着 locale 换字体的话
## 同一串字符会在中英之间一大一小。csv 里不需要新增行。
##
## ## 一个字都没动场景里手摆的 transform
##
## `start.tscn` 里那些位置是作品内容不是 bug。这个脚本只**加**自己的节点
## （门楣上的字和箭头、人影用的那两件），和**改已有灯光/材质的动态参数**
## （light_energy、emission_energy_multiplier）—— 原始值在 `_ready()` 里
## 全部抄一份当基准，任何时刻的值都是"基准 × 系数"，退出时不留痕。
##
## ## 每帧的开销
##
## 一次都不 new：材质在 `_ready()` 里 duplicate 好（六根管子各一份，
## 免得抖一根六根一起抖），之后每帧只写 float 属性。指示屏的
## `Label3D.text` 会重建网格，所以**只在字真的变了才写**。
## 没人经过的时候那两件是 `visible = false`，整段直接早退。

const ELE := preload("res://code/elevator.gd")
const I18N := preload("res://code/i18n.gd")
## 楼层号钉死点阵字。**不能走 I18n.ui_font()** —— 那个跟着语言换。
const F_TERM: Font = preload("res://2d/ui/font/term5x7.fnt")

# ================================================================ 呼吸
## 最暗那一刻少多少（0.06 = 百分之六）。**只往下压不往上加**：
## 场景里那几盏的能量是用户调过的，往上加等于替他改亮度。
## 幅度对齐 home_anim.gd 的 BREATH_MAX（0.08）再收一档 —— 那边是 2D 底板
## 整幅变暗，这边是真光源带阴影，同样的数值看着更明显。
const BREATH := 0.075
## 两条互质的周期（秒）。叠起来要很久才重复一次，单条正弦读得出节拍。
const BREATH_P1 := 5.3
const BREATH_P2 := 8.9
## 每盏灯的相位偏移步长（秒）。**要错开，但只能错开一点点。**
##
## 不错开就是整屋一起明一起暗，读作"有人在拉总闸"，不是镇流器各自的脾气。
## 但**错开过头会互相抵消**：九盏均匀铺满一整个周期的话，加起来是条直线 ——
## 单盏量到 ±5%，屏幕上一动不动。第一版给了 1.37（九盏铺开 12.3 秒，
## 比 BREATH_P1 还长），实测整幅平均只差万分之一，等于白做。
## 0.23 × 9 ≈ 2.1 秒，大约 BREATH_P1 的四成 —— 屋子整体在呼吸，
## 每根管子又各差半拍。
const BREATH_STEP := 0.23
## 那两盏应急绿（安全出口牌）**一点都不动**：应急灯会呼吸就不叫应急灯了。
const STEADY := ["exit_green", "exit_green_quit"]

# ================================================================ 抖一下
## 两次之间隔多久（秒）。**几十秒级**：老日光灯偶尔抽一下才是日光灯，
## 三五秒一次就成恐怖片频闪了。
const FLICK_GAP := Vector2(22.0, 58.0)
const FLICK_FIRST := Vector2(9.0, 26.0)   ## 进屋之后多久来第一下
const FLICK_BLIPS := Vector2i(1, 3)       ## 一次抖几下
const FLICK_DOWN := Vector2(0.045, 0.105) ## 暗多久
const FLICK_UP := Vector2(0.05, 0.18)     ## 两下之间亮多久
const FLICK_LOW := 0.30                   ## 暗到基准的百分之几十

# ================================================================ 走廊上有人经过
## 用户令里的原话是「大厅外偶尔有影子 / 光斑走过（走廊上有人经过的暗示）」。
##
## **这间屋没有窗也没有门**（`build_beginning_floor.py` 文件头写了：
## "这间没有窗的屋"，后墙上只有电梯和一块安全出口**牌子**，不是门）。
## 所以"外面"给不了实景，只能给暗示 —— [假设] 做成两件一起走：
##
##   人影   一个真人尺寸的盒子，`SHADOWS_ONLY`（自己不可见、只投影）。
##          屋顶那六盏日光灯本来就开着阴影，它一走过，后墙和地上就有一条
##          软影子扫过去。**看得见影子、看不见人**，这一屏要的就是这个。
##   光斑   一盏很弱的冷光跟着它走，在后墙上拖一块亮斑 —— 读作"走廊那头
##          有光源跟着人动"。这盏**不开阴影**（开了每帧重渲阴影贴图，不值）。
##
## 路径压在**安全出口那一侧**（x 负半边），刻意避开电梯口那盏 `ele_spot`：
## 那是一盏 38° 的窄筒灯，盒子走进它的锥体里会投出一条边缘锐利的**方**影子，
## 一眼看出是个箱子。远离它，靠六盏泛光的软影，才读得成人。
const PASS_GAP := Vector2(38.0, 92.0)
const PASS_FIRST := Vector2(12.0, 30.0)
const PASS_DUR := Vector2(3.4, 6.2)       ## 走完全程用多久（秒）
const PASS_X := Vector2(-3.25, -0.55)     ## 从哪走到哪（世界 x）
const PASS_Z := -4.88                     ## 贴着后墙走（后墙内表面约 -5.43）
const PASS_BODY := Vector3(0.46, 1.78, 0.32)
const PASS_SPILL_Z := -5.26               ## 光斑比人影更贴墙 -> 影子落在墙上
const PASS_SPILL_Y := 1.45
const PASS_SPILL_E := 0.55
const PASS_SPILL_R := 2.6
## 冷白偏青 —— 走廊那头是同一套冷白 LED（memory/art-style-night-campus）。
const PASS_SPILL_C := Color(0.72, 0.86, 0.94)
## 首尾各用这么长一段淡入 / 淡出（占全程的比例）。
## 硬出硬灭读作"灯闪了一下"，不是"有人走过去了"。
const PASS_FADE := 0.26

# ================================================================ 门外那块楼层指示
## 屏幕本体是 glb 里的 `ele_ind`（半尺寸 0.205 x 0.075 -> 0.41 x 0.15 米），
## 位置从它自己的 AABB 量，不写死 —— 楼改高了、门挪了，字跟着走。
const IND_H := 0.098                      ## 数字高（米）
const IND_DX := 0.052                     ## 数字往右偏，给左边的箭头让位
const IND_ARROW_DX := -0.115
const IND_ARROW := Vector3(0.05, 0.056, 0.008)
const IND_OUT := 0.006                    ## 比屏面再往前 6 毫米，免得共面 z-fighting
## 橙红点阵。`build_beginning_floor.materials()` 的原话：这间屋没有窗，
## 三光对撞里橙的那一路"改由电梯楼层指示那点橙红补一小块"。
## 数值超过 1 是给 glow 用的（env 的 glow_hdr_threshold = 0.9）。
const IND_RUN := Color(2.40, 1.00, 0.34)  ## 运行中
const IND_IDLE := Color(1.55, 0.62, 0.20) ## 停着
## 屏底自发光**压到基准的三分之一上下**（基准是 glb 里的 2.6）。
##
## 第一版直接用基准跑，截图一看整块屏被 glow 冲成白的，字反而成了暗色 ——
## 底比字亮就是"字被挖掉了"，不是"字在发光"。压下来之后字才浮得上去，
## 而且那一小块橙色仍然在（build_beginning_floor 要的"橙的那一路"没丢）。
const IND_GLOW := Vector2(0.30, 0.50)
## 运行中屏底再亮这么一点（字同时换成 IND_RUN，两处一起变才看得出"它在跑"）。
const IND_GLOW_RUN := 0.14

# ================================================================ 给探针看的量
var breath := 0.0            ## 这一刻的呼吸波（0..1，0 = 最亮）
var flick := 1.0             ## 这一刻的抖动系数（1 = 没在抖）
var flick_i := -1            ## 正在抖哪一盏（-1 = 没在抖）
var ind_code := ""           ## 门外指示屏上现在写着什么
var ind_dir := 0             ## 箭头：+1 上行 / -1 下行 / 0 不亮
var pass_u := -1.0           ## 有人经过的进度（0..1；-1 = 这会儿没人）

var _clock := 0.0

# ---- 灯（下标一一对应）
var _lights: Array[Light3D] = []
var _l_base := PackedFloat32Array()
var _l_phase := PackedFloat32Array()
var _l_amp := PackedFloat32Array()
## 跟 _lights 同下标的那条自发光灯管的材质（配不上就 null）。日光灯具
## "自己看着在亮"是靠这条亮条读出来的 —— 只压光源不压亮条，
## 就是"屋里暗了但管子还死亮"。**存材质不存节点**：每帧只写它一个属性，
## 节点本身之后一次都用不上。
var _t_mat: Array[StandardMaterial3D] = []
var _t_base := PackedFloat32Array()
## 可以拿来抖的那几盏的下标（只有日光灯管，筒灯和轿厢灯不抖）
var _flick_pool := PackedInt32Array()

var _flick_wait := 0.0
var _flick_left := 0          ## 这一串还剩几下
var _flick_t := 0.0           ## 当前这一下还剩多久
var _flick_on := false        ## 当前这一下是"暗"还是"亮"

# ---- 门外指示屏
## 类型钉成电梯那个脚本（同 start.gd 的 `@onready var elevator: ELEV`）——
## 这样 `state` / `floor_at` / `target_floor()` 全是编译期就查得出来的，
## 拼错了不用等跑到那一行才炸。**只读，一个字都不写回去。**
var _ele: ELE
var _ind_lbl: Label3D
var _ind_up: MeshInstance3D
var _ind_dn: MeshInstance3D
var _ind_mat: StandardMaterial3D      ## 屏底那块自发光（duplicate 出来的）
var _ind_base := 1.0
var _moving := false
var _dir_hold := 0                    ## 出发那一刻定下的方向，整趟不变

# ---- 走廊上那个人
var _pass_body: MeshInstance3D
var _pass_spill: OmniLight3D
var _pass_wait := 0.0
var _pass_t := 0.0
var _pass_len := 1.0
var _pass_back := false               ## 这一趟是从右往左走


func _ready() -> void:
	var root := owner if owner else get_parent()
	if root == null:
		push_warning("[start_anim] 没有根，电梯厅不动了")
		set_process(false)
		return
	_ele = root.get_node_or_null(^"elevator") as ELE
	_setup_lights(root)
	_setup_indicator(root)
	_setup_passby()
	_flick_wait = randf_range(FLICK_FIRST.x, FLICK_FIRST.y)
	_pass_wait = randf_range(PASS_FIRST.x, PASS_FIRST.y)
	# 相位从随机处起步：不随机的话每次进屋都是"最亮的那一刻"，
	# 连着进出两次就看得出是从头播的。
	_clock = randf() * 60.0


func _exit_tree() -> void:
	# 灯**还原成场景里写的那个值**。这屏是主流程反复进出的，留着上一次的
	# 呼吸系数不要紧（下次 _ready 会重抄基准），但万一有别人共用这几个节点，
	# 交还原样总是对的。
	# **`is_instance_valid` 而不是 `!= null`**：切场景时这一屏整棵树在拆，
	# 谁先谁后不保证。对已经 free 掉的节点写属性会直接报错刷屏。
	for i in _lights.size():
		if is_instance_valid(_lights[i]):
			_lights[i].light_energy = _l_base[i]


# ================================================================ 灯
## 把要动的灯收起来，各自抄一份原始能量当基准。
##
## **基准只抄这一次**：每帧拿"当前值 × 系数"会一轮比一轮暗，几秒就黑了。
func _setup_lights(root: Node3D) -> void:
	var host := root.get_node_or_null(^"lights") as Node3D
	var tubes: Array[Node] = []
	var room := root.get_node_or_null(^"room") as Node3D
	if room != null:
		# 名字在 Blender 里带小数点（`fxtube_-1.7_0`），进 Godot 会被
		# `validate_node_name()` 洗掉 —— 所以**用通配符匹配，别拼名字**。
		tubes = room.find_children("fxtube*", "MeshInstance3D", true, false)
	if host != null:
		for c in host.get_children():
			var l := c as Light3D
			if l == null or String(l.name) in STEADY:
				continue
			_add_light(l, tubes, String(l.name).begins_with("flu_"))
	if _ele != null:
		_add_light(_ele.get_node_or_null(^"light") as Light3D, tubes, false,
				_ele.get_node_or_null(^"car/lamp") as MeshInstance3D)


## 收一盏灯。`tubes` 里按**位置**找离它最近的那条亮条配对 ——
## 名字洗过之后已经对不上了，而位置是建模时一起摆的，最靠得住
## （日光灯的光源就吊在亮条正下方 7 厘米处）。
func _add_light(l: Light3D, tubes: Array[Node], can_flick: bool,
		fixed: MeshInstance3D = null) -> void:
	if l == null:
		return
	var i := _lights.size()
	_lights.append(l)
	_l_base.append(l.light_energy)
	_l_phase.append(float(i) * BREATH_STEP)
	_l_amp.append(BREATH)
	var mi := fixed
	if mi == null:
		mi = _nearest_tube(l.global_position, tubes)
	var m: StandardMaterial3D = null
	var base := 1.0
	if mi != null:
		# **一盏一份材质**：glb 里六根管子共用一个材质，不 duplicate 的话
		# 抖一根 = 六根一起抖，那是整屋跳闸不是一根管子接触不良。
		var src := mi.material_override
		if src == null:
			src = mi.get_active_material(0)
		m = (src.duplicate() if src != null else null) as StandardMaterial3D
		if m != null:
			m.emission_enabled = true
			base = m.emission_energy_multiplier
			mi.material_override = m
	_t_mat.append(m)
	_t_base.append(base)
	if can_flick:
		_flick_pool.append(i)


## 离 `at` 最近的那条亮条（超过 1.2 米就当没配上）。
func _nearest_tube(at: Vector3, tubes: Array[Node]) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var bd := 1.2
	for t in tubes:
		var mi := t as MeshInstance3D
		if mi == null:
			continue
		var d := mi.global_position.distance_to(at)
		if d < bd:
			bd = d
			best = mi
	return best


## 0..1 的呼吸波，0 = 最亮。两条正弦叠起来，不是规规矩矩的一呼一吸。
func _breath_at(t: float) -> float:
	var s := 0.62 * sin(TAU * t / BREATH_P1) + 0.38 * sin(TAU * t / BREATH_P2 + 1.1)
	return 0.5 + 0.5 * s


## 老日光灯抖一串。`_flick_on` = 这会儿正暗着。
func _step_flicker(dt: float) -> void:
	if _flick_pool.is_empty():
		return
	if _flick_left <= 0:
		_flick_wait -= dt
		if _flick_wait <= 0.0:
			flicker_now()
		return
	_flick_t -= dt
	if _flick_t > 0.0:
		return
	if _flick_on:
		# 暗完了：还有下一下就亮一小会儿，没有就收工
		_flick_on = false
		_flick_left -= 1
		flick = 1.0
		if _flick_left <= 0:
			flick_i = -1
			_flick_wait = randf_range(FLICK_GAP.x, FLICK_GAP.y)
			return
		_flick_t = randf_range(FLICK_UP.x, FLICK_UP.y)
	else:
		_flick_on = true
		flick = FLICK_LOW
		_flick_t = randf_range(FLICK_DOWN.x, FLICK_DOWN.y)


## 马上抖一串（探针用，也方便以后接"跳杀前一刻灯全灭"之类的事件）。
func flicker_now(which := -1) -> void:
	if _flick_pool.is_empty():
		return
	flick_i = (_flick_pool[randi() % _flick_pool.size()] if which < 0 else which)
	_flick_left = randi_range(FLICK_BLIPS.x, FLICK_BLIPS.y)
	_flick_on = true
	flick = FLICK_LOW
	_flick_t = randf_range(FLICK_DOWN.x, FLICK_DOWN.y)


# ================================================================ 门外楼层指示
## 门楣上方那块 `ele_ind` 小屏点起来：一个箭头 + 两位楼层号。
##
## 位置从 `ele_ind` 自己的 AABB 量。**不量 mesh 的中心点而量包围盒**：
## 导出时原点在哪儿不由我定，包围盒是实打实的那块面。
## （memory 里"mesh AABB 会骗人"说的是**蒙皮**模型 —— 那种要走骨骼；
## 这是一块静态方板，包围盒就是它本身。）
func _setup_indicator(root: Node3D) -> void:
	var room := root.get_node_or_null(^"room") as Node3D
	var scr: MeshInstance3D = null
	if room != null:
		var hit := room.find_children("ele_ind", "MeshInstance3D", true, false)
		if not hit.is_empty():
			scr = hit[0] as MeshInstance3D
	if scr == null:
		# **不静默**：表现会是"门外那块屏永远黑着"，看着像根本没做这件事。
		push_warning("[start_anim] 找不到 room/ele_ind，门外楼层指示不亮")
		return
	var box := scr.global_transform * scr.get_aabb()
	var cx := box.get_center().x
	var cy := box.get_center().y
	var cz := box.end.z + IND_OUT

	_ind_lbl = Label3D.new()
	_ind_lbl.name = "ind_num"
	# 楼层号中英一模一样 -> 钉死点阵字、关掉自动翻译（同 elevator.gd 的 disp）
	_ind_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_ind_lbl.font = F_TERM
	_ind_lbl.font_size = I18N.FONT_SIZE_BODY
	_ind_lbl.pixel_size = IND_H / float(I18N.FONT_SIZE_BODY)
	_ind_lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_ind_lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	_ind_lbl.outline_size = 0
	_ind_lbl.modulate = IND_IDLE
	_ind_lbl.position = Vector3(cx + IND_DX, cy, cz)
	add_child(_ind_lbl)

	# 箭头做成两件、各自摆好，**靠 visible 切换**：每帧改 rotation 既费
	# 又会在切换那一帧转半圈被看见。
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.albedo_color = IND_RUN
	var pm := PrismMesh.new()
	pm.size = IND_ARROW
	pm.material = am
	_ind_up = _arrow("ind_up", pm, Vector3(cx + IND_ARROW_DX, cy, cz), 0.0)
	_ind_dn = _arrow("ind_dn", pm, Vector3(cx + IND_ARROW_DX, cy, cz), PI)

	# 屏底那块橙红自发光：跟着呼吸轻轻涨落，运行时整体亮一档。
	var src := scr.material_override
	if src == null:
		src = scr.get_active_material(0)
	_ind_mat = (src.duplicate() if src != null else null) as StandardMaterial3D
	if _ind_mat != null:
		_ind_base = _ind_mat.emission_energy_multiplier
		scr.material_override = _ind_mat


func _arrow(nm: String, m: PrismMesh, at: Vector3, roll: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.position = at
	mi.rotation.z = roll
	mi.visible = false
	add_child(mi)
	return mi


## 跟着状态机刷一次。**只在真的变了才写 text** —— Label3D 改字会重建网格。
func _step_indicator() -> void:
	if _ind_lbl == null or _ele == null:
		return
	var mv := _ele.state == ELE.MOVING
	var idx := _ele.floor_at
	if mv and not _moving:
		# 出发那一刻把方向定下来，整趟不变。
		#
		# **不能每帧拿 target - floor_at 现算**：跑到最后一段时 floor_at 已经
		# 等于目标层了，差值归零，箭头会在快到站时自己灭掉 —— 而真电梯是
		# 一路亮到停稳。隔壁层那种只跨一次的短程更明显（几乎全程都在归零）。
		_dir_hold = signi(_ele.target_floor() - idx)
	_moving = mv
	var dir := (_dir_hold if mv else 0)
	var code: String = ""
	var codes: Array = ELE.CODES
	if idx >= 0 and idx < codes.size():
		code = String(codes[idx])
	if code != ind_code:
		ind_code = code
		_ind_lbl.text = code
	if dir != ind_dir:
		ind_dir = dir
		_ind_up.visible = dir > 0
		_ind_dn.visible = dir < 0
	_ind_lbl.modulate = (IND_RUN if mv else IND_IDLE)


# ================================================================ 走廊上有人经过
func _setup_passby() -> void:
	var bm := BoxMesh.new()
	bm.size = PASS_BODY
	_pass_body = MeshInstance3D.new()
	_pass_body.name = "passer"
	_pass_body.mesh = bm
	# **只投影、自己不画**。看得见影子看不见人，这一屏要的就是这个；
	# 而且省掉了"这块板子长什么样"的问题 —— 它根本不上屏。
	_pass_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_pass_body.position = Vector3(PASS_X.x, PASS_BODY.y * 0.5, PASS_Z)
	_pass_body.visible = false
	add_child(_pass_body)

	_pass_spill = OmniLight3D.new()
	_pass_spill.name = "passer_spill"
	_pass_spill.light_color = PASS_SPILL_C
	_pass_spill.light_energy = 0.0
	# **不开阴影**：开了每帧都要重渲一张 cubemap 阴影，为一块淡光斑不值。
	_pass_spill.shadow_enabled = false
	_pass_spill.omni_range = PASS_SPILL_R
	_pass_spill.position = Vector3(PASS_X.x, PASS_SPILL_Y, PASS_SPILL_Z)
	_pass_spill.visible = false
	add_child(_pass_spill)


func _step_passby(dt: float) -> void:
	if _pass_body == null:
		return
	if pass_u < 0.0:
		_pass_wait -= dt
		if _pass_wait <= 0.0:
			passby_now()
		return
	_pass_t += dt
	pass_u = clampf(_pass_t / _pass_len, 0.0, 1.0)
	var x: float = lerpf(PASS_X.y, PASS_X.x, pass_u) if _pass_back \
			else lerpf(PASS_X.x, PASS_X.y, pass_u)
	_pass_body.position.x = x
	_pass_spill.position.x = x
	# 首尾各淡一段：硬出硬灭读作"灯闪了一下"，不是"有人走过去了"
	var k := 1.0
	if pass_u < PASS_FADE:
		k = pass_u / PASS_FADE
	elif pass_u > 1.0 - PASS_FADE:
		k = (1.0 - pass_u) / PASS_FADE
	_pass_spill.light_energy = PASS_SPILL_E * k * k
	if pass_u >= 1.0:
		pass_u = -1.0
		_pass_body.visible = false
		_pass_spill.visible = false
		_pass_spill.light_energy = 0.0
		_pass_wait = randf_range(PASS_GAP.x, PASS_GAP.y)


## 马上来一个人（探针用）。`dir`：0 = 随机，>0 左往右，<0 右往左。
func passby_now(dir := 0) -> void:
	if _pass_body == null:
		return
	_pass_back = (randf() < 0.5) if dir == 0 else (dir < 0)
	_pass_len = randf_range(PASS_DUR.x, PASS_DUR.y)
	_pass_t = 0.0
	pass_u = 0.0
	_pass_body.position.x = (PASS_X.y if _pass_back else PASS_X.x)
	_pass_spill.position.x = _pass_body.position.x
	_pass_spill.light_energy = 0.0
	_pass_body.visible = true
	_pass_spill.visible = true


# ================================================================ 每帧
func _process(dt: float) -> void:
	_clock += dt
	breath = _breath_at(_clock)
	_step_flicker(dt)
	for i in _lights.size():
		var l := _lights[i]
		if l == null:
			continue
		# 基准 × 呼吸 × 抖动。**每一项都是系数**，所以顺序无所谓，
		# 也不会一轮比一轮暗（基准是 _ready() 抄下来的那个死数）。
		var k := 1.0 - _l_amp[i] * _breath_at(_clock + _l_phase[i])
		if i == flick_i:
			k *= flick
		l.light_energy = _l_base[i] * k
		var m := _t_mat[i]
		if m != null:
			m.emission_energy_multiplier = _t_base[i] * k
	_step_indicator()
	if _ind_mat != null:
		# 屏底：运行时整体亮一档，顺带跟着呼吸涨落一点点。
		var g: float = lerpf(IND_GLOW.x, IND_GLOW.y, 1.0 - breath)
		_ind_mat.emission_energy_multiplier = _ind_base * (g
				+ (IND_GLOW_RUN if _moving else 0.0))
	_step_passby(dt)
