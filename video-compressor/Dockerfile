FROM node:22-bookworm-slim

RUN apt-get update \
  && apt-get install -y --no-install-recommends ffmpeg \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --chown=node:node server.js ./server.js
COPY --chown=node:node package.json ./package.json
USER node
ENV NODE_ENV=production
EXPOSE 10000

CMD ["node", "server.js"]
