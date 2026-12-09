# 2F 员工办公区 —— 建模规范（**照这个做，别自由发挥**）

写给接手建 2F 房间的人 / 子 agent。**这份是硬约束，不是建议。**
每条后面都写了为什么；不同意某一条就先提出来，别默默改。

---

## 0. 一句话

在 Blender 里把 2F 的 12 个点位建出来，**几何尺寸和门的位置全部从
`art/script/floor2f_geom.py` 读**，风格照 B1 那 11 间（`art/script/build_cam.py`），
道具**优先用 `art/lib/model/` 里已有的 95 个 CC0 模型**，纹理优先用
`art/lib/texture/` 里已有的 40 套。

---

## 1. 视觉基调（记死）

**「夜里的新式大学」** —— 全作唯一基调，写在 `memory/art-style-night-campus.md`。

* **材料**：清水混凝土 + 胶合板（ply）+ 落地玻璃 + 深灰钢。
  不要做旧、不要血迹、不要"废弃工厂"。这是一栋**在用的、干净的**新楼，
  恐怖感来自"空"和"该有人却没人"，不是来自脏。
* **三光对撞**，每间屋都要能读出这三种光的关系：

  | 光 | 来源 | 色 |
  |---|---|---|
  | 冷白 LED | 吊顶灯带 `led_linear` | `P["led"]` |
  | 应急绿 | 安全出口牌 `exit_sign` | `P["exit"]` |
  | 路灯橙 | 窗外 `street_light` | `P["street"]` |

  统一入口是 `build_cam.three_light(g, M, gl, leds=[], exits=[], street=...)`。
  **别自己摆点光源**，除非是某个道具自带的（台灯、屏幕）。

* **2F 的分区配光**（这一层特有，来自 `art/plan/2f_plan.png`）：

  | 分区 | 房间 | 主光 |
  |---|---|---|
  | 西翼 | offw / mgr / corw / stw | **冷白 LED 为主**，灯带全开 |
  | 东翼 | fix / offe / core / ste | **应急绿为主**，LED 大半是灭的（`on=False`） |
  | 中轴 | ele / lobby / hub / rest | **路灯橙为主**，前台有外窗 |

  这是为了让玩家在点击式漫游里**一眼知道自己在哪一半** —— 左右布局接近镜像，
  不靠光色区分就会迷路。**这条不许省。**

---

## 2. 几何：唯一来源是 `floor2f_geom.py`

```python
import floor2f_geom as G
x0, y0, x1, y1 = G.rect("mgr")        # 米，y 轴向下（平面图坐标）
for a, b, kind, fixed, center, w, tag in G.doors_resolved():
    ...                                # 每扇门在哪面墙、开在哪、多宽
```

* **房间尺寸必须从 `G.rect()` 换算**，不许自己拍一个 `W, D, H`。
  平面图 y 轴向下、Blender y 轴向上，换算：`blender_y = -plan_y`。
* **门的位置必须从 `G.doors_resolved()` 读**。门洞在墙上的开口要跟平面图
  和监控地图对得上 —— 那两张图已经有三道自动检查了（`G.check()` +
  `gen_map_2f.verify_render/verify_no_leak`），建模这边对不上就三处打架。
* 层高 `H` 平面图里没有，**统一 3.2 m**（办公层），走廊 2.8 m。

---

## 3. 优先用开源资产（用户令 2026-08-31）

**顺序是：已有模型 → 已有纹理 → PolyHaven 现下 → 最后才自己用 box/cyl 搭。**

* 已有 **95 个 CC0 模型**在 `art/lib/model/`，用 `_kit.import_model(id, ...)` 导。
  办公层用得上的至少有：`SchoolDesk_01` `SchoolChair_01` `GreenChair_01`
  `drawer_cabinet` `steel_frame_shelves_01/02` `worn_metal_rack` `Shelf_01`
  `classic_laptop` `Television_01` `television_02` `office_notepads`
  `stationery_supplies` `binder_notebook` `clipboard` `desk_lamp_arm_01`
  `metal_trash_can` `potted_plant_01/02/04` `wall_clock` `fire_alarm`
  `power_box_01` `utility_box_01` `security_camera_01/02` `sofa_02/03`
  `throw_pillows_01` `side_table_01` `round_wooden_table_01` `tool_cart`
  `industrial_storage_cart` `cardboard_box_01` `wooden_ladder`
  `korean_fire_extinguisher_01` `WetFloorSign_01` `hand_truck`
  跑 `ls art/lib/model/` 看全表。
* 已有 **40 套 CC0 纹理**在 `art/lib/texture/`，用 `_kit.pbr(name, tex_id)` 建材质，
  或直接用 `mats_all()` 里已经配好的那批 key。
