<!-- 2026-12-07 18:26 KST -->

저장할 파일: docs/reviews/2026-12-07-stage-4-player.md

# 4단계(응시) 보안 검토

검토 대상:
- src/app/contests/[id]/actions.ts (startAttempt)
- src/app/contests/[id]/start-attempt.tsx
- src/app/contests/[id]/page.tsx
- src/app/contests/[id]/my-answers.tsx, leaderboard.tsx, attempt-list.tsx
- src/app/contests/[id]/attempt/page.tsx, attempt-form.tsx, actions.ts, result-text.ts
- src/app/api/attempts/[id]/leave/route.ts
- 함께 읽은 파일(이번에 바뀌지 않음): supabase/migrations/20261205185801_tables.sql, 20261205185802_grants_rls.sql, 20261205185803_triggers.sql, 20261205185804_functions.sql, src/lib/supabase/server.ts, src/lib/profile.ts, src/proxy.ts, node_modules/@supabase/ssr/dist/main/utils/constants.js

검토 기준: 공고 2장(docs/기말 과제 공고 261126.md 2.2~2.7절), PRD 4장(R-15~R-48), 5장(S-01~S-23), DESIGN 3장, 4장, 5장, 6.1절, 7.1절, 7.2절, 8장

이 보고서는 코드를 읽기만 하고 쓴 것이다. 아래 내용은 모두 「읽어 보니 그렇게 보임」이며, 명령을 실행해 확인한 것은 하나도 없다.

## 결론

심각도 「높음」과 「중간」인 지적은 없다. 정답이나 정오가 새는 곳, 남의 응시를 바꾸거나 읽는 곳, 5분 제한 처리, data-testid 철자와 위치에서 규칙을 어기는 곳을 찾지 못했다. 「낮음」 지적은 4건이다.

## 지적

| 번호 | 심각도 | 위치(파일:줄) | 지적 | 어기는 규칙 | 확인 방법(사람이 실행할 것) |
|---|---|---|---|---|---|
| 1 | 낮음 | src/app/api/attempts/[id]/leave/route.ts:5-11 | **CSRF 방어가 쿠키 설정에만 기대고 있다.** 이 경로는 `Origin` 헤더도, 사용자 지정 헤더도 확인하지 않는다. 서버 액션과 달리 경로 처리기(route handler)에는 Next.js의 Origin 검사가 없다. 지금은 두 가지 덕분에 막히는 것으로 보인다. (1) @supabase/ssr의 기본 쿠키 설정이 `sameSite: "lax"`(node_modules/@supabase/ssr/dist/main/utils/constants.js:6)라서, 다른 사이트에서 보낸 POST에는 로그인 쿠키가 실리지 않는다. 그러면 `auth.uid()`가 null이 되어 qz_record_leave가 거부한다. (2) 응시 번호(uuid)는 본인 말고는 알 수 없다. qz_attempt_list도 번호를 돌려주지 않는다. **실패 시나리오(추측):** 앱을 같은 상위 도메인의 하위 도메인에 두거나(같은 사이트로 취급됨) 쿠키 설정을 바꾸고, 공격자가 피해자의 응시 번호를 알게 되면, 공격자 페이지에서 폼을 POST해 피해자의 이탈 횟수를 늘릴 수 있다. 줄이거나 남의 응시를 고치는 것은 DB가 막는다. **고칠 방향:** `request.headers.get("origin")`이 요청 호스트와 다르면 403을 돌려준다. 또는 fetch에 사용자 지정 헤더(예: `x-qz-leave: 1`)를 붙이고 경로에서 확인한다. 사용자 지정 헤더가 있으면 다른 사이트의 요청은 CORS 사전 요청을 거쳐야 한다. | S-17(방어를 한 겹 더하는 것), 보안 수칙 | 배포 주소에 로그인한 브라우저에서, 다른 출처의 페이지(예: 로컬 파일)로 `<form method="post" action="https://배포주소/api/attempts/<내 응시 번호>/leave">`를 제출한다. 응답이 400이고 leave_count가 늘지 않는지 확인한다. 브라우저 개발 도구에서 `sb-` 쿠키의 SameSite 값이 Lax인지도 확인한다. |
| 2 | 낮음(추측) | src/app/contests/[id]/my-answers.tsx:25, :28 | **문항 본문이나 선택지 글에 금지 낱말이 들어 있으면, 공개 시각 전에도 my-answer-row 안에 나온다.** 앱이 붙이는 라벨은 문제없다. 「정답:」은 `correct_choice !== null`일 때만 붙고(:30-34), 공개 전 안내 문구는 my-answers 밖에 있다(page.tsx:110-112). 다만 출제자가 쓴 글은 그대로 나온다. 예를 들어 본문이 「정답을 고르시오」이거나 선택지가 「틀림」이면, 공개 전에도 행 안에 「정답」이나 「틀림」이 보인다. 채점 프로그램이 행 글자를 단순히 검색한다면 감점될 수 있다. 채점 방식은 알 수 없으므로 추측이다. **고칠 방향:** 코드는 바꾸지 않아도 된다. 시험 데이터와 시연용 대회의 문항에는 「정답」, 「오답」, 「맞음」, 「틀림」, ✓를 쓰지 않는다는 것을 TEST-PLAN에 적어 둔다. | 공고 2.6.7항 | 본문에 금지 낱말이 없는 대회로 공개 시각 전에 제출한다. 그 뒤 대회 화면 콘솔에서 `[...document.querySelectorAll('[data-testid=my-answer-row]')].map(e=>e.textContent)`를 실행해, 금지 낱말이 없는지 본다. |
| 3 | 낮음 | docs/DESIGN.md:375 (8장 S-09 서버 칸) | **문서와 구현이 다르다.** DESIGN 8장 S-09 서버 칸은 「제출 뒤에는 응시 화면 대신 결과를 보여 줌」이라고 적었다. 그런데 구현(attempt-form.tsx:4, :132-157)과 DESIGN 6.1절(DESIGN.md:283, :285)은 제출 뒤에도 문항과 제출 단추를 그대로 둔다. 누르면 DB가 거부하고 「막힘」을 보여 준다. 막는 곳은 DB(functions.sql:395-397, :438-440, triggers.sql:180-213)이므로 보안 문제는 아니다. **고칠 방향:** DESIGN 8장 S-09 서버 칸을 6.1절과 같게 고친다(예: 「제출 뒤에도 단추를 두고 누르면 DB 거부 문구를 막힘으로 보여 줌」). | 문서 불일치(R-47, S-09) | 문서만 고치면 된다. 실행으로 확인할 것은 없다. |
| 4 | 낮음 | docs/DESIGN.md:255, :283 | **문서 안의 참조와 예시가 어긋난다.** (1) 5장 표의 「화면 이탈 기록」 행이 「7.3절」을 가리킨다. 7.3절은 AI 초안이고, 화면 이탈은 7.2절이다. (2) 6.1절의 예시 문구 「막힘: 아직 시작 전입니다.」가 실제 거부 문구와 다르다. 실제로는 「진행 중인 대회에만 응시할 수 있습니다.」(functions.sql:331)가 나온다. **고칠 방향:** 참조를 7.2절로 고치고, 예시를 실제 문구로 바꾼다. | 문서 불일치 | 문서만 고치면 된다. |

