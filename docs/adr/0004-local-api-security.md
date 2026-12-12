# ADR-0004: Local API security: loopback only, one local account, no anonymous endpoints

- **Status:** Proposed (2026-12-12); settles decision D7 ("local API security")

## Context

The daemon serves an HTTP API on the user's machine. Its clients are the desktop window, the CLI
and the browser extension's native host (ADR-0001). Anything else that can reach that API could
start downloads that write files, so the API must answer only those clients.

Loopback alone is not enough. Any web page the user opens can send requests to `127.0.0.1`, and
spikes S3 and S4 and a check on Jac 0.40.3 (`~/jdm-spikes/adr0004`) showed what Jac does with them:

| Behaviour | Result |
| --- | --- |
| Default bind | `0.0.0.0` (the LAN). `[serve] host = "127.0.0.1"` binds loopback; `[apps.daemon.serve] host` is ignored (S3) |
| Default CORS | `Access-Control-Allow-Origin: *`. With `[serve] cors_origins` set, other origins get no `Allow-Origin` |
| `def:pub` function called with `Content-Type: text/plain` (no preflight) | runs (S3; again on 0.40.3) |
| `def:protect` function without a token | 401 |
| Request with `Host: evil.example` | answered: there is no allowed-hosts setting, so DNS rebinding works |
| `/user/register` with a `text/plain` body | 422 |
| Registration with `[serve.auth.registration] enabled = false` | `403 REGISTRATION_CLOSED`; `JAC_SERVE_AUTH_REGISTRATION_ENABLED=1` opens it for one run |
| API keys (`/api-key/create`) | accepted only by webhook endpoints, not by functions or walkers |
| Tokens | JWT, `[serve.auth] token_ttl_days = 7` by default |

A request carrying an `Authorization` header always needs a CORS preflight, and a hostile origin
fails it. A page that rebinds its domain to `127.0.0.1` passes CORS but still has no token. So the
token is the protection, and every endpoint must need one.

Jac has no supported way to create a user while registration and the admin portal are off (a
logged Jac candidate). The admin portal adds an admin account and a web UI to the attack surface,
so it stays off.

## Decision

1. **Bind to loopback** with the top-level `[serve] host = "127.0.0.1"`. When the port or host is
   given as a flag, it goes before the app name: `jac run --host 127.0.0.1 daemon`.
2. **Every daemon endpoint is `def:protect` or `walker:protect`.** The daemon has no `def:pub`
   endpoints, not even a health check.
3. **One local account, made at first run.** A first-run step (`jdm init`, run by the installer and by
   the systemd unit when the file is missing) does this:
    - generates a 256-bit random password;
    - writes the username and password to `$XDG_CONFIG_HOME/jdm/credentials.json` (folder `0700`,
      file `0600`);
    - starts the daemon once with `JAC_SERVE_AUTH_REGISTRATION_ENABLED=1`, registers the account,
      checks for `201`, and stops it.

   Registration is otherwise closed in `jac.toml`, and `[scale.admin] enabled = false`.
4. **Clients store credentials, not tokens.** Each client reads `credentials.json`, signs in at
   `/user/login`, keeps the token in memory, and signs in again on `401`. A token lasts 7 days, so a
   stored token would go stale; the password does not. This changes D7, which said the token is stored.
5. **CORS allows only the desktop window.** `[serve] cors_origins = ["http://127.0.0.1:<port>"]`,
   with the window's port pinned by `JAC_DESKTOP_BROKER_PORT`. Until JI-069 is fixed, the daemon also
   sets the `Access-Control-Allow-Headers` workaround from S3.
6. **No cookie sessions.** `[serve.auth] session_cookie` stays `false`. A cookie would authorize `GET`
   requests from any page.
7. **The extension never calls the daemon directly.** It talks only to the native host over native
   messaging (S4). No port is opened for web pages.

## Consequences

- A web page can't use the API. It has no token, so preflights fail, and every endpoint needs one.
  Rebinding gets past CORS but not past the token, and a random password can't be guessed within
  the login lockout.
- Any process running as the same user can read `credentials.json` and use the API. This is
  accepted: that user can already write the files the daemon writes.
- **The login lockout can lock our own clients out.** It allows 10 failures per 15 minutes per address
  and identity, and every local caller has the address `127.0.0.1`. A page that floods `/user/login`
  with wrong passwords for our username blocks sign-in for 15 minutes. Clients that already hold a
  token keep working. Not tested.
- **During the first-run step, registration is open for a few seconds.** A web page can't register:
  `/user/register` needs a JSON body. Another local process could add a second account. Whether
  endpoints should also check that the caller is the local account is open: we have not checked
  how a `def:protect` function reads the caller's identity.
- **Placement must keep endpoints on the server.** JI-071 moves a `def:protect` function in a module
  with no server anchor into the browser bundle, where it runs without the token. The daemon's
  endpoint modules must have a server anchor, and CI checks `jac explain placement` reports every
  endpoint as `server`.
- **Not decided yet:** how the desktop window reads `credentials.json`. One option is the `@jac/desktop`
  `fs` plugin, not tested.
- **Jac candidates** logged on 2026-12-12: a `def:pub` call with a `text/plain` body runs, and there is
  no allowed-hosts setting. Both are Low.
