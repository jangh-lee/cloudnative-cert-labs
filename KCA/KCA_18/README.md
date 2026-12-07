# KCA 18 실습 Generate · data · clone · synchronize

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2 기본 values) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · Generation Rules |
| 클러스터 | kind `kca18` |
| kubeconfig | `~/.kca-lab/kca18.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca18`·topic `generate`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 시작 상태 | Namespace `kca18-src`(ConfigMap `base-settings` `profile: safe`·`owner: platform`), `kca18-old`(라벨 `lecture.kca/clone: "true"`), `kca18-plain`, 정책 없음(과제 시작 조건) |
| 정책 분리 | 실습 정책마다 `match.any[].resources.names`(`kca18-team-*`·`kca18-sync-*`·`kca18-clone-*`·`kca18-app-*`)로 자기 Namespace만 대상, 시작 상태 Namespace는 실습 정책 대상 아님 |
| 생성 리소스 | Namespace·ConfigMap·Secret 실제 생성, Pod 없음 |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-08(macOS arm64, colima 4 CPU·6GiB, inotify 512): setup·guide_walk(51개 명령 출력 = steps.json 예상 출력, deprecated 경고 제외)·verify 풀이 pass=148 fail=0·학습자 답안(상대 경로) pass=126 fail=0·패키지 압축 해제본 SKIP pass=108 fail=0·teardown 모두 rc 0, 로그 `qa/KCA_18_L3_*.log`. L1: `bash -n`(bash 3.2) 6개·YAML 18개+풀이·Kyverno CLI v1.19.2 `test`·가이드 UI 17/17 |
| 슬라이드 장 | 2026-12-08 덱 `revised/KCA_18` 50장 data-id 대조: steps.json 12단계·README 슬라이드 열·가이드 고정 카드(S05·S06·S07×2·S32·과제 S34·S35·S36·S38·S48·덱 미사용 2)·문제 해결 S39, 과제 카드에 S38 정책 삭제 출력(L3 `qa/KCA_18_L3_verify.log` Q057x~y2) 추가, 가이드 재빌드(L3 수집본 출력 유지, 과제 pass=126·SKIP pass=108 = L3 로그), UI 17/17 |
| 17강·07강과 연결 | 17강 mutateExisting(기존 리소스 변경) → 오늘 generate(새 리소스 생성), 07강 aggregated ClusterRole → 9·10단계 background controller Secret 권한 |
| 범위 제외 | `cloneList`·`foreach` generate, CEL GeneratingPolicy(v1.20), UpdateRequest 상태 상세 |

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
| `./verify.sh` | reset 후 0~10단계 자동 실행·판정, reset 후 문항 KCA-D5-057 풀이(또는 `KCA_Q057_FILE`) 판정, 풀이 파일이면 KCA-D5-052 B 실측·음성 사본 3개 |
| `./reset.sh` | Kyverno 준비 확인 → Namespace 라벨 확인 → 실습 외 리소스 있으면 중단 → 라벨 정책·실습 정책 4개·과제 정책 삭제 → `generate.kyverno.io/policy-name`(실습·과제 정책) ConfigMap·Secret 전 Namespace 삭제 → 실습 ClusterRole 삭제 → 실습 Namespace·`kca18-new` 삭제 → 시작 상태 |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `get clusterpolicy`, 시작 Namespace, `02-ns-team-a.yaml` | 정책 없음, `kca18-team-a`에 `team-settings` NotFound | 적용 전 | S09 |
| 1 | `11-cpol-data.yaml` → `03-ns-team-b.yaml` | 새 `kca18-team-b` `mode=standard policy=kca18-gen-data`, 기존 `kca18-team-a` NotFound | 적용 후 (0 ↔ 1) | S13 |
| 2 | `12-cpol-data-existing.yaml`(같은 정책 UPDATE) | 기존 `kca18-team-a`에도 `mode=standard` | 적용 후 (1 ↔ 2) | S15 |
| 3 | `kca18-team-b` ConfigMap 직접 patch | `mode=changed` 유지 | 적용 전 | S17 |
| 4 | `13-cpol-data-sync.yaml` → `04-ns-sync-a.yaml` → 직접 patch | `mode=standard`로 되돌림 | 적용 후 (3 ↔ 4) | S18 |
| 5 | `13-cpol-data-sync.yaml` 삭제 | `kca18-sync-a` ConfigMap 삭제(NotFound) | 적용 전 | S20 |
| 6 | `14-cpol-data-sync-orphan.yaml` → `05-ns-sync-b.yaml` → 정책 삭제 | `mode=standard` 유지 | 적용 후 (5 ↔ 6) | S21 |
| 7 | `15-cpol-clone.yaml` → `06-ns-clone-a.yaml` → 원본 `profile: strict` | 복사본 `profile=safe owner=platform`, 원본 변경 뒤에도 `safe` | 적용 전 | S24 |
| 8 | `16-cpol-clone-sync.yaml`(UPDATE) → `07-ns-clone-b.yaml` → 원본 `profile: locked` | 새 복사본 `strict`, 원본 변경 뒤 `locked` | 적용 후 (7 ↔ 8) | S26 |
| 9 | `08-secret-source.yaml`, can-i, `17-cpol-clone-secret.yaml` | ConfigMap `yes`·Secret `no`, 정책 생성 거부 `requires permissions get,create,patch for resource v1/Secret` | 적용 전 | S29 |
| 10 | `09-clusterrole-bg-secrets.yaml` → 17 → `10-ns-app-a.yaml` | can-i `yes`, 정책 생성, `app-token type=Opaque policy=kca18-gen-secret` | 적용 후 (9 ↔ 10) | S31 |
| 과제 | `exams/items/KCA-D5-057.solution.yaml` (공개 zip 제외) | reset → 정책 구조 2줄 → `old=safe kca18-clone-settings` → `new=safe platform` → `synced=strict` → `plain=[]`·`gen=[kca18-new,kca18-old]` → 정책 삭제 뒤 `kca18-old`·`kca18-new` NotFound(orphan 생략 답안) | - | S34·S35·S36·S38 |
| 자료 받기 | `KCA_18_lab.zip` | `cd KCA_18 && ls` 파일 목록 | - | S06 |
| 도구 확인 | Docker·kind·helm·`~/.kca-lab/bin/kubectl` v1.35.8 | 버전 4줄 | - | S05 (버전 전제 표, 출력 없음) |
| setup·env·reset | `./setup.sh` → `source ./env.sh` / `./reset.sh` | `준비 완료: kca18 (Kyverno v1.19.2)` / `초기화 완료: kca18, …` | - | S07 |
| 결과 비교 | 가이드 전후 결과 표 | 비교 6쌍 | - | S32 (정책 5 × 작업 3 시뮬레이션, 실측 칸 = 단계 결과) |
| 전 단계 판정 | `./verify.sh`(풀이 없음) | `SKIP`·`RESULT pass=108 fail=0` | - | 덱 미사용 |
| 진단 | 「알려진 문제」·가이드 문제 해결 | - | - | S39 |
| 정리 | `./reset.sh`·`./teardown.sh` | `초기화 완료`·`정리 완료` | - | S48 |

