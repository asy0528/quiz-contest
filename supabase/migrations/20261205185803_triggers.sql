-- 2026-12-05 18:58 KST
-- 2단계 3/4: 승인 조건 검사 함수와 트리거 5개
-- 근거: docs/DESIGN.md 2.3절, 2.4절, 3.3절
-- DB 함수(04_functions)가 1차로 검사하지만, 함수에 실수가 있거나 관리자가 직접 고쳐도
-- 아래 불변 조건은 지켜지게 함.

-- 1. 보조 함수

-- 앞뒤 공백을 지우고, 연속한 공백과 줄바꿈을 공백 하나로 바꿈(D-02)
create function public.qz_norm(s text)
returns text
language sql
immutable
set search_path = ''
as $$
  select btrim(regexp_replace(coalesce(s, ''), '\s+', ' ', 'g'));
$$;

-- 승인 조건(2.4절)을 검사해, 어긴 조건의 까닭을 돌려줌. 모두 지키면 null.
create function public.qz_approval_problem(q public.qz_questions)
returns text
language plpgsql
stable
set search_path = ''
as $$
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
$$;

-- 2. 트리거

-- qz_profiles_lock: user_id, role 변경 거부(R-04, R-46)
create function public.qz_profiles_lock()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.user_id is distinct from old.user_id or new.role is distinct from old.role then
    raise exception '사용자 번호와 역할은 바꿀 수 없습니다.';
  end if;
  return new;
end;
$$;

create trigger qz_profiles_lock
  before update on public.qz_profiles
  for each row execute function public.qz_profiles_lock();

-- qz_contests_lock: 시작한 대회의 수정과 삭제 거부(R-17, D-10)
create function public.qz_contests_lock()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.starts_at <= now() then
    raise exception '시작한 대회는 고치거나 지울 수 없습니다.';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

create trigger qz_contests_lock
  before update or delete on public.qz_contests
  for each row execute function public.qz_contests_lock();

-- qz_questions_guard: 시작한 대회의 문항 추가, 수정, 삭제 거부(R-17)
--                     승인된 행이면 승인 조건 검사(R-52~R-56)
create function public.qz_questions_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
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
$$;

create trigger qz_questions_guard
  before insert or update or delete on public.qz_questions
  for each row execute function public.qz_questions_guard();

-- qz_attempts_lock: 대회, 응시자, 시작 시각 변경과 제출된 응시의 변경 거부(R-19, R-46)
create function public.qz_attempts_lock()
returns trigger
language plpgsql
set search_path = ''
as $$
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
$$;

create trigger qz_attempts_lock
  before update on public.qz_attempts
  for each row execute function public.qz_attempts_lock();

-- qz_responses_lock: 제출된 응시의 답안 추가, 수정, 삭제 거부(R-19)
create function public.qz_responses_lock()
returns trigger
language plpgsql
set search_path = ''
as $$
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
$$;

create trigger qz_responses_lock
  before insert or update or delete on public.qz_responses
  for each row execute function public.qz_responses_lock();

-- 3. 실행 권한: 트리거와 승인 검사용 내부 함수는 누구도 직접 실행하지 못함(3.3절)
revoke execute on function
  public.qz_norm(text),
  public.qz_approval_problem(public.qz_questions),
  public.qz_profiles_lock(),
  public.qz_contests_lock(),
  public.qz_questions_guard(),
  public.qz_attempts_lock(),
  public.qz_responses_lock()
from public, anon, authenticated;
