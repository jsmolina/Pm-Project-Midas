#!/bin/bash
# Native SDL game; PortMaster supplies controller mappings and platform setup.
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)" || exit 1
GAMEDIR="$script_dir/project_midas"
if [[ ! -d "$GAMEDIR" ]]; then
  echo "Missing project_midas folder beside Project Midas.sh"
  exit 1
fi
cd "$GAMEDIR" || exit 1
exec > >(tee "$GAMEDIR/log.txt") 2>&1

pm_data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
controlfolder=""
for candidate in /opt/system/Tools/PortMaster /opt/tools/PortMaster "$pm_data_home/PortMaster" "$script_dir/PortMaster" /roms/ports/PortMaster; do
  if [[ -f "$candidate/control.txt" ]]; then
    controlfolder="$candidate"
    break
  fi
done
if [[ -z "$controlfolder" ]]; then
  echo "PortMaster not found. Install/update PortMaster before starting this port."
  exit 1
fi
source "$controlfolder/control.txt" || exit 1
if [[ -f "$controlfolder/mod_${CFW_NAME}.txt" ]]; then
  source "$controlfolder/mod_${CFW_NAME}.txt" || exit 1
fi
get_controls
finish() {
  result=$?
  trap - EXIT
  pm_finish
  exit "$result"
}
trap finish EXIT
fail() {
  echo "ERROR: $*"
  if declare -F pm_message >/dev/null; then
    pm_message "$*"
  fi
  exit 1
}

[[ "$(uname -m)" == aarch64 || "$(uname -m)" == arm64 ]] || fail "This port requires 64-bit ARM Linux."
glibc_version="$(getconf GNU_LIBC_VERSION 2>/dev/null)"
echo "Firmware: ${CFW_NAME:-unknown}; CPU: $(uname -m); $glibc_version"
if ! printf '%s\n' "$glibc_version" | awk '{split($2,v,"."); exit !(v[1]>2 || (v[1]==2 && v[2]>=35))}'; then
  fail "This build needs GLIBC 2.35 or newer (dArkOS/dArkOSRE)."
fi
binary="$GAMEDIR/project_midas.aarch64"
[[ -f "$binary" ]] || fail "Missing project_midas.aarch64; copy the full port package."
rom="$GAMEDIR/data/ge007.ntsc-final.z64"
[[ -f "$rom" ]] || fail "Copy your uncompressed US ROM to project_midas/data/ge007.ntsc-final.z64"
expected=abe01e4aeb033b6c0836819f549c791b26cfde83
actual="$(sha1sum "$rom" 2>/dev/null)"
[[ "${actual%% *}" == "$expected" ]] || fail "Wrong ROM checksum. Use the US NTSC big-endian .z64 image."
mkdir -p "$GAMEDIR/conf" || fail "The game folder is not writable."
chmod +x "$binary" || fail "Cannot make the game executable."
export SDL_GAMECONTROLLERCONFIG="${sdl_controllerconfig:-${SDL_GAMECONTROLLERCONFIG:-}}"
export LD_LIBRARY_PATH="$GAMEDIR/libs.aarch64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
export SDL_VIDEO_EGL_DRIVER="${SDL_VIDEO_EGL_DRIVER:-libEGL.so.1}"
export SDL_VIDEO_GL_DRIVER="${SDL_VIDEO_GL_DRIVER:-libGLESv2.so.2}"
if [[ -n "${GPTOKEYB:-}" ]]; then
  # Native gamepad controls: gptokeyb only handles PortMaster's exit shortcut.
  $GPTOKEYB "project_midas.aarch64" &
fi
pm_platform_helper "$binary"
cd "$GAMEDIR" || exit 1
"$binary" --no-launcher --portable --basedir "$GAMEDIR" --savedir "$GAMEDIR/conf" "$@"
exit $?
