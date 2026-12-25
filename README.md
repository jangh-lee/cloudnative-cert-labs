# cloudnative-cert-labs

| 항목 | 내용 |
|---|---|
| 내용 | 클라우드 네이티브 자격 대비 강의 실습 스크립트·YAML·가이드(`guide.html`) |
| 구조 | `<강의>/<강의>_<NN>/` 회차별 폴더, 현재 `KCA/`, 추후 `CBA/` 등 추가 |
| 실행 | 각 폴더의 `guide.html` 순서 |
| 라이선스 | 스크립트·YAML(`*.sh`, `*.yaml`): MIT (`LICENSE`) / 가이드 문서(`guide.html`, `README.md` 등 문서): CC BY-NC-ND 4.0 (`LICENSE-docs`) |
| 고지 | 본 자료는 Linux Foundation·CNCF와 무관한 독립 교육자료입니다. Kubernetes·Kyverno는 각 소유자의 상표입니다. |

## 받기

```bash
git clone --depth 1 https://github.com/jangh-lee/cloudnative-cert-labs.git
```

## KCA

| 항목 | 내용 |
|---|---|
| 기준 버전 | Kyverno v1.19.2 (chart 3.9.2) |
| 회차 번호 | 2026-11-28 개편, 00부터 시작 |

| 회차 | v2026.11.27 번호 | 주제 | 폴더 |
|---|---|---|---|
| 00 | 01 | kind 실습 환경 · 시험 안내 | `KCA/KCA_00/` |
| 01 | 02 | Policy · Rule · YAML | `KCA/KCA_01/` |
| 02 | 03 | Admission Enforce · Audit | `KCA/KCA_02/` |
| 03 | - | Admission 흐름 | `KCA/KCA_03/` |
| 04 | - | Kyverno 컨트롤러 | `KCA/KCA_04/` |
| 05 | - | OCI Images | `KCA/KCA_05/` |
| 06 | - | Helm · CRD | `KCA/KCA_06/` |
| 07 | - | Flags · RBAC | `KCA/KCA_07/` |
| 08 | - | High Availability | `KCA/KCA_08/` |
| 09 | - | Upgrade | `KCA/KCA_09/` |
| 10 | 10 | Policy · ClusterPolicy | `KCA/KCA_10/` |
| 11 | 11 | match · exclude | `KCA/KCA_11/` |
| 12 | - | Background Scan | `KCA/KCA_12/` |
| 13 | - | Policy Settings | `KCA/KCA_13/` |
| 14 | - | Policy Reports | `KCA/KCA_14/` |
| 15 | - | pattern · anyPattern · deny | `KCA/KCA_15/` |
| 16 | - | Wildcards · Anchors | `KCA/KCA_16/` |
| 17 | - | Mutate · JSON Patch | `KCA/KCA_17/` |
| 18 | - | Generate | `KCA/KCA_18/` |
| 19 | - | verifyImages | `KCA/KCA_19/` |
| 20 | - | Preconditions · request | `KCA/KCA_20/` |
| 21 | - | context · API Call | `KCA/KCA_21/` |
| 22 | - | JMESPath · foreach | `KCA/KCA_22/` |
| 23 | 23 | Autogen | `KCA/KCA_23/` |
| 24 | - | Cleanup | `KCA/KCA_24/` |
| 25 | - | validate.cel | `KCA/KCA_25/` |
| 26 | - | CLI 설치 · apply | `KCA/KCA_26/` |
| 27 | - | CLI test | `KCA/KCA_27/` |
| 28 | - | CLI jp | `KCA/KCA_28/` |
| 29 | - | PolicyException | `KCA/KCA_29/` |
| 30 | - | Metrics | `KCA/KCA_30/` |
