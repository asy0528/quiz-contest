<!-- 2026-12-08 18:43 KST -->

# 6단계 마지막 보안 검토(④)

- 검토자: `security-reviewer` 에이전트(읽기만 함). 아래 본문은 에이전트 보고를 옮긴 것이고, 「호출한 대화의 확인」만 호출한 대화가 덧붙였다.
- 대상: 브랜치 `stage-6-qa`, HEAD `5a84387`(배포 주소의 앱 코드는 `0bd7156`, 그 뒤 앱 코드 변경은 `5a84387`의 `src/app/page.tsx` 1줄뿐)
- 읽은 것: `supabase/migrations/*.sql` 4개, `src/` 전체 31개 파일, `package.json`, `tsconfig.json`, `.gitignore`, `.claude/settings.json`, `docs/test-results/2026-12-08-stage-6.md`. `next.config.*`는 저장소에 없음.
- 기준: 공고 261126.md 2장(2.1~2.7.3), 3.2절, PRD 4장(R-01~R-91), 5장(S-01~S-23), DESIGN 1.2절, 1.4절, 2.3절, 2.4절, 3장, 4장, 5장, 7장. 12/4 보완 PDF는 읽지 않음(문장만 더한 것으로 봄).

## 결론

- 「높음」, 「중간」 지적 없음. 공고 2장 규칙 가운데 서버나 DB가 막아야 할 것을 하나씩 대조했고, 화면에서만 막는 곳은 찾지 못했다.
- 「낮음」 지적 7건. 수칙 위반이나 문서 불일치이며, 규칙 위반으로 이어지는 경로는 찾지 못했다.
- 모두 코드를 읽고 판단한 것이다. 실행 결과로 인용한 것은 `docs/test-results/2026-12-08-stage-6.md`(배포 `0bd7156`)의 기록뿐이다.

## 지적

