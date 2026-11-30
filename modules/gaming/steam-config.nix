# Declarative per-game Steam settings (launch options, Proton version, …)
# via github:different-name/steam-config-nix.
#
# User-picked: include it from a user aspect (cody.steam-games) and set
# `programs.steam.config.apps."<appid>"` there. Options:
# https://different-name.github.io/steam-config-nix/search/
#
# Once an app is managed here, its launch options field in Steam is owned by
# this module — anything typed into Steam by hand is overwritten.
{
  fleet,
  inputs,
  lib,
  ...
}:
{
  flake-file.inputs.steam-config-nix = {
    url = lib.mkDefault "github:different-name/steam-config-nix/v0.6.0";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.flake-parts.follows = "flake-parts";
  };

  fleet.gaming._.steam-config = {
    description = "steam-config-nix — declarative per-game Steam launch options and compat tools";

    homeManager =
      {
        lib,
        pkgs,
        osConfig ? { },
        ...
      }:
      {
        imports = [ inputs.steam-config-nix.homeModules.default ];

        # Only where Steam is actually installed: the patcher is
        # x86_64-linux-only, and darwin/standalone homes have no osConfig.
        programs.steam.config =
          lib.mkIf
            (pkgs.stdenv.hostPlatform.system == "x86_64-linux" && (osConfig.programs.steam.enable or false))
            {
              enable = lib.mkDefault true;
              # Steam rewrites its config on exit, so changes can only land while
              # it's closed. "close" quits Steam during activation when there is
              # something to write, waiting for a running game to exit first.
              onSteamRunning = lib.mkDefault "close";
            };
      };
  };
}
