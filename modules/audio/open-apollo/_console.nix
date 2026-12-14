# uaconsole: open-apollo's native rebuild of UA's Console mixer (console-rs),
# talking to the mixer daemon on TCP 4710 (+100 per further Apollo).
#
# UA's Console art is not in this package: uaconsole reads it at run time
# from ~/.local/share/open-apollo/console-resources (or $CONSOLE_RESOURCES),
# copied from your own UAD Console install (a Mac's
# "UAD Console.app/Contents/Resources").
#
# wgpu/winit load Vulkan, EGL, Wayland, xkbcommon and X11 with dlopen, so
# the wrapper puts them on LD_LIBRARY_PATH.
{
  lib,
  rustPlatform,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  vulkan-loader,
  libGL,
  libxkbcommon,
  wayland,
  libX11,
  libXcursor,
  libXi,
  libXrandr,
  libxcb,
  src,
  version,
}:
rustPlatform.buildRustPackage {
  pname = "uaconsole";
  inherit version src;
  sourceRoot = "${src.name}/console-rs";

  cargoHash = "sha256-q43es/dijeykUTQghlj0iQojQdXFBnJM7YLW9OOuri8=";
  cargoBuildFlags = [
    "-p"
    "uaconsole"
  ];
  doCheck = false;

  nativeBuildInputs = [
    makeWrapper
    copyDesktopItems
  ];

  postInstall = ''
    wrapProgram $out/bin/uaconsole \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          vulkan-loader
          libGL
          libxkbcommon
          wayland
          libX11
          libXcursor
          libXi
          libXrandr
          libxcb
        ]
      }
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "uaconsole";
      desktopName = "Open Apollo Console";
      comment = "Mixer console for Universal Audio Apollo interfaces (open-apollo)";
      exec = "uaconsole --writes";
      icon = "audio-card";
      categories = [
        "Audio"
        "AudioVideo"
        "Mixer"
      ];
    })
  ];

  meta = {
    description = "Native Linux mixer console for UA Apollo interfaces (open-apollo)";
    homepage = "https://github.com/rolotrealanis98/open-apollo";
    license = lib.licenses.gpl2Only;
    mainProgram = "uaconsole";
    platforms = lib.platforms.linux;
  };
}
