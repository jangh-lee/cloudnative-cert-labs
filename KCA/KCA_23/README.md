# KCA 23 실습 Autogen

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2 기본 values) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Autogen Rules |
| 클러스터 | kind `kca23` |
| kubeconfig | `~/.kca-lab/kca23.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca23`·topic `autogen`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca23` 하나(라벨 `lecture.kca/lab: kca23`), 정책·Deployment·Pod 없음(setup·reset 직후) |
| 실제 생성 | 0단계 `web-latest`·`bare-latest`·`web-ns`(삭제), 4단계 `web-pinned`, 6단계 `web-latest`(Pod 0/1) |
| 서버 dry-run | 12단계 `web-sel`, 13단계 `d-top`·`d-tpl`·`cj-top`(저장 안 함) |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02(colima·kind `kca23`: setup → guide_walk 15단계 → verify pass=125 fail=0 WARN 0 → 패키지 zip 안 verify pass=111 fail=0(과제 SKIP) → reset·teardown, 로그 `qa/KCA_23_L3_r2_*.log`, 이전 L3 2026-11-26 로그 `qa/KCA_23_L3_verify.log` 등 유지), L1 2026-12-02(`bash -n`(bash 3.2) 6개·YAML 파싱 15개+풀이·steps.json 명령 = verify 명령·과제 명령 3개 = 문항 원문·verify 모의 실행 음성 2종 FAIL 검출·Kyverno CLI v1.19.2 apply), 가이드 출력 = L3 실제 출력, UI 17/17 |
| 17·22강과 연결 | 17강 Pod mutate·22강 Pod foreach 규칙 → 오늘 같은 Pod 규칙이 Deployment·CronJob에 자동 복사되는 이름·대상·경로와 주석 제어 |
| 범위 제외 | mutate·generate 규칙 autogen(17·19강 규칙 형태), CEL 정책 autogen(v1.20), 정리 정책(24강) |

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
| `./verify.sh` | reset 후 0~13단계 자동 실행·판정, 문항 KCA-D5-009 풀이(또는 `KCA_Q009_FILE`) 판정, 풀이 파일이면 음성 사본 1개 |
| `./reset.sh` | Kyverno 준비 확인 → 실습 외 리소스 있으면 중단 → 라벨 정책·실습 정책 7개 이름·과제 정책 `kca23-deploy-only` 삭제 → Namespace 삭제(Deployment·Pod 포함) → Namespace 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 거부 주체 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|---|
| 0 | 02·08·07 (정책 없음) | 모두 created, `web-latest` 1/1, `bare-latest` Ready, 삭제 | - | 적용 전 | S09 |
| 1 | `01-cpol-disallow-latest.yaml` → 08 | Ready, 같은 Pod 거부 `image-tag ... /spec/containers/0/image/` | Kyverno webhook | 적용 후 (0 ↔ 1) | S12·S13 |
| 2 | 01 status 조회 | `autogen-image-tag` 6종, `autogen-cronjob-image-tag` CronJob | - | 주석·selector 적용 전 | S15 |
| 3 | 02 | 거부 `autogen-image-tag ... /spec/template/spec/containers/0/image/` | Kyverno webhook | 적용 후 (0 ↔ 3) | S17 |
| 4 | `03-deploy-pinned.yaml` | `web-pinned` created | - | - | S18 |
| 5 | `04-cpol-autogen-none.yaml` | `status.autogen` `{}` | - | Autogen 끔 | S20 |
| 6 | 02 | `web-latest` created, ReplicaSet FailedCreate `image-tag` | replicaset-controller 요청을 webhook이 거부 | 적용 전 (3 ↔ 6) | S22 |
| 7 | `get deploy web-latest` | 0/1 | - | 적용 전 (0 ↔ 7) | S23 |
| 8 | `05-cpol-selector.yaml` | `status.autogen` `{}`, 자동 규칙 0개 | - | 적용 후 (2 ↔ 8) | S25 |
| 9 | `06-cpol-namespace.yaml` | 원래 `{"metadata":{"namespace":"!default"}}` → 자동 `{"spec":{"template":{"metadata":...}}}` | - | - | S27·S28 |
| 10 | `07-deploy-ns.yaml` | 거부 `autogen-no-default ... /spec/template/metadata/namespace/` | Kyverno webhook | 적용 후 (0 ↔ 10) | S29 |
| 11 | 10단계 정책 삭제 → `09-cpol-ann-dcj.yaml`·`10-cpol-ann-cj.yaml` | dcj `autogen-image-tag ["apps/v1/Deployment"]` + `autogen-cronjob-image-tag`, cj는 `autogen-cronjob-image-tag`만, CronJob 패턴 `spec.jobTemplate.spec.template.spec`, 두 정책 삭제 | - | 적용 후 (2 ↔ 11) | S31·S32 |
| 12 | `11-cpol-sel2-ann.yaml` → `12-deploy-web-sel.yaml` 서버 dry-run | `status.autogen` `{}`, latest `web-sel` created (server dry run) | - | 적용 후 (11 ↔ 12) | S34·S35 |
| 13 | `13-cpol-team-deny.yaml` → `14-team-workloads.yaml` 서버 dry-run | key `request.object.spec.template.metadata...`·`request.object.spec.jobTemplate.spec.template.metadata...`, `d-tpl` 생성, `d-top`·`cj-top` 거부 `team label required` | Kyverno webhook | 적용 후 (원래 key ↔ 자동 key) | S37·S38 |
| 과제 | `exams/items/KCA-D5-009.solution.yaml` (공개 zip 제외) | `condition met` → `autogen-image-tag  ["apps/v1/Deployment"]`만 → `Enforce kca23 !*:latest false kca23` | - | 적용 후 (2 ↔ 과제) | S40·S41 |

## 결과표

| 정책 | 주석·조건 | 자동 규칙 | Deployment 결과 | 단계 | 문항 |
|---|---|---|---|---|---|
| `kca23-disallow-latest` | 주석 없음 | `autogen-image-tag` 6종 + `autogen-cronjob-image-tag` | latest 거부 | 2~3 | D5-001·003·004·104 |
| `kca23-disallow-latest` | `none` | 없음 | 생성, Pod 0/1 | 5~7 | D5-006 |
| `kca23-selector` | selector | 없음 | - | 8 | D5-002·008 |
| `kca23-no-default-ns` | metadata 패턴 | `spec.template.metadata`로 이동 | 거부 | 9~10 | D5-005 |
| `kca23-ann-dcj` | `Deployment,CronJob` | Deployment + CronJob | - | 11 | D5-101·003 |
| `kca23-ann-cj` | `CronJob` | CronJob만 | - | 11 | D5-101 |
| `kca23-sel2` | 규칙 하나 selector + `Deployment` | 없음(정책 전체) | latest 생성(server dry run) | 12 | D5-102 |
| `kca23-team` | deny `request.object.metadata` | key가 템플릿 metadata로 이동 | `d-top` 거부·`d-tpl` 생성·`cj-top` 거부(모두 server dry run) | 13 | D5-103 |
| `kca23-deploy-only` | `Deployment` | Deployment만 | - | 과제 | D5-007·009 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca23` |
| `01-cpol-disallow-latest.yaml` | ClusterPolicy `kca23-disallow-latest` 규칙 `image-tag`, Pod·kca23, pattern `"!*:latest"`, Enforce |
| `02-deploy-latest.yaml` | Deployment `web-latest` nginx:latest |
| `03-deploy-pinned.yaml` | Deployment `web-pinned` nginx:1.27 |
| `04-cpol-autogen-none.yaml` | 01에 주석 `autogen-controllers: none` |
| `05-cpol-selector.yaml` | ClusterPolicy `kca23-selector`, 01 규칙에 `selector.matchLabels.tier: web` |
| `06-cpol-namespace.yaml` | ClusterPolicy `kca23-no-default-ns` 규칙 `no-default`, pattern `metadata.namespace: "!default"` |
| `07-deploy-ns.yaml` | Deployment `web-ns` nginx:1.27, 템플릿에 namespace 없음 |
| `08-pod-latest.yaml` | Pod `bare-latest` nginx:latest |
| `09-cpol-ann-dcj.yaml` | 01 규칙, 이름 `kca23-ann-dcj`, 주석 `Deployment,CronJob` |
| `10-cpol-ann-cj.yaml` | 01 규칙, 이름 `kca23-ann-cj`, 주석 `CronJob` |
| `11-cpol-sel2-ann.yaml` | ClusterPolicy `kca23-sel2`, 주석 `Deployment`, 규칙 `image-tag`(01과 같음) + `team-label`(selector `tier: web`) |
| `12-deploy-web-sel.yaml` | Deployment `web-sel` nginx:latest, 템플릿 라벨 `app: web` |
| `13-cpol-team-deny.yaml` | ClusterPolicy `kca23-team` 규칙 `team-label`, deny key `{{ request.object.metadata.labels.team \|\| '' }}` Equals `""` |
| `14-team-workloads.yaml` | `d-top`(Deployment 겉면 `team: a`), `d-tpl`(템플릿 `team: a`), `cj-top`(CronJob 겉면·`jobTemplate.metadata` `team: a`, Pod 템플릿 없음) |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-009.md` |
| 시작 상태 | 13단계 뒤 그대로(과제 정책은 이름이 달라 다른 정책과 무관) |
| 판정 | `KCA_Q009_FILE=my-deploy-only.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-009.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 최상위 `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 1줄, `metadata.name` = `kca23-deploy-only`) → reset → 0~13단계 → 답안 apply(실패면 판정 생략) → 문항 검증 명령 3개(`condition met` 전체 일치, 자동 규칙 출력 = `autogen-image-tag  ["apps/v1/Deployment"]` 한 줄·`autogen-cronjob` 없음, 설정 한 줄 전체 일치) |
| 음성 사본 | 주석 `Deployment` → `Deployment,CronJob` → `autogen-cronjob-image-tag` 줄 생김 → 정답 상태와 다름 확인 → 풀이 다시 apply |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q009_FILE 없음`(실습 판정 전 중단) |
| 문항과 다른 점 | 없음(이번 정비에서 문항 수정 안 함), 검증 명령 3개 = 현재 문항 원문(문자 단위), 1번 `kubectl wait`는 2026-12-02 문항 정비에서 추가된 명령 → verify·가이드에 반영 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 정책 변경 직후 반영 | 가이드 `sleep 5`·막힐 때 재조회, verify는 status 전체 일치·서버 dry-run 결과까지 2초 간격 30회 재시도(판정 아님, 초과 시 WARN, 다음 step이 판정) |
| 10단계 정책 | `kca23-no-default-ns`는 kca23의 모든 Deployment를 거부, 11단계 첫 명령으로 삭제 |
| 11단계 정책 | `kca23-ann-dcj`는 latest Deployment를 거부, 11단계 끝에서 삭제(12단계 결과와 분리) |
| autogen 경고 | Pod를 match하는 규칙이 있고 주석이 있으며 값이 `none`이 아니고 `CronJob,DaemonSet,Deployment,Job,StatefulSet` 목록과 다르면 정책 생성 시 `Warning: Policies that match Pods apply to all Pods ...`(11·12단계·과제, selector로 자동 생성이 생략돼도 표시), 정상 |
| 6단계 이벤트 | ReplicaSet이 재시도하며 FailedCreate 이벤트 누적, 가이드는 앞 2줄만 표시 |
| 거부 종료값 | 거부 단계는 파이프 없이 실행, verify는 kubectl 종료값 1만 통과 |
| deprecated 경고 | `kyverno.io/v1 ClusterPolicy is deprecated` 줄은 가이드·verify 판정에서 제외 |

