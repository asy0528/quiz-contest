// 2026-12-06 16:15 KST
// 대회 화면의 출제 영역(그 대회의 주인만): 자료 칸, 문항 양식 하나, 초안 목록, 승인 문항 목록(공고 2.6.4항, 2.6.5항, DESIGN 6.1절).
// 자료 칸은 저장된 자료로 채워 보여 준다. 초안 카드에는 본문 글자와 승인 단추만 두고 입력 칸을 두지 않는다.
"use client";

import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, useTransition } from "react";
import { approveQuestion, saveQuestion, saveSource, type ActionResult } from "./actions";

// qz_setter_questions가 돌려주는 열 가운데 이 화면이 쓰는 것
export type SetterQuestion = {
  id: string;
  body: string;
  choices: string[];
  correct_choice: number;
  approved: boolean;
  criterion: string;
  evidence: string;
  evidence_source: string;
};

type QuestionForm = {
  id: string | null;
  body: string;
  choices: string[];
  correct: string;
  criterion: string;
  evidence: string;
  evidenceSource: string;
};

const emptyForm: QuestionForm = {
  id: null,
  body: "",
  choices: ["", "", "", ""],
  correct: "",
  criterion: "",
  evidence: "",
  evidenceSource: "",
};

export default function SetterArea({
  contestId,
  savedSource,
  questions,
}: {
  contestId: string;
  savedSource: string;
  questions: SetterQuestion[];
}) {
  const [source, setSource] = useState(savedSource);
  const [form, setForm] = useState<QuestionForm>(emptyForm);
  const [message, setMessage] = useState<ActionResult>({ result: "", notice: "" });
  const [pending, startTransition] = useTransition();
  const router = useRouter();
  const bodyRef = useRef<HTMLTextAreaElement>(null);

  // AI 초안이 실패하면 손으로 넣는 양식의 본문 칸으로 안내한다(R-51). 저장 중에는 칸이 잠겨 있으므로 끝난 뒤에 옮긴다.
  useEffect(() => {
    if (!pending && message.result.startsWith("실패")) bodyRef.current?.focus();
  }, [pending, message]);

  const drafts = questions.filter((q) => !q.approved);
  const approved = questions.filter((q) => q.approved);

  function onSaveSource() {
    startTransition(async () => setMessage(await saveSource(contestId, source)));
  }

  // AI 초안: 자료 칸의 값을 함께 보낸다. 서버가 저장된 자료와 다르면 먼저 저장한다(DESIGN 7.3절, D-01).
  function onAiDraft() {
    setMessage({ result: "", notice: "AI 초안을 만드는 중입니다. 1분 가까이 걸릴 수 있습니다." });
    startTransition(async () => {
      let res: ActionResult;
      try {
        const r = await fetch(`/api/contests/${contestId}/ai-draft`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ sourceText: source }),
        });
        const data = await r.json();
        res = { result: data.result ?? "", notice: data.notice ?? "" };
      } catch {
        // 연결이 끊기거나 함수 실행 시간이 넘어 JSON이 아닌 응답이 오면 실패로 본다.
        res = { result: "실패: AI 초안을 만들지 못했습니다. 아래 칸에 문항을 직접 입력해 주세요.", notice: "" };
      }
      setMessage(res);
      router.refresh();
    });
  }

  function onSaveQuestion(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    startTransition(async () => {
      const res = await saveQuestion({
        contestId,
        questionId: form.id,
        sourceText: source,
        body: form.body,
        choices: form.choices,
        correct: form.correct,
        criterion: form.criterion,
        evidence: form.evidence,
        evidenceSource: form.evidenceSource,
      });
      setMessage(res);
      if (!res.result) setForm(emptyForm);
    });
  }

  function onApprove(questionId: string) {
    startTransition(async () => setMessage(await approveQuestion(questionId)));
  }

  // 「고치기」: 그 초안의 값을 위쪽 문항 양식에 불러온다(DESIGN 6.1절).
  function onEdit(q: SetterQuestion) {
    setForm({
      id: q.id,
      body: q.body,
      choices: [...q.choices],
      correct: String(q.correct_choice),
      criterion: q.criterion,
      evidence: q.evidence,
      evidenceSource: q.evidence_source,
    });
    setMessage({ result: "", notice: "초안을 문항 양식에 불러왔습니다. 고친 뒤 저장해 주세요." });
  }

  function setChoice(index: number, value: string) {
    setForm((f) => ({ ...f, choices: f.choices.map((c, i) => (i === index ? value : c)) }));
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
      </button>{" "}
      <button data-testid="ai-draft" type="button" onClick={onAiDraft} disabled={pending}>
        AI 초안 만들기
      </button>

      <h3>{form.id ? "초안 고치기" : "문항 넣기"}</h3>
      <form onSubmit={onSaveQuestion}>
        {/* 저장하는 동안 칸을 잠근다. 저장이 끝나 양식을 비울 때 그사이 넣은 값이 지워지지 않게 하려는 것이다. */}
        <fieldset disabled={pending}>
        <label>
          본문
          <textarea
            ref={bodyRef}
            data-testid="question-body"
            value={form.body}
            onChange={(e) => setForm({ ...form, body: e.target.value })}
            rows={3}
            cols={60}
          />
        </label>
        {form.choices.map((choice, i) => (
          <label key={i}>
            선택지 {i + 1}
            <input
              data-testid={`question-choice-${i + 1}`}
              value={choice}
              onChange={(e) => setChoice(i, e.target.value)}
            />
          </label>
        ))}
        <label>
          정답(선택지 번호 1~4)
          <input
            data-testid="question-correct"
            type="number"
            min={1}
            max={4}
            value={form.correct}
            onChange={(e) => setForm({ ...form, correct: e.target.value })}
          />
        </label>
        <label>
          판단 기준(최상급 표현이 있으면 필수. 무엇으로 잰 것인지, 언제 기준인지 적어 주세요.)
          <input
            data-testid="question-criterion"
            value={form.criterion}
            onChange={(e) => setForm({ ...form, criterion: e.target.value })}
            size={60}
          />
        </label>
        <label>
          근거 문장(자료에서 그대로 따온 문장)
          <textarea
            data-testid="question-evidence"
            value={form.evidence}
            onChange={(e) => setForm({ ...form, evidence: e.target.value })}
            rows={2}
            cols={60}
          />
        </label>
        <label>
          근거의 출처(자료를 어디서 가져왔는지)
          <input
            data-testid="question-evidence-source"
            value={form.evidenceSource}
            onChange={(e) => setForm({ ...form, evidenceSource: e.target.value })}
            size={60}
          />
        </label>
        <button data-testid="question-save" type="submit" disabled={pending}>
          저장(초안)
        </button>{" "}
        {form.id && (
          <button type="button" onClick={() => setForm(emptyForm)} disabled={pending}>
            새 문항으로
          </button>
        )}
        </fieldset>
      </form>

      <p data-testid="result" role="status">
        {message.result}
      </p>
      <p role="status">{message.notice}</p>

      <h3>초안({drafts.length}개)</h3>
      {drafts.length === 0 ? (
        <p>초안이 없습니다.</p>
      ) : (
        <ul>
          {drafts.map((q) => (
            <li key={q.id} className="card">
              <p>{q.body}</p>
              <button data-testid="question-approve" type="button" onClick={() => onApprove(q.id)} disabled={pending}>
                승인
              </button>{" "}
              <button type="button" onClick={() => onEdit(q)} disabled={pending}>
                고치기
              </button>
            </li>
          ))}
        </ul>
      )}

      <h3>승인한 문항({approved.length}개, 응시하려면 5~20개)</h3>
      {approved.length === 0 ? (
        <p>승인한 문항이 없습니다.</p>
      ) : (
        <ol>
          {approved.map((q) => (
            <li key={q.id} className="card">
              <p>{q.body}</p>
              <p>
                {q.choices.map((c, i) => `${i + 1}. ${c}`).join(" / ")} (정답 {q.correct_choice}번)
              </p>
            </li>
          ))}
        </ol>
      )}
    </section>
  );
}
