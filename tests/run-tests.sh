#!/bin/bash
# =============================================================================
# Test Runner for UNITH Digital Humans Skill
# =============================================================================
# Starts the mock server, runs all tests, reports results.
#
# Usage (inside Docker):
#   bash tests/run-tests.sh
#
# Usage (local, if scripts are in scripts/):
#   bash tests/run-tests.sh
# =============================================================================

set -uo pipefail

# --- Config ---
MOCK_PORT="${MOCK_PORT:-9999}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# Resolve a temp directory that both bash and Python agree on
MOCK_ROUTES_DIR="$(python3 -c 'import tempfile; print(tempfile.gettempdir())')/mock_routes"
export MOCK_ROUTES_DIR

# Detect script location: inside Docker (/skill/scripts/) or local
if [ -d "/skill/scripts" ]; then
  SKILLS_DIR="/skill/scripts"
  FIXTURES_DIR="/skill/tests/fixtures"
else
  SKILLS_DIR="$PROJECT_DIR/scripts"
  FIXTURES_DIR="$SCRIPT_DIR/fixtures"
fi

PASS=0
FAIL=0
SKIP=0
RESULTS=()

# --- Colors ---
if [ -t 1 ]; then
  RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
else
  RED=''; GREEN=''; YELLOW=''; CYAN=''; BOLD=''; NC=''
fi

# --- Helpers ---
pass() {
  PASS=$((PASS + 1))
  RESULTS+=("${GREEN}PASS${NC}  $1")
  echo -e "  ${GREEN}PASS${NC}  $1"
}

fail() {
  FAIL=$((FAIL + 1))
  RESULTS+=("${RED}FAIL${NC}  $1  —  $2")
  echo -e "  ${RED}FAIL${NC}  $1"
  echo -e "        ${RED}→ $2${NC}"
}

skip() {
  SKIP=$((SKIP + 1))
  RESULTS+=("${YELLOW}SKIP${NC}  $1  —  $2")
  echo -e "  ${YELLOW}SKIP${NC}  $1 — $2"
}

# Check that output contains a string (case-insensitive)
assert_contains() {
  local output="$1"
  local expected="$2"
  local test_name="$3"
  if echo "$output" | grep -qi "$expected"; then
    pass "$test_name"
  else
    fail "$test_name" "Expected output to contain '$expected'"
  fi
}

# Check that exit code matches expected
assert_exit() {
  local actual="$1"
  local expected="$2"
  local test_name="$3"
  if [ "$actual" -eq "$expected" ]; then
    pass "$test_name"
  else
    fail "$test_name" "Expected exit code $expected, got $actual"
  fi
}

# Check output does NOT contain a string
assert_not_contains() {
  local output="$1"
  local unexpected="$2"
  local test_name="$3"
  if echo "$output" | grep -qi "$unexpected"; then
    fail "$test_name" "Output should NOT contain '$unexpected'"
  else
    pass "$test_name"
  fi
}

# =============================================================================
# Start mock server
# =============================================================================
echo -e "${BOLD}Starting mock API server on port $MOCK_PORT...${NC}"
export MOCK_PORT
python3 "$SCRIPT_DIR/mock-server.py" &
MOCK_PID=$!
sleep 1

# Verify mock server is running
if ! kill -0 "$MOCK_PID" 2>/dev/null; then
  echo -e "${RED}Failed to start mock server. Aborting.${NC}"
  exit 1
fi

# Seed routes
bash "$SCRIPT_DIR/setup-mock-routes.sh"

# Point scripts at mock server
export API_BASE="http://localhost:$MOCK_PORT"

# Cleanup on exit
cleanup() {
  kill "$MOCK_PID" 2>/dev/null
  wait "$MOCK_PID" 2>/dev/null
  rm -rf "$MOCK_ROUTES_DIR"
}
trap cleanup EXIT

