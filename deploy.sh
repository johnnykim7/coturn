#!/bin/bash
# deploy.sh - coturn 배포 스크립트 (CI/CD 도입 전 임시)
# 배포 디렉토리: /home/therecommerce/coturn/
#   ├── .env
#   ├── coturn 소스 (Docker 빌드용)
#   └── docker-compose.yml
#
# 사용법: ./deploy.sh
set -e

SERVER="therecommerce@172.30.1.68"
SSH_KEY="$HOME/.ssh/id_ed25519"
REMOTE="/home/therecommerce/coturn"

# ── 헬퍼 함수 ───────────────────────────────────────────
ssh_run() { ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no -o IdentitiesOnly=yes "$SERVER" "$@"; }
scp_send() { scp -i "$SSH_KEY" -o StrictHostKeyChecking=no -o IdentitiesOnly=yes "$@"; }
rsync_send() { rsync -az --delete -e "ssh -i $SSH_KEY -o StrictHostKeyChecking=no -o IdentitiesOnly=yes" "$@"; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

ssh_run "mkdir -p $REMOTE"

# ── coturn 소스 전송 ─────────────────────────────────────
echo "━━━ coturn 소스 전송 ━━━"
rsync_send \
  --exclude=build/ --exclude=.git/ \
  "$SCRIPT_DIR/" "$SERVER:$REMOTE/"
echo "✅ coturn 소스 전송 완료"

# ── 설정 전송 (rsync --delete 이후에 덮어쓰기) ──────────
echo "━━━ 설정 전송 ━━━"
scp_send "$SCRIPT_DIR/.env" "$SERVER:$REMOTE/.env"
scp_send "$SCRIPT_DIR/docker-compose.prod.yml" "$SERVER:$REMOTE/docker-compose.yml"

# ── Docker Compose 빌드 & 재시작 ─────────────────────────
echo "━━━ Docker 빌드 & 재시작 ━━━"
ssh_run "cd $REMOTE && docker compose -f docker-compose.yml down --remove-orphans && docker compose -f docker-compose.yml up -d --build"

echo ""
sleep 2
ssh_run "cd $REMOTE && docker compose -f docker-compose.yml ps"
echo ""
echo "✅ 배포 완료 → $SERVER:$REMOTE"
echo "   coturn TURN/STUN: udp://<공인IP>:3478"
