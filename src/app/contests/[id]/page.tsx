// 2026-12-06 16:15 KST
// 대회 화면: 이름, 시작 시각, 종료 시각(한국 시각). 그 대회의 출제자에게는 출제 영역을 보여 준다(DESIGN 6.1절).
// 순위표와 응시자 영역은 4단계에서 더한다.
import { notFound } from "next/navigation";
import { getViewer } from "@/lib/profile";
import SetterArea, { type SetterQuestion } from "./setter-area";

const kst = new Intl.DateTimeFormat("ko-KR", {
  timeZone: "Asia/Seoul",
  dateStyle: "medium",
  timeStyle: "short",
});

type Contest = { id: string; title: string; starts_at: string; ends_at: string; setter_id?: string };

export default async function ContestPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  // 로그인했는데 프로필이 없으면 /onboarding으로 보낸다(D-08).
  const { supabase, user } = await getViewer();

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
  if (isOwner) {
    const [sourceRes, questionsRes] = await Promise.all([
      supabase.rpc("qz_get_source", { p_contest_id: contest.id }),
      supabase.rpc("qz_setter_questions", { p_contest_id: contest.id }),
    ]);
    if (sourceRes.error) throw sourceRes.error;
    if (questionsRes.error) throw questionsRes.error;
    source = sourceRes.data ?? "";
    questions = questionsRes.data ?? [];
  }

  return (
    <>
      <h1>{contest.title}</h1>
      <p>
        시작 {kst.format(new Date(contest.starts_at))} ~ 종료 {kst.format(new Date(contest.ends_at))}
      </p>

      {isOwner && <SetterArea contestId={contest.id} savedSource={source} questions={questions} />}
    </>
  );
}
