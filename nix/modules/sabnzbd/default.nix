{
  config,
  inputs,
  self,
  ...
}:
let
  inherit (config.homelab.features) arrs download-clients homepage;
in
{
  homelab.features.sabnzbd =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      ccfg = config.homelab.cluster;
      cfg = config.homelab.sabnzbd;
      hllib = inputs.homelab-shared.lib;
      categories = lib.unique (
        lib.mapAttrsToList (_: arr: arr.category) (self.lib.integration.arrsOf config)
      );
      container-utils = inputs.homelab-shared.packages.${pkgs.stdenv.hostPlatform.system}.container-utils;
      # Without notify2 (desktop notifications, optional in sabnzbd), which drags in dbus, glib and their -dev outputs
      sabnzbd =
        (pkgs.sabnzbd.override {
          python3 = pkgs.python3 // {
            withPackages = f: pkgs.python3.withPackages (ps: lib.remove ps.notify2 (f ps));
          };
        }).overrideAttrs
          (old: {
            # The package writes the script its wrapper runs without a shebang, so bash runs it and keeps python as a
            # child: PID 1 of the container is bash, which ignores SIGTERM. With a shebang and exec, python is PID 1 and
            # shuts down on the handler it installs
            postInstall = old.postInstall or "" + ''
              sed -i -e '1s/^/exec /' -e '1s/\$\*$/"$@"/' -e '1i #!${pkgs.runtimeShell}' "$out/bin/.sabnzbd-wrapped"
            '';
          });
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/sabnzbd";
        copyToRoot = [
          sabnzbd
          pkgs.cacert
          pkgs.coreutils
          pkgs.gnugrep
        ]
        ++ lib.optionals cfg.debug ccfg.debugTools;
        config.Env = [
          "CURL_CA_BUNDLE=/etc/ssl/certs/ca-bundle.crt"
          "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
        ];
        # TODO: Is this necessary?
        # runAsRoot = ''
        #   #!${pkgs.runtimeShell}
        #   ${pkgs.dockerTools.shadowSetup}
        #   groupadd -r -g ${toString config.homelab.workloads.securityContext.runAsGroup} sabnzbd
        #   useradd -r -u ${toString config.homelab.workloads.securityContext.runAsUser} -g sabnzbd -d /data sabnzbd
        # '';
        config.Entrypoint = [ (lib.getExe sabnzbd) ];
      };
    in
    {
      imports = [
        arrs
        download-clients
        homepage
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.homelab-shared.nixosModules.cluster
        inputs.homelab-shared.nixosModules.homepage-contract
        inputs.setup-secrets.nixosModules.default
        inputs.homelab-networking.nixosModules.privacy-vpn-contract
      ];
      options.homelab.sabnzbd = {
        enable = lib.mkEnableOption "sabnzbd" // {
          default = true;
        };
        debug = lib.mkEnableOption "debug mode";
        downloadsVolume = lib.mkOption {
          description = "Volume source (as specificed on the pod spec) to place downloads in";
          type = lib.types.attrsOf lib.types.anything;
        };
      };
      config = lib.mkIf cfg.enable {
        setup-secrets.sources.SABNZBD_API_KEY = hllib.setup-secrets.kubeExecSource pkgs {
          description = "SABnzbd API Key";
          namespace = "sabnzbd";
          workload = "deploy/sabnzbd";
          container = "sabnzbd";
          # grep runs in the container (the image has the closure), cut on the host
          command = "${lib.getExe pkgs.gnugrep} '^api_key = ' /data/sabnzbd.ini | cut -d ' ' -f3";
          same = "stat -c %Y /data/sabnzbd.ini";
        };
        homelab.downloadClients.SABnzbd = {
          implementation = "Sabnzbd";
          configContract = "SabnzbdSettings";
          protocol = "usenet";
          host = "sabnzbd.sabnzbd";
          port = 8080;
          egress = [ "sabnzbd" ];
          secretFields.apiKey = "SABNZBD_API_KEY";
          fieldsFor = arr: { ${arr.categoryField} = arr.category; };
          volume = {
            mountPath = "/usenet";
            source = cfg.downloadsVolume;
          };
        };
        setup-secrets.destinations = [
          (hllib.setup-secrets.kubeSecretDestination pkgs {
            enable = categories != [ ];
            logPrefix = "SABnzbd category key";
            namespace = "sabnzbd";
            name = "sabnzbd-api-key";
            data.SABNZBD_API_KEY = "SABNZBD_API_KEY";
          })
        ];
        homelab.cluster.backup.volumes.sabnzbd.sabnzbd = [ "/backups" ];
        homelab.cluster.images = [ image ];
        homelab.kubernetes.submodules.instances.sabnzbd = {
          submodule = "manifest";
          config.submodules.instances.sabnzbd = {
            submodule = "workload";
            args = {
              allowEgress = [ "internet" ];
              ingressPort = 8080;
              dataPath = "/data";
              ports.web = 8080;
              container = {
                image = "${image.buildArgs.name}:${image.imageTag}";
                imagePullPolicy = "Never";
                args = [
                  "--disable-file-log"
                  "--console"
                  "--config-file"
                  "/data/sabnzbd.ini"
                ];
                workingDir = "/data";
                # The version call needs no API key and answers in a few bytes. The web UI at / is a page larger than the
                # 10 KiB the kubelet reads: it hung up mid-response, and cheroot logged a traceback for every probe
                livenessProbe.httpGet = {
                  port = "web";
                  path = "/api?mode=version";
                };
                readinessProbe.httpGet = {
                  port = "web";
                  path = "/api?mode=version";
                };
                volumeMounts = {
                  "/usenet".name = "downloads";
                  "/tmp".name = "tmp";
                };
              };
            };
            config.kubernetes.resources.deployments.sabnzbd.spec.template = {
              metadata.labels = config.homelab.privacy-vpn.egressLabels;
              spec = {
                initContainers.setup-config = {
                  image = "${container-utils.buildArgs.name}:${container-utils.imageTag}";
                  imagePullPolicy = "Never";
                  args = [
                    ''
                      [[ -f "/data/sabnzbd.ini" ]] || cat >"/data/sabnzbd.ini" <<'EOF'
                      [misc]
                      host = 0.0.0.0
                      port = 8080
                      host_whitelist = sabnzbd.${config.homelab.workloads.domain},sabnzbd.sabnzbd,
                      download_dir = /usenet/incomplete
                      complete_dir = /usenet/complete
                      schedlines = "1 0 21 7 create_backup ",
                      backup_dir = "/data/backups"
                      permissions = 775
                      EOF
                    ''
                  ];
                  securityContext.readOnlyRootFilesystem = true;
                  volumeMounts."/data".name = "data";
                };
                volumes = {
                  downloads = cfg.downloadsVolume;
                  tmp.emptyDir = { };
                };
              };
            };
          };
          # The arrs reject a SABnzbd client whose category SABnzbd doesn't have
          config.submodules.instances.categories = lib.mkIf (categories != [ ]) {
            submodule = "script";
            args = {
              waitForHttp = "http://sabnzbd.sabnzbd:8080/api?mode=version";
              script = builtins.readFile ./categories.sh + ''
                create_categories http://sabnzbd.sabnzbd:8080 ${lib.escapeShellArgs categories}
              '';
              allowEgress = [ "sabnzbd" ];
              container.envFrom = [ { secretRef.name = "sabnzbd-api-key"; } ];
            };
          };
        };
      };
    };
}
