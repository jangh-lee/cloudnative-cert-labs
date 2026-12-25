# KCA 22 실습 JMESPath · foreach

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2 기본 values) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Variables & API Calls in Policies |
| 클러스터 | kind `kca22` |
| kubeconfig | `~/.kca-lab/kca22.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca22`·topic `jmespath-foreach`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca22` 하나(라벨 `lecture.kca/lab: kca22`), Pod·정책 없음(과제 시작 조건) |
| 정책 분리 | 실습 정책마다 `selector.matchLabels.part`(`fn`·`each`·`scope`·`nest`·`debug`)로 자기 Pod만 대상, 앞 단계 정책이 남아도 다른 Pod 결과에 영향 없음 |
| Pod 제출 | 0~13단계 모두 `--dry-run=server`(저장 안 함, 이미지 받기 없음) |
| 실제 생성 | 과제 Pod `ok1`·`np1`·`multi2`(nginx:1.27·pause:3.10·busybox:1.36), verify는 생성 응답·필드만 판정, 이미지 받기 완료는 판정 안 함 |
| 지원 | macOS(bash 3.2)·Linux, Docker 메모리 4GiB 이상 권장(미만이면 setup 경고) |
| kubectl | 기준 v1.35.8(L3 사용), 허용 1.34~1.36(밖이면 setup 경고), 실습용 `~/.kca-lab/bin/kubectl`, 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 재실행(r2) 2026-12-08 colima·kind v0.33.0·node v1.35.8·Kyverno v1.19.2, Codex 2차 후속 verify.sh·lib.sh 기준: setup rc 0, guide_walk 15단계(예상 출력과 차이 0), verify(풀이) pass=159 fail=0(음성 2개 포함), verify(학습자 답안, 풀이와 표기 다른 YAML·경로 공백) pass=145 fail=0, 답안 구조 확인(`kubectl create --dry-run=client`) 정상 2·STOP 2(문서 2개·이름 다름), 패키지 압축 해제본 verify fail 0(과제 SKIP), teardown. 이전 L3 2026-12-02 verify 159/0. L1: `bash -n`(bash 3.2) 6개·YAML 19개+풀이·steps.json 파싱·과제 명령 7개 = 문항 원문·Kyverno CLI v1.19.2 apply·가이드 UI 17/17 |
| 21강과 연결 | 21강 context 값 → 오늘 정책 안 JMESPath 함수로 요청 값 가공, foreach `element`로 목록 요소마다 검사·변경 |
| 범위 제외 | CLI `kyverno jp`(28강), autogen으로 Deployment에 걸리는지(23강), CEL 정책(v1.20) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치(helm 재시도 2회)·이미지 태그 확인 → 정책 webhook 대기 → reset과 같은 처음 상태 |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~13단계 자동 실행·판정, reset 후 문항 KCA-D5-098 풀이(또는 `KCA_Q098_FILE`) 판정, 풀이 파일이면 음성 사본 2개 |
| `./reset.sh` | Kyverno 준비 확인 → Namespace 실습 라벨 확인 → 실습 외 리소스(이 회차 라벨이 아닌 객체, 기본 SA·root CA·이벤트·Kyverno 보고서 제외) 있으면 아무것도 지우지 않고 중단 → 같은 이름 정책(실습 6개·과제 `kca22-containers`)이 있으면 라벨 `lecture.kca/lab=kca22` 확인, 라벨 없거나 다르면 아무것도 지우지 않고 중단 → 라벨 선택자로만 정책 삭제 → 실습 전용 Namespace째 삭제(과제 Pod 포함) → 다시 생성. 시작 시 클러스터 소유 표식 재확인. 실습 외 리소스 검사 범위: list·delete 가능한 Namespace 리소스, 첫 ownerReference 기준, 검사 뒤 새로 생긴 객체는 못 막음 |
| `./teardown.sh` | 소유 표식 일치 클러스터, 전용 kubeconfig·로컬 id 파일만 삭제(클러스터 안에 직접 만든 객체도 함께 사라짐, 클러스터가 이미 없으면 로컬 파일만 정리) |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get clusterpolicy`, `01-pod-fn.yaml`·`05-pod-debug.yaml` 서버 dry-run | 정책 없음, `std: `·`ext: ` 빈 값, `app debug-a debug-b side` | 적용 전 | S09 |
| 1 | `11-cpol-fn.yaml` → 01 | `std: n=2 names=web,side up=FN`, `ext: img=docker.io/nginx:1.27 mem=128Mi team=none` | 적용 전 (add 같은 종류) | S13 |
| 2 | `12-cpol-fn-add.yaml` → 01 | 생성 거부 `mutation policy kca22-fn error`, `JMESPath function 'add': Types mismatch` | 적용 후 (1 ↔ 2) | S15 |
| 3 | `13-cpol-each-msg.yaml` | 생성 거부 `variable 'element.name' present outside of foreach at path /validate/message`, 남은 정책 `kca22-fn` | 적용 전 | S18 |
| 4 | `14-cpol-each.yaml` → `02-pods-each.yaml` | `tagged`·`latest-init` 생성, `latest-side` 거부 `validation failure: image tag latest not allowed` | 적용 후 (3 ↔ 4) | S20 |
| 5 | `15-cpol-scope.yaml` → `03-pods-scope.yaml` | `ctr-nonroot` 생성, `pod-nonroot` 거부 `at path /securityContext/` | 적용 전 (생략, map) | S22 |
| 6 | `16-cpol-scope-false.yaml` → 03 | `pod-nonroot` 생성, `ctr-nonroot` 거부 `at path /spec/securityContext/runAsNonRoot/`(API 서버가 빈 `spec.securityContext`를 기본값으로 채움) | 적용 후 (5 ↔ 6) | S23 |
| 7 | `17-cpol-scope-str-true.yaml` → 03 | 2개 모두 거부(오류) `cannot use elementScope=true foreach rules for elements that are not maps` | 적용 전 (문자열 + true) | S25 |
| 8 | `18-cpol-scope-str.yaml` → 03 | 6단계와 같음(`pod-nonroot` 생성, `ctr-nonroot` 거부) | 적용 후 (7 ↔ 8) | S26 |
| 9 | `19-cpol-nest.yaml` → `04-pod-nest.yaml` | `e-0-0=c=web v=MODE i=0`·`e-0-1=c=web v=DEBUG_SQL i=1`·`e-1-0=c=side v=DEBUG_NET i=0`·`note=nest` | 적용 전 (안쪽 조건 없음) | S29 |
| 10 | `20-cpol-nest-pre.yaml` → 04 | `e-0-0` 빠짐, `e-0-1`·`e-1-0`·`note=nest` | 적용 후 (9 ↔ 10) | S31 |
| 11 | `21-cpol-nest-as.yaml` | 생성 거부 `strict decoding error: unknown field "spec.rules[0].mutate.foreach[0].as"`, 정책 4개만 | - | S33 |
| 12 | `22-cpol-drop.yaml` → `05-pod-debug.yaml` | `app debug-b`(side가 지워짐) | 적용 전 (순서 생략) | S35 |
| 13 | `23-cpol-drop-desc.yaml` → 05 | `app side` | 적용 후 (12 ↔ 13) | S36 |
| 과제 | `exams/items/KCA-D5-098.solution.yaml` (공개 zip 제외) | reset → 정책 구조 → `ok1` 생성 `ape=false` → `low1`·`reg1` 거부 → `np1` 생성 → `multi1` 거부(메시지 2개) → `multi2` 생성 `web=false side=true` → 삭제 | - | S39·S40·S41·S42 |

