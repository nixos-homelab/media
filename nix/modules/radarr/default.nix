{
  config,
  inputs,
  self,
  ...
}:
let
  inherit (config.homelab.features)
    arrs
    download-clients
    homepage
    notification-targets
    servarr-logs
    ;
in
{
  homelab.features.radarr =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      ccfg = config.homelab.cluster;
      cfg = config.homelab.radarr;
      hllib = inputs.homelab-shared.lib;
      downloadClients = lib.attrValues (self.lib.integration.downloadClientsOf config "radarr");
      downloadVolumes = lib.concatMap (
        client: lib.optional (client.volume != null) client.volume
      ) downloadClients;
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/radarr";
        copyToRoot =
          with pkgs;
          [
            radarr
            cacert
            xq-xml # for extracting the API token
            coreutils # for its mtime, setup-secrets' same command
          ]
          ++ lib.optionals cfg.debug ccfg.debugTools;
        config.Env = [
          "CURL_CA_BUNDLE=/etc/ssl/certs/ca-bundle.crt"
          "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
        ];
        runAsRoot = ''
          #!${pkgs.runtimeShell}
          ${pkgs.dockerTools.shadowSetup}
          groupadd -r -g ${toString config.homelab.workloads.securityContext.runAsGroup} radarr
          useradd -r -u ${toString config.homelab.workloads.securityContext.runAsUser} -g radarr -d /data radarr
        '';
        config.Entrypoint = [ (pkgs.lib.getExe pkgs.radarr) ];
      };
    in
    {
      imports = [
        arrs
        download-clients
        homepage
        notification-targets
        servarr-logs
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.homelab-shared.nixosModules.cluster
        inputs.homelab-shared.nixosModules.homepage-contract
        inputs.homelab-storage.nixosModules.postgresql-contract
        inputs.setup-secrets.nixosModules.default
        (import ../_servarr-config.nix { inherit inputs; } {
          app = "radarr";
          port = 7878;
        })
        (import ../_arr-download-clients.nix { inherit inputs self; } {
          app = "radarr";
          port = 7878;
          apiVersion = "v3";
        })
        (import ../_arr-notification-targets.nix { inherit inputs self; } {
          app = "radarr";
          port = 7878;
          apiVersion = "v3";
          # Imports and upgrades add to the library; renames and deletes change it
          events = {
            onDownload = true;
            onUpgrade = true;
            onRename = true;
            onMovieFileDelete = true;
            onMovieDelete = true;
          };
        })
        (import ../_arr-alerts.nix { inherit inputs; } {
          app = "radarr";
          title = "Radarr";
        })
      ];
      options.homelab.radarr = {
        enable = lib.mkEnableOption "radarr" // {
          default = true;
        };
        debug = lib.mkEnableOption "debug mode";
        volumes = lib.mkOption {
          description = "Volumes to mount into the container expressed as a map of mountpath to volume source (as specificed on the pod spec). The download volumes of the registered download clients are added automatically.";
          type = lib.types.attrsOf lib.types.anything;
          default = { };
        };
      };
      config = lib.mkIf cfg.enable {
        # A main and a log database: both migrate with one version table, so they can't share a database
        homelab.postgresql.databases = {
          radarr.backup.enable = lib.mkDefault true;
          radarr-log = {
            namespace = "radarr";
            username = "radarr";
          };
        };
        assertions = [
          {
            assertion = config.homelab.postgresql.present;
            message = "Radarr depends on the PostgreSQL service. Import `homelab-storage.nixosModules.postgresql` and enable it with `homelab.postgresql.enable=true`";
          }
        ];
        setup-secrets.sources.RADARR_API_KEY = hllib.setup-secrets.kubeExecSource pkgs {
          description = "Radarr API Key";
          namespace = "radarr";
          workload = "deploy/radarr";
          container = "radarr";
          command = "xq -q 'Config>ApiKey' /data/config.xml";
          same = "stat -c %Y /data/config.xml";
        };
        homelab.arrs.radarr = {
          category = lib.mkDefault "movies";
          categoryField = "movieCategory";
          application = {
            implementation = "Radarr";
            configContract = "RadarrSettings";
            url = "http://radarr.radarr:7878";
            secretFields.apiKey = "RADARR_API_KEY";
            egress = [ "radarr" ];
          };
          library = {
            type = "movie";
            agent = "tv.plex.agents.movie";
            scanner = "Plex Movie";
            inherit (cfg) rootFolders;
          };
        };
        homelab.cluster.backup.volumes.radarr.radarr = [ "/Backups" ];
        homelab.cluster.images = [ image ];
        homelab.kubernetes.submodules.instances.radarr = {
          submodule = "workload";
          args = {
            allowEgress = [
              "internet"
            ]
            ++ lib.concatMap (client: client.egress) downloadClients
            ++ lib.concatMap (target: target.egress) (
              lib.attrValues (self.lib.integration.notificationTargetsOf config "radarr")
            );
            ingressPort = 7878;
            dataPath = "/data";
            ports.web = 7878;
            container = {
              image = "${image.buildArgs.name}:${image.imageTag}";
              imagePullPolicy = "Never";
              args = [ "-data=/data" ];
              workingDir = "/data";
              securityContext.capabilities.add = [ "CHOWN" ];
              env.RADARR__AUTH__ENABLED.value = "false";
              env.RADARR__AUTH__METHOD.value = "External";
              env.RADARR__APP__LAUNCHBROWSER.value = "false";
              env.RADARR__UPDATE__MECHANISM.value = "external";
              # PostgreSQL in place of SQLite on /data, whose I/O at a node shutdown kept a thread in uninterruptible sleep
              # past SIGKILL and held up the drain
              env.RADARR__POSTGRES__HOST.value = "postgresql.postgresql";
              env.RADARR__POSTGRES__USER.value = "radarr";
              env.RADARR__POSTGRES__PASSWORD.valueFrom.secretKeyRef = {
                name = "postgresql-password";
                key = "password";
              };
              env.RADARR__POSTGRES__MAINDB.value = "radarr";
              env.RADARR__POSTGRES__LOGDB.value = "radarr-log";
              # SIGTERM stops the ASP.NET Core host, which waits up to its shutdown timeout (30 s by default) for the
              # requests in flight. At a node shutdown the kubelet gives pods 20 s, so a request that hung had it killed and
              # held up the drain. The web host reads the host setting shutdownTimeoutSeconds from its ASPNETCORE_ variables
              env.ASPNETCORE_SHUTDOWNTIMEOUTSECONDS.value = "10";
              # It doesn't answer for seconds at a time while busy (RSS sync, imports), and the 1 s default timeout
              # had it restarted many times a day
              livenessProbe = {
                httpGet = {
                  port = "web";
                  path = "/ping";
                };
                timeoutSeconds = 10;
              };
              readinessProbe = {
                httpGet = {
                  port = "web";
                  path = "/ping";
                };
                timeoutSeconds = 10;
              };
              startupProbe = {
                httpGet = {
                  port = "web";
                  path = "/ping";
                };
                timeoutSeconds = 10;
                failureThreshold = 30;
              };
              volumeMounts = {
                "/tmp".name = "tmp";
              }
              // lib.mapAttrs (path: _: { name = hllib.k8s.pathToMountName path; }) cfg.volumes
              // lib.listToAttrs (
                map (
                  volume: lib.nameValuePair volume.mountPath { name = hllib.k8s.pathToMountName volume.mountPath; }
                ) downloadVolumes
              );
            };
          };
          config.kubernetes.resources.deployments.radarr.spec.template.spec.volumes = {
            tmp.emptyDir = { };
          }
          // lib.mapAttrs' (
            path: source: lib.nameValuePair (hllib.k8s.pathToMountName path) source
          ) cfg.volumes
          // lib.listToAttrs (
            map (
              volume: lib.nameValuePair (hllib.k8s.pathToMountName volume.mountPath) volume.source
            ) downloadVolumes
          );
        };
      };
    };
}
