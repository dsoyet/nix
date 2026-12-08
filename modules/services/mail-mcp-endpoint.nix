rec {
  host = "sha.dsoleaf.top";
  path = "/mcp/mail";
  resource = "https://${host}${path}";
  issuer = "https://dsoleaf.top/auth";
  clientId = "mail-chatgpt";
  scopes = [ "mail:read" "mail:send" "mail:draft" "mail:modify" "mail:folder" "mail:delete" "mail:purge" ];
}
