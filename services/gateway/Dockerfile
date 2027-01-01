# Deploy image for services/gateway. Build from the repo root, since the gateway bundles workspace
# packages: `fly deploy --config services/gateway/fly.toml` (see services/gateway/fly.toml).
FROM node:24-slim AS build
WORKDIR /repo
RUN corepack enable
COPY . .
RUN pnpm install --frozen-lockfile --filter "@homer/gateway..." \
 && pnpm --filter @homer/gateway build
# The Swytchcode program, which decides every step of a mover check (ADR-0029). pnpm-lock.yaml pins
# its version and checks its package. This checks the file itself, and stops the build on another
# version or another kind of machine. After a new version, put its hash here.
RUN cp node_modules/.pnpm/swytchcode-cli-linux-x64@2.28.5/node_modules/swytchcode-cli-linux-x64/bin/swytchcode /swytchcode \
 && echo "3e270a4bfc231aaf33542acb8ff9d54f462a0ed68f3e25f27244b031e7b23c67  /swytchcode" | sha256sum -c - \
 && chmod 0555 /swytchcode

# The runtime image holds only Node, the bundle with its data files and the Swytchcode program: no
# node_modules, no sources, no secrets. All of it belongs to root, and the gateway runs as node, so
# it can't change its own rules. What it writes goes to /tmp (src/errands/boot.ts).
FROM node:24-slim
ENV NODE_ENV=production HOST=0.0.0.0 PORT=8080
WORKDIR /app
COPY --from=build /repo/services/gateway/dist ./
COPY --from=build /swytchcode ./bin/swytchcode
USER node
EXPOSE 8080
CMD ["node", "index.mjs"]
