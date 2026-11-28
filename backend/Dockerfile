# Her Docker barındırmasında çalışır (Railway, Fly.io, kendi VPS'in).
#   docker build -t arac-teshis-api backend
#   docker run -p 8787:8787 -e ANTHROPIC_API_KEY=... -e GOOGLE_MAPS_API_KEY=... arac-teshis-api
FROM node:22-alpine

WORKDIR /app
ENV NODE_ENV=production PORT=8787

COPY package.json server.js ./

USER node
EXPOSE 8787

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD wget -qO- http://127.0.0.1:${PORT}/health || exit 1

CMD ["node", "server.js"]
