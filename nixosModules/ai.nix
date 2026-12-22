{
  config,
  pkgs,
  pkgsUnstable,
  lib,
  ...
}:
with lib; let
  cfg = config.myc.ai;
in {
  options.myc.ai = {
    enableOllama = lib.mkEnableOption "Enables Ollama";
    enableLLamaCpp = lib.mkEnableOption "Enables Llama.cpp";
    iGPUDisplay = lib.mkEnableOption "Configures the iGPU (in the 9700X) for video output, leaving the dedicated graphics (7900XTX) for compute";
  };

  config = mkMerge [
    (mkIf cfg.enableOllama {
      # Creating a symlink for the ROCm HIP libraries where most applications expect them
      # https://nixos.wiki/wiki/AMD_GPU#HIP
      # systemd.tmpfiles.rules = [
      #   "L+    /opt/rocm/hip   -    -    -     -    ${pkgs.rocmPackages.clr}"
      # ];

      # Enable the native Ollama background service
      services.ollama = {
        enable = true;
        # loadModels = ["gemma4:26b" "gemma4:31b"];

        # Point the service directly to your unstable rocm-enabled package
        package = pkgsUnstable.ollama-rocm;

        # Tell ROCm precisely what GPU architecture family to emulate for Tensile/rocBLAS matrix math
        rocmOverrideGfx = "11.0.0";

        # Ensure the service listens globally so external tools like Zed Agent can reach it
        # environmentVariables = {
        #   OLLAMA_HOST = "0.0.0.0:11434";
        # };
      };
    })

    (mkIf cfg.enableLLamaCpp {
      services.llama-cpp = let
        qwen4-ngram = pkgs.fetchurl {
          url = "https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF/resolve/main/ngram/Qwen4-35B-A3B-ngram-BF16.gguf";
          hash = "sha256-esrFnMG8YNcCuFy5m+6B+ZEqARuR5gUfg2r11F9wrUk=";
        };
        qwen4-multilingual-lora = pkgs.fetchurl {
          url = "https://huggingface.co/LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA/resolve/main/qwen4-35b-a3b-multilingual-fix.gguf";
          hash = "sha256-sSb3s5zpCcqrNLqauetetdadNgu9VvU2cyb0nkiXlVQ=";
        };
      in {
        enable = true;
        # package = pkgs.llama-cpp-vulkan;
        # package = (pkgs.llama-cpp.override { cudaSupport = true; })
        package = pkgsUnstable.llama-cpp-vulkan;

        settings = {
          host = "0.0.0.0";
          port = 9931;

          n-gpu-layers = 99;
          # no-kv-unified = true;
          # parallel = 2;
          models-max = 1;
          # Flash attention is an "algorithm to make training/inference faster" (default 'auto')
          flash-attn = "on";
          # Data type for the KV cache (default 'f16')
          cache-type-k = "q8_0";
          cache-type-v = "q8_0";
          # Physics maximum batch size (buffer during inference; lower to save VRAM) (default '512')
          ubatch-size = 512;
          # Whether to use Jinja templating
          jinja = true;
          no-mmproj = true;
          device = "Vulkan1";
          split-mode = "none";
        };

        # Takes care of downloading if model not present
        settings.models-preset = (pkgs.formats.ini {}).generate "models-preset.ini" {
          "*" = {
            dedup-cache-models = true;
          };

          "Swift-1.5-Qwen3.8-27B" = {
            hf-repo = "ukisai/Swift-1.5-Qwen3.8-27B-GSQ-RCO-GGUF";
            hf-file = "Swift-1.5-Qwen3.8-27B-GSQ-RCO-IQ3_S-mtp.gguf";
            alias = "ukisai/Qwen3.8-27B";

            temp = 1.0;
            top-p = 0.95;
            top-k = 20;
            min-p = 0.0;

            # 262144 / 2 = 131071 (2^17) i.e. 128k token window size per slot, given there are two slots (--parallel 2)
            # ctx-size = 262144;
          };

          "ISTA-DASLab-Qwen4-35B-A3B" = {
            hf-repo = "ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF:IQ3_XXS";
            alias = "ISTA-DASLab/Qwen4";

            ple = "${qwen4-ngram}";
            spec-type = "draft-mtp";
            spec-draft-n-max = 3;

            lora = "${qwen4-multilingual-lora}";

            temp = 1.0;
            top-p = 0.95;
            top-k = 20;
            min-p = 0.0;
          };

          "Gemma-4" = {
            hf-repo = "google/gemma-4-26B-A4B-it-qat-q4_0-gguf";
            # hf-repo = "google/gemma-4-26B-A4B-it-qat-q4_0-gguf:Q4_0";
            hf-file = "gemma-4-26B_q4_0-it.gguf";
            # alias = "google/gemma-4";

            temp = 1.0;
            top-p = 0.95;
            top-k = 64;
            min-p = 0.0;
          };
        };
      };

      environment.systemPackages = [pkgsUnstable.llama-cpp-vulkan];
    })

    (mkIf cfg.iGPUDisplay {
      # These use the vendor and device IDs specific to the AMD 9700X CPU and 7900XTX GPU.
      # They associate these with symlinks to /dev/dri/igpu and /dev/dri/dgpu respectively, giving named anchors to both devices
      services.udev.extraRules = ''
        SUBSYSTEM=="drm", KERNEL=="card[0-9]*", KERNEL!="card[0-9]*-*", SUBSYSTEMS=="pci", ATTRS{vendor}=="0x1002", ATTRS{device}=="0x13c0", SYMLINK+="dri/igpu"
        SUBSYSTEM=="drm", KERNEL=="card[0-9]*", KERNEL!="card[0-9]*-*", SUBSYSTEMS=="pci", ATTRS{vendor}=="0x1002", ATTRS{device}=="0x744c", SYMLINK+="dri/dgpu"
      '';

      environment.systemPackages = [
        (pkgs.writeShellScriptBin "gpu-mode" ''
          f="$HOME/.config/hypr/gpu.lua"
          mkdir -p "$(dirname "$f")"
          case "$1" in
            igpu) echo 'hl.env("AQ_DRM_DEVICES", "/dev/dri/igpu")' > "$f" ;;
            dgpu) echo 'hl.env("AQ_DRM_DEVICES", "/dev/dri/dgpu:/dev/dri/igpu")' > "$f" ;;
            *) echo "usage: gpu-mode igpu|dgpu" >&2; exit 1 ;;
          esac
          echo "Set to $1. Log out and back in to apply."
        '')
      ];
    })

    {
      # Bubblewrap (bwrap) is used by Zed for basic agent sandboxing
      environment.systemPackages = with pkgs; [bubblewrap];
    }
  ];
}
