# open-apollo: Linux support for Universal Audio Apollo Thunderbolt
# interfaces (github.com/rolotrealanis98/open-apollo) — the ua_apollo kernel
# driver and its mixer daemon.
#
# What this sets up, and what it leaves out:
#   - the ua_apollo module, built for the host's kernel (playback needs
#     nothing else: the driver loads no UA firmware by default);
#   - /dev/ua_apolloN access for the logged-in user and the audio group,
#     and the mixer daemon as a user service that udev starts when the
#     node appears (TCP 4710 Console / 4720 mixer protocol);
#   - with `inputStrips`, the Console input strips (input_strips=1) and
#     their DSP modules: UA's own files, taken from a UAD install and added
#     to the store by hand (_dsp-modules.nix), never kept in this repo.
#     Without them the analog inputs record digital silence after a Linux
#     cold start. Plug-in hosting (plugin_host) stays off;
#   - not upstream's PipeWire/WirePlumber/UCM profiles: the raw ALSA
#     device is enough to start with.
#
# The module is installed but not loaded on its own until the host opts in:
#
#   den.hosts.x86_64-linux.<host>.settings.audio.open-apollo.autoload = true;
#
# Until then `sudo modprobe ua_apollo` loads it by hand (the blacklist only
# stops loading by PCI id). Thunderbolt devices still need authorizing in
# bolt (`boltctl enroll --policy auto <uuid>`).
{ lib, ... }:
let
  version = "2.1.0-unstable-2026-12-09";
in
{
  fleet.audio._.open-apollo = {
    description = "open-apollo: Universal Audio Apollo Thunderbolt driver and mixer daemon";

    settings.autoload = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Load ua_apollo automatically when an Apollo appears (otherwise modprobe it by hand)";
    };

    # Every logged-in user's systemd starts the daemon when udev sees an
    # Apollo, and the first one to bind 4710/4810 wins; on a multi-user host
    # pin it to the person who mixes.
    settings.daemonUser = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Only this user's session runs the mixer daemons (null = every user)";
    };

    # Needs ua-dsp-modules.tar in the store (see _dsp-modules.nix) and an
    # Apollo power-cycled with the driver loaded (strips another OS left are
    # never touched).
    settings.inputStrips = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Build the Console input strips so the analog inputs record (x4, Twin X Gen 1/2)";
    };

    includes = [
      (
        { host, ... }:
        {
          nixos =
            { config, pkgs, ... }:
            let
              src = pkgs.callPackage ./_src.nix { };
              kmod = config.boot.kernelPackages.callPackage ./_kmod.nix { inherit src version; };
              daemon = pkgs.callPackage ./_daemon.nix { inherit src version; };
              console = pkgs.callPackage ./_console.nix { inherit src version; };
            in
            {
              boot.extraModulePackages = [ kmod ];
              boot.extraModprobeConfig = lib.mkIf host.settings.audio.open-apollo.inputStrips ''
                options ua_apollo input_strips=1
              '';
              hardware.firmware = lib.optional host.settings.audio.open-apollo.inputStrips (
                pkgs.callPackage ./_dsp-modules.nix { }
              );
              boot.blacklistedKernelModules = lib.optional (
                !host.settings.audio.open-apollo.autoload
              ) "ua_apollo";

              # 70-ua-apollo-access.rules: uaccess + audio group on
              # /dev/ua_apolloN, and SYSTEMD_USER_WANTS for the daemon. It
              # has to sort before 73-seat-late.rules, so it ships as a
              # package rather than extraRules (99-local.rules).
              services.udev.packages = [ daemon ];

              # Keep the Thunderbolt audio interfaces out of runtime PM from
              # the moment they appear. With no driver bound yet (autoload
              # off, or the Galaxy, which has none), the kernel powered them
              # to D3cold and they never came back ("Unable to change power
              # state from D3cold to D0"); a device kept active also keeps
              # the bridges above it awake. 1a00:0002 = Apollo (Thunderbolt),
              # 1d4b = Antelope.
              services.udev.extraRules = ''
                ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1a00", ATTR{device}=="0x0002", ATTR{power/control}="on", ATTR{d3cold_allowed}="0"
                ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1d4b", ATTR{power/control}="on", ATTR{d3cold_allowed}="0"
              '';
              environment.systemPackages = [
                daemon
                console
              ]
              # Rebuild the input strips in place (no power cycle): after a
              # setting that only applies when the strips are built.
              ++ lib.optional host.settings.audio.open-apollo.inputStrips (
                pkgs.writeShellScriptBin "apollo-strips-rebuild" ''
                  echo 1 | sudo tee /sys/module/ua_apollo/parameters/input_strips_rebuild >/dev/null
                  sleep 2
                  journalctl -k --since "-5 s" --no-pager | grep -i "input strips" || true
                ''
              );
              # uaconsole draws Console's Helvetica/Arial labels with these
              # metric-compatible faces (its own fonts come with the art).
              fonts.packages = [
                pkgs.urw-base35-fonts
                pkgs.liberation_ttf
              ];

              # Thunderbolt chains (hub → Apollo → x16D option card → …) are
              # hot-plugged, and the default 2 MiB of MMIO a hotplug bridge
              # reserves runs out a few devices down the chain ("BAR 0 …
              # can't assign; no space", then "BAR0 too small" from the
              # driver). Until the next boot, `echo 1 > …/remove` on the
              # chain's top bridge plus a PCI rescan re-sizes it in place.
              boot.kernelParams = [ "pci=hpmmiosize=16M" ];

              # One daemon per Apollo: /dev/ua_apollo0 is the plain unit
              # (port 4710), node N >= 1 the template instance @N, which udev
              # pulls in for it (port 4710 + 100 × N, picked by the daemon
              # from the node number; its state file is per serial).
              systemd.user.services =
                let
                  unit = extraArgs: {
                    after = [
                      "pipewire.service"
                      "wireplumber.service"
                    ];
                    wants = [ "pipewire.service" ];
                    environment.OA_STATE_DIR = "%S/open-apollo";
                    unitConfig.ConditionUser = lib.mkIf (
                      host.settings.audio.open-apollo.daemonUser != null
                    ) host.settings.audio.open-apollo.daemonUser;
                    serviceConfig = {
                      ExecStart = "${lib.getExe daemon}${extraArgs}";
                      StateDirectory = "open-apollo";
                      Restart = "on-failure";
                      RestartSec = 5;
                    };
                  };
                in
                {
                  ua-mixer-daemon = unit "" // {
                    description = "open-apollo mixer daemon";
                  };
                  "ua-mixer-daemon@" = lib.recursiveUpdate (unit " --device /dev/ua_apollo%i") {
                    description = "open-apollo mixer daemon for /dev/ua_apollo%i";
                    unitConfig.ConditionPathExists = "/dev/ua_apollo%i";
                  };
                };
            };
        }
      )
    ];
  };
}
