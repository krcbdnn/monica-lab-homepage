# DEPLOYMENTS.md — 운영 배포 이력

Git에 남기는 배포 이력이다. 복원용 기록은 백업의 `deployed-<TS>.txt`(OPERATIONS §12)로 따로 남기며, 둘은 함께 유지한다.

**비밀값(.env 값, 키, 비밀번호)과 서버 접속 정보는 적지 않는다.**

| 일시(KST) | tag | commit(`git rev-parse HEAD`) | app image ID | 수행자 | 완료 기준(OPERATIONS §6 「Launch 완료 기준」) | 비고 |
|---|---|---|---|---|---|---|
| 2026-12-22 21:35 (app 재생성) | v1.1.2 | `8fd245c108a319bf4717116893e68487f6208f6f` | `sha256:403d733b2eb6e11ab2eae41b82f336bce22f5cf7d5c1784488363811b1cad5cf` | 임현빈(승인) / Claude Code(실행) | 미충족(업데이트 배포, Launch 아님) | 업데이트 배포(v1.1.1 → v1.1.2). app만 재생성(`--no-deps --no-build --pull never`), db·nginx 컨테이너 불변, migration 없음. app healthy, restart 0. 다운타임 약 15~17초(서버 내부 측정, 한도 10분). F 사후 검증 통과(서버 내부 기준): HTTPS `/` `/boards` `/programs` `/pages/INTRODUCTION` `/css/home.css` `/actuator/health` 200, HTTP 301, 미존재 경로 404, `/admin/dashboard` → 로그인 302, 앱 로그 ERROR 0(WARN 3은 v1.1.1과 같은 기동 경고), nginx 오류 0(진단용 ACME 404 1건 제외), F-R 미실행. 배포 직전 백업 `20261222T122233Z`(SHA256SUMS `285345a2ab34fcf1763a047b679d1bc33114a440cb0df53828c651f7d3752888`) 서버 보관 + 로컬 PC 사본 7개 파일 SHA-256·크기 일치 확인, 로컬 PC BitLocker 암호화 완료 및 보호 설정 확인(2026-12-22, 사용자 관리자 권한 조회). v1.1.1 이미지 보존. 관리자 CMS 운영상 동결 해제(2026-12-23, 사용자 결정; 서버 설정 변경 없음). DNS 전환(2026-12-23): apex A가 운영 서버 IP, www는 apex CNAME(권한·공개 DNS 확인). Let's Encrypt 정식 인증서 발급·적용(2026-12-23, SAN `monicaenglish.com`·`www.monicaenglish.com`, 만료 2027-03-23, deploy-hook으로 교체 후 `nginx -t` 통과·reload, 컨테이너 재시작 없음). 외부 HTTPS 확인: 두 도메인 모두 인증서 검증 포함 200, HTTP → HTTPS 301, HSTS `max-age=31536000`. `certbot renew --dry-run` 성공, 자동 갱신 timer enabled/active(실제 자동 갱신은 아직 발생하지 않음). 미완료: 실제 자동 갱신 발생 확인, 브라우저 화면 확인, S3 자동 백업, 관리자 비밀번호 분실 recovery 공식화/검증(OPERATIONS §5·§19), uploads·애플리케이션 전체 복원 검증. v1.1.1 배포 기록은 이 표에 없음. |
| 2026-12-27 16:46 (app 재생성) | v1.1.3 | `77c5bf48fe098ca90abe456886e6937ef05c76fc` | `sha256:6b1af9545224afb4bf59c15a3633d2c9d47a009066a98619f7f5147102069e5f` | 임현빈(승인) / Claude Code(실행) | 미충족(업데이트 배포, Launch 아님) | 업데이트 배포(v1.1.2 → v1.1.3, 주간 배포). app만 재생성(`--no-deps --no-build --pull never`), db·nginx 컨테이너 불변(ID·이미지·시작 시각·restart 0 확인), migration 없음(v1.1.2..v1.1.3 migration·nginx·compose·Dockerfile 변경 0). app healthy, restart 0. 다운타임 18초(서버 내부 측정, `https://127.0.0.1/boards` 첫 200 기준, 한도 10분). 배포 직전 백업 `20261227T071150Z`(SHA256SUMS `492605186beea85a26f3f598312e8dcda9b6bac8ee6b5dbe296ae70c2e5e2ea0`) 서버 검증 통과 + S3 7개 객체 크기·SHA-256·SSE AES256 일치 확인. 배포 전·후 app 로그 서버 보존. F 사후 검증 통과(서버 내부 기준): HTTPS `/` `/boards` `/programs` `/pages/INTRODUCTION` `/pages/HISTORY` `/pages/LOCATION` `/boards?boardType=REVIEW` `/css/home.css` `/actuator/health` 200, HTTP 301, 미존재 경로 404, `/admin/dashboard` → 로그인 페이지 리다이렉트, 제공 중인 `home.css`가 v1.1.3 해시와 일치, app 로그 ERROR 0·기본 보안 비밀번호 로그 0(보조 검사). F-2 운영 주소 GET 전용 레이아웃 실측(1440px·375px, 4개 화면) 8/8 통과, 비GET 요청 0, console error 0. F-R·G(롤백) 미실행. v1.1.2·v1.1.1 이미지 보존. |
| 2026-12-27 21:58 (app 재생성) | v1.1.4 | `70220c640c1a7e19f15f3e69200f91935fab5ea9` | `sha256:93306f92b7e6e9dfb1f955450fc5038f8bcef777fb6ac9a44fe95f9845704fcc` | 임현빈(승인) / Claude Code(실행) | 미충족(업데이트 배포, Launch 아님) | 업데이트 배포(v1.1.3 → v1.1.4, 주간 배포). D1(이미지 load·검증·dry-run, 사이트 변화 없음)과 D2+E-2(checkout·`latest`·app 교체 연속 실행)로 나눠 진행. app만 재생성(`--no-deps --no-build --pull never`), db·nginx 컨테이너 불변(ID·이미지·시작 시각·restart 0 확인), migration 없음. app healthy, restart 0. 다운타임 18초(서버 내부 측정, `https://127.0.0.1/boards` 첫 200 기준, 한도 10분). 배포 직전 백업 `20261227T124830Z`(SHA256SUMS `db0011013aa38554e1e3e32d87999575d99dd251817bac614790a5247813e2d4`) 서버 검증 통과 + S3 7개 객체 크기·SHA-256·SSE AES256 일치 확인. 배포 전·후 app 로그 서버 보존. **장애: 정적 CSS HTTP 403 약 4분(2026-12-27 21:57:59~22:01:59 KST)** - `/css/home.css`·`/css/admin/admin.css`가 403(페이지는 200, 스타일 미적용). 원인은 D2+E-2 블록 서버 스크립트 첫 줄의 `umask 077`이 같은 셸의 `git checkout v1.1.4`에도 적용되어 checkout이 다시 쓴 변경 파일 10개가 600으로 생성됐고 nginx가 CSS를 읽지 못한 것(요청서 결함). 승인 후 v1.1.3..v1.1.4 변경 파일 10개 권한을 664로 복구해 CSS 2개 HTTP 200 회복(재시작·reload 없음). 첫 F는 CSS 403에서 STOP, 복구 후 F 재검증 통과(서버 내부 기준): HTTPS `/` `/boards` `/programs` `/pages/INTRODUCTION` `/pages/HISTORY` `/pages/LOCATION` `/boards?boardType=REVIEW` `/css/home.css` `/css/admin/admin.css` `/actuator/health` 200, HTTP 301, 미존재 경로 404, `/admin/dashboard` → 로그인 페이지 리다이렉트, 제공 CSS 2개가 v1.1.4 해시와 일치, 푸터 링크 `tel:` 1개(바로가기·도메인 링크 없음), app 로그 ERROR 0·기본 보안 비밀번호 로그 0(보조 검사). F-2 운영 주소 GET 전용 레이아웃 실측(1440px·375px, 5개 화면) 10/10 통과, 비GET 요청 0, console error 0(푸터 가운데 정렬·문구·구분선, 공지 제목 아래 배치). 운영 공지 0건이라 공지 목록 글머리 기호·들여쓰기는 운영에서 직접 측정하지 못함(Release QA의 공지 3건 상태에서 확인, 운영은 CSS 해시 일치로 간접 확인). 관리자 화면(메뉴 계층·alert)은 로그인이 필요해 F-2 범위에서 제외(F의 `admin.css` 해시·실행 이미지 revision으로 간접 확인). F-R·G(롤백) 미실행. v1.1.3·v1.1.2·v1.1.1 이미지 보존. |

