# Backlog — Bugs & Fixes

## Bugs

### BUG-1: JSON injection in auth.sh (line 50) — HIGH — DONE
**File:** `auth.sh:50`
**Problem:** Credentials are interpolated directly into a JSON string:
```bash
-d "{\"email\":\"$UNITH_EMAIL\",\"secretkey\":\"$UNITH_SECRET_KEY\"}"
```
If `UNITH_EMAIL` or `UNITH_SECRET_KEY` contain `"`, `\`, or other JSON-special characters, the payload breaks or becomes injectable.
**Fix:** Build the payload with `jq`:
```bash
-d "$(jq -n --arg e "$UNITH_EMAIL" --arg k "$UNITH_SECRET_KEY" '{email:$e, secretkey:$k}')"
```

### BUG-2: `set -e` prevents `$?` checks in create-head.sh and upload-document.sh — HIGH — DONE
**Files:** `create-head.sh:143`, `upload-document.sh:64`
**Problem:** Both scripts use `set -euo pipefail` at the top. The pattern:
```bash
unith_curl ...
if [ $? -ne 0 ]; then
```
never reaches the `if` branch — `set -e` terminates the script on non-zero return before `$?` is evaluated.
**Fix:** Change to:
```bash
if ! unith_curl ...; then
```

### BUG-3: `UNITH_CURL_TIMEOUT=120` override has no effect in upload-document.sh (line 59) — MEDIUM — DONE
**File:** `upload-document.sh:59`
**Problem:** The line `UNITH_CURL_TIMEOUT=120 unith_curl ...` sets the env var for the subshell, but `unith_curl` reads the shell variable `CURL_TIMEOUT` which was already assigned at source-time of `_utils.sh` (line 8). The override never reaches the curl call.
**Fix:** Set `CURL_TIMEOUT=120` directly before the call.

### BUG-4: HTTP 409 is retried when it should not be — MEDIUM — DONE
**File:** `_utils.sh:63-73`
**Problem:** `unith_curl` lists 400, 401, 403, 404, 422 as non-retryable, but 409 (Conflict) is not listed. A 409 from `head/create` (duplicate name) will be retried 3 times pointlessly.
**Fix:** Added `409` to the non-retryable case block.

### BUG-5: `--connect-timeout` too high in _utils.sh (line 50-51) — LOW — DONE
**File:** `_utils.sh:50-51`
**Problem:** Both `--connect-timeout` and `--max-time` are set to `$CURL_TIMEOUT` (default 30s). A DNS failure will hang 30s per attempt.
**Fix:** Added separate `CONNECT_TIMEOUT` variable (default 10s) for `--connect-timeout`.

## Design Gaps

### GAP-1: SKILL.md references missing files — HIGH — DONE
**File:** `SKILL.md:161-163`
**Problem:** The doc references `references/api-payloads.md`, `references/configuration.md`, and `references/embedding.md`, but none of these files exist.
**Fix:** Created all three reference files under `references/`.

### GAP-2: SKILL.md path inconsistency — HIGH — DONE
**File:** `SKILL.md` (throughout)
**Problem:** The doc references `scripts/auth.sh`, `scripts/create-head.sh`, etc., but the actual files are at the root of `initial_files/`, not in a `scripts/` subdirectory.
**Fix:** Kept `scripts/` paths in SKILL.md — these match the deployed layout (Dockerfile copies `initial_files/` to `scripts/`). The convention is that `initial_files/` is the source directory; the skill deploys into `scripts/` at runtime.

### GAP-3: create-head.sh dry-run shows raw curl instead of upload-document.sh — MEDIUM — DONE
**File:** `create-head.sh:127-128, 185-188`
**Problem:** The dry-run output and post-creation guidance for `doc_qa` mode showed raw curl commands instead of pointing to `upload-document.sh`.
**Fix:** Replaced raw curl guidance with `bash scripts/upload-document.sh` in both the dry-run and post-creation sections. Also updated the post-creation update guidance to reference `update-head.sh`.

### GAP-4: No update-head.sh script — MEDIUM — DONE
**Problem:** The doc described updating digital humans via `PUT /head/update` with raw curl, but there was no dedicated script.
**Fix:** Created `update-head.sh` supporting both JSON file input and `--field key=value` flags. Validates against headVisualId changes. Updated SKILL.md to reference the new script.

### GAP-5: No delete/cleanup capability — MEDIUM — DONE
**Problem:** There was no way to delete a digital human, leaving orphaned resources during testing.
**Fix:** Created `delete-head.sh` with confirmation prompt and `--confirm` flag for automation. Fetches head details before deletion for user confirmation. Added deletion section to SKILL.md.

### GAP-6: No token caching/reuse in auth.sh — LOW — DONE
**Problem:** The token is valid for 7 days but had to be re-obtained every session.
**Fix:** Added file-based token caching to `auth.sh`. Cache stores email + token + timestamp in a tab-separated file at `$UNITH_TOKEN_CACHE` (default `/tmp/.unith_token_cache`). Tokens are reused if less than 6 days old (1-day safety margin). Cache file is chmod 600. Caching can be disabled by setting `UNITH_TOKEN_CACHE=""`.

### GAP-7: Missing `name` field validation in create-head.sh — LOW — DONE
**File:** `create-head.sh:62`
**Problem:** The required fields list does not include `name`, but the example payload included it. Since `name` is not in the required fields array, it's treated as optional.
**Fix:** Removed `name` from the example payload in the script's help text and from the "Information to Collect" section in SKILL.md (changed to just "Alias"). The `references/api-payloads.md` documents `name` as optional. This keeps the required-field validation consistent with what the script actually checks.
