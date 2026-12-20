{
  homelab.features.prowlarr = import ../_api-key-tile.nix {
    app = "prowlarr";
    title = "Prowlarr";
    description = "Index scraper";
    port = 9696;
  };
}
