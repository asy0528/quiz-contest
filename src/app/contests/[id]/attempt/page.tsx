// 2026-12-07 18:18 KST
// 응시 화면: 그 응시의 문항 전체를 한 화면에, 응시를 시작할 때 섞은 순서대로 보여 준다(공고 2.6.6항, D-15).
// 문항, 선택지, 고른 답은 RLS를 거쳐 읽는다. 정답 열은 읽을 권한이 없으므로 이 화면으로 정답이 나가지 않는다(DESIGN 5장).
// 5분이 지난 뒤 다시 들어와도 문항과 선택지를 숨기지 않는다(공고 2.2절 5번, DESIGN 7.1절).
import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { getViewer } from "@/lib/profile";
import AttemptForm, { type AttemptItem } from "./attempt-form";
import { submittedText } from "./result-text";

type Attempt = {
  id: string;
  started_at: string;
  submitted_at: string | null;
  score: number | null;
  is_late: boolean | null;
  leave_count: number;
};

export default async function AttemptPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const { supabase, user } = await getViewer();
  if (!user) redirect("/login");

  const { data: contest, error } = await supabase
    .from("qz_contests")
    .select("id, title")
    .eq("id", id)
    .maybeSingle();
  // 22P02: 주소의 대회 번호가 uuid 형식이 아님
  if (error && error.code !== "22P02") throw error;
  if (!contest) notFound();

  const { data: attempt, error: attemptError } = await supabase
    .from("qz_attempts")
    .select("id, started_at, submitted_at, score, is_late, leave_count")
    .eq("contest_id", contest.id)
    .eq("player_id", user.id)
    .maybeSingle()
    .overrideTypes<Attempt, { merge: false }>();
  if (attemptError) throw attemptError;

  const back = (
    <p>
      <Link href={`/contests/${contest.id}`}>대회 화면으로</Link>
    </p>
  );

  if (!attempt) {
    return (
      <>
        {back}
        <h1>{contest.title}</h1>
        <p>이 대회에 응시를 시작하지 않았습니다. 대회 화면에서 응시를 시작해 주세요.</p>
      </>
    );
  }

  const [itemsRes, responsesRes] = await Promise.all([
    supabase
      .from("qz_attempt_items")
      .select("question_id, position, choice_order")
      .eq("attempt_id", attempt.id)
      .order("position"),
    supabase.from("qz_responses").select("question_id, choice").eq("attempt_id", attempt.id),
  ]);
  if (itemsRes.error) throw itemsRes.error;
  if (responsesRes.error) throw responsesRes.error;

  // 열 권한 안의 열만 나열한다(correct_choice 등은 요청하면 42501로 거절됨).
  const { data: questions, error: questionsError } = await supabase
    .from("qz_questions")
    .select("id, body, choices")
    .in(
      "id",
      itemsRes.data.map((i) => i.question_id),
    );
  if (questionsError) throw questionsError;
  const byId = new Map(questions.map((q) => [q.id, q]));

  const items: AttemptItem[] = itemsRes.data.map((item) => {
    const q = byId.get(item.question_id);
    return {
      questionId: item.question_id,
      position: item.position,
      body: q?.body ?? "",
      // choice_order는 화면에 보일 순서의 섞기 전 번호(예: {3,1,4,2})
      choices: (item.choice_order as number[]).map((n) => ({ value: n, text: q?.choices[n - 1] ?? "" })),
    };
  });

  const saved: Record<string, number> = {};
  for (const r of responsesRes.data) saved[r.question_id] = r.choice;

  const submitted = attempt.submitted_at !== null;

  return (
    <>
      {back}
      <h1>{contest.title}</h1>
      <AttemptForm
        attemptId={attempt.id}
        items={items}
        savedAnswers={saved}
        // 남은 시간 표시용(판정에는 쓰지 않음). 서버 시각과 브라우저 시계의 차이를 보정한다(DESIGN 7.1절).
        deadline={new Date(attempt.started_at).getTime() + 5 * 60 * 1000}
        serverNow={Date.now()}
        submitted={submitted}
        initialResult={submitted ? submittedText(attempt.is_late === true, attempt.score ?? 0) : ""}
        initialLeaveCount={attempt.leave_count}
      />
    </>
  );
}
