# dev-flow

分阶段、可验收、可交接的开发流程体系。按痛点路由到 15 个主题流程，每阶段必须交出仓库内文件并停下等确认；用机械门禁替代「保持一致」「注意性能」这类无法判定的句子。

当前版本：**2.1.0**（2026-12-29） · 回归：`bash tests/run.sh` → 133 通过 / 0 失败。

## 开源声明

**CC0 1.0 Universal / 公共领域**：无责、全商用、无需任何声明、放弃一切版权。可任意复制、修改、分发、出售、再许可，不要求署名，不提供任何担保，作者不承担任何责任。详见[开源声明.md](开源声明.md) 与 [LICENSE](LICENSE)。

## 安装

把本仓库放到用户级技能目录（所有项目可用）：

```bash
git clone https://github.com/wilsoniam/iamw-skill-dev.git ~/.codebuddy/skills/dev-flow
```

脚本位于 `~/.codebuddy/skills/dev-flow/scripts/task.sh`，**执行时当前目录必须是项目根**（脚本用 `$PWD` 定位 `tasks/`）。

## 1 页快速上手

1. 开工第一件事：加载 `dev-flow` 技能，再跑现场恢复：

   ```bash
   bash ~/.codebuddy/skills/dev-flow/scripts/task.sh preflight
   bash ~/.codebuddy/skills/dev-flow/scripts/task.sh list active
   ```

   `preflight` 检查项目根、确定性端口段、`notes/` 忽略、台账、全局约定与工具链版本。首次进入项目可用 `task.sh init --gitignore` 建目录并把 `notes/` 写进 `.gitignore`。

2. 按路由表选主题流程（`references/02`~`16`），先判降级：能 L0 不 L1、能 L1 不 L2。每阶段产出文件后停下等确认，不连跑。

3. 产出分两个落点：

   - `notes/`：长期知识（设计、规范、ADR、复盘），**整目录 `.gitignore`**，另配备份；
   - `tasks/`：执行清单与 `INDEX.md` 台账，带 `T-<YYYYMMDD>-<主题>` 任务 ID，默认入库。

4. 收尾前跑机械检查：

   ```bash
   bash ~/.codebuddy/skills/dev-flow/scripts/task.sh check
   bash ~/.codebuddy/skills/dev-flow/scripts/task.sh evidence <产出文件>
   ```

   `evidence` 检查可复现命令、证据段、估计词与归因依据；没测到写「未测 + 怎么测」，禁止估计值。

## 结构

```text
SKILL.md                          技能入口：路由表、硬规则、恢复现场、收尾
references/00-全局约定与开工检查.md 约定层：把项目自己的全局约定注入上下文
references/00-纪律.md              纪律层：事实 / 流程 / 改动 / 验收
references/01-上下文模板.md        上下文层：项目事实快照
references/02~16                  流程层：15 份主题流程与门禁
assets/                           各类产出一页骨架
scripts/task.sh                   机械工具（init/new/stage/done/check/port/preflight/evidence/...）
tests/run.sh                      全命令回归矩阵
```

版本与改动留痕见 `references/99-变更记录.md`。