## 배포 후 운영 기록

배포(release) 이력이 아닌, 배포 뒤 운영 구성·검증 기록이다. 위 표 비고의 "미완료" 목록은 작성 당시 상태이며, 갱신 상태는 아래 각 기록과 "현재 미완료"를 따른다. 시각은 UTC와 KST를 함께 적는다.

### 2026-12-23 ~ 2026-12-24 — S3 일일 백업 자동화, 복원 리허설, S3 수명 주기

대상 운영 버전: `v1.1.2`(commit `8fd245c108a319bf4717116893e68487f6208f6f`, app image `sha256:403d733b2eb6e11ab2eae41b82f336bce22f5cf7d5c1784488363811b1cad5cf`). 구성 파일은 `ops/backup/`(PR #186, 업로드 오류 처리 결함 수정 PR #188), 운영 계약은 OPERATIONS §12·§13.

**S3 수동 백업 1회(설치 검증)**

- 첫 수동 실행(2026-12-23 09:28 UTC)은 스크립트 결함(`noclobber` 상태에서 오류 임시 파일 리다이렉션 실패)으로 업로드 전에 실패했다. 서버에 TS `20261223T092849Z` 부분 세트가 남았고 S3 객체는 0개였다(관리자 세션 읽기 전용 조회). PR #188로 수정한 스크립트를 서버에 교체한 뒤 다시 실행했다.
- 성공: 2026-12-23 11:01:12~11:01:21 UTC(20:01:12~20:01:21 KST), TS `20261223T110112Z`, `BACKUP OK`, 성공 마커 생성. S3 객체 7개 직접 조회로 크기·SHA-256 일치, SSE-S3(`AES256`) 확인.

**첫 자동 S3 백업(systemd timer)**

- `monica-backup.timer`(`OnCalendar=*-*-* 18:00:00 UTC`, `Persistent=true`)를 2026-12-23 12:33 UTC에 설치·활성화했다(enabled, active/waiting).
- 첫 자동 실행: **2026-12-23 18:00:01 UTC(2026-12-24 03:00:01 KST)** 시작, 18:00:12 UTC 종료, 종료 코드 0(`Result=success`), TS `20261223T180001Z`.
- 서버 백업 파일 7개 생성(`ubuntu:ubuntu 600`), `sha256sum --strict -c` 통과, 성공 마커 `s3-ok-20261223T180001Z.txt` 생성. `deployed` 기록은 위 운영 버전과 일치.
- S3 `monica-lab/prod/20261223T180001Z/` 객체 7개를 관리자 세션으로 직접 조회(2026-12-24 05:31 UTC): 서버 파일과 크기·SHA-256 일치(S3 `ChecksumSHA256`, ChecksumType `FULL_OBJECT`), 7개 모두 SSE-S3(`AES256`), 버전 7·삭제 마커 0.
- 이 시점 `monica-lab/prod/` 전체: 수동 7 + 자동 7 = 객체 14개.
- 실행 중 운영 컨테이너(db/app/nginx) running·restart 0 유지. 실패 자동 알림은 아직 없다(OPERATIONS §12, 수동 확인).

**S3 수명 주기(Lifecycle)**

- 적용: **2026-12-24 05:36:29 UTC(14:36:29 KST)**, `PutBucketLifecycle`(CloudTrail 이벤트 시각). bucket `monica-lab-prod-backups-apne2`, 파일 `ops/backup/aws/lifecycle.json`(SHA-256 `4a6a3028d18ec6b89d64e4adbdf1001a99c0a78122024fad2aa8424f3eddbf6a`) 그대로 적용, 적용 전 기존 수명 주기 설정 없음.
- 적용 후 조회 검증: 규칙 2개 모두 Enabled, 두 규칙 모두 prefix `monica-lab/prod/`.
  - `expire-current-30d-noncurrent-30d`: 현재 버전 30일 만료, 이전 버전 30일 영구 삭제, 미완료 multipart 업로드 1일 후 정리.
  - `cleanup-expired-delete-markers`: 만료된 삭제 마커 정리.
  - 조회 결과가 저장소 파일과 같고, Versioning Enabled 유지, 적용 직후 객체 14개·삭제 마커 0개 유지(즉시 만료 없음).
- 예상: 2026-12-23 생성 객체는 2027-01-23 00:00 UTC 이후 현재 버전이 만료(삭제 마커, 데이터는 이전 버전으로 남음)되고, 약 2027-02-22~23 이후 영구 삭제된다. 수명 주기는 비동기라 늦어질 수 있다.

**복원 리허설(S3 백업 → 로컬 격리 DB)**

- 대상: 2026-12-23 수동 백업 `20261223T110112Z`.
- 다운로드: 복원 전용 IAM 사용자로 7개 파일을 운영자 PC(BitLocker 보호, OneDrive 밖, 사용자 전용 ACL) 리허설 디렉토리에 받았다. 크기·SHA-256이 서버 기준값과 일치, `sha256sum --strict -c` 통과.
- DB 복원: 운영과 분리된 일회용 MariaDB `11.4.12` 컨테이너(`--network none`, 호스트 포트 없음, `--restart no`, 비밀번호는 사용자·SYSTEM·Administrators 전용 ACL 파일로 전달 후 삭제)에 dump를 넣었다. 2026-12-23 12:05 UTC 실행, import 종료 코드 0·stderr 0.
  - 테이블 11개가 `schema-tables` 기록과 일치(엔진 InnoDB 11).
  - 11개 테이블 `COUNT(*)`가 `counts` 기록과 모두 일치(admin 1, flyway_schema_history 13, menu 16, page 4, site_theme_setting 1, 나머지 0). `counts`는 dump 직후 별도 조회한 참고값이다.
  - `flyway_schema_history` 13행, V1~V13 모두 success.
- 업로드: 아카이브에는 빈 `uploads/` 디렉토리 1개만 있었다(파일 0개, 경로 안전성 검사 통과). **실제 업로드 파일 복원은 검증하지 못했다.**
- 애플리케이션 기동을 포함한 전체 복원(OPERATIONS §13-1)은 하지 않았다. **이번 리허설은 DB 복원 검증까지다.**
- 앞선 시도 3회(비밀번호 파일 CRLF, 비밀번호 위치 ACL, unix_socket 인증 가정)는 복원 전에 중단됐다. 리허설 컨테이너·볼륨과 2026-12-17 리허설 자원은 결과 기록 뒤 2026-12-23 사용자 승인으로 정리했다(TASK.md "v1.1.2 배포 전 백업·복원 리허설" 정리 상태 갱신).

**현재 미완료(2026-12-24 기준)**

- 관리자 비밀번호 분실 recovery 공식화/검증: 미확정(OPERATIONS §5·§19 Launch TBD 유지).
- 브라우저 화면 최종 확인: 사용자 확인 대기.
- PR #189(공개 레이아웃 보정)는 `develop`에 병합됐으나 운영 서버는 `v1.1.2`다. 운영 반영에는 새 release와 배포가 필요하다.
- S3 자동 백업의 장기 정기 성공 여부: 지속 관찰 필요(현재 자동 실행 1회 성공 확인).
- 업로드 파일 실제 복원 검증, 애플리케이션 전체 복원 검증: 미수행.
- 실제 인증서 자동 갱신 발생 확인: 미발생(만료 2027-03-23).
