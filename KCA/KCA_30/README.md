# KCA 30 실습 Kyverno 메트릭

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2 기본 values) 단일, v1.20 이상 설치 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D6 Policy Management, Kyverno Metrics |
| 클러스터 | kind `kca30` |
| kubeconfig | `~/.kca-lab/kca30.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca30`·topic `metrics`·cluster·id) + 로컬 id |
| Namespace | `kca30`(ClusterPolicy 결과), `kca30-skip`(Namespace 범위 Policy·메트릭 exclude 대상), 둘 다 라벨 `lecture.kca/lab: kca30` |
| 처음 상태 | setup·reset: 빈 Namespace 2개, 실습 정책 없음, Kyverno chart 기본 values |
| 이미지 | `registry.k8s.io/pause:3.10` (Pod a·b·s1·s2·c) |
| 메트릭 조회 | `scrape.sh`: 전용 kubeconfig로 `kubectl port-forward`(빈 로컬 포트) → `curl /metrics` → 시작한 PID만 종료, 정규식 대기 60초(초과 WARN·종료값 1), IPv4 주소 `<IP>`로 치환 |
| 라벨 보기 | `pick.sh <메트릭> [라벨 ...]`(고른 라벨, 없으면 `라벨=<없음>`), `-k`(라벨 이름), `-u <라벨>`(값 목록) |
| 렌더링 단계 | 7·11·12단계와 과제 검증 1·2는 `helm template`만(클러스터 미변경) |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상, curl |
| kubectl | 기준 v1.35.8, 허용 1.34~1.36(밖이면 setup 경고), 실습용 `~/.kca-lab/bin/kubectl`, 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-08(colima, kind kca30): setup → guide_walk(0~12·과제 실제 출력, IP 0건) → verify 풀이 110/0 → 학습자 답안 106/0 → 패키지 SKIP 102/0 → teardown, 로그 `qa/KCA_30_L3_*.log`. L1: `bash -n` 8개·YAML 9개+풀이·Kyverno CLI apply·steps.json 명령 = verify 명령·과제 명령 2개 = 문항(d49b6bb) 원문·verify 모의 실행·가이드 UI 17/17·publish_check |
| 14강과 연결 | 14강 PolicyReport(Pod별 결과) → 오늘 메트릭(정책·결과별 누적 횟수), 1·10단계 비교 |
| 범위 제외 | ServiceMonitor·Grafana, metrics TLS(`metering.secure`), 실제 OpenTelemetry collector 연결(12단계는 렌더링만), CEL 정책 유형 메트릭(v1.20, 32강 부록) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검(curl 포함) → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치(`--reset-values`, helm 재시도 2회)·이미지 태그 확인 → metrics Service 4개·admission 인자 `--otelConfig=prometheus --metricsPort=8000` 확인(다르면 WARN) → 정책 webhook 대기 → reset과 같은 처음 상태 |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~12단계 자동 실행·판정, 과제 KCA-D6-027(답안 `KCA_Q027_FILE` → `answer/kca30-values.yaml` → 풀이 순), 풀이 파일이면 음성 사본 2개 |
| `./reset.sh` | 두 Namespace 실습 라벨 확인 → 실습 외 리소스(이 회차 라벨이 아닌 객체, 기본 SA·root CA·이벤트·Kyverno 보고서 제외) 있으면 아무것도 지우지 않고 중단 → 라벨 ClusterPolicy → Namespace 2개 삭제 → 사용자 values가 있으면 `helm upgrade --reset-values` → admission·reports controller 재시작(설정·카운터 초기화) → webhook 응답 대기 → 빈 Namespace 2개 |
| `./teardown.sh` | 소유 표식 일치 클러스터, 전용 kubeconfig·로컬 id 파일만 삭제 |
| `./scrape.sh <Service> [정규식]` | metrics Service 하나의 `/metrics` 원문 |
| `./pick.sh <메트릭> [라벨 ...]` | stdin에서 이름이 정확히 같은 줄만, 고른 라벨·값 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | metrics Service 목록, ConfigMap `kyverno-metrics` namespaces·bucket, admission 인자 | `kyverno-svc-metrics`·`kyverno-{background,cleanup,reports}-controller-metrics` 8000→8000, `{"exclude":[],"include":[]}`, bucket 15개, `--otelConfig=prometheus`·`--metricsPort=8000` | 적용 전 | S10 |
| 1 | `10-cpol-team.yaml`(Audit) → `20-pods-kca30.yaml` → PolicyReport | `a 0 1`, `b 1 0` | - | S12 |
| 2 | `port-forward svc/kyverno-svc-metrics 18030:8000` → curl 이름만 → `kill "$PF"` | `kyverno_admission_requests_total`, `..._bucket`·`_count`·`_sum`, `kyverno_policy_results_total` | - | S14 |
| 3 | `scrape.sh` + `pick.sh` 정책 결과·admission 요청 | `rule_result="fail"`·`"pass"`, `policy_type="cluster"`, `policy_namespace="-"`, `rule_execution_cause="admission_request"`, 요청 `create`·`ValidatingWebhookConfiguration` 2 | - | S16 |
| 4 | ConfigMap metricsExposure 두 키, 두 메트릭 라벨 이름 | `kyverno_policy_results_total` 키가 빼라는 `policy_namespace`·`resource_namespace`가 남음, `kyverno_policy_execution_duration_seconds` 키는 `resource_namespace`·`resource_request_operation` 제거, `policy_namespace` 유지 | - | S18 |
| 5 | `11-pol-owner.yaml`(Policy, kca30-skip) → `21-pod-s1.yaml` → kca30-skip 결과 | `kca30-owner` `namespaced`·`kca30-skip` 1, `kca30-team` `cluster`·`-` 1 | 적용 전 | S20 |
| 6 | `kyverno-reports-controller-metrics` background_scan(Pod a fail 대기), admission 원인 종류 | `rule_execution_cause="background_scan"` 줄(값은 라벨 조합별 규칙 평가 결과 누계), admission은 `admission_request`만 | - | S22 |
| 7 | `helm template -f 01-values-metrics.yaml` ConfigMap | `exclude ["kca30-skip"]`, 새 키 `kyverno_policy_results` + 기본 키 유지, bucket `0.1, 1, 10`, `15 keys` | - | S25 |
| 8 | `helm upgrade -f 01-values-metrics.yaml` → bucket → `22-pod-s2.yaml` → kca30-skip 결과·요청(`resource_kind` 포함) | ConfigMap 변경, Pod·재시작 횟수 유지, bucket 15개 그대로, ConfigMap 반영 뒤 s2: `kca30-owner` 그대로·`kca30-team` +1·요청 그대로(처음 실행 1·2·1) | 적용 후 (5 ↔ 8) | S27 |
| 9 | admission 재시작 → `23-pod-c.yaml`(재시도) → bucket·결과 | `0.1 1 10 +Inf`, `resource_kind=<없음>`, c 생성 후 kca30-team fail 누계 1 | 적용 후 (8 ↔ 9) | S29 |
| 10 | PolicyReport, 결과 카운터 | 리포트 `a`·`b`·`c` 유지, 메트릭 `fail` 1 | - | S31 |
| 11 | `helm template --set reportsController.metricsService.port=9100` · `metering.port=9100` | `port: 9100`·`targetPort: 8000`·`--metricsPort=8000` ↔ `port: 8000`·`targetPort: 9100`·`--metricsPort=9100` | - | S33 |
| 12 | `helm template --set backgroundController.metering.config=grpc ...` | `--otelConfig=grpc`, `--metricsPort=4317`, `--otelCollector=otel-collector.kca30.svc`, `targetPort: 4317` | - | S35 |
| 과제 | `exams/items/KCA-D6-027.solution.yaml` (공개 zip 제외) | 문항 검증 명령 2개 = 정답 상태 | - | S37·S38 |

