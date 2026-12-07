# KCA 03 실습 Admission 흐름

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28) |
| 클러스터 | kind `kca03` |
| kubeconfig | `~/.kca-lab/kca03.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경, 소유 표식 `kube-system/kca-lab-owner`(lab `kca03`·topic `admission-flow`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH, 시스템 kubectl 미변경 |
| 검증 | `qa/KCA_03_L3_*.log` |
| 슬라이드 | 기준 덱 `revised/KCA_03` 39장: S04 (실습 전제), S05·S06 (자료 받기·준비), S10·S12·S14·S16·S19·S20·S23·S25 (실습 02~09), S27 (과제), S37 (정리) |
| 범위 제외 | mutate 문법(patchStrategicMerge·JSON Patch·mutateExisting) 17강, failurePolicy·webhookTimeoutSeconds 13강 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 정책 webhook 대기 → Namespace `kca03` |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~7단계 자동 실행·판정, 문항 KCA-D1-026 풀이(또는 `KCA_Q026_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단, 없으면 라벨 정책·Pod 삭제 후 빈 Namespace |
| `./teardown.sh` | 소유 표식 일치 클러스터와 전용 kubeconfig만 삭제 |

## 단계

| 단계 | 파일·명령 | 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | 01 (정책 없음) | `pod/web created`, 라벨 `lecture.kca/lab=kca03,team=platform`(injected 없음) | 기준선 | S10 |
| 1 | webhook 구성 조회 | 리소스 mutating 0개, validating 1개(`protect-generation-labels`) | 기준선 | S12 |
| 2 | 02 validate(Enforce) → 01 | `validate.kyverno.svc-fail` denied, `NotFound` | 0 ↔ 2 | S14 |
| 3 | validating webhook 조회 | `validate.kyverno.svc-fail ["pods",...]`, 2개 | 1 ↔ 3 | S16 |
| 4 | 03 mutate → 01 | `pod/web created`, `"injected":"kyverno"`, 파일에는 injected 0 | 2 ↔ 4 | S19 |
| 5 | mutating webhook 조회 | `mutate.kyverno.svc-fail ["pods",...]`, 1개 | 1 ↔ 5 | S20 |
| 6 | admission controller 로그 | validate 실패(2단계) → mutate → validate 통과(4단계) | - | S23 |
| 7 | 04 server dry-run | `"injected":"kyverno"`, `preview` `NotFound` | - | S25 |
| 과제 | 05 + `exams/items/KCA-D1-026.solution.yaml` + 06 | 먼저 거부, 풀이 적용 뒤 `pod/api created`, `platform kyverno` | - | S27 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca03` |
| `01-pod-web.yaml` | 라벨 `lecture.kca/lab: kca03`·`team: platform`, `injected` 없는 Pod `web`(전후 공통 파일) |
| `02-cpol-require-injected.yaml` | `kca03-require-injected`, 규칙 `injected-label`, `injected: kyverno` 필수, Enforce |
| `03-cpol-add-injected.yaml` | `kca03-add-injected`, 규칙 `add-injected`, patchStrategicMerge로 `injected: kyverno` 추가 |
| `04-pod-preview.yaml` | server dry-run 전용 Pod `preview` |
| `05-cpol-require-owner.yaml` | 과제: `kca03-require-owner`, `owner` 라벨 필수, Enforce |
| `06-pod-api.yaml` | 과제: `owner` 라벨 없는 Pod `api` |

## 과제 판정

| 실행 | 결과 |
|---|---|
| `./verify.sh` | 학습자 패키지에는 풀이 `KCA-D1-026.solution.yaml`이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| `KCA_Q026_FILE=my-add-owner.yaml ./verify.sh` | 내 답안으로 과제까지 판정, 경로는 실습 폴더 기준 또는 절대 경로 |
| 지정한 파일이 없음 | `FAIL: KCA_Q026_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 실행 중 | 경고만, 건드리지 않음 |
| webhook 준비 지연 | 서버 dry-run 성공까지 최대 120초 대기 |
| reset 직후 webhook 규칙 남음 | verify 1단계가 최대 60초 재조회 |
| 로그 형식 | admission controller 로그는 색상 코드 포함, 6단계 명령이 제거 후 추출 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·reset·teardown 중단 |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_03_steps.json` |
| 출력 수집 | `../_tools/guide_walk.py KCA_03 legacy` |
| HTML 생성 | `../_tools/KCA_03_guide_build.py` (골격 `templates/lab/guide_shell.py`) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_03`) |
