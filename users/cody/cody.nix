{
  fleet,
  den,
  cody,
  __findFile,
  ...
}:
{
  den = {
    homes = {
      # Darwin (macOS) home configuration
      aarch64-darwin.cody = {
        userName = "CodyWright";
      };

      # NixOS home configuration
      x86_64-linux.cody = {
        userName = "cody";
      };
    };

    # Cody user aspect - includes user-specific configurations
    aspects.cody = {
      description = "Cody user configuration";

      user.description = "cody";

      homeManager =
        { ... }:
        {
          systemd.user.startServices = "suggest";
          # Cody's own Vaultwarden identity (the fleet default is the
          # hermes agent account).
          programs.rbw.settings.email = "acodywright@gmail.com";
        };

      includes = [
        # SSH host aliases + peer-reachability tiers (users/cody/modules/ssh.nix)
        cody.ssh
        # Firefox WebApps definitions (users/cody/modules/webapps.nix)
        cody.webapps

        # Per-user music production half (REAPER, plugins, plugin-dir
        # links, guitar, Axe-Edit, Spicetify). Hosts include the system half
        # (<fleet.music/production>) separately.
        <fleet.music._.production/producer>

        <fleet/apps>
        <fleet.apps._.misc/cuteatum>
        <fleet.apps._.misc/unshuffle>
        <fleet.apps._.misc/herdr-app>
        # OpenDeck polls the active window through kdotool's KWin scripts
        # ~4×/s. Stock KWin reuses script ids, so that churn stopped Loft's
        # KWin scripts; Loft's patched KWin (loft #71) gives every script a
        # fresh id, and Loft's scripts heal themselves on stock KWin.
        <fleet.apps._.misc/opendeck>
        <fleet.apps._.misc/solidcraft>
        <fleet.apps/browsers/firefox_webapps>
        (<fleet.apps/default-file-manager> "nautilus")
        (<fleet.apps/default-browser> "brave")
        cody.opendeck

        <fleet/creative>

        <fleet/coding>
        (<fleet.user/shell> "nushell")
        (<fleet.coding/user-terminal> "ghostty")
        (fleet.git-identity {
          name = "Cody Wright";
          email = "acodywright@gmail.com";
        })

        (<fleet.user/password> {
          method = "hashed";
          value = "$6$0C2OSNBUmq/740g7$VfDQJvfYnxCwlV/KlmAIz.z5jYpIVc7Qa.1pzL/Fu3UGprNVLSKljI310/gyeCiYOPhJ.TVijW62wTmY54Ols1";
        })
        <den/primary-user>
        <fleet.user/admin>

        cody.dots
        cody.fish
        # Per-game Steam launch options + Proton picks (steam-config-nix)
        cody.steam-games
        cody.secrets
        <fleet/apple-fonts>
        <fleet.coding/ghidra>
        <fleet.coding/t3code>
        <fleet.coding.cli/fleet-t3>
        <fleet.coding._.tools/game-dev>
        # Panix deploy CLI on Cody's admin machines (docs/panix.md)
        <fleet.deployment/panix>
      ];
    };
  };
}
