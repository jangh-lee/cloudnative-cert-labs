# KCA 24 실습 Cleanup

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2 기본 values) 단일, v1.20 이상 설치 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Cleanup Policies |
| 클러스터 | kind `kca24` |
| kubeconfig | `~/.kca-lab/kca24.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca24`·topic `cleanup`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| Namespace | `kca24`(실습·과제), `kca24-other`(정책 범위 비교), 둘 다 라벨 `lecture.kca/lab: kca24` |
| 처음 상태 | setup·reset: Namespace 2개, 집계 ClusterRole `kca24:cleanup-deployments`(Deployment get·list·watch·delete), 과제 Deployment 5개(`d-run`만 replicas 1), 정리 정책 없음 |
| 대기 | 매분 실행·TTL 대기는 명령마다 최대 150초, verify는 시간 초과 FAIL, 반영 대기(settle) 초과는 WARN |
| 이미지 | `registry.k8s.io/pause:3.10` (`d-run` Pod만 실행, 나머지 Deployment는 replicas 0) |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | 기준 v1.35.8, 허용 1.34~1.36(밖이면 setup 경고), 실습용 `~/.kca-lab/bin/kubectl`, 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02~08(colima·kind `kca24`): setup rc 0 → guide_walk 13단계(과제는 문항 개정본 명령) → verify 풀이 pass=143 fail=0 WARN 0(음성 2개 같은 채점 FAIL 3·5건) → teardown, 2026-12-08 setup 재실행 → 패키지 압축 해제본 verify pass=112 fail=0(과제 SKIP) → 학습자 답안 `KCA_Q118_FILE=my-q118.yaml`(실습 폴더 기준 상대 경로) pass=135 fail=0 → teardown. 로그 `qa/KCA_24_L3_{setup,setup2,walk,verify,verify_my,verify_pkg,teardown}.log`. L1: `bash -n`(bash 3.2) 6개·YAML 13개+풀이·steps.json 명령 = verify 명령·과제 명령 3개 = 문항 개정본 원문·CLI v1.19.2 apply·가이드 UI 17/17·publish_check |
| 슬라이드 장 | 2026-12-08 덱 `revised/KCA_24` 51장 data-id 대조: steps.json 13단계·README 슬라이드 열·가이드 고정 카드(S05·S06·S07×2·S35·S36·과제 S37·S38·S49·덱 미사용 2)·문제 해결 S39, 가이드 재빌드(L3 수집본 출력 유지, 과제 pass=135·SKIP pass=112 = L3 로그) |
| 04·07강과 연결 | 04강 cleanup controller 매분 삭제 → 오늘 schedule·match·exclude·conditions(`target`)·ClusterCleanupPolicy, 07강 cleanup 권한 집계 → 오늘 1·2단계 거부·허용과 TTL 감시 권한(11단계) |
| 범위 제외 | DeletingPolicy·NamespacedDeletingPolicy(CEL, v1.20), `ttlReconciliationInterval` 값 변경(07강 flag), cleanup 메트릭(30강) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치(helm 재시도 2회)·이미지 태그 확인 → 정책 webhook 대기 → cleanup webhook 대기(Secret CleanupPolicy 서버 dry-run 권한 거부 응답) → reset과 같은 처음 상태 |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~11단계 자동 실행·판정, reset 후 문항 KCA-D5-118 풀이(또는 `KCA_Q118_FILE`) 판정, 풀이 파일이면 음성 사본 2개 |
| `./reset.sh` | Kyverno 준비 확인 → 두 Namespace 실습 라벨 확인 → 실습 외 리소스(이 회차 라벨이 아닌 객체, 기본 SA·root CA·이벤트·Kyverno 보고서·실습 Deployment 하위 객체 제외) 있으면 아무것도 지우지 않고 중단 → 라벨·이름(`kca24-batch-other`) ClusterCleanupPolicy → 라벨·이름(`kca24-batch`·과제 `kca24-idle`) CleanupPolicy → 라벨·이름 ClusterRole 2개 → Namespace 2개 삭제 → 처음 상태 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터, 전용 kubeconfig·로컬 id 파일만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `03-cms.yaml`, 집계 ClusterRole 목록, `auth can-i delete configmaps` | ConfigMap 6개, `kca24:cleanup-deployments`만, `no` | 적용 전 | S10 |
| 1 | `10-cleanpol-batch-reqobj.yaml` | 거부 `has no permission to delete kind ConfigMap`, CleanupPolicy 없음 | 적용 전 | S11·S12 |
| 2 | `11-clusterrole-cleanup-cm.yaml` → 10 | `yes`, `kca24-batch created`, `last=` 빈 값 | 적용 후 (1 ↔ 2) | S14 |
| 3 | cleanup controller 로그에서 조건 오류 대기(최대 150초), 실행 기록, batch ConfigMap 목록 | 생성 다음 분 경계 실행에서 `failed to resolve request.object.data.phase ... Unknown key "object" in path`, `last=` 빈 값, `cm-done` 남음 | 적용 전 | S17 |
| 4 | `12-cleanpol-batch.yaml` → 5초 뒤 목록·실행 기록 | 고친 직후 실행: `cm-done` 삭제, `cm-pinned`(exclude)·`cm-run`(조건)·`cm-other`(Namespace) 남음, `last` = apply 시각(분 경계 아님) | 적용 후 (3 ↔ 4) | S19 |
| 5 | `13-ccpol-6field.yaml` | 거부 `schedule spec in the cleanupPolicy is not in proper cron format` | 적용 전 | S22·S23 |
| 6 | `14-ccpol-batch-other.yaml` → `wait --for=delete cm-other` | `cm-other` 삭제, kca24 batch 2개 남음, 첫 실행 = 생성 다음 분 경계 | 적용 후 (5 ↔ 6) | S24 |
| 7 | `20-cm-ttl.yaml`(ttl 40s) | 생성 후 약 40초에 삭제(`elapsed` 35~60초) | - | S27 |
| 8 | 0단계 `aged`에 `label cleanup.kyverno.io/ttl=1m` | 라벨 직후 삭제(`elapsed` 15초 이하, wait 전에 지워지면 condition met 줄 없음), 만든 지 65초 이상 | - | S29 |
| 9 | `21-deploy-ttl.yaml`(ttl 40s, replicas 0) | 둘 다 삭제, ReplicaSet은 `ttl-orphan`만 주인 `<none>`으로 남음 | 주석 없음 ↔ Orphan | S31 |
| 10 | `22-cm-ttl-bad.yaml`(ttl soon) | 경고 `cleanup.kyverno.io/ttl label value cannot be parsed as any recognizable format`, 생성 | - | S33 |
| 11 | `23-secret-ttl.yaml`(ttl 10s), `auth can-i watch secrets` | `no`, 30초 뒤 `ttl-bad`·`ttl-secret` 모두 남음 | - | S34 |
| 과제 | `exams/items/KCA-D5-118.solution.yaml` (공개 zip 제외) | reset → Deployment 5개 → 정책 구조 1줄 → `d-zero`만 삭제 → `last=<t>` | - | S37·S38 |
| 자료 받기 | `KCA_24_lab.zip` | `cd KCA_24 && ls` 파일 목록 | - | S06 |
| 도구 확인 | Docker·kind·helm·`~/.kca-lab/bin/kubectl` v1.35.8 | 버전 4줄 | - | S05 (실습 전제 표, 출력 없음) |
| setup·env·reset | `./setup.sh` → `source ./env.sh` / `./reset.sh` | `준비 완료: kca24 (Kyverno v1.19.2)` / `초기화 완료: kca24, …` | - | S07 |
| 결과 비교 | 가이드 결과 표 | 대상 9행·문서·v1.19.2 소스 대조 4행 | - | S35 (CleanupPolicy·TTL 비교) · S36 (시뮬레이션, 3·4·6단계 실측) |
| 전 단계 판정 | `./verify.sh`(풀이 없음) | `SKIP`·`RESULT pass=112 fail=0` | - | 덱 미사용 |
| 진단 | 「알려진 문제」·가이드 문제 해결 | - | - | S39 |
| 정리 | `./reset.sh`·`./teardown.sh` | `초기화 완료`·`정리 완료` | - | S49 |

