# antelope-manager-server: open-antelope's Linux Manager Server for the
# Galaxy 32. It speaks Antelope's Manager Server protocol to control panels
# (admin TCP 2020, control TCP 2021+, multicast announces on UDP 5008) and
# the device protocol on /dev/galaxyN (snd_galaxy).
#
# Read-only unless started with --allow-writes; a deny-list keeps known
# report-engine wedges (0x74 ext2 11 / ext3 0) off the device.
{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
let
  rev = "7a7d6e8f52ffaf0a7d41f7efbecffb83d72f6f1e";
in
rustPlatform.buildRustPackage {
  pname = "antelope-manager-server";
  version = "0-unstable-2026-12-14";

  # The manager-server branch (until it merges to main).
  src = fetchFromGitHub {
    owner = "Codys-Wright";
    repo = "open-antelope";
    inherit rev;
    hash = "sha256-0qm3DU8FymP30NwV0rZAkaAspYpCf+7vWBYkpVDgduw=";
  };

  cargoHash = "sha256-/Ds/tUM5jT5gpEJfWTYDes9Tv0/pgj21KVX2t/3+jZc=";
  cargoBuildFlags = [
    "-p"
    "antelope-manager-server"
    "--bin"
    "antelope-manager-server"
  ];
  cargoTestFlags = [
    "-p"
    "antelope-manager-server"
  ];

  meta = {
    description = "Linux Manager Server for the Antelope Galaxy 32 (open-antelope)";
    homepage = "https://github.com/Codys-Wright/open-antelope";
    license = lib.licenses.gpl2Plus;
    mainProgram = "antelope-manager-server";
    platforms = lib.platforms.linux;
  };
}
