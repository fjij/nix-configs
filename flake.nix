{
  description = "My NixOS Configs!";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    systems.url = "github:nix-systems/default";

    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    nix-darwin.url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";

    nixvim.url = "github:nix-community/nixvim/nixos-26.05";
    nixvim.inputs.nixpkgs.follows = "nixpkgs";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    homebrew-bundle.url = "github:homebrew/homebrew-bundle";
    homebrew-bundle.flake = false;

    homebrew-core.url = "github:homebrew/homebrew-core";
    homebrew-core.flake = false;

    homebrew-cask.url = "github:homebrew/homebrew-cask";
    homebrew-cask.flake = false;

    koekeishiya-formulae.url = "github:koekeishiya/homebrew-formulae";
    koekeishiya-formulae.flake = false;

    keith-formulae.url = "github:keith/homebrew-formulae";
    keith-formulae.flake = false;
  };

  outputs =
    {
      self,
      systems,
      nixpkgs,
      nix-darwin,
      home-manager,
      treefmt-nix,
      ...
    }@inputs:
    let
      extraSpecialArgs = {
        inherit inputs;
        outputs = self;
      };
      specialArgs = {
        inherit inputs;
        inherit extraSpecialArgs;
        outputs = self;
      };
      eachSystem = f: nixpkgs.lib.genAttrs (import systems) (system: f nixpkgs.legacyPackages.${system});
      eachSystemUnfree =
        f:
        nixpkgs.lib.genAttrs (import systems) (
          system:
          f (
            import nixpkgs {
              inherit system;
              config.allowUnfree = true;
            }
          )
        );
      treefmtEval = eachSystem (pkgs: treefmt-nix.lib.evalModule pkgs ./treefmt.nix);
      # Dev workstation: the home-manager config, and an image of it (images/workstation.nix)
      workstationHome =
        system:
        home-manager.lib.homeManagerConfiguration {
          inherit extraSpecialArgs;
          pkgs = nixpkgs.legacyPackages.${system};
          modules = [ ./home-manager-configs/workstation.nix ];
        };
      workstationImages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: {
        workstation-image = import ./images/workstation.nix {
          pkgs = nixpkgs.legacyPackages.${system};
          home = workstationHome system;
        };
      });
      scripts = eachSystemUnfree (
        pkgs:
        import ./scripts {
          inherit pkgs;
          lib = pkgs.lib;
        }
      );
    in
    {
      nixosConfigurations = {
        "emoji" = nixpkgs.lib.nixosSystem {
          inherit specialArgs;
          system = "x86_64-linux";
          modules = [ ./nixos-configs/emoji.nix ];
        };

        # Digital Ocean Base Image
        # Build Target: '.#nixosConfigurations.digital-ocean-image.config.system.build.digitalOceanImage'
        "digital-ocean-image" = nixpkgs.lib.nixosSystem {
          inherit specialArgs;
          system = "x86_64-linux";
          modules = [ ./nixos-configs/digital-ocean-image.nix ];
        };

        # Graphical Installer
        # Build Target: '.#nixosConfigurations.graphical-installer.config.system.build.isoImage'
        "graphical-installer" = nixpkgs.lib.nixosSystem {
          inherit specialArgs;
          system = "x86_64-linux";
          modules = [ ./nixos-configs/graphical-installer.nix ];
        };

        "gateway" = nixpkgs.lib.nixosSystem {
          inherit specialArgs;
          system = "x86_64-linux";
          modules = [ ./nixos-configs/gateway.nix ];
        };

        "nas" = nixpkgs.lib.nixosSystem {
          inherit specialArgs;
          system = "x86_64-linux";
          modules = [ ./nixos-configs/nas.nix ];
        };

        "beelink" = nixpkgs.lib.nixosSystem {
          inherit specialArgs;
          system = "aarch64-linux";
          modules = [ ./nixos-configs/beelink.nix ];
        };

        "ceelink" = nixpkgs.lib.nixosSystem {
          inherit specialArgs;
          system = "aarch64-linux";
          modules = [ ./nixos-configs/ceelink.nix ];
        };
      };

      darwinConfigurations = {
        "Wills-MacBook-Air" = nix-darwin.lib.darwinSystem {
          inherit specialArgs;
          modules = [ ./darwin-configs/wills-macbook-air.nix ];
        };
      };

      homeConfigurations = {
        "work" = home-manager.lib.homeManagerConfiguration {
          inherit extraSpecialArgs;
          pkgs = nixpkgs.legacyPackages."x86_64-linux";
          modules = [ ./home-manager-configs/work.nix ];
        };

        "work-dstack" = home-manager.lib.homeManagerConfiguration {
          inherit extraSpecialArgs;
          pkgs = nixpkgs.legacyPackages."x86_64-linux";
          modules = [ ./home-manager-configs/work-dstack.nix ];
        };

        "work-laptop" = home-manager.lib.homeManagerConfiguration {
          inherit extraSpecialArgs;
          pkgs = nixpkgs.legacyPackages."aarch64-darwin";
          modules = [ ./home-manager-configs/work-laptop.nix ];
        };

        "workstation" = workstationHome "x86_64-linux";
      };

      # for `nix fmt`
      formatter = eachSystem (pkgs: treefmtEval.${pkgs.system}.config.build.wrapper);

      # for `nix flake check`
      checks = eachSystem (pkgs: {
        formatting = treefmtEval.${pkgs.system}.config.build.check self;
      });

      # scripts, and the workstation image
      # Build Target: '.#packages.x86_64-linux.workstation-image'
      packages = nixpkgs.lib.recursiveUpdate scripts workstationImages;
    };
}
