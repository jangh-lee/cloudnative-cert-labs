# KCA 16 실습 와일드카드 · 앵커

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Validation Rules |
| 클러스터 | kind `kca16` |
| kubeconfig | `~/.kca-lab/kca16.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca16`·topic `anchors`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca16` 하나(라벨 `lecture.kca/lab: kca16`), Pod 없음, 정책 없음(과제 KCA-D5-038 시작 조건), default ServiceAccount 생성까지 대기 |
| Pod 제출 | 모두 `kubectl apply --dry-run=server`(admission 통과, 저장 안 함), Pod 이미지 받기 없음 |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02 재실행(r2, colima·kind v0.33.0: setup → guide_walk → verify(풀이) pass 241 fail 0 → `KCA_Q038_FILE` 풀이 지정 pass 230 fail 0 → 패키지 verify pass 192 fail 0(과제 SKIP) → teardown, 로그 `qa/KCA_16_L3_r2_*.log`, 1차 `qa/KCA_16_L3_*.log`, 가이드 출력 = 실행 출력 = 사전 예상 출력 15단계 전부 일치), L1(`bash -n`(bash 3.2)·YAML 파싱·과제 명령 6개 = 문항 원문·Kyverno CLI v1.19.2 판정·가이드 UI) |
| 판정 보강 | 2026-12-02 Codex 후속: 과제 판정·음성 확인 뒤 답안 정책을 다시 적용해 남김(`Q038r`, verify 다음에 문항 검증 명령을 이어서 실행해도 `kubectl wait` 대상 있음). L3 재실행(r2) pass=241 fail=0 / 학습자 답안 230 / 과제 SKIP 192(모의 실행 값과 같음) |
| 슬라이드 | 기준 덱 `revised/KCA_16` 51장: S05 (실습 전제), S06·S07 (자료 받기·준비), S09·S12·S13·S16·S19·S21·S22·S24·S25·S27·S28·S30·S32·S34 (실습 02~15), S18·S31 (YAML), S35 (결과표), S36·S37·S38 (과제), S39 (진단), S49 (정리) |
| 15강과 연결 | 15강 `pattern` `app: "?*"`를 2단계에서 `"*"`와 비교 |
| 범위 제외 | `+()` 추가 앵커 동작 17강(13단계는 validate에서 거부만), 조건 앵커 중첩(`(spec)`·`(volumes)`·`(hostPath)`) 문서 예시(v1.19.2 CLI 판정이 문서 설명과 다름), `request.operation` 20강, foreach 21강 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca16`, 재사용 클러스터의 실습 정책은 유지(처음 상태는 `./reset.sh`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~13단계 자동 실행·판정, reset 후 문항 KCA-D5-038 풀이(또는 `KCA_Q038_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 정책·과제 정책(`kca16-host-guard`)·미리보기 정책(`kca16-plus`) 삭제 → Namespace 삭제 → 빈 Namespace 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get clusterpolicy`, `apply --dry-run=server -f 01~12` | 정책 없음, 12개 모두 `created (server dry run)` | 적용 전 | S09 |
| 1 | `21-cpol-star.yaml` → 01·02·03 | `app-missing` 거부 `path /metadata/labels/`, `app-empty`·`app-valid` 생성 | 적용 후 (0 ↔ 1) | S12 |
| 2 | `22-cpol-qstar.yaml` → 01·02·03 | `app-missing`·`app-empty` 거부 `path /metadata/labels/app/` | 적용 후 (1 ↔ 2) | S13 |
| 3 | `23-cpol-tier-plain.yaml` → 04·05 | 둘 다 거부 `path /metadata/labels/owner/` | 적용 전 (앵커 없음) | S16 |
| 4 | `24-cpol-conditional.yaml` → 04·05 | `backend-noowner` 생성(규칙 건너뜀), `frontend-noowner` 거부 | 적용 후 (3 ↔ 4) | S18·S19 |
| 5 | `25-cpol-hostpid-plain.yaml` → 03·06 | 둘 다 거부 `path /spec/hostPID/` | 적용 전 (앵커 없음) | S21 |
| 6 | `26-cpol-equality.yaml` → 03·06 | `app-valid` 생성, `hostpid` 거부 | 적용 후 (5 ↔ 6) | S22 |
| 7 | `27-cpol-containers-plain.yaml` → 03·07·08 | `nginx-mixed`·`only-busybox` 거부 `path /spec/containers/0/image/` | 적용 전 (앵커 없음) | S24 |
| 8 | `28-cpol-existence.yaml` → 03·07·08 | `nginx-mixed` 생성, `only-busybox` 거부 `path /spec/containers/` | 적용 후 (7 ↔ 8) | S25 |
| 9 | `29-cpol-debug-value.yaml` → 03·09·10 | `debug-on`만 거부 `path /metadata/labels/debug/` | 적용 전 (값 부정 `!`) | S27 |
| 10 | `30-cpol-negation.yaml` → 03·09·10 | `debug-on`·`debug-off` 거부 | 적용 후 (9 ↔ 10) | S28 |
| 11 | `31-cpol-image-plain.yaml` → 03·11·12 | `app-valid` 거부 `/spec/containers/0/image/`, `reg-nosecret` 거부 `/spec/imagePullSecrets/`, `reg-secret` 생성 | 적용 전 (앵커 없음) | S30 |
| 12 | `32-cpol-global.yaml` → 03·11·12 | `app-valid` 생성(규칙 전체 건너뜀), `reg-nosecret`만 거부 | 적용 후 (11 ↔ 12) | S31·S32 |
| 13 | `33-cpol-plus.yaml` | 정책 생성 거부 `unsupported anchor +(hostPID)`, 남은 정책 `kca16-check` | - | S34 |
| 과제 | `exams/items/KCA-D5-038.solution.yaml` (공개 zip 제외) | reset → 정책 구조 → `g-hostnet`·`g-hostpath` 거부, `g-plain`·`g-emptydir`·`g-outside` 생성 | - | S36·S37·S38 |

## 결과표

| Pod | 핵심 필드 | 0 | 1 `*` | 2 `?*` | 3 | 4 `()` | 5 | 6 `=()` | 7 | 8 `^()` | 9 `!` | 10 `X()` | 11 | 12 `<()` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `app-missing` | app 없음 | 생성 | 거부 | 거부 | | | | | | | | | | |
| `app-empty` | `app: ""` | 생성 | 생성 | 거부 | | | | | | | | | | |
| `app-valid` | `app: billing`, nginx | 생성 | 생성 | 생성 | | | 거부 | 생성 | 생성 | 생성 | 생성 | 생성 | 거부 | 생성 |
| `frontend-noowner` | `tier: frontend` | 생성 | | | 거부 | 거부 | | | | | | | | |
| `backend-noowner` | `tier: backend` | 생성 | | | 거부 | 생성 | | | | | | | | |
| `hostpid` | `hostPID: true` | 생성 | | | | | 거부 | 거부 | | | | | | |
| `nginx-mixed` | busybox + nginx | 생성 | | | | | | | 거부 | 생성 | | | | |
| `only-busybox` | busybox | 생성 | | | | | | | 거부 | 거부 | | | | |
| `debug-on` | `debug: "true"` | 생성 | | | | | | | | | 거부 | 거부 | | |
| `debug-off` | `debug: "false"` | 생성 | | | | | | | | | 생성 | 거부 | | |
| `reg-nosecret` | 사내 이미지, secret 없음 | 생성 | | | | | | | | | | | 거부 | 거부 |
| `reg-secret` | 사내 이미지 + `kca16-pull` | 생성 | | | | | | | | | | | 생성 | 생성 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca16` |
| `01`~`12-pod-*.yaml` | Pod 12개(파일당 1개), 라벨 `lecture.kca/lab: kca16`, 위 결과표 핵심 필드 |
| `21`~`32-cpol-*.yaml` | ClusterPolicy `kca16-check` 하나를 단계마다 교체, 규칙 `check`, Namespace `kca16` Pod, Enforce, `background: false`, 파일마다 다른 message |
| `21-cpol-star.yaml` · `22-cpol-qstar.yaml` | `app: "*"` · `app: "?*"` |
| `23-cpol-tier-plain.yaml` · `24-cpol-conditional.yaml` | `tier: frontend` + `owner: "?*"` · `(tier): frontend` + `owner: "?*"` |
| `25-cpol-hostpid-plain.yaml` · `26-cpol-equality.yaml` | `spec.hostPID: false` · `spec.=(hostPID): false` |
| `27-cpol-containers-plain.yaml` · `28-cpol-existence.yaml` | `containers: [- image: "nginx:*"]` · `^(containers): [- image: "nginx:*"]` |
| `29-cpol-debug-value.yaml` · `30-cpol-negation.yaml` | `labels.=(debug): "!true"` · `labels.X(debug): "null"` |
| `31-cpol-image-plain.yaml` · `32-cpol-global.yaml` | `containers: [- name: "*", image: "registry.example.com/*"]` + `imagePullSecrets: [- name: kca16-pull]` · 같은 구조 `<(image)` |
| `33-cpol-plus.yaml` | ClusterPolicy `kca16-plus`, validate `spec.+(hostPID): false`(생성 거부 확인용) |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-038.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca16`만, 정책 없음 |
| 판정 | `KCA_Q038_FILE=my-q038.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-038.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 최상위 `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 1줄, `metadata.name` = `kca16-host-guard`) → reset → 답안 apply(실패면 판정 생략) → 문항 검증 명령 6개(`!` 줄은 reject, 종료 코드 포함, 2번 명령이 webhook 반영 대기) + 추가 2개(hostPath만 있는 Pod 거부, `hostNetwork: false` Pod 생성) + 정책 라벨·Pod 저장 없음 → `delete -f` → 음성 2개(풀이 파일일 때만, reset 뒤 `=(hostNetwork)` → `hostNetwork` 사본: `g-plain` 거부, `=(volumes)` → `^(volumes)` 사본: `g-hostpath` 생성) → 답안 정책 다시 적용·Ready(끝 상태, 정리는 `./reset.sh`) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q038_FILE 없음`(실습 판정 전 중단) |
| 실습·과제 차이 | 실습: 동등 앵커는 `hostPID`, 부정 앵커는 라벨 `X(debug)`, 목록은 `containers`의 `^()`, 앵커마다 정책 하나. 과제: `hostNetwork` 동등 + `=(volumes)` 목록 요소 안 `X(hostPath)`, 두 앵커를 정책 하나에, ServiceAccount projected 볼륨 고려 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 같은 이름 정책 교체 직후 webhook 반영 | `kubectl wait`는 이전 버전 Ready로 바로 통과, 가이드는 `&& sleep 3` 뒤 제출(L3 12회 교체 모두 첫 제출에 반영)·막힐 때 재실행, verify는 이번 단계 message가 보일 때까지 서버 dry-run 재시도(2초 간격 30회, 요청당 10초), 규칙 줄 message가 모두 이번 단계 것인지 확인 |
| 거부 path | 앵커 키를 먼저, 나머지 키는 정렬 순서로 검사해 첫 실패 위치만 표시(3단계 `backend-noowner`도 `owner` 위치), CLI v1.19.2·L3 웹훅 출력 같음, verify는 거부 Pod마다 자기 블록 안의 규칙 줄 1개(message·path)와 전체 규칙 줄 수 = 거부 Pod 수 판정 |
| 13단계 거부 메시지 | L3: `admission webhook "validate-policy.kyverno.svc" denied the request: path: spec.rules[0].validate.pattern.//spec/+(hostPID).: unsupported anchor +(hostPID)`(verify는 `denied the request`·`unsupported anchor +(hostPID)` 판정) |
| reset 직후 Pod 제출 | default ServiceAccount 생성 전이면 `serviceaccount "default" not found`, reset·setup이 생성까지 대기(2초 간격 15회, 요청당 5초) |
| 11·12단계 `imagePullSecrets` | 패턴은 Secret 이름 참조 `kca16-pull`만 검사(Secret 없어도 됨), 전제: Namespace `kca16`의 default ServiceAccount에 `imagePullSecrets` 없음(L3 확인)(있으면 ServiceAccount admission이 Pod에 복사해 `reg-nosecret` 결과가 바뀜) |
| 서버 dry-run Pod의 projected 볼륨 | ServiceAccount admission이 `kube-api-access-*` 볼륨 추가, 실습 단계 패턴은 volumes를 보지 않음, 과제만 영향(문항이 `automountServiceAccountToken: false`·`emptyDir`로 처리) |
| 여러 객체 apply 출력 순서 | kubectl은 성공 줄을 먼저, 오류를 끝에 모아 출력, verify는 Pod별 정규식 |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D38 | Validate 1.19 (Patterns·Wildcards·Anchors 절) |
| D149 | v1.19.2 `pkg/engine/anchor/handlers.go` (앵커 5종 처리) |
| D150 | v1.19.2 `pkg/engine/validate/validate.go` (조건·전역 skip, 키 정렬, 목록 모든 요소) |
| D151 | v1.19.2 `pkg/policy/common/validate_pattern.go` (`unsupported anchor`) |
| D152 | Kubernetes Managing Service Accounts (projected 볼륨) |
| D61 | Kubernetes API Concepts (Dry-run) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_16_steps.json` (`exp` = 실행 전 예상 출력, Kyverno CLI v1.19.2 판정 기준, L3 실행 출력과 같음) |
| 출력 수집 | `../_tools/guide_walk.py KCA_16 legacy` → `out/KCA_16-legacy.json`, setup 출력 `out/KCA_16-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_16_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_16`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 1~12단계 결과·거부 path | CLI v1.19.2 판정 = 결과표 | Pod 32건 CLI 재현 일치 | 일치 | D149, D150, `kyverno apply` |
| 서버 dry-run 차이 | projected 볼륨·`hostPID` 생략은 실습 단계 판정 영향 없음 | 같음, default ServiceAccount `imagePullSecrets` 전제 필요 | 반영 | 알려진 문제 `imagePullSecrets` 행 |
| 13단계 `+(hostPID)` | 정책 생성 거부 | `pkg/policy/validate` 허용 앵커 5종 → `unsupported anchor` | 일치 | D151, CLI, L3 webhook 출력 |
| pstep 판정 | 전체 출력의 path·규칙 줄 수 | 거부 Pod와 path 연결 안 됨 | 반영 | Pod별 블록 안 정책 이름·규칙 줄 1개(message·path), 경로를 맞바꾼 모의 변형 FAIL 2 확인 |
| `grep -q` + `pipefail` | `printf` 파이프 | SIGPIPE 오판 가능 | 반영 | here-string 입력 |
| default ServiceAccount 대기 | 요청 제한 없음 | 제한 필요 | 반영 | `--request-timeout=5s`, 15회 |
| 과제 명령 6개·음성 2개 | 문항 원문과 같음 | 6/6 일치, sed가 한 줄만 바꿈 | 일치 | `KCA-D5-038.md` 검증 명령 |
| 과제 거부 블록 연결·답안 문서 수 | 단건 제출이라 출력 = 블록 하나 | 블록 연결·문서 수 미확인 | 부분 반영 | 단건 제출 유지, 최상위 `apiVersion`·`kind` 각 1줄·이름 검사, 문항 수정 금지 |
| 실습 YAML과 풀이 | 다름 | 같거나 합쳐 풀이가 되는 사례 없음 | 일치 | 실습 `=(hostPID)`·`X(debug)`·`^(containers)`, 풀이 `=(hostNetwork)`·`=(volumes)` 안 `X(hostPath)` |
| 효과 문장·안내 | 3·7단계, setup, 13단계 막힐 때 | 3단계 첫 실패 위치, 7단계 범위, 재사용 시 reset, 정책 webhook 원인 누락 | 반영 | steps.json·가이드 빌더 문구 수정 |
| 거부 path 설명 | 키 정렬 | 앵커 키 먼저, 나머지 정렬 | 반영 | 알려진 문제 거부 path 행 |
| 슬라이드 장 매핑 | 덱 data-id S01~S51 · 장별 제목·「실습 NN」·파일명·문항 ID 스크립트 대조 31장 일치 | 대기(한도) | - | 덱 `revised/KCA_16` 51장 data-id, notes.md 순서표 |
| 일괄 교차검증 · 과제 실행 순서 | 통과 | verify가 끝에 과제 정책을 지워 이어서 실행한 S37 `kubectl wait` 실패 | 일치(Codex) → 반영 | verify 끝에 답안 정책 재적용(`Q038r`), 덱 S36~S38 순서 정정은 덱 담당 |
