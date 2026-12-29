# dev-flow

分阶段、可验收、可交接的开发流程体系。按痛点路由到 15 个主题流程，每阶段必须交出仓库内文件并停下等确认；用机械门禁替代「保持一致」「注意性能」这类无法判定的句子。

当前版本：**2.5.0**（2026-12-29） · 回归：`bash tests/run.sh` → 171 通过 / 0 失败。

## 开源声明

**CC0 1.0 Universal / 公共领域**：无责、全商用、无需任何声明、放弃一切版权。可任意复制、修改、分发、出售、再许可，不要求署名，不提供任何担保，作者不承担任何责任。详见[开源声明.md](开源声明.md) 与 [LICENSE](LICENSE)。

## 安装（全 IDE 通用）

本仓库遵循标准 Agent Skills 规范（目录 + `SKILL.md` 含 YAML frontmatter + `references/` + `scripts/` + `assets/`），同一份文件可被 CodeBuddy、Claude Code、Cursor、Codex、Gemini CLI、Windsurf、OpenCode、GitHub Copilot 等支持该规范的 IDE / AI 编码助手直接加载调用，不绑定特定宿主。

**方式一：`skills` CLI 一键安装到所有已检测到的宿主（推荐）**

```bash
npx skills add wilsoniam/iamw-skill-dev
# 只看不装：npx skills add wilsoniam/iamw-skill-dev --list
# 指定宿主与全局：npx skills add wilsoniam/iamw-skill-dev --agent claude-code --global
```

**方式二：`openskills`（统一目录 + 同步更新）**

```bash
npx openskills install wilsoniam/iamw-skill-dev
npx openskills update
```

**方式三：手动克隆 / 软链接**

```bash
git clone https://github.com/wilsoniam/iamw-skill-dev.git ~/.agents/skills/dev-flow
# 再按宿主创建软链接，例如：
ln -s ~/.agents/skills/dev-flow ~/.codebuddy/skills/dev-flow
ln -s ~/.agents/skills/dev-flow ~/.claude/skills/dev-flow
```

各宿主用户级目录：CodeBuddy `~/.codebuddy/skills/`、Claude Code `~/.claude/skills/`、Cursor `~/.cursor/skills/`、OpenAI Codex `~/.codex/skills/`、Gemini CLI `~/.gemini/skills/`、Windsurf `~/.codeium/windsurf/skills/`、GitHub Copilot `~/.copilot/skills/`、OpenCode `~/.config/opencode/skill/`（单数）、Amp `~/.config/agents/skills/`、通用共享 `~/.agents/skills/`。项目级安装把上述路径换成项目根下对应的点目录即可。

**安装链路实测（2026-12-29，隔离临时目录，Node v20.18.1）**：

- 方式一：`npx skills@1.13.1 add wilsoniam/iamw-skill-dev --agent claude-code cursor codex gemini-cli -y` → 安装到 `.agents/skills/dev-flow`，并建立 `.claude/skills/dev-flow` 软链；`skills-lock.json` 锁到 commit `ef4e0a4`；安装副本 `bash tests/run.sh` → 139 通过 / 0 失败（对应远端 v2.4.0）。
- 方式二：`npx openskills@latest install wilsoniam/iamw-skill-dev -y` → 安装到 `.claude/skills/dev-flow`；安装副本 `bash tests/run.sh` → 139 通过 / 0 失败。
- 环境警告（不影响运行）：`skills@1.13.1` 要求 Node ≥22.20.0，当前 v20.18.1 报 `EBADENGINE`；`openskills` 报 JSON 模块实验性警告。

下文 `<skill-dir>` 指本 skill 的实际安装目录；脚本位于 `<skill-dir>/scripts/task.sh`，**执行时当前目录必须是项目根**（脚本用 `$PWD` 定位 `tasks/`）。

## 1 页快速上手

1. 开工第一件事：加载 `dev-flow` 技能，再跑现场恢复：

   ```bash
   bash <skill-dir>/scripts/task.sh preflight
   bash <skill-dir>/scripts/task.sh list active
   ```

   `preflight` 检查项目根、确定性端口段、`notes/` 忽略、台账、全局约定与工具链版本。首次进入项目可用 `task.sh init --gitignore` 建目录并把 `notes/` 写进 `.gitignore`。

2. 按路由表选主题流程（`references/02`~`16`），先判降级：能 L0 不 L1、能 L1 不 L2。每阶段产出文件后停下等确认，不连跑。

3. 产出分两个落点：

   - `notes/`：长期知识（设计、规范、ADR、复盘），**整目录 `.gitignore`**，另配备份；
   - `tasks/`：执行清单与 `INDEX.md` 台账，带 `T-<YYYYMMDD>-<主题>` 任务 ID，默认入库。

4. 收尾前跑机械检查：

   ```bash
   bash <skill-dir>/scripts/task.sh check
   bash <skill-dir>/scripts/task.sh evidence <产出文件>
   bash <skill-dir>/scripts/task.sh gate cols <产出文件> 2,3
   ```

   `evidence` 检查可复现命令、证据段、估计词与归因依据；`gate` 提供 `cols` / `grep` / `enum` / `paths` / `diff` 五种机械门禁检查，每份流程末尾「验证证据」小节给出对应实测命令。没测到写「未测 + 怎么测」，禁止估计值。

## 结构

```text
SKILL.md                          技能入口：路由表、硬规则、恢复现场、收尾
references/00-全局约定与开工检查.md 约定层：把项目自己的全局约定注入上下文
references/00-纪律.md              纪律层：事实 / 流程 / 改动 / 验收
references/01-上下文模板.md        上下文层：项目事实快照
references/02~16                  流程层：15 份主题流程与门禁
assets/                           各类产出一页骨架
scripts/task.sh                   机械工具（init/new/stage/done/check/port/preflight/evidence/gate/...）
tests/run.sh                      全命令回归矩阵
```

版本与改动留痕见 `references/99-变更记录.md`。