## 읽어 보니 문제없어 보이는 것(모두 실행 확인 안 됨)

### 정답과 정오가 새지 않음(R-36, R-38, S-01, S-02)
- **응시 화면:** attempt/page.tsx:71-78은 `qz_questions`에서 `id, body, choices`만 읽는다. grants_rls.sql:18-19의 열 권한에 `correct_choice`, `criterion`, `evidence`, `evidence_source`가 없다. 클라이언트 컴포넌트로 넘기는 `items`(attempt/page.tsx:81-90)에는 본문, 선택지 글, 섞기 전 번호만 들어 있다.
- **제출 응답:** submitAttempt(attempt/actions.ts:26-30)는 qz_submit_attempt가 돌려준 `score`, `is_late`(functions.sql:415)만 글로 바꾼다. result-text.ts:4-8에는 문항별 정오가 없다. 점수를 바로 보여 주는 것은 공고 2.3절 2번이 요구한 것이다.
- **내 답안:** qz_my_answers(functions.sql:516, :526-527)는 `now() >= ends_at + 5분` 전에 `correct_choice`와 `is_correct`를 null로 돌려준다. page.tsx:82-87은 제출한 뒤에만 이 함수를 부른다. MyAnswers는 서버 컴포넌트라서 `is_correct`가 브라우저로 직렬화되지 않는다. 다만 공개 전에는 이 값이 어차피 null이다.
- **제출하지 않고 qz_my_answers를 직접 부르는 경우:** 공개 시각 뒤에는 정답을 볼 수 있다. 그러나 started_at < ends_at이므로, 공개 시각(ends_at + 5분)에는 이미 started_at + 5분이 지났다. 그 뒤에 내는 제출은 반드시 지각이고 0점이며 순위표에도 나오지 않는다(functions.sql:460, tables.sql:62). 그래서 얻는 것이 없다.

