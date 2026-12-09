extends RefCounted

## 手电筒的命中判定 —— **蛇 / 牛妈妈 / 牛来爸三只共用这一份**
##
## 用户令 2026-09-07：「手电筒对 蛇 牛妈妈 牛爸爸 照射判定加大，
## **不再是一个点是一个圈**，并且 20 30 40 50 60px 每次大小」。
##
## ## 圈有多大：跟手电筒等级走
##
## `RADIUS_BY_LV` = 手电 1…5 级各自的**半径**（视口像素）。也就是说，
## 判定区是"角色不透明像素**外扩这么多**"的那一圈，不是原来那一个点。
##
## **是半径不是直径。** 视口是 2560x1600，20 px 直径的圈只有 0.8% 屏宽、
## 跟一个点没有区别，那就白改了；20 px 半径（= 40 px 的圈）在 1 级上
## 已经能明显感觉到"照上去就中"，5 级 60 px 半径是很宽松的一档。
## 真要改成直径，把这张表除以 2 就行，别的地方不用动。
##
## ## 为什么抽成一份共用的
##
## 这三只原来各有一份**逐字节相同**的 `_hit()` + `_mask()`
## （只有雪碧图列数那个常量名不一样：`ANIM_COLS` / `WIN_COLS`），
## 连注释里的"她 / 他 / 它"都对得上。加圈判定要改三处一模一样的东西，
## 那就是三处会走偏的地方。顺带把三份 BitMap 缓存也合成了一份。
##
## 用法（三只都是这么调的）：
##     const TORCH := preload("res://code/torch_hit.gd")
##     if not TORCH.hit(spr, mb.position, WIN_COLS):
##         return
##
## ## 判定本身：在**屏幕空间**撒点，不是在贴图空间
##
## 屏幕上的一个圆，映射到贴图局部空间是个**椭圆**（背景那层 2.405 的缩放、
## 相机平移、精灵自己的 scale 全在里面）。所以圈上的采样点是在屏幕坐标上
## 算好、再一个个变换回去的 —— 直接在贴图空间画圆的话，
## 缩放一变判定范围就跟着变，玩家感觉不到"手电升级了"，只感觉到"忽大忽小"。
##
## 采样点数 = 1（正中）+ RINGS x SPOKES = 37。**只在鼠标按下那一下跑**，
## 不是每帧，所以这个量级完全无所谓；正中那一点先试，绝大多数命中在那儿
## 就返回了，整圈根本不会跑。

## 手电 1…5 级的判定半径（视口像素）。用户点名的五个数。
const RADIUS_BY_LV := [20.0, 30.0, 40.0, 50.0, 60.0]

## 判定用的 alpha 阈值。三只原来都是 0.1 —— 她们都是密实的一整只，
## 但外接矩形四角是空的（角与角之间那一块），所以按像素判而不是按矩形。
const HIT_ALPHA := 0.1

## 圈上撒几圈、每圈几个点。3 x 12 是"够密但不浪费"：
## 最外圈相邻两点的弧长在 60 px 半径下是 31 px，
## 而角色身上任何一块不透明区域都比这大得多，不会从点缝里漏过去。
const RINGS := 3
const SPOKES := 12

## 贴图 -> 点击遮罩。**static 是为了三只共用一份**：贴图不会变，
## 每次点击都 get_image() 等于把整张雪碧图重新解码一遍。
static var _mask_cache: Dictionary = {}


## 这一把手电筒的判定半径。等级越界一律夹住 —— 存档被改坏也不该崩。
static func radius() -> float:
	var lv := clampi(PlayersData.level("torch_lv"), 1, RADIUS_BY_LV.size())
	return float(RADIUS_BY_LV[lv - 1])


