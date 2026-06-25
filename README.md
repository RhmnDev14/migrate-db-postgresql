# PostgreSQL Database Migration Script

Bash script untuk migrasi data PostgreSQL dari SOURCE (dev) ke TARGET (prod) dengan berbagai mode dan fitur keamanan bawaan.

## 📋 Daftar Isi

- [Gambaran Umum](#gambaran-umum)
- [Fitur Utama](#fitur-utama)
- [Requirement](#requirement)
- [Instalasi](#instalasi)
- [Cara Menggunakan](#cara-menggunakan)
- [Mode Operasi](#mode-operasi)
- [Penjelasan Code](#penjelasan-code)
- [Flow Diagram](#flow-diagram)
- [Contoh Penggunaan](#contoh-penggunaan)
- [Troubleshooting](#troubleshooting)
- [Keamanan & Safety Features](#keamanan--safety-features)

---

## 🎯 Gambaran Umum

Script `migrate_db.sh` adalah tool otomatis untuk migrasi database PostgreSQL dari environment dev ke prod. Script ini dirancang dengan fokus pada **keamanan**, **kemudahan penggunaan**, dan **kompatibilitas multi-OS**.

**Skenario Utama:**
- Database TARGET sudah memiliki data
- Perlu di-clear dan diisi ulang dari SOURCE
- Backup TARGET otomatis sebelum operasi

---

## ✨ Fitur Utama

### 1. Interactive Mode Selection
User dapat memilih mode migrasi langsung dari terminal tanpa perlu set environment variable.

```bash
Pilih mode migrasi:
  1) full     - DROP SCHEMA + restore schema & data dari dev [default]
  2) data     - Pertahankan schema, TRUNCATE tabel, isi data dari dev
  3) restore  - Kembalikan TARGET dari file backup yang ada
```

### 2. Restore Mode
Mengembalikan database TARGET ke kondisi backup sebelumnya dengan tampilan menu backup files yang tersedia.

### 3. Automatic Backup
TARGET selalu di-backup otomatis sebelum proses migrasi dimulai untuk jaring pengaman rollback.

### 4. Cross-OS Compatibility
Kompatibel dengan:
- ✓ macOS (Darwin)
- ✓ Linux (Ubuntu, CentOS, dll)
- ✓ Windows (Git Bash, WSL)

### 5. Dependency Check
Cek tools yang diperlukan (pg_dump, pg_restore, psql) sebelum mulai proses.

### 6. Input Validation
Validasi untuk mode selection dan backup number selection.

---

## 📦 Requirement

### Software Requirements
- **Bash 4.0+**
- **PostgreSQL Client Tools:**
  - `pg_dump` - untuk dump database
  - `pg_restore` - untuk restore database
  - `psql` - untuk execute SQL commands

### System Requirements
- **macOS:** PostgreSQL tools biasanya tersedia via Homebrew
- **Linux:** PostgreSQL tools tersedia di package manager
- **Windows:** Git Bash atau WSL dengan PostgreSQL installed

### Environment Files
Script memerlukan 2 file konfigurasi:
- `.env.dev` - Konfigurasi database SOURCE (dev)
- `.env.prod` - Konfigurasi database TARGET (prod)

**Format .env file:**
```env
DB_HOST=localhost
DB_PORT=5432
DB_NAME=dev
DB_USER=dev
DB_PASSWORD=your_password
```

---

## 🚀 Instalasi

### 1. Clone Repository
```bash
git clone <repository-url>
cd migrate-dev-to-prod
```

### 2. Setup Environment Files
```bash
# Copy template dan edit sesuai konfigurasi
cp .env.dev.example .env.dev
cp .env.prod.example .env.prod

# Edit dengan credentials database Anda
nano .env.dev
nano .env.prod
```

### 3. Buat Backup Directory
```bash
mkdir -p db_backups
```

### 4. Make Script Executable
```bash
chmod +x migrate_db.sh
```

### 5. Verify PostgreSQL Tools
```bash
pg_dump --version
pg_restore --version
psql --version
```

---

## 💻 Cara Menggunakan

### Mode Interaktif (Recommended)
Jalankan script tanpa environment variable untuk tampilan menu interaktif:

```bash
./migrate_db.sh .env.dev .env.prod
```

Script akan menampilkan:
1. OS detection
2. Dependency check
3. Connection summary
4. Mode selection menu

### Mode Automated
Tentukan mode via environment variable untuk scripting/CI-CD:

```bash
# Full mode - dump & restore schema + data
MODE=full ./migrate_db.sh .env.dev .env.prod

# Data mode - hanya restore data (schema dipertahankan)
MODE=data ./migrate_db.sh .env.dev .env.prod

# Restore mode - restore dari backup file
MODE=restore ./migrate_db.sh .env.dev .env.prod
```

### Custom Backup Directory
```bash
BACKUP_DIR=/custom/backup/path ./migrate_db.sh .env.dev .env.prod
```

---

## 🔄 Mode Operasi

### Mode 1: Full (Default)
**Deskripsi:** Migrasi lengkap schema dan data dari SOURCE ke TARGET

**Proses:**
1. Backup TARGET otomatis
2. Dump SOURCE (schema + data)
3. Drop SCHEMA public di TARGET
4. Restore schema dan data dari SOURCE
5. Sequence akan di-reset otomatis

**Kapan digunakan:**
- Migrasi rutin dev ke prod
- Sync penuh database
- Target tidak punya schema customization

**Contoh:**
```bash
./migrate_db.sh .env.dev .env.prod
# Pilih: 1 (atau tekan Enter, default adalah 1)
# Ketik: nama-database-target
```

### Mode 2: Data
**Deskripsi:** Hanya migrasi data, schema TARGET dipertahankan

**Proses:**
1. Backup TARGET otomatis
2. Dump SOURCE (data-only, no schema)
3. TRUNCATE semua tabel di TARGET
4. Restore hanya data dari SOURCE
5. Sequence di-reset dengan RESTART IDENTITY CASCADE

**Kapan digunakan:**
- Schema TARGET dikelola terpisah (migration tool)
- Update rutin data saja
- Backup custom schema yang sudah di-setup

**Contoh:**
```bash
MODE=data ./migrate_db.sh .env.dev .env.prod
# Ketik: nama-database-target
```

### Mode 3: Restore
**Deskripsi:** Kembalikan TARGET ke state dari backup file sebelumnya

**Proses:**
1. Backup TARGET (sebagai jaring pengaman)
2. List semua backup files (`prod_*.dump`)
3. User memilih backup mana yang mau di-restore
4. Restore database dari backup file yang dipilih

**Kapan digunakan:**
- Rollback setelah migrasi error
- Kembalikan state database yang lama
- Recover dari operational mistake

**Contoh:**
```bash
./migrate_db.sh .env.dev .env.prod
# Pilih: 3 (restore mode)
# Script tampilkan daftar backup
# Pilih: nomor backup yang mau di-restore
# Ketik: nama-database-target
```

**Output Restore Mode:**
```
[2/?] Daftar backup tersedia

  1) prod_dev_20260625_221436.dump  (884K, 25 Jun 2026, 22:14)
  2) prod_dev_20260625_221413.dump  (884K, 25 Jun 2026, 22:14)
  3) prod_dev_20260625_101359.dump  (884K, 25 Jun 2026, 10:14)

Pilih nomor backup [1]: 2
```

---

## 🔍 Penjelasan Code

### Section 0: Argumen & Konfigurasi
```bash
SRC_ENV="${1:-.env.dev}"           # File env SOURCE (default: .env.dev)
DST_ENV="${2:-.env.prod}"          # File env TARGET (default: .env.prod)
MODE="${MODE:-}"                   # Mode operasi (empty = interaktif)
TIMESTAMP="$(date +%Y%m%d_%H%M%S)" # Timestamp untuk backup file
BACKUP_DIR="${BACKUP_DIR:-./db_backups}"  # Directory untuk backup
```

**Penjelasan:**
- Argument parsing dengan default values
- MODE kosong berarti akan tampil menu interaktif
- TIMESTAMP untuk unique backup filename
- BACKUP_DIR bisa di-override via env var

### Section 0a: OS Detection
```bash
if [[ "$OSTYPE" == "darwin"* ]]; then
  OS_TYPE="macOS"
elif [[ "$OSTYPE" == "linux-gnu"* ]] || [[ "$OSTYPE" == "linux"* ]]; then
  OS_TYPE="Linux"
elif [[ "$OSTYPE" == "msys" ]] || [[ "$OSTYPE" == "cygwin" ]] || [[ "$OSTYPE" == "win32" ]]; then
  OS_TYPE="Windows (Git Bash)"
else
  OS_TYPE="$OSTYPE"
fi
```

**Penjelasan:**
- Deteksi OS untuk compatibility handling
- Berbeda command untuk macOS vs Linux
- Support Git Bash di Windows

### Section 0b: Dependency Check
```bash
for bin in "${tools_required[@]}"; do
  if command -v "$bin" >/dev/null 2>&1; then
    version=$("$bin" --version 2>&1 | head -n1)
    echo "  ✓ $bin"
    echo "    $version"
  else
    echo "  ✗ $bin (TIDAK DITEMUKAN)"
    tools_missing+=("$bin")
  fi
done
```

**Penjelasan:**
- Loop check setiap tool yang diperlukan
- `command -v` cek apakah binary ada di PATH
- Display versi setiap tool untuk visibility
- Exit dengan error jika ada tool yang missing

### Section 1: Load Environment Variables
```bash
load_env() {
  local file="$1" prefix="$2"
  host="$(grep -E '^DB_HOST=' "$file" | tail -n1 | cut -d= -f2-)"
  port="$(grep -E '^DB_PORT=' "$file" | tail -n1 | cut -d= -f2-)"
  name="$(grep -E '^DB_NAME=' "$file" | tail -n1 | cut -d= -f2-)"
  user="$(grep -E '^DB_USER=' "$file" | tail -n1 | cut -d= -f2-)"
  pass="$(grep -E '^DB_PASSWORD=' "$file" | tail -n1 | cut -d= -f2-)"
  eval "${prefix}_HOST=\$host"  # e.g., SRC_HOST=localhost
}
```

**Penjelasan:**
- Function untuk parse env file
- `grep -E` untuk find key-value pattern
- `tail -n1` untuk handle multiple definitions (ambil yang terakhir)
- `cut -d= -f2-` untuk extract nilai setelah `=`
- `eval` untuk dinamically set variabel

### Section 2: Interactive Mode Selection
```bash
if [[ -z "$MODE" ]]; then
  echo "Pilih mode migrasi:"
  read -r -p "Pilihan [1/2/3, default=1]: " mode_choice
  mode_choice="${mode_choice:-1}"  # Default ke 1 jika kosong
  
  case "$mode_choice" in
    1) MODE="full" ;;
    2) MODE="data" ;;
    3) MODE="restore" ;;
    *) MODE="full" ;;  # Default ke full jika invalid
  esac
fi
```

**Penjelasan:**
- Check apakah MODE sudah di-set via env var
- Jika kosong, tampilkan menu interaktif
- Parse user input dengan default value
- `case` statement untuk set MODE sesuai pilihan

### Section 3: Backup TARGET
```bash
BACKUP_FILE="${BACKUP_DIR}/prod_${DST_NAME}_${TIMESTAMP}.dump"
PGPASSWORD="$DST_PASS" pg_dump "${dst_args[@]}" -F c -f "$BACKUP_FILE"
```

**Penjelasan:**
- Backup filename format: `prod_{db-name}_{timestamp}.dump`
- `PGPASSWORD` untuk auto-login (secure)
- `-F c` untuk custom binary format (lebih compact)
- `${dst_args[@]}` array berisi connection parameters

### Section 3-6: Mode-Specific Logic

**Restore Mode (3-6a):**
```bash
# List backup files sorted by timestamp (newest first)
backup_files=()
while IFS= read -r file; do
  [[ -n "$file" ]] && backup_files+=("$file")
done < <(find "$BACKUP_DIR" -maxdepth 1 -type f -name "prod_*.dump" | sort -t_ -k3 -rn)
```

**Penjelasan:**
- `find` untuk list semua prod_*.dump files
- `sort -t_ -k3 -rn` untuk sort by timestamp (descending/reverse numeric)
- `while read` untuk populate array (portable cross-OS)

**Full/Data Mode (3-6b):**
```bash
# Dump SOURCE
if [[ "$MODE" == "data" ]]; then
  pg_dump "${src_args[@]}" --data-only -F c -f "$DUMP_FILE"
else
  pg_dump "${src_args[@]}" -F c -f "$DUMP_FILE"
fi

# Clear TARGET
if [[ "$MODE" == "data" ]]; then
  # TRUNCATE tabel dan reset sequence
  TRUNCATE_SQL="SELECT 'TRUNCATE TABLE ' || ... 'RESTART IDENTITY CASCADE;'"
else
  # Drop dan recreate schema
  psql "${dst_args[@]}" -c "DROP SCHEMA public CASCADE; CREATE SCHEMA public;"
fi
```

**Penjelasan:**
- `--data-only` untuk exclude schema definitions
- `TRUNCATE TABLE ... CASCADE` untuk hapus semua data tapi keep structure
- `RESTART IDENTITY` untuk reset sequences ke 1
- `DROP SCHEMA public CASCADE` untuk drop everything

### Section 3c: Restore Database dengan Error Handling
```bash
set +e  # Temporary disable error exit
PGPASSWORD="$DST_PASS" pg_restore "${dst_args[@]}" \
  --clean --if-exists --no-owner --no-privileges "$selected_backup"
restore_status=$?
set -e  # Re-enable error exit

if [[ $restore_status -gt 1 ]]; then
  echo "ERROR: restore failed" >&2
  exit $restore_status
fi
```

**Penjelasan:**
- `set +e` untuk tidak exit saat ada warning
- Capture exit code di variabel `restore_status`
- `set -e` untuk re-enable error exit
- Check apakah exit code > 1 (berarti error serius, bukan warning)
- Exit code 1 biasanya warning (e.g., transaction_timeout), bukan fatal error

---

## 📊 Flow Diagram

```
START
  │
  ├─→ Parse Arguments
  │   ├─ SRC_ENV (default: .env.dev)
  │   ├─ DST_ENV (default: .env.prod)
  │   └─ MODE (from env var or interactive)
  │
  ├─→ OS Detection
  │   ├─ macOS → BSD tools
  │   ├─ Linux → GNU tools
  │   └─ Windows → Fallback tools
  │
  ├─→ Dependency Check
  │   ├─ pg_dump ✓
  │   ├─ pg_restore ✓
  │   └─ psql ✓
  │
  ├─→ Load Environment Variables
  │   ├─ SRC: DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD
  │   └─ DST: DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD
  │
  ├─→ Display Summary & Get MODE (if not set)
  │   ├─ Show connection info
  │   ├─ Interactive menu (if MODE empty)
  │   └─ Confirm DB target name
  │
  ├─→ Backup TARGET
  │   └─ pg_dump TARGET → db_backups/prod_{name}_{timestamp}.dump
  │
  ├─→ MODE Decision Tree
  │   │
  │   ├─→ MODE=full
  │   │   ├─ Dump SOURCE (schema + data)
  │   │   ├─ DROP SCHEMA public CASCADE
  │   │   ├─ CREATE SCHEMA public
  │   │   └─ pg_restore TARGET (schema + data)
  │   │
  │   ├─→ MODE=data
  │   │   ├─ Dump SOURCE (data-only)
  │   │   ├─ TRUNCATE semua tabel di TARGET
  │   │   ├─ RESTART IDENTITY CASCADE
  │   │   └─ pg_restore TARGET (data-only)
  │   │
  │   └─→ MODE=restore
  │       ├─ List backup files
  │       ├─ Interactive backup selection
  │       └─ pg_restore TARGET dari selected backup
  │
  ├─→ Completion
  │   ├─ Show success message
  │   └─ Display backup file location for rollback
  │
  └─→ END
```

---

## 🧪 Contoh Penggunaan

### Scenario 1: Migrasi Rutin Dev ke Prod
```bash
# Run dengan mode interaktif
./migrate_db.sh .env.dev .env.prod

# Output:
# Memeriksa tools yang diperlukan (OS: macOS)...
# 
#   ✓ pg_dump
#     pg_dump (PostgreSQL) 18.4 (Homebrew)
#   ✓ pg_restore
#     pg_restore (PostgreSQL) 18.4 (Homebrew)
#   ✓ psql
#     psql (PostgreSQL) 18.4 (Homebrew)
# 
# ✓ Semua tools tersedia
# 
# ==========================================================
#   MIGRASI POSTGRESQL
# ----------------------------------------------------------
#   SOURCE (dev) : dev@localhost:5432/dev
#   TARGET (prod): user_dev@localhost:5433/dev
# ==========================================================
# 
#   Pilih mode migrasi:
#     1) full     - DROP SCHEMA + restore schema & data dari dev [default]
#     2) data     - Pertahankan schema, TRUNCATE tabel, isi data dari dev
#     3) restore  - Kembalikan TARGET dari file backup yang ada
# 
#   Pilihan [1/2/3, default=1]: 1
#   MODE         : full
# 
#   Backup TARGET akan dibuat dulu di: ./db_backups/
# 
#   Ketik nama DB target ('dev') untuk lanjut: dev
```

### Scenario 2: Automated Mode (CI/CD)
```bash
# Untuk CI/CD pipeline, gunakan env var untuk skip interaktif
MODE=full ./migrate_db.sh .env.dev .env.prod << EOF
dev
EOF
```

### Scenario 3: Update Data Only (Keep Schema)
```bash
# Schema dikelola via migration tools, update hanya data
MODE=data ./migrate_db.sh .env.dev .env.prod
```

### Scenario 4: Rollback ke Backup Sebelumnya
```bash
# Jika ada error, rollback pakai mode restore
./migrate_db.sh .env.dev .env.prod

# Pilih: 3
# Script akan list backup files
# Pilih: backup yang paling recent sebelum error

# Output:
# [2/?] Daftar backup tersedia
# 
#   1) prod_dev_20260625_221436.dump  (884K, 25 Jun 2026, 22:14)
#   2) prod_dev_20260625_221413.dump  (884K, 25 Jun 2026, 22:14)
#   3) prod_dev_20260625_101359.dump  (884K, 25 Jun 2026, 10:14)
# 
# Pilih nomor backup [1]: 2
```

### Scenario 5: Custom Backup Directory
```bash
# Jika backup directory berbeda dari default
BACKUP_DIR=/mnt/backups/postgresql ./migrate_db.sh .env.dev .env.prod
```

---

## 🐛 Troubleshooting

### Error: "file env source '.env.dev' tidak ditemukan"
**Penyebab:** File .env.dev tidak ada di directory saat script dijalankan

**Solusi:**
```bash
# Pastikan .env file ada di directory yang sama dengan script
ls -la .env.*

# Jika belum ada, copy dari template
cp .env.dev.example .env.dev
nano .env.dev  # Edit dengan credentials Anda
```

### Error: "pg_dump tidak terpasang"
**Penyebab:** PostgreSQL client tools tidak terinstall

**Solusi macOS:**
```bash
brew install postgresql
# atau
brew install libpq
```

**Solusi Linux (Ubuntu/Debian):**
```bash
sudo apt-get install postgresql-client
```

**Solusi Linux (CentOS/RHEL):**
```bash
sudo yum install postgresql
```

### Error: "could not execute query: ERROR: unrecognized configuration parameter"
**Penyebab:** PostgreSQL version mismatch (backup dari versi lebih baru)

**Solusi:** Script sudah handle ini dengan error handling yang robust. Warning akan di-ignore, hanya fatal errors yang stop execution.

### Error: "input tidak cocok"
**Penyebab:** Nama DB target tidak cocok persis dengan yang ditampilkan

**Solusi:**
```bash
# Output script: Ketik nama DB target ('dev') untuk lanjut:
# Input yang benar: dev
# Jangan: dev atau "dev" (dengan quotes)
```

### Error: "Tidak ada backup file ditemukan"
**Penyebab:** Mode restore dipilih tapi tidak ada backup file

**Solusi:**
```bash
# Cek apakah backup directory ada
ls -la db_backups/

# Jika kosong, gunakan mode full atau data
# atau setup backup manual terlebih dahulu
```

### Slow Performance / Timeout
**Penyebab:** Database terlalu besar, network lambat, atau disk penuh

**Solusi:**
```bash
# Cek disk space
df -h

# Untuk database besar, gunakan command terpisah untuk lebih kontrol
pg_dump --verbose --compress=9 -h SOURCE_HOST ... > dump.sql
pg_restore --verbose --jobs=4 -h TARGET_HOST ...
```

---

## 🔒 Keamanan & Safety Features

### 1. Automatic Backup
```
Sebelum apapun dilakukan → TARGET selalu di-backup otomatis
├─ Jika error terjadi, bisa rollback ke backup ini
└─ Format: db_backups/prod_{dbname}_{timestamp}.dump
```

### 2. Manual Confirmation
```
Sebelum clear/migrate → User harus ketik nama DB target
├─ Prevent accidental data loss
└─ User harus confirm eksplisit
```

### 3. Error Handling
```
set -euo pipefail
├─ -e: exit on any error (no silent failures)
├─ -u: exit on undefined variable
└─ -o pipefail: exit if pipe fails
```

### 4. Password Handling
```bash
# Gunakan PGPASSWORD env var (secure, tidak di-history)
PGPASSWORD="$DST_PASS" pg_dump ...

# JANGAN hard-code password di command line
# (bisa leak ke process history)
```

### 5. Input Validation
```bash
# Mode selection validation
case "$mode_choice" in
  1|2|3) MODE="..." ;;
  *) MODE="full" ;;  # Safe default
esac

# Backup number validation
if ! [[ "$backup_choice" =~ ^[0-9]+$ ]]; then
  exit 1  # Exit jika input bukan angka
fi
```

### 6. Connection String Security
```bash
# Credentials hanya di-load dari .env file
# Tidak ada prompt untuk password (avoid shoulder surfing)
# Hanya PGPASSWORD yang di-pass ke pg_dump/pg_restore
```

---

## 📝 File Structure

```
migrate-dev-to-prod/
├── migrate_db.sh              # Main script
├── .env.dev                   # DB config untuk dev (not in repo)
├── .env.prod                  # DB config untuk prod (not in repo)
├── .env.dev.example           # Template untuk .env.dev
├── .env.prod.example          # Template untuk .env.prod
├── README.md                  # Documentation (file ini)
└── db_backups/                # Backup directory
    ├── prod_dev_20260625_221436.dump
    ├── prod_dev_20260625_221413.dump
    ├── prod_dev_20260625_101359.dump
    └── dev_dev_20260625_101359.dump
```

---

## 🔐 .env File Template

**.env.dev (Source Database):**
```env
# Development Database Configuration
DB_HOST=localhost
DB_PORT=5432
DB_NAME=dev
DB_USER=dev
DB_PASSWORD=dev_password_here
```

**.env.prod (Target Database):**
```env
# Production Database Configuration
DB_HOST=prod-server.example.com
DB_PORT=5433
DB_NAME=dev
DB_USER=user_dev
DB_PASSWORD=prod_password_here
```

---

## 📚 PostgreSQL Tools Reference

### pg_dump
Membuat backup database dalam berbagai format.

```bash
# Custom binary format (recommended, paling compact)
pg_dump -h HOST -U USER -d DATABASE -F c -f backup.dump

# Flags yang digunakan script:
# -F c     : Custom format (binary, compact)
# --data-only : Dump hanya data (no schema)
```

### pg_restore
Restore database dari pg_dump backup.

```bash
# Restore dengan options
pg_restore --clean --if-exists --no-owner --no-privileges backup.dump

# Flags yang digunakan script:
# --clean              : DROP objects sebelum recreate
# --if-exists          : Suppress error jika object tidak ada
# --no-owner           : Skip restore object ownership
# --no-privileges      : Skip restore privileges
# --data-only          : Restore hanya data (no schema)
# --disable-triggers   : Disable triggers saat restore
```

### psql
Execute SQL commands terhadap database.

```bash
# Execute single command
psql -h HOST -U USER -d DATABASE -c "SQL COMMAND"

# Flags yang digunakan script:
# -At              : Aligned output, tuples only (good for piping)
# -v ON_ERROR_STOP=1 : Stop on first error
```

---

## 🎯 Best Practices

### 1. Jangan Menjalankan di Production Tanpa Testing
```bash
# Test dengan dev/staging database dulu
./migrate_db.sh .env.dev .env.staging

# Verify hasil sebelum jalankan di production
```

### 2. Backup Before Critical Operations
```bash
# Pastikan backup directory ada dan bisa write
ls -la db_backups/
chmod 755 db_backups/
```

### 3. Monitor Database Size
```bash
# Besar database mempengaruhi durasi migrasi
psql -h SOURCE_HOST -U USER -d DATABASE -c "SELECT pg_size_pretty(pg_database_size('database_name'));"
```

### 4. Schedule untuk Off-Peak Hours
```bash
# Jalankan migrasi pada jam-jam sepi untuk minimize impact
# Jika database besar (> 10GB), perlu durasi berjam-jam

# Contoh: Jalankan di jam 2 pagi
0 2 * * * /home/user/migrate-dev-to-prod/migrate_db.sh .env.dev .env.prod
```

### 5. Monitor Disk Space
```bash
# Pastikan disk punya space cukup untuk:
# - Backup file
# - Temp file saat pg_dump/restore
# Rekomendasi: 2x ukuran database
```

### 6. Use Version Control untuk .env.example
```bash
# JANGAN commit .env file asli (berisi credentials)
# JANGAN commit ke public repo!

# Commit hanya .env.example (template)
.env.dev
.env.prod
*.env
.env.*

# Kecuali:
!.env.example
!.env.*.example
```

---

## 🔄 Maintenance

### Cleanup Old Backups
```bash
# Backup files terus bertambah, cleanup yang sudah lama
# Hati-hati, verify sebelum delete

# List backups lebih dari 30 hari lalu
find db_backups -type f -name "prod_*.dump" -mtime +30

# Delete backups lebih dari 30 hari lalu (optional)
find db_backups -type f -name "prod_*.dump" -mtime +30 -delete
```

### Monitor Backup Size
```bash
# Check ukuran total backup
du -sh db_backups/

# Check ukuran per file
ls -lh db_backups/
```

---

## 📞 Support & Issues

Jika ada masalah atau pertanyaan:

1. **Check this README** - Lihat section Troubleshooting
2. **Check logs** - Script akan print informasi detail saat error
3. **Verify configuration** - Pastikan .env file correct
4. **Test dependencies** - Run tool check manual:
   ```bash
   pg_dump --version
   pg_restore --version
   psql --version
   ```

---

## 📄 License

Script ini dibuat untuk internal use. Silakan modify sesuai kebutuhan.

---

## ✅ Changelog

### Version 1.0 (Latest)
- ✨ Interactive mode selection
- ✨ Restore mode implementation
- ✨ Cross-OS compatibility (macOS, Linux, Windows)
- ✨ Automatic dependency check
- ✨ Better error handling
- ✨ Progress indication
- 🐛 Fixed PostgreSQL version compatibility issues
- 📚 Comprehensive documentation

---

**Last Updated:** 2026-06-25
**Maintained by:** Database Team
