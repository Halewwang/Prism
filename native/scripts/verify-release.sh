#!/bin/zsh
set -euo pipefail

if (( $# < 3 || $# > 4 )); then
  print -u2 "usage: $0 <Prism.app> <version> <build> [Prism.dmg]"
  exit 64
fi

app="$1"
expected_version="$2"
expected_build="$3"
dmg="${4:-}"

if [[ ! -d "$app" ]]; then
  print -u2 "Prism app not found: $app"
  exit 66
fi

verify_app() {
  local candidate="$1"
  local plist="$candidate/Contents/Info.plist"
  local executable="$candidate/Contents/MacOS/Prism"
  local helper="$candidate/Contents/Helpers/PrismUpdateInstaller"

  [[ -f "$plist" && -x "$executable" ]] || {
    print -u2 "invalid Prism app bundle: $candidate"
    return 1
  }

  local macho
  while IFS= read -r -d '' macho; do
    if file -b "$macho" | grep -q 'Mach-O'; then
      lipo "$macho" -verify_arch arm64
      lipo "$macho" -verify_arch x86_64
    fi
  done < <(find "$candidate/Contents" -type f -print0)

  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" == "com.prism.app" ]]
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" == "$expected_version" ]]
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")" == "$expected_build" ]]

  local sparkle_key
  sparkle_key="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$plist" 2>/dev/null || true)"
  python3 - "$sparkle_key" <<'PY'
import base64, sys
raw = base64.b64decode(sys.argv[1].strip(), validate=True)
if len(raw) != 32:
    raise SystemExit("SUPublicEDKey in Info.plist must be a valid 32-byte Base64 Ed25519 key")
PY

  codesign --verify --deep --strict --verbose=2 "$candidate"
  codesign -d --verbose=4 "$candidate" 2>&1 | grep -q 'flags=.*runtime'
  if [[ -x "$helper" ]]; then
    codesign -d --verbose=4 "$helper" 2>&1 | grep -q 'flags=.*runtime'
  fi
  spctl --assess --type execute --verbose=4 "$candidate"
  xcrun stapler validate "$candidate"
}

verify_app "$app"

if [[ -n "$dmg" ]]; then
  [[ -f "$dmg" ]] || {
    print -u2 "Prism DMG not found: $dmg"
    exit 66
  }
  codesign --verify --verbose=2 "$dmg"
  spctl --assess --type open --context context:primary-signature --verbose=4 "$dmg"
  xcrun stapler validate "$dmg"

  mount_root="$(mktemp -d "${TMPDIR:-/tmp}/prism-release-mount.XXXXXX")"
  mounted=false
  cleanup() {
    if [[ "$mounted" == true ]]; then
      hdiutil detach "$mount_root" -quiet || hdiutil detach -force "$mount_root" -quiet || true
    fi
    rmdir "$mount_root" || true
  }
  trap cleanup EXIT
  mounted=true
  hdiutil attach "$dmg" -readonly -nobrowse -mountpoint "$mount_root" >/dev/null

  [[ -d "$mount_root/Prism.app" ]] || {
    print -u2 "DMG must contain Prism.app at root"
    exit 65
  }
  verify_app "$mount_root/Prism.app"
fi

print "Release verification passed for Prism $expected_version ($expected_build)."
