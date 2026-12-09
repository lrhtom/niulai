extends Node2D

## 老板结局门口：**一个在黑暗中随机踱步的警察**（用户令 2026-09-10）
##
##     「警车停在楼下 并且添加警戒条 + 在黑暗中随机踱步的警察」
##
## 宿主是 `code/ending/boss_end.gd`，它每帧调 `step()`。这个节点挂在底板 `bg`
## 底下的 `cops` 那一层里（中间那层是单位变换），所以这里所有坐标都是
## **底板像素减半尺寸**（`bg` 的局部坐标）。
##
## ## 人是按**世界坐标**走的，画面位置是投影出来的
##
## 广场在画面上只有最底下 250 像素，远近几乎不改变高度。按屏幕像素挪人的话，
## "往楼那边走两米"和"原地站着"在画面上几乎分不出来，而且会走进系缆桩里。
## 所以人走在世界坐标上（米），每帧拿门口那台相机的矩阵（`boss_end.project`）
## 投影成像素、按脚到头顶的像素高度定缩放 —— 走远了自然变小、变高。
##
## ## 八个朝向是**相对视线**的
##
## 精灵是从正面偏下 4.5 度渲的（build_cop）。广场上的人在镜头左边还是右边，
## 视线方向差二十多度 —— 所以挑哪一帧，看的是"朝向 - 视线方向"，不是朝向本身。
##
## ## 手电
##
## 光圈落在身前三米的地上（世界坐标的一个圆，投影成椭圆），光柱从手电头连过去。
## 站着的时候光圈慢慢左右扫 —— "在找东西"。朝着镜头那三个朝向，手电头上加一点眩光。

const SHADER := preload("res://code/ending/boss_cop.gdshader")

enum St { OFF, WALK, IDLE }

## 走路速度（米/秒）。每个人抽一个，不一样才不像一队机器人。
const SPEED := Vector2(0.95, 1.30)
## 走一个完整步态周期（左右各一步，16 帧）走多远。
const STRIDE := 1.40
## 站多久再走（秒）
const IDLE := Vector2(1.6, 4.4)
## 站着的时候隔多久换个方向看
const LOOK := Vector2(0.9, 2.2)
## 一次走多远（米）
const HOP := Vector2(2.0, 6.5)
## 人自己算多宽（米）：绕障碍物时的余量
const BODY_R := 0.28
## 转身速度（弧度/秒）。**要有**：一帧就掉头的话方向帧跳得像幻灯片。
const TURN := 5.0
## 手电光圈：离脚多远 / 多大（米）/ 站着时扫多宽（弧度）
const SPOT_D := 3.1
const SPOT_R := 0.75
const SWEEP := 0.42
const C_TORCH := Color(1.0, 0.93, 0.78)

var host: Node                      ## boss_end.gd
var zone := Rect2()                 ## 活动区（世界坐标，米）
var world := Vector2.ZERO
var heading := 0.0                  ## 朝向（世界坐标下的弧度，atan2(dy, dx)）
var st := St.OFF

var _want := 0.0                    ## 想转到的朝向
var _path: Array[Vector2] = []
var _speed := 1.1
var _dist := 0.0
var _idle := 0.0
var _look := 0.0
var _sweep_t := 0.0
var _rng := RandomNumberGenerator.new()

var _spr: Sprite2D
var _mat: ShaderMaterial
var _shadow: Sprite2D
var _spot: Sprite2D
var _cone: Polygon2D
var _glint: Sprite2D
var _front := false                 ## 手电朝镜头那一侧（光柱画在人前面）


