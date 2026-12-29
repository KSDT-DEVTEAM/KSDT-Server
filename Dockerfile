FROM node:22-alpine

WORKDIR /app
COPY --chown=node:node services/health/server.js ./server.js
USER node
EXPOSE 8080
CMD ["node", "server.js"]
