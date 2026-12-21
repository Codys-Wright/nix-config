# DaVinci Resolve — video editing, color, and A/V post production
# Parametric: pass { studio = true; } for the paid Studio edition (h.264/h.265/AAC),
# omit or { studio = false; } for the free edition.
# Usage: (fleet.apps._.davinci-resolve { studio = true; })
#
# Resolve 21: our nixpkgs still ships 20.x, so packages/davinci-resolve/package.nix
# is vendored from nixpkgs PR #527765 (davinci-resolve: 20.3.3 -> 21.0) and bumped
# to 21.2.2, which needed a few runtime fixes (libxcrypt-legacy, a writable
# Immersive dir, /var/BlackmagicDesign, no host QML paths) and adds Blackmagic's
# MCP server as `davinci-resolve-mcp` (Studio only). Once 21.2+ lands in our pinned
# nixpkgs, delete the vendored package and go back to pkgs.davinci-resolve(-studio).
{
  fleet,
  ...
}:
{
  fleet.apps._.davinci-resolve.description = "DaVinci Resolve video editor (free or Studio)";

  fleet.apps._.davinci-resolve.__functor =
    _self:
    {
      studio ? false,
      ...
    }:
    {
      nixos =
        { pkgs, ... }:
        {
          environment.systemPackages = [
            (pkgs.fleet-davinci-resolve.override {
              studioVariant = studio;
            })
          ];
          # 21.2+ writes "/var/BlackmagicDesign/DaVinci Resolve/.migrated" at startup and
          # exits (status 6) when the folder is missing. Blackmagic's installer makes it 0777.
          systemd.tmpfiles.rules = [
            "d /var/BlackmagicDesign 0755 root root -"
            "d \"/var/BlackmagicDesign/DaVinci Resolve\" 0777 root root -"
          ];
        };
    };
}