## 결과표

| 항목 | 결과 | 단계 |
|---|---|---|
| 이름 | 카운터 `_total`, 히스토그램 `_bucket`·`_sum`·`_count` | 2 |
| 라벨 값 | `rule_result` 소문자, `rule_execution_cause` `admission_request`·`background_scan`, `policy_type` `cluster`·`namespaced` | 3·5·6 |
| policy_namespace | ClusterPolicy `-`, Policy 자기 Namespace | 5 |
| Service | admission `kyverno-svc-metrics`, 나머지 `kyverno-<컨트롤러>-controller-metrics`, 8000 | 0·6 |
| namespaces exclude | 요청 Namespace(admission 요청)·정책 Namespace(정책 결과)로 거름, ClusterPolicy `-`는 Namespace 필터 항상 통과, ConfigMap 반영 뒤 새 기록부터(재시작 불필요) | 8 |
| bucket·metricsExposure | 시작 때 읽음, 재시작 필요 | 8·9 |
| 포트 | `metricsService.port` = Service 포트, `metering.port` = 컨테이너 포트·`--metricsPort`·targetPort | 11 |
| grpc | `--otelConfig=grpc`·`--otelCollector`·`--metricsPort` = collector 포트, Service targetPort도 같은 값 | 12 |
| 리포트 vs 메트릭 | 리포트 Pod별 최신(API 객체), 메트릭 누적 횟수(재시작 시 0) | 10 |

