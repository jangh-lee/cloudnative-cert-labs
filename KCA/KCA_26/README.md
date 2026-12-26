# KCA 26 실습 Kyverno CLI apply

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno CLI v1.19.2 릴리스 바이너리(Git commit e63308f) 단일, v1.20 이상 사용 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D3 Kyverno CLI · Installing Kyverno CLI · apply |
| 클러스터 | 0~9단계·과제 없음, 10단계만 kind `kca26`(Kyverno 미설치) |
| 클러스터 판단 | `--cluster`는 Kubernetes API에서 정책 match 종류(autogen 포함)의 리소스만 읽음(fetch.go `getFromCluster`), Kyverno CRD·webhook 불필요 → chart 설치·webhook 대기 생략 |
| kubeconfig | `~/.kca-lab/kca26.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context 미변경, 10단계 명령은 `--kubeconfig "${KCA26_KCFG:?source ./env.sh}" --context kind-kca26`(env.sh가 소유 확인 성공 시에만 `KCA26_KCFG` 지정, 실패하면 해제 → 명령 실행 전 중단), 소유 표식 `kube-system/kca-lab-owner`(lab `kca26`·topic `kyverno-cli`·cluster·id) + 로컬 id |
| Namespace | `kca26` 하나(라벨 `lecture.kca/lab: kca26`), Pod 없음(setup·reset 직후) |
| 로컬 파일 | 6단계 `out/report.yaml`(reset·teardown이 `out/` 삭제), 과제 `answer/kca26-cli.yaml`(삭제 안 함) |
| 지원 | macOS(bash 3.2·zsh에서 `source`)·Linux, CLI arm64·x86_64 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl`(10단계만), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| 검증 | L3 2026-12-08(colima·kind `kca26`: setup → env.sh → guide_walk 12단계 → verify(풀이) pass=104 fail=0 → 학습자 답안 verify pass=98 fail=0 → 패키지 zip 안 verify pass=84 fail=0(과제 SKIP) → reset·teardown, 로그 `qa/KCA_26_L3_*.log`), 가이드 출력 = L3 실제 출력. CLI 실측 2026-12-02(0~9단계·과제, `_tools/out/KCA_26-cli.json`, 과제 3번 문항 개정 후 재실행), L1 2026-12-02(`bash -n`(bash 3.2) 6개·YAML 파싱 13개+풀이·steps.json 명령 = verify 명령·과제 명령 4개 = 문항 원문·클러스터 없는 verify pass=94 fail=0·음성 2종(집계·종료 코드까지) 검출·틀린 답안 FAIL 2·패키지 형태 verify pass=74 fail=0(10단계·과제 SKIP)·env.sh bash/zsh), UI 17/17 |
| L3 2026-12-26 | colima·kind, KCA_SKIP_INOTIFY=1, CLI 버전 확인 줄 수정 뒤 verify 풀이 pass=104 fail=0. 로그 `qa/KCA_26_L3_verify_2026-12-26.log` |
| 슬라이드 장 | 2026-12-08 덱 `revised/KCA_26` 50장 data-id 대조: steps.json 12단계·README 슬라이드 열·가이드 고정 카드(S06·S08·S09·S33·S35·과제 S36·S37·S48·덱 미사용 2)·개요 S05·문제 해결 S38, 가이드 재빌드(L3 수집본 출력 유지, 과제 pass=98·SKIP pass=84 = L3 로그) |
| 25강과 연결 | 25강까지 클러스터 안 admission·background 평가 → 오늘 같은 정책을 클러스터 밖 파일로 평가 |
| 27강으로 | 기대 결과를 `kyverno-test.yaml`로 고정(`kyverno test`) |
| 범위 제외 | `kyverno test`(27강), `kyverno jp`(28강), mutate 출력 `-o`, `--exception`, CEL 정책 유형 |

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

| 설치 방법 | 버전 | 실습 사용 |
|---|---|---|
| 릴리스 바이너리 + `checksums.txt` | v1.19.2 고정 | 사용 |
| Homebrew `kyverno` | 최신(2026-12-02 1.20.0), 버전별 formula 없음 | 사용 안 함 |
| Krew `kubectl kyverno` | 인덱스 최신 | 사용 안 함 |

