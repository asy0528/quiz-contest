// 2026-12-05 18:20 KST
// 깃허브 로그인 뒤 돌아오는 경로: 받은 코드를 세션으로 바꾸고, 프로필이 있으면 첫 화면으로,
// 없으면 /onboarding으로 보낸다(DESIGN 7.4절, D-08).
import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { loadProfile } from "@/lib/profile";

export async function GET(request: NextRequest) {
  const { searchParams, origin } = new URL(request.url);
  const code = searchParams.get("code");

  if (code) {
    const supabase = await createClient();
    const { data, error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) {
      // 프로필 조회가 실패하면(일시적인 DB 오류 등) 오류 화면 대신 로그인 화면의 안내로 보낸다.
      const profile = await loadProfile(supabase, data.user.id).catch(() => undefined);
      if (profile !== undefined) {
        return NextResponse.redirect(`${origin}${profile ? "/" : "/onboarding"}`);
      }
    }
  }
  return NextResponse.redirect(`${origin}/login?error=callback`);
}
