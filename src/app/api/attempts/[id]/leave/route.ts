// 2026-12-07 18:18 KST
// 화면 이탈 기록 경로(DESIGN 7.2절). qz_record_leave가 자기의 제출 전 응시인지 검사하고 1만 늘린다(S-17).
import { createClient } from "@/lib/supabase/server";

export async function POST(_request: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_record_leave", { p_attempt_id: id });
  if (error) return Response.json({ error: error.message }, { status: 400 });
  return Response.json({ leaveCount: data });
}
