# The tile of an app in the Media section of homepage, with the widget of the same type, which reads the app's API with
# its API key. `app` is the module, its namespace and its Service, which serves on `port`
{
  app,
  title,
  description,
  port,
}:
{ lib, config, ... }:
let
  var = "HOMEPAGE_VAR_${lib.toUpper app}_API_KEY";
in
{
  config = lib.mkIf config.homelab.${app}.enable {
    homelab.homepage = {
      sections.Media.enable = lib.mkDefault true;
      services.Media.${title} = {
        enable = lib.mkDefault true;
        icon = "${app}.png";
        inherit description;
        href = "https://${app}.${config.homelab.workloads.domain}";
        widgets = [
          {
            type = app;
            url = "http://${app}.${app}:${toString port}";
            key = "{{${var}}}";
          }
        ];
        egress = [ app ];
        secrets."${app}-api-key".data.${var} = "${lib.toUpper app}_API_KEY";
      };
    };
  };
}
