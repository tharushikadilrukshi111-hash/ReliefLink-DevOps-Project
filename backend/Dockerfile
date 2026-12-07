FROM node:22-alpine

WORKDIR /app

# Install production dependencies
COPY package*.json ./
RUN npm ci --omit=dev

# Copy application source files
COPY --chown=node:node src/ ./src/
COPY --chown=node:node scripts/ ./scripts/

# Production runtime configuration
ENV NODE_ENV=production
ENV PORT=5000

# Run application as a non-root user
USER node

# Document the backend application port
EXPOSE 5000

# Start the backend server
CMD ["node", "src/server.js"]
