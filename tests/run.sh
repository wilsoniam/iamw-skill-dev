#!/usr/bin/env bash
# dev-flow 回归测试：task.sh 全命令矩阵（正常 + 异常路径）。
# 跑法：bash tests/run.sh（任意目录均可；测试在临时目录里跑，结束自动清理）
# 新增 task.sh 行为时先在这里加用例再改脚本 —— skill 要求项目有测试，自己也一样。
set -u

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TASK="$SELF_DIR/../scripts/task.sh"

PASS=0; FAIL=0
say() { printf '\n## %s\n' "$*"; }
ok()  { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); printf '  [失败] %s\n' "$*" >&2; }

expect_ok() { # 期望退出码 0
  if out="$("$@" 2>&1)"; then ok; else bad "应成功却失败：$* → $out"; fi
}
expect_fail() { # 期望非 0
  if out="$("$@" 2>&1)"; then bad "应失败却成功：$*"; else ok; fi
}
expect_grep() { # 期望输出包含子串：expect_grep "子串" 命令...
  want="$1"; shift
  out="$("$@" 2>&1)"; rc=$?
  case "$out" in
    *"$want"*) ok ;;
    *) bad "输出应含「${want}」（rc=${rc}）：$* → $(printf '%s' "$out" | head -1)" ;;
  esac
}
expect_not_grep() { # 期望输出不含子串：expect_not_grep "子串" 命令...
  want="$1"; shift
  out="$("$@" 2>&1)"; rc=$?
  case "$out" in
    *"$want"*) bad "输出不应含「${want}」（rc=${rc}）：$*" ;;
    *) ok ;;
  esac
}
drop_index_line() { # 从台账删一行：drop_index_line <ID>
  grep -vF "| $1 |" tasks/INDEX.md > tasks/INDEX.md.tmp && mv tasks/INDEX.md.tmp tasks/INDEX.md
}

T="$(mktemp -d "${TMPDIR:-/tmp}/devflow-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT
cd "$T" || exit 1

## 零、静态检查：$var 后不许紧跟非 ASCII（bash 3.2 会把中文字节并入变量名）
say "静态检查：变量引用紧邻中文必须用花括号（\${var}）"
if LC_ALL=C grep -nE '\$[A-Za-z_][A-Za-z0-9_]*[^ -~]' "$TASK" "$SELF_DIR/run.sh"; then
  bad "上面这些行的 \$var 后紧跟非 ASCII 字符，改成 \${var}（否则 bash 3.2 报 unbound variable）"
else
  ok
fi

say "所有流程门禁都标了类型（[机械]/[抽样]/[人工]）"
if LC_ALL=C grep -rn '^\*\*门禁\*\*：' "$SELF_DIR/../references/" 2>/dev/null; then
  bad "上面这些门禁没打类型标签（照 00-总览「新增主题」第 3 条补）"
else
  ok
fi

say "门禁分布与总览登记数字一致"
real_m="$(grep -rho '\*\*门禁 \[机械\]\*\*' "$SELF_DIR/../references/" | wc -l | tr -d ' ')"
real_s="$(grep -rho '\*\*门禁 \[抽样\]\*\*' "$SELF_DIR/../references/" | wc -l | tr -d ' ')"
real_h="$(grep -rho '\*\*门禁 \[人工\]\*\*' "$SELF_DIR/../references/" | wc -l | tr -d ' ')"
book_m="$(sed -n 's/.*机械 \([0-9][0-9]*\) \/ 抽样 \([0-9][0-9]*\) \/ 人工 \([0-9][0-9]*\).*/\1/p' "$SELF_DIR/../references/00-总览与命名规范.md" | tail -1)"
book_s="$(sed -n 's/.*机械 \([0-9][0-9]*\) \/ 抽样 \([0-9][0-9]*\) \/ 人工 \([0-9][0-9]*\).*/\2/p' "$SELF_DIR/../references/00-总览与命名规范.md" | tail -1)"
book_h="$(sed -n 's/.*机械 \([0-9][0-9]*\) \/ 抽样 \([0-9][0-9]*\) \/ 人工 \([0-9][0-9]*\).*/\3/p' "$SELF_DIR/../references/00-总览与命名规范.md" | tail -1)"
[ "$real_m/$real_s/$real_h" = "$book_m/$book_s/$book_h" ] && ok || bad "门禁分布实测 $real_m/$real_s/$real_h 与总览登记 $book_m/$book_s/$book_h 不一致"

