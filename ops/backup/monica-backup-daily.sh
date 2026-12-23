#!/usr/bin/env bash
# Monica Lab 일일 백업(DB dump + uploads) 생성과 S3 업로드.
#
# 설치 위치(운영 서버): /usr/local/sbin/monica-backup-daily.sh (root:root 755)
# 실행 계정: ubuntu (systemd monica-backup.service 또는 운영자 수동 실행)
# 사용법:
#   monica-backup-daily.sh               백업 생성 + S3 업로드 + 성공 마커
#   monica-backup-daily.sh --skip-upload 백업 생성만(S3 미사용). 성공 마커를 쓰지 않는다.
#
# 원칙
# - 비밀값을 출력하지 않는다. DB 비밀번호는 DB 컨테이너 env(MARIADB_ROOT_PASSWORD)에서만 쓴다.
# - .env, TLS 개인키, AWS 자격 증명은 백업하지 않는다(OPERATIONS §12).
# - 실패하면 즉시 중단한다. 부분 파일은 보존하고, 재시도·삭제·정리는 하지 않는다.
# - 같은 TS 파일이나 같은 S3 키가 이미 있으면 덮어쓰지 않고 실패한다.
# - 배포용 백업 스크립트(backup_v1.1.2_server.sh)의 기준값 비교는 하지 않는다. 현재 배포 정보를 기록만 한다.
# - 성공 판정: 종료 코드 0, 표준출력 마지막 줄이 "BACKUP OK"(업로드 포함) 또는 "LOCAL BACKUP OK"(--skip-upload).
set -euo pipefail
shopt -s inherit_errexit
set -o noclobber
umask 077

# ---------------------------------------------------------------------------
# 설정(비밀값 없음). 환경변수로 덮어쓸 수 있다.
# ---------------------------------------------------------------------------
REPO="${MONICA_REPO:-/srv/monica-lab-homepage}"
BK="${MONICA_BACKUP_DIR:-/srv/monica-backups}"
LOCK_DIR="${MONICA_LOCK_DIR:-/run/monica-backup}"
LOCK_FILE="${LOCK_DIR}/backup.lock"
S3_BUCKET="${MONICA_S3_BUCKET:-monica-lab-prod-backups-apne2}"
S3_PREFIX="${MONICA_S3_PREFIX:-monica-lab/prod}"
DB_C=monica-lab-homepage-db-1
APP_C=monica-lab-homepage-app-1
NGX_C=monica-lab-homepage-nginx-1
DB_NAME=monica_lab
MAX_SINGLE_PUT_BYTES=$((5 * 1024 * 1024 * 1024 - 1))   # S3 단일 PUT 한도(5 GiB) 미만만 허용
LOCK_BUSY_EXIT=75

UPLOAD=1
case "${1:-}" in
  "") ;;
  --skip-upload) UPLOAD=0 ;;
  *) echo "STOP: unknown argument: $1 (allowed: --skip-upload)" >&2; exit 2 ;;
esac

fail() { echo "STOP: $*" >&2; exit 1; }
TS=""
on_exit() {
  local rc=$?
  if [ "${rc}" -ne 0 ] && [ "${rc}" -ne "${LOCK_BUSY_EXIT}" ]; then
    echo "ABORTED rc=${rc} TS=${TS:-none} - 부분 파일 보존, 재시도·정리 없음, 성공 마커 없음" >&2
  fi
}
trap on_exit EXIT

# ---------------------------------------------------------------------------
# 0) 실행 계정과 공용 잠금(일일·수동·배포 백업이 같은 잠금을 쓴다. 기다리지 않는다)
# ---------------------------------------------------------------------------
[ "$(id -un)" = "ubuntu" ] || fail "must run as ubuntu"
[ -d "${LOCK_DIR}" ] && [ ! -L "${LOCK_DIR}" ] || fail "${LOCK_DIR} missing (tmpfiles.d monica-backup.conf 미적용)"
exec 9>>"${LOCK_FILE}"
if ! flock --nonblock 9; then
  echo "STOP: another backup holds ${LOCK_FILE} - not waiting" >&2
  exit "${LOCK_BUSY_EXIT}"
fi

