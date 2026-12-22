FROM node:22-bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends openssl \
    && rm -rf /var/lib/apt/lists/*
RUN npm install -g pnpm@10.2.1

USER node

WORKDIR /home/node/app

COPY --chown=node:node . .

RUN CI=true DATABASE_URL=postgresql://root:root@localhost:5432/root pnpm install --frozen-lockfile
RUN pnpm run build

EXPOSE 3000

RUN chmod +x /home/node/app/entrypoint.sh

CMD ["/home/node/app/entrypoint.sh"]
