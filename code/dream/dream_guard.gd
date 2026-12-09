extends Node

## 挂在 `floor_scene/f5/dream_you_are_niulai_ma.tscn` 的 `guard` 上 ——
## **梦里那个保安**，以及他带来的两块界面
##
## 用户令 2026-09-06（原话）：
##   「保安会每 5*rand(1,2) 秒 然后以 3*(rand(1,2)) 秒的速度随机看非保安室
##     非管道的监控 3-5 次」
##   「玩家视角右下角添加一个链表 这个链表可以预测保安 5 步以内的监控查看房间」
##   「在中间上面的位置添加暴露值进度条 如果玩家在保安查看的房间 那么每 0.05 秒
##     加 1 加到 100 就输」
##   「暴露值进度条使用和地图一样出场特效 并且地图开始移动就进场」
##   「链表也是可移动 但是不可放大」
##   「**全部保安操作只能在一个文件**」
##   「右下角图表换成信号 … 如果玩具在管道里面 信号会越来越差 … 屏幕会逐渐
##     出现监控的花屏」「信号没了也直接失败」
##
## 最后那条是硬要求，所以这一个文件里装了三样东西：
##
##   1. **保安本人** —— 计时、摇机位、维护一条预排好的队列
##   2. **右下角那条链表** —— 把队列画出来，能拖，不能缩放
##   3. **正上方那条暴露值** —— 涨、满了叫醒玩家
##
## **两条死法**，走同一条 `dream_floor.force_wake(reason)`：
##   暴露值满 100  -> "caught"  被他看见了
##   信号掉到 0    -> "lost"    在管子里跟外面断了
## 对 5F 都是一样的结果（什么都不发生、没钱），分开报只为日志和以后好加分支。
##
## 三样本来该拆三个脚本，这里不拆。跨文件的地方只剩两处**钩子**，都不是
## 保安的逻辑：`dream_map.intro_moved`（图开始飞了）和
## `dream_floor.force_wake("caught")`（把人叫醒）。
##
## ## 为什么保安的下一步是**预先摇好的**
##
## 链表要「预测 5 步以内」，那 5 步就必须**已经存在**。所以保安不是到点了
## 才随机 —— 他手里始终攥着一条排好的队（`_queue`），到点从队头取一个去看，
## 队尾随时补满。玩家看到的预测因此是**真的**，不是猜的：他现在读到的
## 就是保安待会儿真的会看的那几间。
##
## 这条也让玩法立得住：知道他五步之内不会看 07，你才敢从 07 绕过去。
## 摇出来当场就用的话，链表只能是装饰。

# ================================================================ 保安
## 他的节奏是**一轮一轮的**，不是一眼一眼的（用户令 2026-09-06 二次细化）：
##
##     歇 5~10 秒  ->  连着翻 3~5 个机位、每个看 3~6 秒  ->  再歇 5~10 秒
##
## 所以一轮下来他要盯着监控 9~30 秒，中间**不喘气**；歇的那 5~10 秒才是
## 玩家真正能动的窗口。这比"看一眼歇一会儿"紧张得多：你得数着他还剩几格。
## 链表正好把"还剩几格"直接写出来（见文件头）。
##
## 歇多久（秒）。用户给的是 `5 * rand(1, 2)` —— 5~10 秒。
const GAP_BASE := 5.0
## 一个机位看多久（秒）。用户给的是 `3 * rand(1, 2)` —— 3~6 秒。
const HOLD_BASE := 3.0
## 一轮翻几个（用户令：3-5 次）。
const BURST_MIN := 3
const BURST_MAX := 5

## ---- 一轮的最后**必查左右门**（用户令 2026-09-06）----
##
## 原话：「保安必会每 3-5 个随机监控查看后看左右门」。
## 所以一轮是：3~5 个随机机位 -> 西门 -> 东门 -> 歇。
##
## 门不是机位，用两个哨兵值表示；要问"这对应哪间屋"走 `DOOR_ROOM`
## （西门口 = 07 西楼梯厅、东门口 = 09 东楼梯厅，那是玩家能站的地方）。
const DOOR_W := "door_w"
const DOOR_E := "door_e"
const DOOR_ROOM := {
	DOOR_W: "cam07_west_corner",
	DOOR_E: "cam09_east_corner",
}
## 查门的顺序。**先西后东**，固定 —— 随机的话预测那条链表就没法写死。
const DOOR_ORDER: Array[String] = [DOOR_W, DOOR_E]

## ---- 保安室的电力（用户令 2026-09-06：「耗电逻辑使用和值班室一样逻辑」）----
##
## 抄 `code/global.gd` 的 `power_reduce()` / `power_used`：
##     每 0.01 秒掉 `usage / 360`，usage = 开着的项的权重和
##     看监控算 1 格，**每扇关着的门算 2 格**
## 360 是 `power_lv` 1 级那一档 —— 这是**他**的值班室，不吃玩家的升级。
##
## 玩法就长在这上面（用户令：「目的是将保安室的电力耗完后 保安不能看监控
## 关门了」）：他关一扇门要烧两倍的电，所以**你站到门口把他骗来关门**，
## 就是在替自己拆他的电。断了电他既看不了监控（暴露值不再涨）也关不了门
## （值班室随便进）。
##
## 一直只看监控的话 100 / (1/360) * 0.01 = 360 秒；骗他关一扇门就掉到 120 秒。
## 嫌长就调 PWR_DIV，别去动权重（那两个数是跟 B1 那一套对齐的）。
const PWR_TICK := 0.01
const PWR_DIV := 360.0
const PWR_W_CAM := 1
const PWR_W_DOOR := 2

## ---- 躲管子里暴露值会退（用户令 2026-09-06）----
## 「躲管道里面会以 0.05 秒速度 -1 暴露值」。跟涨是同一个速率，所以
## "被看 1 秒 = 躲管子 1 秒"，账很好算。
## 注意管子同时在掉信号（10 秒断线就输）—— 管子是**拿情报换安全**，不是免费的。
## ---- 每间屋各自有一条暴露值（用户令 2026-09-06）----
##
##     「每个房间都有暴露值这个东西 玩家呆在某个房间的时候每 0.05 秒会 +1
##       加到 100 就在链表头添加这个房间的监控查看任务」
##
## 这条**替掉了**上一版的「站满 5 秒他就直接看过来」。差别不在数字上
## （0.05 x 100 还是 5 秒），在**账记在谁头上**：
##
##   上一版：计时器记在**玩家**身上，换一间屋就归零。
##           于是"在两扇门之间来回倒"是免费的 —— 每次挪窝都把账擦干净。
##   这一版：账记在**每间屋**身上，而且**离开也不清**。
##           来回倒只是把两间屋的账各攒一半，攒满了照样有人上门。
##
## 所以这一梦从"别在一个地方站太久"变成了**"你在这栋楼里留下的痕迹会累积"**——
## 走廊来回蹭一夜，那条走廊迟早会烧到 100。真正的解法是**换着地方走**，
## 而不是在两点之间刷。
##
## 满了之后是**往链表头插一条查看任务**，不是立刻看过来 ——
## 玩家在右下角先看见它跳到第一位，还有一小段时间挪窝。
## 这一版比上一版仁慈，但躲不掉：预告过的那一步他一定会去。
##
## 三种地方不记账：管子里和值班室（没有摄像头，他想看也看不见），
## 以及断电之后（全部监控瘫痪）。
const ROOM_TICK := 0.05
const ROOM_MAX := 100.0

const EXPOSE_DROP_TICK := 0.05
const EXPOSE_DROP := 1.0
## 队列里始终排着几步。**必须 >= 链表要显示的条数**，不然链表读到一半没了。
const QUEUE_N := 8
## 链表显示几步（用户令：5 步以内）。
const SHOW_N := 5
## **最近这几间不许再摇到**。给 1 是不够的：那只挡住"AA"，挡不住"ABABA" ——
## 实测出过 `储藏室 / 后台 / 储藏室 / 东走廊 / 储藏室 / 东走廊` 这种，
## 六格里三个储藏室，读起来就是坏了。3 之后链表上那五格基本都是不同的屋，
## 而池子有 11 间，躲 3 个还剩 8 个可摇，摇得到。
const NO_REPEAT := 3

# ================================================================ 暴露值
## 玩家跟保安在同一间屋时，每隔这么久涨 1（用户令：0.05 秒）。
const EXPOSE_TICK := 0.05
## 涨到这个数就输（用户令：100）。
##
## 合起来是 **5 秒**：被他盯着的时候，你只有五秒。而他一次要看 3~6 秒 ——
## 所以"被逮着不动"几乎必死，这条是逼玩家走的。
const EXPOSE_MAX := 100.0
## **不回落**。用户只说了"加"，没说减 —— 所以这一梦里暴露值是一条
## 只涨不退的预算：整局加起来只经得住五秒被看。
## （要改成会回落的话，在 `_tick_expose` 里加一句就行，别去动别处。）

# ================================================================ 界面：共用
const C_DIM := Color(0.360, 0.706, 0.647, 0.95)
const C_HOT := Color(0.776, 1.0, 0.941, 1.0)
const C_NOW := Color(0.910, 0.659, 0.361, 1.0)      ## 正在看：琥珀（同门牌）
const C_NEXT := Color(0.502, 0.941, 0.847, 1.0)     ## 待会儿要看：青
const C_WARN := Color(0.816, 0.376, 0.290, 1.0)     ## 危险：锈红（同值班室）
const C_PANEL := Color(0.04, 0.09, 0.10, 0.62)

