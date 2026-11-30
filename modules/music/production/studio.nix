# Studio (FastTrackStudios/studio) through its own flake's Home Manager
# module (inputs.studio.homeManagerModules.default): the `studio` command
# and desktop entry, kept running in the desktop session, and its MCP for
# Claude Code.
#
#   - `programs.studio.service`: `studio.service` in the graphical session,
#     Studio always there for an agent. Studio starts itself again after a
#     sign-in or an org switch (a new copy, then it exits); the module's
#     service waits it out. A crash starts it again; quitting it from its
#     window stops it (`systemctl --user start studio` brings it back).
#   - `programs.studio.package`: the release's AppImage (packages/studio-release)
#     until a release ships the flake's own package to Cachix; then this
#     flake's input, and `autoUpdate` on (it follows each new release
#     between rebuilds, `studio-update`).
#   - The Drive node Studio uses is its own choice (`first_run`): on
#     THEBATTLESHIP the node on this computer, which is production's.
#   - `studio mcp` (Studio's `studio-mcp`, on stdio) is registered with
#     Claude Code at user scope as `studio`: it finds the running Studio by
#     its control socket. ~/.claude.json is Claude's own state file, so the
#     entry goes in through the CLI (as fleet-t3.nix does), and is replaced
#     when its command changed.
{ inputs, lib, ... }:
{
  flake-file.inputs.studio.url = lib.mkDefault "github:FastTrackStudios/studio";

  fleet.music._.production._.studio = {
    description = "Studio from its flake's Home Manager module, as a user service in the desktop session, with its MCP for Claude Code";

    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        exe = "${config.home.profileDirectory}/bin/studio";
      in
      {
        imports = [ inputs.studio.homeManagerModules.default ];

        # Studio's package is x86_64 Linux's (the Macs get the .dmg).
        config = lib.mkIf (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
          programs.studio = {
            enable = true;
            package = pkgs.studio-release;
            service.enable = true;
          };

          home.activation.studioMcp = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
            (
            export PATH="$HOME/.local/bin:/etc/profiles/per-user/$USER/bin:$HOME/.nix-profile/bin:${
              lib.makeBinPath [
                pkgs.coreutils
                pkgs.gnugrep
              ]
            }:$PATH"
            command -v claude >/dev/null 2>&1 || exit 0
            if ! claude mcp get studio 2>/dev/null | grep -qF '${exe} mcp'; then
              claude mcp remove --scope user studio >/dev/null 2>&1 || true
              run claude mcp add --scope user studio -- ${exe} mcp \
                || warnEcho "studio: could not register Studio's MCP server with Claude Code"
            fi
            )
          '';
        };
      };
  };
}
