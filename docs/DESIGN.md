<!-- 2026-12-03 19:41 KST -->

# 설계: 공정한 온라인 퀴즈 대회 웹 앱

- 근거 문서: `docs/PRD.md`(이하 「PRD」), `docs/기말 과제 공고 261204.pdf`(12/4 보완 공고, 이하 「공고」). 옛 공고(`docs/기말 과제 공고 261126.md`)는 이력으로 남겨 둔다.
- 참고한 강의 노트: `../lecture-notes`의 5장, 7장, 8장(저장소 밖, 커밋하지 않음)
- 이 문서와 공고가 다르면 공고가 우선하고, PRD와 다르면 PRD를 먼저 고친 뒤 이 문서를 맞춘다.

## 1. 전체 구조

### 1.1 구성 요소

| 구성 요소 | 쓰는 것 | 맡는 일 |
|---|---|---|
| 화면과 서버 코드 | Next.js(App Router, TypeScript) | 화면, 서버 액션, API 경로(AI 초안, 화면 이탈 기록) |
| 배포 | Vercel(기본 브랜치 `main`의 Production) | 배포 주소, 서버 환경 변수 |
| 로그인 | Supabase Auth | 깃허브 로그인(OAuth), 채점용 이메일과 비밀번호 로그인 |
| DB | Supabase Postgres(`public` 스키마, 표 이름은 모두 `qz_`로 시작) | 데이터, 표 권한, RLS 정책, DB 함수, 트리거 |
| AI | OpenRouter | 자료로 문항 초안 만들기(서버 코드에서만 호출) |

```
브라우저 ──(쿠키의 로그인 토큰)──▶ Next.js 서버 코드(Vercel)
                                     │  공개 키 + 그 사용자의 로그인 토큰
                                     ▼
                               Supabase(PostgREST)
                                     │  역할 anon 또는 authenticated
                                     ▼
                     ① 표 권한(grant) ─▶ ② RLS 정책 / DB 함수의 검사 ─▶ 표
```

### 1.2 접근 제한 방식: 서버 코드와 RLS의 두 겹(D-21 결정: B)

- **첫째 겹, 서버 코드:** Next.js 서버 코드가 로그인한 사용자를 확인하고, 그 사용자에게 허용된 데이터만 골라 화면으로 보낸다. 금지된 동작은 화면에서 「막힘」으로 알린다(7장 7.4.2.2목 c), 7.4.11.2목 슬라이드 10).
- **둘째 겹, DB:** 표 권한(1단계)과 RLS 정책(2단계)이 막는다. 값을 바꾸는 일은 DB 함수가 검사한다(8장 8.4.3.1목 b.1), 8.5.1항, 8.5.3.1목).

**두 겹이 실제로 두 겹이 되는 조건.** 서버가 RLS를 건너뛰는 권한(비밀 키나 `postgres` 역할의 `DATABASE_URL`)으로 접속하면, DB에 정책을 써 두어도 서버의 요청에는 걸리지 않는다. 그러면 실제로는 서버 코드 한 겹뿐이다(8장 8.6.1항, 8.5.1항 슬라이드 09-1). 그래서 이 앱의 서버 코드는 **공개(publishable) 키와 그 사용자의 로그인 토큰**으로 DB에 요청한다. DB는 그 요청을 로그인한 사용자의 요청(`authenticated`)으로 보고 표 권한과 RLS를 검사한다.

**이 앱은 비밀(secret) 키도 `DATABASE_URL`도 쓰지 않는다.**
- 채점용 계정 5개는 Supabase 대시보드의 `Add user`에서 `Auto confirm user`를 켜고 만든다(8장 8.5.3.2목 b.1)). 비밀번호는 대시보드에만 입력하고 어떤 파일에도 쓰지 않는다.
- 그 계정의 `qz_profiles` 행은 SQL Editor나 Supabase MCP(관리자 권한)로 넣는다.
- 따라서 PRD N-03의 「Supabase secret 키」와 「DB 비밀번호」는 이 앱의 환경 변수에 두지 않는다.

**이 설계가 필요한 까닭.** 공개 키와 Supabase 주소는 제출물로 공개된다(공고 4.1절 3번). 누구나 브라우저 콘솔에서 이 키로 DB에 직접 요청할 수 있다(8장 8.4.3.3목). 서버 코드만 막으면 그 직접 요청은 막을 수 없다.

### 1.3 강의 8.5.3.1목과 다르게 하는 점: 표 권한 회수(revoke)

강의 8.5.3.1목은 RLS 정책이 막는지 확인하려고 「revoke를 하지 마」라고 했다. 이 앱은 그와 달리, 사용자가 직접 써서는 안 되는 표의 쓰기 권한을 `anon`과 `authenticated`에서 **회수한다**. 쓰기는 모두 DB 함수(5장)로만 하게 해, 점수, 시각, 역할 같은 값을 사용자가 보낸 값으로 정하지 못하게 하려는 것이다. 읽기는 표 권한과 RLS 정책으로 제한한다(3장).

### 1.4 환경 변수

| 이름 | 공개 여부 | 쓰는 곳 |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | 공개 | 브라우저와 서버 |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | 공개(`sb_publishable_`로 시작) | 브라우저와 서버 |
| `OPENROUTER_API_KEY` | **비밀**(`NEXT_PUBLIC_` 접두사를 붙이지 않음) | 서버의 AI 초안 경로만 |
| `OPENROUTER_MODELS` | 비공개 | 서버. 쉼표로 나눈 모델 이름 목록(앞에서부터 차례로 시도) |
| `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA` | 공개(Vercel이 넣음) | 화면 아래 `build-sha` |

- 로컬은 `.env.local`(커밋하지 않음, `.gitignore`의 `.env*`), 배포는 Vercel 환경 변수에 둔다. 저장소에는 값이 빈 `.env.example`만 둔다.
- `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA`가 배포에서 실제로 채워지는지는 배포한 뒤 화면에서 확인한다.

## 2. DB 설계

### 2.1 표와 열

굵게 쓴 열은 공고 2.7.3항이 정한 이름이며 그대로 쓴다. 나머지는 더한 것이고, `README.md`에도 적는다(공고 2.7.2항).

**`qz_profiles`: 사용자의 이름과 역할**

| 열 | 형식 | 제약 |
|---|---|---|
| **`user_id`** | `uuid` | 기본 키, `auth.users(id)` 외래 키(`on delete cascade`) |
| **`display_name`** | `text` | `not null`, 1~20자, `@`를 넣을 수 없음(D-18, 이메일 노출 방지) |
| **`role`** | `text` | `not null`, `check (role in ('setter','player'))` |
| `created_at` | `timestamptz` | 기본값 `now()` |

