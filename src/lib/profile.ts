// 2026-12-06 16:15 KST
// 로그인한 사용자의 프로필(역할, 표시 이름)을 읽는다. 프로필이 없으면 /onboarding으로 보낸다(D-08, DESIGN 5장).
// qz_profiles는 RLS로 자기 행만 읽힌다.
import { redirect } from "next/navigation";
import type { SupabaseClient } from "@supabase/supabase-js";
import { createClient } from "@/lib/supabase/server";

export type Profile = { display_name: string; role: "setter" | "player" };

// 그 사용자의 프로필. 없으면 null.
export async function loadProfile(supabase: SupabaseClient, userId: string): Promise<Profile | null> {
  const { data, error } = await supabase
    .from("qz_profiles")
    .select("display_name, role")
    .eq("user_id", userId)
    .maybeSingle();
  if (error) throw error;
  return data;
}

// 화면용: 외부인이면 user와 profile이 null. 로그인했는데 프로필이 없으면 /onboarding으로 보낸다.
export async function getViewer() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return { supabase, user: null, profile: null };

  const profile = await loadProfile(supabase, user.id);
  if (!profile) redirect("/onboarding");
  return { supabase, user, profile };
}
