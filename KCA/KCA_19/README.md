# KCA 19 실습 verifyImages · cosign

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno v1.19.2 (chart 3.9.2) 단일, v1.20 이상은 ClusterPolicy 미실행 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D5 Writing Policies · VerifyImage Rules |
| 클러스터 | kind `kca19` |
| kubeconfig | `~/.kca-lab/kca19.kubeconfig` (`KCA_LAB_HOME`로 변경) |
| 격리 | `~/.kube/config`·현재 context·helm repo 설정 미변경(`helm --repo` 직접 지정), 소유 표식 `kube-system/kca-lab-owner`(lab `kca19`·topic `verify-images`·cluster·id, topic이 다르면 setup·reset·teardown 중단) + 로컬 id |
| 레지스트리 | 05강 방식 재사용, 컨테이너 `kca19-registry`(`registry:2.8.3@sha256:a3d8aaa6…5373`, `REGISTRY_STORAGE_DELETE_ENABLED=true`), 호스트 `localhost:5019`, 클러스터 안 `kca19-registry:5000`(Pod spec·Kyverno 공통), 노드 `/etc/containerd/certs.d/kca19-registry:5000/hosts.toml` → `http://kca19-registry:5000`, 소유 라벨 `lecture.kca/lab=kca19`·`lecture.kca/id` |
| Kyverno 값 | `features.registryClient.allowInsecure=true` → admission·reports controller `--allowInsecureRegistry=true`(HTTP 레지스트리) |
| 이미지 | setup이 `registry:2.8.3`에 `LABEL`만 바꿔 build·push: `kca19/app:signed`·`app:unsigned`·`app:other`·`tools:1.0`·`web:v1`·`web:v2`, 이미지마다 digest 다름(setup이 app 3개 확인) |
| 서명 | cosign v3.1.2 `sign --tlog-upload=false --use-signing-config=false --new-bundle-format=false`(기존 형식 `sha256-<hex>.sig`, Rekor 기록 없음), setup: `app:signed` 실습 키·`app:other` 일회용 키(서명 후 삭제), 가이드 2단계: `web:v1` 실습 키 |
| 키 | setup마다 새 키 쌍 `~/.kca-lab/kca19/cosign.key`·`cosign.pub`(빈 비밀번호, 폴더 권한 700), 공개키만 Secret `kyverno/kca19-cosign`(키 `cosign.pub`), 저장소·zip에 키 파일 없음, teardown이 키 폴더 삭제 |
| Namespace | `kca19` 하나(라벨 `lecture.kca/lab: kca19`), 정책·Pod 없음(과제 KCA-D5-068 시작 조건) |
| Pod | 4~7단계·과제는 `kubectl run`으로 실제 생성(판정은 생성·거부와 저장된 spec·주석), 9단계는 `--dry-run=server` |
| 지원 | macOS(bash 3.2)·Linux, Docker 4GiB 이상(build 가능), curl, 호스트 포트 5019 |
| kubectl | v1.35.x 실습용 `~/.kca-lab/bin/kubectl` (node v1.35.8, 지원 1.34~1.36), 순서 `KCA_KUBECTL` → `~/.kca-lab/bin/kubectl` → PATH |
| cosign | v3.1.2 실습용 `~/.kca-lab/bin/cosign`, 순서 `KCA_COSIGN` → `~/.kca-lab/bin/cosign` → PATH, v3 아니면 setup 중단 |
| helm | v3.14 이상 또는 v4 |
| 검증 | L3 재실행(r2) 2026-12-02 macOS arm64·Docker 29.5.2(Colima): setup → guide_walk(0~9·과제, 과제 `app-extra` 포함) → verify(풀이) pass=154 fail=0(음성 6개 포함) → `KCA_Q068_FILE` 풀이 지정 pass=113 fail=0 → zip 해제본 verify pass=79 fail=0(과제 SKIP) → teardown, 로그 `qa/KCA_19_L3_r2_{setup,walk,verify,verify_ans,verify_pkg,teardown}.log`, 가이드 출력 = 실제 출력(「예상 출력」 0곳). 1차 L3: 추가 확인 C1~C8·verify 118·zip 76, 로그 `qa/KCA_19_L3_{tools,setup,walk,checks,verify,verify_pkg,teardown}.log` |
| 판정 보강 | 2026-12-02 Codex 후속·문항 068 개정: 반영 대기 `settle_all`(webhook·정책·규칙·사유 모두, 60초 초과는 FAIL)·5·7단계는 서버 dry-run의 image·검증 주석 전체 비교, 거부 판정은 webhook·Pod 블록·정책·규칙 줄 리터럴, 과제 6번 명령(`app-extra` 생성)·이름·라벨 다른 Pod 거부·음성 6개. L3 재실행(r2) pass=154 fail=0 / 학습자 답안 113 / 과제 SKIP 79(모의 실행 값과 같음) |
| 슬라이드 | 기준 덱 `revised/KCA_19` 48장: S05 (실습 전제·도구), S06 (자료 받기), S07 (setup·env·reset), S09·S12·S14·S16·S20·S22·S24·S25·S27·S30 (실습 02~11), S13 (서명 플래그), S19·S29 (YAML), S32·S33·S34 (과제), S35 (진단), S46 (정리), 덱 미사용: git clone 대안·전후 결과 비교·자동 판정 |
| 05강과 연결 | 05강 tag·digest·내부 레지스트리 → 2단계 서명 위치(같은 저장소 tag), 5단계 mutateDigest로 tag 뒤 digest, 6단계 digest 참조, 7단계 tag 그대로 저장 시 tag 이동 위험 |
| 범위 제외 | keyless(Fulcio·OIDC)·attestations·count 여러 개(문항으로만), cosign 새 bundle 형식(`type: SigstoreBundle`), Notary, imageRegistry 컨텍스트 21강, preconditions 20강, CEL ImageValidatingPolicy(v1.20 이후) |

