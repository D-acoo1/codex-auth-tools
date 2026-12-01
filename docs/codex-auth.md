# Codex Auth (`ca`)

Codex Auth is a local Codex account manager. It stores private auth snapshots outside the repository and switches the active Codex account by replacing `~/.codex/auth.json`.

## Important paths

| Path | Purpose |
| --- | --- |
| `~/.codex/auth.json` | Current active Codex auth file. |
| `~/.codex/accounts/registry.json` | Codex account registry when available. |
| `~/.codex-ac` | Codex Auth local account store. |

## Antigravity accounts

Keep each Google account's official Antigravity sign-in in the macOS Keychain. These aliases are separate from Codex accounts: `ca ag s work` changes Antigravity; `ca s work` still changes Codex.

```sh
ca ag add personal   # name the current login; if signed out, sign in once
ca ag add work       # choose the second Google account in the official sign-in
ca ag ll             # concurrent overview of all aliases; * marks the active login
ca ag ll --refresh   # force a fresh report for all saved aliases
ca ag ll --cached    # local snapshots only; no Keychain secret read or network
ca ag ll --json      # JSON summary of all aliases for scripts
ca ag ll --active-only --json # active-account JSON summary used by Codex Balance
ca ag s personal     # reuse the first login without opening Google sign-in
ca ag s work
```

No second save command is needed after sign-in. If you change your mind before completing it, use `ca ag cancel` or switch back to a saved alias. The list recognizes a newly signed-in account and can show its quota even before the alias is bound. Listing never writes a Keychain item; `ca ag current` or the next account-management operation completes the binding. An existing, unnamed login is never overwritten to make a switch: give it its own alias first.

`ca ag`, `ca ag list`, and `ca ag ll` show the email and plan reported by Google, account-level Credits, and one row per model group. **5H LEFT** and **WEEK LEFT** are the remaining quota in each group's own window, followed by the local reset time when known. For example, exhausting Gemini does not mean the Claude/GPT bucket is empty. A reported zero is shown as `0` or `0%`; `?` means unknown, not zero or unlimited.

The list queries both the active Google login (`*`) and parked aliases concurrently without switching the active Keychain slot or disturbing a running desktop app. It reuses quota and Credits for 60 seconds and account details for 24 hours; `--refresh` skips both intervals, and `--cached` reads local snapshots only. If a stored access token has expired, `ca ag` exchanges its `refresh_token` in memory against Google's OAuth token endpoint (using the OAuth client embedded in the installed `agy` binary) and queries the Cloud Code Assist quota endpoints (`daily-cloudcode-pa.googleapis.com` / `cloudcode-pa.googleapis.com`). Only sanitized summary fields and timestamps are persisted under `~/.codex-ac/antigravity/usage/` (mode `0600`); tokens are never written to disk. A failed refresh retains the last good data and appends `!` to **UPDATED**.

Finish active tasks first. A switch requests a normal quit and reopens the desktop app if it was open; if it was closed, it stays closed. The switch stops rather than killing a running `agy` or IDE Antigravity language server. Selecting the already active alias does not restart anything. On a CLI-only Mac, adding a new login uses the official `agy acp --login` flow if available.

Switching changes only Keychain metadata. The saved item retains its OAuth payload, access controls and in-place renewals; there is no token export, file fallback, or call to Google's logout endpoint. macOS can ask for Keychain permission. Google can still expire or revoke a login; sign in again if Google asks. If signing in outside `ca ag` replaces an item and removes its alias marker, explicitly name the current login again. This works with the personal Google sign-in used by Antigravity App 2.36 and `agy` 1.5, not API-key or ADC identities. It does not copy chats, browser cookies, projects, or credentials between users or machines. Google documents the [shared sign-in across Antigravity surfaces](https://antigravity.google/docs/install/).

## Common commands

```bash
ca ll                 # list accounts and usage
ca ll --cached        # list cached usage without refreshing saved accounts
ca current            # print current alias
ca import-current fox # save current auth as alias fox
ca s fox              # switch active account
ca resets             # list each account's reset-credit expiration times
ca resets fox         # query one saved account without switching to it
ca resets --cached    # read the last successful detail cache without networking
ca tokens             # account lifetime tokens and historical daily peak
ca tokens fox         # query a selected account without switching
ca tokens --cached    # read cached token totals without networking
ca r fox              # relogin/update one account snapshot
ca keepalive --dry-run # show which snapshots are due without changing them
ca keepalive           # run one keepalive check now
ca doctor             # environment checks
```

`ca ll` and `ca refresh` can use each saved ChatGPT snapshot's access token to refresh stale quota rows. `ca ll` includes a `CREDITS` balance column before `RESET`: balances use thousands separators and at most two decimal places (for example, `12,345.68`), positive balances below `0.01` show `<0.01`, unlimited credits show `∞`, unknown values show `?`, and API/relay rows show `-`. This shows the balance provided by the usage service without currency conversion; it is separate from the reset-credit count. A newer native usage snapshot that omits Credits does not erase an already cached balance.

