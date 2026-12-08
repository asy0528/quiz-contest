// 2026-12-06 16:15 KST
// 역할과 표시 이름을 저장한다. 검사는 DB 함수 qz_create_profile이 한다(DESIGN 5장).
"use server";

import { redirect } from "next/navigation";
import { blockedText } from "@/lib/db-error";
import { createClient } from "@/lib/supabase/server";

export type OnboardingState = { result: string };

export async function createProfile(_prev: OnboardingState, formData: FormData): Promise<OnboardingState> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("qz_create_profile", {
    p_role: String(formData.get("role") ?? ""),
    p_display_name: String(formData.get("display_name") ?? ""),
  });
  if (error) {
    return { result: blockedText(error) };
  }
  redirect("/");
}
