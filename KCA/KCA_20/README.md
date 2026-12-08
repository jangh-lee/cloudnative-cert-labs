# KCA 20 실습 Preconditions · request 변수

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Preconditions · Variables |
| 클러스터 | kind `kca20` |
| kubeconfig | `~/.kca-lab/kca20.kubeconfig` (`KCA_LAB_HOME`로 변경), 사용자 kind 기본 관리자(username `kubernetes-admin`) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca20`·topic `preconditions`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca20` 하나(라벨 `lecture.kca/lab: kca20`), Pod·ServiceAccount deployer 없음, 정책 없음(과제 KCA-D5-077 시작 조건), default ServiceAccount 생성까지 대기 |
| Pod 제출 | 0~6·8·9·11단계 새 Pod는 `--dry-run=server`(저장 안 함), 10·11단계 라벨 수정도 `--dry-run=server` |
| 실제 생성 | 7단계 Pod `ops`(`schedulingGates`로 Pending, 이미지 받기 없음), 11단계 ServiceAccount `deployer`·Role `pods`·RoleBinding `deployer-pods`, 과제 Pod `web`·`noteam`·`emptyteam`(nginx:1.27 이미지 받기) |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 재실행(r2) 2026-12-02(macOS arm64, Colima): setup → guide_walk(가이드 명령 출력 = 예상 출력 전부 일치, 과제 명령 7개 포함) → verify(풀이) pass=272 fail=0(음성 3개 포함) → `KCA_Q077_FILE` 풀이 지정 pass=251 fail=0 → 학습자 패키지 verify pass=200 fail=0(과제 SKIP) → teardown, 로그 `qa/KCA_20_L3_r2_*.log`, 가이드 출력은 실제 출력(「예상 출력」 0곳). 1차 L3 verify 238, 로그 `qa/KCA_20_L3_*.log` |
| 판정 보강 | 2026-12-02 Codex 후속·문항 077 개정: 0단계 이전 정책 잔존 대기, 7단계 삭제 반영(ops 서버 dry-run 생성) 뒤 실제 생성·`SchedulingGated` 기록 대기, 9단계 대기는 ops UPDATE 거부 + 새 Pod 5개 생성 둘 다, 답안 사전 확인은 `kubectl apply --dry-run=client -o name` 객체 목록, 정책 구조(규칙 1개·match operations 없음·preconditions는 UPDATE 조건 하나·deny·메시지), 거부는 Pod 블록·정책·규칙 줄 개수, 과제 명령 7개·음성 3개. L3 재실행(r2) pass=272 fail=0 / 학습자 답안 251 / 과제 SKIP 200(모의 실행 값과 같음) |
| 15·17강과 연결 | 15강 `match.operations`·17강 `request.operation` 1줄 → 9단계 preconditions `request.operation` |
| 범위 제외 | context·API Call 21강, foreach 22강, autogen 23강, CEL `matchConditions`(v1.20) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca20`, 재사용 클러스터의 실습 정책은 유지(처음 상태는 `./reset.sh`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~12단계 자동 실행·판정, reset 후 문항 KCA-D5-077 풀이(또는 `KCA_Q077_FILE`) 판정, 풀이 파일이면 음성 사본 3개 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 정책·과제 정책(`kca20-team-lock`) 삭제 → Namespace 삭제(Pod·RBAC 포함) → 빈 Namespace 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get clusterpolicy`, `01-pods.yaml` 서버 dry-run | 정책 없음, 5개 생성 | 적용 전 | S09 |
| 1 | `11-cpol-owner.yaml` → 01 | `prod-owner`만 생성, 4개 거부 `owner 라벨 필요` | 적용 전 (조건 없음) | S10 |
| 2 | `12-cpol-owner-prod.yaml` → 01 | `prod`만 거부 | 적용 후 (1 ↔ 2) | S12·S13 |
| 3 | `13-cpol-owner-noguard.yaml` → 01 | `prod` 거부, `notier` 거부 `failed to evaluate preconditions ... Unknown key "tier"` | 적용 후 (2 ↔ 3) | S16 |
| 4 | `14-cpol-owner-all2.yaml` → 01 | 5개 생성 | 적용 전 (all 두 줄) | S18 |
| 5 | `15-cpol-owner-any2.yaml` → 01 | `prod`·`stage` 거부 | 적용 후 (4 ↔ 5) | S19 |
| 6 | `16-cpol-owner-anyin.yaml` → 01 | 5단계와 같음 | - | S21 |
| 7 | 16 삭제, `02-pod-ops.yaml` 생성, `label trace=1`·`trace-` | `pod/ops labeled`·`unlabeled`, `Pending tier=test owner=` | - | S24 |
| 8 | `11-cpol-owner.yaml` → 01, ops `label trace=1`·`trace-` | 새 Pod 4개 거부, `pod/ops labeled`(기존 위반 허용) | 적용 전 (조건 없음) | S26 |
| 9 | 11 삭제, `17-cpol-update-owner.yaml`, ops `label trace=1`, 01 | 라벨 거부 `UPDATE에는 owner 라벨 필요`, 5개 생성, `trace=` | 적용 후 (8 ↔ 9) | S27·S28 |
| 10 | 17 삭제, `18-cpol-show-request.yaml`, ops `label show=yes tier=prod --dry-run=server` | `op=UPDATE ns=kca20 user=kubernetes-admin sa= old=test new=prod` | - | S30·S31 |
| 11 | `04-rbac.yaml`, `auth can-i`, 같은 라벨 수정·`03-pod-show.yaml` 서버 dry-run `--as` deployer | `yes`, `user=system:serviceaccount:kca20:deployer sa=deployer`, CREATE `old=- new=dev` | 적용 후 (10 ↔ 11) | S33 |
| 12 | `19-cpol-show-bg.yaml`, `get clusterpolicy kca20-show-bg` | 정책 생성 거부 `only select variables are allowed in background mode`, NotFound | - | S35 |
| 과제 | `exams/items/KCA-D5-077.solution.yaml` (공개 zip 제외) | reset → 정책 구조 → `web` 생성 → `team=b` 거부 → `env` 허용·`team-` 거부 → `noteam` `team=x`·`team=` 거부 → `emptyteam` `team-` 거부 → 삭제 3개 | - | S37·S38·S39 |

