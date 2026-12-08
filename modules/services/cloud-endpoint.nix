rec {
  host = "sha.dsoleaf.top";
  path = "/mcp/cloud";
  resource = "https://${host}${path}";
  issuer = "https://dsoleaf.top/auth";
  clientId = "cloud-chatgpt";
  scope = "cloud115:manage";
}
