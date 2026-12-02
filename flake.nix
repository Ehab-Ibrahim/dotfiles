{
  description = "Your new nix config";

  inputs = {
    # Nixpkgs: unstable for desktops and standalone home-manager
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # Nixpkgs: stable for horus' system (services, kernel, etc.)
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.11";

    # Home manager; horus uses the system's (stable) pkgs via useGlobalPkgs
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Declarative disk partitioning (horus only)
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs-stable";

    # Nix GL
    nixgl.url = "github:nix-community/nixGL";
    nixgl.inputs.nixpkgs.follows = "nixpkgs";

    # AI agents; no `follows`, so its binary cache hits
    llm-agents.url = "github:numtide/llm-agents.nix";

    # Secrets management (horus only)
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs-stable";
  };

  outputs = {
    self,
    nixpkgs,
    nixpkgs-stable,
    home-manager,
    ...
  } @ inputs: let
    inherit (self) outputs;
    # Helper function to make a home-manager config
    mkHome = {
      host,
      system ? "x86_64-linux",
      username ? "eibrahim",
      use-nixgl ? true,
    }: let
      vars = {inherit system username use-nixgl;};
    in
      home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.${system};
        extraSpecialArgs = {inherit inputs outputs vars;};
        modules = [
          ./hosts/${host}/home.nix
        ];
      };
  in {
    # NixOS configuration entrypoint
    # Available through 'nixos-rebuild --flake .#your-hostname'
    nixosConfigurations = {
      horus = nixpkgs-stable.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [
          inputs.disko.nixosModules.disko
          inputs.home-manager.nixosModules.home-manager
          inputs.sops-nix.nixosModules.sops
          ./hosts/horus/disko.nix
          ./hosts/horus/configuration.nix
        ];
      };
    };

    # Standalone home-manager configuration entrypoint
    # Available through 'home-manager --flake .#your-username@your-hostname'
    homeConfigurations = {
      "eibrahim@fedora" = mkHome {host = "fedora";};
      "eibrahim@magics-ehab" = mkHome {host = "magics-ehab"; use-nixgl = false;};
    };
  };
}
