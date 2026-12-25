# KCA 25 실습 validate.cel

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2 기본 values) 단일, v1.20 이상 설치 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Common Expression Language (CEL), ClusterPolicy `validate.cel`만(`policies.kyverno.io` 유형 제외) |
| 클러스터 | kind `kca25` |
| kubeconfig | `~/.kca-lab/kca25.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca25`·topic `cel`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca25`(실습·과제), `kca25-other`(Namespace 범위·파라미터 없음 비교), 둘 다 라벨 `lecture.kca/lab: kca25` |
| 처음 상태 | setup·reset: Namespace 2개, `kca25`에 Deployment `web`(app: web, team: a, replicas 1)·`plain`(app: plain, replicas 1), 정책·VAP 없음 |
| web·plain 라벨 | 과제 KCA-D5-128 지문과 같게 실습 라벨 없음, reset은 `kca25`의 이 두 이름을 실습 소유로 판정 |
| 제출 | 0~18단계 Deployment 생성·수정은 모두 `--dry-run=server`(저장 안 함), 8단계만 Namespace 라벨 실제 변경 후 제거 |
| 이미지 | `registry.k8s.io/pause:3.10` (web·plain), dry-run 제출의 `nginx:latest`·`nginx:1.27`은 받지 않음 |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | 기준 v1.35.8, 허용 1.34~1.36(밖이면 setup 경고), 실습용 `~/.kca-lab/bin/kubectl`, 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-08: setup·guide_walk·verify(풀이 pass=235·학습자 답안 221·패키지 SKIP 204, 모두 fail 0)·teardown, 로그 `qa/KCA_25_L3_*.log`. L1 2026-12-02: `bash -n`(bash 3.2) 6개·YAML 19개+풀이 파싱·steps.json 명령 = verify 명령·과제 명령 3개 = 문항 원문·Kyverno CLI v1.19.2 apply·verify 모의 실행·가이드 UI 17/17·publish_check |
| 슬라이드 장 | 2026-12-08 덱 `revised/KCA_25` 56장 data-id 대조: steps.json 20단계(과제 포함)·README 슬라이드 열·가이드 고정 카드(S05·S06·S07×2·결과 비교 S41·S53·과제 S42·S43·S54·덱 미사용 2)·문제 해결 S44, 추가 실측(정책 남은 상태 Deployment 삭제)은 S38, 가이드 재빌드(L3 수집본 출력 유지, 과제 pass=221·SKIP pass=204 = L3 로그) |
| 15·20~23강과 연결 | 15강 validate 방식 3종(pattern·deny·cel) → 오늘 `validate.cel` 세부, 20강 `request.operation`·oldObject → 7단계 CEL 변수, 23강 autogen → 오늘은 Deployment 직접 match(autogen 없음) |
| 범위 제외 | ValidatingPolicy 등 CEL 정책 유형(v1.20, 32강 부록), `auditAnnotations`(v1.19.2 핸들러가 결과를 쓰지 않음), `authorizer` |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치(helm 재시도 2회)·이미지 태그 확인 → VAP 생성 플래그·VAP API 확인(다르면 WARN) → 정책 webhook 대기 → reset과 같은 처음 상태 |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~18단계 자동 실행·판정, reset 후 문항 KCA-D5-128 풀이(또는 `KCA_Q128_FILE`) 판정, 풀이 파일이면 음성 사본 2개 |
| `./reset.sh` | Kyverno 준비 확인 → 두 Namespace 실습 라벨 확인 → 실습 외 리소스(이 회차 라벨이 아닌 객체, 기본 SA·root CA·이벤트·Kyverno 보고서·kca25의 web·plain과 하위 객체 제외) 있으면 아무것도 지우지 않고 중단 → 라벨·이름 ClusterPolicy(실습 8개·과제 `kca25-cel`) → 이름 VAP·바인딩(`cpol-<정책명>`·`-binding`) → Namespace 2개 삭제 → 처음 상태 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터, 전용 kubeconfig·로컬 id 파일만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | Deployment 목록, `get clusterpolicy`, replicas 6 dry-run | web·plain, 정책 없음, `deployment.apps/big` | 적용 전 | S10 |
| 1 | `10-cpol-cap-nomsg.yaml` → replicas 6 | `cap: 'failed expression: object.spec.replicas <= 4'` | 적용 후 (0 ↔ 1) | S11·S12 |
| 2 | `11-cpol-cap-msg.yaml`(식 message + validate.message) | `cap: replicas는 4 이하` | 적용 후 (1 ↔ 2) | S14 |
| 3 | `12-cpol-cap-msgexpr.yaml`(+ messageExpression, latest 식) | `cap: replicas 6 > 4` | 적용 후 (2 ↔ 3) | S15 |
| 4 | latest + replicas 6 · latest + replicas 2 | 첫 실패 `replicas 6 > 4`만, 두 번째만 실패면 `latest 태그 금지` | - | S16 |
| 5 | `13-cpol-tier-nohas.yaml` → plain replicas 2 · tier=web | `resulted in error: no such key: tier` 거부, tier=web 통과 | 적용 전 | S18 |
| 6 | `14-cpol-tier.yaml`(`!has(...tier) ||`) | plain 통과, tier=db `tier db not allowed` | 적용 후 (5 ↔ 6) | S19 |
| 7 | `15-cpol-scale.yaml` → CREATE · web 1→0 · 1→3 | CREATE 통과, `scale down 1 -> 0`, 1→3 통과 | - | S21 |
| 8 | `16-cpol-frozen.yaml` → kca25-other 제출 · `frozen=true` · 제출 · 라벨 제거 | 통과 → `namespace kca25-other is frozen` | 라벨 전 ↔ 후 | S22 |
| 9 | `17-cpol-vars-bad.yaml`(limit이 뒤의 base 참조) → replicas 1 | `composited variable "limit" fails to compile` 거부 | 적용 전 | S24 |
| 10 | `18-cpol-vars.yaml`(base → limit) → replicas 3 · 4 | 3 통과, `limit: replicas 4 > 3` | 적용 후 (9 ↔ 10) | S25 |
| 11 | `19-cpol-pre-pattern.yaml` | 정책 생성 거부 `celPrecondition can only be used with validate.cel` | 적용 전 | S27 |
| 12 | `20-cpol-pre.yaml` → plain 1→3 · web 1→3 | plain skip 통과, `team a replicas 3 > 2` | 적용 후 (11 ↔ 12) | S28 |
| 13 | `21-cm-limits.yaml`, `22-cpol-param-noaction.yaml` | 정책 생성 거부 `cel.paramRef.parameterNotFoundAction is required` | - | S31 |
| 14 | `23-cpol-param-deny.yaml` → kca25 3 · 2 · kca25-other 3 | `replicas 3 > 2 (kca25-limits)`, 통과, `error in parameterized resource: no params found` | 적용 전 | S30·S32 |
| 15 | `24-cpol-param-allow.yaml` → kca25-other 3 · kca25 3 | 통과, `replicas 3 > 2 (kca25-limits)` | 적용 후 (14 ↔ 15) | S33 |
| 16 | 생성 플래그, `25-cpol-gen-off.yaml`, status, VAP 목록, replicas 6 | `--generateValidatingAdmissionPolicy=true`, `generated:false`(message 빈 값, 상태 갱신 충돌), VAP 목록 출력 없음, Kyverno webhook 거부 | 적용 전 | S35 |
| 17 | `26-cpol-gen.yaml`(`generate: true`) | `generated:true`, `cpol-kca25-gen`·`cpol-kca25-gen-binding`, `["Deny"]`, `ValidatingAdmissionPolicy 'cpol-kca25-gen' with binding 'cpol-kca25-gen-binding' denied request: replicas 6 > 5` | 적용 후 (16 ↔ 17) | S36·S37 |
| 18 | 정책 삭제, VAP 삭제 대기, replicas 6 | VAP 목록 출력 없음(`-o name` 빈 목록), `deployment.apps/big` | - | S39 |
| 과제 | `exams/items/KCA-D5-128.solution.yaml` (공개 zip 제외) | reset → web·plain → 구조 1줄 → 생성 검사 3줄 → 수정 검사 3줄 | - | S42·S43 |

## 결과표

| 항목 | 결과 | 단계 |
|---|---|---|
| 메시지 순서 | messageExpression → 식 message → validate.message → `failed expression: <식>` | 1~3 |
| 식 여러 개 | 첫 실패 식 메시지 하나만 | 4 |
| 없는 키 | 평가 오류 = 거부, `has()`로 확인 | 5~6 |
| oldObject | CREATE null, UPDATE 기존 객체 | 7 |
| namespaceObject | 요청 객체의 Namespace, 라벨 변경 즉시 반영(API 직접 조회) | 8 |
| variables | 앞에 선언한 변수만 참조, 어기면 컴파일 오류 = 거부 | 9~10 |
| celPreconditions | validate.cel 전용, false면 skip | 11~12 |
| paramRef | parameterNotFoundAction 필수, Namespace 없으면 요청 Namespace, 없을 때 Deny 거부·Allow 통과 | 13~15 |
| VAP | `cel.generate: true` + 단일 규칙 → `cpol-<정책명>`·`-binding`, Kyverno는 그 규칙 검사 생략·API 서버가 거부, ownerReferences로 함께 삭제 | 16~18 |

| 항목 | 문서 (1.19) | v1.19.2 소스 | 단계 | 근거 |
|---|---|---|---|---|
| VAP 생성 조건 | 플래그·권한, 예시에 `generate` 없음 | `checkRuleType`: `validate.cel.generate` true 필요(`GenerateVAP` 기본 false) | 16~17 | D38, `kyvernopolicy_checker.go` |
| VAP 이름 | 정책 이름, 바인딩 `<정책명>-binding` | `generate-vap.go`: `cpol-` + 정책명, `constructBindingName` + `-binding` | 17 | D38, `generate-vap.go`·`utils.go` |
| 생성 플래그 | `--generateValidatingAdmissionPolicy=true` 설정 안내 | chart 3.9.2 values `generateValidatingAdmissionPolicy.enabled: true`, ClusterRole VAP 권한 기본 | 16 | chart values·clusterrole |
| VAP 생성 뒤 Kyverno | - | `validate_cel.go`: status generated면 CEL 검사 생략 | 17 | `validate_cel.go` |
| VAP 작업 범위 | - | match에 operations 없으면 CREATE·UPDATE·CONNECT·DELETE | L3 확인 | `builder.go translateOperations` |
| 평가 오류 | 설명 없음 | 실패 정책 nil → Fail, 오류가 거부 | 5·9 | `validator.go` v0.36.3 |
| paramRef 이름 지정 + 없음 | - | Get 오류(RuleError), action 무관 | 실습 제외 | `utils.go CollectParams` |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca25`·`kca25-other` |
| `01-deploy-base.yaml` | Deployment `web`(app: web, team: a)·`plain`(app: plain), replicas 1, pause:3.10 |
| `10-cpol-cap-nomsg.yaml` | ClusterPolicy `kca25-cap` 규칙 `cap`, 식 `object.spec.replicas <= 4`만 |
| `11-cpol-cap-msg.yaml` | 10 + validate.message·식 message |
| `12-cpol-cap-msgexpr.yaml` | 11 + messageExpression, 두 번째 식 latest 금지 |
| `13-cpol-tier-nohas.yaml` | `kca25-tier`, `object.metadata.labels['tier'] in [...]` |
| `14-cpol-tier.yaml` | `!has(object.metadata.labels.tier) || ...`, messageExpression |
| `15-cpol-scale.yaml` | `kca25-scale`, `request.operation != 'UPDATE' || object.spec.replicas >= oldObject.spec.replicas` |
| `16-cpol-frozen.yaml` | `kca25-frozen`, kca25·kca25-other, namespaceObject 라벨 `frozen` |
| `17-cpol-vars-bad.yaml` | `kca25-vars`, variables limit(→ base) · base 순서 |
| `18-cpol-vars.yaml` | variables base · limit 순서 |
| `19-cpol-pre-pattern.yaml` | `kca25-pre`, celPreconditions + validate.pattern |
| `20-cpol-pre.yaml` | celPreconditions `has(object.metadata.labels.team)` + validate.cel |
| `21-cm-limits.yaml` | 파라미터 ConfigMap `kca25-limits`(kca25, role: limits, maxReplicas "2") |
| `22-cpol-param-noaction.yaml` | `kca25-param`, paramKind ConfigMap, paramRef selector, parameterNotFoundAction 없음 |
| `23-cpol-param-deny.yaml` | 22 + parameterNotFoundAction Deny |
| `24-cpol-param-allow.yaml` | 22 + parameterNotFoundAction Allow |
| `25-cpol-gen-off.yaml` | `kca25-gen` 규칙 `max-five`, generate 없음 |
| `26-cpol-gen.yaml` | 25 + `cel.generate: true` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-128.md` |
| 시작 상태 | `./reset.sh`: Namespace 2개, Deployment web·plain, 정책 없음 |
| 판정 | `KCA_Q128_FILE=my-q128.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-128.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 최상위 `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 1줄, `name: kca25-cel`) → 실습 0~18 → reset → 시작 Deployment 확인 → 답안 apply(실패면 판정 생략) → webhook 반영 대기(판정 아님) → 문항 검증 명령 3개(정답 상태와 전체 일치) → 거부 요청 2개 종료값 1 따로 확인(문항 명령 밖) → `delete -f` → 음성 2개(풀이 파일일 때만) → reset |
| pass 수 | 학습자 답안 221(실습 204 + 과제 17), 패키지 SKIP 204, 풀이 파일 235(음성 14 포함) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q128_FILE 없음`(실습 판정 전 중단) |
| 문항과 다른 점 | 없음(문항 수정 안 함). 과제 명령 3개 = 문항 원문, 시작 상태 = 문항 지문 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| 정책 변경 반영 | webhook·VAP 반영까지 수 초, verify는 settle(판정 아님, 초과 WARN), 가이드는 「막힐 때」 다시 실행 |
| CEL과 DELETE | 실측: 실습 정책·생성된 VAP가 남아 있으면 Deployment 삭제가 `no such key: spec`로 거부, reset은 정책·VAP를 먼저 지운 뒤 Namespace 삭제 |
| 8단계 라벨 | 중간에 멈추면 `frozen` 라벨이 남음, `kubectl label namespace kca25-other frozen-` 또는 reset |
| 거부 종료값 | 거부 단계·정책 생성 거부·NotFound·음성 사본은 kubectl 종료값 1만 통과(`rc_deny`) |
| 다른 kind 클러스터 | setup이 경고만, 건드리지 않음 |
| v1.20 이상 | setup이 v1.19.2 고정·이미지 태그 확인 |