## 결과표

| Pod | 4 containers deny | 5 생략(map) | 6 false | 7 문자열 + true | 8 문자열 + 생략 |
|---|---|---|---|---|---|
| `tagged` | 생성 | - | - | - | - |
| `latest-side` | 거부 | - | - | - | - |
| `latest-init` | 생성(initContainers 목록 밖) | - | - | - | - |
| `ctr-nonroot` | - | 생성 | 거부 | 거부(오류) | 거부 |
| `pod-nonroot` | - | 거부 | 생성 | 거부(오류) | 생성 |

| 항목 | 문서 (1.19) | v1.19.2 동작 | 단계 | 근거 |
|---|---|---|---|---|
| `add` | 입력 Quantity·Number | 종류가 섞이면 `Types mismatch`(규칙 오류 → 거부) | 1~2 | D193, D197 |
| `elementScope` | 기본값 true | map 요소만 true, 문자열 요소는 false, 문자열에 true 지정 시 오류 | 5~8 | D38, D194 |
| 중첩 preconditions | 바깥 루프에서만 지원 | 안쪽 요소마다 평가 | 9~10 | D62, D195 |
| `as` | 중첩 예시 `as: element0`·`as: element1` | 타입·CRD에 없음, 바깥 `foreach[0].as`가 API 서버 strict 필드 검증으로 생성 거부(안쪽 `as`는 중첩 foreach가 unknown 필드 보존이라 strict 거부 대상 아님, 안쪽만 둔 경우 결과는 미확인) | 11 | D62, D84, D127 |
| JSON patch | 반복이 끝난 뒤 패치 생성 | 요소마다 차례로 누적 적용, 뒤 요소 index가 밀림 → `order: Descending` | 12~13 | D62, D195 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca22` |
| `01-pod-fn.yaml` | Pod `fn`(part fn), `web` nginx:1.27 requests.memory 64Mi, `side` ghcr.io/kca22/side:1.0 |
| `02-pods-each.yaml` | Pod 3개(part each) `tagged`(nginx:1.27·busybox:1.36), `latest-side`(side busybox:latest), `latest-init`(init busybox:latest) |
| `03-pods-scope.yaml` | Pod 2개(part scope) `ctr-nonroot`(컨테이너마다 runAsNonRoot), `pod-nonroot`(Pod 수준만) |
| `04-pod-nest.yaml` | Pod `nest`(part nest, 주석 `note: nest`), `web` env MODE·DEBUG_SQL, `side` env DEBUG_NET |
| `05-pod-debug.yaml` | Pod `dbg`(part debug), 컨테이너 app·debug-a·debug-b·side |
| `11-cpol-fn.yaml` | ClusterPolicy `kca22-fn` 규칙 `fn-note`, 주석 `kca22/std`(표준 length·join, Kyverno 확장 to_upper)·`kca22/ext`(Kyverno 확장 image_normalize·add('64Mi'), `\|\| 'none'`) |
| `12-cpol-fn-add.yaml` | 11에서 add 두 번째 값만 `` `64` `` |
| `13-cpol-each-msg.yaml` | ClusterPolicy `kca22-each` 규칙 `no-latest`, message `{{ element.name }} uses latest`, foreach containers deny `ends_with(element.image, ':latest')` |
| `14-cpol-each.yaml` | 13에서 message만 `image tag latest not allowed` |
| `15-cpol-scope.yaml` | ClusterPolicy `kca22-scope` 규칙 `nonroot`, foreach containers, pattern `securityContext.runAsNonRoot: true` |
| `16-cpol-scope-false.yaml` | `elementScope: false`, pattern `spec.securityContext.runAsNonRoot: true` |
| `17-cpol-scope-str-true.yaml` | 목록 `request.object.spec.containers[].name`, `elementScope: true`, pattern 16과 같음 |
| `18-cpol-scope-str.yaml` | 17에서 `elementScope` 줄 삭제 |
| `19-cpol-nest.yaml` | ClusterPolicy `kca22-nest` 규칙 `env-note`, 바깥 containers · 안쪽 `element.env`, JSON patch add `/metadata/annotations/e-{{ elementIndex0 }}-{{ elementIndex1 }}` |
| `20-cpol-nest-pre.yaml` | 19 안쪽 foreach에 preconditions `starts_with(element.name, 'DEBUG_')` |
| `21-cpol-nest-as.yaml` | 19와 같고 이름 `kca22-nest-as`, `as: element0`·`as: element1` |
| `22-cpol-drop.yaml` | ClusterPolicy `kca22-drop` 규칙 `drop-debug`, foreach containers, preconditions `starts_with(element.name, 'debug-')`, JSON patch remove `/spec/containers/{{ elementIndex }}` |
| `23-cpol-drop-desc.yaml` | 22에 `order: Descending` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-098.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca22`만, Pod·정책 없음 |
| 판정 | `KCA_Q098_FILE=my-q098.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-098.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: `kubectl create --dry-run=client -o jsonpath`로 YAML 해석, 객체 1개 = `kyverno.io/v1` `ClusterPolicy` `kca22-containers`) → reset → 답안 apply(경로는 eval 없이 인자로 전달, 실패면 판정 생략) → webhook 반영 대기(`run probe --dry-run=server` 종료값 1·`registry not allowed`까지, 시간 초과면 FAIL) → 문항 검증 명령 7개(`!` 줄은 reject, 구조 4줄은 전체 일치) + 정책 라벨·거부 Pod 없음 → `delete -f` → 음성 2개(풀이 파일일 때만) → reset |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| pass 수 | 풀이 159(음성 14 포함, L3), `KCA_Q098_FILE` 정답 145(음성 생략, L3 159 − 14), 학습자 패키지 112(L3) |
| 지정 파일 없음 | `STOP: KCA_Q098_FILE 없음`(실습 판정 전 중단) |
| 문항과 다른 점 | 없음(문항 수정 안 함). L3 실제 출력이 정답 상태 7개와 모두 일치, 삭제 줄은 `pod "ok1" deleted from kca22 namespace`(정답 상태와 앞부분 일치) |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 정책 교체 직후 webhook 반영 | 가이드 `&& sleep 3`·막힐 때 재실행, verify는 기대 종료값 + 기대 출력 전체(mutate) 또는 Pod별 결과 + 거부 Pod 블록별 메시지(validate)까지 2초 간격 30회 재시도, 60초 시간 초과는 FAIL 1건(성공은 판정 수에 안 넣음) |
| 2단계 거부 형식 | L3 원문 = 예상(`mutation policy kca22-fn error: failed to apply policy kca22-fn rules [fn-note: variable substitution failed: ... Types mismatch]`), 종료값 1 |
| 거부 섞인 제출 종료값 | `apply -f 여러 문서 \| grep`은 verify(pipefail)에서 kubectl 종료값 1, verify는 거부 단계(2·3·4~8·11, 과제 Q5·음성 noinit)에서 1만 통과(`rc_deny`), 과제 Q3은 두 `run`을 나눠 실행해 각각 1(나눈 두 조각을 `; `로 이으면 문항 원문과 같음 확인), 가이드 셸은 pipefail이 없어 grep 종료값 |
| 6·8단계 경로 | API 서버가 빈 `spec.securityContext`를 기본값으로 채워 실패 경로가 `/spec/securityContext/runAsNonRoot/`(CLI는 `/spec/securityContext/`) |
| 11단계 거부 주체 | L3 확인: Kyverno webhook 전에 API 서버 CRD strict 디코딩이 거부 `Error from server (BadRequest): ... ClusterPolicy in version "v1" cannot be handled as a ClusterPolicy: strict decoding error: unknown field "spec.rules[0].mutate.foreach[0].as"`, 안쪽 `as`는 CRD 보존 필드라 거부 대상 아님(안쪽만 둔 경우는 미확인) |
| 거부 메시지 따옴표 | `: `가 있는 메시지는 작은따옴표, verify는 따옴표 유무 모두 통과 |
| 과제 거부 메시지 대응 | Q3은 `low1` 블록에 `port-floor`만·`reg1` 블록에 `registry`만, Q5는 `multi1` 블록 안에 두 규칙 줄(블록 = `resource Pod/kca22/<이름> was blocked` 줄부터 다음 거부·생성 줄 전까지) |
| 판정 grep | 고정 줄은 `grep -Fx`, 정규식의 점은 이스케이프, grep 오류(종료값 2)는 있음·없음 판정 모두 FAIL |
| CLI 한계 | CLI는 `as` 정책을 경고 없이 건너뜀(`-v 3`에서 `failed to parse document ... unknown field`), admission 거부 원문·Ready·webhook 반영은 CLI 범위 밖 |
| 과제 이미지 | `ghcr.io/kca22/app:1.0`·`quay.io/kca22/init:1.0`은 거부되어 받지 않음, 생성 Pod의 이미지 받기 결과는 판정 안 함 |

## 근거

| ID | 내용 |
|---|---|
| D37 | Variables (1.19): 변수 치환, `{{ }}` |
| D38 | Validate (1.19): foreach `list`·`element`·`elementScope`, message |
| D62 | Mutate (1.19): foreach patchStrategicMerge·patchesJson6902·order, 중첩 예시 |
| D84 | v1.19.2 `common_types.go` ForEach 타입(`as` 없음) |
| D97 | Kubernetes admission(mutate → validate 순서) |
| D127 | chart 3.9.2 ClusterPolicy CRD(중첩 `foreach`는 unknown 필드 보존) |
| D137 | v1.19.2 `pkg/validation/policy/validate.go` `validateElementInForEach` |
| D148 | v1.19.2 `validate_resource.go` foreach 판정·빈 목록 |
| D174 | v1.19.2 `vars.go` `present outside of foreach` |
| D193 | JMESPath (1.19): 함수·`\|\|`·add 입력 표 |
| D194 | v1.19.2 `foreach.go` elementScope 기본값·map 아님 오류 |
| D195 | v1.19.2 `mutation/common.go` 요소별 패치 누적·order·안쪽 preconditions |
| D196 | v1.19.2 `context.go` element·element0·elementIndex0 |
| D197 | v1.19.2 `arithmetic.go` add 종류 일치 |
| D198 | v1.19.2 `functions.go` 확장 함수(to_upper·image_normalize·add·split) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_22_steps.json` (`exp` = 예상 출력, L3 실제 출력과 같게 갱신) |
| 출력 수집 | `../_tools/guide_walk.py KCA_22 legacy` → `out/KCA_22-legacy.json`, setup 출력 `out/KCA_22-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_22_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_22`) |

