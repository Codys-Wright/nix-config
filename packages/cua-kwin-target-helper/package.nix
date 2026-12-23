# The optional KWin helper of cua-driver (libs/cua-driver/kwin-target-helper in
# trycua/cua): a KWin *effect* plugin that gives the driver trusted window
# identity and, since protocol 2, the input gate that lets raw foreground
# keyboard/pointer input reach one named window or nothing.
#
# It is compiled against KWin's PRIVATE headers (kwin/workspace.h, kwin/input.h,
# kwin/window.h) and links libkwin.so.6, so rebuild it with every KWin or Qt
# bump: upstream says KWin loads only a helper built for its own version, and
# `cua-driver kwin-capture status` then reads "installed but not loaded".
#
# `kwin` selects the headers. The default is stock pkgs.kdePackages.kwin, whose
# -dev output is in cache.nixos.org. THEBATTLESHIP runs Loft's loft-kwin-patched
# (same 6.8.3 plus three patches that touch Options, Window::*.cpp, scripting
# and add one non-virtual Workspace method; none of that is something the helper
# uses). Its -dev output is in no cache, so building against it compiles all of
# KWin. A stock-built helper was loaded into loft-kwin-patched-6.8.3 and ran the
# input gate in a nested session (see the PR). If Loft's patches ever change
# what the helper includes, override `kwin` with the patched package.
{
  lib,
  stdenv,
  fetchgit,
  cmake,
  pkg-config,
  qt6,
  kdePackages,
  libepoxy,
  libdrm,
  libxkbcommon,
  wayland,
  libgbm,
  libGL,
  # The KWin the desktop actually runs. Override with the patched one.
  kwin ? kdePackages.kwin,
  version ? "0.84.1",
  # Source of the tag cua-driver-rs-v${version}; only the helper directory is used.
  helperSrc ? fetchgit {
    url = "https://github.com/trycua/cua";
    rev = "refs/tags/cua-driver-rs-v${version}";
    sparseCheckout = [ "libs/cua-driver/kwin-target-helper" ];
    hash = "sha256-BibibTOB/ozYWDqZgiSHjcVYO3rfy0o4sP7I839/nkQ=";
  },
}:
stdenv.mkDerivation {
  pname = "cua-kwin-target-helper";
  inherit version;
  src = helperSrc;

  sourceRoot = "${helperSrc.name}/libs/cua-driver/kwin-target-helper";

  nativeBuildInputs = [
    cmake
    kdePackages.extra-cmake-modules
    pkg-config
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    kwin
    qt6.qtbase
    qt6.qtdeclarative
    kdePackages.kconfig
    kdePackages.kcoreaddons
    kdePackages.kwindowsystem
    libepoxy
    libdrm
    libxkbcommon
    wayland
    libgbm
    libGL
  ];

  cmakeFlags = [
    (lib.cmakeBool "BUILD_TESTING" false)
  ];

  # The project forces KDE_INSTALL_PLUGINDIR to <libdir>/qt6/plugins, but
  # nixpkgs' Qt (and KWin's QT_PLUGIN_PATH on NixOS) is lib/qt-6/plugins.
  postPatch = ''
    substituteInPlace CMakeLists.txt \
      --replace-fail '/qt6/plugins' '/qt-6/plugins'
  '';

  dontWrapQtApps = true;

  meta = {
    description = "cua-driver's optional KWin helper: trusted window identity and the input gate for foreground input";
    homepage = "https://github.com/trycua/cua/tree/main/libs/cua-driver/kwin-target-helper";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
