# CuaDriver for a Wayland desktop session (KDE Plasma/KWin on THEBATTLESHIP,
# niri on the other hosts): the pinned driver build and a `cua-driver` CLI that
# joins the calling user's live graphical session.
# Shared by <fleet.system/cua-desktop> and THEBATTLESHIP's Hermes launcher.
{ inputs, pkgs }:
let
  # hermes-agent's pm lock pins its own cua-driver (0.76.3 in Hermes 1.0.8);
  # run a newer release through that derivation (same unpack/autoPatchelf),
  # swapping the source. Bump `version` and the two hashes together.
  version = "0.84.1";
  artifacts = {
    x86_64-linux = {
      arch = "x86_64";
      sha256 = "264a2e629ecb3d3b5217d361f604f043cba6883fafc439c0deb0a02d48b40a3a";
    };
    aarch64-linux = {
      arch = "arm64";
      sha256 = "a78b0641a23af47b96608c13b7b1fe01635a0e5f6a9a1b6a5bb9340519a33769";
    };
  };
  package =
    inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.pm-cua-driver.overrideAttrs
      (_: {
        inherit version;
        buildInputs = (import ./_hermes-tool-libs.nix { inherit inputs pkgs; }).cuaDriver;
        srcs = [
          (
            let
              a = artifacts.${pkgs.stdenv.hostPlatform.system};
            in
            pkgs.fetchurl {
              url = "https://github.com/trycua/cua/releases/download/cua-driver-rs-v${version}/cua-driver-rs-${version}-linux-${a.arch}-binary.tar.gz";
              inherit (a) sha256;
            }
          )
        ];
      });
in
rec {
  bin = "${package}/cua-driver";

  # Join the running graphical session: WAYLAND_DISPLAY / DISPLAY (XWayland)
  # come from the user manager's environment, which the compositor exports
  # into (niri, or Plasma's startplasma). KDE_FULL_SESSION and friends are
  # carried too so the driver's KWin checks see a Plasma session.
  joinSession = ''
    export XDG_RUNTIME_DIR=/run/user/$(id -u)
    export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
    eval "$(${pkgs.systemd}/bin/systemctl --user show-environment \
      | ${pkgs.gnugrep}/bin/grep -E '^(WAYLAND_DISPLAY|DISPLAY|XDG_CURRENT_DESKTOP|XDG_SESSION_TYPE|NIRI_SOCKET|KDE_FULL_SESSION|KDE_SESSION_VERSION)=' \
      | ${pkgs.gnused}/bin/sed 's/^/export /')"
    if [ -z "''${WAYLAND_DISPLAY:-}" ]; then
      echo "no graphical session for $(id -un) right now" >&2
      exit 1
    fi
  '';

  # The driver's own CLI (`cua-driver call …`, `skills install`, the route
  # the cua-driver agent skill prefers), joined to the same session
  # (fleet.coding._.cli._.cua-agent registers the MCP and the skills).
  # kwriteconfig6 is on PATH because `cua-driver kwin-capture on|off` runs it to
  # (un)set the KWin helper's autostart entry in kwinrc.
  cli = pkgs.writeShellScriptBin "cua-driver" ''
    set -eu
    ${joinSession}
    export CUA_DRIVER_RS_ENABLE_WAYLAND=1 CUA_DRIVER_RS_TELEMETRY_ENABLED=0
    export PATH="${pkgs.kdePackages.kconfig}/bin:$PATH"
    exec ${bin} "$@"
  '';
}