## 登场三拍。**跟 `dream_map` 的 INTRO_* 一个数**（用户令：「使用和地图一样
## 出场特效」）。抄一份过来是有意的：地图那三个常量是地图自己的表现参数，
## 这两块是保安的 —— 以后要单独调其中一边时，不该被另一边绑住。
## 2026-09-06 用户令，前后四条叠起来：
##   「全部图标载入后**不再有停顿然后移动**」-> 停顿归零
##   「整体速度提升一倍」                     -> 两拍各砍一半
##   「**ui 原始大小几乎覆盖全屏**」          -> 亮相时铺满屏幕再收
##   「**0.3 秒走完缩放 + 移动**」            -> 第二拍钉死 0.30
##
## **亮相时铺满屏幕**：这几块不是"角落里冒出来的控件"，是**她的仪表一件件
## 接上电**。先怼到你脸上、再收进各自的角落 —— 收之前那一下把"这块是什么"
## 交代清楚了，之后它缩到角上你也认得。
const INTRO_FILL := 0.92        ## 铺到视口的百分之多少（留点边，别顶出屏幕）
## **没有"先涨大"那一拍了**（用户令 2026-09-06：「移动前的停顿完全取消」）——
## 起手就在铺满那一档上，第 0 帧开始收。这两个常量留着只是为了说明它们没了。
const INTRO_IN := 0.0
const INTRO_HOLD := 0.0
const INTRO_FLY := 0.30         ## **缩放 + 移动一起，0.3 秒走完**（用户令）
## **暴露值和信号不许一起出现**（用户令 2026-09-06）：暴露值先进，
## 等它开始往上飞、正中空出来了，信号那块才从正中冒头。
## 两块同时在正中淡入的话会叠在一起，读作"这儿有个东西糊了"。
## 隔多久上下一块 —— **0.2 秒**（用户令 2026-09-06：「应该是一个组件过 0.2 秒
## 后加载下一个」）。
##
## 一块的动作是 0.3 秒，所以 0.2 的间隔让它们**首尾搭一点**：前一块还在往角落
## 收的最后三分之一，后一块已经在正中铺开了。整串 0.2 秒一个节拍地咔咔咔落位，
## 既不像四块一起炸开（糊成一片），也不像排队（等得慌）。
##
## **地图算第一块**：它在自己开始移动那一瞬发 `intro_moved`，这边收到之后
## 先等一个 0.2 再上第一块，所以四块的间隔是齐的。
const INTRO_STAGGER := 0.20

# ================================================================ 界面：链表
## 右下角离边多远。
const LIST_PAD := Vector2(56.0, 56.0)
const LIST_W := 480.0           ## 标题那行中文放得下才行（26 号 CJK 一个字约 45 px）
const LIST_ROW := 62.0
const LIST_HEAD := 54.0         ## 标题那一行多高
const LIST_GRIP := 48.0         ## 左上角抓手多大（同地图）
const LIST_GRIP_PAD := 7.0
const C_GRIP := Color(0.498, 0.839, 0.776, 1.0)
const C_GRIP_ON := Color(0.914, 0.631, 0.231, 1.0)

# ================================================================ 信号
## 用户令 2026-09-06：「右下角图表换成信号 并且如果玩具在管道里面 信号会越来越差
## 并且屏幕会逐渐出现监控的花屏」「5 格子信号 png 图标 每 0.05 秒 -1%
## 并且一个信号 = 20% 然后 1 格变红 3 格变黄」。
##
## 右下角那块从此是一台**接收机**：它接的是保安那边的监控切换信号，
## 所以才读得出他接下来要看哪几间。信号好 -> 五步都读得到；
## 信号差 -> 从**最远的那一步**开始一格一格丢，最后连"他现在在看哪儿"都没了。
##
## **钻管子就掉信号**：管子是铁皮盒子，还埋在吊顶里。
## 这一条把风管从"稳赚"变成一个**真的取舍** —— 之前钻管子只有好处
## （躲开保安的监控），现在你得拿情报去换：钻得越久，越不知道他在哪儿。
##
## 屏幕上的花屏用的就是值班室监控那四张雪花图（`2d/fx/static/heavy_*`）——
## 同一栋楼里"信号坏了"该长一个样。
## 多久掉一次（秒）。**0.10 不是 0.05**：用户先给的是「每 0.05 秒 -1%」
## （5 秒掉光），试过之后改口「改为 10 秒」（2026-09-06）。
## 改的是**间隔**不是步长 —— 一次掉整整 1 个百分点，百分比读数就还是整数在跳；
## 改成每 0.05 秒 -0.5% 的话读数会出现半格，看着像坏了。
const SIG_TICK := 0.10
const SIG_STEP := 1.0           ## 一次掉多少（百分点）—— 合起来 10 秒掉光
## 出了管子怎么回（用户令 2026-09-06：「出去后信号是慢慢恢复(0.01 秒 +1)」）。
## 每 0.01 秒 +1 个百分点 = **1 秒回满**。
##
## **一跳一跳地回，不是瞬间满**：瞬间满读作"刚才那段没发生过"；
## 一秒钟里眼看着五格一格一格亮回来，才读得出"信号在重新接上"。
## 回得比掉得快（1 秒 vs 10 秒）是有意的：钻管子的代价该是"钻着的时候瞎"，
## 不是"出来之后还瞎半天"。
const SIG_RISE_TICK := 0.01
const SIG_RISE_STEP := 1.0

## ---- 0 信号 = 直接全白（用户令 2026-09-06）----
##
## 信号越接近 0，**整屏越往白里烧**，到 0 那一下是纯白。
## 花屏是"画面在坏"，全白是"画面没了" —— 两件事，所以是两层，不是把雪花调亮。
##
## 白从这个残量开始起（信号 18% 起烧，也就是断线前最后 1.8 秒）——
## 早了整局都白花花的，晚了就成了没有预告的一刀。
const WHITE_FROM := 0.18
const SIG_PER_BAR := 20.0       ## 一格 = 20%（用户令）
const SIG_BARS := 5
## 剩几格变色（用户令：1 格变红，3 格变黄）。
const SIG_RED_AT := 1
const SIG_YELLOW_AT := 3
const C_SIG := Color(0.502, 0.941, 0.847, 1.0)      ## 4~5 格：青
const C_SIG_MID := Color(0.960, 0.780, 0.310, 1.0)  ## 2~3 格：黄
const C_SIG_LOW := Color(0.902, 0.310, 0.255, 1.0)  ## 0~1 格：红
const T_SIG_ON := preload("res://2d/dream/hud/sig_on.png")
const T_SIG_OFF := preload("res://2d/dream/hud/sig_off.png")
const SIG_ICON_K := 0.62        ## 图标缩到多大（原图 120x64）

const SNOW_MAX := 0.55          ## 花屏最浓时的透明度
const SNOW_FPS := 12.0          ## 雪花换帧速度
const SNOW_FRAMES: Array[Texture2D] = [
	preload("res://2d/fx/static/heavy_00.png"),
	preload("res://2d/fx/static/heavy_01.png"),
	preload("res://2d/fx/static/heavy_02.png"),
	preload("res://2d/fx/static/heavy_03.png"),
]

# ================================================================ 界面：地图上那个监控图案
## 用户令 2026-09-06：「地图会有一个监控图案代表保安在看的位置
## (并且如果没有监控图表会变暗)」。
##
## **画在地图自己的坐标系里**（一个挂在地图底下的 Node2D，`draw` 信号接到
## 这个文件的 `_draw_eye`）——这样它跟着地图一起拖、一起缩放，永远钉在那间屋上，
## 而**代码仍然一行都没进 `dream_map.gd`**（用户令：全部保安操作只能在一个文件）。
##
## **他没在看的时候图案不消失，只是暗下去**：留在最后看过的那间屋上。
## 消失的话玩家会以为"他不在了"；暗着才读作"他刚看过这儿，现在歇着"，
## 而那正是你该动的那几秒。
## **给够大**：这张图默认缩到 0.42，26 个地图像素落到屏幕上只有 11 px ——
## 那个尺寸下"摄像头"和"一个点"是分不开的（memory/props-must-be-recognizable）。
const EYE_R := 52.0             ## 图案多大（地图像素）
const EYE_UP := 34.0            ## 往屋心上方挪多少。
								## 别压住"你在这"那颗点和视锥，但也别挪到墙外面去 ——
								## 最小的那几间屋（05/10）在图上才 136 px 高，半高 68。
const EYE_PULSE := 1.1          ## 亮着时的呼吸周期（秒）
## **用锈红不用琥珀。** 图上琥珀已经是"你在这 + 你的视锥 + 管道"那一整套，
## 保安的摄像头再用琥珀，同处一屋时两个扇形会糊成一片。
## 锈红在这张图上一直是"别过去 / 危险"（值班室那一格、暴露值满格），
## 保安正好归这一类。
const C_EYE := Color(0.902, 0.310, 0.255, 1.0)       ## 正在看：锈红
const C_EYE_OFF := Color(0.560, 0.330, 0.310, 0.45)  ## 没在看：暗一档的锈红

# ================================================================ 界面：中下那个感叹号
## 用户令 2026-09-06：「如果保安在看着玩家 玩家中下会出现感叹号」。
##
## 借 `2d/dream/hud/warn_tri.png` —— 那张图本来就是给 HUD 画警示三角的，
## 2026-09-06 早些时候按用户令从顶上撤了下来（见 `dream_hud.gd`）。
## 现在它回来，而且这次**有真正的触发条件**：只在他正盯着你这间屋时亮。
##
## **摆中下不摆正中**：正中是准星的地盘，压上去两样都读不清。
## 中下这一块本来是空的，而且视线扫过画面时一定会经过。
const BANG_Y := 0.70            ## 落在画面高度的百分之多少
const BANG_K := 1.35            ## 贴图放多大
const BANG_BLINK := 0.42        ## 闪一次多久（秒）
const C_BANG := Color(1.20, 0.42, 0.32, 1.0)   ## 锈红，过曝给 —— 滤镜会砍红
const T_BANG := preload("res://2d/dream/hud/warn_tri.png")
## ---- 闪的同时"滴"一声（用户令 2026-09-06：「闪警告的时候 使用 warning.ogg」）----
##
## 跟 `code/left_screen_display.gd` 那块警告灯是**同一个音、同一套打法**：
## warning.ogg 只有 0.168 s，正好塞进感叹号亮着的那 0.23 s 里
## （`BANG_BLINK` 0.42 x 0.55），灭的那 0.19 s 是静的 —— 听感就是
## 「滴、滴、滴」，2.4 Hz。
##
## **为什么非要有声音**：这一屏眼睛正忙着看右下角的预测和左上角的地图，
## 中下那个感叹号偏偏在视野正中偏下 —— 最容易被跳过的位置。而它说的是
## 「你现在正在挨暴露值」，5 秒就满 100。这条消息不能只走眼睛。
##
## 音量压到 -4 dB：他一次盯 3~6 秒 = 8~14 声，原音量会把这一梦的底噪全盖掉。
const S_WARN := preload("res://audio/sfx/warning.ogg")
const WARN_DB := -4.0

