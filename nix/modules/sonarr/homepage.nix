{ inputs, self, ... }:
{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.homelab.homepage.integrations.sonarr;
  hllib = inputs.homelab-shared.lib;
in
{
  options.homelab.homepage.integrations.sonarr = {
    enable = lib.mkOption {
      description = "integration of sonarr with homepage";
      type = lib.types.bool;
      default = config.homelab.sonarr.enable && config.homelab.homepage.enable;
      defaultText = lib.literalExpression "config.homelab.sonarr.enable && config.homelab.homepage.enable";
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
        logPrefix = "Homepage (SONARR_API_KEY)";
        namespace = "homepage";
        name = "sonarr-api-key";
        data.HOMEPAGE_VAR_SONARR_API_KEY = "SONARR_API_KEY";
      })
    ];
    homelab.homepage = {
      sections.Media.enable = lib.mkDefault true;
      services.Media.Sonarr = {
        enable = lib.mkDefault true;
        icon = "sonarr.png";
        description = "TV Show library manager";
        href = "https://sonarr.${config.homelab.workloads.domain}";
        widgets = [
          {
            type = "sonarr";
            url = "http://sonarr.sonarr:8989";
            key = "{{HOMEPAGE_VAR_SONARR_API_KEY}}";
          }
        ];
      };
      envFrom = [ { secretRef.name = "sonarr-api-key"; } ];
    };
    homelab.kubernetes.submodules.instances.homepage.args.allowEgress = [ "sonarr" ];
  };
}