# TS는 잠금을 잡은 뒤에 정한다(직렬 실행에서 같은 초 충돌을 줄인다. 충돌 시 아래 존재 검사로 실패).
TS=$(date -u +%Y%m%dT%H%M%SZ)
DUMP_F="db-${TS}.sql"
UP_F="uploads-${TS}.tar.gz"
DEPLOYED_F="deployed-${TS}.txt"
COUNTS_F="counts-${TS}.txt"
FLYWAY_F="flyway-${TS}.txt"
SCHEMA_F="schema-tables-${TS}.txt"
SUMS_F="SHA256SUMS-${TS}"
MARKER_F="s3-ok-${TS}.txt"
FILES="${DUMP_F} ${UP_F} ${DEPLOYED_F} ${COUNTS_F} ${FLYWAY_F} ${SCHEMA_F}"
echo "TS=${TS} upload=${UPLOAD}"

# ---------------------------------------------------------------------------
# 1) 사전 확인(파일을 만들기 전에 모두 수행)
# ---------------------------------------------------------------------------
[ -e "${BK}" ] || fail "${BK} does not exist (이 스크립트는 만들지 않음)"
[ -d "${BK}" ] && [ ! -L "${BK}" ] || fail "${BK} is not a plain directory"
[ "$(stat -c '%U:%G %a' "${BK}")" = "ubuntu:ubuntu 700" ] || fail "${BK} attrs are $(stat -c '%U:%G %a' "${BK}") (expected ubuntu:ubuntu 700)"
for f in ${FILES} "${SUMS_F}" "${MARKER_F}"; do
  [ ! -e "${BK}/${f}" ] || fail "target already exists: ${BK}/${f}"
done

if [ "${UPLOAD}" -eq 1 ]; then
  command -v aws >/dev/null || fail "aws CLI not installed"
  command -v openssl >/dev/null || fail "openssl not installed"
  [ -n "${AWS_SHARED_CREDENTIALS_FILE:-}" ] || fail "AWS_SHARED_CREDENTIALS_FILE not set"
  [ -f "${AWS_SHARED_CREDENTIALS_FILE}" ] || fail "credentials file missing"
  [ "$(stat -c '%U %a' "${AWS_SHARED_CREDENTIALS_FILE}")" = "ubuntu 600" ] || fail "credentials file must be ubuntu 600"
  case "${S3_PREFIX}" in */) fail "S3 prefix must not end with /" ;; esac
fi

# 컨테이너 상태(비밀값 없는 필드만). 판정: db는 running이어야 한다. 나머지는 기록만.
state() {
  local c
  for c in "${DB_C}" "${APP_C}" "${NGX_C}"; do
    sudo -n docker inspect --format '{{.Name}} {{.Id}} {{.Image}} {{.State.StartedAt}} restart={{.RestartCount}} {{.State.Status}}' "${c}"
  done
}
BEFORE=$(state)
printf '%s\n' "${BEFORE}" | awk '{print $1, substr($2,1,12), substr($3,1,19), $4, $5, $6}'
[ "$(sudo -n docker inspect --format '{{.State.Status}}' "${DB_C}")" = running ] || fail "db container is not running"

# DB 조회. SQL은 표준입력으로 전달한다(argv·sudo 로그에 남지 않음). 비밀번호는 컨테이너 안에서만 MYSQL_PWD로 쓴다.
db_query() {
  printf '%s\n' "$1" | sudo -n docker exec -i "${DB_C}" sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD"; export MYSQL_PWD; exec mariadb -uroot -N -B'
}
db_dump() {
  sudo -n docker exec "${DB_C}" sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD"; export MYSQL_PWD; exec mariadb-dump -uroot --single-transaction --routines --triggers --default-character-set=utf8mb4 --databases monica_lab'
}

[ "$(db_query 'SELECT 1')" = "1" ] || fail "DB auth check failed"
SCHEMA_TABLES=$(db_query "SELECT table_name FROM information_schema.tables WHERE table_schema='${DB_NAME}' AND table_type='BASE TABLE'" | LC_ALL=C sort)
[ -n "${SCHEMA_TABLES}" ] || fail "schema table list empty"
NON_INNODB=$(db_query "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME}' AND table_type='BASE TABLE' AND engine<>'InnoDB'")
[ "${NON_INNODB}" = "0" ] || fail "non-InnoDB tables exist - --single-transaction consistency not guaranteed"

cd "${BK}"
printf '%s\n' "${SCHEMA_TABLES}" > "${SCHEMA_F}"

