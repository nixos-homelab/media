{ inputs, ... }:
{
  pkgs,
  lib,
  config,
  ...
}:
with builtins;
let
  cfg = config.homelab.plex;
  hllib = inputs.homelab-shared.lib;
  # The library sections: the root folders of the app that lie in a volume of Plex, where it sees them at the same path
  inPlexVolume =
    path:
    lib.any (mount: lib.hasPrefix "${lib.removeSuffix "/" mount}/" "${path}/") (attrNames cfg.volumes);
  libraries = lib.mapAttrs (
    name: spec:
    let
      rootFolders = config.homelab.${name}.rootFolders;
      locations = filter inPlexVolume rootFolders;
      available = cfg.enable && config.homelab.${name}.enable;
    in
    {
      inherit (spec) name language;
      inherit locations available;
      enable = available && spec.enable && locations != [ ];
      outside = lib.filter (path: !inPlexVolume path) rootFolders;
    }
    // (
      {
        sonarr = {
          type = "show";
          agent = "tv.plex.agents.series";
          scanner = "Plex TV Series";
        };
        radarr = {
          type = "movie";
          agent = "tv.plex.agents.movie";
          scanner = "Plex Movie";
        };
      }
      .${name}
    )
  ) (lib.mapAttrs (_: i: i.library) cfg.integrations);
  enabledLibraries = lib.filterAttrs (_: library: library.enable) libraries;
  # Creates the section unless one has any of its folders already. Never changes or removes a section
  librarySetup =
    library:
    let
      query = lib.join "&" (
        [
          "name=${lib.escapeURL library.name}"
          "type=${library.type}"
          "agent=${library.agent}"
          "scanner=${lib.escapeURL library.scanner}"
          "language=${library.language}"
        ]
        ++ map (path: "location=${lib.escapeURL path}") library.locations
      );
    in
    ''
      plex() {
        local method=$1 path=$2
        curl --insecure -sfX "$method" "https://plex.plex:32400$path" \
          -H 'Accept: application/json' \
          -H "X-Plex-Token: ''${PLEX_API_KEY:?}"
      }
      sections=$(plex GET /library/sections)
      present=$(jq -r --argjson wanted ${lib.escapeShellArg (toJSON library.locations)} \
        '[.MediaContainer.Directory[]?.Location[]?.path | rtrimstr("/")] as $have
          | $wanted[] | select(rtrimstr("/") as $p | $have | index($p))' <<<"$sections")
      if [[ -n $present ]]; then
        echo "Plex has a library section with $present already, leaving the sections as they are" >&2
      else
        plex POST ${lib.escapeShellArg "/library/sections?${query}"} >/dev/null
        echo "Created the Plex library section ${library.name}" >&2
      fi
    '';
in
{
  options.homelab.plex.integrations = {
    sonarr = {
      library = {
        enable = lib.mkOption {
          description = ''
            Whether to create a library section for the root folders of Sonarr (`homelab.sonarr.rootFolders`) that lie
            in a volume of Plex. It is created only while no section has any of them; sections are never changed or
            removed.
          '';
          type = lib.types.bool;
          default = true;
        };
        name = lib.mkOption {
          description = "Name of the library section.";
          type = lib.types.str;
          default = "TV Shows";
        };
        language = lib.mkOption {
          description = "Language of the library section, as a code like `en-US`.";
          type = lib.types.str;
          default = "en-US";
        };
      };
    };

    radarr = {
      library = {
        enable = lib.mkOption {
          description = ''
            Whether to create a library section for the root folders of Radarr (`homelab.radarr.rootFolders`) that lie
            in a volume of Plex. It is created only while no section has any of them; sections are never changed or
            removed.
          '';
          type = lib.types.bool;
          default = true;
        };
        name = lib.mkOption {
          description = "Name of the library section.";
          type = lib.types.str;
          default = "Movies";
        };
        language = lib.mkOption {
          description = "Language of the library section, as a code like `en-US`.";
          type = lib.types.str;
          default = "en-US";
        };
      };
    };

  };
  config = {
    warnings = lib.concatLists (
      lib.mapAttrsToList (
        name: library:
        lib.optional (library.available && library.outside != [ ])
          "homelab.plex: no volume of Plex holds the ${name} root folders ${toString library.outside}, so its library section leaves them out"
      ) libraries
    );
    setup-secrets.destinations = [
      (hllib.setup-secrets.kubeSecretDestination pkgs {
        # As the manifests below: without a library section to create there is nothing to store
        enable = enabledLibraries != { };
        logPrefix = "Plex integration keys";
        namespace = "plex";
        name = "api-keys";
        data.PLEX_API_KEY = "PLEX_API_KEY";
      })
    ];
    homelab.kubernetes = lib.mkIf (enabledLibraries != { }) {
      submodules.instances.plex.config.submodules.instances = lib.mapAttrs' (
        name: library:
        lib.nameValuePair "integrate-${name}" {
          submodule = "script";
          args = {
            script = "set -eo pipefail\n" + librarySetup library;
            allowEgress = [ "plex" ];
            container.envFrom = [ { secretRef.name = "api-keys"; } ];
          };
        }
      ) enabledLibraries;
    };
  };
}