func setup(h: Node, z: Rect2, seed_: int) -> void:
	host = h
	zone = z
	_rng.seed = seed_
	_speed = _rng.randf_range(SPEED.x, SPEED.y)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_shadow = Sprite2D.new()
	_shadow.name = "shadow"
	_shadow.texture = _radial(Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0), 64)
	add_child(_shadow)

	_spot = Sprite2D.new()
	_spot.name = "spot"
	_spot.texture = _radial(Color(1, 1, 1, 1), Color(1, 1, 1, 0), 128)
	_spot.material = add
	_spot.modulate = Color(C_TORCH.r, C_TORCH.g, C_TORCH.b, 0.20)
	add_child(_spot)

	_cone = Polygon2D.new()
	_cone.name = "cone"
	_cone.material = add
	add_child(_cone)

	_spr = Sprite2D.new()
	_spr.name = "body"
	var cm: Dictionary = host.cop_meta
	_spr.texture = host.cop_amb
	_spr.hframes = int(cm["cols"])
	_spr.vframes = int(cm["rows"])
	var fr: Array = cm["frame"]
	var an: Array = cm["anchor"]
	# 脚底锚点对准节点原点（见 build_cop：锚点 = 世界原点投影到帧上的那个像素）
	_spr.offset = Vector2(float(fr[0]) * 0.5 - float(an[0]),
			float(fr[1]) * 0.5 - float(an[1]))
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"key_tex", host.cop_key)
	_mat.set_shader_parameter(&"depth_tex", host.depth_tex)
	_mat.set_shader_parameter(&"depth_rect", host.depth_rect)
	_mat.set_shader_parameter(&"depth_step", host.depth_step)
	_spr.material = _mat
	add_child(_spr)

	_glint = Sprite2D.new()
	_glint.name = "glint"
	_glint.texture = _radial(Color(1, 1, 1, 1), Color(1, 1, 1, 0), 64)
	_glint.material = add
	_glint.modulate = Color(C_TORCH.r, C_TORCH.g, C_TORCH.b, 0.0)
	add_child(_glint)
	visible = false


## 径向渐变贴图（影子 / 光圈 / 眩光共用这一种）。
static func _radial(c0: Color, c1: Color, sz: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, c0)
	g.set_offset(1, 1.0)
	g.set_color(1, c1)
	g.add_point(0.45, Color(c0.r, c0.g, c0.b, c0.a * 0.45))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = sz
	t.height = sz
	return t


# ============================================================================
#  上场
# ============================================================================
## 从车门下来：先走到路缘里侧那条人行道，再走进自己的活动区。
func spawn(from: Vector2) -> void:
	world = from
	heading = PI * 0.5                  # 朝楼（+y）
	_want = heading
	_path.clear()
	_path.append(Vector2(from.x + _rng.randf_range(-0.6, 0.6), -16.6))
	_path.append(_pick(Vector2(clampf(from.x, zone.position.x, zone.end.x),
			clampf(-9.0, zone.position.y, zone.end.y)), 5.0))
	st = St.WALK
	visible = true


## 直接站到活动区里某处（第三句那一跳：时间过去了，人早就散开了）。
func place() -> void:
	for _i in 30:
		var p := Vector2(_rng.randf_range(zone.position.x, zone.end.x),
				_rng.randf_range(zone.position.y, zone.end.y))
		if _free(p):
			world = p
			break
	heading = _rng.randf_range(-PI, PI)
	_want = heading
	_path.clear()
	st = St.IDLE
	_idle = _rng.randf_range(0.4, IDLE.y)
	_look = _rng.randf_range(LOOK.x, LOOK.y)
	visible = true


func in_zone() -> bool:
	return zone.has_point(world)


# ============================================================================
#  走
# ============================================================================
func step(delta: float) -> void:
	if st == St.OFF:
		return
	match st:
		St.WALK:
			_walk(delta)
		St.IDLE:
			_stand(delta)
	# 转身：朝 _want 以有限速度转过去
	var d := wrapf(_want - heading, -PI, PI)
	heading += clampf(d, -TURN * delta, TURN * delta)
	_draw_me()


