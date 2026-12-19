{ config, inputs, ... }:
let
  inherit (config.homelab.features) download-clients homepage rtorrent;
in
{
  homelab.features.flood =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      ccfg = config.homelab.cluster;
      cfg = config.homelab.flood;
      # dist/ is a self-contained bundle; node_modules holds only devDependencies
      flood = pkgs.flood.overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          rm -r $out/lib/node_modules/flood/node_modules
        '';
      });
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/flood";
        copyToRoot = [
          flood
          pkgs.mediainfo
          # df, for the disk usage Flood shows
          pkgs.coreutils
        ]
        ++ lib.optionals cfg.debug ccfg.debugTools;
        config.Entrypoint = [
          (lib.getExe flood)
        ];
      };
    in
    {
      imports = [
        download-clients
        homepage
        rtorrent
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.homelab-shared.nixosModules.homepage-contract
        ./_removed-options.nix
      ];
      options.homelab.flood = {
        enable = lib.mkEnableOption "flood";
        debug = lib.mkEnableOption "debug mode";
      };
      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = config.homelab.rtorrent.enable;
            message = "The rtorrent service must be enabled in order for flood to work (homelab.rtorrent.enable)";
          }
        ];
        homelab.downloadClients.Flood = {
          implementation = "Flood";
          configContract = "FloodSettings";
          protocol = "torrent";
          host = "flood.flood";
          port = 3000;
          egress = [ "flood" ];
          fields = {
            destination = "/torrents/";
            # Sonarr 5 answers 500 when it is left out: its validator intersects it with tags unchecked
            postImportTags = [ ];
          };
          fieldsFor = arr: { tags = [ arr.name ]; };
          volume = {
            mountPath = "/torrents";
            source = config.homelab.rtorrent.downloadsVolume;
          };
        };
        homelab.cluster.images = [ image ];
        homelab.kubernetes.submodules.instances.flood = {
          submodule = "manifest";
          config.submodules.instances.flood = {
            submodule = "workload";
            args = {
              allowEgress = [ "rtorrent" ];
              ingressPort = 3000;
              dataPath = "/data";
              ports.web = 3000;
              container = {
                image = "${image.buildArgs.name}:${image.imageTag}";
                imagePullPolicy = "Never";
                args = [
                  "--host=0.0.0.0"
                  "--rthost=rtorrent.rtorrent"
                  "--rtport=5000"
                  "--rundir=/data"
                  "--auth=none"
                ];
                livenessProbe.httpGet.port = "web";
                readinessProbe.httpGet.port = "web";
                volumeMounts."/torrents".name = "downloads";
              };
            };
            config.kubernetes.resources.deployments.flood.spec.template.spec = {
              # node runs as PID 1 of the container otherwise, where SIGTERM does nothing without a handler, and flood has
              # none: it was killed at the end of the grace period. With the pause container as PID 1 SIGTERM ends it
              shareProcessNamespace = true;
              volumes.downloads = config.homelab.rtorrent.downloadsVolume;
            };
          };
        };
      };
    };
}
