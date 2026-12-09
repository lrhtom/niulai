# `art/blend/` — Blender 源文件

**一句话规则：一个 .blend = 一个可独立渲染的目标，文件名 = 它渲出来的那张图的名字。**

```
_lib/                    共享库，自己不渲染，被别的 .blend 用 Link/Append 引用
  materials.blend          全部 PBR 材质（mat_ 前缀）
  lighting.blend           灯光预设（rig_ 前缀）
  props.blend              可复用道具（prop_ 前缀）：桌子/椅子/风扇/海报/纸箱…
  animatronic_base.blend   玩具熊通用底模 + 骨架，5 只角色都从它派生

office/
  office.blend             办公室主视角。同一个场景内用 Collection 开关渲出 6 张：
                             room / blackout / door_left_open|closed / door_right_open|closed / light_left|right
cam/
  cam01_stage.blend        ← 文件名严格 = texture/cam/<同名>.png
  cam02_dining.blend
  …                        共 11 个
char/
  marlow.blend             ← 一个角色一个文件，内含 9 个姿势的 Pose Marker
  cinder.blend
  puddle.blend
  ollie.blend
  hollow.blend
jumpscare/
  jumpscare.blend          5 只 × 3 帧，共用一套贴脸相机和闪光灯
prop/
  <道具名>.blend           单独建模中的道具，做完就合并进 _lib/props.blend
screen/
  title.blend              标题 / 夜晚过场 / 胜利 / GameOver 的 3D 底图（文字另外用 SVG 叠）
```

## 死规矩

1. **`.blend` 不是最终产物**，渲染输出去 `art/render/`，压完才进 `texture/`。
2. **能用脚本生成的就不要手搓**。每个 .blend 都要有对应的 `art/script/build_<名字>.py`，
   手在 Blender 里调完参数后，把参数回写进脚本，保证随时能一键重建。
3. **外部素材一律 Pack 或放 `art/lib/`**，不许链接到 D 盘别的地方，否则换机器就断链。
4. 单位统一：**1 Blender unit = 1 米**，场景原点在房间地面中心，+Y 是"玩家看向的方向"。
5. 渲染尺寸照 `art/script/_lib.py` 里的 `SIZES` 表，不许在 .blend 里随手改分辨率。
