// 2026-12-06 16:15 KST
// 대회 개최 화면. 출제자가 아니면 저장할 때 서버와 DB가 「막힘」으로 막는다(DESIGN 6.1절).
import Link from "next/link";
import { getViewer } from "@/lib/profile";
import ContestForm from "./contest-form";

export default async function NewContestPage() {
  // 로그인했는데 프로필이 없으면 /onboarding으로 보낸다(D-08).
  const { user } = await getViewer();

  // 외부인에게는 양식 대신 막힘 문구와 로그인 링크를 보여 준다(리뷰 2026-12-08 지적 3, 공고 2.1절).
  if (!user) {
    return (
      <>
        <h1>대회 열기</h1>
        <p data-testid="result" role="status">
          막힘: 로그인해야 합니다.
        </p>
        <p>
          <Link href="/login">로그인</Link>
        </p>
      </>
    );
  }

  return (
    <>
      <h1>대회 열기</h1>
      <ContestForm />
    </>
  );
}
