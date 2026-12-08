// 2026-12-07 18:18 KST
// 화면 이탈 기록 경로(DESIGN 7.2절). qz_record_leave가 자기의 제출 전 응시인지 검사하고 1만 늘린다(S-17).
// 경로 처리기에는 서버 액션의 Origin 검사가 없으므로, 요청의 Origin이 이 앱의 주소(배포 주소)나 localhost가 아니면 403으로 거절한다(리뷰 2026-12-07 지적 1).
import { blockedText } from "@/lib/db-error";
import { allowedOrigin } from "@/lib/origin";
import { createClient } from "@/lib/supabase/server";

export async function POST(request: Request, { params }: { params: Promise<{ id: string }> }) {
  if (!allowedOrigin(request)) return Response.json({ error: "허용하지 않은 출처입니다." }, { status: 403 });

  const { id } = await params;
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("qz_record_leave", { p_attempt_id: id });
  if (error) return Response.json({ error: blockedText(error) }, { status: 400 });
  return Response.json({ leaveCount: data });
}
