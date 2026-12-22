{
  inputs,
  fleet,
  ssh-keys,
  lib,
  den,
  __findFile,
  ...
}:

{

  den.hosts.aarch64-darwin = {
    airlock = {
      description = "An Mac Mini that holds all the proprietary garbage that can't run on linux";
      # rat's T3 server, served on the tailnet by Tailscale Serve.
      t3 = {
        url = "https://airlock-2.tail666c4b.ts.net";
        sshUser = "rat";
      };
      deployment = {
        ip = "192.168.1.116"; # DHCP — reserve it on the router
        sshPort = 22;
        sshUser = "rat";
      };
      # 03:00 upgrade from origin/main, built as rat (modules/system/auto-upgrade.nix).
      settings.system.auto-upgrade.buildUser = "rat";
    };
  };

  den.aspects.airlock = {
    # starcommand Hermes runs `airlock` profile sessions here over SSH.
    includes = [
      den.aspects.airlock-kache # kache for rat and the runners, store on the build disk
      <fleet.system/auto-upgrade> # nightly upgrade from origin/main
      den.aspects.airlock-nix-config-runner # nix-config CI's Darwin builds, on this store
      (<fleet.coding.cli/hermes-node> {
        user = "rat";
        desktop = false; # no room on the internal disk; use hermes-gateway.starcommand.live
      })
      # Teley (:8787) + OTLP collector (:4318), always on, run as rat.
      (<fleet.coding.cli/teley-launchd> { user = "rat"; })
      # Drive's agent for rat, from the release tarball (modules/apps/misc/drive.nix).
      (<fleet.apps.misc/drive-launchd> { user = "rat"; })
      # Shared agent skills (fleet-skills) + den-fleet for rat, who has no home-manager.
      (<fleet.coding.cli/agent-skills-launchd> { user = "rat"; })
      # rat's `gh` / git push = fts-forge[bot] (key: sops/hosts/airlock.yaml).
      (<fleet.coding.cli/gh-forge> {
        user = "rat";
        home = "/Users/rat";
        sopsFile = "${inputs.nix-secrets}/sops/hosts/airlock.yaml";
      })
      # pi goes through the fleet proxy on starcommand (LAN). Claude Code and
      # Codex use their own logins for now: the proxy only routes models its
      # catalog lists, so new ones (Opus 5.6) fail until upstream catches up.
      (<fleet.coding.cli/cliproxyapi-client> {
        baseUrl = "http://192.168.1.112:8317";
        sopsFile = "${inputs.nix-secrets}/sops/hosts/airlock.yaml";
        users.rat = "agents";
        claude = false;
        codex = false;
      })
    ];
    darwin =
      { config, pkgs, ... }:
      {
        nix.enable = lib.mkForce false;
        nix.optimise.automatic = lib.mkForce false;

        # Determinate Nix owns /etc/nix/nix.conf and includes nix.custom.conf,
        # so the fleet caches go there instead of nix.settings (inert while
        # nix.enable is false). Listing them as system substituters lets the
        # GitHub runners (rat) use them without making rat a trusted user.
        environment.etc."nix/nix.custom.conf" = {
          # What the Determinate installer wrote, so the first switch can replace it.
          knownSha256Hashes = [ "3bd68ef979a42070a44f8d82c205cfd8e8cca425d91253ec2c10a88179bb34aa" ];
          text =
            let
              inherit (config.nix.settings) substituters trusted-public-keys;
            in
            ''
              # Managed by nix-fleet (hosts/airlock/airlock.nix).
              extra-substituters = ${toString substituters}
              extra-trusted-substituters = ${toString substituters}
              extra-trusted-public-keys = ${toString trusted-public-keys}
            '';
        };

        # The hand-placed proxy + gh-forge config this replaces on the first switch.
        environment.etc."codex/config.toml".knownSha256Hashes = [
          "dce24dfcc4ef46f8a6e73bc702d4fb7af5c704f45365ceaa7090a9b528038c0a"
        ];

        # Authorize cody's key on the build user so remote iOS builds
        # (dx / xcodebuild driven over SSH) can reach airlock.
        users.users.rat.openssh.authorizedKeys.keys = [
          ssh-keys.personal.cody
          # voyager's auto-upgrade copies its system closure from this store
          # when it is here: read-only `nix-store --serve`, nothing else.
          ''restrict,command="/nix/var/nix/profiles/default/bin/nix-store --serve" ${ssh-keys.personal.voyager}''
        ];
      };
  };

}
