{ inputs, self, ... }:
{ lib, config, ... }:
{
  imports = [
    inputs.homelab-shared.nixosModules.homepage-contract
    self.nixosModules.homepage
  ];
  config = lib.mkIf config.homelab.prowlarr.enable {
    homelab.homepage = {
      sections.Media.enable = lib.mkDefault true;
      services.Media.Prowlarr = {
        enable = lib.mkDefault true;
        icon = "prowlarr.png";
        description = "Index scraper";
        href = "https://prowlarr.${config.homelab.workloads.domain}";
        widgets = [
          {
            type = "prowlarr";
            url = "http://prowlarr.prowlarr:9696";
            key = "{{HOMEPAGE_VAR_PROWLARR_API_KEY}}";
          }
        ];
        egress = [ "prowlarr" ];
        secrets.prowlarr-api-key.data.HOMEPAGE_VAR_PROWLARR_API_KEY = "PROWLARR_API_KEY";
      };
    };
  };
}
