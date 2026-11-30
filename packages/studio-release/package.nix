# Studio (FastTrackStudios/studio) for Linux, from a release's own
# AppImage: the build the release signs off on, not a second build from
# source (the monorepo takes most of an hour to build). Installing compiles
# nothing.
#
# The AppImage is unpacked and its programs patched for NixOS (no
# bubblewrap sandbox): Studio starts itself again after a sign-in or an
# org switch by starting a new copy and exiting, which a sandbox whose
# first process exits would take down with it. The programs keep the
# libraries the release bundled (usr/lib) and get the ones they open at
# run time (Vulkan, Wayland, X11, PipeWire) from `bin/studio`, which does
# what the AppImage's AppRun does. `studio mcp …` runs Studio's MCP for an
# agent (`studio-mcp`, in releases that ship it).
#
# The version and hash live in source.json; ./update.sh rewrites it from a
# release's SHA256SUMS, so a bump downloads nothing but that file.
{
  lib,
  stdenv,
  fetchurl,
  appimageTools,
  autoPatchelfHook,
  alsa-lib,
  fontconfig,
  freetype,
  libGL,
  libxkbcommon,
  pipewire,
  vulkan-loader,
  wayland,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
}:

let
  source = lib.importJSON ./source.json;
  inherit (source) version;
  pname = "studio";
  src = fetchurl {
    url = "https://github.com/FastTrackStudios/studio/releases/download/${source.tag}/Studio-${version}-linux-x86_64.AppImage";
    hash = source.hash;
  };
  contents = appimageTools.extract { inherit pname version src; };
  # Opened at run time (dlopen), not linked: the renderer's and the audio's.
  runtime = [
    alsa-lib
    libGL
    libxkbcommon
    pipewire
    vulkan-loader
    wayland
    libx11
    libxcursor
    libxi
    libxrandr
  ];
in
stdenv.mkDerivation {
  inherit pname version;
  src = contents;

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    alsa-lib
    fontconfig
    freetype
    pipewire
    stdenv.cc.cc.lib
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    app=$out/libexec/studio
    mkdir -p $app $out/bin
    cp -r usr $app/
    chmod -R u+w $app
    # The release's own bundled copies of what the system has: autoPatchelf
    # links the programs against these first (RUNPATH $ORIGIN/../lib).
    addAutoPatchelfSearchPath $app/usr/lib

    cat >$out/bin/studio <<EOF
    #!${stdenv.shell}
    # The AppImage's AppRun, for NixOS: the Vulkan loader's drivers through
    # XDG_DATA_DIRS, and the libraries Studio opens at run time.
    export XDG_DATA_DIRS="\''${XDG_DATA_DIRS:+\$XDG_DATA_DIRS:}/run/opengl-driver/share:/usr/local/share:/usr/share"
    export LD_LIBRARY_PATH="/run/opengl-driver/lib:${lib.makeLibraryPath runtime}\''${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
    if [ "\''${1:-}" = mcp ]; then
        shift
        if [ ! -x $app/usr/bin/studio-mcp ]; then
            echo "studio ${version} ships no studio-mcp (a later release does)" >&2
            exit 1
        fi
        exec $app/usr/bin/studio-mcp "\$@"
    fi
    exec $app/usr/bin/studio "\$@"
    EOF
    chmod +x $out/bin/studio

    install -Dm444 app.fasttrackstudio.studio.desktop $out/share/applications/app.fasttrackstudio.studio.desktop
    substituteInPlace $out/share/applications/app.fasttrackstudio.studio.desktop \
      --replace-fail "Exec=studio" "Exec=$out/bin/studio"
    install -Dm444 app.fasttrackstudio.studio.png $out/share/icons/hicolor/256x256/apps/app.fasttrackstudio.studio.png
    runHook postInstall
  '';

  meta = {
    description = "Studio: sets, charts, lighting and the DAW, from the release's AppImage";
    homepage = "https://github.com/FastTrackStudios/studio";
    platforms = [ "x86_64-linux" ];
    mainProgram = "studio";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