say "SKILL.md 版本号与变更记录末行一致"
skill_ver="$(sed -n 's/^版本：\([0-9.]*\).*/\1/p' "$SELF_DIR/../SKILL.md" | tail -1)"
log_ver="$(grep -E '^\| [0-9]+\.[0-9]+(\.[0-9]+)? \|' "$SELF_DIR/../references/99-变更记录.md" | tail -1 | sed -n 's/^| \([0-9.]*\) |.*/\1/p')"
[ -n "$skill_ver" ] && [ "$skill_ver" = "$log_ver" ] && ok || bad "SKILL.md 版本（${skill_ver}）与变更记录末行（${log_ver}）不一致"

say "SKILL.md frontmatter 符合 Agent Skills 规范且不绑定宿主"
if grep -q '^name: dev-flow$' "$SELF_DIR/../SKILL.md" && grep -q '^description: ' "$SELF_DIR/../SKILL.md" && grep -q '<skill-dir>' "$SELF_DIR/../SKILL.md"; then ok; else
  bad "SKILL.md 缺 name/description/<skill-dir> 宿主无关路径约定"
fi

say "AGENTS.md 存在且指向唯一入口 SKILL.md"
if [ -f "$SELF_DIR/../AGENTS.md" ] && grep -q 'SKILL.md' "$SELF_DIR/../AGENTS.md"; then ok; else
  bad "缺 AGENTS.md 或未指向 SKILL.md（多 IDE 发现入口）"
fi

say "文档与脚本不把命令绑定到 CodeBuddy 宿主路径"
if LC_ALL=C grep -rnE '(bash|exec bash) (~|\$HOME)/\.codebuddy/skills/dev-flow' "$SELF_DIR/.." --exclude-dir=.git --exclude='99-变更记录.md' --exclude='run.sh' 2>/dev/null; then
  bad "上面这些命令仍绑定 CodeBuddy 路径，改用 <skill-dir> 或 SELF_DIR"
else
  ok
fi

say "约定层登记浏览器自动化无干扰模式"
if grep -q '^| 浏览器自动化 |.*无干扰模式' "$SELF_DIR/../references/00-全局约定与开工检查.md"; then ok; else
  bad "约定层缺「浏览器自动化 / 无干扰模式」行（全局记忆已确认，须同步注入项目上下文）"
fi

say "参照样例路径无失效的 docs/ui-channel-rust.html 引用"
if LC_ALL=C grep -rn 'mapit/mapit.media/docs/ui-channel-rust.html' "$SELF_DIR/.." --exclude-dir=.git --exclude='99-变更记录.md' --exclude='run.sh' 2>/dev/null; then
  bad "上面这些行仍指向已迁入 notes/ 的旧样例路径"
else
  ok
fi

## 零之二、触发链静态检查（路由表 ↔ 流程文件 ↔ description）
SKILL_DOC="$SELF_DIR/../SKILL.md"
OVERVIEW_DOC="$SELF_DIR/../references/00-总览与命名规范.md"

say "路由表覆盖全部流程文件，且无死链"
routed="$(sed -n '/^| 用户的现象/,/^$/p' "$SKILL_DOC" | sed -n 's/.*references\/\([0-9][0-9]-流程-[^`]*\.md\).*/\1/p' | sort)"
actual="$(cd "$SELF_DIR/../references" && ls [0-9][0-9]-流程-*.md | sort)"
if [ -n "$routed" ] && [ "${routed}" = "${actual}" ]; then ok; else
  bad "路由表与流程文件不一致：routed=$(printf '%s' "${routed}" | tr '\n' ' ') / actual=$(printf '%s' "${actual}" | tr '\n' ' ')"
fi

