# KCA 21 실습 context · API Call

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2, `features.registryClient.allowInsecure=true`) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Variables & API Calls in Policies |
| 클러스터 | kind `kca21` |
| kubeconfig | `~/.kca-lab/kca21.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca21`·topic `context-apicall`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 레지스트리 | 컨테이너 `kca21-registry`(registry:2.8.3 digest 고정, 소유 라벨 `lecture.kca/lab`·`lecture.kca/id`), 호스트 `localhost:5021`, 클러스터 안 `kca21-registry:5000`(kind 네트워크), setup마다 비우고 다시 |
| 이미지 | `kca21/app:nonroot`(USER 65532)·`kca21/app:root`(USER 없음), registry:2.8.3 + LABEL, `--platform linux/amd64 --provenance=false` 단일 manifest, 호스트 태그 `localhost:5021/kca21/*`는 teardown이 삭제 |
| Namespace | `kca21` 하나(라벨 `lecture.kca/lab: kca21`) + ConfigMap `kca21-limits`(`maxPods: "2"`, `allowedTeams`, 캐시 라벨 없음, 과제 시작 조건), Pod·정책 없음 |
| Pod 제출 | 0~14단계 모두 `--dry-run=server`(저장 안 함, 이미지 받기 없음) |
| 실제 생성 | ConfigMap `kca21-env`·`kca21-override`, Secret `kca21-default-env`, ClusterRole `kca21:admission-secret`, 과제 Pod `a1`·`a2`·`a3`(nginx:1.27 이미지 받기) |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상(build 가능), 호스트 포트 5021 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02 macOS arm64(colima): setup → guide_walk(0~14단계·과제, 출력 = 예상 출력 전부 일치) → verify `RESULT pass=229 fail=0`(음성 사본 2개 포함) → teardown, 로그 `qa/KCA_21_L3_*.log`. L1: `bash -n`(bash 3.2) 6개·YAML 파싱 19개+풀이·steps.json 명령 = verify 명령·과제 명령 6개 = 문항 원문·Kyverno CLI v1.19.2 test·apply 판정·가이드 UI |
| 슬라이드 | 기준 덱 `revised/KCA_21` 55장: S05 (실습 전제·도구), S06 (자료 받기), S07 (setup·env·reset), S09~S38 (0~14단계, 단계 표 슬라이드 열), S39 (결과 비교), S40·S41·S42 (과제), S43 (진단), S53 (정리), 덱 미사용: git clone 대안·자동 판정 |
| 20강과 연결 | 20강 `request.*` 변수 → 오늘 context로 클러스터 밖 값(ConfigMap·API·레지스트리) 가져오기 |
| 05·19강과 연결 | 내부 레지스트리·`allowInsecure` 구성 재사용, 19강 verifyImages 대신 imageRegistry로 이미지 config 조회 |
| 범위 제외 | foreach로 컨테이너 전부 검사 22강(8단계는 `containers[0]`만), globalReference·service 호출, CEL `resource.Get`(v1.20) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → 레지스트리 다시 만들기·이미지 2개 build·push → Kyverno v1.19.2 설치(`allowInsecure`)·이미지 태그·`--allowInsecureRegistry=true` 확인 → 정책 webhook 대기 → reset과 같은 처음 상태 |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~14단계 자동 실행·판정, reset 후 문항 KCA-D5-088 풀이(또는 `KCA_Q088_FILE`) 판정, 풀이 파일이면 음성 사본 2개 |
| `./reset.sh` | Kyverno·레지스트리 준비 확인 → 실습 외 리소스 있으면 중단 → 라벨 정책·`kca21-ctx`·`kca21-ctx-nons`·`kca21-pod-gate` 삭제 → 라벨 ClusterRole·`kca21:admission-secret` 삭제 → Namespace 삭제(Pod·ConfigMap·Secret·Namespace 라벨 포함) → Namespace·`kca21-limits` 다시 생성 |
| `./teardown.sh` | 소유 표식 일치 클러스터·소유 레지스트리 컨테이너·호스트 실습 태그·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get clusterpolicy`, `get configmap`, `02-pods.yaml` 서버 dry-run | 정책 없음, `kca21-limits`·`kube-root-ca.crt`, 3개 생성 | 적용 전 | S09 |
| 1 | `03-cm-env.yaml`, `11-cpol-cm.yaml` → 02 | `dev`만 생성, `env=stage cm=dev`·`env= cm=dev` | 적용 전 (env=dev) | S11·S12 |
| 2 | `patch configmap kca21-env env=stage` → 02 | `stage`만 생성, 정책 재적용 없음 | 적용 후 (1 ↔ 2) | S14 |
| 3 | `12-cpol-cm-nons.yaml` | 생성 거부 `a namespace is required for configMap context entry`, `kca21-ctx`만 남음 | 적용 후 (2 ↔ 3) | S16 |
| 4 | `13-cpol-cm-list.yaml` → 02 | `dev`·`stage` 생성, `env= not in allowed` | - | S18 |
| 5 | `label namespace kca21 env=dev`, `get --raw`, `14-cpol-api-ns.yaml` → 02 | `"env":"dev"`, `dev`만 생성, `ns=dev configmaps=3` | - | S20·S21 |
| 6 | `04-secret-env.yaml`, `auth can-i --as` Kyverno SA, `15-cpol-api-secret.yaml` → 02 | `no`, 3개 거부 `permission denied: unknown` | 적용 전 (권한 없음) | S23 |
| 7 | `05-clusterrole-secret.yaml`, `auth can-i`, `kyverno:admission-controller` 규칙 → 02 | `yes`, `secrets`·`kca21-default-env`·`get`, `dev`만 생성 `secret=dev` | 적용 후 (6 ↔ 7) | S25 |
| 8 | 플래그·태그 확인, `16-cpol-img-user.yaml` → `06-pods-img.yaml` | `--allowInsecureRegistry=true`, `img-nonroot` 생성, `img-root` 거부 `user=` | - | S28·S29 |
| 9 | `run img-missing --image=...:missing --dry-run=server` | 거부 `failed to fetch image descriptor` | - | S31 |
| 10 | `17-cpol-api-default.yaml` → 02 | `dev`만 생성 `override=dev` | 적용 전 (default 있음) | S33 |
| 11 | `18-cpol-api-nodefault.yaml` → 02 | 3개 거부 `the server could not find the requested resource` | 적용 후 (10 ↔ 11) | S34 |
| 12 | `07-cm-override.yaml` → 02 | `stage`만 생성 `override=stage` | 적용 후 (11 ↔ 12) | S35 |
| 13 | `19-cpol-var-default.yaml` → 02 | `dev`·`noenv` 생성, `env=stage` | 적용 전 (default 있음) | S36·S37 |
| 14 | `20-cpol-var-nodefault.yaml` → 02 | `dev` 생성, `env=stage`, `noenv` 오류 `Unknown key "env"` | 적용 후 (13 ↔ 14) | S38 |
| 과제 | `exams/items/KCA-D5-088.solution.yaml` (공개 zip 제외) | reset → 정책 구조 → `a1` 생성 → `r1`·`n1` 거부 → `a2` 생성·`a3` 거부 → `maxPods` 3 → `a3` 생성 → 삭제·`maxPods` 2 | - | S40·S41·S42 |

## 결과표

| Pod | 0 | 1 cm dev | 2 cm stage | 4 목록 | 5 ns 라벨 | 6 권한 없음 | 7 집계 후 | 10 default | 11 default 없음 | 12 override | 13 var default | 14 default 없음 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `dev` | 생성 | 생성 | 거부 | 생성 | 생성 | 거부(오류) | 생성 | 생성 | 거부(오류) | 거부 | 생성 | 생성 |
| `stage` | 생성 | 거부 | 생성 | 생성 | 거부 | 거부(오류) | 거부 | 거부 | 거부(오류) | 생성 | 거부 | 거부 |
| `noenv` | 생성 | 거부 | 거부 | 거부 | 거부 | 거부(오류) | 거부 | 거부 | 거부(오류) | 거부 | 생성 | 거부(오류) |

| context | 값 출처 | 실패할 때 | 단계 |
|---|---|---|---|
| `configMap` | ConfigMap `data`·`metadata`, 요청마다 조회(캐시 라벨 없음) | `namespace` 생략은 정책 생성 거부(v1.19.2 `validateConfigMap`) | 1~4 |
| `apiCall` | API 경로 응답 + `jmesPath`, admission controller SA 권한 | `default` 있으면 그 값(jmesPath 미적용), 없으면 규칙 오류 | 5~7, 10~12 |
| `imageRegistry` | 레지스트리 manifest·config(`configData`) | `default` 없음, 규칙 오류 | 8~9 |
| `variable` | 요청 값 + `jmesPath` | `default` 있으면 그 값, 없으면 Unknown key 오류 | 13~14 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca21` |
| `01-cm-limits.yaml` | ConfigMap `kca21-limits`(`maxPods: "2"`, `allowedTeams`), 과제 시작 상태(setup·reset이 적용), 실습 단계에서 안 씀 |
| `02-pods.yaml` | Pod 3개 `dev`(env dev)·`stage`(env stage)·`noenv`(env 없음), nginx:1.27 |
| `03-cm-env.yaml` | ConfigMap `kca21-env`(`env: dev`, `allowed: '["dev","stage"]'`) |
| `04-secret-env.yaml` | Secret `kca21-default-env`(`env: dev`, 실습용 값) |
| `05-clusterrole-secret.yaml` | ClusterRole `kca21:admission-secret`, 라벨 `rbac.kyverno.io/aggregate-to-admission-controller: "true"`, secrets get(`resourceNames: kca21-default-env`) |
| `06-pods-img.yaml` | Pod `img-nonroot`(`kca21-registry:5000/kca21/app:nonroot`)·`img-root`(`...:root`) |
| `07-cm-override.yaml` | ConfigMap `kca21-override`(`env: stage`) |
| `11-cpol-cm.yaml` | ClusterPolicy `kca21-ctx` 규칙 `env-from-cm`, configMap `kca21/kca21-env`, env 라벨 NotEquals `cfg.data.env` |
| `12-cpol-cm-nons.yaml` | 11과 같고 이름 `kca21-ctx-nons`, configMap `namespace` 없음 |
| `13-cpol-cm-list.yaml` | 규칙 `env-in-list`, AnyNotIn `cfg.data.allowed \| parse_json(@)` |
| `14-cpol-api-ns.yaml` | 규칙 `env-from-ns`, apiCall `nsEnv`(`/api/v1/namespaces/{{ request.namespace }}`, `metadata.labels.env \|\| ''`)·`cmCount`(`.../configmaps`, `items \| length(@)`) |
| `15-cpol-api-secret.yaml` | 규칙 `env-from-secret`, apiCall `.../secrets/kca21-default-env`, `data.env \| base64_decode(@)` |
| `16-cpol-img-user.yaml` | 규칙 `image-user`, imageRegistry `{{ request.object.spec.containers[0].image }}`, `configData.config.User \|\| ''` Equals `""` |
| `17-cpol-api-default.yaml` | 규칙 `env-override`, apiCall `.../configmaps/kca21-override`, `data.env`, `default: dev` |
| `18-cpol-api-nodefault.yaml` | 17에서 `default` 줄 삭제 |
| `19-cpol-var-default.yaml` | 규칙 `env-variable`, variable `env`(`request.object.metadata.labels.env`, `default: dev`), NotEquals `dev` |
| `20-cpol-var-nodefault.yaml` | 19에서 `default` 줄 삭제 |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-088.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca21` + ConfigMap `kca21-limits`(`maxPods: "2"`), Pod·정책 없음 |
| 판정 | `KCA_Q088_FILE=my-q088.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-088.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 최상위 `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 1줄, `metadata.name` = `kca21-pod-gate`) → reset → 답안 apply(실패면 판정 생략) → webhook 반영 대기(`run probe --dry-run=server` 거부 `team=red pods=0 max=2`까지, 판정 아님) → 문항 검증 명령 6개(`!` 줄은 reject, context 3줄은 순서까지) → 정책 라벨 → `delete -f` → 음성 2개(풀이 파일일 때만) → reset |
| 음성 사본 | `default: none` 삭제 → `n1`이 `Unknown key "team"` 오류(`team=none` 없음), `GreaterThanOrEquals` → `GreaterThan` → Pod 2개에서 `a3` 생성 |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q088_FILE 없음`(실습 판정 전 중단) |
| 2~5 사이 | Pod 삭제 금지(Terminating Pod도 apiCall 목록 길이에 들어감), 실패 대비 reset이 Namespace째 삭제·`kca21-limits` 다시 적용 |
| 실습·과제 차이 | 실습: 규칙마다 context 1~2개, env 라벨, ConfigMap·Namespace·Secret·이미지 값과 비교, 개수는 메시지 표시만. 과제: context 3개 순서, team 라벨 목록·Pod 수 상한 동시 판정, `to_number`, `operations: [CREATE]` |
| 기본 values 차이 | 이 클러스터는 imageRegistry 단계 때문에 `allowInsecure=true`, 과제 판정(configMap·apiCall·variable)에는 영향 없음 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| 정책 교체 직후 webhook 반영 | 가이드 `&& sleep 3`·막힐 때 재실행, verify는 3개 결과 + 그 단계 메시지 일치까지 2초 간격 30회 재시도(`settle_pods`) |
| 3단계 namespace 생략 | `configmap.go`는 빈 namespace를 ClusterPolicy `default`로 채우지만 v1.19.2 정책 검증 `validateConfigMap`이 먼저 생성 거부(CLI apply `Invalid Policy` 확인) |
| 오류 메시지 형식 | context는 지연 로딩: `failed to check deny conditions: failed to substitute variables in condition <key·value>: failed to resolve <변수> at path : <loader 오류>`(L3 확인). apiCall raw 호출 오류는 API 서버 Status 본문을 풀지 않아 403은 `permission denied: unknown`, 404는 `the server could not find the requested resource`, verify는 이 문구로 판정 |
| 9단계 오류 문구 | L3: `failed to fetch image descriptor`가 세 번 감싸지고 끝에 `GET http://kca21-registry:5000/v2/kca21/app/manifests/missing: MANIFEST_UNKNOWN: manifest unknown; map[Tag:missing]`(HTTP 접속 확인), verify는 앞부분만 판정 |
| 이미지 플랫폼 | containerd 이미지 저장소 Docker의 기본 build는 호스트 플랫폼(arm64) + attestation index라 Kyverno 레지스트리 클라이언트가 `no child with platform linux/amd64 in index`로 실패(L3 1차), setup이 `linux/amd64` 단일 manifest로 build |
| 8단계 tag 목록 | 레지스트리가 돌려준 순서 그대로, verify는 두 순서 모두 통과 |
| 제출 종료값 | verify는 pipefail: 거부가 섞인 제출 파이프·거부 기대 명령은 종료값 1만 통과(`rc_one`, L3에서 15곳 모두 1), 가이드 walk는 pipefail 없이 실행 |
| 과제 반영 대기 | 탐침 거부 메시지까지 최대 60초, 초과하면 WARN만 남기고 문항 명령으로 판정 |
| 7단계 집계 반영 | ClusterRole 집계는 controller-manager가 처리, 가이드 `sleep 3`, verify는 `auth can-i` `yes`까지 재시도 |
| 5단계 ConfigMap 수 | `kca21-env`·`kca21-limits`·`kube-root-ca.crt` 3개, 0단계부터 순서대로 했을 때만 |
| 거부 메시지 따옴표 | 블록 메시지는 YAML 인코딩, `: `가 있는 오류 문구만 작은따옴표, verify는 따옴표 유무 모두 통과 |
| CLI 한계 | 로컬 모드는 configMap을 조회하지 않음(values 주입), `apply`에는 apiCall 모의 응답 없음(`test`의 `apiCallResponses`만, non-2xx는 default 미사용), imageRegistry는 `--registry`로 실제 레지스트리 접속 필요, RBAC·집계·failurePolicy는 CLI 범위 밖 |

