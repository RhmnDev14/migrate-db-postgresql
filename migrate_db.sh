#!/usr/bin/env bash
#
# migrate_db.sh — Migrasi data PostgreSQL dari SOURCE (dev) ke TARGET (prod).
#
# Skenario: TARGET sudah punya data, perlu di-clear dulu lalu diisi data dari SOURCE.
#
# Pengaman bawaan:
#   1. Backup TARGET otomatis sebelum apa pun dijalankan.
#   2. Konfirmasi manual (ketik nama DB target) sebelum clear.
#   3. set -euo pipefail -> berhenti di error pertama.
#
# Penggunaan:
#   ./migrate_db.sh .env.dev .env.prod
#   MODE=data ./migrate_db.sh .env.dev .env.prod   # alternatif (lihat MODE di bawah)
#
# MODE:
#   full (default) -> DROP SCHEMA public + restore schema & data lengkap dari dev.
#                     Hasil: prod jadi cerminan persis dev. Sequence ikut benar.
#   data           -> Schema prod DIPERTAHANKAN, semua tabel di-TRUNCATE,
#                     lalu hanya DATA dari dev yang di-load. Pakai ini kalau
#                     schema prod kamu kelola terpisah (mis. lewat migration tool).
#   restore        -> Kembalikan TARGET dari file backup yang tersimpan.

set -euo pipefail

# ----------------------------------------------------------------------------
# 0. Argumen & konfigurasi
# ----------------------------------------------------------------------------
SRC_ENV="${1:-.env.dev}"
DST_ENV="${2:-.env.prod}"
MODE="${MODE:-}"              # full | data | restore (akan ditanya interaktif jika kosong)
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
BACKUP_DIR="${BACKUP_DIR:-./db_backups}"

if [[ ! -f "$SRC_ENV" ]]; then echo "ERROR: file env source '$SRC_ENV' tidak ditemukan." >&2; exit 1; fi
if [[ ! -f "$DST_ENV" ]]; then echo "ERROR: file env target '$DST_ENV' tidak ditemukan." >&2; exit 1; fi

# Detect OS
if [[ "$OSTYPE" == "darwin"* ]]; then
  OS_TYPE="macOS"
elif [[ "$OSTYPE" == "linux-gnu"* ]] || [[ "$OSTYPE" == "linux"* ]]; then
  OS_TYPE="Linux"
elif [[ "$OSTYPE" == "msys" ]] || [[ "$OSTYPE" == "cygwin" ]] || [[ "$OSTYPE" == "win32" ]]; then
  OS_TYPE="Windows (Git Bash)"
else
  OS_TYPE="$OSTYPE"
fi

# Cek dependencies/tools yang diperlukan
echo "Memeriksa tools yang diperlukan (OS: $OS_TYPE)..."
echo ""

tools_required=("pg_dump" "pg_restore" "psql")
tools_missing=()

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

echo ""
if [[ ${#tools_missing[@]} -gt 0 ]]; then
  echo "ERROR: Tools berikut tidak ditemukan:" >&2
  for bin in "${tools_missing[@]}"; do
    echo "  - $bin" >&2
  done
  echo "" >&2
  echo "Instalasi PostgreSQL client tools terlebih dahulu." >&2
  exit 1
fi

echo "✓ Semua tools tersedia"
echo ""

# ----------------------------------------------------------------------------
# 1. Load kedua env ke variabel ber-prefix (SRC_* dan DST_*)
# ----------------------------------------------------------------------------
load_env() {
  local file="$1" prefix="$2"
  # subshell supaya var dari file tidak bocor ke scope utama
  local host port name user pass
  host="$(grep -E '^DB_HOST='     "$file" | tail -n1 | cut -d= -f2-)"
  port="$(grep -E '^DB_PORT='     "$file" | tail -n1 | cut -d= -f2-)"
  name="$(grep -E '^DB_NAME='     "$file" | tail -n1 | cut -d= -f2-)"
  user="$(grep -E '^DB_USER='     "$file" | tail -n1 | cut -d= -f2-)"
  pass="$(grep -E '^DB_PASSWORD=' "$file" | tail -n1 | cut -d= -f2-)"
  # default user kalau tidak diisi
  [[ -z "$user" ]] && user="postgres"
  eval "${prefix}_HOST=\$host"
  eval "${prefix}_PORT=\$port"
  eval "${prefix}_NAME=\$name"
  eval "${prefix}_USER=\$user"
  eval "${prefix}_PASS=\$pass"
}

load_env "$SRC_ENV" SRC
load_env "$DST_ENV" DST

# ----------------------------------------------------------------------------
# 2. Ringkasan + menu MODE (jika belum di-set)
# ----------------------------------------------------------------------------
echo "=========================================================="
echo "  MIGRASI POSTGRESQL"
echo "----------------------------------------------------------"
echo "  SOURCE (dev) : ${SRC_USER}@${SRC_HOST}:${SRC_PORT}/${SRC_NAME}"
echo "  TARGET (prod): ${DST_USER}@${DST_HOST}:${DST_PORT}/${DST_NAME}"
echo "=========================================================="
echo ""

# Jika MODE belum di-set via env var, tampilkan menu
if [[ -z "$MODE" ]]; then
  echo "  Pilih mode migrasi:"
  echo "    1) full     - DROP SCHEMA + restore schema & data dari dev [default]"
  echo "    2) data     - Pertahankan schema, TRUNCATE tabel, isi data dari dev"
  echo "    3) restore  - Kembalikan TARGET dari file backup yang ada"
  echo ""
  read -r -p "  Pilihan [1/2/3, default=1]: " mode_choice
  mode_choice="${mode_choice:-1}"

  case "$mode_choice" in
    1) MODE="full" ;;
    2) MODE="data" ;;
    3) MODE="restore" ;;
    *)
      echo "Pilihan tidak valid. Menggunakan default (full)."
      MODE="full"
      ;;
  esac
  echo ""
