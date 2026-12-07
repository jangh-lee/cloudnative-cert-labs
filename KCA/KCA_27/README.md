# KCA 27 실습 Kyverno CLI test

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno CLI v1.19.2 릴리스 바이너리(Git commit e63308f) 단일, v1.20 이상 사용 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D3 Kyverno CLI · test |
| 클러스터 | 없음(0~9단계·과제 전부 로컬 파일) |
| 클러스터 판단 | `kyverno test` v1.19.2 플래그에 `--cluster` 없음(전역 `--kubeconfig`만), 리소스·apiCall 응답·userinfo·변수 모두 테스트 파일로 받음 → kind·kubectl·kubeconfig 불필요 |
| 격리 | `~/.kube/config`·현재 context·helm 설정 미변경, 실습 중 만드는 파일은 실습 폴더 `out/`, 과제 검증·음성 사본은 `mktemp -d` 임시 폴더(끝나면 삭제) |
| 로컬 파일 | 0·8·9단계 `out/owner`·`out/ci`·`out/none`(reset·teardown이 `out/` 삭제), 과제 `answer/kca27-test.yaml`(삭제 안 함) |
| 지원 | macOS(bash 3.2·zsh에서 `source`)·Linux, CLI arm64·x86_64 |
| 검증 | L3 2026-12-02 fail 0(`qa/KCA_27_L3_*.log`, 가이드 출력 = guide_walk 수집본 `_tools/out/KCA_27-legacy.json`), L1 2026-12-02 (아래 「검증 기록」) |
| 26강과 연결 | 26강 `kyverno apply` 결과·종료 코드 → 오늘 기대 결과를 `kyverno-test.yaml`로 고정 |
| 28강으로 | JMESPath 식 하나만 따로 시험(`kyverno jp`) |
| 범위 제외 | `kyverno jp`(28강), `-o json`·`junit`, `--test-case-selector`, git 저장소 테스트, CEL 정책 유형, `exceptions`·`clusterResources` |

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
| `source ./env.sh` | kyverno v1.19.2 확인 → 실습 폴더로 이동 → PATH 앞, 확인 실패 시 PATH·함수·현재 폴더·셸 변수 미변경(함수 지역 변수), KUBECONFIG 미변경 |
| `./setup.sh` | OS·kyverno 버전 점검 → `out/` 정리, 클러스터 만들지 않음(선택) |
| `./verify.sh` | `out/` 삭제 후 0~9단계 자동 실행·판정, 과제 KCA-D3-018 판정, 풀이 파일이면 음성 사본 2개 |
| `./reset.sh` | `out/` 삭제 |
| `./teardown.sh` | `out/` 삭제(`~/.kca-lab/bin/kyverno`·`answer/` 유지) |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 클러스터 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|---|
| A2 | 릴리스 tarball·`checksums.txt` | `...tar.gz: OK`, `Version: 1.19.2` | 없음 | - | S05 |
| 0 | `out/owner/`(10·11 + 30 → `kyverno-test.yaml`) `kyverno test out/owner` | 열 `ID`·`REASON`, `v1/Pod/kca27/app1`, `5 tests passed and 0 tests failed` rc=0 | 없음 | - | S10·S11 |
| 1 | `kyverno test . -f 30 --detailed-results` | MESSAGE 열, noowner `Pass`·`validation error: owner label required` | 없음 | - | S13 |
| 2 | 31 (deny 규칙 skip 기대) | `Fail`·`Want skip, got pass`·`validation rule 'deny-default' passed.` rc=1 | 없음 | 기대 pass ↔ skip (0 ↔ 2) | S15 |
| 3 | 32 / `--fail-only` | `Want pass, got fail`, `2 tests passed and 1 tests failed`, `Error: 1 tests failed` rc=1 / `1 out of 3 tests failed`, `Aggregated Failed Test Cases :` rc=1 | 없음 | - | S17 |
| 4 | 33 / 34 (`userinfo: 14`) | 기대 fail → `Pass`·`Ok` / 기대 fail 그대로 `Pass`·`Excluded` rc=0 | 없음 | 적용 후 (userinfo 없음 ↔ cluster-admin) | S20 |
| 5 | 36 (variables 없음) / 35 (`variables: 16`, `patchedResources: 17`) | 표 없음 `0 tests passed and 0 tests failed` rc=0 / `mutated Pod/app1 in namespace kca27` `1 tests passed` rc=0 | 없음 | 적용 후 (variables) | S21·S22 |
| 6 | 37 (`generatedResource: 21`, `cloneSourceResource: 20`) | RESOURCE `/shared-cfg` `Pass`·`Ok` rc=0 | 없음 | - | S24 |
| 7 | 39 / 38 (`apiCallResponses`) | `Want fail, got error` rc=1 / `LoadBalancer already exists: 1` `Pass` rc=0 | 없음 | 적용 후 (apiCallResponses) | S25·S26 |
| 8 | `out/ci/pods`·`out/ci/team/cm` → `kyverno test out/ci` / `out/ci/deny` 추가 | 표 2개 `6 tests passed and 0 tests failed` rc=0 / 표 3개 `6 tests passed and 1 tests failed` rc=1 | 없음 | 적용 후 (실패 폴더 추가) | S28·S29 |
| 9 | `out/none` / `--require-tests` | `No test yamls available` rc=0 / `Error: no tests found` rc=1 | 없음 | - | S31 |
| 과제 | `answer/kca27-test.yaml` (풀이 `exams/items/KCA-D3-018.solution.yaml`, 공개 zip 제외) | 문항 정답 상태 11줄 | 없음 | - | S33·S34 |
| 자료 받기 | `KCA_27_lab.zip` | `cd KCA_27 && ls` 파일 목록 | 없음 | - | S06 |
| setup·env·reset | `./setup.sh` → `source ./env.sh` → `kyverno version` / `./reset.sh` | `준비 완료: 클러스터 없음`, `Version: 1.19.2` / `초기화 완료: 로컬 out/ 삭제` | 없음 | - | S07 |
| 결과 비교 | 가이드 결과 표 | 테스트 파일별 REASON·요약·종료 코드 | 없음 | - | S32 |
| 진단 | 「알려진 문제」·가이드 문제 해결 | - | 없음 | - | S35 |
| 정리 | `./reset.sh`·`./teardown.sh` | `out/`만 삭제 | 없음 | - | S45 |

