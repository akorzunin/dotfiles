import { randomUUID } from "node:crypto";
import { existsSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

// A heading alone isn't a safe boundary: chat messages can contain a Notes heading too.
const marker = "<!-- notes below -->";

function refresh(_: unknown, ctx: ExtensionContext) {
  const session = ctx.sessionManager;
  const file = session.getSessionFile();
  const header = session.getHeader();
  if (!header || !file?.endsWith(".jsonl") || !existsSync(file)) return;

  const path = file.slice(0, -".jsonl".length) + ".md";
  let model = ctx.model?.id;
  const lines: string[] = [];
  for (const entry of session.getBranch()) {
    if (entry.type !== "message") continue;
    const { role } = entry.message;
    if (role !== "user" && role !== "assistant") continue;
    if (role === "assistant" && entry.message.model) model = entry.message.model;
    const { content } = entry.message;
    const text = typeof content === "string" ? content : content.flatMap(block =>
      block.type === "text" ? [block.text] : []
    ).join("\n\n");
    if (text) lines.push(role === "user" ? "## You" : "## Answer", "", text, "");
  }
  lines.unshift("---", `session: ${JSON.stringify(header.id)}`, `created: ${JSON.stringify(header.timestamp)}`,
    `model: ${JSON.stringify(model ?? null)}`, "---", "");
  const transcript = lines.join("\n").replaceAll(marker, "&lt;!-- notes below -->") + "\n";
  if (!existsSync(path)) {
    writeFileSync(path, `${transcript}${marker}\n## Notes\n\n`, { flag: "wx", mode: 0o600 });
    return;
  }

  const existing = readFileSync(path, "utf8");
  const boundary = existing.indexOf(marker);
  if (boundary < 0 || existing.indexOf(marker, boundary + marker.length) !== -1) {
    throw new Error(`Diary left unchanged: expected one notes marker in ${path}`);
  }
  const updated = transcript + existing.slice(boundary);
  if (updated === existing) return;

  // Replace atomically so a failed refresh can't leave the notes half-written.
  const temp = `${path}.${randomUUID()}.tmp`;
  try {
    writeFileSync(temp, updated, { flag: "wx", mode: 0o600 });
    renameSync(temp, path);
  } finally {
    rmSync(temp, { force: true });
  }
}

export default function (pi: ExtensionAPI) {
  pi.on("session_start", refresh);
  pi.on("agent_end", refresh);
  pi.on("session_tree", refresh);
  pi.on("session_shutdown", refresh);
}
