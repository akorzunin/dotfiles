import assert from "node:assert/strict";
import { appendFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import diary from "../dot_pi/agent/extensions/diary/markdown.ts";

test("refresh renders chat text and keeps personal Markdown out of the session", t => {
  const dir = mkdtempSync(join(tmpdir(), "pi-diary-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const jsonl = join(dir, "chat.jsonl"), md = join(dir, "chat.md");
  const events = {};
  diary({ on: (event, handler) => { events[event] = handler; } });
  const branch = [
    { type: "message", message: { role: "user", content: "## Notes\nA question" } },
    { type: "message", message: { role: "toolResult", content: "tool output" } },
    { type: "message", message: { role: "assistant", model: "model-a", content: [
      { type: "thinking", thinking: "reasoning" }, { type: "text", text: "My reply" },
    ] } },
  ];
  const ctx = { model: { id: "currently-selected" }, sessionManager: {
    getSessionFile: () => jsonl,
    getHeader: () => ({ id: "chat", timestamp: "2026-01-01T00:00:00Z" }),
    getBranch: () => branch,
  } };
  writeFileSync(jsonl, "original");
  events.session_start({}, ctx);
  const read = () => readFileSync(md, "utf8");
  assert.match(read(), /^---\nsession: "chat"\ncreated: "2026-01-01T00:00:00Z"\nmodel: "model-a"\n---/);
  assert.match(read(), /## You\n\n## Notes\nA question\n\n## Answer\n\nMy reply/);
  assert.doesNotMatch(read(), /tool output|reasoning/);
  const notes = "- My **own** notes\r\n\r\nNo trailing newline";
  appendFileSync(md, notes);
  branch.push({ type: "message", message: { role: "user", content: "One more question" } });
  branch.push({ type: "message", message: { role: "assistant", model: "model-b", content: "Another reply" } });
  events.agent_end({}, ctx);
  assert.match(read(), /^model: "model-b"$/m);
  assert.match(read(), /One more question/);
  assert.ok(read().endsWith(`## Notes\n\n${notes}`));
  assert.equal(readFileSync(jsonl, "utf8"), "original");
  writeFileSync(md, notes);
  assert.throws(() => events.session_shutdown({}, ctx), /left unchanged/);
  assert.equal(read(), notes);
});
