{
  inputs,
  fleet,
  den,
  __findFile,
  ...
}:

{

  den.hosts.aarch64-darwin = {
    voyager = {
      description = "Portable laptop to take into the field";
      # Cody's T3 server, served on the tailnet by Tailscale Serve.
      t3 = {
        url = "https://voyager.tail666c4b.ts.net";
        sshUser = "CodyWright";
      };
      users.cody = {
        userName = "CodyWright";
      };
      # 03:00 upgrade from origin/main, built as CodyWright; when the lid was
      # shut at 03:00, on the next wake (modules/system/auto-upgrade.nix).
      settings.system.auto-upgrade = {
        buildUser = "CodyWright";
        # CI builds voyager on airlock (hosts/airlock/nix-config-runner.nix):
        # copy it from there, read-only, over Tailscale; else build.
        copyFrom = "ssh://rat@airlock-2.tail666c4b.ts.net";
      };
    };
  };

  den.aspects = {
    voyager = {
      includes = [
        den.aspects.voyager-kache # kache's store on the dev drive
        <fleet.system/auto-upgrade> # nightly upgrade from origin/main, or on wake
        <fleet/fonts>
        <fleet/phoenix>
        # starcommand Hermes runs `voyager` profile sessions here over SSH.
        (<fleet.coding.cli/hermes-node> { user = "CodyWright"; })
        # Drive's agent for CodyWright, from the release tarball (modules/apps/misc/drive.nix).
        (<fleet.apps.misc/drive-launchd> {
          user = "CodyWright";
          home = "/Users/codywright";
        })
        # Cody's own login: his `gh` / git push stay his, except inside
        # Claude Code / Codex / Paperclip, which act as fts-forge[bot]
        # (key: sops/hosts/voyager.yaml).
        (<fleet.coding.cli/gh-forge> {
          humans = [ "CodyWright" ];
          sopsFile = "${inputs.nix-secrets}/sops/hosts/voyager.yaml";
        })
      ];
      darwin =
        { pkgs, ... }:
        {
          environment.systemPackages = [
            pkgs.tailwindcss_4
            pkgs.cachix
          ];
          nix.settings = {
            cores = 10;
            max-jobs = 3;
            trusted-users = [
              "root"
              "@admin"
              "CodyWright"
            ];
          };
        };
    };
  };

}
