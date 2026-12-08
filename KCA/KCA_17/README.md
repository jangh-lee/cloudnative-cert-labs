# KCA 17 실습 Mutate · JSON Patch

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Mutation Rules · JSON Patches |
| 클러스터 | kind `kca17` (재편 전 이름 `kca17-cel`·`kca17-legacy`와 다름) |
| kubeconfig | `~/.kca-lab/kca17.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca17`·topic `mutate`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca17` 하나(라벨 `lecture.kca/lab: kca17`), Pod·ConfigMap·Secret 없음, 정책 없음(과제 KCA-D5-047 시작 조건), default ServiceAccount 생성까지 대기 |
| Pod 제출 | 모두 `kubectl create --dry-run=server`(mutating admission 뒤 객체 출력, 저장 안 함), Pod 이미지 받기 없음 |
| 실제 생성 | 8~13단계 ConfigMap `target`·`trigger`, Secret `target-secret`, ClusterRole `kca17:bg-secrets` |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02 colima·kind v0.33.0·node v1.35.8·Kyverno v1.19.2: setup rc 0 → guide_walk 15단계 → verify pass=134 fail=0 → 패키지 verify pass=101 fail=0(과제 SKIP) → teardown, 로그 `qa/KCA_17_L3_*.log`, 가이드 출력 = L3 실제 출력. L1: `bash -n`(bash 3.2)·YAML·steps.json 파싱·과제 명령 4개 = 문항 원문·CLI v1.19.2 변형 결과·verify 모의 실행·가이드 UI |
| 슬라이드 | 기준 덱 `revised/KCA_17` 56장: S06 (실습 전제), S07 (자료 받기), S08 (setup·env·reset), S10·S13·S15·S17·S18·S22·S25·S27·S30·S32·S33·S34·S36·S38 (실습 02~15), S12·S24·S29·S37 (YAML), S41·S42·S43 (과제), S45 (진단), S54 (정리) |
| 03강과 연결 | 03강 `patchStrategicMerge`로 라벨 추가 → 1단계 같은 방식이 기존 값도 덮는 것 확인 → 2단계 `+()` |
| 범위 제외 | 조건 앵커 `()`의 라벨·필드 조건(4단계 목록 요소만), `<()` 전역 앵커, foreach 22강, autogen 23강, generate 18강, `request.operation`·preconditions 20강 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca17`, 재사용 클러스터의 실습 정책은 유지(처음 상태는 `./reset.sh`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~13단계 자동 실행·판정, reset 후 문항 KCA-D5-047 풀이(또는 `KCA_Q047_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 정책·과제 정책(`kca17-defaults`) → 라벨 ClusterRole·`kca17:bg-secrets` → Namespace 삭제 → 빈 Namespace 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get clusterpolicy`, `create --dry-run=server -f 01~04` | 정책 없음, `has-team team=payments`, `web=IfNotPresent`, `demo=before` | 적용 전 | S10 |
| 1 | `11-cpol-team-merge.yaml` → 01·02 | `no-team team=common`, `has-team team=common` | 적용 후 (0 ↔ 1) | S12·S13 |
| 2 | `12-cpol-team-add.yaml` → 01·02 | `no-team team=common`, `has-team team=payments` | 적용 후 (1 ↔ 2) | S15 |
| 3 | `13-cpol-containers-plain.yaml` → 03 | 생성 실패 `Pod "two-containers" is invalid`, `Invalid value: "*"` | 적용 전 (앵커 없음) | S17 |
| 4 | `14-cpol-containers-anchor.yaml` → 03 | `web=Always`, `log=Always` | 적용 후 (3 ↔ 4) | S18 |
| 5 | `15-cpol-json-slash.yaml` → 04 | 생성 실패(labels 아래 객체) | 적용 전 (`/` 그대로) | S22 |
| 6 | `16-cpol-json-patch.yaml` → 04 | `managed=kyverno demo=after patched=true` | 적용 후 (5 ↔ 6) | S24·S25 |
| 7 | 05 제출 | `mutate.kyverno.svc-fail` 거부, `doc is missing path: /metadata/annotations/demo` | - | S27 |
| 8 | `06`·`07` 생성 | target `synced=` | 적용 전 (정책 없음) | S30 |
| 9 | `17-cpol-sync-target.yaml` | 5초 뒤 target `synced=` | 적용 전 (OnPolicyUpdate false) | S29·S32 |
| 10 | trigger 삭제·다시 생성 | target `synced=true` | 적용 후 (9 ↔ 10) | S33 |
| 11 | target 라벨 제거 → `18-cpol-sync-onupdate.yaml` | target `synced=true` | 적용 후 (9 ↔ 11) | S34 |
| 12 | `08` 생성, `auth can-i`, `19-cpol-sync-secret.yaml` | `no`, 정책 생성 거부 `requires permissions get,update for resource v1/Secret` | 적용 전 (권한 없음) | S36 |
| 13 | `09-clusterrole-bg-secret.yaml` → `19` → trigger 다시 생성 | `yes`, 정책 생성·Ready, Secret `synced=true` | 적용 후 (12 ↔ 13) | S37·S38 |
| 과제 | `exams/items/KCA-D5-047.solution.yaml` (공개 zip 제외) | reset → 정책 구조 → `m-bare` `env=dev owner=platform`, `m-prod` `env=prod owner=platform`, `m-outside` `env= owner=` | - | S41·S42·S43 |

## 결과표

| 대상 | 핵심 필드 | 0 | 1 `team` | 2 `+(team)` | 3 `name: "*"` | 4 `(name): "*"` | 5 `/` | 6 `~1` | 7 |
|---|---|---|---|---|---|---|---|---|---|
| `no-team` | team 없음 | `team=` | `common` | `common` | | | | | |
| `has-team` | `team: payments` | `payments` | `common` | `payments` | | | | | |
| `two-containers` | web·log | `IfNotPresent` 2개 | | | 생성 실패 | `Always` 2개 | | | |
| `json-demo` | `demo: before` | `managed= demo=before patched=` | | | | | 생성 실패 | `kyverno`·`after`·`true` | |
| `no-annot` | demo 없음 | | | | | | | | 생성 거부 |

| 대상 | 8 정책 없음 | 9 OnPolicyUpdate false | 10 trigger 다시 생성 | 11 OnPolicyUpdate true | 12 권한 없음 | 13 권한 추가 |
|---|---|---|---|---|---|---|
| ConfigMap `target` | `synced=` | `synced=` | `synced=true` | 라벨 제거 → `synced=true` | | |
| 정책 `kca17-sync-secret` | | | | | 생성 거부 | 생성 |
| Secret `target-secret` | | | | | `synced=` | `synced=true` |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca17` |
| `01-pod-no-team.yaml` · `02-pod-has-team.yaml` | Pod `no-team`(team 없음) · `has-team`(`team: payments`) |
| `03-pod-two-containers.yaml` | Pod `two-containers`, 컨테이너 `web`·`log`, imagePullPolicy 없음 |
| `04-pod-json-demo.yaml` · `05-pod-no-annot.yaml` | Pod `json-demo`(주석 `demo: before`) · `no-annot`(demo 주석 없음) |
| `06-cm-target.yaml` · `07-cm-trigger.yaml` | ConfigMap `target`(바꿀 대상) · `trigger`(실행 계기) |
| `08-secret-target.yaml` | Secret `target-secret`(실습용 값 `mode: base`) |
| `09-clusterrole-bg-secret.yaml` | ClusterRole `kca17:bg-secrets`, 라벨 `rbac.kyverno.io/aggregate-to-background-controller: "true"`, secrets get·list·watch·update·patch |
| `11-cpol-team-merge.yaml` · `12-cpol-team-add.yaml` | ClusterPolicy `kca17-default-team`, `team: common` · `+(team): common` |
| `13-cpol-containers-plain.yaml` · `14-cpol-containers-anchor.yaml` | ClusterPolicy `kca17-containers`, containers `- name: "*"` · `- (name): "*"` + `imagePullPolicy: Always` |
| `15-cpol-json-slash.yaml` · `16-cpol-json-patch.yaml` | ClusterPolicy `kca17-json-patch`, `add /metadata/labels/kca17.io/patched` · `add managed`·`replace demo`·`add kca17.io~1patched` |
| `17-cpol-sync-target.yaml` · `18-cpol-sync-onupdate.yaml` | ClusterPolicy `kca17-sync-target`, trigger → target ConfigMap, `mutateExistingOnPolicyUpdate` false · true (한 줄만 다름) |
| `19-cpol-sync-secret.yaml` | ClusterPolicy `kca17-sync-secret`, trigger → target Secret |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-047.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca17`만, 정책 없음 |
| 판정 | `KCA_Q047_FILE=my-q047.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-047.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 최상위 `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 1줄, `metadata.name` = `kca17-defaults`) → reset → 답안 apply(실패면 판정 생략) → 문항 검증 명령 4개(`!` 줄은 reject, 2번 명령이 webhook 반영 대기) + 정책 라벨·Pod 저장 없음 → `delete -f` → 음성 2개(풀이 파일일 때만, reset 뒤 `+(environment)` → `environment` 사본: `m-prod` `env=dev`, `namespaces` 줄 삭제 사본: `m-outside` `env=dev`) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q047_FILE 없음`(실습 판정 전 중단) |
| 실습·과제 차이 | 실습: 라벨 `team`의 `+()`, 목록 `(name)`, JSON Patch는 라벨 `kca17.io~1patched`·`replace demo`, 정책마다 규칙 하나. 과제: 라벨 `environment`의 `+()`와 주석 `kca17.io~1owner` `add`를 정책 하나의 규칙 두 개로, 다른 Namespace 미변경 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 정책 적용 직후 mutate webhook 반영 | `kubectl wait`는 Ready로 바로 통과, 가이드는 `&& sleep 3` 뒤 제출·막힐 때 재실행, verify는 종료 0 + 이번 단계 기대 출력 전체가 같을 때까지 2초 간격 30회 재시도(1·2·4·6), 거부 단계는 `Invalid value`·`Error from server` 줄까지 재시도 |
| 실습 외 ClusterPolicy | verify 0단계에서 정책이 보이면 STOP(mutate 결과가 섞임) |
| 3단계 거부 문구 | L3: `The Pod "two-containers" is invalid:` + `* spec.containers[0].name: Invalid value: "*": a lowercase RFC 1123 label ...`·`* spec.containers[0].image: Required value`(이름 `*` 요소가 0번에 붙음), verify는 `is invalid`·`Invalid value: "*"` 판정 |
| 5단계 오류 문구 | L3: `Error from server (InternalError): ... Internal error occurred: json: cannot unmarshal object into Go struct field ObjectMeta.metadata.labels of type string`(Kyverno가 아니라 API 서버가 webhook 패치 적용 뒤 디코딩 실패), verify는 비정상 종료·`metadata.labels`·성공 줄 없음 판정 |
| 7단계 거부 문구 | L3: `admission webhook "mutate.kyverno.svc-fail" denied the request: mutation policy kca17-json-patch error: failed to apply policy kca17-json-patch rules [patch-json-demo: failed to patch resource: replace operation does not apply: doc is missing path: /metadata/annotations/demo: missing value]`, verify는 정책 이름·`doc is missing path` 판정 |
| 9단계 5초 대기 | `mutateExistingOnPolicyUpdate: false`는 정책 생성 자체가 실행 계기가 아님, trigger 요청·주기 재조정(기본 1시간)은 별개라 5초 안에는 붙지 않는 것이 기대값 |
| 재실행 | 13단계는 8단계 trigger가 필요, 12단계만 다시 하려면 reset 뒤 8단계부터 |
| 10·11·13단계 비동기 | background controller가 UpdateRequest로 처리, `kubectl wait --for=jsonpath` 60초 |
| 12단계 거부 문구 | L3 원문 = 소스 형식: `validate-policy.kyverno.svc` ... `path: spec.rules[0].mutate.targets.: auth check fails, additional privileges are required for the service account 'system:serviceaccount:kyverno:kyverno-background-controller': ... requires permissions get,update for resource v1/Secret in namespace kca17`, view 바인딩에 secrets 없음, verify는 전제(실습 ClusterRole·정책 없음, can-i get·update 모두 `no`·종료 1) 확인 뒤 `get,update` 판정 |
| 13단계 ClusterRole 집계 | 컨트롤러 반영 전 can-i `no`, 가이드 `sleep 3`, verify는 `yes`·정책 서버 dry-run 성공까지 재시도 |
| 정책 순서 | 앞 단계 정책은 다음 섹션에서도 남음(1·2단계 `team` 정책이 json-demo에도 적용), 출력은 각 단계 필드만 조회 |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D62 | Mutate 1.19 (Strategic Merge Patch·Add if not present anchor·RFC 6902 JSONPatch·Mutate Existing resources 절) |
| D153 | RFC 6902 JSON Patch (add·replace) |
| D154 | RFC 6901 JSON Pointer (`~1`·`~0`) |
| D155 | v1.19.2 `pkg/engine/mutate/patch/patchJSON6902.go` (EnsurePathExistsOnAdd) |
| D156 | v1.19.2 `pkg/policy/mutate/validate.go` (targets 권한 검사 get·update) |
| D157 | v1.19.2 `pkg/utils/engine/response.go` (처리 오류 + Fail이면 차단) |
| D158 | Kubernetes kubectl patch (strategic merge patch, containers 병합 키 name) |
| D122 | v1.19.2 `spec_types.go` (failurePolicy 기본 Fail) |
| D113 | chart 3.9.2 background-controller `clusterrole.yaml` (aggregationRule, 기본 권한에 secrets 없음) |
| D115 | v1.19.2 `pkg/validation/policy/actions.go` (거부 메시지 `path: spec.rules[n].mutate.<path>.:`) |
| D55 | Configuring Kyverno 1.19 (Customizing Permissions) |
| D98 | Kubernetes Dynamic Admission Control (mutating admission 뒤 검증) |
| D61 | Kubernetes API Concepts (Dry-run) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_17_steps.json` (`exp` = 예상 출력, L3 실제 출력과 같게 갱신) |
| 출력 수집 | `../_tools/guide_walk.py KCA_17 legacy` → `out/KCA_17-legacy.json`, setup 출력 `out/KCA_17-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_17_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_17`) |

