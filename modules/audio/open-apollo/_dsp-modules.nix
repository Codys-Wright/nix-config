# The UA Console input-strip DSP modules ("Bill" modules 0EB 0DA 0A5 0C2 12B
# 0DB 0C9) that ua_apollo's input_strips option loads with request_firmware.
# They are Universal Audio's files, from your own UAD install, so they never
# go in this (public) repo: only the tarball's hash does. Add it to the store
# by hand on each host that enables input strips:
#
#   python3 tools/extract-ua-dsp-modules.py --out dsp   # open-apollo repo, on a Mac
#                                                       # or Windows UAD install
#   tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
#       -C dsp -cf ua-dsp-modules.tar 0a5.bill 0c2.bill 0c9.bill 0da.bill 0db.bill 0eb.bill 12b.bill
#   nix-store --add-fixed sha256 ua-dsp-modules.tar
#
# Taken from voyager's UAD install on 2026-12-14 (a copy lives in
# /run/media/Development/codys-wright/hardware-capture/voyager-2026-12-14/ua).
{
  requireFile,
  runCommand,
}:
let
  tarball = requireFile {
    name = "ua-dsp-modules.tar";
    hash = "sha256-fxnHcB0ao2WCxvKdYz/Hh/Gxo+CPvBM4T9QX7O5R0ww=";
    message = ''
      ua-dsp-modules.tar (UA's Console input-strip DSP modules) is not in the
      store. Extract it from your own UAD install and add it with
      `nix-store --add-fixed sha256 ua-dsp-modules.tar`; the steps are at the
      top of modules/audio/open-apollo/_dsp-modules.nix.
    '';
  };
in
runCommand "ua-dsp-modules" { } ''
  mkdir -p $out/lib/firmware/universal-audio/dsp
  tar -xf ${tarball} -C $out/lib/firmware/universal-audio/dsp
''
