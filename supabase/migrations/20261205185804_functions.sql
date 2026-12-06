-- 2026-12-05 18:58 KST
-- 2단계 4/4: 값을 바꾸거나 정답을 다루는 DB 함수와 실행 권한
-- 근거: docs/DESIGN.md 4장, 5장, 3.3절
-- 모든 함수는 security definer, set search_path = ''이며, 사용자 번호를 인자로 받지 않고
-- auth.uid()로만 정함. security definer 함수는 RLS를 거치지 않으므로 함수 안의 검사가 곧 막는 곳임.
-- 검사 순서는 DESIGN 5장 표의 순서를 따름.

-- 역할과 이름 정하기(D-08)
create function public.qz_create_profile(p_role text, p_display_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception '로그인해야 합니다.';
  end if;
  if exists (select 1 from public.qz_profiles p where p.user_id = auth.uid()) then
    raise exception '이미 역할을 정했습니다.';
  end if;
  if p_role is null or p_role not in ('setter', 'player') then
    raise exception '역할은 출제자나 응시자 가운데 하나여야 합니다.';
  end if;
  if public.qz_norm(p_display_name) = ''
     or char_length(p_display_name) > 20
     or position('@' in p_display_name) > 0 then
    raise exception '이름은 1~20자이고 @를 넣을 수 없습니다.';
  end if;

  insert into public.qz_profiles (user_id, display_name, role)
  values (auth.uid(), p_display_name, p_role);
end;
$$;

-- 대회 만들기(R-08, R-13, R-14, D-09)
create function public.qz_create_contest(p_title text, p_starts_at timestamptz, p_ends_at timestamptz)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if not exists (
    select 1 from public.qz_profiles p
    where p.user_id = auth.uid() and p.role = 'setter'
  ) then
    raise exception '출제자만 대회를 열 수 있습니다.';
  end if;
  if p_starts_at is null or p_ends_at is null then
    raise exception '시작 시각과 종료 시각을 넣어야 합니다.';
  end if;
  if p_starts_at <= now() - interval '1 minute' then
    raise exception '시작 시각은 지금 이후여야 합니다.';
  end if;
  if p_ends_at - p_starts_at not between interval '6 minutes' and interval '24 hours' then
    raise exception '대회 길이는 6분 이상 24시간 이하여야 합니다.';
  end if;
  if public.qz_norm(p_title) = '' or char_length(p_title) > 100 then
    raise exception '제목은 1~100자여야 합니다.';
  end if;

  insert into public.qz_contests (setter_id, title, starts_at, ends_at)
  values (auth.uid(), p_title, p_starts_at, p_ends_at)
  returning id into v_id;

  return v_id;
end;
$$;

-- 자료 저장(2.4절 끝: 근거가 새 자료에 없는 승인 문항은 승인 취소)
create function public.qz_save_source(p_contest_id uuid, p_text text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.setter_id = auth.uid()
  ) then
    raise exception '자기 대회의 자료만 저장할 수 있습니다.';
  end if;
  if exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.starts_at <= now()
  ) then
    raise exception '시작한 대회의 자료는 바꿀 수 없습니다.';
  end if;
  if char_length(coalesce(p_text, '')) > 50000 then
    raise exception '자료는 50,000자 이하여야 합니다.';
  end if;

  insert into public.qz_contest_sources (contest_id, source_text, updated_at)
  values (p_contest_id, coalesce(p_text, ''), now())
  on conflict (contest_id) do update
    set source_text = excluded.source_text,
        updated_at = excluded.updated_at;

  update public.qz_questions q
  set approved = false,
      updated_at = now()
  where q.contest_id = p_contest_id
    and q.approved
    and position(public.qz_norm(q.evidence) in public.qz_norm(p_text)) = 0;
end;
$$;