| 항목 | 문서 (1.19) | v1.19.2 소스 | 단계 | 근거 |
|---|---|---|---|---|
| metricsExposure 키 | 예시·chart 기본값 `_total` 이름 | View가 계측기 이름(`kyverno_policy_results`)으로 조회, `_total` 키 미적용 | 4·9 | D257, D255, D267 |
| `rule_result` 값 | `PASS`·`FAIL` | `pass`·`fail`·`warn`·`error`·`skip` | 3 | D262 |
| namespaces 필터 | 메트릭을 모을 Namespace | 정책 결과는 정책 Namespace, ClusterPolicy `-` 항상 통과, admission은 요청 Namespace | 5·8 | D257, D255, D256 |
| 설정 반영 시점 | metricsExposure·bucket 변경은 재시작 필요(chart 주석) | namespaces는 `CheckNamespace`가 매번 읽음(재시작 불필요), View·bucket은 MeterProvider 생성 때 | 8·9 | D257, D258 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca30`·`kca30-skip` |
| `01-values-metrics.yaml` | `metricsConfig`: exclude `kca30-skip`, bucket `[0.1, 1, 10]`, `metricsExposure.kyverno_policy_results` `resource_kind` 제외 |
| `10-cpol-team.yaml` | ClusterPolicy `kca30-team`, 규칙 `need-team`, kca30·kca30-skip Pod `team: "?*"`, Audit, autogen 없음 |
| `11-pol-owner.yaml` | Policy `kca30-owner`(kca30-skip), 규칙 `need-owner`, `owner: "?*"`, Audit |
| `20-pods-kca30.yaml` | Pod `a`(team 없음)·`b`(team: a), kca30 |
| `21-pod-s1.yaml` | Pod `s1`, kca30-skip, team·owner 없음 |
| `22-pod-s2.yaml` | Pod `s2`, kca30-skip, team·owner 없음(exclude 뒤) |
| `23-pod-c.yaml` | Pod `c`, kca30, team 없음(재시작 뒤) |
| `scrape.sh` | port-forward → `/metrics`, 정규식 대기, IPv4 치환 |
| `pick.sh` | 메트릭 줄에서 라벨 고르기 |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D6-027.md` |
| 시작 상태 | 검증 1·2는 클러스터 없이 helm template 실행, verify.sh는 전용 kca30 실습 리소스·설정 초기화 후 전체 실행 |
| 판정 | `answer/kca30-values.yaml` 두고 `./verify.sh`, 또는 `KCA_Q027_FILE=<파일> ./verify.sh`(호출 위치 → 실습 폴더 순, 또는 절대 경로), 오프라인 `KCA_Q027_CHART=<chart 경로>` |
| 답안 순서 | `KCA_Q027_FILE` → `answer/kca30-values.yaml` → `../../exams/items/KCA-D6-027.solution.yaml` → 없으면 SKIP |
| verify 순서 | 실습 0~12 → 문항 검증 명령 2개(원문, 출력 전체 = 정답 상태) → 문항 명령 밖 확인 2개(렌더 종료값 0, `metricsExposure` JSON 전체 = 정답 렌더) → 음성 사본 2개(풀이 파일일 때만) |
| pass 수 | 학습자 답안 106(실습 102 + 과제 4), 패키지 SKIP 102, 풀이 파일 110(음성 4 포함) |
| 지정 파일 없음 | `STOP: KCA_Q027_FILE 없음`(실습 판정 전 중단) |
| 문항과 다른 점 | 없음(문항 수정 안 함). 문항 d49b6bb에서 검증 명령 1이 metricsExposure 전체 키(16줄)를 출력하도록 개정, verify의 과제 명령·기대값을 그대로 맞춤, 렌더 종료값·`metricsExposure` 전체 비교는 문항 명령 밖 확인으로 유지. L3 실제 출력 = 문항 정답 상태 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| 8단계 kca30-team이 1 | s2 생성과 결과 기록 확인 후 재조회 · owner나 Pod 요청 수도 늘면 필터 반영 시점 확인 |
| 카운터 값 | 누적이라 같은 Pod를 다시 만들거나 background 스캔이 반복되면 커짐, verify는 5→8단계 증가분(owner 0·team +1·요청 줄 불변)·재시작 뒤 값만 정확히 판정 |
| Audit 결과 기록 | admission 응답 뒤 비동기 처리라 수 초 늦을 수 있음, scrape.sh 정규식 대기(60초, 초과 WARN, verify는 FAIL) |
| 2단계 로컬 포트 18030 | 다른 프로그램이 쓰면 실패, 가이드 「막힐 때」·문제 해결 표, 이후 단계는 scrape.sh가 빈 포트 사용 |
| 재시작 직후 webhook | 9단계 Pod 생성이 `failed calling webhook`일 수 있음, verify는 실습 정책과 무관한 default Namespace 서버 dry-run으로 준비 확인(채점 카운터 미변경) 뒤 Pod 생성을 2초 간격으로 최대 30회 시도 |
| Pod IP | 가이드 출력은 메트릭 이름·고른 라벨만, scrape.sh가 본문 IPv4·오류 메시지 IPv4·IPv6 치환, Service 목록은 ClusterIP 열 제외 |
| reset 비용 | 매번 admission·reports controller 재시작(약 1분), values가 바뀐 상태면 `helm upgrade --reset-values` 추가 |
| `kyverno.io` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략, verify 판정 제외(dropw) |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| v1.20 이상 | setup이 v1.19.2 고정·이미지 태그 확인 |

