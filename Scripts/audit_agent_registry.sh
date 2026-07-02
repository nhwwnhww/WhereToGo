#!/usr/bin/env bash
set -u

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR" || exit 1

REGISTRY="AGENT_CHANGE_REGISTRY.md"
ACTIVE_TASKS="ACTIVE_AGENT_TASKS.md"
STATUS="MULTI_AGENT_STATUS.md"
RULES="AGENTS.md"
DIFF_REVIEW_PROTOCOL="AGENT_DIFF_REVIEW_PROTOCOL.md"
SUBMISSION_PROTOCOL="AGENT_SUBMISSION_PROTOCOL.md"
SYNC_NOTIFICATIONS="AGENT_SYNC_NOTIFICATIONS.md"
ARCHITECTURE_GUARDRAILS="ARCHITECTURE_GUARDRAILS.md"
DEPENDENCY_MAP="MODULE_DEPENDENCY_MAP.md"
BASELINE_MANIFEST="BASELINE_CANDIDATE_MANIFEST.md"
BRANCH_STRATEGY="BRANCH_STRATEGY.md"
CONFLICT_PLAYBOOK="CONFLICT_RESOLUTION_PLAYBOOK.md"
COORDINATION_DECISIONS="CURRENT_COORDINATION_DECISIONS.md"
MERGE_GATE_CHECKLIST="MERGE_GATE_CHECKLIST.md"
PUBLIC_CONTRACTS="PUBLIC_INTERFACE_CONTRACTS.md"

blocking=0
warnings=0

report_blocking() {
  printf 'BLOCKING: %s\n' "$1"
  blocking=$((blocking + 1))
}

report_warning() {
  printf 'WARN: %s\n' "$1"
  warnings=$((warnings + 1))
}

report_detail() {
  printf '  - %s\n' "$1"
}

require_contains() {
  file="$1"
  pattern="$2"
  description="$3"
  if [ -f "$file" ] && ! grep -q "$pattern" "$file"; then
    report_blocking "$file is missing required content: $description"
  fi
}

require_file() {
  if [ ! -f "$1" ]; then
    report_blocking "missing required monitoring file: $1"
  fi
}

validate_submission_entries() {
  awk '
    function trim(value) {
      gsub(/^ +| +$/, "", value)
      return value
    }

    function flush_entry() {
      if (current_heading == "") {
        return
      }

      entry_count += 1
      headings[entry_count] = current_heading
      entry_type[current_heading] = current_type
      entry_body[current_heading] = current_body
      current_heading = ""
      current_type = ""
      current_body = ""
    }

    /^### START-/ {
      if (in_code_block) {
        next
      }
      flush_entry()
      current_heading = $0
      current_type = "START"
      current_body = $0 "\n"
      next
    }

    /^### REVIEW-/ {
      if (in_code_block) {
        next
      }
      flush_entry()
      current_heading = $0
      current_type = "REVIEW"
      current_body = $0 "\n"
      next
    }

    /^```/ {
      in_code_block = !in_code_block
      next
    }

    /^### / {
      if (in_code_block) {
        next
      }
      flush_entry()
      next
    }

    {
      if (!in_code_block && current_heading != "") {
        current_body = current_body $0 "\n"
      }
    }

    function field_value(body, field_name, lines, line_count, i, prefix, value) {
      line_count = split(body, lines, "\n")
      prefix = "- " field_name "："
      for (i = 1; i <= line_count; i += 1) {
        if (index(lines[i], prefix) == 1) {
          value = substr(lines[i], length(prefix) + 1)
          return trim(value)
        }
      }
      return ""
    }

    function has_field(body, field_name) {
      return index(body, "- " field_name "：") > 0
    }

    function validate_fields(heading, body, field_list, fields, field_count, i, field_name) {
      field_count = split(field_list, fields, "|")
      for (i = 1; i <= field_count; i += 1) {
        field_name = fields[i]
        if (!has_field(body, field_name)) {
          print heading ": missing required field: " field_name
        }
      }
    }

    function validate_status(heading, body, status_value) {
      status_value = field_value(body, "状态")
      if (status_value !~ /^(PENDING|ACCEPTED|REJECTED|BLOCKED)$/) {
        print heading ": invalid 状态 value: " status_value
      }
      return status_value
    }

    function validate_placeholder_values(heading, body, lines, line_count, i) {
      line_count = split(body, lines, "\n")
      for (i = 1; i <= line_count; i += 1) {
        if (lines[i] ~ /^- .+：(待定|相关文件|若干页面|看情况|无影响)$/) {
          print heading ": placeholder value is not accepted: " lines[i]
        }
      }
    }

    function validate_start_test_plan(heading, body, test_plan) {
      test_plan = field_value(body, "计划运行的测试")
      if (test_plan == "" || test_plan ~ /^(无|未定|待定|看情况|N\/A)$/) {
        print heading ": invalid 计划运行的测试 value: " test_plan
      }
    }

    function validate_review_test_result(heading, body, test_result) {
      test_result = field_value(body, "已运行的测试")
      if (test_result == "" || test_result ~ /^(无|未运行|未执行|没有运行|N\/A)$/) {
        print heading ": invalid 已运行的测试 value: " test_result
        return
      }

      if (test_result !~ /(bash|xcodebuild|git diff|plutil|jq|swift|xcrun|不可运行|无法运行|未运行原因|blocked|BLOCKED)/) {
        print heading ": 已运行的测试 must include command or explicit non-runnable reason"
      }

      if (test_result !~ /(通过|失败|成功|fail|failed|pass|passed|succeeded|0 failed|exit|退出码|不可运行|无法运行|未运行原因|blocked|BLOCKED)/) {
        print heading ": 已运行的测试 must include result"
      }
    }

    END {
      flush_entry()

      start_fields = "状态|Agent 名称|当前任务|预计修改文件|预计新增文件|预计删除文件|依赖的已有模块|会暴露或修改的接口|可能影响的其他模块|是否涉及数据库 / API / 类型 / 路由 / 状态管理 / 配置|是否涉及 `PUBLIC_INTERFACE_CONTRACTS.md` 中的契约|是否涉及 `ARCHITECTURE_GUARDRAILS.md` 中的架构边界|是否涉及冻结区|是否需要其他 Agent 配合|需要占用的文件 / 模块|计划运行的测试"
      review_fields = "状态|Agent 名称|对应开工登记|实际修改文件列表|新增文件列表|删除文件列表|关键 diff 摘要|修改的公共接口|修改的类型定义|修改的 API 契约|修改的数据库结构|是否保持当前架构边界|修改的依赖项|修改的公共契约章节|已运行的测试|未覆盖的风险|是否需要其他 Agent 重新同步|文件占用解除建议"

      for (i = 1; i <= entry_count; i += 1) {
        heading = headings[i]
        body = entry_body[heading]
        type = entry_type[heading]

        if (type == "START") {
          validate_fields(heading, body, start_fields)
          status = validate_status(heading, body)
          id = heading
          sub(/^### /, "", id)
          start_status[id] = status
          start_status[heading] = status
          validate_placeholder_values(heading, body)
          validate_start_test_plan(heading, body)
        }

        if (type == "REVIEW") {
          validate_fields(heading, body, review_fields)
          validate_status(heading, body)
          review_ref = field_value(body, "对应开工登记")
          if (review_ref == "") {
            print heading ": missing 对应开工登记 value"
          } else if (!(review_ref in start_status)) {
            print heading ": 对应开工登记 not found: " review_ref
          } else if (start_status[review_ref] != "ACCEPTED") {
            print heading ": 对应开工登记 is not ACCEPTED: " review_ref
          }
          validate_placeholder_values(heading, body)
          validate_review_test_result(heading, body)
        }
      }
    }
  ' "$REGISTRY"
}

validate_sync_notifications() {
  awk '
    function trim(value) {
      gsub(/^ +| +$/, "", value)
      return value
    }

    function flush_entry() {
      if (current_heading == "") {
        return
      }

      entry_count += 1
      headings[entry_count] = current_heading
      entry_body[current_heading] = current_body
      current_heading = ""
      current_body = ""
    }

    /^### SYNC-/ {
      if (in_code_block) {
        next
      }
      flush_entry()
      current_heading = $0
      current_body = $0 "\n"
      next
    }

    /^```/ {
      in_code_block = !in_code_block
      next
    }

    /^### / {
      if (in_code_block) {
        next
      }
      flush_entry()
      next
    }

    {
      if (!in_code_block && current_heading != "") {
        current_body = current_body $0 "\n"
      }
    }

    function field_value(body, field_name, lines, line_count, i, prefix, value) {
      line_count = split(body, lines, "\n")
      prefix = "- " field_name "："
      for (i = 1; i <= line_count; i += 1) {
        if (index(lines[i], prefix) == 1) {
          value = substr(lines[i], length(prefix) + 1)
          return trim(value)
        }
      }
      return ""
    }

    function has_field(body, field_name) {
      return index(body, "- " field_name "：") > 0
    }

    function validate_fields(heading, body, field_list, fields, field_count, i, field_name) {
      field_count = split(field_list, fields, "|")
      for (i = 1; i <= field_count; i += 1) {
        field_name = fields[i]
        if (!has_field(body, field_name)) {
          print heading ": missing required field: " field_name
        }
      }
    }

    function validate_placeholder_values(heading, body, lines, line_count, i) {
      line_count = split(body, lines, "\n")
      for (i = 1; i <= line_count; i += 1) {
        if (lines[i] ~ /^- .+：(相关 Agent|相关模块|相关文件|若干模块|看情况|无影响)$/) {
          print heading ": placeholder value is not accepted: " lines[i]
        }
      }
    }

    function validate_acked_fields(heading, body, ack_fields, fields, field_count, i, field_name, value) {
      ack_fields = "ACK 确认 Agent|ACK 确认时间|ACK 确认动作|ACK 证据"
      field_count = split(ack_fields, fields, "|")
      for (i = 1; i <= field_count; i += 1) {
        field_name = fields[i]
        if (!has_field(body, field_name)) {
          print heading ": ACKED status requires field: " field_name
          continue
        }

        value = field_value(body, field_name)
        if (value == "" || value ~ /^(无|未确认|待定|看情况|N\/A)$/) {
          print heading ": ACKED status requires concrete " field_name " value"
        }
      }
    }

    END {
      flush_entry()

      sync_fields = "状态|来源 Agent|触发登记 / 审查|触发文件|变更类型|必须通知的 Agent|必须通知的模块|必须同步的信息|需要对方执行的动作|截止条件|未确认前的合并建议"

      for (i = 1; i <= entry_count; i += 1) {
        heading = headings[i]
        body = entry_body[heading]
        validate_fields(heading, body, sync_fields)

        status = field_value(body, "状态")
        if (status !~ /^(PENDING|SENT|ACKED|BLOCKED)$/) {
          print heading ": invalid 状态 value: " status
        }

        notify_agents = field_value(body, "必须通知的 Agent")
        if (notify_agents == "") {
          print heading ": missing 必须通知的 Agent value"
        } else if (notify_agents == "相关 Agent") {
          print heading ": 必须通知的 Agent must name concrete agents"
        } else if (notify_agents ~ /待指定/ && status != "BLOCKED") {
          print heading ": 待指定 notification target requires BLOCKED status"
        }

        merge_advice = field_value(body, "未确认前的合并建议")
        if (merge_advice !~ /^(暂缓合并|需要先同步 main|需要先解决冲突|需要指定一个 Agent 统一整合)$/) {
          print heading ": invalid 未确认前的合并建议 value: " merge_advice
        }

        if (status == "ACKED") {
          validate_acked_fields(heading, body)
        }

        validate_placeholder_values(heading, body)
      }
    }
  ' "$SYNC_NOTIFICATIONS"
}

