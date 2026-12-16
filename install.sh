#!/usr/bin/env bash
# Installs swan (`swift android`).
#   curl -fsSL https://github.com/atpugvaraa/swan/releases/latest/download/install.sh | bash
# SWAN_VERSION=v0.1.0 picks a release; SWAN_BASE_URL overrides where assets come from (tests); SWAN_INSTALL_DIR picks the directory (default ~/.local/bin); SWAN_SKIP_LINK=1 leaves the toolchain alone (tests).
# In CI (CI is set) or with SWAN_SKIP_CHECKS=1 it only installs: `swift-android setup` does the checking.
set -euo pipefail

REPO=atpugvaraa/swan
case "$(uname -s)-$(uname -m)" in
  Darwin-*) ASSET=swan-macos-universal.tar.gz ;;
  Linux-x86_64) ASSET=swan-linux-x86_64.tar.gz ;;
  *) echo "swan has no build for $(uname -s) $(uname -m)" >&2; exit 1 ;;
esac

if [ -n "${SWAN_BASE_URL:-}" ]; then BASE="$SWAN_BASE_URL"
elif [ -n "${SWAN_VERSION:-}" ]; then BASE="https://github.com/$REPO/releases/download/$SWAN_VERSION"
else BASE="https://github.com/$REPO/releases/latest/download"; fi

DIR="${SWAN_INSTALL_DIR:-$HOME/.local/bin}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "Downloading $ASSET"
curl -fsSL "$BASE/$ASSET" -o "$TMP/$ASSET"
curl -fsSL "$BASE/checksums.txt" -o "$TMP/checksums.txt"
EXPECTED="$(grep " $ASSET\$" "$TMP/checksums.txt" | cut -d' ' -f1)"
ACTUAL="$( (sha256sum "$TMP/$ASSET" 2>/dev/null || shasum -a 256 "$TMP/$ASSET") | cut -d' ' -f1)"
[ -n "$EXPECTED" ] && [ "$EXPECTED" = "$ACTUAL" ] || { echo "checksum mismatch for $ASSET" >&2; exit 1; }
tar -xzf "$TMP/$ASSET" -C "$TMP" swift-android

# sudo only when the directory is not ours.
SUDO=""
mkdir -p "$DIR" 2>/dev/null || true
[ -w "$DIR" ] || SUDO="sudo"
$SUDO mkdir -p "$DIR"
$SUDO install -m 755 "$TMP/swift-android" "$DIR/swift-android"
echo "Installed $DIR/swift-android"
case ":$PATH:" in *":$DIR:"*) ;; *) echo "Add $DIR to your PATH." ;; esac

if [ -n "${CI:-}" ] || [ -n "${SWAN_SKIP_CHECKS:-}" ]; then exit 0; fi

# What swan needs next. Missing pieces are reported, not fatal.
echo
if command -v swift >/dev/null; then
  echo "ok  swift: $(swift --version 2>&1 | head -1)"
  if swift sdk list 2>/dev/null | grep -qi android; then echo "ok  Swift SDK for Android"
  else echo "--  Swift SDK for Android: https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html"; fi
  [ -n "${SWAN_SKIP_LINK:-}" ] || "$DIR/swift-android" install || echo "--  could not link into the toolchain; use a swift.org toolchain (swiftly), not Xcode's"
else
  echo "--  swift: install a swift.org toolchain with swiftly: https://www.swift.org/install"
fi
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
for guess in "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do [ -z "$SDK" ] && [ -d "$guess" ] && SDK="$guess"; done
if [ -n "$SDK" ] && ls "$SDK"/ndk/* >/dev/null 2>&1; then echo "ok  Android SDK and NDK: $SDK"
else echo "--  Android SDK with an NDK: sdkmanager \"ndk;30.0.16248370\" (set ANDROID_HOME)"; fi
command -v javac >/dev/null && echo "ok  javac" || echo "--  JDK (only for apps and .aar with Java)"
command -v adb >/dev/null && echo "ok  adb" || echo "--  adb (only for swift android run)"
