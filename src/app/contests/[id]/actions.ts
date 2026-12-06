// 2026-12-06 16:15 KST
// 대회 화면 출제 영역의 서버 액션. 검사는 DB 함수가 하고, 거부되면 그 문구를 「막힘: 문구」로 돌려준다(DESIGN 5장).
"use server";

import { refresh } from "next/cache";
import { createClient } from "@/lib/supabase/server";

// result: data-testid="result"에 보일 글(「막힘」, 「실패」로 시작). notice: 성공 안내(표지 없음).
export type ActionResult = { result: string; notice: string };

export async function saveSource(contestId: string, text: string): Promise<ActionResult> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_save_source", { p_contest_id: contestId, p_text: text });
  if (error) return { result: `막힘: ${error.message}`, notice: "" };
  refresh();
  return { result: "", notice: "자료를 저장했습니다." };
}

export type QuestionInput = {
  contestId: string;
  questionId: string | null; // 고치는 초안의 번호. 새 문항이면 null
  sourceText: string; // 저장할 때의 자료 칸 값
  body: string;
  choices: string[];
  correct: string;
  criterion: string;
  evidence: string;
  evidenceSource: string;
};

// 문항을 초안으로 저장한다. 자료 칸 값이 저장된 자료와 다르면 자료를 먼저 저장한다(D-01 안전장치).
// 자료 칸이 비어 있으면(공백만 있어도) 자료는 저장하지 않는다. 자료를 비우는 것은 source-save로만 한다.
export async function saveQuestion(input: QuestionInput): Promise<ActionResult> {
  const supabase = await createClient();

  if (input.sourceText.trim() !== "") {
    const { data: saved, error } = await supabase.rpc("qz_get_source", { p_contest_id: input.contestId });
    if (error) return { result: `막힘: ${error.message}`, notice: "" };
    if (saved !== input.sourceText) {
      const { error: saveError } = await supabase.rpc("qz_save_source", {
        p_contest_id: input.contestId,
        p_text: input.sourceText,
      });
      if (saveError) return { result: `막힘: ${saveError.message}`, notice: "" };
    }
  }

  // 정답이 1~4가 아니면 null로 보내 DB 함수가 「정답은 1~4 가운데 하나여야 합니다.」로 거부하게 한다.
  const correct = /^[1-4]$/.test(input.correct.trim()) ? Number(input.correct.trim()) : null;
  const { error } = await supabase.rpc("qz_save_question", {
    p_contest_id: input.contestId,
    p_question_id: input.questionId,
    p_body: input.body,
    p_choices: input.choices,
    p_correct: correct,
    p_criterion: input.criterion,
    p_evidence: input.evidence,
    p_evidence_source: input.evidenceSource,
    p_origin: "manual",
  });
  if (error) return { result: `막힘: ${error.message}`, notice: "" };
  refresh();
  return { result: "", notice: "초안으로 저장했습니다. 아래 초안 목록에서 승인해 주세요." };
}

// 승인. 승인 조건은 트리거 qz_questions_guard가 검사하고, 거부 문구를 그대로 보여 준다(PLAN 3단계).
export async function approveQuestion(questionId: string): Promise<ActionResult> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_approve_question", { p_question_id: questionId });
  if (error) return { result: `막힘: ${error.message}`, notice: "" };
  refresh();
  return { result: "", notice: "승인했습니다." };
}