## kubectl v1.35 (10단계만)

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `source ./env.sh` | kyverno v1.19.2 확인 → PATH 앞, 실습 폴더로 이동, 클러스터 소유 확인 성공 시만 KUBECONFIG·kubectl 지정, kyverno 확인 실패 시 환경 미변경 |
| `./setup.sh` | 10단계 전: 도구·kyverno 버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Namespace `kca26`, Kyverno 설치 없음 |
| `./verify.sh` | 초기화 후 0~10단계 자동 실행·판정(클러스터 없으면 10단계 SKIP), 과제 KCA-D3-008 판정, 풀이 파일이면 음성 사본 2개 |
| `./reset.sh` | `out/` 삭제, 클러스터가 있으면 실습 외 리소스 확인 후 Namespace 삭제·재생성 |
| `./teardown.sh` | `out/` 삭제, 소유 표식 일치 클러스터·전용 kubeconfig만 삭제(`~/.kca-lab/bin/kyverno`·`answer/` 유지) |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 클러스터 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|---|
| A2 | 릴리스 tarball·`checksums.txt` | `...tar.gz: OK`, `Version: 1.19.2` | 없음 | - | S08 |
| 0 | 10 + `--resource 01` | `pass: 2, fail: 1`, rc=1 | 없음 | - | S12 |
| 1 | `-r - < 01`, 리소스 없음 | 0단계와 같음 / `Error: resource file(s) or cluster required` rc=1 | 없음 | - | S14 |
| 2 | 11 (Audit) | `fail: 1` rc=1 | 없음 | 적용 전 | S16 |
| 3 | 11 `--audit-warn` / `+ --warn-exit-code 3` | `failed as audit warning`, `warn: 1` rc=0 / rc=3 | 없음 | 적용 후 (2 ↔ 3) | S18 |
| 4 | 10 + 11 `--audit-warn --warn-exit-code 3` | `pass: 4, fail: 1, warn: 1` rc=1 | 없음 | - | S19 |
| 5 | 12 / 13 `--audit-warn` | `warn: 2` rc=0 / `fail: 2` rc=1 | 없음 | 순서 비교 (12 ↔ 13) | S21·S22 |
| 6 | 10 + 11 `--audit-warn -p > out/report.yaml` | 요약 줄 없음 rc=1, `openreports.io/v1alpha1` `ClusterReport` `merged`, Warning 2줄 섞임, summary pass 4·fail 1·warn 1 | 없음 | - | S24 |
| 7 | 14 + 02 / `--set request.tier=dev` | `error: 2` rc=1 / `pass: 1, fail: 1` rc=1 | 없음 | 적용 후 (값 없음 ↔ --set) | S26 |
| 8 | `-f 15` / `-f 15 --set` | `pass: 2` rc=0 / `Error: pass the values either using set flag or values_file flag` rc=1 | 없음 | 적용 후 (7 ↔ 8) | S27·S28 |
| 9 | 16 + 03 / `-u 18` / `-u 17` / `+ --warn-no-pass --warn-exit-code 2` | `fail: 1` rc=1 / 같음 / 모두 0 rc=0 / rc=2 | 없음 | 적용 후 (view ↔ cluster-admin) | S30·S31 |
| 10 | `kubectl … get namespace kyverno` → `kubectl … apply -f 01` → 10 `--cluster --kubeconfig … --context kind-kca26 -n kca26` | NotFound → Pod 3개 created → `pass: 2, fail: 1` rc=1(L3 일치) | kca26 | 파일 ↔ 클러스터 (0 ↔ 10) | S34 |
| 과제 | `answer/kca26-cli.yaml` (풀이 `exams/items/KCA-D3-008.solution.yaml`, 학습자용 공개 저장소에는 포함하지 않음) | 문항 정답 상태 4개 | 없음 | - | S36·S37 |
| 준비 | 실습 전제(0~9단계·과제 클러스터 없음, 10단계만 kind) | - | - | - | S05 |
| 자료 받기 | `git clone` | `cd cloudnative-cert-labs/KCA/KCA_26 && ls` 파일 목록 | 없음 | - | S06 |
| 자료 받기 대안 | `git clone` | 같은 파일 목록 | 없음 | - | 덱 미사용 |
| CLI 연결 | `source ./env.sh` | `kyverno=1.19.2`, 클러스터 미연결 | 없음 | - | S09 |
| 10 준비 | `./setup.sh` → `source ./env.sh` | `준비 완료: kca26 (Kyverno 미설치, …)`, `context=kind-kca26` | kca26 | - | S33 |
| 결과 비교 | 가이드 결과 표 | 입력·플래그 11행 집계·종료 코드 | - | - | S35 (시뮬레이션, 실측 22칸) |
| 전 단계 판정 | `./verify.sh`(답안 없음) | `SKIP`·`RESULT pass=84 fail=0` | kca26 | - | 덱 미사용 |
| 진단 | 「알려진 문제」·가이드 문제 해결 | - | - | - | S38 |
| 정리 | `./reset.sh` / `./teardown.sh` | `초기화 완료: …` / `정리 완료` | kca26 | - | S48 |

