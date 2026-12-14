# open-apollo's mixer daemon (TCP 4710 Console protocol, 4720 mixer
# protocol), plus its udev access rule.
#
# The daemon keeps its state next to its own script (mixer-engine/state),
# read-only in the store: the patch reads OA_STATE_DIR first, which the
# user unit points at $XDG_STATE_HOME/open-apollo. Sessions, presets and
# snapshots all live beside the state file.
{
  lib,
  stdenvNoCC,
  makeWrapper,
  python3,
  pipewire,
  src,
  version,
}:
let
  python = python3.withPackages (ps: [ ps.zeroconf ]); # zeroconf: Bonjour, optional upstream
in
stdenvNoCC.mkDerivation {
  pname = "open-apollo-mixer-daemon";
  inherit version src;

  nativeBuildInputs = [ makeWrapper ];

  postPatch = ''
    substituteInPlace mixer-engine/ua_mixer_daemon.py \
      --replace-fail 'return SCRIPT_DIR / "state" / f"{stem}.state.json"' \
                     'return Path(os.environ.get("OA_STATE_DIR") or (SCRIPT_DIR / "state")) / f"{stem}.state.json"'
  '';

  installPhase = ''
    runHook preInstall
    share=$out/share/open-apollo
    mkdir -p $share
    cp -r mixer-engine tools devices $share/
    install -Dm644 configs/udev/70-ua-apollo-access.rules \
      $out/lib/udev/rules.d/70-ua-apollo-access.rules
    makeWrapper ${python}/bin/python3 $out/bin/ua-mixer-daemon \
      --add-flags $share/mixer-engine/ua_mixer_daemon.py \
      --chdir $share/mixer-engine \
      --prefix PATH : ${lib.makeBinPath [ pipewire ]}
    runHook postInstall
  '';

  meta = {
    description = "open-apollo mixer daemon for Universal Audio Apollo interfaces";
    homepage = "https://github.com/rolotrealanis98/open-apollo";
    license = lib.licenses.gpl2Only;
    mainProgram = "ua-mixer-daemon";
    platforms = lib.platforms.linux;
  };
}
