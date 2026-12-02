# OmniRoute on Railway

Run [OmniRoute](https://github.com/cheaper-inference/OmniRoute), the self-hosted AI gateway and LLM proxy, on Railway. A self-hosted alternative to OpenRouter and LiteLLM: one OpenAI-compatible API in front of Claude, GPT, Gemini, DeepSeek, Kimi and hundreds of other providers, many with free tiers, with automatic fallback when one hits its quota.

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/DRAFT_CODE?utm_medium=integration&utm_source=template&utm_campaign=omniroute)

## What you get

- The official OmniRoute image, pinned to a tested stable release.
- One service with a volume. Providers, API keys, usage logs and settings live in SQLite on the volume, so redeploys keep them.
- A dashboard password generated on the first boot. The setup wizard never opens to strangers, and the `/v1` API answers only to API keys you issue.
- The secrets OmniRoute generates on the first boot (session signing and encryption of saved provider keys) are kept on the volume, so they survive redeploys.
- Daily checks for new OmniRoute releases. Each one is smoke-tested before it reaches you.

## After deploying

1. Open the OmniRoute service's public URL. The first boot takes a minute.
2. Log in with `INITIAL_PASSWORD` from the service's **Variables** tab.
3. Connect a provider under **Providers**: paste an API key (OpenAI, Anthropic, Gemini, OpenRouter, Groq and many more), pick one of the free tiers, or add any OpenAI-compatible API.
4. Create an API key under **API Manager**.
5. Point your tools at `https://<your domain>/v1` with that key. It works with Claude Code, Codex, Cursor, Cline, OpenCode and any OpenAI SDK.

```bash
curl https://<your domain>/v1/chat/completions \
  -H "Authorization: Bearer <your OmniRoute key>" \
  -H "Content-Type: application/json" \
  -d '{"model":"<provider>/<model>","messages":[{"role":"user","content":"Hello"}]}'
```

Group models into **Combos** to fall back from one provider to the next when a quota runs out.

## Variables

| Variable | Default | Purpose |
|---|---|---|
| `INITIAL_PASSWORD` | generated | Dashboard password. Only read on the first boot; change it later under **Settings → Security** |
| `NEXT_PUBLIC_BASE_URL` | `https://${{RAILWAY_PUBLIC_DOMAIN}}` | Public URL, used in dashboard links and OAuth callbacks. Update it if you add your own domain |
| `OMNIROUTE_MEMORY_MB` | `1024` | Node.js heap in MB. Raise it for coding agents with long contexts |

The template sets these in the Dockerfile: `PORT=8080`, `DATA_DIR=/data`, `REQUIRE_API_KEY=true` (the `/v1` API needs a key) and `AUTH_COOKIE_SECURE=true` (login cookies only travel over HTTPS). Public networking should point at port `8080`. OmniRoute reads many more [environment variables](https://github.com/cheaper-inference/OmniRoute/blob/main/.env.example); most of its settings live in the dashboard.

## Storage

The volume is mounted at `/data`. It holds the SQLite database (`storage.sqlite`), its automatic backups, logs, and `server.env`, which keeps the secrets OmniRoute generated on the first boot. Keep it: without `server.env` the saved provider keys can't be decrypted.

## Memory

The default 1 GB heap is enough for the dashboard and chat. Coding agents that send long contexts (Claude Code, Codex) need more: OmniRoute's docs suggest `OMNIROUTE_MEMORY_MB=8192` and a service limit above it for one agent.

## What this template leaves out

The template uses OmniRoute's standard image. Providers that sign in through a real browser session (Gemini Web, Claude web) need OmniRoute's larger `-web` image and are not included. Desktop features such as the system tray, the MITM certificate installer and local CLI installers don't apply on a server.

## Updates

A GitHub Action checks OmniRoute's releases once a day. When there is a new one, it builds the template on it and runs the smoke test (`scripts/smoke-test.sh`). Only releases that pass are merged. Failures open an issue instead.

When a bump lands, Railway shows an **update available** notice in your project. Updates are opt-in: apply them when it suits you. Your volume is kept. OmniRoute backs up and migrates its database on start.

## Local testing

`scripts/smoke-test.sh` builds the image and starts it from `docker-compose.yml` next to a stand-in for an OpenAI-compatible provider (`scripts/fake-openai.py`). It checks that the server runs as an unprivileged user with its database and secrets on the volume, that the dashboard and the `/v1` API refuse requests without a login or key, that the generated password works, that an API key issued in the dashboard routes a chat to a connected provider, and that logins, keys and providers survive a restart.

## License

The files in this repository are MIT licensed. OmniRoute is released under the [MIT License](https://github.com/cheaper-inference/OmniRoute/blob/main/LICENSE). This template runs the image unmodified.
