// 2026-12-07 20:25 KST
// 경로 처리기(API 경로)용 Origin 검사. 경로 처리기에는 서버 액션의 Origin 검사가 없으므로,
// 요청의 Origin이 이 앱의 주소(배포 주소)나 localhost가 아니면 거절한다(리뷰 2026-12-07 지적 1).
// 화면 이탈 경로(DESIGN 7.2절)와 AI 초안 경로(DESIGN 7.3절)가 함께 쓴다.

export function allowedOrigin(request: Request): boolean {
  const origin = request.headers.get("origin");
  if (!origin) return false;
  let url: URL;
  try {
    url = new URL(origin);
  } catch {
    return false;
  }
  // localhost는 로컬 개발(next dev)에서만 허용한다. 배포(production)에서는 허용하지 않는다(리뷰 2026-12-08 지적 2).
  if (url.hostname === "localhost") return process.env.NODE_ENV !== "production";
  // 배포 주소: 요청을 받은 주소와 Origin의 호스트가 같아야 한다.
  const host = request.headers.get("x-forwarded-host") ?? request.headers.get("host");
  return url.protocol === "https:" && url.host === host;
}
