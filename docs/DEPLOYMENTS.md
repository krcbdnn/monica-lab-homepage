# DEPLOYMENTS.md — 운영 배포 이력

Git에 남기는 배포 이력이다. 복원용 기록은 백업의 `deployed-<TS>.txt`(OPERATIONS §12)로 따로 남기며, 둘은 함께 유지한다.

**비밀값(.env 값, 키, 비밀번호)과 서버 접속 정보는 적지 않는다.**

| 일시(KST) | tag | commit(`git rev-parse HEAD`) | app image ID | 수행자 | 완료 기준(OPERATIONS §6 「Launch 완료 기준」) | 비고 |
|---|---|---|---|---|---|---|