## 문서와 다른 v1.19.2 동작

| 항목 | 1.19 문서 | v1.19.2 실행 | 단계 |
|---|---|---|---|
| deny 규칙 결과 | 결과 설명: deny 규칙은 pass 불가, skip 가능 | 조건 거짓이면 pass(`validateDeny` RulePass, D148) → skip 기대는 `Want skip, got pass` | 2 |
| exclude 리소스 | 결과 설명: exclude에 걸리면 skip, 예시도 skip 기대 + `Excluded` | 규칙 응답 없음 → 기대값(fail 포함)과 비교 없이 `Pass`·`Excluded`, 내부 Skip 집계·요약은 passed(D235·D234) | 4 |
| 결과 표 | 예시 형식이 섞임: `#`·RESULT만(`default/Pod/<name>`), `ID`·`REASON`(`Pod/myapp-pod`), 일부 `v1/Secret/<ns>/<name>` | 항상 `ID`·`POLICY`·`RULE`·`RESOURCE`·`RESULT`·`REASON`, RESOURCE `v1/Pod/<ns>/<name>` | 0 |

## 실측 동작

| 항목 | v1.19.2 실행 | 단계 |
|---|---|---|
| RESULT 열 | 기대와 실제 일치 여부, 실제 판정은 `--detailed-results` MESSAGE | 1 |
| variables 없음(이 예제 mutate) | `{{ request.cc }}`가 null로 치환(`-v 4` 로그 `value=null`) → 결과 행 없음 `0 tests passed and 0 tests failed` rc=0. 소스 해석: patchedResources 비교에서 기대 리소스를 못 찾으면(`not found in manifest`) 그 행·집계를 건너뜀(output.go 114행, D235). `--require-tests`로는 못 잡음 → 요약 수 확인 | 5 |
| 생성 리소스 행 | RESOURCE 열 `/shared-cfg`(apiVersion·kind·Namespace 빈 표시), 값이 다르면 `Resource diff` | 6 |
| 하위 폴더 | 폴더마다 표, ID는 표마다 1부터, 요약은 합산(D238) | 8 |
| `Error:` 줄 | 표준 오류, 요약 다음(가이드는 터미널 순서로 rc 앞) | 2·3·7·8·9 |

