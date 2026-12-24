{
  description = "System flake";

  inputs = {
    nixpkgsUnstable.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    rose-pine-hyprcursor = {
      url = "github:ndom91/rose-pine-hyprcursor";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Fixes the "Open with" menu not being populated/ Dolphin forgetting file associations with applications
    dolphin-overlay.url = "github:MattiDragon/dolphin-overlay";

    wayscriber = {
      url = "github:devmobasa/wayscriber";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # AGS status bar (alternative to ironbar). AGS/astal were removed from
    # nixpkgs in 2026, so they come from the upstream flakes. The bar is
    # managed by config/hypr/barctl.sh (SUPER+SHIFT+B toggles at runtime).
    ags = {
      url = "github:aylur/ags";
      inputs.nixpkgs.follows = "nixpkgsUnstable";
      inputs.astal.follows = "astal";
    };
    astal = {
      url = "github:aylur/astal";
      inputs.nixpkgs.follows = "nixpkgsUnstable";
    };

    hunk = {
      url = "github:modem-dev/hunk";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    nixpkgsUnstable,
    dolphin-overlay,
    ...
  } @ inputs: let
    system = "x86_64-linux";
  in {
    nixosConfigurations.dm01 = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {
        inherit nixpkgsUnstable;
        inherit inputs;
      };
      modules = [
        {
          system.configurationRevision = self.rev or self.dirtyRev or null;
          nixpkgs.overlays = [
            dolphin-overlay.overlays.default
          ];
        }

        ./hosts/dm01/configuration.nix

        ({config, ...}: {
          _module.args.pkgsUnstable = import nixpkgsUnstable {
            inherit system;
            config = {
              allowUnfreePredicate = pkg:
                builtins.elem (nixpkgs.lib.getName pkg) config.myc.unfreePackages;
              allowUnfree = config.myc.allowUnfree;
            };
          };
        })
      ];
    };

    nixosConfigurations.m02 = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {
        inherit nixpkgsUnstable;
        inherit inputs;
      };
      modules = [
        {
          system.configurationRevision = self.rev or self.dirtyRev or null;
          nixpkgs.overlays = [
            dolphin-overlay.overlays.default
          ];
        }

        ./hosts/m02/configuration.nix

        ({config, ...}: {
          _module.args.pkgsUnstable = import nixpkgsUnstable {
            inherit system;
            config = {
              allowUnfreePredicate = pkg:
                builtins.elem (nixpkgs.lib.getName pkg) config.myc.unfreePackages;
              allowUnfree = config.myc.allowUnfree;
            };
          };
        })
      ];
    };
  };
}
