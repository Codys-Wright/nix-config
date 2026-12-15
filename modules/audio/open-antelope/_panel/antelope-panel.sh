# antelope-panel: run Antelope's galaxy32 control panel on Linux from your
# own copy of galaxy32.app, against a Manager Server (open-antelope's
# antelope-manager-server) on this machine.
#
# @python@, @extractor@, @boot@ and @defaultPanel@ are filled in by Nix.
set -euo pipefail

panel=${OPEN_ANTELOPE_PANEL:-@defaultPanel@}
panel=${panel/#\~/$HOME}
data=${OPEN_ANTELOPE_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/open-antelope}
cache=${XDG_CACHE_HOME:-$HOME/.cache}/open-antelope/panel

exe=$panel/Contents/MacOS/galaxy32
if [[ ! -f $exe ]]; then
  cat >&2 <<EOF
antelope-panel: no galaxy32.app at $panel

Copy the panel from a Mac with Antelope's software installed, e.g.
  rsync -a mac:/Users/Shared/.AntelopeAudio/galaxy32/panels/<version>/galaxy32.app \\
    ${panel%/galaxy32.app}/
or point OPEN_ANTELOPE_PANEL at a galaxy32.app.
EOF
  exit 1
fi

# One unpacked copy per panel build (size + mtime of the frozen executable).
key=$(stat -L -c '%s-%Y' "$exe")
work=$cache/$key
if [[ ! -f $work/galaxy32_extracted/main.pyc ]]; then
  echo "antelope-panel: unpacking $exe (once per panel version)..." >&2
  rm -rf "$work.tmp"
  mkdir -p "$work.tmp"
  (cd "$work.tmp" && @python@ -I @extractor@ "$exe" >&2)
  # A package whose PYZ entry is not flagged as one comes out as X.pyc next
  # to its X/ directory (antelope.tips): make it X/__init__.pyc.
  find "$work.tmp" -name '*.pyc' -print0 | while IFS= read -r -d '' f; do
    d=${f%.pyc}
    if [[ -d $d && ! -e $d/__init__.pyc ]]; then mv "$f" "$d/__init__.pyc"; fi
  done
  rm -rf "$work"
  mv "$work.tmp" "$work"
fi

# The overlay: vendor-only packages from the archive + the app's resources.
pyz=$work/galaxy32_extracted/PYZ-00.pyz_extracted
overlay=$work/overlay
rm -rf "$overlay"
mkdir -p "$overlay"
for p in antelope app settingspy zeroconf ifaddr appnope; do
  ln -s "$pyz/$p" "$overlay/$p"
done
ln -s "$(readlink -f "$panel/Contents/Resources/resources")" "$overlay/resources"

export OA_PANEL_MAIN=$work/galaxy32_extracted/main.pyc
export OA_PANEL_OVERLAY=$overlay
export OA_DATA_DIR=$data

args=(--debugserver --localonly --noreg)
if [[ -n ${OPEN_ANTELOPE_DEVICE:-@defaultDevice@} ]]; then
  args+=(--use-device "${OPEN_ANTELOPE_DEVICE:-@defaultDevice@}")
fi
exec @python@ -s @boot@ "${args[@]}" "$@"
