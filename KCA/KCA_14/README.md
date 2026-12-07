# KCA 14 실습 Policy Reports

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D6 Policy Management · Policy Reports |
| 클러스터 | kind `kca14` |
| kubeconfig | `~/.kca-lab/kca14.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca14`·topic `policy-reports`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca14` 하나(라벨 `lecture.kca/lab: kca14`, `owner`·`env` 라벨 없음), 다른 Namespace에는 실습 라벨 없음(과제 KCA-D6-007 시작 조건) |
| 기존 Pod | `old-nolabel`(라벨 없음)·`sys-agent`(`tier: system`만), 정책 없을 때 생성·Running 대기, 실습 라벨 대신 주석 `lecture.kca/lab: kca14`(과제 조건 「라벨 없음」) → reset은 이름 + 주석으로 허용, 과제 Pod `new-team`은 이름으로 허용 |
| Kyverno 중단 | 4단계에서 `kyverno-reports-controller` replicas 0 → 5단계 1, reset·setup·verify 종료 시 1개로 복구 |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02 macOS arm64·colima(setup → guide_walk → verify pass 125 fail 0 → 패키지 verify → teardown, `qa/KCA_14_L3_*.log`), 가이드 출력 = L3 실제 출력(`_tools/out/KCA_14-legacy.json`), L1(`bash -n`(bash 3.2)·YAML·steps.json 파싱·과제 명령 6개 = 문항 원문·가이드 UI) |
| 슬라이드 | 기준 덱 `revised/KCA_14` 46장: S06 (실습 전제), S07·S08 (자료 받기·준비), S10·S13·S14·S16·S19·S20·S22·S23·S24·S26·S28·S29 (실습 02~13), S12·S18 (YAML), S32·S33·S34 (실습 14~16 과제), S44 (정리) |
| 02·12강과 연결 | 02강 `kubectl get polr` 1줄, 12강 background 결과를 1단계 PolicyReport 구조로 다시 보기, 7단계 Enforce·background 표(12강) |
| 13강과 연결 | 13강 2·4단계 admission controller 중단과 같은 방식으로 4단계 reports controller 중단 |
| 범위 제외 | 메트릭 30강, PolicyException(skip 다른 경우), 앵커 skip 16강, `--allowedResults`·`--backgroundScanInterval` 변경 07강 방식(values), OpenReports(`openreports.io`, 알파) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → reports controller 1개 확인 → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca14`·기존 Pod `old-nolabel`·`sys-agent`(정책 없이 생성, Running 대기), 재사용 클러스터의 실습 정책·Pod는 유지(처음 상태는 `./reset.sh`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~7단계 자동 실행·판정, reset 후 문항 KCA-D6-007 풀이(또는 `KCA_Q007_FILE`) 판정, 끝날 때 reports controller 1개 복구(실패 시 비정상 종료) |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → reports controller 1개 복구 → 라벨 정책·과제 정책(`kca14-report-check`) 삭제 → Namespace `kca14` 삭제(안의 리포트·Namespace의 ClusterPolicyReport 함께 삭제) → Namespace·기존 Pod 2개 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get pods --show-labels`, `get clusterpolicy`, `get polr`, `api-resources` 두 그룹 | `old-nolabel` `<none>`·`sys-agent` `tier=system`, 정책·리포트 없음, `policyreports`·`ephemeralreports` NAMESPACED `true`, `cluster*` `false` | - | S10 |
| 1 | `11-cpol-app.yaml` → `get polr` → Pod UID·리포트 상세 | Pod 2개 행 FAIL 1, 리포트 이름 = Pod UID, `scope=Pod/old-nolabel`, `kca14-app need-app fail` | - | S12·S13·S14 |
| 2 | `12-cpol-ns-env.yaml` → `get cpolr` → polr scope.kind | `Namespace kca14` FAIL 1(cpolr), polr 대상 `Pod`만 | - | S16 |
| 3 | `13-cpol-mix.yaml`·`14-cpol-soft.yaml` → `03-pod-probe.yaml` → 결과·요약 칸·메시지 | `pass`·`skip`·`error`·`fail`·`warn` 5줄, `probe` 행 1 1 1 1 1, `preconditions not met`·`variable substitution failed` | - | S18·S19·S20 |
| 4 | reports controller 0개 → `04-pod-late.yaml` → `get ephr -l audit.kyverno.io/source=admission` → owner·polr | `pod/late created`, SOURCE `admission` OWNER `late` 0 2 1 1 1, `ownerReferences=[]`, `late PolicyReport: 0개` | 적용 전 | S22·S23 |
| 5 | reports controller 1개 → `late` 결과 → ephr | `late` 5줄(`kca14-app need-app fail` 포함), `No resources found` | 적용 후 (4 ↔ 5) | S24 |
| 6 | `delete pod late` → `get polr` | `late` 행 없음, `old-nolabel` 0 2 1 1 1·`sys-agent` 1 2 0 1 1·`probe` 1 1 1 1 1 | - | S26 |
| 7 | `15-cpol-app-enforce.yaml` → `04-pod-late.yaml` → polr 대상 → `old-nolabel` 결과 | `late` 거부(`need-app`), 대상 `old-nolabel`·`probe`·`sys-agent`, `kca14-app need-app fail` 유지 | - | S28·S29 |
| 과제 | `exams/items/KCA-D6-007.solution.yaml` (공개 zip 제외) | 답안 구조 확인 → reset → 답안 apply → `new-team` 생성 → 문항 검증 명령 6개 + 정책 라벨·UID·라벨 보존·polr에 Namespace 없음 → 정리 → 음성 1개(풀이일 때만, reset 뒤 preconditions → exclude 사본: `sys-agent` 결과 없음) | - | S32·S33·S34 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca14`, 라벨 `lecture.kca/lab: kca14`만 |
| `01-pod-old-nolabel.yaml` | Pod `old-nolabel`, 라벨 없음(주석 `lecture.kca/lab: kca14`), setup·reset이 정책 없이 생성 |
| `02-pod-sys-agent.yaml` | Pod `sys-agent`, 라벨 `tier: system`만(주석 `lecture.kca/lab: kca14`), setup·reset이 정책 없이 생성 |
| `03-pod-probe.yaml` | Pod `probe`, `app: web`(`version`·`tier`·`appname` 주석 없음) |
| `04-pod-late.yaml` | Pod `late`, `app` 라벨 없음 |
| `11-cpol-app.yaml` | ClusterPolicy `kca14-app`, 규칙 `need-app`, `kca14` Pod `app: "?*"`, Audit, `background: true` |
| `12-cpol-ns-env.yaml` | ClusterPolicy `kca14-ns-env`, 규칙 `need-env`, Namespace 이름 `kca14`에 `env: "?*"`, Audit |
| `13-cpol-mix.yaml` | ClusterPolicy `kca14-mix`, 규칙 `has-version`(fail), `app-annot`(pattern 안 `{{ request.object.metadata.annotations.appname }}` → error), `api-only`(preconditions `any` `AnyIn [api]` → skip), Audit |
| `14-cpol-soft.yaml` | ClusterPolicy `kca14-soft`, 주석 `policies.kyverno.io/scored: "false"`, 규칙 `has-tier`, 위반 → warn |
| `15-cpol-app-enforce.yaml` | 11과 같고 `failureAction: Enforce` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D6-007.md` |
| 시작 상태 | `./reset.sh`: 정책 없음, Namespace `kca14`, Pod `old-nolabel`·`sys-agent` Running, reports controller 1개 |
| 판정 | `KCA_Q007_FILE=my-q007.yaml ./verify.sh`, 경로는 호출 위치 기준(없으면 실습 폴더 기준) 또는 절대 경로, 기본값 `../../exams/items/KCA-D6-007.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 문서 1개 = ClusterPolicy `kca14-report-check`, `exclude` 없음) → reset·UID 기록(`old-nolabel`·`sys-agent`·Namespace) → 답안 apply(실패면 판정 생략) → `new-team` 생성 → 문항 검증 명령 6개(`!` 줄은 reject) → 정책 라벨·UID·라벨 보존·polr 대상에 `kca14` 없음 → `new-team`·정책 이름으로 삭제 → 음성(풀이 파일일 때만, reset 뒤 새로 적용) |
| 실습과 과제 차이 | 실습: 정책 파일 5개(정책 이름 4개, 11·15는 같은 `kca14-app`), Pod `app`·`version`·`tier`, Namespace는 이름 `kca14`·`env`, preconditions `any`·`AnyIn`; 과제: 정책 1개 규칙 2개, Pod `team`, Namespace는 라벨 선택자·`owner`, preconditions로 `tier: system` 제외 |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | reset 전 `STOP: KCA_Q007_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| reports controller 0개로 종료 | 새 결과가 EphemeralReport에만 쌓이고 PolicyReport가 갱신되지 않음, `./reset.sh`·`./setup.sh`가 1개로 복구, helm upgrade는 replicas를 되돌리지 않음(chart 기본값 비어 있음) |
| EphemeralReport 관찰 | 병합 뒤 바로 지워져 reports controller가 실행 중이면 보기 어려움, 4단계는 중단 상태에서 `audit.kyverno.io/source=admission`만 조회 |
| 리포트 생성 지연 | 가이드·verify 모두 결과 줄까지 재시도(2초 간격 60회) |
| 리포트 행 순서 | 리포트 이름(UID) 순이라 실행마다 다름, verify는 행별 정규식 |
| 정책 수정 뒤 이전 결과 | 병합은 기존 PolicyReport 행도 입력으로 쓰고 정책·규칙이 남아 있으면 그 행을 유지(`aggregate/utils.go`), 규칙을 exclude로 바꿔도 이전 skip 행이 남을 수 있어 verify 음성 확인은 reset 뒤 새로 적용 |
| error·skip 메시지 | L3 출력 `variable substitution failed: failed to resolve request.object.metadata.annotations.appname at path /metadata/labels/app: JMESPath query failed: Unknown key "appname" in path`, `preconditions not met`, verify는 앞부분만 판정 |
| warn | v1.19.2는 정책 주석 `policies.kyverno.io/scored: "false"`이면 리포트 단계에서 fail → warn(`results.go`), 거부 여부는 failureAction 그대로 |
| `properties.process` | ClusterPolicy는 `background: true`면 admission 결과도 `background scan`으로 기록(`selectProcess`), 가이드에서 결과 출처 판단에 쓰지 않음 |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력(stderr, 정책 조회마다), 가이드 생략, verify 줄 비교에서 제외 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D70 | Reports 1.19 (Namespaced·cluster 범위, 결과 5종 표, skip 경우, Report internals, Background Scans 표) |
| D145 | Preconditions 1.19 (거짓이면 skip, exclude와 차이, `\|\| ''` 기본값) |
| D141 | v1.19.2 `pkg/utils/report/results.go` (결과 변환, `scored` false → warn, 요약 계산) |
| D142 | v1.19.2 `pkg/utils/report/new.go` (EphemeralReport 출처 라벨 `admission`·`background-scan`, namespace 빈 값 → ClusterPolicyReport) |
| D143 | v1.19.2 `pkg/controllers/report/aggregate/controller.go` (adopt, 병합 뒤 EphemeralReport 삭제) |
| D144 | v1.19.2 `pkg/webhooks/resource/validation/validation.go` (`createReports`, Audit 정책 admission 결과) |
| D98 | Kubernetes Dynamic Admission Control |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_14_steps.json` (`exp` = 실행 전 예상 출력) |
| 출력 수집 | `../_tools/guide_walk.py KCA_14 legacy` → `out/KCA_14-legacy.json`, setup 출력 `out/KCA_14-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_14_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_14`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0·1·2단계 범위 | polr·ephr Namespace, cpolr·cephr 클러스터, Namespace 결과 → cpolr | 동일 | 일치 | chart 3.9.2 CRD, D142 `new.go`, D143 이름 = 대상 UID |
| 3단계 결과 5종 | pass·skip·error·fail·warn, 요약 1 1 1 1 1 | 동일, skip 메시지 뒤 문구 없음 | 반영 | D141 `results.go` 220행(scored false → warn), `validate_resource.go` 129~150행, 예상 출력 `preconditions not met`만 |
| 4단계 EphemeralReport | admission·owner 없음·0 2 1 1 1 | 일치, 다른 admission 리포트와 구분 필요 | 반영 | verify `late admission 0 2 1 1 1 owner=[]` 한 줄 판정, 가이드 대상 이름 출력 |
| 5·6단계 병합·삭제 | 병합 뒤 EphemeralReport 삭제, Pod 삭제 → 리포트 GC | 일치, 5줄 전체 대기 | 반영 | D143 762~918행, 가이드·verify 5줄 대기 |
| 7단계 Enforce | 거부, late 행 없음, old-nolabel fail | 일치, dry-run 거부 미확인 시 실제 요청 중단 권장 | 반영 | 거부 확인 뒤에만 실제 요청, `late` 부재 확인 |
| 과제 음성 확인 | 같은 정책을 exclude로 수정 → skip 사라짐 | 기존 skip 행이 병합으로 남아 FAIL(치명) | 반영 | `aggregate/utils.go` 102~110행, reset 뒤 사본 새로 적용, old-nolabel fail 생긴 뒤 sys-agent 결과 없음 판정 |
| settle 시간 초과 | 경고 후 계속 | 실패로 처리 권장 | 반영 | settle 계열 시간 초과면 1 반환, 7단계·음성 확인에서 사용 |
| 답안 파일 | 경로 고정 | 실습 폴더 기준 대체 미동작, 다른 객체 apply·delete 위험 | 반영 | 호출 위치 → 실습 폴더 순 해석, reset 전 문서 1개·이름·exclude 금지 확인, 정리는 정책 이름으로 |
| 라벨 없는 기존 Pod | 이름으로 reset 허용 | 같은 이름 다른 Pod도 허용 위험 | 반영 | 기존 Pod 2개에 주석 `lecture.kca/lab: kca14`, 이름 + 주석 일치만 허용, `new-team`은 이름 |
| 기존 리소스 보존 | UID | 제자리 수정 놓침 | 부분 반영 | UID + 라벨 비교 추가, 스펙 비교는 미반영(Pod 스펙은 대부분 변경 불가) |
| 실습·과제 유사도 | 이름·라벨·연산자 다름 | 허용 수준 | 일치 | 실습: 이름 매치·`env`·`app`·`any`/`AnyIn`, 과제: 라벨 선택자·`owner`·`team`·`tier` 제외 |
| INT·TERM 중단 | EXIT trap 복구 | 명시 권장 | 미반영 | bash는 신호 종료 때도 EXIT trap 실행, 01~13 verify와 같은 구조 |
| 문항 KCA-D6-007 | 수정 안 함 | 재사용 클러스터 setup은 정책 유지, `new-team`을 Ready 대기 전 생성, `!` 줄은 명령이 강제 안 함 | 보고 | verify는 reset으로 시작, Ready 대기 결과와 무관하게 background 스캔이 pass 기록, `!` 줄은 reject 판정 |
| 슬라이드 장 매핑 | 덱 data-id S01~S46 · 장별 제목·「n단계」·문항 ID 스크립트 대조 일치 | 대기(한도) | - | 덱 `revised/KCA_14` 46장 data-id, notes.md 순서표 |
