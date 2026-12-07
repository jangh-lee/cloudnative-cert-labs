# KCA 13 실습 Policy Settings

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D4 Common Policy Settings |
| 클러스터 | kind `kca13` |
| kubeconfig | `~/.kca-lab/kca13.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca13`·topic `policy-settings`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca13-dev`·`kca13-prod` (과제 KCA-D4-027 시작 조건과 같음) |
| Kyverno 응답 없음 | 2·4단계에서 `docker exec kca13-control-plane pkill -STOP -x kyverno`로 admission controller 프로세스를 일시 정지 → 요청이 timeout 10초 뒤 실패 → `-CONT`로 재개, reset·setup·verify 종료 시 재개 |
| 정상 종료와 차이 | admission controller를 replicas 0으로 정상 종료하면 Kyverno가 webhook 구성(`kyverno-resource-validating-webhook-cfg` 등)을 지워 Fail 정책도 요청을 막지 않음(L3 확인), Service selector 교체는 API 서버의 기존 연결이 유지돼 Fail도 통과(L3 확인), 그래서 프로세스 일시 정지 사용 |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02(macOS arm64 colima, kind v0.33.0·node v1.35.8·Kyverno v1.19.2: setup → guide_walk 0~7·과제 → verify pass 146 fail 0 → 패키지 verify → teardown, 로그 `qa/KCA_13_L3_*.log`), L1(`bash -n`(bash 3.2)·YAML·steps.json·가이드 UI), 가이드 출력 = 실제 출력 |
| 슬라이드 | 기준 덱 `revised/KCA_13` 49장: S06 (실습 전제), S07·S08 (자료 받기·준비), S10·S12·S13·S16·S17·S19·S21·S22·S24·S25·S26·S29·S30·S33·S34 (실습 02~16), S18·S28·S32 (YAML), S36·S37 (과제), S47 (정리) |
| 08강과 연결 | 08강 6·7단계 webhook 이름 = failurePolicy를 1·3단계에서 다시 보고, 08강 8단계(3개 중 1개 삭제 → 계속 거부)와 달리 2·4단계는 Kyverno가 응답하지 않음 |
| 12강과 연결 | 4단계 Ignore로 통과한 위반 Pod를 background 스캔 리포트로 확인, 6단계 `admission: false` + `background: true` |
| 범위 제외 | PolicyReport 구조·결과 5종 14강, `--webhookTimeout`·`forceFailurePolicyIgnore` 변경 07강 방식(values), `webhookConfiguration.matchConditions`(정책별 webhook), 구 필드 `spec.validationFailureActionOverrides` |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치·이미지 태그 확인 → 멈춘 kyverno 프로세스 재개·admission controller 1개 확인 → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca13-dev`·`kca13-prod`·기존 Pod `old-latest`(정책 없이 생성), 재사용 클러스터의 실습 정책·Pod는 유지(처음 상태는 `./reset.sh`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~7단계 자동 실행·판정, reset 후 문항 KCA-D4-027 풀이(또는 `KCA_Q027_FILE`) 판정, 끝날 때 kyverno 프로세스 재개·admission controller 복구(실패 시 비정상 종료) |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 멈춘 kyverno 프로세스 재개·admission controller 1개 복구 → 라벨 정책·과제 정책(`kca13-require-owner`·`kca13-no-latest`) 삭제 → Namespace 2개 삭제 → Namespace·`old-latest` 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get pods -A -L owner`, `get clusterpolicy`, webhook 이름·failurePolicy·timeout, admission controller | `old-latest` `ops`, 정책 없음, `protect-generation-labels.kyverno.svc Fail 10`만, `1/1` | - | S10 |
| 1 | `11-cpol-team-fail.yaml` → 정책 값 → webhook → `02`·`03` 서버 dry-run | `fp= to=`, `validate.kyverno.svc-fail Fail 10`, `with-team` 허용·`no-team` 거부 | - | S12·S13 |
| 2 | 프로세스 정지 → 상태 `T` → `02-pod-team-ok.yaml` 서버 dry-run(시간 측정) → 재개 → `03` 서버 dry-run | `failed calling webhook "validate.kyverno.svc-fail"`·`context deadline exceeded`·`elapsed 10s`, 재개 뒤 `no-team`이 규칙 `need-team`으로 거부 | 적용 전 | S16·S17 |
| 3 | `12-cpol-team-ignore.yaml` → webhook → `03` 서버 dry-run | `validate.kyverno.svc-ignore Ignore 10`(svc-fail 없음), `no-team` 거부(`svc-ignore`) | - | S19 |
| 4 | 프로세스 정지 → `03-pod-no-team.yaml` 생성(시간 측정) → 재개 → `probe` → 리포트(최대 120초) | `pod/no-team created`·`elapsed 10s`, 재개 뒤 `probe` 거부, `kca13-team need-team fail` | 적용 후 (2 ↔ 4) | S21·S22 |
| 5 | `13-cpol-team-to25.yaml` → webhook, `14-cpol-team-to5.yaml` → 정책 값·webhook, `15-cpol-to40.yaml`, `16-cpol-dup-timeout.yaml` | `Ignore 25`, 정책 `5`·webhook `Ignore 10`, `must be between 1 and 30 seconds`, `remove the deprecated field and use spec.webhookConfiguration.timeoutSeconds instead` | - | S24·S25·S26 |
| 6 | `kca13-team` 삭제 → `17-cpol-scan-off.yaml` → `18-cpol-scan.yaml` → webhook → `t1` 서버 dry-run → `old-latest` 리포트 | `disabling both admission and background processing is not allowed`, ADMISSION `false`·BACKGROUND `true`, `svc-` 줄 없음, `pod/t1`, `kca13-scan need-team fail` | - | S29·S30 |
| 7 | `19-cpol-ns-override.yaml` → `05-pod-prod-a.yaml`·`04-pod-dev-a.yaml` → `dev-a` 리포트(최대 120초) | `prod-a` 거부, `pod/dev-a created`, `kca13-ns-team need-team fail` | - | S33·S34 |
| 과제 | `exams/items/KCA-D4-027.solution.yaml` (공개 zip 제외) | reset → 음성 3개 거부 → `fp=Ignore to=15 adm=true`·`adm=false` → `svc-ignore Ignore 15`(svc-fail 없음) → `p1` 거부·`d1`·`p2` 허용 → `old-latest` fail·UID 유지 | - | S36·S37 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca13-dev`·`kca13-prod` |
| `01-pod-old-latest.yaml` | Pod `kca13-prod/old-latest`, `nginx:latest`(`imagePullPolicy: IfNotPresent`), `owner: ops`, setup·reset이 정책 없이 생성 |
| `02-pod-team-ok.yaml` | Pod `kca13-prod/with-team`, `team: web` |
| `03-pod-no-team.yaml` | Pod `kca13-prod/no-team`, `team` 라벨 없음 |
| `04-pod-dev-a.yaml` | Pod `kca13-dev/dev-a`, `team` 라벨 없음 |
| `05-pod-prod-a.yaml` | Pod `kca13-prod/prod-a`, `team` 라벨 없음 |
| `11-cpol-team-fail.yaml` | ClusterPolicy `kca13-team`, failurePolicy 생략(Fail), 규칙 `need-team`, `team: "?*"`, Enforce, Namespace 2개 |
| `12-cpol-team-ignore.yaml` | 11 + `webhookConfiguration.failurePolicy: Ignore` |
| `13-cpol-team-to25.yaml` | 12 + `timeoutSeconds: 25` |
| `14-cpol-team-to5.yaml` | 12 + `timeoutSeconds: 5` |
| `15-cpol-to40.yaml` | ClusterPolicy `kca13-to40`, `timeoutSeconds: 40` (거부) |
| `16-cpol-dup-timeout.yaml` | ClusterPolicy `kca13-dup`, `webhookTimeoutSeconds: 20` + `webhookConfiguration.timeoutSeconds: 20` (거부) |
| `17-cpol-scan-off.yaml` | ClusterPolicy `kca13-scan`, `admission: false`·`background: false` (거부) |
| `18-cpol-scan.yaml` | ClusterPolicy `kca13-scan`, `admission: false`·`background: true`, Enforce, `kca13-prod` |
| `19-cpol-ns-override.yaml` | ClusterPolicy `kca13-ns-team`, Enforce, 규칙 `validate.failureActionOverrides` Audit `kca13-dev` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D4-027.md` |
| 시작 상태 | `./reset.sh`: 정책 없음, Namespace 2개, `kca13-prod/old-latest`, kyverno 프로세스 실행 중 |
| 판정 | `KCA_Q027_FILE=my-q027.yaml ./verify.sh`, 경로는 호출 위치 기준(없으면 실습 폴더 기준) 또는 절대 경로, 기본값 `../../exams/items/KCA-D4-027.solution.yaml` |
| verify 순서 | reset·`old-latest` UID 기록 → 음성 3개(서버 dry-run: `kca13-require-owner`에 `spec.failurePolicy: Fail` 추가, `kca13-no-latest` `background: false`, `timeoutSeconds: 45`) → 답안 apply → 문항 검증 명령 6개 + 정책 라벨·`svc-fail` 부재·`kca13-dev/d2`(owner 없음) 생성·리포트 `fail`·`kca13-prod/p3`(owner 있음) 허용·UID 보존 → 답안 delete |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | reset 전 `STOP: KCA_Q027_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 정지 상태로 종료 | 모든 실습 Pod 요청이 10초 뒤 `failed calling webhook`(Fail)·검사 없이 통과(Ignore), `./reset.sh`·`./setup.sh`가 재개, 1분 넘게 두면 liveness probe가 컨테이너 재시작 |
| 재개 직후 webhook 응답 | 가이드·verify 모두 위반 Pod 서버 dry-run이 규칙 `need-team`으로 거부될 때까지 30회 재시도(호출 실패와 구분) |
| 정지 중 호출 오류 문구 | `context deadline exceeded`, verify는 `failed calling webhook`·`timeout=10s`·`context deadline exceeded`·소요 9~12초 판정 |
| 정책 변경 직후 webhook 구성 | 가이드는 webhook 줄 2초 간격 30회 재시도 후 출력, verify는 정규식 `[[:space:]]+` 판정 |
| `protect-generation-labels.kyverno.svc` 줄 | 같은 webhook 구성에 항상 있음, 판정은 `validate.kyverno.svc-*` 줄 기준 |
| 리포트 생성 지연 | 가이드·verify 모두 결과 줄까지 재시도(2초 간격 60회) |
| `old-latest` 이미지 받기 | `nginx:latest`, setup·reset은 Ready 180초 초과 시 경고만(판정은 Pod 존재) |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D71 | Policy Settings 1.19 (`admission`, `failurePolicy`, `webhookTimeoutSeconds`, `webhookConfiguration`) |
| D122 | v1.19.2 `spec_types.go` (`GetFailurePolicy` 기본 Fail, 구 필드 동시 지정 거부, timeout 1~30) |
| D84 | v1.19.2 `common_types.go` (`WebhookConfiguration.timeoutSeconds` 기본 10) |
| D87 | v1.19.2 webhook controller (failurePolicy별 webhook, timeout = 기본값과 정책 값 중 큰 값, `admission: false` 정책 제외) |
| D139 | v1.19.2 `pkg/controllers/webhook/utils.go` (webhook 이름 `-fail`·`-ignore`, 30초 상한) |
| D137 | v1.19.2 `validate.go` (`disabling both admission and background processing is not allowed`) |
| D138 | v1.19.2 `engineresponse.go` (규칙 `failureActionOverrides` 우선) |
| D140 | v1.19.2 policycache controller (admission 비활성 정책 캐시 제외) |
| D127 | chart 3.9.2 clusterpolicies CRD (`admission` 기본 true, timeout 범위 스키마 없음) |
| D70 | Reports 1.19 (Background Scans) |
| D98 | Kubernetes Dynamic Admission Control (failurePolicy, timeoutSeconds) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_13_steps.json` (`exp` = 실행 전 예상 출력) |
| 출력 수집 | `../_tools/guide_walk.py KCA_13 legacy` → `out/KCA_13-legacy.json`, setup 출력 `out/KCA_13-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_13_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_13`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0·1·3단계 webhook 줄 | 정책 0개 `protect-generation-labels` 1줄, 생략 → `svc-fail Fail 10`, Ignore → `svc-ignore`만 | 동일 | 일치 | D87 `controller.go` 1242~1264·1386~1470, D122 277~295행, verify 0c·6e 전체 줄 비교로 강화 |
| 2·4단계 호출 실패 문구 | `no endpoints available` | ClusterIP 호출이라 고정 근거 없음 | 반영 | 프로세스 정지 방식 L3 실제 `context deadline exceeded` |
| 2단계 복구 확인 | 규칙 지킨 Pod 허용 | 호출 복구 증명 불가 | 반영 | 위반 Pod가 `need-team`으로 거부될 때까지 대기 |
| 2·4단계 중단 방법 | replicas 0 | 지적 없음 | L3로 교정 | replicas 0이면 webhook 구성이 지워져 Fail도 통과(L3 1차 FAIL 4건), selector 교체는 기존 연결 유지로 Fail도 통과(2차 FAIL 9건), 프로세스 SIGSTOP으로 변경 |
| 5단계 timeout | 5 → 10, 25 → 25, 40·구 필드 거부 | 일치, 5 대기는 이전 10으로 바로 통과 | 반영 | 25 → 5 순서, 정책 값 `5` 조회 추가, D87 1767~1773행, D122 343~385행 |
| 6·7단계 동작 | 거부·webhook 제외·리포트 fail | 일치, 리포트 시차 | 반영 | 결과 줄까지 60회 재시도, D137 235행, D138 218~263행, D140 121행 |
| verify 판정 | settle 후 최종 판정 | `settle_not` 조회 오류 통과, `; $ADM`이 실패 가림, rc 누락 | 반영 | 단계 분리·rc 검사, 조회 실패는 미충족 |
| EXIT trap | 종료 코드 보존 | 보존, 복구 실패 시 0 가능 | 반영 | 복구 실패면 비정상 종료 |
| 답안 경로 | 판정 끝에 FAIL | reset 전 확인 권장 | 반영 | reset 전 STOP |
| 음성 사본 awk | 문서 단위 변환 | 들여쓰기·따옴표 의존 | 부분 반영 | 이름 따옴표·timeout 따옴표·주석 허용, 변환 실패는 FAIL 메시지 |
| reset 순서·bash 3.2 | 적합 | 적합, Namespace 삭제 시한 없음 | 반영 | `--timeout=180s` |
| teardown `rm --` | 회차 공통 파일 유지 | `rm -f --` 권장 | 미반영 | 01~12 teardown과 동일 유지, 경로는 고정 파일명 |
| 과제 채점 범위 | 문항 검증 6개 | dev를 매칭에서 빼도 통과 가능 | 반영(verify만) | `d2` 생성·리포트 fail, `p3` 허용 추가, 문항 미수정 |
| 과제와 실습 유사도 | 라벨·값·이름 다름 | 19+13/14 조합과 구조 유사 | 미반영 | 규칙 `namespaces` 형식이 공식 기본 형식, 라벨(team↔owner)·timeout(25/5↔15)·Fail↔Ignore 다름 |
| 슬라이드 장 매핑 | 덱 data-id S01~S49 · 장별 제목·「n단계」·문항 ID 스크립트 대조 일치 | 대기(한도) | - | 덱 `revised/KCA_13` 49장 data-id, notes.md 순서표 |
