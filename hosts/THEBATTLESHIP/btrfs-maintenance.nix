{ den, ... }:
{
  den.aspects.THEBATTLESHIP-btrfs-maintenance = {
    description = "Weekly scrub + balance for the root and Development btrfs filesystems (2026-10-21 read-only incident)";
    nixos =
      { lib, pkgs, ... }:
      let
        # 2026-10-21: / went read-only with every byte allocated to chunks
        # (1 MiB unallocated, metadata 98% full), so btrfs could not allocate
        # a metadata chunk even though `df` showed hundreds of GB free.
        # A weekly balance hands under-filled chunks back to the unallocated
        # pool before that can happen again. A low-unallocated alert
        # (< 20 GiB) runs as a Hermes cron posting to #fleet-alerts.
        balances = {
          root = {
            path = "/";
            onCalendar = "Sat *-*-* 04:00:00";
          };
          development = {
            path = "/run/media/Development";
            onCalendar = "Sat *-*-* 05:00:00";
          };
        };
        btrfs = "${pkgs.btrfs-progs}/bin/btrfs";
      in
      {
        # `/` is already scrubbed weekly by the disk aspect; add the dev drive
        # (it is btrfs since 2026-10-20 and had no scrub).
        services.btrfs.autoScrub.fileSystems = [ "/run/media/Development" ];

        # The kernel's own reclaim (6.11+, off by default): as unallocated space
        # runs low it compacts under-filled chunks in the background, harder the
        # lower it gets. Builds here ate 45 GiB of unallocated space in an hour
        # (2026-12-21), which no weekly job can keep up with.
        systemd.services =
          lib.mapAttrs' (
            name: b:
            lib.nameValuePair "btrfs-balance-${name}" {
              description = "Weekly btrfs balance of ${b.path} (return under-filled chunks to unallocated)";
              # nofail drives can be absent; skip rather than fail.
              unitConfig.ConditionPathIsMountPoint = b.path;
              serviceConfig = {
                Type = "oneshot";
                Nice = 19;
                IOSchedulingClass = "idle";
                # Data only, emptiest chunks first, until 50 GiB is unallocated.
                # A fixed -dusage=20 moved nothing on 2026-12-21 (65 MiB
                # unallocated, no chunk that empty), and -musage then failed with
                # ENOSPC, because it needs a free chunk to write to.
                ExecStart = pkgs.writeShellScript "btrfs-balance-${name}" ''
                  free() {
                    ${btrfs} filesystem usage -b ${b.path} \
                      | ${pkgs.gawk}/bin/awk '/Device unallocated/ { print int($3 / 1073741824) }'
                  }
                  ${btrfs} balance start -dusage=0 -musage=0 ${b.path}
                  for step in 20,limit=20 35,limit=20 50,limit=20 60,limit=30 70,limit=40; do
                    [ "$(free)" -lt 50 ] || break
                    ${btrfs} balance start "-dusage=$step" ${b.path} || exit 1
                  done
                  echo "$(free) GiB unallocated"
                '';
              };
            }
          ) balances
          // {
            btrfs-dynamic-reclaim = {
              description = "Turn on btrfs's background chunk reclaim";
              wantedBy = [ "multi-user.target" ];
              after = [ "local-fs.target" ];
              path = [ pkgs.util-linux ];
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
              };
              script = ''
                for m in ${lib.concatMapStringsSep " " (b: b.path) (lib.attrValues balances)}; do
                  mountpoint -q "$m" || continue
                  d=/sys/fs/btrfs/$(findmnt -no UUID "$m")/allocation/data
                  echo 1 > "$d/dynamic_reclaim"
                  echo 1 > "$d/periodic_reclaim"
                done
              '';
            };
          };

        systemd.timers = lib.mapAttrs' (
          name: b:
          lib.nameValuePair "btrfs-balance-${name}" {
            description = "Weekly btrfs balance of ${b.path}";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = b.onCalendar;
              Persistent = true;
              RandomizedDelaySec = "30min";
            };
          }
        ) balances;
      };
  };
}
