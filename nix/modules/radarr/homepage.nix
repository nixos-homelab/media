{
  homelab.features.radarr = import ../_api-key-tile.nix {
    app = "radarr";
    title = "Radarr";
    description = "Movie library manager";
    port = 7878;
  };
}