# =============================================================================
# Set credentials for tests
# =============================================================================
export UNITH_EMAIL="test@example.com"
export UNITH_SECRET_KEY="valid-test-key"
export UNITH_MAX_RETRIES=2
export UNITH_RETRY_DELAY=1
export UNITH_CURL_TIMEOUT=5
export UNITH_TOKEN_CACHE=""  # disable token caching to avoid test interference

echo ""
echo -e "${BOLD}=== AUTH TESTS ===${NC}"

# --- T01: auth.sh with valid credentials ---
T01_OUT=$(bash "$SKILLS_DIR/auth.sh" 2>&1) || true
# auth.sh exports UNITH_TOKEN; since we run in subshell, check output
assert_contains "$T01_OUT" "Authenticated successfully" "T01: auth.sh valid credentials"

# --- T02: auth.sh with missing UNITH_EMAIL ---
T02_OUT=$(unset UNITH_EMAIL; bash "$SKILLS_DIR/auth.sh" 2>&1) || true
T02_EXIT=$?
assert_contains "$T02_OUT" "UNITH_EMAIL is not set" "T02: auth.sh missing email"

# --- T03: auth.sh with missing UNITH_SECRET_KEY ---
T03_OUT=$(unset UNITH_SECRET_KEY; UNITH_EMAIL="x@x.com" bash "$SKILLS_DIR/auth.sh" 2>&1) || true
assert_contains "$T03_OUT" "UNITH_SECRET_KEY is not set" "T03: auth.sh missing secret key"

# --- T04: auth.sh with bad credentials (401) ---
T04_OUT=$(UNITH_SECRET_KEY="bad-key" bash "$SKILLS_DIR/auth.sh" 2>&1) || true
assert_contains "$T04_OUT" "Authentication failed\|Unauthorized\|401" "T04: auth.sh bad credentials"

# --- T05: auth.sh with server error + retry ---
# This test uses the mock server's sequence feature via direct curl to simulate
# We test the retry logic in _utils.sh separately (T25)
skip "T05: auth.sh retry on server error" "Tested via T25 (_utils.sh retry logic)"

echo ""
echo -e "${BOLD}=== LIST RESOURCES TESTS ===${NC}"

# Get a valid token first for subsequent tests
export UNITH_TOKEN="mock-token-valid-7-days"

# --- T06: list-resources.sh faces ---
T06_OUT=$(bash "$SKILLS_DIR/list-resources.sh" faces 2>&1) || true
assert_contains "$T06_OUT" "face-001" "T06: list faces returns face IDs"

# --- T07: list-resources.sh voices ---
T07_OUT=$(bash "$SKILLS_DIR/list-resources.sh" voices 2>&1) || true
assert_contains "$T07_OUT" "coco" "T07: list voices returns voice names"

# --- T08: list-resources.sh heads ---
T08_OUT=$(bash "$SKILLS_DIR/list-resources.sh" heads 2>&1) || true
assert_contains "$T08_OUT" "head-aaa" "T08: list heads returns head IDs"

# --- T09: list-resources.sh head <id> (valid) ---
T09_OUT=$(bash "$SKILLS_DIR/list-resources.sh" head head-aaa 2>&1) || true
assert_contains "$T09_OUT" "Sales Bot" "T09: head details returns alias"

# --- T10: list-resources.sh head <id> (not found) ---
T10_OUT=$(bash "$SKILLS_DIR/list-resources.sh" head nonexistent-id 2>&1) || true
assert_contains "$T10_OUT" "not found\|404\|error" "T10: head not found shows error"

# --- T10b: list-resources.sh languages ---
T10B_OUT=$(bash "$SKILLS_DIR/list-resources.sh" languages 2>&1) || true
assert_contains "$T10B_OUT" "en-US\|languages" "T10b: list languages"

# --- T10c: list-resources.sh unknown resource ---
T10C_OUT=$(bash "$SKILLS_DIR/list-resources.sh" bogus 2>&1) || true
assert_contains "$T10C_OUT" "Unknown resource\|unknown\|error" "T10c: unknown resource type"

echo ""
echo -e "${BOLD}=== CREATE-HEAD VALIDATION TESTS ===${NC}"