### 남의 응시를 조작하거나 읽을 수 없음(R-40, R-46, S-03, S-04, S-05, S-09, S-17, S-18, S-19)
- 쓰기 권한이 없다. tables.sql:103-111에서 `revoke all`을 하고, grants_rls.sql에서는 select만 다시 준다.
- 함수 4개(qz_save_response, qz_submit_attempt, qz_record_leave, qz_my_answers)는 모두 `player_id = auth.uid()`로 자기 응시만 다룬다(functions.sql:389, :432, :483, :534). 사용자 번호를 인자로 받지 않는다.
- `exists` 정책 3개(grants_rls.sql:39-43, :47-51, :59-63, :67-71)에는 바깥 행과 잇는 조건과 `auth.uid()` 조건이 함께 있다. `true` 정책은 qz_contests 읽기(:33-35) 하나뿐이다.
- 다른 대회의 문항이나 범위 밖 번호는 막힌다. 외래 키 `(attempt_id, question_id)`가 qz_attempt_items를 가리키고(tables.sql:88-89), `check (choice between 1 and 4)`와 함수 검사(functions.sql:398)가 있다.
- 제출 뒤에는 답안을 바꿀 수 없다. 함수 검사(functions.sql:395, :438), 행 잠금(`for share`, `for update`), 트리거 qz_responses_lock과 qz_attempts_lock이 막는다.
- 이탈 횟수는 한 번 부를 때 1씩만 늘어난다(functions.sql:480-485). 줄이는 경로는 없다. 제출과 동시에 요청이 와도 update의 where 조건과 qz_attempts_lock이 막는다.
- 응시자가 자기 이탈 횟수를 일부러 늘리는 것은 자기에게만 불리하므로 규칙 위반이 아니다.

### 함수 권한
- 모든 함수에 `security definer`, `set search_path = ''`가 있다.
- 실행 권한은 `public, anon, authenticated`에서 회수한 뒤 authenticated에만 다시 준다. qz_leaderboard만 anon에도 준다(functions.sql:567-602).
- 검사 순서는 DESIGN 5장 표와 같다. qz_start_attempt는 역할, 기간, 문항 수, 이미 응시함 순서로 검사한다(:321-346).

### 시각과 5분 처리(공고 2.2절 5번, R-21~R-25)
- 지각 판정은 DB의 `now()`로만 한다(functions.sql:459-460). 생성 열 is_late(tables.sql:62)와 기준(`> 5분`)이 같다.
- 브라우저 시각은 남은 시간 표시에만 쓴다(attempt-form.tsx:54-60, :123-129).
- 5분이 지나도 막지 않는 곳:
  - 응시 화면 데이터: 문항 RLS(grants_rls.sql:45-51)에 시간 조건이 없다.
  - 답 저장: qz_save_response(:384-408)에 시간 조건이 없다.
  - 제출: qz_submit_attempt는 시간을 지각 판정에만 쓴다.
  - 화면: 선택지와 제출 단추에 시간에 따른 disabled가 없다(attempt-form.tsx:139-152).
  - 이어 풀기 링크: 제출 전이면 계속 보인다(page.tsx:101-105).
- 종료 시각이 지난 뒤에도 제한 시간 안이면 제출된다(R-24). qz_submit_attempt와 qz_save_response에 ends_at 검사가 없다.

### 응시 시작과 이어 풀기(R-18, R-20, S-07, S-10, S-11, S-15)
- startAttempt(actions.ts:69-90)는 제출 전 응시가 있으면 새로 만들지 않고 이어 풀기로 보낸다. 그 밖의 경우는 DB 함수에 맡긴다.
- 동시에 두 번 요청하면 유일 제약(tables.sql:64)이 막는다.
- `contestId`가 이상한 값이면 22P02 오류가 나서 redirect 전에 「막힘」으로 돌아간다. 그래서 열린 redirect 문제는 없어 보인다.

### data-testid 철자와 위치(공고 2.6절)
- 철자: 이번 범위의 start-attempt, attempt-question, answer-choice, submit-answers, result, leave-count, my-answers, my-score, my-answer-row, my-choice, correct-choice, leaderboard-row, rank, name, score, elapsed를 Grep으로 뽑아 공고 2.6.11항 목록과 맞춰 보았다. 모두 같다.
- answer-choice(label)는 그 문항의 attempt-question(fieldset) 안에 있다(attempt-form.tsx:133-149). 문항마다 4개다. choice_order에 4개가 들어가도록 check 제약이 있다(tables.sql:73-75).
- start-attempt는 응시가 없을 때만 놓인다(page.tsx:99). 이어 풀기 링크에는 표지가 없다(:103).
- rank, score, elapsed 칸에는 숫자만 들어간다(leaderboard.tsx:27-30).
- leave-count는 출제자의 응시 목록에 있다(attempt-list.tsx:27, page.tsx:120-125).
- result의 첫 낱말은 「제출」, 「지각」, 「막힘」이다(result-text.ts:5-7, attempt/actions.ts:17, :29).