## 근거

| ID | 내용 |
|---|---|
| D14 | Autogen (1.19): 규칙 이름, 주석 `pod-policies.kyverno.io/autogen-controllers`, 생략 조건, 변수 변환 |
| D97 | Kubernetes admission(컨트롤러가 만드는 Pod도 admission 대상) |
| D137 | v1.19.2 `validate.go` `podControllerAutoGenExclusion` 경고 |
| D199 | v1.19.2 `autogen.go` 기본 컨트롤러·`CanAutoGen`(규칙 하나라도 생략 조건이면 정책 전체)·`computeRules` |
| D200 | v1.19.2 `rule.go` `autogen-`·`autogen-cronjob-` 이름, 주석 목록 CronJob 분리, `podReplacementRules`·`cronJobReplacementRules` |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_23_steps.json` (`exp` = 2026-12-02 L3 실제 출력과 같음) |
| 출력 수집 | `../_tools/guide_walk.py KCA_23 legacy` → `out/KCA_23-legacy.json`, setup 출력 `out/KCA_23-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_23_guide_build.py` (수집 출력의 명령이 steps.json과 같으면 실제 출력, 다르면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_23`) |

## L3 확인 결과 (2026-12-02)

| 단계 | 확인 | 결과 |
|---|---|---|
| 11 | 두 파일 apply 경고 | deprecated·autogen 경고 각 1줄(중복 제거) |
| 11 | `rules[1].validate.pattern` | `{"spec":{"jobTemplate":{"spec":{"template":{"spec":{"containers":[{"image":"!*:latest"}]}}}}}}` 예상과 같음 |
| 11 | cluster 범위 delete | `clusterpolicy.kyverno.io "<이름>" deleted`(namespace 꼬리 없음) |
| 12 | 규칙 2개 Pod·주석 Deployment 경고 | 1줄, `status.autogen` `{}`, `web-sel` dry-run 통과(대기 초과 없음) |
| 13 | deny key 원문 | `{{ request.object.spec.template.metadata.labels.team \|\| '' }}`·`{{ request.object.spec.jobTemplate.spec.template.metadata.labels.team \|\| '' }}` |
| 13 | 다중 문서 dry-run | stdout `d-tpl created` 먼저, 오류 두 건 사이 빈 줄 1개, 메시지 따옴표 없음 `autogen-team-label: team label required`, 종료값 1 |
| 과제 | 문항 정답 상태 | `condition met` → `autogen-image-tag  ["apps/v1/Deployment"]` 한 줄 → `Enforce kca23 !*:latest false kca23`, 문항과 같음 |
| 과제 | 음성 사본·풀이 재적용 | `autogen-cronjob-image-tag` 생김 → 판정이 잡음, 풀이 재적용 rc 0 |
| 전체 | 예상 출력과 차이 | 화면 표시만(rollout 첫 줄 유무·AGE·이벤트 시각·Pod 해시·오류 사이 빈 줄), 판정 차이 없음 |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 11단계 주석 값별 규칙·CronJob 패턴 경로 | CLI apply·D199·D200 | 일치 | 예 | D199 `computeRules`, D200 `generateCronJobRule` |
| 12단계 selector 하나로 정책 전체 생략·latest Deployment 통과 | CLI apply `pass: 0`·D199 | 일치 | 예 | D199 `CanAutoGen` |
| 13단계 deny key 변환·d-top·cj-top 거부·메시지 형식 | CLI apply·D200·15강 실행 출력 형식 | 일치(실제 webhook 문구는 미재현) | 예 | D200 `podReplacementRules`·`cronJobReplacementRules`, L3 2026-12-02 실제 문구 일치 |
| autogen 경고 조건 | 11·12단계·과제 | 일치, 조건 설명 보강 제안 | 예 | D137 `podControllerAutoGenExclusion`, README 알려진 문제 수정 |
| verify 함정(dropw·파이프 없음·`${VAR:?}`·bash 3.2·과제 원문·음성) | 반영 | 과제 settle 실패 미기록·음성 조회 종료값 누락·rc_deny 주석 부정확 | 아니오 | 지적 3건 수정, 모의 125/0·음성 모의 2건 FAIL 검출 |
| reset 범위 | 정책 7개·과제 정책·Namespace 재생성 | 일치 | 예 | `lib.sh` `lab_reset` |
| README 사실 | - | 경고 조건 설명·exp 출처·문항 차이 표현 | 아니오 | 3곳 수정 |
| 슬라이드 장 매핑 | 덱 data-id S01~S59 대조, steps.json 15단계·README 슬라이드 열·가이드 고정 카드 9개(S05·S06·S07×2·S39·S40·S41·S57·덱 미사용 2)·문항 slide 13개 | 대기(한도, 2026-12-02 실행 시 사용 한도 오류) | - | 덱 `revised/KCA_23` 59장, notes.md 순서표 |

| 원문 | 경로 |
|---|---|
| 프롬프트 | `scratchpad/lec23/lab/codex-prompt.txt` |
| 결과 | `scratchpad/lec23/lab/codex.txt` |
| 장 매핑 프롬프트·결과 | `scratchpad/lec23/finish/codex-prompt.txt`·`codex.txt` (한도 오류) |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
