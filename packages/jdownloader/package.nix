# JDownloader 2. The jar is the versioned one Flathub pins; it is only a
# bootstrap: JDownloader downloads and updates the rest of itself, so it has to
# run from a writable copy in the user's data directory.
{
  lib,
  stdenv,
  fetchurl,
  writeShellApplication,
  coreutils,
  ffmpeg,
  jdk21,
}:
let
  version = "2025-11-04";
  jar = fetchurl {
    url = "https://installer.jdownloader.org/flatpak/${version}/JDownloader.jar";
    sha256 = "388a1d028e65cbc63933a778ddbc9267c14e7e7858389ce31a10be7308adeb40";
  };
in
writeShellApplication {
  name = "jdownloader";
  runtimeInputs = [
    coreutils
    ffmpeg
    jdk21
  ];
  text = ''
    dir="''${XDG_DATA_HOME:-$HOME/.local/share}/jdownloader"
    if [ ! -e "$dir/JDownloader.jar" ]; then
      mkdir -p "$dir"
      install -m 644 ${jar} "$dir/JDownloader.jar"
    fi
    # Its bundled 7-Zip library (archive extraction) links libstdc++.
    export LD_LIBRARY_PATH="${
      lib.makeLibraryPath [ stdenv.cc.cc.lib ]
    }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    cd "$dir"
    exec java -jar "$dir/JDownloader.jar" "$@"
  '';
  derivationArgs = { inherit version; };
  meta = {
    description = "Download manager for file hosting sites";
    homepage = "https://jdownloader.org/";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryBytecode ];
    platforms = lib.platforms.linux;
    mainProgram = "jdownloader";
  };
}