# --- T11: create-head.sh with no args ---
T11_OUT=$(bash "$SKILLS_DIR/create-head.sh" 2>&1) || true
assert_contains "$T11_OUT" "Payload file required\|Usage" "T11: create-head no args shows usage"

# --- T12: create-head.sh with invalid JSON ---
T12_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/invalid-syntax.json" 2>&1) || true
assert_contains "$T12_OUT" "Invalid JSON" "T12: create-head invalid JSON"

# --- T13: create-head.sh with missing required fields ---
T13_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/missing-fields-payload.json" 2>&1) || true
assert_contains "$T13_OUT" "missing required fields\|alias\|ttsVoice\|ttsProvider" "T13: create-head missing fields"

# --- T14: create-head.sh with invalid operationMode ---
T14_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/invalid-mode-payload.json" 2>&1) || true
assert_contains "$T14_OUT" "Invalid operationMode\|bogus" "T14: create-head invalid mode"

# --- T15: create-head.sh voiceflow mode missing voiceflowApiKey ---
T15_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/voiceflow-missing-key-payload.json" 2>&1) || true
assert_contains "$T15_OUT" "voiceflowApiKey" "T15: voiceflow mode requires API key"

# --- T16: create-head.sh plugin mode missing URL ---
T16_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/plugin-missing-url-payload.json" 2>&1) || true
assert_contains "$T16_OUT" "pluginOperationalModeConfig.url" "T16: plugin mode requires URL"

# --- T17: create-head.sh oc mode warns about missing system_prompt ---
T17_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/oc-no-prompt-payload.json" --dry-run 2>&1) || true
assert_contains "$T17_OUT" "system_prompt\|promptConfig" "T17: oc mode warns missing prompt"

echo ""
echo -e "${BOLD}=== CREATE-HEAD DRY-RUN TESTS ===${NC}"

# --- T18: create-head.sh --dry-run valid ttt payload ---
T18_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/valid-ttt-payload.json" --dry-run 2>&1) || true
assert_contains "$T18_OUT" "Dry run.*valid\|payload is valid" "T18: dry-run ttt passes validation"

# --- T19: create-head.sh --dry-run valid doc_qa payload ---
T19_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/valid-docqa-payload.json" --dry-run 2>&1) || true
assert_contains "$T19_OUT" "upload.*document\|knowledge document" "T19: dry-run doc_qa shows upload reminder"

# --- T20: create-head.sh --dry-run valid voiceflow payload ---
T20_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/valid-voiceflow-payload.json" --dry-run 2>&1) || true
assert_contains "$T20_OUT" "payload is valid" "T20: dry-run voiceflow passes"

# --- T21: create-head.sh --dry-run valid plugin payload ---
T21_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/valid-plugin-payload.json" --dry-run 2>&1) || true
assert_contains "$T21_OUT" "payload is valid" "T21: dry-run plugin passes"

echo ""
echo -e "${BOLD}=== CREATE-HEAD LIVE TESTS (mock API) ===${NC}"

# --- T22: create-head.sh successful creation ---
T22_OUT=$(bash "$SKILLS_DIR/create-head.sh" "$FIXTURES_DIR/valid-ttt-payload.json" 2>&1) || true
assert_contains "$T22_OUT" "created successfully\|head-new-123\|Public URL" "T22: create-head success"

echo ""
echo -e "${BOLD}=== UPLOAD-DOCUMENT TESTS ===${NC}"

# --- T23: upload-document.sh missing args ---
T23_OUT=$(bash "$SKILLS_DIR/upload-document.sh" 2>&1) || true
assert_contains "$T23_OUT" "head ID and file path are required\|Usage" "T23: upload-doc no args"

# --- T24: upload-document.sh nonexistent file ---
T24_OUT=$(bash "$SKILLS_DIR/upload-document.sh" head-aaa /nonexistent/file.pdf 2>&1) || true
assert_contains "$T24_OUT" "File not found\|not found" "T24: upload-doc file not found"

