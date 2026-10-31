#!/usr/bin/env bash
# 任务清单与台账管理。在项目根目录执行。
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TPL="$SELF_DIR/../assets/任务清单-骨架.md"

TYPES="需求 任务 改动 迁移 整改 修复"

tasks="$PWD/tasks"
index="$tasks/INDEX.md"
stamp="$(date +%Y%m%d)"
today="$(date +%F)"

usage() {
  cat <<'EOF'
用法（在项目根执行）：
  task.sh init [--gitignore]                 # 建目录与台账；带 --gitignore 时把 notes/ 追加进 .gitignore
  task.sh new   <类型> <主题> [--flow "04 性能治理 / 阶段 3"] [--ref "notes/诊断-x.md"]
  task.sh stage <类型> <主题> <N> [一句话待确认]
  task.sh drop  <类型> <主题> <作废原因>
  task.sh done  <类型> <主题> [状态后缀]     # 如 "有残留项"，状态变「已完成（有残留项）」
  task.sh check                              # 含流程↔类型映射校验 + 台账「依据」列存在性校验
  task.sh migrate [--write]                   # 扫描存量 docs/ 引用（台账/清单/知识文档），默认只报告
  task.sh list  [active]                     # active 只打印表头与进行中行
  task.sh verify-msg [提交信息文件|-]        # 校验提交信息格式；省略或 - 读 stdin
  task.sh hook                               # 打印 commit-msg hook 的安装命令（自己复制执行）
  task.sh notes                               # notes/ 体检：未登记 INDEX 的文件、类型分布、子目录建议
类型：需求 | 任务 | 改动 | 迁移 | 整改 | 修复（流程→类型映射见 SKILL.md）
示例：
  task.sh init
  task.sh new 任务 首屏 --flow "04 性能治理 / 阶段 3" --ref notes/诊断-首屏.md
  task.sh stage 任务 首屏 4 "等你确认基线"
  task.sh drop 任务 首屏 "尖峰验证无收益，结论进 ADR"
  task.sh done 任务 首屏
  task.sh done 任务 首屏 "有残留项"
  task.sh list active
  git commit --file=<(echo "fix(签名): 回滚旧版本时跳过校验"; echo; echo "任务：T-20261029-签名") # 之后可 verify-msg 校验
EOF
}

die() { echo "$*" >&2; exit 1; }

need_type() {
  case " $TYPES " in
    *" $1 "*) ;;
    *) die "类型必须是：${TYPES}。流程→类型映射见 SKILL.md" ;;
  esac
}

need_theme() {
  case "$1" in
    "") die "主题不能为空" ;;
    */*|*\\*|*" "*|*".."*) die "主题名不能含空格、斜杠或 ..（会破坏文件名与台账解析，用 - 连接）：$1" ;;
  esac
}

need_stage() {
  case "$1" in
    ''|*[!0-9]*) die "阶段号必须是数字：$1" ;;
  esac
}

ensure_index() {
  mkdir -p "$tasks/done"
  if [ ! -f "$index" ]; then
    {
      echo "# 任务台账"
      echo
      echo "> 唯一入口：开工加一行，收尾改状态。查不到的任务视为不存在。"
      echo
      echo "| ID | 流程/阶段 | 主题 | 状态 | 起 | 止 | 产出文件 | 依据 |"
      echo "|---|---|---|---|---|---|---|---|"
    } >"$index"
  fi
}

# 把 notes/ 追加进 .gitignore（幂等）；只有 init --gitignore 会调用
add_gitignore() {
  local f="$PWD/.gitignore"
  if [ -f "$f" ] && grep -qE '^/?notes/?$' "$f"; then
    echo ".gitignore 已含 notes/，未改动"
    return 0
  fi
  if [ -f "$f" ] && [ -n "$(tail -c 1 "$f" 2>/dev/null)" ]; then
    printf '\n' >>"$f"
  fi
  printf 'notes/\n' >>"$f"
  echo "已把 notes/ 追加进 .gitignore"
}

# 用前缀匹配整行替换，避免中文正则问题
replace_line() {
  local f="$1" prefix="$2" repl="$3"
  awk -v p="$prefix" -v r="$repl" 'index($0, p) == 1 { print r; next } { print }' "$f" >"$f.tmp"
  mv "$f.tmp" "$f"
}

task_id_of() { sed -n 's/^任务 ID：//p' "$1" | head -1; }

# 归档（完成/作废共用）：$1 file $2 type $3 theme $4 状态字面 $5 索引状态
archive() {
  local file="$1" type="$2" theme="$3" stline="$4" idxst="$5"
  local id target start
  id="$(task_id_of "$file")"
  [ -n "$id" ] || die "拒绝：$file 缺「任务 ID」文件头，先补齐"
  target="$tasks/done/$stamp-$type-$theme.md"
  mkdir -p "$tasks/done"
  [ -e "$target" ] && die "拒绝：$target 已存在（同一天同主题已归档过）。换主题或手工改名归档。"
  start="$(sed -n 's/^起：\([^ ]*\) *止：.*/\1/p' "$file" | head -1)"
  replace_line "$file" "起：" "起：${start:-$today}   止：$today"
  replace_line "$file" "状态：" "状态：$stline"
  mv "$file" "$target"
  if grep -qF "| $id |" "$index"; then
    awk -F'|' -v OFS='|' -v id="$id" -v st=" $idxst " -v end=" $today " \
      -v out=" tasks/done/$stamp-$type-$theme.md " '
      {
        t = $2
        gsub(/^ +| +$/, "", t)
        if (t == id) { $5 = st; $7 = end; $8 = out }
        print
      }
    ' "$index" >"$index.tmp"
    mv "$index.tmp" "$index"
  fi
  echo "已归档 $target"
}

