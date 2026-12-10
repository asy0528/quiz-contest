-- 2026-12-10 12:42 KST
-- 마감 판의 DB 정의(공고 2.7.2항, PRD R-84)
--
-- 만든 방법: 클로드가 Supabase MCP(execute_sql)로 지금 DB의 카탈로그를 읽기만 하는 조회로 내보냈다.
--   표: pg_attribute, pg_attrdef, pg_constraint(pg_get_constraintdef)
--   RLS: pg_class.relrowsecurity
--   표 권한과 열 권한: pg_class.relacl, pg_attribute.attacl(anon, authenticated, public만)
--   정책: pg_policies
--   함수: pg_get_functiondef, 실행 권한은 pg_proc.proacl(anon, authenticated, public만)
--   트리거: pg_get_triggerdef
-- 표와 제약, 정책, 함수, 트리거는 조회 결과를 그대로 옮겼다. DB에서 같은 조회로 만든 문자열과 md5가 같다
--   (docs/test-results/2026-12-10-stage-7.md).
-- RLS 켜기 문, 표 권한과 열 권한, 함수 실행 권한(revoke, grant), set search_path 문은 조회 목록을 보고
--   클로드가 적었다(md5로 비교하지 않음). 권한은 지금 DB에 남은 권한과 같아지도록 revoke 뒤 grant로 적었다.
--   절 제목 주석도 클로드가 더했다.
-- 카탈로그 출력은 public 스키마 이름을 생략한 곳이 있다(외래 키, 트리거의 함수, 함수 인자 형식).
-- 그래서 아래에서 search_path를 public으로 정한다.
-- 같은 내용을 만든 마이그레이션은 supabase/migrations/의 파일 4개다.
--
-- 개수: 표 7, 정책 7, 함수 21, 트리거 5

set search_path = public;

-- =====================================================================
-- 1. 표와 제약
-- =====================================================================

create table public.qz_profiles (
  user_id uuid not null,
  display_name text not null,
  role text not null,
  created_at timestamp with time zone default now(),
  constraint qz_profiles_pkey PRIMARY KEY (user_id),
  constraint qz_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE,
  constraint qz_profiles_display_name_check CHECK ((((char_length(display_name) >= 1) AND (char_length(display_name) <= 20)) AND (POSITION(('@'::text) IN (display_name)) = 0))),
  constraint qz_profiles_role_check CHECK ((role = ANY (ARRAY['setter'::text, 'player'::text])))
);

create table public.qz_contests (
  id uuid default gen_random_uuid() not null,
  setter_id uuid not null,
  title text not null,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone not null,
  created_at timestamp with time zone default now(),
  constraint qz_contests_pkey PRIMARY KEY (id),
  constraint qz_contests_setter_id_fkey FOREIGN KEY (setter_id) REFERENCES qz_profiles(user_id),
  constraint qz_contests_check CHECK ((((ends_at - starts_at) >= '00:06:00'::interval) AND ((ends_at - starts_at) <= '24:00:00'::interval))),
  constraint qz_contests_title_check CHECK (((char_length(title) >= 1) AND (char_length(title) <= 100)))
);

create table public.qz_contest_sources (
  contest_id uuid not null,
  source_text text default ''::text not null,
  updated_at timestamp with time zone default now(),
  constraint qz_contest_sources_pkey PRIMARY KEY (contest_id),
  constraint qz_contest_sources_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE,
  constraint qz_contest_sources_source_text_check CHECK ((char_length(source_text) <= 50000))
);

create table public.qz_questions (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  body text not null,
  choices text[] not null,
  correct_choice smallint not null,
  approved boolean default false not null,
  criterion text default ''::text not null,
  evidence text default ''::text not null,
  evidence_source text default ''::text not null,
  origin text,
  created_at timestamp with time zone default now(),
  updated_at timestamp with time zone default now(),
  constraint qz_questions_pkey PRIMARY KEY (id),
  constraint qz_questions_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id),
  constraint qz_questions_body_check CHECK (((char_length(body) >= 1) AND (char_length(body) <= 1000))),
  constraint qz_questions_choices_check CHECK (((array_ndims(choices) = 1) AND (array_length(choices, 1) = 4) AND (array_position(choices, NULL::text) IS NULL))),
  constraint qz_questions_correct_choice_check CHECK (((correct_choice >= 1) AND (correct_choice <= 4))),
  constraint qz_questions_origin_check CHECK ((origin = ANY (ARRAY['manual'::text, 'ai'::text])))
);

