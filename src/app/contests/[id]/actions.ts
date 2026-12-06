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