* **`import_model` 一定要给 `target_size` 或 `scale`**，并且看一眼有没有夹带
  多余物体（`drop=(...)`）—— 牛来那个 glb 里夹了一颗 2 米的球，
  不 drop 就会把归一化算歪，桌上多出一个白球（真事，见 memory）。
* 新下载的任何东西**必须登记许可**到 `art/lib/LICENSES.md`（见
  `memory/art-asset-folders.md`）。只收 CC0 / CC-BY；**不许**碰
  `art/lib/ref/niulai/`（那是电影版权素材，只给已经烤进去的海报用）。

---

## 4. 代码惯例（踩过的坑，别再踩）

* `box(name, size, ...)` 的 `size` 是**半尺寸**（half-extent）；`plane()` 也是半尺寸；
  `cyl()` / `cone()` 的 `h` 是**全深**。混了就会大一倍或小一半。
* Blender 的 euler 是 **XYZ 序**（`R = Rz@Ry@Rx`）。
* 每间屋一个函数，签名和收尾照 `build_cam.py`：

  ```python
  def f2_mgr():
      """经理办公室：……一句话说清这屋在讲什么。"""
      reset()
      M = mats_all()
      g, gl = group("room"), group("lights")
      W, D, H = ...                       # 从 G.rect("mgr") 换算
      room_shell(g, M, W, D, H, floor=..., wall="concrete")
      ...                                  # 家具、道具、开源模型
      three_light(g, M, gl, leds=[...], exits=[...], street=...)
      cctv((x, y, z), (lx, ly, lz), focal=20.0)   # 点击式漫游的机位
      return finish("f2_mgr", [ 地面槽位点... ])
  ```

* **相机前方净空**：`finish()` 里的 `clearance()` 会自检，报 `!! 镜头被挡住`
  就是镜头怼进柜子里了，挪相机不要挪柜子。
* 注释写**为什么**，不写这行代码在干什么。项目里全是中文注释，保持一致。

---

## 5. 文件与产出

* 建模脚本：`art/script/build_f2.py`（一个文件装 12 个房间函数 + `ROOMS` 表 +
  `build_one/build_all`，结构照抄 `build_cam.py`）。
  房间多的话细节层拆到 `art/script/detail_f2.py`。
* 渲染出图：`render("f2/<id>")` → `art/render/f2/<id>.png`
* 存档：`save_blend("f2/<id>")` → `art/blend/f2/<id>.blend`
* 分辨率 **1280x720**（全项目画面源统一尺寸，牛来手机的屏幕开口就是这个数）。
* **绝不手改 `2d/` 里的成品**，那是后期脚本的产出。

---

## 6. 12 个点位

id 和分区来自 `floor2f_geom.ROOMS`。括号里是我给的调性提示，**不是死的**，
但方向别偏：

| id | 名字 | 分区 | 调性 |
|---|---|---|---|
| `lobby` | 前台 / 电梯厅 | 中轴 | 空的前台、访客登记本、落地窗、路灯橙打进来 |
| `hub` | 中央路口 | 中轴 | 四叉口，指示牌，天花检修口 |
| `rest` | 休息室 | 中轴 | 沙发、微波炉、自动售货机、桌上没收的杯子 |
| `offw` | 集团员工办公室·西 | 西翼 | 大开间工位阵列，屏幕全灭，冷白灯带全开 |
| `mgr` | 经理办公室 | 西翼 | 单间，大桌、书柜、玻璃隔断朝走廊 |
| `corw` | 走廊·西 | 西翼 | 长廊，公告栏，冷白 |
| `stw` | 西楼梯厅 | 西翼 | 梯段、消防门、应急灯 |
| `fix` | 楼层维修室 | 东翼 | 配电箱、工具车、风管口 —— 这屋是"能干预建筑"的地方 |
| `offe` | 集团员工办公室·东 | 东翼 | 同西开间但**灯大半灭着**，只有应急绿 |
| `core` | 走廊·东 | 东翼 | 同西廊，应急绿 |
| `ste` | 东楼梯厅 | 东翼 | 同西梯厅 |
| `ele` | 电梯轿厢 | 中轴 | **复用 `start_room.glb` 里那台**，别重建 |

---

## 7. 交付前必须自己验的

1. `D:/blender.exe -b --python art/script/headless.py -- f2 <id>` 跑得通，不报错。
2. 渲出来的 PNG 是 1280x720，画面里**看得见东西**（不是全黑 / 全是一块柜子）。
3. `clearance()` 没报 `!! 镜头被挡住`。
4. 房间尺寸跟 `G.rect(id)` 对得上（打印出来比一遍）。
5. 用到的每个 `import_model` 都真的导进来了（`[_kit] 模型 X 没下到，跳过`
   这条打印出现就是没导进来，得处理）。