create table public.qz_attempts (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  player_id uuid not null,
  started_at timestamp with time zone default now() not null,
  submitted_at timestamp with time zone,
  score integer,
  leave_count integer default 0 not null,
  is_late boolean generated always as (((submitted_at - started_at) > '00:05:00'::interval)) stored,
  constraint qz_attempts_pkey PRIMARY KEY (id),
  constraint qz_attempts_contest_id_player_id_key UNIQUE (contest_id, player_id),
  constraint qz_attempts_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id),
  constraint qz_attempts_player_id_fkey FOREIGN KEY (player_id) REFERENCES qz_profiles(user_id),
  constraint qz_attempts_leave_count_check CHECK ((leave_count >= 0)),
  constraint qz_attempts_score_check CHECK ((score >= 0))
);

create table public.qz_attempt_items (
  attempt_id uuid not null,
  question_id uuid not null,
  "position" smallint not null,
  choice_order smallint[] not null,
  constraint qz_attempt_items_pkey PRIMARY KEY (attempt_id, question_id),
  constraint qz_attempt_items_attempt_id_position_key UNIQUE (attempt_id, "position"),
  constraint qz_attempt_items_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES qz_attempts(id),
  constraint qz_attempt_items_question_id_fkey FOREIGN KEY (question_id) REFERENCES qz_questions(id),
  constraint qz_attempt_items_choice_order_check CHECK (((array_ndims(choice_order) = 1) AND (array_length(choice_order, 1) = 4) AND (choice_order @> '{1,2,3,4}'::smallint[]))),
  constraint qz_attempt_items_position_check CHECK (("position" >= 1))
);

create table public.qz_responses (
  attempt_id uuid not null,
  question_id uuid not null,
  choice smallint not null,
  updated_at timestamp with time zone default now(),
  constraint qz_responses_pkey PRIMARY KEY (attempt_id, question_id),
  constraint qz_responses_attempt_id_question_id_fkey FOREIGN KEY (attempt_id, question_id) REFERENCES qz_attempt_items(attempt_id, question_id),
  constraint qz_responses_choice_check CHECK (((choice >= 1) AND (choice <= 4)))
);

-- 제약이 만든 인덱스 밖의 인덱스: 없음

-- =====================================================================
-- 2. RLS(7개 표 모두 켜짐, force는 꺼짐)
-- =====================================================================

alter table public.qz_profiles enable row level security;
alter table public.qz_contests enable row level security;
alter table public.qz_contest_sources enable row level security;
alter table public.qz_questions enable row level security;
alter table public.qz_attempts enable row level security;
alter table public.qz_attempt_items enable row level security;
alter table public.qz_responses enable row level security;

-- =====================================================================
-- 3. 표 권한과 열 권한(anon, authenticated, public)
--    쓰기 권한(insert, update, delete)은 어느 표에도 없다. 쓰기는 5절의 함수로만 한다.
-- =====================================================================

revoke all on table
  public.qz_profiles,
  public.qz_contests,
  public.qz_contest_sources,
  public.qz_questions,
  public.qz_attempts,
  public.qz_attempt_items,
  public.qz_responses
from public, anon, authenticated;

grant select on public.qz_profiles to authenticated;
grant select on public.qz_contests to authenticated;
grant select (id, title, starts_at, ends_at) on public.qz_contests to anon;
grant select (id, contest_id, body, choices, approved, origin, created_at) on public.qz_questions to authenticated;
grant select on public.qz_attempts to authenticated;
grant select on public.qz_attempt_items to authenticated;
grant select on public.qz_responses to authenticated;
-- qz_contest_sources: 권한 없음

-- =====================================================================
-- 4. 정책(모두 select용)
-- =====================================================================

