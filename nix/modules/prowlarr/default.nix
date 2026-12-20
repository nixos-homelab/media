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
    indexer-proxies
    servarr-logs
    ;
in
{
  homelab.features.prowlarr =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      ccfg = config.homelab.cluster;
      cfg = config.homelab.prowlarr;
      hllib = inputs.homelab-shared.lib;
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/prowlarr";
        copyToRoot =
          with pkgs;
          [
            prowlarr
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
          groupadd -r -g ${toString config.homelab.workloads.securityContext.runAsGroup} prowlarr
          useradd -r -u ${toString config.homelab.workloads.securityContext.runAsUser} -g prowlarr -d /data prowlarr
        '';
        config.Entrypoint = [ (pkgs.lib.getExe pkgs.prowlarr) ];
      };
    in
    {
      imports = [
        arrs
        download-clients
        homepage
        indexer-proxies
        servarr-logs
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.homelab-shared.nixosModules.cluster
        inputs.homelab-shared.nixosModules.homepage-contract
        inputs.homelab-storage.nixosModules.postgresql-contract
        inputs.setup-secrets.nixosModules.default
        (import ../_arr-download-clients.nix { inherit inputs self; } {
          app = "prowlarr";
          port = 9696;
          apiVersion = "v1";
        })
      ];
      options.homelab.prowlarr = {
        enable = lib.mkEnableOption "prowlarr" // {
          default = true;
        };
        debug = lib.mkEnableOption "debug mode";
      };
      config = lib.mkIf cfg.enable {
        # A main and a log database: both migrate with one version table, so they can't share a database
        homelab.postgresql.databases = {
          prowlarr.backup.enable = lib.mkDefault true;
          prowlarr-log = {
            namespace = "prowlarr";
            username = "prowlarr";
          };
        };
        assertions = [
          {
            assertion = config.homelab.postgresql.present;
            message = "Prowlarr depends on the PostgreSQL service. Import `homelab-storage.nixosModules.postgresql` and enable it with `homelab.postgresql.enable=true`";
          }
        ];
        setup-secrets.sources.PROWLARR_API_KEY = hllib.setup-secrets.kubeExecSource pkgs {
          description = "Prowlarr API Key";
          namespace = "prowlarr";
          workload = "deploy/prowlarr";
          container = "prowlarr";
          command = "xq -q 'Config>ApiKey' /data/config.xml";
          same = "stat -c %Y /data/config.xml";
        };
        homelab.arrs.prowlarr = {
          category = lib.mkDefault "prowlarr";
          categoryField = "category";
        };
        homelab.cluster.backup.volumes.prowlarr.prowlarr = [ "/Backups" ];
        homelab.cluster.images = [ image ];
        homelab.kubernetes.submodules.instances.prowlarr = {
          submodule = "manifest";
          config.submodules.instances.prowlarr = {
            submodule = "workload";
            args = {
              allowEgress = [
                "internet"
              ]
              ++ lib.concatMap (client: client.egress) (
                lib.attrValues (self.lib.integration.downloadClientsOf config "prowlarr")
              )
              ++ lib.concatMap (arr: arr.application.egress) (
                lib.attrValues (self.lib.integration.applicationsOf config)
              )
              ++ lib.concatMap (proxy: proxy.egress) (
                lib.attrValues (self.lib.integration.indexerProxiesOf config)
              );
              ingressPort = 9696;
              dataPath = "/data";
              ports.web = 9696;
              container = {
                image = "${image.buildArgs.name}:${image.imageTag}";
                imagePullPolicy = "Never";
                args = [ "-data=/data" ];
                workingDir = "/data";
                env.PROWLARR__AUTH__ENABLED.value = "false";
                env.PROWLARR__AUTH__METHOD.value = "External";
                env.PROWLARR__APP__LAUNCHBROWSER.value = "false";
                env.PROWLARR__UPDATE__MECHANISM.value = "external";
                # PostgreSQL in place of SQLite on /data, whose I/O at a node shutdown kept a thread in uninterruptible sleep
                # past SIGKILL and held up the drain
                env.PROWLARR__POSTGRES__HOST.value = "postgresql.postgresql";
                env.PROWLARR__POSTGRES__USER.value = "prowlarr";
                env.PROWLARR__POSTGRES__PASSWORD.valueFrom.secretKeyRef = {
                  name = "postgresql-password";
                  key = "password";
                };
                env.PROWLARR__POSTGRES__MAINDB.value = "prowlarr";
                env.PROWLARR__POSTGRES__LOGDB.value = "prowlarr-log";
                # SIGTERM stops the ASP.NET Core host, which waits up to its shutdown timeout (30 s by default) for the
                # requests in flight. At a node shutdown the kubelet gives pods 20 s, so a request that hung had it killed
                # and held up the drain. The web host reads the host setting shutdownTimeoutSeconds from its ASPNETCORE_
                # variables
                env.ASPNETCORE_SHUTDOWNTIMEOUTSECONDS.value = "10";
                # It doesn't answer for seconds at a time while busy, and the 1 s default timeout had it restarted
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
                volumeMounts."/tmp".name = "tmp";
              };
            };
            config.kubernetes.resources.deployments.prowlarr.spec.template.spec.volumes.tmp.emptyDir = { };
          };
        };
      };
    };
}
