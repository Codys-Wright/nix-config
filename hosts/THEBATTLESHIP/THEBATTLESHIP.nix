{
  inputs,
  fleet,
  den,
  __findFile,
  ...
}:
{
  den.hosts.x86_64-linux = {
    THEBATTLESHIP = {
      description = "The Main System, ready for everyday battle (all users)";
      timeZone = "America/Los_Angeles";
      # t3code.service, served on the tailnet by Tailscale Serve (:8443).
      t3 = {
        url = "https://thebattleship.tail666c4b.ts.net:8443";
        sshUser = "cody";
      };
      settings.cluster.k3s-agent = {
        dedicatedTo = [ "minecraft" ];
        nodeLabels = [ "fleet.fts/gpu=nvidia" ];
      };
      # Hermes on starcommand reaches the model server over the 10G link.
      settings.ai.llama-server.interfaces = [
        "tailscale0"
        "enp12s0"
      ];
      # Boots (autologin) into KDE Plasma with Loft's shell; "Plasma" and
      # "niri" stay at the login screen.
      settings.desktop.session = "loft";
      # ua_apollo binds an Apollo the moment it appears (boot or hot-plug).
      settings.audio.open-apollo.autoload = true;
      # Console input strips, so the Twin X records (needs
      # ua-dsp-modules.tar in the store: modules/audio/open-apollo/_dsp-modules.nix).
      settings.audio.open-apollo.inputStrips = true;
      # Only cody's session runs the Apollo mixer daemons (not agent/bri/joshua).
      settings.audio.open-apollo.daemonUser = "cody";
      # Antelope Manager Server reachable from the studio LAN (voyager is on 192.168.1.x).
      settings.audio.open-antelope.managerServerInterfaces = [ "enp11s0" ];
      # antelope-manager-server in cody's session.
      settings.audio.open-antelope.managerServerUser = "cody";
      # Panel edits reach the Galaxy. Its startup writes (set_daw_mode True/32,
      # set_dc_coupled 1/1, …) match what the macOS panel sends every launch.
      settings.audio.open-antelope.managerServerAllowWrites = true;
      # antelope-panel opens this Galaxy (without --use-device the panel only
      # lists it and never connects).
      settings.audio.open-antelope.panelDevice = "4202524000109";
      # Patchbay engine as cody's user service; the rig config changes at
      # runtime through the `patchbay` CLI (buses, routes, sinks).
      settings.audio.patchbay.user = "cody";
      settings.audio.patchbay.configFile = "%h/.config/fts/patchbay/studio-2026-12.styx";
      # Only cody's session runs the Polaris stream host.
      settings.gaming.polaris.user = "cody";
      settings.gaming.polaris.renderDevice = "/dev/dri/by-path/pci-0000:01:00.0-render"; # the RTX, not the iGPU
      # 03:00 upgrade from origin/main (hosts/THEBATTLESHIP/auto-upgrade.nix);
      # reboots only for a new kernel/driver, once no CI job or nix build
      # is running, and never after 05:30.
      settings.system.auto-upgrade = {
        nixSecretsKey = "/run/secrets/auto-upgrade/nix-secrets-read-key";
        reboot = {
          enable = true;
          command = "/run/current-system/sw/bin/safe-reboot --wait";
        };
      };
      settings.networking.proton-netns.user = "cody";
      deployment.ip = "100.68.255.30";
      users.cody = {
        extraGroups = [
          "audio"
          "davfs2"
          "wireshark"
        ];
      };
      users.joshua = { };
      users.guest = { };
      users.bri = { };
      users.carter = { };
    };
  };

  den.aspects = {
    THEBATTLESHIP = {
      includes = [
        # k3s agent; membership (dedicated to minecraft, GPU label) is in
        # settings.cluster.k3s-agent on the host entry above.
        <fleet.cluster/k3s-agent>

        <fleet/fonts>
        <fleet/phoenix>
        <fleet/mactahoe>
        <fleet/stylix>
        <fleet.system/agent-user>
        # agent's `gh` / git push = fts-forge[bot]: workers open their own PRs.
        # cody's are his own, except inside Claude Code / Codex.
        (<fleet.coding.cli/gh-forge> {
          user = "agent";
          home = "/home/agent";
          humans = [ "cody" ];
          sopsFile = "${inputs.nix-secrets}/sops/hosts/THEBATTLESHIP.yaml";
        })
        # agent's queued build gates (gate-submit) run in a user unit
        # and wake their Paperclip issue when done (STA-402).
        (<fleet.coding.cli/gate-queue> { user = "agent"; })
        # pi goes through the fleet proxy on starcommand (10G fabric), which
        # balances across both Claude subscriptions; per-user keys keep agent
        # usage apart from Cody's.
        (<fleet.coding.cli/cliproxyapi-client> {
          baseUrl = "http://10.10.10.1:8317";
          sopsFile = "${inputs.nix-secrets}/sops/hosts/THEBATTLESHIP.yaml";
          users = {
            cody = "cody";
            agent = "agents";
          };
          # Claude Code and Codex on their own logins for now: the proxy only
          # routes models its catalog lists, so new ones (Opus 5.6) fail
          # until upstream catches up. pi stays on the proxy.
          claude = false;
          codex = false;
        })
        # Paperclip's native agents: Claude Code + Codex, self-updating.
        (<fleet.coding.cli/agent-clis> { users = [ "agent" ]; })
        <fleet.system/agent-bot-desktop> # Hermes bot screen for agent sessions over SSH
        den.aspects.THEBATTLESHIP-hermes-desktop # Hermes can drive cody's real desktop (forced-command key)
        (<fleet.system/cua-desktop> { user = "cody"; }) # cua-driver CLI + daemon for cody's session

        <fleet/desktop>
        <fleet/grub>

        <fleet/hardware>
        <fleet.hardware/nvidia>
        <fleet.networking/tailscale>
        <fleet.networking/proton-netns> # Proton VPN for vpn-brave / vpn-qbittorrent only
        <fleet.networking/rustdesk> # remote desktop over Tailscale (Sunshine is the unattended route)
        <fleet.hardware/zsa>

        <fleet/gaming>
        <fleet.gaming/polaris> # Moonlight host with a private 16:9 session per game (next to Sunshine)
        <fleet.apps/flatpaks> # Flatpak + Flathub (path to Flatpak bottles)
        <fleet.system/printing> # CUPS + mDNS network printer discovery
        <fleet.hardware/cuda> # CUDA toolkit (RTX present; nvidia already on)
        <fleet.ai/llama-server> # local LLMs: llama.cpp router on :8012 (`llm` CLI)
        <fleet.ai/laya> # Laya decisions: Jev /v1/systemone on 127.0.0.1:11435, GPU when VRAM allows (STA-630)
        <fleet.apps/comfyui> # ComfyUI (CUDA) on :8188, models on the Development drive
        <fleet.apps/odysseus> # Odysseus launcher (server runs in Starcommand on this host, :7000)
        <fleet.hardware/iphone> # tether: iPhone messages / notifications / calls over Bluetooth
        # RT core isolation for the audio path — currently DISABLED (see
        # modules/audio/rt-isolation.nix): pinning pipewire to a
        # core before isolcpus is active starves it into a watchdog loop.
        # Re-enable deliberately, with a reboot, when chasing sub-1ms TX.
        # (fleet.audio._.rt-isolation { })
        (fleet.apps._.davinci-resolve { studio = true; })

        (<fleet.disk/btrfs> {
          device = "/dev/nvme2n1";
          withSwap = true;
          swapSize = "205";
          persistFolder = "/persist";
        })

        <fleet/kernel>

        # Music production host half (musnix plugin paths, millisecond,
        # easyeffects); cody's per-user half is
        # <fleet.music._.production/producer> in his own aspect.
        <fleet.music/production>
        <fleet.audio/studio> # musnix RT tuning + RaySession
        <fleet.music._.production/mioctl> # iConnectivity mioXM MIDI router CLI
        # UA Apollo over Thunderbolt (Twin X, x16D), hot-pluggable
        # (autoload is on in the host entry above).
        <fleet.audio/open-apollo>
        # Antelope Galaxy 32 over Thunderbolt: the main interface (snd_galaxy).
        <fleet.audio/open-antelope>
        # Patchbay: the routing engine for all of the above (headless service).
        <fleet.audio/patchbay>

        # No Dante here any more: a Raspberry Pi is the Dante interface and
        # joins as a USB audio device. The fleet.audio.dante aspects stay for it.

        <fleet.system/samba-client>

        # Codeberg Actions runner. Pre-created in the Codeberg UI (runner
        # "THEBATTLESHIP" on the codywright account) — UUID + secret live in
        # hosts/THEBATTLESHIP/secrets.yaml. Docker-only labels on purpose:
        # no `:host` label, so Codeberg CI never executes directly on the
        # workstation the way the trusted starcommand runner above does.
        (fleet.ci._.forgejo-runner {
          url = "https://codeberg.org/";
          name = "codeberg";
          uuidKey = "codeberg-runner-uuid";
          tokenKey = "codeberg-runner-token";
          tokenSopsFile = "${inputs.nix-secrets}/sops/hosts/THEBATTLESHIP.yaml";
          labels = [
            "docker:docker://node:lts"
            "ubuntu-latest:docker://catthehacker/ubuntu:act-latest"
          ];
        })

        # Second Codeberg runner, registered to the org rather than the
        # codywright account. Carries the `nix-host` HOST-mode label for
        # the FastTrackStudios image-publish workflows (Task images.yml
        # needs nix + docker on the host) — a DELIBERATE relaxation of the
        # docker-only policy above, decided 2026-06-12: only repos under
        # the account/org can dispatch to this runner and Cody is
        # effectively the sole committer, so the trust level matches the
        # starcommand runner. The codywright-account runner above keeps
        # the docker-only sandbox.
        (fleet.ci._.forgejo-runner {
          url = "https://codeberg.org/";
          name = "codeberg-org";
          uuidKey = "codeberg-org-runner-uuid";
          tokenKey = "codeberg-org-runner-token";
          tokenSopsFile = "${inputs.nix-secrets}/sops/hosts/THEBATTLESHIP.yaml";
          labels = [
            "docker:docker://node:lts"
            "ubuntu-latest:docker://catthehacker/ubuntu:act-latest"
            "nix-host:host"
          ];
        })

        # GitHub Actions runners: the nix-host pool plus one per project
        # (github-runners.nix).
        den.aspects.THEBATTLESHIP-github-runners
        den.aspects.THEBATTLESHIP-ci-slice # all runners share one CPU cap (ci.slice)

        <fleet.system/avahi>
        <fleet.system/virtualization>

        # 10G network tuning for starcommand link
        # Static 10.10.10.10/24 — outside starcommand dnsmasq DHCP range (.100-.200),
        # gives Hermes/agent a stable address to SSH to from starcommand.
        (fleet.networking._.network-10g {
          interface = "enp12s0";
          staticIp = "10.10.10.10/24";
        })
        # Host-local aspects split out of the former inline nixos block —
        # one file per concern in this directory.
        den.aspects.THEBATTLESHIP-audio-latency
        den.aspects.THEBATTLESHIP-loft-cache # push Loft + patched KWin to loft.cachix.org after each switch
        den.aspects.THEBATTLESHIP-storage
        den.aspects.THEBATTLESHIP-kache # one kache store for cody and the FastTrackStudios runners
        den.aspects.THEBATTLESHIP-kache-nix-sandbox # that store inside the nix sandbox, for builds that opt in (studio's release image)
        den.aspects.THEBATTLESHIP-remote-reboot # autologin at boot + safe-reboot (waits for CI jobs and nix builds)
        den.aspects.THEBATTLESHIP-auto-upgrade # 03:00 upgrade from origin/main, reboot for new kernel/driver
        den.aspects.THEBATTLESHIP-btrfs-maintenance
        den.aspects.THEBATTLESHIP-target-sweep # hourly bounded cargo sweep of task/target
        den.aspects.THEBATTLESHIP-starcommand-net
        den.aspects.THEBATTLESHIP-sops
        den.aspects.THEBATTLESHIP-studio-routing
        den.aspects.THEBATTLESHIP-net-analysis
      ];

      nixos =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        {
          boot.loader.grub.configurationLimit = 3;
          services.dbus.implementation = "dbus";

          # Minecraft runs as a k3s hostPort workload on this node.
          networking.firewall.allowedTCPPorts = [ 25565 ];

          # Studio follows Ableton Live on voyager: the Studio Follow device
          # and the Studio Link script send OSC to UDP 9000, on the wired LAN.
          networking.firewall.interfaces.enp11s0.allowedUDPPorts = [ 9000 ];

          # automatic + --delete-older-than 7d come from <fleet/nix-settings>.
          nix.gc.dates = "weekly";

          programs.nh.enable = true;

          security.sudo.extraRules = [
            {
              users = [ "cody" ];
              commands = [
                {
                  command = "ALL";
                  options = [ "NOPASSWD" ];
                }
              ];
            }
          ];
        };
    };
  };
}