# ================================================================ 界面：保安室电力
## 用户令 2026-09-06：「左下角添加保安室电力」。
##
## 三样东西：一条电量、一排耗电格（跟 B1 那块左屏同一个读法）、两扇门的状态。
## **门的状态必须写出来**（用户令：「玩具是知道保安关那个门」）——
## 关着的那扇门你走不进去，不写的话玩家只会觉得"点了没反应"。
##
## 摆**正下方居中，宽度跟水平仪一样**（用户令 2026-09-06：「保安室电力图标块
## 放中间下面 并且和水平仪一样长」）。
##
## 压在那条航向带**正上方**、跟它对齐成一摞：这两条本来就是一类东西 ——
## 一条读"我朝哪儿"，一条读"他还剩多少电"，都是横贯画面的仪表。
## 摆左下角那一版跟表盘、电平条挤在一列，读起来是"又一个小读数"，
## 而这块是这一梦的**主时钟**，值得占满一条。
##
## **1400 必须跟 `dream_hud.HZ_W` 一个数。** 那是另一个文件的常量，
## 这儿抄一份是因为保安的东西只能待在一个文件里（用户令）——
## 改了那边记得回来改这边，不然两条会错开一截，那种不齐很显眼。
const PWR_W := 1400.0
const PWR_SIZE := Vector2(PWR_W, 132.0)
## 面板**下沿**离画面底边多远。
##
## 用户令 2026-09-06：「保安电力显示应该在**水平仪下面**，并且确保水平仪
## 左右倾斜不会覆盖电力 ui」。所以从带子上方挪到了带子下方。
##
## 26 是这么来的：面板高 132，顶就在底边上方 158。航向带那边配合把中线
## 从 168 抬到了 **300**（见 `dream_hud.HZ_BOTTOM`）—— 它滚到最大 5 度时
## 两头最低落在中线下方 87 px，也就是底边上方 213，跟面板顶还差 55 px。
## **改这个数之前先去看 `dream_hud.HZ_BOTTOM` 那段注释。**
const PWR_BOTTOM := 26.0
const PWR_BAR_H := 26.0
const C_PWR := Color(0.502, 0.941, 0.847, 1.0)
const C_PWR_LOW := Color(0.960, 0.780, 0.310, 1.0)   ## 剩不到三成：黄
const C_PWR_OUT := Color(0.902, 0.310, 0.255, 1.0)   ## 断了：红
const C_DOOR_SHUT := Color(0.902, 0.310, 0.255, 1.0)
const C_DOOR_OPEN := Color(0.360, 0.706, 0.647, 0.75)

# ================================================================ 界面：暴露值
const BAR_W := 760.0
const BAR_H := 34.0
const BAR_TOP := 92.0           ## 离画面上沿多远
const BAR_LABEL := 30           ## 字号（走 I18n.ui_font_size）
## 那行字占多高。**给够** —— 中文那档字号大，给 44 的话字的下缘会压在框线上。
const BAR_GAP := 56.0

@onready var dream: Node = get_tree().get_first_node_in_group("dream_floor")

## 保安接下来要看的那几间（队头是下一个）。**预先摇好**，见文件头。
var _queue: Array[String] = []
## 现在正在看哪一间（空串 = 这一阵没在看）。
var _watching := ""
var _hold_left := 0.0           ## 这一眼还剩多久
var _gap_left := 0.0            ## 离下一轮还有多久
## 这一轮还剩几个没翻。0 = 机位翻完了，接下来查门。
var _burst_left := 0
## 这一轮还剩哪几扇门没查（`DOOR_W` / `DOOR_E`）。
var _door_todo: Array[String] = []
## 两扇门现在关着没有。
var _door_shut := {DOOR_W: false, DOOR_E: false}
## 保安室还剩多少电（0~100）。
var _pwr := 100.0
var _pwr_t := 0.0
## 电断了。断了之后他既不看监控也关不了门 —— 这一梦从这一刻起是**你的**。
var _blind := false
var _drop_t := 0.0              ## 管子里退暴露值的累加器
## 每间屋攒了多少（rid -> 0..100）。见 ROOM_TICK 那段。
var _room_heat := {}
var _room_t := 0.0              ## 攒够 ROOM_TICK 就给当前这屋 +1
## 被某间屋"叫"出来的插队任务，**排在预测链表最前面**。
var _jump: Array[String] = []
var _pwr_panel: Control        ## 左下角那块保安室电力
var _pwr_title: Label
var _pwr_doors: Label
var _expose := 0.0
var _expose_t := 0.0            ## 攒够 EXPOSE_TICK 就 +1
var _over := false
## 保安**从两块界面进场那一刻**才开始上班。入场那四拍（黑 -> 白 -> 烧白）
## 里玩家还没拿到控制权，那时候就开始算暴露值等于开局白挨一刀。
var _live := false

## 三块界面**全部飞到位**了。给「怎么玩」那块面板接力用
## （`code/dream/dream_help.gd`，用户令 2026-09-06：「等 ui 加载完再显示」）。
##
## **必须由这儿发，不能让那边自己数秒** —— 这一串的时长是
## `INTRO_STAGGER` x 3 + `INTRO_FLY`，全是这个文件的常量，
## 在别处抄一份，改一处就会错位（同 `dream_floor.entry_done` 的理由）。
signal intro_done

var _rng := RandomNumberGenerator.new()

## ---- 界面节点（全是代码建的，场景里一个都没有）----
var _list: Control              ## 右下角那条链表（整块，能拖）
var _list_grip: Control
var _list_rows: Array[Label] = []
var _list_head: Label
var _bar: Control               ## 正上方那条暴露值
var _bar_fill: ColorRect
var _bar_label: Label
var _bar_home := Vector2.ZERO
var _list_drag := false
var _list_hover := false
var _list_anchor := Vector2.ZERO
var _eye: Node2D               ## 地图上那个监控图案（挂在地图底下）
var _bang: TextureRect         ## 中下那个感叹号
var _bang_lit := false          ## 上一帧感叹号是不是"亮"的一半（滴一声的触发沿）
var _warn_sfx: AudioStreamPlayer
## 他最后看过的那间屋。没在看的时候图案就暗着停在这儿（见 EYE_R 那段）。
var _last_watch := ""
## 信号 0~100。100 = 五格全满、五步全读得到；0 = 什么都读不到 + 满屏花。
var _sig := 100.0
var _sig_t := 0.0               ## 攒够 SIG_TICK 就 -SIG_STEP
var _snow: TextureRect          ## 满屏花屏
var _snow_t := 0.0
var _white: ColorRect          ## 0 信号那一下的全白
var _sig_off: TextureRect       ## 信号图标：五个空框（底）
var _sig_clip: Control          ## 会裁剪的容器，露出前 N 格
var _sig_on: TextureRect        ## 五根实心（面）
## 上一次刷新链表时的可读格数。变了才重排文字（tr() 不便宜）。
var _rows_seen := -1


func _ready() -> void:
	_rng.randomize()
	if dream == null:
		dream = get_tree().get_first_node_in_group("dream_floor")
	_build_list()
	_build_bar()
	_build_eye()
	_build_bang()
	_build_snow()
	_build_pwr()
	_update_sig_icon()
	I18n.locale_changed.connect(_on_locale)
	# 队列先排满，链表一进场就有东西可读。
	_fill_queue()
	_plan_round()
	_gap_left = _roll_gap()
	# **等地图开始飞才进场**（用户令）。地图那边在 `_intro()` 里发这个信号。
	var m := _find_map()
	if m != null and m.has_signal(&"intro_moved"):
		m.connect(&"intro_moved", Callable(self, "_intro"))
	else:
		# 没有地图（单独打开这个场景调试）就别把两块界面弄丢了
		push_warning("dream_guard: 没找到地图的 intro_moved，两块界面直接进场")
		_intro()
	_refresh_list()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 找那张平面图。**认能力不认路径**：它挂在自己那一层 CanvasLayer 底下，
## 而且以后还可能搬家（5F 那张就因为要盖住门按钮搬过一次）。
func _find_map() -> Node:
	if dream == null:
		return null
	for c: Node in dream.find_children("*", "Sprite2D", true, false):
		if c.has_signal(&"intro_moved"):
			return c
	return null


# ================================================================ 保安的活
## 这一梦里保安**会看**的那些机位。
##
## 用户令：「非保安室非管道」。所以两样都排掉：
##   · 值班室（`is_target`）—— 他人就在里面，不用拿监控看自己
##   · 全部风管（`is_vent`）—— 管子里没装摄像头（那 4 路是给玩家的平板用的，
##     梦里这一层他看的是"房间"）
## 剩下的正好是 11 间屋。
func _pool() -> Array[String]:
	var out: Array[String] = []
	if dream == null:
		return out
	for rid_any in (dream.call("order") as Array):
		var rid := String(rid_any)
		if bool(dream.call("is_target", rid)) or bool(dream.call("is_vent", rid)):
			continue
		out.append(rid)
	return out


## 把队列补到 QUEUE_N 条。**不许跟前 NO_REPEAT 条重复**（见那条常量）。
func _fill_queue() -> void:
	var pool := _pool()
	if pool.is_empty():
		return
	while _queue.size() < QUEUE_N:
		var recent: Array[String] = []
		if not _watching.is_empty():
			recent.append(_watching)
		for i in mini(NO_REPEAT, _queue.size()):
			recent.append(_queue[_queue.size() - 1 - i])
		var pick := ""
		# 池子只有 11 间、最多躲 2 个，摇几次一定摇得到；给 24 次上限
		# 只是为了在池子被改小到 1 间时不死循环。
		for _t in 24:
			pick = pool[_rng.randi_range(0, pool.size() - 1)]
			if not recent.has(pick):
				break
		_queue.append(pick)


func _roll_gap() -> float:
	return GAP_BASE * _rng.randf_range(1.0, 2.0)


func _roll_hold() -> float:
	return HOLD_BASE * _rng.randf_range(1.0, 2.0)


