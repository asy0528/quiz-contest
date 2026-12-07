// 2026-12-07 18:18 KST
// 응시 화면의 문항과 선택지, 제출 단추, 남은 시간, 화면 이탈 횟수(공고 2.6.6항, DESIGN 6.1절, 7.1절, 7.2절).
// answer-choice는 그 문항의 attempt-question 요소 안에 둔다. 「다음」 단추로 나누지 않는다.
// 제출한 뒤에도 단추는 그대로 두고, 누르면 DB가 거부한 문구를 「막힘: 문구」로 보여 준다(DESIGN 6.1절).
"use client";

import { useEffect, useRef, useState, useTransition } from "react";
import { saveResponse, submitAttempt } from "./actions";

export type AttemptItem = {
  questionId: string;
  position: number;
  body: string;
  choices: { value: number; text: string }[]; // value: 섞기 전 번호(1~4), 화면에 보일 순서대로
};

function formatRemaining(ms: number): string {
  const total = Math.ceil(ms / 1000);
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${m}분 ${String(s).padStart(2, "0")}초`;
}

export default function AttemptForm({
  attemptId,
  items,
  savedAnswers,
  deadline,
  serverNow,
  submitted: initiallySubmitted,
  initialResult,
  initialLeaveCount,
}: {
  attemptId: string;
  items: AttemptItem[];
  savedAnswers: Record<string, number>;
  deadline: number;
  serverNow: number;
  submitted: boolean;
  initialResult: string;
  initialLeaveCount: number;
}) {
  const [answers, setAnswers] = useState<Record<string, number>>(savedAnswers);
  const [result, setResult] = useState(initialResult);
  const [submitted, setSubmitted] = useState(initiallySubmitted);
  const [leaveCount, setLeaveCount] = useState(initialLeaveCount);
  const [remaining, setRemaining] = useState<number | null>(null);
  const [pending, startTransition] = useTransition();

  // 제출한 뒤에는 화면 이탈을 세지 않는다(DESIGN 7.2절). 이벤트 처리기에서 최신 값을 읽으려고 ref에도 둔다.
  const submittedRef = useRef(initiallySubmitted);

  // 남은 시간: 서버 시각과 브라우저 시계의 차이를 보정해 1초마다 다시 계산한다. 표시용일 뿐이다.
  useEffect(() => {
    const offset = serverNow - Date.now();
    const tick = () => setRemaining(deadline - (Date.now() + offset));
    tick();
    const timer = setInterval(tick, 1000);
    return () => clearInterval(timer);
  }, [deadline, serverNow]);

  // 화면 이탈: 탭 숨김과 창 포커스 잃음을 감지하되, 돌아오기 전까지는 한 번으로 센다(D-14).
  // 새로 고침과 다른 주소로의 이동은 세지 않는다(공고 2.2절 4번, 8번). 페이지를 떠날 때는 pagehide가
  // visibilitychange(숨김)보다 먼저 오므로, pagehide 뒤의 숨김과 blur는 무시한다.
  useEffect(() => {
    let away = false;
    let unloading = false;

    function leave() {
      if (away || unloading || submittedRef.current) return;
      away = true;
      fetch(`/api/attempts/${attemptId}/leave`, { method: "POST", keepalive: true })
        .then((res) => (res.ok ? res.json() : null))
        .then((data) => {
          if (data && typeof data.leaveCount === "number") setLeaveCount(data.leaveCount);
        })
        .catch(() => {});
    }
    function back() {
      away = false;
    }
    function onVisibility() {
      if (document.visibilityState === "hidden") leave();
      else back();
    }
    function onPageHide() {
      unloading = true;
    }
    // 뒤로 가기 캐시에서 되살아나면 다시 센다.
    function onPageShow() {
      unloading = false;
      away = false;
    }

    document.addEventListener("visibilitychange", onVisibility);
    window.addEventListener("blur", leave);
    window.addEventListener("focus", back);
    window.addEventListener("pagehide", onPageHide);
    window.addEventListener("pageshow", onPageShow);
    return () => {
      document.removeEventListener("visibilitychange", onVisibility);
      window.removeEventListener("blur", leave);
      window.removeEventListener("focus", back);
      window.removeEventListener("pagehide", onPageHide);
      window.removeEventListener("pageshow", onPageShow);
    };
  }, [attemptId]);

  // 고를 때마다 저장한다(D-16). 거부되면 고르기 전 값으로 되돌리고 막힘을 보여 준다.
  function onChoose(questionId: string, value: number) {
    const previous = answers[questionId];
    setAnswers((a) => ({ ...a, [questionId]: value }));
    saveResponse(attemptId, questionId, value).then((res) => {
      if (!res) return;
      setResult(res);
      setAnswers((a) => {
        const next = { ...a };
        if (previous === undefined) delete next[questionId];
        else next[questionId] = previous;
        return next;
      });
    });
  }

  function onSubmit() {
    startTransition(async () => {
      const res = await submitAttempt(attemptId, answers);
      setResult(res.result);
      if (res.submitted) {
        submittedRef.current = true;
        setSubmitted(true);
      }
    });
  }

  return (
    <>
      {!submitted && remaining !== null && (
        <p role="timer">
          {remaining > 0
            ? `남은 시간: ${formatRemaining(remaining)}`
            : "시간이 지났습니다. 지금 제출하면 지각으로 처리됩니다."}
        </p>
      )}
      <p>응시 화면을 {leaveCount}번 벗어났습니다. 이 횟수는 출제자에게 보입니다.</p>

      {items.map((item) => (
        <fieldset key={item.questionId} data-testid="attempt-question" className="card">
          <legend>
            {item.position}. {item.body}
          </legend>
          {item.choices.map((choice) => (
            <label key={choice.value} data-testid="answer-choice">
              <input
                type="radio"
                name={`q-${item.questionId}`}
                value={choice.value}
                checked={answers[item.questionId] === choice.value}
                onChange={() => onChoose(item.questionId, choice.value)}
              />{" "}
              {choice.text}
            </label>
          ))}
        </fieldset>
      ))}

      <button data-testid="submit-answers" type="button" onClick={onSubmit} disabled={pending}>
        답안 제출
      </button>
      <p data-testid="result" role="status">
        {result}
      </p>
    </>
  );
}
