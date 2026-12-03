#!/usr/bin/env bash
# TDD GREEN 단계 테스트 불변성 기계 감사 (TDD Integrity Gate — qa-tester 플러그인 번들 스크립트)
#
# 구현 에이전트가 GREEN 단계(feat: 또는 fix: 커밋, 혹은 워킹 트리/스테이징 수정)에서
# 실패하는 기존 단위 테스트의 기대값이나 어설션(#expect, XCTAssert, expect(, assertEquals 등)을
# 임의로 삭제·수정(Silent Test Modification)하는 행위를 git diff 기반으로 0초 만에 적발한다.
#
# 사용법:
#   bash Scripts/verify-tdd-integrity.sh [--cached|--staged | 검사할_커밋_또는_범위]
#   (의도적인 테스트 리팩터링 시 ALLOW_TEST_EDIT=1 환경변수로 우회 가능)

set -euo pipefail

if [ "${ALLOW_TEST_EDIT:-${KM_ALLOW_TEST_EDIT:-0}}" = "1" ]; then
  echo "✔ [TDD 무결성 건너뜀] ALLOW_TEST_EDIT=1 설정으로 인해 검사를 건너뜁니다."
  exit 0
fi

ROOT_DIR="$(git rev-parse --show-toplevel 2>/dev/null || (cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd))"
TARGET_REF="${1:-}"

cd "${ROOT_DIR}"

TEST_GLOBS=(
  '*Tests.swift'
  '*.test.ts'
  '*.test.tsx'
  '*.spec.ts'
  '*.spec.tsx'
  '*Test.kt'
  '*Tests.kt'
  '*Test.java'
  '*Tests.java'
)

# 커밋 단위 검사에서만 채운다. 이 커밋의 Test-Migration 트레일러가 어설션 삭제를 허용하는지 본다 (ADR-0030).
MIGRATION_COMMIT=""