## 결과표

| Pod | 0 정책 없음 | 1 조건 없음 | 2 tier=prod | 3 `\|\| ''` 없음 | 4 all 두 줄 | 5 any 두 줄 | 6 AnyIn |
|---|---|---|---|---|---|---|---|
| `dev` | 생성 | 거부 | 생성 | 생성 | 생성 | 생성 | 생성 |
| `prod` | 생성 | 거부 | 거부 | 거부 | 생성 | 거부 | 거부 |
| `prod-owner` | 생성 | 생성 | 생성 | 생성 | 생성 | 생성 | 생성 |
| `stage` | 생성 | 거부 | 생성 | 생성 | 생성 | 거부 | 거부 |
| `notier` | 생성 | 거부 | 생성 | 거부(오류) | 생성 | 생성 | 생성 |

| 요청 | op | user | sa | old | new |
|---|---|---|---|---|---|
| 10 관리자 ops 라벨 수정 | `UPDATE` | `kubernetes-admin` | 빈 값 | `test` | `prod` |
| 11 deployer ops 라벨 수정 | `UPDATE` | `system:serviceaccount:kca20:deployer` | `deployer` | `test` | `prod` |
| 11 deployer show 생성 | `CREATE` | `system:serviceaccount:kca20:deployer` | `deployer` | `-` | `dev` |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca20` |
| `01-pods.yaml` | Pod 5개 `dev`(tier dev)·`prod`(tier prod)·`prod-owner`(tier prod, owner alice)·`stage`(tier stage)·`notier`(tier 없음) |
| `02-pod-ops.yaml` | Pod `ops`(tier test, owner 없음), `schedulingGates` `lecture.kca/hold` |
| `03-pod-show.yaml` | Pod `show`(tier dev, `show: "yes"`) |
| `04-rbac.yaml` | ServiceAccount `deployer`, Role `pods`(pods get·create·patch), RoleBinding `deployer-pods` |
| `11-cpol-owner.yaml` | ClusterPolicy `kca20-require-owner`, pattern `owner: "?*"`, preconditions 없음 |
| `12-cpol-owner-prod.yaml` | 11 + preconditions `all` `{{ request.object.metadata.labels.tier \|\| '' }}` Equals `prod` |
| `13-cpol-owner-noguard.yaml` | 12에서 `\|\| ''` 삭제 |
| `14-cpol-owner-all2.yaml` | `all` 아래 Equals `prod`·Equals `stage` |
| `15-cpol-owner-any2.yaml` | 14의 두 줄을 `any` 아래로 |
| `16-cpol-owner-anyin.yaml` | `all` 아래 AnyIn `[prod, stage]` 한 줄 |
| `17-cpol-update-owner.yaml` | ClusterPolicy `kca20-update-owner`, preconditions `{{ request.operation }}` Equals `UPDATE`, pattern owner |
| `18-cpol-show-request.yaml` | ClusterPolicy `kca20-show-request`, preconditions `show` Equals `"yes"`, `deny: {}`, message에 operation·namespace·userInfo.username·serviceAccountName·oldObject·object tier |
| `19-cpol-show-bg.yaml` | 18과 같고 이름 `kca20-show-bg`, `background: true` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-077.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca20`만, 정책 없음 |
| 판정 | `KCA_Q077_FILE=my-q077.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-077.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: `kubectl apply --dry-run=client -o name` 결과가 `clusterpolicy.kyverno.io/kca20-team-lock` 한 줄) → reset → 답안 apply(실패면 판정 생략, 생성 객체 1개) → 문항 검증 명령 7개(`!` 줄은 reject), 1번 뒤 정책 구조 확인, 2번 뒤 webhook 반영 대기(`label team=zz --dry-run=server` 거부까지, 판정 아님), 3~6번 거부는 Pod 블록·`kca20-team-lock:`·`team-lock:` 메시지 줄 개수 → 정책 라벨 → `delete -f` → 음성 3개(풀이 파일일 때만: preconditions 삭제 사본은 `web` 생성 거부, 첫 NotEquals → Equals 사본은 `team=b` 통과, `== null` 조건 삭제 사본은 빈 값 `team=` 추가 통과) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| pass 수 | L3 재실행(r2): 풀이 272(음성 21 포함), `KCA_Q077_FILE` 정답 251(음성 생략), 학습자 패키지 200, 모두 fail 0. 이전 L3: 238·227·200 |
| 지정 파일 없음 | `STOP: KCA_Q077_FILE 없음`(실습 판정 전 중단) |
| 실습·과제 차이 | 실습: tier·owner pattern, `request.operation`은 pattern 검증 앞 조건, oldObject는 메시지로 값 확인만. 과제: deny로 `object`·`oldObject` team 비교, 거부 메시지에 username |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 거부 단계 제출 종료값 | `kubectl apply` 거부 시 종료 1, verify는 `pipefail`로 파이프 종료값 1(거부 단계 `rc ≠ 0`), 가이드 셸은 grep 종료값 0 |
| 정책 교체 직후 webhook 반영 | 가이드 `&& sleep 3`·막힐 때 재실행, verify는 5개 결과 전체 일치까지 2초 간격 30회 재시도(`settle_pods`), 9·10단계는 새 정책 적용 + 이전 정책 제거 함께 확인(`settle_x`) |
| 6단계 반영 | 5단계와 결과가 같아 결과로 구분 불가, verify는 정책 spec `AnyIn` 확인 뒤 판정 |
| 3단계 오류 문구 | v1.19.2 `RuleError` 형식 `failed to evaluate preconditions: failed to substitute variables in condition key: failed to resolve request.object.metadata.labels.tier at path : JMESPath query failed: Unknown key "tier" in path`(CLI 확인), verify는 앞부분·`Unknown key "tier"` 판정 |
| 8단계 기존 위반 허용 | v1.19.2 `validateOldObject`: Enforce·UPDATE·`allowExistingViolations` 기본 true면 이전 객체를 CREATE로 다시 평가, 둘 다 fail이면 skip. 9단계는 이전 객체 평가에서 `request.operation`=CREATE라 skip, 새 객체 fail만 남아 거부 |
| 9단계 반영 전 라벨 | 실제 라벨이 붙으면 이후 `trace=1`은 변경 없음, 가이드 막힐 때 `trace=2 --overwrite` |
| 10·11단계 메시지 따옴표 | 블록 메시지는 YAML 인코딩, 일반 문자열이라 따옴표 없음 예상, verify는 따옴표 있어도 통과 |
| `sa=` 빈 값 | `AddServiceAccount`(D202): 접두 길이만큼 자른 뒤 `:`로 나눠 2개 미만이면 serviceAccountName·Namespace 빈 문자열, `kubernetes-admin`은 접두보다 짧아 빈 값 |
| 12단계 변수 이름 | `ForbiddenUserVariables` 첫 일치(메시지 안 순서 `request.userInfo` → `serviceAccountName`), CLI 문구 `variable {{ request.userInfo.username }} is not allowed` |
| 과제 Pod 이미지 | `kubectl run` nginx:1.27 받기 실패해도 admission 판정은 영향 없음 |
| 과제 삭제 출력 | kubectl v1.35 `pod "web" deleted from kca20 namespace`, 문항 정답 상태 `pod "web" deleted`는 앞부분 일치로 판정 |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D145 | Preconditions 1.19 (skip, any·all, 연산자, `\|\| ''`) |
| D37 | Variables 1.19 (request.object·oldObject·operation·userInfo·namespace, serviceAccountName) |
| D148 | v1.19.2 `validate_resource.go` (preconditions 오류 → RuleError, skip, `validateOldObject`) |
| D174 | v1.19.2 `vars.go` (preconditions 변수 해석 실패 시 오류) |
| D176 | v1.19.2 `rule_types.go` (`allowExistingViolations` 기본 true) |
| D157 | v1.19.2 `response.go` (처리 오류 + failurePolicy Fail이면 차단) |
| D122 | v1.19.2 `spec_types.go` (failurePolicy 기본 Fail) |
| D136 | v1.19.2 `background.go` (background 모드 금지 변수) |
| D137 | v1.19.2 `validate.go` (`only select variables are allowed in background mode`) |
| D179 | kubectl label |
| D181 | Kubernetes v1.35.0 `patch.go` (PATCH → admission UPDATE) |
| D173 | kubectl run |
| D91 | Kubernetes User impersonation (`--as`) |
| D92 | Kubernetes RBAC |
| D98 | Kubernetes Dynamic Admission Control |
| D61 | Kubernetes API Concepts (Dry-run) |
| D202 | v1.19.2 `pkg/engine/context/context.go` (AddServiceAccount, `sa=` 빈 값) |
| D203 | v1.19.2 `pkg/webhooks/utils/block.go` (GetBlockedMessages, 오류 규칙도 거부 메시지에 포함) |
| D204 | Kubernetes Pod Scheduling Readiness (`schedulingGates`) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_20_steps.json` (`exp` = 실행 전 예상 출력, Kyverno CLI v1.19.2 `apply` 결과·v1.19.2 소스 메시지 형식 기준) |
| 출력 수집 | `../_tools/guide_walk.py KCA_20 legacy` → `out/KCA_20-legacy.json`, setup 출력 `out/KCA_20-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_20_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_20`) |