## 屏幕坐标 `pos` 周围那个圈，有没有碰到 `spr` 不透明的部分。
##
## `cols` 是这张雪碧图的列数（蛇 ANIM_COLS / 牛妈妈和牛来爸 WIN_COLS，
## 三处都是 5，但别写死 —— 换图的时候这个数是跟着图走的）。
## `r` 不给就按手电等级取。
static func hit(spr: Sprite2D, pos: Vector2, cols: int, r: float = -1.0) -> bool:
	if spr == null or spr.texture == null:
		return false
	if r < 0.0:
		r = radius()
	# get_global_transform_with_canvas() 是「节点局部 -> 视口」的完整变换，
	# 相机的平移和 background_look_back 那个 2.405 的缩放都在里面，反过来用就行。
	# InputEventMouseButton.position 也是视口坐标，两边对得上。
	var inv := spr.get_global_transform_with_canvas().affine_inverse()
	# 用 get_rect()：centered 和 offset 它都算进去了，别自己拿贴图尺寸推
	var rect: Rect2 = spr.get_rect()
	var bm := mask(spr.texture)
	# **贴图是雪碧图，BitMap 是整张的，而 get_rect() 给的是单格的矩形。**
	# 不把当前帧那一格的原点加回去，就等于永远拿第 0 格去判 ——
	# 角色一摆到别的帧，点在身上会判不中、点在空处反而中。
	var origin := Vector2(float(spr.frame % cols) * rect.size.x,
			float(spr.frame / cols) * rect.size.y)

	# 正中那一点先试。绝大多数命中都在这儿，整圈根本不用跑。
	if _solid(inv * pos, spr, rect, bm, origin):
		return true
	if r <= 0.0:
		return false
	for ring in RINGS:
		var rr := r * float(ring + 1) / float(RINGS)
		for k in SPOKES:
			var a := TAU * float(k) / float(SPOKES)
			if _solid(inv * (pos + Vector2(cos(a), sin(a)) * rr),
					spr, rect, bm, origin):
				return true
	return false


## 贴图局部坐标 `p` 那一点是不是不透明。
static func _solid(p: Vector2, spr: Sprite2D, rect: Rect2, bm: BitMap,
		origin: Vector2) -> bool:
	if not rect.has_point(p):
		return false
	var px := p - rect.position
	if spr.flip_h:
		px.x = rect.size.x - 1.0 - px.x
	if spr.flip_v:
		px.y = rect.size.y - 1.0 - px.y
	px += origin
	if bm == null:
		return true                  # 遮罩做不出来时退回矩形判定，总比判不中强
	var i := Vector2i(px)
	var sz := bm.get_size()
	# **这道边界检查原来没有**，因为原来只判正中那一点、`rect.has_point()`
	# 就够了。现在撒的是一圈点，`frame` 万一超出这张图的格数（换图没同步 cols），
	# 加上 origin 之后会跑到 BitMap 外面 —— get_bitv 越界会报错。
	if i.x < 0 or i.y < 0 or i.x >= sz.x or i.y >= sz.y:
		return false
	return bm.get_bitv(i)


## ## 代打 AI 瞄准用的三个函数（auto_shift.gd，2026-09-10）
##
## 玩家点哪儿由玩家定；AI 得自己算"往哪儿照"。两件事都是量出来才知道的：
##
## 1. **格子的几何中心不一定有身体。** 蛇那张格子正中是透明的，重心也落在
##    它弯成 C 形的弯里 —— 照那儿永远打不着。
## 2. **有身体的地方不一定看得见。** 牛妈妈 / 牛来爸那两张图是整只，窗框以下
##    被画在它们上面的墙（background_look_back/bg）挡住，只露出一个头。
##    整张图的重心在胸口 —— 在墙后面，离露出来的脑袋约 190 视口像素。
##    点击判定不管遮挡（照墙也掉血，玩家点墙也一样），但画面上就是在照墙。
##
## 所以 `visible_point()` 只在**没被挡住的那些像素**里挑：先求它们的重心，
## 再挑离重心最近的那个采样点（采样点一定不透明，照上去一定判得中）。

