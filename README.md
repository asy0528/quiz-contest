<!-- 2026-12-10 12:46 KST -->

# 공정한 온라인 퀴즈 대회

출제자가 대회를 열어 4지선다 문항을 넣고, 응시자가 정해진 시간에 풀어 순위를 겨루는 웹 앱이다.

## 앱 주소

- 배포 주소: https://quiz-contest-psi.vercel.app
- 화면 아래의 `build-sha`가 배포된 커밋 번호(앞 7자리)다.

## 쓰는 법

로그인은 `/login`에서 깃허브 로그인이나 이메일과 비밀번호로 한다. 깃허브로 처음 로그인하면 `/onboarding`에서 역할(출제자 또는 응시자)과 표시 이름을 한 번만 정한다.

**출제자**
1. 첫 화면의 「대회 열기」에서 대회 이름, 시작 시각, 종료 시각(한국 시각, 길이 6분~24시간)을 넣고 저장한다.
2. 대회 화면에서 자료를 붙여 넣어 「자료 저장」을 누른 뒤, 「AI 초안 만들기」나 양식으로 문항 초안을 만들고, 시작 시각 전에 5~20개를 「승인」한다.
3. 시작 뒤에는 대회 화면에서 응시 목록(응시마다 화면 이탈 횟수)과 순위표를 본다.

**응시자**
1. 첫 화면에서 진행 중인 대회를 골라 「응시 시작」을 누른다.
2. 한 화면에 나온 문항에 모두 답하고 5분 안에 「답안 제출」을 누른다(5분이 지나면 「지각」, 0점).
3. 대회 화면에서 내 점수와 순위표를 보고, 종료 시각 5분 뒤부터는 내 답안과 정답을 함께 본다.

**외부인(로그인하지 않음)**
1. 첫 화면에서 대회를 골라 대회 화면의 순위표를 본다.

## 접근 제한 방식: 2가지 방식을 함께 씀

강의 7장 방식과 강의 8장 방식을 함께 쓴다.

- **강의 7장 방식(서버 코드):** Next.js 서버 코드가 로그인한 사용자를 확인하고, 그 사용자에게 허용된 데이터만 골라 화면으로 보낸다. 금지된 동작은 화면에 「막힘」으로 알린다.
- **강의 8장 방식(Supabase 로그인과 RLS):** `qz_`로 시작하는 표 7개 모두 RLS를 켰다. 정책은 모두 읽기(select)용이고, 표의 쓰기 권한(insert, update, delete)은 `anon`과 `authenticated`에서 회수했다. 값을 바꾸는 일은 DB 함수(`security definer`)로만 하며, 함수가 `auth.uid()`로 사용자를 정하고 규칙을 검사한다. 시작 뒤 수정 금지, 제출 뒤 수정 금지 같은 불변 조건은 트리거가 지킨다.
- 서버 코드도 비밀(secret) 키가 아니라 공개(publishable) 키와 그 사용자의 로그인 토큰으로 DB에 요청한다. 그래서 서버를 거친 요청에도 RLS와 표 권한이 걸리고, 브라우저 콘솔에서 공개 키로 DB에 직접 보낸 요청도 같은 곳에서 막힌다.
- 오픈라우터 키는 서버 환경 변수에만 둔다. 이 앱은 Supabase 비밀 키와 DB 비밀번호를 쓰지 않는다.

자세한 설계는 `docs/DESIGN.md` 1.2절, 3장, 5장에 있다.

## DB 구조(공고 2.7.3항에서 바꾼 것)

공고 2.7.3항의 표와 열은 이름 그대로 두었고, 옮기거나 지운 열은 없다(`qz_profiles.role`도 그대로). 아래 표와 열을 더했다. 전체 정의(표, 제약, 정책, 함수, 트리거, 권한)는 `db/schema.sql`에 있다.

**더한 표**

| 표 | 열 | 쓰임 |
|---|---|---|
| `qz_contest_sources` | `contest_id`(기본 키, `qz_contests.id` 참조), `source_text`, `updated_at` | 대회의 자료. 외부인도 읽는 `qz_contests`와 떼어, 출제자만 함수 `qz_get_source`로 읽는다. |
| `qz_attempt_items` | `attempt_id`, `question_id`, `position`, `choice_order` | 응시마다 섞은 문항 순서(`position`)와 선택지 순서(`choice_order`, 1~4를 한 번씩). 이어 풀 때 같은 순서를 보여 준다. |

**기존 표에 더한 열**

| 표 | 더한 열 | 쓰임 |
|---|---|---|
| `qz_profiles` | `created_at` | 만든 시각 |
| `qz_contests` | `created_at` | 만든 시각 |
| `qz_questions` | `criterion`, `evidence`, `evidence_source` | 판단 기준, 근거 문장, 근거의 출처(공고 2.5절) |
| `qz_questions` | `origin` | 문항을 만든 방법(`manual` 또는 `ai`) |
| `qz_questions` | `created_at`, `updated_at` | 만든 시각, 고친 시각 |
| `qz_attempts` | `leave_count` | 응시 화면을 벗어난 횟수 |
| `qz_attempts` | `is_late` | 제한 시간(5분)을 넘겨 제출했는지(`submitted_at - started_at`에서 계산하는 생성 열) |
| `qz_responses` | `updated_at` | 답을 고친 시각 |

- `qz_responses`의 (`attempt_id`, `question_id`)는 `qz_attempt_items`를 참조한다. 그래서 그 응시에 나온 문항에만 답을 저장할 수 있다.
- `qz_questions.choices`는 `text[]`(4개), `correct_choice`와 `qz_responses.choice`는 섞기 전 순서의 번호 1~4다.

### 마이그레이션 파일 이름의 번호와 DB 이력 번호가 다른 까닭

`supabase/migrations/`의 파일 이름 번호(`20261205185801`~`20261205185804`)는 파일을 만들 때 한국 시각(12/5 18:58)으로 붙인 것이다. Supabase DB의 마이그레이션 이력 번호(`20261205100404`, `20261205100415`, `20261205100439`, `20261205100904`)는 이 파일들을 Supabase MCP로 적용할 때 붙은 번호로, 적용한 UTC 시각(한국 시각 19:04~19:09)이다(2단계 세션 기록 참고). 이름(`tables`, `grants_rls`, `triggers`, `functions`)과 순서는 같다. 파일 이름은 바꾸지 않았다. 마감 때의 DB 정의는 `db/schema.sql`을 기준으로 본다.

## 문서

모두 공고 3.3절 2번의 기본 경로에 있다.

- PRD: `docs/PRD.md`
- 설계: `docs/DESIGN.md`
- 구현 계획: `docs/PLAN.md`
- 시험 계획: `docs/TEST-PLAN.md`
- 시험 결과: `docs/test-results/`
- 커스텀 명령어: `.claude/commands/`, `.claude/skills/`
- 서브에이전트: `.claude/agents/`
- 작업 지침: `CLAUDE.md`
