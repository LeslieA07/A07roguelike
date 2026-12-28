# 主角分层动作资源目录

本目录由 `scripts/hero_art.gd` 与 `scripts/hero_anim.gd` 自动加载。当某动作尚未提供逐帧精灵表时，游戏会自动回退到 `hero_idle.png` 母版 + 整像素跑跳/持武姿态偏移，不阻塞运行。

## 支持的图层与动作名

1. **身体层（`body`）**：`idle`, `run`, `jump_up`, `jump_fall`, `dash`, `hurt`, `dead`
2. **顺面长柄斧武器层（`weapon_axe`）**：`idle`, `run`, `jump_up`, `jump_fall`, `charge`, `attack_light`, `attack_heavy`, `block`, `skill`, `dash`, `hurt`, `dead`
3. **逆面双刀武器层（`weapon_dual`）**：`idle`, `run`, `jump_up`, `jump_fall`, `charge`, `attack_light`, `attack_heavy`, `parry`, `skill`, `dash`, `hurt`, `dead`

## Aseprite / Pixelorama 导出与打包流程

1. 将散帧 PNG 导出到 `art/source/exports/<layer>/<clip>/`（例如 `art/source/exports/body/run/01.png` ... `06.png`）。
2. 运行打包脚本：

```powershell
python tools/pack_hero_anim.py
```

脚本会校验二值 Alpha（无抗锯齿半透明）、统一裁切公共透明边、生成横向精灵表与受击纯白遮罩 `*_flash.png`，并更新本目录的 `manifest.json`。

3. 重新运行 Godot 后，`Player` 与 `HubAvatar` 会自动切换到新的逐帧像素动画。