fi

echo "  MODE         : ${MODE}"
echo ""

# Konfirmasi nama DB target (berlaku untuk semua mode)
if [[ "$MODE" != "restore" ]]; then
  echo "  PERINGATAN: seluruh data di TARGET (${DST_NAME}) akan DIHAPUS"
  echo "  dan diganti dengan data dari SOURCE (${SRC_NAME})."
fi
echo "  Backup TARGET akan dibuat dulu di: ${BACKUP_DIR}/"
echo ""
read -r -p "  Ketik nama DB target ('${DST_NAME}') untuk lanjut: " CONFIRM
if [[ "$CONFIRM" != "$DST_NAME" ]]; then
  echo "Dibatalkan. (input tidak cocok)"; exit 1
fi

mkdir -p "$BACKUP_DIR"

# Helper koneksi
src_args=(-h "$SRC_HOST" -p "$SRC_PORT" -U "$SRC_USER" -d "$SRC_NAME")
dst_args=(-h "$DST_HOST" -p "$DST_PORT" -U "$DST_USER" -d "$DST_NAME")

# ----------------------------------------------------------------------------
# 3. Backup TARGET (wajib, jaring pengaman)
# ----------------------------------------------------------------------------
BACKUP_FILE="${BACKUP_DIR}/prod_${DST_NAME}_${TIMESTAMP}.dump"
echo ""
echo "[1/?] Backup TARGET -> ${BACKUP_FILE}"
PGPASSWORD="$DST_PASS" pg_dump "${dst_args[@]}" -F c -f "$BACKUP_FILE"
echo "      OK. (rollback: pg_restore --clean ... ${BACKUP_FILE})"

