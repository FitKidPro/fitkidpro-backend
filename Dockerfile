# ─────────────────────────────────────────────────────────────
# FIT KID PRO — Dockerfile
# Multi-stage build: deps → builder → production
# Final image is lean (~150MB) with no dev dependencies
# ─────────────────────────────────────────────────────────────

# Stage 1: Install ALL dependencies (including dev for build/test)
FROM node:18-alpine AS deps
WORKDIR /app
COPY package*.json ./
RUN npm ci --include=dev

# Stage 2: Production dependencies only
FROM node:18-alpine AS prod-deps
WORKDIR /app
COPY package*.json ./
RUN npm ci --omit=dev && npm cache clean --force

# Stage 3: Final production image
FROM node:18-alpine AS production

# Install dumb-init for proper signal handling in containers
RUN apk add --no-cache dumb-init curl

# Create non-root user for security
RUN addgroup -g 1001 -S nodejs && \
    adduser  -S fitkidpro -u 1001

WORKDIR /app

# Copy production node_modules from prod-deps stage
COPY --from=prod-deps --chown=fitkidpro:nodejs /app/node_modules ./node_modules

# Copy app source
COPY --chown=fitkidpro:nodejs src/ ./src/
COPY --chown=fitkidpro:nodejs package*.json ./

# Create logs directory
RUN mkdir -p logs && chown fitkidpro:nodejs logs

# Build args for image metadata
ARG BUILD_DATE
ARG GIT_SHA
ARG VERSION

# Image labels (OCI standard)
LABEL org.opencontainers.image.title="Fit Kid Pro API" \
      org.opencontainers.image.description="Backend API for Fit Kid Pro youth fitness app" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${GIT_SHA}" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.source="https://github.com/your-org/fitkidpro-backend"

# Switch to non-root user
USER fitkidpro

# Expose port
EXPOSE 5000

# Health check — Docker will restart the container if this fails
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
  CMD curl -f http://localhost:5000/health || exit 1

# Use dumb-init to handle signals properly (graceful shutdown)
ENTRYPOINT ["dumb-init", "--"]
CMD ["node", "src/server.js"]