func _process(delta: float) -> void:
	if not _live or _over or dream == null:
		return
	# **队列要在这儿补，不能只在 `_ready` 补一次。**
	# `_ready` 是**自底向上**跑的：这个节点比场景根 `DreamYouAreNiulaiMa`
	# 先 ready，那会儿 `dream.meta` 还是空字典，`_pool()` 一间屋都拿不到 ——
	# 表现是链表五格全是 "—"，一直空到他第一次看监控为止（实测过）。
	# **断了电就不补了**：队列是"他接下来要看哪几间"，全部监控瘫痪之后
	# 这件事已经不存在了。不挡的话 `_forecast()` 还能从旧队列里掏出五间屋来，
	# 右下角就会一边写着"断电了"一边继续预告 —— 那是自相矛盾。
	if not _blind and _queue.size() < QUEUE_N:
		var was := _queue.size()
		_fill_queue()
		if was == 0 and not _queue.is_empty():
			_refresh_list()
	# 过场那 0.84 秒里人在走路，不该被算暴露 —— 那时候他"在两间屋之间"。
	var walking: bool = bool(dream.call("is_walking"))
	# **顺序要紧**：先按你站哪儿定门的开关，再拿这一帧的门算电、算门锁 ——
	# 反过来的话"站上去"这一帧的两倍耗电会漏掉，门锁也慢一帧。
	_sync_doors()
	_tick_power(delta)
	_sync_lock()
	# **排在轮次前面**：站够 5 秒这一下是**插队**，它改的就是这一帧他在看哪儿
	# （见 STILL_SEC）。放到后面的话这一帧还会按旧的轮次走一步，慢一拍。
	_tick_room_heat(delta)
	if _blind:
		# 断电了：他既看不了监控也关不了门。这一梦从这一刻起是**你的**。
		if not _watching.is_empty():
			_watching = ""
			_refresh_list()
	elif _hold_left > 0.0:
		_hold_left -= delta
		if _hold_left <= 0.0:
			if not _jump.is_empty():
				_look()               # 有屋子把自己烧到 100 了，先去看那一间
			elif _burst_left > 0:
				_look()               # 机位还没翻完，**不喘气**，直接下一个
			elif not _door_todo.is_empty():
				_look_door(_door_todo.pop_front())   # 一轮的最后必查左右门
			else:
				_watching = ""        # 整轮做完了，歇 5~10 秒
				_gap_left = _roll_gap()
				_plan_round()         # **提前排好下一轮**，链表才预测得准
				_refresh_list()
	else:
		_gap_left -= delta
		if _gap_left <= 0.0:
			_look()
	if not walking:
		_tick_expose(delta)
	_tick_signal(delta)
	_update_bar()
	_update_eye()
	_update_bang(delta)
	_update_snow(delta)
	_update_pwr()


## 翻一个机位。从队头取，队尾补满 —— 所以链表上那条永远是真的。
##
## 一轮里每翻一个 `_burst_left` 减一；减到 0 那一个看完之后才轮到歇
## （见 `_process` 里那段）。
func _look() -> void:
	# **插队的先看**。它不吃这一轮的格子（`_burst_left` 不动）——
	# 是额外多跑一趟，不是把本轮某一步换掉。
	if not _jump.is_empty():
		_watching = _jump.pop_front()
		_last_watch = _watching
		_hold_left = _roll_hold()
		print("[guard]   插队去看 %s  %.1f 秒" % [_watching, _hold_left])
		_refresh_list()
		return
	if _burst_left <= 0:
		_plan_round()
	_fill_queue()
	if _queue.is_empty():
		_burst_left = 0
		_gap_left = _roll_gap()
		return
	_watching = _queue.pop_front()
	_last_watch = _watching
	_hold_left = _roll_hold()
	_burst_left = maxi(0, _burst_left - 1)
	print("[guard]   看 %s  %.1f 秒（这一轮还剩 %d 个）"
			% [_watching, _hold_left, _burst_left])
	_fill_queue()
	_refresh_list()


## 排下一轮：几个机位 + 之后必查的两扇门。
##
## **在上一轮结束时就排好**，不是到点了才摇 —— 右下角那块是"预测"，
## 得先有东西可预测。见文件头。
func _plan_round() -> void:
	_burst_left = _rng.randi_range(BURST_MIN, BURST_MAX)
	_door_todo = DOOR_ORDER.duplicate()
	print("[guard] 排好下一轮：%d 个机位 + 左右门" % _burst_left)


## 查一扇门。一轮的最后必查的那两下。
##
## **门的开关不在这儿定** —— 见 `_sync_doors()`：你一站到门口那扇门就关，
## 跟他这一轮轮到哪儿没关系。这个函数只管"他这三到六秒盯着门口那间屋"，
## 也就是**你站在门口挨的是暴露值**。
func _look_door(side: String) -> void:
	_watching = side
	_last_watch = String(DOOR_ROOM.get(side, ""))
	_hold_left = _roll_hold()
	_refresh_list()


## 两扇门。**你走到哪扇门口，哪扇就关；离开才开**（用户令 2026-09-06）。
##
## 原话：「玩家去左/右门 那么对应的门必关 直到离开才开」。
##
## ## 为什么改成"必关"
##
## 上一版是**他查到那扇门的时候**才看你在不在门口 —— 于是关不关门取决于
## 他这一轮排到哪儿，你站在门口十秒可能一次都没被关过。那样"去门口拆他的电"
## 是一件**要碰运气**的事，玩家学不会。
##
## 现在它是一条硬规则：**站上去就关**。于是这一梦有了一条能教会人的因果链 ——
##
##     站到门口 -> 门关上 -> 保安室每秒多烧两倍的电 -> 电烧光 -> 他瞎了 -> 进得去
##
## 代价是：**门关着的时候值班室进不去**（`_sync_lock`）。所以你没法"趁门开着
## 溜进去" —— 你站到门口的那一刻门就已经关了。**耗电是唯一的赢法**，
## 这正好接上 `dream_floor` 那口钟：光看监控他能烧满 360 秒 = 一整夜。
##
## `_blind` 之后不再动它：断电了他连关门的力气都没有（`_black_out` 已经全放开）。
func _sync_doors() -> void:
	if _blind or dream == null:
		return
	var here := String(dream.get("room"))
	for side in DOOR_ORDER:
		var shut: bool = here == String(DOOR_ROOM.get(side, ""))
		if _door_shut[side] != shut:
			_door_shut[side] = shut
			print("[guard]   %s %s" % [side, "关上" if shut else "放开"])
			_refresh_list()


## 给你现在待的这间屋记账。理由和三种例外见 ROOM_TICK 那段。
##
## **满了归零**：清过一次的屋可以再攒，所以"回头又在这儿泡着"照样会再被叫一次。
func _tick_room_heat(delta: float) -> void:
	if _blind or dream == null:
		return
	var here := String(dream.get("room"))
	if here.is_empty() or bool(dream.call("is_vent", here)) \
			or bool(dream.call("is_target", here)):
		return                           # 管子 / 值班室：那儿没有摄像头
	if here in _jump:
		return                           # 已经排着队要来看这间了，别重复记账
	_room_t += delta
	while _room_t >= ROOM_TICK:
		_room_t -= ROOM_TICK
		var v: float = float(_room_heat.get(here, 0.0)) + 1.0
		if v >= ROOM_MAX:
			_room_heat[here] = 0.0
			_notice(here)
			return
		_room_heat[here] = v


## 某间屋攒满了：**在预测链表头上插一条"去看这间"的任务**（用户令 2026-09-06）。
##
## **不是立刻看过去** —— 插进队列，让它排在最前面。于是右下角那块先跳出来，
## 玩家有一小段时间挪窝；但预告过的那一步他一定会去，躲不掉。
##
## `_jump` 是一条**独立于轮次的插队队列**：不动 `_burst_left` 也不动 `_door_todo`，
## 所以这一趟额外的查看不会吃掉他本轮的任何一格 —— 右下角预告过的那几步
## 一步都不少（预告过又不去，链表就成了假的）。
##
## 他正歇着的话把剩下的空档掐到 `GAP_CUT` 秒：攒满一整条暴露值换来他慢悠悠
## 歇满十秒，那这条规则就没牙了。
const GAP_CUT := 2.0
func _notice(rid: String) -> void:
	if rid in _jump:
		return
	_jump.append(rid)
	_gap_left = minf(_gap_left, GAP_CUT)
	print("[guard] %s 的暴露值满了 —— 插进链表头，他要来看这间" % rid)
	_refresh_list()


## 他现在盯着的是哪间屋。查门的时候算**门口那间屋**
## （西门 = 07 西楼梯厅、东门 = 09 东楼梯厅）。
func _watch_room() -> String:
	if _watching.is_empty():
		return ""
	return String(DOOR_ROOM.get(_watching, _watching))


## 玩家在不在他正看的那间屋里。
func watched() -> bool:
	var r := _watch_room()
	return not r.is_empty() and String(dream.get("room")) == r


# ================================================================ 保安室的电力
## 跟 B1 值班室同一套：每 0.01 秒掉 `usage / 360`，看监控 1 格、每扇关着的门 2 格。
## 理由和数见 PWR_TICK 那段。
func _tick_power(delta: float) -> void:
	if _blind:
		return
	var usage := 0
	if not _watching.is_empty():
		usage += PWR_W_CAM
	for k in _door_shut:
		if bool(_door_shut[k]):
			usage += PWR_W_DOOR
	if usage <= 0:
		return
	_pwr_t += delta
	while _pwr_t >= PWR_TICK:
		_pwr_t -= PWR_TICK
		_pwr = maxf(0.0, _pwr - float(usage) / PWR_DIV)
		if _pwr <= 0.0:
			_black_out()
			return


## 断电。**门全放开、监控全灭**，而且再也回不来。
func _black_out() -> void:
	if _blind:
		return
	_blind = true
	_pwr = 0.0
	for k in _door_shut:
		_door_shut[k] = false
	_watching = ""
	_hold_left = 0.0
	_burst_left = 0
	_door_todo.clear()
	_jump.clear()
	print("[guard] 保安室断电了 —— 他既看不了监控也关不了门")
	_refresh_list()


