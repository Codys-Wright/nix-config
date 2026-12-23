# Hermes on starcommand can see and drive cody's real desktop (KDE Plasma, KWin
# on Wayland) on request: the `battleship` profile's MCP servers run
# `ssh -l cody battleship hermes-desktop-mcp cuadriver|loft-mcp`, which joins
# cody's live graphical session and starts CuaDriver (native Wayland) or
# `loft mcp`. (The starcommand agent key already logs in as cody; Cody chose to
# keep that.) The agent user's private Bot Desktop is separate
# (fleet.system._.agent-bot-desktop). The `cua-driver` CLI and daemon come
# from <fleet.system/cua-desktop>.
{ inputs, ... }:
{
  den.aspects.THEBATTLESHIP-hermes-desktop.nixos =
    { pkgs, ... }:
    let
      cua = import ../../modules/system/_cua-driver.nix { inherit inputs pkgs; };
      launcher = pkgs.writeShellScriptBin "hermes-desktop-mcp" ''
        set -eu
        ${cua.joinSession}
        case "''${1:-cuadriver}" in
          cuadriver)
            export CUA_DRIVER_RS_ENABLE_WAYLAND=1 CUA_DRIVER_RS_TELEMETRY_ENABLED=0
            # --legacy-mcp: since 0.77 (Hermes 1.0.8 pins 0.76.3) a bare `mcp` serves four packed tools
            # (apps, computer, browser, recording). Hermes reads the per-tool
            # schemas from tools/list; against the packed ones its element
            # clicks fail (unknown argument element_index) and foreground input
            # is refused (foreground_unsupported). The legacy surface is what
            # the driver's own manifest tells Hermes to launch.
            exec ${cua.bin} mcp --legacy-mcp --no-overlay
            ;;
          loft-mcp)
            for loft in "$HOME/.nix-profile/bin/loft" "/etc/profiles/per-user/$(id -un)/bin/loft"; do
              [ -x "$loft" ] && exec "$loft" mcp
            done
            echo "loft is not installed for $(id -un)" >&2
            exit 1
            ;;
          *)
            echo "usage: hermes-desktop-mcp [cuadriver|loft-mcp]" >&2
            exit 1
            ;;
        esac
      '';
    in
    {
      environment.systemPackages = [ launcher ];
    };
}