## 결과표

| 비교 | 바꾼 것 | 대상 | 전 | 후 | 근거 |
|---|---|---|---|---|---|
| 0 → 1 | 정책 없음 → data | 새 Namespace | NotFound | 생성 | D63 |
| 1 → 2 | `generateExisting: true` | 정책 전부터 있던 Namespace | NotFound | 생성(정책 UPDATE 처리) | D63, D84, D160 |
| 3 → 4 | `synchronize` false → true | 직접 수정한 downstream | 유지 | 되돌림 | D63 Data 표 |
| 5 → 6 | `orphanDownstreamOnPolicyDelete` 생략 → true | 정책 삭제 뒤 downstream | 삭제 | 유지 | D63, D84 |
| 7 → 8 | clone `synchronize` false → true | 원본 변경 뒤 복사본 | 그대로 | 원본 값 | D63 Clone 표 |
| 9 → 10 | aggregate ClusterRole | Secret 생성 정책 | 거부 | 생성 | D113, D115 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca18-src`·`kca18-old`(clone 라벨)·`kca18-plain` |
| `01-cm-source.yaml` | `kca18-src` ConfigMap `base-settings` `profile: safe`·`owner: platform` |
| `02-ns-team-a.yaml`~`07-ns-clone-b.yaml`, `10-ns-app-a.yaml` | 단계별 트리거 Namespace(실습 라벨만) |
| `08-secret-source.yaml` | `kca18-src` Secret `app-token`(Opaque, 실습용 값) |
| `09-clusterrole-bg-secrets.yaml` | ClusterRole `kca18:bg-secrets`, 라벨 `rbac.kyverno.io/aggregate-to-background-controller: "true"`, Secret 7개 동사 |
| `11-cpol-data.yaml` | ClusterPolicy `kca18-gen-data` 규칙 `team-settings`, `kca18-team-*`, data ConfigMap `team-settings`, `synchronize: false` |
| `12-cpol-data-existing.yaml` | 11에 `generateExisting: true` |
| `13-cpol-data-sync.yaml` | ClusterPolicy `kca18-gen-sync` 규칙 `sync-settings`, `kca18-sync-*`, data ConfigMap `sync-settings`, `synchronize: true` |
| `14-cpol-data-sync-orphan.yaml` | 13에 `orphanDownstreamOnPolicyDelete: true` |
| `15-cpol-clone.yaml` | ClusterPolicy `kca18-gen-clone` 규칙 `clone-base`, `kca18-clone-*`, clone `kca18-src/base-settings`, `synchronize: false` |
| `16-cpol-clone-sync.yaml` | 15에서 `synchronize: true` |
| `17-cpol-clone-secret.yaml` | ClusterPolicy `kca18-gen-secret` 규칙 `clone-token`, `kca18-app-*`, clone Secret `kca18-src/app-token` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-057.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca18-src`·`kca18-old`·`kca18-plain`, 원본 `profile: safe`, 정책 없음 |
| 판정 | `KCA_Q057_FILE=my-q057.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-057.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 1줄, 이름 `kca18-clone-settings`) → reset → 답안 apply(실패면 판정 생략) → 문항 검증 명령 5개(전체 일치, 4번 `patch-failed` 없음) + 정책 라벨 → (풀이 파일일 때만) 정책 삭제 뒤 복제본 삭제 대기(KCA-D5-052 B, 최대 60초)·`kca18-old`·`kca18-new` 개별 NotFound → 정리(정책·`kca18-new` 삭제, 원본 `safe`, 남은 복제본 전 Namespace 삭제) → 음성 3개(풀이 파일일 때만) |
| 음성 사본 | `generateExisting` 삭제 → 2번 `old=Error from server (NotFound)...`·비영 종료, `synchronize` 삭제 → 4번 `synced=safe`·비영 종료, selector 삭제 → 5번 `plain=[configmap/base-settings]`(L3 `gen=[default,kca18-old,kca18-plain,local-path-storage]`) |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q057_FILE 없음`(실습 판정 전 중단) |
| 실습·과제 차이 | 실습: `names` 와일드카드 트리거, data·clone 따로, `generateExisting`은 data 정책, clone 동기화는 `generateExisting` 없음. 과제: `selector.matchLabels` 트리거, clone + `synchronize` + `generateExisting` 한 규칙, 정책 이름 다름(규칙 이름 `clone-base`는 16번과 같음) |
| 문항과 다른 점 | 없음(문항 수정 안 함) |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| background 비동기 | 가이드는 `kubectl wait --for=create`·`--for=jsonpath`, 삭제 확인은 `sleep 5`·막힐 때 재조회, verify는 2초 간격 30회 재시도(종료 코드 0 + 전체 출력, NotFound 대기만 종료 코드 무시, 시간 초과 시 마지막 응답 기록) |
| 생성 리소스 정리 | `orphanDownstreamOnPolicyDelete: true`·`synchronize` 없는 정책의 생성 리소스는 정책 삭제 뒤에도 남음, reset은 policy-name 라벨로 전 Namespace에서 바로 삭제. reset 소유 확인은 클러스터 소유 표식·Namespace 라벨 단위(고정 이름 정책·ClusterRole은 객체별 확인 없음) |
| setup 첫 실행 | 2026-12-07 colima 첫 기동 직후 1회 `kyverno-reports-controller` Progress deadline exceeded로 helm 실패, 다음 실행부터 재현 안 됨 |
| selector 음성 사본 | L3 복제 대상 `default`·`kca18-old`·`kca18-plain`·`local-path-storage`(원본 `kca18-src`·kube-system·kyverno 등 제외), 정리는 policy-name 라벨 전 Namespace 삭제 |
| 9단계 거부 문구 | 18강 L3 원문 `admission webhook "validate-policy.kyverno.svc" denied the request: path: spec.rules[0].generate..: system:serviceaccount:kyverno:kyverno-background-controller requires permissions get,create,patch for resource v1/Secret`, verify는 접두·권한 문구만 판정 |
| CLI 한계 | `apply`는 클러스터 없이 clone 원본을 읽지 못함, `test` `cloneSourceResource`로만 확인. 동기화·정책 UPDATE·삭제·권한 검사는 CLI 범위 밖 |

