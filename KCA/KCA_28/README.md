# KCA 28 실습 Kyverno CLI jp

| 항목 | 값 |
|---|---|
| 학습자 가이드 | `guide.html` (단일 파일, 외부 리소스 없음, 목차·한 화면 한 단계·복사 버튼·기대 출력·막힐 때·진행 체크) |
| 기준 | Kyverno CLI v1.19.2 릴리스 바이너리(Git commit e63308f) 단일, v1.20 이상 사용 금지 |
| 커리큘럼 | KCA_Curriculum.pdf fff366a0 (2024-11-28), D3 Kyverno CLI · jp |
| 클러스터 | 없음(0~9단계·과제 전부 로컬 파일) |
| 클러스터 판단 | `kyverno jp query`는 `-i` 파일 또는 표준 입력 문서만 읽음, `function`·`parse`는 입력 문서 없음 → kind·kubectl·kubeconfig 불필요 |
| 격리 | `~/.kube/config`·현재 context·helm 설정 미변경, 실습 중 만드는 파일은 실습 폴더 `out/`, 과제 검증·음성 사본은 `mktemp -d` 임시 폴더(끝나면 삭제) |
| 로컬 파일 | 2단계 `out/names.jp`(reset·teardown이 `out/` 삭제), 과제 `answer/kca28-query.jp`(삭제 안 함) |
| 지원 | macOS(bash 3.2·zsh에서 `source`)·Linux, CLI arm64·x86_64 |
| 검증 | 아래 「검증 기록」 |
| 22강과 연결 | 22강 정책 안 `{{ }}` 식 → 오늘 같은 식을 정책 밖에서 파일 하나로 시험 |
| 29강으로 | 정책은 그대로 두고 특정 리소스만 빼기 |
| 범위 제외 | 정책 안 foreach·변수(22강), `kyverno apply`·`test`(26·27강), CEL 정책 유형 |

## Kyverno CLI v1.19.2

```bash
OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m | sed 's/aarch64/arm64/'); F=kyverno-cli_v1.19.2_${OS}_${ARCH}.tar.gz; U=https://github.com/kyverno/kyverno/releases/download/v1.19.2
mkdir -p ~/.kca-lab/bin && (D="$(mktemp -d)" && cd "$D" && { curl -fsSLO "$U/$F" && curl -fsSLO "$U/checksums.txt" && grep "  $F\$" checksums.txt | shasum -a 256 -c && tar -xzf "$F" kyverno && chmod +x kyverno && mv kyverno ~/.kca-lab/bin/kyverno; }; r=$?; cd / && rm -rf "${D:?}"; exit $r)
~/.kca-lab/bin/kyverno version
```

| 파일 | sha256 (`checksums.txt` v1.19.2) |
|---|---|
| `kyverno-cli_v1.19.2_darwin_arm64.tar.gz` | `7915c03c613c22363a100adb3da8d06f2e2626d9d21a98b97f921795ffdc536f` |
| `kyverno-cli_v1.19.2_darwin_x86_64.tar.gz` | `b645654ab8e65bd4aa64de9228e274b388bab19b3404a4e9af70174b3d5ad230` |
| `kyverno-cli_v1.19.2_linux_arm64.tar.gz` | `250f2a02f143d5c6425e686b13c130d3a3ba7372dba6a7210d599d1b0dd12e92` |
| `kyverno-cli_v1.19.2_linux_x86_64.tar.gz` | `357eaf1df8bc24ddd5a73979fadeaae6a032e8710f11af264229756e4956bf4a` |

## 명령

| 명령 | 내용 |
|---|---|
| `source ./env.sh` | kyverno v1.19.2 확인 → 실습 폴더로 이동 → PATH 앞, 확인 실패 시 PATH·함수·현재 폴더·셸 변수 미변경, KUBECONFIG 미변경 |
| `./setup.sh` | OS·kyverno 버전 점검 → `out/` 정리, 클러스터 만들지 않음(선택) |
| `./verify.sh` | `out/` 삭제 후 0~9단계 자동 실행·판정(출력 전체 문자 단위 비교), 과제 KCA-D3-028 판정, 풀이면 음성 사본 4개 |
| `./reset.sh` | `out/` 삭제 |
| `./teardown.sh` | `out/` 삭제(`~/.kca-lab/bin/kyverno`·`answer/` 유지) |

## 단계

