# KCA 07 실습 Flags · RBAC

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D2 Controller Flags · RBAC |
| 클러스터 | kind `kca07` |
| kubeconfig | `~/.kca-lab/kca07.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca07`·topic `flags-rbac`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 사용자 전환 | `kubectl auth can-i --as=system:serviceaccount:kyverno:kyverno-{background,cleanup}-controller` 권한 조회만 |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36, `kubectl wait --for=create` 1.31 이상), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 2026-12-02: `qa/KCA_07_L3_{setup,walk,verify,verify_pkg,teardown,ui}.log`, verify pass=85 fail=0, 학습자 패키지 SKIP pass=63 fail=0, 가이드 UI 17/17 |
| 슬라이드 | 기준 덱 `revised/KCA_07` 43장: S05 (실습 전제), S06·S07 (자료 받기·준비), S09·S11·S12·S14·S16·S19·S21·S23·S25·S27·S28 (실습 02~12), S22·S24 (YAML), S30 (과제), S41 (정리) |
| 06강과 차이 | 06강은 학습자가 Helm 설치, 07강은 setup이 기본 values로 설치하고 실습 2·3단계에서 values만 변경 |
| 범위 제외 | replicas·leader election 08강, PolicyException 사용 29강, generate 규칙 상세 18강, cleanup 정책 상세 24강, `webhookTimeoutSeconds` 13강 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno v1.19.2 설치(`--reset-values`, chart 기본 values) → 정책 webhook 대기(webhook 구성 등록 + 서버 dry-run) → Namespace `kca07` |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~9단계 자동 실행·판정, 문항 KCA-D2-028 풀이(또는 `KCA_Q028_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단 → 라벨 정책·ClusterCleanupPolicy·ClusterRole·Namespace 삭제 → 과제 객체 삭제 → 사용자 values 있으면 `helm upgrade --reset-values` → 빈 Namespace `kca07` |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig만 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `helm get values`, admission controller args | `null`, `"--enablePolicyException=false"` | 적용 전 | S09 |
| 1 | `helm template` 기본 / `-f 01-values-pe.yaml` | 기본 `false` 3줄, pe `true`·`--exceptionNamespace=kca07-exceptions` 각 3줄(admission·background·reports), cleanup 없음 | - | S11·S12 |
| 2 | `helm upgrade -f 01-values-pe.yaml` | REVISION +1(처음 실행 2), admission args `true`·`kca07-exceptions`, cleanup args `Exception` 0 | 적용 후 (0 ↔ 2) | S14 |
| 3 | `helm upgrade -f 02-values-extraargs.yaml` | REVISION +1(처음 실행 3), 메인 컨테이너 `"--webhookTimeout=15"`, init `kyverno-pre` args 변화 없음 | - | S16 |
| 4 | `aggregationRule`, `auth can-i get·create·patch serviceaccounts` | 선택자 `aggregate-to-background-controller: "true"`, `yes`·`no`·`no`(view 바인딩 get만) | 적용 전 | S19 |
| 5 | `11-cpol-gen-sa.yaml` | 거부 `kyverno-background-controller requires permissions create,patch for resource v1/ServiceAccount` | 적용 전 | S21 |
| 6 | `10-clusterrole-bg-sa.yaml` | created, `yes` 3줄, `kyverno:background-controller` rules에 serviceaccounts get·create·patch | - | S22(YAML)·S23 |
| 7 | `11-cpol-gen-sa.yaml` → `12-ns-team.yaml` | 정책 created·Ready, `kca07-team-a`에 ServiceAccount `kca07-bot` | 적용 후 (5 ↔ 7) | S24(YAML)·S25 |
| 8 | `20-cm-tmp.yaml`, `22-ccpol-cm.yaml` | cleanup `can-i delete configmaps --all-namespaces` `no`, 거부 `has no permission to delete kind ConfigMap` | 적용 전 | S27 |
| 9 | `21-clusterrole-cleanup-cm.yaml` → `22-ccpol-cm.yaml` | `yes`, created, 다음 매분 스케줄에 `tmp-cm` 삭제 | 적용 후 (8 ↔ 9) | S28 |
| 과제 | `exams/items/KCA-D2-028.solution.yaml` (공개 zip 제외) | 실습 ClusterRole 삭제 → 정책 먼저 거부 → ClusterRole·`yes` 3줄 → 정책 Ready `True` → `d2-028-a` Secret `exam-token` `ZDItMDI4` | - | S30 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca07` |
| `01-values-pe.yaml` | `features.policyExceptions.enabled: true`, `namespace: kca07-exceptions` |
| `02-values-extraargs.yaml` | 01 + `admissionController.container.extraArgs.webhookTimeout: 15` |
| `10-clusterrole-bg-sa.yaml` | ClusterRole `kca07:bg-serviceaccounts`, 라벨 `rbac.kyverno.io/aggregate-to-background-controller: "true"`, serviceaccounts get·create·patch |
| `11-cpol-gen-sa.yaml` | ClusterPolicy `kca07-gen-sa`, 라벨 `lecture.kca/gen: sa` Namespace → ServiceAccount `kca07-bot`, `synchronize: false` |
| `12-ns-team.yaml` | Namespace `kca07-team-a`(트리거 라벨) |
| `20-cm-tmp.yaml` | ConfigMap `tmp-cm`, 라벨 `lecture.kca/tmp: "true"` |
| `21-clusterrole-cleanup-cm.yaml` | ClusterRole `kca07:cleanup-configmaps`, 라벨 `rbac.kyverno.io/aggregate-to-cleanup-controller: "true"`, configmaps get·list·watch·delete |
| `22-ccpol-cm.yaml` | ClusterCleanupPolicy `kca07-clean-tmp`(`kyverno.io/v2`), `*/1 * * * *`, kca07 ConfigMap 라벨 `lecture.kca/tmp: "true"` |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D2-028.md` |
| 전제 | chart 3.9.2 기본 RBAC: 가이드·verify가 실습 6·9단계 ClusterRole(`-l lecture.kca/lab=kca07`)을 먼저 삭제 |
| 순서 | ClusterRole → `auth can-i --all-namespaces` `yes` 3줄 → ClusterPolicy → `kubectl wait --for=condition=Ready` → Namespace |
| 가이드 파일 | `q028-1-role.yaml`·`q028-2-policy.yaml`·`q028-3-ns.yaml`, 판정 때 `---`로 이어 `my-q028.yaml` |
| 판정 | `KCA_Q028_FILE=my-q028.yaml ./verify.sh`, 경로는 호출 위치 기준(없으면 실습 폴더 기준) 또는 절대 경로, 기본값 `../../exams/items/KCA-D2-028.solution.yaml` |
| verify 분리 | 답안 파일을 `kind:` 기준으로 문서 분리(awk), 종류별 문서 1개 확인, 정책 먼저 적용 거부(음성) 확인 후 정답 순서 |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `FAIL: KCA_Q028_FILE 없음` |
| reset 대상 | ClusterPolicy `d2-028-gen-secret`, ClusterRole `kca07:d2-028-secrets`, Namespace `-l lecture.kca/exam=d2-028` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, 모든 helm 명령 `--version 3.9.2` |
| helm upgrade 직후 | args 변경으로 컨트롤러 Pod 재시작, verify는 서버 dry-run 반영 대기(최대 60초) |
| REVISION | setup·reset의 values 초기화도 upgrade라 REVISION 증가, verify는 reset 직후 값 기준 +1·+2 판정 |
| RBAC 집계 지연 | verify는 `can-i` `yes`까지 재시도(최대 60초), 가이드는 `sleep 3` 뒤 확인 |
| generate 대상 기존 Namespace | `generateExisting` 기본 false, 정책 Ready 뒤 Namespace 생성 |
| cleanup 스케줄 | 매분, `kubectl wait --for=delete` 대기 한도 150초(삭제 보장 시간 아님) |
| `kyverno.io/v1 ClusterPolicy`·`kyverno.io/v2 ClusterCleanupPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D55 | Configuring Kyverno 1.19 (플래그, Customizing Permissions) |
| D111·D112 | chart 3.9.2 `_helpers.tpl`(features → 플래그)·admission-controller `deployment.yaml`(container·initContainer extraArgs) |
| D113·D114 | chart 3.9.2 background·cleanup controller `clusterrole.yaml`(aggregationRule) |
| D115·D116 | v1.19.2 generate 권한 검사(`actions.go`)·cleanup delete·list 검사(`validate.go`) |
| D92 | Kubernetes RBAC(aggregated ClusterRole) |
| D63 | Generate 1.19 |
| D104·D108·D110 | Helm 사용·`helm template`·`helm upgrade` |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_07_steps.json` (`exp` = 실행 전 예상 출력, L3 출력과 일치) |
| 출력 수집 | `../_tools/guide_walk.py KCA_07 legacy` → `out/KCA_07-legacy.json`, setup 출력 `out/KCA_07-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_07_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_07`) |
