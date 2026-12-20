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
  homelab.features.sonarr =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      ccfg = config.homelab.cluster;
      cfg = config.homelab.sonarr;
      hllib = inputs.homelab-shared.lib;
      downloadClients = lib.attrValues (self.lib.integration.downloadClientsOf config "sonarr");
      downloadVolumes = lib.concatMap (
        client: lib.optional (client.volume != null) client.volume
      ) downloadClients;
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/sonarr";
        copyToRoot =
          with pkgs;
          [
            sonarr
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
          groupadd -r -g ${toString config.homelab.workloads.securityContext.runAsGroup} sonarr
          useradd -r -u ${toString config.homelab.workloads.securityContext.runAsUser} -g sonarr -d /data sonarr
        '';
        config.Entrypoint = [ (pkgs.lib.getExe pkgs.sonarr) ];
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
          app = "sonarr";
          port = 8989;
        })
        (import ../_arr-download-clients.nix { inherit inputs self; } {
          app = "sonarr";
          port = 8989;
          apiVersion = "v3";
        })
        (import ../_arr-notification-targets.nix { inherit inputs self; } {
          app = "sonarr";
          port = 8989;
          apiVersion = "v3";
          # Imports and upgrades add to the library; renames and deletes change it
          events = {
            onUpgrade = true;
            onImportComplete = true;
            onRename = true;
            onEpisodeFileDelete = true;
            onSeriesDelete = true;
          };
        })
        (import ../_arr-alerts.nix { inherit inputs; } {
          app = "sonarr";
          title = "Sonarr";
        })
      ];
      options.homelab.sonarr = {
        enable = lib.mkEnableOption "sonarr" // {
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
          sonarr.backup.enable = lib.mkDefault true;
          sonarr-log = {
            namespace = "sonarr";
            username = "sonarr";
          };
        };
        assertions = [
          {
            assertion = config.homelab.postgresql.present;
            message = "Sonarr depends on the PostgreSQL service. Import `homelab-storage.nixosModules.postgresql` and enable it with `homelab.postgresql.enable=true`";
          }
        ];
        setup-secrets.sources.SONARR_API_KEY = hllib.setup-secrets.kubeExecSource pkgs {
          description = "Sonarr API Key";
          namespace = "sonarr";
          workload = "deploy/sonarr";
          container = "sonarr";
          command = "xq -q 'Config>ApiKey' /data/config.xml";
          same = "stat -c %Y /data/config.xml";
        };
        homelab.arrs.sonarr = {
          category = lib.mkDefault "tv";
          categoryField = "tvCategory";
          application = {
            implementation = "Sonarr";
            configContract = "SonarrSettings";
            url = "http://sonarr.sonarr:8989";
            secretFields.apiKey = "SONARR_API_KEY";
            egress = [ "sonarr" ];
          };
          library = {
            type = "show";
            agent = "tv.plex.agents.series";
            scanner = "Plex TV Series";
            inherit (cfg) rootFolders;
          };
        };
        homelab.cluster.backup.volumes.sonarr.sonarr = [ "/Backups" ];
        homelab.cluster.images = [ image ];
        homelab.kubernetes.submodules.instances.sonarr = {
          submodule = "workload";
          args = {
            allowEgress = [
              "internet"
            ]
            ++ lib.concatMap (client: client.egress) downloadClients
            ++ lib.concatMap (target: target.egress) (
              lib.attrValues (self.lib.integration.notificationTargetsOf config "sonarr")
            );
            ingressPort = 8989;
            dataPath = "/data";
            ports.web = 8989;
            container = {
              image = "${image.buildArgs.name}:${image.imageTag}";
              imagePullPolicy = "Never";
              args = [ "-data=/data" ];
              workingDir = "/data";
              securityContext.capabilities.add = [ "CHOWN" ];
              env.SONARR__AUTH__ENABLED.value = "false";
              env.SONARR__AUTH__METHOD.value = "External";
              env.SONARR__APP__LAUNCHBROWSER.value = "false";
              env.SONARR__UPDATE__MECHANISM.value = "external";
              # PostgreSQL in place of SQLite on /data, whose I/O at a node shutdown kept a thread in uninterruptible sleep
              # past SIGKILL and held up the drain
              env.SONARR__POSTGRES__HOST.value = "postgresql.postgresql";
              env.SONARR__POSTGRES__USER.value = "sonarr";
              env.SONARR__POSTGRES__PASSWORD.valueFrom.secretKeyRef = {
                name = "postgresql-password";
                key = "password";
              };
              env.SONARR__POSTGRES__MAINDB.value = "sonarr";
              env.SONARR__POSTGRES__LOGDB.value = "sonarr-log";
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
          config.kubernetes.resources.deployments.sonarr.spec.template.spec.volumes = {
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