| 단계 | 명령·파일 | 예상 결과 | 클러스터 | 전후 비교 | 슬라이드 |
|---|---|---|---|---|---|
| A2 | 릴리스 tarball·`checksums.txt` | `...tar.gz: OK`, `Version: 1.19.2` | 없음 | - | S05 |
| 0 | `jp query -i 10-pod.yaml 'metadata.name'` / `-u` | `# metadata.name`, `"shop-checkout-7f9c"` / 따옴표 없음, rc=0 | 없음 | - | S10·S11 |
| 1 | `cat 10 \| jp query -u … 2>/dev/null` / `-i 10` / `echo <식> \| jp query -i 10` | 안내 2줄 + 머리 줄 + `kca28` / 머리 줄 + `kca28` / `Enter a jmespath expression…`·머리 줄 뒤 빈 줄 | 없음 | 적용 후 (`-i` 파일) | S13 |
| 2 | `-q 20-names.jp 'metadata.name'` / `out/names.jp`(끝 줄바꿈 없음) | 인자 식 먼저, `# spec.containers[].name` 뒤 빈 줄 / 빈 줄 없음 | 없음 | 적용 후 (줄바꿈 없음) | S15 |
| 3 | `'metadata.labels'` / `-c` 식 두 개 | 들여쓴 JSON 키 이름순 / `{"app":"shop","tier":"backend"}`·`[8000,9901,15000]` | 없음 | 적용 후 (`-c`) | S17 |
| 4 | 식 3개, 2번 `truncate(…, 4)` / `` `4` `` | 1번 결과 → `SyntaxError: Invalid token: tNumber` rc=1 / 3개 결과(`"shop"`) rc=0 | 없음 | 적용 후 (backtick) | S19 |
| 5 | `'metadata.annotations'` / `{owner: …, tier: …}` / `not_null(…, `` `"none"` ``)` | `Unknown key "annotations" in path` rc=1 / `{"owner":null,"tier":"backend"}` / `none` | 없음 | 비교 (경로만 ↔ 객체 안) | S21 |
| 6 | `{{ … }}` / `request.object… \| truncate(@, `` `8` ``)` on 10 / on 11 | `Expected tQuotedIdentifier…` rc=1 / `Invalid type for: <nil>` rc=1 / `shop-che` rc=0 | 없음 | 적용 후 (11-request.yaml) | S23·S24 |
| 7 | `jp function \| grep -c '^Name:'` / `truncate image_normalize` / `length` / `image_normalize(image)` | `51` / image_normalize 먼저 / 빈 출력 rc=0 / `docker.io/python:3.12`… | 없음 | - | S26 |
| 8 | `jp parse 'to_title(…)'` / `query` 같은 식 / `parse -f 20-names.jp` / 괄호 빠진 식 | AST rc=0 / `unknown function: to_title` rc=1 / AST / `Expected tRbracket`·`^` rc=1 | 없음 | 비교 (parse ↔ query) | S28·S29 |
| 9 | `name[0]` · `\| [0]` query / parse | `[]` · `"api"` / `ASTProjection` · `ASTPipe` | 없음 | 비교 (투영 안 ↔ 파이프 뒤) | S31 |
| 과제 | `answer/kca28-query.jp` (풀이 `exams/items/KCA-D3-028.solution.yaml`, 공개 zip 제외) | 문항 정답 상태 `a=`·`b=`·`c=` 결과 줄, rc=1 없음 | 없음 | - | S33·S34 |
| 자료 받기 | `KCA_28_lab.zip` | `cd KCA_28 && ls` 파일 목록 | 없음 | - | S06 |
| setup·env·reset | `./setup.sh` → `source ./env.sh` → `kyverno version` / `./reset.sh` | `준비 완료: 클러스터 없음`, `Version: 1.19.2` / `초기화 완료: 로컬 out/ 삭제` | 없음 | - | S07 |
| 결과 비교 | 가이드 결과 표 | 단계별 결과·종료 코드 | 없음 | - | S32 |
| 진단 | 「알려진 문제」·가이드 문제 해결 | - | 없음 | - | S35 |
| 정리 | `./reset.sh`·`./teardown.sh` | `out/` 삭제 | 없음 | - | S45 |

## 도움말·문서와 다른 v1.19.2 동작