| 번호 | 심각도 | 위치(파일:줄) | 지적과 실패 상황 | 근거 | 고칠 방법 제안 | 확인 방법 |
|---|---|---|---|---|---|---|
| 1 | 낮음 | `src/app/contests/[id]/actions.ts:15,39,45,62,82,87,96`, `src/app/contests/[id]/attempt/actions.ts:17,29`, `src/app/onboarding/actions.ts:17`, `src/app/contests/new/actions.ts:45`, `src/app/api/attempts/[id]/leave/route.ts:13`, `src/app/api/contests/[id]/ai-draft/route.ts:40,49,59,93` | DB 오류 문구(`error.message`)를 `result`나 JSON 응답에 그대로 낸다. 함수가 낸 예외(P0001)는 의도된 문구이지만, 제약이나 형식 오류면 내부 이름이 나간다. 예: 응시 번호를 uuid가 아닌 글로 보내면 `invalid input syntax for type uuid: "…"`(입력값이 그대로 돌아옴), 동시 응시 시작이면 `duplicate key … "qz_attempts_contest_id_player_id_key"`, 남의 문항으로 답하면 `qz_responses_attempt_id_question_id_fkey`(6단계 S-19 기록에 실제로 나옴). 규칙 위반은 아니고, `db/schema.sql`이 공개되므로 피해도 작다. | 보안 수칙(내부 정보 노출), DESIGN 5장 | `error.code === "P0001"`일 때만 `error.message`를 쓰고, 그 밖에는 「막힘: 요청을 처리하지 못했습니다.」 같은 일반 문구로 바꾼다. 앱 코드이므로 고친다면 12/14 마감 전. 고치지 않아도 감점 근거는 없음(사람이 정함). | 배포 주소 응시 화면에서 `fetch('/api/attempts/abc/leave',{method:'POST'})`의 응답 본문 |
| 2 | 낮음 | `src/lib/origin.ts:15` | `url.hostname === "localhost"`이면 프로토콜과 포트를 보지 않고 배포 주소에서도 허용한다. 그런 요청은 교차 사이트 요청이고, 로그인 쿠키가 SameSite=Lax라면(추측: `@supabase/ssr` 기본값) 쿠키가 실리지 않아 DB 함수가 막는다. 실제 악용 경로는 찾지 못했다. | 리뷰 2026-12-07 지적 1(Origin 검사)의 완결성 | `process.env.NODE_ENV !== "production"`일 때만 localhost 허용 | 배포 주소에 `Origin: http://localhost:1234`를 붙인 POST의 응답 코드 |
| 3 | 낮음 | `src/app/contests/new/page.tsx:8` | 외부인이 `/contests/new`에 들어가면 빈 개최 양식이 보인다. 저장은 서버 액션과 `qz_create_contest`가 「막힘」으로 막는다(6단계 R-03). 데이터는 나가지 않지만, 「외부인은 대회 목록, 대회 화면, 순위표만 볼 수 있음」을 화면 접근으로 엄격하게 읽으면 시비가 될 수 있다(추측). | 공고 2.1절, 2.4절, R-03 | 응시 화면(`attempt/page.tsx:23`)처럼 `if (!user) redirect("/login")`. 지금도 공고 2.4절 「누르면 막힘」에 해당하므로 그대로 두어도 됨(사람이 정함). | 외부인 창에서 `/contests/new` |
| 4 | 낮음 | 저장소 맨 위 `.env.example` | Glob으로 `.env.example`을 찾지 못했다. PRD N-03, DESIGN 1.4절은 값이 빈 `.env.example`을 둔다고 했다. 추측: `.claude/settings.json`의 `Read(./.env*)` 거부 규칙 때문에 가려졌을 수 있다. | PRD N-03, DESIGN 1.4절 | 없다면 마감 전에 값이 빈 줄만 두고 커밋 | `git ls-files .env.example` |
| 5 | 낮음 | `supabase/migrations/20261205185803_triggers.sql:35-38` | 근거 문장 검사는 「정규화한 부분 문자열이 자료에 있음」만 본다. 자료의 한 글자나 한 낱말도 근거로 통과한다. 공고의 「그대로 따온 근거 문장」 문구는 지키므로 규칙 위반은 아니다. 채점에서 문제가 될지는 모른다(추측). | 공고 2.5절 3번, R-54, D-02 | 그대로 둔다. 최소 길이 같은 조건은 공고에 없어 정상 문항을 막을 위험이 있음(PRD 5.1절). 보고서에 알려진 한계로 적는 정도를 권함. | 없음(설계 판단) |
| 6 | 낮음 | `docs/DESIGN.md:179,181` 대 `triggers.sql:41,52` | DESIGN 2.4절은 출처 검사와 선택지 비교를 `btrim(...)`, `lower(btrim(c))`로 적었지만, 코드는 `qz_norm`(연속 공백과 줄바꿈도 하나로)을 쓴다. 코드가 조금 더 엄격하고 D-05 취지에 맞다. 문서만 다르다. | DESIGN 2.4절, D-05, D-20 | DESIGN 2.4절을 `qz_norm` 기준으로 고침(문서, 마감 뒤에도 가능) | 없음 |
| 7 | 낮음 | `.claude/settings.json:3-10` | `.env*` 거부 규칙이 `Read`에만 있다. 셸로 읽는 것(`cat`, `type`, `Get-Content`)은 막지 않는다. 앱 보안이 아니라 키가 대화 기록(제출물)에 찍힐 위험이다. | CLAUDE.md 「반드시 지킬 것」, 공고 4.1절 6번 | 거부 목록에 셸 읽기 규칙을 더함(`.claude/`는 문서 범주, 마감 뒤에도 가능). 권한 설정이므로 사람이 정하고 사람이 고친다. | 거부 규칙 목록 확인 |

### 호출한 대화의 확인(2026-12-08 18:43 KST)

- 4번: `git ls-files .env.example` 출력이 `.env.example`이고 종료 코드 0이다. 파일은 저장소에 있으므로 「없음」은 틀린 지적이다(에이전트의 Glob이 거부 규칙에 가려진 것으로 봄). 파일 내용은 `.env*` 거부 규칙 때문에 읽지 않았으므로, 값이 비어 있는지는 확인하지 않음.
- 나머지 1~3번, 5~7번은 실행으로 확인하지 않음.

## 이번 1줄 수정(`5a84387`, `src/app/page.tsx:31`)의 영향

