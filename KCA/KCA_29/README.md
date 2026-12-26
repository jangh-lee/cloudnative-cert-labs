# KCA 29 실습 PolicyException

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2, values `01-values.yaml`)·Kyverno CLI v1.19.2(Git commit e63308f) 단일, v1.20 이상 설치 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D6 Policy Exceptions, 레거시 `kyverno.io/v2` PolicyException만(`policies.kyverno.io` 유형 제외) |
| 클러스터 | kind `kca29` (0~9단계), 10단계·과제는 로컬 CLI만 |
| kubeconfig | `~/.kca-lab/kca29.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca29`·topic `polex`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Helm values | `features.policyExceptions.enabled: true`, `namespace: kca29-exceptions` → `--enablePolicyException=true`·`--exceptionNamespace=kca29-exceptions`(setup이 확인, 다르면 중단) |
| Namespace | `kca29`(워크로드·3단계 Namespace 밖 예외), `kca29-exceptions`(예외 Namespace), 둘 다 라벨 `lecture.kca/lab: kca29` |
| 처음 상태 | setup·reset: 빈 Namespace 2개, 실습 정책·예외 없음 |
| 제출 | 7단계 Pod `tool-debug`만 실제 생성, 나머지 Pod·Deployment는 `--dry-run=server` |
| 이미지 | `registry.k8s.io/pause:3.10` |
| 지원 | macOS(bash 3.2·zsh에서 `source`)·Linux, Docker 4GiB 이상 |
| kubectl | 기준 v1.35.8, 허용 1.34~1.36(밖이면 setup 경고), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| kyverno | 정확히 1.19.2, 순서 `KCA_KYVERNO` → `~/.kca-lab/bin/kyverno` → PATH, 없으면 setup 경고·env.sh는 kyverno만 미지정·verify 중단 |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-08: `qa/KCA_29_L3_{setup,walk,verify,verify_answer,verify_pkg,teardown}.log`, 풀이 pass=136·답안 pass=122·패키지 SKIP pass=117 모두 fail 0, 가이드 출력 = 실측 수집본 |
| L3 2026-12-26 | colima·kind, KCA_SKIP_INOTIFY=1, CLI 버전 확인 줄 수정 뒤 verify 풀이 pass=136 fail=0. 로그 `qa/KCA_29_L3_verify_2026-12-26.log` |
| 슬라이드 장 | 2026-12-08 덱 `revised/KCA_29` 45장 data-id 대조: steps.json 12단계·README 슬라이드 열·가이드 고정 카드(S05×2·S06·S07×2·S31·과제 S32·S33·S43·덱 미사용 2)·문제 해결 S34, 가이드 재빌드(L3 수집본 출력 유지, 과제 pass=122·SKIP pass=117 = L3 로그) |
| 07·11·14·23강과 연결 | 07강 플래그 → 0단계, 11강 exclude → 2단계, 14강 리포트 skip → 7단계, 23강 autogen 규칙 이름 → 4·5단계 |
| 30강으로 | 규칙별 실패·통과 횟수를 숫자로 보기 |
| 범위 제외 | `policies.kyverno.io` PolicyException(CEL), 예외 `background: false`·match.subjects(클러스터 동작 판단 보류), `exceptionNamespace: "*"` |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## Kyverno CLI v1.19.2

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/aarch64/arm64/'); F=kyverno-cli_v1.19.2_${OS}_${ARCH}.tar.gz; U=https://github.com/kyverno/kyverno/releases/download/v1.19.2
mkdir -p ~/.kca-lab/bin && (D="$(mktemp -d)" && cd "$D" && { curl -fsSLO "$U/$F" && curl -fsSLO "$U/checksums.txt" && grep "  $F\$" checksums.txt | shasum -a 256 -c && tar -xzf "$F" kyverno && chmod +x kyverno && mv kyverno ~/.kca-lab/bin/kyverno; }; r=$?; cd / && rm -rf "${D:?}"; exit $r)
~/.kca-lab/bin/kyverno version
```

| 파일 | sha256 (`checksums.txt` v1.19.2) |
|---|---|
| `kyverno-cli_v1.19.2_darwin_arm64.tar.gz` | `7915c03c613c22363a100adb3da8d06f2e2626d9d21a98b97f921795ffdc536f` |
| `kyverno-cli_v1.19.2_darwin_x86_64.tar.gz` | `b645654ab8e65bd4aa64de9228e274b388bab19b3404a4e9af70174b3d5ad230` |
| `kyverno-cli_v1.19.2_linux_arm64.tar.gz` | `250f2a02f143d5c6425e686b13c130d3a3ba7372dba6a7210d599d1b0dd12e92` |
| `kyverno-cli_v1.19.2_linux_x86_64.tar.gz` | `357eaf1df8bc24ddd5a73979fadeaae6a032e8710f11af264229756e4956bf4a` |

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검(kyverno는 경고만) → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치(`-f 01-values.yaml --reset-values`, helm 재시도 2회)·이미지 태그 확인 → 예외 플래그 2개 확인(다르면 중단) → 정책·예외 webhook 구성 등록 + 서버 dry-run 대기 → reset과 같은 처음 상태 |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl·kyverno(PATH 앞) 지정, 실습 폴더로 이동, 클러스터 확인 실패 시 환경 미변경 |
| `./verify.sh` | kyverno 1.19.2 확인 → reset 후 0~10단계 자동 실행·판정 → 과제 KCA-D6-017 답안(`KCA_Q017_FILE` → `answer/kca29-exception.yaml` → 풀이) 판정, 풀이면 음성 사본 4개 |
| `./reset.sh` | Kyverno 준비 확인 → 두 Namespace 실습 라벨 확인 → 실습 정책 이름(`kca29-no-privileged`·`kca29-psa-baseline`)이 있으면 실습 라벨 확인 → 실습 외 리소스(이 회차 라벨이 아닌 객체, 기본 SA·root CA·이벤트·Kyverno 보고서 제외) 있으면 아무것도 지우지 않고 중단 → 라벨 ClusterPolicy → 라벨 PolicyException(전체 Namespace) → Namespace 2개 삭제 → 처음 상태 |
| `./teardown.sh` | 소유 표식 일치 클러스터, 전용 kubeconfig·로컬 id 파일만 삭제(`~/.kca-lab/bin`·`answer/` 유지) |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | admission controller args, `helm get values`, Namespace, `get policyexceptions -A` | `--enablePolicyException=true`·`--exceptionNamespace=kca29-exceptions`, values 4줄, Namespace 2개, `No resources found` | - | S10 |
| 1 | `10-cpol-no-privileged.yaml` → 세대·autogen → `20` Pod·`21` Deployment dry-run | `gen=1 autogen=[autogen-no-privileged autogen-cronjob-no-privileged]`, Pod `no-privileged`·Deployment `autogen-no-privileged` 거부 | 적용 전 | S12 |
| 2 | `11-cpol-no-privileged-exclude.yaml` → 세대·autogen → 20·21 → `10` 다시 | `gen=2 autogen=[]`, 둘 다 `created (server dry run)`, `gen=3` autogen 복구 | 적용 후 (1 ↔ 2) | S14 |
| 3 | `30-polex-wrong-ns.yaml`(Namespace kca29) → 목록 → 20 → 삭제 | created + `Warning: PolicyException resource namespace must match the defined namespace.`, `kca29 tool-wrong-ns`, Pod 거부 그대로 | 적용 전 | S16 |
| 4 | `31-polex-tool.yaml`(kca29-exceptions, ruleNames `no-privileged`) → 20·21 | Pod 통과, Deployment `autogen-no-privileged` 거부 | 적용 후 (3 ↔ 4) | S19 |
| 5 | `32-polex-tool-autogen.yaml`(+ `autogen-no-privileged`) → 21 → 세대 | Deployment 통과, `gen=3` 그대로 | 적용 후 (4 ↔ 5) | S20 |
| 6 | 32 삭제 → `33-polex-purpose.yaml`(conditions purpose) → 20·`22`(라벨 없음)·`23`(batch) | debug 통과, 라벨 없음(조건 치환 오류 → 예외 건너뜀)·batch 모두 `no-privileged` 정책 거부(규칙 결과 error 아님) | - | S23 |
| 7 | `20` 실제 생성 → 리포트 결과 → 요약 | `no-privileged skip`, `exceptions=tool-purpose`, `message=rule is skipped due to policy exceptionskca29-exceptions/tool-purpose`, `pass=0 fail=0 skip=1` | - | S25 |
| 8 | `12-cpol-psa-baseline.yaml` → `24`(hostNetwork) | `host namespaces` 거부 | 적용 전 | S27 |
| 9 | `40-polex-psa.yaml`(Host Namespaces 제어) → 24·`25`(+ NET_ADMIN) | net-tool 통과, net-tool-admin `non-default capabilities`만 남아 거부 | 적용 후 (8 ↔ 9) | S28 |
| 10 | `kyverno apply --exceptions 30` / `--exceptions 31` + 20·21 | `skip: 1` rc=0(Namespace 안 봄) / Deployment failed `fail: 1 … skip: 1` rc=1 | 적용 후 (3 ↔ 10) | S30 |
| 과제 | `answer/kca29-exception.yaml` (풀이 `exams/items/KCA-D6-017.solution.yaml`, 학습자용 공개 저장소에는 포함하지 않음) | 문항 정답 상태 2개와 전체 일치 | - | S32·S33 |
| 자료 받기 | `git clone` | `cd cloudnative-cert-labs/KCA/KCA_29 && ls` 파일 목록 | - | S06 |
| 자료 받기 대안 | `git clone` | 같은 파일 목록 | - | 덱 미사용 |
| 도구 확인 | Docker·kind·helm·`~/.kca-lab/bin/kubectl` v1.35.8 | 버전 4줄 | - | S05 (실습 전제 표, 출력 없음) |
| CLI 설치 | Kyverno CLI v1.19.2 → `~/.kca-lab/bin/kyverno` | `: OK`, `Version: 1.19.2` | - | S05 (실습 전제 표 CLI 행) |
| setup·env·reset | `./setup.sh` → `source ./env.sh` / `./reset.sh` | `준비 완료: kca29 (Kyverno v1.19.2, 예외 Namespace kca29-exceptions)` / `초기화 완료: kca29, …` | - | S07 |
| 결과 비교 | 가이드 결과 표 | 항목 9행·문서·v1.19.2 동작 대조 2행 | - | S31 (시뮬레이션, 1~5단계 10칸 중 8칸 실측) |
| 전 단계 판정 | `./verify.sh`(답안 없음) | `SKIP`·`RESULT pass=117 fail=0` | - | 덱 미사용 |
| 진단 | 「알려진 문제」·가이드 문제 해결 | - | - | S34 |
| 정리 | `./reset.sh`·`./teardown.sh` | `초기화 완료`·`정리 완료` | - | S43 |

## 결과표

| 항목 | 결과 | 단계 |
|---|---|---|
| 활성화 | Helm `features.policyExceptions` → admission controller 플래그 2개 | 0 |
| exclude | 정책 세대 +1, exclude names → autogen 규칙 없음(Deployment 검사도 사라짐) | 2 |
| Namespace 밖 예외 | 경고와 함께 생성, 색인 안 됨(거부 그대로) | 3 |
| ruleNames | Pod 규칙 이름만이면 Deployment는 autogen 규칙으로 거부, autogen 이름 추가로 통과 | 4~5 |
| 정책 불변 | 예외는 정책 세대를 바꾸지 않음 | 5 |
| conditions | match 뒤 평가, 변수 치환 실패면 그 예외만 건너뜀 | 6 |
| 리포트 | `skip`, `properties.exceptions` = 예외 이름, 메시지 = `Namespace/이름` | 7 |
| podSecurity | 지정 제어만 제외, 남은 위반은 거부 | 8~9 |
| CLI | `--exceptions` 예외는 Namespace 검사 없음 | 10 |

| 항목 | 문서 (1.19) | v1.19.2 소스·CLI | 단계 | 근거 |
|---|---|---|---|---|
| Namespace 밖 예외 | 플래그로 허용 Namespace 지정만 안내 | 웹훅은 경고만(`namespacesDontMatch`), 예외 색인은 exceptionNamespace 목록만 | 3 | D248, D249, D250 |
| skip 메시지 | 예시 공백 있음 | `"rule is skipped due to policy exceptions"+keys` 공백 없음 | 7 | `validate_resource.go`, CLI |
| exclude names | - | `CanAutoGen`: match·exclude에 names·selector 있으면 autogen 없음 | 2 | `autogen.go`, D14 |
| conditions 오류 | 조건 충족 시 적용 | `CheckAnyAllConditions` 오류면 `continue`(예외 건너뜀) | 6 | D251 |
| autogen 색인 | autogen 이름을 함께 쓰라고 안내 | `buildRuleIndex`: 규칙 이름별 `Contains`(wildcard) 일치만 색인 | 4~5 | D247, D250 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca29`·`kca29-exceptions` |
| `01-values.yaml` | setup용 Helm values, `features.policyExceptions` enabled·namespace |
| `10-cpol-no-privileged.yaml` | ClusterPolicy `kca29-no-privileged` 규칙 `no-privileged`, Pod containers `=(privileged): "false"`, Enforce·background |
| `11-cpol-no-privileged-exclude.yaml` | 10 + exclude Namespace kca29·names `tool*` |
| `12-cpol-psa-baseline.yaml` | `kca29-psa-baseline` 규칙 `baseline`, podSecurity baseline·latest, Namespace kca29 |
| `20-pod-tool-debug.yaml` | Pod `tool-debug`(purpose: debug, privileged) |
| `21-deploy-tool.yaml` | Deployment `tool`(template privileged) |
| `22-pod-tool-scan.yaml` | Pod `tool-scan`(purpose 없음, privileged) |
| `23-pod-tool-batch.yaml` | Pod `tool-batch`(purpose: batch, privileged) |
| `24-pod-net-tool.yaml` | Pod `net-tool`(hostNetwork) |
| `25-pod-net-tool-admin.yaml` | Pod `net-tool-admin`(hostNetwork + NET_ADMIN) |
| `30-polex-wrong-ns.yaml` | PolicyException `tool-wrong-ns`, Namespace kca29 |
| `31-polex-tool.yaml` | `tool-privileged`(kca29-exceptions), ruleNames `no-privileged`, Pod·Deployment, kca29, `tool*` |
| `32-polex-tool-autogen.yaml` | 31 + `autogen-no-privileged` |
| `33-polex-purpose.yaml` | `tool-purpose`, Pod·kca29, conditions `{{ request.object.metadata.labels.purpose }}` Equals debug(`|| ''` 없음) |
| `40-polex-psa.yaml` | `net-tool-hostns`, `kca29-psa-baseline`·`baseline`, `net-tool*`, podSecurity `Host Namespaces` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D6-017.md` |
| 답안 | `answer/kca29-exception.yaml`(실습 폴더, reset·teardown이 지우지 않음) 또는 `KCA_Q017_FILE=<경로>`(호출 위치 → 실습 폴더 순, 절대 경로) |
| 클러스터 | 사용 안 함(문항 검증 명령이 임시 폴더에 정책·리소스를 만들어 `kyverno apply --exceptions`) |
| verify 순서 | 실습 0~10 → 문항 검증 명령 2개(문항 원문, 정답 상태와 전체 일치·`rc=1` 줄 하나) → 음성 4개(풀이 파일일 때만) |
| pass 수(L1 모의) | 학습자 답안 122(실습 117 + 과제 5), 패키지 SKIP 117, 풀이 파일 136(음성 14 포함) |
| 가이드 판정 카드 | 학습자 답안 기준(`answer/kca29-exception.yaml`, pass=122), 음성 검사 표시 안 함 |
| 지정 파일 없음 | `STOP: KCA_Q017_FILE 없음`(실습 판정 전 중단) |
| 문항과 다른 점 | 없음(문항 수정 안 함). 과제 명령 2개 = 문항 원문, 정답 상태 = CLI v1.19.2 실행 결과 |
| 문항 확인 사항 | 문항 지문 「verify.sh에서는 `KCA_Q017_FILE`로 바꿀 수 있음」·예외 Namespace `kca29-exceptions` = 이 실습 Helm values와 일치 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| 정책·예외 변경 반영 | webhook·예외 색인 반영까지 수 초, verify는 settle(판정 아님, 초과 WARN), 3단계는 10초 기다린 뒤 거부 판정 |
| deprecated 경고 | `kyverno.io/v1 ClusterPolicy`·`kyverno.io/v2 PolicyException`(API 서버)·`kyverno.io/v2beta1 PolicyException`(webhook, L3 실측) 경고는 정상, 가이드·verify 판정에서 제외 |
| 거부 종료값 | 거부 단계는 kubectl 종료값 1만 통과(`rc_deny`), 음성 사본은 `rc=1` 줄만 통과 |
| 7단계 리포트 | 생성까지 최대 2분, 명령 안 대기 루프(60회 × 2초), 시간 초과면 출력 불일치로 FAIL |
| 실제 생성 Pod | `tool-debug`(privileged) 한 개, reset이 Namespace째 삭제 |
| 다른 kind 클러스터 | setup이 경고만, 건드리지 않음 |
| v1.20 이상 | setup이 v1.19.2 고정·이미지 태그 확인, CLI는 정확히 1.19.2만 |

## L3 확인 결과

| 단계 | 확인 | L3 실측(2026-12-08) | 예상과 |
|---|---|---|---|
| 0 | args·`helm get values` | `--enablePolicyException=true`·`--exceptionNamespace=kca29-exceptions` 2줄, `USER-SUPPLIED VALUES:` + 4줄 | 같음 |
| 1·2 | `status.autogen` 반영 | apply 직후 `gen=1 …`·`gen=2 autogen=[]`·`gen=3 …`, settle WARN 0 | 같음 |
| 2 | exclude 정책 추가 경고 | `configured` + deprecated 경고만 | 같음 |
| 3 | 생성 경고 문구·순서(터미널) | `Warning: kyverno.io/v2 PolicyException is deprecated …` → `Warning: PolicyException resource namespace must match the defined namespace.` → `Warning: kyverno.io/v2beta1 PolicyException is deprecated …` → `policyexception.kyverno.io/tool-wrong-ns created`, 종료값 0 | 같음(webhook v2beta1 경고 있음) |
| 3 | Namespace 밖 예외의 Pod | 생성 직후(walk)와 10초 뒤(verify) 모두 `no-privileged` 거부, 종료값 1 | 같음 |
| 3·6 | delete 출력 | `… deleted from kca29 namespace`, `… deleted from kca29-exceptions namespace` | 같음 |
| 4·5 | Deployment 규칙 | ruleNames `no-privileged`만이면 `autogen-no-privileged` 거부, 추가 뒤 통과 | 같음 |
| 6 | 라벨 없는 Pod | 정책 거부 메시지만, `variable substitution failed` 없음 | 같음 |
| 7 | 리포트 | `skip`, `exceptions=tool-purpose`, `rule is skipped due to policy exceptionskca29-exceptions/tool-purpose`, `pass=0 fail=0 skip=1` | 같음 |
| 8·9 | podSecurity 메시지 | `baseline: 'Validation rule ''baseline'' failed. …'`, 9c는 `non-default capabilities` 하나 | 같음 |
| 10·과제 | CLI 출력 | steps.json 예상 출력과 문자 단위 일치, 과제 정답 상태 = 문항 원문 | 같음 |
| 가이드 | 출력 상자 | 실측 수집본, kubectl 경고 줄은 터미널 순서대로 결과 줄 앞(빌더에서 정렬) | - |

## 검증 기록

| 수준 | 일자 | 내용 |
|---|---|---|
| CLI 실측 | 2026-12-02·07 | Kyverno CLI v1.19.2 darwin_arm64(checksums OK): 실습 정책·리소스·예외 15조합(Pod skip·Deployment autogen fail·exclude autogen 없음·Namespace 밖 예외 CLI skip·conditions 라벨 없음 fail·podSecurity 제어 예외), 10단계·과제 출력 |
| L1 | 2026-12-07 | `bash -n`(bash 3.2) 6개·`zsh -n` env.sh, 실행 권한 6개, YAML 16개+풀이 파싱(ruby YAML), steps.json 명령 43개 = verify 명령, 과제 명령 = 문항 원문 |
| env.sh | 2026-12-07 | bash·zsh: kubeconfig 없으면 rc=1, PATH·폴더·KUBECONFIG 그대로, 함수 남지 않음 |
| UI | 2026-12-07 | `guide_ui_test.mjs` 17/17, 스크린샷 `qa/screens/KCA_29/` |
| L3 | 2026-12-08 | 잠금 `KCA_29-lab`, colima(inotify 512): setup rc=0 → guide_walk 12단계(43개 명령 출력 = steps.json 예상 출력) → verify 풀이 pass=136·`answer/` 학습자 답안 pass=122·zip 해제본 pass=117(과제 SKIP) 모두 fail 0·WARN 0 → teardown rc=0. 로그 `qa/KCA_29_L3_*.log` |
| 가이드 | 2026-12-08 | 실측 출력으로 재빌드, UI 17/17, `package.sh KCA_29` publish_check fail=0 |

## 근거

| ID | 내용 |
|---|---|
| D246 | Policy Exceptions (1.19) Legacy 절 |
| D55 | Configuring Kyverno (1.19) 플래그 |
| D111 | chart 3.9.2 `_helpers.tpl` features → 플래그 |
| D247 | v1.19.2 `policy_exception_types.go` Contains·Validate |
| D248 | v1.19.2 `pkg/validation/exception/validate.go` 경고 문자열 |
| D249 | v1.19.2 `pkg/webhooks/exception/validate.go` |
| D250 | v1.19.2 `pkg/controllers/exceptions/controller.go` 색인 |
| D251 | v1.19.2 `pkg/engine/utils/exceptions.go` match·conditions |
| D252 | v1.19.2 `validate_pss.go` podSecurity 예외 |
| D14 | Autogen (1.19) |
| D200 | v1.19.2 `pkg/autogen/v1/rule.go` |
| D141 | v1.19.2 `pkg/utils/report/results.go` exceptions 속성 |
| D227 | Kyverno CLI (1.19) |
| D229 | v1.19.2 CLI `main.go` 종료 코드 |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_29_steps.json` (`exp` = 예상 출력, L3 뒤 실제 출력으로 갱신) |
| 출력 수집 | `KCA_Q017_FILE=<풀이> ../_tools/guide_walk.py KCA_29 legacy` → `out/KCA_29-legacy.json`, setup 출력 `out/KCA_29-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_29_guide_build.py` (수집 출력의 명령이 steps.json과 같을 때만 실제 출력, 아니면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_29`) |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
