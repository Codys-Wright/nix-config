# reaper-mcp ("Hibiki", github:yiw190/reaper-mcp): an MCP server for Claude
# Code that drives a running REAPER.
#
#   - The server (reaper_mcp/server.py, stdlib-only Python) runs straight from
#     the pinned source in the store: it only reads its own package; it writes
#     to its IPC mailbox ($XDG_DATA_HOME/reaper-mcp/ipc on Linux,
#     ~/Library/Application Support/reaper-mcp/ipc on macOS) and the brain dir
#     (~/.config/hibiki/brain).
#   - The REAPER half is the bridge (reaper_mcp/bridge.lua), installed in
#     REAPER's Scripts/ and started from __startup.lua. It is not managed
#     here; keep its VERSION equal to this pin.
#   - Registered with Claude Code at user scope as `reaper`, through the CLI
#     like studio.nix, and replaced when its command changes (a pin bump).
{ inputs, lib, ... }:
{
  flake-file.inputs.reaper-mcp = {
    url = lib.mkDefault "github:yiw190/reaper-mcp/v0.6.0";
    flake = false;
  };

  fleet.music._.production._.reaper-mcp = {
    description = "reaper-mcp (Hibiki) MCP server for Claude Code, driving REAPER through its Lua bridge";

    homeManager =
      { lib, pkgs, ... }:
      let
        cmd = "${lib.getExe pkgs.python3} ${inputs.reaper-mcp}/reaper_mcp/server.py";
      in
      {
        home.activation.reaperMcp = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          (
          export PATH="$HOME/.local/bin:/etc/profiles/per-user/$USER/bin:$HOME/.nix-profile/bin:${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.gnugrep
            ]
          }:$PATH"
          command -v claude >/dev/null 2>&1 || exit 0
          if ! claude mcp get reaper 2>/dev/null | grep -qF '${cmd}'; then
            claude mcp remove --scope user reaper >/dev/null 2>&1 || true
            run claude mcp add --scope user reaper -- ${cmd} \
              || warnEcho "reaper-mcp: could not register the REAPER MCP server with Claude Code"
          fi
          )
        '';
      };
  };
}