create policy qz_attempt_items_select_own on public.qz_attempt_items
  as permissive for select to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_attempts a
  WHERE ((a.id = qz_attempt_items.attempt_id) AND (a.player_id = auth.uid())))));

create policy qz_attempts_select_own on public.qz_attempts
  as permissive for select to authenticated
  using ((player_id = auth.uid()));

create policy qz_contests_select_all on public.qz_contests
  as permissive for select to anon, authenticated
  using (true);

create policy qz_profiles_select_own on public.qz_profiles
  as permissive for select to authenticated
  using ((user_id = auth.uid()));

create policy qz_questions_select_player on public.qz_questions
  as permissive for select to authenticated
  using ((approved AND (EXISTS ( SELECT 1
   FROM qz_attempts a
  WHERE ((a.contest_id = qz_questions.contest_id) AND (a.player_id = auth.uid()))))));

create policy qz_questions_select_setter on public.qz_questions
  as permissive for select to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_questions.contest_id) AND (c.setter_id = auth.uid())))));

create policy qz_responses_select_own on public.qz_responses
  as permissive for select to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_attempts a
  WHERE ((a.id = qz_responses.attempt_id) AND (a.player_id = auth.uid())))));

-- =====================================================================
-- 5. 함수(21개, 만든 순서)
--    앞의 7개는 트리거와 승인 검사용 내부 함수, 뒤의 14개는 앱이 부르는 함수(security definer)
-- =====================================================================

