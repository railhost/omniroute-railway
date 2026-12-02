# OmniRoute for Railway.
# Builds on the official OmniRoute image, pinned to a release. The update
# workflow (.github/workflows/update.yml) bumps OMNIROUTE_VERSION after a
# smoke test.
#
# The additions: data on the Railway volume at /data, and docker-entrypoint.sh,
# which fixes volume ownership and then runs OmniRoute as the image's
# unprivileged `node` user.
ARG OMNIROUTE_VERSION=3.8.54
FROM diegosouzapw/omniroute:${OMNIROUTE_VERSION}

# The upstream image switches to `node` before its entrypoint. Railway mounts
# volumes as root, so start as root and let docker-entrypoint.sh drop privileges.
USER root
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# DATA_DIR holds the SQLite database, logs, backups and server.env, where
# OmniRoute keeps the secrets it generates on the first boot (JWT_SECRET,
# STORAGE_ENCRYPTION_KEY, API_KEY_SECRET).
# REQUIRE_API_KEY is the image default; it is repeated here because the /v1
# proxy must never answer without a key on a public domain.
# AUTH_COOKIE_SECURE marks login cookies HTTPS-only, as Railway serves HTTPS.
ENV PORT=8080 \
    DATA_DIR=/data \
    REQUIRE_API_KEY=true \
    AUTH_COOKIE_SECURE=true \
    NEXT_TELEMETRY_DISABLED=1

EXPOSE 8080
ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["node", "dev/run-standalone.mjs"]
