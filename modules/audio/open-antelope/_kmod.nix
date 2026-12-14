# snd_galaxy: open-antelope's kernel driver for the Antelope Galaxy 32 over
# Thunderbolt (PCI 1d4b:a2d0): ALSA card "Galaxy32" (64x64) and /dev/galaxyN
# for the Manager Server. Built against the host's kernel; called through
# config.boot.kernelPackages.callPackage.
{
  lib,
  stdenv,
  kernel,
  kernelModuleMakeFlags,
  src,
}:
stdenv.mkDerivation {
  pname = "snd-galaxy";
  version = "0-unstable-${builtins.substring 0 7 src.rev}-${kernel.version}";
  inherit src;
  sourceRoot = "${src.name}/driver";

  nativeBuildInputs = kernel.moduleBuildDependencies;
  makeFlags = kernelModuleMakeFlags ++ [
    "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
  ];
  buildFlags = [ "all" ];

  # modules_install so nixpkgs' kernel writes the .ko.xz + .ko.cer pair the
  # host's module tree expects. galaxy_probe (the first-contact module) binds
  # the same PCI id, so only snd_galaxy is installed.
  installPhase = ''
    runHook preInstall
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$PWD \
      ''${makeFlags[@]} INSTALL_MOD_PATH=$out INSTALL_MOD_DIR=extra DEPMOD=true \
      modules_install
    rm -f $out/lib/modules/*/extra/galaxy_probe.ko*
    runHook postInstall
  '';

  meta = {
    description = "open-antelope kernel driver for the Antelope Galaxy 32 (Thunderbolt)";
    homepage = "https://github.com/Codys-Wright/open-antelope";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.linux;
  };
}