func _walk(delta: float) -> void:
	if _path.is_empty():
		_to_idle()
		return
	var tgt: Vector2 = _path[0]
	var v := tgt - world
	var dist := v.length()
	if dist < 0.06:
		_path.pop_front()
		if _path.is_empty():
			_to_idle()
		return
	_want = atan2(v.y, v.x)
	# 还没转过来就先原地转（差 60 度以上不迈步），不然是横着滑过去的
	if absf(wrapf(_want - heading, -PI, PI)) > 1.05:
		return
	var mv := minf(dist, _speed * delta)
	world += v / dist * mv
	_dist += mv


func _to_idle() -> void:
	st = St.IDLE
	_idle = _rng.randf_range(IDLE.x, IDLE.y)
	_look = _rng.randf_range(LOOK.x, LOOK.y)


func _stand(delta: float) -> void:
	_idle -= delta
	_look -= delta
	_sweep_t += delta
	if _look <= 0.0:
		_want = heading + _rng.randf_range(-1.3, 1.3)
		_look = _rng.randf_range(LOOK.x, LOOK.y)
	if _idle <= 0.0:
		var p := _pick(world, HOP.y)
		if p.distance_to(world) > 0.8:
			_path.clear()
			_path.append(p)
			st = St.WALK
		else:
			_idle = _rng.randf_range(0.5, 1.2)


## 在活动区里挑一个**走得过去**的点：直线路径上不碰任何障碍物、不跟别人撞。
func _pick(near: Vector2, reach: float) -> Vector2:
	var best := near
	for _i in 24:
		var a := _rng.randf_range(-PI, PI)
		var r := _rng.randf_range(HOP.x, reach)
		var p := near + Vector2(cos(a), sin(a)) * r
		if not zone.has_point(p) or not _free(p):
			continue
		if _clear(world, p):
			return p
	return best


func _free(p: Vector2) -> bool:
	for o: Array in host.obstacles:
		if p.distance_to(Vector2(float(o[0]), float(o[1]))) < float(o[2]) + BODY_R:
			return false
	for c: Node in host.cops:
		if c == self or not c.visible:
			continue
		if p.distance_to(c.world) < 1.3:
			return false
	return true


func _clear(a: Vector2, b: Vector2) -> bool:
	var n := int(ceil(a.distance_to(b) / 0.25))
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / float(n))
		for o: Array in host.obstacles:
			if p.distance_to(Vector2(float(o[0]), float(o[1]))) < float(o[2]) + BODY_R:
				return false
	return true


# ============================================================================
#  画
# ============================================================================
## 八个朝向里挑哪一个：朝向减视线方向（见文件头）。0 = 往右走、2 = 背对镜头。
func dir_index() -> int:
	var c: Vector3 = host.cam_pos
	var ray := atan2(world.y - c.y, world.x - c.x)
	var rel := rad_to_deg(wrapf(heading - ray, -PI, PI))
	return posmod(int(round((rel + 90.0) / 45.0)), 8)


