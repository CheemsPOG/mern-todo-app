FROM node:18-bookworm-slim

WORKDIR /app

COPY package.json package-lock.json* ./
RUN npm install --omit=dev

COPY . .

ENV PORT=8000
EXPOSE 8000

CMD ["node", "server.js"]