if [[ "$MODE" == "restore" ]]; then
  # -----------------------------------------------------------------------
  # Mode RESTORE: list backups, pilih, restore
  # -----------------------------------------------------------------------
  echo ""
  echo "[2/?] Daftar backup tersedia"

  # List file prod_*.dump, urutkan terbaru di atas
  backup_files=()
  while IFS= read -r file; do
    [[ -n "$file" ]] && backup_files+=("$file")
  done < <(find "$BACKUP_DIR" -maxdepth 1 -type f -name "prod_*.dump" | sort -t_ -k3 -rn)

  if [[ ${#backup_files[@]} -eq 0 ]]; then
    echo "ERROR: Tidak ada backup file ditemukan di ${BACKUP_DIR}/" >&2
    exit 1
  fi

  # Display menu
  echo ""
  for i in "${!backup_files[@]}"; do
    filename=$(basename "${backup_files[$i]}")
    filesize=$(du -h "${backup_files[$i]}" | cut -f1)

    # Get file modification date - compatible dengan macOS, Linux, dan Windows
    filedate="unknown"
    if [[ "$OSTYPE" == "darwin"* ]]; then
      # macOS (BSD stat)
      filedate=$(stat -f %Sm -t '%d %b %Y, %H:%M' "${backup_files[$i]}" 2>/dev/null || echo "unknown")
    else
      # Linux, Windows, dan OS lainnya
      timestamp=$(stat -c %Y "${backup_files[$i]}" 2>/dev/null)
      if [[ -n "$timestamp" ]]; then
        # Try GNU date format
        filedate=$(date -d @"$timestamp" '+%d %b %Y, %H:%M' 2>/dev/null || date -r "$timestamp" '+%d %b %Y, %H:%M' 2>/dev/null || echo "unknown")
      else
        # Fallback ke ls command
        filedate=$(ls -lh "${backup_files[$i]}" 2>/dev/null | awk '{print $6, $7, $8}' || echo "unknown")
      fi
    fi

    echo "  $((i+1))) $filename  ($filesize, $filedate)"
  done

  echo ""
  default_choice=1
  read -r -p "  Pilih nomor backup [${default_choice}]: " backup_choice
  backup_choice="${backup_choice:-$default_choice}"

  # Validasi input
  if ! [[ "$backup_choice" =~ ^[0-9]+$ ]] || [[ "$backup_choice" -lt 1 ]] || [[ "$backup_choice" -gt ${#backup_files[@]} ]]; then
    echo "Pilihan tidak valid. Dibatalkan." >&2
    exit 1
  fi

  selected_backup="${backup_files[$((backup_choice-1))]}"
  selected_filename=$(basename "$selected_backup")

  echo ""
  echo "  Backup terpilih: $selected_filename"
  echo ""
  echo "[3/?] Restore data ke TARGET"
  set +e
  PGPASSWORD="$DST_PASS" pg_restore "${dst_args[@]}" \
    --clean --if-exists --no-owner --no-privileges "$selected_backup"
  restore_status=$?
  set -e

  if [[ $restore_status -gt 1 ]]; then
    echo "ERROR: restore failed" >&2
    exit $restore_status
  fi

else
  # -----------------------------------------------------------------------
  # Mode FULL atau DATA: dump source, clear target, restore
  # -----------------------------------------------------------------------

  # 4. Dump SOURCE
  DUMP_FILE="${BACKUP_DIR}/dev_${SRC_NAME}_${TIMESTAMP}.dump"
  echo ""
  if [[ "$MODE" == "data" ]]; then
    echo "[2/?] Dump SOURCE (data-only) -> ${DUMP_FILE}"
    PGPASSWORD="$SRC_PASS" pg_dump "${src_args[@]}" --data-only -F c -f "$DUMP_FILE"
  else
    echo "[2/?] Dump SOURCE (schema + data) -> ${DUMP_FILE}"
    PGPASSWORD="$SRC_PASS" pg_dump "${src_args[@]}" -F c -f "$DUMP_FILE"
  fi
  echo "      OK."

  # 5. Clear TARGET
  echo ""
  echo "[3/?] Clear TARGET (${MODE})"
  if [[ "$MODE" == "data" ]]; then
    # TRUNCATE semua tabel di schema public, reset sequence, abaikan FK.
    TRUNCATE_SQL="$(PGPASSWORD="$DST_PASS" psql "${dst_args[@]}" -At -c "
      SELECT 'TRUNCATE TABLE ' ||
             string_agg(format('%I.%I', schemaname, tablename), ', ') ||
             ' RESTART IDENTITY CASCADE;'
      FROM pg_tables WHERE schemaname = 'public';")"
    if [[ -n "$TRUNCATE_SQL" ]]; then
      PGPASSWORD="$DST_PASS" psql "${dst_args[@]}" -v ON_ERROR_STOP=1 -c "$TRUNCATE_SQL"
    fi
  else
    # Reset schema sepenuhnya.
    PGPASSWORD="$DST_PASS" psql "${dst_args[@]}" -v ON_ERROR_STOP=1 \
      -c "DROP SCHEMA public CASCADE; CREATE SCHEMA public;"
  fi
  echo "      OK."

  # 6. Restore SOURCE -> TARGET
  echo ""
  echo "[4/?] Restore data ke TARGET"
  set +e
  if [[ "$MODE" == "data" ]]; then
    PGPASSWORD="$DST_PASS" pg_restore "${dst_args[@]}" \
      --data-only --disable-triggers --no-owner --no-privileges "$DUMP_FILE"
  else
    PGPASSWORD="$DST_PASS" pg_restore "${dst_args[@]}" \
      --no-owner --no-privileges "$DUMP_FILE"
  fi
  restore_status=$?
  set -e

  if [[ $restore_status -gt 1 ]]; then
    echo "ERROR: restore failed" >&2
    exit $restore_status
  fi
fi

echo ""
echo "=========================================================="
echo "  SELESAI. Migrasi ke ${DST_NAME} berhasil."
echo "  Backup prod lama: ${BACKUP_FILE}"
echo "=========================================================="
