# KCA 04 실습 Kyverno 컨트롤러

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28) |
| 클러스터 | kind `kca04` |
| kubeconfig | `~/.kca-lab/kca04.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경, 소유 표식 `kube-system/kca-lab-owner`(lab `kca04`·topic `controllers`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH, 시스템 kubectl 미변경 |
| 검증 | `qa/KCA_04_L3_*.log` |
| 슬라이드 | 기준 덱 `revised/KCA_04` 40장: S05 (실습 전제), S06·S07 (자료 받기·준비), S11·S12·S15·S16·S18·S20·S21·S23~S25 (실습 02~11), S28 (과제), S38 (정리) |
| 범위 제외 | background scan 12강, PolicyReport 구조 14강, generate 문법 18강, CleanupPolicy·TTL 24강, HA·replicas 08강 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 정책 webhook 대기 → Namespace `kca04` |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~8단계 자동 실행·판정, 문항 KCA-D1-036 풀이(또는 `KCA_Q036_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단, 없으면 라벨 ClusterPolicy·CleanupPolicy·ClusterRole·Pod·`kca04-gen` 삭제 후 빈 Namespace |
| `./teardown.sh` | 소유 표식 일치 클러스터와 전용 kubeconfig만 삭제 |

## 단계

| 단계 | 파일·명령 | 결과 | 담당 컨트롤러 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|---|
| 0 | `get deploy` | Deployment 4개, 컴포넌트·ServiceAccount | - | - | S11 |
| 1 | webhook 구성·Service | 리소스 webhook → `kyverno-svc` → admission-controller, cleanup webhook → `kyverno-cleanup-controller` | admission·cleanup | - | S12 |
| 2 | 01 (정책 없음) | `pod/web created`, polr 없음 | - | 기준선 | S15 |
| 3 | 02 Audit 정책 | web FAIL 1, 이벤트 `web kyverno-scan` | reports(background scan) | 2 ↔ 3 | S16 |
| 4 | 03 새 Pod | `pod/api created`, 이벤트 `api kyverno-admission` | admission | 3 ↔ 4 | S18 |
| 5 | 04 generate + 05 Namespace | `kca04-gen`에 `kca04-defaults`, 로그 `start processing UR` → `created generate target resource` | background | kca04 ↔ kca04-gen | S20·S21 |
| 6 | 07 + 08 (권한 없음) | `kyverno-cleanup-controller.kyverno.svc` denied, `has no permission to delete kind ConfigMap` | cleanup(webhook) | 기준선 | S23 |
| 7 | 06 ClusterRole + 08 | 정책 생성, 다음 분에 temp 삭제, `status.lastExecutionTime` | cleanup | 6 ↔ 7 | S24 |
| 8 | Deployment 이미지 | `reg.kyverno.io/kyverno/<저장소>:v1.19.2` 4개, digest 없음 | - | 05강 1단계 입력 | S25 |
| 과제 | 09 + `exams/items/KCA-D1-036.solution.yaml` | batch만 삭제, web·api 유지 | cleanup | - | S28 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca04` |
| `01-pod-web.yaml` | 정책 전에 만드는 Pod `web`(team 라벨 없음) |
| `02-cpol-require-team.yaml` | `kca04-require-team`, team 라벨 필요, Audit |
| `03-pod-api.yaml` | 정책 뒤에 제출하는 Pod `api`(team 라벨 없음) |
| `04-cpol-generate-defaults.yaml` | `kca04-generate-defaults`, Namespace `kca04-gen` 생성 시 ConfigMap `kca04-defaults` 생성 |
| `05-namespace-gen.yaml` | generate 트리거 Namespace `kca04-gen` |
| `06-clusterrole-cleanup.yaml` | `kca04-cleanup-configmaps`, cleanup controller 집계 라벨, ConfigMap 삭제 권한 |
| `07-configmap-temp.yaml` | 삭제 대상 ConfigMap `temp`(`kca04-cleanup: "yes"`) |
| `08-cleanpol-temp.yaml` | CleanupPolicy `kca04-cleanup-temp`, 매분, 라벨 일치 ConfigMap |
| `09-pod-expire.yaml` | 과제: 삭제 대상 Pod `batch`(`expire: "true"`) |

## 과제 판정

| 실행 | 결과 |
|---|---|
| `./verify.sh` | 학습자 패키지에는 풀이 `KCA-D1-036.solution.yaml`이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| `KCA_Q036_FILE=my-cleanup-expired.yaml ./verify.sh` | 내 답안으로 과제까지 판정, 경로는 실습 폴더 기준 또는 절대 경로 |
| 지정한 파일이 없음 | `FAIL: KCA_Q036_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| control-plane 일시 재시작 | 탐색 실행 1회 관측(setup 직후, Colima 4CPU), 1~2분 뒤 회복, 가이드 문제 해결 표 |
| background scan·보고서 지연 | 비동기, verify 최대 60초 재조회 |
| CleanupPolicy 권한 집계 지연 | verify·가이드 5초 대기 후 apply, 과제는 최대 30초 재시도 |
| v1.19.2 cleanup 실행 방식 | 1.19 HA 문서의 CronJob 생성 설명과 달리 `kyverno` Namespace에 CronJob 없음(실측), 가이드는 `status.lastExecutionTime`으로 확인 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·reset·teardown 중단 |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_04_steps.json` |
| 출력 수집 | `../_tools/guide_walk.py KCA_04 legacy` |
| HTML 생성 | `../_tools/KCA_04_guide_build.py` (골격 `templates/lab/guide_shell.py`) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_04`) |