-- 문항 저장(초안). 새 문항이나 고친 문항은 approved = false(R-11)
create function public.qz_save_question(
  p_contest_id uuid,
  p_question_id uuid,
  p_body text,
  p_choices text[],
  p_correct smallint,
  p_criterion text,
  p_evidence text,
  p_evidence_source text,
  p_origin text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if not exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.setter_id = auth.uid()
  ) then
    raise exception '자기 대회의 문항만 저장할 수 있습니다.';
  end if;
  if exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.starts_at <= now()
  ) then
    raise exception '시작한 대회의 문항은 바꿀 수 없습니다.';
  end if;
  if public.qz_norm(p_body) = '' or char_length(p_body) > 1000 then
    raise exception '본문은 1~1,000자여야 합니다.';
  end if;
  if p_choices is null
     or array_ndims(p_choices) is distinct from 1
     or array_length(p_choices, 1) is distinct from 4
     or array_position(p_choices, null) is not null then
    raise exception '선택지는 4개여야 합니다.';
  end if;
  if p_correct is null or p_correct not between 1 and 4 then
    raise exception '정답은 1~4 가운데 하나여야 합니다.';
  end if;
  if p_origin is null or p_origin not in ('manual', 'ai') then
    raise exception '문항의 출처 구분이 올바르지 않습니다.';
  end if;

  if p_question_id is null then
    insert into public.qz_questions
      (contest_id, body, choices, correct_choice, approved,
       criterion, evidence, evidence_source, origin)
    values
      (p_contest_id, p_body, p_choices, p_correct, false,
       coalesce(p_criterion, ''), coalesce(p_evidence, ''), coalesce(p_evidence_source, ''), p_origin)
    returning id into v_id;
  else
    update public.qz_questions q
    set body = p_body,
        choices = p_choices,
        correct_choice = p_correct,
        approved = false,
        criterion = coalesce(p_criterion, ''),
        evidence = coalesce(p_evidence, ''),
        evidence_source = coalesce(p_evidence_source, ''),
        origin = p_origin,
        updated_at = now()
    where q.id = p_question_id and q.contest_id = p_contest_id
    returning q.id into v_id;

    if v_id is null then
      raise exception '그 대회에 없는 문항입니다.';
    end if;
  end if;

  return v_id;
end;
$$;

-- 승인. 승인 조건은 트리거 qz_questions_guard가 검사함(R-52~R-56)
create function public.qz_approve_question(p_question_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_contest_id uuid;
  v_approved boolean;
begin
  select q.contest_id, q.approved into v_contest_id, v_approved
  from public.qz_questions q
  join public.qz_contests c on c.id = q.contest_id
  where q.id = p_question_id and c.setter_id = auth.uid();

  if v_contest_id is null then
    raise exception '자기 대회의 문항만 승인할 수 있습니다.';
  end if;
  if exists (
    select 1 from public.qz_contests c
    where c.id = v_contest_id and c.starts_at <= now()
  ) then
    raise exception '시작한 대회의 문항은 승인할 수 없습니다.';
  end if;
  if v_approved then
    raise exception '이미 승인한 문항입니다.';
  end if;

  update public.qz_questions q
  set approved = true,
      updated_at = now()
  where q.id = p_question_id;
end;
$$;

-- 출제자용 읽기: 정답과 근거를 포함한 모든 열(R-36)
create function public.qz_setter_questions(p_contest_id uuid)
returns setof public.qz_questions
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.setter_id = auth.uid()
  ) then
    raise exception '자기 대회의 문항만 볼 수 있습니다.';
  end if;

  return query
    select q.*
    from public.qz_questions q
    where q.contest_id = p_contest_id
    order by q.created_at, q.id;
end;
$$;

-- 출제자용 읽기: 자료
create function public.qz_get_source(p_contest_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_text text;
begin
  if not exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.setter_id = auth.uid()
  ) then
    raise exception '자기 대회의 자료만 볼 수 있습니다.';
  end if;

  select s.source_text into v_text
  from public.qz_contest_sources s
  where s.contest_id = p_contest_id;

  return coalesce(v_text, '');
end;
$$;

-- 출제자용 읽기: 응시 목록(이름, 상태, 화면 이탈 횟수)(R-33)
create function public.qz_attempt_list(p_contest_id uuid)
returns table (display_name text, status text, leave_count integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.setter_id = auth.uid()
  ) then
    raise exception '자기 대회의 응시 목록만 볼 수 있습니다.';
  end if;

  return query
    select p.display_name,
           case
             when a.submitted_at is null then '응시 중'
             when a.is_late then '지각'
             else '제출'
           end,
           a.leave_count
    from public.qz_attempts a
    join public.qz_profiles p on p.user_id = a.player_id
    where a.contest_id = p_contest_id
    order by a.started_at, a.id;
end;
$$;