say "description 主题名与总览流程清单一致"
desc_names="$(sed -n 's/^description: [^（]*（\([^）]*\)）.*/\1/p' "$SKILL_DOC" | tr '、' '\n' | sort)"
overview_names="$(sed -n 's/^| [0-9][0-9] | \[\([^]]*\)\]([0-9][0-9]-流程-.*/\1/p' "$OVERVIEW_DOC" | sort)"
if [ -n "$desc_names" ] && [ "${desc_names}" = "${overview_names}" ]; then ok; else
  bad "description 主题名与总览不一致：desc=$(printf '%s' "${desc_names}" | tr '\n' ' ') / overview=$(printf '%s' "${overview_names}" | tr '\n' ' ')"
fi

say "description 含高频触发原话与不适用边界"
desc_line="$(sed -n 's/^description: //p' "$SKILL_DOC")"
for phrase in 报线上异常 说系统慢 要重构 要修\ bug 代码审查 整理一下文档 检查台账 不适用于; do
  case "$desc_line" in
    *"$phrase"*) ok ;;
    *) bad "description 缺触发词或边界「${phrase}」" ;;
  esac
done

say "每份流程都写了「> 触发场景：」"
flow_total="$(ls "$SELF_DIR"/../references/[0-9][0-9]-流程-*.md | wc -l | tr -d ' ')"
flow_tagged="$(grep -l '^> 触发场景：' "$SELF_DIR"/../references/[0-9][0-9]-流程-*.md | wc -l | tr -d ' ')"
if [ "$flow_total" = "$flow_tagged" ] && [ "$flow_total" -gt 0 ]; then ok; else
  bad "有流程缺 > 触发场景：声明（${flow_tagged}/${flow_total}）"
fi

say "每份流程都有统一「验证证据（收尾必跑）」小节"
ev_total="$(grep -l '^## 验证证据（收尾必跑）' "$SELF_DIR"/../references/[0-9][0-9]-流程-*.md | wc -l | tr -d ' ')"
if [ "$flow_total" = "$ev_total" ] && [ "$flow_total" -gt 0 ]; then ok; else
  bad "有流程缺验证证据小节（${ev_total}/${flow_total}）"
fi

say "机械门禁行已接入 task.sh 可执行命令（≥20 条）"
gate_lines="$(grep -rh '^\*\*门禁 \[机械\]\*\*' "$SELF_DIR"/../references/ | grep -c 'task\.sh ' || true)"
if [ "${gate_lines:-0}" -ge 20 ]; then ok; else
  bad "接入 task.sh 命令的机械门禁仅 ${gate_lines} 条（期望 ≥20）"
fi

say "SKILL.md 与 task.sh usage 登记 gate 命令"
if grep -q 'gate <模式>' "$SELF_DIR/../scripts/task.sh" && grep -q 'gate <模式>' "$SKILL_DOC"; then ok; else
  bad "SKILL.md 或 task.sh usage 未登记 gate 命令"
fi

say "12c 设计稿 9 节清单存在且被 12 引用"
if [ -f "$SELF_DIR/../references/12c-设计稿9节清单.md" ] && grep -q '12c-设计稿9节清单.md' "$SELF_DIR/../references/12-流程-视觉设计与设计系统.md"; then ok; else
  bad "12c 缺失或 12 正文未指路"
fi

## 一、init / new / stage / list
say "init 建目录与台账"
expect_ok bash "$TASK" init
[ -f tasks/INDEX.md ] && ok || bad "缺 tasks/INDEX.md"

say "new 正常（改动 + 02 流程）"
expect_ok bash "$TASK" new 改动 观测打点 --flow "02 可观测性与SLO / 阶段 2" --ref 无
[ -f tasks/改动-观测打点.md ] && ok || bad "缺任务文件"

say "new 非法类型被拒"
expect_fail bash "$TASK" new 玩耍 主题

say "new 同主题重复被拒"
expect_fail bash "$TASK" new 改动 观测打点 --flow "02 可观测性与SLO / 阶段 2"

say "new 未知参数被拒"
expect_fail bash "$TASK" new 改动 别的 --flow "02 x / 阶段 1" --extra

say "new 主题名含空格/斜杠被拒"
expect_fail bash "$TASK" new 改动 "带 空格" --flow "05 重构与代码质量 / 阶段 1"
expect_fail bash "$TASK" new 改动 "带/斜杠" --flow "05 重构与代码质量 / 阶段 1"

say "stage 非数字阶段号被拒"
expect_fail bash "$TASK" stage 改动 观测打点 abc

