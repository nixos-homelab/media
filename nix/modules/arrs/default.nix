# What Sonarr, Radarr and Prowlarr state about themselves: each enabled arr sets its entry, and the download clients
# (the fields of a registered client, the categories a client creates), Prowlarr (its applications) and Plex (its
# library sections) read them
{
  homelab.features.arrs =
    { lib, ... }:
    {
      options.homelab.arrs = lib.mkOption {
        description = "The enabled arrs, by name.";
        type = lib.types.attrsOf (
          lib.types.submodule (
            { name, ... }:
            {
              options = {
                enable = lib.mkOption {
                  description = "Whether the download clients and notification targets are set up for the arr, Prowlarr registers it if it is an application, and Plex makes a library section of it if it has a library.";
                  type = lib.types.bool;
                  default = true;
                };
                name = lib.mkOption {
                  description = "Name of the arr.";
                  type = lib.types.str;
                  default = name;
                  defaultText = lib.literalMD "the attribute name";
                  readOnly = true;
                };
                category = lib.mkOption {
                  description = "Category the arr files its downloads under in a download client.";
                  type = lib.types.str;
                  example = "tv";
                };
                categoryField = lib.mkOption {
                  description = "Settings field the arr keeps the category of a download client in.";
                  type = lib.types.str;
                  example = "tvCategory";
                };
                application = lib.mkOption {
                  description = "How Prowlarr registers the arr as an application, or null for an arr that is none.";
                  type = lib.types.nullOr (
                    lib.types.submodule {
                      options = {
                        implementation = lib.mkOption {
                          description = "Implementation of the application in the Prowlarr API.";
                          type = lib.types.str;
                          example = "Sonarr";
                        };
                        configContract = lib.mkOption {
                          description = "Settings contract of the implementation in the Prowlarr API.";
                          type = lib.types.str;
                          example = "SonarrSettings";
                        };
                        url = lib.mkOption {
                          description = "URL Prowlarr reaches the arr at.";
                          type = lib.types.str;
                          example = "http://sonarr.sonarr:8989";
                        };
                        secretFields = lib.mkOption {
                          description = "Settings fields holding a secret, as field name to setup-secrets source.";
                          type = lib.types.attrsOf lib.types.str;
                          default = { };
                          example = {
                            apiKey = "SONARR_API_KEY";
                          };
                        };
                        egress = lib.mkOption {
                          description = "Workloads of the arr, which Prowlarr reaches and which reach Prowlarr.";
                          type = lib.types.listOf lib.types.str;
                          example = [ "sonarr" ];
                        };
                      };
                    }
                  );
                  default = null;
                };
                library = lib.mkOption {
                  description = "The library section Plex makes of the root folders of the arr, or null for an arr that has none.";
                  type = lib.types.nullOr (
                    lib.types.submodule {
                      options = {
                        type = lib.mkOption {
                          description = "Type of the library section in the Plex API.";
                          type = lib.types.enum [
                            "movie"
                            "show"
                          ];
                        };
                        agent = lib.mkOption {
                          description = "Metadata agent of the library section in the Plex API.";
                          type = lib.types.str;
                          example = "tv.plex.agents.series";
                        };
                        scanner = lib.mkOption {
                          description = "Scanner of the library section in the Plex API.";
                          type = lib.types.str;
                          example = "Plex TV Series";
                        };
                        rootFolders = lib.mkOption {
                          description = "Root folders the arr keeps its media in, as paths in its container.";
                          type = lib.types.listOf lib.types.str;
                          default = [ ];
                          example = [ "/mnt/media/tvshows" ];
                        };
                      };
                    }
                  );
                  default = null;
                };
              };
            }
          )
        );
        default = { };
      };
    };
}
