# The notification targets Sonarr and Radarr are set up with. A target registers itself here; each of them creates or
# updates every enabled entry through its API, for the events it sends, and may reach its workloads
{
  homelab.features.notification-targets =
    { lib, ... }:
    {
      options.homelab.notificationTargets = lib.mkOption {
        description = ''
          Notification targets of Sonarr and Radarr, by the name the connection gets in each of them. A connection of that
          name is updated; without one, a connection of the same implementation and a name not in this set is taken over.
        '';
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              enable = lib.mkOption {
                description = "Whether Sonarr and Radarr are set up with the target.";
                type = lib.types.bool;
                default = true;
              };
              implementation = lib.mkOption {
                description = "Implementation of the target in the arr API.";
                type = lib.types.str;
                example = "PlexServer";
              };
              configContract = lib.mkOption {
                description = "Settings contract of the implementation in the arr API.";
                type = lib.types.str;
                example = "PlexServerSettings";
              };
              fields = lib.mkOption {
                description = "Settings fields of the target, the same in every arr.";
                type = lib.types.attrsOf lib.types.anything;
                default = { };
                example = {
                  host = "plex.plex";
                  port = 32400;
                  updateLibrary = true;
                };
              };
              secretFields = lib.mkOption {
                description = "Settings fields holding a secret, as field name to setup-secrets source.";
                type = lib.types.attrsOf lib.types.str;
                default = { };
                example = {
                  authToken = "PLEX_API_KEY";
                };
              };
              egress = lib.mkOption {
                description = "Workloads the arrs reach the target through.";
                type = lib.types.listOf lib.types.str;
                example = [ "plex" ];
              };
            };
          }
        );
        default = { };
      };
    };
}