### 순위표(R-42~R-45)
- 지각과 미제출을 뺀다(functions.sql:560-561).
- 돌려주는 열은 순위, 이름, 점수, 초 넷뿐이다.
- 같은 순위는 `rank()`로 정한다.
- 외부인도 실행할 수 있다(:602).

### 키 노출(S-21)
- src 안의 `NEXT_PUBLIC_` 변수는 `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `VERCEL_GIT_COMMIT_SHA` 셋뿐이다.
- `OPENROUTER|sb_secret|service_role|DATABASE_URL|SECRET`을 `glob: "!.env*"`, `files_with_matches`로 찾았다. src에는 맞는 파일이 없었고, docs와 .claude의 문서 파일에서만 나왔다. 이 문서 파일들에 값이 들었는지는 열어 보지 않았다.

### XSS(S-23)
- src에 `dangerouslySetInnerHTML`과 `innerHTML`이 없다. 본문, 선택지, 이름은 React 이스케이프를 거쳐 그려진다.

### 로그인 없이 부르는 경우
- 이탈 경로와 서버 액션은 로그인하지 않으면 `auth.uid()`가 null이라 DB 함수가 거부하는 것으로 읽힌다.
- 응시 화면은 로그인하지 않으면 `/login`으로 보낸다(attempt/page.tsx:23).

## 참고(지적은 아님)

- **여러 계정을 쓰면 점수로 정답을 캐낼 수 있다.** 계정을 여러 개 가진 사람은 제출 직후 받는 점수로 문항별 정답을 추측할 수 있다(예: 한 문항만 답하고 제출). 그러나 점수를 바로 보여 주는 것(공고 2.3절 2번)과 진행 중 순위표(D-12)는 규칙이 요구하는 것이다. 이메일 가입을 막은 것(DESIGN 7.4절)이 남은 완화책이다.
- **오류 문구를 그대로 보여 준다.** route.ts:9와 서버 액션들은 DB 오류 문구를 그대로 돌려준다. 그래서 외래 키 위반 같은 오류에서는 제약 이름과 표 이름이 보인다. DESIGN 5장의 의도된 방식이고 비밀 값은 아니다.
- **blur로 세는 방식은 과하게 셀 수 있다(추측).** 주소창이나 개발 도구로 초점이 옮겨 가도 이탈로 셀 수 있다. D-14에서 B로 결정할 때 받아들인 범위로 보이며, 보안 문제는 아니다.

## 사람이 실행해 확인할 것(이번 검토에서 확인하지 않음)

1. 배포 주소 콘솔에서 공개 키로 아래를 시도한다.
   - `qz_questions`의 `correct_choice` 조회: 42501로 거절되는지
   - 남의 응시 번호로 `qz_save_response`, `qz_submit_attempt`, `qz_record_leave` 호출: 거부되는지
   - 공개 시각 전 `qz_my_answers`의 `correct_choice`, `is_correct`: null인지
2. 응시를 시작하고 300초가 지난 뒤 응시 화면에 다시 들어간다. 문항 4개짜리 answer-choice를 고를 수 있는지, `submit-answers`를 누르면 「지각」이 나오는지 본다.
3. 탭 전환 한 번에 leave-count가 1만 늘어나는지 본다(visibilitychange와 blur가 겹쳐도 1인지). 제출 뒤에는 늘지 않는지 본다.
4. 지적 1의 다른 출처 POST 시험.

## 검토하지 못한 것

- **실행으로 확인한 것은 없다.** 도구가 Read, Grep, Glob뿐이라 명령, 브라우저, DB 질의를 실행하지 못했다.
- **배포된 Supabase의 실제 상태:** 정책, 권한, 함수가 마이그레이션 파일과 같은지 확인하지 못했다.
- **12/4 보완 공고 PDF(docs/기말 과제 공고 261204.pdf):** 열지 않았다. 요청에 따라 261126.md와, 보완분을 반영했다는 PRD로 대신했다. PRD가 보완분을 빠짐없이 반영했는지는 확인하지 못했다.
- **서버 액션의 Origin 검사:** 쓰는 Next.js 판에서 서버 액션 Origin 검사가 실제로 동작하는지 확인하지 못했다. 저장소 맨 위에서 next.config 파일은 찾지 못했다.
- **검토 범위 밖:** setter-area.tsx와 AI 초안 경로는 이번 범위가 아니어서 자세히 보지 않았다. data-testid 철자만 Grep 출력에서 함께 보았다.
- **.env* 파일:** 지침에 따라 열지 않았다. 이름 검색에서도 제외했다.
