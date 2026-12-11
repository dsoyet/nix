rec {
  host = "sin.dsoleaf.top";
  path = "/mcp";
  resource = "https://${host}${path}";
  issuer = "https://dsoleaf.top/auth";
  clientId = "trading-ovh-chatgpt";
  scope = "trading:read";
  previewScope = "trading:preview";
  orderScopes = [ previewScope "trading:submit" "trading:cancel" ];
}
