extends Object

## agent 牛来 boss 战 —— **世界数据**：六个人格的随机地图、六只玩偶、最短路
##
## 用户令 2026-09-11（原话，别改字）：
##
##     「boss战就是夺舍与精神分裂」
##     「每一个小时地图都不一样 5:00的时候直接全部地图融合在一起变成一个6合1大地图」
##     「保安室是扭曲的代码空间 并且有2个门和中间一个空走廊」
##     「有些玩偶是需要控制其他玩偶来挡 有些是用门来防御」
##     「房间的图是完全随机生成 并且有10-12个房间」（2026-09-11 深夜改：「房间数量扩大到16-20」「并且长和宽至少有3」）
##     「到最后5点的房间布局是全部楼层的融合 数量是全部房间的总和」
##       （2026-09-11 深夜改：「改为5点之间每10秒变化50-55房间的地图 而不是全部合体 并且不显示p几字样」
##        「p几字样一直都不显示」—— 见下面「05:00 那张大图」）
##     「渲染40张房间图片」「如果不够就渲染更多」
##     「并且玩具会在监控里面显示全身」
##
## ## 精神分裂 = 六个人格 = 六张**随机**地图
##
## agent 的脑子里有 6 个人格，每个人格一张图。**每一局开打时现生成**（`generate()`），
## 一张 16 到 20 间屋，摆在 5x5 的格子上，**横竖都至少跨 3 格**（`MIN_SPAN`）：
##
##   1. 从一个随机格子开始，每次挑一个已有格子往随机方向长一格，长够数为止（形状全随机）；
##      跨度不够 3 格就重长（5x5 上长 16 间天然横竖都跨 4 格以上，这条是兜底，改大格子也不会长出细条）
##   2. 相邻两间之间的通路：先随机拼一棵生成树（**保证全连通**），
##      再按这张图自己摇出来的密度（0 ~ 0.5）补几条环路 —— 有的图是一条条死胡同，有的是密网
##   3. 三间出口屋：最左一列最低的那间接左门、最右一列最低的接右门、中间几列最低的接走廊
##      （出口屋都是自己那一列最低的，所以地图上往下连到口子的线不会穿过别的屋）
##   4. agent 核心的老家：离三个出口**最远**的那间（并列就随机挑）[假设]
##
## 同一局里一个人格的图不变（换回这个人格还是这张），**重开一局全部重新生成**。换人格 = 换图。
##
## ## 05:00 那张大图（2026-09-11 深夜用户令，替掉了原来的「六张拼成 3x2 的 6 合 1」）
##
## 第 7 个图位（下标 `BIG` = 6）：**50 ~ 55 间**，摆在 8x8 上，长法跟六张人格图一样（生成树 + 环路 + 三间出口屋
## + 核心在离出口最远那间）。5 点整换上它，之后**每 10 秒整张重新长一张**（`regen_big()`，节点号照旧是
## `BIG * STRIDE + i`，所以同一个间号在新图里照样成立 —— 换图时玩偶按间号搬家那条规矩不用改）。
## 原来的 3x2 拼图、跨图连线（fused_links / shard_cell）整套删了。
##
## ## 一间屋一张图
##
## 120 张图（6 个人格 x 20 间）是 Blender 渲的（`art/script/build_boss_room.py`），
## 第 k 号人格的第 i 间永远用 `2d/boss/rooms/p<k>_<i>.png`（`room_img()`）。
## **大图不另渲**：每长一张就从这 120 张里不重样地挑 50~55 张（`"img"`），点色跟着那张图原来的人格走（`room_hue()`）。
##
## ## 状态放在**脚本的静态变量**上
##
## 地图是这一局的状态，但界面三块（值班室 / 监控 / 抬头）和规则都在调这里的静态函数。
## 改成实例的话每一处 `W.xxx()` 都得多传一个参数；所以跟 `boss_fail.last` 一样放静态变量：
## `boss_fight._init_world()` 调一次 `generate(种子)`，之后大家读的都是同一份。
## 探针传固定种子，跑几次都一样。
##
## ## 值班室的三个口子
##
##     L  左门      R  右门      M  中间那条空走廊（**没有门**）
## 口子在图上也是节点（`AP_L / AP_R / AP_M`），编号跟房间错开，BFS 直接能算"到左门几步"。
##
## ## 六只玩偶分两类（用户令「有些用门防御 有些要用玩偶挡」）
##
##     DOOR  走门的：牛来（哪边近走哪边）/ 豹拉（只走左）/ 狼（只走右）—— 关门挡得住
##     MID   走走廊的：牛来妈 / 蛇 / 牛来爸 —— **门管不着**，只能派一只玩偶站到走廊里挡
##
## 分法照正片的老规矩。改 `TOYS[i].kind` 一个字就换。
## 监控里画**全身**（`body`，角色表那套 Blender 立绘 `2d/ui/os/cast/`）；地图上的小格子里还是头像（`face`）。

