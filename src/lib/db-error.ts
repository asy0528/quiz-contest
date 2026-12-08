// 2026-12-08 18:46 KST
// DB 오류를 화면의 「막힘」 문구로 바꾼다(리뷰 2026-12-08 지적 1).
// DB 함수와 트리거가 raise exception으로 낸 한국어 문구(P0001)만 그대로 보여 주고,
// 제약 이름이나 uuid 형식 오류 같은 그 밖의 DB 오류는 내부 정보가 나가지 않게 일반 문구로 바꾼다.

export function blockedText(error: { code?: string; message: string }): string {
  return error.code === "P0001" ? `막힘: ${error.message}` : "막힘: 요청을 처리할 수 없습니다.";
}
