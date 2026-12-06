// 2026-12-06 16:15 KST
// 역할과 표시 이름 정하기(한 번만, D-08, D-18). 프로필이 이미 있으면 첫 화면으로 보낸다.
// 한 번만 정하는 것은 DB(qz_create_profile, 트리거 qz_profiles_lock)가 막는다.
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { loadProfile } from "@/lib/profile";
import OnboardingForm from "./onboarding-form";

export default async function OnboardingPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");
  if (await loadProfile(supabase, user.id)) redirect("/");

  return (
    <>
      <h1>역할과 이름 정하기</h1>
      <p>역할은 한 번 정하면 바꿀 수 없습니다.</p>
      <OnboardingForm />
    </>
  );
}
