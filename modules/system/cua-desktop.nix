# Computer use on a user's Wayland desktop: the `cua-driver` CLI (joins that
# user's live session) and its daemon, up with their graphical session.
#
#   (<fleet.system/cua-desktop> { user = "carter"; })
#
# Works on niri and on KDE Plasma (KWin). On a host with Plasma it also:
#   - installs the optional KWin helper (packages/cua-kwin-target-helper) into
#     the system profile, where KWin finds effects under
#     lib/qt-6/plugins/kwin/effects/plugins. It carries the input gate that
#     foreground keyboard/pointer input needs on KWin.
#   - turns KWin window capture on for the user when their daemon starts: the
#     two writes `cua-driver kwin-capture on` makes, ~/.cua-driver/
#     kwin-window-capture and kwinrc [Plugins] cua_kwin_target_helperEnabled
#     (KWin starts the helper with each session). KWin 6.8 needs no
#     desktop-entry grant, so none is written.
#
# Driving it over SSH: `ssh <user>@<host> cua-driver call get_screen_size`
# (or as root: `runuser -u <user> -- cua-driver call …`).
{ fleet, inputs, ... }:
{
  fleet.system._.cua-desktop = {
    description = "CuaDriver computer use on one user's Wayland desktop (CLI + session daemon; KWin helper on Plasma)";

    __functor =
      _self:
      { user }:
      {
        nixos =
          {
            config,
            lib,
            pkgs,
            ...
          }:
          let
            cua = import ./_cua-driver.nix { inherit inputs pkgs; };
            plasma = config.services.desktopManager.plasma6.enable;
            # Idempotent, and only these keys (the rest of kwinrc stays the user's).
            # A running KWin loads the helper once `cua-driver kwin-capture on`
            # asks it to; a new one starts it from the kwinrc entry.
            enableKwinCapture = pkgs.writeShellScript "cua-kwin-capture-enable" ''
              mkdir -p "$HOME/.cua-driver"
              [ "$(cat "$HOME/.cua-driver/kwin-window-capture" 2>/dev/null)" = on ] ||
                printf on > "$HOME/.cua-driver/kwin-window-capture"
              exec ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file kwinrc --group Plugins \
                --key cua_kwin_target_helperEnabled --type bool true
            '';
          in
          {
            environment.systemPackages = [
              cua.cli
            ]
            ++ lib.optional plasma pkgs.cua-kwin-target-helper;

            # The daemon `cua-driver call …` talks to (~/.cache/cua-driver/
            # cua-driver.sock), up for the user's graphical session; MCP
            # routes (`cua-driver mcp`) run their own and don't need it.
            systemd.user.services.cua-driver = {
              description = "CuaDriver daemon (computer use) for ${user}'s desktop session";
              wantedBy = [ "graphical-session.target" ];
              partOf = [ "graphical-session.target" ];
              after = [ "graphical-session.target" ];
              unitConfig.ConditionUser = user;
              serviceConfig = {
                ExecStart = "${cua.cli}/bin/cua-driver serve";
                Restart = "on-failure";
                RestartSec = 5;
              }
              // lib.optionalAttrs plasma {
                # `-` : a failed write must not keep the daemon down.
                ExecStartPre = "-${enableKwinCapture}";
              };
            };
          };
      };
  };
}
