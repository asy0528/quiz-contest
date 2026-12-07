// 2026-12-07 18:18 KST
// 응시자 영역의 응시 시작 단추(start-attempt). 응시가 없을 때만 놓인다(공고 2.6.6항).
// 시작 전, 끝난 뒤, 문항 수가 맞지 않을 때도 단추는 그대로 두고, 누르면 DB 함수의 거부 문구를 「막힘: 문구」로 보여 준다(DESIGN 6.1절).
"use client";

import { useState, useTransition } from "react";
import { startAttempt } from "./actions";

export default function StartAttempt({ contestId }: { contestId: string }) {
  const [result, setResult] = useState("");
  const [pending, startTransition] = useTransition();

  function onStart() {
    // 성공하면 서버 액션이 응시 화면으로 보내므로, 돌아오는 것은 막힘 안내뿐이다.
    startTransition(async () => setResult(await startAttempt(contestId)));
  }

  return (
    <>
      <button data-testid="start-attempt" type="button" onClick={onStart} disabled={pending}>
        응시 시작
      </button>
      <p data-testid="result" role="status">
        {result}
      </p>
    </>
  );
}
