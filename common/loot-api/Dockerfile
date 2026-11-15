FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production

COPY package*.json ./
RUN if [ -f package-lock.json ]; then npm ci --omit=dev; else npm install --omit=dev; fi

COPY src ./src

USER node
EXPOSE 3000
# The hosting platform provides PORT and the other environment variables (see DEPLOY.md)
CMD ["node", "src/server.js"]
