#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
app_path="${1:?signed app required}"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app_path/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
dist="$project_dir/dist"
mkdir -p "$dist"
archive="MMF-Gesture-Fix-$version.app.zip"
codesign --verify --strict --deep --all-architectures "$app_path"
xcrun stapler validate "$app_path"
spctl --assess --type execute "$app_path"
lipo "$app_path/Contents/MacOS/MMFGestureFix" -verify_arch arm64 x86_64
ditto -c -k --keepParent "$app_path" "$dist/$archive"
(cd "$dist" && shasum -a 256 "$archive" > "$archive.sha256")
python3 - "$project_dir" "$archive" "$version" <<'PY'
import hashlib, json, pathlib, subprocess, sys
root, name, version = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
archive = root / 'dist' / name
manifest = {
    'version': version,
    'source_commit': subprocess.check_output(['git', '-C', str(root), 'rev-parse', 'HEAD'], text=True).strip(),
    'asset': name, 'sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
    'bytes': archive.stat().st_size, 'architectures': ['arm64', 'x86_64'],
    'developer_id_signed': True, 'notarization': 'Accepted',
    'ticket_stapled': True, 'gatekeeper': 'accepted',
    'compatibility': {'macOS_major': 27, 'official_helper_build': 24898},
}
(root / 'dist' / 'release-manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
PY
printf 'Release package ready: %s\n' "$dist/$archive"
