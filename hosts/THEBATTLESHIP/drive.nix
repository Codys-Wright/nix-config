# Drive on THEBATTLESHIP: the production server (drive.fasttrackstudio.app,
# through the VPS's Caddy), cody's mount at ~/Drive and the tray app, from
# Drive's own home-manager module (services.drive, docs/nix.md in
# FastTrackStudios/drive).
#
# The flake input pins the module and the fallback packages; the versions
# that actually run come from drive-update, which installs every published
# Drive release from the binary cache within 15 minutes and rolls back if
# the services aren't healthy (`drive-update status`, `journalctl --user
# -u drive-update`). Pin with `services.drive.version = "vYY.M.N"`.
#
# The server keeps its data where it always was: `data/` in the Drive
# checkout on the Development drive (about 90 GB), and the web apps it serves
# are still those checkouts' dx builds. The mount keeps ~/.local/share/drive-agent.
#
# Dev builds never touch these: they run isolated (drive's scripts/dev.sh,
# their own --dir and port).
{ inputs, ... }:
let
  checkout = "/run/media/Development/fasttrackstudio";
  # Its spans, and the browser's it relays (/studio/api/otlp/v1/traces), to
  # this host's collector (cody-telemetry.nix: otelcol on :4318 into
  # OpenObserve on :5080), so a slow load can be read after the fact.
  otel.OTEL_EXPORTER_OTLP_ENDPOINT = "http://127.0.0.1:4318";
in
{
  den.aspects."cody@THEBATTLESHIP".homeManager = {
    imports = [ inputs.drive.homeManagerModules.default ];

    services.drive = {
      enable = true;

      # drive mount ~/Drive (unit drive-mount; was `drive`).
      mount.enable = true;
      mount.environment = otel;

      # drive-app --background in the tray (unit drive-desktop).
      desktop.enable = true;

      # drive-node (unit drive-server; was `drive-node`).
      server = {
        enable = true;
        listen = "127.0.0.1:8096";
        workingDirectory = "${checkout}/drive";
        dataDir = "data";
        org = "codywright";
        issuer = "https://auth.fasttrackstudio.app";
        environment = otel;
      };

      web = {
        enable = true;
        apps = {
          "/" = "target/dx/drive-app/release/web/public";
          "/studio" = "${checkout}/studio/target/dx/studio-app/debug/web/public";
          "/season" = "${checkout}/season/target/dx/season/release/web/public";
          "/frame" = "${checkout}/frame-app/target/dx/frame-app/release/web/public";
        };
      };

      # Every published release, switched as soon as it is fetched.
      autoUpdate.restart = "immediate";
    };
  };
}
