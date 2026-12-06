-- 2026-12-05 18:58 KST
-- 2단계 2/4: 읽기 권한(표 단위, 열 단위)과 RLS 읽기 정책
-- 근거: docs/DESIGN.md 3.1절, 4장
-- 쓰기 권한(insert, update, delete)은 어느 표에도 주지 않음(3.2절). 쓰기는 04_functions의 함수로만 함.

-- 1. 읽기 권한

-- qz_profiles: 로그인한 사용자만(행은 정책으로 자기 행만)
grant select on public.qz_profiles to authenticated;

-- qz_contests: 외부인은 열 4개만, 로그인한 사용자는 모든 열
grant select (id, title, starts_at, ends_at) on public.qz_contests to anon;
grant select on public.qz_contests to authenticated;

-- qz_contest_sources: 권한 없음(qz_get_source 함수로만 읽음)

-- qz_questions: 정답과 관계없는 열만(correct_choice, criterion, evidence, evidence_source 제외)
grant select (id, contest_id, body, choices, approved, origin, created_at)
  on public.qz_questions to authenticated;

-- 응시, 섞은 순서, 답안: 로그인한 사용자만(행은 정책으로 자기 응시만)
grant select on public.qz_attempts      to authenticated;
grant select on public.qz_attempt_items to authenticated;
grant select on public.qz_responses     to authenticated;

-- 2. RLS 읽기 정책(조건식은 DESIGN 3.1절 그대로)

create policy qz_profiles_select_own on public.qz_profiles
  for select to authenticated
  using (user_id = auth.uid());

-- 이 앱에서 true 정책은 이것 하나뿐임(대회 목록은 외부인도 봄, R-03)
create policy qz_contests_select_all on public.qz_contests
  for select to anon, authenticated
  using (true);

create policy qz_questions_select_setter on public.qz_questions
  for select to authenticated
  using (exists (
    select 1 from public.qz_contests c
    where c.id = qz_questions.contest_id
      and c.setter_id = auth.uid()
  ));

create policy qz_questions_select_player on public.qz_questions
  for select to authenticated
  using (approved and exists (
    select 1 from public.qz_attempts a
    where a.contest_id = qz_questions.contest_id
      and a.player_id = auth.uid()
  ));

create policy qz_attempts_select_own on public.qz_attempts
  for select to authenticated
  using (player_id = auth.uid());

create policy qz_attempt_items_select_own on public.qz_attempt_items
  for select to authenticated
  using (exists (
    select 1 from public.qz_attempts a
    where a.id = qz_attempt_items.attempt_id
      and a.player_id = auth.uid()
  ));

create policy qz_responses_select_own on public.qz_responses
  for select to authenticated
  using (exists (
    select 1 from public.qz_attempts a
    where a.id = qz_responses.attempt_id
      and a.player_id = auth.uid()
  ));