## 파일

| 파일 | 내용 |
|---|---|
| `10-cpol-owner.yaml` | `kca27-owner`: `need-owner`(pattern `owner: "?*"`), `deny-default`(Namespace `default`면 deny) |
| `11-pods.yaml` | Pod `kca27/app1`(owner), `kca27/noowner`(라벨 없음), `default/stray`(owner) |
| `12-cpol-cm-guard.yaml` | `kca27-cm-guard` 규칙 `admin-only` ConfigMap `deny: {}`, exclude clusterRoles `cluster-admin` |
| `13-cm.yaml` | ConfigMap `kca27/app-cfg` |
| `14-userinfo-admin.yaml` | `UserInfo` clusterRoles `cluster-admin` |
| `15-cpol-cc.yaml` | `kca27-cc` 규칙 `add-cc` mutate annotation `cost-center: "{{ request.cc }}"` |
| `16-values.yaml` | `Values` globalValues `request.cc: cc-100` |
| `17-app1-patched.yaml` | mutate 후 기대 `app1`(annotation `cost-center: cc-100`) |
| `18-cpol-gen.yaml` | `kca27-ns-setup` 규칙 `copy-cfg` Namespace → ConfigMap `shared-cfg` clone(`platform`) |
| `19-ns.yaml` | Namespace `team-x` |
| `20-src-cm.yaml` | clone 원본 `platform/shared-cfg` |
| `21-gen-cm.yaml` | 생성 기대 `team-x/shared-cfg` |
| `22-cpol-lb.yaml` | `kca27-lb` 규칙 `one-lb` apiCall(LoadBalancer 수) ≥ 1이면 deny |
| `23-svc.yaml` | Service `kca27/edge` LoadBalancer |
| `30-test-owner.yaml` | 10 + 11, 결과 항목 4개(행 5개) |
| `31-test-deny-skip.yaml` | `deny-default` app1 skip 기대 |
| `32-test-regress.yaml` | noowner pass 기대(틀린 값) |
| `33-test-cm.yaml` | 12 + 13, fail 기대 |
| `34-test-cm-admin.yaml` | 33 + `userinfo: 14-userinfo-admin.yaml` |
| `35-test-mutate.yaml` | 15 + 11, `variables: 16`, `patchedResources: 17` |
| `36-test-mutate-novars.yaml` | 35에서 variables 줄 제거 |
| `37-test-gen.yaml` | 18 + 19, `generatedResource: 21`, `cloneSourceResource: 20` |
| `38-test-lb.yaml` | 22 + 23, `apiCallResponses` urlPath `/api/v1/namespaces/kca27/services` |
| `39-test-lb-noapi.yaml` | 38에서 apiCallResponses 제거 |

