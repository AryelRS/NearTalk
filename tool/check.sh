#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Single validation entry point for humans, agents and CI (CONTRIBUTING.md).
#   tool/check.sh             all checks: guardrails, format, analyze, tests
#   tool/check.sh guardrails  only the fast grep-based project rules
set -euo pipefail
cd "$(dirname "$0")/.."

failures=0
fail() { echo "FAIL: $*" >&2; failures=$((failures + 1)); }

# Prints "file:line:code" for non-comment Dart lines matching $1 under the
# remaining dirs (missing dirs are skipped; generated l10n code is ignored).
find_code() {
  local pattern=$1 dirs=() d
  shift
  for d in "$@"; do [[ -d $d ]] && dirs+=("$d"); done
  ((${#dirs[@]})) || return 0
  grep -rnE --include='*.dart' --exclude-dir=gen -e "$pattern" "${dirs[@]}" |
    grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|/?\*)' || true
}

echo '== guardrails'

# 1. Costly GPU effects are banned unless allowlisted with an ADR (design.md §8).
gpu='BackdropFilter|ImageFilter\.|ShaderMask|FragmentProgram|FragmentShader|saveLayer|ColorFiltered|ClipPath|\bOpacity\(|BoxShadow'
allowed=$(grep -vE '^[[:space:]]*(#|$)' tool/gpu_allowlist.txt | cut -d' ' -f1 || true)
while IFS= read -r hit; do
  grep -qxF "${hit%%:*}" <<<"$allowed" ||
    fail "costly GPU effect without ADR exception (design.md §8): $hit"
done < <(find_code "$gpu" lib)

# 2. Module boundaries (architecture.md §5).
while IFS= read -r hit; do
  fail "lib/core must not import Flutter UI or app layers: $hit"
done < <(find_code "^import 'package:(flutter/(material|widgets|cupertino|painting|rendering)|neartalk/(app|features|shared)/)" lib/core)
while IFS= read -r hit; do
  fail "lib/shared must not import features: $hit"
done < <(find_code "^import 'package:neartalk/features/" lib/shared)
for dir in lib/features/*/; do
  [[ -d $dir ]] || continue
  feature=$(basename "$dir")
  while IFS= read -r hit; do
    fail "features must not import other features: $hit"
  done < <(find_code "^import 'package:neartalk/features/" "$dir" | grep -v "package:neartalk/features/$feature/" || true)
done

# 3. Ephemeral-audio modules never touch persistent storage (INV-001, ADR-0005).
while IFS= read -r hit; do
  fail "audio/session/crypto/protocol/transport code must not persist data: $hit"
done < <(find_code '\bFile\(|RandomAccessFile|IOSink|writeAsBytes|writeAsString|package:(path_provider|shared_preferences|sqflite|drift|hive)' \
  lib/core/audio lib/core/session lib/core/crypto lib/core/protocol lib/core/transport)

# 4. No secrets in source (SECURITY.md). Rough net; review still required.
while IFS= read -r hit; do
  fail "possible secret in source: ${hit%%:*}:$(cut -d: -f2 <<<"$hit")"
done < <(grep -rnEi -e '-----BEGIN [A-Z ]*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|(api[_-]?key|secret|password|passwd|token)[[:space:]]*[:=][[:space:]]*["'\''][^"'\'']{8,}' \
  lib android/app/src 2>/dev/null || true)

# 5. Every source file declares its license (RULES.md §9, ADR-0013).
while IFS= read -r file; do
  head -n 3 "$file" | grep -qE 'SPDX-License-Identifier: (GPL-3\.0-or-later|MPL-2\.0)' ||
    fail "missing SPDX-License-Identifier header: $file"
done < <(find lib test android/app/src tool packages -type f \( -name '*.dart' -o -name '*.kt' -o -name '*.sh' \) \
  -not -path '*/gen/*' 2>/dev/null)

if [[ ${1:-all} != guardrails ]]; then
  echo '== format'
  dart format --output=none --set-exit-if-changed lib test ||
    fail 'dart format (fix with: dart format lib test)'
  echo '== analyze'
  flutter analyze || fail 'flutter analyze'
  echo '== test'
  flutter test || fail 'flutter test'
fi

if ((failures)); then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo 'All checks passed.'
