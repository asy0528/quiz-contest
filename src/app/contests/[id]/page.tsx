// 2026-12-06 16:15 KST
// 대회 화면: 이름, 시작 시각, 종료 시각(한국 시각). 그 대회의 출제자에게는 출제 영역을 보여 준다(DESIGN 6.1절).
// 응시자에게는 응시자 영역(응시 시작, 이어 풀기, 제출 뒤 내 답안)을 보여 준다. 출제자는 어느 대회에도 응시하지 않으므로 보이지 않는다(D-07).
// 순위표는 외부인을 포함해 모두에게 보이고(D-12), 그 대회의 출제자에게는 응시 목록도 보여 준다.
import Link from "next/link";
import { notFound } from "next/navigation";
import { getViewer } from "@/lib/profile";
import AttemptList, { type AttemptListRow } from "./attempt-list";
import Leaderboard, { type LeaderboardRow } from "./leaderboard";
import MyAnswers, { type MyAnswerRow } from "./my-answers";
import SetterArea, { type SetterQuestion } from "./setter-area";
import StartAttempt from "./start-attempt";

const kst = new Intl.DateTimeFormat("ko-KR", {
  timeZone: "Asia/Seoul",
  dateStyle: "medium",
  timeStyle: "short",
});

type Contest = { id: string; title: string; starts_at: string; ends_at: string; setter_id?: string };
type Attempt = { id: string; submitted_at: string | null; score: number | null; is_late: boolean | null };

export default async function ContestPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  // 로그인했는데 프로필이 없으면 /onboarding으로 보낸다(D-08).
  const { supabase, user, profile } = await getViewer();

  // 외부인(anon)은 열 4개에만 읽기 권한이 있어, 로그인한 사용자일 때만 setter_id를 함께 읽는다.
  const columns = user ? "id, title, starts_at, ends_at, setter_id" : "id, title, starts_at, ends_at";
  const { data: contest, error } = await supabase
    .from("qz_contests")
    .select(columns)
    .eq("id", id)
    .maybeSingle()
    .overrideTypes<Contest, { merge: false }>();
  // 22P02: 주소의 대회 번호가 uuid 형식이 아님
  if (error && error.code !== "22P02") throw error;
  if (!contest) notFound();

  const isOwner = !!user && contest.setter_id === user.id;

  // 출제자용 데이터는 정답과 근거가 들어 있어 DB 함수로만 읽는다(DESIGN 4장).
  let source = "";
  let questions: SetterQuestion[] = [];
  let attemptList: AttemptListRow[] = [];
  if (isOwner) {
    const [sourceRes, questionsRes, attemptListRes] = await Promise.all([
      supabase.rpc("qz_get_source", { p_contest_id: contest.id }),
      supabase.rpc("qz_setter_questions", { p_contest_id: contest.id }),
      supabase.rpc("qz_attempt_list", { p_contest_id: contest.id }),
    ]);
    if (sourceRes.error) throw sourceRes.error;
    if (questionsRes.error) throw questionsRes.error;
    if (attemptListRes.error) throw attemptListRes.error;
    source = sourceRes.data ?? "";
    questions = questionsRes.data ?? [];
    attemptList = attemptListRes.data ?? [];
  }

  // 순위표는 외부인도 실행할 수 있는 함수로 읽는다(DESIGN 3.3절).
  const { data: leaderboard, error: leaderboardError } = await supabase
    .rpc("qz_leaderboard", { p_contest_id: contest.id });
  if (leaderboardError) throw leaderboardError;

  // 응시자의 이 대회 응시. RLS로 자기 응시만 읽힌다.
  const isPlayer = profile?.role === "player";
  let attempt: Attempt | null = null;
  if (isPlayer) {
    const { data, error: attemptError } = await supabase
      .from("qz_attempts")
      .select("id, submitted_at, score, is_late")
      .eq("contest_id", contest.id)
      .eq("player_id", user!.id)
      .maybeSingle();
    if (attemptError) throw attemptError;
    attempt = data;
  }

  // 제출한 뒤에만 내 답안을 읽는다. 정답과 정오는 공개 시각 전에는 함수가 null로 돌려준다(DESIGN 4장).
  const submitted = !!attempt && attempt.submitted_at !== null;
  let myAnswers: MyAnswerRow[] = [];
  if (submitted) {
    const { data, error: myAnswersError } = await supabase
      .rpc("qz_my_answers", { p_contest_id: contest.id });
    if (myAnswersError) throw myAnswersError;
    myAnswers = (data ?? []) as MyAnswerRow[];
  }

  return (
    <>
      <h1>{contest.title}</h1>
      <p>
        시작 {kst.format(new Date(contest.starts_at))} ~ 종료 {kst.format(new Date(contest.ends_at))}
      </p>

      {isPlayer && (
        <section>
          <h2>응시</h2>
          {!attempt && <StartAttempt contestId={contest.id} />}
          {/* 제출하기 전이면 5분이 지나도, 종료 시각이 지나도 이어 풀 수 있다(DESIGN 7.1절). start-attempt를 붙이지 않는다(공고 2.6.6항). */}
          {attempt && attempt.submitted_at === null && (
            <p>
              <Link href={`/contests/${contest.id}/attempt`}>이어 풀기</Link>
            </p>
          )}
          {attempt && submitted && (
            <>
              <MyAnswers rows={myAnswers} score={attempt.score ?? 0} isLate={attempt.is_late === true} />
              {/* 공개 전 안내는 my-answers 밖에 둔다. */}
              {myAnswers.some((r) => r.correct_choice === null) && (
                <p>문항별 결과는 종료 시각 5분 뒤부터 내 답안에 함께 나옵니다.</p>
              )}
            </>
          )}
        </section>
      )}

      <Leaderboard rows={(leaderboard ?? []) as LeaderboardRow[]} />

      {isOwner && (
        <>
          <SetterArea contestId={contest.id} savedSource={source} questions={questions} />
          <AttemptList rows={attemptList} />
        </>
      )}
    </>
  );
}