| 배치 | 이유 |
|---|---|
| 평면 파일 + `out/` 폴더 생성 | `package.sh`가 실습 폴더 최상위 파일만 담음 → 하위 폴더 테스트는 0·8단계 명령이 `out/`에 `kyverno-test.yaml`로 복사해 만듦 |
| 1~7단계 `-f` | 같은 폴더의 테스트 파일 여러 개를 이름으로 골라 실행 |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D3-018.md` |
| 답안 순서 | `KCA_Q018_FILE`(호출 위치 → 실습 폴더 기준 또는 절대 경로) → `answer/kca27-test.yaml` → `../../exams/items/KCA-D3-018.solution.yaml` → 없으면 SKIP |
| 지정 파일 없음 | `STOP: KCA_Q018_FILE 없음`(실습 판정 전 중단) |
| 구조 확인 | 초기화 전, `apiVersion: cli.kyverno.io/v1alpha1`·`kind: Test` 문서 1개 |
| 판정 | 문항 검증 명령 2개(문항 원문 그대로), 정답 상태 줄: `rc=N`은 `rc=`로 시작하는 줄이 하나·값 일치, `Test Summary: ...`는 한 줄 전체, `!`는 없어야 함, 나머지는 포함 |
| 0~9단계 판정 | 결과 행은 정책·규칙·리소스·RESULT·REASON(·MESSAGE 앞부분)이 맞는 줄이 정확히 1개, `Test Summary:` 줄 정확히 1개·값 일치, `rc=` 줄 정확히 1개 |
| 음성 사본 | 전용 임시 폴더의 `negative.yaml`: ① `variables:` 줄 삭제 → 검증 1 `3 tests passed and 1 tests failed`·`Excluded` rc=1 ② `patchedResources:` 줄 삭제 → 검증 2 `Resource diff` 없음·`4 tests passed and 1 tests failed` rc=1, 둘 다 정답 상태와 다름 확인 |
| 틀린 답안 확인 | 문항 작성 때 만든 오답 4종 FAIL(variables 누락 9·patchedResources 누락 2·legacy pass 4·noteam 누락 1), resources 이름만 PASS |
| 실습 YAML과 풀이 | 라벨(owner vs team), mutate 대상(annotation `cost-center` vs label `tier`), preconditions(실습 없음 vs 풀이 `request.operation`), 정책·파일 이름 모두 다름 |
| 문항과 다른 점 | 검증 명령·정답 상태는 문항 원문과 같음(문항 수정 안 함). 문항 판정은 출력 전체 줄 대조라 문구를 정책·규칙·리소스 행에 묶지 않음, 검증 명령은 `mktemp -d` 실패 시에도 다음 명령 진행(아래 「문항 개선 제안」) |
| out/ 안 답안 | `STOP`(초기화가 `out/` 삭제) |

## 문항 개선 제안 (KCA-D3-018, 수정 안 함)

| 항목 | 제안 |
|---|---|
| 검증 명령 임시 폴더 | `d="$(mktemp -d)" || exit 1` 처럼 생성 실패 시 중단(현재는 `d`가 비면 `/kyverno-test.yaml` 쓰기 시도 후 실패, `rm`은 `${d:?}`로 안전) |
| 판정 범위 | 정답 상태가 출력 전체 문자열 포함이라 `preconditions not met`이 `legacy` 행인지까지는 묶지 않음(요약 수·rc로 보완됨) |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| deprecated 경고 | 진행 줄 사이 `  Warning: <파일>: kyverno.io/v1 ClusterPolicy is deprecated ...`(앞 공백 2칸), 가이드·verify 판정에서 제외 |
| 색 코드 | 파이프로 받아도 머리 행에 ANSI 색 코드 → 가이드·verify 모두 `--remove-color` |
| stderr 순서 | 수집 출력은 stdout 다음 stderr, 가이드 빌더가 `Error:` 줄을 rc 앞으로 옮김 |
| 과제 임시 경로 | `Loading test ( <mktemp 경로>/kyverno-test.yaml )`, 가이드는 `<임시 폴더>`로 표시 |
| `.` 재귀 | 1~7단계 `kyverno test .`는 `out/` 안까지 찾지만 `-f`로 준 이름(`3N-*.yaml`)은 `out/`에 없음 |
| 남은 `out/` | 8단계 표 개수가 달라짐 → `./reset.sh` 후 0단계부터, verify는 시작 시 삭제 |

## L3 때 확인할 것

| 항목 | 확인 |
|---|---|
| 실행 | 클러스터 없음 → `./setup.sh` → `source ./env.sh` 후 `python3 ../_tools/guide_walk.py KCA_27 legacy`(guide_walk는 kyverno를 PATH에 넣지 않음, kind 없이 동작) → `./verify.sh` → zip 안 verify(과제 SKIP) → `./reset.sh`·`./teardown.sh` |
| guide_walk | `out/KCA_27-legacy.json`이 생기면 빌더가 우선 사용(명령 일치만 확인, CLI 버전은 확인 안 함) → `kyverno version` 1.19.2 확인 후 실행 |
| 다른 Mac·Linux | `KCA_LAB_HOME`의 `bin/kyverno`로 0~9단계 출력 동일(표 열 폭 포함) |
| 무거운 작업 | 없음(kind·Docker 미사용) |

## 검증 기록

| 수준 | 일자 | 내용 |
|---|---|---|
| CLI 실측 | 2026-12-02 | 0~9단계·과제 21개 명령, Kyverno CLI v1.19.2 darwin_arm64, `_tools/out/KCA_27-cli.json` |
| L1 | 2026-12-02 | `bash -n`(bash 3.2) 6개·`zsh -n` env.sh, 실행 권한 5개+lib.sh(zip 안 동일), YAML 24개+풀이 파싱(ruby YAML), steps.json 명령 = verify 명령, 과제 명령·정답 상태 = 문항 원문 |
| verify | 2026-12-02 | 풀이 pass=104 fail=0(음성 2종 검출 포함), 답안 파일 pass=95 fail=0, 오답 4종 FAIL, 구조 오류·지정 파일 없음·out/ 안 답안 STOP, 테스트 파일 변조 3종 FAIL 검출, 패키지 형태 pass=84 fail=0(과제 SKIP)·답안 넣으면 pass=95 |
| env.sh | 2026-12-02 | bash·zsh: 성공 시 PATH·폴더 변경, 실패 시 PATH·폴더·기존 `_d` 변수 그대로·함수 남지 않음 |
| L3 | 2026-12-02 | 클러스터·잠금 없음, `KCA_LAB_HOME`=임시 폴더(`bin/kyverno` v1.19.2 릴리스 바이너리): setup rc=0 → `source ./env.sh` → guide_walk 11단계(clirun 수집본과 과제 임시 경로 외 동일, 5단계 `0 tests passed and 0 tests failed` rc=0 재현) → verify 풀이 pass=104·답안 pass=95·zip 안 pass=84(과제 SKIP) 모두 fail 0 → reset·teardown rc=0. 로그 `qa/KCA_27_L3_{setup,walk,verify,verify_answer,verify_pkg,teardown}.log` |
| UI | 2026-12-02 | `guide_ui_test.mjs` 17/17, 스크린샷 `qa/screens/KCA_27/` |
| 슬라이드 장 | 2026-12-02 | 덱 `revised/KCA_27` 47장 data-id 대조, steps.json 11단계·README 슬라이드 열·가이드 고정 카드(S05·S06·S07·S32·S34·S45·덱 미사용 1)·문제 해결 S35·문항 `slide:` 8개, 가이드 재빌드(L3 수집본 출력 유지, 과제 pass=95·SKIP pass=84 = L3 로그), UI 17/17 |
| 패키지 | 2026-12-02 | `package.sh KCA_27` → publish_check fail=0 |

## 근거

| ID | 내용 |
|---|---|
| D227 | Kyverno CLI (1.19): test 절, kyverno-test.yaml 필드·결과 표 예시 |
| D191 | v1.19.2 `apis/v1alpha1/test.go` apiCallResponses |
| D236 | v1.19.2 `apis/v1alpha1/test_result.go` patchedResources·generatedResource·cloneSourceResource |
| D234 | v1.19.2 `commands/test/command.go` 플래그·Test Summary·종료 |
| D235 | v1.19.2 `commands/test/output.go` Excluded·REASON·`--detailed-results` |
| D238 | v1.19.2 `test/load.go` 폴더 재귀·`-f` |
| D229 | v1.19.2 `main.go` 오류 시 종료 코드 1 |
| D148 | v1.19.2 `validate_resource.go` deny 조건 거짓 → pass |
| D233 | v1.19.2 GitHub release tarball·checksums.txt |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_27_steps.json` (전 단계 `run: cli`) |
| CLI 출력 | `../_tools/out/KCA_27-cli.json` (Kyverno CLI v1.19.2 실제 실행 2026-12-02) |
| L3 출력 | `../_tools/guide_walk.py KCA_27 legacy` → `out/KCA_27-legacy.json`(있으면 우선) |
| HTML 생성 | `../_tools/KCA_27_guide_build.py` (L3 수집본 → CLI 수집본, 없으면 중단) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_27 WSTEP=3`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 클러스터 없는 설계 | `test`에 `--cluster` 없음 | 일치(`test.go` `cluster.NewFake()`, apiCallResponses 주입) | 예 | D234·D191 |
| 0~9단계 출력·단계 표 | CLI v1.19.2 실행 | 30~39 재실행 일치 | 예 | `out/KCA_27-cli.json` |
| deny 조건 거짓 → pass(2) | 실행·D148 | 일치 | 예 | D148 |
| exclude → Pass·Excluded(4) | 실행·D235 | 일치, 요약 passed 포함 명시 제안 | 예 | 4단계 문장·README 반영 |
| 1.19 문서 비교 문구 | 「표 예시 #·RESULT」「exclude skip 기대」 | 문서 예시에 ID·REASON·`v1/...`·Excluded도 있음 | 아니오 | 문서 결과 설명·섞인 예시 형식 기준으로 수정 |
| 5단계 0/0 원인 | null 치환 로그 | 로그만으로 설명 부족, `not found in manifest` 행 생략 분기 | 아니오 | 「이 예제」로 한정, 소스 해석 병기 |
| verify 판정 엄격성 | rc 숫자 줄·요약 줄 | 추가 rc 줄·중복 요약·행 중복 통과 | 아니오 | `rc=`·`Test Summary:` 줄 1개, 결과 행 정확히 1개, 8단계 행 대조 추가, 재실행 fail 0 |
| 음성 사본 2종 | 정답 상태와 다름 | 일치, 음성 2 요약 확인 제안 | 예 | `sum 4 1` 추가 |
| 답안 경로 | 우선순위 | out/ 안 답안이 초기화로 삭제됨 | 아니오 | out/ 안 답안 STOP |
| env.sh 실패 시 | PATH 미변경 | 셸 변수 `_d` 덮어씀·`_kca_rc` 남음 | 아니오 | 함수 지역 변수, `cd` 성공 뒤 PATH 적용, bash·zsh 재확인 |
| 과제 검증 명령 mktemp 실패 | - | 실패 후에도 진행 | - | 문항 원문 유지, 「문항 개선 제안」에 기록 |
| verify `cd` 실패 | - | errexit 없음 | 아니오 | `cd "$LAB_DIR" \|\| STOP` |
| 실습 YAML ≠ 풀이 | 겹침 없음 | 일치 | 예 | 라벨·mutate 대상·preconditions 다름 |
| 과제 원문 대조 | 문자 단위 일치 | 일치 | 예 | KCA-D3-018 |
| 슬라이드 장 매핑·과제 pass 수 (2026-12-02 2차) | 덱 data-id S01~S47 대조, steps 11·README 17행·가이드 카드·문항 `slide:` 8개, pass=95·84 = L3 로그 | 대기(한도, 「try again at Dec 3rd, 2026 12:40 AM」) | - | 덱 `revised/KCA_27` notes.md 순서표 |

| 원문 | 경로 |
|---|---|
| 프롬프트 | `scratchpad/lec27/lab27/codex-prompt.txt` |
| 결과 | `scratchpad/lec27/lab27/codex.txt` |
| 2차 프롬프트·결과 | `scratchpad/lec27/finish/codex-prompt.txt` · `codex-out.txt` |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
