# Polaris - Linux game-streaming host (Apollo/Sunshine lineage), Moonlight compatible.
# Usage: <fleet.gaming/polaris>
#
# Each game runs in its own private session at the client's resolution, so an
# ultrawide host streams proper 16:9 and the desktop is left alone.
#
# Runs next to <fleet.gaming/sunshine>: Sunshine keeps the default port block
# (47989), Polaris takes the block around `settings.port`.
# Web UI: https://localhost:<port + 1>. It owns ~/.config/polaris after the
# first start; only a missing polaris.conf is seeded from here.
{
  fleet,
  inputs,
  lib,
  ...
}:
{
  # Submodules carry the C/C++ third-party sources; github: doesn't fetch them.
  flake-file.inputs.polaris.url = lib.mkDefault "git+https://github.com/papi-ux/polaris?ref=refs/tags/v1.5.0.1&submodules=1";
  flake-file.inputs.polaris.inputs.nixpkgs.follows = "nixpkgs";

  fleet.gaming._.polaris = {
    description = "Polaris game-streaming host: private per-game sessions at the client's resolution (NVENC)";

    includes = [
      (fleet.user._.groups [
        "uinput"
        "input"
      ])
    ];

    settings = {
      port = lib.mkOption {
        type = lib.types.port;
        default = 48989;
        description = "Base port; the others are fixed offsets from it (-5, +1, +9..+11, +21).";
      };
      user = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Only this user's session runs Polaris (null: every user's).";
      };
      renderDevice = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "/dev/dri/by-path/pci-0000:01:00.0-render";
        description = ''
          GPU that renders and encodes the streams. Set it on hosts with an
          iGPU: Polaris may pick that one. Polaris only takes the plain
          /dev/dri/renderD* name, so this is resolved at every start.
        '';
      };
    };

    nixos =
      { host, pkgs, ... }:
      let
        cfg = host.settings.gaming.polaris;

        # Only the package from upstream's overlay: its modules take over
        # nixpkgs' services.polaris and add a gamescope/portal stack that
        # private streams don't use.
        polaris =
          ((pkgs.extend inputs.polaris.overlays.default).polaris-stream.override {
            cudaSupport = true;
            inherit (pkgs) cudaPackages;
          }).overrideAttrs
            (prev: {
              # v1.5.0.1 was tagged with a stale npmDepsHash; this is the one
              # upstream master carries (a682a99e7). Drop on the next bump.
              ui = prev.ui.overrideAttrs {
                npmDeps = pkgs.fetchNpmDeps {
                  name = "polaris-stream-ui-npm-deps";
                  inherit (prev) src;
                  hash = "sha256-wZKn0eB85Mp8eVRv7CwI9Ox0VxrLlYsCFCXBVHleuwo=";
                };
              };
            });

        seed = pkgs.writeText "polaris.conf" ''
          sunshine_name = ${host.name} Polaris
          port = ${toString cfg.port}
          encoder = nvenc
          headless_mode = enabled
          linux_use_cage_compositor = enabled
          linux_prefer_gpu_native_capture = enabled
          linux_stream_mode = windowed_stream
          client_keyboard_mouse_seat_isolation = enabled
          client_gamepad_seat_isolation = enabled
        '';
      in
      {
        environment.systemPackages = [ polaris ];

        hardware.uinput.enable = true;
        boot.kernelModules = [ "uhid" ]; # DualSense emulation
        services.udev.packages = [ polaris ];

        networking.firewall = {
          allowedTCPPorts = map (o: cfg.port + o) [
            (-5)
            0
            1
            21
          ];
          allowedUDPPorts = map (o: cfg.port + o) [
            9
            10
            11
            21
          ];
        };

        systemd.user.services.polaris = {
          description = "Polaris game stream host for Moonlight";
          wantedBy = [ "graphical-session.target" ];
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          unitConfig = lib.optionalAttrs (cfg.user != null) { ConditionUser = cfg.user; };
          startLimitIntervalSec = 500;
          startLimitBurst = 5;
          # Launches steam, lutris, … by name.
          environment.PATH = lib.mkForce "/run/wrappers/bin:/etc/profiles/per-user/%u/bin:/run/current-system/sw/bin";
          preStart = ''
            conf="$HOME/.config/polaris/polaris.conf"
            if [ ! -e "$conf" ]; then
              install -Dm600 ${seed} "$conf"
            fi
            ${lib.optionalString (cfg.renderDevice != null) ''
              node=$(readlink -f ${lib.escapeShellArg cfg.renderDevice})
              sed -i '/^adapter_name *=/d' "$conf"
              echo "adapter_name = $node" >> "$conf"
            ''}
          '';
          serviceConfig = {
            ExecStart = lib.getExe polaris;
            Restart = "on-failure";
            RestartSec = 5;
            # 75: restart asked for from the web UI.
            SuccessExitStatus = 75;
            RestartForceExitStatus = 75;
          };
        };
      };
  };
}