| 항목 | 도움말·1.19 문서 | v1.19.2 실행 | 단계 |
|---|---|---|---|
| 표준 입력 안내 | 예시에 안내 두 줄, 출력 위치 언급 없음 | `Reading from terminal input.`·`Enter … and hit Ctrl+D.`가 표준 출력 → `2>/dev/null`·리다이렉트 결과에 남음 | 1 |
| 없는 키 | 언급 없음(표준 JMESPath는 null) | 식 전체가 경로(필드·하위 식·인덱스)면 `Unknown key "<키>" in path` rc=1, 객체 안·함수 인자·파이프 왼쪽은 null, 투영 안은 결과에서 빠짐(`spec.containers[].nope` → `[]`) | 5·6 |
| `parse -f` | `Read input from a JSON or YAML file` | 식 파일을 읽음(YAML 파일을 주면 `SyntaxError: Unknown char`) | 8 |

## 실측 동작

| 항목 | v1.19.2 실행 | 단계 |
|---|---|---|
| 머리 줄 | 결과마다 `# <식 원문>`, 식 원문의 끝 줄바꿈도 그대로 → 빈 줄 | 0·1·2 |
| 평가 순서 | 인자 식 전부 → `-q` 파일 순, 오류 난 식에서 즉시 종료(그 식 머리 줄 없음) | 2·4 |
| `-u` | 최종 결과가 문자열일 때만 따옴표 제거 | 0 |
| `-c`·키 순서 | 공백 없는 JSON 한 줄, 객체 키는 기본·`-c` 모두 이름순 | 3 |
| `jp function` | Kyverno 확장 함수 51개만, 인자 순서와 무관하게 이름순, 표준 함수·없는 이름은 빈 출력 rc=0 | 7 |
| `jp parse` | 구문만 확인(없는 함수 이름 rc=0), 구문 오류는 식 + `^` 위치 rc=1 | 8 |
| `Error:` 줄 | 표준 오류(가이드는 터미널 순서로 rc 앞) | 4·5·6·8 |

## 파일

| 파일 | 내용 |
|---|---|
| `10-pod.yaml` | Pod `kca28/shop-checkout-7f9c`, labels `tier: backend`·`app: shop`(파일 순서), 컨테이너 `api`(`python:3.12`, 8000)·`proxy`(`envoyproxy/envoy:v1.31`, 9901·15000), annotations 없음 |
| `11-request.yaml` | `request.operation: CREATE`, `request.object` = 10과 같은 Pod |
| `20-names.jp` | 식 `spec.containers[].name` + 끝 줄바꿈 |

| 배치 | 이유 |
|---|---|
| 평면 파일 + `out/` | `package.sh`가 실습 폴더 최상위 파일만 담음, 2단계 줄바꿈 없는 쿼리 파일은 명령이 `out/`에 만듦 |
| 입력에 annotations·initContainers 없음 | 5단계 없는 키, 과제 입력(initContainers 있음)과 겹치지 않게 |

## 과제

| 항목 | 값 |
|---|---|
| 문항 | `exams/items/KCA-D3-028.md` |
| 답안 순서 | `KCA_Q028_FILE`(호출 위치 → 실습 폴더 기준 또는 절대 경로) → `answer/kca28-query.jp` → `../../exams/items/KCA-D3-028.solution.yaml`(jp query로 `"answer/kca28-query.jp"` 값 추출, 임시 파일) → 없으면 SKIP |
| 지정 파일 없음·빈 파일·`out/` 안 | `STOP`(실습 판정 전 중단) |
| 판정 | 문항 검증 명령 2개(문항 원문 그대로), 정답 상태: `a=`·`b=`·`c=` 결과 줄은 한 줄 전체, `rc=0`은 rc 줄 하나·값 일치, `!rc=1` 없음. 추가로 결과 줄 개수(검증 1 `a=` 1개, 검증 2 `b=`·`c=` 1개씩)·rc 줄 2개 모두 `rc=0` |
| 0~9단계 판정 | 명령 출력 전체(표준 출력·표준 오류 터미널 순서, 빈 줄 포함)가 기대와 문자 단위로 같음, rc 줄 하나·값 일치, `20-names.jp`·`out/names.jp` 끝 줄바꿈 유무 |
| 음성 사본 | 풀이에서 sed로 만든 4종: ① `image_normalize(image)` → `image`: a `["app","side"]` ② 순서 반대: b `["api","init"]` ③ `ports[]` → `ports`: b ports 2 ④ `{{ }}` 감쌈: a 빈 값·`SyntaxError` rc=1, 모두 정답 상태와 다름 확인 |
| 틀린 답안 확인 | 문항 작성 때 만든 오답 7종(정규화 누락·순서 반대·평탄화 누락·`{{ }}`·결과 상수·initContainers 생략·init 포트 포함) 모두 FAIL, 풀이 PASS |
| 실습 쿼리와 풀이 | 실습은 필터(`[?…]`)·`starts_with`·`initContainers`·multi-select로 여러 키 묶기를 쓰지 않음, 입력 Pod·이름·이미지 모두 다름 |
| 문항과 다른 점 | 검증 명령·정답 상태는 문항 원문과 같음(문항 수정 안 함), 아래 「문항 개선 제안」 |