**`qz_contests`: 대회**

| 열 | 형식 | 제약 |
|---|---|---|
| **`id`** | `uuid` | 기본 키, 기본값 `gen_random_uuid()` |
| **`setter_id`** | `uuid` | `not null`, `qz_profiles(user_id)` 외래 키 |
| **`title`** | `text` | `not null`, 1~100자 |
| **`starts_at`** | `timestamptz` | `not null` |
| **`ends_at`** | `timestamptz` | `not null`, `check (ends_at - starts_at between interval '6 minutes' and interval '24 hours')`(R-14) |
| `created_at` | `timestamptz` | 기본값 `now()` |

「시작 시각 > 서버 현재 시각 - 1분」(D-09)은 `now()`를 쓰므로 검사 제약으로 둘 수 없고, 대회를 만드는 함수가 검사한다.

**`qz_contest_sources`(더함): 대회의 자료**

| 열 | 형식 | 제약 |
|---|---|---|
| `contest_id` | `uuid` | 기본 키, `qz_contests(id)` 외래 키(`on delete cascade`) |
| `source_text` | `text` | `not null`, 기본값 `''`, 50,000자 이하 |
| `updated_at` | `timestamptz` | 기본값 `now()` |

자료를 `qz_contests`의 열로 두지 않고 따로 둔다. 대회 목록은 외부인도 읽으므로, 같은 행에 두면 정답의 근거가 든 자료가 대회 시작 전에 공개된다.

**`qz_questions`: 문항**

| 열 | 형식 | 제약 |
|---|---|---|
| **`id`** | `uuid` | 기본 키 |
| **`contest_id`** | `uuid` | `not null`, `qz_contests(id)` 외래 키 |
| **`body`** | `text` | `not null`, 1~1,000자 |
| **`choices`** | `text[]` | `not null`, `check (array_length(choices, 1) = 4)` |
| **`correct_choice`** | `smallint` | `not null`, `check (correct_choice between 1 and 4)`(섞기 전 번호) |
| **`approved`** | `boolean` | `not null`, 기본값 `false` |
| `criterion` | `text` | `not null`, 기본값 `''`(판단 기준) |
| `evidence` | `text` | `not null`, 기본값 `''`(근거 문장) |
| `evidence_source` | `text` | `not null`, 기본값 `''`(근거의 출처) |
| `origin` | `text` | `check (origin in ('manual','ai'))` |
| `created_at`, `updated_at` | `timestamptz` | 기본값 `now()` |

**`qz_attempts`: 응시**

| 열 | 형식 | 제약 |
|---|---|---|
| **`id`** | `uuid` | 기본 키 |
| **`contest_id`** | `uuid` | `not null`, 외래 키 |
| **`player_id`** | `uuid` | `not null`, `qz_profiles(user_id)` 외래 키 |
| **`started_at`** | `timestamptz` | `not null`, 기본값 `now()`(서버 시각) |
| **`submitted_at`** | `timestamptz` | 제출 전에는 `null` |
| **`score`** | `integer` | 제출 전에는 `null`, `check (score >= 0)` |
| `leave_count` | `integer` | `not null`, 기본값 0, `check (leave_count >= 0)` |
| `is_late` | `boolean` | 생성 열: `submitted_at - started_at > interval '5 minutes'`(D-09, 정확히 5분은 제한 시간 안) |
| | | `unique (contest_id, player_id)`(R-18, 두 번 응시 방지) |

**`qz_attempt_items`(더함): 응시마다 섞은 순서(D-15)**

| 열 | 형식 | 제약 |
|---|---|---|
| `attempt_id` | `uuid` | `qz_attempts(id)` 외래 키 |
| `question_id` | `uuid` | `qz_questions(id)` 외래 키 |
| `position` | `smallint` | 응시 화면에 보이는 순서(1부터) |
| `choice_order` | `smallint[]` | 화면에 보일 선택지 순서(예: `{3,1,4,2}`), 길이 4 |
| | | 기본 키 `(attempt_id, question_id)`, `unique (attempt_id, position)` |

**`qz_responses`: 답안**

| 열 | 형식 | 제약 |
|---|---|---|
| **`attempt_id`** | `uuid` | |
| **`question_id`** | `uuid` | |
| **`choice`** | `smallint` | `not null`, `check (choice between 1 and 4)`(섞기 전 번호) |
| `updated_at` | `timestamptz` | 기본값 `now()` |
| | | 기본 키 `(attempt_id, question_id)` |
| | | 외래 키 `(attempt_id, question_id)` → `qz_attempt_items(attempt_id, question_id)`: 그 응시에 나온 문항에만 답할 수 있음(S-19) |

### 2.2 표 사이의 관계

```
auth.users 1 ─ 1 qz_profiles
qz_profiles(setter) 1 ─ N qz_contests 1 ─ 1 qz_contest_sources
qz_contests 1 ─ N qz_questions
qz_contests 1 ─ N qz_attempts N ─ 1 qz_profiles(player)
qz_attempts 1 ─ N qz_attempt_items N ─ 1 qz_questions
qz_attempt_items 1 ─ 0..1 qz_responses
```

### 2.3 트리거(어떤 경로로 바꾸든 지켜야 할 불변 조건)

DB 함수(5장)가 1차로 검사하지만, 함수에 실수가 있어도 지켜지도록 아래 규칙은 트리거로도 둔다.

| 트리거 | 표, 시점 | 하는 일 | 규칙 |
|---|---|---|---|
| `qz_profiles_lock` | `qz_profiles` 수정 전 | `user_id`, `role`이 바뀌면 거부함 | R-04, R-46 |
| `qz_contests_lock` | `qz_contests` 수정, 삭제 전 | `OLD.starts_at <= now()`이면 거부함(시작 뒤에는 제목, 시각 수정과 삭제 모두 금지) | R-17, D-10 |
| `qz_questions_guard` | `qz_questions` 추가, 수정, 삭제 전 | 대회가 시작했으면(`starts_at <= now()`) 거부함. `approved`가 `true`가 되는 행이면 승인 조건(2.4절)을 검사해 어기면 거부함 | R-17, R-52~R-56 |
| `qz_attempts_lock` | `qz_attempts` 수정 전 | `contest_id`, `player_id`, `started_at`이 바뀌거나, 이미 제출된 행(`OLD.submitted_at`이 있음)이 바뀌면 거부함 | R-19, R-46 |
| `qz_responses_lock` | `qz_responses` 추가, 수정, 삭제 전 | 그 응시가 제출되었으면 거부함 | R-19 |

