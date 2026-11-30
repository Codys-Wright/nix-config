# Nightly unattended upgrade from origin/main of this repo.
#
# The flake.lock bump happens upstream: .github/workflows/nightly-update.yml
# runs `nix flake update` around 01:30 Pacific, builds every host through
# ci.yml and squash-merges the lock PR only when all of them build. At
# `settings.at` each host builds origin/main (pinned to one rev for the whole
# run) and activates it if it differs from what is running.
#
# NixOS (systemd timer, root):
#   - same closure as /run/current-system -> nothing to do
#   - kernel / initrd / kernel-modules differ from /run/booted-system and
#     `reboot.enable` -> `switch-to-configuration boot`, then
#     `reboot.command` (bounded by `reboot.until`); a new NVIDIA driver never
#     runs against the old kernel module. Missed the window -> the generation
#     waits in the boot menu and the next night tries again.
#   - otherwise -> `switch-to-configuration switch`
#   The private nix-secrets input is fetched over ssh with `nixSecretsKey`
#   (a read-only deploy key) — root has no GitHub identity of its own.
#
# Darwin (LaunchDaemon, root): builds as `buildUser`, whose own GitHub key
# reads nix-secrets, then `nix-env --set` + `activate`. With `copyFrom` it
# first pulls the finished system from that store (voyager: airlock, where
# CI built it), so the build is a no-op. launchd runs a missed
# StartCalendarInterval once on the next wake, so a laptop that was closed
# at 03:00 updates when it is opened (after the network is up; skipped below
# 20% battery).
#
# Logs: `journalctl -u fleet-auto-upgrade` / /var/log/fleet-auto-upgrade.log.
# Run now: `sudo systemctl start fleet-auto-upgrade` /
# `sudo launchctl kickstart system/org.nix-fleet.auto-upgrade`.
{ lib, ... }:
let
  hhmm =
    s:
    let
      parts = lib.splitString ":" s;
    in
    {
      hour = lib.toIntBase10 (builtins.elemAt parts 0);
      minute = lib.toIntBase10 (builtins.elemAt parts 1);
    };

  # Pinned so a runaway key can't be fooled by a spoofed github.com.
  githubKnownHosts = builtins.toFile "github-known-hosts" ''
    github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
  '';
