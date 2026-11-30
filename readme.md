# Core Microservice (Full Docker)

Core service berbasis **Python 3.12 / Django 5.2 ASGI (Daphne)**, **Huey Task Queue**, **PostgreSQL 16**, **Redis 7**, dan opsional **Nginx**.

---

## Requirements
- Docker Engine & Docker Compose v2 (`docker compose`)
- Bash (Linux / macOS / WSL2 / Git Bash)

---

## Instalasi

```bash
chmod +x docker.sh
./docker.sh
```

> Cukup jalankan `./docker.sh` tanpa argumen:
> - **Belum ter-install**: otomatis membuat network `microservice_net`, generate `.env` & `microservice.docker.yaml` dengan password acak, build image, migrasi database, `collectstatic`, dan menyalakan semua service (`postgres`, `redis`, `web`, `worker-high`, `worker-low`).
> - **Sudah ter-install**: otomatis menyalakan container (`up`) dan menampilkan status.

Jika ingin menyertakan Nginx reverse proxy (port `80`):
```bash
./docker.sh install --nginx
```

---

## Perintah Pengelolaan

| Perintah | Fungsi |
| :--- | :--- |
| `./docker.sh` | Instalasi otomatis (awal) atau start container (`up`) |
| `./docker.sh status` | Cek status container, healthcheck, dan network |
| `./docker.sh logs [service]` | Lihat log container secara live |
| `./docker.sh up` / `down` / `restart` | Start, stop, atau restart container core |
| `./docker.sh migrate` | Jalankan migrasi Django & `collectstatic` |
| `./docker.sh compilemessages` | Kompilasi file locale (`.po` -> `.mo`) |
| `./docker.sh createsuperuser` | Buat akun superuser Django |
| `./docker.sh shell [django]` | Masuk ke bash container `web` (atau Django shell) |
| `./docker.sh backup` | Dump database PostgreSQL ke folder `backups/` |
| `./docker.sh update` | Rebuild image, migrasi, dan restart service |
| `./docker.sh clean` | Hapus container berhenti dan dangling images |
| `./docker.sh help` | Tampilkan daftar bantuan perintah |
