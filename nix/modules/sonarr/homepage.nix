{ inputs, self, ... }:
{ lib, config, ... }:
{
  imports = [
    inputs.homelab-shared.nixosModules.homepage-contract
    self.nixosModules.homepage
  ];
  config = lib.mkIf config.homelab.sonarr.enable {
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
        egress = [ "sonarr" ];
        secrets.sonarr-api-key.data.HOMEPAGE_VAR_SONARR_API_KEY = "SONARR_API_KEY";
      };
    };
  };
}
