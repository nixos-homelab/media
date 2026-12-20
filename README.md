# nixos-homelab-media

A self-hosted media stack on top of [nixos-homelab](https://github.com/nixos-homelab/shared):
Plex plus the usual *Arr suite for automated acquisition, wired together
with API keys and download-client registrations handled automatically.

For the full list of module options, see [the documentation](https://nixos-homelab.github.io/media/), under Options.

## Setup

```nix
{
  inputs = {
    ...
    homelab-media = {
      url = "github:nixos-homelab/media";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    homelab-storage = {
      url = "github:nixos-homelab/storage";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ...
  };
}
```

A host sets what the setup of [nixos-homelab](https://github.com/nixos-homelab/shared#setup)
names. Each workload below needs what its block shows, and a host copies the
blocks of the workloads it runs.

A host that runs Sonarr adds the PostgreSQL implementation of
[nixos-homelab-storage](https://github.com/nixos-homelab/storage), which holds
the state of Sonarr:

```nix
{ inputs, ... }:
{
  imports = [
    inputs.homelab-media.nixosModules.sonarr
    inputs.homelab-storage.nixosModules.postgresql
  ];
}
```

A host that runs Radarr adds the same PostgreSQL implementation:

```nix
{ inputs, ... }:
{
  imports = [
    inputs.homelab-media.nixosModules.radarr
    inputs.homelab-storage.nixosModules.postgresql
  ];
}
```

A host that runs Prowlarr adds it too:

```nix
{ inputs, ... }:
{
  imports = [
    inputs.homelab-media.nixosModules.prowlarr
    inputs.homelab-storage.nixosModules.postgresql
  ];
}
```

A host that runs Plex permits the unfree package `plexmediaserver`:

```nix
{ inputs, ... }:
{
  imports = [ inputs.homelab-media.nixosModules.plex ];
  nixpkgs.config.allowUnfreePackages = [ "plexmediaserver" ];
}
```

A host that runs SABnzbd permits the unfree package `unrar`:

```nix
{ inputs, ... }:
{
  imports = [ inputs.homelab-media.nixosModules.sabnzbd ];
  nixpkgs.config.allowUnfreePackages = [ "unrar" ];
}
```

Importing a module turns its workload on; `homelab.<name>.enable = false` turns it off.

## Modules

- **plex**: Plex Media Server.
- **sonarr** / **radarr**: TV and movie collection management.
- **prowlarr**: indexer management, auto-registered with Sonarr/Radarr, which
  may reach Prowlarr in turn.
- **flood**: web UI and download client for `rtorrent`, auto-registered
  with Sonarr/Radarr/Prowlarr.
- **rtorrent**: the torrent daemon `flood` drives, routed through the
  `privacy-vpn` of `homelab-networking` where the host imports it.
- **sabnzbd**: Usenet download client, auto-registered the same way as
  `flood` and routed the same way as `rtorrent`.
- **flaresolverr**: solves Cloudflare challenges for Prowlarr, registered as
  its indexer proxy under the tag `flaresolverr`. Give that tag to the
  indexers behind Cloudflare.
- **arrs**: what Sonarr, Radarr and Prowlarr state about themselves
  (`homelab.arrs`), read by the download clients, Prowlarr and Plex.
- **download-clients**: the download clients the *Arrs are set up with
  (`homelab.downloadClients`); a client registers itself here.
- **indexer-proxies**: the indexer proxies Prowlarr is set up with
  (`homelab.indexerProxies`); a proxy registers itself here.
- **notification-targets**: the notification targets Sonarr and Radarr
  are set up with (`homelab.notificationTargets`); a target registers
  itself here.
- **homepage**: the layout of the Media section of homepage
  (`homelab.homepage.sections.Media`), against the homepage contract of
  `homelab-shared`.
- **servarr-logs**: the log format of Sonarr, Radarr and Prowlarr, which
  Alloy parses their lines by (`homelab.alloy.logs.formats.servarr`).

## Metrics

With `homelab-monitoring`'s Alloy enabled, Plex, Sonarr, Radarr, Prowlarr,
SABnzbd and rtorrent get scraped through an exporter in their pod
([exportarr](https://github.com/onedr0p/exportarr) for the *Arrs and SABnzbd,
[prometheus-plex-exporter](https://github.com/jsclayton/prometheus-plex-exporter),
[rtorrent_exporter](https://github.com/thde/rtorrent_exporter)). The exporters
read the API keys and the Plex token from the apps' own data volumes, so there
is nothing to configure. Flood has no exporter.
