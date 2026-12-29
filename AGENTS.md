# AGENTS.md

本仓库是标准 Agent Skills 包 `dev-flow`，唯一入口与规则真源是 [`SKILL.md`](SKILL.md)，本文件只做宿主发现与定位，不复制流程规则。

- 触发方式：按 `SKILL.md` frontmatter 的 `description` 自动匹配；任何遵循 Agent Skills 规范的 IDE / AI 编码助手均可直接加载。
- 路径约定：`<skill-dir>` = 本仓库安装目录；`bash <skill-dir>/scripts/task.sh ...` 必须在**项目根**执行（脚本用 `$PWD` 定位 `tasks/`）。
- 安装方式、各 IDE 用户级/项目级目录、回归命令见 [`README.md`](README.md)。
- 开源许可：CC0 1.0 Universal，见 [`开源声明.md`](开源声明.md) 与 [`LICENSE`](LICENSE)。
