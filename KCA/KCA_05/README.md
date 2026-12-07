# KCA 05 실습 OCI Images

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28) |
| 클러스터 | kind `kca05` |
| kubeconfig | `~/.kca-lab/kca05.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경, 소유 표식 `kube-system/kca-lab-owner`(lab `kca05`·topic `oci-images`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상, curl, 호스트 포트 5001 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH, 시스템 kubectl 미변경 |
| 검증 | `qa/KCA_05_L3_*.log` |
| 슬라이드 | 기준 덱 `revised/KCA_05` 42장: S06 (실습 전제), S08·S09 (자료 받기·준비), S12·S13·S15·S16·S18·S22·S24~S26 (실습 02~10), S29 (과제), S30 (과제 오답 판정), S40 (정리) |
| 레지스트리 | 컨테이너 `kca05-registry`(`registry:2.8.3@sha256:a3d8aaa6…5373`), 호스트 `127.0.0.1:5001`, 노드 `/etc/containerd/certs.d/localhost:5001/hosts.toml` → `http://kca05-registry:5000`, 소유 라벨 `lecture.kca/lab=kca05`·`lecture.kca/id`(클러스터 id) |
| 19강 재사용 | `lib.sh` `registry_up`·`registry_down`·`reg_state` 함수, 이름·포트만 바꿔 사용 |
| 범위 제외 | images 변수·verifyImages 19강, imageRegistry 컨텍스트 21강, `kyverno oci` 26강 |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검 → inotify 점검 → kind 생성 또는 재사용(소유 확인) → 레지스트리 생성 또는 재사용(소유·포트 확인)·kind 네트워크 연결·노드 hosts.toml·`kube-public/local-registry-hosting` → Kyverno v1.19.2 → webhook 대기 → Namespace `kca05` |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~8단계 자동 실행·판정(digest 일치·변경 비교 포함), 문항 KCA-D1-046 풀이(또는 `KCA_Q046_FILE`) 판정 |
| `./reset.sh` | 실습 외 리소스 있으면 중단, 없으면 라벨 Pod 삭제·빈 Namespace, 소유 레지스트리를 볼륨째 지우고 다시 만듦, 호스트 `localhost:5001/kca05/*` 태그 삭제 |
| `./teardown.sh` | 소유 레지스트리 컨테이너(볼륨 포함)·호스트 실습 태그·소유 표식 일치 클러스터·전용 kubeconfig 삭제 |

## 단계

| 단계 | 명령·파일 | 결과 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | Deployment 이미지(04강 8단계) | `reg.kyverno.io/kyverno/<저장소>:v1.19.2`, digest 없음 | - | S12 |
| 1 | 참조 분해 | `registry=reg.kyverno.io`, `repository=kyverno/kyverno`, `tag=v1.19.2` | - | S13 |
| 2 | 컨테이너 상태 | image는 tag, imageID는 `@sha256:` | spec ↔ status | S15 |
| 3 | 레지스트리·hosts.toml·ConfigMap·catalog | `{"repositories":[]}` | 기준선 | S16 |
| 4 | nginx:1.27 → `localhost:5001/kca05/web:stable` push | `Docker-Content-Digest` D1, catalog `kca05/web` | 3 ↔ 4 | S18 |
| 5 | 01 tag Pod | imageID = D1 | - | S22 |
| 6 | nginx:1.27-alpine를 같은 tag로 push | D2 ≠ D1 | 4 ↔ 6 | S24 |
| 7 | web-tag imageID로 `kubectl run web-digest` | spec image `@sha256:` D1 | - | S25 |
| 8 | 02 같은 tag Pod + OS 이름 | web-tag·web-digest Debian, web-tag2 Alpine | 7 ↔ 8 | S26 |
| 과제 | `exams/items/KCA-D1-046.solution.yaml` | `registry@sha256:a3d8aaa6…5373`, imageID 같은 digest | - | S29 |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca05` |
| `01-pod-tag.yaml` | Pod `web-tag`, `localhost:5001/kca05/web:stable`, `imagePullPolicy: Always` |
| `02-pod-tag-again.yaml` | Pod `web-tag2`, 같은 tag, `imagePullPolicy: Always`(노드 캐시 대신 옮겨진 tag) |
| `03-registry-hosting.yaml` | `kube-public/local-registry-hosting`(kind 문서 형식), setup이 적용 |

## 과제 판정

| 실행 | 결과 |
|---|---|
| `./verify.sh` | 학습자 패키지에는 풀이 `KCA-D1-046.solution.yaml`이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| `KCA_Q046_FILE=my-pinned.yaml ./verify.sh` | 내 답안으로 과제까지 판정(Ready·tag 없음·imageID 일치·registry:2.8.3 RepoDigests 일치) |
| 지정한 파일이 없음 | `FAIL: KCA_Q046_FILE 없음` |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| digest 값 | CPU 아키텍처·Docker 이미지 저장 방식(containerd 저장소는 단일 플랫폼만 push, 안내 줄 출력)에 따라 다름, verify는 값 대신 일치·변경을 판정 |
| 호스트 포트 5001 사용 중 | setup 중단, 다른 컨테이너는 건드리지 않음 |
| 같은 이름 레지스트리(소유 라벨 불일치) | setup·reset·teardown 중단 |
| tag Pod 노드 캐시 | `imagePullPolicy: Always`로 고정 |
| kind 문서 레지스트리 이미지 | kind 문서 예시는 `registry:3`, 과정 기준(outline·versions) `registry:2` 유지, 2.8.3 digest 고정 |
| 과제 digest | `registry:2.8.3` RepoDigests(= setup의 고정 digest), 아키텍처와 무관한 index digest |
| 노드 이미지 캐시 | 같은 내용이 여러 이름으로 있으면 imageID가 다른 이름으로 보일 수 있음(L3 관측), reset이 노드의 쓰지 않는 이미지 정리(`crictl rmi --prune`) |
| Kyverno v1.20 이상 | setup이 v1.19.2 고정·확인 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력 |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_05_steps.json` |
| 출력 수집 | `../_tools/guide_walk.py KCA_05 legacy` |
| HTML 생성 | `../_tools/KCA_05_guide_build.py` (골격 `templates/lab/guide_shell.py`) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_05`) |