The `PLAN` column shows `Plus`, `Pro 100`, `Pro 200`, or `Pro 500` for the `plus`, `prolite`, `pro`, and `promax` plan codes. These are subscription tiers, not an estimate of the amount billed. A usage refresh updates the tier when it reports a concrete plan. If it reports `unknown`, the list prefers the matching account's current or saved login claim, then the last known tier. When the response just omits the plan, a known tier is kept; if none is available, the same local login fallback applies. This also works with `--cached` and does not make an extra request, change the login, or guess a tier from quota. API/relay profiles still show `API`; an unresolved `unknown` shows `Unknown`, and absent plan data shows `-`.

The `RESET` column shows the available reset-credit count: an integer (including `0`) means the value was read successfully, `?` means it is unavailable, and `-` means it does not apply to an API/relay profile. The `UPDATED` column is the age of the usage snapshot. If a live refresh fails while a previous snapshot is available, the table keeps showing that snapshot (including Credits and reset counts), appends `!` to `UPDATED`, and prints a warning instead of replacing useful values with an error label. `ca ll --cached` does not perform a network refresh and shows the last known values without the live-refresh marker. These requests currently target `https://chatgpt.com/backend-api/wham/usage`, an implementation-detail endpoint without a stable public API contract. The endpoint may change and must be re-reviewed if the source changes.

`ca resets [aliases...]` queries the saved ChatGPT snapshots directly, without replacing `~/.codex/auth.json`, and prints every returned reset-credit expiration as local `M.D HH:mm`. With no aliases it includes every saved account; API/relay rows display `-`. Successful details are cached locally, so `ca resets --cached` is immediate and performs no network request. If a live detail request fails after a previous success, the command preserves the expiration rows, appends `!` to `UPDATED`, and prints a warning. These detail requests currently target `https://chatgpt.com/backend-api/wham/rate-limit-reset-credits`, which is also an implementation-detail endpoint without a stable public API contract.

`ca tokens [aliases...]` reads `stats.lifetime_tokens` and `stats.peak_daily_tokens` from `https://chatgpt.com/backend-api/wham/profiles/me`. These are the account-service totals used by Codex, not local session estimates or TPS; `PEAK/DAY` is the historical maximum for a single day. Values use compact `万`/`亿` units with one decimal place when needed. A real zero is `0`, missing service metrics are `?`, and API/relay profiles are `-`. Queries validate the saved account identity and do not replace active auth, renew credentials or switch accounts. Successful counters are cached; a failure preserves the prior values and their successful update time, marks `UPDATED` with `!`, and prints a warning. `--cached` performs no request or registry update and retains an existing failure marker. Reimporting the same identity preserves its cache; replacing an alias with another identity does not. The profile endpoint, like the quota/reset endpoints, is an implementation detail and can change.

The final `Total tokens: …` line sums the selected ChatGPT accounts' raw lifetime counters before formatting. Multiple aliases for the same identity count once, using the newest snapshot (a successful snapshot wins an equal-age tie). Any unknown account total makes the aggregate `?`; an API-only selection is `-`. A total using a failed-refresh cache keeps the `!` marker. Daily peaks are not added together.

Before `ca s <alias>` replaces the active ChatGPT account, it identity-checks `~/.codex/auth.json` and saves it back to the outgoing account when Codex has rotated that login to a newer credential. A stale live file never overwrites a fresher saved snapshot, and the switch stops instead of discarding a newer credential if that save cannot be completed.

### Share desktop projects between ChatGPT accounts

```bash
ca local-data share                 # use the current local project organization
ca local-data share --from personal # recover a saved account's local projects first
ca local-data status
ca s work                          # carry the latest local data into the next account
ca local-data separate             # stop sharing; keep the existing projects
```

Sharing is opt-in and machine-local. A normal switch uses the outgoing account’s last saved local workspace, not the union of two accounts. For example, remove X in A, switch to B and add Y: after switching through C and back to A, X stays removed and Y is still present. Session files, project contents and the app-server project/conversation databases stay in place. A disconnected disk is not evidence that a project was removed.

`ca` reads the desktop settings SQLite store when present; older versions use JSON. For owner-scoped settings it updates local roots and labels, local selection, chat directories, local pin/order entries and local chat membership. It does not copy runtime permissions, pending execution changes, cloud ordering or plugin access. A signed-out or mismatched owner, uninitialized workspace, unconfirmed empty list, incompatible store or pending project deletion stops the switch rather than restoring stale data. In particular, it will not use an old JSON file when the SQLite settings store is unreadable. Let the app finish loading or applying the deletion and retry.

Only the explicit `share --from` recovery operation supplements existing records (directory hints on owner-scoped versions); routine switches do not re-import another account’s old workspace. Before changing settings, `ca` keeps the previous affected SQLite rows (or previous JSON file for older clients) under `$CODEX_AC_HOME/backups/local-workspace/` (default `~/.codex-ac/backups/local-workspace/`), one private checkpoint per destination and format. Do not share these files. `separate` stops future handoffs; it does not undo intentional project changes.

