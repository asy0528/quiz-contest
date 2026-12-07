// 2026-12-07 18:18 KST
// 출제자(그 대회의 주인)의 응시 목록: 응시마다 이름, 상태, 화면 이탈 횟수(leave-count)(공고 2.6.6항, R-33).
// qz_attempt_list가 주인인지 검사한다.

export type AttemptListRow = { display_name: string; status: string; leave_count: number };

export default function AttemptList({ rows }: { rows: AttemptListRow[] }) {
  return (
    <section>
      <h2>응시 목록</h2>
      {rows.length === 0 ? (
        <p>아직 응시가 없습니다.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>이름</th>
              <th>상태</th>
              <th>화면 이탈 횟수</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r, i) => (
              <tr key={i}>
                <td>{r.display_name}</td>
                <td>{r.status}</td>
                <td data-testid="leave-count">{r.leave_count}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