const SHARDS := 6
## 一张图几间屋（用户令「房间数量扩大到16-20」，原来 10-12）
const ROOMS_MIN := 16
const ROOMS_MAX := 20
## 一张图摆在 GRID x GRID 的格子上（4 -> 5：16 格装不下 20 间）
const GRID := 5
## 长出来的形状横竖都至少跨几格（用户令「并且长和宽至少有3」）
const MIN_SPAN := 3
## 05:00 那张大图：图位下标 / 间数 / 格子（见文件头「05:00 那张大图」）
const BIG := SHARDS
const BIG_MIN := 50
const BIG_MAX := 55
const BIG_GRID := 8
## 节点号步长：第 s 张图的第 i 间 = s * STRIDE + i。要 >= BIG_MAX（大图 55 间；原来 32 装不下），
## 且 (BIG + 1) * STRIDE < 口子号 1000
const STRIDE := 64
## 补环路的概率范围（每张图自己在这个范围里摇一个）
const LOOP_MIN := 0.0
const LOOP_MAX := 0.5
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## 值班室三个口子的节点号。**跟房间号（0..447）错开**，BFS 里当普通节点用（房间一多原来的 100..102 就撞上了）
const AP_L := 1000
const AP_R := 1001
const AP_M := 1002
const APPROACHES: Array[int] = [AP_L, AP_R, AP_M]

## 六个人格的点色。**跟 art/script/build_boss_room.py 的 HUES、gen_codespace_tex.py 的 p1..p6 同一组数**
const HUES: Array[Color] = [
	Color(0.910, 0.659, 0.361), Color(0.40, 0.70, 1.00), Color(0.816, 0.376, 0.290),
	Color(0.72, 0.52, 0.95), Color(0.95, 0.85, 0.35), Color(0.95, 0.45, 0.62),
]
const ROOM_IMG := "res://2d/boss/rooms/p%d_%02d.png"

enum Kind { DOOR, MID }

## 六只。`js` = `Global.S_JUMPSCARE` 里的 key；`spd` = agent 控制时的走路速度倍率（你控制的一律 1 秒一间）；
## `pref` = 走门的那几只往哪个口子去（牛来两边都行，挑近的）；
## `face` = 地图上的小头像；`body` = 监控里的全身像（角色表那套立绘，720x1200 透明底）。
const TOYS := [
	{"key": "niulai", "name": "CN_NIULAI", "face": "res://2d/ui/portrait/niulai.png",
			"body": "res://2d/ui/os/cast/niulai.png",
			"js": "niulai", "kind": Kind.DOOR, "pref": [AP_L, AP_R], "spd": 1.0},
	{"key": "cats", "name": "CN_LEOPARD", "face": "res://2d/ui/portrait/cats.png",
			"body": "res://2d/ui/os/cast/cats.png",
			"js": "cat", "kind": Kind.DOOR, "pref": [AP_L], "spd": 1.25},
	{"key": "wolf", "name": "CN_WOLF", "face": "res://2d/ui/portrait/wolf.png",
			"body": "res://2d/ui/os/cast/wolf.png",
			"js": "wolf", "kind": Kind.DOOR, "pref": [AP_R], "spd": 1.25},
	{"key": "mama", "name": "CN_LIULAI_MA", "face": "res://2d/ui/portrait/cow.png",
			"body": "res://2d/ui/os/cast/cow.png",
			"js": "mama", "kind": Kind.MID, "pref": [AP_M], "spd": 0.9},
	{"key": "snack", "name": "CN_SNAKE", "face": "res://2d/ui/portrait/snack.png",
			"body": "res://2d/ui/os/cast/snack.png",
			"js": "snake", "kind": Kind.MID, "pref": [AP_M], "spd": 1.1},
	{"key": "papa", "name": "CN_PAPA", "face": "res://2d/ui/portrait/papa.png",
			"body": "res://2d/ui/os/cast/papa.png",
			"js": "father", "kind": Kind.MID, "pref": [AP_M], "spd": 0.8},
]

