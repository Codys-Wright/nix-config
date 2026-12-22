# A Mac that the starcommand Hermes can run sessions on: its per-machine
# profile (terminal.backend ssh) logs in here over SSH as `user`, so this turns
# on Remote Login, authorizes the starcommand agent key for that user, and puts
# what Hermes's ssh backend and tools expect on PATH. GNU tar comes first:
# Hermes unpacks files remotely with `tar --no-overwrite-dir`, a GNU option.
# Hermes Desktop (connects to the starcommand gateway) and cua-driver (computer
# use) come from the hermes-agent flake. THEBATTLESHIP (NixOS) uses
# fleet.system._.agent-user instead.
{
  inputs,
  ssh-keys,
  ...
}:
{
  fleet.coding._.cli._.hermes-node.__functor =
    _self:
    {
      # The macOS account Hermes logs in as (the one at the desktop, so
      # computer use reaches the real session).
      user,
      # Hermes Desktop: 2.4 GB in the store and again in /Applications.
      desktop ? true,
      ...
    }:
    {
      name = "hermes-node(${user})";
      description = "Run starcommand Hermes sessions on this Mac over SSH as ${user} (Remote Login, agent key, tool kit, Hermes Desktop)";
      darwin =
        { pkgs, ... }:
        let
          hermes = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system};
          # The official signed app, linked into /Applications/Nix Apps. Not the
          # flake's `desktop`: that is only a command, and it can't be built on a
          # Mac (its pnpm-deps hash is the Linux one, 1.0.8). To update: version
          # and sha512 from
          # https://hermes-assets.nousresearch.com/releases/darwin/stable/stable-mac.yml
          desktopApp = pkgs.stdenvNoCC.mkDerivation rec {
            pname = "hermes-desktop-app";
            version = "1.0.8";
            src = pkgs.fetchurl {
              url = "https://hermes-assets.nousresearch.com/releases/tag/rc.1-v${version}/HermesBundled-${version}-mac-arm64.zip";
              hash = "sha512-9cvkLalr0LnFQlaxwxwjaQCIhxx+hlxXZTyDewPb8qUFzV9lTZUEip+Ss77aUyt5LeXkOPudT5NWwbtZC7gRQQ==";
            };
            nativeBuildInputs = [ pkgs.unzip ];
            sourceRoot = ".";
            dontFixup = true; # keep the signature
            installPhase = "mkdir -p $out/Applications && cp -R *.app $out/Applications/";
          };
        in
        {
          services.openssh.enable = true;
          # Every Hermes session to this Mac shares one SSH connection
          # (ControlMaster); the default MaxSessions 10 caps running commands.
          services.openssh.extraConfig = "MaxSessions 64";
          users.users.${user}.openssh.authorizedKeys.keys = [ ssh-keys.fleet.starcommandAgent ];
          environment.systemPackages = [
            pkgs.gnutar
            pkgs.git
            pkgs.python3
            pkgs.nodejs
            pkgs.ripgrep
            pkgs.fd
            pkgs.jq
            pkgs.ffmpeg
            pkgs.gh
            pkgs.uv
            hermes.pm-cua-driver
          ]
          ++ pkgs.lib.optional desktop desktopApp;
        };
    };
}