## 문서와 다른 v1.19.2 동작

| 항목 | 1.19 문서 | v1.19.2 실행 | 단계 |
|---|---|---|---|
| `--audit-warn`만 | Enforce 실패가 없으면 0이 아닌 종료 코드 | warn이 있어도 rc=0, `--warn-exit-code` 지정 시 그 값 | 3 |
| `--policy-report` | `wgpolicyk8s.io/v1alpha1` `ClusterPolicyReport` 예시 | `openreports.io/v1alpha1` `ClusterReport` 이름 `merged`, 요약 줄 없음, Warning 줄이 같은 표준 출력에 섞임 | 6 |
| 경고 판정 단위 | failureAction이 Audit인 정책 | 실패 동작이 정해진 첫 규칙 값으로 정책 전체 판정 | 5 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca26` (setup·reset용) |
| `01-pods.yaml` | Pod `web-ok`(owner·memory limit), `web-nolimit`(limit 없음), `web-noowner`(owner 없음) |
| `02-pods-tier.yaml` | Pod `api-dev`(tier dev), `api-prod`(tier prod) |
| `03-cm.yaml` | ConfigMap `app-cfg` |
| `10-cpol-owner.yaml` | `kca26-owner` 규칙 `need-owner` Enforce, `owner: "?*"` |
| `11-cpol-limits.yaml` | `kca26-limits` 규칙 `need-mem-limit` Audit, `limits.memory: "?*"` |
| `12-cpol-mixed-audit-first.yaml` | `kca26-mixed-af` 규칙 순서 Audit → Enforce |
| `13-cpol-mixed-enforce-first.yaml` | `kca26-mixed-ef` 규칙 순서 Enforce → Audit |
| `14-cpol-tier.yaml` | `kca26-tier` 규칙 `tier-match`, pattern `tier: "{{ request.tier }}"` |
| `15-values.yaml` | `Values` globalValues `request.tier: dev`, `api-prod`만 `prod` |
| `16-cpol-cm-admin.yaml` | `kca26-cm-admin` ConfigMap `deny: {}`, exclude clusterRoles `cluster-admin` |
| `17-userinfo-admin.yaml` | `UserInfo` clusterRoles `cluster-admin` |
| `18-userinfo-viewer.yaml` | `UserInfo` clusterRoles `view` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D3-008.md` |
| 답안 순서 | `KCA_Q008_FILE`(호출 위치 → 실습 폴더 기준 또는 절대 경로) → `answer/kca26-cli.yaml` → `../../exams/items/KCA-D3-008.solution.yaml` → 없으면 SKIP |
| 지정 파일 없음 | `STOP: KCA_Q008_FILE 없음`(실습 판정 전 중단) |
| 구조 확인 | 초기화 전, `kyverno.io/v1` `ClusterPolicy` 문서 2개, 이름 `kca26-enforce`·`kca26-audit` |
| 판정 | 문항 검증 명령 4개(문항 원문 그대로), 정답 상태 줄: `rc=N`은 rc 줄 하나·값 일치, `pass: ...`는 한 줄 전체, `!`는 없어야 함, 나머지는 포함 |
| 문항과 다른 점 | 없음. 문항 2026-12-02 개정(3번 명령에 `--audit-warn --warn-exit-code 3` 추가, 정답 상태 `fail: 2` rc=1 그대로) 반영, CLI v1.19.2 재실행 일치 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| deprecated 경고 | `Warning: <파일>: kyverno.io/v1 ClusterPolicy is deprecated ...`가 정책 파일마다 표준 출력, 가이드·verify 판정에서 제외 |
| 요약 줄 끝 공백 | `skip: 0 ` 끝 공백 1개, verify `line_is`가 허용 |
| stderr 순서 | 수집 출력은 stdout 다음 stderr, 가이드 빌더가 `Error:` 줄을 rc 앞으로 옮겨 터미널 순서로 표시 |
| 보고서 순서 | `results` 순서·timestamp 실행마다 다름, 가이드는 `uniq -c` 집계만 |
| `--cluster -r <이름>` | v1.19.2 fetch.go(D245)가 `Kind-ns-name`을 `-`로 나눠 이름 비교(하이픈 이름 오인), 실습은 `-r` 없이 `-n kca26`만 |
| `--cluster` 범위 | autogen 종류(Deployment·ReplicaSet 등)도 조회, `-n` 없으면 kube-system 포함 전체 → 실습은 bare Pod·`-n kca26` |
| 10단계 출력 | L3 2026-12-08 guide_walk 수집본, 예상값과 같음 |
| 10단계 숨은 명령 | steps.json 첫 명령 `export KCA26_KCFG="${KCA26_KCFG:-$KUBECONFIG}"`는 guide_walk용(가이드에 표시 안 함) |
| 정책 파일 확장자 | `.yaml`·`.yml` 아니면 정책을 건너뜀(답안 파일 이름 주의) |

