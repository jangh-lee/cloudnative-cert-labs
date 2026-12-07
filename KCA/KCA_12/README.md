# KCA 12 실습 Background Scan

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Background Scans |
| 클러스터 | kind `kca12` |
| kubeconfig | `~/.kca-lab/kca12.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca12`·topic `background-scan`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 사용자 전환 | `--as=system:serviceaccount:kca12:deployer`, 실습 클러스터 안 실습 ServiceAccount만(`01-rbac.yaml`) |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36, `kubectl wait --for=create` 1.31 이상), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02 `qa/KCA_12_L3_*.log`(setup → verify pass=96 fail=0 → guide_walk → 지연 결과·reset → 패키지 verify pass=63 fail=0 SKIP·답안 경로 pass=96 → teardown), 가이드 출력 = 실제 출력 |
| 슬라이드 | 기준 덱 `revised/KCA_12` 43장: S06 (실습 전제), S07·S08 (자료 받기·준비), S10·S13·S16·S17·S20·S21·S24·S26·S27·S28 (실습 02~11), S15·S23 (YAML), S30·S31 (과제), S41 (정리) |
| 11강과 연결 | 11강 실습 9 오류(`subjects` + `background: true`)를 4단계에서 다시 만들고 5단계에서 `background: false`로 해결 |
| 범위 제외 | PolicyReport 구조·결과 5종 14강, `failurePolicy`·`webhookTimeoutSeconds`·`admission: false` 13강, `--backgroundScanInterval` 변경 07강 방식(values) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca12`·RBAC·기존 Pod `legacy`·`debug-old`(정책 없이 생성, Ready 대기), 재사용 클러스터의 실습 정책·Pod는 유지(처음 상태는 `./reset.sh`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~6단계 자동 실행·판정, reset 후 문항 KCA-D5-017 풀이(또는 `KCA_Q017_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 정책·과제 정책(`kca12-require-team`·`kca12-deny-debug`) 삭제 → Namespace 삭제 → Namespace·RBAC·`legacy`·`debug-old` 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get pods -L team,tier`, `get polr`, `auth can-i --as deployer` | `legacy`·`debug-old` Running, `No resources found`, `yes` | 적용 전 | S10 |
| 1 | 컨트롤러별 args `grep -c backgroundScan`, reports controller args | `admission 0`·`background 0`·`reports 3`, `--backgroundScanInterval=1h` | - | S13 |
| 2 | `11-cpol-team-nobg.yaml` → 20초 뒤 `get polr` → `04-pod-new-a.yaml` | 리포트 없음, `legacy` Running, `new-a` 거부 | 적용 전 | S15·S16·S17 |
| 3 | `12-cpol-team-bg.yaml` → `wait --for=create policyreport/<UID>` → `get polr --sort-by=.scope.name` → 결과 | `legacy` `fail`, `debug-old` `pass`, `legacy` Running, `new-a` 거부 | 적용 후 (2 ↔ 3) | S20·S21 |
| 4 | `13-cpol-debug-bg.yaml`·`14-cpol-userinfo-bg.yaml`·`15-cpol-debug-default.yaml` | 3개 모두 정책 생성 거부 `only select variables are allowed in background mode` | 적용 전 | S23·S24 |
| 5 | `16-cpol-debug-nobg.yaml` → `05-pod-dbg-new.yaml` 관리자 / deployer | 정책 created, 관리자 거부, deployer `pod/dbg-new created`, BACKGROUND `false`·`true` | 적용 후 (4 ↔ 5) | S26·S27 |
| 6 | 20초 뒤 `debug-old`·`legacy` 결과 | `kca12-team require-team pass`만(`kca12-debug` 없음), `legacy` `fail` | - | S28 |
| 과제 | `exams/items/KCA-D5-017.solution.yaml` (공개 zip 제외) | reset → 정책 2개 `bg=true`·`bg=false` Ready → `legacy` fail·Running → `new-a`·`dbg-a` 거부, `dbg-b` 허용 → `debug-old` pass만 | - | S30·S31 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca12` |
| `01-rbac.yaml` | ServiceAccount `deployer`, Role `pods`(pods get·create·patch·delete), RoleBinding `deployer-pods` |
| `02-pod-legacy.yaml` | Pod `legacy`, `team` 라벨 없음, setup·reset이 정책 없이 생성 |
| `03-pod-debug-old.yaml` | Pod `debug-old`, `tier: debug`·`team: ops`, setup·reset이 정책 없이 생성 |
| `04-pod-new-a.yaml` | Pod `new-a`, `team` 라벨 없음 |
| `05-pod-dbg-new.yaml` | Pod `dbg-new`, `tier: debug`·`team: ops` |
| `11-cpol-team-nobg.yaml` | ClusterPolicy `kca12-team`, `background: false`, 규칙 `require-team`, `team: "?*"`, Enforce |
| `12-cpol-team-bg.yaml` | 11과 같음, `background: true` |
| `13-cpol-debug-bg.yaml` | ClusterPolicy `kca12-debug`, `background: true`, `tier: debug` Pod 거부, `exclude.any[0].subjects` deployer |
| `14-cpol-userinfo-bg.yaml` | ClusterPolicy `kca12-debug-user`, `background: true`, message `{{request.userInfo.username}}` |
| `15-cpol-debug-default.yaml` | 13에서 `background` 줄 삭제(기본값 true) |
| `16-cpol-debug-nobg.yaml` | 13과 같음, `background: false` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-017.md` |
| 시작 상태 | `./reset.sh`: 정책 없음, `legacy`·`debug-old` Running, deployer RBAC |
| 판정 | `KCA_Q017_FILE=my-q017.yaml ./verify.sh`, 경로는 호출 위치 기준(없으면 실습 폴더 기준) 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-017.solution.yaml` |
| verify 순서 | reset·기존 Pod UID 기록 → 음성(`  background: false` 줄을 뺀 답안 서버 dry-run → `exclude/any[0]/subjects` 거부) → 답안 apply → 문항 검증 명령 6개(종료 코드·거부 규칙 포함) + 정책 라벨·빈 `team` 값 거부·기존 Pod UID 보존 → 답안 delete |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `FAIL: KCA_Q017_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 리포트 생성 지연 | 가이드 `kubectl wait --for=create policyreport/<Pod UID> --timeout=120s`, verify는 Pod별 wait 판정 후 결과 줄까지 재시도(2초 간격 60회) |
| 결과 부재 확인(2·6단계) | 20초 대기 뒤 조회, L3에서 `background: false` 정책 적용 120초 뒤에도 결과 없음 확인(`qa/KCA_12_L3_topic.log`) |
| 정책 변경 직후 webhook 반영 | verify는 서버 dry-run 결과로 반영 확인 후 판정(2초 간격 30회), 가이드는 `sleep 3`·막힐 때 재실행 |
| 정책 삭제 직후 `legacy` 재생성 거부 | reset은 Pod apply 재시도(2초 간격 30회, 요청당 10초) |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D70 | Reports 1.19 (Background Scans 절, failureAction × background 표) |
| D71 | Policy Settings 1.19 (`background`) |
| D122 | v1.19.2 `spec_types.go` (`background` 기본값 true) |
| D136 | v1.19.2 `pkg/validation/policy/background.go` (`ForbiddenUserVariables`, `hasUserMatchExclude`) |
| D137 | v1.19.2 `pkg/validation/policy/validate.go` (`only select variables are allowed in background mode`) |
| D55 | Configuring Kyverno 1.19 (`--backgroundScanInterval`) |
| D111 | chart 3.9.2 `_helpers.tpl` (features → 플래그) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_12_steps.json` (`exp` = 실행 전 예상 출력) |
| 출력 수집 | `../_tools/guide_walk.py KCA_12 legacy` → `out/KCA_12-legacy.json`, setup 출력 `out/KCA_12-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_12_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」, deprecated 경고·context canceled 줄 생략) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_12`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 슬라이드 장 매핑 | 덱 data-id S01~S43 · 장별 「README n단계」·문항 ID 스크립트 대조 일치 | 대기(한도) | - | 덱 `revised/KCA_12` 43장 data-id, notes.md 순서표 |
