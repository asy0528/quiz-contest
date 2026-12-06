// 2026-12-05 18:20 KST
// 첫 화면: 로그인 상태와 대회 목록(contest-link).
// 대회 목록은 시작 전, 진행 중, 끝난 대회를 모두, 쪽 나누기와 개수 제한 없이 보여 준다(공고 2.6.1항, DESIGN 6.1절).
import Link from "next/link";
import { getViewer } from "@/lib/profile";
import { logout } from "./actions";

// 시각은 Vercel 서버의 시간대에 기대지 않고 한국 시각으로 보여 준다(DESIGN 7.1절).
const kst = new Intl.DateTimeFormat("ko-KR", {
  timeZone: "Asia/Seoul",
  dateStyle: "medium",
  timeStyle: "short",
});

export default async function HomePage() {
  // 로그인했는데 프로필이 없으면 여기서 /onboarding으로 보낸다(D-08).
  const { supabase, user, profile } = await getViewer();

  // 외부인(anon)은 이 4개 열에만 읽기 권한이 있으므로 열을 나열한다(select *는 거절됨).
  const { data: contests, error } = await supabase
    .from("qz_contests")
    .select("id, title, starts_at, ends_at")
    .order("starts_at", { ascending: false });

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

      {profile?.role === "setter" && (
        <p>
          <Link data-testid="contest-new" href="/contests/new">
            대회 열기
          </Link>
        </p>
      )}

      <h2>대회 목록</h2>
      {error ? (
        <p>대회 목록을 불러오지 못했습니다.</p>
      ) : contests.length === 0 ? (
        <p>아직 열린 대회가 없습니다.</p>
      ) : (
        <ul>
          {contests.map((contest) => (
            <li key={contest.id}>
              <Link data-testid="contest-link" href={`/contests/${contest.id}`}>
                {contest.title}
              </Link>{" "}
              ({kst.format(new Date(contest.starts_at))} ~ {kst.format(new Date(contest.ends_at))})
            </li>
          ))}
        </ul>
      )}
    </>
  );
}