say "stage 推进并写文件头"
expect_ok bash "$TASK" stage 改动 观测打点 3 "等你确认时间线"
expect_grep "上次停在：" sed -n "s/^上次停在：/上次停在：/p" tasks/改动-观测打点.md

say "stage 不存在的任务被拒"
expect_fail bash "$TASK" stage 改动 不存在 2

say "list active 只看进行中"
expect_grep "观测打点" bash "$TASK" list active
expect_grep "进行中" bash "$TASK" list active

say "check 全绿（合法任务）"
expect_ok bash "$TASK" check

## 二、流程↔类型映射校验
say "check 抓流程↔类型不匹配（需求文件挂 04 流程）"
expect_ok bash "$TASK" new 需求 挂错流程 --flow "04 性能治理 / 阶段 1"
expect_grep "流程↔类型不匹配" bash "$TASK" check
expect_grep "处置：" bash "$TASK" check
expect_grep "处置原则" bash "$TASK" check
rm tasks/需求-挂错流程.md; drop_index_line "T-$(date +%Y%m%d)-挂错流程"

say "check 抓「11 不建清单」"
expect_ok bash "$TASK" new 改动 不该建 --flow "11 知识沉淀与代码地图 / 阶段 1"
expect_grep "不建任务清单" bash "$TASK" check
rm tasks/改动-不该建.md; drop_index_line "T-$(date +%Y%m%d)-不该建"

say "check 抓「16 代码审查也不建清单」"
expect_ok bash "$TASK" new 改动 审查不该建 --flow "16 代码审查 / 阶段 1"
expect_grep "不建任务清单" bash "$TASK" check
rm tasks/改动-审查不该建.md; drop_index_line "T-$(date +%Y%m%d)-审查不该建"

say "check 抓未知流程编号"
expect_ok bash "$TASK" new 改动 新流程 --flow "17 未来主题 / 阶段 1"
expect_grep "未知流程编号" bash "$TASK" check
rm tasks/改动-新流程.md; drop_index_line "T-$(date +%Y%m%d)-新流程"
expect_ok bash "$TASK" check