## L3 확인 결과

| 단계 | 확인 | 결과 |
|---|---|---|
| 1·2·4·6 | `sleep 3` 뒤 mutate webhook 반영 | guide_walk 첫 제출에서 모두 기대 출력(재시도 없음) |
| 3 | API 서버 거부 원문 | `The Pod "two-containers" is invalid`, `*` 요소 `containers[0]`, name·image 오류 2줄 |
| 5 | 오류 종류 | `InternalError`, `cannot unmarshal object ... metadata.labels of type string` |
| 7 | 거부 형식 | `mutation policy ... error: failed to apply policy ... rules [patch-json-demo: ... doc is missing path ...]` |
| 9 | 정책 생성 직후 재조정 | 5초 뒤 `synced=` 유지 |
| 10·11·13 | background controller 비동기 | 60초 대기 안에 `condition met`, 11단계는 trigger 요청 없이 정책 UPDATE만으로 `synced=true` |
| 12 | 권한 문구 | `requires permissions get,update for resource v1/Secret in namespace kca17`, path `spec.rules[0].mutate.targets.` |
| 13 | 집계 반영 | `&& sleep 3` 뒤 can-i `yes`, 같은 정책 생성·Ready, Secret `synced=true` |
| 과제 | Q1 구조 출력·Q2 대기·음성 2개 | Q1 문항 정답 상태와 같음(`psm={"metadata":{"labels":{"+(environment)":"dev"}}}`, `json=` 줄에 `kca17.io~1owner`), Q2 `env=dev owner=platform`, Q3 `env=prod owner=platform`, Q4 `env= owner=`, 음성 사본 `m-prod`·`m-outside` 모두 `env=dev owner=platform` |
| 출력 차이 | kubectl v1.35 delete 출력 | `configmap "trigger" deleted from kca17 namespace`(steps.json 예상값 갱신) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0~13단계 예상 결과 | CLI v1.19.2 변형 결과·소스 오류 형식 | 동작 일치, 3·5·7·12 원문과 9·10·11·13 비동기는 L3 | 일치 | D62, D153~D158, D113, D115, CLI `apply`(`--target-resource`) |
| settle 조기 통과 | 한 줄 패턴 | 2단계는 반영 전에도 `payments`라 조기 통과, 5단계 `labels`·13단계 `created` 느슨 | 반영 | `settle_eq`(종료 0 + 전체 출력), 5단계 `Error from server` 대기·경고 제외 판정, 13단계 `created (server dry run)` 줄 |
| 12단계 판정 | `(get,)?update`, can-i update만 | 기본 chart는 `get,update`, can-i update `no`는 get 부재 증명 아님 | 반영 | 전제 검사 12x(ClusterRole·정책 없음), can-i get·update 둘 다 `no`·종료 1, 문구 `get,update`·path 판정 |
| 0단계 외부 정책 | 판정만 | 실습 외 정책이 있으면 이후 판정 오염 | 반영 | 0a에서 정책 보이면 STOP |
| 단계 id·목록 비교 | 11a·13a 중복, 목록 그대로 | 추적성, 정렬 비교 | 반영 | `papply` id `p`, `11r`·`13r`, 13e `sort` |
| 음성 사본 | 출력만 | 종료값도 | 반영 | `rc_is -eq` 추가 |
| 가이드 대기 명령 | `sleep N;` 접두 | 빌더가 접두 sleep을 지워 복사 명령에 대기 없음 | 반영 | `&& sleep 5`·`&& sleep 3` 접미 |
| 효과·막힐 때 길이 | 일부 120자 초과 | 0·1·3·5~7·9~13 초과 | 반영 | W6, 14단계 모두 120자 이하(생성 스크립트 검사) |
| 0·8·9단계 문구 | 「기본값만 더해진 그대로」, `AlreadyExists`, 「정책 생성은 계기 아님」 | 범위 과장, apply는 `unchanged`, 범위 좁힘 | 반영 | 「조회한 값」, `unchanged·synced=true`, 「정책 생성 자체」 |
| 12·13 막힐 때·문제 해결 | ClusterRole만 | 다른 바인딩·trigger 필요·바인딩 확인 | 반영 | 문제 해결 표 12·13 행, 재실행 행 |
| RESULT 5→6·11·13 | `~1`만 | add·replace 추가, 11 라벨 제거 뒤, 13 세 단계 필요 | 반영 | 결과 비교 표 문구 |
| 실습 YAML과 풀이 | 다름 | 같거나 합쳐 풀이가 되는 경우 없음 | 일치 | 실습 `team`·`(name)`·라벨 `~1`·`replace demo`, 풀이 `environment`·주석 `~1owner` `add`·규칙 2개 |
| 과제 명령 4개 | 문항 원문과 같음 | 4/4 일치 | 일치 | `KCA-D5-047.md` 검증 명령 |
| 문항 시작 상태 | reset 전제 | 실습 13단계 직후면 정책 잔존, 「최대 60초」는 30회 + 요청 시간 | 부분 반영 | 가이드 과제 첫 명령 `./reset.sh`, 문항 수정 금지(차이 보고) |
| 과제 구조 검사 범위 | 문항 명령 그대로 | `match.any[0]`·일부 문자열만 | 미반영 | 문항 수정 금지, 판정 = 문항 정답 상태 |
| 빌더 검증 표시 | 수집 JSON 있으면 「실행 확인」 | 존재만으로 표시 | 미반영 | 공용 패턴(KCA_16 동일), L3 때 verify fail 0 로그와 함께 사용 |
| 슬라이드 장 매핑 | 덱 data-id S01~S56 · 장별 제목·「실습 NN」·문항 ID 스크립트 대조, 실습 단계 15·준비 4·정리 1·문항 7 일치 | steps.json·README·guide 장 번호, guide pass 134·101 = L3 로그, 문항 slide 7개 일치 | 일치 | 덱 `revised/KCA_17` 56장 data-id, notes.md 순서표, `qa/KCA_17_L3_verify*.log` |
| NDA 금지 문구 | 0 | 0 | 일치 | publish_check |
