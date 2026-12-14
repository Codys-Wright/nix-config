# ua_apollo: open-apollo's kernel driver for Thunderbolt Apollos (PCI
# 1a00:0002). Built against the host's kernel; called through
# config.boot.kernelPackages.callPackage so `kernel` is the running one.
{
  lib,
  stdenv,
  kernel,
  kernelModuleMakeFlags,
  src,
  version,
}:
stdenv.mkDerivation {
  pname = "ua-apollo";
  version = "${version}-${kernel.version}";
  inherit src;
  sourceRoot = "${src.name}/driver";

  # Our own, until upstream has them.
  patches = [
    ./twin-x-gen1-input-strips.patch
    ./strip-record-delay-off.patch
  ];

  nativeBuildInputs = kernel.moduleBuildDependencies;
  makeFlags = kernelModuleMakeFlags ++ [
    "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
  ];
  buildFlags = [ "all" ];

  # The kernel's modules_install, not a plain copy: nixpkgs' kernel writes
  # the compressed module and its .ko.cer there, and the host's module
  # tree (linux-*-modules) expects both.
  installPhase = ''
    runHook preInstall
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M=$PWD \
      ''${makeFlags[@]} INSTALL_MOD_PATH=$out INSTALL_MOD_DIR=extra DEPMOD=true \
      modules_install
    runHook postInstall
  '';

  meta = {
    description = "open-apollo kernel driver for Universal Audio Apollo Thunderbolt interfaces";
    homepage = "https://github.com/rolotrealanis98/open-apollo";
    license = lib.licenses.gpl2Only;
    platforms = lib.platforms.linux;
  };
}
