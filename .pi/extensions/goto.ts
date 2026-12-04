import { writeFileSync } from "node:fs";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

/**
 * Signal the shell wrapper after the initial agent turn has settled. The
 * wrapper captures Pi's still-rendered TUI, then sends Ctrl-D so Pi exits.
 */
export default function (pi: ExtensionAPI) {
  pi.on("agent_settled", () => {
    const settledFile = process.env.GOTO_SETTLED_FILE;
    if (settledFile) writeFileSync(settledFile, `${Date.now()}\n`);
  });
}