cmd="${1:-}"
shift || true

case "$cmd" in
  init)
    gi=0
    while [ $# -gt 0 ]; do
      case "$1" in
        --gitignore) gi=1; shift ;;
        *) die "init 未知参数：${1}（只支持 --gitignore）" ;;
      esac
    done
    ensure_index
    mkdir -p "$PWD/notes/adr" "$PWD/scripts"
    echo "已就绪：tasks/INDEX.md、tasks/done/、notes/、notes/adr/、scripts/"
    if [ "$gi" = "1" ]; then
      add_gitignore
    else
      echo "提醒：.gitignore 要有 notes/ 一行（或跑 task.sh init --gitignore 自动写入）"
    fi
    echo "下一步：task.sh new <类型> <主题> --flow \"<编号 流程名> / 阶段 <N>\" --ref <依据>"
    ;;

  new)
    type="${1:-}"; theme="${2:-}"
    [ -n "$type" ] && [ -n "$theme" ] || { usage; exit 1; }
    need_type "$type"
    need_theme "$theme"
    shift 2 || true
    flow="待填"; ref="无"
    while [ $# -gt 0 ]; do
      case "$1" in
        --flow) flow="${2:-待填}"; shift 2 ;;
        --ref)  ref="${2:-无}"; shift 2 ;;
        *) die "未知参数：$1" ;;
      esac
    done
    ensure_index
    file="$tasks/$type-$theme.md"
    [ -e "$file" ] && die "拒绝：$file 已存在。同主题同类型只允许一份进行中，先执行 task.sh done $type $theme"
    id="T-$stamp-$theme"
    if [ -f "$TPL" ]; then
      tpl="$(cat "$TPL")"
    else
      tpl='# {{TYPE}}：{{THEME}}

