# ---- build stage: install production dependencies only ----
# Pinned by digest so the base image can't change under us; Dependabot or a manual bump updates it.
FROM node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400 AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev

# ---- runtime stage: small image, non-root user, no npm/build tools needed ----
FROM node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400
ENV NODE_ENV=production
WORKDIR /app
# Patch OS packages, then delete the package managers that ship with the base
# image (npm, npx, corepack, yarn). The app never needs them at runtime, and
# removing them removes their vulnerabilities and gives an attacker fewer tools.
RUN apk upgrade --no-cache \
 && rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
           /usr/local/bin/corepack /opt/yarn-* /usr/local/bin/yarn /usr/local/bin/yarnpkg
COPY --from=deps /app/node_modules ./node_modules
COPY src ./src
COPY package.json ./
# The node image ships an unprivileged "node" user (uid 1000).
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=3s CMD ["wget", "-q", "--spider", "http://127.0.0.1:3000/healthz"]
CMD ["node", "src/server.js"]