## 근거

| ID | 내용 |
|---|---|
| D36 | External Data Sources (1.19): configMap·apiCall·imageRegistry, apiCall default |
| D37 | Variables (1.19): variable context, default, 평가 순서 |
| D92 | Kubernetes RBAC aggregated ClusterRole |
| D137 | v1.19.2 `pkg/validation/policy/validate.go` `validateConfigMap`(namespace 필수) |
| D182 | v1.19.2 `configmap.go` `fetchConfigMap` |
| D183 | v1.19.2 `apiCall.go` `Fetch`(default)·`transformAndStore` |
| D184 | v1.19.2 `executor.go` `permission denied` 문구 |
| D185 | v1.19.2 `variable.go` `loadVariable` |
| D186 | chart 3.9.2 admission controller ClusterRole 집계·`:core` configmaps |
| D187 | chart 3.9.2 admission controller `view` 바인딩 |
| D188 | v1.19.2 `imagedata.go` `fetchImageData` |
| D111·D129 | chart 3.9.2 `features.registryClient.allowInsecure` → `--allowInsecureRegistry` |
| D190·D191·D192 | CLI 로컬 모드 한계 |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 슬라이드 장 매핑 | 덱 data-id S01~S55 대조, steps.json 16단계·README 슬라이드 열·가이드 고정 카드 8개(S05·S06·S07 2·S39·S53·덱 미사용 2)·문항 slide 8개(081~087 S45~S51, 088 S40) | 대기(한도) | - | 덱 `revised/KCA_21` 55장, notes.md 순서표 |
| 가이드 pass 수 | 과제 판정 214(`KCA_Q088_FILE` 지정 시 음성 생략, 229 − 음성 15), 전 단계 판정 186(과제 SKIP) | 대기(한도) | - | `qa/KCA_21_L3_verify.log` 구획별 PASS(실습 186·과제 28·음성 15), verify.sh 265행 |
| 요약노트 21 수치 | 결과표 36칸 = README 결과표, 오류 문구 = legacy.json | 대기(한도) | - | `notes/src/KCA_21.html` |
| 실행 기록 | 2026-12-02 사용 한도로 출력 없음, PM 일괄 재실행 예정, 프롬프트 `/private/tmp/claude-501/-Users-james-orca-Lecture-PM/c1b8d1f2-465f-4b28-86b0-91ffb5045b5f/scratchpad/lec21/prompt.txt` | - | - | - |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