## 这一局的七张图（0..5 六个人格 + `BIG` 那张 5 点的大图）。每张：
##   {"n": 间数, "pos": Array[Vector2i] 格子位置, "edges": [[i, j], ...], "adj": [[j, ...], ...],
##    "L": i, "R": i, "M": i, "boss": i}，大图另有 "img"（每间用哪张屋图）/ "src"（那张图原来是几号人格的）
## 房间下标按格子"从上到下、从左到右"排，屏幕上印的 "人格-间号" 就按这个顺序读。
static var maps: Array = []
static var gen_seed := 0
## 每生成一次 +1（大图每 10 秒重长一次也算）。界面拿它判断"图换了没有、要不要重排"
static var gen_id := 0


# ============================================================================
#  生成
# ============================================================================
static func generate(seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	maps.clear()
	for s in SHARDS:
		maps.append(_gen_one(rng, ROOMS_MIN, ROOMS_MAX, GRID))
	maps.append(_gen_big(rng))
	gen_seed = seed_v
	gen_id += 1


## 5 点那张大图整张重长一张（用户令「5点之间每10秒变化50-55房间的地图」）。六张人格图不动
static func regen_big(rng: RandomNumberGenerator) -> void:
	_ensure()
	maps[BIG] = _gen_big(rng)
	gen_id += 1


## 大图 = 一张大号的人格图 + 从 120 张屋图里不重样地挑 n 张
static func _gen_big(rng: RandomNumberGenerator) -> Dictionary:
	var m := _gen_one(rng, BIG_MIN, BIG_MAX, BIG_GRID)
	var pool: Array[int] = []
	for k in SHARDS * ROOMS_MAX:
		pool.append(k)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var img: Array[String] = []
	var src: Array[int] = []
	for i in int(m["n"]):
		var k := pool[i]
		img.append(ROOM_IMG % [int(k / ROOMS_MAX) + 1, k % ROOMS_MAX + 1])
		src.append(int(k / ROOMS_MAX))
	m["img"] = img
	m["src"] = src
	return m


## 一堆格子横竖各跨几格
static func _span(cells: Array[Vector2i]) -> Vector2i:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-1, -1)
	for c in cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return hi - lo + Vector2i.ONE


static func _ensure() -> void:
	if maps.size() != SHARDS + 1:
		generate(0)


