# The registered download clients in Sonarr, Radarr or Prowlarr, set through its API by a job that runs again when
# they change. Imported by their default.nix with the app, its port and the version of its API
{ inputs, self, ... }:
{
  app,
  port,
  apiVersion,
}:
{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.homelab.${app};
  hllib = inputs.homelab-shared.lib;
  title = self.lib.integration.capitalize app;
  apiKeyVar = "${lib.toUpper app}_API_KEY";
  clients = self.lib.integration.downloadClientsOf config app;
  entries = lib.mapAttrsToList (name: client: {
    inherit name;
    inherit (client) secretFields;
    payload = {
      inherit name;
      inherit (client)
        implementation
        configContract
        protocol
        priority
        ;
      enable = true;
      removeCompletedDownloads = true;
      removeFailedDownloads = true;
      categories = [ ];
      fields = lib.attrsToList (
        {
          inherit (client) host;
          port = toString client.port;
        }
        // client.fields
        // client.fieldsFor config.homelab.arrs.${app}
      );
    };
  }) clients;
in
{
  imports = [
    self.nixosModules.download-clients
    self.nixosModules.arrs
  ];
  options.homelab.${app}.downloadClients = lib.mkOption {
    description = "The clients of `homelab.downloadClients` for ${title}, by name.";
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.enable = lib.mkOption {
          description = "Whether ${title} is set up with the client.";
          type = lib.types.bool;
          default = true;
        };
      }
    );
    default = { };
    example.SABnzbd.enable = false;
  };
  config = lib.mkIf (cfg.enable && clients != { }) {
    setup-secrets.destinations = [
      (hllib.setup-secrets.kubeSecretDestination pkgs {
        logPrefix = "${title} download client keys";
        namespace = app;
        name = "download-client-keys";
        data = lib.genAttrs (
          [ apiKeyVar ] ++ lib.concatMap (client: lib.attrValues client.secretFields) (lib.attrValues clients)
        ) lib.id;
      })
    ];
    homelab.kubernetes.submodules.instances.${app}.config.submodules.instances.download-clients = {
      submodule = "script";
      args = {
        script = builtins.readFile ./arr-download-clients.sh + ''
          download_clients ${
            lib.escapeShellArgs [
              "http://${app}.${app}:${toString port}/api/${apiVersion}"
              apiKeyVar
              title
              (builtins.toJSON entries)
            ]
          }
        '';
        allowEgress = [ app ];
        container.envFrom = [ { secretRef.name = "download-client-keys"; } ];
      };
    };
  };
}