- 바뀐 줄: `<span>{profile?.display_name ?? user.email} 님</span>`
- 영향은 이 줄뿐이다.
  - `getViewer()`(`src/lib/profile.ts:29-31`)는 로그인했는데 프로필이 없으면 `/onboarding`으로 보내므로, `user`가 있으면 `profile`도 있고 `?? user.email`로 넘어가는 경우는 사실상 없다.
  - 프로필 조회가 실패하면 `loadProfile`이 예외를 던지므로 그때도 이메일은 나가지 않는다.
  - `display_name`은 DB 검사 제약으로 `@`가 들어갈 수 없고(`tables.sql:9`), React가 이스케이프하므로 XSS 경로도 없다.
  - `data-testid`, 순위표, 다른 화면은 그대로다. `src`에서 `.email`을 쓰는 곳은 이 한 곳뿐이다.
- 사람이 할 일: 이 커밋을 `main`에 병합해 배포하면 `build-sha`가 `0bd7156`에서 바뀐다. 6단계 시험 결과는 모두 `0bd7156` 기준이므로, 배포 뒤 첫 화면 스모크 확인(외부인의 `build-sha` 7자리와 `submitter`, 로그인 뒤 인사말이 표시 이름인지, `logout`)이 필요하다. 12/14 23:59 전에 끝내야 한다.

## 읽어 보니 문제없어 보이는 것(실행 확인 안 됨)

- **정답 공개 전 정답 노출(R-36, S-01)**: `correct_choice`, `criterion`, `evidence`, `evidence_source`는 열 권한에서 빠짐(`grants_rls.sql:18-19`). 출제자는 주인 검사가 있는 `qz_setter_questions`로 읽음. 응시 화면은 `id, body, choices`만 읽고, 정답이 든 `SetterArea` props는 `isOwner`일 때만 만듦.
- **문항별 정오(R-38, R-73, S-02)**: `qz_my_answers`는 `ends_at + 5분` 전에 `correct_choice`, `is_correct`를 null로 돌려줌. 제출 응답은 점수와 지각 여부뿐. 공개 시각에는 미제출 응시도 이미 5분이 지나, 정답을 보고 내면 0점.
- **남의 답안과 응시(R-40, R-41, S-03, S-04)**: 정책이 `player_id = auth.uid()`이거나 바깥 행 연결 조건과 `auth.uid()`를 함께 둠. `qz_profiles`는 자기 행만. `true` 정책은 `qz_contests` 하나, `anon`에는 열 4개만.
- **순위표(R-42~R-45)**: `qz_leaderboard`는 순위, 이름, 점수, 초만. `submitted_at is not null and not is_late`, `rank()`, `floor`. 이메일과 `player_id` 없음. `anon` 실행 권한 있음.
- **5분 제한과 지각(R-21~R-25)**: 판정은 DB `now()`뿐(생성 열 `is_late`). 응시 화면, 문항 RLS, `qz_save_response`는 5분을 거부 조건으로 쓰지 않음. 남은 시간은 표시용.
- **한 번만 응시(R-18, S-07)**: `unique (contest_id, player_id)`와 함수 안 검사.
- **시작한 대회 수정(R-17, S-12)**: 쓰기 함수마다 `starts_at <= now()` 검사, 트리거가 한 번 더 막음. 대회 시각을 바꾸거나 지우는 함수와 표 쓰기 권한 없음.
- **승인 조건(R-52~R-56, S-16)**: `approved = true`인 행마다 트리거가 `qz_approval_problem`을 부름. 자료를 바꾸면 근거가 사라진 승인 문항의 승인을 취소함.
- **역할 변경(R-04, R-46, S-06)**: 쓰기 권한 없음. `qz_create_profile`은 프로필이 없을 때만 만들고, `qz_profiles_lock`이 역할 변경을 거부.
- **`security definer` 함수 14개**: 모두 `set search_path = ''`, 사용자 번호는 `auth.uid()`로만. 실행 권한은 회수 뒤 `authenticated`에만 주고 `anon`에는 `qz_leaderboard`만. 내부 함수와 트리거 함수 7개는 아무에게도 주지 않음. 잠금 순서에서 경쟁 조건을 찾지 못함.
- **비밀 값(R-82, S-21)**: `NEXT_PUBLIC_` 변수는 Supabase 주소, publishable 키, 커밋 번호뿐. `OPENROUTER_API_KEY`는 `import "server-only"`가 붙은 `src/lib/ai-draft.ts`에서만 읽고, 로그에는 모델 이름, HTTP 상태, 오류 이름만 남김. `.gitignore`가 `.env*`를 제외.
- **API 경로(S-22)**: 두 경로 모두 Origin을 먼저 검사. `ai-draft`는 로그인, 주인, 시작 전인지 확인한 뒤 모델을 부르고 응답 형식을 검사. `/auth/callback`은 정해진 경로로만 보내 열린 리디렉션 없음.
- **XSS(S-23)**: `dangerouslySetInnerHTML`, `innerHTML`은 `src`에 0건.
- **이름과 표지(공고 2.6절, 2.7.3항, 3.2절)**: 표 7개 모두 `qz_`, 2.7.3항 열 이름 그대로. `data-testid` 철자는 모두 공고 목록 안. 실제 사람 이름은 `submitter`(공고 3.2절 4번 예외)뿐.
- **참고(지적 아님)**: 시작 시각을 1분 안쪽 과거까지 허용하는 것은 D-09에서 사람이 정함. 로그인 쿠키는 브라우저 JS로 읽을 수 있을 것으로 봄(추측). `next.config`가 없어 보안 헤더(CSP, `frame-ancestors`)가 없지만, SameSite=Lax라면 클릭재킹으로 응시를 시작시키는 경로는 성립하지 않는다고 봄(추측).

