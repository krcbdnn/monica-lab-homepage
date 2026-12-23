#!/usr/bin/env bash
# 회귀 테스트: monica-backup-daily.sh의 S3 업로드 블록이 `set -o noclobber` 상태에서
# mktemp로 만든 오류 임시 파일에 aws stderr를 기록할 수 있어야 한다.
# (2026-12-23 운영 1회 실행에서 `2>"${err}"`가 "cannot overwrite existing file"로 실패해
#  put-object가 실행되지 않은 결함)
#
# 운영 스크립트의 업로드 블록(`RESULTS=""` ~ 그 뒤 첫 `done`)을 그대로 잘라 실행하고,
# aws는 PATH의 가짜 명령으로 대체한다. 네트워크·AWS·서버에 접근하지 않는다.
# 사용법: bash ops/backup/tests/test-upload-stderr-noclobber.sh [대상 스크립트]
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TARGET="${1:-${HERE}/../monica-backup-daily.sh}"
[ -f "${TARGET}" ] || { echo "target not found: ${TARGET}" >&2; exit 2; }
for c in openssl sha256sum mktemp awk; do command -v "$c" >/dev/null || { echo "missing tool: $c" >&2; exit 2; }; done

WORK=$(mktemp -d)
trap 'rm -rf "${WORK}"' EXIT
mkdir "${WORK}/bin" "${WORK}/data" "${WORK}/tmp"

# 업로드 블록 추출
awk '/^RESULTS=""$/{on=1} on{print} on&&/^done$/{exit}' "${TARGET}" > "${WORK}/upload_block.sh"
grep -q 'aws s3api put-object' "${WORK}/upload_block.sh" || { echo "FAIL: upload block not found in ${TARGET}" >&2; exit 1; }

# 가짜 aws: FAKE_AWS_MODE=fail → PreconditionFailed를 stderr로 내고 실패
#           FAKE_AWS_MODE=ok   → --body 파일의 SHA-256(base64)과 AES256을 출력
cat > "${WORK}/bin/aws" <<'FAKE'
#!/usr/bin/env bash
body=""
while [ $# -gt 0 ]; do
  case "$1" in --body) body="$2"; shift 2 ;; *) shift ;; esac
done
if [ "${FAKE_AWS_MODE}" = fail ]; then
  echo "An error occurred (PreconditionFailed) when calling the PutObject operation: At least one of the pre-conditions you specified did not hold" >&2
  exit 254
fi
printf '%s\t%s\n' "$(openssl dgst -sha256 -binary "${body}" | openssl base64 -A)" "AES256"
FAKE
chmod +x "${WORK}/bin/aws"

# 운영 스크립트와 같은 셸 옵션으로 블록 실행
cat > "${WORK}/harness.sh" <<'HARNESS'
set -euo pipefail
shopt -s inherit_errexit
set -o noclobber
umask 077
fail() { echo "STOP: $*" >&2; exit 1; }
S3_BUCKET=test-bucket
S3_PREFIX=monica-lab/prod
TS=20000101T000000Z
MAX_SINGLE_PUT_BYTES=$((5 * 1024 * 1024 * 1024 - 1))
FILES="a.txt b.txt"
SUMS_F="SHA256SUMS-${TS}"
cd "${DATA_DIR}"
. "${BLOCK}"
echo "BLOCK DONE"
HARNESS

printf 'alpha\n' > "${WORK}/data/a.txt"
printf 'beta\n'  > "${WORK}/data/b.txt"
printf 'sums\n'  > "${WORK}/data/SHA256SUMS-20000101T000000Z"

run() { # mode
  env PATH="${WORK}/bin:${PATH}" TMPDIR="${WORK}/tmp" FAKE_AWS_MODE="$1" \
      DATA_DIR="${WORK}/data" BLOCK="${WORK}/upload_block.sh" \
      bash "${WORK}/harness.sh" >"${WORK}/out.$1" 2>"${WORK}/err.$1" || echo "rc=$?" >>"${WORK}/err.$1"
}

pass=0; failc=0
ok()  { echo "PASS: $*"; pass=$((pass+1)); }
bad() { echo "FAIL: $*"; failc=$((failc+1)); }

# 1) 실패 경로: aws stderr가 임시 파일에 기록되어 원인(412)이 분류되어야 한다
run fail
if grep -q 'cannot overwrite existing file' "${WORK}/err.fail"; then bad "noclobber blocked stderr redirection"; else ok "no noclobber redirection error"; fi
if grep -q 'PreconditionFailed' "${WORK}/err.fail"; then ok "aws stderr captured in temp file and echoed"; else bad "aws stderr not captured"; fi
if grep -q '412 key already exists' "${WORK}/err.fail"; then ok "failure classified as 412"; else bad "failure not classified as 412"; fi
if [ -z "$(ls -A "${WORK}/tmp")" ]; then ok "temp error file removed on failure"; else bad "temp error file left: $(ls -A "${WORK}/tmp")"; fi

# 2) 성공 경로: 모든 파일이 업로드 처리되어야 한다
rm -f "${WORK}/out.ok" "${WORK}/err.ok"
run ok
if grep -q 'cannot overwrite existing file' "${WORK}/err.ok"; then bad "noclobber blocked stderr redirection (ok path)"; else ok "no noclobber redirection error (ok path)"; fi
n=$(grep -c '^uploaded ' "${WORK}/out.ok" || true)
if [ "${n}" = 3 ] && grep -q '^BLOCK DONE$' "${WORK}/out.ok"; then ok "3/3 files uploaded via fake aws"; else bad "ok path uploaded ${n}/3"; sed 's/^/  err: /' "${WORK}/err.ok"; fi
if [ -z "$(ls -A "${WORK}/tmp")" ]; then ok "temp error files removed on success"; else bad "temp error files left"; fi

echo "RESULT pass=${pass} fail=${failc}"
[ "${failc}" -eq 0 ]
