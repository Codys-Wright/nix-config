# antelope-panel: Antelope's own galaxy32 control panel, run on Linux.
#
# The panel is a PyInstaller-frozen Python 3.8 + PyQt5 (QtWidgets) app built
# for macOS. None of it is in this package: the launcher unpacks the user's
# own copy of galaxy32.app (from a Mac's
# /Users/Shared/.AntelopeAudio/galaxy32/panels/<version>/) with pyinstxtractor
# into ~/.cache/open-antelope/panel and runs its bytecode on a Linux
# Python 3.8 with Linux PyQt5/numpy/psutil/netifaces. boot.py (ours) is the
# patch layer: macOS paths -> $XDG_DATA_HOME/open-antelope, no CabLib.
#
# Python 3.8 left nixpkgs after 23.11 (and 23.11's numpy needs 3.9), so the
# interpreter and its packages come from nixos-23.05 (`pkgs2305`, imported
# with the crypt.h overlay in open-antelope.nix).
{
  lib,
  writeShellApplication,
  makeDesktopItem,
  symlinkJoin,
  fetchurl,
  coreutils,
  pkgs2305,
  defaultPanel,
  defaultDevice ? "",
}:
let
  python = pkgs2305.python38;

  env = python.withPackages (ps: [
    ps.pyqt5
    ps.numpy
    ps.psutil
    ps.netifaces
    ps.setuptools # pkg_resources
    ps.packaging
    ps.six
    ps.certifi
  ]);

  qtPlugins = symlinkJoin {
    name = "antelope-panel-qt-plugins";
    paths = map (p: "${lib.getBin p}/${pkgs2305.qt5.qtbase.qtPluginPrefix}") [
      pkgs2305.qt5.qtbase
      pkgs2305.qt5.qtwayland
      pkgs2305.qt5.qtsvg
    ];
  };

  extractor = fetchurl {
    url = "https://raw.githubusercontent.com/extremecoders-re/pyinstxtractor/815d31cf26bc71e62f851b2e549452e7b7c9dd98/pyinstxtractor.py";
    hash = "sha256-lOC2ydUVG77vx+dFLpbiSzlsLb/LA0jl8SxMCGX+/lg=";
  };

  script =
    builtins.replaceStrings
      [ "@python@" "@extractor@" "@boot@" "@defaultPanel@" "@defaultDevice@" ]
      [ "${env}/bin/python3.8" "${extractor}" "${./_panel/boot.py}" defaultPanel defaultDevice ]
      (builtins.readFile ./_panel/antelope-panel.sh);

  launcher = writeShellApplication {
    name = "antelope-panel";
    runtimeInputs = [ coreutils ];
    # Qt from the same 23.05 build as PyQt5. X11 (XWayland) by default: the
    # panel drags, places and snaps its own top-level windows with
    # QWidget.move(), which Wayland compositors ignore (OPEN_ANTELOPE_QPA=wayland
    # to try native Wayland anyway).
    text = ''
      export QT_PLUGIN_PATH=${qtPlugins}''${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}
      export QT_QPA_PLATFORM=''${OPEN_ANTELOPE_QPA:-xcb}
    ''
    + script;
  };

  desktopItem = makeDesktopItem {
    name = "antelope-panel";
    desktopName = "Galaxy 32 Control Panel";
    comment = "Antelope's galaxy32 panel on Linux (open-antelope Manager Server)";
    exec = "antelope-panel";
    icon = "audio-card";
    categories = [
      "Audio"
      "AudioVideo"
      "Mixer"
    ];
  };
in
symlinkJoin {
  name = "antelope-panel";
  paths = [
    launcher
    desktopItem
  ];
  passthru = { inherit env python; };
  meta = {
    description = "Run Antelope's galaxy32 control panel on Linux from your own copy";
    mainProgram = "antelope-panel";
    platforms = [ "x86_64-linux" ];
  };
}
