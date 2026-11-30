#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Core Microservice Docker Installer & Management Script
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

export DOCKER_BUILDKIT=1
export COMPOSE_DOCKER_CLI_BUILD=1

ENV_FILE=".env"
ENV_EXAMPLE=".env.docker.example"
YAML_FILE="microservice.docker.yaml"
YAML_EXAMPLE="microservice.example.yaml"
DEFAULT_NETWORK="microservice_net"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info()    { echo -e "${CYAN}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[OK]${NC} $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*" >&2; }

check_prerequisites() {
    if ! command -v docker >/dev/null 2>&1; then
        error "Docker tidak ditemukan. Silakan install Docker Engine terlebih dahulu."
        exit 1
    fi
    if ! docker info >/dev/null 2>&1; then
        error "Docker daemon tidak berjalan atau user tidak memiliki akses."
        exit 1
    fi
    if ! docker compose version >/dev/null 2>&1; then
        error "Docker Compose v2 ('docker compose') tidak ditemukan."
        exit 1
    fi
}

generate_secret() {
    local bytes="${1:-24}"
    if command -v openssl >/dev/null 2>&1; then
        openssl rand -hex "$bytes"
    elif command -v python3 >/dev/null 2>&1; then
        python3 -c "import secrets; print(secrets.token_hex($bytes))"
    else
        tr -dc 'a-f0-9' </dev/urandom | head -c "$((bytes * 2))"
    fi
}

load_env() {
    if [[ -f "$ENV_FILE" ]]; then
        set -a
        # shellcheck disable=SC1090
        source "$ENV_FILE"
        set +a
    fi
}

ensure_network() {
    local net_name="${DOCKER_NETWORK:-$DEFAULT_NETWORK}"
    if ! docker network inspect "$net_name" >/dev/null 2>&1; then
        info "Membuat shared external network '$net_name'..."
        docker network create "$net_name" >/dev/null
        success "Network '$net_name' berhasil dibuat (siap dipakai stack modul lain)."
    else
        info "Shared network '$net_name' sudah tersedia."
    fi
}

init_configs() {
    local use_nginx="${1:-false}"

    mkdir -p deploy/postgres/init backups

    if [[ ! -f "$ENV_FILE" ]]; then
        if [[ ! -f "$ENV_EXAMPLE" ]]; then
            error "Template $ENV_EXAMPLE tidak ditemukan."
            exit 1
        fi
        info "Membuat $ENV_FILE dari $ENV_EXAMPLE dengan kredensial acak..."
        cp "$ENV_EXAMPLE" "$ENV_FILE"

        local secret_key pg_pass redis_pass profiles_val=""
        secret_key="$(generate_secret 32)"
        pg_pass="$(generate_secret 16)"
        redis_pass="$(generate_secret 16)"
        if [[ "$use_nginx" == "true" ]]; then
            profiles_val="nginx"
        fi

        sed -i.bak \
            -e "s|^SECRET_KEY=.*|SECRET_KEY=${secret_key}|" \
            -e "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=${pg_pass}|" \
            -e "s|^REDIS_PASSWORD=.*|REDIS_PASSWORD=${redis_pass}|" \
            -e "s|^COMPOSE_PROFILES=.*|COMPOSE_PROFILES=${profiles_val}|" \
            "$ENV_FILE"
        rm -f "${ENV_FILE}.bak"
        success "$ENV_FILE berhasil dibuat."
    else
        warn "$ENV_FILE sudah ada, melewati generate ulang."
    fi

    load_env

    if [[ ! -f "$YAML_FILE" ]]; then
        if [[ ! -f "$YAML_EXAMPLE" ]]; then
            error "Template $YAML_EXAMPLE tidak ditemukan."
            exit 1
        fi
        info "Membuat $YAML_FILE dari $YAML_EXAMPLE..."
        cp "$YAML_EXAMPLE" "$YAML_FILE"
        sed -i.bak \
            -e "s|\${REDIS_PASSWORD}|${REDIS_PASSWORD:-}|g" \
            -e "s|\${POSTGRES_PASSWORD}|${POSTGRES_PASSWORD:-toor}|g" \
            "$YAML_FILE"
        rm -f "${YAML_FILE}.bak"
        success "$YAML_FILE berhasil dibuat."
    else
        warn "$YAML_FILE sudah ada, melewati generate ulang."
    fi
}

cmd_install() {
    local use_nginx="false"

    for arg in "$@"; do
        case "$arg" in
            --nginx) use_nginx="true" ;;
            --yes|-y) ;;
        esac
    done

    check_prerequisites

    init_configs "$use_nginx"
    ensure_network

    info "Membangun Docker image core microservice..."
    docker compose build

    info "Menjalankan database (postgres & redis)..."
    docker compose up -d postgres redis

    info "Menjalankan migrasi database & collectstatic..."
    docker compose run --rm migrate

    info "Menyalakan semua service core..."
    docker compose up -d

    echo ""
    success "Instalasi core microservice selesai!"
    cmd_status
    echo ""
    info "Akses Django ASGI : http://localhost:${APP_PORT:-8008}"
    if [[ "${COMPOSE_PROFILES:-}" == *"nginx"* ]]; then
        info "Akses via Nginx   : http://localhost:${NGINX_HTTP_PORT:-80}"
    fi
    info "Shared Network    : ${DOCKER_NETWORK:-$DEFAULT_NETWORK}"
    info "Tips: Stack modul lain (whatsapp/telegram/ntfy) cukup join ke network '${DOCKER_NETWORK:-$DEFAULT_NETWORK}'."
}

