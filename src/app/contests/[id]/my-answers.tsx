// 2026-12-07 18:18 KST
// 대회 화면의 내 답안(공고 2.6.7항). qz_my_answers는 정답 공개 시각(종료 + 5분) 전에는 correct_choice를 null로 돌려준다.
// 공개 전에는 my-answers 안 어디에도 「정답」, 「오답」, 「맞음」, 「틀림」, ✓을 두지 않는다. 표 제목과 라벨도 같다(DESIGN 6.1절).

export type MyAnswerRow = {
  question_position: number;
  question_id: string;
  body: string;
  choices: string[];
  my_choice: number | null;
  correct_choice: number | null;
};

export default function MyAnswers({ rows, score, isLate }: { rows: MyAnswerRow[]; score: number; isLate: boolean }) {
  return (
    <section data-testid="my-answers">
      <h3>내 답안</h3>
      <p>
        내 점수: <span data-testid="my-score">{score}</span>
        {isLate && " (지각 제출이라 0점으로 기록되었습니다.)"}
      </p>
      <ol>
        {rows.map((r) => (
          <li key={r.question_id} data-testid="my-answer-row" className="card">
            <p>{r.body}</p>
            <p>
              내가 고른 것:{" "}
              <span data-testid="my-choice">{r.my_choice ? r.choices[r.my_choice - 1] : "고르지 않음"}</span>
            </p>
            {r.correct_choice !== null && (
              <p>
                정답: <span data-testid="correct-choice">{r.choices[r.correct_choice - 1]}</span>
              </p>
            )}
          </li>
        ))}
      </ol>
    </section>
  );
}
