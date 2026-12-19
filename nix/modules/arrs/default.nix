# What Sonarr, Radarr and Prowlarr state about themselves: each enabled arr sets its entry, and the download clients
# (the fields of a registered client, the categories a client creates) and Prowlarr (its applications) read them
{ ... }:
{ lib, ... }:
{
  # https://github.com/hercules-ci/flake-parts/pull/251
  key = "${toString __curPos.file}#modules.nixos.arrs";
  options.homelab.arrs = lib.mkOption {
    description = "The enabled arrs, by name.";
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        {
          options = {
            enable = lib.mkOption {
              description = "Whether the download clients and notification targets are set up for the arr, and Prowlarr registers it if it is an application.";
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
                      description = "Workloads Prowlarr reaches the arr through.";
                      type = lib.types.listOf lib.types.str;
                      example = [ "sonarr" ];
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
}