## L3 실측(2026-12-08)

| 단계 | 확인 | 실측 | 판정 | 문항 근거 |
|---|---|---|---|---|
| 2 | 카운터 `_total` 접미사 | `kyverno_policy_results_total`·`kyverno_admission_requests_total`, 히스토그램 `_bucket`·`_count`·`_sum` | 소스와 같음 | D6-021~024 |
| 3 | `rule_result` 소문자 | `rule_result="fail"`·`"pass"`, `rule_execution_cause="admission_request"`, `policy_type="cluster"` | 소스와 같음(문서 `PASS`·`FAIL`과 다름) | D6-024 |
| 3 | admission 요청 수 | Pod a·b `create` 2(Validating만, Pod용 Mutating 요청 없음) | 예상과 같음 | D6-022 |
| 4 | 기본 metricsExposure `_total` 키 | ConfigMap `kyverno_policy_results_total`이 빼라는 `policy_namespace`·`resource_namespace`가 `/metrics`에 남음, 계측기 이름과 같은 `kyverno_policy_execution_duration_seconds` 키는 `resource_namespace`·`resource_request_operation` 제거, `policy_namespace` 유지 | `_total` 키 미적용 확인 | D6-023·024(라벨 의존 없게 작성됨) |
| 4 | `otel_scope_*` 라벨 | `otel_scope_name`·`otel_scope_schema_url`·`otel_scope_version` 있음 | 예상과 같음 | - |
| 5 | ClusterPolicy `-` | `kca30-team` `policy_type="cluster"`·`policy_namespace="-"`, Policy `kca30-owner` `namespaced`·`kca30-skip` | 소스와 같음 | D6-023 |
| 8 | exclude 뒤 ClusterPolicy 통과 | s2 생성 뒤 `kca30-owner` 1 그대로, `kca30-team`(kca30-skip) 1 → 2, kca30-skip Pod 요청 1 그대로 | 소스와 같음 | D6-022·023 |
| 8 | namespaces 재시작 없이 반영 | helm upgrade 뒤 admission Pod UID·재시작 횟수 그대로, `sleep 5` 뒤 생성한 s2부터 필터 적용 | 확인 | D6-026 |
| 8 | bucket 재시작 전 | `0.005 … 30 +Inf` 그대로 | 확인 | D6-026 E |
| 8 | Policy 객체 요청 | kca30-skip에서 Policy 생성 요청(Mutating·Validating 각 1)도 admission 요청으로 셈 | 예상에 없던 줄, 8단계 `resource_kind` 추가 | - |
| 6 | background_scan | reports controller Service에만 기록(fail 3·pass 2, 라벨 조합별 규칙 평가 결과 누계라 값은 실행마다 다름), kca30-skip 줄은 대기 시점에 아직 없음 | 위치 확인, 값은 예시 | D6-021 |
| 9 | 재시작 뒤 bucket·계측기 이름 키 | `0.1 1 10 +Inf`, `resource_kind` 없음, c 생성 후 kca30-team fail 누계 1 | 확인 | D6-026 |
| 9 | 재시작 직후 webhook | 첫 실행에서 `connection refused`(오류에 Service IP 포함) → 2초 간격 재시도 명령(stderr 숨김)으로 수정 | 수정 후 통과 | - |
| 10 | 리포트 vs 메트릭 | 리포트 a·b·c 유지, 메트릭 `fail` 1 | 확인 | - |
| 과제 | 문항 원문 명령 2개 | 정답 상태 16줄·5줄과 같음 | 문항과 같음 | D6-027 |

