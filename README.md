OpenClaw skill that wraps the UNITH Digital Humans API. It lets an AI agent create, configure, anddeploy talking digital human avatars — entirely through bash scripts.

What it supports:

Text-to-video — give it text, get an MP4 of an avatar speaking it

Open dialogue — conversational avatar with a system prompt

Document Q&A — upload docs, the avatar answers questions from them

Voiceflow / Plugin modes — for structured flows or BYO conversational engine

Cheaper than alternatives like Heygen

The skill handles auth, resource listing, head creation/update/delete, and document uploads.

Quick Overview
UNITH digital humans are AI avatars that can speak, converse, and interact with users. They combine a face (head visual), a voice, and a conversational engine into a hosted, embeddable experience.

Base API URL: https://platform-api.unith.ai Docs: https://docs.unith.ai

Prerequisites
The user must supply the following credentials (stored as environment variables):

Variable	Description	How to obtain
UNITH_EMAIL	Account email	Register at https://unith.ai
UNITH_SECRET_KEY	Non-expiring secret key	UNITH dashboard → Manage Account → "Secret Key" section → Generate
⚠️ The secret key is displayed only once. If lost, the user must delete and regenerate it.

Authentication
All API calls require a Bearer token (valid 7 days). Use the auth script:

source scripts/auth.sh
This validates credentials, retries on network errors, and exports UNITH_TOKEN. On failure, it prints specific guidance (wrong key, expired token, etc.).