A saved path cannot restore files removed from disk. To keep managed worktrees on this Mac across app restarts, turn off automatic worktree cleanup in the desktop app’s Worktrees settings. If a worktree was already removed, restore its snapshot rather than creating an empty directory at the old path. `ca` does not change worktree retention settings.

On the default macOS Codex home, an open Codex/ChatGPT desktop app is closed before reading its final saved state and reopened after switching. Finish active turns before running the switch. A failed app quit stops the operation before login or desktop-state writes. The app bundle and its signature are unchanged. Cloud project caches, OAuth state and remote-control permissions are not copied between accounts. This mode applies to switches made through `ca`, not direct sign-in changes inside the desktop app or API/relay profiles.

CLI refresh uses `CODEX_AC_USAGE_PROXY`, then `HTTPS_PROXY`, then `https_proxy` when set. Python's networking layer can also honor platform proxy configuration. Check both environment variables and macOS proxy settings when investigating unexpected traffic.

## Automatic keepalive

The installer creates this LaunchAgent:

```text
~/Library/LaunchAgents/com.codexlocaltools.codex-auth-keepalive.plist
```

It runs once when loaded and then every 24 hours. Each run:

- synchronizes the active account snapshot but leaves token renewal to Codex;
- skips API and relay profiles;
- skips inactive ChatGPT snapshots with more than 72 hours remaining;
- renews due snapshots through the installed Codex `app-server` in an isolated temporary `CODEX_HOME`;
- atomically updates the saved snapshot only after the returned account identity and expiry are validated.

If Codex reports that a refresh token is expired, reused, or invalidated, the original snapshot is left untouched and the account is marked as requiring login. Recover it with:

```bash
ca r <alias>
```

Keepalive logs contain statuses only and are stored under `~/Library/Logs/CodexAuth`. To install without loading the scheduled job, use `./scripts/install-codex-auth.sh --no-start`.


## API / relay accounts

`ca` can also manage OpenAI-compatible API keys and relay domains. The API key is saved in macOS Keychain when available, or in a private fallback file under `~/.codex-ac/secrets`; it is not written to `config.toml`.

```bash
printf 'sk-...' | ca add-api relay --base-url https://relay.example.com/v1 --model gpt-5-codex
ca s relay
ca current
ca ll --cached --alias
```

Quota windows are classified by their actual duration. If a usage response has a weekly window but no 5-hour window, `ca ll` shows `∞` for the 5-hour value instead of duplicating the weekly percentage; it automatically returns to percentage display when the 5-hour window reappears. Older installations without a native `~/.codex/accounts` registry refresh from the saved `~/.codex-ac` snapshots directly.

For sub2api-compatible relays, Codex Balance automatically reads `GET <base-url>/usage`. If the relay uses a different endpoint, store it with the profile:

```bash
printf 'sk-...' | ca add-api relay --base-url https://relay.example.com/v1 --usage-url https://relay.example.com/v1/usage --model gpt-5-codex
```

When an API profile is active, `ca` writes a managed `model_provider` block to `~/.codex/config.toml`:

```toml
model_provider = "relay"

[model_providers.relay]
name = "relay"
base_url = "https://relay.example.com/v1"
wire_api = "responses"

[model_providers.relay.auth]
command = "/path/to/private/key-helper.sh"
timeout_ms = 5000
refresh_interval_ms = 300000
```

Switching back to a ChatGPT login removes the managed API provider block and restores the selected `auth.json` snapshot:

```bash
ca s fox --skip-expiry-check
```

Codex Balance detects this API or relay mode and shows it as an API account instead of trying to read ChatGPT subscription quota.

The `auth.command` value is executable configuration. Codex Balance invokes the matched helper through `/bin/sh -c` with a 5-second timeout to read the key, so a provider block or registry entry from an untrusted source is equivalent to running an untrusted command as the current user. `ca add-api` generates a narrow helper that reads only the matching Keychain item or private fallback file; review any manually edited helper before activating that profile.

The profile's `usage_url` is also a trust boundary. Codex Balance sends the profile key in both `Authorization: Bearer` and `x-api-key` headers for relay compatibility. Use only a TLS endpoint operated by a party that is allowed to receive that key, and recheck environment and macOS proxy settings before diagnosing unexpected traffic.

## Privacy model

- Auth snapshots are persisted under `~/.codex-ac`; access tokens are sent to the selected ChatGPT service only for authenticated refresh or renewal operations.
- API keys are persisted in macOS Keychain or a mode-`0600` fallback file under `~/.codex-ac/secrets`; the active key is sent to its configured relay when Codex or Codex Balance makes an authenticated request.
- The repository contains only source code and install scripts.
- Registry/cache/status files should not be committed.
- Keepalive status logs must not contain OAuth payloads or complete token values.
- The CLI wrapper and runtime trust `python3`, `codex`, `codex-auth`, `agy`, `node`, `curl`, `osascript`, and `open` resolved from `PATH`, plus documented fixed macOS tools. Review executable lookup as part of the local trust boundary.

See [Security Policy](../SECURITY.md) for the complete sensitive-file inventory, network destinations, command-execution boundary, and vulnerability reporting path.