## 三、done / drop / 归档
say "done 带状态后缀"
expect_ok bash "$TASK" done 改动 观测打点 "有残留项"
expect_grep "已完成（有残留项）" sed -n "s/^状态：//p" tasks/done/*.md
expect_grep "已完成（有残留项）" bash "$TASK" list

say "done 不存在的任务被拒"
expect_fail bash "$TASK" done 改动 观测打点

say "drop 带作废原因"
expect_ok bash "$TASK" new 任务 尖峰 --flow "04 性能治理 / 阶段 3" --ref 无
expect_ok bash "$TASK" drop 任务 尖峰 "验证无收益，结论进 ADR"
expect_grep "作废（验证无收益" sed -n "s/^状态：//p" tasks/done/*尖峰*.md
expect_ok bash "$TASK" check

## 四、check 抓损坏场景
say "check 抓缺字段（删「上次停在」行）"
expect_ok bash "$TASK" new 改动 缺字段 --flow "05 重构与代码质量 / 阶段 1"
sed "/^上次停在：/d" tasks/改动-缺字段.md > tasks/改动-缺字段.md.tmp && mv tasks/改动-缺字段.md.tmp tasks/改动-缺字段.md
expect_grep "上次停在" bash "$TASK" check
rm tasks/改动-缺字段.md; drop_index_line "T-$(date +%Y%m%d)-缺字段"

say "check 抓孤儿清单（删台账行）"
expect_ok bash "$TASK" new 改动 孤儿 --flow "08 测试与交付 / 阶段 2"
drop_index_line "T-$(date +%Y%m%d)-孤儿"
expect_grep "台账里没有这一行" bash "$TASK" check
rm tasks/改动-孤儿.md

say "check 抓坏台账（产出文件指向不存在路径）"
expect_ok bash "$TASK" new 改动 坏台账 --flow "10 前端体验 / 阶段 1"
sed "s|tasks/改动-坏台账.md|tasks/改动-幽灵.md|" tasks/INDEX.md > tasks/INDEX.md.tmp && mv tasks/INDEX.md.tmp tasks/INDEX.md
expect_grep "台账指向的文件不存在" bash "$TASK" check
drop_index_line "T-$(date +%Y%m%d)-坏台账"
rm tasks/改动-坏台账.md
expect_ok bash "$TASK" check

## 五、verify-msg
say "verify-msg 合格"
printf 'fix(入队): 同一请求并发触发两次入队\n\n加请求级去重键。\n\n任务：T-20261031-重复入队\n' > msg-ok.txt
expect_ok bash "$TASK" verify-msg msg-ok.txt

say "verify-msg 首行格式不对"
printf '修了个bug\n\n任务：T-20261031-x\n' > msg-bad1.txt
expect_fail bash "$TASK" verify-msg msg-bad1.txt
expect_grep "首行应为" bash "$TASK" verify-msg msg-bad1.txt

say "verify-msg 缺任务行"
printf 'fix(x): y\n\n没有任务行\n' > msg-bad2.txt
expect_fail bash "$TASK" verify-msg msg-bad2.txt
expect_grep "正文缺" bash "$TASK" verify-msg msg-bad2.txt

say "verify-msg 紧急止血例外"
printf 'fix(止血): 先限流兜底\n\n任务：紧急（止血，24h 内补记）\n' > msg-urgent.txt
expect_ok bash "$TASK" verify-msg msg-urgent.txt

say "verify-msg：无 tasks/INDEX.md 台账时跳过任务 ID 校验"
mkdir -p noledger
printf 'chore(x): 只有首行\n\n正文\n' > noledger/m.txt
expect_ok sh -c "cd noledger && bash '$TASK' verify-msg m.txt"
expect_grep "跳过任务 ID 校验" sh -c "cd noledger && bash '$TASK' verify-msg m.txt"

## 六、hook
say "hook 打印安装命令"
expect_grep "commit-msg" bash "$TASK" hook
expect_grep "verify-msg" bash "$TASK" hook
expect_grep "$(cd "$(dirname "$TASK")" && pwd)/task.sh" bash "$TASK" hook

## 七、notes 体检（唯一知识根）
say "notes 体检点名未登记文件"
printf '# 诊断：示例\n' > notes/诊断-示例.md
expect_grep "未登记进 notes/INDEX.md" bash "$TASK" notes
expect_grep "共 1 份文档" bash "$TASK" notes

say "登记后不再点名"
printf '# 文档索引\n\n| 文件 | 类型 |\n|---|---|\n| notes/诊断-示例.md | 诊断 |\n' > notes/INDEX.md
expect_grep "共 1 份文档，0 份未登记" bash "$TASK" notes

say "根目录同类 ≥3 份给出子目录建议"
printf '# a\n' > notes/设计-a.md
printf '# b\n' > notes/设计-b.md
printf '# c\n' > notes/设计-c.md
printf '# 文档索引\n\n| notes/诊断-示例.md |\n| notes/设计-a.md |\n| notes/设计-b.md |\n| notes/设计-c.md |\n' > notes/INDEX.md
expect_grep "建议建 notes/设计/" bash "$TASK" notes
expect_grep "共 4 份文档，0 份未登记" bash "$TASK" notes

say "init 建 notes/ 与 notes/adr/ 并提示 gitignore"
rm -rf fresh && mkdir fresh
expect_grep "notes/adr/" sh -c "cd fresh && bash '$TASK' init"
[ -d fresh/notes/adr ] && ok || bad "init 没有建 fresh/notes/adr/"
expect_grep "gitignore" sh -c "cd fresh && bash '$TASK' init"
[ -d fresh/docs ] && bad "init 不应再建 docs/" || ok
rm -rf fresh

say "init --gitignore 写入 notes/ 且幂等"
rm -rf gi && mkdir gi
expect_grep "已把 notes/ 追加进 .gitignore" sh -c "cd gi && bash '$TASK' init --gitignore"
grep -qxF 'notes/' gi/.gitignore && ok || bad ".gitignore 缺少 notes/ 行"
expect_grep "已含 notes/" sh -c "cd gi && bash '$TASK' init --gitignore"
[ "$(grep -cxF 'notes/' gi/.gitignore)" = "1" ] && ok || bad ".gitignore 出现重复的 notes/ 行"
printf '/notes/\n' > gi/.gitignore
expect_grep "已含 notes/" sh -c "cd gi && bash '$TASK' init --gitignore"
rm -rf gi

say "init 默认不动 .gitignore，未知参数被拒"
rm -rf gi2 && mkdir gi2
expect_ok sh -c "cd gi2 && bash '$TASK' init"
[ -f gi2/.gitignore ] && bad "默认 init 不应创建 .gitignore" || ok
expect_fail sh -c "cd gi2 && bash '$TASK' init --bogus"
rm -rf gi2

say "旧的 docs 子命令已移除（统一到 notes 单根）"
expect_fail bash "$TASK" docs

say "notes 体检：超期未更新与无文件头日期"
printf '# 旧文档\n\n- 日期：2020-01-01\n' > notes/诊断-旧.md
expect_grep "天未更新" bash "$TASK" notes
printf '# 无日期文档\n\n没有日期字段\n' > notes/诊断-无日期.md
expect_grep "无文件头日期" bash "$TASK" notes

say "notes 体检：INDEX 中的已作废行被列出"
printf '# 文档索引\n\n| 文件 | 状态 |\n|---|---|\n| notes/诊断-旧.md | 已作废 |\n' > notes/INDEX.md
expect_grep "notes/诊断-旧.md | 已作废" bash "$TASK" notes

say "notes 体检：审查-*.md 是合法类型（16 的产出）"
printf '# 审查：示例\n\n- 审查日期：2026-10-01\n' > notes/审查-示例.md
expect_not_grep "类型未登记 [审查-示例]" bash "$TASK" notes
rm notes/审查-示例.md

say "notes 体检：类型未登记被点名"
printf '# 乱命名\n\n- 日期：2026-10-01\n' > notes/随便一个.md
expect_grep "类型未登记" bash "$TASK" notes

say "NOTES_STRICT=1：有问题按失败退出"
expect_fail env NOTES_STRICT=1 bash "$TASK" notes

say "NOTES_STRICT=1：干净目录通过"
rm -rf notes && mkdir -p notes
printf '# 代码地图\n\n- 日期：2026-10-01\n' > notes/代码地图.md
printf '# 索引\n\n| notes/代码地图.md |\n' > notes/INDEX.md
expect_ok env NOTES_STRICT=1 bash "$TASK" notes

## 八、migrate 与台账依据校验
say "check 报台账「依据」列死链"
rm -rf mig && mkdir -p mig/tasks mig/notes
printf '# 台账\n\n| ID | 流程/阶段 | 主题 | 状态 | 起 | 止 | 产出文件 | 依据 |\n|---|---|---|---|---|---|---|---|\n| T-20260101-a | 13 功能开发 / 阶段 1 | a | 进行中 | 2026-01-01 |  | tasks/需求-a.md | docs/立项-a.md |\n' > mig/tasks/INDEX.md
printf '# 需求：a\n\n任务 ID：T-20260101-a\n流程：13 功能开发 / 阶段 1\n状态：进行中\n当前阶段：1\n上次停在：2026-01-01 阶段 1\n依据：docs/立项-a.md\n起：2026-01-01   止：\n' > mig/tasks/需求-a.md
expect_grep "台账「依据」指向的文件不存在" sh -c "cd mig && bash '$TASK' check"

say "migrate 默认只报告，不改文件"
expect_grep "docs/立项-a.md" sh -c "cd mig && bash '$TASK' migrate"
grep -q "docs/" mig/tasks/INDEX.md && ok || bad "migrate 默认不应改文件"

say "migrate --write 改写台账与文件头"
expect_grep "已改写" sh -c "cd mig && bash '$TASK' migrate --write"
grep -q "notes/立项-a.md" mig/tasks/INDEX.md && ok || bad "台账未改写"
grep -q "notes/立项-a.md" mig/tasks/需求-a.md && ok || bad "文件头未改写"

say "migrate 不误伤外部样例路径"
printf '# 设计规范：a\n\n参照 mapit/mapit.media/docs/ui-x.html\n' > mig/notes/设计规范-a.md
expect_grep "没有需要迁移" sh -c "cd mig && bash '$TASK' migrate"

say "migrate 未知参数被拒"
expect_fail sh -c "cd mig && bash '$TASK' migrate --force"

## 九、端口段（纪律第 16 条）
say "port 打印本项目端口段与偏移表"
expect_grep "端口段" bash "$TASK" port
expect_grep "禁用默认值" bash "$TASK" port
expect_grep "前端 dev server" bash "$TASK" port

say "port 拒绝特权端口、禁用端口、非数字"
expect_fail bash "$TASK" port 80
expect_fail bash "$TASK" port 5173
expect_fail bash "$TASK" port abc

say "port 接受段内端口并给出占用结论"
pbase="$(bash "$TASK" port | sed -n 's/^端口段：\([0-9]*\) .*/\1/p')"
[ -n "$pbase" ] && ok || bad "解析不到端口段基址"
expect_grep "在本项目端口段" bash "$TASK" port "$pbase"

