# Patchbay (github.com/FastTrackStudios/patchbay): the studio routing engine,
# headless, as an always-on user service. It owns the PipeWire wiring (input
# buses, virtual sinks, routes), talks to the hardware families (Galaxy32 via
# antelope-manager-server, Apollos via ua-mixer-daemon, Yamaha TF, Dante) and
# serves `ws://<bind>/vox` for the `patchbay` CLI and the desktop window, which
# joins this engine instead of starting its own.
#
# The tray (`patchbay-tray`, fts-patchbay --tray) runs in the graphical session.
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

    settings.tray = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Run the tray item (`fts-patchbay --tray`) in the user's graphical session";
    };

    settings.trayBinary = lib.mkOption {
      type = lib.types.str;
      default = "%h/.local/share/patchbay/bin/fts-patchbay";
      description = "The fts-patchbay desktop binary the tray service runs; systemd specifiers allowed";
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

              # The tray item (StatusNotifierItem): status, quantum, service
              # restarts, and the window on click. It only ever joins the
              # engine above ("Engine offline" while it's down), and needs the
              # session's display (WebKitGTK), hence graphical-session.target.
              systemd.user.services.patchbay-tray = lib.mkIf (cfg.user != null && cfg.tray) {
                description = "Patchbay tray item";
                wantedBy = [ "graphical-session.target" ];
                partOf = [ "graphical-session.target" ];
                after = [
                  "graphical-session.target"
                  "patchbay.service"
                ];
                unitConfig = {
                  ConditionUser = cfg.user;
                  ConditionPathExists = cfg.trayBinary;
                };
                path = [ pkgs.systemd ];
                serviceConfig = {
                  ExecStart = "${cfg.trayBinary} --tray";
                  Restart = "on-failure";
                  RestartSec = 5;
                };
              };
            };
        }
      )
    ];
  };
}