## 值班室现在进不进得去。**你站的那间屋对应的那扇门关着就进不去。**
## 旗子设在 `dream_floor` 上（那边的 `go()` 认它），判断在这儿 ——
## 关不关门是保安的事。
func _sync_lock() -> void:
	if dream == null:
		return
	var here := String(dream.get("room"))
	var locked := false
	for k in DOOR_ROOM:
		if String(DOOR_ROOM[k]) == here and bool(_door_shut[k]):
			locked = true
			break
	dream.set("target_locked", locked)


## 暴露值。**只涨不退**（见 EXPOSE_MAX 那段）。
func _tick_expose(delta: float) -> void:
	if not watched():
		_expose_t = 0.0
		# **躲管子里会退暴露值**（用户令 2026-09-06）：跟涨同一个速率，
		# 所以"被看 1 秒 = 躲管子 1 秒"，账好算。
		# 别忘了管子同时在掉信号 —— 那是拿情报换安全，不是免费的。
		if _expose > 0.0 and bool(dream.call("is_vent", String(dream.get("room")))):
			_drop_t += delta
			while _drop_t >= EXPOSE_DROP_TICK and _expose > 0.0:
				_drop_t -= EXPOSE_DROP_TICK
				_expose = maxf(0.0, _expose - EXPOSE_DROP)
		else:
			_drop_t = 0.0
		return
	_drop_t = 0.0
	_expose_t += delta
	while _expose_t >= EXPOSE_TICK:
		_expose_t -= EXPOSE_TICK
		_expose += 1.0
		if _expose >= EXPOSE_MAX:
			_expose = EXPOSE_MAX
			_caught()
			return


## 满了。**走 `dream_floor.force_wake("caught")`** —— 跟右上角那颗按钮
## 同一条淡黑 + 换场，只是报给 5F 的那一句不一样（没钱，见 Global.dream_result）。
func _caught() -> void:
	if _over:
		return
	_over = true
	print("[guard] 暴露值满了 —— 在 %s 被逮着" % _watching)
	if dream != null and dream.has_method(&"force_wake"):
		dream.call("force_wake", "caught")


# ================================================================ 右下角的链表
func _build_list() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_guard_list"
	# 116：在地图（115）之上、强制唤醒那颗（120）之下。
	# 它能被拖到任何地方，不该被地图盖住。
	lay.layer = 116
	_list = Control.new()
	_list.name = "list"
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.size = Vector2(LIST_W, LIST_HEAD + LIST_ROW * float(SHOW_N + 1))
	_list.visible = false
	_list.draw.connect(_draw_list)
	lay.add_child(_list)

	_list_head = Label.new()
	_list_head.name = "head"
	_list_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# **从 64 起，不从 18 起**：0..48 那一块是左上角的拖动抓手，
	# 标题压上去的话括号和字会糊在一起。
	_list_head.position = Vector2(64.0, 10.0)
	# 右边留出图标那一块（图标宽 * 缩放 + 两侧余量）
	_list_head.size = Vector2(LIST_W - 82.0
			- T_SIG_ON.get_size().x * SIG_ICON_K - 22.0, LIST_HEAD - 16.0)
	_list.add_child(_list_head)

	# 标题右边那个 5 格信号图标。底（空框）+ 面（实心，被裁到还剩几格）。
	# **裁剪走一个会 clip 的容器**，不是改 TextureRect 的 size ——
	# STRETCH_KEEP_CENTERED 下改 size 什么都不会发生，换 STRETCH_SCALE
	# 又会把五根柱子压扁成"五根挤在一半宽里"，那是完全不同的意思。
	# （同 `dream_hud` 那条电平条踩过的坑。）
	var icon_at := Vector2(LIST_W - T_SIG_ON.get_size().x * SIG_ICON_K - 16.0, 10.0)
	_sig_off = TextureRect.new()
	_sig_off.name = "sig_off"
	_sig_off.texture = T_SIG_OFF
	_sig_off.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sig_off.position = icon_at
	_sig_off.size = T_SIG_OFF.get_size()
	_sig_off.scale = Vector2.ONE * SIG_ICON_K
	_list.add_child(_sig_off)
	_sig_clip = Control.new()
	_sig_clip.name = "sig_clip"
	_sig_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sig_clip.clip_contents = true
	_sig_clip.position = icon_at
	_sig_clip.size = T_SIG_ON.get_size()
	_sig_clip.scale = Vector2.ONE * SIG_ICON_K
	_list.add_child(_sig_clip)
	_sig_on = TextureRect.new()
	_sig_on.name = "sig_on"
	_sig_on.texture = T_SIG_ON
	_sig_on.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sig_on.size = T_SIG_ON.get_size()
	_sig_clip.add_child(_sig_on)

	# 第 0 行是"正在看"，后面 SHOW_N 行是预测。
	for i in SHOW_N + 1:
		var l := Label.new()
		l.name = "row%d" % i
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.position = Vector2(74.0, LIST_HEAD + LIST_ROW * float(i))
		l.size = Vector2(LIST_W - 92.0, LIST_ROW)
		_list.add_child(l)
		_list_rows.append(l)

	# 左上角抓手：**能拖不能缩**（用户令）。跟地图那个同一个符号、同一个做法，
	# 只是没有右下角那个缩放的。
	_list_grip = Control.new()
	_list_grip.name = "grip"
	_list_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	_list_grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_list_grip.position = Vector2.ZERO
	_list_grip.size = Vector2(LIST_GRIP, LIST_GRIP)
	_list_grip.gui_input.connect(_on_list_grip)
	_list_grip.mouse_entered.connect(func() -> void: _list_hover = true; _list.queue_redraw())
	_list_grip.mouse_exited.connect(func() -> void: _list_hover = false; _list.queue_redraw())
	_list.add_child(_list_grip)

	add_child(lay)
	_skin_list()
	_list.position = _list_corner()


## 右下角那个落位。**每次现算**：视口尺寸不同、行数不同都会变。
func _list_corner() -> Vector2:
	var vp := get_viewport()
	var s := vp.get_visible_rect().size if vp != null else Vector2(2560, 1600)
	return Vector2(s.x - LIST_W - LIST_PAD.x, s.y - _list.size.y - LIST_PAD.y)


func _skin_list() -> void:
	var f := I18n.ui_font()
	for l in ([_list_head] as Array[Label]) + _list_rows:
		if l == null:
			continue
		if f == null:
			l.remove_theme_font_override("font")
		else:
			l.add_theme_font_override("font", f)
	if _list_head != null:
		# 标题比正文小一档：它是"这块是什么"，不是要读的内容。
		_list_head.add_theme_font_size_override("font_size", I18n.ui_font_size(22))
		_list_head.add_theme_color_override("font_color", C_DIM)
		_list_head.text = "%s %d%%" % [tr("DRM_GUARD"), int(round(_sig))]
	for l in _list_rows:
		l.add_theme_font_size_override("font_size", I18n.ui_font_size(28))


## 接下来的那几步（机位 + 一轮末尾必查的两扇门）。
##
## **门也要进预测**：一轮的最后一定是西门、东门，玩家看得到才敢在那时候
## 躲开门口。只列机位的话，那两下就成了没预告的伏击。
func _forecast() -> Array[String]:
	var out: Array[String] = []
	# 断电了就没有"接下来"了（用户令 2026-09-06：「全部监控瘫痪」）。
	if _blind:
		return out
	# **插队的排最前**（某间屋暴露值满了叫来的，见 ROOM_TICK 那段）——
	# 用户令说的就是"在链表头添加"，那它在这张表里就得是第一条。
	for j in _jump:
		out.append(j)
	var qi := 0
	for i in _burst_left:
		if qi >= _queue.size():
			break
		out.append(_queue[qi])
		qi += 1
	for d in _door_todo:
		out.append(String(d))
	while out.size() < SHOW_N and qi < _queue.size():
		out.append(_queue[qi])
		qi += 1
	return out


## 把队列写到那几行上。**只在换人的时候调**，不每帧刷 —— tr() 不便宜。
func _refresh_list() -> void:
	if _list_rows.is_empty() or dream == null:
		return
	# 标题上那个百分比也跟着刷
	if _list_head != null:
		_list_head.text = "%s %d%%" % [tr("DRM_GUARD"), int(round(_sig))]
	# ---- 断电：整块改写成"监控全瘫"（用户令 2026-09-06）----
	#
	#     「电力消耗完后保安无法做任何操作 + 门打开 + 全部监控瘫痪」
	#
	# **不是留着旧内容变灰**：那读起来像"读不到了"（= 信号问题，还会回来）。
	# 每一行都写死同一句，读起来才是"这套系统没了"—— 而它确实再也回不来
	# （`_blind` 是单向的，见 `_black_out`）。
	if _blind:
		if _list_head != null:
			_list_head.text = tr("DRM_G_DEAD")
			_list_head.add_theme_color_override("font_color", C_WARN)
		for i in _list_rows.size():
			_list_rows[i].text = tr("DRM_G_DEAD") if i == 0 else "—"
			_list_rows[i].add_theme_color_override("font_color",
					C_WARN if i == 0 else C_DIM)
		_paint_map_tags()
		return
	var n := _readable()
	var fc := _forecast()
	# 第 0 行：正在看。信号掉光了连这一行都读不到。
	var now := _watching
	if n < 1:
		_list_rows[0].text = tr("DRM_G_LOST")
		_list_rows[0].add_theme_color_override("font_color", C_DIM)
	else:
		_list_rows[0].text = ("— " + tr("DRM_G_IDLE")) if now.is_empty() \
				else _room_name(now)
		_list_rows[0].add_theme_color_override("font_color",
				C_DIM if now.is_empty() else C_NOW)
	# 后面几行：接下来的 SHOW_N 步。**超出信号范围的那几格写 "? ? ?"**，
	# 不写空 —— 空读作"他没安排"，问号才读作"我收不到"。
	for i in SHOW_N:
		var l := _list_rows[i + 1]
		if i + 1 >= n:
			l.text = tr("DRM_G_LOST")
			l.add_theme_color_override("font_color", C_DIM)
		elif i < fc.size():
			l.text = _room_name(fc[i])
			# 越靠前越亮 —— 一眼分得出"马上"和"再往后"
			var k := 1.0 - float(i) / float(SHOW_N) * 0.55
			l.add_theme_color_override("font_color",
					Color(C_NEXT.r, C_NEXT.g, C_NEXT.b, k))
		else:
			l.text = "—"
			l.add_theme_color_override("font_color", C_DIM)
	if _list != null:
		_list.queue_redraw()
	_paint_map_tags()


