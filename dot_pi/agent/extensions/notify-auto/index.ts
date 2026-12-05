import { execFile } from "node:child_process";
import { createRequire } from "node:module";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import notify from "@pi-unipi/notify";
import { automaticOnly } from "./policy.ts";

function enableKittyNotifications() {
  if (process.platform !== "linux" || !process.stdout.isTTY ||
      !process.env.KITTY_WINDOW_ID || process.env.TERM !== "xterm-kitty") return;

  // Upstream has no native transport hook. Replace only its notifier, keeping its event routing.
  const require = createRequire(import.meta.url);
  const notifier = createRequire(require.resolve("@pi-unipi/notify"))("node-notifier");
  if (Object.hasOwn(notifier, "notify")) return; // Already installed by a previous /reload.
  const fallback = notifier.notify;
  Object.defineProperty(notifier, "notify", {
    value(options: { title: string; message: string }, done: (error: Error | null) => void) {
      return execFile("kitten", [
        "notify", "--only-print-escape-code", "--app-name", "pi-agent",
        "--expire-after", "10s", "--", options.title, options.message,
      ], (error, sequence) => {
        if (error || !sequence) { fallback.call(notifier, options, done); return; }
        // Kitty ties the Dunst action to the pane that receives the OSC 99 sequence.
        process.stdout.write(sequence, (writeError) => done(writeError ?? null));
      });
    },
  });
}

export default function (pi: ExtensionAPI) {
  enableKittyNotifications();
  notify(automaticOnly(pi));
}
