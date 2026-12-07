// 2026-12-07 18:18 KST
// 대회 화면의 순위표(공고 2.6.8항). 외부인도 본다. qz_leaderboard가 제한 시간 안에 제출한 응시만, 순위, 이름, 점수, 풀이 시간(초)만 돌려준다.
// rank, score, elapsed 칸에는 숫자만 쓴다.

export type LeaderboardRow = { rank: number; display_name: string; score: number; elapsed_seconds: number };

export default function Leaderboard({ rows }: { rows: LeaderboardRow[] }) {
  return (
    <section>
      <h2>순위표</h2>
      <p>제한 시간(5분) 안에 제출한 응시만 나옵니다.</p>
      {rows.length === 0 ? (
        <p>아직 순위표에 오른 응시가 없습니다.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>순위</th>
              <th>이름</th>
              <th>점수</th>
              <th>풀이 시간(초)</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r, i) => (
              <tr key={i} data-testid="leaderboard-row">
                <td data-testid="rank">{r.rank}</td>
                <td data-testid="name">{r.display_name}</td>
                <td data-testid="score">{r.score}</td>
                <td data-testid="elapsed">{r.elapsed_seconds}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