## 把「接下来要看的那几间」告诉地图，让它们的名字变红
## （用户令 2026-09-06：「在预测列表的房间的字体会变红」）。
##
## **红的是链表上写着的那几间，正在看的那间不算** —— 那一间图上已经有
## 监控图案钉着了，再把名字也染红等于同一件事说两遍；而链表上那五间
## 图上什么标记都没有，正是需要指出来的。
##
## 名字牌本身归地图管（`dream_map._build_tags`），这儿只报**哪几间**——
## 决定权在保安这边，画归它那边。
func _paint_map_tags() -> void:
	var m := _find_map()
	if m == null or not m.has_method(&"set_tags_hot"):
		return
	# **只染读得到的那几间**：信号丢了的那几步，图上也该跟着不知道。
	var hot: Array[String] = []
	var fc := _forecast()
	for i in mini(maxi(0, _readable() - 1), mini(SHOW_N, fc.size())):
		# 门那两个哨兵在图上没有名字牌，翻成门口那间屋
		hot.append(String(DOOR_ROOM.get(fc[i], fc[i])))
	m.call("set_tags_hot", hot)


## 机位名。走 Label + tr()（memory/ui-text-label-i18n），key 在 rooms.json 里。
## 两个门的哨兵值单独给名字（`DRM_DOOR_W` / `DRM_DOOR_E`）。
func _room_name(rid: String) -> String:
	if rid == DOOR_W:
		return tr("DRM_DOOR_W")
	if rid == DOOR_E:
		return tr("DRM_DOOR_E")
	var key := String((dream.call("info", rid) as Dictionary).get("name_key", ""))
	if key.is_empty():
		return rid
	var txt := tr(key)
	return rid if txt == key else txt


## 底板 + 那条把各格串起来的竖线和圆点。
##
## **画成"链"不是画成"表"**：用户要的是链表。一条竖线穿过所有格子、每格一个
## 圆点，读起来就是"他会顺着这条走"；纯粹罗列几行字读作"这里有五个地名"。
func _draw_list() -> void:
	var sz := _list.size
	_list.draw_rect(Rect2(Vector2.ZERO, sz), C_PANEL, true)
	_list.draw_rect(Rect2(Vector2.ZERO, sz), Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.55),
			false, 2.0)
	# 标题下面一道横线
	_list.draw_line(Vector2(18.0, LIST_HEAD - 6.0), Vector2(sz.x - 18.0, LIST_HEAD - 6.0),
			Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.5), 2.0)
	# 链：一条竖线 + 每格一个点
	var x := 44.0
	var y0 := LIST_HEAD + LIST_ROW * 0.5
	var y1 := LIST_HEAD + LIST_ROW * (float(SHOW_N) + 0.5)
	_list.draw_line(Vector2(x, y0), Vector2(x, y1),
			Color(C_NEXT.r, C_NEXT.g, C_NEXT.b, 0.45), 3.0)
	for i in SHOW_N + 1:
		var cy := LIST_HEAD + LIST_ROW * (float(i) + 0.5)
		var live := (i == 0 and not _watching.is_empty())
		var c := C_NOW if live else Color(C_NEXT.r, C_NEXT.g, C_NEXT.b,
				1.0 - float(i) / float(SHOW_N + 1) * 0.55)
		_list.draw_circle(Vector2(x, cy), 9.0 if live else 6.0, c)
		if live:
			_list.draw_arc(Vector2(x, cy), 16.0, 0.0, TAU, 24, c, 2.5, true)
	_draw_list_grip()


## 左上角那个直角括号 —— "这儿能拖"。跟地图、跟平板上那张图同一个符号。
func _draw_list_grip() -> void:
	var o := Vector2(LIST_GRIP_PAD, LIST_GRIP_PAD)
	var l := LIST_GRIP - LIST_GRIP_PAD * 2.0
	var live := _list_drag or _list_hover
	var c := C_GRIP_ON if live else C_GRIP
	var w := 5.0 if live else 3.0
	_list.draw_line(o + Vector2(0.0, l), o, c, w)
	_list.draw_line(o, o + Vector2(l, 0.0), c, w)


## 抓手上的鼠标事件。记的是「面板位置 - 鼠标」，跟地图那条同一个理由：
## 中途丢一两个移动事件、或者位置被夹住，都不会累积出偏移。
func _on_list_grip(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null:
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.double_click:
			_list_drag = false
			_list.position = _list_corner()      # 拖丢了，双击回右下角
		else:
			_list_drag = mb.pressed
			if _list_drag:
				_list_anchor = _list.position - _at(mb)
		_list.queue_redraw()
		_list_grip.accept_event()
	elif _list_drag and e is InputEventMouseMotion:
		_list.position = _clamp_list(_list_anchor + _at(e as InputEventMouse))
		_list_grip.accept_event()


func _at(e: InputEventMouse) -> Vector2:
	return _list_grip.get_global_transform() * e.position


## **整块不许拖出屏幕**（同地图那条用户令）。
func _clamp_list(p: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return p
	var s := vp.get_visible_rect().size
	return Vector2(
		clampf(p.x, 0.0, maxf(0.0, s.x - _list.size.x)),
		clampf(p.y, 0.0, maxf(0.0, s.y - _list.size.y)))


# ================================================================ 正上方那条暴露值
func _build_bar() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_expose"
	lay.layer = 117                 # 比链表再高一点：它是"你还剩多少命"
	_bar = Control.new()
	_bar.name = "expose"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.size = Vector2(BAR_W, BAR_H + BAR_GAP)
	_bar.visible = false
	_bar.draw.connect(_draw_bar)
	lay.add_child(_bar)

	_bar_label = Label.new()
	_bar_label.name = "cap"
	_bar_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_label.position = Vector2(0.0, 0.0)
	_bar_label.size = Vector2(BAR_W, BAR_GAP - 6.0)
	_bar.add_child(_bar_label)

	# 填充走一块 ColorRect，宽度就是百分比 —— 比 `_draw` 里再算一遍省事，
	# 而且颜色能直接 tween（虽然现在没 tween）。
	_bar_fill = ColorRect.new()
	_bar_fill.name = "fill"
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_fill.position = Vector2(0.0, BAR_GAP)
	_bar_fill.size = Vector2(0.0, BAR_H)
	_bar.add_child(_bar_fill)

	add_child(lay)
	_skin_bar()
	_bar_home = _bar_top_center()
	_bar.position = _bar_home


## 正上方居中那个落位。
func _bar_top_center() -> Vector2:
	var vp := get_viewport()
	var s := vp.get_visible_rect().size if vp != null else Vector2(2560, 1600)
	return Vector2((s.x - BAR_W) * 0.5, BAR_TOP)


func _skin_bar() -> void:
	if _bar_label == null:
		return
	I18n.apply_font(_bar_label, BAR_LABEL)
	_bar_label.add_theme_color_override("font_color", C_HOT)
	_bar_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_bar_label.add_theme_constant_override("outline_size", 6)


func _update_bar() -> void:
	if _bar == null or not _bar.visible:
		return
	var k := clampf(_expose / EXPOSE_MAX, 0.0, 1.0)
	_bar_fill.size.x = BAR_W * k
	# 被盯着的时候整条转成锈红 —— 「现在正在涨」必须一眼看得出，
	# 光靠条子在动是看不出来的（涨一格才 1%）。
	var hot := watched()
	_bar_fill.color = C_WARN if hot else Color(C_NEXT.r, C_NEXT.g, C_NEXT.b, 0.9)
	_bar_label.text = "%s  %d%%" % [tr("DRM_EXPOSE"), int(round(k * 100.0))]
	_bar_label.add_theme_color_override("font_color", C_WARN if hot else C_HOT)
	_bar.queue_redraw()


func _draw_bar() -> void:
	var r := Rect2(Vector2(0.0, BAR_GAP), Vector2(BAR_W, BAR_H))
	_bar.draw_rect(r, C_PANEL, true)
	_bar.draw_rect(r, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.7), false, 2.0)
	# 四等分刻度：没有刻度的话 100 是个抽象数字，有刻度才知道"过半了"
	for i in range(1, 4):
		var x := BAR_W * float(i) / 4.0
		_bar.draw_line(Vector2(x, BAR_GAP), Vector2(x, BAR_GAP + BAR_H),
				Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.45), 2.0)


# ================================================================ 信号
## 在管子里就掉，出了管子就回。理由和速率见 SIG_TICK 那段。
##
## **判的是玩家现在这一间是不是管子**（`dream.is_vent`），不是"刚钻过管子"——
## 站进管口那一格就已经在铁皮盒子里了。
func _tick_signal(delta: float) -> void:
	var in_vent: bool = bool(dream.call("is_vent", String(dream.get("room"))))
	if in_vent:
		# **按 0.05 秒一跳地掉**（用户令），不按 delta 连续掉 ——
		# 一跳掉一个百分点，五格图标正好一格一格地灭。
		_sig_t += delta
		while _sig_t >= SIG_TICK:
			_sig_t -= SIG_TICK
			_sig = maxf(0.0, _sig - SIG_STEP)
			if _sig <= 0.0:
				_lost()
				return
	else:
		# 出了管子：也是一跳一跳地回（见 SIG_RISE_TICK）
		_sig_t += delta
		while _sig_t >= SIG_RISE_TICK and _sig < 100.0:
			_sig_t -= SIG_RISE_TICK
			_sig = minf(100.0, _sig + SIG_RISE_STEP)
		if _sig >= 100.0:
			_sig_t = 0.0
	_update_sig_icon()
	var n := _readable()
	if n != _rows_seen:
		_rows_seen = n
		_refresh_list()


## 还剩几格（0~5）。一格 20%（用户令）。
func _bars() -> int:
	return clampi(int(ceil(_sig / SIG_PER_BAR - 0.001)), 0, SIG_BARS)


