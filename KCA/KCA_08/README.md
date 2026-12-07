# KCA 08 실습 High Availability

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D2 High Availability Installations |
| 클러스터 | kind `kca08` (노드 1개: Pod 장애 대응 확인, 노드·가용영역 장애 대응 아님) |
| kubeconfig | `~/.kca-lab/kca08.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca08`·topic `ha`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 메모리 | Docker 4GiB 이상, HA 단계 Kyverno Pod 최대 9개(과제 3·2·2·2), 메모리 요청 합 약 0.8GiB(admission 128Mi, 나머지 64Mi), podAntiAffinity preferred라 노드 1개에도 스케줄 |
| 지원 | macOS(bash 3.2)·Linux |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02 (macOS arm64, colima Docker 5.8GiB): setup·setup 재실행·guide_walk(0~8·과제 명령 rc 0)·verify `RESULT pass=75 fail=0`·reset·teardown, `~/.kube/config`·current-context·helm repo 변경 없음. 로그 `qa/KCA_08_L3_run.log`·`_verify.log`·`_setup2.log`, 수정 전 시도 `qa/KCA_08_L3_try1_*`(webhook 목록 기대값 차이 fail 2)·`try2_*`(8단계 가이드 webhook 호출 실패 1회) |
| 슬라이드 | 기준 덱 `revised/KCA_08` 44장: S05 (실습 전제), S06·S07 (자료 받기·준비), S09·S11·S13·S15·S17·S18·S20·S23·S25·S27·S28·S29 (실습 02~13), S10·S24 (YAML), S31 (과제), S42 (정리) |
| 07강과 차이 | 07강은 values로 플래그·권한, 08강은 values로 replica·PDB, Lease·webhook 구성 조회 |
| 범위 제외 | failurePolicy 동작(webhook 실패 시 거부·허용) 13강, 버전 업그레이드 09강, 노드 여러 개·topologySpreadConstraints |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치(`--reset-values`, chart 기본 values, replica 1) → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca08` |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~8단계 자동 실행·판정, 문항 KCA-D2-038 풀이(또는 `KCA_Q038_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 ClusterPolicy·Namespace 삭제 → 사용자 values 있으면 `helm upgrade --reset-values`(replica 1) → 빈 Namespace `kca08` |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | Deployment replica, `get pdb`, Lease 4개 holder | 4개 모두 `1 1`, PDB 없음, holder = 각 컨트롤러 Pod 이름 | 적용 전 | S09 |
| 1 | `helm template` 기본 / `-f 01-values-ha.yaml` | 기본 `replicas:` 빈 값 4줄·PDB 없음, HA PDB 3개 `minAvailable: 1`·replicas 3·2·(빈 값)·2 | - | S11·S13 |
| 2 | `helm upgrade -f 01-values-ha.yaml` | REVISION +1(처음 실행 2), Deployment `3 3`·`2 2`·`1 1`·`2 2`, PDB MIN-AVAILABLE 1·ALLOWED 2·1·1 | 적용 후 (0 ↔ 2) | S15 |
| 3 | reports controller Pod, Lease holder → component, Lease 기간 | Pod 2개 `true`, `kyverno -> admission-controller` 등 4줄, `12` | 적용 전 | S17 |
| 4 | 리더 Pod 삭제 → holder 대기 | `before`·`after` Pod 이름 다름, `reports-controller Running` | 적용 후 (3 ↔ 4) | S18 |
| 5 | `kyverno-svc` EndpointSlice, Lease `kyverno` | admission Pod 3개 `ready=true`, 리더 1개 | - | S20 |
| 6 | `10-cpol-fail.yaml` → webhook 이름=failurePolicy | `protect-generation-labels.kyverno.svc=Fail`(Kyverno 기본), `validate.kyverno.svc-fail=Fail` | 적용 전 | S23 |
| 7 | `11-cpol-ignore.yaml` → webhook 이름=failurePolicy | 6단계 2줄 + `validate.kyverno.svc-ignore=Ignore` | 적용 후 (6 ↔ 7) | S25 |
| 8 | admission Pod 1개 삭제(`--wait=false`) → 엔드포인트 Ready 제외 대기 → `20-cm-no-team.yaml`·`21-cm-team.yaml` | `validate.kyverno.svc-fail` denied, `configmap/with-team created`, rollout 완료 | - | S27·S28·S29 |
| 과제 | `exams/items/KCA-D2-038.solution.yaml` (공개 zip 제외) | reset → REVISION +1 → Ready `3·2·2·2`, PDB `2·1·1·1`, holder component `reports-controller` | - | S31 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca08` |
| `01-values-ha.yaml` | `admissionController.replicas: 3`, `backgroundController.replicas: 2`, `reportsController.replicas: 2` (cleanup 기본 1) |
| `10-cpol-fail.yaml` | ClusterPolicy `kca08-require-team`, failurePolicy 생략(기본 Fail), Enforce, kca08 ConfigMap `team` 라벨 |
| `11-cpol-ignore.yaml` | ClusterPolicy `kca08-audit-owner`, `spec.webhookConfiguration.failurePolicy: Ignore`, Audit, `owner` 라벨 |
| `20-cm-no-team.yaml` | ConfigMap `no-team` (team 라벨 없음, 거부 대상) |
| `21-cm-team.yaml` | ConfigMap `with-team`, 라벨 `team: a` |

## 컨트롤러별 replica

| 컨트롤러 | Lease | replica 2개 이상일 때 |
|---|---|---|
| admission | `kyverno` | 모든 Pod가 `kyverno-svc` 뒤에서 webhook 요청 처리, 리더는 webhook 구성·인증서 관리 |
| background | `kyverno-background-controller` | 리더 1개만 generate·mutate existing 처리, 나머지 대기 |
| cleanup | `kyverno-cleanup-controller` | 리더는 인증서·webhook 구성 관리, 삭제 실행(cleanup handler)은 리더 선출 없이 모든 Pod가 나눠 처리(가용성 + 처리량, D100) |
| reports | `kyverno-reports-controller` | 리더 1개만 리포트 처리 |
| 공통 | Lease 기간 12초(`leaderElectionRetryPeriod` 2초 × 6) | 리더 Pod 삭제 → 만료 뒤 다른 Pod가 holder |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D2-038.md` |
| 전제 | chart 3.9.2 기본 values: 가이드·verify가 `./reset.sh`(lab_reset)로 실습 values·정책 제거 후 적용 |
| 가이드 파일 | `d2-038-values.yaml` |
| 판정 | `KCA_Q038_FILE=d2-038-values.yaml ./verify.sh`, 경로는 호출 위치 기준(없으면 실습 폴더 기준) 또는 절대 경로, 기본값 `../../exams/items/KCA-D2-038.solution.yaml` |
| verify 순서 | `helm template -f` 렌더링 판정(replicas 3·2·2·2, PDB 4개 2·1·1·1) → reset(실패하면 과제 적용 생략) → `helm upgrade --install` REVISION 기준값 +1 → rollout 4개 따로 판정 → 문항 검증 명령 3개 → `helm get values` 4개 키 |
| 판정 한계 | `--set` 사용 여부, 기본값을 values에 다시 적었는지는 판별 불가(결과 상태만 판정) |
| 음성 확인 | `podDisruptionBudget` 없는 values는 렌더링 판정 FAIL(admission `minAvailable: 1`) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `FAIL: KCA_Q038_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, 모든 helm 명령 `--version 3.9.2` |
| REVISION | setup·reset의 values 초기화도 upgrade라 REVISION 증가, verify는 직전 값 기준 +1 판정 |
| helm list 열 구분 | 탭, verify 정규식 `[[:space:]]+` |
| Lease holder 교체 | 이전 Pod 이름이 최대 12초 남음, verify·가이드는 2초 간격 최대 60초 재조회 |
| PDB ALLOWED | disruption controller 갱신 지연, verify 재조회 |
| 8단계 Pod 삭제 직후 | 엔드포인트 갱신 전 요청은 `failed calling webhook ... connection refused`(L3 2026-12-02 대기 없는 첫 실행에서 발생, 원문 `qa/KCA_08_L3_try1_walk.json`·덱 S28 「앞선 실행」, failurePolicy Fail이라 거부), 두 번째 실행에서는 엔드포인트 제외 뒤에도 `context deadline exceeded` 1회, 가이드·verify 모두 엔드포인트 Ready 제외까지 대기한 뒤 3초 간격 최대 5회 시도, verify는 삭제 Pod가 Ready 엔드포인트에서 빠지고 Ready 3개 미만인 시점에 apply, `failed calling webhook`이면 재시도(WARN 기록) |
| 재시도 마감 | verify 재조회는 2초 간격 전체 60초, 시간 초과면 WARN 뒤 다음 판정에서 FAIL |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D100 | High Availability 1.19 (컨트롤러별 replica, 최소 3) |
| D50 | Installation Methods 1.19 (HA 설치 values) |
| D117 | Kubernetes Leases |
| D119 | v1.19.2 `cmd/reports-controller/main.go` (Lease `kyverno-reports-controller`, holder = `KYVERNO_POD_NAME`) |
| D121 | chart 3.9.2 `poddisruptionbudget.yaml` (replicas > 1이면 PDB, 기본 minAvailable 1) |
| D118 | v1.19.2 `pkg/leaderelection` (Lease 잠금, LeaseDuration = retryPeriod × 6) |
| D98·D71·D122 | webhook failurePolicy Fail·Ignore, Policy Settings 1.19, `GetFailurePolicy` 기본 Fail·`webhookConfiguration.failurePolicy` |
| D87 | v1.19.2 webhook controller (failurePolicy별 webhook `validate.kyverno.svc-fail`·`-ignore`) |
| D104·D108·D110 | Helm 사용·`helm template`·`helm upgrade` |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_08_steps.json` (`exp` = 실행 전 예상 출력) |
| 출력 수집 | `../_tools/guide_walk.py KCA_08 legacy` → `out/KCA_08-legacy.json`, setup 출력 `out/KCA_08-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_08_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_08`) |
