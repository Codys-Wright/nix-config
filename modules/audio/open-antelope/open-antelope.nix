# open-antelope: Linux support for the Antelope Galaxy 32 over Thunderbolt
# (github.com/Codys-Wright/open-antelope) — the snd_galaxy kernel driver.
#
#   - ALSA card "Galaxy32": 64 out / 64 in, S32_LE, rates from the device;
#   - /dev/galaxyN: raw Manager Server (code-10) messages, for the audio group;
#   - the module loads by PCI id (boot and hot-plug). The Galaxy is PCI class
#     0x000000, so the driver assigns its own BAR0 (also on a hot-plug).
#
#   - antelope-manager-server (_manager-server.nix): open-antelope's Linux
#     Manager Server, as a user service in `managerServerUser`'s session.
#     READ-ONLY unless `managerServerAllowWrites`: only 0x74 get_* reads
#     reach the device, a deny-list keeps known report-engine wedges off it,
#     and it stops forwarding after 2 unanswered requests. Every request a
#     client makes is logged to ~/.local/state/open-antelope/selectors.jsonl;
#   - antelope-panel (_panel.nix): Antelope's own galaxy32 control panel,
#     run from your own copy of galaxy32.app (never in this repo; see
#     `panelPath`) on a Python 3.8/PyQt5 from nixos-23.05.
{ inputs, lib, ... }:
{
  # Python 3.8 + PyQt5 for antelope-panel (3.8 left nixpkgs after 23.11).
  flake-file.inputs.nixpkgs-2305.url = lib.mkDefault "github:NixOS/nixpkgs/70bdadeb94ffc8806c0570eb5c2695ad29f0e421";

  fleet.audio._.open-antelope = {
    description = "open-antelope: Antelope Galaxy 32 Thunderbolt driver (snd_galaxy)";

    # Antelope's Manager Server protocol (open-antelope's Linux server, or a
    # remote Antelope Launcher/panel reaching it): admin TCP 2020, control
    # TCP 2021 and up, multicast announces on UDP 5008. Opened only on these
    # interfaces.
    settings.managerServerInterfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Interfaces to open the Antelope Manager Server ports on (TCP 2020-2060, UDP 5008)";
    };

    # The Manager Server user service runs only in this user's session
    # (/dev/galaxyN takes one server at a time).
    settings.managerServerUser = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Only this user's session runs antelope-manager-server (null = no service)";
    };

    # Mixer/routing/AFX writes from the panel. Off until validated on the
    # hardware in person.
    settings.managerServerAllowWrites = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Start antelope-manager-server with --allow-writes (set_* reaches the device)";
    };

    settings.panelPath = lib.mkOption {
      type = lib.types.str;
      default = "~/.local/share/open-antelope/panel/galaxy32.app";
      description = "Your copy of Antelope's galaxy32.app (from a Mac's /Users/Shared/.AntelopeAudio/galaxy32/panels/<version>/)";
    };

    settings.panelDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Serial the panel opens (--use-device); null = the panel's own device selection";
    };

    includes = [
      (
        { host, ... }:
        let
          cfg = host.settings.audio.open-antelope;
        in
        {
          nixos =
            { pkgs, ... }:
            let
              server = pkgs.callPackage ./_manager-server.nix { };
              panel = pkgs.callPackage ./_panel.nix {
                pkgs2305 = import inputs.nixpkgs-2305 {
                  inherit (pkgs.stdenv.hostPlatform) system;
                  # 3.8's Python.h includes <crypt.h>, which glibc no longer
                  # ships (libxcrypt is not propagated): every 3.8 C extension
                  # fails to build. An overlay, so python38.pkgs uses it too.
                  overlays = [
                    (_: prev: {
                      python38 = prev.python38.overrideAttrs (o: {
                        postInstall = (o.postInstall or "") + ''
                          sed -i 's|^# *include <crypt.h>|/* crypt.h dropped (libxcrypt) */|' $out/include/python3.8/Python.h
                        '';
                      });
                    })
                  ];
                };
                defaultPanel = cfg.panelPath;
                defaultDevice = if cfg.panelDevice == null then "" else cfg.panelDevice;
              };
              # Announce on loopback plus the opened interfaces; with none,
              # local clients only.
              netArgs =
                if cfg.managerServerInterfaces == [ ] then
                  [ "--local-only" ]
                else
                  lib.concatMap (i: [
                    "--announce-on"
                    i
                  ]) cfg.managerServerInterfaces;
              args = [
                "--device"
                "/dev/galaxy0"
                "--selector-log"
                "%S/open-antelope/selectors.jsonl"
              ]
              ++ netArgs
              ++ lib.optional cfg.managerServerAllowWrites "--allow-writes";
            in
            {
              environment.systemPackages = [
                server
                panel
              ];
              systemd.user.services.antelope-manager-server = lib.mkIf (cfg.managerServerUser != null) {
                description = "open-antelope Manager Server for the Galaxy 32 (/dev/galaxy0)";
                wantedBy = [ "default.target" ];
                unitConfig = {
                  ConditionUser = cfg.managerServerUser;
                  ConditionPathExists = "/dev/galaxy0";
                  # A wedged device closes the link: don't hammer it.
                  StartLimitIntervalSec = 600;
                  StartLimitBurst = 3;
                };
                environment.RUST_LOG = "antelope_manager_server=info";
                serviceConfig = {
                  ExecStart = "${lib.getExe server} ${lib.escapeShellArgs args}";
                  StateDirectory = "open-antelope";
                  Restart = "on-failure";
                  RestartSec = 10;
                };
              };
            };
        }
      )
      (
        { host, ... }:
        {
          nixos.networking.firewall.interfaces =
            lib.genAttrs host.settings.audio.open-antelope.managerServerInterfaces
              (_: {
                allowedTCPPortRanges = [
                  {
                    from = 2020;
                    to = 2060;
                  }
                ];
                allowedUDPPorts = [ 5008 ];
              });
        }
      )
    ];

    nixos =
      { config, pkgs, ... }:
      let
        src = pkgs.callPackage ./_src.nix { };
        kmod = config.boot.kernelPackages.callPackage ./_kmod.nix { inherit src; };
      in
      {
        boot.extraModulePackages = [ kmod ];

        services.udev.extraRules = ''
          # /dev/galaxyN (Manager Server transport): audio group, like the ALSA nodes
          KERNEL=="galaxy[0-9]*", SUBSYSTEM=="misc", GROUP="audio", MODE="0660"
          # Start the Manager Server when the device appears: at boot the user
          # session can come up before the Thunderbolt link (ConditionPathExists race)
          KERNEL=="galaxy0", SUBSYSTEM=="misc", ACTION=="add", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="antelope-manager-server.service"
          # Keep the Galaxy out of runtime D3cold before/without a driver
          ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1d4b", ATTR{power/control}="on", ATTR{d3cold_allowed}="0"
        '';
      };
  };
}