## 결과표

| 대상 | 결과 | 판정 위치 | 단계 |
|---|---|---|---|
| `cm-done` | request.object 조건 실행 오류로 남음, target 조건 고친 직후 삭제 | conditions | 3~4 |
| `cm-pinned` | 남음 | exclude `names` | 4 |
| `cm-run` | 남음 | conditions(`running`) | 4 |
| `cm-plain` | 남음 | match(batch 라벨 없음) | 4 |
| `cm-other` | CleanupPolicy 남음, ClusterCleanupPolicy 삭제 | 정책 범위 | 4·6 |
| `ttl-40s` | 생성 후 약 40초 삭제 | TTL 기간 | 7 |
| `aged` | 라벨 직후 삭제 | TTL 기준 `creationTimestamp` | 8 |
| `ttl-bg`·`ttl-orphan` | ReplicaSet 삭제·남음 | `cleanup.kyverno.io/propagation-policy` | 9 |
| `ttl-bad`·`ttl-secret` | 생성, 안 지워짐 | TTL 값 해석·감시 권한 | 10~11 |

| 항목 | 문서 (1.19) | v1.19.2 소스 | 단계 | 근거 |
|---|---|---|---|---|
| TTL 기간 기준 | 라벨을 관측한 때부터 | `parseDeletionTime`: `creationTimestamp` + 기간 | 8 | D31, D33, D207 |
| TTL 삭제 시각 | `ttlReconciliationInterval` 주기 | 주기는 종류·권한 재발견, 객체마다 `queue.AddAfter(남은 시간)` | 7 | D33, D211, D214 |
| 첫 실행 | schedule | `GetExecutionTime`: `lastExecutionTime` 없으면 `creationTimestamp` 다음 cron 시각, 성공한 실행 뒤에만 `time.Now()` 기록 | 3·6 | D205, D206 |
| 조건 오류 | - | `cleanup()`이 조건 오류를 모아 반환 → 상태 미기록, 짧은 재시도(L3: 5초 안 4회) 뒤 큐에서 빠져 다음 cron 시각에도 실행 안 함, 정책 spec 수정 시 밀린 실행 즉시 | 3~4 | D206 |
| schedule 형식 | cron | 생성 검증 robfig `ParseStandard` 5필드(실행은 supercronic `cronexpr`) | 5 | D205, D212 |
| TTL 값 오류 | - | TTL 웹훅이 경고와 함께 허용, 컨트롤러는 로그만 | 10 | D210 |
| TTL 권한 | watch·list·delete 필요 | 웹훅은 권한 부족을 로그만, 관리자는 권한 있는 종류만 감시 | 11 | D33, D207, D210, D214 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca24`·`kca24-other` |
| `01-clusterrole-cleanup-deploy.yaml` | 집계 ClusterRole `kca24:cleanup-deployments`(apps deployments get·list·watch·delete), 과제 전제 |
| `02-deploy-task.yaml` | 과제 Deployment `d-zero`·`d-keep`·`d-run`·`d-plain`(kca24), `d-other`(kca24-other), 라벨 `tmp`·`keep` |
| `03-cms.yaml` | ConfigMap `aged`(라벨 없음), `cm-done`·`cm-pinned`(batch, done), `cm-run`(batch, running), `cm-plain`(done), `cm-other`(kca24-other, batch, done) |
| `10-cleanpol-batch-reqobj.yaml` | CleanupPolicy `kca24-batch`, schedule `* * * * *`, match ConfigMap `batch: "true"`, exclude `names: [cm-pinned]`, conditions `{{ request.object.data.phase }}` Equals done |
| `11-clusterrole-cleanup-cm.yaml` | 집계 ClusterRole `kca24:cleanup-configmaps`(configmaps get·list·watch·delete) |
| `12-cleanpol-batch.yaml` | 10에서 conditions key만 `{{ target.data.phase }}` |
| `13-ccpol-6field.yaml` | ClusterCleanupPolicy `kca24-batch-other`, schedule `0 * * * * *` |
| `14-ccpol-batch-other.yaml` | 13에서 schedule `* * * * *`, match ConfigMap `namespaces: [kca24-other]`·batch, conditions target |
| `20-cm-ttl.yaml` | ConfigMap `ttl-40s`, `cleanup.kyverno.io/ttl: 40s` |
| `21-deploy-ttl.yaml` | Deployment `ttl-bg`(주석 없음)·`ttl-orphan`(`cleanup.kyverno.io/propagation-policy: Orphan`), ttl 40s, replicas 0 |
| `22-cm-ttl-bad.yaml` | ConfigMap `ttl-bad`, ttl `soon` |
| `23-secret-ttl.yaml` | Secret `ttl-secret`, ttl 10s |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-118.md` |
| 시작 상태 | `./reset.sh`: Namespace 2개, Deployment 5개, 집계 ClusterRole `kca24:cleanup-deployments`, 정리 정책 없음 |
| 판정 | `KCA_Q118_FILE=my-q118.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-118.solution.yaml` |
| verify 순서 | 답안 파일 확인(reset 전: 최상위 `apiVersion: kyverno.io/v2`·`kind: CleanupPolicy` 각 1줄, `name: kca24-idle`·`namespace: kca24`) → 실습 0~11 → reset → 시작 Deployment 5개 확인 → 답안 apply(실패면 판정 생략) → 공통 채점: 문항 검증 명령 3개(정답 상태와 전체 일치) + 정책 라벨 + 적용된 spec 구조(`tmp` match·`exclude`·`keep`·`target.spec.replicas`, `request.object` 없음) → `delete -f` → 음성 2개(풀이 파일일 때만) → reset |
| 음성 사본 | 같은 공통 채점을 돌려 FAIL이 1건 이상 나와야 통과(음성 판정은 neg-PASS·neg-FAIL로 따로 셈). exclude 블록 삭제 → `d-keep`도 삭제·구조 검사 실패, `target.spec.replicas` → `request.object.spec.replicas` → 실행 오류로 `d-zero` 남음(150초)·`last` 빈 값·구조 검사 실패 |
| pass 수 | L3 실측: 학습자 답안 135(실습 112 + 과제 23), 패키지 SKIP 112, 풀이 파일 143(음성 8 포함) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q118_FILE 없음`(실습 판정 전 중단) |
| 실습·과제 차이 | 실습: ConfigMap 대상, exclude `names`, `target.data.phase`, 권한은 실습 2단계에서 추가. 과제: Deployment 대상, exclude 라벨 `keep`, `target.spec.replicas` 숫자 비교, 권한은 처음 상태에 포함 |
| 문항과 다른 점 | 없음. 문항 개정본(2번 `wait ... >/dev/null && echo "d-zero=deleted"`, 3번 `wait --for=jsonpath='{.status.lastExecutionTime}' --timeout=30s`)의 정답 상태 3개가 L3 실제 출력(풀이·학습자 답안)과 일치. 터미널에는 kyverno.io/v2 deprecated Warning 줄이 함께 보임(판정은 제외). request.object 답안은 실행 오류로 `lastExecutionTime`이 기록되지 않아 3번 명령이 30초 뒤 출력 없이 끝남 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| 매분 실행 대기 | 3·6단계·과제 2번째 명령은 다음 분 경계까지 기다림, 가이드·verify 모두 최대 150초 |
| 3단계 로그 조회 | `--since=2m`, 정책 생성 뒤 2분 안에 실행해야 함(가이드는 2단계 바로 다음) |
| 4단계 즉시 실행 | 실행 오류로 큐에서 빠진 정책은 spec 수정 시 지난 예정 시각 기준으로 바로 실행, `kubectl wait` 시작 전에 지워질 수 있어 목록으로 확인 |
| 7단계 elapsed | ConfigMap 권한 추가(2단계) 뒤 TTL 관리자가 다음 발견 주기(최대 1분)에 감시를 시작, 2단계와 7단계 사이가 1분보다 짧으면 지연 가능(verify는 3·4·6단계 대기로 충분) |
| 8단계 전제 | `aged`가 만든 지 1분 이상이어야 함(3·6단계 분 경계 대기·7단계 40초로 최소 약 100초), verify는 65초 미만이면 FAIL |
| 거부·no 종료값 | 1·5단계 거부와 0·11단계 `can-i no`는 kubectl 종료값 1만 통과(`rc_deny`) |
| 다른 kind 클러스터 | setup이 경고만, 건드리지 않음 |
| reset 범위 | 클러스터 범위 이름(`kca24-batch-other`·ClusterRole 2개)이 실습 라벨 없이 있으면 아무것도 지우지 않고 중단, 삭제는 라벨 선택자와 실습 Namespace째만. 실습 Namespace 안 `kca24-batch`·`kca24-idle` CleanupPolicy는 라벨이 없어도 실습 소유로 간주 |
| 시간 계산 | `lastExecutionTime`·생성 시각 차이는 날짜 포함 초(자정·월·윤년 경계, 역방향 음수) |
| wait 종료값 | 7·8단계는 `echo`가 종료값을 덮어 `timed out`·`error` 문구와 elapsed 범위로 판정, 과제 Q2는 마지막 get 종료값이라 wait 시간 초과·오류는 `d-zero=deleted` 줄 없음과 `d-zero`가 남은 목록으로 판정, Q3은 `wait --for=jsonpath` 30초 초과 시 출력 없음으로 판정 |
| v1.20 이상 | setup이 v1.19.2 고정·이미지 태그 확인 |

## L3 확인 결과

| 단계 | 확인 | 실측 (2026-12-02, kind `kca24`) | 예상과 |
|---|---|---|---|
| setup | cleanup webhook 대기 확인 | `has no permission to delete kind Secret` 응답으로 통과(첫 실행은 이 확인의 종료값 1이 `set -e`에 걸려 실패 → `\|\| true` 수정 후 통과) | 수정 |
| 2 | request.object 조건 정책 생성 | 생성됨 | 같음 |
| 3 | request.object 조건 첫 실행 | 생성 다음 분 경계(13:02:00)에 `failed to resolve request.object.data.phase ... Unknown key "object" in path`, 실행 전체가 오류 → `lastExecutionTime` 미기록, 5초 안 재시도 4회 뒤 `Failed to process request`로 큐에서 빠지고 다음 분에도 다시 안 돎, cm-done 남음 | 다름: 「실행 뒤 lastExecutionTime 기록·cm-done 남음」 예상 → 단계 재설계(로그로 오류 확인) |
| 4 | target으로 수정 | 수정 즉시 밀린 실행(지난 예정 시각 기준) → cm-done 삭제, `last` = apply 시각(13:24:03, 분 경계 아님), `kubectl wait` 시작 전에 삭제 | 다름: 다음 분 경계 예상 → 목록·기록으로 확인 |
| 5 | 6필드 거부 원문 | `spec.schedule: Invalid value: "0 * * * * *": schedule spec in the cleanupPolicy is not in proper cron format` | 같음 |
| 6 | 첫 실행 시각 | 생성 13:24:08 → 실행 13:25:00(다음 분 경계), cm-other 삭제 | 같음(3단계에서 6단계로 옮겨 확인) |
| 7 | TTL 40s 삭제 시각 | `elapsed=40s`(L3 walk·verify 모두 40초), 1분 주기 경계 아님 → 객체마다 남은 시간 뒤 예약 | 같음(소스), 문서 「주기마다」와 다름 |
| 8 | TTL 기간 기준 시각 | 만든 지 154초 지난 `aged`에 `ttl=1m` → `elapsed=0s`(wait 전 삭제, condition met 줄 없음), 이전 실행 `ttl=2m`·128초 → 0초 | 같음(소스 `creationTimestamp`), 문서 「라벨 관측 시점부터」(60초 뒤 삭제)와 다름 |
| 9 | Orphan 전파 | `ttl-orphan` ReplicaSet 주인 `<none>`으로 남음, `ttl-bg` ReplicaSet 삭제 | 같음 |
| 10 | TTL 값 경고 | `Warning: cleanup.kyverno.io/ttl label value cannot be parsed as any recognizable format (parsing time "soon" as "2006-01-02": cannot parse "soon" as "2006")`가 created 줄 앞에 표시 | 같음 |
| 11 | Secret TTL | `can-i watch secrets` `no`, 30초 뒤 `ttl-secret`·`ttl-bad` 남음 | 같음 |
| 과제 | 정답 상태 3개(문항 개정본) | 풀이·학습자 답안 모두 `kca24 schedule=* * * * * kind=Deployment`, `d-zero=deleted` + 4줄, `last=<t>` 일치. 음성 noexclude(FAIL 3건)·reqobj(FAIL 4건)를 같은 채점으로 검출 | 같음 |

## 근거

| ID | 내용 |
|---|---|
| D31 | Cleanup Policies (1.19): schedule·match·exclude·conditions·`target`, TTL 라벨 |
| D33 | TTL Cleanup: 라벨 형식·권한·주기 |
| D86 | kubectl wait (`--for=delete`) |
| D114 | chart 3.9.2 cleanup-controller ClusterRole aggregationRule |
| D116 | v1.19.2 `validation/cleanuppolicy/validate.go` delete·list 권한 검사 |
| D205 | v1.19.2 `cleanup_policy_types.go` ValidateSchedule·GetExecutionTime |
| D206 | v1.19.2 `controllers/cleanup/controller.go` 범위 → match → exclude → conditions(target), lastExecutionTime |
| D207 | v1.19.2 `controllers/ttl/utils.go` 권한·parseDeletionTime |
| D208 | v1.19.2 `controllers/ttl/controller.go` propagation-policy 주석 |
| D209 | v1.19.2 `api/kyverno/constants.go` TTL 라벨·주석·날짜 형식 |
| D210 | v1.19.2 TTL 웹훅 handlers.go(경고와 함께 허용) |
| D211 | v1.19.2 `cmd/cleanup-controller/main.go` ttlReconciliationInterval 1m |
| D212 | robfig/cron v1.2.0 ParseStandard 5필드 |
| D213 | kube-openapi strfmt ParseDuration |
| D214 | v1.19.2 `controllers/ttl/manager.go` 권한 있는 종류만 감시 |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_24_steps.json` (`exp` = 예상 출력, L3 뒤 실제 출력으로 갱신) |
| 출력 수집 | `../_tools/guide_walk.py KCA_24 legacy` → `out/KCA_24-legacy.json`, setup 출력 `out/KCA_24-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_24_guide_build.py` (수집 출력의 명령이 steps.json과 같을 때만 실제 출력, 아니면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_24`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0~11단계 예상 결과 | L3 실측 | 전부 일치, 10단계 Warning 표시 확인 | 일치 | `qa/KCA_24_L3_verify.log`, response.go |
| README 3·8단계 표기 | lastExecutionTime 미기록, 120초 표기 없음 | 표기 오류 지적 | 불일치(Codex 오지적) | README 직접 확인 |
| rc_deny·settle·dropw·rm | 통과 | 통과 | 일치 | verify.sh |
| 시간 초과 판정 | echo가 wait 종료값 덮음 | 7·8단계·Q2 종료값 지적 | 반영 | 7·8단계 `timed out·error` reject + elapsed, Q2는 `d-zero=deleted` 줄·목록 전체 일치 |
| gap 계산 | 하루 넘김 1회만 | 날짜 다르면 무조건 하루 가산 | 반영 | 날짜 포함 초(자정·월·윤년·역방향) |
| 학습자 답안 채점 | 결과만 | 구조 미검증 | 반영 | 적용된 spec 구조 검사 5개 |
| 음성 사본 | 별도 판정 | 일반 채점 FAIL 미확인 | 반영 | 같은 채점을 음성 모드로 실행, FAIL 3·5건 |
| reset 범위 | 이름 삭제 | 이름만 같은 객체 삭제 위험 | 반영 | 클러스터 범위 이름은 실습 라벨 확인 후 중단, 삭제는 라벨·Namespace만 |
| pass 수 | 142 | 로그 141 | 반영 | L3 실측 풀이 143·학습자 답안 135·패키지 112 |
| Orphan·YAML≠풀이·과제 명령·setup 전제 | 통과 | 통과 | 일치 | lib.sh, 문항 개정본 |
| 슬라이드 장(2026-12-08) | steps·README·가이드 장 번호, 문항 slide 8개, 결과 비교 S35·S36 | 모두 일치, 결과 비교 「문서와 다른 곳 4행」 표현 지적 | 반영 | 덱 data-id S01~S51, 표현 「문서·v1.19.2 소스 대조 4행」 |
| manifest sha(2026-12-08) | 21개 일치 | 21개 일치 | 일치 | 재계산 |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