## 문항 개선 제안 (KCA-D3-028, 수정 안 함)

| 항목 | 제안 |
|---|---|
| 검증 2 정답 상태 | `rc=0` 줄이 없어 `!rc=1`로만 판정 → rc 줄이 빠지거나 다른 값이어도 통과 가능, verify.sh는 `rc=0` 2줄을 따로 확인 |
| 검증 명령 임시 폴더 | `d="$(mktemp -d)" \|\| exit 1`처럼 생성 실패 시 중단(현재는 `d`가 비면 `/a.yaml` 쓰기 시도 후 실패, `rm`은 `${d:?}`로 안전) |

## 알려진 문제

| 항목 | 처리 |
|---|---|
| 표준 입력 대기 | 식만 주면 입력 문서, `-i`만 주면 식을 표준 입력에서 기다림(터미널이면 Ctrl+D 전까지 멈춤), 둘 다 없으면 오류(D239), 가이드 문제 해결 표 |
| stderr 순서 | 수집 출력은 stdout 다음 stderr, 가이드 빌더가 `Error:` 줄을 rc 앞으로 옮김(verify는 `2>&1` 실제 순서) |
| 구문 오류 `^` | 고정 폭 글꼴·줄바꿈 없음으로 표시(가이드 출력 상자 가로 스크롤) |
| 남은 `out/` | 2단계는 덮어써 같은 결과, verify는 시작 시 삭제 |

## L3 때 확인할 것

| 항목 | 확인 |
|---|---|
| 실행 | 클러스터 없음 → `./setup.sh` → `source ./env.sh` 후 `python3 ../_tools/guide_walk.py KCA_28 legacy` → `./verify.sh`(풀이·답안) → zip 안 verify(과제 SKIP) → `./reset.sh`·`./teardown.sh` |
| guide_walk | `out/KCA_28-legacy.json`이 생기면 빌더가 우선 사용 |
| 무거운 작업 | 없음(kind·Docker 미사용) |

## 검증 기록

| 수준 | 일자 | 내용 |
|---|---|---|
| CLI 실측 | 2026-12-02 | 0~9단계·과제 명령, Kyverno CLI v1.19.2 darwin_arm64, `_tools/out/KCA_28-cli.json` |
| L1 | 2026-12-02 | `bash -n`(bash 3.2) 6개·`zsh -n` env.sh, 실행 권한 5개+lib.sh(zip 안 동일), YAML 2개+풀이 파싱(ruby YAML), steps.json 명령 29개 = verify 명령, 과제 명령·정답 상태 = 문항 원문 |
| verify | 2026-12-02 | 풀이 pass=104 fail=0(음성 4종 검출 포함), 답안 파일 pass=94 fail=0, 문항 오답 7종 FAIL, 지정 파일 없음·빈 파일·out/ 안 답안 STOP, 입력 변조(labels 값)·`20-names.jp` 끝 줄바꿈 제거 FAIL 검출, 패키지 형태 pass=81 fail=0(과제 SKIP) |
| env.sh | 2026-12-02 | bash·zsh: 성공 시 PATH·폴더 변경, 실패 시 PATH·폴더·기존 `_d` 변수 그대로·함수 남지 않음 |
| L3 | 2026-12-02 | 클러스터·잠금 없음, `KCA_LAB_HOME`=임시 폴더(`bin/kyverno` v1.19.2 릴리스 바이너리, tarball sha256 OK): setup rc=0 → `source ./env.sh` → guide_walk 11단계(CLI 수집본과 출력 동일) → verify 풀이 pass=104·답안 pass=94·zip 안 pass=81(과제 SKIP) 모두 fail 0 → reset·teardown rc=0. 로그 `qa/KCA_28_L3_{setup,walk,verify,verify_answer,verify_pkg,teardown}.log` |
| UI | 2026-12-02 | `guide_ui_test.mjs` 17/17, 스크린샷 `qa/screens/KCA_28/` |
| 패키지 | 2026-12-02 | `package.sh KCA_28` → publish_check fail=0 |
| 슬라이드 장 | 2026-12-07 | 덱 `revised/KCA_28` 47장 data-id 대조, steps.json 11단계·README 슬라이드 열·가이드 고정 카드(S05·S06·S07·S32·S34·S45·덱 미사용 1)·문제 해결 S35·문항 `slide:` 8개, 가이드 재빌드(L3 수집본 출력 유지, 과제 pass=94·SKIP pass=81 = L3 로그), UI 17/17 |

