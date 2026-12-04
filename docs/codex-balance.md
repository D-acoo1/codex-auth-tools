# Codex Balance

Codex Balance is a macOS menu bar widget implemented in Swift/AppKit.

## Data flow

For ChatGPT subscription accounts, Codex Balance reads only the active account:

1. Read the active auth from `~/.codex/auth.json`.
2. Use `tokens.access_token` as a bearer token and `tokens.account_id` as the `ChatGPT-Account-Id` request header when present. The account header selects the quota context used by the Codex app.
3. Fetch `https://chatgpt.com/backend-api/wham/usage`.
4. Render quota information in the status bar and popover.
5. Write a local debug/status snapshot to `~/Library/Application Support/CodexBalance/last-status.json`.

For API or relay accounts selected by `ca s <alias>`:

1. Read the active provider from `~/.codex/config.toml`.
2. Match it to the API account in `~/.codex-ac/registry.json`.
3. Read the API key through the private helper command.
4. Fetch the relay usage endpoint, defaulting to `<base-url>/usage`.
5. Render relay balance, cost, token usage, and request count when the endpoint supports them.
6. Never display the API key.

For sub2api-compatible relays, `https://relay.example.com/v1` maps to:

```text
GET https://relay.example.com/v1/usage
```

The relay key-helper command is executed through `/bin/sh -c` with a 5-second timeout. Only helpers generated locally by `ca` or commands that have been independently reviewed should be used. The configured usage service receives the key in both `Authorization: Bearer` and `x-api-key` headers.

For ChatGPT subscription accounts, the only authenticated service destinations in the current source are:

```text
https://chatgpt.com/backend-api/wham/usage
https://chatgpt.com/backend-api/wham/rate-limit-reset-credits
```

These `backend-api/wham` URLs are current implementation details without a stable public API contract and may change. The app does not send credentials to a project-operated analytics or account server. Custom relay configuration remains a separate user-selected trust boundary, and `URLSession` can use macOS network/proxy settings. The CLI-specific `CODEX_AC_USAGE_PROXY` setting is documented separately because Codex Balance does not read it directly.

## UI rules