non_acked_sync_notifications() {
  awk '
    function trim(value) {
      gsub(/^ +| +$/, "", value)
      return value
    }

    function flush_entry(status_value) {
      if (current_heading == "") {
        return
      }
      status_value = field_value(current_body, "状态")
      if (status_value != "ACKED") {
        print current_heading " (" status_value ")"
      }
      current_heading = ""
      current_body = ""
    }

    function field_value(body, field_name, lines, line_count, i, prefix, value) {
      line_count = split(body, lines, "\n")
      prefix = "- " field_name "："
      for (i = 1; i <= line_count; i += 1) {
        if (index(lines[i], prefix) == 1) {
          value = substr(lines[i], length(prefix) + 1)
          return trim(value)
        }
      }
      return ""
    }

    /^### SYNC-/ {
      if (in_code_block) {
        next
      }
      flush_entry()
      current_heading = $0
      current_body = $0 "\n"
      next
    }

    /^```/ {
      in_code_block = !in_code_block
      next
    }

    /^### / {
      if (in_code_block) {
        next
      }
      flush_entry()
      next
    }

    {
      if (!in_code_block && current_heading != "") {
        current_body = current_body $0 "\n"
      }
    }

    END {
      flush_entry()
    }
  ' "$SYNC_NOTIFICATIONS"
}

validate_review_sync_requirements() {
  sync_refs="$(
    awk '
      function trim(value) {
        gsub(/^ +| +$/, "", value)
        return value
      }

      function field_value(body, field_name, lines, line_count, i, prefix, value) {
        line_count = split(body, lines, "\n")
        prefix = "- " field_name "："
        for (i = 1; i <= line_count; i += 1) {
          if (index(lines[i], prefix) == 1) {
            value = substr(lines[i], length(prefix) + 1)
            return trim(value)
          }
        }
        return ""
      }

      function flush_entry(trigger_ref) {
        if (current_heading == "") {
          return
        }

        trigger_ref = field_value(current_body, "触发登记 / 审查")
        if (trigger_ref != "") {
          print trigger_ref
        }

        current_heading = ""
        current_body = ""
      }

      /^### SYNC-/ {
        if (in_code_block) {
          next
        }
        flush_entry()
        current_heading = $0
        current_body = $0 "\n"
        next
      }

      /^```/ {
        in_code_block = !in_code_block
        next
      }

      /^### / {
        if (in_code_block) {
          next
        }
        flush_entry()
        next
      }

      {
        if (!in_code_block && current_heading != "") {
          current_body = current_body $0 "\n"
        }
      }

      END {
        flush_entry()
      }
    ' "$SYNC_NOTIFICATIONS"
  )"
  sync_refs="$(printf '%s\n' "$sync_refs" | tr '\n' ' ')"

  awk -v sync_refs="$sync_refs" '
    function trim(value) {
      gsub(/^ +| +$/, "", value)
      return value
    }

    function flush_entry() {
      if (current_heading == "") {
        return
      }

      entry_count += 1
      headings[entry_count] = current_heading
      entry_body[current_heading] = current_body
      current_heading = ""
      current_body = ""
    }

    /^### REVIEW-/ {
      if (in_code_block) {
        next
      }
      flush_entry()
      current_heading = $0
      current_body = $0 "\n"
      next
    }

    /^```/ {
      in_code_block = !in_code_block
      next
    }

    /^### / {
      if (in_code_block) {
        next
      }
      flush_entry()
      next
    }

    {
      if (!in_code_block && current_heading != "") {
        current_body = current_body $0 "\n"
      }
    }

    function field_value(body, field_name, lines, line_count, i, prefix, value) {
      line_count = split(body, lines, "\n")
      prefix = "- " field_name "："
      for (i = 1; i <= line_count; i += 1) {
        if (index(lines[i], prefix) == 1) {
          value = substr(lines[i], length(prefix) + 1)
          return trim(value)
        }
      }
      return ""
    }

    function no_change_value(value) {
      value = trim(value)
      return value == "" || value ~ /^(无|否|不需要|不涉及|无修改|无变化|无公共接口修改|无类型定义修改|无 API 契约修改|无数据库结构修改|无依赖项修改|无公共契约修改|N\/A)$/
    }

    function field_indicates_change(body, field_name, value) {
      value = field_value(body, field_name)
      return !no_change_value(value)
    }

    function review_id_from_heading(heading, id) {
      id = heading
      sub(/^### /, "", id)
      return id
    }

    END {
      flush_entry()

      for (i = 1; i <= entry_count; i += 1) {
        heading = headings[i]
        body = entry_body[heading]
        review_id = review_id_from_heading(heading)
        needs_sync = field_value(body, "是否需要其他 Agent 重新同步")

        changes_public_contract = field_indicates_change(body, "修改的公共接口") ||
          field_indicates_change(body, "修改的类型定义") ||
          field_indicates_change(body, "修改的 API 契约") ||
          field_indicates_change(body, "修改的数据库结构") ||
          field_indicates_change(body, "修改的依赖项") ||
          field_indicates_change(body, "修改的公共契约章节")

        if (changes_public_contract && no_change_value(needs_sync)) {
          print heading ": public contract/schema/API/dependency changes cannot declare no resync"
        }

        if ((!no_change_value(needs_sync) || changes_public_contract) && index(sync_refs, review_id) == 0) {
          print heading ": requires matching SYNC notification referencing " review_id
        }
      }
    }
  ' "$REGISTRY"
}

validate_review_scope_requirements() {
  awk '
    function trim(value) {
      gsub(/^ +| +$/, "", value)
      return value
    }

    function flush_entry() {
      if (current_heading == "") {
        return
      }

      entry_count += 1
      headings[entry_count] = current_heading
      entry_type[current_heading] = current_type
      entry_body[current_heading] = current_body
      current_heading = ""
      current_type = ""
      current_body = ""
    }

    /^### START-/ {
      if (in_code_block) {
        next
      }
      flush_entry()
      current_heading = $0
      current_type = "START"
      current_body = $0 "\n"
      next
    }

    /^### REVIEW-/ {
      if (in_code_block) {
        next
      }
      flush_entry()
      current_heading = $0
      current_type = "REVIEW"
      current_body = $0 "\n"
      next
    }

    /^```/ {
      in_code_block = !in_code_block
      next
    }

    /^### / {
      if (in_code_block) {
        next
      }
      flush_entry()
      next
    }

    {
      if (!in_code_block && current_heading != "") {
        current_body = current_body $0 "\n"
      }
    }

    function field_value(body, field_name, lines, line_count, i, prefix, value) {
      line_count = split(body, lines, "\n")
      prefix = "- " field_name "："
      for (i = 1; i <= line_count; i += 1) {
        if (index(lines[i], prefix) == 1) {
          value = substr(lines[i], length(prefix) + 1)
          return trim(value)
        }
      }
      return ""
    }

    function normalize_paths(value) {
      value = trim(value)
      gsub(/`/, "", value)
      gsub(/，/, ",", value)
      gsub(/、/, ",", value)
      gsub(/；/, ",", value)
      gsub(/;/, ",", value)
      gsub(/ +/, "", value)
      return value
    }

    function path_prefix(pattern) {
      pattern = trim(pattern)
      if (pattern ~ /\/\*\*$/) {
        sub(/\/\*\*$/, "/", pattern)
        return pattern
      }
      if (pattern ~ /\/\*$/) {
        sub(/\/\*$/, "/", pattern)
        return pattern
      }
      if (pattern ~ /\/$/) {
        return pattern
      }
      return pattern "/"
    }

    function is_glob(pattern) {
      return pattern ~ /\*/
    }

    function token_matches_pattern(token, pattern, prefix) {
      token = trim(token)
      pattern = trim(pattern)
      if (token == pattern) {
        return 1
      }

      if (pattern ~ /\/\*\*$/) {
        prefix = path_prefix(pattern)
        return index(token, prefix) == 1
      }

      if (pattern ~ /\/\*$/) {
        prefix = path_prefix(pattern)
        if (index(token, prefix) != 1) {
          return 0
        }
        return substr(token, length(prefix) + 1) !~ /\//
      }

      return 0
    }

    function path_overlap(left, right, left_prefix, right_prefix) {
      left = trim(left)
      right = trim(right)
      if (left == "" || right == "" || left == "无" || right == "无") {
        return 0
      }

      if (left == right) {
        return 1
      }

      if (is_glob(left) || is_glob(right)) {
        return token_matches_pattern(left, right) || token_matches_pattern(right, left)
      }

      left_prefix = path_prefix(left)
      right_prefix = path_prefix(right)
      return index(left_prefix, right_prefix) == 1 || index(right_prefix, left_prefix) == 1
    }

    function any_path_overlap(token, scope, scope_tokens, scope_count, i, candidate) {
      token = trim(token)
      scope = normalize_paths(scope)
      scope_count = split(scope, scope_tokens, ",")
      for (i = 1; i <= scope_count; i += 1) {
        candidate = trim(scope_tokens[i])
        if (candidate != "" && candidate != "无" && path_overlap(token, candidate)) {
          return 1
        }
      }
      return 0
    }

    function validate_file_scope(heading, field_name, actual_files, allowed_scope, actual_tokens, actual_count, i, token) {
      actual_files = normalize_paths(actual_files)
      if (actual_files == "" || actual_files == "无") {
        return
      }

      actual_count = split(actual_files, actual_tokens, ",")
      for (i = 1; i <= actual_count; i += 1) {
        token = trim(actual_tokens[i])
        if (token == "" || token == "无") {
          continue
        }

        if (!any_path_overlap(token, allowed_scope)) {
          print heading ": " field_name " exceeds accepted START scope: " token " outside " normalize_paths(allowed_scope)
        }
      }
    }

    function review_id_from_heading(heading, id) {
      id = heading
      sub(/^### /, "", id)
      return id
    }

    END {
      flush_entry()

      for (i = 1; i <= entry_count; i += 1) {
        heading = headings[i]
        body = entry_body[heading]
        type = entry_type[heading]

        if (type == "START") {
          id = review_id_from_heading(heading)
          start_status[id] = field_value(body, "状态")
          start_modified[id] = field_value(body, "预计修改文件")
          start_added[id] = field_value(body, "预计新增文件")
          start_deleted[id] = field_value(body, "预计删除文件")
          start_occupancy[id] = field_value(body, "需要占用的文件 / 模块")
        }
      }

      for (i = 1; i <= entry_count; i += 1) {
        heading = headings[i]
        body = entry_body[heading]
        type = entry_type[heading]

        if (type != "REVIEW") {
          continue
        }

        ref = field_value(body, "对应开工登记")
        if (ref == "" || !(ref in start_status) || start_status[ref] != "ACCEPTED") {
          continue
        }

        allowed_modified = start_modified[ref] "," start_occupancy[ref]
        allowed_added = start_added[ref] "," start_occupancy[ref]
        allowed_deleted = start_deleted[ref] "," start_occupancy[ref]

        validate_file_scope(heading, "实际修改文件列表", field_value(body, "实际修改文件列表"), allowed_modified)
        validate_file_scope(heading, "新增文件列表", field_value(body, "新增文件列表"), allowed_added)
        validate_file_scope(heading, "删除文件列表", field_value(body, "删除文件列表"), allowed_deleted)
      }
    }
  ' "$REGISTRY"
}

validate_active_task_board() {
  awk '
    function trim(value) {
      gsub(/^ +| +$/, "", value)
      return value
    }

    function normalize_occupancy(value) {
      value = trim(value)
      gsub(/`/, "", value)
      gsub(/，/, ",", value)
      gsub(/、/, ",", value)
      gsub(/；/, ",", value)
      gsub(/;/, ",", value)
      return value
    }

    function path_prefix(pattern) {
      pattern = trim(pattern)
      if (pattern ~ /\/\*\*$/) {
        sub(/\/\*\*$/, "/", pattern)
        return pattern
      }
      if (pattern ~ /\/\*$/) {
        sub(/\/\*$/, "/", pattern)
        return pattern
      }
      if (pattern ~ /\/$/) {
        return pattern
      }
      return pattern "/"
    }

    function is_glob(pattern) {
      return pattern ~ /\*/
    }

    function token_matches_pattern(token, pattern, prefix) {
      token = trim(token)
      pattern = trim(pattern)
      if (token == pattern) {
        return 1
      }

      if (pattern ~ /\/\*\*$/) {
        prefix = path_prefix(pattern)
        return index(token, prefix) == 1
      }

      if (pattern ~ /\/\*$/) {
        prefix = path_prefix(pattern)
        if (index(token, prefix) != 1) {
          return 0
        }
        return substr(token, length(prefix) + 1) !~ /\//
      }

      return 0
    }

    function occupancy_overlap(left, right, left_prefix, right_prefix) {
      left = trim(left)
      right = trim(right)
      if (left == "" || right == "" || left == "无" || right == "无") {
        return 0
      }

      if (left == right) {
        return 1
      }

      if (is_glob(left) || is_glob(right)) {
        return token_matches_pattern(left, right) || token_matches_pattern(right, left)
      }

      left_prefix = path_prefix(left)
      right_prefix = path_prefix(right)
      return index(left_prefix, right_prefix) == 1 || index(right_prefix, left_prefix) == 1
    }

    function track_agent_occupancy(agent, status, occupancy, tokens, token_count, i, token, key) {
      if (status == "DONE" || occupancy == "" || occupancy == "无") {
        return
      }

      occupancy = normalize_occupancy(occupancy)
      token_count = split(occupancy, tokens, ",")
      for (i = 1; i <= token_count; i += 1) {
        token = trim(tokens[i])
        if (token == "" || token == "无") {
          continue
        }

        key = token
        if (key in active_owner && active_owner[key] != agent) {
          print "active task occupancy conflict: " key " owned by " active_owner[key] " and " agent
        } else {
          active_owner[key] = agent
        }

        for (existing in active_owner) {
          if (existing != key && active_owner[existing] != agent && occupancy_overlap(existing, key)) {
            print "active task occupancy overlap: " existing " owned by " active_owner[existing] " overlaps " key " owned by " agent
          }
        }
      }
    }

    /^## 当前活跃 Agent/ {
      section = "agents"
      next
    }

    /^## 文件占用表/ {
      section = "occupancy"
      next
    }

    /^## / {
      section = ""
      next
    }

    /^\|/ {
      if ($0 ~ /^\| ---/) {
        next
      }

      if (section == "agents" && $0 !~ /^\| Agent \|/) {
        split($0, cells, "|")
        agent = trim(cells[2])
        status = trim(cells[5])
        occupancy = trim(cells[6])
        if (status == "ACTIVE" && agent != "多 Agent 协作监控者") {
          print "unexpected ACTIVE business agent before baseline: " agent
        }
        track_agent_occupancy(agent, status, occupancy)
      }

      if (section == "occupancy" && $0 !~ /^\| 文件 /) {
        split($0, cells, "|")
        area = normalize_occupancy(cells[2])
        owner = trim(cells[3])
        status = trim(cells[4])
        if (area != "" && seen[area] == 1) {
          print "duplicate file occupancy row: " area
        }
        seen[area] = 1
        frozen_owner[area] = owner
        frozen_status[area] = status
      }
    }

    END {
      for (area in active_owner) {
        for (frozen_area in frozen_status) {
          if (frozen_status[frozen_area] == "FROZEN" && frozen_owner[frozen_area] != active_owner[area] && occupancy_overlap(area, frozen_area)) {
            print "active task occupies frozen area without ownership: " area " owned by " active_owner[area] ", frozen area " frozen_area ", frozen owner " frozen_owner[frozen_area]
          }
        }
      }
    }
  ' "$ACTIVE_TASKS"
}