## L3 결과 (2026-12-08, colima, kind kca25)

| 단계 | 확인 | 실측 |
|---|---|---|
| 1·5·9 | 거부 메시지 YAML 인용 | 1 `'failed expression: …'`, 5 `''` 이중 인용, 9 `|-` 블록, 예상과 같음 |
| 1 등 | create 거부 머리글 | `error: failed to create deployment: admission webhook "validate.kyverno.svc-fail" denied the request:` |
| 정책 apply | 추가 경고 | `Warning: You are matching on replicas but not including the scale subresource in the policy.`(replicas를 읽는 정책 전부, 예상에 없던 출력) |
| 8 | namespaceObject 라벨 반영 | 라벨 직후 거부, 반영 대기 없음 |
| 9 | 순서 틀린 variables 정책 생성 | 생성됨, 타입 검사 경고 없음 |
| 11·13 | 정책 생성 거부 원문 | `path: spec.rules[0].validate..: celPrecondition can only be used with validate.cel`, `… cel.paramRef.parameterNotFoundAction is required` |
| 14 | 파라미터 없는 Namespace + Deny | `error in parameterized resource: no params found`로 거부 |
| 15 | 같은 경우 + Allow | `deployment.apps/big` 통과, kca25는 계속 `replicas 3 > 2 (kca25-limits)` |
| 16 | generate 없음 status | `{"generated":false,"message":""}`: 생략 메시지가 Ready 상태 갱신과 충돌해 기록 안 됨(admission controller 로그 `failed to update cluster policy status`, 재현 2회). verify는 빈 값·생략 메시지 둘 다 통과 |
| 16·18 | `-o name` 빈 목록 | 출력 없음(Codex 지적대로) |
| 17 | VAP 생성 조건·이름 | `generate: true`일 때만 `cpol-kca25-gen`·`cpol-kca25-gen-binding`, 바인딩 `["Deny"]`, 주인 `ClusterPolicy/kca25-gen`, 라벨 `app.kubernetes.io/managed-by: kyverno`, 정책명 그대로인 VAP 없음 |
| 17 | VAP 거부 머리글 | `deployments.apps "big" is forbidden: ValidatingAdmissionPolicy 'cpol-kca25-gen' with binding 'cpol-kca25-gen-binding' denied request: replicas 6 > 5` |
| 18 | VAP GC | 정책 삭제 뒤 대기 루프 안에 삭제, 같은 제출 통과 |
| 추가 | 정책 남은 상태 Deployment 삭제 | Kyverno 정책: `cap: 'expression ''object.spec.replicas <= 4'' resulted in error: no such key: spec'`로 거부. 생성된 VAP(operations CREATE·UPDATE·CONNECT·DELETE): `The deployments "deltest" is invalid: : ValidatingAdmissionPolicy … resulted in error: no such key: spec`로 거부(`qa/KCA_25_L3_extra.log`) |
| reset | 정책·VAP 먼저 삭제 | Namespace 삭제 정상, 실패 없음 |
| 과제 | 정답 상태 3개 | 문항 정답 상태와 같음, 음성 2개 FAIL 검출 |

