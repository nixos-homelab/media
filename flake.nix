{
  description = "NixOS Homelab Media Workloads";
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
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
    };
    homelab-shared = {
      url = "github:nixos-homelab/shared";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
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
            # Every module of this flake on, with the PostgreSQL that Sonarr, Radarr and Prowlarr assert on
            workloads = features ++ [
              inputs.homelab-storage.nixosModules.postgresql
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
                  postgresql.enable = true;
                };
              }
            ];
            # The same with Alloy and homepage on
            testModules = workloads ++ [
              inputs.homelab-shared.nixosModules.homepage
              inputs.homelab-monitoring.nixosModules.alloy
              {
                homelab = {
                  homepage.enable = true;
                  # Evaluates the metrics parts of the modules, off with Alloy
                  alloy.enable = true;
                };
              }
            ];
            # A machine of the cluster with the modules, and the issuers of cert-manager for the certificate of Plex
            machine =
              modules:
              (inputs.nixpkgs.lib.nixosSystem {
                modules = [
                  inputs.homelab-shared.nixosModules.k3s
                  inputs.homelab-shared.lib.checks.fixture
                  inputs.homelab-shared.lib.checks.certManagerFixture
                  { nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system; }
                ]
                ++ modules;
              }).config;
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
              config = machine (
                testModules
                ++ [
                  inputs.homelab-monitoring.nixosModules.grafana
                  { homelab.grafana.enable = true; }
                ]
              );
            };
            checks.manifests = inputs.homelab-shared.lib.checks.manifests {
              inherit pkgs;
              modules = [ inputs.homelab-shared.lib.checks.certManagerFixture ] ++ testModules;
            };
            # The workloads of this flake with the contracts of homepage, Alloy, Grafana, Loki and Mimir and none of their
            # implementations; the PostgreSQL and Redis implementations only where a workload asserts on their presence.
            # The manifests as `manifests` checks them, none of the five present, nothing deployed for Alloy to scrape
            checks.without-providers =
              let
                providers = [
                  "alloy"
                  "grafana"
                  "homepage"
                  "loki"
                  "mimir"
                ];
                config = machine (
                  workloads
                  ++ map (p: inputs.homelab-monitoring.nixosModules."${p}-contract") [
                    "alloy"
                    "grafana"
                    "loki"
                    "mimir"
                  ]
                  ++ [ inputs.homelab-shared.nixosModules.homepage-contract ]
                );
                present = lib.filter (p: config.homelab.${p}.present) providers;
              in
              assert lib.assertMsg (present == [ ]) "Present without an implementation: ${toString present}";
              pkgs.runCommand "without-providers"
                {
                  nativeBuildInputs = [ pkgs.yq-go ];
                  manifests = inputs.homelab-shared.lib.checks.manifests {
                    inherit pkgs config;
                    name = "without-providers";
                  };
                }
                ''
                  # The cert-manager release serves its metrics whether or not anything scrapes them
                  scraped=$(yq e -N '(.items[]? // .)
                    | select(.kind == "ServiceMonitor" or .kind == "PodMonitor"
                      or (.kind == "Service" and ([.spec.ports[]? | select(.name // "" | test("metrics"))] | length > 0))
                      or ([.. | select(tag == "!!map") | select(has("image") and (.name | tag == "!!str"))
                        | select(.name | test("exporter"))] | length > 0))
                    | (.metadata.namespace // "") + "/" + .kind + "/" + .metadata.name' ${config.homelab.cluster.payload}/*.yaml \
                    | grep -v '^cert-manager/' || true)
                  if [[ -n $scraped ]]; then
                    printf "Deployed for Alloy to scrape:\n%s\n" "$scraped" >&2
                    exit 1
                  fi
                  touch $out
                '';
            # The parsers of this flake's workloads on their examples, through the pinned Alloy and Loki
            checks.logs = inputs.homelab-monitoring.lib.logs.check {
              inherit pkgs;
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