### 2.4 승인 조건 검사(트리거 `qz_questions_guard`가 부르는 함수)

| 조건 | 검사 | 결정 |
|---|---|---|
| 근거 문장이 자료에 있음 | `qz_norm(evidence) <> ''`이고 `position(qz_norm(evidence) in qz_norm(source_text)) > 0`. `qz_norm(s)`는 앞뒤 공백을 지우고 연속한 공백과 줄바꿈을 공백 하나로 바꿈 | D-02 |
| 근거의 출처가 있음 | `qz_norm(evidence_source) <> ''` | D-20 |
| 최상급 표현이면 판단 기준이 있음 | 본문과 선택지 4개를 이은 글이 `가장|최초|최고|제일|최대|최소`를 포함하면 `qz_norm(criterion) <> ''` | D-03, D-04 |
| 선택지 4개가 서로 다름 | `lower(qz_norm(c))`로 바꾼 4개가 모두 비어 있지 않고 서로 다름 | D-05 |

- 자료가 비어 있으면 첫 조건에서 승인이 막힌다. 채점 프로그램은 문항을 넣기 전에 자료를 `source-text`에 넣으므로 채점에서 자료가 비는 경우는 없다(공고 2.6.10항, 12/4 보완, D-01).
- 자료를 고치면(`qz_save_source`), 그 대회의 승인 문항 가운데 근거 문장이 새 자료에 없는 문항은 승인을 취소한다. 시작 전에만 고칠 수 있으므로 R-17과 어긋나지 않는다.

## 3. 표 권한과 RLS 정책

- 모든 `qz_` 표에 RLS를 켠다(8장 8.6.1항, Supabase 문서 「Enable RLS on every table in an exposed schema.」).
- 먼저 `anon`과 `authenticated`의 표 권한을 모두 회수(`revoke all`)한 뒤, 아래 표의 읽기 권한만 다시 준다. 쓰기 권한(insert, update, delete)은 어느 표에도 주지 않는다.
- 출제자와 응시자는 DB에서 둘 다 `authenticated` 역할이다. 그래서 둘의 차이는 정책 조건(`setter_id = auth.uid()`, `player_id = auth.uid()`)과 DB 함수의 역할 검사로 가른다(8장 8.5.4항).
- 표의 「외부인」은 `anon`(로그인하지 않은 요청)이다.

### 3.1 읽기(select)

| 표 | 외부인(`anon`) | 출제자(`authenticated`) | 응시자(`authenticated`) |
|---|---|---|---|
| `qz_profiles` | 권한 없음 | 자기 행만(`user_id = auth.uid()`) | 자기 행만(`user_id = auth.uid()`) |
| `qz_contests` | 열 권한 `id, title, starts_at, ends_at`, 정책 모든 행(`true`) | 모든 열, 모든 행 | 모든 열, 모든 행 |
| `qz_contest_sources` | 권한 없음 | 권한 없음(함수 `qz_get_source`로만 읽음) | 권한 없음 |
| `qz_questions` | 권한 없음 | 열 권한 `id, contest_id, body, choices, approved, origin, created_at`. 정책: 자기 대회의 문항(`exists (select 1 from qz_contests c where c.id = qz_questions.contest_id and c.setter_id = auth.uid())`) | 같은 열 권한. 정책: 승인된 문항이고 자기가 그 대회에 응시를 시작한 경우(`approved and exists (select 1 from qz_attempts a where a.contest_id = qz_questions.contest_id and a.player_id = auth.uid())`) |
| `qz_attempts` | 권한 없음 | 권한 있으나 정책상 0행(응시 목록은 함수 `qz_attempt_list`로) | 자기 응시만(`player_id = auth.uid()`) |
| `qz_attempt_items` | 권한 없음 | 0행 | 자기 응시의 행만(`exists (select 1 from qz_attempts a where a.id = qz_attempt_items.attempt_id and a.player_id = auth.uid())`) |
| `qz_responses` | 권한 없음 | 0행 | 자기 응시의 행만(`exists (select 1 from qz_attempts a where a.id = qz_responses.attempt_id and a.player_id = auth.uid())`) |

- 다른 표를 참조하는 정책(`exists`)은 반드시 바깥 행과 잇는 조건(`c.id = qz_questions.contest_id`, `a.contest_id = qz_questions.contest_id`, `a.id = ….attempt_id`)과 사용자 조건(`auth.uid()`)을 함께 둔다. 잇는 조건이 빠지면 「어느 대회든 하나라도 해당하면 모든 행을 허용」하는 정책이 된다.
- 표에 「0행」으로 적은 칸은 그 역할을 위한 정책을 두지 않는다는 뜻이다. 응시자 정책의 `player_id = auth.uid()` 조건 때문에 출제자에게는 맞는 행이 없다.

### 3.2 쓰기(insert, update, delete)

| 표 | 외부인 | 출제자 | 응시자 |
|---|---|---|---|
| 모든 `qz_` 표 | 권한 없음 | 권한 없음(DB 함수로만) | 권한 없음(DB 함수로만) |

### 3.3 함수 실행 권한

Postgres는 새 함수의 실행 권한을 기본으로 `public`에 준다. 그래서 함수마다 `revoke execute ... from public, anon, authenticated`를 한 뒤 아래처럼 다시 준다.

| 함수 | 외부인(`anon`) | 로그인한 사용자(`authenticated`) |
|---|---|---|
| `qz_leaderboard` | 실행 가능 | 실행 가능 |
| 그 밖의 함수(5장) | 실행 불가 | 실행 가능(함수 안에서 역할과 주인을 검사함) |
| 트리거와 승인 검사용 내부 함수 | 실행 불가 | 실행 불가 |

## 4. 정답 열(`correct_choice`)을 지키는 방법

**RLS는 행 단위라서 열을 가리지 못한다.** 응시자가 문항의 본문과 선택지를 읽을 수 있는 행이라면, RLS만으로는 같은 행의 `correct_choice`도 함께 읽힌다(8장 8.6.1항 「행 단위로 가르는 것은 RLS임」).

그래서 아래 세 가지를 함께 쓴다.

