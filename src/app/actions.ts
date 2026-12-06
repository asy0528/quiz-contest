// 2026-12-05 18:20 KST
// 로그인과 로그아웃 서버 액션(DESIGN 7.4절). 가입 기능은 두지 않는다.
"use server";

import { headers } from "next/headers";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { loadProfile } from "@/lib/profile";

export type LoginState = { result: string };

// 로그인 양식의 두 단추(login-submit, login-github)가 함께 쓰는 액션. 누른 단추의 method 값으로 나눈다.
export async function login(_prev: LoginState, formData: FormData): Promise<LoginState> {
  return formData.get("method") === "github"
    ? loginWithGithub()
    : loginWithPassword(formData);
}

async function loginWithPassword(formData: FormData): Promise<LoginState> {
  const email = String(formData.get("email") ?? "");
  const password = String(formData.get("password") ?? "");

  const supabase = await createClient();
  const { data, error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) {
    return { result: "실패: 이메일이나 비밀번호가 맞지 않습니다." };
  }
  // 프로필(역할)이 없으면 역할 정하기 화면으로 보낸다(D-08).
  const profile = await loadProfile(supabase, data.user.id);
  redirect(profile ? "/" : "/onboarding");
}

async function loginWithGithub(): Promise<LoginState> {
  // 지금 요청을 받은 주소(로컬이면 localhost, 배포면 배포 주소)로 돌아오게 한다.
  const h = await headers();
  const host = h.get("x-forwarded-host") ?? h.get("host");
  const proto = h.get("x-forwarded-proto") ?? "http";
  const origin = `${proto}://${host}`;

  const supabase = await createClient();
  const { data, error } = await supabase.auth.signInWithOAuth({
    provider: "github",
    options: { redirectTo: `${origin}/auth/callback` },
  });
  if (error || !data.url) {
    return { result: "실패: 깃허브 로그인을 시작하지 못했습니다." };
  }
  redirect(data.url);
}

export async function logout() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  redirect("/");
}
