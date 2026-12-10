rec {
  host = "sha.dsoleaf.top";
  path = "/mcp/trading";
  resource = "https://${host}${path}";
  issuer = "https://dsoleaf.top/auth";
  clientId = "trading-cn-chatgpt";
  scope = "trading-cn:read";
  orderScopes = [ "order:preview" "order:submit" "order:cancel" ];
}
