# Her Docker barındırmasında çalışır (Natro VPS, Railway, Fly.io).
#   docker build -t arac-teshis-api backend
#   docker run -d -p 8787:8787 -v arac-teshis-data:/app/data \
#     -e ANTHROPIC_API_KEY=... -e GOOGLE_MAPS_API_KEY=... -e ADMIN_PASSWORD=... arac-teshis-api
# Veritabanı /app/data içindedir; -v ile kalıcı bir birime bağlanmazsa yeniden kurulumda silinir.
FROM node:22-alpine

WORKDIR /app
ENV NODE_ENV=production PORT=8787 DB_PATH=/app/data/arac-teshis.db NODE_NO_WARNINGS=1

COPY package.json app.cjs server.js db.js admin.js legal.js features.js accounts.js ./
COPY web ./web
RUN mkdir -p /app/data && chown node:node /app/data

USER node
EXPOSE 8787
VOLUME ["/app/data"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD wget -qO- http://127.0.0.1:${PORT}/health || exit 1

CMD ["node", "server.js"]
