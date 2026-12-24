# The nightly update, as far as THEBATTLESHIP runs it:
#
# 01:45  starcommand-nightly-release (as cody): starcommand's
#        scripts/nightly-release.sh from origin/main. It bumps that repo's
#        inputs, builds, merges, and pushes a vX.Y.Z tag, whose deploy.yml
#        (this host's github-starcommand runner) deploys starcommand.
#        starcommand reboots itself at 04:30 if its kernel moved.
# 03:00  fleet-auto-upgrade (modules/system/auto-upgrade.nix; settings on
#        the host entry): this host follows origin/main of nix-config, whose
#        lock .github/workflows/nightly-update.yml bumped at 01:30.
#
# root fetches the private nix-secrets input with the read-only deploy key
# "starcommand-ci (THEBATTLESHIP, read-only)" — the one the github-starcommand
# runner already uses, from sops/ci/starcommand-deploy.yaml (encrypted to
# cody + this host only). Here it is decrypted a second time, root 0400.
{ inputs, fleet, ... }:
{
  den.aspects.THEBATTLESHIP-auto-upgrade = {
    description = "Nightly upgrade from origin/main, and starcommand's nightly input release";
    includes = [ fleet.system._.auto-upgrade ];
    nixos =
      { pkgs, ... }:
      let
        checkout = "/home/cody/.starcommand";
      in
      {
        sops.secrets."auto-upgrade/nix-secrets-read-key" = {
          sopsFile = "${inputs.nix-secrets}/sops/ci/starcommand-deploy.yaml";
          key = "nix_secrets_read_key";
          owner = "root";
          mode = "0400";
        };

        systemd.services.starcommand-nightly-release = {
          description = "starcommand: nightly input bump -> patch release -> deploy";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          restartIfChanged = false;
          # cody's gh (gh-forge) acts as fts-forge[bot] with GH_FORGE=1, and
          # git pushes over https through it.
          path = [
            "/etc/profiles/per-user/cody"
            pkgs.bash
            pkgs.coreutils
            pkgs.diffutils
            pkgs.findutils
            pkgs.gawk
            pkgs.git
            pkgs.gnugrep
            pkgs.gnused
            pkgs.gnutar
            pkgs.hostname
            pkgs.jq
            pkgs.just
            pkgs.nix
            pkgs.openssh
          ];
          environment = {
            GH_FORGE = "1";
            GIT_CONFIG_COUNT = "2";
            GIT_CONFIG_KEY_0 = "credential.https://github.com.helper";
            GIT_CONFIG_VALUE_0 = "";
            GIT_CONFIG_KEY_1 = "credential.https://github.com.helper";
            GIT_CONFIG_VALUE_1 = "!gh auth git-credential";
          };
          serviceConfig = {
            Type = "oneshot";
            User = "cody";
            WorkingDirectory = checkout;
          };
          # main's own copy of the script, whatever the checkout has out.
          script = ''
            git fetch --quiet origin main
            script=$(mktemp)
            trap 'rm -f "$script"' EXIT
            git show origin/main:scripts/nightly-release.sh > "$script" \
              || { echo "origin/main has no scripts/nightly-release.sh yet"; exit 0; }
            bash "$script"
          '';
        };
        systemd.timers.starcommand-nightly-release = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* 01:45:00";
            Persistent = false;
          };
        };
      };
  };
}
