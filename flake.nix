{
  description = "Dsoyet NixOS infrastructure";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-aliyun.url = "github:nixos/nixpkgs/nixos-26.05";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs-aliyun";
    };
    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix/d797e27c9d03344ffafabb8552549441517b04df";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tianqin-mcp-src = {
      url = "git+ssh://git@github.com/dsoyet/tianqin-mcp.git?ref=main&rev=3af439d184362b556e0e7b201b6a4c5631dbc47f";
      flake = false;
    };
  };

  outputs = inputs@{ nixpkgs, nixpkgs-aliyun, disko, home-manager, sops-nix, ... }: {
    nixosConfigurations = {
      aliyun = nixpkgs-aliyun.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/aliyun
          sops-nix.nixosModules.sops
          home-manager.nixosModules.default
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.share = import ./hosts/aliyun/home.nix;
            home-manager.backupFileExtension = "backup";
          }
        ];
      };

      ovh = nixpkgs.lib.nixosSystem {
        modules = [
          ./hosts/ovh
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
        ];
      };
    };
  };
}
