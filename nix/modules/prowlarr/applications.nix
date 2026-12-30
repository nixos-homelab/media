# The arrs of homelab.arrs that are applications, registered in Prowlarr through its API by a job that runs again when
# they change, and given egress to Prowlarr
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
      applications = self.lib.integration.applicationsOf config;
      entries = lib.mapAttrsToList (
        _: arr:
        let
          name = self.lib.integration.capitalize arr.name;
        in
        {
          inherit name;
          inherit (arr.application) secretFields;
          payload = {
            inherit name;
            inherit (arr.application) implementation configContract;
            enable = true;
            syncLevel = "fullSync";
            fields = lib.attrsToList {
              prowlarrUrl = "http://prowlarr.prowlarr:9696";
              baseUrl = arr.application.url;
            };
          };
        }
      ) applications;
    in
    {
      options.homelab.prowlarr.applications = lib.mkOption {
        description = "The arrs of `homelab.arrs` Prowlarr registers as applications, by name.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options.enable = lib.mkOption {
              description = "Whether Prowlarr registers the arr.";
              type = lib.types.bool;
              default = true;
            };
          }
        );
        default = { };
        example.radarr.enable = false;
      };
      config = lib.mkIf (cfg.enable && applications != { }) {
        setup-secrets.destinations = [
          (hllib.setup-secrets.kubeSecretDestination pkgs {
            logPrefix = "Prowlarr application keys";
            namespace = "prowlarr";
            name = "application-keys";
            data = lib.genAttrs (
              [ "PROWLARR_API_KEY" ]
              ++ lib.concatMap (arr: lib.attrValues arr.application.secretFields) (lib.attrValues applications)
            ) lib.id;
          })
        ];
        # The arrs call Prowlarr back for the indexers it syncs into them
        homelab.kubernetes.submodules.defaults = [
          {
            name = "workload";
            default =
              { name, ... }:
              lib.mkIf (lib.any (arr: lib.elem name arr.application.egress) (lib.attrValues applications)) {
                submodule.args.allowEgress = [ "prowlarr" ];
              };
          }
        ];
        homelab.kubernetes.submodules.instances.prowlarr.config.submodules.instances.applications = {
          submodule = "script";
          args = {
            waitForHttp = "http://prowlarr.prowlarr:9696/ping";
            script = builtins.readFile ./applications.sh + ''
              applications ${
                lib.escapeShellArgs [
                  "http://prowlarr.prowlarr:9696/api/v1"
                  (builtins.toJSON entries)
                ]
              }
            '';
            allowEgress = [ "prowlarr" ];
            container.envFrom = [ { secretRef.name = "application-keys"; } ];
          };
        };
      };
    };
}