## 这几格该是什么颜色（用户令：1 格变红，3 格变黄）。
func _sig_color() -> Color:
	var b := _bars()
	if b <= SIG_RED_AT:
		return C_SIG_LOW
	if b <= SIG_YELLOW_AT:
		return C_SIG_MID
	return C_SIG


## 现在读得到几格链表（从最上面那格"正在看"数起，一共 SHOW_N + 1 格）。
##
## **从最远的一步先丢**：信号差的时候，"他现在在看哪儿"是最后才丢的 ——
## 近的信号强，这既符合直觉，也让掉信号是渐进的痛而不是一刀切黑。
func _readable() -> int:
	return clampi(int(ceil(_sig / 100.0 * float(SHOW_N + 1) - 0.001)),
			0, SHOW_N + 1)


## 图标：底下五个空框恒亮，上面那层实心被裁到"还剩几格"那么宽。
##
## **按格裁不按百分比裁**：裁一半格出来是半根柱子，读作"图坏了"；
## 整格整格地灭才读作"少了一格信号"。
func _update_sig_icon() -> void:
	if _sig_clip == null:
		return
	var b := _bars()
	var w := T_SIG_ON.get_size().x
	# 五格均分，每格 1/5 宽（图标里柱子等宽等距，所以按宽度切就是按格切）
	_sig_clip.size.x = w * float(b) / float(SIG_BARS)
	var c := _sig_color()
	_sig_on.modulate = c
	_sig_off.modulate = Color(c.r, c.g, c.b, 0.30)


## 信号掉光 = 直接失败（用户令 2026-09-06：「信号没了也直接失败」）。
##
## 跟暴露值满格是**并列的两条死法**，走同一条 `force_wake` ——
## 一条是"被看见"，一条是"跟外面断了"。
##
## 合起来，管子的账是这样的：掉光要 10 秒（`SIG_TICK` / `SIG_STEP`），
## 而换一间屋的过场是 0.84 秒 —— 所以管子够你穿过整片管网，
## 但**不够你在里面赖着**。要再松再紧只调 `SIG_TICK`，别去动别的。
func _lost() -> void:
	if _over:
		return
	_over = true
	# **先把屏烧成纯白再走**：`_process` 从下一帧起就直接 return 了
	# （`_over`），白幕停在这一帧的值上，正好陪着 `force_wake` 那 1.1 秒
	# 淡黑一起演完 —— 读作"白了一下，然后什么都没有了"。
	if _white != null:
		_white.color.a = 1.0
	if _snow != null:
		_snow.visible = false          # 白就是白，别在上面还浮一层噪点
	print("[guard] 信号掉光了 —— 在管子里断线")
	if dream != null and dream.has_method(&"force_wake"):
		dream.call("force_wake", "lost")


# ================================================================ 满屏花屏
func _build_snow() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_snow"
	# 104：在滤镜（100）**之上**、机内 HUD（105）之下。
	# 花的是她看到的画面；仪表焊在机体上，不该跟着一起坏 ——
	# 真坏了的话玩家连"信号还剩几格"都读不到，那就成了纯粹的惩罚。
	lay.layer = 104
	_snow = TextureRect.new()
	_snow.name = "snow"
	_snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_snow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_snow.stretch_mode = TextureRect.STRETCH_SCALE
	_snow.texture = SNOW_FRAMES[0]
	_snow.modulate.a = 0.0
	_snow.visible = false
	lay.add_child(_snow)
	# 白幕**建在雪花之后** = 画在它上面：烧到最后是一片干净的白，
	# 不是"白底上还浮着一层噪点"。
	_white = ColorRect.new()
	_white.name = "white"
	_white.color = Color(1, 1, 1, 0)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_white)
	add_child(lay)


func _update_snow(delta: float) -> void:
	if _snow == null:
		return
	# 白：最后那 WHITE_FROM 一段里往白里烧，到 0 是纯白（见 WHITE_FROM）
	var q := _sig / 100.0
	if _white != null:
		_white.color.a = clampf((WHITE_FROM - q) / maxf(WHITE_FROM, 0.001),
				0.0, 1.0)
	var a := (1.0 - q) * SNOW_MAX
	_snow.visible = a > 0.004
	if not _snow.visible:
		return
	_snow.modulate.a = a
	# 换帧：不换帧那就是一张贴上去的噪点图，不是"信号在坏"
	_snow_t += delta * SNOW_FPS
	_snow.texture = SNOW_FRAMES[int(_snow_t) % SNOW_FRAMES.size()]


# ================================================================ 地图上那个监控图案
## 把一个 Node2D 挂到地图底下，`draw` 接到这个文件的 `_draw_eye`。
##
## **挂在地图底下**：地图能拖、能等比缩放（`dream_map` 的两个抓手），
## 图案是它的子节点就自动跟着走，不用在这儿抄一份换算。
## **接 `draw` 信号而不是给它挂脚本**：脚本一挂就又多一个文件了。
func _build_eye() -> void:
	var m := _find_map()
	if m == null:
		push_warning("dream_guard: 没找到地图，图上不会有监控图案")
		return
	_eye = Node2D.new()
	_eye.name = "guard_eye"
	_eye.z_index = 1              # 压在地图自己画的东西上面
	_eye.draw.connect(_draw_eye)
	m.add_child(_eye)


## 一间屋在地图上的**本地坐标**（地图 Sprite2D 是居中的，所以减半张图）。
## 换算跟 `dream_map` 那边是同一条 —— 那边读的也是 `meta.map.pos`。
func _map_local(rid: String) -> Variant:
	if dream == null:
		return null
	var m := (dream.get("meta") as Dictionary).get("map", {}) as Dictionary
	var p: Variant = (m.get("pos", {}) as Dictionary).get(rid)
	if not (p is Array and (p as Array).size() == 2):
		return null
	var half := Vector2(float(m.get("w", 920)), float(m.get("h", 1120))) * 0.5
	return Vector2(float(p[0]), float(p[1])) - half


func _update_eye() -> void:
	if _eye != null:
		_eye.queue_redraw()       # 亮着的时候在呼吸，每帧都要重画


## 画那个监控图案：**支架 + 机身 + 镜头 + 一小片视野**。
##
## 四样缺一不可（memory/props-must-be-recognizable）：只画个方块读作"一个格子"，
## 加了那片视野才读得出"这是个正在往那边看的摄像头"。
##
## 亮 = 他正看着这间屋；暗 = 他歇着，图案停在最后看过的那间。
func _draw_eye() -> void:
	# **断电了就一个都不画**（用户令 2026-09-06：「全部监控瘫痪」）。
	# 画一个暗的钉在他最后看过的那间屋上，读起来是"他在这儿歇着"——
	# 可他已经没了。什么都不画才是对的：图上没有监控这回事了。
	if _blind:
		return
	# 查门的时候钉在门口那间屋上（`_watch_room`），别拿哨兵值去查坐标
	var rid := _watch_room()
	if rid.is_empty():
		rid = _last_watch
	if rid.is_empty():
		return
	var at: Variant = _map_local(rid)
	if at == null:
		return
	var o: Vector2 = (at as Vector2) + Vector2(0.0, -EYE_UP)
	var live := not _watching.is_empty()
	var k := 1.0
	if live:
		k = 0.72 + 0.28 * (0.5 + 0.5 * sin(
				Time.get_ticks_msec() / 1000.0 * TAU / EYE_PULSE))
	var c := C_EYE if live else C_EYE_OFF
	c.a *= k
	var r := EYE_R
	# 支架：贴在"墙"上的一小截 + 一根臂
	_eye.draw_line(o + Vector2(-r * 0.86, -r * 0.30),
			o + Vector2(-r * 0.86, r * 0.30), c, 4.0)
	_eye.draw_line(o + Vector2(-r * 0.86, 0.0), o + Vector2(-r * 0.42, 0.0), c, 4.0)
	# 机身：一个前大后小的梯形（真的监控就是这个侧影）
	_eye.draw_colored_polygon(PackedVector2Array([
			o + Vector2(-r * 0.42, -r * 0.34),
			o + Vector2(r * 0.40, -r * 0.52),
			o + Vector2(r * 0.40, r * 0.52),
			o + Vector2(-r * 0.42, r * 0.34)]), c)
	# 镜头：机身前面那一圈
	_eye.draw_circle(o + Vector2(r * 0.52, 0.0), r * 0.22,
			Color(c.r, c.g, c.b, minf(1.0, c.a + 0.25)))
	# 视野：往前摊开的一小片。**只在亮着的时候画** —— 歇着的时候他没在看，
	# 还画着视野就是在骗人。
	if live:
		var pts := PackedVector2Array([o + Vector2(r * 0.52, 0.0)])
		for i in 9:
			var ang := deg_to_rad(-32.0 + 64.0 * float(i) / 8.0)
			pts.append(o + Vector2(r * 0.52, 0.0)
					+ Vector2(cos(ang), sin(ang)) * r * 1.5)
		_eye.draw_colored_polygon(pts, Color(c.r, c.g, c.b, c.a * 0.20))


# ================================================================ 中下那个感叹号
func _build_bang() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_bang"
	lay.layer = 118                 # 比暴露值再高：它是最急的一条
	_bang = TextureRect.new()
	_bang.name = "bang"
	_bang.texture = T_BANG
	_bang.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bang.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_bang.size = T_BANG.get_size()
	_bang.pivot_offset = T_BANG.get_size() * 0.5
	_bang.scale = Vector2.ONE * BANG_K
	_bang.modulate = Color(C_BANG.r, C_BANG.g, C_BANG.b, 0.0)
	_bang.visible = false
	lay.add_child(_bang)
	add_child(lay)
	_place_bang()


func _place_bang() -> void:
	if _bang == null:
		return
	var vp := get_viewport()
	var s := vp.get_visible_rect().size if vp != null else Vector2(2560, 1600)
	_bang.position = Vector2(s.x * 0.5, s.y * BANG_Y) - _bang.size * 0.5