## 근거

| ID | 내용 |
|---|---|
| D38 | Validate (1.19) CEL 절: 변수·파라미터·celPreconditions·VAP 생성 |
| D39 | Kubernetes CEL 문서: has()·없는 키 |
| D220 | v1.19.2 `pkg/engine/handlers/validation/validate_cel.go` |
| D225 | Kubernetes apiserver v0.36.3 `admission/plugin/policy/validating/validator.go` 메시지·오류 처리 |
| D181 | apiserver `patch.go`: PATCH → UPDATE admission |
| D179 | kubectl label |
| D221 | v1.19.2 `kyvernopolicy_checker.go` CanGenerateVAP(규칙 1개·validate.cel·generate true) |
| D222 | v1.19.2 `generate-vap.go` VAP 이름 `cpol-`·바인딩 `-binding`·status 메시지 |
| D223 | v1.19.2 `admissionpolicy/utils.go` CollectParams(요청 Namespace·selector·Deny) |
| D224 | v1.19.2 `toggle.go` generateValidatingAdmissionPolicy 기본 true |
| D226 | v1.19.2 `cmd/kyverno/main.go` admissionpolicygenerator 시작 |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_25_steps.json` (`exp` = L3 2026-12-08 실제 출력) |
| 출력 수집 | `../_tools/guide_walk.py KCA_25 legacy` → `out/KCA_25-legacy.json`, setup 출력 `out/KCA_25-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_25_guide_build.py` (수집 출력의 명령이 steps.json과 같을 때만 실제 출력, 아니면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_25`) |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