validate_active_task_registry_consistency() {
  registered_starts="$(
    awk '
      function trim(value) {
        gsub(/^ +| +$/, "", value)
        return value
      }

      function field_value(body, field_name, lines, line_count, i, prefix, value) {
        line_count = split(body, lines, "\n")
        prefix = "- " field_name "："
        for (i = 1; i <= line_count; i += 1) {
          if (index(lines[i], prefix) == 1) {
            value = substr(lines[i], length(prefix) + 1)
            return trim(value)
          }
        }
        return ""
      }

      function flush_entry(agent_name, status_value, occupancy_value, heading_id) {
        if (current_heading == "") {
          return
        }

        agent_name = field_value(current_body, "Agent 名称")
        status_value = field_value(current_body, "状态")
        occupancy_value = field_value(current_body, "需要占用的文件 / 模块")
        if (agent_name != "") {
          heading_id = current_heading
          sub(/^### /, "", heading_id)
          print agent_name "\t" status_value "\t" occupancy_value "\t" heading_id
        }

        current_heading = ""
        current_body = ""
      }

      /^### START-/ {
        if (in_code_block) {
          next
        }
        flush_entry()
        current_heading = $0
        current_body = $0 "\n"
        next
      }

      /^```/ {
        in_code_block = !in_code_block
        next
      }

      /^### / {
        if (in_code_block) {
          next
        }
        flush_entry()
        next
      }

      {
        if (!in_code_block && current_heading != "") {
          current_body = current_body $0 "\n"
        }
      }

      END {
        flush_entry()
      }
    ' "$REGISTRY"
  )"

  awk -v registered_starts="$registered_starts" '
    function trim(value) {
      gsub(/^ +| +$/, "", value)
      return value
    }

    function normalize_occupancy(value) {
      value = trim(value)
      gsub(/`/, "", value)
      gsub(/，/, ",", value)
      gsub(/、/, ",", value)
      gsub(/；/, ",", value)
      gsub(/;/, ",", value)
      return value
    }

    function path_prefix(pattern) {
      pattern = trim(pattern)
      if (pattern ~ /\/\*\*$/) {
        sub(/\/\*\*$/, "/", pattern)
        return pattern
      }
      if (pattern ~ /\/\*$/) {
        sub(/\/\*$/, "/", pattern)
        return pattern
      }
      if (pattern ~ /\/$/) {
        return pattern
      }
      return pattern "/"
    }

    function is_glob(pattern) {
      return pattern ~ /\*/
    }

    function token_matches_pattern(token, pattern, prefix) {
      token = trim(token)
      pattern = trim(pattern)
      if (token == pattern) {
        return 1
      }

      if (pattern ~ /\/\*\*$/) {
        prefix = path_prefix(pattern)
        return index(token, prefix) == 1
      }

      if (pattern ~ /\/\*$/) {
        prefix = path_prefix(pattern)
        if (index(token, prefix) != 1) {
          return 0
        }
        return substr(token, length(prefix) + 1) !~ /\//
      }

      return 0
    }

    function occupancy_overlap(left, right, left_prefix, right_prefix) {
      left = trim(left)
      right = trim(right)
      if (left == "" || right == "" || left == "无" || right == "无") {
        return 0
      }

      if (left == right) {
        return 1
      }

      if (is_glob(left) || is_glob(right)) {
        return token_matches_pattern(left, right) || token_matches_pattern(right, left)
      }

      left_prefix = path_prefix(left)
      right_prefix = path_prefix(right)
      return index(left_prefix, right_prefix) == 1 || index(right_prefix, left_prefix) == 1
    }

    function any_overlap(token, occupancy, tokens, token_count, i, candidate) {
      token = trim(token)
      occupancy = normalize_occupancy(occupancy)
      token_count = split(occupancy, tokens, ",")
      for (i = 1; i <= token_count; i += 1) {
        candidate = trim(tokens[i])
        if (candidate != "" && candidate != "无" && occupancy_overlap(token, candidate)) {
          return 1
        }
      }
      return 0
    }

    function validate_occupancy_coverage(agent, task_status, task_occupancy, registered_occupancy, task_tokens, task_count, start_tokens, start_count, i, token) {
      if (task_status == "DONE") {
        return
      }

      task_occupancy = normalize_occupancy(task_occupancy)
      registered_occupancy = normalize_occupancy(registered_occupancy)

      if (task_occupancy == "" || task_occupancy == "无") {
        print "task board row has empty occupancy for registered START: " agent
        return
      }

      task_count = split(task_occupancy, task_tokens, ",")
      for (i = 1; i <= task_count; i += 1) {
        token = trim(task_tokens[i])
        if (token != "" && token != "无" && !any_overlap(token, registered_occupancy)) {
          print "task board occupancy exceeds START registration: " agent " uses " token " outside " registered_occupancy
        }
      }

      start_count = split(registered_occupancy, start_tokens, ",")
      for (i = 1; i <= start_count; i += 1) {
        token = trim(start_tokens[i])
        if (token != "" && token != "无" && !any_overlap(token, task_occupancy)) {
          print "accepted START occupancy missing from task board: " agent " registered " token " but task board has " task_occupancy
        }
      }
    }

    BEGIN {
      start_count = split(registered_starts, start_lines, "\n")
      for (i = 1; i <= start_count; i += 1) {
        if (start_lines[i] == "") {
          continue
        }
        split(start_lines[i], parts, "\t")
        agent_name = parts[1]
        if (agent_name in start_status) {
          print "multiple START registrations for same Agent; task board matching is ambiguous: " agent_name
        }
        start_status[agent_name] = parts[2]
        start_occupancy[agent_name] = parts[3]
        start_heading[agent_name] = parts[4]
      }
    }

    /^## 当前活跃 Agent/ {
      section = "agents"
      next
    }

    /^## / {
      section = ""
      next
    }

    section == "agents" && /^\|/ {
      if ($0 ~ /^\| ---/ || $0 ~ /^\| Agent \|/) {
        next
      }

      split($0, cells, "|")
      agent = trim(cells[2])
      task_status = trim(cells[5])
      task_occupancy = trim(cells[6])

      if (agent == "多 Agent 协作监控者") {
        next
      }

      task_agent_seen[agent] = 1

      if (task_status != "DONE" && !(agent in start_status)) {
        print "task board row has no START registration: " agent " (" task_status ")"
        next
      }

      if ((task_status == "ACTIVE" || task_status == "WAITING") && start_status[agent] != "ACCEPTED") {
        print "task board " task_status " requires ACCEPTED START: " agent " (START " start_status[agent] ")"
      }

      if (agent in start_status) {
        validate_occupancy_coverage(agent, task_status, task_occupancy, start_occupancy[agent])
      }
    }

    END {
      for (agent in start_status) {
        if (start_status[agent] == "ACCEPTED" && !(agent in task_agent_seen)) {
          print "ACCEPTED START has no task board row: " start_heading[agent] " (" agent ")"
        }
      }
    }
  ' "$ACTIVE_TASKS"
}

