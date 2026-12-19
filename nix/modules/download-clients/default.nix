# The download clients Sonarr, Radarr and Prowlarr are set up with. A client registers itself here; each of them
# creates or updates every enabled entry through its API, mounts the volume of the entry and may reach its workloads
{
  homelab.features.download-clients =
    { lib, ... }:
    {
      options.homelab.downloadClients = lib.mkOption {
        description = ''
          Download clients of Sonarr, Radarr and Prowlarr, by the name the entry gets in each of them. An entry of that
          name is updated; without one, an entry of the same implementation and a name not in this set is taken over.
        '';
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              enable = lib.mkOption {
                description = "Whether Sonarr, Radarr and Prowlarr are set up with the client.";
                type = lib.types.bool;
                default = true;
              };
              implementation = lib.mkOption {
                description = "Implementation of the client in the arr API.";
                type = lib.types.str;
                example = "Sabnzbd";
              };
              configContract = lib.mkOption {
                description = "Settings contract of the implementation in the arr API.";
                type = lib.types.str;
                example = "SabnzbdSettings";
              };
              protocol = lib.mkOption {
                description = "Protocol of the client.";
                type = lib.types.enum [
                  "torrent"
                  "usenet"
                ];
              };
              host = lib.mkOption {
                description = "Host the arrs reach the client at.";
                type = lib.types.str;
                example = "sabnzbd.sabnzbd";
              };
              port = lib.mkOption {
                description = "Port the arrs reach the client at.";
                type = lib.types.port;
              };
              priority = lib.mkOption {
                description = "Priority of the client in the arrs, which send to the clients of the lowest number.";
                type = lib.types.ints.positive;
                default = 1;
              };
              fields = lib.mkOption {
                description = "Settings fields of the client, the same in every arr.";
                type = lib.types.attrsOf lib.types.anything;
                default = { };
                example = {
                  destination = "/torrents/";
                };
              };
              fieldsFor = lib.mkOption {
                description = "Settings fields that differ per arr, from the facts the arr states in `homelab.arrs`.";
                type = lib.types.functionTo (lib.types.attrsOf lib.types.anything);
                default = _: { };
                defaultText = lib.literalExpression "arr: { }";
                example = lib.literalExpression "arr: { \${arr.categoryField} = arr.category; }";
              };
              secretFields = lib.mkOption {
                description = "Settings fields holding a secret, as field name to setup-secrets source.";
                type = lib.types.attrsOf lib.types.str;
                default = { };
                example = {
                  apiKey = "SABNZBD_API_KEY";
                };
              };
              egress = lib.mkOption {
                description = "Workloads the arrs reach the client through.";
                type = lib.types.listOf lib.types.str;
                example = [ "sabnzbd" ];
              };
              volume = lib.mkOption {
                description = "Volume the client downloads to, mounted into Sonarr and Radarr to import from.";
                type = lib.types.nullOr (
                  lib.types.submodule {
                    options = {
                      mountPath = lib.mkOption {
                        description = "Path of the volume in the containers of the arrs.";
                        type = lib.types.str;
                        example = "/usenet";
                      };
                      source = lib.mkOption {
                        description = "Source of the volume, as on the pod spec.";
                        type = lib.types.attrsOf lib.types.anything;
                      };
                    };
                  }
                );
                default = null;
              };
            };
          }
        );
        default = { };
      };
    };
}