in
{
  fleet.system._.auto-upgrade = {
    description = "Nightly unattended upgrade from origin/main (reboots only for a new kernel/driver, when allowed)";

    settings = {
      at = lib.mkOption {
        type = lib.types.strMatching "[0-9]{2}:[0-9]{2}";
        default = "03:00";
        description = "Local time (HH:MM) the upgrade runs";
      };
      repo = lib.mkOption {
        type = lib.types.str;
        default = "git+https://github.com/Codys-Wright/nix-config.git";
        description = "Flake URL of this repo, without ?ref/?rev";
      };
      branch = lib.mkOption {
        type = lib.types.str;
        default = "main";
        description = "Branch to follow";
      };
      nixSecretsKey = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "NixOS: ssh private key root uses to fetch the nix-secrets input";
      };
      copyFrom = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "ssh://rat@airlock-2.tail666c4b.ts.net";
        description = "Darwin: a store (nix copy --from URL) tried for the built system before building";
      };
      buildUser = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Darwin: user that builds (its GitHub key reads nix-secrets)";
      };
      reboot = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "NixOS: reboot when the kernel, initrd or kernel modules changed";
        };
        until = lib.mkOption {
          type = lib.types.strMatching "[0-9]{2}:[0-9]{2}";
          default = "05:30";
          description = "NixOS: no reboot starts after this local time";
        };
        command = lib.mkOption {
          type = lib.types.str;
          default = "systemctl reboot";
          description = "NixOS: how to reboot (may wait for work to finish; killed at `until`)";
        };
      };
    };

    nixos =
      {
        config,
        host,
        pkgs,
        ...
      }:
      let
        cfg = host.settings.system.auto-upgrade;
        at = hhmm cfg.at;
        until = hhmm cfg.reboot.until;
        script = pkgs.writeShellApplication {
          name = "fleet-auto-upgrade";
          runtimeInputs = with pkgs; [
            coreutils
            git
            jq
            config.nix.package
            openssh
            systemd
          ];
          text = ''
            repo=${lib.escapeShellArg cfg.repo}
            branch=${lib.escapeShellArg cfg.branch}
            host=${lib.escapeShellArg host.name}
            ${lib.optionalString (cfg.nixSecretsKey != null) ''
              export GIT_SSH_COMMAND="ssh -i ${cfg.nixSecretsKey} -o IdentitiesOnly=yes -o BatchMode=yes -o UserKnownHostsFile=${githubKnownHosts} -o StrictHostKeyChecking=yes"
            ''}

            rev=$(nix flake metadata --json --refresh "$repo?ref=$branch" | jq -r .revision)
            echo "origin/$branch is $rev"
            out=$(nix build --no-eval-cache --no-link --print-out-paths \
              "$repo?rev=$rev#nixosConfigurations.$host.config.system.build.toplevel")

            if [ "$out" = "$(readlink -f /run/current-system)" ]; then
              echo "already running $out"
              exit 0
            fi

            needs_reboot=0
            for f in kernel initrd kernel-modules; do
              if [ "$(readlink -f "$out/$f")" != "$(readlink -f "/run/booted-system/$f")" ]; then
                echo "$f changed"
                needs_reboot=1
              fi
            done

            nix-env -p /nix/var/nix/profiles/system --set "$out"

            if [ "$needs_reboot" = 1 ] && ${lib.boolToString cfg.reboot.enable}; then
              "$out/bin/switch-to-configuration" boot
              now=$(( 10#$(date +%H) * 60 + 10#$(date +%M) ))
              from=${toString (at.hour * 60 + at.minute)}
              to=${toString (until.hour * 60 + until.minute)}
              if [ "$now" -lt "$from" ] || [ "$now" -ge "$to" ]; then
                echo "outside the reboot window (${cfg.at}-${cfg.reboot.until}); $out boots next time"
                exit 0
              fi
              echo "rebooting into $out (rev $rev)"
              # The command may wait for work to finish; stop waiting at `until`.
              timeout "$(( (to - now) * 60 ))" ${cfg.reboot.command} \
                || echo "no reboot before ${cfg.reboot.until}; $out boots next time"
              exit 0
            fi

            echo "switching to $out (rev $rev)"
            "$out/bin/switch-to-configuration" switch
          '';
        };
      in
      {
        environment.systemPackages = [ script ];

        systemd.services.fleet-auto-upgrade = {
          description = "Upgrade ${host.name} to origin/${cfg.branch} of nix-config";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          restartIfChanged = false; # it may be the thing doing the switch
          unitConfig.X-StopOnRemoval = false;
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe script;
          };
        };

        systemd.timers.fleet-auto-upgrade = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* ${cfg.at}:00";
            # Always-on hosts: a run missed while off must not fire mid-day.
            Persistent = false;
          };
        };
      };

    darwin =
      { host, pkgs, ... }:
      let
        cfg = host.settings.system.auto-upgrade;
        at = hhmm cfg.at;
        user =
          if cfg.buildUser != null then
            cfg.buildUser
          else
            throw "fleet.system.auto-upgrade on ${host.name}: set settings.system.auto-upgrade.buildUser";
        log = "/var/log/fleet-auto-upgrade.log";
        script = pkgs.writeShellApplication {
          name = "fleet-auto-upgrade";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.jq
          ];
          text = ''
            export PATH="/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:$PATH:/usr/bin:/bin:/usr/sbin:/sbin"
            repo=${lib.escapeShellArg cfg.repo}
            branch=${lib.escapeShellArg cfg.branch}
            host=${lib.escapeShellArg host.name}
            as_user() { sudo -u ${user} -H "$@"; }
            # launchd's default (256 files) is too few to fetch this flake:
            # "Too many open files" in nix's tarball cache.
            ulimit -n 65536 2>/dev/null || ulimit -n 10240 || true

            echo "== $(date '+%F %T') fleet-auto-upgrade"

            # Fired on wake: give Wi-Fi a few minutes to come up.
            for _ in $(seq 60); do
              curl -fsS -m 5 -o /dev/null https://github.com && break
              sleep 10
            done

            if pmset -g batt | grep -q "Battery Power"; then
              pct=$(pmset -g batt | grep -Eo '[0-9]+%' | head -1 | tr -d %)
              if [ "''${pct:-100}" -lt 20 ]; then
                echo "on battery at $pct%: skipping until tomorrow"
                exit 0
              fi
            fi

            rev=$(as_user nix flake metadata --json --refresh "$repo?ref=$branch" | jq -r .revision)
            echo "origin/$branch is $rev"
            attr="$repo?rev=$rev#darwinConfigurations.$host.system"
            want=$(as_user nix eval --no-eval-cache --raw "$attr.outPath")
            if [ "$want" = "$(readlink /run/current-system)" ]; then
              echo "already running $want"
              exit 0
            fi
            ${lib.optionalString (cfg.copyFrom != null) ''
              # CI built it there; fall through to a build if it isn't (yet).
              # (sudo resets the environment: NIX_SSHOPTS goes through env.)
              if as_user env NIX_SSHOPTS="-o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new" \
                nix copy --no-check-sigs --from ${lib.escapeShellArg cfg.copyFrom} "$want"; then
                echo "copied $want from ${cfg.copyFrom}"
              else
                echo "${cfg.copyFrom} doesn't have $want; building"
              fi
            ''}
            # No eval cache anywhere here: after a GC it can name .drv files
            # that are gone ("don't know how to recreate store derivation").
            out=$(as_user nix build --no-eval-cache --no-link --print-out-paths "$attr")

            echo "activating $out"
            nix-env -p /nix/var/nix/profiles/system --set "$out"
            "$out/activate"
          '';
        };
      in
      {
        environment.systemPackages = [ script ];
        launchd.daemons.fleet-auto-upgrade.serviceConfig = {
          Label = "org.nix-fleet.auto-upgrade";
          # A stable path, so the plist is the same in every generation:
          # nix-darwin reloads a changed daemon, which would kill this one
          # in the middle of its own activation.
          ProgramArguments = [
            "/bin/sh"
            "-c"
            "exec /run/current-system/sw/bin/fleet-auto-upgrade"
          ];
          StartCalendarInterval = [
            {
              Hour = at.hour;
              Minute = at.minute;
            }
          ];
          StandardOutPath = log;
          StandardErrorPath = log;
        };
      };
  };
}
