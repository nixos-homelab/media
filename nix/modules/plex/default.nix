{ config, inputs, ... }:
let
  inherit (config.homelab.features) arrs homepage notification-targets;
in
{
  homelab.features.plex =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      ccfg = config.homelab.cluster;
      hllib = inputs.homelab-shared.lib;
      cfg = config.homelab.plex;
      container-utils = inputs.homelab-shared.packages.${pkgs.stdenv.hostPlatform.system}.container-utils;
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/plex";
        copyToRoot =
          with pkgs;
          [
            plexRaw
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
          groupadd -r -g ${toString config.homelab.workloads.securityContext.runAsGroup} plex
          useradd -r -u ${toString config.homelab.workloads.securityContext.runAsUser} -g plex -d / plex
          # https://github.com/NixOS/nixpkgs/blob/3f40c4f8c496308680d71d9e17bce452928a2e17/pkgs/servers/plex/default.nix#L57
          cat "${pkgs.plexRaw.basedb}" >/db
        '';
        config.Entrypoint = [
          "${pkgs.plexRaw}/lib/plexmediaserver/Plex Media Server"
        ];
      };
    in
    {
      imports = [
        arrs
        homepage
        notification-targets
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.homelab-shared.nixosModules.cert-manager
        inputs.homelab-shared.nixosModules.cluster
        inputs.homelab-shared.nixosModules.homepage-contract
        inputs.setup-secrets.nixosModules.default
      ];
      options.homelab.plex = {
        # Run `kubectl port-forward -n plex plex-... 32400` after startup to set it up
        # The setup procedure is only enabled when accessing the server via localhost:32400/web
        enable = lib.mkEnableOption "Plex Media Server" // {
          default = true;
        };
        debug = lib.mkEnableOption "debug mode";
        volumes = lib.mkOption {
          description = "Volumes to mount into the container expressed as a map of mountpath to volume source (as specificed on the pod spec).";
          type = lib.types.attrsOf lib.types.anything;
          default = { };
        };
      };
      config = lib.mkIf cfg.enable {
        setup-secrets.sources.PLEX_API_KEY = hllib.setup-secrets.kubeExecSource pkgs {
          description = "Plex API Key";
          namespace = "plex";
          workload = "deploy/plex";
          container = "plex";
          command = ''xq -x '//Preferences/@PlexOnlineToken' "/Library/Application Support/Plex Media Server/Preferences.xml"'';
          same = ''stat -c %Y "/Library/Application Support/Plex Media Server/Preferences.xml"'';
        };
        homelab.notificationTargets."Plex Media Server" = {
          implementation = "PlexServer";
          configContract = "PlexServerSettings";
          fields = {
            host = lib.mkDefault "plex.plex";
            port = lib.mkDefault 32400;
            updateLibrary = lib.mkDefault true;
          };
          secretFields.authToken = "PLEX_API_KEY";
          egress = [ "plex" ];
        };
        homelab.cluster.backup.volumes.plex.plex = [ "/Application Support/Plex Media Server" ];
        homelab.cluster.images = [ image ];
        setup-secrets.destinations = [
          (hllib.setup-secrets.kubeSecretDestination pkgs {
            logPrefix = "Plex API key";
            namespace = "plex";
            name = "plex-api-key";
            data.PLEX_API_KEY = "PLEX_API_KEY";
          })
        ];
        homelab.kubernetes.submodules.instances.plex =
          let
            domain = "plex.${config.homelab.workloads.domain}";
            keystorePassword = "plex";
            labels."app.kubernetes.io/name" = "plex";
            ipFamilies = {
              ipFamilies = (lib.optional ccfg.enableIPv4 "IPv4") ++ (lib.optional ccfg.enableIPv6 "IPv6");
            }
            // (lib.optionalAttrs (ccfg.enableIPv4 && ccfg.enableIPv6) {
              ipFamilyPolicy = "RequireDualStack";
            });
          in
          {
            submodule = "manifest";
            config = {
              kubernetes.resources = {
                certificates.plex = {
                  metadata = { inherit labels; };
                  spec = {
                    secretName = "plex-tls";
                    commonName = domain;
                    dnsNames = [ domain ];
                    issuerRef = {
                      group = "cert-manager.io";
                      kind = "ClusterIssuer";
                      name = config.homelab.workloads.acmeProvider;
                    };
                    keystores.pkcs12 = {
                      create = true;
                      password = keystorePassword;
                      profile = "Modern2023";
                    };
                  };
                };
              };
              submodules.instances = {
                configure =
                  let
                    apiUrl = "https://plex.plex:32400/:/prefs";
                    queryParams = {
                      IPNetworkType =
                        {
                          "10" = "v4only";
                          "01" = "v6only";
                          "11" = "dualstack";
                        }
                        .${
                          lib.concatMapStrings (on: if on then "1" else "0") [
                            ccfg.enableIPv4
                            ccfg.enableIPv6
                          ]
                        };
                      secureConnections = "1"; # "Preferred", needed for Arr stack connectivity
                      DisableTLSv1_0 = "1";
                      customConnections = "https://${domain}:443/";
                      customCertificatePath = "/tls/keystore.p12";
                      customCertificateKey = keystorePassword;
                      customCertificateDomain = domain;
                    };
                    queryString = lib.join "&" (
                      lib.mapAttrsToList (name: value: "${name}=${lib.escapeURL value}") queryParams
                    );
                  in
                  {
                    submodule = "script";
                    args = {
                      allowEgress = [ "plex" ];
                      waitForHttp = "http://plex.plex:32400/identity";
                      script = ''
                        set -eo pipefail
                        echo "Configuring Plex" >&2
                        if curl --insecure -sfX PUT '${apiUrl}?${queryString}' \
                          -H "X-Plex-Token: ''${PLEX_API_KEY:?}"; then
                          echo "Successfully configured Plex" >&2
                        else
                          echo "Failed to configure Plex" >&2
                          exit 1
                        fi
                      '';
                      container.envFrom = [ { secretRef.name = "plex-api-key"; } ];
                    };
                  };
                plex = {
                  submodule = "workload";
                  args = {
                    allowEgress = [ "internet" ];
                    dataPath = "/Library";
                    ports.web = 32400;
                    container = {
                      image = "${image.buildArgs.name}:${image.imageTag}";
                      imagePullPolicy = "Never";
                      livenessProbe.httpGet = {
                        scheme = "HTTPS";
                        port = "web";
                        path = "/identity";
                      };
                      readinessProbe.httpGet = {
                        scheme = "HTTPS";
                        port = "web";
                        path = "/identity";
                      };
                      volumeMounts = {
                        "/tls".name = "tls";
                        "/var/tmp".name = "var-tmp";
                        "/tmp".name = "tmp";
                      }
                      // lib.mapAttrs (path: _: {
                        name = hllib.k8s.pathToMountName path;
                        readOnly = true;
                      }) cfg.volumes;
                    };
                  };
                  config.kubernetes.resources = {
                    services.plex.spec = ipFamilies;
                    deployments.plex.spec.template.spec = {
                      initContainers.rm-lock = {
                        image = "${container-utils.buildArgs.name}:${container-utils.imageTag}";
                        imagePullPolicy = "Never";
                        args = [
                          ''rm -f "/Library/Application Support/Plex Media Server/plexmediaserver.pid"''
                        ];
                        securityContext.readOnlyRootFilesystem = true;
                        volumeMounts."/Library".name = "data";
                      };
                      volumes = {
                        tls.secret.secretName = "plex-tls";
                        var-tmp.emptyDir = { };
                        tmp.emptyDir = { };
                      }
                      // lib.mapAttrs' (
                        path: source: lib.nameValuePair (hllib.k8s.pathToMountName path) source
                      ) cfg.volumes;
                    };
                  };
                };
              };
            };
          };
      };
    };
}
