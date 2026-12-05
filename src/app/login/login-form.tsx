// 2026-12-05 18:20 KST
// 로그인 양식: 이메일과 비밀번호, 깃허브(공고 2.6.2항). 결과는 result에 보여 준다.
"use client";

import { useActionState } from "react";
import { login } from "../actions";

export default function LoginForm({ initialResult }: { initialResult: string }) {
  const [state, action, pending] = useActionState(login, { result: initialResult });

  return (
    <form action={action}>
      <label>
        이메일
        <input data-testid="login-email" name="email" type="email" autoComplete="username" required />
      </label>
      <label>
        비밀번호
        <input
          data-testid="login-password"
          name="password"
          type="password"
          autoComplete="current-password"
          required
        />
      </label>
      <button data-testid="login-submit" type="submit" name="method" value="password" disabled={pending}>
        로그인
      </button>{" "}
      {/* 깃허브 로그인은 이메일 칸이 비어도 보낼 수 있게 검사를 건너뛴다. */}
      <button
        data-testid="login-github"
        type="submit"
        name="method"
        value="github"
        formNoValidate
        disabled={pending}
      >
        깃허브로 로그인
      </button>
      <p data-testid="result" role="status">
        {state.result}
      </p>
    </form>
  );
}
