{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
# URW++ base35: the metric-compatible PostScript core fonts (Nimbus Sans,
# Nimbus Roman, URW Gothic, …) as OpenType. nixpkgs only has ghostscript's
# older Type 1 set ("Nimbus Sans L"); uaconsole asks for "Nimbus Sans".
stdenvNoCC.mkDerivation {
  pname = "urw-base35-fonts";
  version = "20200910";

  src = fetchFromGitHub {
    owner = "ArtifexSoftware";
    repo = "urw-base35-fonts";
    rev = "20200910";
    hash = "sha256-YQl5IDtodcbTV3D6vtJi7CwxVtHHl58fG6qCAoSaP4U=";
  };

  installPhase = ''
    runHook preInstall
    install -Dm644 -t $out/share/fonts/opentype fonts/*.otf
    runHook postInstall
  '';

  meta = {
    description = "URW++ base35 fonts (Nimbus Sans, Nimbus Roman, …), OpenType";
    homepage = "https://github.com/ArtifexSoftware/urw-base35-fonts";
    license = lib.licenses.agpl3Only; # with the font exception, see LICENSE
    platforms = lib.platforms.all;
  };
}
