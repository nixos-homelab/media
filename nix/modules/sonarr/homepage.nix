{
  homelab.features.sonarr = import ../_api-key-tile.nix {
    app = "sonarr";
    title = "Sonarr";
    description = "TV Show library manager";
    port = 8989;
  };
}
