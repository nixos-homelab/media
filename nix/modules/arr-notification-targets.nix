# The registered notification targets in Sonarr or Radarr, set through its API by a job that runs again when they
# change. Imported by their default.nix with the app, its port, the version of its API and the events it sends by default
{ inputs, self, ... }:
{
  app,
  port,
  apiVersion,
  events,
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
  targets = self.lib.integration.notificationTargetsOf config app;
  entries = lib.mapAttrsToList (name: target: {
    inherit name;
    inherit (target) secretFields;
    payload = {
      inherit name;
      inherit (target) implementation configContract;
      fields = lib.attrsToList target.fields;
    }
    // cfg.notificationEvents;
  }) targets;
in
{
  imports = [
    self.nixosModules.notification-targets
    self.nixosModules.arrs
  ];
  options.homelab.${app} = {
    notificationTargets = lib.mkOption {
      description = "The targets of `homelab.notificationTargets` for ${title}, by name.";
      type = lib.types.attrsOf (
        lib.types.submodule {
          options.enable = lib.mkOption {
            description = "Whether ${title} is set up with the target.";
            type = lib.types.bool;
            default = true;
          };
        }
      );
      default = { };
      example."Plex Media Server".enable = false;
    };
    notificationEvents = lib.mkOption {
      description = ''
        The events ${title} notifies every target of, as the flags of its notification API. Each default can be turned
        off and other flags added one by one.
      '';
      type = lib.types.attrsOf lib.types.bool;
      defaultText = lib.literalExpression (lib.generators.toPretty { } events);
      example.onGrab = true;
    };
  };
  config = lib.mkMerge [
    { homelab.${app}.notificationEvents = lib.mapAttrs (_: lib.mkDefault) events; }
    (lib.mkIf (cfg.enable && targets != { }) {
      setup-secrets.destinations = [
        (hllib.setup-secrets.kubeSecretDestination pkgs {
          logPrefix = "${title} notification target keys";
          namespace = app;
          name = "notification-target-keys";
          data = lib.genAttrs (
            [ apiKeyVar ] ++ lib.concatMap (target: lib.attrValues target.secretFields) (lib.attrValues targets)
          ) lib.id;
        })
      ];
      homelab.kubernetes.submodules.instances.${app}.config.submodules.instances.notification-targets = {
        submodule = "script";
        args = {
          script = builtins.readFile ./arr-notification-targets.sh + ''
            notification_targets ${
              lib.escapeShellArgs [
                "http://${app}.${app}:${toString port}/api/${apiVersion}"
                apiKeyVar
                title
                (builtins.toJSON entries)
              ]
            }
          '';
          allowEgress = [ app ];
          container.envFrom = [ { secretRef.name = "notification-target-keys"; } ];
        };
      };
    })
  ];
}
