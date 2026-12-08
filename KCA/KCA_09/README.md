# KCA 09 실습 Kyverno 업그레이드

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | 시작 Kyverno v1.18.2 (chart 3.8.2) → 목표 v1.19.2 (chart 3.9.2), v1.20 이상(chart 3.10.0 이상) 설치 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D2 Upgrading Kyverno |
| 클러스터 | kind `kca09`, Namespace `kca09-app` |
| kubeconfig | `~/.kca-lab/kca09.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca09`·topic `upgrade`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Kubernetes 지원 범위 | v1.19 v1.33~v1.35(D94) → node v1.35.8 범위 안, v1.18 공식 표 미확인(1.18 문서 표는 v1.17 행 v1.32~v1.35), chart 3.8.2 `kubeVersion >=1.25.0-0` |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 (`--dry-run=server`) |
| 검증 | L3 2026-12-02 (macOS arm64·colima, kind v0.33.0·node v1.35.8·helm v4.3.2): setup → guide_walk → verify pass=85 fail=0 → reset 단독(3.9.2 → 3.8.2) → teardown, 로그 `qa/KCA_09_L3_*.log`, 가이드 출력 = 실행 출력 |
| 슬라이드 | 기준 덱 `revised/KCA_09` 42장: S05 (실습 전제), S06·S07 (자료 받기·준비), S09·S11·S15·S17·S19·S20·S22·S24·S26·S27 (실습 02~11), S14 (YAML), S29 (과제), S40 (정리) |
| 08강과 차이 | 08강은 chart 3.9.2 고정에서 replica·HA, 09강은 setup이 3.8.2로 설치하고 실습 5단계에서 3.9.2로 업그레이드 |
| 범위 제외 | Policy·ClusterPolicy 적용 범위 10강, PolicyException 사용 29강, CEL 정책 유형 부록 32 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인, 재사용이면 실습 리소스 정리) → Kyverno v1.18.2(chart 3.8.2, `--reset-values` + `--set` 3개) → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace·정책 Ready·Deployment·리포트 fail 대기 |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~8단계 자동 실행·판정, 다시 reset 후 문항 KCA-D2-048 풀이(또는 `KCA_Q048_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 정책·Namespace·백업 파일 삭제 → chart 3.8.2·values 3개가 아니면 3.8.2로 되돌림 → migrate Job 삭제 → 시작 리소스·리포트 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 시작 상태

| 항목 | 값 |
|---|---|
| Helm | `kyverno` chart 3.8.2, `--set admissionController.replicas=2 --set features.policyExceptions.enabled=true --set features.policyExceptions.namespace=kca09-exc` |
| 정책 | ClusterPolicy `kca09-require-team`, Pod `team` 라벨 필수, `failureAction: Audit`, `background: true` |
| 대상 | Namespace `kca09-app`, `team` 라벨 없는 Deployment `web` |
| 리포트 | `scope.kind=Deployment` PolicyReport `web kca09-require-team=fail` |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `helm list`, `kubectl get nodes`, admission controller 이미지 | `kyverno-3.8.2 v1.18.2`, `v1.35.8`, `:v1.18.2`·`ready=2` | 적용 전 | S09 |
| 1 | `kubectl get -f 10-cpol-require-team.yaml`·`11-deploy-web.yaml`, Deployment 리포트 | 정책 `True`(경고 없음), `web 1/1`, `web kca09-require-team=fail` | 적용 전 | S11 |
| 2 | `helm get values -o yaml > backup-values.yaml`, `kubectl get clusterpolicy -o yaml > backup-cpol.yaml` | values 3개, 백업 파일로 정책 조회 | - | S14·S15 |
| 3 | 클러스터 CRD, chart 3.9.2 `helm template --show-only` CRD | `v1-deprecated=`, 렌더링 `deprecated: true` 2줄·storage v1 | 적용 전 | S17 |
| 4 | `--reuse-values --dry-run=server` | `nil pointer evaluating interface {}.extraResources`, 릴리스 3.8.2 그대로 | - | S19 |
| 5 | `helm upgrade --version 3.9.2 -f backup-values.yaml`, `helm history --max 2` | REVISION +1 `deployed kyverno-3.9.2 v1.19.2 Upgrade complete`, 이전 `superseded` | 적용 후 (0 ↔ 5) | S20 |
| 6 | admission controller 이미지·args, CRD, `kyverno-migrate-resources` Job | `:v1.19.2`·`ready=2`, `--enablePolicyException=true`·`--exceptionNamespace=kca09-exc`, `v1-deprecated=true`, `succeeded=1` | 적용 후 (3 ↔ 6) | S22 |
| 7 | 정책 Ready, Deployment 리포트 | deprecated 경고 + `True`, `web kca09-require-team=fail` | 적용 후 (1 ↔ 7) | S24 |
| 8 | chart 3.10.0 `--dry-run=server` | `Found 1 legacy kyverno.io policy resource(s)`·`ClusterPolicy: 1`(`validate-legacy-policies.yaml` lookup), 릴리스 3.9.2 그대로 | - | S26·S27 |
| 과제 | `exams/items/KCA-D2-048.solution.yaml` (공개 zip 제외) | reset → 백업 2개 → values 파일 업그레이드 → 검증 명령 5개 | - | S29 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca09-app` |
| `10-cpol-require-team.yaml` | ClusterPolicy `kca09-require-team`, Pod `team` 라벨, Audit, `background: true` |
| `11-deploy-web.yaml` | Deployment `web`(`registry.k8s.io/pause:3.10`), Pod 라벨 `app`·`lecture.kca/lab`(team 없음) |
| `backup-values.yaml`·`backup-cpol.yaml` | 2단계 실행 때 생성, reset이 삭제 |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D2-048.md` |
| 전제 | `./reset.sh`로 시작 상태(가이드 0~8단계 뒤 3.9.2에서 3.8.2로 되돌림) |
| 판정 | `KCA_Q048_FILE=d2-048-values.yaml ./verify.sh`, 경로는 호출 위치 기준(없으면 실습 폴더 기준) 또는 절대 경로, 기본값 `../../exams/items/KCA-D2-048.solution.yaml` |
| verify 순서 | values 파일 렌더링(replicas 2·플래그) → 백업 2개 → `helm upgrade -f` → 문항 검증 명령 5개, 문항 해설 음성 확인은 렌더링만(features 생략 `false`, admissionController 생략 replicas 빈 값) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `FAIL: KCA_Q048_FILE 없음` |
| reset 대상 | 백업 `d2-048-values-before.yaml`·`d2-048-cpol-backup.yaml` 삭제, 답안 `d2-048-values.yaml`은 유지 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, 8단계는 `--dry-run=server`만, 실제 설치는 레거시 정책이 있으면 chart가 차단 |
| `--reuse-values` | 3.8.2 values로 3.9.2 템플릿 렌더링 실패(nil pointer), values 파일 또는 `--reset-then-reuse-values` |
| 되돌리기(reset) | 3.8.2·3.9.2 CRD 22개 버전 목록·저장 버전 동일(렌더링 비교), reset이 storedVersions를 먼저 확인하고 실습 정책 삭제 뒤 `helm upgrade --version 3.8.2`로 되돌림(공식 지원 경로 아님, L3에서 4회 성공·storedVersions `["v1"]`·Pod 모두 Running), 실패 시 `./teardown.sh` 후 `./setup.sh` |
| REVISION | setup·reset의 설치·되돌리기도 REVISION 증가, verify는 reset 직후 값 기준 +1 판정 |
| helm upgrade 직후 | 컨트롤러 Pod 재시작, verify는 리포트 반영 대기(최대 60초) |
| `kyverno.io/v1 ClusterPolicy is deprecated` 경고 | 3.9.2 CRD에서 나오는 정상 출력(L3에서 한 명령에 2줄), 가이드는 7단계에 1줄만 표시 |
| `another operation ... in progress` | helm 명령 중단, `./teardown.sh` 후 `./setup.sh` |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D125 | Upgrading Kyverno 1.19 (Deprecations·Storage Versions·Helm Chart Changes) |
| D29 | Upgrading Kyverno 1.20 (레거시 미실행, Helm 업그레이드 차단·acknowledge 값) |
| D94 | Kyverno Releases 1.19 (지원 Kubernetes v1.33~v1.35) |
| D127 | chart 3.9.2 clusterpolicies CRD (v1 deprecated) |
| D111 | chart 3.9.2 `_helpers.tpl` (features → 플래그) |
| D110·D131·D133 | `helm upgrade`, Helm v4.3.2 `reuseValues`, `helm get values` |
| D70 | Policy Reports 1.19 (리소스별 리포트 `scope`) |
| D47 | Kyverno Helm repo index (3.8.2 v1.18.2, 3.9.2 v1.19.2, 3.10.0 v1.20.0) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_09_steps.json` (`exp` = 실행 전 예상 출력) |
| 출력 수집 | `../_tools/guide_walk.py KCA_09 legacy` → `out/KCA_09-legacy.json`, setup 출력 `out/KCA_09-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_09_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_09`) |


## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 3단계 CRD 줄 비교 | 줄 이어 비교 | 들여쓰기 남아 오판 | 불일치 → 반영 | 줄 앞 공백 제거 후 비교, 기대 출력으로 일치 확인 |
| verify `grep -q` 파이프 | 07 방식 | pipefail·SIGPIPE 오판 가능 | 반영 | here-string 검사, 과제 기준 REVISION 숫자 확인 추가 |
| lab_clean 실패 전파 | CRD 없음이면 건너뜀 | 조회 오류를 CRD 없음으로 처리 | 반영 | `--ignore-not-found` 조회 실패 시 중단, 백업 삭제 실패 반환 |
| reset 3.9.2 → 3.8.2 | 저장 버전 동일 | 안전성 미확인 | 부분 반영 → L3 확인 | CRD 22개 렌더링 비교 동일, storedVersions 확인 후 되돌림, L3 4회 성공 |
| 4단계 `--reuse-values` | nil pointer | 소스상 일치 | 일치 | D131 `reuseValues`, 3.8.2 values에 `coreClusterRole` 없음 |
| 8단계 3.10.0 dry-run | 렌더링 차단 | 조건부 일치, 설치 금지와 충돌 없음 | 일치 → 반영 | verify는 helm 출력 전체·비정상 종료로 판정, 가이드에서 차단 해제 값 줄 제거 |
| v1.18 지원 범위 | v1.32~v1.35 | 1.18 문서 표는 v1.17 행 | 불일치 → Codex 반영 | v1.19 범위(D94)만 표기, v1.18 미확인 |
| 문항 048 | 시작 상태 일치 | 검증 5 `;`, YAML 예시 키 순서 | 문항 미수정 | verify는 두 줄 모두 판정, 키 순서 무관 정규식 |
| 슬라이드 장 매핑 | 덱 data-id S01~S42 · 장별 「README n단계」·문항 ID 스크립트 대조 일치 | 대기(한도) | - | 덱 `revised/KCA_09` 42장 data-id, notes.md 순서표 |