## 他正盯着你这间屋 -> 中下那个感叹号闪起来。
##
## **闪不常亮**：常亮的东西三秒之后就成了背景；一闪一闪的才会一直被余光抓到。
## 而这条信息的全部价值就在"现在，马上，走"。
func _update_bang(_delta: float) -> void:
	if _bang == null:
		return
	var on := watched()
	_bang.visible = on
	if not on:
		# **收起来的时候把触发沿也清掉** —— 不清的话下一次他看过来时，
		# 要是正好赶在相位的"亮"那一半，第一声会被吞掉（听感是"晚了半拍才响"）。
		_bang_lit = false
		return
	_place_bang()
	var t := Time.get_ticks_msec() / 1000.0
	var lit: bool = fmod(t, BANG_BLINK) < BANG_BLINK * 0.55
	# 暗 -> 亮那一下响一声。**不是每帧响**，也不是定时器 ——
	# 声音和画面必须是同一个相位算出来的，各算各的迟早会错开。
	if lit and not _bang_lit:
		_warn_beep()
	_bang_lit = lit
	var blink: float = 0.35 + 0.65 * (1.0 if lit else 0.0)
	_bang.modulate = Color(C_BANG.r, C_BANG.g, C_BANG.b, blink)
	# 闪的同时轻微涨缩 —— 光靠透明度变化在这块暗画面上不够扎眼
	_bang.scale = Vector2.ONE * (BANG_K * (0.94 + 0.10 * blink))


## 滴一声。播放器**第一次要响的时候才建**，跟 `left_screen_display._warn_beep()`
## 一个路子 —— 不用为了一个可能整局都不响的音去动 `_ready`。
##
## 每次都先确认自己还在场景树里：被逮住 / 天亮那一下会整场换掉，
## 这个节点脱离了树但还没 free，`_process` 可能还会被叫一次。
func _warn_beep() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_warn_sfx):
		_warn_sfx = AudioStreamPlayer.new()
		_warn_sfx.name = "sfx_warning"
		_warn_sfx.stream = S_WARN
		_warn_sfx.volume_db = WARN_DB
		add_child(_warn_sfx)
	_warn_sfx.play()


# ================================================================ 左下角那块电力
func _build_pwr() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_pwr"
	lay.layer = 117
	_pwr_panel = Control.new()
	_pwr_panel.name = "pwr"
	_pwr_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pwr_panel.size = PWR_SIZE
	_pwr_panel.visible = false
	_pwr_panel.draw.connect(_draw_pwr)
	lay.add_child(_pwr_panel)

	_pwr_title = Label.new()
	_pwr_title.name = "title"
	_pwr_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pwr_title.position = Vector2(18.0, 8.0)
	_pwr_title.size = Vector2(620.0, 44.0)
	_pwr_panel.add_child(_pwr_title)

	_pwr_doors = Label.new()
	_pwr_doors.name = "doors"
	_pwr_doors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 门的状态摆**右上**，跟左上的标题分居两端 —— 中间那条电量条横贯全宽，
	# 两头各挂一件读数，扫一眼就都看到了。
	_pwr_doors.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pwr_doors.position = Vector2(PWR_SIZE.x - 636.0, 10.0)
	_pwr_doors.size = Vector2(620.0, 40.0)
	_pwr_panel.add_child(_pwr_doors)

	add_child(lay)
	_skin_pwr()
	_pwr_panel.position = _pwr_corner()


## 正下方居中，压在航向带正上方。见 PWR_W 那段。
func _pwr_corner() -> Vector2:
	var vp := get_viewport()
	var s := vp.get_visible_rect().size if vp != null else Vector2(2560, 1600)
	return Vector2((s.x - PWR_SIZE.x) * 0.5, s.y - PWR_BOTTOM - PWR_SIZE.y)


func _skin_pwr() -> void:
	if _pwr_title == null:
		return
	var f := I18n.ui_font()
	for l in [_pwr_title, _pwr_doors]:
		if f == null:
			l.remove_theme_font_override("font")
		else:
			l.add_theme_font_override("font", f)
	_pwr_title.add_theme_font_size_override("font_size", I18n.ui_font_size(26))
	_pwr_doors.add_theme_font_size_override("font_size", I18n.ui_font_size(22))


## 电力那一档的颜色：够用（青）/ 剩不到三成（黄）/ 断了（红）。
func _pwr_color() -> Color:
	if _blind:
		return C_PWR_OUT
	return C_PWR_LOW if _pwr < 30.0 else C_PWR


func _update_pwr() -> void:
	if _pwr_panel == null or not _pwr_panel.visible:
		return
	var c := _pwr_color()
	if _blind:
		_pwr_title.text = tr("DRM_PWR_OUT")
	else:
		_pwr_title.text = "%s  %d%%" % [tr("DRM_PWR"), int(ceil(_pwr))]
	_pwr_title.add_theme_color_override("font_color", c)
	# 两扇门。**写清楚哪扇关着** —— 关着的那扇你走不进去（用户令）。
	_pwr_doors.text = "%s %s    %s %s" % [
		tr("DRM_DOOR_W"),
		tr("DRM_DOOR_SHUT") if bool(_door_shut[DOOR_W]) else tr("DRM_DOOR_OPEN"),
		tr("DRM_DOOR_E"),
		tr("DRM_DOOR_SHUT") if bool(_door_shut[DOOR_E]) else tr("DRM_DOOR_OPEN")]
	var any_shut: bool = bool(_door_shut[DOOR_W]) or bool(_door_shut[DOOR_E])
	_pwr_doors.add_theme_color_override("font_color",
			C_DOOR_SHUT if any_shut else C_DOOR_OPEN)
	_pwr_panel.queue_redraw()


## 底板 + 电量条 + 一排耗电格。
##
## **耗电格照 B1 那块左屏的读法**：亮几格 = 现在每秒烧几格电
## （看监控 1 格、每扇关着的门 2 格，满档 5 格）。玩家在 B1 认得这个符号，
## 这儿反过来读就是"我这一下让他多烧了两格"。
func _draw_pwr() -> void:
	var sz := _pwr_panel.size
	var c := _pwr_color()
	_pwr_panel.draw_rect(Rect2(Vector2.ZERO, sz), C_PANEL, true)
	_pwr_panel.draw_rect(Rect2(Vector2.ZERO, sz),
			Color(c.r, c.g, c.b, 0.55), false, 2.0)
	# 电量条
	var bar := Rect2(Vector2(18.0, 60.0), Vector2(sz.x - 36.0, PWR_BAR_H))
	_pwr_panel.draw_rect(bar, Color(c.r, c.g, c.b, 0.14), true)
	var k := clampf(_pwr / 100.0, 0.0, 1.0)
	_pwr_panel.draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)),
			c, true)
	# 四等分刻度：跟正上方那条暴露值同一个读法，"过半了没有"一眼看得出
	for t in range(1, 4):
		var tx := bar.position.x + bar.size.x * float(t) / 4.0
		_pwr_panel.draw_line(Vector2(tx, bar.position.y),
				Vector2(tx, bar.end.y), Color(c.r, c.g, c.b, 0.45), 2.0)
	_pwr_panel.draw_rect(bar, Color(c.r, c.g, c.b, 0.7), false, 2.0)
	# 耗电格：5 格，亮几格 = 现在的 usage
	var usage := 0
	if not _blind:
		if not _watching.is_empty():
			usage += PWR_W_CAM
		for key in _door_shut:
			if bool(_door_shut[key]):
				usage += PWR_W_DOOR
	var gw := 34.0
	var gy := bar.end.y + 10.0
	for i in 5:
		var r := Rect2(Vector2(18.0 + float(i) * (gw + 8.0), gy),
				Vector2(gw, 14.0))
		if i < usage:
			_pwr_panel.draw_rect(r, c, true)
		else:
			_pwr_panel.draw_rect(r, Color(c.r, c.g, c.b, 0.30), false, 2.0)


# ================================================================ 登场
## 两块一起进场。**跟地图一模一样的三拍**（用户令）：
## 正中淡入 + 放大 -> 停一下 -> 飞到各自的位置。
##
## 由 `dream_map.intro_moved` 触发 —— 图开始往角上飞的那一瞬，
## 这两块从正中接上。
func _intro() -> void:
	_live = true                    # 从这一刻起保安开始上班（见 `_live`）
	# 一块隔 0.2 秒（见 `INTRO_STAGGER`）。地图是第一块，所以第一块也要等一拍。
	for step in [
		[_bar, _bar_home],
		[_pwr_panel, _pwr_corner()],
		[_list, _list_corner()],
	]:
		await get_tree().create_timer(INTRO_STAGGER).timeout
		if not is_inside_tree():
			return
		_fly_in(step[0] as Control, step[1] as Vector2)
	# 最后一块还要飞 INTRO_FLY 秒才落位 —— 等它落稳了才算"载入完"。
	await get_tree().create_timer(INTRO_FLY).timeout
	if not is_inside_tree():
		return
	intro_done.emit()


func _fly_in(node: Control, home: Vector2) -> void:
	if node == null:
		return
	var vp := get_viewport()
	var v := vp.get_visible_rect().size if vp != null else Vector2(2560, 1600)
	# 铺满屏幕那一档：宽高两个比值取**小的那个**，大的会让另一边顶出屏幕。
	var big: float = minf(v.x * INTRO_FILL / maxf(node.size.x, 1.0),
			v.y * INTRO_FILL / maxf(node.size.y, 1.0))
	node.pivot_offset = node.size * 0.5      # 从**自己的中心**缩放，不然会往右下甩
	node.position = v * 0.5 - node.size * 0.5
	node.scale = Vector2.ONE * big
	node.modulate.a = 0.0
	node.visible = true
	# **一上来就在动，中间没有任何停顿**（用户令 2026-09-06：
	# 「移动前的停顿完全取消」）。缩放、位移、透明度**三条一起走完 0.3 秒**：
	#   · 缩放 + 位移一起 —— 先缩再飞读作「它掉下去了」，一起做才读作「收到角上」
	#   · 透明度 0 -> 1 跨的是同一段（用户令：「一开始透明度百分之百，
	#     缩小到正常大小之后透明度为 0」—— 说的是**透明度**）：铺满那一瞬只是
	#     一层影子，不会把整间屋糊住，越往角落收越实。
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "modulate:a", 1.0, INTRO_FLY).set_trans(Tween.TRANS_SINE)
	tw.tween_property(node, "position", home, INTRO_FLY) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, INTRO_FLY) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _on_locale(_code: String) -> void:
	_skin_list()
	_skin_bar()
	_skin_pwr()
	_refresh_list()
