#!/usr/bin/env bash
# install.sh against a fake release: a stub swift-android in a tarball, with checksums.txt.
# It must install the stub, and it must refuse a tarball whose checksum does not match.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

case "$(uname -s)-$(uname -m)" in
  Darwin-*) ASSET=swan-macos-universal.tar.gz ;;
  Linux-x86_64) ASSET=swan-linux-x86_64.tar.gz ;;
  *) echo "skipped: install.sh has no build for $(uname -s) $(uname -m)"; exit 0 ;;
esac
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$TMP/rel" "$TMP/stage" "$TMP/home"
printf '#!/bin/sh\necho "stub swift-android $*"\n' > "$TMP/stage/swift-android"
chmod +x "$TMP/stage/swift-android"; echo license > "$TMP/stage/LICENSE"
tar -C "$TMP/stage" -czf "$TMP/rel/$ASSET" swift-android LICENSE
SUM="$( (sha256sum "$TMP/rel/$ASSET" 2>/dev/null || shasum -a 256 "$TMP/rel/$ASSET") | cut -d' ' -f1)"
echo "$SUM  $ASSET" > "$TMP/rel/checksums.txt"

install() { HOME="$TMP/home" SWAN_BASE_URL="file://$TMP/rel" SWAN_INSTALL_DIR="$TMP/bin" SWAN_SKIP_LINK=1 bash "$ROOT/install.sh"; }

# Outside CI it reports what swan needs; in CI it only installs (setup does the checking there).
env -u CI -u SWAN_SKIP_CHECKS HOME="$TMP/home" SWAN_BASE_URL="file://$TMP/rel" SWAN_INSTALL_DIR="$TMP/bin" SWAN_SKIP_LINK=1 bash "$ROOT/install.sh" > "$TMP/out" 2>&1 \
  || { cat "$TMP/out"; fail "install.sh failed on a good release"; }
grep -qE '^(ok|--)  swift' "$TMP/out" || fail "outside CI install.sh should report on swift"
rm -rf "$TMP/bin"
CI=true install > "$TMP/ci-out" 2>&1 || { cat "$TMP/ci-out"; fail "install.sh failed in CI mode"; }
! grep -qE '^(ok|--)  ' "$TMP/ci-out" || fail "in CI install.sh should not run its checks"
[ -x "$TMP/bin/swift-android" ] || fail "CI mode did not install"
rm -rf "$TMP/bin"
install > /dev/null 2>&1
[ "$("$TMP/bin/swift-android" hi)" = "stub swift-android hi" ] || fail "the installed binary is not the one in the tarball"

rm -rf "$TMP/bin"
echo "0000000000000000000000000000000000000000000000000000000000000000  $ASSET" > "$TMP/rel/checksums.txt"
if install > /dev/null 2>&1; then fail "install.sh accepted a tarball with the wrong checksum"; fi
[ ! -e "$TMP/bin/swift-android" ] || fail "a rejected tarball was installed anyway"
echo "install.sh: ok"