cmd_up() {
    check_prerequisites
    load_env
    ensure_network
    docker compose up -d "$@"
    cmd_status
}

cmd_down() {
    check_prerequisites
    load_env
    docker compose down "$@"
}

cmd_restart() {
    check_prerequisites
    load_env
    ensure_network
    docker compose restart "$@"
}

cmd_logs() {
    check_prerequisites
    load_env
    docker compose logs -f --tail=100 "$@"
}

cmd_status() {
    check_prerequisites
    load_env
    echo ""
    docker compose ps
    echo ""
    local net_name="${DOCKER_NETWORK:-$DEFAULT_NETWORK}"
    if docker network inspect "$net_name" >/dev/null 2>&1; then
        local count
        count="$(docker network inspect -f '{{len .Containers}}' "$net_name" 2>/dev/null || echo "0")"
        info "Network '$net_name': aktif ($count container terhubung)"
    fi
}

cmd_migrate() {
    check_prerequisites
    load_env
    ensure_network
    docker compose run --rm migrate
}

cmd_createsuperuser() {
    check_prerequisites
    load_env
    docker compose exec web python manage.py createsuperuser
}

cmd_shell() {
    check_prerequisites
    load_env
    local target="${1:-bash}"
    if [[ "$target" == "django" ]]; then
        docker compose exec web python manage.py shell
    else
        docker compose exec web bash
    fi
}

cmd_backup() {
    check_prerequisites
    load_env
    mkdir -p backups
    local ts outfile
    ts="$(date +%Y%m%d_%H%M%S)"
    outfile="backups/${POSTGRES_DB:-microservice}_${ts}.sql.gz"
    info "Membackup database '${POSTGRES_DB:-microservice}' ke $outfile..."
    docker compose exec -T postgres pg_dump -U "${POSTGRES_USER:-postgres}" "${POSTGRES_DB:-microservice}" | gzip > "$outfile"
    success "Backup tersimpan: $outfile"
}

cmd_update() {
    check_prerequisites
    load_env
    ensure_network
    info "Rebuild image & update container..."
    docker compose build
    docker compose run --rm migrate
    docker compose up -d --remove-orphans
    success "Update selesai."
    cmd_status
}

cmd_compilemessages() {
    check_prerequisites
    load_env
    info "Mengompilasi file locale (.po -> .mo)..."
    docker compose exec web python manage.py compilelocale
}

cmd_clean() {
    check_prerequisites
    info "Membersihkan container berhenti dan dangling images..."
    docker compose rm -f
    docker image prune -f
    success "Pembersihan selesai."
}

cmd_help() {
    cat <<EOF
Core Microservice Docker Manager

Penggunaan:
  ./docker.sh <command> [options]

Commands:
  install [--nginx] [-y]   Setup awal: buat network, generate .env & yaml, build, migrate, dan start
  up [service...]          Start container core (memastikan network tersedia)
  down                     Stop & hapus container core (volume & shared network tetap aman)
  restart [service...]     Restart semua atau service tertentu
  logs [service...]        Lihat log secara live
  status                   Tampilkan status container & info shared network
  migrate                  Jalankan migrasi Django & collectstatic
  compilemessages          Kompilasi file terjemahan Django (.po -> .mo)
  createsuperuser          Buat akun superuser Django
  shell [django]           Masuk ke bash container web (atau Django shell jika 'django')
  backup                   Dump database PostgreSQL ke folder backups/
  update                   Rebuild image, jalankan migrasi, dan restart service
  clean                    Hapus container stopped & dangling images
  help                     Tampilkan bantuan ini
EOF
}

main() {
    if [[ $# -eq 0 ]]; then
        if [[ ! -f "$ENV_FILE" || ! -f "$YAML_FILE" ]]; then
            cmd_install
        else
            cmd_up
        fi
        return
    fi

    local cmd="$1"
    shift || true

    case "$cmd" in
        install)         cmd_install "$@" ;;
        up)              cmd_up "$@" ;;
        down)            cmd_down "$@" ;;
        restart)         cmd_restart "$@" ;;
        logs)            cmd_logs "$@" ;;
        status)          cmd_status "$@" ;;
        migrate)         cmd_migrate "$@" ;;
        compilemessages) cmd_compilemessages ;;
        createsuperuser) cmd_createsuperuser "$@" ;;
        shell)           cmd_shell "$@" ;;
        backup)          cmd_backup "$@" ;;
        update)          cmd_update "$@" ;;
        clean)           cmd_clean ;;
        help|-h|--help)  cmd_help ;;
        *)
            error "Command tidak dikenal: $cmd"
            cmd_help
            exit 1
            ;;
    esac
}

main "$@"
