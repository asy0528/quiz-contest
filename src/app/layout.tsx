// 2026-12-05 18:20 KST
// 루트 레이아웃: 위쪽에 첫 화면 링크, 아래쪽에 build-sha와 submitter(공고 2.6.9항, DESIGN 6.1절).
import type { Metadata } from "next";
import Link from "next/link";
import "./globals.css";

export const metadata: Metadata = {
  title: "퀴즈 대회",
};

// Vercel이 넣는 커밋 번호의 앞 7자리. 로컬처럼 값이 없으면 local로 보여 준다.
const buildSha = process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA?.slice(0, 7) || "local";

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="ko">
      <body>
        <header>
          <Link href="/">첫 화면</Link>
        </header>
        <main>{children}</main>
        <footer>
          <span data-testid="build-sha">{buildSha}</span>{" "}
          <span data-testid="submitter">1953 안서연</span>
        </footer>
      </body>
    </html>
  );
}
