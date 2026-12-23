# DEPLOYMENTS.md — 운영 배포 이력

Git에 남기는 배포 이력이다. 복원용 기록은 백업의 `deployed-<TS>.txt`(OPERATIONS §12)로 따로 남기며, 둘은 함께 유지한다.

**비밀값(.env 값, 키, 비밀번호)과 서버 접속 정보는 적지 않는다.**

| 일시(KST) | tag | commit(`git rev-parse HEAD`) | app image ID | 수행자 | 완료 기준(OPERATIONS §6 「Launch 완료 기준」) | 비고 |
|---|---|---|---|---|---|---|
| 2026-12-22 21:35 (app 재생성) | v1.1.2 | `8fd245c108a319bf4717116893e68487f6208f6f` | `sha256:403d733b2eb6e11ab2eae41b82f336bce22f5cf7d5c1784488363811b1cad5cf` | 임현빈(승인) / Claude Code(실행) | 미충족(업데이트 배포, Launch 아님) | 업데이트 배포(v1.1.1 → v1.1.2). app만 재생성(`--no-deps --no-build --pull never`), db·nginx 컨테이너 불변, migration 없음. app healthy, restart 0. 다운타임 약 15~17초(서버 내부 측정, 한도 10분). F 사후 검증 통과(서버 내부 기준): HTTPS `/` `/boards` `/programs` `/pages/INTRODUCTION` `/css/home.css` `/actuator/health` 200, HTTP 301, 미존재 경로 404, `/admin/dashboard` → 로그인 302, 앱 로그 ERROR 0(WARN 3은 v1.1.1과 같은 기동 경고), nginx 오류 0(진단용 ACME 404 1건 제외), F-R 미실행. 배포 직전 백업 `20261222T122233Z`(SHA256SUMS `285345a2ab34fcf1763a047b679d1bc33114a440cb0df53828c651f7d3752888`) 서버 보관 + 로컬 PC 사본 7개 파일 SHA-256·크기 일치 확인, 로컬 PC BitLocker 암호화 완료 및 보호 설정 확인(2026-12-22, 사용자 관리자 권한 조회). v1.1.1 이미지 보존. 관리자 CMS 운영상 동결 해제(2026-12-23, 사용자 결정; 서버 설정 변경 없음). DNS 전환(2026-12-23): apex A가 운영 서버 IP, www는 apex CNAME(권한·공개 DNS 확인). Let's Encrypt 정식 인증서 발급·적용(2026-12-23, SAN `monicaenglish.com`·`www.monicaenglish.com`, 만료 2027-03-23, deploy-hook으로 교체 후 `nginx -t` 통과·reload, 컨테이너 재시작 없음). 외부 HTTPS 확인: 두 도메인 모두 인증서 검증 포함 200, HTTP → HTTPS 301, HSTS `max-age=31536000`. `certbot renew --dry-run` 성공, 자동 갱신 timer enabled/active(실제 자동 갱신은 아직 발생하지 않음). 미완료: 실제 자동 갱신 발생 확인, 브라우저 화면 확인, S3 자동 백업, 관리자 비밀번호 분실 recovery 공식화/검증(OPERATIONS §5·§19), uploads·애플리케이션 전체 복원 검증. v1.1.1 배포 기록은 이 표에 없음. |
