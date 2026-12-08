let
  cloud = import ./cloud-endpoint.nix;
in
{
  client_id = cloud.clientId;
  client_name = "Cloud115 MCP (ChatGPT)";
  public = true;
  authorization_policy = "cloud115-owner";
  claims_policy = "cloud115-mcp";
  lifespan = "mcp-readonly";
  require_pkce = true;
  pkce_challenge_method = "S256";
  token_endpoint_auth_method = "none";
  redirect_uris = [ "https://chatgpt.com/connector_platform_oauth_redirect" ];
  audience = [ cloud.resource ];
  requested_audience_mode = "implicit";
  scopes = [ "openid" "profile" "email" "offline_access" cloud.scope ];
  grant_types = [ "authorization_code" "refresh_token" ];
  response_types = [ "code" ];
  access_token_signed_response_alg = "RS256";
}