## 검토하지 못한 것

- 배포된 DB가 migrations와 같은지(함수 본문, 권한, 정책). 6단계 기록(정책 7개, 모두 SELECT)만 근거.
- Supabase Auth 설정(이메일 확인, Redirect URLs, Site URL)과 Vercel 환경 변수.
- `.env*` 파일, git 이력 전체(6단계 기록의 `git log -p` 검색만 근거), DB 문항 내용의 실제 사람 이름 여부.
- 12/4 보완 공고 PDF 본문.
- `@supabase/ssr`의 쿠키 기본값(SameSite, HttpOnly). 쿠키 관련 판단은 추측.

## 지적 처리(사람이 정함, 2026-12-08 KST)

| 번호 | 처리 | 커밋 | 근거(실행 결과) |
|---|---|---|---|
| 1 | 받아들임. P0001 문구만 그대로, 그 밖은 「막힘: 요청을 처리할 수 없습니다.」(도우미 `blockedText`) | `87c08d7`, 문서 `4f61b27` | 로컬: uuid 형식 오류 `leave` 400, `ai-draft` 403이 일반 문구. 함수 문구(남의 응시, 남의 대회, 시작한 대회의 `question-save`)는 그대로(`docs/test-results/2026-12-08-stage-6.md` 「리뷰 지적 1, 2, 3 고친 뒤 로컬 확인」) |
| 2 | 받아들임. production에서는 localhost Origin 거부 | `26416bd`, 문서 `4f61b27` | `origin.ts`를 Node로 직접 실행: production에서 localhost 두 경우 false, 배포 주소 true. development에서 localhost true. `next dev`의 `fetch`는 Origin 검사를 지남 |
| 3 | 받아들임. 외부인의 `/contests/new`는 `result` 「막힘: 로그인해야 합니다.」와 로그인 링크 | `8b4a508` | 로컬 외부인 창: 입력 칸 0개, 표지 result, build-sha, submitter. 출제자1은 양식 그대로 |
| 4 | 지적은 틀림(`git ls-files .env.example`에 있음, 값 2개 모두 빔). 다만 확인하다 OPENROUTER 두 이름이 빠진 것을 찾아 더함 | `2b9a312` | `git show HEAD:.env.example`을 이름과 「값 비어 있음」만 보이게 걸러 출력. 더한 두 줄은 `.env*` 권한 규칙 때문에 사람이 넣었고 클로드는 내용을 보지 않음 |
| 5 | 고치지 않음. 결과 파일에 알려진 한계로 한 줄 | `b60e2ec` | 설계 판단(공고에 최소 길이 조건 없음) |
| 6 | 받아들임. DESIGN 2.4절을 `qz_norm` 기준으로 | `1b6cbb5` | 문서만 |
| 7 | 건너뜀(사람이 정함) | 없음 | 권한 설정은 사람이 정한다 |

- 배포 주소에서의 확인은 아직 하지 않았다. 위 앱 코드 커밋은 `main` 병합과 배포 뒤 확인해야 한다.