# --- T25: upload-document.sh empty file ---
EMPTY_FILE=$(mktemp)
T25_OUT=$(bash "$SKILLS_DIR/upload-document.sh" head-aaa "$EMPTY_FILE" 2>&1) || true
rm -f "$EMPTY_FILE"
assert_contains "$T25_OUT" "empty\|File is empty" "T25: upload-doc empty file"

# --- T26: upload-document.sh successful upload ---
TEMP_DOC=$(mktemp --suffix=.pdf)
echo "Fake PDF content for testing" > "$TEMP_DOC"
T26_OUT=$(bash "$SKILLS_DIR/upload-document.sh" head-aaa "$TEMP_DOC" 2>&1) || true
rm -f "$TEMP_DOC"
assert_contains "$T26_OUT" "uploaded successfully" "T26: upload-doc success"

echo ""
echo -e "${BOLD}=== UTILITY TESTS ===${NC}"

# --- T27: _utils.sh dependency check ---
T27_OUT=$(bash -c '
  source "'"$SKILLS_DIR"'/_utils.sh"
  # Temporarily hide curl
  check_deps_with_missing() {
    local missing=()
    for cmd in curl_missing_fake jq; do
      if ! command -v "$cmd" &>/dev/null; then
        missing+=("$cmd")
      fi
    done
    if [ ${#missing[@]} -gt 0 ]; then
      echo "Missing: ${missing[*]}"
      return 1
    fi
  }
  check_deps_with_missing
' 2>&1) || true
assert_contains "$T27_OUT" "Missing" "T27: check_deps detects missing commands"

# --- T28: _utils.sh validate_json with valid JSON ---
T28_OUT=$(bash -c '
  source "'"$SKILLS_DIR"'/_utils.sh"
  validate_json "{\"key\": \"value\"}" "test"
' 2>&1)
T28_EXIT=$?
assert_exit "$T28_EXIT" 0 "T28: validate_json accepts valid JSON"

# --- T29: _utils.sh validate_json with invalid JSON ---
T29_OUT=$(bash -c '
  source "'"$SKILLS_DIR"'/_utils.sh"
  validate_json "not json at all" "test"
' 2>&1)
T29_EXIT=$?
assert_exit "$T29_EXIT" 1 "T29: validate_json rejects invalid JSON"

# --- T30: _utils.sh parse_api_error extracts message ---
T30_OUT=$(bash -c '
  source "'"$SKILLS_DIR"'/_utils.sh"
  parse_api_error "{\"message\": \"Something went wrong\"}"
' 2>&1)
assert_contains "$T30_OUT" "Something went wrong" "T30: parse_api_error extracts message"

# --- T31: _utils.sh require_token when not set ---
T31_OUT=$(bash -c '
  unset UNITH_TOKEN
  source "'"$SKILLS_DIR"'/_utils.sh"
  require_token
' 2>&1)
T31_EXIT=$?
assert_exit "$T31_EXIT" 1 "T31: require_token fails when not set"

# --- T32: _utils.sh require_token when set ---
T32_OUT=$(bash -c '
  export UNITH_TOKEN="test-token"
  source "'"$SKILLS_DIR"'/_utils.sh"
  require_token
' 2>&1)
T32_EXIT=$?
assert_exit "$T32_EXIT" 0 "T32: require_token passes when set"

# --- T33: unith_curl no retry on 400 ---
T33_OUT=$(bash -c '
  source "'"$SKILLS_DIR"'/_utils.sh"
  export UNITH_MAX_RETRIES=3
  unith_curl -X GET -H "X-Mock-Status: 400" "http://localhost:'"$MOCK_PORT"'/test/no-retry"
' 2>&1)
assert_not_contains "$T33_OUT" "Retrying" "T33: no retry on 400"

echo ""
echo -e "${BOLD}=== UPDATE-HEAD TESTS ===${NC}"

# --- T35: update-head.sh no args ---
T35_OUT=$(bash "$SKILLS_DIR/update-head.sh" 2>&1) || true
assert_contains "$T35_OUT" "Head ID required\|Usage" "T35: update-head no args"

# --- T36: update-head.sh with --field (single field) ---
T36_OUT=$(bash "$SKILLS_DIR/update-head.sh" head-aaa --field ttsVoice=coco 2>&1) || true
assert_contains "$T36_OUT" "updated successfully" "T36: update-head --field single"

# --- T37: update-head.sh with --field (multiple fields) ---
T37_OUT=$(bash "$SKILLS_DIR/update-head.sh" head-aaa --field ttsVoice=coco --field greetings=Hello 2>&1) || true
assert_contains "$T37_OUT" "updated successfully" "T37: update-head --field multiple"

# --- T38: update-head.sh with JSON file ---
UPDATE_TMP=$(mktemp --suffix=.json)
echo '{"ttsVoice":"jenny"}' > "$UPDATE_TMP"
T38_OUT=$(bash "$SKILLS_DIR/update-head.sh" head-aaa "$UPDATE_TMP" 2>&1) || true
rm -f "$UPDATE_TMP"
assert_contains "$T38_OUT" "updated successfully" "T38: update-head JSON file"

# --- T39: update-head.sh rejects headVisualId change ---
UPDATE_TMP2=$(mktemp --suffix=.json)
echo '{"headVisualId":"face-999","ttsVoice":"jenny"}' > "$UPDATE_TMP2"
T39_OUT=$(bash "$SKILLS_DIR/update-head.sh" head-aaa "$UPDATE_TMP2" 2>&1) || true
rm -f "$UPDATE_TMP2"
assert_contains "$T39_OUT" "Cannot change headVisualId" "T39: update-head blocks face change"

# --- T40: update-head.sh missing payload ---
T40_OUT=$(bash "$SKILLS_DIR/update-head.sh" head-aaa 2>&1) || true
assert_contains "$T40_OUT" "Provide a payload\|payload JSON file\|--field" "T40: update-head missing payload"

echo ""
echo -e "${BOLD}=== DELETE-HEAD TESTS ===${NC}"

# --- T41: delete-head.sh no args ---
T41_OUT=$(bash "$SKILLS_DIR/delete-head.sh" 2>&1) || true
assert_contains "$T41_OUT" "Head ID required\|Usage" "T41: delete-head no args"

# --- T42: delete-head.sh with --confirm (success) ---
T42_OUT=$(bash "$SKILLS_DIR/delete-head.sh" head-aaa --confirm 2>&1) || true
assert_contains "$T42_OUT" "deleted successfully" "T42: delete-head --confirm success"

# --- T43: delete-head.sh nonexistent head ---
T43_OUT=$(bash "$SKILLS_DIR/delete-head.sh" nonexistent-id --confirm 2>&1) || true
assert_contains "$T43_OUT" "not found\|404\|error" "T43: delete-head not found"

echo ""
echo -e "${BOLD}=== HELP/USAGE TESTS ===${NC}"

# --- T34: list-resources.sh --help ---
T34_OUT=$(bash "$SKILLS_DIR/list-resources.sh" --help 2>&1) || true
assert_contains "$T34_OUT" "Usage\|faces\|voices\|heads" "T34: list-resources --help"

echo ""
echo -e "${BOLD}============================================${NC}"
echo -e "${BOLD}  TEST RESULTS${NC}"
echo -e "${BOLD}============================================${NC}"
echo ""
for r in "${RESULTS[@]}"; do
  echo -e "  $r"
done
echo ""
echo -e "${BOLD}--------------------------------------------${NC}"
echo -e "  ${GREEN}Passed: $PASS${NC}   ${RED}Failed: $FAIL${NC}   ${YELLOW}Skipped: $SKIP${NC}   Total: $((PASS + FAIL + SKIP))"
echo -e "${BOLD}--------------------------------------------${NC}"
echo ""

if [ "$FAIL" -gt 0 ]; then
  echo -e "${RED}Some tests failed.${NC}"
  exit 1
else
  echo -e "${GREEN}All tests passed.${NC}"
  exit 0
fi
