{
  description = "NixOS Homelab Media Workloads";
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:denful/import-tree";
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
      inputs.docs.follows = "docs";
    };
    homelab-shared = {
      url = "github:nixos-homelab/shared";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-networking.follows = "homelab-networking";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.docs.follows = "docs";
      inputs.import-tree.follows = "import-tree";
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
      inputs.import-tree.follows = "import-tree";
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
      inputs.import-tree.follows = "import-tree";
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
      inputs.import-tree.follows = "import-tree";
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
        config,
        self,
        inputs,
        lib,
        ...
      }:
      let
        features = lib.attrValues config.homelab.features;
      in
      {
        imports = [
          ./nix/features.nix
          (inputs.import-tree ./nix/modules)
        ];
        systems = import systems;
        flake.lib.integration = import ./nix/lib/integration.nix { inherit lib inputs; };
        perSystem =
          { pkgs, system, ... }:
          let
            nfs = path: {
              server = "nas.example.org";
              inherit path;
            };
            hosts = {
              plex = ./nix/hosts/plex.nix;
              prowlarr = ./nix/hosts/prowlarr.nix;
              radarr = ./nix/hosts/radarr.nix;
              sabnzbd = ./nix/hosts/sabnzbd.nix;
              sonarr = ./nix/hosts/sonarr.nix;
            };
            hostInputs = inputs // {
              homelab-media = self;
            };
            settings.homelab = {
              plex.volumes."/mnt/media/movies".nfs = nfs "/mnt/media/movies";
              radarr = {
                volumes."/mnt/media/movies".nfs = nfs "/mnt/media/movies";
                rootFolders = [ "/mnt/media/movies" ];
                mediaManagement.importExtraFiles = true;
              };
              rtorrent.downloadsVolume.nfs = nfs "/mnt/torrents";
              sabnzbd.downloadsVolume.nfs = nfs "/mnt/usenet";
              sonarr = {
                volumes."/mnt/media/tvshows".nfs = nfs "/mnt/media/tvshows";
                rootFolders = [ "/mnt/media/tvshows" ];
                naming.renameEpisodes = false;
              };
            };
            # Every module of this flake on, as the host files set them up
            workloads = features ++ lib.attrValues hosts ++ [ settings ];
            # The same with Alloy and homepage
            testModules = workloads ++ [
              inputs.homelab-shared.nixosModules.homepage
              inputs.homelab-monitoring.nixosModules.alloy
            ];
          in
          {
            # One lock node per homelab repo
            checks.flake-lock = inputs.homelab-shared.lib.checks.flakeLock {
              inherit pkgs;
              lockFile = ./flake.lock;
            };
            # The follows that flake-edit derives from the lock
            checks.flake-follows = inputs.homelab-shared.lib.checks.flakeFollows {
              inherit pkgs;
              flake = ./flake.nix;
              lockFile = ./flake.lock;
            };
            # Dead Nix code. Pattern names stay: modules take { config, lib, pkgs, ... } whether they use them or not
            checks.deadnix = pkgs.runCommand "deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
              deadnix --fail --no-lambda-pattern-names ${self}
              touch $out
            '';
            checks.formatting = pkgs.runCommand "formatting" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
              find ${self} -name '*.nix' -exec nixfmt --check {} +
              touch $out
            '';
            # The PromQL of this flake's alert rules through promtool
            checks.promql = inputs.homelab-monitoring.lib.alerts.check {
              inherit pkgs;
              inputs = hostInputs;
              modules = [
                inputs.homelab-shared.lib.checks.certManagerFixture
                inputs.homelab-shared.nixosModules.homepage
              ]
              ++ workloads;
            };
            # Each workload feature evaluates with k3s, the host module of shared and its host file of the README, and nothing else
            checks.alone = inputs.homelab-shared.lib.checks.alone {
              inherit pkgs;
              inputs = hostInputs;
              features = lib.getAttrs [
                "flaresolverr"
                "flood"
                "plex"
                "prowlarr"
                "radarr"
                "rtorrent"
                "sabnzbd"
                "sonarr"
              ] self.nixosModules;
              inherit hosts;
              readme = ./README.md;
            };
            checks.manifests = inputs.homelab-shared.lib.checks.manifests {
              inherit pkgs;
              inputs = hostInputs;
              modules = [ inputs.homelab-shared.lib.checks.certManagerFixture ] ++ testModules;
            };
            checks.without-providers = inputs.homelab-monitoring.lib.providers.check {
              inherit pkgs;
              inputs = hostInputs;
              modules = [ inputs.homelab-shared.lib.checks.certManagerFixture ] ++ workloads;
            };
            # The parsers of this flake's workloads on their examples, through the pinned Alloy and Loki
            checks.logs = inputs.homelab-monitoring.lib.logs.check {
              inherit pkgs;
              inputs = hostInputs;
              modules = [ inputs.homelab-shared.lib.checks.certManagerFixture ] ++ testModules;
            };
            # The dashboards of this flake against the JSON schemas of the Grafana Foundation SDK
            checks.dashboards = inputs.homelab-monitoring.lib.grafana.check {
              inherit pkgs;
              inputs = hostInputs;
              modules = [ inputs.homelab-shared.lib.checks.certManagerFixture ] ++ testModules;
            };
            packages = {
              lib-docs = inputs.docs.lib.docs.lib {
                inherit pkgs;
                paths.lib = ./nix/lib;
              };
              options-docs = inputs.docs.lib.docs.options {
                inherit pkgs;
                modules = features;
                repoPath = toString self;
                repoLinkPrefix = "https://github.com/nixos-homelab/media/blob/main";
                prefixGroups = {
                  arrs = [ "homelab.arrs" ];
                  download-clients = [ "homelab.downloadClients" ];
                  flaresolverr = [ "homelab.flaresolverr" ];
                  flood = [ "homelab.flood" ];
                  indexer-proxies = [ "homelab.indexerProxies" ];
                  notification-targets = [ "homelab.notificationTargets" ];
                  plex = [ "homelab.plex" ];
                  prowlarr = [ "homelab.prowlarr" ];
                  radarr = [ "homelab.radarr" ];
                  rtorrent = [ "homelab.rtorrent" ];
                  sabnzbd = [ "homelab.sabnzbd" ];
                  sonarr = [ "homelab.sonarr" ];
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
