# -------------------------------------------------------
# 1) Build Angular SSR (browser + server)
# -------------------------------------------------------
FROM node:20-alpine AS builder
WORKDIR /app

COPY package*.json ./
RUN npm ci

COPY . .
RUN npm run build


# -------------------------------------------------------
# 2) Runtime: the Node SSR server serves pages and static files
# -------------------------------------------------------
FROM node:20-alpine AS runtime
# tini forwards SIGTERM; node as PID 1 ignores it
RUN apk add --no-cache tini
WORKDIR /app

ENV PORT=4000 NODE_ENV=production

COPY --from=builder /app/dist/angular /app

EXPOSE 4000

HEALTHCHECK --interval=30s --timeout=5s \
  CMD wget -qO- http://127.0.0.1:4000/ || exit 1

ENTRYPOINT ["/sbin/tini", "--"]
CMD ["node", "server/server.mjs"]