## L3 확인 결과

| 단계 | 확인 | 결과 |
|---|---|---|
| 1~6 | 가이드 `sleep 3`으로 정책 교체 반영 | 반영됨, 가이드 복사 경로 출력 = 예상 출력 |
| 3 | 조건 오류 거부 원문 | `failed to evaluate preconditions: failed to substitute variables in condition key: failed to resolve request.object.metadata.labels.tier at path : JMESPath query failed: Unknown key "tier" in path`, 오류 규칙도 블록 메시지에 들어감 |
| 7 | `schedulingGates` Pod | `Pending`, PodScheduled reason `SchedulingGated`, 라벨 붙이기·떼기 성공 |
| 8 | 조건 없는 정책에서 기존 위반 Pod 라벨 수정 | `pod/ops labeled`·`unlabeled`(통과), 새 Pod 4개 거부 |
| 9 | UPDATE 조건 정책 | `Error from server: admission webhook "validate.kyverno.svc-fail" denied the request` 형식, CREATE 5개 생성, `trace=` |
| 10·11 | 메시지 따옴표·요청자 | 따옴표 없음, `user=kubernetes-admin sa=`(빈 값), deployer get·create·patch로 label·apply dry-run 동작 |
| 12 | 거부 문구 변수 표기 | `variable {{ request.userInfo.username }} is not allowed`(공백 포함) |
| 과제 | 문항 명령 7개(r2) | 정답 상태 줄 모두 포함(삭제 줄은 접두 일치), 정책 구조 `pre={{ request.operation }} Equals UPDATE`, `noteam` 거부 블록 2개(`team=x`·`team=`), `emptyteam` 거부 블록 1개, 삭제 출력 `pod "web" deleted from kca20 namespace` 꼴 3줄 |
| 과제 음성 | preconditions 삭제 사본·Equals 사본 | `web` 생성 거부, `team=b` 통과 |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0~12단계 예상 결과 | CLI v1.19.2 `apply`·소스 | 대기(한도) | - | D145, D148, D174, CLI 결과 |
| 8·9단계 기존 위반 허용 | `validateOldObject` 이전 객체 CREATE 재평가 | 대기(한도) | - | D148, D176 |
| verify 판정·재시도 | `settle_pods`·`settle_x`, 9단계 이전 정책 제거 확인 | 대기(한도) | - | verify.sh |
| 과제 명령 7개 | 문항 원문과 같음(문자 단위, 077 개정본) | 대기(한도) | - | `KCA-D5-077.md` |
| 실습 YAML과 풀이 | 다름(실습 pattern·메시지 확인, 풀이 deny 비교) | 대기(한도) | - | 파일 비교 |
| NDA 금지 문구 | 0 | 대기(한도) | - | publish_check |
| 슬라이드 장 매핑 | 덱 data-id S01~S51 대조, steps.json 14단계·README 슬라이드 열·가이드 고정 카드 8개(S05·S06·S07·S36·S49·덱 미사용 2)·문항 slide 7개 | 세 파일 장 번호·문항 7개 일치 | 일치 | 덱 `revised/KCA_20` 51장, notes.md 순서표 |
| 가이드 pass 수 | 과제 판정 251(`KCA_Q077_FILE` 지정 시 음성 생략), 전 단계 판정 200(판정 보강 뒤 모의 실행) | 이전 값 227·200 일치(L3 238 − 11) | 일치 | 모의 실행(L3 출력 재생, 바뀐 step만 예상 출력), L3 재실행(r2) 같은 값 |
| 출처 D202~D204 | AddServiceAccount·GetBlockedMessages·schedulingGates | D202 「둘로 안 나뉘면」은 3조각 이상과 어긋남 | 반영 | D202 「2개 이상이면 첫 두 조각, 2개 미만이면 빈 문자열」, 알려진 문제 `sa=` 행 |
| 실행 기록 | 2026-12-02 1차 사용 한도로 출력 없음, 마무리 1회(장 매핑·pass 수·노트 수치·출처) 판정 출력 있음 | - | - | 위 4행 외 항목은 1차 대기 그대로 |
| 일괄 교차검증 · 반영 대기 | 0·7단계 한 번 조회, 9단계 이전 정책 차단 없음만 | 정책 삭제 후 webhook 잔존 시 실패 가능, 9단계 CREATE 성공 미확인 | 불일치 → 반영 | 0단계 `settle_pods ""`, 7단계 ops 서버 dry-run 생성 대기·`SchedulingGated` 대기, 9단계 UPDATE 거부 + 5개 생성 |
| 일괄 교차검증 · 4·6단계 | 결과로 반영 확인 | 규칙 Skip과 미적용 구분 불가 | 부분 일치 | 4단계는 같은 이름 교체라 미등록 상태 없음, 3단계 거부(prod·notier)가 사라질 때까지 대기해 반영 확인. 6단계는 이 입력에서 any·AnyIn 결과가 같아 API spec 확인 + 결과 기록(한계 주석) |
| 일괄 교차검증 · 구조 채점 | 동작 검사 6개 | 항상 참 조건을 any로 묶은 답안 오통과, 사전 grep이 문서 수·이름 보장 못 함 | 불일치 → 반영 | 정책 구조 step `Q077s`, client dry-run 객체 목록, 거부 블록 연결 |
| 일괄 교차검증 · 빈 라벨 | `\|\| ''` 비교 | 키 없음과 `team=""` 같음 | 불일치 → 반영(문항 077 개정) | `== null` 둘째 조건, Q5 `team=`·Q6 `emptyteam` 판정, 음성 `nonull` |
| 일괄 교차검증 · 임시 파일 | `${TMPDIR}` 직하 mktemp | 작업별 하위 폴더 아님 | 참고(수정 안 함) | 학습자 스크립트 임시 파일, 작업 규칙 대상 아님 |
