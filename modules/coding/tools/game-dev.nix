# Game development tools aspect
{
  fleet,
  inputs,
  lib,
  ...
}:
{
  # Blender 5.3 (DLSS in the live Cycles view) landed in nixpkgs after the main pin; take
  # just that package from a dedicated input instead of bumping all of nixpkgs.
  # Drop this input once the main nixpkgs pin has Blender 5.3 or newer.
  flake-file.inputs.nixpkgs-blender.url = lib.mkDefault "github:nixos/nixpkgs/08188e72276848880a783b2a36619fe3766f3173";

  fleet.coding._.tools._.game-dev = {
    description = "Game development tools — Godot engine and Blender (CUDA build on NVIDIA hosts)";

    homeManager =
      {
        pkgs,
        lib,
        osConfig ? { },
        ...
      }:
      let
        # pkgsCuda.blender ships Cycles CUDA/OptiX kernels; the stock build has none for
        # RTX 40xx (sm_89) and fails to JIT them. It is prebuilt on cache.nixos-cuda.org,
        # which <fleet.hardware/cuda> adds as a substituter, so it is never built locally.
        # osConfig: the NixOS host's config (absent on darwin/standalone homes).
        nvidia = lib.elem "nvidia" (osConfig.services.xserver.videoDrivers or [ ]);
        pkgsBlender = import inputs.nixpkgs-blender {
          system = pkgs.stdenv.hostPlatform.system;
          config.allowUnfree = true;
        };
        # NixOS patches the driver's DLSS library, so NVIDIA's own signature check on it fails
        # and Blender reports DLSS as unsupported. Skip that check, for Blender only.
        blenderDlss = pkgs.symlinkJoin {
          name = "blender-dlss-${pkgsBlender.pkgsCuda.blender.version}";
          paths = [ pkgsBlender.pkgsCuda.blender ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            wrapProgram $out/bin/blender --set-default __NV_SIGNED_LOAD_CHECK none
          '';
        };
        blender = if nvidia then blenderDlss else pkgs.blender;
      in
      {
        home.packages = [
          pkgs.godot_4
          blender
        ];
      };
  };
}
