import type { Context } from "hono";
import { APIError, RateLimitError } from "openai";
import { groq, GROQ_MODEL } from "./groq";

/** Asks Groq for a JSON object. Uses JSON mode and, if Groq rejects that
 * parameter for the model, asks again with the prompt alone. Returns the raw
 * reply text. Errors are left for [respondToGroqError]. */
export async function callGroqJson(opts: { system: string; user: string; maxTokens: number }): Promise<string> {
  if (!groq) throw new Error("Groq is not configured");
  const messages = [
    { role: "system" as const, content: opts.system },
    { role: "user" as const, content: opts.user },
  ];
  const base = { model: GROQ_MODEL, messages, temperature: 0.2, max_tokens: opts.maxTokens };
  let completion;
  try {
    completion = await groq.chat.completions.create({ ...base, response_format: { type: "json_object" } });
  } catch (error) {
    // Only a plain 400 means "this parameter is not accepted". Rate limits,
    // server errors and context-length errors are not retried here.
    if (error instanceof APIError && error.status === 400 && error.code !== "context_length_exceeded") {
      completion = await groq.chat.completions.create(base);
    } else {
      throw error;
    }
  }
  return completion.choices[0]?.message?.content ?? "";
}

/** Maps a Groq failure to the response the existing AI routes give. With
 * [quiet], only the status and code are logged: the error object can carry
 * request details, and these routes handle user-pasted text. */
export function respondToGroqError(
  c: Context,
  error: unknown,
  opts: { quiet: boolean; contextTooLongMessage: string; failureMessage: string }
) {
  const detail = (label: string) => {
    if (!opts.quiet) return console.error(label, error);
    const e = error as { status?: unknown; code?: unknown };
    console.error(label, `status=${String(e?.status)} code=${String(e?.code)}`);
  };
  if (error instanceof RateLimitError) {
    detail("Groq rate limit hit:");
    return c.json(
      { success: false, message: "The AI assistant is getting a lot of use right now — try again in a minute." },
      429
    );
  }
  if (error instanceof APIError && error.code === "context_length_exceeded") {
    detail("Groq context length exceeded:");
    return c.json({ success: false, message: opts.contextTooLongMessage }, 400);
  }
  detail("Error calling Groq:");
  return c.json({ success: false, message: opts.failureMessage }, 500);
}

export * from "./ai-validate";
