# Libraries that Hermes's prebuilt cua-driver and Chromium link but its flake
# does not supply (it only gives them libstdc++). From Hermes's own nixpkgs, so
# they match the glibc its binaries run on.
{ inputs, pkgs }:
let
  hermesPkgs = inputs.hermes-agent.inputs.nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system};
in
{
  cuaDriver = with hermesPkgs; [
    stdenv.cc.cc.lib
    libx11
    libxi
    libxkbcommon
    libxtst
  ];
  chromium = with hermesPkgs; [
    alsa-lib
    at-spi2-atk
    cairo
    cups
    dbus
    expat
    glib
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    pango
    stdenv.cc.cc.lib
    systemd
  ];
}