## (贴图, 帧, 步长) -> 这一格里不透明的采样点（格内像素坐标，未按 flip 翻）。
static var _samples_cache: Dictionary = {}


static func _samples(spr: Sprite2D, cols: int, step: int) -> PackedVector2Array:
	var key := "%s:%d:%d" % [spr.texture.resource_path, spr.frame, step]
	if _samples_cache.has(key):
		return _samples_cache[key]
	var out := PackedVector2Array()
	var bm := mask(spr.texture)
	if bm != null:
		var rect: Rect2 = spr.get_rect()
		var ox := int(float(spr.frame % cols) * rect.size.x)
		var oy := int(float(spr.frame / cols) * rect.size.y)
		var sz := bm.get_size()
		var y := 0
		while y < int(rect.size.y):
			var x := 0
			while x < int(rect.size.x):
				var px := ox + x
				var py := oy + y
				if px < sz.x and py < sz.y and bm.get_bit(px, py):
					out.append(Vector2(x, y))
				x += step
			y += step
	_samples_cache[key] = out
	return out


## 格内采样点 -> 节点局部坐标（把 flip 算进去）。
## **取像素中心**（+0.5），不取像素左上角：左上角那个坐标变换到视口再变换回来，
## 浮点误差会让它截断成左边 / 上边那一格 —— 身体边缘的点就这么掉进透明格里，
## 光斑看着在身上、正中那一点却判不中（蛇那条就这么漏过一下）。
## flip 的写法跟 `_solid()` 那边一致（size - 1 - x），两边来回正好对上。
static func _to_local(spr: Sprite2D, rect: Rect2, q: Vector2) -> Vector2:
	var c := q + Vector2(0.5, 0.5)
	if spr.flip_h:
		c.x = rect.size.x - 1.0 - c.x
	if spr.flip_v:
		c.y = rect.size.y - 1.0 - c.y
	return rect.position + c


