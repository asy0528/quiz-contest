// 2026-12-07 20:25 KST
// AI 초안 경로(DESIGN 7.3절). 로그인과 대회 주인을 확인한 뒤에만 OpenRouter를 부른다(S-22).
// 주인 확인은 qz_get_source가, 시작 전인지와 형식은 qz_save_source, qz_save_question이 검사한다.
// 응답 본문의 result는 화면의 data-testid="result"에 그대로 보인다(「막힘」, 「실패」로 시작).
import { draftQuestions } from "@/lib/ai-draft";
import { blockedText } from "@/lib/db-error";
import { allowedOrigin } from "@/lib/origin";
import { createClient } from "@/lib/supabase/server";

// 모델 2개를 20초씩 차례로 부르면 40초 남짓 걸리므로 함수 실행 시간을 60초로 둔다(DESIGN 7.3절).
export const maxDuration = 60;

const FAIL = "실패: AI 초안을 만들지 못했습니다. 아래 칸에 문항을 직접 입력해 주세요.";

function blocked(message: string, status: number) {
  return Response.json({ result: `막힘: ${message}`, notice: "" }, { status });
}

export async function POST(request: Request, { params }: { params: Promise<{ id: string }> }) {
  if (!allowedOrigin(request)) return blocked("허용하지 않은 출처입니다.", 403);

  const { id } = await params;
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return blocked("로그인해야 AI 초안을 만들 수 있습니다.", 401);

  // 요청 본문의 sourceText: 화면의 source-text 칸 값. 없거나 문자열이 아니면 빈 글로 본다.
  let sourceText = "";
  try {
    const body: unknown = await request.json();
    const value = (body as { sourceText?: unknown })?.sourceText;
    if (typeof value === "string") sourceText = value;
  } catch {
    // 본문이 없거나 JSON이 아니면 저장된 자료만 쓴다.
  }

  // 주인이 아니면 qz_get_source가 거부한다. 이 검사를 지나야 모델을 부른다.
  const { data: saved, error: readError } = await supabase.rpc("qz_get_source", { p_contest_id: id });
  if (readError) return Response.json({ result: blockedText(readError), notice: "" }, { status: 403 });

  // 시작한 대회면 모델을 부르지 않고 막는다(리뷰 지적 1). 서버 시각으로 미리 거르는 것이고,
  // 최종 판정은 지금처럼 qz_save_source, qz_save_question이 DB의 now()로 한다.
  const { data: contest, error: contestError } = await supabase
    .from("qz_contests")
    .select("starts_at")
    .eq("id", id)
    .single();
  if (contestError) return Response.json({ result: blockedText(contestError), notice: "" }, { status: 400 });
  if (new Date(contest.starts_at).getTime() <= Date.now()) {
    return blocked("시작한 대회에는 초안을 만들 수 없습니다.", 400);
  }

  // D-01 안전장치: 칸의 값이 비어 있지 않고 저장된 자료와 다르면 먼저 저장한다(question-save와 같음).
  let source: string = saved ?? "";
  let sourceSaved = false;
  if (sourceText.trim() !== "" && sourceText !== source) {
    const { error: saveError } = await supabase.rpc("qz_save_source", { p_contest_id: id, p_text: sourceText });
    if (saveError) return Response.json({ result: blockedText(saveError), notice: "" }, { status: 400 });
    source = sourceText;
    sourceSaved = true;
  }
  // 자료를 먼저 저장한 뒤 실패하면 그 사실을 알린다(리뷰 지적 4).
  const savedNotice = sourceSaved ? "자료는 저장했습니다." : "";
  if (source.trim() === "") {
    return Response.json(
      { result: "실패: 자료가 비어 있어 AI 초안을 만들지 못했습니다. 자료를 넣거나 아래 칸에 문항을 직접 입력해 주세요.", notice: "" },
      { status: 400 },
    );
  }

  const questions = await draftQuestions(source);
  if (!questions) return Response.json({ result: FAIL, notice: savedNotice }, { status: 502 });

  // 승인하지 않은 초안으로만 저장한다(R-11). 승인 조건은 승인할 때 트리거가 검사한다(R-52).
  let count = 0;
  for (const q of questions) {
    const { error } = await supabase.rpc("qz_save_question", {
      p_contest_id: id,
      p_question_id: null,
      p_body: q.body,
      p_choices: q.choices,
      p_correct: q.correct,
      p_criterion: q.criterion,
      p_evidence: q.evidence,
      p_evidence_source: q.evidenceSource,
      p_origin: "ai",
    });
    if (error) {
      const notice = [savedNotice, count > 0 ? `만든 초안 ${count}개를 저장한 뒤 멈췄습니다.` : ""]
        .filter((s) => s !== "")
        .join(" ");
      return Response.json({ result: blockedText(error), notice }, { status: 400 });
    }
    count += 1;
  }

  return Response.json({
    result: "",
    notice: `만든 초안 ${count}개. 아래 초안 목록에서 근거와 출처를 확인하고 고친 뒤 승인해 주세요.`,
  });
}
