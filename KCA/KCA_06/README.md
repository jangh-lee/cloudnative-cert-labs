# KCA 06 실습 Helm · CRD

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D2 Helm-based Installation · Kyverno CRDs |
| 클러스터 | kind `kca06` |
| kubeconfig | `~/.kca-lab/kca06.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정, `helm repo add` 미사용), 소유 표식 `kube-system/kca-lab-owner`(lab `kca06`·topic `helm-crd`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH, 시스템 kubectl 미변경 |
| helm | v3.14 이상 또는 v4 (L3 v4.3.2) |
| 검증 | `qa/KCA_06_L3_{setup,walk,verify,teardown}.log` |
| 슬라이드 | 기준 덱 `revised/KCA_06` 46장: S05 (실습 전제), S06·S07 (자료 받기·준비), S10·S13·S14·S16·S18·S20·S22·S23·S25·S27·S28·S30 (실습 02~12), S33 (과제), S44 (정리) |
| 00강과 차이 | 00강 setup.sh가 대신 한 Kyverno 설치를 이 회차는 setup이 하지 않고 4단계에서 학습자가 직접 실행 |
| 범위 제외 | Deployment args·RBAC 07강, replicas·HA 08강, 버전 업그레이드 09강, CEL 정책 유형(`policies.kyverno.io`) 부록 32 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → Kyverno 상태 표시(설치 안 함) → Namespace `kca06` |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~10단계·과제 자동 실행·판정 |
| `./reset.sh` | release `kyverno` uninstall → 남은 Kyverno webhook 구성·CRD·`kyverno` Namespace 삭제 → 빈 Namespace `kca06` (설치 전 상태) |
| `./teardown.sh` | 소유 표식 일치 클러스터·전용 kubeconfig 삭제 |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | `kubectl get crd`, `kubectl apply -f 03-cpol-require-app.yaml` | `No resources found`, kubectl이 요청 전 실패 `no matches for kind "ClusterPolicy" in version "kyverno.io/v1"` | 0 ↔ 7 | S10 |
| 1 | `helm show chart kyverno --repo … --version 3.9.2` | `version: 3.9.2`, `appVersion: v1.19.2`, `kubeVersion: '>=1.25.0-0'`, 서브차트 `crds`·`kyverno-api`(condition `crds.install`) | - | S13 |
| 2 | `helm show values … \| grep -A3 '^crds:'` | `install: true` | - | S14 |
| 3 | `helm template … \| grep '^kind:' \| sort \| uniq -c` | CustomResourceDefinition 22, Deployment 4, ClusterRole 17, 훅 Job 3·테스트 Pod 5, WebhookConfiguration 없음 | - | S16 |
| 4 | `helm upgrade --install … -f 01-values.yaml --wait` | `STATUS: deployed`, `kyverno-3.9.2 v1.19.2` REVISION 1, 컨트롤러 Deployment 4개 1/1 | - | S18 |
| 5 | `kubectl get crd -o jsonpath=…group` | kyverno.io 7·policies.kyverno.io 11·reports.kyverno.io 2·wgpolicyk8s.io 2, 실습 라벨은 crds 서브차트 11개 | - | S20 |
| 6 | `kubectl api-resources --api-group=kyverno.io`, `kubectl explain clusterpolicy.spec.rules.validate.failureAction` | `clusterpolicies cpol kyverno.io/v1 false ClusterPolicy`, `ENUM: Audit, Enforce` | 0 ↔ 6 | S22 |
| 7 | `03-cpol-require-app.yaml`, `04-pod-no-app.yaml`, `05-pod-app.yaml` | ClusterPolicy created·Ready True, no-app 거부, with-app created | 0 ↔ 7 | S23 |
| 8 | `kubectl get validatingwebhookconfigurations -l webhook.kyverno.io/managed-by=kyverno`, `helm get manifest` | webhook 구성 있음, release 매니페스트에는 WebhookConfiguration·Job 없음 | - | S25 |
| 9 | `helm upgrade … -f 02-values.yaml`, `helm history`, `helm get values` | REVISION 1 superseded·2 deployed, 라벨 CRD에 policies.kyverno.io 11 추가 | 5 ↔ 9 | S27(YAML)·S28 |
| 10 | `helm uninstall kyverno -n kyverno --wait` | CRD `No resources found`, `kubectl get cpol` → `the server could not find the requested resource`(kubectl 탐색 캐시 갱신 뒤에는 `doesn't have a resource type "cpol"`) | 10 전 ↔ 후 | S30 |
| 과제 | KCA-D2-018 `d2-018-values.yaml` (풀이 `exams/items/KCA-D2-018.solution.yaml`, 공개 zip 제외) | `"status":"deployed"`·`"chart":"kyverno-3.9.2"`·`"app_version":"v1.19.2"`, 라벨 CRD kyverno.io=7·policies.kyverno.io=11·reports.kyverno.io=2·wgpolicyk8s.io=2, kyverno.io 리소스 7개 | - | S33 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca06` |
| `01-values.yaml` | `crds.customLabels`(crds 서브차트 CRD에 실습 라벨) |
| `02-values.yaml` | 01 + `kyverno-api.labels`(policies.kyverno.io CRD에도 라벨) |
| `03-cpol-require-app.yaml` | ClusterPolicy `kca06-require-app`, Namespace `kca06` Pod에 `app` 라벨 필수, Enforce |
| `04-pod-no-app.yaml` | Pod `no-app`, `app` 라벨 없음(거부) |
| `05-pod-app.yaml` | Pod `with-app`, `app: demo`(허용) |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D2-018.md` |
| 조건 | values 파일 `d2-018-values.yaml` 1개, `--set` 없음, `helm upgrade --install … --version 3.9.2 -n kyverno --create-namespace --wait` (10단계 뒤 미설치 상태에서 실행) |
| 요구 | CRD 22개(4개 API 그룹) 모두 `lecture.kca/exam=d2-018`, `crds.customLabels` + `kyverno-api.labels` |
| 판정 | `KCA_Q018_FILE=d2-018-values.yaml ./verify.sh` |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `FAIL: KCA_Q018_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| 첫 설치 시간 | Kyverno 이미지 4종·pre-delete 훅 이미지 다운로드, `--wait --timeout 10m` |
| `helm uninstall` 뒤 남는 것 | `kyverno` Namespace, ConfigMap `kyverno`(`helm.sh/resource-policy: keep`), reset이 Namespace째 삭제 |
| pre-delete 훅 실패 | webhook 구성이 남아 요청 차단 가능, reset이 `webhook.kyverno.io/managed-by=kyverno` 구성 삭제 |
| `helm template` 개수 | 훅 Job 3·테스트 Pod 5 포함, `helm get manifest`는 훅 제외 |
| Kyverno v1.20 이상 | ClusterPolicy 미실행, 모든 명령 `--version 3.9.2` 고정 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력 |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_06_steps.json` |
| 출력 수집 | `../_tools/guide_walk.py KCA_06 legacy` |
| HTML 생성 | `../_tools/KCA_06_guide_build.py` (골격 `templates/lab/guide_shell.py`) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_06`) |

