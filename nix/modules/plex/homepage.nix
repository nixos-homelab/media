{
  homelab.features.plex =
    { lib, config, ... }:
    {
      config = lib.mkIf config.homelab.plex.enable {
        homelab.homepage = {
          sections.Media.enable = lib.mkDefault true;
          services.Media.Plex = {
            enable = lib.mkDefault true;
            icon = "plex.png";
            description = "Media center";
            href = "https://plex.${config.homelab.workloads.domain}";
            widgets = [
              {
                type = "plex";
                url = "https://plex.plex:32400";
                fields = [
                  "streams"
                  "movies"
                  "tv"
                ];
                key = "{{HOMEPAGE_VAR_PLEX_API_KEY}}";
              }
            ];
            egress = [ "plex" ];
            secrets.plex-api-key.data.HOMEPAGE_VAR_PLEX_API_KEY = "PLEX_API_KEY";
          };
        };
      };
    };
}
