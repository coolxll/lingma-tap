#!/usr/bin/env bash
set -euo pipefail

tag="${1:-${GITHUB_REF_NAME:-}}"
out="${2:-release-notes.md}"
repo="${GITHUB_REPOSITORY:-coolxll/lingma-tap}"

if [[ -z "$tag" ]]; then
  echo "usage: $0 <tag> [output]" >&2
  exit 2
fi

mapfile -t tags < <(git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --sort=v:refname)
previous_tag=""
for i in "${!tags[@]}"; do
  if [[ "${tags[$i]}" == "$tag" ]]; then
    if (( i > 0 )); then
      previous_tag="${tags[$((i - 1))]}"
    fi
    break
  fi
done

range="$tag"
compare_url="https://github.com/${repo}/releases/tag/${tag}"
if [[ -n "$previous_tag" ]]; then
  range="${previous_tag}..${tag}"
  compare_url="https://github.com/${repo}/compare/${previous_tag}...${tag}"
fi

declare -a feat_items=()
declare -a fix_items=()
declare -a perf_items=()
declare -a refactor_items=()
declare -a docs_items=()
declare -a test_items=()
declare -a engineering_items=()
declare -a other_items=()

commit_type() {
	local subject="$1"
	local conventional_re='^([a-z]+)(\([^)]+\))?(!)?:'
	if [[ "$subject" =~ $conventional_re ]]; then
		printf '%s' "${BASH_REMATCH[1]}"
	else
		printf 'other'
	fi
}

should_skip() {
	local subject="${1,,}"
	local type
	type="$(commit_type "$subject")"
	local description="$subject"
	if [[ "$subject" == *": "* ]]; then
		description="${subject#*: }"
	fi

	[[ "$subject" == merge\ * ]] && return 0
	[[ "$type" == "chore" && "$description" == bump\ * ]] && return 0
	[[ "$type" == "chore" && "$description" == update\ *package-lock* ]] && return 0
	[[ "$type" == "chore" && "$description" == stop\ tracking\ generated\ * ]] && return 0

	return 1
}

append_item() {
	local type="$1"
	local item="$2"

  case "$type" in
    feat) feat_items+=("$item") ;;
    fix) fix_items+=("$item") ;;
    perf) perf_items+=("$item") ;;
    refactor) refactor_items+=("$item") ;;
    docs) docs_items+=("$item") ;;
    test) test_items+=("$item") ;;
    build|ci|chore|style) engineering_items+=("$item") ;;
    *) other_items+=("$item") ;;
  esac
}

while IFS=$'\x1f' read -r sha subject; do
  [[ -z "${sha:-}" || -z "${subject:-}" ]] && continue
  if should_skip "$subject"; then
    continue
  fi

  short_sha="${sha:0:7}"
  item="- ${subject} ([${short_sha}](https://github.com/${repo}/commit/${sha}))"
  append_item "$(commit_type "$subject")" "$item"
done < <(git log --reverse --no-merges --format='%H%x1f%s' "$range")

write_section() {
  local title="$1"
  shift
  local -n items_ref="$1"

  if (( ${#items_ref[@]} == 0 )); then
    return
  fi

  {
    echo "### ${title}"
    printf '%s\n' "${items_ref[@]}"
    echo
  } >> "$out"
}

has_items=false
for group in feat_items fix_items perf_items refactor_items docs_items test_items engineering_items other_items; do
  declare -n group_ref="$group"
  if (( ${#group_ref[@]} > 0 )); then
    has_items=true
    break
  fi
done

{
  echo "## 更新内容"
  echo
} > "$out"

if [[ "$has_items" == true ]]; then
  write_section "新增" feat_items
  write_section "修复" fix_items
  write_section "性能" perf_items
  write_section "重构" refactor_items
  write_section "文档" docs_items
  write_section "测试" test_items
  write_section "工程" engineering_items
  write_section "其他" other_items
else
  {
    echo "- 本次发布主要包含构建产物和维护更新。"
    echo
  } >> "$out"
fi

cat >> "$out" <<EOF
## 下载
- Windows: 下载 \`lingma-tap-windows-x64.zip\`
- macOS Intel: 下载 \`lingma-tap-macos-x64.dmg\`
- macOS Apple Silicon: 下载 \`lingma-tap-macos-arm64.dmg\`

## 完整变更
${compare_url}
EOF
