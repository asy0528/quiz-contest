// 2026-12-06 16:15 KST
// 대회 만들기. 시각 칸은 한국 시각으로 해석하고(DESIGN 7.1절, R-77), 나머지 검사는 DB 함수 qz_create_contest가 한다.
"use server";

import { redirect } from "next/navigation";
import { blockedText } from "@/lib/db-error";
import { createClient } from "@/lib/supabase/server";

export type ContestState = { result: string };

// 2026-12-15T09:00, 2026-12-15T09:00:00 → 끝에 +09:00을 붙임. 2026-12-15T09:00:00+09:00처럼 시간대가 있으면 그대로.
// 형식이 틀리거나 없는 날짜(2월 30일 등)면 null.
function parseKst(input: string): string | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})?$/.exec(input.trim());
  if (!m) return null;
  const [, y, mo, d, h, mi] = m.map(Number);
  const day = new Date(Date.UTC(y, mo - 1, d));
  if (day.getUTCMonth() !== mo - 1 || day.getUTCDate() !== d || h > 23 || mi > 59) return null;

  const withZone = m[8] ? input.trim() : `${input.trim()}+09:00`;
  const date = new Date(withZone);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

export async function createContest(_prev: ContestState, formData: FormData): Promise<ContestState> {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) {
    return { result: "막힘: 로그인해야 합니다." };
  }

  const startsAt = parseKst(String(formData.get("starts") ?? ""));
  const endsAt = parseKst(String(formData.get("ends") ?? ""));
  if (!startsAt || !endsAt) {
    return { result: "막힘: 시각 형식이 올바르지 않습니다." };
  }

  const { data: id, error } = await supabase.rpc("qz_create_contest", {
    p_title: String(formData.get("title") ?? ""),
    p_starts_at: startsAt,
    p_ends_at: endsAt,
  });
  if (error) {
    return { result: blockedText(error) };
  }
  redirect(`/contests/${id}`);
}