## kubectl v1.35

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); U=https://dl.k8s.io/release/v1.35.8/bin/$OS/$ARCH/kubectl
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp kubectl.XXXXXX)" && { curl -fsSLo "$T" "$U" && echo "$(curl -fsSL "$U.sha256")  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" kubectl || { rm -f "$T"; false; }; })
~/.kca-lab/bin/kubectl version --client
```

## cosign v3.1.2

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); B=cosign-$OS-$ARCH; U=https://github.com/sigstore/cosign/releases/download/v3.1.2
mkdir -p ~/.kca-lab/bin && (cd ~/.kca-lab/bin && T="$(mktemp cosign.XXXXXX)" && { curl -fsSLo "$T" "$U/$B" && S="$(curl -fsSL "$U/cosign_checksums.txt" | awk -v b="$B" '$2==b{print $1}')" && [ -n "$S" ] && echo "$S  $T" | shasum -a 256 -c && chmod +x "$T" && mv "$T" cosign || { rm -f "$T"; false; }; })
~/.kca-lab/bin/cosign version --json | grep gitVersion
```

| 파일 | sha256 (`cosign_checksums.txt` v3.1.2) |
|---|---|
| `cosign-darwin-arm64` | `dec1c3f802320b19c2fbcf2dc7bcfb3f258e1c181a046c23a1a074bdf932f10a` |
| `cosign-darwin-amd64` | `acd180f8b015be25240ca33abee8a1e564eb65cdf1a3cee4725456d2dceb7da6` |
| `cosign-linux-amd64` | `f7622ed3cf22e55e1ae6377c080979ff77a22da9981c11df222a2e444991e7cf` |
| `cosign-linux-arm64` | `90e7ae0b5dfd60f20816b52c012addf7fc055ebcc7bea4ce81c428ca8518c302` |

## 명령