func _draw_me() -> void:
	var cm: Dictionary = host.cop_meta
	var feet: Vector2 = host.project(Vector3(world.x, world.y, 0.0))
	var head: Vector2 = host.project(Vector3(world.x, world.y, 1.80))
	var an: Array = cm["anchor"]
	var hd: Array = cm["head"]
	var s: float = (feet.y - head.y) / maxf(1.0, float(an[1]) - float(hd[1]))
	var k := dir_index()
	var walk := int(cm["walk"])
	var col := walk
	if st == St.WALK:
		col = int(fposmod(_dist / STRIDE, 1.0) * float(walk)) % walk
	_spr.frame = k * int(cm["cols"]) + col
	var half: Vector2 = host.half
	_spr.position = feet - half
	_spr.scale = Vector2(s, s)
	var c: Vector3 = host.cam_pos
	var dz := Vector3(world.x, world.y, 1.0).distance_to(c)
	_mat.set_shader_parameter(&"origin", feet)
	_mat.set_shader_parameter(&"scl", s)
	_mat.set_shader_parameter(&"my_depth", dz)
	_mat.set_shader_parameter(&"tape_on", host.tape_on)
	var lc: Color = host.light_at(world)
	_mat.set_shader_parameter(&"key_col", Vector3(lc.r, lc.g, lc.b))
	_mat.set_shader_parameter(&"amb_gain", host.cop_amb_gain)

	# ---- 影子：脚底一个压扁的椭圆（按世界坐标 0.9 米的圆投影）
	var ex: Vector2 = host.project(Vector3(world.x + 0.45, world.y, 0.0))
	var ex2: Vector2 = host.project(Vector3(world.x - 0.45, world.y, 0.0))
	var ey: Vector2 = host.project(Vector3(world.x, world.y + 0.45, 0.0))
	var ey2: Vector2 = host.project(Vector3(world.x, world.y - 0.45, 0.0))
	var w := maxf(4.0, ex.distance_to(ex2))
	var h := maxf(2.0, absf(ey.y - ey2.y) * 1.4)
	_shadow.position = feet - half
	_shadow.scale = Vector2(w, h) / 64.0

	# ---- 手电
	var tip_key := "%d_%s" % [k, "idle" if col == walk else "w%02d" % col]
	var tips: Dictionary = cm["tip"]
	var tp: Array = tips.get(tip_key, an)
	var tip := feet + (Vector2(float(tp[0]), float(tp[1])) - Vector2(float(an[0]), float(an[1]))) * s
	var aim := heading
	if st == St.IDLE:
		aim += sin(_sweep_t * 0.9 + float(get_index())) * SWEEP
	else:
		aim += sin(_dist * 2.2) * 0.08
	var fwd := Vector2(cos(aim), sin(aim))
	var side := Vector2(-fwd.y, fwd.x)
	var sc := world + fwd * SPOT_D
	var p_c: Vector2 = host.project(Vector3(sc.x, sc.y, 0.0))
	var p_l: Vector2 = host.project(Vector3(sc.x + side.x * SPOT_R, sc.y + side.y * SPOT_R, 0.0))
	var p_r: Vector2 = host.project(Vector3(sc.x - side.x * SPOT_R, sc.y - side.y * SPOT_R, 0.0))
	var p_f: Vector2 = host.project(Vector3(sc.x + fwd.x * SPOT_R, sc.y + fwd.y * SPOT_R, 0.0))
	var p_b: Vector2 = host.project(Vector3(sc.x - fwd.x * SPOT_R, sc.y - fwd.y * SPOT_R, 0.0))
	var sw := maxf(6.0, p_l.distance_to(p_r))
	var sh := maxf(3.0, absf(p_f.y - p_b.y))
	_spot.position = p_c - half
	_spot.scale = Vector2(maxf(sw, sh * 0.2), sh) / 128.0
	_cone.polygon = PackedVector2Array([tip - half, p_l - half, p_c - half, p_r - half])
	_cone.vertex_colors = PackedColorArray([
		Color(C_TORCH.r, C_TORCH.g, C_TORCH.b, 0.16),
		Color(C_TORCH.r, C_TORCH.g, C_TORCH.b, 0.0),
		Color(C_TORCH.r, C_TORCH.g, C_TORCH.b, 0.06),
		Color(C_TORCH.r, C_TORCH.g, C_TORCH.b, 0.0)])
	# 朝镜头（5/6/7）：光柱在人前面画，手电头上一点眩光
	var front := k >= 5
	if front != _front:
		_front = front
		# 挪到身体那一格：原来在前面就换到后面，原来在后面就换到前面
		move_child(_cone, _spr.get_index())
	var g := 0.0
	if front:
		g = 0.55 if k == 6 else 0.28
	_glint.position = tip - half
	_glint.scale = Vector2.ONE * maxf(0.12, s * 0.55)
	_glint.modulate.a = g


## 离镜头多远（米）。宿主按它排谁先画。
func depth() -> float:
	return Vector3(world.x, world.y, 1.0).distance_to(host.cam_pos)
