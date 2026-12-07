// 2026-12-07 18:18 KST
// 제출한 응시의 결과 안내(result). 첫 낱말은 「제출」이나 「지각」이다(공고 2.6.6항).
// 점수만 알리고 문항별 정오는 알리지 않는다(R-37, R-38).
export function submittedText(isLate: boolean, score: number): string {
  return isLate
    ? "지각: 제한 시간 5분이 지나 0점으로 기록했습니다. 순위표에는 나오지 않습니다."
    : `제출: 점수 ${score}점으로 기록했습니다.`;
}