## 十、设计稿自检（ui）
say "ui 报占位符、提示文字、外链"
printf '<html><body>{{主题}}<span class="sub">提示</span><a href="https://x">x</a>Lorem</body></html>' > uibad.html
expect_fail bash "$TASK" ui uibad.html
expect_grep "占位符" bash "$TASK" ui uibad.html
expect_grep "提示文字" bash "$TASK" ui uibad.html
expect_grep "外链" bash "$TASK" ui uibad.html

say "ui 通过只有 token 的干净稿"
printf '<html><head><style>:root{--bg:#f7f9fc;--fg:#1a1f26}body{background:var(--bg);color:var(--fg)}</style></head><body>真实内容</body></html>' > uigood.html
expect_ok bash "$TASK" ui uigood.html

say "ui 抓裸色值与未定义 token"
printf '<html><head><style>:root{--bg:#fff}body{color:var(--nope);border:1px solid #ccc}</style></head><body>x</body></html>' > uiundef.html
expect_fail bash "$TASK" ui uiundef.html
expect_grep "没定义" bash "$TASK" ui uiundef.html
expect_grep "裸色值" bash "$TASK" ui uiundef.html

say "ui 文件不存在时报错"
expect_fail bash "$TASK" ui 不存在的.html

## 十一、开工检查（preflight）与证据自检（evidence）
rm -rf notes .gitignore
say "preflight 无 notes 时提示 init 且端口段可见"
expect_grep "端口段" bash "$TASK" preflight
expect_grep "task.sh init --gitignore" bash "$TASK" preflight

