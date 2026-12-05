// 2026-12-05 18:20 KST
import LoginForm from "./login-form";

export default async function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string }>;
}) {
  const { error } = await searchParams;
  const initialResult =
    error === "callback" ? "실패: 깃허브 로그인을 마치지 못했습니다. 다시 시도해 주세요." : "";

  return (
    <>
      <h1>로그인</h1>
      <LoginForm initialResult={initialResult} />
    </>
  );
}