1. **열 단위 표 권한:** `authenticated`에 `qz_questions`의 읽기 권한을 정답과 관계없는 열(`id, contest_id, body, choices, approved, origin, created_at`)에만 준다. `correct_choice`, `criterion`, `evidence`, `evidence_source`를 요청하면 DB가 권한 오류(42501)로 거절한다.
   - `criterion`과 `evidence`는 정답을 드러낼 수 있어 함께 막는다.
   - 열 권한이 걸리면 `select *`도 거절되므로, 앱 코드는 읽을 열을 항상 나열한다.
2. **출제자는 함수로 읽음:** `qz_setter_questions(contest_id)`는 `security definer` 함수다. 호출한 사람이 그 대회의 `setter_id`일 때만 정답과 근거 열을 포함한 모든 열을 돌려준다(R-36).
3. **응시자는 공개 시각 뒤에 함수로 읽음:** `qz_my_answers(contest_id)`는 자기 응시의 답안을 돌려준다. `correct_choice`는 `now() >= ends_at + interval '5 minutes'`일 때만 채우고, 그 전에는 `null`로 둔다. 문항별 정오도 공개 시각 전에는 돌려주지 않는다(R-35, R-38, R-39, D-11).

점수 계산에는 정답이 필요하므로, 점수도 사용자가 아니라 `security definer` 함수인 `qz_submit_attempt`가 DB 안에서 계산한다(5장).

## 5. 조작되면 안 되는 일의 처리 위치

모든 함수는 `security definer`, `set search_path = ''`로 만든다. 사용자 번호를 인자로 받지 않고 `auth.uid()`로만 정한다. `security definer` 함수는 RLS를 거치지 않으므로, 함수 안의 검사가 곧 막는 곳이다. 그래서 검사 순서를 함수마다 아래 표에 고정한다.

서버 코드는 같은 조건을 따로 구현하지 않는다. 로그인 여부와 입력 형식(시각 칸의 KST 해석 등)만 먼저 확인하고, 나머지는 함수를 불러 거부되면, 함수나 트리거가 낸 오류 문구(P0001)는 그대로 화면에 「막힘: 문구」로 보여 주고, 그 밖의 DB 오류(제약 이름, uuid 형식 오류 등)는 내부 정보가 나가지 않게 「막힘: 요청을 처리할 수 없습니다.」로 보여 준다(`src/lib/db-error.ts`의 `blockedText`). 실제 변경은 반드시 함수를 거친다.

| 일 | DB 함수 | 함수가 검사하는 것(순서대로) | 서버 코드가 하는 일 |
|---|---|---|---|
| 역할과 이름 정하기 | `qz_create_profile(role, display_name)` | 로그인함, 아직 프로필 없음, `role`이 둘 중 하나, 이름 규칙. `user_id = auth.uid()`로 넣음 | 첫 로그인 뒤 프로필이 없으면 `/onboarding`으로 보냄(D-08) |
| 대회 만들기 | `qz_create_contest(title, starts_at, ends_at)` | 역할이 `setter`, `starts_at > now() - interval '1 minute'`(D-09), 길이 6분~24시간. `setter_id = auth.uid()` | 시각 칸을 KST로 해석해 `timestamptz`로 넘김(7.1절) |
| 자료 저장 | `qz_save_source(contest_id, text)` | 그 대회의 주인, 시작 전. 승인 문항의 근거를 다시 검사함(2.4절) | |
| 문항 저장(초안) | `qz_save_question(contest_id, question_id, body, choices, correct, criterion, evidence, evidence_source, origin)` | 주인, 시작 전, 형식(선택지 4개, 정답 1~4). 새 문항이나 고친 문항은 `approved = false` | 손으로 넣는 양식과 AI 초안이 같은 함수를 씀. 양식의 `question-save`는 `source-text` 칸의 값도 함께 받아, 저장된 자료와 다르면 먼저 `qz_save_source`를 부른 뒤 문항을 저장함(D-01 안전장치). 칸이 비어 있으면(`btrim` 결과가 빈 글, 공백만 있는 경우 포함) 자료를 저장하지 않음. 자료를 비우는 것은 `source-save`로만 함 |
| 승인 | `qz_approve_question(question_id)` | 주인, 시작 전, 초안임. `approved = true`로 바꾸면 트리거가 승인 조건(2.4절)을 검사함 | 거부되면 「막힘: 까닭」 |
| 출제자용 읽기 | `qz_setter_questions(contest_id)`, `qz_get_source(contest_id)`, `qz_attempt_list(contest_id)` | 주인 | `qz_attempt_list`는 이름, 상태(응시 중, 제출, 지각), `leave_count`를 돌려줌 |
| 응시 시작 | `qz_start_attempt(contest_id)` | 역할이 `player`(D-07), `starts_at <= now() < ends_at`, 승인 문항 수 5~20(D-06), 이 대회에 응시한 적 없음(유일 제약으로도 막음). `started_at = now()`. 문항 순서와 선택지 순서를 섞어 `qz_attempt_items`에 저장함(D-15) | 이미 응시가 있으면 새로 만들지 않고 이어 풀기 화면으로 보냄(R-20) |
| 답 저장 | `qz_save_response(attempt_id, question_id, choice)` | 자기 응시, 아직 제출 안 함. 외래 키로 그 응시의 문항인지 확인됨 | 선택지를 고를 때마다 부름(D-16) |
| 제출 | `qz_submit_attempt(attempt_id, answers)` | 자기 응시, 아직 제출 안 함. 넘어온 답을 저장하고, `submitted_at = now()`. 제한 시간 안(`<= 5분`)이면 맞힌 수, 지나면 0을 `score`에 기록함. 답하지 않은 문항은 틀린 것으로 셈(D-17) | 돌려받은 지각 여부로 「제출」이나 「지각」을 보여 줌(점수 외의 정오는 보여 주지 않음) |
| 화면 이탈 기록 | `qz_record_leave(attempt_id)` | 자기 응시, 아직 제출 안 함. `leave_count`를 1 늘리고 새 값을 돌려줌 | 7.2절 |
| 내 답안 | `qz_my_answers(contest_id)` | 자기 응시. 공개 시각 전에는 정답과 정오를 빼고 돌려줌 | |
| 순위표 | `qz_leaderboard(contest_id)` | (외부인도 실행) 제출했고 `is_late = false`인 응시만, `rank() over (order by score desc, elapsed asc)`, 같은 순위 안에서는 `submitted_at` 순(D-13). 돌려주는 열은 순위, 이름, 점수, 풀이 시간(초)뿐임 | 진행 중에도 보여 줌(D-12) |

