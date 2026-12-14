{ den, ... }:
{
  den.aspects.THEBATTLESHIP-audio-latency = {
    description = "RT kernel, DMA/IRQ latency pinning, and NIC/USB quirk workarounds for low-latency audio";
    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        # PREEMPT_RT kernel (compiled locally) vs the cached stock kernel.
        realtime = false;
      in
      {
        # ASPM support stays in, but the links stay out of low-power states
        # (policy=performance: no L0s/L1 wake latency on the audio
        # interfaces). It used to be `pcie_aspm=off` + `pci=nommconf`, for
        # the Intel I226-V (enp11s0) link-loss errata, which no longer shows
        # (no "PCIe link lost" in the journal for 30+ days); EEE-off and the
        # link-loss watchdog below stay as the safety net. Those two
        # parameters stopped Linux from requesting PCIe control from the
        # firmware (_OSC: "OS requires [ExtendedConfig ASPM ClockPM]"), so
        # native hot-plug was off: Thunderbolt devices that come and go
        # (the Apollo/Galaxy chain) left stale, dead PCI devices behind.
        boot.kernelParams = [
          "pcie_aspm.policy=performance"
          # Never auto-suspend USB — the TF audio interface must not be
          # power-managed mid-session.
          "usbcore.autosuspend=-1"
        ]
        # Without PREEMPT_RT: full preemption on the stock kernel (musnix
        # already adds threadirqs).
        ++ lib.optional (!realtime) "preempt=full";

        # ── Low-latency audio (user-level PipeWire) ──────────────────────────
        # Kernel: the stock (cache.nixos.org) 6.18 with full preemption and
        # threaded IRQs at boot. PREEMPT_RT is built from source on every kernel
        # bump (no public RT cache), and Dante moves to a dedicated box, so it's
        # off; flip `realtime` back on for hard RT (worst-case jitter ~500 µs
        # generic → <100 µs RT, the limiter on the smallest Dante buffers).
        boot.kernelPackages = lib.mkForce (
          if realtime then
            pkgs.linuxPackagesFor (
              pkgs.linux_6_18.override {
                structuredExtraConfig = with lib.kernel; {
                  PREEMPT_RT = yes;
                  PREEMPT_DYNAMIC = lib.mkForce no;
                };
                ignoreConfigErrors = true;
              }
            )
          else
            pkgs.linuxPackages_6_18
        );

        # Keep all cores at max clock. The kernel default `powersave` governor
        # lets cores drop into low P-states, adding DVFS ramp-up latency and
        # frequency jitter to the audio path. musnix doesn't set a governor and
        # the rt-isolation aspect that used to pin `performance` is currently
        # disabled on this host, so pin it here. This is the governor Millisecond
        # flags as the main remaining low-latency bottleneck. Applies on activate
        # (no reboot); a plugged-in studio box has no reason to downclock.
        powerManagement.cpuFreqGovernor = "performance";

        # Hold CPU PM-QoS DMA latency at 0 — disables the deep C-states that add
        # CPU wakeup jitter (AMD's are aggressive). The wakeup-latency half of
        # the jitter floor; the RT kernel is the other half.
        systemd.services.cpu-dma-latency = {
          description = "Pin cpu_dma_latency to 0 (no deep C-states) for low audio jitter";
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "simple";
            Restart = "always";
            ExecStart = ''${pkgs.python3}/bin/python3 -c "import os,struct,signal; fd=os.open('/dev/cpu_dma_latency', os.O_WRONLY); os.write(fd, struct.pack('i', 0)); signal.pause()"'';
          };
        };

        # Raise RT priority of the threaded xHCI USB IRQ handlers so the TF's USB
        # completions aren't preempted (threadirqs makes these kernel threads).
        systemd.services.audio-usb-irq-prio = {
          description = "Bump xHCI USB IRQ threads to RT priority for audio";
          wantedBy = [ "multi-user.target" ];
          after = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            for pid in $(${pkgs.procps}/bin/ps -eLo pid=,comm= \
                | ${pkgs.gnugrep}/bin/grep -E 'irq/[0-9]+-xhci' \
                | ${pkgs.gawk}/bin/awk '{print $1}'); do
              ${pkgs.util-linux}/bin/chrt -f -p 85 "$pid" 2>/dev/null || true
            done
          '';
        };

        # Disable Energy Efficient Ethernet on the I226-V — EEE interaction
        # with PCIe L1 substates errata triggers spontaneous link loss.
        # The boot-time oneshot below covers the initial bring-up, and the
        # udev rule re-applies EEE=off every time the kernel binds the
        # interface (after a PCIe rescan, suspend/resume, or NM bouncing
        # the link), since NetworkManager has been observed to re-enable EEE
        # on its own activations.
        systemd.services."igc-disable-eee" = {
          description = "Disable EEE on Intel I226-V (enp11s0) to prevent PCIe link drops";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          wantedBy = [ "multi-user.target" ];
          script = "${pkgs.ethtool}/bin/ethtool --set-eee enp11s0 eee off || true";
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
        };

        # Auto-recover from I226-V PCIe link-loss without a reboot. When the
        # errata fires, the igc driver hits a fatal register read and the
        # kernel logs "PCIe link lost, device now detached" — at that point
        # driver-level recovery (rmmod/insmod, unbind/bind, even an FLR via
        # the `reset` sysfs node) is a no-op because the *PCI core* still
        # holds the old, wedged device object. The only recovery that works
        # is tearing the PCI device out of the bus entirely (`remove`) and
        # letting a `rescan` re-enumerate it as a fresh device — verified by
        # hand on 2026-07-23. The udev EEE=off rule below already re-fires on
        # the resulting "add" event, so no extra step is needed there.
        systemd.services."igc-pcie-recover" = {
          description = "Recover Intel I226-V (enp11s0) after a PCIe link-loss event";
          serviceConfig.Type = "oneshot";
          script = ''
            echo 1 > /sys/bus/pci/devices/0000:0b:00.0/remove
            sleep 2
            echo 1 > /sys/bus/pci/rescan
          '';
        };

        systemd.services."igc-pcie-watchdog" = {
          description = "Watch kernel log for I226-V PCIe link-loss and auto-recover";
          after = [ "systemd-journald.service" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "simple";
            Restart = "always";
            RestartSec = 5;
            ExecStart = pkgs.writeShellScript "igc-pcie-watchdog" ''
              ${pkgs.systemd}/bin/journalctl -k -f -n0 | ${pkgs.gnugrep}/bin/grep --line-buffered "PCIe link lost" | while read -r _; do
                ${pkgs.systemd}/bin/systemctl start igc-pcie-recover.service
                sleep 30
              done
            '';
          };
        };

        services.udev.extraRules = ''
          # Re-disable EEE every time the igc driver binds an I226-V (vendor
          # 8086, device 125c). Matches on add+change so it fires after PCIe
          # rescans and NetworkManager link cycles.
          ACTION=="add|change", SUBSYSTEM=="net", DRIVERS=="igc", ATTRS{vendor}=="0x8086", ATTRS{device}=="0x125c", RUN+="${pkgs.ethtool}/bin/ethtool --set-eee %k eee off"

          # Keychron K2 HE registers a HID joystick interface that claims js0,
          # bumping real gamepads to controller 2 in Steam. Strip joystick from
          # its input class so it stays a keyboard/mouse only.
          SUBSYSTEMS=="usb", ATTRS{idVendor}=="3434", ATTRS{idProduct}=="0e20", ENV{ID_INPUT_JOYSTICK}="", ENV{ID_INPUT_KEY}="1"
        '';

        # ethtool is added alongside iw/tcpdump/etc in the dedicated
        # environment.systemPackages block lower in this file (search for
        # "ethtool" there). Keep that single definition to avoid a second
        # mergeable assignment in the same module.
      };
  };
}
