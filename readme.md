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


---

## Tips & Troubleshooting

1. **Port sudah terpakai (`Bind for 0.0.0.0:5432 / 6379 / 8008 failed: port is already allocated`)**
   - Ubah host port di `.env` (`POSTGRES_PORT=5433`, `REDIS_PORT=6380`, `APP_PORT=8009`, atau `NGINX_HTTP_PORT=8080`), lalu jalankan ulang `./docker.sh up`.
   - Tidak perlu mengubah `microservice.docker.yaml` karena komunikasi antar-container di `microservice_net` tetap memakai port internal (`5432` / `6379`).

2. **`service "migrate" didn't complete successfully` (`STATIC_ROOT` belum diset)**
   - Pastikan `STATIC_ROOT: /app/staticfiles` ada di `microservice.docker.yaml` (atau `STATIC_ROOT = BASE_DIR / 'staticfiles'` di `setup/settings.py`), lalu jalankan ulang `./docker.sh`.

3. **`KeyError: 'whatsapp'` / `'telegram'` / `'notification'` pada container worker**
   - Artinya image `microservice-core:latest` belum menyertakan folder modul terbaru.
   - Rebuild image dari folder **root** lalu recreate worker di folder modul:
     ```bash
     ./docker.sh update
     cd {nama_module} && ./docker.sh down && ./docker.sh up
     ```

4. **Perubahan di `microservice.example.yaml` tidak otomatis masuk ke `microservice.docker.yaml`**
   - `docker.sh` hanya men-generate `microservice.docker.yaml` sekali saat file belum ada. Untuk regenerate ulang dari template terbaru tanpa menimpa `.env`:
     ```bash
     rm microservice.docker.yaml
     ./docker.sh install
     ```
   - Pastikan section modul seperti `TELEGRAM:` dan `NOTIFICATION:` memakai format nested YAML (bukan dot-notation `TELEGRAM.HOST`), agar terbaca oleh `yamlconfig`.

5. **Perubahan kode tidak berefek setelah rebuild**
   - Jika ada lebih dari satu salinan folder project, pastikan kamu menjalankan `./docker.sh` di folder yang benar-benar di-mount oleh container (cek dengan `docker inspect <nama-container> --format "{{range .Mounts}}{{.Source}} -> {{.Destination}}{{println}}{{end}}"`).
