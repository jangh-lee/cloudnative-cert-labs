# KCA 15 실습 pattern · anyPattern · deny

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Validation Rules |
| 클러스터 | kind `kca15` |
| kubeconfig | `~/.kca-lab/kca15.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca15`·topic `validate-methods`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca15` 하나(라벨 `lecture.kca/lab: kca15`), Pod 없음, 정책 없음(과제 KCA-D5-027 시작 조건) |
| Pod 제출 | 모두 `kubectl apply --dry-run=server`(admission 통과, 저장 안 함), Pod 이미지 받기 없음 |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02 macOS arm64·colima(setup rc 0 → guide_walk 6단계 → verify pass=148 fail=0 → 패키지 verify pass=98 fail=0·과제 SKIP → teardown, `~/.kube/config`·context·helm repo 변경 없음), 가이드 출력 = L3 실제 출력(`qa/KCA_15_L3_*.log`), L1(`bash -n`·YAML·CLI v1.19.2 판정·가이드 UI 17/17) |
| 슬라이드 | 기준 덱 `revised/KCA_15` 44장: S06 (실습 전제), S07·S08 (자료 받기·준비), S10·S13·S14·S17·S18·S22·S23·S25·S26 (실습 02~10), S12·S16·S20 (YAML), S27 (결과표), S30·S31·S32 (과제), S42 (정리) |
| 01강과 연결 | 01강부터 쓴 `pattern` `app: "?*"`를 1단계에서 그대로 다시 보기 |
| 범위 제외 | 앵커·와일드카드 16강, `request.operation` 20강, foreach 21강, `pattern`·`anyPattern` 한 규칙 동시 선언(정책 생성 거부, 문항 KCA-D5-026) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca15`, 재사용 클러스터의 실습 정책은 유지(처음 상태는 `./reset.sh`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~4단계 자동 실행·판정, reset 후 문항 KCA-D5-027 풀이(또는 `KCA_Q027_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 정책·과제 정책(`kca15-app-or-owner`·`kca15-allowed-images`) 삭제 → Namespace 삭제 → 빈 Namespace 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get clusterpolicy`, `apply --dry-run=server -f 01-pods.yaml -f 02-pod-sidecar.yaml` | 정책 없음, 6개 모두 `created (server dry run)` | 적용 전 | S10 |
| 1 | `11-cpol-pattern.yaml` → 6개 제출 | `tier-only`·`with-team`·`empty-app` 거부 `rule require-label failed at path /metadata/labels/app/` | 적용 후 (0 ↔ 1) | S12·S13·S14 |
| 2 | `12-cpol-anypattern.yaml` → 6개 제출 | `with-team` 생성, `tier-only`·`empty-app` 거부 `require-label[0]`·`[1]` | 적용 후 (1 ↔ 2) | S16·S17·S18 |
| 3 | `delete -f 12` → `13-cpol-deny.yaml` → 6개 제출 | `latest`·`sidecar` 거부 `deny-latest: latest 태그 nginx 이미지 금지`, 나머지 생성 | 적용 후 (0 ↔ 3) | S20·S22·S23 |
| 4 | `delete -f 13` → `14-cpol-deny-reversed.yaml` → 6개 제출 | `latest`만 생성, 5개 거부 `allow-tag: 1.27 태그 nginx만 허용` | 적용 후 (3 ↔ 4) | S25·S26 |
| 과제 | `exams/items/KCA-D5-027.solution.yaml` (공개 zip 제외) | reset → 정책 2개 구조 → `w-empty`·`w-mixed` 거부, `w-owner`·`w-pair` 생성 | - | S30·S31·S32 |

## 결과표

| Pod | 라벨·이미지 | 정책 없음 (0) | pattern (1) | anyPattern (2) | deny latest (3) | deny 값 실수 (4) |
|---|---|---|---|---|---|---|
| `tier-only` | `tier: web`, nginx:1.27 | 생성 | 거부 | 거부 | 생성 | 거부 |
| `with-app` | `app: shop`, nginx:1.27 | 생성 | 생성 | 생성 | 생성 | 거부 |
| `with-team` | `team: infra`, nginx:1.27 | 생성 | 거부 | 생성 | 생성 | 거부 |
| `empty-app` | `app: ""`, nginx:1.27 | 생성 | 거부 | 거부 | 생성 | 거부 |
| `latest` | `app: shop`, nginx:latest | 생성 | 생성 | 생성 | 거부 | 생성 |
| `sidecar` | `app: shop`, nginx:1.27 + nginx:latest | 생성 | 생성 | 생성 | 거부 | 거부 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca15` |
| `01-pods.yaml` | Pod 5개(다중 문서) `tier-only`·`with-app`·`with-team`·`empty-app`·`latest`, 라벨 `lecture.kca/lab: kca15` |
| `02-pod-sidecar.yaml` | Pod `sidecar`, 컨테이너 `web` nginx:1.27 + `proxy` nginx:latest |
| `11-cpol-pattern.yaml` | ClusterPolicy `kca15-require-label`, 규칙 `require-label`, `pattern` `app: "?*"`, Enforce, `background: false` |
| `12-cpol-anypattern.yaml` | 같은 이름·규칙, `anyPattern` `[0]` `app: "?*"`·`[1]` `team: "?*"` |
| `13-cpol-deny.yaml` | ClusterPolicy `kca15-deny-latest`, 규칙 `deny-latest`, `operations: [CREATE, UPDATE]`, key `{{ request.object.spec.containers[].image }}` `AnyIn` `[nginx:latest]` |
| `14-cpol-deny-reversed.yaml` | ClusterPolicy `kca15-deny-reversed`, 규칙 `allow-tag`, 13과 같은 key·`AnyIn`, value `[nginx:1.27]`(허용할 값을 막을 값 자리에) |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-027.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca15`만, 정책 없음 |
| 판정 | `KCA_Q027_FILE=my-q027.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-027.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 최상위 `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 2줄, `metadata.name` = `kca15-app-or-owner`·`kca15-allowed-images`) → reset → 답안 apply(실패면 판정 생략) → 두 정책 webhook 반영 대기 → 문항 검증 명령 5개(`!` 줄은 reject, 종료 코드 포함) + 추가 5개(라벨 없음·`app: ""` 거부, `owner` + busybox:1.36 단독 생성, `redis:7` 이미지 거부, `default` Namespace 미적용) + 정책 라벨·Pod 저장 없음 → `delete -f` → 음성 2개(풀이 파일일 때만, reset 뒤 `AnyNotIn` → `AllNotIn` 사본: `w-mixed` 생성, → `AnyIn` 사본: `w-pair` 거부) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q027_FILE 없음`(실습 판정 전 중단) |
| 실습·과제 차이 | 실습: `app`·`team` anyPattern, 빈 값 없는 Pod 판정 대신 `empty-app`(pattern), deny는 금지 목록 `AnyIn` 한 개. 과제: `app`·`owner` anyPattern, 허용 목록 두 개 `AnyNotIn`, 정책 2개 동시 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 정책 변경 직후 webhook 반영 | 가이드는 `kubectl wait ... && sleep 3` 뒤 제출·막힐 때 재실행, verify는 새 정책 규칙 이름이 보이고 이전 정책 규칙 이름이 사라질 때까지 서버 dry-run 재시도(2초 간격 30회, 요청당 10초), 시간 초과면 FAIL |
| 여러 객체 apply 출력 순서 | kubectl은 성공 줄을 먼저, 오류를 끝에 모아 출력, verify는 Pod별 정규식 |
| deny 거부 메시지 | v1.19.2 `getDenyMessage`: `validation error:` 접두어 없이 정책 message만, 따옴표 없음(L3) |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력(stderr), 가이드 생략, verify 판정 출력에서 제외 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D38 | Validate 1.19 (Patterns·anyPattern·Deny rules 절) |
| D145 | Preconditions 1.19 (Operators 절 `AnyIn`·`AnyNotIn`·`AllNotIn`) |
| D146 | v1.19.2 `pkg/policy/validate/validate.go` (한 규칙 검증 방식 하나) |
| D147 | v1.19.2 `pkg/engine/variables/evaluate.go` (any·all) |
| D148 | v1.19.2 `validate_resource.go` (deny 참이면 fail·message만, anyPattern `rule[idx] failed at path`) |
| D90 | Resource Selection match/exclude 1.19 (`operations`) |
| D61 | Kubernetes API Concepts (Dry-run) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_15_steps.json` (`exp` = 실행 전 예상 출력, Kyverno CLI v1.19.2 판정·v1.19.2 메시지 형식 기준) |
| 출력 수집 | `../_tools/guide_walk.py KCA_15 legacy` → `out/KCA_15-legacy.json`, setup 출력 `out/KCA_15-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_15_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_15`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0~4단계 결과표 30칸 | CLI v1.19.2 판정과 같음 | 일치 | 일치 | D38, D145, `kyverno apply` 0~4단계 |
| 거부 메시지 형식 | pattern `rule X failed at path`, anyPattern `X[0] … X[1]`, deny message만 | 일치 | 일치 | D148 `buildErrorMessage`·`buildAnyPatternErrorMessage`·`getDenyMessage` |
| 과제 명령 5개·heredoc·sed 치환 | 문항 원문과 같음 | 일치(bash 3.2 해석 후 문자 단위) | 일치 | `KCA-D5-027.md` 검증 명령 |
| 답안 사전 검사 | `kind:` 2줄 | 이름·apiVersion 미확인, 다른 정책 apply·delete 위험(치명) | 반영 | 최상위 `apiVersion`·`kind` 각 2줄 + `metadata.name` 2개 = 과제 이름일 때만 진행 |
| reset 삭제 범위 | 소유 클러스터 안 실습 라벨·과제 이름 | 이름만으로 과제 정책 삭제·Namespace 통째 삭제(치명) | 미반영 | 소유 표식 일치 전용 kind 클러스터에서만 실행, 01~14 공통 방식, Namespace 삭제 전 실습 외 리소스 있으면 중단 |
| 과제 채점 범위 | 문항 명령 5개 | 라벨 분기·허용 이미지 단독·목록 밖 이미지·Namespace 범위 미확인 | 반영 | verify 추가 5개(문항 미수정), CLI v1.19.2 판정 확인 |
| settle | 기대 줄 하나 | 정책 공백 시점 오판 가능 | 반영 | 새 규칙 이름 있음 + 이전 규칙 이름 없음 동시 대기, 요청당 10초, 과제는 이미지 정책 반영 대기 |
| 0a rc | 미확인 | `rc_is` 필요 | 반영 | 0a `rc_is -eq` |
| 거부 블록과 규칙 연결 | Pod별 blocked 줄 + 규칙 줄 | 블록 단위 연결 아님 | 부분 반영 | 단계마다 정책 하나만 남겨 규칙 줄이 그 정책 것만 나오게 구성 |
| 가이드 반영 대기 | `sleep 3;` 앞붙임 | 표시 명령에서 제거됨 | 반영 | `kubectl wait ... && sleep 3`로 이동(표시·복사 유지) |
| 과제 예상 출력 머리말 | 없음 | `error when creating "STDIN":` 누락 | 반영 | steps.json 과제 exp 수정 |
| 실습·풀이 유사도 | 다름 | 12번에서 team → owner면 라벨 정책 구조 같음 | 보고 | 이미지 정책(허용 목록 2개 `AnyNotIn`)·두 정책 동시는 실습에 없음, 문항 수정 금지 |
| kubeconfig 덮어쓰기 | 공통 lib | 소유 확인 전 전용 파일 교체 | 미반영 | 전용 경로 `~/.kca-lab/kca15.*`만, 01~14 공통 방식 |
| webhook 실제 출력 | 미확인 | 미확인 | 일치 | L3 2026-12-02: 예상 출력과 같음(deny 따옴표 없음, `STDIN` 머리말, 성공 줄 먼저·오류 끝) |
| 슬라이드 장 매핑 | 덱 data-id S01~S44 · 장별 제목·「실습 NN」·문항 ID 스크립트 대조 일치 | 대기(한도) | - | 덱 `revised/KCA_15` 44장 data-id, notes.md 순서표 |
