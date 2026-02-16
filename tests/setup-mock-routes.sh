#!/bin/bash
# Seeds mock API route responses into /tmp/mock_routes/ for the mock server.
# Run this AFTER starting mock-server.py and BEFORE running tests.

ROUTES_DIR="${MOCK_ROUTES_DIR:-/tmp/mock_routes}"
mkdir -p "$ROUTES_DIR"

# --- auth_token is handled dynamically by mock-server.py ---

# --- GET /headvisual/list ---
cat > "$ROUTES_DIR/headvisual_list.json" <<'EOF'
{
  "status": 200,
  "body": [
    {"id": "face-001", "name": "Anna", "public": true},
    {"id": "face-002", "name": "Carlos", "public": true},
    {"id": "face-003", "name": "Private Face", "public": false}
  ]
}
EOF

# --- GET /voice/list ---
cat > "$ROUTES_DIR/voice_list.json" <<'EOF'
{
  "status": 200,
  "body": [
    {"name": "coco", "provider": "audiostack", "language": "en-US"},
    {"name": "rachel", "provider": "elevenlabs", "language": "en-US"},
    {"name": "jenny", "provider": "azure", "language": "en-US"}
  ]
}
EOF

# --- GET /head/list ---
cat > "$ROUTES_DIR/head_list.json" <<'EOF'
{
  "status": 200,
  "body": [
    {"id": "head-aaa", "alias": "Sales Bot", "operationMode": "oc", "publicUrl": "https://app.unith.ai/s/abc"},
    {"id": "head-bbb", "alias": "FAQ Bot", "operationMode": "doc_qa", "publicUrl": "https://app.unith.ai/s/def"}
  ]
}
EOF

# --- GET /head/<id> (use a known test id) ---
cat > "$ROUTES_DIR/head_head-aaa.json" <<'EOF'
{
  "status": 200,
  "body": {
    "id": "head-aaa",
    "alias": "Sales Bot",
    "name": "sales-bot",
    "operationMode": "oc",
    "ttsVoice": "rachel",
    "ttsProvider": "elevenlabs",
    "language": "en-US",
    "languageSpeechRecognition": "en-US",
    "greetings": "Hi!",
    "publicId": "abc",
    "publicUrl": "https://app.unith.ai/s/abc"
  }
}
EOF

# --- POST /head/create ---
cat > "$ROUTES_DIR/head_create.json" <<'EOF'
{
  "status": 200,
  "body": {
    "id": "head-new-123",
    "alias": "Test Avatar",
    "publicUrl": "https://app.unith.ai/s/new123",
    "operationMode": "ttt"
  }
}
EOF

# --- POST /document/upload ---
cat > "$ROUTES_DIR/document_upload.json" <<'EOF'
{
  "status": 200,
  "body": {
    "success": true,
    "message": "Document uploaded successfully"
  }
}
EOF

# --- GET /languages/all ---
cat > "$ROUTES_DIR/languages_all.json" <<'EOF'
{
  "status": 200,
  "body": [
    {"code": "en-US", "name": "English (US)"},
    {"code": "es-ES", "name": "Spanish (Spain)"},
    {"code": "fr-FR", "name": "French (France)"}
  ]
}
EOF

# --- PUT /head/update ---
cat > "$ROUTES_DIR/head_update.json" <<'EOF'
{
  "status": 200,
  "body": {
    "id": "head-aaa",
    "alias": "Sales Bot",
    "ttsVoice": "rachel",
    "operationMode": "oc",
    "publicUrl": "https://app.unith.ai/s/abc"
  }
}
EOF

# --- DELETE /head/<id> ---
cat > "$ROUTES_DIR/head_head-aaa.delete.json" <<'EOF'
{
  "status": 200,
  "body": {
    "success": true
  }
}
EOF

# --- Empty head list (for testing empty responses) ---
cat > "$ROUTES_DIR/head_list_empty.json" <<'EOF'
{
  "status": 200,
  "body": []
}
EOF

echo "Mock routes seeded in $ROUTES_DIR"
