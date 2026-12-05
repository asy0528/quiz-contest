// 2026-12-05 18:20 KST
// 첫 화면 틀. 대회 목록(contest-link)은 2단계에서 표를 만든 뒤 채운다(PLAN 1단계).
import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { logout } from "./actions";

export default async function HomePage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  return (
    <>
      <h1>퀴즈 대회</h1>

      {user ? (
        <form action={logout}>
          <span>{user.email ?? user.user_metadata?.user_name} 님</span>{" "}
          <button data-testid="logout" type="submit">
            로그아웃
          </button>
        </form>
      ) : (
        <Link href="/login">로그인</Link>
      )}

      <h2>대회 목록</h2>
    </>
  );
}