## 一堆点里离它们重心最近的那一个。
static func _nearest_to_mean(pts: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in pts:
		c += q
	c /= float(pts.size())
	var best := pts[0]
	var bd := best.distance_squared_to(c)
	for q in pts:
		var d := q.distance_squared_to(c)
		if d < bd:
			bd = d
			best = q
	return best


## 当前这一格身上的一点（节点局部坐标），不管遮挡。
## 遮罩做不出来 / 整格透明时退回格子中心。
static func centroid(spr: Sprite2D, cols: int) -> Vector2:
	if spr == null:
		return Vector2.ZERO
	var rect: Rect2 = spr.get_rect()
	if spr.texture == null:
		return rect.get_center()
	var pts := _samples(spr, cols, 2)
	if pts.is_empty():
		return rect.get_center()
	return _to_local(spr, rect, _nearest_to_mean(pts))


## 画在 spr 上面的那些 Sprite2D：同一个父节点里排在它后面、看得见的兄弟。
## （这个工程里 z_index 全是默认的 0，谁后画谁在上面。）
static func occluders_of(spr: Sprite2D) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	var par := spr.get_parent()
	if par == null:
		return out
	var after := false
	for c in par.get_children():
		if c == spr:
			after = true
			continue
		if after and c is Sprite2D:
			out.append(c as Sprite2D)
	return out


## 当前这一格里**看得见**的身体上的一点，**视口坐标**（跟鼠标事件同一套）。
## occluders 通常就是 `occluders_of(spr)`；里面藏着的 / 没贴图的自动跳过。
## 一点都看不见时退回 `centroid()`（照在墙后面，但至少判得中）。
##
## 挑点分两步：
##   1. 只留没被挡住的采样点（步长 4 个贴图像素）
##   2. **一层层往里剥**：四个邻点（上下左右各一步）都在的才留下，最多剥 3 层，
##      取剥到最深还剩下的那一圈，再从里面挑离"看得见部分的重心"最近的那个
##
## 第 2 步是蛇逼出来的：它弯成 C 形，重心在弯里，"离重心最近的身体点"
## 永远落在内侧那条边上 —— 光斑一半照在空处。剥掉几层之后留下的都在身体
## 正中间那条线附近。牛妈妈 / 牛来爸露出来的是一个脑袋，剥到最后就是脸中间。
##
## 结果按 (贴图, 帧, 变换, 遮挡物状态) 缓存：同一只在窗口里不挪位置，
## 只有动画换帧才重算（10 fps）。
static var _vis_cache: Dictionary = {}
const _VIS_STEP := 4
const _VIS_PEEL := 3


static func visible_point(spr: Sprite2D, cols: int, occluders: Array) -> Vector2:
	var xf := spr.get_global_transform_with_canvas()
	var rect: Rect2 = spr.get_rect()
	# 遮挡物各自的 [逆变换, 单格矩形, 遮罩, 当前格原点, 节点]，一次算好
	var occ: Array = []
	var sig := ""
	for o in occluders:
		var s := o as Sprite2D
		if s == null or s.texture == null or not s.is_visible_in_tree():
			continue
		var r: Rect2 = s.get_rect()
		var oc := maxi(1, s.hframes)
		var ox := s.get_global_transform_with_canvas()
		occ.append([ox.affine_inverse(), r, mask(s.texture),
				Vector2(float(s.frame % oc) * r.size.x, float(s.frame / oc) * r.size.y), s])
		sig += "%s:%d:%s;" % [s.texture.resource_path, s.frame, str(ox)]
	var key := "%s|%d|%s|%s" % [spr.texture.resource_path, spr.frame, str(xf), sig]
	if _vis_cache.has(key):
		return _vis_cache[key]
	# 1) 没被挡住的采样点：格内网格坐标 -> 视口坐标
	var vis := {}                    # Vector2i(格内像素) -> 视口坐标
	var sum := Vector2.ZERO
	for q in _samples(spr, cols, _VIS_STEP):
		var v: Vector2 = xf * _to_local(spr, rect, q)
		var hidden := false
		for o: Array in occ:
			if _solid(o[0] * v, o[4], o[1], o[2], o[3]):
				hidden = true
				break
		if not hidden:
			vis[Vector2i(q)] = v
			sum += v
	var out: Vector2
	if vis.is_empty():
		out = xf * centroid(spr, cols)
	else:
		var mean := sum / float(vis.size())
		# 2) 一层层往里剥，留最深的那一圈
		var core: Dictionary = vis
		for _i in _VIS_PEEL:
			var next := {}
			for k: Vector2i in core:
				if core.has(k + Vector2i(_VIS_STEP, 0)) and core.has(k - Vector2i(_VIS_STEP, 0)) 						and core.has(k + Vector2i(0, _VIS_STEP)) and core.has(k - Vector2i(0, _VIS_STEP)):
					next[k] = core[k]
			if next.is_empty():
				break
			core = next
		out = core.values()[0]
		var bd := out.distance_squared_to(mean)
		for v: Vector2 in core.values():
			var d := v.distance_squared_to(mean)
			if d < bd:
				bd = d
				out = v
	if _vis_cache.size() > 256:
		_vis_cache.clear()
	_vis_cache[key] = out
	return out


## 贴图的 alpha 遮罩，三只共用一份缓存。
static func mask(tex: Texture2D) -> BitMap:
	var key := tex.resource_path
	if _mask_cache.has(key):
		return _mask_cache[key]
	var bm: BitMap = null
	var img := tex.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()     # 导入是无损的（compress/mode=0），一般走不到这句
		bm = BitMap.new()
		bm.create_from_image_alpha(img, HIT_ALPHA)
	_mask_cache[key] = bm        # 失败也存 null，免得每次点击都重试一遍
	return bm
