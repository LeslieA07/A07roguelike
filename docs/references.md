# 开源参考（2026-12-24 检索）

以下仓库是查资料时核对过页面、仍然活跃的开源项目，用来参考**结构、数据与手感**，不是拿来直接抄代码。开工前先看各自许可证：GPL / CC-BY-SA 类项目里的代码不要直接复制进本项目。

## 横版动作 / 类银河恶魔城

| 项目 | 链接 | 规模与语言 | 可借鉴的点 |
| --- | --- | --- | --- |
| Dead Cells 官方样例与教程（deepnight） | https://github.com/deepnight | 小型 C# / Haxe 示例与文章 | 作者公开的行为树 / 攻击节奏 / 程序化关卡思路；官方博客有大量手感与关卡设计文章（在仓库 README 里找教程链接） |
| Godot Demo Projects | https://github.com/godotengine/godot-demo-projects | MIT，GDScript，官方维护 | `2d/platformer`：角色控制器、单向平台、镜头、动画状态切换的最小骨架，Godot 4.4 可直接打开运行 |
| HeartBeast 的 Godot 4 2D 动作教程系列 | 在 GitHub 搜索 `godot 4 action rpg tutorial` | 小型 GDScript 教学仓库 | 有限状态机、Hitbox/Hurtbox 分层、攻击判定窗口的最小实现 |

## Roguelike 生成与数据驱动

| 项目 | 链接 | 规模与语言 | 可借鉴的点 |
| --- | --- | --- | --- |
| Shattered Pixel Dungeon | https://github.com/00-Evan/shattered-pixel-dungeon | GPL-3.0，大型 Java | 物品、Buff（状态）/ 层数叠加、每层随机生成的可读实现 |
| Cataclysm: Dark Days Ahead | https://github.com/CleverRaven/Cataclysm-DDA | CC-BY-SA 3.0，大型 C++ | 数据驱动内容（JSON）、状态 / 变异系统如何与存档配合、mod 结构 |
| ZAngband | https://github.com/angband/zangband | C，传统 Roguelike | 经典地牢生成、怪物行为表 |

> 注意：以上三个 Roguelike 都是回合制，**不要照搬战斗循环**。我们要学的是生成、数据表、状态与存档的写法；战斗与换面 / 偏执的核心机制仍按本项目的 GDD 设计。

## 双形态 / 拼刀 / 弹反

这两类机制在开源作品里很少有成套的、可直接套用的实现。检索到的项目多是引擎、mod 加载器或随机化工具（例如 Sekiro 相关的 mod engine、randomizer），与写一个 2D 双形态武器系统关系不大。建议：

- 状态机 + 每个招式一份数据（前摇 / 判定窗口 / 后摇 / 可取消时间 / 削韧 / 香火收益），这是 Dead Cells 样例最值得学的一点。
- 拼刀和弹反在原型里先用时间窗与事件（`attack_started`、`parry_succeeded`）实现，等手感验证后再考虑动画资源。

## 搜索关键词（找新参考用）

`godot 4 2d platformer action roguelike`、`godot 4 hitscan melee state machine`、`godot 4 parry perfect block`、`godot 4 weapon stance switch`、`dead cells deepnight tutorial`。
