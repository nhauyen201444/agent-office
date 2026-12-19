#!/usr/bin/env bash
# agent-office: cài đặt và chạy bằng 1 lệnh trên Linux / macOS.
#   ./cai-dat.sh                 hỏi chọn Docker hay không Docker
#   ./cai-dat.sh docker          chạy bằng Docker (docker compose)
#   ./cai-dat.sh native          chạy thẳng trên máy (tự cài Go, Node, pnpm vào ~/.local)
#   ./cai-dat.sh start           bật lại office đã cài (theo kiểu đã chọn lần trước)
#   ./cai-dat.sh stop            tắt office
# Thêm --no-browser để không tự mở trình duyệt.
set -euo pipefail

cd "$(dirname "$0")"
REPO="$(pwd)"
URL="http://localhost:${DASHBOARD_PORT:-2704}"
STATE="${XDG_CONFIG_HOME:-$HOME/.config}/agent-office/one-click.mode"
LOG="$HOME/.agent-office/office.log"
BROWSER=1
MODE=""
for a in "$@"; do
  case "$a" in
    docker | native | start | stop) MODE="$a" ;;
    --no-browser) BROWSER=0 ;;
    -h | --help) sed -n '2,9p' "$0"; exit 0 ;;
    *) printf 'Không hiểu tùy chọn: %s\n' "$a" >&2; exit 2 ;;
  esac
done

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok() { printf '\033[1;32mOK\033[0m  %s\n' "$*"; }
die() { printf '\033[1;31mx\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

wait_office() { # $1 = số phút
  say "Chờ office mở ở $URL (tối đa $1 phút)"
  local end=$(($(date +%s) + $1 * 60))
  while [ "$(date +%s)" -lt "$end" ]; do
    if curl -fs -o /dev/null --max-time 5 "$URL/"; then echo; return 0; fi
    printf '.'
    sleep 5
  done
  echo
  return 1
}

open_office() {
  ok "agent-office đang chạy: $URL  (đăng nhập lần đầu: admin / admin, rồi đặt email và mật khẩu)"
  ok "Văn phòng 3D: $URL/office3d"
  [ "$BROWSER" = 1 ] || return 0
  if have open && [ "$(uname -s)" = Darwin ]; then open "$URL"
  elif have xdg-open; then xdg-open "$URL" >/dev/null 2>&1 || true
  fi
}

compose() {
  if docker compose version >/dev/null 2>&1; then docker compose "$@"
  elif have docker-compose; then docker-compose "$@"
  else die "Thiếu Docker Compose (cài Docker Desktop, hoặc gói docker-compose-plugin)"; fi
}

run_docker() { # $1 = 1 để build lại
  have docker || die "Chưa có Docker. Cài Docker Desktop (macOS) hoặc Docker Engine (Linux: https://docs.docker.com/engine/install/), rồi chạy lại."
  docker info >/dev/null 2>&1 || die "Docker chưa chạy (macOS: mở Docker Desktop; Linux: sudo systemctl start docker, và thêm user vào nhóm docker)."
  if [ ! -f .env ]; then
    cp .env.example .env
    ok "Đã tạo .env từ .env.example (sửa cổng, múi giờ, LLM_API_KEY ở đây nếu cần)"
  fi
  if [ "$1" = 1 ]; then
    say "Dựng và bật office bằng Docker (lần đầu mất 5-20 phút để tải image và build)"
    compose up -d --build
  else
    say "Bật office bằng Docker"
    compose up -d
  fi
  wait_office 30 && open_office || die "Office chưa mở. Xem log: docker compose logs --tail 100"
}

run_native() { # $1 = 1 để cài + build
  if [ "$1" = 1 ]; then
    say "Kiểm tra, cài Go / Node / pnpm nếu thiếu, rồi build (scripts/install.sh)"
    scripts/install.sh
  fi
  [ -x bin/office ] || die "Chưa có bin/office: chạy ./cai-dat.sh native"
  if curl -fs -o /dev/null --max-time 3 "$URL/"; then open_office; return; fi
  # Go / Node vừa cài vào ~/.local: thêm vào PATH cho tiến trình nền
  export PATH="$HOME/.local/go/bin:$HOME/.local/node/bin:$HOME/.local/bin:$PATH"
  mkdir -p "$(dirname "$LOG")"
  say "Bật office chạy nền (log: $LOG)"
  nohup ./bin/office run >>"$LOG" 2>&1 &
  echo $! >"$HOME/.agent-office/office.pid"
  wait_office 5 && open_office || die "Office chưa mở. Xem log: tail -n 100 $LOG"
}

stop_office() {
  case "$(cat "$STATE" 2>/dev/null || echo native)" in
    docker) compose down ;;
    *)
      pid="$(cat "$HOME/.agent-office/office.pid" 2>/dev/null || true)"
      if [ -n "$pid" ] && kill "$pid" 2>/dev/null; then ok "Đã tắt office (pid $pid)"; else say "Không thấy office chạy nền do script này bật"; fi
      ;;
  esac
}

case "$MODE" in
  start)
    [ -f "$STATE" ] || die "Chưa cài lần nào: chạy ./cai-dat.sh trước"
    if [ "$(cat "$STATE")" = docker ]; then run_docker 0; else run_native 0; fi
    exit 0
    ;;
  stop) stop_office; exit 0 ;;
  "")
    def=2
    have docker && docker info >/dev/null 2>&1 && def=1
    echo
    echo "  agent-office: cài đặt 1 click"
    echo "  1) Docker        (cần Docker; tách biệt khỏi máy, dễ gỡ)"
    echo "  2) Không Docker  (chạy thẳng trên máy; agent dùng được Claude Code / Codex đã đăng nhập)"
    read -r -p "Chọn 1 hoặc 2 (Enter = $def): " c || true
    [ "${c:-$def}" = 1 ] && MODE=docker || MODE=native
    ;;
esac

mkdir -p "$(dirname "$STATE")"
echo "$MODE" >"$STATE"
if [ "$MODE" = docker ]; then run_docker 1; else run_native 1; fi