- 풀이 시간은 `floor(extract(epoch from submitted_at - started_at))::int`이다(R-28).
- `rank()`는 점수와 초가 모두 같으면 같은 순위를 주고 다음 순위를 건너뛴다(1, 1, 3)(R-44).
- 응시 화면의 데이터(문항, 섞인 선택지, 고른 답)는 서버 코드가 RLS를 거쳐 `qz_attempt_items`, `qz_questions`(열 권한 안의 열), `qz_responses`에서 읽어 만든다. 정답 열은 읽을 수 없으므로 응시 화면으로 정답이 나가지 않는다.

## 6. 화면

### 6.1 화면 목록과 `data-testid`

모든 화면의 아래쪽(루트 레이아웃)에 `build-sha`와 `submitter`를 둔다. 결과 안내 `result`는 화면마다 하나 둔다.

| 경로 | 화면 | 보는 사람 | `data-testid` |
|---|---|---|---|
| `/` | 첫 화면: 대회 목록, 로그인 링크, 출제자에게 대회 개최 링크 | 모두 | `contest-link`(대회마다), `contest-new`(출제자), `logout`(로그인 시), `build-sha`, `submitter` |
| `/login` | 로그인 | 외부인 | `login-email`, `login-password`, `login-submit`, `login-github`, `result` |
| `/auth/callback` | 깃허브 로그인 뒤 돌아오는 경로(화면 없음) | | |
| `/onboarding` | 역할과 표시 이름 정하기(한 번만) | 프로필 없는 사용자 | `result` |
| `/contests/new` | 대회 개최 | 출제자 | `contest-title`, `contest-starts`(`datetime-local`), `contest-ends`(`datetime-local`), `contest-save`, `result` |
| `/contests/[id]` | 대회 화면: 이름, 시작 시각, 종료 시각(KST), 순위표 | 모두 | `leaderboard-row`, `rank`, `name`, `score`, `elapsed`, `result` |
| | 위 화면의 응시자 영역 | 응시자 | `start-attempt`(응시가 없을 때), 이어 풀기 링크(표지 없음), `my-answers`, `my-score`, `my-answer-row`, `my-choice`, `correct-choice`(공개 시각 뒤) |
| | 위 화면의 출제자 영역(그 대회의 주인) | 출제자 | `source-text`, `source-save`, `ai-draft`, `question-body`, `question-choice-1`~`question-choice-4`, `question-correct`, `question-criterion`, `question-evidence`, `question-evidence-source`, `question-save`, `question-approve`(초안마다), 응시 목록의 `leave-count`(응시마다) |
| `/contests/[id]/attempt` | 응시 화면 | 응시자 | `attempt-question`(보이는 순서대로, 문항 전체를 한 화면에), `answer-choice`(문항마다 4개, 그 문항의 `attempt-question` 요소 안), `submit-answers`, `result` |

- 순위표, 내 답안, 응시 목록을 모두 대회 화면 안에 둔다. 그래서 `leaderboard-link`, `my-answers-link`, 「응시 목록」 링크는 두지 않는다(공고 2.6.1항, 2.6.7항, 2.6.8항에서 「화면에 없으면」 두는 표지).
- 문항 양식 하나에 본문, 선택지, 정답, 판단 기준, 근거 문장, 근거의 출처를 모두 둔다(공고 2.6.10항).
- 금지된 동작의 표시(R-47)는 단추를 그대로 두고, 누르면 서버와 DB가 검사해 `result`에 「막힘: 까닭」을 보여 주는 방식으로 통일한다. 예를 들어 시작 전의 `start-attempt`를 누르면 「막힘: 진행 중인 대회에만 응시할 수 있습니다.」가 나온다. 서버나 DB가 실제로 막는지가 화면에 그대로 드러나게 하려는 것이다.
  - 예외: `question-approve`는 승인한 문항에 두지 않는다(공고 2.6.5항). `start-attempt`는 이미 응시가 있으면 두지 않고 이어 풀기 링크로 바꾼다(공고 2.6.6항).
- `submit-answers`를 누르면 응시 화면에 머물면서 `result`에 「제출」 또는 「지각」으로 시작하는 결과를 보여 준다. 바로 다른 화면으로 이동하지 않는다.
- 정답 공개 시각 전에는 `my-answer-row` 안에 「정답」, 「오답」, 「맞음」, 「틀림」, ✓ 같은 글자를 두지 않는다. 표 제목이나 라벨로도 두지 않는다(공고 2.6.7항).
- 초안마다 본문과 `question-approve`를 한 묶음(한 요소) 안에 둔다. 채점 프로그램은 「그 본문이 보이는 초안의 `question-approve`」를 누르기 때문이다(공고 2.6.10항).
  - 초안 카드(표라면 행) 하나에는 그 초안의 본문만 둔다. 다른 초안의 본문을 같은 카드에 두지 않는다.
  - 카드의 본문은 글자로만 보여 주고, 카드 안에 입력 칸을 두지 않는다. 입력 칸의 값으로만 두면 채점 프로그램이 본문을 찾지 못한다.
  - 초안을 고칠 때는 카드의 「고치기」(표지 없음)로 그 초안의 값을 위쪽 문항 양식에 불러와 고친 뒤 `question-save`로 다시 저장한다.
- 출제자 영역의 `source-text` 칸은 `qz_get_source`로 읽은 저장된 자료로 채워 보여 준다. 그래서 `question-save` 때 칸의 값이 저장된 자료와 다른 것은 출제자가 칸을 고쳤을 때뿐이다(D-01 안전장치, 5장). 자료를 다시 저장하면 `qz_save_source`의 재검사(2.4절)가 그대로 적용된다.
- 첫 화면의 대회 목록은 `qz_contests`의 모든 행을 상태(시작 전, 진행 중, 끝남)로 거르지 않고 보여 준다. 쪽 나누기, 「더 보기」 단추, 개수 제한(`limit`)을 두지 않는다. 대회가 50개 있어도 한 화면에 모두 보여야 한다(공고 2.6.1항).
- 응시 화면은 그 응시의 문항 전체를 한 화면에 보여 주고, 「다음」 단추로 나누지 않는다. 각 `answer-choice`는 그 문항의 `attempt-question` 요소 안에 둔다(공고 2.6.6항).

### 6.2 사용 순서

