# nexttutor · AI 扩展包

交互式 Next.js 教程 `nexttutor` 的 3.1 版，以及可选的 **AI 扩展包**（第四篇，第 21–25 章）。
核心 20 章 / 104 课与 3.0 行为一致；扩展包只在启用后才出现，不需要任何 AI 密钥即可构建、部署、通过判题。

> 状态：核心接缝与第 21 章（接入模型，5 课）已完成；第 22–25 章进行中。详见 [docs/PLAN.md](docs/PLAN.md)。

## 使用

把 `nexttutor` 与 `nexttutor-pack-ai` 放在同一目录：

```bash
chmod +x nexttutor
./nexttutor packs              # 列出扩展包
./nexttutor pack enable ai     # 启用 (状态保存在 ~/.config/nexttutor/packs.env, 不进项目)
./nexttutor --level 4          # 进入第四篇 (需要已按核心课程建好项目)
./nexttutor pack disable ai    # 停用 (项目文件与进度保留)
```

AI 密钥用 `./nexttutor config` 配置，只存在 `~/.config/nexttutor/accounts.env`，不进项目、不进 git。

## 测试

```bash
tests/t1.sh   # 未启用扩展包: --list / --chapters / --lint / 离线 --selftest 与 3.0 黄金文件逐项一致
tests/t2.sh   # 核心 + 扩展包: 离线 --selftest --pack ai
```

未覆盖：`--selftest --real`（真实构建）、zsh 练习 shell、三平台部署。

## 目录

| 路径 | 说明 |
| --- | --- |
| `nexttutor` | 核心脚本 3.1 |
| `nexttutor-pack-ai` | AI 扩展包 |
| `patches/nexttutor-3.0-to-3.1.patch` | 核心改动（接缝 S1–S8） |
| `docs/PLAN.md` | 方案、P0 核实记录与进度 |
| `tests/` | T1 / T2 与 3.0 黄金文件 |
