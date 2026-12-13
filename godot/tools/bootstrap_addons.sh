#!/usr/bin/env bash
# Downloads only official, version-pinned Godot extension release archives.
set -euo pipefail
cd "$(dirname "$0")/.."
CACHE="${TMPDIR:-/tmp}/return-policy-addons"
mkdir -p "$CACHE" addons

install_zip() {
  local name="$1" url="$2" archive="$CACHE/${3//\//_}"
  if [ ! -f "$archive" ]; then
    curl --fail --location --retry 3 --output "$archive" "$url"
  fi
  rm -rf "$CACHE/$name"
  mkdir -p "$CACHE/$name"
  unzip -q -o "$archive" -d "$CACHE/$name"
  local source
  source="$(find "$CACHE/$name" -type d -path "*/addons/$4" -print -quit)"
  if [ -z "$source" ]; then
    printf 'Missing addons/%s in %s\n' "$4" "$url" >&2
    exit 1
  fi
  rsync -a --delete "$source/" "addons/$4/"
}

install_zip terrain \
  'https://github.com/TokisanGames/Terrain3D/releases/download/v1.1.0-stable/Terrain3D_v1.1.0-stable.zip' \
  terrain.zip terrain_3d
install_zip effekseer \
  'https://github.com/effekseer/EffekseerForGodot4/releases/download/1.80.5.1/EffekseerForGodot4-180_5_1.zip' \
  effekseer.zip effekseer
install_zip voxel \
  'https://github.com/Zylann/godot_voxel/releases/download/v1.7x/GodotVoxelExtension.zip' \
  voxel.zip zylann.voxel

printf 'Installed Terrain3D 1.1.0, Effekseer 1.80.5.1, Voxel Tools 1.7.\n'
printf 'Jolt and Recast navigation are supplied by the official Godot 4.7.2 engine.\n'
