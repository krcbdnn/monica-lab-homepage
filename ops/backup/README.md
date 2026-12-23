# ops/backup — 일일 백업과 S3 외부 보관

운영 서버에 설치하는 일일 백업 스크립트, systemd 유닛, AWS 정책 초안이다. **비밀값(Access Key, 비밀번호)은 이 디렉터리에 두지 않는다.** 설계 근거와 운영 계약은 `docs/OPERATIONS.md` §12(D7)를 따른다. 이 디렉터리를 저장소에서 관리하기로 한 결정은 §12를 갱신하는 별도 문서 PR로 반영한다.

## 파일

| 파일 | 설치 위치(운영 서버) | 용도 |
|---|---|---|
| `monica-backup-daily.sh` | `/usr/local/sbin/monica-backup-daily.sh` (root:root 755) | DB dump·uploads 백업 생성, 로컬 SHA-256 검증, S3 조건부 업로드, 성공 마커 |
| `systemd/monica-backup.service` | `/etc/systemd/system/` | oneshot, ubuntu 계정으로 실행 |
| `systemd/monica-backup.timer` | `/etc/systemd/system/` | 매일 18:00 UTC(03:00 KST) |
| `tmpfiles.d/monica-backup.conf` | `/etc/tmpfiles.d/` | 공용 잠금 디렉터리 `/run/monica-backup` |
| `aws/iam-policy-uploader.json` | IAM 업로드 전용 사용자 | `s3:PutObject`만(접두어 한정) |
| `aws/iam-policy-restorer.json` | IAM 복원 전용 사용자 | `GetObject`·`GetObjectVersion`·`ListBucket`·`ListBucketVersions`(접두어 한정) |
| `aws/bucket-policy.json` | S3 버킷 정책 | TLS 강제, 접두어 안 무조건 생성(헤더 없는 PUT) 거부 |
| `aws/lifecycle.json` | S3 수명 주기 | 현재 버전 30일 + 이전 버전 30일, 만료된 삭제 마커 정리 |
| `aws/aws-config.example` | `/etc/monica-backup/aws-config` | 리전만(비밀값 없음) |

두 IAM 사용자 모두 `s3:DeleteObject`를 갖지 않는다. 삭제는 수명 주기 규칙에만 맡긴다.

## 동작

1. 공용 잠금 `/run/monica-backup/backup.lock`을 대기 없이 잡는다(충돌 시 종료 코드 75). 일일·수동·배포 백업이 같은 잠금을 쓴다.
2. 새 UTC TS로 7개 파일(`db`, `uploads`, `deployed`, `counts`, `flyway`, `schema-tables`, `SHA256SUMS`)을 `/srv/monica-backups`에 만든다. 같은 이름이 있으면 실패한다.
3. `sha256sum --strict -c`로 로컬 검증한다.
4. 파일마다 `aws s3api put-object --if-none-match '*' --checksum-algorithm SHA256 --checksum-sha256 <base64>`로 단일 PUT한다. 키: `monica-lab/prod/<TS>/<파일>`.
5. 응답 `ChecksumSHA256`이 로컬 값과 같고 `ServerSideEncryption`이 `AES256`인지 확인한다.
6. 7개 모두 통과한 뒤에만 `/srv/monica-backups/s3-ok-<TS>.txt`(600)를 쓴다.

실패(412 같은 키 존재, 409 동시 충돌, 체크섬 거부, 403 등)는 재시도하지 않고 실패로 끝낸다. 일부만 올라간 객체는 지우지 않는다(수명 주기로 정리). 다시 실행하면 새 TS를 쓴다. `--skip-upload`는 백업만 만들고 마커를 쓰지 않는다.

배포용 백업 스크립트(v1.1.x 배포 요청서의 B 단계)는 기준값 비교가 있는 별도 스크립트이며 이 스크립트로 대체하지 않는다. 그 스크립트를 공용 잠금 안에서 실행하는 방법은 다음 배포 요청서에서 정한다.

## 보관 기간

버킷 Versioning은 Enabled다.

- 현재 버전: 생성 30일 뒤 만료된다. 버전이 켜진 버킷에서 만료는 데이터를 지우지 않고 삭제 마커를 만들어, 그 데이터를 이전(비현재) 버전으로 바꾼다.
- 이전 버전: 비현재 버전이 된 시점부터 30일 뒤 영구 삭제된다.
- 삭제 마커: 남은 버전이 없어진(만료된) 삭제 마커는 별도 규칙으로 정리한다.

따라서 실제 데이터 보관 기간은 상황에 따라 다르다.

- 일반 백업(업로드 후 덮어쓰기·삭제 없음): 약 60일(현재 30일 + 이전 30일). 앞의 30일은 일반 조회로, 뒤의 30일은 버전 지정 조회로만 꺼낼 수 있다.
- 30일 이내에 같은 키가 덮어써지거나 삭제된 경우: 그 시점부터 이전 버전 30일이 시작되므로 60일보다 짧을 수 있다(덮어쓰기는 버킷 정책의 조건부 쓰기 강제로 막지만, 관리자 권한의 삭제는 가능하다).
- 수명 주기는 비동기로 처리되어 하루 이상 늦어질 수 있으므로 60일을 조금 넘길 수 있다.

OPERATIONS §12의 "외부 S3 30일"은 일반 조회로 꺼낼 수 있는 현재 버전 기간이며, 이전 버전 30일이 그 뒤에 더해진다(문서 PR에서 함께 반영). 저장 비용은 백업 1세트 약 17 KB 기준 60일치 약 1 MB로 미미하다. 수명 주기 규칙은 업로드와 복원 검증이 끝난 뒤 적용한다.

## 설치 순서(각 단계 별도 승인)

1. 버킷 생성(서울 리전, 퍼블릭 액세스 차단 4개, SSE-S3, `BucketOwnerEnforced`, Versioning Enabled) → `bucket-policy.json` 적용 → 헤더 없는 PUT 403 / 헤더 있는 PUT 성공 확인
2. IAM 업로드·복원 사용자와 정책 생성, 업로드 키를 서버 `/etc/monica-backup/aws-credentials`(ubuntu 600, 디렉터리 700)에 배치, 복원 키는 Bitwarden에만 보관
3. 서버에 AWS CLI 설치
4. 병합된 커밋에서 파일을 꺼내 SHA-256 확인 후 `install`로 설치, `systemd-tmpfiles --create /etc/tmpfiles.d/monica-backup.conf`, `systemctl daemon-reload`
5. 수동 1회 실행(`sudo -u ubuntu env AWS_SHARED_CREDENTIALS_FILE=… AWS_CONFIG_FILE=… /usr/local/sbin/monica-backup-daily.sh`) → 마커·S3 객체 확인
6. 복원 사용자로 내려받아 SHA-256 대조(복원 리허설)
7. `systemctl enable --now monica-backup.timer`
8. 첫 자동 실행 확인 후 `lifecycle.json` 적용

업로드 Access Key는 90일마다 교체한다. 초기 실패 알림은 수동 확인(`systemctl status monica-backup`, `journalctl -u monica-backup`, 최신 `s3-ok-<TS>.txt`)이다.
