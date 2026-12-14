# open-antelope: Linux support for the Antelope Galaxy 32 over Thunderbolt
# (github.com/Codys-Wright/open-antelope) — the snd_galaxy kernel driver.
#
#   - ALSA card "Galaxy32": 64 out / 64 in, S32_LE, rates from the device;
#   - /dev/galaxyN: raw Manager Server (code-10) messages, for the audio group;
#   - the module loads by PCI id (boot and hot-plug). The Galaxy is PCI class
#     0x000000, so the driver assigns its own BAR0 (also on a hot-plug).
#
# Not yet: the Linux Manager Server (control of routing/mixers/AFX).
{ lib, ... }:
{
  fleet.audio._.open-antelope = {
    description = "open-antelope: Antelope Galaxy 32 Thunderbolt driver (snd_galaxy)";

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
          # Keep the Galaxy out of runtime D3cold before/without a driver
          ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1d4b", ATTR{power/control}="on", ATTR{d3cold_allowed}="0"
        '';
      };
  };
}