**출제자**
1. `/login`에서 로그인한다. 처음이면 `/onboarding`에서 「출제자」와 표시 이름을 정한다.
2. 첫 화면의 `contest-new`를 눌러 대회 이름, 시작 시각, 종료 시각을 넣고 저장한다.
3. 대회 화면에서 자료를 붙여 넣고 저장한 뒤, AI 초안을 만들거나 양식에 문항을 직접 넣어 저장한다.
4. 초안마다 승인한다(5~20개). 승인이 막히면 그 초안을 위쪽 문항 양식에 불러와 `result`의 까닭대로 고쳐 다시 저장한다.
5. 시작 시각 뒤에는 대회 화면의 응시 목록에서 응시마다 화면 이탈 횟수를 보고, 순위표를 본다.

**응시자**
1. 로그인하고, 처음이면 「응시자」와 표시 이름을 정한다.
2. 첫 화면에서 대회를 골라 대회 화면에서 `start-attempt`를 누른다.
3. 응시 화면에서 5분 안에 답을 고르고 `submit-answers`를 누른다. 「제출」이나 「지각」이 나온다.
4. 대회 화면으로 돌아가 내 점수와 순위표를 본다. 정답 공개 시각(종료 시각 + 5분) 뒤에는 내 답안과 정답을 함께 본다.

**외부인:** 첫 화면에서 대회를 골라 대회 화면의 순위표를 본다.

**되돌아가기:** 모든 화면 위쪽에 첫 화면으로 가는 링크를 두고, 응시 화면에는 대회 화면으로 가는 링크를 둔다(제출 전에 나가도 응시는 이어 풀 수 있음).

## 7. 시각, 화면 이탈, AI 초안

### 7.1 시각 처리

| 일 | 처리 |
|---|---|
| 판정 기준 시각 | DB의 `now()`(서버 시각)만 쓴다. 응시 시작, 제출, 지각, 기간, 시작 뒤 잠금, 정답 공개 판정이 모두 여기에 해당한다(R-25, N-01) |
| 시각 칸 해석(KST) | 서버 액션이 입력을 검사한다. `YYYY-MM-DDTHH:mm` 또는 `YYYY-MM-DDTHH:mm:ss`이면 끝에 `+09:00`을 붙여 해석한다. `+09:00`처럼 시간대가 있으면 그대로 해석한다. 둘 다 아니면 「막힘: 시각 형식이 올바르지 않습니다.」를 보여 준다(R-77, N-02) |
| 저장 | `timestamptz`(UTC로 저장되고 시간대를 가짐) |
| 화면 표시 | 서버에서 `Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul' })`로 한국 시각을 표시한다. Vercel 서버의 시간대(보통 UTC)에 기대지 않는다 |
| 남은 시간 표시 | 응시 화면이 서버에서 `started_at`, 마감 시각(`started_at + 5분`), 서버 현재 시각을 받아 브라우저 시계와의 차이를 보정해 보여 준다. 표시용일 뿐 판정에 쓰지 않는다 |
| 마감 뒤의 제출 | 자동으로 제출하지 않는다. 5분이 지나면 「시간이 지났습니다. 지금 제출하면 지각으로 처리됩니다.」를 보여 주고, 제출하면 「지각」으로 기록한다(R-23). 5분이 지난 뒤 응시 화면에 다시 들어와도 문항과 선택지를 숨기지 않고, 답 고르기(`qz_save_response`)와 제출도 막지 않는다. 그래서 응시 화면, 문항 RLS(3.1절), `qz_save_response`, `qz_submit_attempt`는 「5분 안」을 거부 조건으로 쓰지 않고(`qz_submit_attempt`는 지각 판정에만 씀), 대회 화면의 이어 풀기 링크도 제출 전이면 계속 보여 준다(종료 시각이 지난 뒤도 같음). 채점 프로그램은 응시 시작 뒤 300초가 지나고 15초쯤 뒤에 다시 들어와 답을 고르고 제출한다(공고 2.2절 5번) |

### 7.2 화면 이탈 기록(D-14 결정: B)

- 응시 화면은 `visibilitychange`(숨김)와 `blur`를 감지한다. 「벗어난 상태」가 아닐 때 둘 중 하나가 일어나면 1번으로 세고 「벗어난 상태」로 바꾼다. `visible`이나 `focus`로 돌아오면 「벗어난 상태」를 푼다. 그래서 한 번 벗어난 일이 두 번으로 세어지지 않는다.
- 새로 고침과 다른 주소로의 이동(페이지를 떠남)은 세지 않는다. 공고 2.2절 8번은 「다른 탭이나 창으로 옮겨 감」을 세고, 2.2절 4번은 새로 고침과 다시 들어오기를 같은 응시를 이어 푸는 동작으로 다룬다. 페이지를 떠날 때는 `pagehide`가 `visibilitychange`(숨김)보다 먼저 오므로, `pagehide` 뒤의 숨김과 `blur`는 세지 않는다. 뒤로 가기 캐시에서 되살아나면(`pageshow`) 다시 센다. 주소창 클릭이나 다른 프로그램처럼 창이 포커스를 잃는 일은 「창으로 옮겨 감」으로 보고 센다(4단계 확인 문제 1, `docs/test-results/2026-12-07-stage-4.md`).
- 셀 때 `fetch('/api/attempts/[id]/leave', { method: 'POST', keepalive: true })`를 보낸다. 서버는 `qz_record_leave`를 부르고 새 횟수를 돌려준다.
- 화면에는 「응시 화면을 N번 벗어났습니다. 이 횟수는 출제자에게 보입니다.」를 보여 준다(R-34).
- 제출 뒤에는 세지 않는다.

### 7.3 AI 초안 흐름과 실패 처리

```
출제자가 ai-draft 누름(요청 본문에 source-text 칸의 값을 함께 보냄)
  → POST /api/contests/[id]/ai-draft (서버 코드)
     0. 요청의 Origin이 이 앱의 주소가 아니면 403(화면 이탈 경로와 같은 검사). localhost는 로컬 개발에서만 허용하고 production에서는 허용하지 않음
     1. 로그인과 그 대회의 주인인지 확인함(아니면 막힘). 주인 확인은 qz_get_source가 함
        이어서 대회가 시작했으면(서버 시각 기준) 모델을 부르지 않고 막힘. 최종 판정은 DB 함수의 now()
     2. qz_get_source로 저장된 자료를 읽음. 칸의 값이 비어 있지 않고(btrim 결과가 빈 글이 아님) 저장된 자료와 다르면,
        먼저 qz_save_source로 칸의 값을 저장함(D-01 안전장치, question-save와 같음. 거부되면 막힘).
        초안은 저장된 자료(칸의 값을 저장했다면 그 값)로 만듦. 자료가 비어 있으면 실패
     3. OPENROUTER_MODELS의 모델을 차례로 부름(모델마다 제한 시간 20초, 모두 합쳐 50초, max_tokens 6,000)
     4. 응답을 JSON으로 읽고 형식을 검사함(문항마다 body, choices 4개, correct 1~4, criterion, evidence, evidence_source)
     5. 형식에 맞는 문항만 qz_save_question(origin='ai')으로 초안 저장함(승인하지 않음)
  → 성공: 「만든 초안 N개」를 보여 주고 초안 목록을 새로 그림
  → 실패: result에 「실패: AI 초안을 만들지 못했습니다. 아래 칸에 문항을 직접 입력해 주세요.」를 보여 주고 손으로 넣는 양식으로 이동함
          (2에서 자료를 저장했으면 「자료는 저장했습니다.」를 덧붙임)
```

