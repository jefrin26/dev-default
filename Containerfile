# Build stage: the toolchain (npm, TypeScript, Vite) stays out of the final image.
FROM docker.io/library/node:26-alpine AS build

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci --include=dev

COPY index.html vite.config.ts tsconfig.json tsconfig.app.json tsconfig.node.json ./
COPY src/ ./src/

RUN npm run build \
    && npm prune --omit=dev

# Runtime stage: plain Alpine plus the Node runtime. Alpine's `nodejs` package
# is much smaller than Debian slim + nodejs/npm, and npm is not installed because
# it is only needed while building.
FROM docker.io/library/alpine:3.25

ENV NODE_ENV=production \
    PORT=8080 \
    DATA_DIR=/app/data

# tini reaps orphaned children and forwards signals so Node shuts down cleanly
# when it runs as PID 1. The app user keeps UID/GID 1000 for rootless Podman's
# keep-id mapping used by compose.yml.
RUN apk add --no-cache nodejs tini \
    && addgroup -g 1000 app \
    && adduser -u 1000 -D -G app -h /app -s /sbin/nologin app

WORKDIR /app

COPY --from=build --chown=app:app /app/package.json ./
COPY --from=build --chown=app:app /app/node_modules ./node_modules
COPY --from=build --chown=app:app /app/dist ./dist
COPY --chown=app:app server/ ./server/

RUN mkdir -p /app/data && chown app:app /app/data

USER app
EXPOSE 8080

ENTRYPOINT ["/sbin/tini", "--"]
CMD ["node", "server/index.js"]