say "preflight notes/ 存在但未忽略时报错"
mkdir -p notes
printf '# 索引\n' > notes/INDEX.md
expect_fail bash "$TASK" preflight
expect_grep "未忽略 notes" bash "$TASK" preflight

say "preflight 已忽略 notes/ 且上下文有全局约定时通过"
printf 'notes/\n' > .gitignore
printf '# 上下文\n- 全局约定适用项：Rust 1.99.1\n' > notes/AI-上下文-a.md
expect_ok bash "$TASK" preflight
expect_grep "全局约定适用项" bash "$TASK" preflight

say "preflight 上下文缺全局约定适用项时报错"
printf '# 上下文\n- 技术栈：Rust\n' > notes/AI-上下文-a.md
expect_fail bash "$TASK" preflight
expect_grep "全局约定适用项" bash "$TASK" preflight

say "evidence 通过含命令与证据段的产出"
printf '# 诊断\n\n验证：bash scripts/check.sh 全绿。\n' > evgood.md
expect_ok bash "$TASK" evidence evgood.md

say "evidence 拒绝无命令无证据段"
printf '# 诊断\n\n性能提升很多。\n' > evbad.md
expect_fail bash "$TASK" evidence evbad.md
expect_grep "可复现验证命令" bash "$TASK" evidence evbad.md
expect_grep "证据段" bash "$TASK" evidence evbad.md

say "evidence 拒绝无口径估计词"
printf '# 诊断\n\n验证：bash scripts/check.sh，大约提升 20%%。\n' > evest.md
expect_fail bash "$TASK" evidence evest.md
expect_grep "估计词" bash "$TASK" evidence evest.md

say "evidence 允许同行标未测的估计词"
printf '# 诊断\n\n验证：大约提升多少未测，怎么测：跑 bash scripts/check.sh。\n' > evuntested.md
expect_ok bash "$TASK" evidence evuntested.md

say "evidence 文件不存在时报错"
expect_fail bash "$TASK" evidence 不存在的.md