# ---------------------------------------------------------------------------
# 2) DB dump, 3) uploads archive
# ---------------------------------------------------------------------------
db_dump > "${DUMP_F}" || fail "mariadb-dump exited non-zero (partial file kept: ${BK}/${DUMP_F})"
tar -C "${REPO}/data" -czf "${BK}/${UP_F}" uploads
gzip -t "${BK}/${UP_F}" || fail "gzip integrity check failed"
TAR_LIST=$(tar -tzf "${BK}/${UP_F}" | sed 's|/$||' | LC_ALL=C sort)
SRC_LIST=$(cd "${REPO}/data" && find uploads | LC_ALL=C sort)
[ "${TAR_LIST}" = "${SRC_LIST}" ] || fail "uploads archive list != source list"

# ---------------------------------------------------------------------------
# 4) dump 구조 검증
# ---------------------------------------------------------------------------
[ -s "${DUMP_F}" ] || fail "dump file empty"
HDR1=""; HDR2=""
{ IFS= read -r HDR1 || true; IFS= read -r HDR2 || true; } < "${DUMP_F}"
case "${HDR1}" in
  '-- MariaDB dump '*) ;;
  '/*M!999999\- enable the sandbox mode */' | '/*M!999999\- enable the sandbox mode */ ')
    case "${HDR2}" in '-- MariaDB dump '*) ;; *) fail "unexpected dump header (line 2)" ;; esac ;;
  *) fail "unexpected dump header" ;;
esac
case "$(tail -n 1 "${DUMP_F}")" in '-- Dump completed on '*) ;; *) fail "dump completion marker missing" ;; esac
grep -q '^CREATE DATABASE .*`monica_lab`' "${DUMP_F}" || fail "CREATE DATABASE monica_lab missing"
DUMP_TABLES=$(grep -oE '^CREATE TABLE `[^`]+`' "${DUMP_F}" | sed -E 's/^CREATE TABLE `([^`]+)`$/\1/' | LC_ALL=C sort)
[ "${DUMP_TABLES}" = "${SCHEMA_TABLES}" ] || fail "CREATE TABLE set != production schema"

# ---------------------------------------------------------------------------
# 5) 참고 정보(dump snapshot과 같다는 보장 없음, 판정에 쓰지 않음)
# ---------------------------------------------------------------------------
{
  echo "# REFERENCE ONLY - dump 이후 별도 조회. UNAVAILABLE = 조회 실패"
  for t in ${SCHEMA_TABLES}; do
    if c=$(db_query "SELECT COUNT(*) FROM \`${DB_NAME}\`.\`${t}\`") && [[ "${c}" =~ ^[0-9]+$ ]]; then
      printf '%s\t%s\n' "${t}" "${c}"
    else
      printf '%s\t%s\n' "${t}" "UNAVAILABLE"
    fi
  done
} > "${COUNTS_F}"
db_query "SELECT version, success FROM \`${DB_NAME}\`.flyway_schema_history ORDER BY installed_rank" > "${FLYWAY_F}"
[ -s "${FLYWAY_F}" ] || fail "flyway history empty"

# ---------------------------------------------------------------------------
# 6) 배포 기록(§12 형식: tag / HEAD / latest image ID). 기준값 비교 없이 기록만 한다.
# ---------------------------------------------------------------------------
{
  (cd "${REPO}" && git describe --tags --exact-match 2>/dev/null || echo "no-tag")
  (cd "${REPO}" && git rev-parse HEAD)
  sudo -n docker image inspect --format '{{.Id}}' monica-lab-homepage-app:latest
} > "${DEPLOYED_F}"
[ "$(wc -l < "${DEPLOYED_F}")" -eq 3 ] || fail "deployed file must have exactly 3 lines"
[[ "$(sed -n 2p "${DEPLOYED_F}")" =~ ^[0-9a-f]{40}$ ]] || fail "deployed line 2 is not a commit SHA"
[[ "$(sed -n 3p "${DEPLOYED_F}")" =~ ^sha256:[0-9a-f]{64}$ ]] || fail "deployed line 3 is not an image ID"
if [ "$(sed -n 3p "${DEPLOYED_F}")" != "$(sudo -n docker inspect --format '{{.Image}}' "${APP_C}")" ]; then
  echo "WARN: latest image != running app image (배포 진행 중일 수 있음, 기록만 함)" >&2
fi