| 명령 | 내용 |
|---|---|
| `./setup.sh` | 도구·버전 점검(cosign v3 필수) → inotify 점검 → kind 생성 또는 재사용(소유 확인) → 레지스트리 삭제 후 새로 생성(소유·포트 확인)·kind 네트워크 연결·노드 hosts.toml → Kyverno v1.19.2(`allowInsecure`)·이미지 태그·플래그 확인 → 정책 webhook 대기 → 키 쌍 새로 생성 → 이미지 6개 build·push → app 서명 2개 → 공개키 Secret → reset(Namespace `kca19`) |
| `source ./env.sh` | 현재 셸 KUBECONFIG·실습용 kubectl·cosign(PATH 앞) 지정, 실습 폴더로 이동, 소유 확인 실패 시 환경 미변경 |
| `./verify.sh` | reset 후 0~9단계 자동 실행·판정, reset 후 문항 KCA-D5-068 풀이(또는 `KCA_Q068_FILE`) 판정, 풀이 파일일 때 오답 사본 6개 판정 |
| `./reset.sh` | 레지스트리·이미지·공개키 Secret 확인 → 실습 외 리소스 있으면 중단 → 라벨 정책·과제 정책(`kca19-verify-app`)·실습 정책 이름 삭제 → Namespace 삭제 → `kca19/web` 서명 tag 삭제(manifest DELETE) → 빈 Namespace 다시 생성 |
| `./teardown.sh` | 소유 레지스트리 컨테이너(볼륨 포함)·호스트 `localhost:5019/kca19/*` 태그·소유 표식 일치 클러스터·키 폴더 `~/.kca-lab/kca19`·전용 kubeconfig 삭제 |

## 단계

| 단계 | 명령·파일 | 결과(L3) | 전후 비교 | 슬라이드 |
|---|---|---|---|---|
| 0 | catalog, admission controller 인자, Secret, 키 폴더, `get clusterpolicy` | 저장소 3개, `--allowInsecureRegistry=true`, `-----BEGIN PUBLIC KEY-----`, `cosign.key`·`cosign.pub`, 정책 없음 | - | S09 |
| 1 | web:v1 digest(`curl -sI`), tags/list | `D1=sha256:<D1>`, tag `v2`·`v1`(순서 비정렬) | 적용 전 (서명 전) | S12 |
| 2 | `cosign sign … localhost:5019/kca19/web@$D1`, tags/list | `Pushing signature to: localhost:5019/kca19/web`, tag `sha256-<D1>.sig` 추가 | 적용 후 (1 ↔ 2) | S13·S14 |
| 3 | `cosign verify --key cosign.pub --insecure-ignore-tlog=true` v1·v2 | v1 `verified against the specified public key`, v2 `no signatures found` | - | S16 |
| 4 | `11-cpol-web-rekor.yaml` → run web:v1 | `mutate.kyverno.svc-fail` 거부, `signature not found in transparency log` | 적용 전 (Rekor 확인) | S19·S20 |
| 5 | `12-cpol-web.yaml` → run web:v1·v2 | v1 `web:v1@sha256:<D1>`·주석 `{"…/web@sha256:<D1>":"pass"}`, v2 `no signatures found` | 적용 후 (4 ↔ 5) | S22 |
| 6 | `13-cpol-web-nomutate.yaml` → run web:v1, web@D1 | v1 `validate.kyverno.svc-fail` `missing digest for …/web:v1`, digest 참조 생성 | 적용 전 (digest 없음) | S24 |
| 7 | `14-cpol-web-tagok.yaml` → run web:v1 | `web:v1` 그대로, 주석 `{"…/web:v1":"pass"}` | 적용 후 (6 ↔ 7) | S25 |
| 8 | `15-cpol-web-audit.yaml` 서버 dry-run | `validate-policy.kyverno.svc` 거부, `mutateDigest must be set to false for ‘Audit’ failure action` | - | S27 |
| 9 | 14 삭제 → `16-cpol-images.yaml` → `01-pod-images.yaml` 서버 dry-run | `registry=kca19-registry:5000 path=kca19/web name=web tag=v2`, `… path=kca19/tools name=tools tag=1.0` | - | S29·S30 |
| 과제 | `exams/items/KCA-D5-068.solution.yaml` (공개 zip 제외) | reset → 정책 구조 → signed `:signed@sha256:<d>`·`pass`, unsigned `no signatures found`, other `invalid signature`, tools digest 없음, app-extra 생성 | - | S32·S33·S34 |

