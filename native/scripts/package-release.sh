#!/bin/zsh
set -euo pipefail

if (( $# != 2 )); then
  print -u2 "usage: $0 <version> <build>"
  exit 64
fi

version="$1"
build="$2"
[[ "$version" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || {
  print -u2 "invalid semantic version: $version"
  exit 64
}
[[ "$build" =~ '^[0-9]+$' ]] || {
  print -u2 "invalid numeric build: $build"
  exit 64
}

for required in DEVELOPER_ID_APPLICATION DEVELOPMENT_TEAM NOTARY_PROFILE SPARKLE_PUBLIC_ED_KEY SPARKLE_ED_PRIVATE_KEY_FILE SPARKLE_TOOLS_ROOT; do
  [[ -n "${(P)required:-}" ]] || {
    print -u2 "missing required environment value: $required"
    exit 78
  }
done

[[ "$DEVELOPMENT_TEAM" =~ '^[A-Z0-9]{10}$' ]] || {
  print -u2 "invalid Apple DEVELOPMENT_TEAM identifier"
  exit 78
}

# Verify Sparkle public key is valid 32-byte Base64 Ed25519 key and private key file is mode 0600 regular file.
python3 - "$SPARKLE_PUBLIC_ED_KEY" "$SPARKLE_ED_PRIVATE_KEY_FILE" <<'PY'
import base64, os, stat, sys
pub_raw = base64.b64decode(sys.argv[1].strip(), validate=True)
if len(pub_raw) != 32:
    raise SystemExit("SPARKLE_PUBLIC_ED_KEY must decode to 32 bytes")
key_path = sys.argv[2]
st = os.lstat(key_path)
if not stat.S_ISREG(st.st_mode):
    raise SystemExit("SPARKLE_ED_PRIVATE_KEY_FILE must be a regular non-symlink file")
if st.st_uid != os.getuid() or (stat.S_IMODE(st.st_mode) & 0o077) != 0:
    raise SystemExit("SPARKLE_ED_PRIVATE_KEY_FILE must be owned by current user with 0600 permissions")
PY

# Keep private key path out of child tool environments (xcodebuild test / dmgbuild).
sparkle_key_file="$SPARKLE_ED_PRIVATE_KEY_FILE"
unset SPARKLE_ED_PRIVATE_KEY_FILE SPARKLE_ED_PRIVATE_KEY

script_dir="${0:A:h}"
native_root="${script_dir:h}"
tools_root="${SPARKLE_TOOLS_ROOT:A}"
generate_appcast="$tools_root/bin/generate_appcast"
verify_release="$script_dir/verify-release.sh"
output_root="$native_root/build/release/$version-$build"
archive="$output_root/Prism.xcarchive"
export_dir="$output_root/export"
appcast_input="$output_root/appcast-input"
appcast="$output_root/appcast.xml"
dmg="$output_root/Prism-$version.dmg"

[[ -x "$generate_appcast" ]] || {
  print -u2 "Sparkle generate_appcast is not executable under SPARKLE_TOOLS_ROOT"
  exit 69
}
[[ -x "$verify_release" ]] || {
  print -u2 "release verifier is not executable: $verify_release"
  exit 69
}
[[ ! -e "$output_root" ]] || {
  print -u2 "release output already exists: $output_root"
  exit 73
}

mkdir -p "$output_root"
runtime_export_options="$output_root/ExportOptions.plist"
cp "$native_root/Config/ExportOptions.plist" "$runtime_export_options"
/usr/libexec/PlistBuddy -c "Add :teamID string $DEVELOPMENT_TEAM" "$runtime_export_options"

cd "$native_root"
zsh scripts/generate-project.sh
xcodebuild -project PrismNative.xcodeproj -scheme PrismNative-Unit \
  -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
xcodebuild -project PrismNative.xcodeproj -scheme PrismNative-Release \
  -configuration Release -archivePath "$archive" archive \
  ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  SPARKLE_PUBLIC_ED_KEY="$SPARKLE_PUBLIC_ED_KEY" \
  CODE_SIGN_IDENTITY="$DEVELOPER_ID_APPLICATION"
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export_dir" \
  -exportOptionsPlist "$runtime_export_options"

app="$export_dir/Prism.app"
[[ -d "$app" ]] || {
  print -u2 "export did not produce Prism.app"
  exit 65
}
ditto -c -k --keepParent "$app" "$output_root/Prism-notary.zip"
xcrun notarytool submit "$output_root/Prism-notary.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
zsh scripts/create-installer-dmg.sh "$app" "$dmg"
codesign --force --sign "$DEVELOPER_ID_APPLICATION" --timestamp "$dmg"
xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$dmg"
zsh "$verify_release" "$app" "$version" "$build" "$dmg"

mkdir "$appcast_input"
cp "$dmg" "$appcast_input/"
"$generate_appcast" \
  --ed-key-file "$sparkle_key_file" \
  --download-url-prefix "https://github.com/Halewwang/Prism/releases/download/v$version/" \
  -o "$appcast" \
  "$appcast_input"
[[ -s "$appcast" ]] || {
  print -u2 "Sparkle did not generate an appcast"
  exit 65
}

# Verify generated appcast XML contains a valid Sparkle EdDSA signature matching the DMG size.
python3 - "$appcast" "$dmg" <<'PY'
import base64, os, sys, xml.etree.ElementTree as ET
tree = ET.parse(sys.argv[1])
dmg_size = str(os.path.getsize(sys.argv[2]))
ns = {"sparkle": "http://www.andymatuschak.org/xml-namespaces/sparkle"}
enclosures = tree.findall(".//enclosure")
if not enclosures:
    raise SystemExit("appcast.xml contains no <enclosure>")
enc = enclosures[0]
sig = enc.attrib.get(f"{{{ns['sparkle']}}}edSignature", "")
sig_bytes = base64.b64decode(sig, validate=True)
if len(sig_bytes) != 64:
    raise SystemExit("appcast.xml enclosure missing valid 64-byte sparkle:edSignature")
if enc.attrib.get("length") != dmg_size:
    raise SystemExit("appcast.xml enclosure length does not match DMG size")
PY

print "Verified release artifacts are in: $output_root"