# 트레일러 경로가 하나 이상 있고, 모두 그 커밋 트리에서 테스트 파일을 담고 있어야 허용한다.
test_migration_allows() {
  local sha="$1"
  local targets
  targets="$(git log -1 --format='%(trailers:key=Test-Migration,valueonly,separator=%x0A)' "${sha}" | sed '/^[[:space:]]*$/d')"
  [ -z "${targets}" ] && return 1

  local target
  while IFS= read -r target; do
    target="${target#"${target%%[![:space:]]*}"}"
    target="${target%"${target##*[![:space:]]}"}"
    local found=""
    local tree_files
    tree_files="$(git ls-tree -r --name-only "${sha}" -- "${target}" 2>/dev/null || true)"
    local glob
    for glob in "${TEST_GLOBS[@]}"; do
      if grep -E "$(glob_to_regex "${glob}")" <<< "${tree_files}" >/dev/null; then
        found=1
        break
      fi
    done
    if [ -z "${found}" ]; then
      echo "✖ [TDD 무결성 위반] Test-Migration 경로(${target})에 ${sha:0:7} 시점의 테스트 파일이 없습니다." >&2
      return 1
    fi
    echo "  Test-Migration: ${target}" >&2
  done <<< "${targets}"
  return 0
}

glob_to_regex() {
  # '*Tests.swift' → '(^|/)[^/]*Tests\.swift$'
  local body="${1#\*}"
  body="${body//./\\.}"
  printf '(^|/)[^/]*%s$' "${body}"
}

check_diff_args() {
  local label="$1"
  shift
  local diff_args=("$@")

  # 기존에 존재하던 테스트 파일(Modified/Deleted/Renamed)만 추출 (신규 추가된 테스트 파일 A는 허용)
  # 이름이 바뀐 파일(R)은 "옛경로<TAB>새경로"로 넘겨, 옮긴 것만으로 어설션 삭제로 잡히지 않게 한다.
  local modified_tests
  modified_tests="$(git diff -M --name-status "${diff_args[@]}" -- "${TEST_GLOBS[@]}" \
    | awk -F '\t' '$1 != "A" { if ($1 ~ /^R/) print $2 "\t" $3; else print $2 }')"

  if [ -z "${modified_tests}" ]; then
    echo "✔ [TDD 무결성 통과] ${label}: 기존 테스트 파일 수정 0건"
    return 0
  fi

  # 삭제된 어설션(- 줄에 #expect, XCTAssert, expect(, assert가 있는 경우) 검사
  local violations=0
  while IFS=$'\t' read -r test_file renamed_to; do
    [ -z "${test_file}" ] && continue
    local paths=("${test_file}")
    [ -n "${renamed_to}" ] && paths+=("${renamed_to}")
    local removed_assertions
    removed_assertions="$(git diff -M -U0 "${diff_args[@]}" -- "${paths[@]}" \
      | grep -E '^-[^-]' \
      | grep -E '(#expect|#require|XCTAssert|expect\(|assertEquals|assertTrue|assertFalse|assertThrows|assertThat|assertContentEquals|assertFailsWith|assertIs|assertNull|assertNotNull|assertSame|assertContains)' || true)"

    if [ -n "${removed_assertions}" ]; then
      echo "✖ [TDD 무결성 위반] ${label} — 기존 테스트 파일(${test_file})의 어설션이 임의 수정·삭제되었습니다:" >&2
      echo "${removed_assertions}" | sed 's/^/    /' >&2
      violations=$((violations + 1))
    fi
  done <<< "${modified_tests}"

  if [ "${violations}" -gt 0 ]; then
    if [ -n "${MIGRATION_COMMIT}" ] && test_migration_allows "${MIGRATION_COMMIT}"; then
      echo "⚠ [TDD 무결성 경고] ${label}: Test-Migration 트레일러로 어설션 삭제 ${violations}개 파일을 허용합니다 (ADR-0030)." >&2
      return 0
    fi
    echo "오류: GREEN(구현) 단계에서 기존 테스트 기대값을 수정하는 것(Silent Test Modification)은 금지됩니다." >&2
    return 1
  fi

  echo "✔ [TDD 무결성 통과] ${label}: 기존 어설션 삭제·변조 0건"
  return 0
}

if [ "${TARGET_REF}" = "--cached" ] || [ "${TARGET_REF}" = "--staged" ]; then
  check_diff_args "스테이징 영역(Staged)" "--cached"
elif [ -n "${TARGET_REF}" ]; then
  if [[ "${TARGET_REF}" == *".."* ]]; then
    check_diff_args "범위(${TARGET_REF})" "${TARGET_REF}"
  else
    MIGRATION_COMMIT="${TARGET_REF}"
    check_diff_args "커밋(${TARGET_REF})" "${TARGET_REF}~1..${TARGET_REF}"
  fi
else
  # 1) 워킹 트리(스테이징 포함) 변경이 있으면 HEAD 대비 변경 검사
  if ! git diff --quiet HEAD -- "${TEST_GLOBS[@]}" 2>/dev/null; then
    check_diff_args "워킹 트리(Uncommitted)" "HEAD"
  # 2) GitHub Actions PR 환경(GITHUB_BASE_REF 설정)에서는 Merge 커밋 뒤에 숨은 PR 내 모든 feat:/fix: 커밋을 개별 전수 검사
  elif [ -n "${GITHUB_BASE_REF:-}" ] && git rev-parse --verify "origin/${GITHUB_BASE_REF}" >/dev/null 2>&1; then
    pr_commits="$(git rev-list --no-merges "origin/${GITHUB_BASE_REF}..HEAD" 2>/dev/null || true)"
    checked_count=0
    while IFS= read -r sha; do
      [ -z "${sha}" ] && continue
      subj="$(git log -1 --format=%s "${sha}" 2>/dev/null || true)"
      if [[ "${subj}" =~ ^(feat|fix): ]]; then
        MIGRATION_COMMIT="${sha}"
        check_diff_args "PR 구현 커밋(${sha:0:7}: ${subj})" "${sha}~1..${sha}"
        checked_count=$((checked_count + 1))
      fi
    done <<< "${pr_commits}"
    if [ "${checked_count}" -eq 0 ]; then
      echo "✔ [TDD 무결성 통과] PR 범위(origin/${GITHUB_BASE_REF}..HEAD) 내 feat:/fix: 커밋 0건"
    fi
  else
    # 3) 로컬 깨끗한 워킹 트리: 최신 커밋 제목이 feat: 또는 fix:인 경우 검사
    last_subject="$(git log -1 --format=%s HEAD 2>/dev/null || true)"
    if [[ "${last_subject}" =~ ^(feat|fix): ]]; then
      MIGRATION_COMMIT="HEAD"
      check_diff_args "최신 구현 커밋(${last_subject})" "HEAD~1..HEAD"
    else
      echo "✔ [TDD 무결성 통과] 최신 커밋(${last_subject})은 비구현(test/docs/chore/Merge) 커밋입니다."
    fi
  fi
fi
