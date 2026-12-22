# entrypoint.sh
#!/bin/sh
set -eu

export NODE_ENV="${NODE_ENV:-production}"

pnpm exec prisma migrate deploy
exec pnpm run start:prod
