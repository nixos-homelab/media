# The arrs of homelab.arrs with a library, made into library sections of Plex through its API by a job that runs again
# when they change
{ inputs, self, ... }:
{
  homelab.features.plex =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      cfg = config.homelab.plex;
      hllib = inputs.homelab-shared.lib;
      # Plex sees a root folder at the same path when one of its volumes holds it
      inPlexVolume =
        path:
        lib.any (mount: lib.hasPrefix "${lib.removeSuffix "/" mount}/" "${path}/") (
          lib.attrNames cfg.volumes
        );
      withLibrary = lib.filterAttrs (_: arr: arr.library != null) (self.lib.integration.arrsOf config);
      entries = lib.concatLists (
        lib.mapAttrsToList (
          name: arr:
          let
            inherit (arr) library;
            settings = cfg.libraries.${name};
            locations = lib.filter inPlexVolume library.rootFolders;
            query = lib.join "&" (
              [
                "name=${lib.escapeURL settings.name}"
                "type=${library.type}"
                "agent=${library.agent}"
                "scanner=${lib.escapeURL library.scanner}"
                "language=${settings.language}"
              ]
              ++ map (path: "location=${lib.escapeURL path}") locations
            );
          in
          lib.optional (locations != [ ]) {
            inherit (settings) name;
            inherit locations;
            path = "/library/sections?${query}";
          }
        ) (self.lib.integration.librariesOf config)
      );
    in
    {
      options.homelab.plex.libraries = lib.mkOption {
        description = ''
          The arrs of `homelab.arrs` with a library, by name, that Plex makes a library section of: of their root folders
          that lie in a volume of Plex. A section is created only while no section has any of them; sections are never
          changed or removed.
        '';
        type = lib.types.attrsOf (
          lib.types.submodule (
            { name, ... }:
            {
              options = {
                enable = lib.mkOption {
                  description = "Whether Plex makes a library section of the arr.";
                  type = lib.types.bool;
                  default = true;
                };
                name = lib.mkOption {
                  description = "Name of the library section.";
                  type = lib.types.str;
                  default =
                    {
                      movie = "Movies";
                      show = "TV Shows";
                    }
                    .${config.homelab.arrs.${name}.library.type};
                  defaultText = lib.literalMD "`Movies` for a library of type `movie`, `TV Shows` for `show`";
                };
                language = lib.mkOption {
                  description = "Language of the library section, as a code like `en-US`.";
                  type = lib.types.str;
                  default = "en-US";
                };
              };
            }
          )
        );
        default = { };
        example.sonarr = {
          name = "Series";
          language = "da-DK";
        };
      };
      config = lib.mkIf cfg.enable {
        homelab.plex.libraries = lib.mapAttrs (_: _: { }) withLibrary;
        warnings = lib.concatLists (
          lib.mapAttrsToList (
            name: arr:
            let
              outside = lib.filter (path: !inPlexVolume path) arr.library.rootFolders;
            in
            lib.optional (outside != [ ])
              "homelab.plex: no volume of Plex holds the ${name} root folders ${toString outside}, so its library section leaves them out"
          ) withLibrary
        );
        setup-secrets.destinations = [
          (hllib.setup-secrets.kubeSecretDestination pkgs {
            enable = entries != [ ];
            logPrefix = "Plex library keys";
            namespace = "plex";
            name = "library-keys";
            data.PLEX_API_KEY = "PLEX_API_KEY";
          })
        ];
        homelab.kubernetes = lib.mkIf (entries != [ ]) {
          submodules.instances.plex.config.submodules.instances.libraries = {
            submodule = "script";
            args = {
              waitForHttp = "http://plex.plex:32400/identity";
              script = builtins.readFile ./libraries.sh + ''
                libraries ${lib.escapeShellArg (builtins.toJSON entries)}
              '';
              allowEgress = [ "plex" ];
              container.envFrom = [ { secretRef.name = "library-keys"; } ];
            };
          };
        };
      };
    };
}
