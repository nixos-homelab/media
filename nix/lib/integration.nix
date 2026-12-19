{ lib, ... }:
with builtins;
rec {
  /**
    Uppercase the first character of `s`, leaving the rest unchanged. An
    empty string is returned as-is.

    # Arguments

    `s` (`String`): The string to capitalize

    # Example

    ```nix
    capitalize "sonarr"
    => "Sonarr"
    ```
  */
  capitalize = s: if s == "" then s else lib.toUpper (substring 0 1 s) + substring 1 (-1) s;
  /**
    The enabled entries of `homelab.arrs`: the arrs the download clients
    are set up for, Prowlarr registers if they are applications, and Plex
    makes library sections of if they have a library.

    # Arguments

    `config` (`AttrSet`): The NixOS configuration

    # Example

    ```nix
    integration.arrsOf config
    => { sonarr = { name = "sonarr"; category = "tv"; ... }; }
    ```
  */
  arrsOf = config: lib.filterAttrs (_: arr: arr.enable) config.homelab.arrs;
  /**
    The download clients of `homelab.downloadClients` an arr is set up
    with: those enabled, less those it turns off in
    `homelab.<app>.downloadClients`, and none when its entry in
    `homelab.arrs` is missing or disabled.

    # Arguments

    `config` (`AttrSet`): The NixOS configuration

    `app` (`String`): Name of the arr

    # Example

    ```nix
    integration.downloadClientsOf config "sonarr"
    => { SABnzbd = { implementation = "Sabnzbd"; ... }; }
    ```
  */
  downloadClientsOf =
    config: app:
    lib.optionalAttrs (arrsOf config ? ${app}) (
      lib.filterAttrs (
        name: client: client.enable && config.homelab.${app}.downloadClients.${name}.enable or true
      ) config.homelab.downloadClients
    );
  /**
    The arrs Prowlarr registers as applications: the enabled entries of
    `homelab.arrs` that have an `application`, less those it turns off in
    `homelab.prowlarr.applications`.

    # Arguments

    `config` (`AttrSet`): The NixOS configuration

    # Example

    ```nix
    integration.applicationsOf config
    => { sonarr = { name = "sonarr"; application = { implementation = "Sonarr"; ... }; ... }; }
    ```
  */
  applicationsOf =
    config:
    lib.filterAttrs (
      name: arr: arr.application != null && config.homelab.prowlarr.applications.${name}.enable or true
    ) (arrsOf config);
  /**
    The arrs Plex makes library sections of: the enabled entries of
    `homelab.arrs` that have a `library`, less those it turns off in
    `homelab.plex.libraries`.

    # Arguments

    `config` (`AttrSet`): The NixOS configuration

    # Example

    ```nix
    integration.librariesOf config
    => { sonarr = { name = "sonarr"; library = { type = "show"; ... }; ... }; }
    ```
  */
  librariesOf =
    config:
    lib.filterAttrs (
      name: arr: arr.library != null && config.homelab.plex.libraries.${name}.enable or true
    ) (arrsOf config);
  /**
    The indexer proxies of `homelab.indexerProxies` Prowlarr is set up
    with: those enabled, less those it turns off in
    `homelab.prowlarr.indexerProxies`.

    # Arguments

    `config` (`AttrSet`): The NixOS configuration

    # Example

    ```nix
    integration.indexerProxiesOf config
    => { FlareSolverr = { implementation = "FlareSolverr"; tag = "flaresolverr"; ... }; }
    ```
  */
  indexerProxiesOf =
    config:
    lib.filterAttrs (
      name: proxy: proxy.enable && config.homelab.prowlarr.indexerProxies.${name}.enable or true
    ) config.homelab.indexerProxies;
  /**
    The notification targets of `homelab.notificationTargets` an arr is
    set up with: those enabled, less those it turns off in
    `homelab.<app>.notificationTargets`, and none when its entry in
    `homelab.arrs` is missing or disabled.

    # Arguments

    `config` (`AttrSet`): The NixOS configuration

    `app` (`String`): Name of the arr

    # Example

    ```nix
    integration.notificationTargetsOf config "sonarr"
    => { "Plex Media Server" = { implementation = "PlexServer"; ... }; }
    ```
  */
  notificationTargetsOf =
    config: app:
    lib.optionalAttrs (arrsOf config ? ${app}) (
      lib.filterAttrs (
        name: target: target.enable && config.homelab.${app}.notificationTargets.${name}.enable or true
      ) config.homelab.notificationTargets
    );
}
