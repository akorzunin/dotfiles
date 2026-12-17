import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Marked, type Token } from "@earendil-works/pi-tui";
import { sep } from "node:path";
import { pathToFileURL } from "node:url";

const markdownParser = new Marked();

function rewriteLinks(source: string, tokens: Token[], base: URL): string {
  let result = "";
  let offset = 0;
  for (const token of tokens) {
    // Marked strips prefixes/indentation in some nested blocks. Leave a block
    // alone if its tokens no longer match the source; full coverage needs source offsets.
    const start = source.indexOf(token.raw, offset);
    if (start === -1) return source;
    result += source.slice(offset, start);
    offset = start + token.raw.length;

    let text = token.raw;
    if (token.type === "link") {
      const label = `[${token.text}]`;
      if (text.startsWith(label) && token.href && !/^(?:[a-z][a-z\d+.-]*:|[/?#\\])/i.test(token.href)) {
        const url = new URL(token.href, base);
        if (url.protocol === "file:" && !url.host) {
          const title = token.title ? ` "${token.title.replace(/["\\]/g, "\\$&")}"` : "";
          text = `${label}(<${url.href}>${title})`;
        }
      }
    } else if (token.type === "list") {
      text = rewriteLinks(text, token.items, base);
    } else if (token.tokens) {
      text = rewriteLinks(text, token.tokens, base);
    }
    result += text;
  }
  return result + source.slice(offset);
}

export default function (pi: ExtensionAPI) {
  let cwd = process.cwd();
  pi.on("session_start", (_event, ctx) => { cwd = ctx.cwd; });
  pi.registerMarkdownTransformer((markdown, { isStreaming }) => {
    if (isStreaming || !markdown.includes("[")) return markdown;
    const base = pathToFileURL(cwd.endsWith(sep) ? cwd : cwd + sep);
    return rewriteLinks(markdown, markdownParser.lexer(markdown), base);
  }, { messageTypes: ["assistant"] });
}
