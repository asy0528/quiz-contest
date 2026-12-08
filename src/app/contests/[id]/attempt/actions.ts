// 2026-12-07 18:18 KST
// 응시 화면의 서버 액션. 자기 응시인지, 제출했는지는 DB 함수가 검사하고, 거부되면 「막힘: 문구」를 돌려준다(DESIGN 5장).
// 5분 제한으로 막지 않는다. 지각 판정은 qz_submit_attempt가 DB의 now()로 한다(DESIGN 7.1절).
"use server";

import { blockedText } from "@/lib/db-error";
import { createClient } from "@/lib/supabase/server";
import { submittedText } from "./result-text";

// 답을 고를 때마다 저장한다(D-16). 거부되면 「막힘: 문구」, 성공하면 빈 글.
export async function saveResponse(attemptId: string, questionId: string, choice: number): Promise<string> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_save_response", {
    p_attempt_id: attemptId,
    p_question_id: questionId,
    p_choice: choice,
  });
  return error ? blockedText(error) : "";
}

// 제출. answers는 {문항 id: 섞기 전 선택지 번호}. 답하지 않은 문항은 빠진다(D-17).
export async function submitAttempt(
  attemptId: string,
  answers: Record<string, number>,
): Promise<{ result: string; submitted: boolean }> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .rpc("qz_submit_attempt", { p_attempt_id: attemptId, p_answers: answers })
    .single<{ score: number; is_late: boolean }>();
  if (error) return { result: blockedText(error), submitted: false };
  return { result: submittedText(data.is_late, data.score), submitted: true };
}
