# AGENTS.md

## 协作约定

- 本项目已关联 GitHub：<https://github.com/LeslieA07/A07roguelike>，远程名为 `origin`，默认分支 `main`（本地 `main` 跟踪 `origin/main`）。
- **每次开发或更新后都必须推送到 GitHub**：先在本地完成并验证（至少运行 `tests/smoke_test.gd` 冒烟测试），再 `git add -A`、`git commit -m "..."`、`git push origin main`，不要留下未推送的本地提交。
- 提交前确认 `.tools/`、`.godot/` 等本地环境目录仍在 `.gitignore` 中，不要把便携版 Godot 引擎或缓存提交进去。

## 技能库（awesome-gamedev-agent-skills）

- For any game-development task, load the `router` skill first and follow the skill it points to.
- 技能库先以 `router` 为入口；本机项目固定 Godot 4.4.1，技能库以 Godot 4.8 为验证基线，采纳示例 API 前先确认 4.4.1 支持。