-- 응시 시작(R-07, R-15, R-16, R-18, R-29, D-06, D-07, D-15)
create function public.qz_start_attempt(p_contest_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempt_id uuid;
  v_count integer;
  v_position smallint := 0;
  v_question record;
begin
  if not exists (
    select 1 from public.qz_profiles p
    where p.user_id = auth.uid() and p.role = 'player'
  ) then
    raise exception '응시자만 응시할 수 있습니다.';
  end if;
  if not exists (
    select 1 from public.qz_contests c
    where c.id = p_contest_id and c.starts_at <= now() and now() < c.ends_at
  ) then
    raise exception '진행 중인 대회에만 응시할 수 있습니다.';
  end if;

  select count(*) into v_count
  from public.qz_questions q
  where q.contest_id = p_contest_id and q.approved;

  if v_count not between 5 and 20 then
    raise exception '승인한 문항이 5개 이상 20개 이하인 대회에만 응시할 수 있습니다.';
  end if;
  if exists (
    select 1 from public.qz_attempts a
    where a.contest_id = p_contest_id and a.player_id = auth.uid()
  ) then
    raise exception '이미 응시한 대회입니다.';
  end if;

  -- 동시에 두 번 요청하면 unique (contest_id, player_id)가 둘째 요청을 거절함
  insert into public.qz_attempts (contest_id, player_id, started_at)
  values (p_contest_id, auth.uid(), now())
  returning id into v_attempt_id;

  -- 문항 순서와 문항별 선택지 순서를 섞어 저장함
  for v_question in
    select q.id
    from public.qz_questions q
    where q.contest_id = p_contest_id and q.approved
    order by random()
  loop
    v_position := v_position + 1;
    insert into public.qz_attempt_items (attempt_id, question_id, position, choice_order)
    values (
      v_attempt_id,
      v_question.id,
      v_position,
      (select array_agg(n::smallint order by random()) from generate_series(1, 4) as n)
    );
  end loop;

  return v_attempt_id;
end;
$$;

-- 답 저장(D-16). 5분 제한으로 막지 않음(DESIGN 7.1절)
create function public.qz_save_response(p_attempt_id uuid, p_question_id uuid, p_choice smallint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_found boolean;
  v_submitted_at timestamptz;
begin
  -- for share: 같은 응시의 제출(qz_submit_attempt의 for update)이 진행 중이면 끝날 때까지 기다린 뒤
  -- 제출된 값을 다시 읽음. 그래서 제출과 동시에 온 답 저장이 제출 뒤에 끼어들지 못함(R-19, S-09)
  select true, a.submitted_at into v_found, v_submitted_at
  from public.qz_attempts a
  where a.id = p_attempt_id and a.player_id = auth.uid()
  for share;

  if v_found is null then
    raise exception '자기 응시에만 답할 수 있습니다.';
  end if;
  if v_submitted_at is not null then
    raise exception '제출한 답안은 바꿀 수 없습니다.';
  end if;
  if p_choice is null or p_choice not between 1 and 4 then
    raise exception '선택지 번호는 1~4 가운데 하나여야 합니다.';
  end if;

  -- 그 응시에 나온 문항인지는 외래 키(qz_attempt_items)가 검사함(S-19)
  insert into public.qz_responses (attempt_id, question_id, choice, updated_at)
  values (p_attempt_id, p_question_id, p_choice, now())
  on conflict (attempt_id, question_id) do update
    set choice = excluded.choice,
        updated_at = excluded.updated_at;
end;
$$;

-- 제출(R-21~R-26, D-09, D-17)
-- p_answers: {"문항 id": 선택지 번호(1~4), ...} 꼴의 jsonb. 없으면 null.
-- 돌려주는 것은 점수와 지각 여부뿐임(문항별 정오는 돌려주지 않음, R-38)
create function public.qz_submit_attempt(p_attempt_id uuid, p_answers jsonb)
returns table (score integer, is_late boolean)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_started_at timestamptz;
  v_submitted_at timestamptz;
  v_answer record;
  v_correct integer;
  v_score integer;
  v_is_late boolean;
begin
  -- 같은 응시의 동시 제출을 막으려고 행을 잠금
  select a.started_at, a.submitted_at into v_started_at, v_submitted_at
  from public.qz_attempts a
  where a.id = p_attempt_id and a.player_id = auth.uid()
  for update;

  if v_started_at is null then
    raise exception '자기 응시만 제출할 수 있습니다.';
  end if;
  if v_submitted_at is not null then
    raise exception '이미 제출한 응시입니다.';
  end if;

  if p_answers is not null then
    if jsonb_typeof(p_answers) <> 'object' then
      raise exception '답안 형식이 올바르지 않습니다.';
    end if;
    for v_answer in select key, value from jsonb_each_text(p_answers) loop
      perform public.qz_save_response(p_attempt_id, v_answer.key::uuid, v_answer.value::smallint);
    end loop;
  end if;

  -- 답하지 않은 문항은 틀린 것으로 셈
  select count(*) into v_correct
  from public.qz_responses r
  join public.qz_questions q on q.id = r.question_id
  where r.attempt_id = p_attempt_id and r.choice = q.correct_choice;

  -- 제한 시간(5분)이 지나면 0점. 판정은 DB의 now()로만 함
  update public.qz_attempts a
  set submitted_at = now(),
      score = case when now() - a.started_at > interval '5 minutes' then 0 else v_correct end
  where a.id = p_attempt_id
  returning a.score, a.is_late into v_score, v_is_late;

  score := v_score;
  is_late := v_is_late;
  return next;
end;
$$;

-- 화면 이탈 기록(R-30, S-17): 자기 응시, 제출 전에 1씩만 늘림
create function public.qz_record_leave(p_attempt_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  update public.qz_attempts a
  set leave_count = a.leave_count + 1
  where a.id = p_attempt_id
    and a.player_id = auth.uid()
    and a.submitted_at is null
  returning a.leave_count into v_count;

  if v_count is null then
    raise exception '자기의 제출 전 응시만 기록할 수 있습니다.';
  end if;

  return v_count;
end;
$$;

-- 내 답안(R-35, R-38, R-39, R-40, D-11)
-- 정답 공개 시각(ends_at + 5분) 전에는 correct_choice와 is_correct를 null로 돌려줌
create function public.qz_my_answers(p_contest_id uuid)
returns table (
  question_position smallint,
  question_id uuid,
  body text,
  choices text[],
  my_choice smallint,
  correct_choice smallint,
  is_correct boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_released boolean;
begin
  select now() >= c.ends_at + interval '5 minutes' into v_released
  from public.qz_contests c
  where c.id = p_contest_id;

  return query
    select i.position,
           q.id,
           q.body,
           q.choices,
           r.choice,
           case when v_released then q.correct_choice end,
           case when v_released then r.choice is not distinct from q.correct_choice end
    from public.qz_attempts a
    join public.qz_attempt_items i on i.attempt_id = a.id
    join public.qz_questions q on q.id = i.question_id
    left join public.qz_responses r
      on r.attempt_id = i.attempt_id and r.question_id = i.question_id
    where a.contest_id = p_contest_id
      and a.player_id = auth.uid()
    order by i.position;
end;
$$;

-- 순위표(R-27, R-28, R-42~R-45, D-12, D-13). 외부인도 실행함
-- 돌려주는 열은 순위, 이름, 점수, 풀이 시간(초)뿐임
create function public.qz_leaderboard(p_contest_id uuid)
returns table (rank bigint, display_name text, score integer, elapsed_seconds integer)
language sql
stable
security definer
set search_path = ''
as $$
  select rank() over (order by t.score desc, t.elapsed_seconds asc),
         t.display_name,
         t.score,
         t.elapsed_seconds
  from (
    select p.display_name,
           a.score,
           floor(extract(epoch from a.submitted_at - a.started_at))::integer as elapsed_seconds,
           a.submitted_at
    from public.qz_attempts a
    join public.qz_profiles p on p.user_id = a.player_id
    where a.contest_id = p_contest_id
      and a.submitted_at is not null
      and not a.is_late
  ) as t
  order by 1, t.submitted_at;
$$;

-- 실행 권한(3.3절): 기본으로 public에 열리는 실행 권한을 회수한 뒤 다시 줌
revoke execute on function
  public.qz_create_profile(text, text),
  public.qz_create_contest(text, timestamptz, timestamptz),
  public.qz_save_source(uuid, text),
  public.qz_save_question(uuid, uuid, text, text[], smallint, text, text, text, text),
  public.qz_approve_question(uuid),
  public.qz_setter_questions(uuid),
  public.qz_get_source(uuid),
  public.qz_attempt_list(uuid),
  public.qz_start_attempt(uuid),
  public.qz_save_response(uuid, uuid, smallint),
  public.qz_submit_attempt(uuid, jsonb),
  public.qz_record_leave(uuid),
  public.qz_my_answers(uuid),
  public.qz_leaderboard(uuid)
from public, anon, authenticated;

grant execute on function
  public.qz_create_profile(text, text),
  public.qz_create_contest(text, timestamptz, timestamptz),
  public.qz_save_source(uuid, text),
  public.qz_save_question(uuid, uuid, text, text[], smallint, text, text, text, text),
  public.qz_approve_question(uuid),
  public.qz_setter_questions(uuid),
  public.qz_get_source(uuid),
  public.qz_attempt_list(uuid),
  public.qz_start_attempt(uuid),
  public.qz_save_response(uuid, uuid, smallint),
  public.qz_submit_attempt(uuid, jsonb),
  public.qz_record_leave(uuid),
  public.qz_my_answers(uuid),
  public.qz_leaderboard(uuid)
to authenticated;

-- 순위표만 외부인도 실행함(R-45)
grant execute on function public.qz_leaderboard(uuid) to anon;
