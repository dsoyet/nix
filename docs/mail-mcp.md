# Shanghai Mail MCP

The service is exposed at https://sha.dsoleaf.top/mcp/mail. It uses
the existing Authelia issuer and the mail-chatgpt public OAuth client
with PKCE S256. This client has its own resource, audience and scope
definitions. Authelia permits the standard `email` scope because ChatGPT
requests it alongside the MCP scopes. Mail authorization still requires
the dedicated mail scopes and the account's explicit permissions.
The account-level configuration controls which OAuth scopes
are effective for each account. The active QQ configuration omits the
permanent purge permission.

The Mail MCP package is pinned to the dsoyet/email repository. The
mail-mcp systemd service binds loopback on port 18867. Its service state
and private SQLite WAL database are in /var/lib/mail-mcp. Its packaged
Python environment is built offline from wheels pinned by uv.lock. Caddy forwards the
public MCP path and authenticated attachment-download path.

The Shanghai SOPS file contains the account configuration and QQ
authorization code. systemd delivers those fields separately through
LoadCredential. The control-plane Vault holds the original record.
Production starts using the Shanghai age identity and its encrypted
configuration.

After deployment check the loopback /readyz endpoint, public resource
metadata, an unauthenticated 401, and an authenticated MCP tool call.
Use explicitly approved test addresses for live mail delivery tests.
Retain the SQLite delivery journal during rollbacks and maintain
encrypted backups of the private service state.

[Mail MCP operations](https://github.com/dsoyet/email/blob/f2f18e851c3ac09c34bc3fcaf3ab3af863eca4cf/docs/operations.md)