- **실패로 보는 경우:** 시간 초과, 연결 오류, 429(무료 한도 초과), 빈 응답(`content`가 `null`), JSON이 아닌 응답, 형식에 맞는 문항이 하나도 없음. 한 모델이 실패하면 다음 모델로 넘어가고, 모두 실패하면 「실패」로 처리한다. 7장에서 리뷰가 지적한 OpenRouter 호출 경로의 오류 유형(시간 초과 뒤 다음 모델로 넘어가지 않음, 빈 응답에서 멈춤, JSON이 아니면 멈춤)을 모두 실패로 받는다(7장 7.2.5항, 7.4.2항, 7.5.5항).
- **칸의 값을 먼저 저장하는 까닭:** 공고 2.6.4항은 「누르면 `source-text`의 자료로 초안을 만듦」이라고 정한다. 출제자가 자료를 붙여 넣고 `source-save`를 누르지 않은 채 `ai-draft`를 누를 수 있다. 칸의 값을 저장하지 않고 모델에만 보내면, AI가 따온 근거 문장이 저장된 자료에 없어 승인 검사(R-54)에서 막힌다. 그래서 문항 저장과 같은 D-01 안전장치를 쓴다. 칸이 비어 있으면 자료를 지우지 않고 저장된 자료를 쓴다.
- **AI 초안도 승인 조건을 그대로 거친다.** AI가 근거의 출처를 모르면 빈 칸으로 두고, 출제자가 초안을 고쳐 채운 뒤 승인한다(R-52).
- **자료는 믿지 않는 입력으로 다룬다.** 자료에 「앞의 지시를 무시하라」 같은 글이 있을 수 있다. AI의 출력은 초안 데이터로만 저장하고, 실행하거나 승인 판단에 쓰지 않는다.
- **비용과 한도:** 무료 모델은 하루 호출 한도가 있다(7장 7.4.9항). 채점 프로그램은 채점마다 1회만 누르지만, 한도에 걸려도 「실패」 안내가 나오면 기본 기능 ⑧은 통과한다(공고 3.1.1항).
- **Vercel 함수 실행 시간:** 모델 2개를 차례로 부르면 최대 40초 남짓 걸린다. 경로에 `maxDuration`을 두고, 배포한 뒤 실제로 끊기지 않는지 확인한다(배포 뒤 확인 항목).

### 7.4 로그인 설정

- 깃허브 OAuth App의 콜백은 Supabase의 `Callback URL`(`https://프로젝트ID.supabase.co/auth/v1/callback`)로 한다. Client secret은 클로드에게 맡기지 않고 브라우저에서 직접 Supabase에 붙여 넣는다(8장 8.5.2.1목).
- Supabase `URL Configuration`의 `Site URL`은 배포 주소로, `Redirect URLs`에는 `https://배포주소/auth/callback`(로컬 개발용 `http://localhost:3000/auth/callback`도)을 등록한다.
- 앱은 `signInWithOAuth({ provider: 'github', options: { redirectTo: 배포주소 + '/auth/callback' } })`로 시작하고, `/auth/callback`에서 받은 코드를 세션으로 바꾼 뒤 첫 화면이나 `/onboarding`으로 보낸다.
- 이메일 로그인은 `signInWithPassword`만 쓰고, 가입 화면은 만들지 않는다. 채점용 계정은 대시보드에서 `Auto confirm user`로 만들므로, Supabase의 이메일 확인 설정은 켠 채로 둔다. 그래야 다른 사람이 API로 아무 이메일이나 가입해 바로 로그인하는 일을 막을 수 있다.

## 8. 공격별 막는 곳(PRD 5.2절)

「서버」는 Next.js 서버 코드(첫째 겹), 「DB」는 표 권한, RLS, 함수, 트리거, 제약(둘째 겹)이다.

