#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Single validation entry point for humans, agents and CI (CONTRIBUTING.md).
#   tool/check.sh             all checks: guardrails, format, analyze, tests
#   tool/check.sh guardrails  only the fast grep-based project rules
set -euo pipefail
cd "$(dirname "$0")/.."

# R-018: sodium's build hook extracts libsodium to TMPDIR and renames it next to
# the build when the repo path has spaces; rename fails across filesystems, so
# TMPDIR must be on the repo's filesystem. ponytail: assumes $HOME/.cache shares
# it; set NEARTALK_KEEP_TMPDIR and your own TMPDIR if the repo is on another mount.
if [[ $PWD == *' '* && -z ${NEARTALK_KEEP_TMPDIR:-} ]]; then
  export TMPDIR="$HOME/.cache/neartalk-tmp"
  mkdir -p "$TMPDIR"
fi

# Guardrail 6 reads the resolved packages: refresh them after a branch switch or
# a pubspec change, as `flutter analyze` would only do later.
config=.dart_tool/package_config.json
if [[ ! -f $config || pubspec.yaml -nt $config || pubspec.lock -nt $config ]]; then
  flutter pub get >/dev/null
fi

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
done < <(find lib test integration_test android/app/src tool packages -type f \( -name '*.dart' -o -name '*.kt' -o -name '*.sh' \) \
  -not -path '*/gen/*' 2>/dev/null)

# 6. The libsodium source that sodium's build hook compiles is the signed
# upstream release (ADR-0006 B-06; the hook does not check the signature).
libsodium_sha256=d7554ece208ff9a49b27ec9c82fd2c88058655fb8fbed2eebea6011048a24dfd
# Only %20 is decoded from the file:// URI; pub cache paths have no other escapes.
sodium_root=$(grep -A1 '"name": "sodium"' .dart_tool/package_config.json 2>/dev/null |
  sed -n 's|.*"rootUri": "file://\(.*\)",|\1|p' | sed -e 's/%20/ /g' -e 's|^/\([A-Za-z]:\)|\1|' || true)
if [[ -z $sodium_root ]]; then
  fail 'sodium package not resolved (run: flutter pub get)'
else
  echo "$libsodium_sha256  $sodium_root/3rdparty/libsodium-1.0.21-stable.tar.gz" | sha256sum --check --status ||
    fail "libsodium source tarball does not match the pinned SHA-256 (ADR-0006 B-06): $sodium_root"
fi

# 7. Primitives with an explicit counter stay inside lib/core/crypto, so
# senders go through FrameSealer (ADR-0006 C1.1); test hooks never reach lib/.
while IFS= read -r hit; do
  fail "crypto primitive outside lib/core/crypto (ADR-0006 C1.1): $hit"
done < <(find_code '\b(aeadSeal|aeadOpen|hkdf)\b' lib | grep -v '^lib/core/crypto/' || true)
while IFS= read -r hit; do
  fail "test-only crypto hook used in lib/ (ADR-0006 B-04): $hit"
done < <(find_code '\.(debugUseEphemeral|debugSkipTo)\(' lib)

# 8. Only the two QR widgets import flutter_zxing or its camera (ADR-0011).
while IFS= read -r hit; do
  fail "flutter_zxing/camera outside the QR widgets (ADR-0011): $hit"
done < <(find_code "^(import|export) ['\"]package:(flutter_zxing|camera|image_picker)" lib |
  grep -vE '^lib/features/pairing/ui/widgets/qr_(scanner|code)_view\.dart:' || true)

if [[ ${1:-all} != guardrails ]]; then
  echo '== format'
  dart format --output=none --set-exit-if-changed lib test integration_test tool ||
    fail 'dart format (fix with: dart format lib test integration_test tool)'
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