# ---------------------------------------------------------------------------
# 7) 권한 600 + SHA-256 + 로컬 검증
# ---------------------------------------------------------------------------
# shellcheck disable=SC2086
chmod 600 ${FILES}
# shellcheck disable=SC2086
sha256sum ${FILES} > "${SUMS_F}"
chmod 600 "${SUMS_F}"
sha256sum --strict --quiet -c "${SUMS_F}" || fail "local SHA256SUMS check failed"
[ "$(wc -l < "${SUMS_F}")" -eq 6 ] || fail "SHA256SUMS must list 6 files"
for f in ${FILES} "${SUMS_F}"; do
  [ "$(stat -c '%U:%G %a' "${f}")" = "ubuntu:ubuntu 600" ] || fail "file attrs: ${f}"
done
AFTER=$(state)
if [ "$(printf '%s\n' "${AFTER}" | awk '{print $1,$2,$3,$4,$5}')" != "$(printf '%s\n' "${BEFORE}" | awk '{print $1,$2,$3,$4,$5}')" ]; then
  echo "WARN: container identity changed during backup (기록만 함)" >&2
fi
SUMS_SHA256=$(sha256sum "${SUMS_F}" | cut -d' ' -f1)
echo "SUMS_SHA256=${SUMS_SHA256}"

if [ "${UPLOAD}" -eq 0 ]; then
  echo "upload skipped by --skip-upload (no success marker)"
  echo "LOCAL BACKUP OK"
  exit 0
fi

# ---------------------------------------------------------------------------
# 8) S3 업로드: 파일마다 조건부 단일 PUT(If-None-Match: *) + SHA-256 체크섬
#    S3가 체크섬 불일치 시 거부(BadDigest), 같은 키가 있으면 412로 거부한다.
#    409(동시 충돌)·412·그 밖의 오류는 모두 실패로 기록한다. 재시도하지 않는다.
# ---------------------------------------------------------------------------
RESULTS=""
for f in ${FILES} "${SUMS_F}"; do
  size=$(stat -c '%s' "${f}")
  [ "${size}" -le "${MAX_SINGLE_PUT_BYTES}" ] || fail "${f} exceeds single PUT limit (${size} bytes) - multipart not supported by this script"
  hex=$(sha256sum "${f}" | cut -d' ' -f1)
  b64=$(openssl dgst -sha256 -binary "${f}" | openssl base64 -A)
  key="${S3_PREFIX}/${TS}/${f}"
  err=$(mktemp)
  rc=0
  out=$(aws s3api put-object \
          --bucket "${S3_BUCKET}" \
          --key "${key}" \
          --body "${f}" \
          --if-none-match '*' \
          --checksum-algorithm SHA256 \
          --checksum-sha256 "${b64}" \
          --query '[ChecksumSHA256,ServerSideEncryption]' \
          --output text 2>|"${err}") || rc=$?
  if [ "${rc}" -ne 0 ]; then
    reason="other"
    grep -q 'PreconditionFailed' "${err}" && reason="412 key already exists"
    grep -q 'ConditionalRequestConflict' "${err}" && reason="409 concurrent conflict"
    grep -q 'BadDigest\|InvalidDigest' "${err}" && reason="checksum rejected by S3"
    grep -q 'AccessDenied' "${err}" && reason="403 access denied"
    head -c 400 "${err}" >&2 || true
    rm -f "${err}"
    fail "upload failed for ${key}: ${reason} (rc=${rc}) - partial upload possible, no marker"
  fi
  rm -f "${err}"
  read -r resp_b64 resp_sse <<<"${out}"
  [ "${resp_b64}" = "${b64}" ] || fail "response checksum mismatch for ${key}"
  [ "${resp_sse}" = "AES256" ] || fail "response SSE is '${resp_sse}' (expected AES256) for ${key}"
  echo "uploaded ${key} size=${size} sha256=${hex} sse=${resp_sse}"
  RESULTS="${RESULTS}${key} ${size} ${hex}"$'\n'
done

# ---------------------------------------------------------------------------
# 9) 성공 마커: 7개 파일 모두 검증된 뒤 마지막에만 기록한다(서버 로컬, 600).
# ---------------------------------------------------------------------------
{
  echo "TS=${TS}"
  echo "BUCKET=${S3_BUCKET}"
  echo "SUMS_SHA256=${SUMS_SHA256}"
  echo "COMPLETED_UTC=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf '%s' "${RESULTS}"
} > "${MARKER_F}"
chmod 600 "${MARKER_F}"
echo "marker: ${BK}/${MARKER_F}"
echo "BACKUP OK"