detect_architecture_drift_files() {
  find . -path './.git' -prune -o -print | sed 's#^\./##' | while IFS= read -r path; do
    case "$path" in
      package.json|package-lock.json|pnpm-lock.yaml|yarn.lock|bun.lockb|bun.lock|vite.config.*|next.config.*|tsconfig.json)
        printf '%s\n' "$path"
        ;;
      node_modules|node_modules/*|prisma|prisma/*|server|server/*|src/api|src/api/*|src/router|src/router/*|src/store|src/store/*|src/types|src/types/*)
        printf '%s\n' "$path"
        ;;
      public|public/*|pages|pages/*|app/api|app/api/*)
        printf '%s\n' "$path"
        ;;
    esac
  done
}

detect_branch_policy_violations() {
  if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
    return 0
  fi

  current_branch="$(git branch --show-current 2>/dev/null || true)"

  if [ -z "$current_branch" ]; then
    printf '%s\n' "detached HEAD is not allowed for Agent work"
    return 0
  fi

  case "$current_branch" in
    main|codex/*)
      ;;
    *)
      printf '%s\n' "branch name does not follow BRANCH_STRATEGY.md: $current_branch"
      ;;
  esac

  if [ "$current_branch" = "main" ] && [ -n "$(git status --porcelain)" ]; then
    printf '%s\n' "direct changes on main are not allowed after initial baseline"
  fi
}

is_protected_path() {
  case "$1" in
    .gitignore)
      return 0
      ;;
    README.md)
      return 0
      ;;
    ACTIVE_AGENT_TASKS.md)
      return 0
      ;;
    AGENT_DIFF_REVIEW_PROTOCOL.md)
      return 0
      ;;
    AGENT_SUBMISSION_PROTOCOL.md)
      return 0
      ;;
    AGENT_SYNC_NOTIFICATIONS.md)
      return 0
      ;;
    ARCHITECTURE_GUARDRAILS.md)
      return 0
      ;;
    AGENT_CHANGE_REGISTRY.md)
      return 0
      ;;
    BASELINE_CANDIDATE_MANIFEST.md)
      return 0
      ;;
    BRANCH_STRATEGY.md)
      return 0
      ;;
    CONFLICT_RESOLUTION_PLAYBOOK.md)
      return 0
      ;;
    CURRENT_COORDINATION_DECISIONS.md)
      return 0
      ;;
    MERGE_GATE_CHECKLIST.md)
      return 0
      ;;
    MULTI_AGENT_STATUS.md)
      return 0
      ;;
    MODULE_DEPENDENCY_MAP.md)
      return 0
      ;;
    PUBLIC_INTERFACE_CONTRACTS.md)
      return 0
      ;;
    Scripts/audit_agent_registry.sh)
      return 0
      ;;
    QuNaEr.xcodeproj/project.pbxproj)
      return 0
      ;;
    QuNaEr/*)
      return 0
      ;;
    QuNaEr/App/QuNaErApp.swift)
      return 0
      ;;
    QuNaEr/App/AppRootView.swift)
      return 0
      ;;
    QuNaEr/App/RootView.swift)
      return 0
      ;;
    QuNaEr/Models/*)
      return 0
      ;;
    QuNaEr/ViewModels/*)
      return 0
      ;;
    QuNaEr/Services/*)
      return 0
      ;;
    QuNaEr/Views/Places/PlaceFormView.swift)
      return 0
      ;;
    QuNaEr/Views/Components/*)
      return 0
      ;;
    QuNaEr/Utilities/AppModelContainerFactory.swift)
      return 0
      ;;
    QuNaEr/Utilities/AppTheme.swift)
      return 0
      ;;
    QuNaEr/Utilities/MoneyUtilities.swift)
      return 0
      ;;
    QuNaEr/Utilities/TripStatusFormatter.swift)
      return 0
      ;;
    QuNaEr/Resources/Assets.xcassets/*)
      return 0
      ;;
    QuNaErTests/*)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

is_baseline_manifest_covered_path() {
  case "$1" in
    .gitignore|README.md|AGENTS.md|AGENT_DIFF_REVIEW_PROTOCOL.md|AGENT_SUBMISSION_PROTOCOL.md|AGENT_SYNC_NOTIFICATIONS.md|ARCHITECTURE_GUARDRAILS.md|AGENT_CHANGE_REGISTRY.md|ACTIVE_AGENT_TASKS.md|BASELINE_CANDIDATE_MANIFEST.md|BRANCH_STRATEGY.md|CONFLICT_RESOLUTION_PLAYBOOK.md|CURRENT_COORDINATION_DECISIONS.md|MERGE_GATE_CHECKLIST.md|MODULE_DEPENDENCY_MAP.md|PUBLIC_INTERFACE_CONTRACTS.md|MULTI_AGENT_STATUS.md|Scripts/audit_agent_registry.sh)
      return 0
      ;;
    QuNaEr.xcodeproj/project.pbxproj|QuNaEr/App/QuNaErApp.swift|QuNaEr/App/AppRootView.swift|QuNaEr/App/RootView.swift)
      return 0
      ;;
    QuNaEr/Models/.gitkeep|QuNaEr/Models/Trip.swift|QuNaEr/Models/TripPlace.swift|QuNaEr/Models/Expense.swift|QuNaEr/Models/PhotoEntry.swift|QuNaEr/Models/NoteEntry.swift|QuNaEr/Models/TripStatus.swift|QuNaEr/Models/Categories.swift)
      return 0
      ;;
    QuNaEr/Services/.gitkeep|QuNaEr/Services/ExportService.swift|QuNaEr/Services/ImageStorageService.swift|QuNaEr/Services/PhotoEntryService.swift|QuNaEr/Services/MapLinkParser.swift)
      return 0
      ;;
    QuNaEr/ViewModels/.gitkeep|QuNaEr/ViewModels/PlaceSearchViewModel.swift)
      return 0
      ;;
    QuNaEr/Utilities/.gitkeep|QuNaEr/Utilities/AppModelContainerFactory.swift|QuNaEr/Utilities/AppTheme.swift|QuNaEr/Utilities/MoneyUtilities.swift|QuNaEr/Utilities/PreviewModelContainer.swift|QuNaEr/Utilities/SampleDataFactory.swift|QuNaEr/Utilities/TripModulePreviewData.swift|QuNaEr/Utilities/TripStatusFormatter.swift)
      return 0
      ;;
    QuNaEr/Views/Components/*|QuNaEr/Views/Dashboard/*|QuNaEr/Views/Expenses/*|QuNaEr/Views/Export/*|QuNaEr/Views/Map/*|QuNaEr/Views/Notes/*|QuNaEr/Views/Photos/*|QuNaEr/Views/Settings/*|QuNaEr/Views/Trips/*)
      return 0
      ;;
    QuNaEr/Views/Places/.gitkeep|QuNaEr/Views/Places/PlaceFormView.swift|QuNaEr/Views/Places/PlaceDetailView.swift|QuNaEr/Views/Places/PlacesListView.swift)
      return 0
      ;;
    QuNaEr/Resources/Assets.xcassets/Contents.json|QuNaEr/Resources/Assets.xcassets/AccentColor.colorset/Contents.json)
      return 0
      ;;
    QuNaErTests/MVPFoundationTests.swift|QuNaErTests/TripStatusTests.swift)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

require_file "$REGISTRY"
require_file "$ACTIVE_TASKS"
require_file "$STATUS"
require_file "$RULES"
require_file "$DIFF_REVIEW_PROTOCOL"
require_file "$SUBMISSION_PROTOCOL"
require_file "$SYNC_NOTIFICATIONS"
require_file "$ARCHITECTURE_GUARDRAILS"
require_file "$DEPENDENCY_MAP"
require_file "$BASELINE_MANIFEST"
require_file "$BRANCH_STRATEGY"
require_file "$CONFLICT_PLAYBOOK"
require_file "$COORDINATION_DECISIONS"
require_file "$MERGE_GATE_CHECKLIST"
require_file "$PUBLIC_CONTRACTS"

protected_changes="$(
  git status --porcelain --untracked-files=all | while IFS= read -r line; do
    git_status_code="${line:0:2}"
    path="${line:3}"
    if is_protected_path "$path"; then
      printf '%s %s\n' "$git_status_code" "$path"
    fi
  done
)"

if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
  report_blocking "main has no initial commit; baseline ownership is unresolved"
fi

if [ -n "$(git status --porcelain)" ]; then
  report_blocking "worktree has uncommitted or untracked files; baseline is not stable"
fi

if [ -n "$protected_changes" ]; then
  protected_count="$(printf '%s\n' "$protected_changes" | sed '/^$/d' | wc -l | tr -d ' ')"
  report_blocking "worktree includes $protected_count protected file change(s)"
  printf '%s\n' "$protected_changes" | while IFS= read -r changed_file; do
    [ -n "$changed_file" ] && report_detail "$changed_file"
  done
fi

if [ -f "$BASELINE_MANIFEST" ]; then
  uncovered_baseline_files="$(
    git status --porcelain --untracked-files=all | while IFS= read -r line; do
      git_status_code="${line:0:2}"
      path="${line:3}"
      if [ "$git_status_code" = "??" ] && ! is_baseline_manifest_covered_path "$path"; then
        printf '%s\n' "$path"
      fi
    done
  )"

  if [ -n "$uncovered_baseline_files" ]; then
    uncovered_count="$(printf '%s\n' "$uncovered_baseline_files" | sed '/^$/d' | wc -l | tr -d ' ')"
    report_blocking "$BASELINE_MANIFEST does not cover $uncovered_count untracked file(s)"
    printf '%s\n' "$uncovered_baseline_files" | while IFS= read -r uncovered_file; do
      [ -n "$uncovered_file" ] && report_detail "$uncovered_file"
    done
  fi
fi

architecture_drift_files="$(detect_architecture_drift_files)"
if [ -n "$architecture_drift_files" ]; then
  architecture_drift_count="$(printf '%s\n' "$architecture_drift_files" | sed '/^$/d' | wc -l | tr -d ' ')"
  report_blocking "$ARCHITECTURE_GUARDRAILS detected $architecture_drift_count prohibited Web/backend/package-manager path(s)"
  printf '%s\n' "$architecture_drift_files" | while IFS= read -r drift_file; do
    [ -n "$drift_file" ] && report_detail "$drift_file"
  done
fi

branch_policy_issues="$(detect_branch_policy_violations)"
if [ -n "$branch_policy_issues" ]; then
  report_blocking "$BRANCH_STRATEGY has branch policy violation(s)"
  printf '%s\n' "$branch_policy_issues" | while IFS= read -r issue; do
    [ -n "$issue" ] && report_detail "$issue"
  done
fi

if [ -f "$REGISTRY" ]; then
  for reg_id in REG-001 REG-002 REG-003 REG-004 REG-005; do
    if ! grep -q "$reg_id" "$REGISTRY"; then
      report_blocking "$REGISTRY is missing $reg_id"
    fi
  done

  missing_items="$(
    awk '
      /^### REG-/ { current=$0 }
      /状态：MISSING/ { print current }
    ' "$REGISTRY"
  )"
  if [ -n "$missing_items" ]; then
    missing_count="$(printf '%s\n' "$missing_items" | sed '/^$/d' | wc -l | tr -d ' ')"
    report_blocking "$REGISTRY still has $missing_count missing registration item(s)"
    printf '%s\n' "$missing_items" | while IFS= read -r item; do
      [ -n "$item" ] && report_detail "$item"
    done
  fi

  unowned_areas="$(
    awk -F'|' '
      /^\| `.*\| FROZEN \| 待指定 \|/ {
        area=$2
        status=$3
        gsub(/^ +| +$/, "", area)
        gsub(/^ +| +$/, "", status)
        print area " (" status ")"
      }
    ' "$REGISTRY"
  )"
  if [ -n "$unowned_areas" ]; then
    unowned_count="$(printf '%s\n' "$unowned_areas" | sed '/^$/d' | wc -l | tr -d ' ')"
    report_blocking "$REGISTRY still has $unowned_count frozen area(s) without an owner"
    printf '%s\n' "$unowned_areas" | while IFS= read -r area; do
      [ -n "$area" ] && report_detail "$area"
    done
  fi

  if grep -q '当前无有效提交。' "$REGISTRY"; then
    report_blocking "$REGISTRY has no valid start or completion submissions"
    report_detail "开工登记提交: 当前无有效提交。"
    report_detail "完成审查提交: 当前无有效提交。"
  fi

  submission_entry_issues="$(validate_submission_entries)"
  if [ -n "$submission_entry_issues" ]; then
    report_blocking "$REGISTRY has invalid START/REVIEW submission entries"
    printf '%s\n' "$submission_entry_issues" | while IFS= read -r issue; do
      [ -n "$issue" ] && report_detail "$issue"
    done
  fi

  if [ -f "$SYNC_NOTIFICATIONS" ]; then
    review_sync_issues="$(validate_review_sync_requirements)"
    if [ -n "$review_sync_issues" ]; then
      report_blocking "$REGISTRY has REVIEW entries without required SYNC linkage"
      printf '%s\n' "$review_sync_issues" | while IFS= read -r issue; do
        [ -n "$issue" ] && report_detail "$issue"
      done
    fi
  fi

  review_scope_issues="$(validate_review_scope_requirements)"
  if [ -n "$review_scope_issues" ]; then
    report_blocking "$REGISTRY has REVIEW entries outside accepted START scope"
    printf '%s\n' "$review_scope_issues" | while IFS= read -r issue; do
      [ -n "$issue" ] && report_detail "$issue"
    done
  fi

  for section in '开工登记提交' '完成审查提交' '当前冻结区域' '待补交登记'; do
    if ! grep -q "$section" "$REGISTRY"; then
      report_blocking "$REGISTRY is missing section: $section"
    fi
  done

  for required_field in '是否涉及 `PUBLIC_INTERFACE_CONTRACTS.md` 中的契约' '是否涉及 `ARCHITECTURE_GUARDRAILS.md` 中的架构边界' '是否涉及冻结区' '需要占用的文件 / 模块' '计划运行的测试' '对应开工登记' '是否保持当前架构边界' '修改的公共契约章节' '文件占用解除建议'; do
    if ! grep -q "$required_field" "$REGISTRY"; then
      report_blocking "$REGISTRY template is missing required field: $required_field"
    fi
  done

  if ! grep -q "$SUBMISSION_PROTOCOL" "$REGISTRY"; then
    report_blocking "$REGISTRY does not point agents to $SUBMISSION_PROTOCOL"
  fi

  if ! grep -q "$DIFF_REVIEW_PROTOCOL" "$REGISTRY"; then
    report_blocking "$REGISTRY does not point agents to $DIFF_REVIEW_PROTOCOL"
  fi

  if ! grep -q "$COORDINATION_DECISIONS" "$REGISTRY"; then
    report_blocking "$REGISTRY does not point agents to $COORDINATION_DECISIONS"
  fi

  if ! grep -q "$SYNC_NOTIFICATIONS" "$REGISTRY"; then
    report_blocking "$REGISTRY does not point agents to $SYNC_NOTIFICATIONS"
  fi

  if ! grep -q "$ARCHITECTURE_GUARDRAILS" "$REGISTRY"; then
    report_blocking "$REGISTRY does not point agents to $ARCHITECTURE_GUARDRAILS"
  fi
fi

if [ -f "$RULES" ]; then
  if ! grep -q "$REGISTRY" "$RULES"; then
    report_blocking "$RULES does not point agents to $REGISTRY"
  fi

  if ! grep -q "$SUBMISSION_PROTOCOL" "$RULES"; then
    report_blocking "$RULES does not point agents to $SUBMISSION_PROTOCOL"
  fi

  if ! grep -q "$DIFF_REVIEW_PROTOCOL" "$RULES"; then
    report_blocking "$RULES does not point agents to $DIFF_REVIEW_PROTOCOL"
  fi

  if ! grep -q "$COORDINATION_DECISIONS" "$RULES"; then
    report_blocking "$RULES does not point agents to $COORDINATION_DECISIONS"
  fi

  if ! grep -q "$SYNC_NOTIFICATIONS" "$RULES"; then
    report_blocking "$RULES does not point agents to $SYNC_NOTIFICATIONS"
  fi

  if ! grep -q "$ARCHITECTURE_GUARDRAILS" "$RULES"; then
    report_blocking "$RULES does not point agents to $ARCHITECTURE_GUARDRAILS"
  fi
fi

if [ -f "$STATUS" ]; then
  if ! grep -q "$REGISTRY" "$STATUS"; then
    report_warning "$STATUS does not mention $REGISTRY"
  fi

  if ! grep -q "$ACTIVE_TASKS" "$STATUS"; then
    report_warning "$STATUS does not mention $ACTIVE_TASKS"
  fi

  if ! grep -q "$DEPENDENCY_MAP" "$STATUS"; then
    report_warning "$STATUS does not mention $DEPENDENCY_MAP"
  fi

  if ! grep -q "$BASELINE_MANIFEST" "$STATUS"; then
    report_warning "$STATUS does not mention $BASELINE_MANIFEST"
  fi

  if ! grep -q "$BRANCH_STRATEGY" "$STATUS"; then
    report_warning "$STATUS does not mention $BRANCH_STRATEGY"
  fi

  if ! grep -q "$CONFLICT_PLAYBOOK" "$STATUS"; then
    report_warning "$STATUS does not mention $CONFLICT_PLAYBOOK"
  fi

  if ! grep -q "$MERGE_GATE_CHECKLIST" "$STATUS"; then
    report_warning "$STATUS does not mention $MERGE_GATE_CHECKLIST"
  fi

  if ! grep -q "$PUBLIC_CONTRACTS" "$STATUS"; then
    report_warning "$STATUS does not mention $PUBLIC_CONTRACTS"
  fi

  if ! grep -q "$SUBMISSION_PROTOCOL" "$STATUS"; then
    report_warning "$STATUS does not mention $SUBMISSION_PROTOCOL"
  fi

  if ! grep -q "$DIFF_REVIEW_PROTOCOL" "$STATUS"; then
    report_warning "$STATUS does not mention $DIFF_REVIEW_PROTOCOL"
  fi

  if ! grep -q "$COORDINATION_DECISIONS" "$STATUS"; then
    report_warning "$STATUS does not mention $COORDINATION_DECISIONS"
  fi

  if ! grep -q "$SYNC_NOTIFICATIONS" "$STATUS"; then
    report_warning "$STATUS does not mention $SYNC_NOTIFICATIONS"
  fi

  if ! grep -q "$ARCHITECTURE_GUARDRAILS" "$STATUS"; then
    report_warning "$STATUS does not mention $ARCHITECTURE_GUARDRAILS"
  fi
fi

if [ -f "$ACTIVE_TASKS" ]; then
  for required_topic in '当前活跃 Agent' '文件占用表' '冲突监控规则' '解除占用条件'; do
    if ! grep -q "$required_topic" "$ACTIVE_TASKS"; then
      report_blocking "$ACTIVE_TASKS is missing topic: $required_topic"
    fi
  done

  active_task_issues="$(validate_active_task_board)"
  if [ -n "$active_task_issues" ]; then
    report_blocking "$ACTIVE_TASKS has invalid active task or occupancy rows"
    printf '%s\n' "$active_task_issues" | while IFS= read -r issue; do
      [ -n "$issue" ] && report_detail "$issue"
    done
  fi

  active_task_registry_issues="$(validate_active_task_registry_consistency)"
  if [ -n "$active_task_registry_issues" ]; then
    report_blocking "$ACTIVE_TASKS is inconsistent with START registrations in $REGISTRY"
    printf '%s\n' "$active_task_registry_issues" | while IFS= read -r issue; do
      [ -n "$issue" ] && report_detail "$issue"
    done
  fi
fi

if [ -f "$SUBMISSION_PROTOCOL" ]; then
  for required_topic in '开工登记有效性' '完成审查有效性' '脚本校验范围' '范围锁定' '缺失信息处理' '风险评估输出' '同步与占用更新'; do
    if ! grep -q "$required_topic" "$SUBMISSION_PROTOCOL"; then
      report_blocking "$SUBMISSION_PROTOCOL is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$SYNC_NOTIFICATIONS" ]; then
  for required_topic in '当前通知状态' '必须记录通知的场景' '通知记录模板' '有效性要求' '脚本校验范围' '当前全局通知' '通知判定规则'; do
    if ! grep -q "$required_topic" "$SYNC_NOTIFICATIONS"; then
      report_blocking "$SYNC_NOTIFICATIONS is missing topic: $required_topic"
    fi
  done

  sync_notification_issues="$(validate_sync_notifications)"
  if [ -n "$sync_notification_issues" ]; then
    report_blocking "$SYNC_NOTIFICATIONS has invalid SYNC notification entries"
    printf '%s\n' "$sync_notification_issues" | while IFS= read -r issue; do
      [ -n "$issue" ] && report_detail "$issue"
    done
  fi

  pending_sync_notifications="$(non_acked_sync_notifications)"
  if [ -n "$pending_sync_notifications" ]; then
    pending_sync_count="$(printf '%s\n' "$pending_sync_notifications" | sed '/^$/d' | wc -l | tr -d ' ')"
    report_blocking "$SYNC_NOTIFICATIONS has $pending_sync_count non-ACKED sync notification(s)"
    printf '%s\n' "$pending_sync_notifications" | while IFS= read -r notification; do
      [ -n "$notification" ] && report_detail "$notification"
    done
  fi
fi

if [ -f "$DIFF_REVIEW_PROTOCOL" ]; then
  for required_topic in '变更说明输入要求' 'Diff 范围提取' '代码关联度分析' '架构偏离检查' '公共契约检查' '合并冲突预警' '测试覆盖判断' '同步通知'; do
    if ! grep -q "$required_topic" "$DIFF_REVIEW_PROTOCOL"; then
      report_blocking "$DIFF_REVIEW_PROTOCOL is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$ARCHITECTURE_GUARDRAILS" ]; then
  for required_topic in '当前架构事实' '当前目录职责' '允许的架构方向' '禁止的架构偏离' '层级边界' 'Agent 审查要求' '架构偏离处理'; do
    if ! grep -q "$required_topic" "$ARCHITECTURE_GUARDRAILS"; then
      report_blocking "$ARCHITECTURE_GUARDRAILS is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$COORDINATION_DECISIONS" ]; then
  for required_topic in '当前总决策' 'DEC-001：初始基线归属' 'DEC-002：Xcode 工程文件和 target membership' 'DEC-003：TripPlace 来源字段 schema' 'DEC-004：地点搜索与地图链接导入' 'DEC-005：分类展示契约' 'DEC-006：测试覆盖和测试 target' 'DEC-007：协作治理文件' '缺失信息'; do
    if ! grep -q "$required_topic" "$COORDINATION_DECISIONS"; then
      report_blocking "$COORDINATION_DECISIONS is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$DEPENDENCY_MAP" ]; then
  for required_topic in 'TripPlace 来源字段' 'PlaceSearchSelection 契约' 'AppModelContainerFactory.schema' '当前测试覆盖边界'; do
    if ! grep -q "$required_topic" "$DEPENDENCY_MAP"; then
      report_blocking "$DEPENDENCY_MAP is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$PUBLIC_CONTRACTS" ]; then
  for required_topic in 'SwiftData schema 契约' '地点搜索契约' '地图链接契约' '服务契约' '测试缺口' '变更同步规则'; do
    if ! grep -q "$required_topic" "$PUBLIC_CONTRACTS"; then
      report_blocking "$PUBLIC_CONTRACTS is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$BASELINE_MANIFEST" ]; then
  for required_topic in '当前待确认功能变更' 'SwiftData 模型' '初始提交前最低检查' '基线负责人必须确认'; do
    if ! grep -q "$required_topic" "$BASELINE_MANIFEST"; then
      report_blocking "$BASELINE_MANIFEST is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$BRANCH_STRATEGY" ]; then
  for required_topic in '当前阶段' '分支类型' '初始基线流程' '整合分支规则' '禁止事项'; do
    if ! grep -q "$required_topic" "$BRANCH_STRATEGY"; then
      report_blocking "$BRANCH_STRATEGY is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$CONFLICT_PLAYBOOK" ]; then
  for required_topic in '冲突等级' '冲突裁决顺序' '谁先改' '谁只读' '解除冲突条件'; do
    if ! grep -q "$required_topic" "$CONFLICT_PLAYBOOK"; then
      report_blocking "$CONFLICT_PLAYBOOK is missing topic: $required_topic"
    fi
  done
fi

if [ -f "$MERGE_GATE_CHECKLIST" ]; then
  for required_topic in 'Gate 0：初始基线' 'Gate 4：完成审查' 'Gate 5：验证命令' '合并判定'; do
    if ! grep -q "$required_topic" "$MERGE_GATE_CHECKLIST"; then
      report_blocking "$MERGE_GATE_CHECKLIST is missing topic: $required_topic"
    fi
  done

  require_contains "$MERGE_GATE_CHECKLIST" 'PUBLIC_INTERFACE_CONTRACTS.md' 'Gate checks must require public contract impact'
  require_contains "$MERGE_GATE_CHECKLIST" 'ARCHITECTURE_GUARDRAILS.md' 'Gate checks must require architecture boundary impact'
  require_contains "$MERGE_GATE_CHECKLIST" '文件占用解除建议' 'Gate 4 must require file occupancy release advice'
fi

printf '\nAudit summary: %s blocking issue(s), %s warning(s)\n' "$blocking" "$warnings"

if [ "$blocking" -gt 0 ]; then
  exit 1
fi

exit 0