## 근거

| ID | 내용 |
|---|---|
| D63 | Generate (1.19): data·clone, synchronize 표, generateExisting, orphanDownstreamOnPolicyDelete |
| D84 | v1.19.2 `common_types.go` Generation 필드 |
| D86 | kubectl wait `--for=create`·`--for=jsonpath` |
| D113 | chart 3.9.2 background-controller clusterrole.yaml (aggregationRule) |
| D115 | v1.19.2 `pkg/validation/policy/actions.go` background controller 권한 검사 |
| D129 | chart 3.9.2 values.yaml (coreClusterRole extraResources ConfigMap) |
| D160 | v1.19.2 `pkg/validation/policy/generate.go` 정책 UPDATE 변경 가능 필드 |
| D161 | v1.19.2 `pkg/policy/generate/validate.go` 생성 대상 권한 검사 |
| D162 | chart 3.9.2 admission-controller clusterrole.yaml (configmaps get·list·watch) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_18_steps.json` (`exp` = 예상 출력, L3 실제 출력과 같게 갱신, 과제 `cmd`는 풀이 경로 → 가이드에서 `my-q057.yaml`로 표시) |
| 과제 정책 삭제(S38) | 빌더 `Q057DEL` 상수, 출력 = `qa/KCA_18_L3_verify.log` Q057x·Q057y·Q057y2(풀이 파일, guide_walk 범위 밖) |
| 출력 수집 | `../_tools/guide_walk.py KCA_18 legacy` → `out/KCA_18-legacy.json`, setup 출력 `out/KCA_18-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_18_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_18`) |

## L3 확인 결과

| 단계 | 확인 | 결과 |
|---|---|---|
| 1 | 생성 ConfigMap 라벨 | `generate.kyverno.io/policy-name=kca18-gen-data` |
| 2 | 정책 UPDATE(`generateExisting` 추가)만으로 기존 Namespace 생성 | `configured` 뒤 `kca18-team-a` `condition met`, `mode=standard`, deprecated 외 경고 없음 |
| 4 | data + sync downstream 직접 수정 | 60초 대기 안에 `mode=standard`로 되돌림 |
| 5 | data + sync 정책 삭제 | `sleep 5` 뒤 조회에서 `NotFound` |
| 6 | orphan true 정책 삭제 | 5초 + 10초 뒤에도 `mode=standard` 유지 |
| 8 | 정책 UPDATE(sync false → true) | `configured`, deprecated 외 경고 없음, 새 복제본 `strict` → 원본 변경 뒤 `locked` |
| 9 | Secret 권한 거부 | can-i ConfigMap `yes`·Secret `no`, 거부 원문 `requires permissions get,create,patch for resource v1/Secret` |
| 10 | ClusterRole 집계 | `sleep 3` 뒤 can-i `yes`, 정책 생성·Ready, `app-token type=Opaque policy=kca18-gen-secret` |
| 과제 Q1 | 구조 2줄 | 문항 정답 상태와 같음(`kinds=["Namespace"]`, `ns={{request.object.metadata.name}}`) |
| 과제 Q2~Q5 | generateExisting·전파·범위 | `old=safe kca18-clone-settings`, `new=safe platform`, `synced=strict`, `plain=[]`, `gen=[kca18-new,kca18-old]`(원본 `kca18-src` 미포함) |
| KCA-D5-052 B | clone + sync, orphan 생략 정책 삭제 | 정책 삭제 직후 첫 조회(약 0초)에 policy-name 라벨 ConfigMap 0개, `kca18-old`·`kca18-new` `base-settings` 모두 `NotFound` → B와 일치 |
| 음성 사본 | 3개 | noexist `old=Error from server (NotFound)...`, nosync `synced=safe`, nosel `plain=[configmap/base-settings]` |

## Codex 교차검증

| 항목 | Claude | Codex(2026-12-08) | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0~10단계 예상 결과 | 문서·소스·L3 일치 | 일치(run2 51개 명령 = 기대 출력) | 일치 | L3 로그, D63, D113, D115 |
| KCA-D5-052 B | clone + sync 정책 삭제 → 복제본 삭제 | v1.19.2 소스(`pkg/policy/generate.go`·`background/generate/cleanup.go`)가 지지, D63 clone 표는 유지로 적음, 개별 NotFound 기록 제안 | 일치 | L3 Q057y2 개별 NotFound |
| Q057x 학습자 판정 | 학습자 답안에도 적용 | orphan true 답안 거짓 실패 가능 | 반영 | 풀이 파일일 때만 실행 |
| 경고·대기 판정 | 모든 `Warning:` 제외, 출력만 비교 | 다른 경고 은폐, 종료 코드 누락 | 반영 | deprecated만 제외, 종료 코드 0 요구·마지막 응답 기록 |
| 음성 사본 판정 | 정답 문자열 부재 | 조회 장애도 통과 가능 | 반영 | 실측 출력 전체 일치 |
| reset 범위 | 클러스터 소유·Namespace 라벨 확인 | 고정 이름 정책·ClusterRole 객체별 소유 확인 없음 | 부분 | 다른 회차와 같은 방식 유지, 알려진 문제에 기록 |
| 답안 YAML 검사 | 줄 단위 grep | YAML 파서 권장 | 부분 | 다른 회차와 같은 방식 유지 |
| README 사실 | 규칙 이름 다름, selector 대상 kube-system 포함 | 규칙 이름 같음, 실측 목록 다름 | 반영 | L3 `gen=[default,kca18-old,kca18-plain,local-path-storage]` |
| 슬라이드 장 매핑 (2026-12-08) | steps 12·README 단계 표·가이드 카드·문제 해결 S39 = 덱 data-id | steps 12개·0~10단계 명령 51개 일치, 과제 S38 명령이 steps `cmd`에 없음, S05·S32는 출력 장이 아님 | 부분 → 반영 | S38 명령은 빌더 상수(L3 verify.log), README S05·S32 행에 장 성격 표기 |
| 과제 카드 S38 출력·pass 수 (2026-12-08) | deleted + NotFound 2줄, pass=126·SKIP pass=108 | Q057x·y·y2·학습자·패키지 로그와 같음 | 일치 | `qa/KCA_18_L3_verify{,_learner,_pkg}.log` |
| 요약노트 18 (2026-12-08) | 덱 S10~S47 기준 재작성 | 표·단계·문항 051~057·장 번호 모순 없음 | 일치 | 덱 S14·S16·S19·S25·S37·S28, notes.md 문항 표 |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