## 长一张图：nmin..nmax 间摆在 grid x grid 上。六张人格图 16..20 / 5x5，5 点大图 50..55 / 8x8
static func _gen_one(rng: RandomNumberGenerator, nmin: int, nmax: int, grid: int) -> Dictionary:
	var n := rng.randi_range(nmin, nmax)
	# ---- 1. 长格子（横竖跨度不够 MIN_SPAN 就重长 —— 用户令「并且长和宽至少有3」）
	var taken := {}
	var cells: Array[Vector2i] = []
	for attempt in 64:
		taken.clear()
		cells.clear()
		var c0 := Vector2i(rng.randi_range(0, grid - 1), rng.randi_range(0, grid - 1))
		taken[c0] = true
		cells.append(c0)
		var guard := 0
		while cells.size() < n and guard < 20000:
			guard += 1
			var c: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
			var nc: Vector2i = c + DIRS[rng.randi_range(0, 3)]
			if nc.x < 0 or nc.y < 0 or nc.x >= grid or nc.y >= grid or taken.has(nc):
				continue
			taken[nc] = true
			cells.append(nc)
		var span := _span(cells)
		if span.x >= MIN_SPAN and span.y >= MIN_SPAN:
			break
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	var at := {}
	for i in cells.size():
		at[cells[i]] = i
	# ---- 2. 通路：随机生成树 + 按密度补环路
	var pairs: Array = []
	for i in cells.size():
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var nb: Vector2i = cells[i] + d
			if at.has(nb):
				pairs.append([i, int(at[nb])])
	for i in range(pairs.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Array = pairs[i]
		pairs[i] = pairs[j]
		pairs[j] = tmp
	var parent: Array[int] = []
	for i in cells.size():
		parent.append(i)
	var edges: Array = []
	var rest: Array = []
	for p: Array in pairs:
		var ra := _find(parent, int(p[0]))
		var rb := _find(parent, int(p[1]))
		if ra != rb:
			parent[ra] = rb
			edges.append(p)
		else:
			rest.append(p)
	var loop_p := rng.randf_range(LOOP_MIN, LOOP_MAX)
	for p: Array in rest:
		if rng.randf() < loop_p:
			edges.append(p)
	var adj: Array = []
	for i in cells.size():
		adj.append([])
	for e: Array in edges:
		(adj[int(e[0])] as Array).append(int(e[1]))
		(adj[int(e[1])] as Array).append(int(e[0]))
	# ---- 3. 三间出口屋
	var cmin := grid
	var cmax := -1
	for c: Vector2i in cells:
		cmin = mini(cmin, c.x)
		cmax = maxi(cmax, c.x)
	var l := _lowest(cells, cmin, cmin, -1.0)
	var r := _lowest(cells, cmax, cmax, -1.0)
	var m := _lowest(cells, cmin + 1, cmax - 1, (cmin + cmax) * 0.5)
	if m < 0 or m == l or m == r:
		# 理论上到不了（10 间摆不进 2 列），留一条兜底：挑任意一间别的
		for i in cells.size():
			if i != l and i != r:
				m = i
				break
	# ---- 4. 核心的老家：离三个出口最远
	var dist := _bfs_multi(adj, [l, r, m])
	var best := -1
	var cand: Array[int] = []
	for i in cells.size():
		if i == l or i == r or i == m:
			continue
		var d := int(dist[i])
		if d > best:
			best = d
			cand = [i]
		elif d == best:
			cand.append(i)
	var boss: int = cand[rng.randi_range(0, cand.size() - 1)]
	return {"n": cells.size(), "pos": cells, "edges": edges, "adj": adj,
			"L": l, "R": r, "M": m, "boss": boss, "loop": loop_p}


static func _find(parent: Array[int], x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


## 列号在 [x0, x1] 里、行号最大（最低）的那间。并列时挑离 `mid` 最近的（mid < 0 = 不挑，取第一个）
static func _lowest(cells: Array[Vector2i], x0: int, x1: int, mid: float) -> int:
	var best := -1
	for i in cells.size():
		var c := cells[i]
		if c.x < x0 or c.x > x1:
			continue
		if best < 0:
			best = i
			continue
		var b := cells[best]
		if c.y > b.y or (c.y == b.y and mid >= 0.0 and absf(c.x - mid) < absf(b.x - mid)):
			best = i
	return best


static func _bfs_multi(adj: Array, src: Array) -> Array[int]:
	var dist: Array[int] = []
	for i in adj.size():
		dist.append(1 << 20)
	var q: Array[int] = []
	for s in src:
		dist[int(s)] = 0
		q.append(int(s))
	var qi := 0
	while qi < q.size():
		var c := q[qi]
		qi += 1
		for nb in adj[c]:
			if dist[int(nb)] > dist[c] + 1:
				dist[int(nb)] = dist[c] + 1
				q.append(int(nb))
	return dist


# ============================================================================
#  编号
# ============================================================================
static func room_count(shard: int) -> int:
	_ensure()
	if shard < 0 or shard > BIG:
		return 0
	return int(maps[shard]["n"])


## 这张图摆在几 x 几的格子上
static func grid_size(shard: int) -> int:
	return BIG_GRID if shard == BIG else GRID


static func nid(shard: int, i: int) -> int:
	return shard * STRIDE + i


static func is_room(n: int) -> bool:
	if n < 0 or n >= (BIG + 1) * STRIDE:
		return false
	return n % STRIDE < room_count(int(n / STRIDE))


static func is_approach(n: int) -> bool:
	return n == AP_L or n == AP_R or n == AP_M


static func shard_of(n: int) -> int:
	return int(n / STRIDE) if is_room(n) else -1


static func idx_of(n: int) -> int:
	return n % STRIDE if is_room(n) else -1


## 屏幕上印的房间名："人格-间号"，都是数字，两种语言一样。5 点大图不属于哪个人格，只印间号
static func room_label(n: int) -> String:
	if not is_room(n):
		return ""
	if shard_of(n) == BIG:
		return "%d" % (idx_of(n) + 1)
	return "%d-%d" % [shard_of(n) + 1, idx_of(n) + 1]


## 只印间号（格子小的时候用）
static func room_short(n: int) -> String:
	return "%d" % (idx_of(n) + 1) if is_room(n) else ""


## 这间屋的渲染图。大图那几间用长图时挑好的（见 `_gen_big`）
static func room_img(n: int) -> String:
	if not is_room(n):
		return ""
	if shard_of(n) == BIG:
		return String((maps[BIG]["img"] as Array)[idx_of(n)])
	return ROOM_IMG % [shard_of(n) + 1, idx_of(n) + 1]


## 这间屋的点色：人格图 = 那个人格的色；大图 = 那张屋图原来那个人格的色（图和色对得上）
static func room_hue(n: int) -> Color:
	if not is_room(n):
		return HUES[0]
	if shard_of(n) == BIG:
		return HUES[int((maps[BIG]["src"] as Array)[idx_of(n)])]
	return HUES[shard_of(n)]


static func exit_room(shard: int, ap: int) -> int:
	_ensure()
	var m: Dictionary = maps[shard]
	match ap:
		AP_L: return nid(shard, int(m["L"]))
		AP_R: return nid(shard, int(m["R"]))
		AP_M: return nid(shard, int(m["M"]))
	return -1


## 这间屋接的是哪个口子（-1 = 不是出口屋）
static func approach_of(n: int) -> int:
	if not is_room(n):
		return -1
	var s := shard_of(n)
	for ap in APPROACHES:
		if exit_room(s, ap) == n:
			return ap
	return -1


static func boss_home(shard: int) -> int:
	_ensure()
	return nid(shard, int(maps[shard]["boss"]))


static func persona_hue(shard: int) -> Color:
	return HUES[clampi(shard, 0, SHARDS - 1)]


## 口子的 i18n key
static func ap_key(ap: int) -> String:
	match ap:
		AP_L: return "BOSS_DOOR_L"
		AP_R: return "BOSS_DOOR_R"
		AP_M: return "BOSS_MID"
	return ""


## 换图时，一间屋在新图里对应哪间：同一个间号；新图间数少就绕回来。
## **按节点号算、不先问 is_room**：大图每 10 秒重长，上一张的 54 号在新图（50 间）里已经不算房间了，
## 但它照样得搬 —— 所以只要落在房间号段里（不是口子）就按 `n % STRIDE` 搬
static func same_slot(n: int, shard: int) -> int:
	if n < 0 or n >= (BIG + 1) * STRIDE or room_count(shard) <= 0:
		return n
	return nid(shard, (n % STRIDE) % room_count(shard))


## 开局摆玩偶：挑 k 间**不重样**的屋，避开三间出口屋和核心那间（出口屋一开局就站人 = 几秒就敲门）。
## 不够 k 间（到不了：10 - 4 = 6）才往出口屋里放。
static func pick_spawn(shard: int, k: int, rng: RandomNumberGenerator) -> Array[int]:
	var avoid := [exit_room(shard, AP_L), exit_room(shard, AP_R), exit_room(shard, AP_M), boss_home(shard)]
	var pool: Array[int] = []
	var spare: Array[int] = []
	for i in room_count(shard):
		var n := nid(shard, i)
		if avoid.has(n):
			spare.append(n)
		else:
			pool.append(n)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var out: Array[int] = []
	for n in pool:
		if out.size() < k:
			out.append(n)
	for n in spare:
		if out.size() < k:
			out.append(n)
	while out.size() < k:
		out.append(pool[0] if not pool.is_empty() else nid(shard, 0))
	return out


# ============================================================================
#  几何（给地图画）
# ============================================================================
static func room_pos(n: int) -> Vector2i:
	_ensure()
	return (maps[shard_of(n)]["pos"] as Array)[idx_of(n)]


# ============================================================================
#  图
# ============================================================================
## 现在活着的是哪张图：平时是当家的那个人格，5 点之后（fused）是那张大图
static func active_shards(fused: bool, shard: int) -> Array[int]:
	var out: Array[int] = []
	out.append(BIG if fused else shard)
	return out


static func active_rooms(fused: bool, shard: int) -> Array[int]:
	var out: Array[int] = []
	for s in active_shards(fused, shard):
		for i in room_count(s):
			out.append(nid(s, i))
	return out


static func neighbors(n: int, fused: bool, shard: int) -> Array[int]:
	var out: Array[int] = []
	if is_approach(n):
		for s in active_shards(fused, shard):
			out.append(exit_room(s, n))
		return out
	if not is_room(n):
		return out
	var s := shard_of(n)
	if s != (BIG if fused else shard):
		return out                      # 不活的那张图里没有路
	for j in (maps[s]["adj"] as Array)[idx_of(n)]:
		out.append(nid(s, int(j)))
	var ap := approach_of(n)
	if ap >= 0:
		out.append(ap)
	return out


## 最短路（BFS）。返回 [from, ..., to]；不通返回 []。from == to 返回 [from]。
static func path(from: int, to: int, fused: bool, shard: int) -> Array[int]:
	var out: Array[int] = []
	if from == to:
		out.append(from)
		return out
	var prev := {from: -1}
	var queue: Array[int] = [from]
	var qi := 0
	while qi < queue.size():
		var cur := queue[qi]
		qi += 1
		for nb in neighbors(cur, fused, shard):
			if prev.has(nb):
				continue
			prev[nb] = cur
			if nb == to:
				var k := to
				while k != -1:
					out.push_front(k)
					k = int(prev[k])
				return out
			queue.append(nb)
	return out
