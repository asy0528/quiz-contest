// 2026-12-06 16:15 KST
// 대회 화면의 출제 영역(그 대회의 주인만): 자료 칸(공고 2.6.4항, DESIGN 6.1절).
// 자료 칸은 저장된 자료로 채워 보여 준다.
"use client";

import { useState, useTransition } from "react";
import { saveSource, type ActionResult } from "./actions";

export default function SetterArea({ contestId, savedSource }: { contestId: string; savedSource: string }) {
  const [source, setSource] = useState(savedSource);
  const [message, setMessage] = useState<ActionResult>({ result: "", notice: "" });
  const [pending, startTransition] = useTransition();

  function onSaveSource() {
    startTransition(async () => setMessage(await saveSource(contestId, source)));
  }

  return (
    <section>
      <h2>출제</h2>

      <h3>자료</h3>
      <label>
        자료(문항의 근거 문장은 이 글에서 그대로 따옵니다)
        <textarea
          data-testid="source-text"
          value={source}
          onChange={(e) => setSource(e.target.value)}
          rows={8}
          cols={60}
        />
      </label>
      <button data-testid="source-save" type="button" onClick={onSaveSource} disabled={pending}>
        자료 저장
      </button>

      <p data-testid="result" role="status">
        {message.result}
      </p>
      <p role="status">{message.notice}</p>
    </section>
  );
}