## L3 확인 결과 (2026-12-08)

| 항목 | 결과 |
|---|---|
| Kyverno CLI | `~/.kca-lab/bin/kyverno` 없어서 릴리스 v1.19.2 다시 받음, `checksums.txt` 대조 OK, Git commit e63308f |
| setup | Kyverno 없이 kind만, inotify 512, rc 0 |
| env.sh | `kyverno=1.19.2`, `KUBECONFIG=~/.kca-lab/kca26.kubeconfig`, `KCA26_KCFG` 지정, context `kind-kca26` |
| 10단계 | `Error from server (NotFound): namespaces "kyverno" not found` 종료값 1 → Pod 3개 created → `Applying 3 policy rule(s) to 3 resource(s)...`·`pass: 2, fail: 1`·rc=1, 예상과 같음 |
| 0~9단계·과제 | guide_walk 출력 = CLI 실측(`out/KCA_26-cli.json`), deprecated 경고 줄 제외 차이 없음 |
| 과제 | 개정 문항(3번 `--audit-warn --warn-exit-code 3`) 원문 = verify·steps.json, 풀이·학습자 답안(흐름 표기 `kinds: [Pod]`, `conditions.all`, 라벨 없음) 모두 통과, 음성 2종 검출 |
| 패키지 | zip 안 스크립트 6개 실행 권한, 과제 SKIP, fail 0 |
| 정리 | reset·teardown rc 0, kind 클러스터 없음 |

## 근거

| ID | 내용 |
|---|---|
| D227 | Kyverno CLI (1.19): 설치·apply 플래그 |
| D178 | kyverno apply (1.19) 참조 |
| D228 | v1.19.2 `apply/command.go` 인자 오류·종료 판정 |
| D229 | v1.19.2 `main.go` WarnExitCodeError 종료 코드 |
| D230 | v1.19.2 `processor/result.go` auditWarn 집계 |
| D231 | v1.19.2 `report/report.go` ClusterReport merged |
| D232 | v1.19.2 `apply/print.go` 보고서 출력 |
| D233 | v1.19.2 GitHub release tarball·checksums.txt |
| D138 | v1.19.2 `engineresponse.go` 첫 규칙 failureAction |
| D245 | v1.19.2 `cmd/cli/kubectl-kyverno/utils/common/fetch.go` `getFromCluster`·`extractResourcesFromPolicies` |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_26_steps.json` (`run`: cli·cluster, 10단계 `exp` = 예상값) |
| CLI 출력 | `../_tools/out/KCA_26-cli.json` (0~9단계·과제, Kyverno CLI v1.19.2 실제 실행 2026-12-02) |
| L3 출력 | `../_tools/guide_walk.py KCA_26 legacy` → `out/KCA_26-legacy.json`, setup 출력 `out/KCA_26-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_26_guide_build.py` (L3 수집본 → CLI 수집본 → 「예상 출력」 순) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_26 WSTEP=3`) |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
