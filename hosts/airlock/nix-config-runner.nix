# airlock's GitHub Actions runner for Codys-Wright/nix-config: ci.yml's
# Darwin job (airlock's own system) builds here, against airlock's own
# /nix/store, instead of on a hosted macos-latest VM that starts empty every
# time. airlock's own 03:00 upgrade (modules/system/auto-upgrade.nix) is then
# a store hit.
#
# - A LaunchDaemon of its own rather than nix-darwin's services.github-runners,
#   which asserts nix.enable (airlock runs Determinate Nix, nix.enable = false).
#   Same runner package and flow: configure on first start, then
#   Runner.Listener.
# - Runs as the unprivileged _github-runner user, not rat: rat has
#   passwordless sudo and GitHub keys, and nix-config is public.
# - Registration: while the runner isn't configured, activation mints a
#   one-hour registration token through rat's gh (gh-forge = the fts-forge
#   App, which registers the Linux nix-config runners too) into
#   /var/lib/github-runner-tokens/nix-config, which the daemon watches.
#   Re-register: delete /var/lib/github-runners/nix-config/.runner, activate.
# - A job-started gate refuses everything but a push to main or a manual
#   dispatch of Codys-Wright/nix-config: never a pull request, whatever a
#   workflow file says.
{ lib, ... }:
let
  repo = "Codys-Wright/nix-config";
  name = "nix-config";
  user = "_github-runner";
  uid = 533;
  tokenDir = "/var/lib/github-runner-tokens";
  tokenFile = "${tokenDir}/${name}";
  stateDir = "/var/lib/github-runners/${name}";
  workDir = "/var/lib/github-runners/_work/${name}";
  logDir = "/var/log/github-runners/${name}";
in
{
  den.aspects.airlock-nix-config-runner = {
    description = "GitHub Actions runner for nix-config's Darwin builds (main pushes only), on airlock's own store";
    darwin =
      { pkgs, ... }:
      let
        jobGate = pkgs.writeShellApplication {
          # The runner runs a hook only if its name ends in .sh.
          name = "nix-config-darwin-job-gate.sh";
          runtimeInputs = [ pkgs.jq ];
          text = ''
            deny() { echo "nix-config-darwin: refusing job ($1)" >&2; exit 1; }
            [ "''${GITHUB_REPOSITORY:-}" = ${repo} ] || deny "repository ''${GITHUB_REPOSITORY:-?}"
            payload="''${GITHUB_EVENT_PATH:-}"
            [ -n "$payload" ] && [ -r "$payload" ] || deny "no event payload"
            p_repo="$(jq -er '.repository.full_name' "$payload" 2>/dev/null)" || deny "unreadable event payload"
            [ "$p_repo" = ${repo} ] || deny "payload repository $p_repo"
            case "''${GITHUB_EVENT_NAME:-}" in
              push) [ "''${GITHUB_REF:-}" = refs/heads/main ] || deny "push to ''${GITHUB_REF:-?}" ;;
              workflow_dispatch) ;;
              *) deny "event ''${GITHUB_EVENT_NAME:-?}" ;;
            esac
            echo "nix-config-darwin: allowed (''${GITHUB_EVENT_NAME}, ''${GITHUB_REF:-})"
          '';
        };
        runner = pkgs.github-runner;
      in
      {
        users.users.${user} = {
          inherit uid;
          gid = uid;
          home = stateDir;
          shell = "/usr/bin/false";
          isHidden = true;
          description = "GitHub Actions runner (nix-config)";
        };
        users.groups.${user} = {
          gid = uid;
          members = [ user ];
        };
        users.knownUsers = [ user ];
        users.knownGroups = [ user ];

        launchd.daemons."github-runner-${name}" = {
          path = [
            "/nix/var/nix/profiles/default/bin" # Determinate Nix
            pkgs.bash
            pkgs.coreutils
            pkgs.curl
            pkgs.findutils
            pkgs.git
            pkgs.gnutar
            pkgs.gzip
            pkgs.jq
          ];
          environment = {
            HOME = stateDir;
            RUNNER_ROOT = stateDir;
            ACTIONS_RUNNER_HOOK_JOB_STARTED = lib.getExe jobGate;
          };
          script = ''
            find ${workDir} -mindepth 1 -delete
            if [ ! -f "$RUNNER_ROOT/.runner" ]; then
              [ -s ${tokenFile} ] || { echo "no registration token yet (${tokenFile})"; exit 1; }
              ${runner}/bin/config.sh --unattended --disableupdate --replace \
                --url https://github.com/${repo} --name airlock-nix-config \
                --labels nix-config-darwin --work ${workDir} \
                --token "$(cat ${tokenFile})"
              rm -f ${tokenFile}
            fi
            exec ${runner}/bin/Runner.Listener run --startuptype service
          '';
          serviceConfig = {
            UserName = user;
            GroupName = user;
            RunAtLoad = true;
            KeepAlive = true;
            ThrottleInterval = 30;
            # launchd's default of 256 open files is too few for nix to fetch
            # this flake ("Too many open files" in the tarball cache).
            SoftResourceLimits.NumberOfFiles = 65536;
            HardResourceLimits.NumberOfFiles = 65536;
            ProcessType = "Interactive";
            WatchPaths = [ tokenFile ];
            WorkingDirectory = stateDir;
            StandardOutPath = "${logDir}/stdout.log";
            StandardErrorPath = "${logDir}/stderr.log";
          };
        };

        system.activationScripts.postActivation.text = lib.mkAfter ''
          for d in ${stateDir} ${workDir} ${logDir} ${tokenDir}; do
            mkdir -p "$d"
            chown ${user}:${user} "$d"
            chmod 0700 "$d"
          done
          if [ ! -f ${stateDir}/.runner ]; then
            echo "nix-config runner: minting a registration token" >&2
            if token=$(/usr/bin/sudo -u rat -i gh api -X POST repos/${repo}/actions/runners/registration-token --jq .token); then
              (umask 077; printf %s "$token" > ${tokenFile}.new)
              chown ${user} ${tokenFile}.new
              mv ${tokenFile}.new ${tokenFile}
            else
              echo "nix-config runner: could not mint a registration token (rat's gh)" >&2
            fi
          fi
        '';
      };
  };
}