- For ChatGPT accounts, the menu bar shows the selected subset of Codex weekly quota, Antigravity `Gemini` / `Claude/GPT` weekly pools (fixed order such as `86% · 96%/93%`, tinting a pool's percentage when either its 5-hour or weekly window is exhausted), task lights, and live TPS. Each of the five menu-bar elements can be toggled independently from the right-click **Menu Bar** / **状态栏展示** submenu (at least one element remains checked so the status item stays visible), while the popover always displays full 5-hour/weekly quotas and model activity.
- Quota windows are classified by `limit_window_seconds`, so a weekly-only response remains weekly and a future 5-hour window is restored automatically in the popover without changing the compact menu bar. A missing 5-hour limit is shown as unlimited there, never copied from the weekly percentage.
- The top quota card displays only the active account for each configured provider: Codex (`5h`, `7d`, `Credits`, reset countdown/time, and clickable reset-credit count) and, when present on the Mac, the active Antigravity account (`5h`, `7d`, and `Credits` across its model pools). Saved inactive accounts are intentionally omitted from the widget and listed via `ca ll` / `ca ag ll`. Clicking **Refresh** refreshes both active accounts.
- Clicking the reset-credit count inside the top card opens a centered bubble with up to five rows. Each row shows only the expiration in the Mac's current time zone as `M.d HH:mm`; clicking elsewhere dismisses the bubble.
- For API or relay accounts, the top card shows remaining balance or quota, today's cost, total cost, today's tokens, total tokens, and provider/base URL.
- Action and appearance controls (**Refresh**, **Usage**, **Menu Bar**, **Theme**, **Language**, **Animation**, and **Quit**) are hidden from the main popover and exposed in a unified native context menu when right-clicking (or Control-clicking) either the menu-bar item or anywhere inside the popover. Selecting **Refresh**, **Menu Bar**, **Theme**, **Language**, or **Animation** while the popover is open updates it in place without closing it.
- Clicking outside the popover closes it.
- Quota/service-side token consumption totals are shown only for API relay accounts when the relay usage endpoint provides them; the local activity section is separate response metadata, not billing totals.
- Membership expiration is intentionally not shown because the current usage endpoint does not expose a reliable field for it.
- The UI follows the first supported macOS preferred language by default.
- The context-menu language submenu supports Automatic/System plus 40 manual languages.
- `CODEX_BALANCE_LANG=<code>` can override the language for one process, which is useful for black-box checks.
- Animation is disabled by default only when no prior preference exists; upgrades preserve the existing animation mask. Re-enabling animation from the context menu restores the last non-empty segment selection.

## Task traffic lights

The three-lamp indicator appended to the menu-bar title is an attention model for local Codex and Antigravity tasks. It is independent of quota state:

| State | Automatic rule |
| --- | --- |
| Red / unread | A user-visible, non-archived thread updated within the last 24 hours is still unread in Codex's unread set or Antigravity's view-timestamp annotations. Subagent threads and rows with agent metadata are excluded from this unread signal. |
| Yellow / running | A non-archived Codex or Antigravity conversation has an active open turn owned by a live local process (or modified within the last 75 seconds when process inspection is unavailable). |
| Green / idle | Neither unread nor running is true. |

Red and yellow are separate booleans and may be active together; green is active only when both are false. A shared background collector discovers tasks and checks freshness every two seconds, independently of the 30-second quota refresh. Known rollout appends are coalesced for 150 ms and update activity without waiting for discovery.

Automatic detection reads local Codex and Antigravity metadata only:

- unread thread IDs from `$CODEX_HOME/.codex-global-state.json` and view timestamps from `~/.gemini/antigravity/annotations/*.pbtxt`;
- up to the 250 most recently updated non-archived rows from `$CODEX_HOME/state_5.sqlite` (queried in-process through system SQLite in read-only mode) plus recent local Antigravity `transcript.jsonl` files under `~/.gemini/antigravity/brain`;
- live local writer paths from in-process macOS process/open-file metadata; a bounded 256 KiB log tail on attachment, then only appended bytes. Silent live writers are attached even at startup; completed inactive readers are released after the activity window.

The default roots are `~/.codex` (`CODEX_HOME`) and `~/.gemini/antigravity` (`CODEX_BALANCE_ANTIGRAVITY_HOME`). Reading the lights does not modify either app's database, session logs, unread state, or task state, and it does not make a network request.

For deterministic integration checks, `~/Library/Application Support/CodexBalance/task-status.json` can override automatic detection with JSON such as `{"state":"unread+running","override":true}`. Accepted state words include `idle`/`green`, `unread`/`red`, and `running`/`yellow`. `CODEX_BALANCE_STATE_DIR` relocates that file, `CODEX_BALANCE_TASK_LIGHT_MODE=manual` also accepts a plain-text state, and `CodexBalance --task-light-once` prints the resolved state without opening the UI.

## Local model activity

The menu bar adds only a whole number and uppercase unit, such as **`86 TPS`**, next to the existing quota and task lights. It uses a single existing status item, not a second icon. The collector computes the all-model mean from the combined response output and generation-time totals; it never averages already-averaged model speeds. An unmeasured model is not treated as zero. The number uses a bold purple accent with a smaller, quieter TPS unit. A single space separates it from the task lights; the common one-to-three-digit range reserves equal width after the readout rather than leaving a changing gap before the number, so adjacent menu items do not shift. Click the menu bar item to see per-model readings. Hovering over the item does not open a tooltip.

Activity updates refresh the readout even if quotas and lights are unchanged; a change from live to held updates the color even when the rounded digits stay the same. Quota errors remain visible in the popover while the independent local TPS continues updating. When no fresh rate is available, only the menu bar can briefly retain the last displayed number in the secondary text color. All tasks that contributed to it must still be open on the same turn and model. The five-second deadline starts on the first gap, never on a redraw or another wait event. A fresh measurement takes priority; task completion, replacement, or loss of monitoring clears the held reading immediately. Without a live or held reading the menu shows `— TPS`, not zero. Only currently generating tasks contribute to either readout; tools, approval waits, quiet/unknown tasks, completed tasks and orphan logs are excluded. The existing subscription and API/relay status formats, task lights, click-to-open behavior, and popover remain intact. The display uses a cancellable one-shot deadline, not another polling timer. It adds no request, helper, hook or persisted telemetry.

The popover groups observed local Codex (`CODEX_HOME`) and Antigravity (`~/.gemini/antigravity`) sessions by model in a single vendor-neutral list, including subagents. Each model's primary readout uses an explicit TPS unit, such as **`≈ 86 TPS`**; the input-token amount is secondary. TPS means output tokens per second. The popover expands automatically to show all active models without manual scrolling, keeping a compact two-row baseline when fewer models are active and falling back to an overlay scroller only when the list approaches the screen height limit. Value updates reuse the existing rows and preserve the quota card, optional animation, and reset-credit bubble.

| Display | Meaning |
| --- | --- |
| Task count / generating / tools / quiet | Open local turns whose rollout is held by a live Codex process, classified from lifecycle/tool metadata. Parent chats and subagents are counted separately. A silent held turn stays counted; a completed loaded chat or orphan log does not. When process inspection is unavailable, log-only activity becomes quiet/unknown after 75 seconds. This is activity detection, not proof of an open model stream. |
| Input `tok` | Sum of each open task's latest response input-token count settled within the last 60 seconds, including its cached subset. It is **not** input TPS, prefill speed, a live upload counter, or account billing usage. |
| `≈ 86 TPS` | Only currently generating tasks contribute their current model's valid responses settled in the last 60 seconds: `sum(matched output tokens) / sum(matched item seconds)`. Eligibility is per task, not per model: waiting, quiet/unknown, completed and unowned tasks are excluded even if another task of that model is generating. The collector separates reasoning tokens (already included in output) from other output and unions the matching Reasoning, AgentMessage and Plan intervals. If a response contains tool arguments, unsupported output, or untimed text, only a separately counted and timed reasoning portion can contribute. A missing or inconsistent reasoning breakdown is not guessed. Concurrent responses are averaged, not summed. TPS is rounded to a whole number. |
| Input `[measured/tasks]` | Only this many currently open tasks have a recent input count. Input coverage includes waiting tasks and is independent of TPS eligibility. |
| Popover TPS tooltip | Number of eligible valid responses and distinct currently generating tasks that contribute to the mean. |
| `— TPS` | No eligible sample: the task is waiting, timing is missing/invalid, initial attachment is incomplete, records were skipped, or all valid samples expired. A real measured zero remains `0 TPS`. |
| Waiting / completed | A model with only waiting tasks remains visible with `— TPS`. Models with no open tasks are removed immediately; their historical speeds do not remain in the menu bar. |

Codex settles counts after a response rather than continuously emitting authoritative per-token counts to rollouts. This is a **response-sampled, approximate average**, not instantaneous wire/decode speed, total concurrent throughput, or a cross-model benchmark. The window selects whole responses by their settlement timestamps, not individual tokens generated within each wall-clock second. A short 1000 TPS response lasting 0.1s and a 100 TPS response lasting 10s therefore average `1100 / 10.1 ≈ 109 TPS`, not 550 TPS. Item timings can cover only the observable portion of generation; transport latency, invisible model work and tool-call serialization are not reliably measurable here. A generation can be active while no valid rate is available.

Valid samples stay attached to the session and model that produced them, for up to 60 seconds. Only a currently generating session's current model contributes to the displayed mean. A tool call or approval wait excludes that session immediately; a tool return or new turn does not restore TPS. Settlement ends output eligibility. Only fresh observed model output (at most 60 seconds old) can make its own unexpired history visible again. An open writer alone is not output evidence. When available, the collector also reads the optional `logs_2.sqlite` DEBUG stream markers during its existing two-second discovery pass. For each open non-waiting task it checks up to 96 recent indexed rows within 60 seconds. A new reasoning/text item must match the exact thread, turn and model and postdate the last rollout boundary. An end or tool marker is not a start. These markers affect eligibility only: they neither supply token counts nor add seconds to a measurement. Missing or incompatible traces fall back to rollout evidence without changing Codex logging settings. Completion, abortion, failure, loss of writer ownership, or quiet log-only activity excludes it; changing models cannot import the previous model's speed. Per-session history is bounded to the latest 128 valid responses; very high response frequency can shorten the effective sample. Every observed Reasoning, AgentMessage and Plan item in a response must have valid start/end timing: one missing or invalid interval excludes the **whole response**, not just that item. Invalid samples do not erase remaining valid history. Expired history is pruned in memory. Nothing is persisted or re-read to build the mean.

Within a turn, valid native `token_usage_record` records are authoritative and deduplicated by response ID. After one is observed, legacy `event_msg.token_count` mirrors are ignored even if their cumulative totals differ or they arrive late. Legacy-only turns remain supported, using their own cumulative counters for deduplication. If a turn switches from already used legacy accounting to native accounting, pending timing and the first potentially partial native interval are excluded until a clean native accounting boundary is available; earlier valid samples remain usable only while the task is eligible. Unusable accounting also invalidates the pending boundary instead of assigning its timing to a later response.

The collector also reads macOS process/file-descriptor metadata in-process and matches each rollout path to a running Codex executable. A held rollout with an open turn remains counted across long silent generations/tool waits, including initial attachment after Balance restarts. Loaded but completed chats do not count, and unowned unfinished logs cannot claim a running task. Late item/accounting records do not reopen a completed turn. Parent-chat and subagent counts are shown separately when children contribute. When process inspection is unavailable, the existing log-only 75-second freshness rule remains: silent open turns are quiet/unknown, not proven running or finished. Only the 250 most recently updated, non-archived threads in this Codex home and recent conversations in the local Antigravity home are candidates. Separate homes, remote machines, and other AI apps are not monitored. Unavailable database discovery is explicitly marked; already observed file activity can continue without inventing new tasks. The quota/account collector remains independent.

Implementation uses a single utility-priority serial queue, read-only system SQLite, macOS process/open-file metadata, native file-change notifications, metadata-only decoding, bounded line buffers, and bounded append batches. When an attached task receives a large tool result, the reader matches the call ID from its small header and discards the body. The wait ends at the record boundary; the return itself does not count as generation. A valid usage settlement can establish an otherwise unknown open turn when initial attachment skips an oversized tool result; it cannot reopen an observed completion or invent missing TPS timings. The tail stays limited to 256 KiB. The collector never scans the full session directory, launches a helper process for telemetry, subscribes to full desktop conversation snapshots, installs hooks, calls a model, writes Codex state, or persists/sends activity data. The model panel is updated only while open; closed-panel sampling continues for the task lights.

Read-only diagnostic (the executable is inside the installed app bundle):

```bash
"$HOME/Library/Application Support/CodexBalance/CodexBalance.app/Contents/MacOS/CodexBalance" --model-activity-once
```

The standalone diagnostic attaches afresh, so its first response may not yet have enough timing context for a rate. Its JSON identifies the 60-second window and duration-weighted method, with valid-response counts and `overall_tps` (the all-model mean, or null); `measured_tasks` counts distinct eligible sessions with matching samples (not completed tasks). It includes only model names, counts, and measurements; no thread IDs, paths, conversation text, or credentials.

### Open-source references

The implementation is original and adds no package dependencies. Measurement and collection decisions were informed by [codex-pacer](https://github.com/RyanZhangNTU/codex-pacer/tree/785b1c07cadb92e1991901b8ba9f2213d857fcdb) (MIT; response accounting, freshness and bounded incremental collection), [codex-statusbar](https://github.com/dongyue-19/codex-statusbar) (MIT; model-item time unions), and [token-pulse](https://github.com/zzccchen/token-pulse) (MIT; output-only measurements and incomplete-timing handling). Their different metrics are not treated as interchangeable. Full desktop IPC snapshots were evaluated but are unnecessary for this log-based sampler.

## Refresh behavior

- Automatic refresh interval: 30 seconds.
- Opening the popover triggers an immediate refresh.
- Clicking refresh triggers an immediate refresh.
- Because each refresh rereads `~/.codex/auth.json` and `~/.codex/config.toml`, switching accounts with `ca` is reflected automatically.

## Security boundary

- `last-status.json` can contain account identifiers and quota data; do not attach it publicly without review and redaction.
- A manually edited relay helper is executable local configuration, not passive text.
- The app is distributed ad-hoc signed and is not currently Apple-notarized. The packaged installer recalculates the exact internal file manifest, rejects unlisted files and symbolic links, and verifies the app before and after staging, but the ad-hoc signature does not identify a developer; verify the GitHub release checksum/tag or build from source.
- Network destinations, auth headers, state files, LaunchAgents, packaging, and vulnerability reporting are documented in [Security Policy](../SECURITY.md).
