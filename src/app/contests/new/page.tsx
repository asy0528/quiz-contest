// 2026-12-06 16:15 KST
// 대회 개최 화면. 출제자가 아니면 저장할 때 서버와 DB가 「막힘」으로 막는다(DESIGN 6.1절).
import { getViewer } from "@/lib/profile";
import ContestForm from "./contest-form";

export default async function NewContestPage() {
  // 로그인했는데 프로필이 없으면 /onboarding으로 보낸다(D-08).
  await getViewer();

  return (
    <>
      <h1>대회 열기</h1>
      <ContestForm />
    </>
  );
}
