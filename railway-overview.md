# Deploy and Host OmniRoute (Self-Hosted AI Gateway, OpenRouter Alternative) on Railway

OmniRoute is an open-source AI gateway and LLM proxy. It puts one OpenAI-compatible API in front of Claude, GPT, Gemini, DeepSeek, Kimi and hundreds of other providers, many with free tiers, and falls back to the next provider when one hits its quota. It is a self-hosted alternative to OpenRouter and LiteLLM.

![The OmniRoute dashboard: usage analytics across providers](https://raw.githubusercontent.com/cheaper-inference/omniroute/f89a025ffb0b1713b3120412e12829fcadd38dfc/docs/screenshots/MainOmniRoute.png)

## About Hosting OmniRoute

This template runs the official OmniRoute image as one service, with its SQLite database on a Railway volume.

Out of the box, a fresh OmniRoute waits for someone to finish its setup wizard. This template sets a generated dashboard password on the first boot, and the `/v1` API only answers to API keys you issue, so a stranger can't use your providers or claim your instance.

After deploying:

1. Open the OmniRoute service's public URL.
2. Log in with `INITIAL_PASSWORD` from the service's Variables tab.
3. Connect a provider under Providers: paste an API key or pick a free tier.
4. Create an API key under API Manager, and point your tools at `https://<your domain>/v1`.

A GitHub Action checks for new OmniRoute releases every day and smoke-tests each one before it reaches you. Railway then shows an update notice in your project, and you apply it when it suits you. Your volume is kept.

## Common Use Cases

- Give Claude Code, Codex, Cursor or Cline one endpoint for every model you pay for
- Stack free tiers from several providers and fall back between them automatically
- Share your provider keys with a team through separate, revocable API keys
- Track token usage and cost per key, per provider and per model
- Replace OpenRouter or LiteLLM with a gateway you control

## Dependencies for OmniRoute Hosting

- One service with a volume; OmniRoute keeps everything in SQLite
- At least one model provider: an API key, a free tier, or any OpenAI-compatible API

### Deployment Dependencies

- OmniRoute: https://github.com/cheaper-inference/OmniRoute
- OmniRoute docs: https://github.com/cheaper-inference/OmniRoute/tree/main/docs
- Template source: https://github.com/railhost/omniroute-railway

### Implementation Details

The volume is mounted at `/data`. It holds the database, its backups, logs and `server.env`, where OmniRoute keeps the secrets it generates on the first boot. Those secrets encrypt your saved provider keys, so keep the volume.

The default 1 GB heap suits the dashboard and chat. For coding agents with long contexts, raise `OMNIROUTE_MEMORY_MB` and the service's memory to match.

## Why Deploy OmniRoute on Railway?

Railway is a singular platform to deploy your infrastructure stack. Railway will host your infrastructure so you don't have to deal with configuration, while allowing you to vertically and horizontally scale it.

By deploying OmniRoute on Railway, you are one step closer to supporting a complete full-stack application with minimal burden. Host your servers, databases, AI agents, and more on Railway.
