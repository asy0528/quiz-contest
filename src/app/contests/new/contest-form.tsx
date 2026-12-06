// 2026-12-06 16:15 KST
// 대회 개최 양식(공고 2.6.3항). 시각 칸은 datetime-local이고 한국 시각으로 읽는다.
"use client";

import { startTransition, useActionState } from "react";
import { createContest } from "./actions";

export default function ContestForm() {
  const [state, action, pending] = useActionState(createContest, { result: "" });

  // form의 action 속성을 쓰면 제출 뒤 칸이 비워지므로, 직접 보내 입력값을 남긴다.
  function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const formData = new FormData(e.currentTarget);
    startTransition(() => action(formData));
  }

  return (
    <form onSubmit={onSubmit}>
      <label>
        대회 이름
        <input data-testid="contest-title" name="title" maxLength={100} required />
      </label>
      <label>
        시작 시각(한국 시각)
        <input data-testid="contest-starts" name="starts" type="datetime-local" required />
      </label>
      <label>
        종료 시각(한국 시각, 대회 길이 6분 이상 24시간 이하)
        <input data-testid="contest-ends" name="ends" type="datetime-local" required />
      </label>
      <button data-testid="contest-save" type="submit" disabled={pending}>
        저장
      </button>
      <p data-testid="result" role="status">
        {state.result}
      </p>
    </form>
  );
}
