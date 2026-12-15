# Patchbay (github.com/FastTrackStudios/patchbay): the studio routing engine,
# headless, as an always-on user service. It owns the PipeWire wiring (input
# buses, virtual sinks, routes), talks to the hardware families (Galaxy32 via
# antelope-manager-server, Apollos via ua-mixer-daemon, Yamaha TF, Dante) and
# serves `ws://<bind>/vox` for the `patchbay` CLI and the desktop window, which
# joins this engine instead of starting its own.
#
# The binary is not a nix package yet (large dioxus workspace with git deps):
# the service runs whatever is installed at `binary`, so a dev build goes live
# with `install -Dm755 target/<profile>/patchbay <binary>` and
# `systemctl --user restart patchbay`. The rig config (buses, routes, sinks)
# changes at runtime through the CLI and lives in `config`, not in nix.
{ lib, ... }:
{
  fleet.audio._.patchbay = {
    description = "Patchbay studio routing engine (headless user service)";

    settings.user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Only this user's session runs the patchbay engine (null = no service)";
    };

    settings.binary = lib.mkOption {
      type = lib.types.str;
      default = "%h/.local/share/patchbay/bin/patchbay";
      description = "The patchbay CLI binary the service runs (`patchbay serve`); systemd specifiers allowed";
    };

    settings.configFile = lib.mkOption {
      type = lib.types.str;
      default = "%h/.config/fts/patchbay/patchbay.styx";
      description = "PATCHBAY_CONFIG: the runtime rig config (buses, routes, virtual sinks)";
    };

    settings.bind = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1:4046";
      description = "Where the engine serves /vox (and the browser remote, when bundled)";
    };

    includes = [
      (
        { host, ... }:
        let
          cfg = host.settings.audio.patchbay;
        in
        {
          nixos =
            { pkgs, ... }:
            {
              systemd.user.services.patchbay = lib.mkIf (cfg.user != null) {
                description = "Patchbay studio routing engine";
                wantedBy = [ "default.target" ];
                wants = [
                  "pipewire.service"
                  "wireplumber.service"
                ];
                after = [
                  "pipewire.service"
                  "wireplumber.service"
                ];
                unitConfig = {
                  ConditionUser = cfg.user;
                  ConditionPathExists = cfg.binary;
                };
                # Tools the engine shells out to (pw-dump/pw-link/pw-metadata,
                # pactl/parec, wpctl, systemctl for `patchbay services`).
                path = [
                  pkgs.pipewire
                  pkgs.pulseaudio
                  pkgs.wireplumber
                  pkgs.systemd
                  pkgs.coreutils
                ];
                environment = {
                  PATCHBAY_CONFIG = cfg.configFile;
                  RUST_LOG = "info";
                };
                serviceConfig = {
                  ExecStart = "${cfg.binary} serve --bind ${cfg.bind}";
                  Restart = "always";
                  RestartSec = 3;
                };
              };
            };
        }
      )
    ];
  };
}