CREATE OR REPLACE FUNCTION public.qz_norm(s text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select btrim(regexp_replace(coalesce(s, ''), '\s+', ' ', 'g'));
$function$
;

CREATE OR REPLACE FUNCTION public.qz_approval_problem(q qz_questions)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  v_source text;
  v_choices text[];
begin
  select s.source_text into v_source
  from public.qz_contest_sources s
  where s.contest_id = q.contest_id;

  -- R-54, D-02: 근거 문장이 자료에 있음(자료가 없거나 비면 막힘)
  if public.qz_norm(q.evidence) = ''
     or position(public.qz_norm(q.evidence) in public.qz_norm(v_source)) = 0 then
    return '근거 문장이 자료에 없습니다.';
  end if;

  -- R-55, D-20: 근거의 출처가 있음
  if public.qz_norm(q.evidence_source) = '' then
    return '근거의 출처를 적어야 합니다.';
  end if;

  -- R-53, D-03, D-04: 본문과 선택지 4개에 최상급 표현이 있으면 판단 기준이 있음
  if (q.body || ' ' || array_to_string(q.choices, ' ')) ~ '가장|최초|최고|제일|최대|최소'
     and public.qz_norm(q.criterion) = '' then
    return '최상급 표현이 있는 문항은 판단 기준을 적어야 합니다.';
  end if;

  -- R-56, D-05: 선택지 4개가 비어 있지 않고 서로 다름(앞뒤 공백, 대소문자 무시)
  select array_agg(lower(public.qz_norm(c))) into v_choices
  from unnest(q.choices) as c;

  if '' = any (v_choices)
     or (select count(distinct x) from unnest(v_choices) as x) <> 4 then
    return '선택지 4개는 비어 있지 않고 서로 달라야 합니다.';
  end if;

  return null;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_profiles_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if new.user_id is distinct from old.user_id or new.role is distinct from old.role then
    raise exception '사용자 번호와 역할은 바꿀 수 없습니다.';
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_contests_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if old.starts_at <= now() then
    raise exception '시작한 대회는 고치거나 지울 수 없습니다.';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_questions_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_contest_id uuid;
  v_starts_at timestamptz;
  v_problem text;
begin
  if tg_op = 'UPDATE' then
    if new.contest_id is distinct from old.contest_id then
      raise exception '문항을 다른 대회로 옮길 수 없습니다.';
    end if;
  end if;

  if tg_op = 'DELETE' then
    v_contest_id := old.contest_id;
  else
    v_contest_id := new.contest_id;
  end if;

  select c.starts_at into v_starts_at
  from public.qz_contests c
  where c.id = v_contest_id;

  if v_starts_at <= now() then
    raise exception '시작한 대회의 문항은 바꿀 수 없습니다.';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;

  if new.approved then
    v_problem := public.qz_approval_problem(new);
    if v_problem is not null then
      raise exception '%', v_problem;
    end if;
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_attempts_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if new.contest_id is distinct from old.contest_id
     or new.player_id is distinct from old.player_id
     or new.started_at is distinct from old.started_at then
    raise exception '응시의 대회, 응시자, 시작 시각은 바꿀 수 없습니다.';
  end if;
  if old.submitted_at is not null then
    raise exception '제출한 응시는 바꿀 수 없습니다.';
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_responses_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    if exists (
      select 1 from public.qz_attempts a
      where a.id = old.attempt_id and a.submitted_at is not null
    ) then
      raise exception '제출한 답안은 바꿀 수 없습니다.';
    end if;
  end if;

  if tg_op in ('INSERT', 'UPDATE') then
    if exists (
      select 1 from public.qz_attempts a
      where a.id = new.attempt_id and a.submitted_at is not null
    ) then
      raise exception '제출한 답안은 바꿀 수 없습니다.';
    end if;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_create_profile(p_role text, p_display_name text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_create_contest(p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_save_source(p_contest_id uuid, p_text text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_save_question(p_contest_id uuid, p_question_id uuid, p_body text, p_choices text[], p_correct smallint, p_criterion text, p_evidence text, p_evidence_source text, p_origin text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_approve_question(p_question_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_setter_questions(p_contest_id uuid)
 RETURNS SETOF qz_questions
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_get_source(p_contest_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_attempt_list(p_contest_id uuid)
 RETURNS TABLE(display_name text, status text, leave_count integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_start_attempt(p_contest_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_save_response(p_attempt_id uuid, p_question_id uuid, p_choice smallint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_submit_attempt(p_attempt_id uuid, p_answers jsonb)
 RETURNS TABLE(score integer, is_late boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_record_leave(p_attempt_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_my_answers(p_contest_id uuid)
 RETURNS TABLE(question_position smallint, question_id uuid, body text, choices text[], my_choice smallint, correct_choice smallint, is_correct boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_leaderboard(p_contest_id uuid)
 RETURNS TABLE(rank bigint, display_name text, score integer, elapsed_seconds integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
;

-- 함수 실행 권한(anon, authenticated, public)
-- 내부 함수 7개: 아무에게도 없음
revoke execute on function
  public.qz_norm(text),
  public.qz_approval_problem(public.qz_questions),
  public.qz_profiles_lock(),
  public.qz_contests_lock(),
  public.qz_questions_guard(),
  public.qz_attempts_lock(),
  public.qz_responses_lock()
from public, anon, authenticated;

-- 앱이 부르는 함수 14개: authenticated만, 순위표는 anon도
revoke execute on function
  public.qz_create_profile(text, text),
  public.qz_create_contest(text, timestamp with time zone, timestamp with time zone),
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
  public.qz_create_contest(text, timestamp with time zone, timestamp with time zone),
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

grant execute on function public.qz_leaderboard(uuid) to anon;

-- =====================================================================
-- 6. 트리거(5개)
-- =====================================================================

CREATE TRIGGER qz_profiles_lock BEFORE UPDATE ON public.qz_profiles FOR EACH ROW EXECUTE FUNCTION qz_profiles_lock();
CREATE TRIGGER qz_contests_lock BEFORE DELETE OR UPDATE ON public.qz_contests FOR EACH ROW EXECUTE FUNCTION qz_contests_lock();
CREATE TRIGGER qz_questions_guard BEFORE INSERT OR DELETE OR UPDATE ON public.qz_questions FOR EACH ROW EXECUTE FUNCTION qz_questions_guard();
CREATE TRIGGER qz_attempts_lock BEFORE UPDATE ON public.qz_attempts FOR EACH ROW EXECUTE FUNCTION qz_attempts_lock();
CREATE TRIGGER qz_responses_lock BEFORE INSERT OR DELETE OR UPDATE ON public.qz_responses FOR EACH ROW EXECUTE FUNCTION qz_responses_lock();