## 十二、机械门禁检查（gate）
say "gate cols：干净表格通过"
printf '# 表\n\n| 项 | 证据 | 结论 |\n|---|---|---|\n| a | command | 通过 |\n| b | log | 通过 |\n' > gcols.md
expect_ok bash "$TASK" gate cols gcols.md 2,3
expect_grep "无空单元格" bash "$TASK" gate cols gcols.md 2,3

say "gate cols：空单元格点名行列"
printf '# 表\n\n| 项 | 证据 | 结论 |\n|---|---|---|\n| a |  | 通过 |\n' > gcolsbad.md
expect_fail bash "$TASK" gate cols gcolsbad.md 2
expect_grep "行 5 第 2 列为空" bash "$TASK" gate cols gcolsbad.md 2

say "gate cols：非法列号、无表格与不存在文件被拒"
expect_fail bash "$TASK" gate cols gcols.md a
expect_fail bash "$TASK" gate cols gcols.md 9
expect_fail bash "$TASK" gate cols 不存在.md 1

say "gate grep：默认禁用词命中 0 通过，命中即失败"
printf '# 稿\n\n冷蓝灰控制台\n' > ggrep.md
expect_ok bash "$TASK" gate grep ggrep.md '现代|简洁|高级感'
printf '# 稿\n\n现代简洁\n' > ggrepb.md
expect_fail bash "$TASK" gate grep ggrepb.md '现代|简洁|高级感'
expect_grep "命中 1 次" bash "$TASK" gate grep ggrepb.md '现代|简洁|高级感'

say "gate grep：--min / --max 区间与非法参数"
expect_ok bash "$TASK" gate grep ggrepb.md '现代|简洁' --min 1 --max 1
expect_ok bash "$TASK" gate grep ggrepb.md '现代|简洁' --min 1
expect_fail bash "$TASK" gate grep ggrepb.md '现代|简洁' --min 2
expect_fail bash "$TASK" gate grep ggrepb.md '现代|简洁' --max 0
expect_fail bash "$TASK" gate grep ggrep.md '冷蓝灰' --min abc
expect_fail bash "$TASK" gate grep ggrep.md '冷蓝灰' --bogus

say "gate enum：合法枚举通过，越界值失败"
printf '# 表\n\n| 假设 | 结论 |\n|---|---|\n| a | 成立 |\n| b | 不成立 |\n' > genum.md
expect_ok bash "$TASK" gate enum genum.md 2 '成立|不成立|还不够数据'
printf '# 表\n\n| 假设 | 结论 |\n|---|---|\n| a | 成立 |\n| b | 也许 |\n' > genumbad.md
expect_fail bash "$TASK" gate enum genumbad.md 2 '成立|不成立|还不够数据'
expect_grep "不在枚举" bash "$TASK" gate enum genumbad.md 2 '成立|不成立|还不够数据'

say "gate paths：相对文件存在通过，死链点名，宿主示例路径跳过"
printf '# 索引\n\nsee `ggrep.md` and `~/.claude/skills/` and `tasks/`\n' > gpaths.md
expect_ok bash "$TASK" gate paths gpaths.md
printf '# 索引\n\nsee `幽灵文件.md`\n' > gpathsbad.md
expect_fail bash "$TASK" gate paths gpathsbad.md
expect_grep "死链：幽灵文件.md" bash "$TASK" gate paths gpathsbad.md

say "gate diff：git 仓库内按上限拦截"
mkdir -p gdiff
(cd gdiff && git init -q && printf 'a\n' > a.txt && git add a.txt && git -c user.name=t -c user.email=t@t commit -qm init)
expect_ok sh -c "cd gdiff && bash '$TASK' gate diff 0"
printf '1\n' > gdiff/b.txt; printf '2\n' > gdiff/c.txt
expect_fail sh -c "cd gdiff && bash '$TASK' gate diff 1"
expect_grep "改动文件数 2 > 上限 1" sh -c "cd gdiff && bash '$TASK' gate diff 1"
expect_ok sh -c "cd gdiff && bash '$TASK' gate diff 2"
expect_fail bash "$TASK" gate diff abc
expect_fail bash "$TASK" gate unknown ggrep.md

printf '\n===== 结果：%d 通过，%d 失败 =====\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
