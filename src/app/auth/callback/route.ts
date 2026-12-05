// 2026-12-05 18:20 KST
// 깃허브 로그인 뒤 돌아오는 경로: 받은 코드를 세션으로 바꾸고 첫 화면으로 보낸다(DESIGN 7.4절).
// /onboarding으로 보내는 분기는 프로필 표가 생긴 뒤(3단계)에 더한다.
import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

export async function GET(request: NextRequest) {
  const { searchParams, origin } = new URL(request.url);
  const code = searchParams.get("code");

  if (code) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) {
      return NextResponse.redirect(`${origin}/`);
    }
  }
  return NextResponse.redirect(`${origin}/login?error=callback`);
}
