// 2026-12-06 16:15 KST
// 역할(출제자, 응시자)과 표시 이름을 고르는 양식. 이메일 형식의 이름은 DB가 막는다(D-18).
"use client";

import { startTransition, useActionState } from "react";
import { createProfile } from "./actions";

export default function OnboardingForm() {
  const [state, action, pending] = useActionState(createProfile, { result: "" });

  // form의 action 속성을 쓰면 제출 뒤 칸이 비워지므로, 직접 보내 입력값을 남긴다.
  function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const formData = new FormData(e.currentTarget);
    startTransition(() => action(formData));
  }

  return (
    <form onSubmit={onSubmit}>
      <fieldset>
        <legend>역할</legend>
        <label>
          <input type="radio" name="role" value="setter" required /> 출제자
        </label>
        <label>
          <input type="radio" name="role" value="player" /> 응시자
        </label>
      </fieldset>
      <label>
        표시 이름(1~20자, 순위표에 보임, @ 없이)
        <input name="display_name" maxLength={20} required />
      </label>
      <button type="submit" disabled={pending}>
        저장
      </button>
      <p data-testid="result" role="status">
        {state.result}
      </p>
    </form>
  );
}