## 결과표

| 단계 | 정책 설정 | web:v1 (서명함) | web:v2 (서명 없음) | web@D1 (digest) |
|---|---|---|---|---|
| 4 | rekor 설정 없음 | 거부 `transparency log` | | |
| 5 | `ignoreTlog: true` | 생성 `web:v1@sha256:D1` | 거부 `no signatures found` | |
| 6 | + `mutateDigest: false` | 거부 `missing digest` | | 생성 `web@sha256:D1` |
| 7 | + `verifyDigest: false` | 생성 `web:v1` 그대로 | | |
| 8 | `Audit` + mutateDigest 기본 | 정책 생성 거부 | | |

## 파일

| 파일 | 내용 |
|---|---|
| `00-namespace.yaml` | Namespace `kca19` |
| `01-pod-images.yaml` | Pod `img-demo`, 컨테이너 `frontend`(`…/kca19/web:v2`)·`helper`(`…/kca19/tools:1.0`) |
| `11-cpol-web-rekor.yaml` | ClusterPolicy `kca19-verify-web`, 규칙 `verify-web`, `imageReferences` `…/kca19/web:*`·`…/kca19/web@*`, `publicKeys: k8s://kyverno/kca19-cosign`, rekor 설정 없음 |
| `12-cpol-web.yaml` | 11 + `rekor.ignoreTlog: true` |
| `13-cpol-web-nomutate.yaml` | 12 + `mutateDigest: false` |
| `14-cpol-web-tagok.yaml` | 13 + `verifyDigest: false` |
| `15-cpol-web-audit.yaml` | ClusterPolicy `kca19-audit-web`, 12와 같고 `failureAction: Audit` |
| `16-cpol-images.yaml` | ClusterPolicy `kca19-images`, Pod `img-demo`만, `images.containers.<컨테이너 이름>.registry·path·name·tag`를 주석으로 |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D5-068.md` |
| 시작 상태 | `./reset.sh`: Namespace `kca19`만, 정책 없음 |
| 판정 | `KCA_Q068_FILE=my-q068.yaml ./verify.sh`, 경로는 호출 위치 → 실습 폴더 순, 또는 절대 경로, 기본값 `../../exams/items/KCA-D5-068.solution.yaml` |
| verify 순서 | 답안 구조 확인(reset 전: 최상위 `apiVersion: kyverno.io/v1`·`kind: ClusterPolicy` 각 1줄, `metadata.name` = `kca19-verify-app`) → reset → 답안 apply(실패면 판정 생략) → 문항 검증 명령 6개(`!` 줄은 reject, 2번 앞에 서버 dry-run 거부가 과제 정책 블록으로 보일 때까지 대기, 3·4번은 Pod 블록·정책·규칙 줄에 이미지와 사유) + 이름·라벨이 다른 서버 dry-run Pod 거부 + 붙은 digest = 레지스트리 `app:signed` digest·정책 라벨 → `delete -f`·Pod 삭제 → 음성 6개(풀이 파일일 때만) |
| 음성 | `…/kca19/*` 한 줄 → tools `no signatures found`, `…/kca19/app` 한 줄 → 풀이 정책 거부가 사라진 뒤 `app-unsigned created`, `app:*` → `app*` → app-extra 거부, rekor 줄 삭제 → signed `transparency log`, `mutateDigest: false` → signed `missing digest`, `Audit` → 정책 거부 |
| 학습자 패키지 | 풀이 없음 → `SKIP: 문항 풀이 파일 없음`, 과제 외 단계만 판정 |
| 지정 파일 없음 | `STOP: KCA_Q068_FILE 없음`(실습 판정 전 중단) |
| 실습·과제 차이 | 실습: 저장소 `kca19/web`, `web:*`·`web@*` 두 패턴, 정책 `kca19-verify-web`·규칙 `verify-web`, 단계마다 설정 하나씩. 과제: 저장소 `kca19/app`의 모든 tag·digest 참조(`kca19/tools`·`kca19/app-extra` 제외)를 `app:*`·`app@*` 패턴으로 직접 정하기, 정책 `kca19-verify-app`·규칙 `verify-app`, 라벨 |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| Kyverno v1.20 이상 | 레거시 정책 미실행, setup이 v1.19.2 고정·확인 |
| cosign v3 기본 서명 형식 | v3 기본(새 bundle)은 v1.19.2 기본 규칙(`type` 생략)이 찾지 못함(`no signatures found`), setup·가이드 모두 `--new-bundle-format=false` |
| cosign 경고 줄 | `--tlog-upload`·`--new-bundle-format` deprecated 안내, v3.1.2 정상 출력 |
| 서명 이름과 검증 이름 | 서명은 호스트 `localhost:5019/…`, 검증은 `kca19-registry:5000/…`, 서명 내용의 비교 대상은 digest(L3 확인) |
| 4단계 Rekor | Kyverno가 공개 Rekor 조회, 클러스터 외부 접속이 막히면 문구가 다른 거부(verify는 거부·`transparency log|rekor|tlog` 판정) |
| 정책 적용 직후 webhook 반영 | 가이드 `&& sleep 3`·막힐 때 재실행, verify는 서버 dry-run Pod로 30초 재시도 후 실제 판정 |
| 이미지 digest | build 시각·아키텍처마다 다름, verify는 레지스트리 값과 일치 판정 |
| 이미지 형식 | Docker containerd 이미지 저장소에서는 push 결과가 OCI index(`application/vnd.oci.image.index.v1+json`), 서명·검증·digest 모두 index digest 기준으로 동작(L3 C1) |
| tags/list 순서 | registry 2.8.3은 정렬하지 않음(L3 `["v2","v1"]`), verify는 tag 집합으로 비교 |
| web 서명 초기화 | reset이 `sha256-<hex>.sig` tag의 manifest를 DELETE(레지스트리 삭제 허용 설정), app 서명·키는 유지, 키를 바꾸려면 `./setup.sh` |
| setup 재실행 | 레지스트리를 비우고 다시 만들고 키 쌍도 새로 생성, 실습 정책·Pod도 reset |
| Pod 이미지 받기 | 판정과 무관(생성·거부·spec), `ErrImagePull`이면 노드 hosts.toml 확인 |
| 같은 Pod 이름 재실행 | `AlreadyExists`, 해당 Pod 삭제 또는 `./reset.sh` |
| 호스트 포트 5019 사용 중 | setup 중단, 다른 컨테이너는 건드리지 않음 |
| 같은 이름 레지스트리(소유 라벨 불일치) | setup·reset·teardown 중단 |
| `kyverno.io/v1 ClusterPolicy` deprecated 경고 | v1.19.2 정상 출력, 가이드 생략 |
| inotify `max_user_instances` < 512 | setup이 중단하고 OS별 해결 명령 출력(`KCA_SKIP_INOTIFY=1`로 무시) |
| 다른 kind 클러스터 | setup 경고, 건드리지 않음 |
| 같은 이름 클러스터(소유 표식 불일치) | setup·teardown 중단 |

## 출처

| id | 내용 |
|---|---|
| D164 | Kyverno 1.19 Verify Images · Sigstore (`k8s://` 공개키, `rekor.ignoreTlog`, 오류 문구) |
| D64 | Kyverno 1.19 Verify Images 개요 (mutateDigest·verifyDigest·`kyverno.io/verify-images` 주석) |
| D165 | v1.19.2 `api/kyverno/v1/image_verification_types.go` (기본값, imageReferences 와일드카드) |
| D166 | v1.19.2 `pkg/engine/internal/imageverifier.go` (digest 패치, 캐시 범위) |
| D167 | v1.19.2 `pkg/engine/internal/utils.go` |
| D168 | v1.19.2 `pkg/engine/handlers/validation/validate_image.go` (`missing digest`) |
| D169 | v1.19.2 `pkg/image/verifiers/cpol/cosign/cosign.go` |
| D170 | cosign v3.1.2 `SIGNATURE_SPEC.md` (`sha256-<hex>.sig`) |
| D171 | cosign v3.1.2 `CHANGELOG.md` (v3 기본 bundle 형식) |
| D172 | Sigstore Signing Containers |
| D111 | chart 3.9.2 `_helpers.tpl` (`features.registryClient.allowInsecure` → `--allowInsecureRegistry`) |
| D173 | Kubernetes kubectl run |
| D201 | distribution v2.8.3 `registry/handlers/manifests.go` (`DeleteManifest` → 그 digest를 가리키는 tag `Untag`, reset의 web 서명 삭제 근거) |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_19_steps.json` (`exp` = 실행 전 예상 출력, cosign v3.1.2·crane registry·Kyverno CLI v1.19.2 실측과 v1.19.2 거부 형식 기준) |
| 출력 수집 | `../_tools/guide_walk.py KCA_19 legacy` → `out/KCA_19-legacy.json`, setup 출력 `out/KCA_19-setup-legacy.log` |
| HTML 생성 | `../_tools/KCA_19_guide_build.py` (수집 출력 있으면 실제 출력, 없으면 「예상 출력」) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_19`) |

## L3 확인 결과

| 항목 | 결과 | 로그 |
|---|---|---|
| setup | 이미지 6개 build·push(OCI index), app digest 3개 모두 다름, cosign이 `localhost:5019`에 HTTP push, 서명 성공 | setup·checks C1 |
| HTTP 레지스트리 | admission·reports controller 모두 `--allowInsecureRegistry=true` | checks C2 |
| 공개키 Secret | admission controller `get secrets/kca19-cosign` = `yes`, Secret 키는 `cosign.pub` 하나, 비밀키 패턴 0 | checks C3·C8 |
| 이름 해석 | Pod에서 `wget http://kca19-registry:5000/v2/_catalog` 응답, 노드 hosts.toml로 Pod Ready(imageID `kca19-registry:5000/kca19/app@sha256:`) | checks C4 |
| 서명·검증 이름 차이 | 서명 내용 `docker-reference` = `localhost:5019/kca19/app`, 검증 대상 `kca19-registry:5000/kca19/app:signed` 통과·주석 `pass` | checks C5 |
| 2단계 | cosign 출력 4줄 예상과 같음, tags/list 순서 비정렬 | walk |
| 4단계 | `signature not found in transparency log`(클러스터에서 Rekor 접속 가능) | walk |
| 5·6·7단계 | 주석 키 `…/web@sha256:<D1>`, `validate.kyverno.svc-fail` `missing digest for …/web:v1`(따옴표 없음), 7단계 주석 키 `…/web:v1` | walk |
| 8·9단계 | 거부 문구·images 변수 값 예상과 같음 | walk |
| 서버 dry-run | verifyImages 동작(거부·digest 추가), verify settle 경고 0 | checks C6·verify |
| reset | 서명 후 tag 3개 → reset → `["v2","v1"]`(registry 2.8.3 DeleteManifest가 tag 제거) | checks C7 |
| 과제 | 문항 정답 상태 5개와 같음, 음성 5개 모두 해당 명령에서 걸림 | walk·verify |
| 키 | `~/.kca-lab/kca19` 권한 700, `cosign.key` 600, teardown 후 폴더 없음 | checks C8·teardown |
| 가이드 복사 경로 | guide_walk가 가이드 명령 그대로 실행(`~/.kca-lab/kca19` 키 경로) | walk |
| 재실행 r2 | 가이드 출력 변화는 setup마다 새로 만드는 web:v1 digest(2·5·6단계)뿐, 과제 `app-extra` `pod/app-extra created` 실측 | r2 walk |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 0~9단계 예상 결과 | cosign v3.1.2·Kyverno CLI v1.19.2 실측, 거부 형식은 v1.19.2 소스 기준 | 대기(한도, 2026-12-03 19:15 KST 이후) | - | D164·D165·D166·D168, crane registry 재현 |
| verifyImages 캐시 | `k8s://` 공개키는 캐시 꺼짐(재실행 오판 없음) | 대기(한도) | - | D166 `hasUnbindableKeyMaterial` |
| web 서명 초기화 | manifest DELETE가 tag도 제거 | `Lookup` 후 `Untag` 확인 (2026-12-02 마무리) | 일치 | D201 distribution v2.8.3 `DeleteManifest` |
| verify 판정·음성 5개 | 모의 실행 118/0, 오답 FAIL | 대기(한도) | - | verify 모의 실행 |
| 실습 YAML과 풀이 | 다름(저장소·패턴·이름) | 대기(한도) | - | 실습 `web:*`·`web@*`, 풀이 `app:*`·`app@*`(문항 068 개정) |
| 과제 명령 6개 | 문항 원문과 같음 | 대기(한도) | - | `KCA-D5-068.md` 검증 명령(6번 app-extra 추가) |
| 비밀키·NDA 문구 | 저장소·zip 0 / 0 | 대기(한도) | - | publish_check, zip 내용 검사 |
| 슬라이드 장 매핑 | 덱 data-id S01~S48 · 제목·「실습 NN」·문항 ID 스크립트 대조, 실습 단계 10·과제 1·준비 4·정리 1·문항 8 일치 | steps.json·빌더 fixed()·README·문항 `slide:` 모두 일치 | 일치 | 덱 `revised/KCA_19` 48장 data-id, notes.md 순서표 |
| guide 자동 판정 수 | 학습자 답안 113(음성 제외)·SKIP 79 = 판정 보강 뒤 모의 실행, L3 재실행(r2) 같은 값 | 일치(2026-12-02 이전 값 118·76 = L3) | 일치 | 모의 실행(L3 출력 재생, 바뀐 step만 예상 출력) |
| 재실행 | - | 프롬프트 `scratchpad/lec19/codex-lab.txt`, 마무리 `scratchpad/lec19/codex-final.txt` | - | - |
| 일괄 교차검증 · settle | probe 결과 정규식 1개, 시간 초과 성공 | 미등록·미매치에도 created, 시간 초과 성공 처리 | 불일치 → 반영 | `settle_all` 시간 초과 FAIL, 5·7단계 image·주석 전체 비교, 4·6단계·과제 webhook·정책·규칙·사유 |
| 일괄 교차검증 · 정규식 | `rekor\|tlog`·`created` 넓게 | 과대 수용·`.` 미이스케이프 | 불일치 → 반영 | 4단계 `signature not found in transparency log` 또는 `rekor.sigstore.dev`만, `^pod/<이름> created`, `clusterpolicy\.kyverno\.io` |
| 일괄 교차검증 · 3b 주석 | cosign 종료 1 | 실측 10 | 불일치 → 반영 | `qa/KCA_19_L3_verify.log:76` |
| 일괄 교차검증 · 가이드 재현성 | walk JSON 있으면 실측 표시 | 명령·개수·종료값 확인 필요 | 불일치 → 반영 | 빌더가 명령마다 명령·종료값·출력(exp 정규화 비교) 확인, 어긋난 명령만 「예상 출력」 |
| 일괄 교차검증 · zip·manifest | 통과 | README·guide.html sha256 불일치 | 일치(Codex) → 반영 | manifest files sha256 갱신 후 재패키징 |
