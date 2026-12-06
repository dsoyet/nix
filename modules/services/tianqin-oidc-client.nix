{
  client_id = "tianqin-chatgpt";
  client_name = "Private Tianqin MCP (ChatGPT)";
  public = true;
  authorization_policy = "tianqin-owner";
  require_pkce = true;
  pkce_challenge_method = "S256";
  token_endpoint_auth_method = "none";
  redirect_uris = [
    "https://chatgpt.com/connector_platform_oauth_redirect"
    "https://chatgpt.com/aip/plugin/oauth/callback"
  ];
  audience = [ "https://dsoleaf.top/mcp/tianqin" ];
  requested_audience_mode = "implicit";
  scopes = [ "openid" "profile" "email" "offline_access" "tianqin:read" ];
  grant_types = [ "authorization_code" "refresh_token" ];
  response_types = [ "code" ];
  access_token_signed_response_alg = "RS256";
}