## L3 확인 결과

| 단계 | 확인 | 결과 |
|---|---|---|
| 1 | jsonpath `kca22/std` 키, image_normalize, add | `std: n=2 names=web,side up=FN`, `ext: img=docker.io/nginx:1.27 mem=128Mi team=none`(예상과 같음) |
| 2 | mutate 규칙 오류 거부 원문 | 예상과 문자 단위 일치, 종료값 1 |
| 3 | 정책 검증 거부 원문 | `admission webhook "validate-policy.kyverno.svc" denied the request: variable 'element.name' present outside of foreach at path /validate/message`(`path:` 접두 없음) |
| 6·8 | 거부 경로 | `/spec/securityContext/runAsNonRoot/`(예상 `/spec/securityContext/`에서 갱신) |
| 7 | 오류 규칙 거부 형식 | `nonroot: 'failed to process foreach: cannot use elementScope=true ...'` 2회, 작은따옴표 |
| 10 | 안쪽 preconditions | `e-0-0` 빠지고 `e-0-1`·`e-1-0`·`note=nest`, 문서 「top-level만」과 다르게 안쪽 요소마다 평가 |
| 11 | as 거부 주체 | API 서버 strict 디코딩(`Error from server (BadRequest)`), Kyverno webhook 메시지 없음 |
| 12·13 | JSON patch 인덱스 | 기본 `app debug-b`(index 1 삭제 뒤 원래 index 2 패치가 side 삭제), Descending `app side`, 저장 Pod 없음 |
| 답안 구조 | `kubectl create --dry-run=client -o jsonpath` | 풀이·학습자 답안 모두 `kyverno.io/v1\|ClusterPolicy\|kca22-containers`, deprecated 경고 없음, 문서 2개·이름 다름은 reset 전 STOP(클러스터 변경 없음) |
| 과제 Q3 | 거부 블록(r2) | `run low1`·`run reg1` 각각 종료값 1, 블록 = `Error from server: admission webhook "validate.kyverno.svc-fail" denied the request:` → 빈 줄 → `resource Pod/kca22/<Pod> was blocked due to the following policies` → 빈 줄 → `kca22-containers:` → `  <규칙>: '<메시지>'`, low1은 port-floor만·reg1은 registry만 |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
