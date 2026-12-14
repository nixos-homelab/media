{ inputs, self, ... }:
{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.homelab.homepage.integrations.radarr;
  hllib = inputs.homelab-shared.lib;
in
{
  options.homelab.homepage.integrations.radarr = {
    enable = lib.mkOption {
      description = "integration of radarr with homepage";
      type = lib.types.bool;
      default = config.homelab.radarr.enable && config.homelab.homepage.enable;
      defaultText = lib.literalExpression "config.homelab.radarr.enable && config.homelab.homepage.enable";
    };
  };
  imports = [
    inputs.setup-secrets.nixosModules.default
    inputs.homelab-shared.nixosModules.homepage
    self.nixosModules.homepage
  ];
  config = lib.mkIf cfg.enable {
    setup-secrets.destinations = [
      (hllib.setup-secrets.kubeSecretDestination pkgs {
        logPrefix = "Homepage (RADARR_API_KEY)";
        namespace = "homepage";
        name = "radarr-api-key";
        data.HOMEPAGE_VAR_RADARR_API_KEY = "RADARR_API_KEY";
      })
    ];
    homelab.homepage = {
      sections.Media.enable = lib.mkDefault true;
      services.Media.Radarr = {
        enable = lib.mkDefault true;
        icon = "radarr.png";
        description = "Movie library manager";
        href = "https://radarr.${config.homelab.workloads.domain}";
        widgets = [
          {
            type = "radarr";
            url = "http://radarr.radarr:7878";
            key = "{{HOMEPAGE_VAR_RADARR_API_KEY}}";
          }
        ];
      };
      envFrom = [ { secretRef.name = "radarr-api-key"; } ];
    };
    homelab.kubernetes.submodules.instances.homepage.args.allowEgress = [ "radarr" ];
  };
}