## 근거

| ID | 내용 |
|---|---|
| D227 | Kyverno CLI (1.19) jp 절 |
| D239 | v1.19.2 `commands/jp/query/command.go` 평가 순서·표준 입력 안내·머리 줄·`-u`·`-c`·즉시 중단 |
| D240 | v1.19.2 `commands/jp/function/command.go` 확장 함수만·이름 필터·빈 출력 |
| D241 | v1.19.2 `commands/jp/parse/command.go` 구문만·`-f`·오류 위치 |
| D242 | v1.19.2 `docs/user/cli/commands/kyverno_jp_query.md` 사용법·플래그 |
| D243 | go-jmespath 95e59c162877 `interpreter.go` `Unknown key` |
| D244 | go-jmespath 95e59c162877 `functions.go` `unknown function` |
| D193 | JMESPath (1.19) backtick 숫자 |
| D198 | v1.19.2 `pkg/engine/jmespath/functions.go` 확장 함수 |
| D229 | v1.19.2 `main.go` 오류 시 종료 코드 1 |
| D233 | v1.19.2 GitHub release tarball·checksums.txt |

## 가이드 생성

| 항목 | 경로 |
|---|---|
| 단계 정의 | `../_tools/KCA_28_steps.json` (전 단계 `run: cli`) |
| CLI 출력 | `../_tools/out/KCA_28-cli.json` (Kyverno CLI v1.19.2 실제 실행 2026-12-02) |
| L3 출력 | `../_tools/guide_walk.py KCA_28 legacy` → `out/KCA_28-legacy.json`(있으면 우선) |
| HTML 생성 | `../_tools/KCA_28_guide_build.py` (L3 수집본 → CLI 수집본, 없으면 중단) |
| UI 테스트 | `../_tools/guide_ui_test.mjs` (`LESSON=KCA_28 WSTEP=3`) |

## Codex 교차검증

| 항목 | Claude | Codex | 일치 | 최종 근거 |
|---|---|---|---|---|
| 1~9단계 설명·출력 | CLI v1.19.2 실행(L3 수집본 = CLI 수집본) | 대기(한도) | - | `out/KCA_28-legacy.json`, D239~D244 |
| 없는 키 서술 범위 | 경로만 오류, 객체·함수·파이프 왼쪽 null, 투영은 빠짐 | 대기(한도) | - | 실행 8가지 식, D243 |
| verify 판정 엄격성 | 출력 전체 비교, 과제 줄·개수·rc, 음성 4종, 오답 7종 FAIL | 대기(한도) | - | `qa/KCA_28_L3_verify.log` |
| 실습 쿼리 ≠ 풀이 | 필터·starts_with·initContainers·multi-select 묶기 없음 | 대기(한도) | - | steps.json |
| 과제 원문 대조 | 문자 단위 일치 | 대기(한도) | - | KCA-D3-028 |
| 슬라이드 장 매핑·과제 pass 수 (2026-12-07) | 덱 data-id S01~S47 대조, steps 11·README 단계 표·가이드 카드 18곳·문항 `slide:` 8개, pass=94·81 = L3 로그 | 매핑·문항 장·pass 94·81 모두 일치 | 일치 | 덱 `revised/KCA_28` notes.md 순서표, `qa/KCA_28_L3_verify_{answer,pkg}.log` |
| 표준 입력 대기 조건 (2026-12-07) | 「`-i`·식 없이 실행 → 대기」 | 둘 다 없으면 오류, 식만 → 문서 대기, `-i`만 → 식 대기 | 불일치 → 반영 | D239·KCA-D3-021 해설, 가이드 문제 해결·알려진 문제 수정(덱 S35 같은 문구는 덱 수정 금지로 남김) |

| 원문 | 경로 |
|---|---|
| 프롬프트 | `scratchpad/lec28/lab28/codex-prompt.txt` |
| 결과 | `scratchpad/lec28/lab28/codex.txt`(사용 한도 오류, 재시도 가능 2026-12-03 00:40) |
| 결과 2차 | `scratchpad/lec28/codex.txt`(2026-12-07 완료) |

본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다.
