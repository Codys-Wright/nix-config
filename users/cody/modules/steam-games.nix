# Cody's per-game Steam settings, managed by steam-config-nix
# (<fleet.gaming/steam-config>). Keys are free-form names; `id` is the
# Steam App ID (the number in the store URL).
#
# Steam's launch options field is owned by this file for every app listed
# here — edit this, not Steam's Properties dialog. Proton picks
# (`compatTool`) are Steam's internal tool names; a version-pinned name
# (GE-Proton10-28, proton-cachyos-…) breaks if that build is removed.
{ __findFile, ... }:
{
  cody.steam-games = {
    description = "Cody's per-game Steam launch options and Proton versions";

    includes = [ <fleet.gaming/steam-config> ];

    homeManager = {
      programs.steam.config.apps = {
        "Deadlock" = {
          id = 1422450;
          # Source 2's own Vulkan renderer instead of DX11 through DXVK —
          # the DX11 path came up black after the intro logo about half the
          # time (game running, frames never shown) on KDE/Xwayland.
          args = [ "-vulkan" ];
        };

        "Call of Duty: Black Ops III" = {
          id = 311210;
          compatTool = "proton-cachyos-11.0-20260601-slr-x86_64_v3";
          env = {
            PROTON_LOG = "1";
            ALSA_PLUGIN_DIR = "/usr/lib/x86_64-linux-gnu/alsa-lib";
          };
          dllOverrides = {
            dsound = "n,b";
            winmm = "n,b";
          };
        };

        "Megabonk" = {
          id = 3405340;
          compatTool = "GE-Proton10-28";
          dllOverrides.winhttp = "n,b";
        };

        "Batman: Arkham Knight" = {
          id = 208650;
          env = {
            PROTON_ENABLE_NVAPI = "1";
            PROTON_HIDE_NVIDIA_GPU = "0";
            PROTON_NVIDIA_LIBS = "1";
          };
          args = [ "-nologo" ];
        };

        "Subnautica 2" = {
          id = 1962700;
          compatTool = "proton_experimental";
          dllOverrides.dwmapi = "n,b";
        };

        "Forza Horizon 6" = {
          id = 2483190;
          compatTool = "proton-cachyos-11.0-20260601-slr-x86_64_v3";
          env = {
            PROTON_LOG = "1";
            PROTON_VKD3D_HEAP = "1";
            VKD3D_CONFIG = "enable_experimental_features,descriptor_heap";
          };
        };

        "Stardew Valley" = {
          id = 413150;
          compatTool = "proton_11";
          # Launch through SMAPI instead of the vanilla exe.
          preHook = ''
            for i in "''${!game_command[@]}"; do
              game_command[i]="''${game_command[i]//Stardew Valley.exe/StardewModdingAPI.exe}"
            done
          '';
        };

        "Warframe" = {
          id = 230410;
          compatTool = "GE-Proton10-28";
          env.PROTON_ENABLE_WAYLAND = "1";
          args = [ "--in-process-gpu" ];
        };

        "MECCHA CHAMELEON" = {
          id = 4704690;
          env.PROTON_LOG = "1";
        };

        "Hogwarts Legacy" = {
          id = 990080;
          env = {
            PROTON_LOG = "1";
            PROTON_ENABLE_WAYLAND = "1";
          };
        };

        # Proton pick only — no launch options.
        "PEAK" = {
          id = 3527290;
          compatTool = "proton_9";
        };
        "Dungeon Defenders" = {
          id = 65800;
          compatTool = "proton_11";
        };
        "Rocket League" = {
          id = 252950;
          compatTool = "proton_experimental";
        };
      };
    };
  };
}
