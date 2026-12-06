-- 2026-12-05 18:58 KST
-- 2단계 1/4: 표 7개와 제약, 생성 열 is_late, RLS 켜기, 표 권한 회수
-- 근거: docs/DESIGN.md 2.1절, 3장 첫머리

-- 사용자의 이름과 역할
create table public.qz_profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null
    check (char_length(display_name) between 1 and 20 and position('@' in display_name) = 0),
  role text not null check (role in ('setter', 'player')),
  created_at timestamptz default now()
);

-- 대회
create table public.qz_contests (
  id uuid primary key default gen_random_uuid(),
  setter_id uuid not null references public.qz_profiles (user_id),
  title text not null check (char_length(title) between 1 and 100),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_at timestamptz default now(),
  -- R-14: 대회 길이 6분 이상 24시간 이하
  check (ends_at - starts_at between interval '6 minutes' and interval '24 hours')
);

-- 대회의 자료(외부인이 읽는 qz_contests와 떼어 둠)
create table public.qz_contest_sources (
  contest_id uuid primary key references public.qz_contests (id) on delete cascade,
  source_text text not null default '' check (char_length(source_text) <= 50000),
  updated_at timestamptz default now()
);

-- 문항
create table public.qz_questions (
  id uuid primary key default gen_random_uuid(),
  contest_id uuid not null references public.qz_contests (id),
  body text not null check (char_length(body) between 1 and 1000),
  -- 1차원 배열, 4개, 빈 값(null) 없음
  choices text[] not null
    check (array_ndims(choices) = 1 and array_length(choices, 1) = 4
           and array_position(choices, null) is null),
  correct_choice smallint not null check (correct_choice between 1 and 4),
  approved boolean not null default false,
  criterion text not null default '',
  evidence text not null default '',
  evidence_source text not null default '',
  origin text check (origin in ('manual', 'ai')),
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- 응시
create table public.qz_attempts (
  id uuid primary key default gen_random_uuid(),
  contest_id uuid not null references public.qz_contests (id),
  player_id uuid not null references public.qz_profiles (user_id),
  started_at timestamptz not null default now(),
  submitted_at timestamptz,
  score integer check (score >= 0),
  leave_count integer not null default 0 check (leave_count >= 0),
  -- D-09: 정확히 5분은 제한 시간 안
  is_late boolean generated always as (submitted_at - started_at > interval '5 minutes') stored,
  -- R-18: 한 대회에 한 번만 응시
  unique (contest_id, player_id)
);

-- 응시마다 섞은 문항 순서와 선택지 순서(D-15)
create table public.qz_attempt_items (
  attempt_id uuid not null references public.qz_attempts (id),
  question_id uuid not null references public.qz_questions (id),
  position smallint not null check (position >= 1),
  -- 1~4를 한 번씩 담은 순서
  choice_order smallint[] not null
    check (array_ndims(choice_order) = 1 and array_length(choice_order, 1) = 4
           and choice_order @> '{1,2,3,4}'::smallint[]),
  primary key (attempt_id, question_id),
  unique (attempt_id, position)
);

-- 답안
create table public.qz_responses (
  attempt_id uuid not null,
  question_id uuid not null,
  choice smallint not null check (choice between 1 and 4),
  updated_at timestamptz default now(),
  primary key (attempt_id, question_id),
  -- S-19: 그 응시에 나온 문항에만 답할 수 있음
  foreign key (attempt_id, question_id)
    references public.qz_attempt_items (attempt_id, question_id)
);

-- 모든 qz_ 표에 RLS를 켬
alter table public.qz_profiles        enable row level security;
alter table public.qz_contests        enable row level security;
alter table public.qz_contest_sources enable row level security;
alter table public.qz_questions       enable row level security;
alter table public.qz_attempts        enable row level security;
alter table public.qz_attempt_items   enable row level security;
alter table public.qz_responses       enable row level security;

-- Supabase가 새 표에 기본으로 주는 권한을 같은 파일에서 바로 회수함(DESIGN 1.3절, 3장)
-- 읽기 권한은 다음 파일(02_grants_rls)에서 필요한 것만 다시 줌
revoke all on table
  public.qz_profiles,
  public.qz_contests,
  public.qz_contest_sources,
  public.qz_questions,
  public.qz_attempts,
  public.qz_attempt_items,
  public.qz_responses
from public, anon, authenticated;
