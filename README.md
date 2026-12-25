# cloudnative-cert-labs

| 항목 | 내용 |
|---|---|
| 내용 | 클라우드 네이티브 자격 대비 강의 실습 스크립트·YAML·가이드(`guide.html`) |
| 구조 | `<강의>/<강의>_<NN>/` 회차별 폴더, 현재 `KCA/`, 추후 `CBA/` 등 추가 |
| 릴리스 | `v2026.11.28`(2026-12-08 발행), 자산 `<강의>_<NN>_lab.zip` |
| 실행 | 각 폴더의 `guide.html` 순서 |
| 라이선스 | 스크립트·YAML(`*.sh`, `*.yaml`): MIT (`LICENSE`) / 가이드 문서(`guide.html`, `README.md` 등 문서): CC BY-NC-ND 4.0 (`LICENSE-docs`) |
| 고지 | 본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다. Kubernetes·Kyverno는 각 소유자의 상표입니다. |

## 받기

```bash
curl -fsSLO https://github.com/jangh-lee/cloudnative-cert-labs/releases/download/v2026.11.28/KCA_<NN>_lab.zip
unzip KCA_<NN>_lab.zip
```

```bash
git clone --depth 1 https://github.com/jangh-lee/cloudnative-cert-labs.git
```

## KCA

| 항목 | 내용 |
|---|---|
| 기준 버전 | Kyverno v1.19.2 (chart 3.9.2) |
| 회차 번호 | 2026-11-28 개편, 00부터 시작 |
| 릴리스 zip 없는 회차 | 22, 25, 26, 29, 30 (2026-12-25 추가, `git clone`으로 받기) |

| 회차 | v2026.11.27 번호 | 주제 | 폴더 | 릴리스 자산 |
|---|---|---|---|---|
| 00 | 01 | kind 실습 환경 · 시험 안내 | `KCA/KCA_00/` | `KCA_00_lab.zip` |
| 01 | 02 | Policy · Rule · YAML | `KCA/KCA_01/` | `KCA_01_lab.zip` |
| 02 | 03 | Admission Enforce · Audit | `KCA/KCA_02/` | `KCA_02_lab.zip` |
| 03 | - | Admission 흐름 | `KCA/KCA_03/` | `KCA_03_lab.zip` |
| 04 | - | Kyverno 컨트롤러 | `KCA/KCA_04/` | `KCA_04_lab.zip` |
| 05 | - | OCI Images | `KCA/KCA_05/` | `KCA_05_lab.zip` |
| 06 | - | Helm · CRD | `KCA/KCA_06/` | `KCA_06_lab.zip` |
| 07 | - | Flags · RBAC | `KCA/KCA_07/` | `KCA_07_lab.zip` |
| 08 | - | High Availability | `KCA/KCA_08/` | `KCA_08_lab.zip` |
| 09 | - | Upgrade | `KCA/KCA_09/` | `KCA_09_lab.zip` |
| 10 | 10 | Policy · ClusterPolicy | `KCA/KCA_10/` | `KCA_10_lab.zip` |
| 11 | 11 | match · exclude | `KCA/KCA_11/` | `KCA_11_lab.zip` |
| 12 | - | Background Scan | `KCA/KCA_12/` | `KCA_12_lab.zip` |
| 13 | - | Policy Settings | `KCA/KCA_13/` | `KCA_13_lab.zip` |
| 14 | - | Policy Reports | `KCA/KCA_14/` | `KCA_14_lab.zip` |
| 15 | - | pattern · anyPattern · deny | `KCA/KCA_15/` | `KCA_15_lab.zip` |
| 16 | - | Wildcards · Anchors | `KCA/KCA_16/` | `KCA_16_lab.zip` |
| 17 | - | Mutate · JSON Patch | `KCA/KCA_17/` | `KCA_17_lab.zip` |
| 18 | - | Generate | `KCA/KCA_18/` | `KCA_18_lab.zip` |
| 19 | - | verifyImages | `KCA/KCA_19/` | `KCA_19_lab.zip` |
| 20 | - | Preconditions · request | `KCA/KCA_20/` | `KCA_20_lab.zip` |
| 21 | - | context · API Call | `KCA/KCA_21/` | `KCA_21_lab.zip` |
| 22 | - | JMESPath · foreach | `KCA/KCA_22/` | - |
| 23 | 23 | Autogen | `KCA/KCA_23/` | `KCA_23_lab.zip` |
| 24 | - | Cleanup | `KCA/KCA_24/` | `KCA_24_lab.zip` |
| 25 | - | validate.cel | `KCA/KCA_25/` | - |
| 26 | - | CLI 설치 · apply | `KCA/KCA_26/` | - |
| 27 | - | CLI test | `KCA/KCA_27/` | `KCA_27_lab.zip` |
| 28 | - | CLI jp | `KCA/KCA_28/` | `KCA_28_lab.zip` |
| 29 | - | PolicyException | `KCA/KCA_29/` | - |
| 30 | - | Metrics | `KCA/KCA_30/` | - |
