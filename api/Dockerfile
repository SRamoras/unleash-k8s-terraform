FROM node:24.22.1-alpine3.23 AS build
WORKDIR /unleash
RUN corepack enable

# Dependencies first: this layer is reused while these files do not change
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY patches ./patches
COPY frontend/package.json ./frontend/
RUN pnpm install --frozen-lockfile --ignore-scripts

# Then the source
COPY . .
RUN pnpm prepare:backend
RUN CI=true pnpm prune --prod --ignore-scripts


FROM node:24.22.1-alpine3.23
ENV NODE_ENV=production TZ=UTC
WORKDIR /unleash

COPY --from=build /unleash/package.json ./
COPY --from=build /unleash/node_modules ./node_modules
COPY --from=build /unleash/dist ./dist
# The API reads these two files at startup, even with a separate frontend
COPY --from=build /unleash/frontend/index.html /unleash/frontend/public/favicon.ico ./frontend/build/

EXPOSE 4242
USER 1000
CMD ["node", "dist/server.js"]
