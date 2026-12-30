# The proxies of homelab.indexerProxies, set up in Prowlarr through its API by a job that runs again when they change
{ inputs, self, ... }:
{
  homelab.features.prowlarr =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      cfg = config.homelab.prowlarr;
      hllib = inputs.homelab-shared.lib;
      proxies = self.lib.integration.indexerProxiesOf config;
      entries = lib.mapAttrsToList (name: proxy: {
        inherit name;
        inherit (proxy) tag healthUrl;
        payload = {
          inherit name;
          inherit (proxy) implementation configContract;
          fields = lib.attrsToList { inherit (proxy) host requestTimeout; };
        };
      }) proxies;
    in
    {
      options.homelab.prowlarr.indexerProxies = lib.mkOption {
        description = "The proxies of `homelab.indexerProxies` Prowlarr is set up with, by name.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options.enable = lib.mkOption {
              description = "Whether Prowlarr is set up with the proxy.";
              type = lib.types.bool;
              default = true;
            };
          }
        );
        default = { };
        example.FlareSolverr.enable = false;
      };
      config = lib.mkIf (cfg.enable && proxies != { }) {
        setup-secrets.destinations = [
          (hllib.setup-secrets.kubeSecretDestination pkgs {
            logPrefix = "Prowlarr indexer proxy key";
            namespace = "prowlarr";
            name = "indexer-proxy-keys";
            data.PROWLARR_API_KEY = "PROWLARR_API_KEY";
          })
        ];
        homelab.kubernetes.submodules.instances.prowlarr.config.submodules.instances.indexer-proxies = {
          submodule = "script";
          args = {
            waitForHttp = "http://prowlarr.prowlarr:9696/ping";
            script = builtins.readFile ./indexer-proxies.sh + ''
              indexer_proxies ${
                lib.escapeShellArgs [
                  "http://prowlarr.prowlarr:9696/api/v1"
                  (builtins.toJSON entries)
                ]
              }
            '';
            allowEgress = [ "prowlarr" ] ++ lib.concatMap (proxy: proxy.egress) (lib.attrValues proxies);
            container.envFrom = [ { secretRef.name = "indexer-proxy-keys"; } ];
          };
        };
      };
    };
}
