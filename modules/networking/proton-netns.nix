# Proton VPN for chosen apps only. The WireGuard tunnel lives in its own
# network namespace ("proton"); the host's routes, DNS, Tailscale, k3s and LAN
# are never touched. Apps started with `vpn-run` see the tunnel and nothing
# else, so a dropped tunnel means no network, not a leaked IP.
#
#   vpn-brave          Brave with its own profile, inside the tunnel
#   vpn-qbittorrent    qBittorrent inside the tunnel, on Proton's forwarded port
#   vpn-jdownloader    JDownloader inside the tunnel (Click'n'Load works from vpn-brave)
#   vpn-run <cmd> …    anything else
#
# One-time, per host (not in nix: the config holds a private key). Create a
# WireGuard config at account.protonvpn.com → Downloads → WireGuard, with a P2P
# server and NAT-PMP (port forwarding) on, then:
#   sudo vpn-import ~/Downloads/<name>.conf
# The same command switches to another server later.
{ lib, ... }:
{
  fleet.networking._.proton-netns = {
    description = "Proton VPN in a network namespace, for a private browser and download apps only";

    settings.user = lib.mkOption {
      type = lib.types.str;
      description = "The user allowed to start apps inside the Proton namespace.";
    };

    nixos =
      { host, pkgs, ... }:
      let
        inherit (host.settings.networking.proton-netns) user;
        ns = "proton";
        iface = "proton0";
        conf = "/var/lib/proton-netns/${iface}.conf";
        portFile = "/run/proton-netns/port";
        gateway = "10.2.0.1"; # Proton's in-tunnel DNS and NAT-PMP gateway

        resolvConf = pkgs.writeText "proton-resolv.conf" "nameserver ${gateway}\n";
        nsswitch = pkgs.writeText "proton-nsswitch.conf" ''
          passwd: files systemd
          group: files systemd
          shadow: files
          hosts: files dns
          services: files
          protocols: files
        '';
        # Without the host's 10G pins for starcommand, which don't route here.
        hosts = pkgs.writeText "proton-hosts" ''
          127.0.0.1 localhost
          ::1 localhost
        '';

        up = pkgs.writeShellApplication {
          name = "proton-netns-up";
          runtimeInputs = [
            pkgs.iproute2
            pkgs.wireguard-tools
            pkgs.gnused
          ];
          text = ''
            ip netns add ${ns}
            ip -n ${ns} link set lo up
            # Created on the host, then moved: the encrypted UDP socket stays on
            # the host's network while the plaintext side exists only in the namespace.
            ip link add ${iface} type wireguard
            wg setconf ${iface} <(wg-quick strip ${conf})
            ip link set ${iface} netns ${ns}
            sed -nE 's/^[[:space:]]*Address[[:space:]]*=[[:space:]]*//Ip' ${conf} | tr -s ', ' '\n' |
              while read -r addr; do
                [ -n "$addr" ] || continue
                ip -n ${ns} addr add "$addr" dev ${iface}
              done
            ip -n ${ns} link set ${iface} mtu 1420 up
            ip -n ${ns} route add default dev ${iface}
            if [ -n "$(ip -n ${ns} -6 addr show dev ${iface} scope global)" ]; then
              ip -n ${ns} -6 route add default dev ${iface}
            fi
          '';
        };

        down = pkgs.writeShellApplication {
          name = "proton-netns-down";
          runtimeInputs = [ pkgs.iproute2 ];
          text = ''
            ip -n ${ns} link del ${iface} 2>/dev/null || ip link del ${iface} 2>/dev/null || true
            ip netns del ${ns} 2>/dev/null || true
          '';
        };

        # Proton forwards one port per tunnel, leased for 60 s at a time.
        portForward = pkgs.writeShellApplication {
          name = "proton-port-forward";
          runtimeInputs = [
            pkgs.libnatpmp
            pkgs.gnused
          ];
          text = ''
            current=""
            while true; do
              port=""
              if natpmpc -a 1 0 udp 60 -g ${gateway} >/dev/null 2>&1; then
                port=$(natpmpc -a 1 0 tcp 60 -g ${gateway} 2>/dev/null |
                  sed -nE 's/^Mapped public port ([0-9]+).*/\1/p') || port=""
              fi
              if [ "$port" != "$current" ]; then
                echo "forwarded port: ''${port:-none}"
                current=$port
                if [ -n "$port" ]; then echo "$port" > ${portFile}; else rm -f ${portFile}; fi
              fi
              sleep 45
            done
          '';
        };

        # Root half of vpn-run: join the namespace, hide every route to the
        # host's resolver (nscd and systemd-resolved are unix sockets, which a
        # network namespace doesn't cut off), then become the caller again.
        enter = pkgs.writeShellApplication {
          name = "proton-netns-enter";
          runtimeInputs = [
            pkgs.util-linux
            pkgs.coreutils
          ];
          text = ''
            if [ "''${1-}" = --inside ]; then
              shift
              # Never mask the host's own resolver sockets.
              [ "$(readlink /proc/self/ns/mnt)" != "$(readlink /proc/1/ns/mnt)" ] || exit 1
              mount -t tmpfs -o mode=755 tmpfs /run/nscd
              mount -t tmpfs -o mode=755 tmpfs /run/systemd/resolve
              cp ${resolvConf} /run/systemd/resolve/stub-resolv.conf
              cp ${resolvConf} /run/systemd/resolve/resolv.conf
              mount --bind ${resolvConf} /etc/resolv.conf
              mount --bind ${nsswitch} /etc/nsswitch.conf
              mount --bind ${hosts} /etc/hosts
              exec setpriv --reuid "$SUDO_UID" --regid "$SUDO_GID" --init-groups \
                --inh-caps=-all -- env -u SUDO_UID -u SUDO_GID -u SUDO_USER -u SUDO_COMMAND "$@"
            fi
            [ "''${SUDO_UID:-0}" != 0 ] || { echo "run this through vpn-run" >&2; exit 1; }
            exec nsenter --net=/run/netns/${ns} -- \
              unshare --mount --propagation slave -- "$0" --inside "$@"
          '';
        };

        vpnRun = pkgs.writeShellApplication {
          name = "vpn-run";
          runtimeInputs = [
            pkgs.libnotify
            pkgs.socat
            pkgs.systemd
          ];
          text = ''
            [ $# -gt 0 ] || { echo "usage: vpn-run <command> [args…]" >&2; exit 2; }
            if [ ! -e /run/netns/${ns} ]; then
              msg="The Proton tunnel is not up (systemctl status proton-netns)."
              echo "$msg" >&2
              notify-send -u critical "Proton VPN" "$msg" 2>/dev/null || true
              exit 1
            fi
            # X11 apps need the display's socket file: the abstract socket other
            # apps fall back to is per network namespace. Put it back if a /tmp
            # cleanup removed it.
            x="''${DISPLAY-}"
            x="''${x#:}"
            x="''${x%%.*}"
            if [[ $x =~ ^[0-9]+$ ]] && [ ! -S "/tmp/.X11-unix/X$x" ]; then
              systemd-run --user --quiet --collect --unit="vpn-x11-$x" \
                socat "UNIX-LISTEN:/tmp/.X11-unix/X$x,fork" "ABSTRACT-CONNECT:/tmp/.X11-unix/X$x" || true
              for _ in {1..20}; do
                [ ! -S "/tmp/.X11-unix/X$x" ] || break
                sleep 0.1
              done
            fi
            # Session variables only: these end up on a command line.
            env=()
            for v in HOME USER LOGNAME PATH SHELL LANG TERM DISPLAY WAYLAND_DISPLAY XAUTHORITY \
              DBUS_SESSION_BUS_ADDRESS NIXOS_OZONE_WL QT_QPA_PLATFORM QT_QPA_PLATFORMTHEME \
              QT_PLUGIN_PATH QT_STYLE_OVERRIDE GTK_THEME XCURSOR_THEME XCURSOR_SIZE \
              "''${!XDG_@}"; do
              [ -z "''${!v-}" ] || env+=("$v=''${!v}")
            done
            exec /run/wrappers/bin/sudo -n ${lib.getExe enter} "''${env[@]}" "$@"
          '';
        };

        vpnImport = pkgs.writeShellApplication {
          name = "vpn-import";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gnugrep
            pkgs.systemd
          ];
          text = ''
            [ $# -eq 1 ] && [ -f "$1" ] || { echo "usage: sudo vpn-import <proton-wireguard.conf>" >&2; exit 2; }
            [ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
            for key in PrivateKey Address PublicKey Endpoint; do
              grep -qE "^[[:space:]]*''${key}[[:space:]]*=" "$1" || { echo "$1 has no $key: not a WireGuard config" >&2; exit 1; }
            done
            # Proton shows the key only when a config is created; later downloads have *****.
            grep -qE '^[[:space:]]*PrivateKey[[:space:]]*=[[:space:]]*[A-Za-z0-9+/]{43}=[[:space:]]*$' "$1" ||
              { echo "$1 has a masked or broken PrivateKey: create a new config on Proton's site and download it right away" >&2; exit 1; }
            if grep -q 'NAT-PMP (Port Forwarding) = off' "$1"; then
              echo "warning: port forwarding is off in this config, so friends may not be able to connect to qBittorrent" >&2
            fi
            install -d -m 700 ${dirOf conf}
            install -m 600 "$1" ${conf}
            systemctl restart proton-netns.service
            systemctl restart proton-port-forward.service
            echo "Tunnel is up. Delete $1: the key is stored in ${conf}."
          '';
        };

        vpnBrave = pkgs.writeShellApplication {
          name = "vpn-brave";
          text = ''
            exec ${lib.getExe vpnRun} ${lib.getExe pkgs.brave} --class=brave-proton \
              --user-data-dir="''${XDG_DATA_HOME:-$HOME/.local/share}/brave-proton" "$@"
          '';
        };

        vpnQbittorrent = pkgs.writeShellApplication {
          name = "vpn-qbittorrent";
          text = ''
            args=()
            if [ -r ${portFile} ]; then args+=("--torrenting-port=$(< ${portFile})"); fi
            exec ${lib.getExe vpnRun} ${lib.getExe pkgs.qbittorrent} "''${args[@]}" "$@"
          '';
        };
        vpnJdownloader = pkgs.writeShellApplication {
          name = "vpn-jdownloader";
          text = ''
            exec ${lib.getExe vpnRun} ${lib.getExe pkgs.jdownloader} "$@"
          '';
        };
      in
      {
        environment.systemPackages = [
          vpnRun
          vpnImport
          vpnBrave
          vpnQbittorrent
          vpnJdownloader
          (pkgs.makeDesktopItem {
            name = "jdownloader-proton";
            desktopName = "JDownloader (Proton VPN)";
            exec = lib.getExe vpnJdownloader;
            icon = "jdownloader";
            categories = [
              "Network"
              "FileTransfer"
            ];
          })
          (pkgs.makeDesktopItem {
            name = "brave-proton";
            desktopName = "Brave (Proton VPN)";
            exec = "${lib.getExe vpnBrave} %U";
            icon = "brave-browser";
            categories = [
              "Network"
              "WebBrowser"
            ];
            startupWMClass = "brave-proton";
          })
          (pkgs.makeDesktopItem {
            name = "qbittorrent-proton";
            desktopName = "qBittorrent (Proton VPN)";
            exec = "${lib.getExe vpnQbittorrent} %U";
            icon = "${pkgs.qbittorrent}/share/icons/hicolor/scalable/apps/qbittorrent.svg";
            categories = [
              "Network"
              "P2P"
            ];
            mimeTypes = [
              "application/x-bittorrent"
              "x-scheme-handler/magnet"
            ];
          })
        ];

        security.sudo.extraRules = [
          {
            users = [ user ];
            commands = [
              {
                command = lib.getExe enter;
                options = [ "NOPASSWD" ];
              }
            ];
          }
        ];

        systemd.services.proton-netns = {
          description = "Proton VPN WireGuard tunnel in the ${ns} network namespace";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          unitConfig.ConditionPathExists = conf;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStartPre = lib.getExe down;
            ExecStart = lib.getExe up;
            ExecStopPost = lib.getExe down;
          };
        };

        systemd.services.proton-port-forward = {
          description = "Keep Proton VPN's forwarded port leased";
          wantedBy = [ "proton-netns.service" ];
          bindsTo = [ "proton-netns.service" ];
          after = [ "proton-netns.service" ];
          unitConfig.ConditionPathExists = conf;
          serviceConfig = {
            ExecStart = lib.getExe portForward;
            NetworkNamespacePath = "/run/netns/${ns}";
            RuntimeDirectory = "proton-netns";
            DynamicUser = true;
            Restart = "on-failure";
            RestartSec = 10;
          };
        };
      };
  };
}
