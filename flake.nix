{
  description = "My NixOS configuration";

  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # You can access packages and modules from different nixpkgs revs
    # at the same time. Here's an working example:
    nixpkgs-master.url = "github:nixos/nixpkgs/master";
    # Also see the 'master-packages' overlay at 'overlays/default.nix'.
    # qemu antidetection patch only works for 8.2.X, which is included here
    nixpkgs-24-05.url = "github:nixos/nixpkgs/nixos-24.05";
    # TEMP(flake-update): t3code 0.1.16 from NixOS/nixpkgs#589125, until
    # nixpkgs has 0.1.17 or later. Then delete this input and its use in
    # nixos/dellserver/agent.nix (t3codePinned, t3codeNewest, the 0.1.17
    # override).
    nixpkgs-t3code.url = "github:nixos/nixpkgs/4c57be71daa852a5834c06c25f056ea680aa8556";

    # Home manager
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };

    # for secfix
    kolide-launcher = {
      # url = "github:/kolide/nix-agent/main";
      url = "github:evelynandrist/secfix-agent/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # TODO: Add any other flake you might need
    # hardware.url = "github:nixos/nixos-hardware";

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    # WaveFox = { url = "github:QNetITQ/WaveFox?dir=chrome"; flake = false; };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs = {
	# IMPORTANT: To ensure compatibility with the latest Firefox version, use nixpkgs-unstable.
	nixpkgs.follows = "nixpkgs";
	home-manager.follows = "home-manager";
      };
    };

    nixvim = {
        url = "github:nix-community/nixvim";
        # If using a stable channel you can use `url = "github:nix-community/nixvim/nixos-<version>"`
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    fzf-tab = {
      url = "github:Aloxaf/fzf-tab";
      flake = false;
    };

    sops-nix.url = "github:Mic92/sops-nix";

    impermanence.url = "github:nix-community/impermanence";

    kmonad.url = "github:kmonad/kmonad?dir=nix";
    kmonad.inputs.nixpkgs.follows = "nixpkgs";

    simple-nixos-mailserver.url = "gitlab:simple-nixos-mailserver/nixos-mailserver/main";

    nix-minecraft.url = "github:Infinidoge/nix-minecraft";
  };

  outputs = {
    self,
    nixpkgs,
    home-manager,
    ...
  } @ inputs: let
    inherit (self) outputs;
    # Supported systems for your flake packages, shell, etc.
    systems = [
      "aarch64-linux"
      "i686-linux"
      "x86_64-linux"
      "aarch64-darwin"
      "x86_64-darwin"
    ];
    # This is a function that generates an attribute by calling a function you
    # pass to it, with each system as an argument
    forAllSystems = nixpkgs.lib.genAttrs systems;
  in {
    # Your custom packages
    # Accessible through 'nix build', 'nix shell', etc
    packages = forAllSystems (system: import ./pkgs nixpkgs.legacyPackages.${system}
      // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
        # nixpad as a VM to work on its look; a package, not a host
        # (nixos/nixpad/rice-vm.nix)
        nixpad-vm = (self.nixosConfigurations.nixpad.extendModules {
          modules = [ ./nixos/nixpad/rice-vm.nix ];
        }).config.system.build.riceVm;
      });
    # Formatter for your nix files, available through 'nix fmt'
    # Other options beside 'alejandra' include 'nixpkgs-fmt'
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);

    # Your custom packages and modifications, exported as overlays
    overlays = import ./overlays {inherit inputs; inherit nixpkgs;};
    # Reusable nixos modules you might want to export
    # These are usually stuff you would upstream into nixpkgs
    nixosModules = import ./modules/nixos;
    # Reusable home-manager modules you might want to export
    # These are usually stuff you would upstream into home-manager
    homeManagerModules = import ./modules/home-manager;

    # NixOS configuration entrypoint
    # Available through 'nixos-rebuild --flake .#your-hostname'
    nixosConfigurations = {
      nixpad = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          # > Our main nixos configuration file <
          ./nixos/nixpad/configuration.nix
        ];
      };
      nixserver = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          ./nixos/nixserver/configuration.nix
        ];
      };
      packardserver = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          # > Our main nixos configuration file <
          ./nixos/packardserver/configuration.nix
        ];
      };
      dellserver = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          ./nixos/dellserver/configuration.nix
        ];
      };
      # the Dell Precision (nixos/precisionserver/configuration.nix)
      precisionserver = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          ./nixos/precisionserver/configuration.nix
        ];
      };
      # the NAS (nixos/cranium/configuration.nix)
      cranium = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          ./nixos/cranium/configuration.nix
        ];
      };
    };

    # nix-darwin configuration entrypoint
    # Available through 'darwin-rebuild switch --flake .#your-hostname'
    darwinConfigurations = {
      nixbook = inputs.nix-darwin.lib.darwinSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          ./darwin/nixbook/configuration.nix
        ];
      };
    };
  };
}