| L3 중 고친 것 | 원인 | 처리 |
|---|---|---|
| 9단계 Pod c 생성 실패·IP 노출 | admission 재시작 직후 Service 엔드포인트 반영 전 | 2초 간격 최대 30회 재시도, stderr 숨김 |
| 두 번째 실행에서 4·8단계 불일치 | setup의 `--reset-values` 뒤 reset이 재시작을 건너뛰어 이전 bucket·exposure·카운터가 프로세스에 남음 | reset이 항상 admission·reports controller 재시작 + 정책 서버 dry-run 3회 연속 성공으로 webhook 응답 대기(2026-12-25, 정책이 없으면 Pod dry-run은 Kyverno를 거치지 않음) |
| 8단계 요청 수 줄 3개 | Policy 객체 생성 요청도 같은 Namespace로 셈 | `resource_kind` 라벨 표시, verify는 Pod Validating 줄과 s2 전후 전체 줄 비교 |

## 근거

| ID | 내용 |
|---|---|
| D253 | Kyverno 1.19 Monitoring |
| D254 | Kyverno 1.19 Metrics reference |
| D255 | v1.19.2 `pkg/metrics/policy_engine.go` |
| D256 | v1.19.2 `pkg/metrics/admission.go` |
| D257 | v1.19.2 `pkg/config/metricsconfig.go` |
| D258 | v1.19.2 `pkg/metrics/metrics.go` |
| D259 | v1.19.2 `pkg/metrics/init.go` |
| D260 | v1.19.2 `cmd/internal/flag.go` |
| D261 | v1.19.2 `cmd/internal/metrics.go` |
| D262 | v1.19.2 `pkg/metrics/parsers.go`·`common_types.go` |
| D264 | chart 3.9.2 `admission-controller/service.yaml` |
| D265 | chart 3.9.2 `config/metricsconfigmap.yaml` |
| D266 | chart 3.9.2 `reports-controller/service.yaml` |
| D267 | OpenTelemetry Go Prometheus exporter v0.66.0 |
| D112 | chart 3.9.2 `admission-controller/deployment.yaml` |
| D129 | chart 3.9.2 `values.yaml` |
| D70 | Policy Reports (1.19) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_30_steps.json` (`exp` = 예상 출력, 7·11·12단계와 과제 검증 1·2는 helm template 실행 결과, L3 뒤 실제 출력으로 갱신) |
| verify 명령 | steps.json `cmd`를 그대로 복사(heredoc), steps.json을 바꾸면 verify 명령도 같이 갱신 |
| 출력 수집 | `../_tools/guide_walk.py KCA_30 legacy` → `out/KCA_30-legacy.json`, setup 출력 `out/KCA_30-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_30_guide_build.py` (수집 출력의 명령이 steps.json과 같을 때만 실제 출력, 아니면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_30`) |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
