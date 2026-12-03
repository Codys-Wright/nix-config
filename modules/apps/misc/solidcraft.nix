# SolidCraft — open-source parametric 3D CAD in Rust (tangency-labs/solidcraft).
# pkgs.fleet-solidcraft is the prebuilt release (packages/solidcraft): the desktop app
# plus `solidcraft-cli` (JSON scripts, and an MCP server via
# `solidcraft-cli mcp setup`).
{
  fleet.apps._.misc._.solidcraft = {
    description = "SolidCraft — parametric 3D CAD (desktop app + solidcraft-cli)";

    homeManager =
      { lib, pkgs, ... }:
      {
        home.packages =
          lib.optionals (lib.meta.availableOn pkgs.stdenv.hostPlatform pkgs.fleet-solidcraft)
            [
              pkgs.fleet-solidcraft
            ];
      };
  };
}
