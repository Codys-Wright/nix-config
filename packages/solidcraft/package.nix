# SolidCraft — parametric 3D CAD in Rust (tangency-labs/solidcraft), from the
# official prebuilt Linux release (the from-source build is long and upstream
# has no binary cache). Exposed as pkgs.fleet-solidcraft: nixpkgs carries an
# older pkgs.solidcraft. Both binaries link only glibc; the window, GPU and
# portal libraries are dlopen'd, so they go on LD_LIBRARY_PATH, mirroring
# upstream's own flake wrapper. GPU drivers come from /run/opengl-driver.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  wayland,
  libxkbcommon,
  libglvnd,
  vulkan-loader,
  dbus,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
  libxrender,
  libxext,
  libxcb,
  zenity,
}:

let
  runtimeLibs = [
    wayland
    libxkbcommon
    libglvnd
    vulkan-loader
    dbus
    libx11
    libxcursor
    libxi
    libxrandr
    libxrender
    libxext
    libxcb
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "solidcraft";
  version = "0.54.1";

  src = fetchurl {
    url = "https://github.com/tangency-labs/solidcraft/releases/download/v${finalAttrs.version}/solidcraft-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-cdP3rb866XG/uCF9Ns/eZWcI8iHQI9jj4UX3IchIVxE=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [ stdenv.cc.cc.lib ];

  dontConfigure = true;
  dontBuild = true;
  # The 400 MB binary gains nothing from stripping.
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r bin share $out/
    runHook postInstall
  '';

  # File dialogs use the desktop portal and fall back to zenity without one.
  postFixup = ''
    wrapProgram $out/bin/solidcraft \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibs}:/run/opengl-driver/lib" \
      --suffix PATH : "${lib.makeBinPath [ zenity ]}" \
      --set-default XDG_DATA_DIRS /usr/local/share:/usr/share \
      --prefix XDG_DATA_DIRS : "$out/share:/run/opengl-driver/share"
  '';

  meta = {
    description = "Open-source parametric 3D CAD (desktop app + solidcraft-cli MCP server)";
    homepage = "https://github.com/tangency-labs/solidcraft";
    license = with lib.licenses; [
      mit
      asl20
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "solidcraft";
  };
})