任务 ID：{{ID}}
流程：{{FLOW}}
状态：进行中
当前阶段：{{STAGE}}
上次停在：{{LAST}}
依据：{{REF}}
起：{{START}}   止：'
    fi
    tpl="${tpl//\{\{ID\}\}/$id}"
    tpl="${tpl//\{\{TYPE\}\}/$type}"
    tpl="${tpl//\{\{THEME\}\}/$theme}"
    tpl="${tpl//\{\{FLOW\}\}/$flow}"
    tpl="${tpl//\{\{REF\}\}/$ref}"
    tpl="${tpl//\{\{START\}\}/$today}"
    tpl="${tpl//\{\{STAGE\}\}/待填}"
    tpl="${tpl//\{\{LAST\}\}/（未开始）}"
    printf '%s\n' "$tpl" >"$file"
    echo "| $id | $flow | $theme | 进行中 | $today |  | tasks/$type-$theme.md | $ref |" >>"$index"
    echo "已建 $file"
    echo "已登记 $id"
    ;;

  stage)
    type="${1:-}"; theme="${2:-}"; n="${3:-}"; note="${4:-}"
    [ -n "$type" ] && [ -n "$theme" ] && [ -n "$n" ] || { usage; exit 1; }
    need_stage "$n"
    file="$tasks/$type-$theme.md"
    [ -f "$file" ] || die "没有进行中的 $file"
    id="$(task_id_of "$file")"
    [ -n "$id" ] || die "拒绝：$file 缺「任务 ID」文件头，先补齐"
    base="$(sed -n 's/^流程：//p' "$file" | head -1 | sed 's| / 阶段 [0-9][0-9]*$||')"
    [ -n "$base" ] || base="待填"
    replace_line "$file" "流程：" "流程：$base / 阶段 $n"
    replace_line "$file" "当前阶段：" "当前阶段：$n${note:+（${note}）}"
    replace_line "$file" "上次停在：" "上次停在：$today 阶段 $n${note:+ → $note}"
    if grep -qF "| $id |" "$index"; then
      awk -F'|' -v OFS='|' -v id="$id" -v n="$n" '
        {
          t = $2
          gsub(/^ +| +$/, "", t)
          if (t == id) {
            f = $3
            gsub(/^ +| +$/, "", f)
            sub(/ \/ 阶段 [0-9]+$/, "", f)
            $3 = " " f " / 阶段 " n " "
          }
          print
        }
      ' "$index" >"$index.tmp"
      mv "$index.tmp" "$index"
    fi
    echo "已更新：$file → 阶段 $n${note:+（${note}）}"
    ;;

  done)
    type="${1:-}"; theme="${2:-}"; suffix="${3:-}"
    [ -n "$type" ] && [ -n "$theme" ] || { usage; exit 1; }
    file="$tasks/$type-$theme.md"
    [ -f "$file" ] || die "没有进行中的 $file"
    st="已完成${suffix:+（${suffix}）}"
    archive "$file" "$type" "$theme" "$st" "$st"
    ;;

  drop)
    type="${1:-}"; theme="${2:-}"; reason="${3:-}"
    [ -n "$type" ] && [ -n "$theme" ] && [ -n "$reason" ] || { usage; exit 1; }
    file="$tasks/$type-$theme.md"
    [ -f "$file" ] || die "没有进行中的 $file"
    archive "$file" "$type" "$theme" "作废（${reason}）" "作废"
    ;;

  migrate)
    write=0
    while [ $# -gt 0 ]; do
      case "$1" in
        --write) write=1; shift ;;
        *) die "migrate 未知参数：${1}（只支持 --write）" ;;
      esac
    done
    [ -d "$tasks" ] || [ -d "$PWD/notes" ] || die "既没有 tasks/ 也没有 notes/，先执行 task.sh init"
    n=0; hit=0
    for f in "$tasks"/*.md "$tasks"/done/*.md "$PWD/notes"/*.md "$PWD/notes"/*/*.md; do
      [ -e "$f" ] || continue
      c="$(grep -cE '(^|[^A-Za-z0-9_./-])docs/' "$f" 2>/dev/null || true)"
      [ "${c:-0}" -gt 0 ] || continue
      n=$((n + c)); hit=$((hit + 1))
      awk -v p="${f#"$PWD"/}" '$0 ~ /(^|[^A-Za-z0-9_.\/-])docs\// { printf "  %s:%d: %s\n", p, NR, $0 }' "$f"
      if [ "$write" = "1" ]; then
        sed -E 's#(^|[^A-Za-z0-9_./-])docs/#\1notes/#g' "$f" >"$f.migrate.tmp"
        mv "$f.migrate.tmp" "$f"
      fi
    done
    if [ "$n" -eq 0 ]; then
      echo "没有需要迁移的 docs/ 引用"
      exit 0
    fi
    if [ "$write" = "1" ]; then
      echo "已改写 ${n} 处（docs/ → notes/），涉及 ${hit} 个文件"
      echo "下一步：task.sh check 与 task.sh notes 各跑一遍，确认引用都能落地"
    else
      echo "共 ${n} 处，涉及 ${hit} 个文件；未改动。确认后加 --write：task.sh migrate --write"
    fi
    ;;

  check)
    [ -d "$tasks" ] || die "没有 tasks/ 目录。先执行 task.sh init"
    problems=0; active=0; archived=0
    keys=("任务 ID：" "流程：" "状态：" "当前阶段：" "上次停在：" "依据：" "起：")

    for f in "$tasks"/*.md; do
      [ -e "$f" ] || continue
      base_name="$(basename "$f")"
      [ "$base_name" = "INDEX.md" ] && continue
      active=$((active + 1))
      for k in "${keys[@]}"; do
        grep -q "^$k" "$f" || { echo "缺字段 [$k] → ${f}（处置：补该字段行）"; problems=$((problems + 1)); }
      done
      id="$(task_id_of "$f")"
      case "$id" in
        T-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-*) ;;
        *) echo "任务 ID 格式不对（应为 T-YYYYMMDD-主题）→ ${f}（处置：改文件头）"; problems=$((problems + 1)) ;;
      esac
      ftype="${base_name%%-*}"
      need_type "$ftype" 2>/dev/null || { echo "文件名类型非法 [$ftype] → ${f}（合法：${TYPES}；处置：改文件名类型，或先把新类型登记进命名规范）"; problems=$((problems + 1)); }
      # 流程↔类型映射校验（映射表须与 SKILL.md「标准开场」的类型表同步维护，tests/run.sh 有回归）
      flow_line="$(sed -n 's/^流程：//p' "$f" | head -1)"
      fnum="${flow_line%% *}"
      case "$fnum" in
        [0-9][0-9])
          case "$fnum" in
            02|05|08|10|12) expect="改动" ;;
            03|09|15) expect="修复" ;;
            04) expect="任务" ;;
            06) expect="迁移" ;;
            07) expect="整改" ;;
            13|14) expect="需求" ;;
            11|16) expect="不建" ;;
            *) expect="?" ;;
          esac
          if [ "$expect" = "?" ]; then
            echo "未知流程编号 [$fnum]（新流程要同步 SKILL 类型表与本脚本）→ ${f}（处置：修正「流程」字段的编号）"; problems=$((problems + 1))
          elif [ "$expect" = "不建" ]; then
            echo "流程 ${fnum} 不建任务清单（产出在 notes/）→ ${f}（处置：删除该清单，内容并入 notes/）"; problems=$((problems + 1))
          elif [ "$expect" != "$ftype" ]; then
            echo "流程↔类型不匹配：${fnum} 应为「${expect}」，文件类型是「${ftype}」→ ${f}（处置：改文件名类型或修正「流程」字段）"; problems=$((problems + 1))
          fi
          ;;
      esac
      st="$(sed -n 's/^状态：//p' "$f" | head -1)"
      case "$st" in
        进行中*) ;;
        *) echo "进行中文件的「状态」应为「进行中…」→ ${f}（当前：${st:-空}；处置：改为「进行中」）"; problems=$((problems + 1)) ;;
      esac
      ref_path="$(sed -n 's/^依据：//p' "$f" | head -1 | cut -d'#' -f1 | tr -d ' ')"
      case "$ref_path" in
        ""|无|http*) ;;
        *) [ -e "$PWD/$ref_path" ] || { echo "依据文件不存在 → ${ref_path}（${f}；处置：补文件或把「依据」改成「无」）"; problems=$((problems + 1)); } ;;
      esac
      grep -qF "| $id |" "$index" 2>/dev/null || { echo "台账里没有这一行 → ${id}（${f}；处置：在 INDEX.md 补行，或这是孤儿清单就删掉）"; problems=$((problems + 1)); }
    done

    for f in "$tasks"/done/*.md; do
      [ -e "$f" ] || continue
      archived=$((archived + 1))
      id="$(task_id_of "$f")"
      [ -n "$id" ] || { echo "缺任务 ID → ${f}（处置：补「任务 ID」行）"; problems=$((problems + 1)); }
      for k in "${keys[@]}"; do
        grep -q "^$k" "$f" || { echo "归档缺字段 [$k] → ${f}（处置：补该字段行）"; problems=$((problems + 1)); }
      done
      st="$(sed -n 's/^状态：//p' "$f" | head -1)"
      case "$st" in
        已完成*|作废*) ;;
        *) echo "归档文件状态应为「已完成…」或「作废…」→ ${f}（当前：${st:-空}；处置：改成对应状态）"; problems=$((problems + 1)) ;;
      esac
    done

    if [ -f "$index" ]; then
      while IFS='|' read -r _ id f3 theme st start end out ref _rest; do
        [ -z "${f3// }" ] && continue
        case "${id// }" in T-*) ;; *) continue ;; esac
        id="${id# }"; id="${id% }"
        p="${out}"
        p="${p# }"; p="${p% }"
        [ -z "$p" ] && continue
        [ -e "$PWD/$p" ] || { echo "台账指向的文件不存在 → ${p}（${id}；处置：修正路径、补文件，或对该任务跑 done 让它指向 done/）"; problems=$((problems + 1)); }
        r="${ref}"
        r="${r# }"; r="${r% }"
        case "$r" in
          ""|无|http*) ;;
          *)
            if [ -e "$PWD/$r" ] || [ -e "$PWD/${r}.md" ] || ls "$PWD/$r"*.md >/dev/null 2>&1; then
              :
            else
              echo "台账「依据」指向的文件不存在 → ${r}（${id}；处置：修正路径或改成「无」；docs 迁到 notes 后多是路径没改）"
              problems=$((problems + 1))
            fi
            ;;
        esac
      done <"$index"
    else
      echo "没有 tasks/INDEX.md（处置：先跑 task.sh init）"; problems=$((problems + 1))
    fi

    echo "检查完成：进行中 $active 个，已归档 $archived 个，问题 $problems 个"
    if [ "$problems" -gt 0 ]; then
      echo "处置原则：先列出要动的文件/字段再动手（done / drop / 改文件头 / 补 INDEX 行），不许悄悄删。"
    fi
    [ "$problems" -eq 0 ] || exit 1
    ;;

  list)
    [ -f "$index" ] || die "还没有台账（tasks/INDEX.md）"
    if [ "${1:-}" = "active" ]; then
      awk -F'|' 'NR<=2 || index($5, "进行中") > 0' "$index"
    else
      cat "$index"
    fi
    ;;

  verify-msg)
    src="${1:--}"
    if [ "$src" = "-" ]; then
      [ -t 0 ] && { usage; exit 1; }
      body="$(cat)"
    elif [ -f "$src" ]; then
      body="$(cat "$src")"
    else
      die "找不到提交信息文件：${src}（从 stdin 读用 - 或省略参数）"
    fi
    first="$(printf '%s\n' "$body" | sed -n 1p)"
    printf '%s\n' "$first" | grep -qE '^(feat|fix|perf|refactor|test|docs|chore)\([^)]+\): .+' \
      || die "首行应为「<类型>(<主题>): 一句话」，类型限 feat|fix|perf|refactor|test|docs|chore（当前：${first}）"
    if [ -f "$PWD/tasks/INDEX.md" ]; then
      if printf '%s\n' "$body" | grep -qE '^任务：T-[0-9]{8}-.+'; then
        :
      elif printf '%s\n' "$body" | grep -qF '任务：紧急（止血，24h 内补记）'; then
        :
      else
        die "正文缺「任务：T-YYYYMMDD-主题」行；紧急止血例外写「任务：紧急（止血，24h 内补记）」"
      fi
    else
      echo "（本仓库无 tasks/INDEX.md 台账，跳过任务 ID 校验 —— 任务 ID 的锚点就是台账）"
    fi
    echo "提交信息格式 OK"
    ;;

  notes)
    [ -d "$PWD/notes" ] || die "没有 notes/ 目录。先执行 task.sh init"
    idx="$PWD/notes/INDEX.md"
    echo "== notes/ 体检 =="
    stale_days="${NOTES_STALE_DAYS:-90}"
    strict="${NOTES_STRICT:-0}"
    now_e="$(date +%s)"
    total=0; unlisted=0; nodate=0; stale=0; badtype=0
    for f in "$PWD/notes"/*.md "$PWD/notes"/*/*.md; do
      [ -e "$f" ] || continue
      rel="${f#"$PWD"/}"
      [ "$rel" = "notes/INDEX.md" ] && continue
      total=$((total + 1))
      d="$(awk 'NR<=12 { if (match($0, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) { print substr($0, RSTART, 10); exit } }' "$f")"
      note=""
      if [ -z "$d" ]; then
        note="[无文件头日期]"; nodate=$((nodate + 1))
      else
        e="$(date -j -f "%Y-%m-%d" "$d" +%s 2>/dev/null || date -d "$d" +%s 2>/dev/null || true)"
        if [ -n "$e" ]; then
          age=$(( (now_e - e) / 86400 ))
          if [ "$age" -gt "$stale_days" ]; then
            note="[${d}，${age} 天未更新]"; stale=$((stale + 1))
          else
            note="[${d}]"
          fi
        else
          note="[${d}]"
        fi
      fi
      echo "  ${rel}    ${note}"
      if [ ! -f "$idx" ] || ! grep -qF "$rel" "$idx" 2>/dev/null; then
        echo "    ! 未登记进 notes/INDEX.md"
        unlisted=$((unlisted + 1))
      fi
      tb="$(basename "$rel" .md)"
      case "$tb" in
        AI-*|诊断-*|SLO-*|规约-*|测试策略|治理-*|体验-*|代码地图|立项-*|复盘-*|bug-*|审查-*|部署-*|设计规范-*|设计-*|ui-*) ;;
        *) echo "    ! 类型未登记 [${tb}]（先登记进 00-总览第二节，或改成已登记的类型）"
           badtype=$((badtype + 1)) ;;
      esac
    done

    echo "--- 类型分布（按文件名前缀）---"
    for f in "$PWD/notes"/*.md "$PWD/notes"/*/*.md; do
      [ -e "$f" ] || continue
      b="$(basename "$f" .md)"
      [ "$b" = "INDEX" ] && continue
      printf '%s\n' "${b%%-*}"
    done | sort | uniq -c | sort -rn | awk '{printf "  %2d  %s\n", $1, $2}'

    echo "--- 子目录建议（根目录同类 ≥3 份）---"
    for f in "$PWD/notes"/*.md; do
      [ -e "$f" ] || continue
      b="$(basename "$f" .md)"
      [ "$b" = "INDEX" ] && continue
      printf '%s\n' "${b%%-*}"
    done | sort | uniq -c | awk -v d="notes" '$1 >= 3 {printf "  建议建 %s/%s/（根目录已有 %d 份，子目录内去掉类型前缀）\n", d, $2, $1}'

    if [ -f "$idx" ]; then
      stale_rows="$(grep -E '\| *(已作废|已过期)' "$idx" 2>/dev/null || true)"
      echo "--- INDEX 中的已作废/已过期（改状态即可，知识文档不归档不删除）---"
      if [ -n "$stale_rows" ]; then printf '%s\n' "$stale_rows"; else echo "  （无）"; fi
    fi

    echo "共 ${total} 份文档，${unlisted} 份未登记，${nodate} 份无文件头日期，${stale} 份超 ${stale_days} 天未更新，${badtype} 份类型未登记"
    echo "未登记不阻塞流程，只影响检索；超期文档先看是否还能用，过时就改状态。"
    if [ "$strict" = "1" ] && [ $((unlisted + nodate + badtype)) -gt 0 ]; then
      echo "NOTES_STRICT=1：存在未登记 / 无日期 / 类型未登记的文件，按失败退出（CI 用这个模式）。"
      exit 1
    fi
    ;;

  hook)
    cat <<'EOF'
把下面整段复制到项目根的终端执行，即可安装 commit-msg hook（校验提交信息格式）：

cat > .git/hooks/commit-msg <<'HOOK'
#!/bin/sh
# dev-flow 提交信息校验；格式规范见 skill 的 references/00-提交与版本规范.md
exec bash "$HOME/.codebuddy/skills/dev-flow/scripts/task.sh" verify-msg "$1"
HOOK
chmod +x .git/hooks/commit-msg
echo "已安装 .git/hooks/commit-msg"

卸载：rm .git/hooks/commit-msg
说明：hook 在本机生效，不进版本库；团队统一安装请把这段写进项目 README 或 task.sh hook 的输出由 CI 执行。
EOF
    ;;

  *)
    usage
    exit 1
    ;;
esac
