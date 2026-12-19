{
  description = "NixOS Homelab Media Workloads";
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
    kube-generators.url = "github:farcaller/nix-kube-generators";
    docs = {
      url = "github:andsens/nix-docs";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    setup-secrets = {
      url = "github:andsens/nixos-setup-secrets";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    homelab-shared = {
      url = "github:nixos-homelab/shared";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
    };
    homelab-storage = {
      url = "github:nixos-homelab/storage";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.docs.follows = "docs";
    };
    homelab-networking = {
      url = "github:nixos-homelab/networking";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.docs.follows = "docs";
    };
    homelab-monitoring = {
      url = "github:nixos-homelab/monitoring";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-storage.follows = "homelab-storage";
      inputs.docs.follows = "docs";
    };
  };
  outputs =
    {
      systems,
      flake-parts,
      nixpkgs,
      ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } (
      {
        flake-parts-lib,
        self,
        inputs,
        lib,
        ...
      }:
      let
        inherit (flake-parts-lib) importApply;
      in
      {
        systems = import systems;
        flake = {
          lib = {
            importsApply = map (path: importApply path { inherit self inputs; });
            integration = import ./nix/lib/integration.nix { inherit lib inputs; };
          };
          nixosModules = {
            arrs = importApply ./nix/modules/arrs { inherit self inputs; };
            download-clients = importApply ./nix/modules/download-clients { inherit self inputs; };
            flaresolverr = importApply ./nix/modules/flaresolverr { inherit self inputs; };
            flood = importApply ./nix/modules/flood { inherit self inputs; };
            homepage = importApply ./nix/modules/homepage { inherit self inputs; };
            plex = importApply ./nix/modules/plex { inherit self inputs; };
            prowlarr = importApply ./nix/modules/prowlarr { inherit self inputs; };
            radarr = importApply ./nix/modules/radarr { inherit self inputs; };
            rtorrent = importApply ./nix/modules/rtorrent { inherit self inputs; };
            sabnzbd = importApply ./nix/modules/sabnzbd { inherit self inputs; };
            sonarr = importApply ./nix/modules/sonarr { inherit self inputs; };
          };
        };
        perSystem =
          { pkgs, system, ... }:
          let
            nfs = path: {
              server = "nas.example.org";
              inherit path;
            };
            # Every module of this flake on
            testModules = builtins.attrValues self.nixosModules ++ [
              {
                nixpkgs.config.allowUnfreePredicate =
                  pkg:
                  builtins.elem (inputs.nixpkgs.lib.getName pkg) [
                    "plexmediaserver"
                    "unrar"
                  ];
                homelab = {
                  flaresolverr.enable = true;
                  flood.enable = true;
                  plex = {
                    enable = true;
                    volumes."/mnt/media/movies".nfs = nfs "/mnt/media/movies";
                  };
                  prowlarr.enable = true;
                  radarr = {
                    enable = true;
                    volumes."/mnt/media/movies".nfs = nfs "/mnt/media/movies";
                    rootFolders = [ "/mnt/media/movies" ];
                    mediaManagement.importExtraFiles = true;
                  };
                  rtorrent = {
                    enable = true;
                    downloadsVolume.nfs = nfs "/mnt/torrents";
                  };
                  sabnzbd = {
                    enable = true;
                    downloadsVolume.nfs = nfs "/mnt/usenet";
                  };
                  sonarr = {
                    enable = true;
                    volumes."/mnt/media/tvshows".nfs = nfs "/mnt/media/tvshows";
                    rootFolders = [ "/mnt/media/tvshows" ];
                    naming.renameEpisodes = false;
                  };
                  homepage.enable = true;
                  postgresql.enable = true;
                  # Evaluates the metrics parts of the modules, off with Alloy
                  alloy.enable = true;
                };
              }
            ];
          in
          {
            # One lock node per homelab repo
            checks.flake-lock = inputs.homelab-shared.lib.checks.flakeLock {
              inherit pkgs;
              lockFile = ./flake.lock;
            };
            # Dead Nix code. Pattern names stay: modules take { config, lib, pkgs, ... } whether they use them or not
            checks.deadnix = pkgs.runCommand "deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
              deadnix --fail --no-lambda-pattern-names ${self}
              touch $out
            '';
            # The PromQL of this flake's alert rules through promtool, with Grafana on to have them
            checks.promql = inputs.homelab-monitoring.lib.alerts.check {
              inherit pkgs;
              config =
                (inputs.nixpkgs.lib.nixosSystem {
                  modules =
                    builtins.attrValues inputs.homelab-shared.nixosModules
                    ++ testModules
                    ++ [
                      inputs.homelab-shared.lib.checks.fixture
                      { nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system; }
                      {
                        homelab.alloy.enable = true;
                        homelab.grafana.enable = true;
                      }
                    ];
                }).config;
            };
            checks.manifests = inputs.homelab-shared.lib.checks.manifests {
              inherit pkgs;
              modules = testModules;
            };
            # The parsers of this flake's workloads on their examples, through the pinned Alloy and Loki
            checks.logs = inputs.homelab-monitoring.lib.logs.check {
              inherit pkgs;
              modules = testModules;
            };
            packages = {
              lib-docs = inputs.docs.lib.docs.lib {
                inherit pkgs;
                paths.lib = ./nix/lib;
              };
              options-docs = inputs.docs.lib.docs.options {
                inherit pkgs;
                modules = lib.attrValues self.nixosModules;
                repoPath = toString self;
                repoLinkPrefix = "https://github.com/nixos-homelab/media/blob/main";
                prefixGroups = {
                  arrs = [ "homelab.arrs" ];
                  download-clients = [ "homelab.downloadClients" ];
                  flaresolverr = [ "homelab.flaresolverr" ];
                  flood = [
                    "homelab.flood"
                    "homelab.homepage.integrations.flood"
                  ];
                  plex = [
                    "homelab.plex"
                    "homelab.homepage.integrations.plex"
                  ];
                  prowlarr = [
                    "homelab.prowlarr"
                    "homelab.homepage.integrations.prowlarr"
                  ];
                  radarr = [
                    "homelab.radarr"
                    "homelab.homepage.integrations.radarr"
                  ];
                  rtorrent = [
                    "homelab.rtorrent"
                    "homelab.homepage.integrations.rtorrent"
                  ];
                  sabnzbd = [
                    "homelab.sabnzbd"
                    "homelab.homepage.integrations.sabnzbd"
                  ];
                  sonarr = [
                    "homelab.sonarr"
                    "homelab.homepage.integrations.sonarr"
                  ];
                  homepage = [ "homelab.homepage.sections" ];
                };
              };
              manual-docs = inputs.docs.lib.mkdocs.manual {
                inherit pkgs;
                rootDoc = ./README.md;
              };
            };
          };
      }
    );
}