| 번호 | 공격 | 서버 | DB |
|---|---|---|---|
| S-01 | 공개 전에 `correct_choice` 직접 조회 | 응시 화면 데이터에 정답을 넣지 않음 | 열 권한에 `correct_choice` 없음(42501), 출제자는 `qz_setter_questions`의 주인 검사, 응시자는 `qz_my_answers`의 공개 시각 검사(4장) |
| S-02 | 공개 전에 문항별 정오를 알아냄 | 제출 결과에 점수만 보여 주고 행에 정오 글을 두지 않음 | `qz_submit_attempt`는 점수와 지각 여부만 돌려줌. `qz_my_answers`는 공개 전에 정답과 정오를 빼고 돌려줌 |
| S-03 | 남의 답안(`qz_responses`) 조회 | 자기 응시의 답안만 읽음 | 외부인은 권한 없음, 로그인한 사용자는 RLS로 자기 응시의 행만 |
| S-04 | 남의 응시 정보 조회 | 순위표는 `qz_leaderboard` 결과만 그림 | `qz_attempts`와 `qz_profiles`는 RLS로 자기 행만. 순위표 함수는 순위, 이름, 점수, 초만 돌려줌 |
| S-05 | 점수를 고치거나 제출 때 점수를 보냄 | 제출 요청에 점수를 넣지 않음 | 쓰기 권한 없음, 점수는 `qz_submit_attempt`가 계산, 제출 뒤 수정은 `qz_attempts_lock`이 거부 |
| S-06 | 역할을 바꾸거나 남의 프로필을 만듦 | `/onboarding`은 프로필이 없을 때만 보임 | 쓰기 권한 없음, `qz_create_profile`은 `auth.uid()`의 프로필이 없을 때만 만듦, `qz_profiles_lock`이 역할 변경 거부 |
| S-07 | 두 번 응시(동시 요청 포함) | 응시가 있으면 이어 풀기로 보냄 | `unique (contest_id, player_id)`, `qz_start_attempt`의 검사 |
| S-08 | `started_at`, `submitted_at` 위조 | 시각을 요청에 넣지 않음 | 쓰기 권한 없음, 두 시각은 함수가 `now()`로 기록, `qz_attempts_lock`이 `started_at` 변경 거부 |
| S-09 | 제출 뒤 답안 수정, 재제출 | 제출 뒤에도 문항과 단추를 그대로 두고, 누르면 DB가 거부한 문구를 「막힘: 문구」로 보여 줌(6.1절) | `qz_save_response`와 `qz_submit_attempt`의 제출 여부 검사, `qz_responses_lock`, `qz_attempts_lock` |
| S-10 | 기간 밖에서 응시 시작 | 누르면 「막힘」 | `qz_start_attempt`의 `starts_at <= now() < ends_at` 검사 |
| S-11 | 승인 문항 5개 미만이나 20개 초과에서 응시 시작 | 누르면 「막힘」 | `qz_start_attempt`의 문항 수 검사(D-06) |
| S-12 | 시작 뒤 문항, 정답, 시각 변경이나 문항 추가, 삭제, 승인 | 시작 뒤 저장과 승인은 「막힘」 | 함수의 시작 전 검사, `qz_questions_guard`, `qz_contests_lock` |
| S-13 | 남의 대회에 문항을 넣거나 남의 문항을 고침 | 대회 주인에게만 출제 영역을 보여 줌 | 쓰기 권한 없음, 함수의 `setter_id = auth.uid()` 검사 |
| S-14 | 응시자가 대회를 열거나 문항을 넣음 | 출제자에게만 개최 링크와 출제 영역을 보여 줌 | 함수의 역할 검사(`setter`) |
| S-15 | 출제자가 자기 대회에 응시 | 출제자에게는 `start-attempt` 대신 출제 영역을 보여 줌 | `qz_start_attempt`가 역할 `player`만 허용(D-07) |
| S-16 | 조건을 어긴 초안을 직접 요청으로 승인 | 승인 전에 같은 조건을 미리 검사해 까닭을 보여 줌 | 쓰기 권한 없음, `qz_questions_guard`가 `approved = true`가 될 때 승인 조건 검사(2.4절) |
| S-17 | 화면 이탈 횟수를 줄이거나 남의 횟수를 바꿈 | 이탈 경로는 1 늘리기만 요청함 | 쓰기 권한 없음, `qz_record_leave`는 자기 응시, 제출 전에 1씩만 늘림 |
| S-18 | 남의 `player_id`, `setter_id`로 행을 만듦 | 요청에 사용자 번호를 넣지 않음 | 함수가 사용자 번호를 인자로 받지 않고 `auth.uid()`로 정함 |
| S-19 | 다른 대회의 문항이나 범위 밖 번호로 답함 | 화면의 선택지 번호를 원래 번호로 바꿔 보냄 | 외래 키 `(attempt_id, question_id)` → `qz_attempt_items`, `check (choice between 1 and 4)` |
| S-20 | 응시 시작 전이나 외부인 상태에서 문항 본문을 읽음 | 대회 화면에 문항 본문을 그리지 않음(출제자 제외) | 외부인은 권한 없음. 응시자는 RLS로 「승인되었고 자기가 응시를 시작한 대회」의 문항만. 자료(`qz_contest_sources`)는 권한 없음 |
| S-21 | 브라우저에서 키를 찾아냄 | `OPENROUTER_API_KEY`는 `NEXT_PUBLIC_` 없이 서버 경로에서만 읽음, `.env*`는 커밋하지 않음 | 비밀 키와 `DATABASE_URL`을 앱에서 아예 쓰지 않음(1.2절) |
| S-22 | 로그인 없이 AI 경로를 반복 호출 | AI 경로가 로그인과 대회 주인을 확인함 | `qz_get_source`가 주인만 허용하므로 남의 대회 자료로는 호출할 수 없음 |
| S-23 | 문항이나 이름에 스크립트를 넣음(XSS) | React의 기본 이스케이프를 쓰고 `dangerouslySetInnerHTML`을 쓰지 않음 | 이름은 20자, 본문은 1,000자 제한 |

### 8.1 설계하며 새로 찾은 위험

| 위험 | 이 설계의 대응 |
|---|---|
| 자료를 대회 표의 열로 두면 외부인이 시작 전에 자료(정답의 근거)를 읽음 | 자료를 `qz_contest_sources`로 떼고 권한을 주지 않음(2.1절) |
| `criterion`, `evidence`가 정답을 드러냄 | 정답 열과 함께 열 권한에서 뺌(4장) |
| 함수의 실행 권한이 기본으로 `public`에 열림 | 함수마다 실행 권한을 회수하고 다시 줌(3.3절) |
| `security definer` 함수는 RLS를 거치지 않음 | 함수마다 검사 순서를 5장 표로 고정하고, 트리거로 불변 조건을 한 번 더 막음(2.3절) |
| 이메일 가입이 열려 있으면 누구나 계정을 만들 수 있음 | 가입 화면을 만들지 않고 이메일 확인을 켠 채로 둠(7.4절) |
| (알려진 한계) 화면 이탈 횟수는 브라우저가 보내므로, 응시자가 보내지 않으면 막을 수 없음 | 서버는 늘리기만 받음(`qz_record_leave`). 줄이거나 되돌리는 요청은 받지 않음(S-17) |

## 9. 검증할 것(구현 뒤)

- **거절 확인은 브라우저에서 직접 한다.** Supabase MCP와 대시보드는 관리자 권한이라 RLS를 거치지 않으므로, 막히는지 확인하는 용도로 쓰지 않는다(8장 8.5.3.2목). 배포 주소의 콘솔에서 공개 키로 S-01~S-20을 시도하고, 결과(행 수, 오류 코드 42501 등)를 보고서 증거로 남긴다.
- **배포 뒤 확인:**
  - `build-sha`가 커밋 번호로 채워지는지
  - 시각 칸에 `2026-12-15T09:00`을 넣으면 한국 시각 09:00으로 저장되는지
  - AI 초안 경로가 실행 시간 제한에 걸리지 않는지
  - 깃허브 로그인 뒤 배포 주소로 돌아오는지
- **`db/schema.sql`:** 마감 전에 Supabase MCP로 현재 표, 제약, 정책, 함수, 트리거를 SQL로 내보내 넣는다(R-84). `db/schema.sql`과 `supabase/migrations/`는 앱 코드이므로 12/14 마감 전에 확정한다. 마감 뒤에 고치면 앱 점수가 -11점이 된다(공고 3.2절 1번, 12/4 보완).
