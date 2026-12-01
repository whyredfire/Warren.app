import { downloadURL, quarantineCommand } from "../links.ts";
import { CopyCommand } from "./copy-command.tsx";

export const Download = () => (
  <section id="download" class="mx-auto max-w-5xl scroll-mt-8 px-6 py-32">
    <div class="max-w-2xl">
      <h2 class="text-3xl font-semibold tracking-[-0.02em] text-white sm:text-4xl">
        Not using Homebrew?
      </h2>
      <p class="mt-5 leading-relaxed text-pretty text-neutral-400">
        <a
          href={downloadURL}
          class="text-neutral-200 underline decoration-neutral-600 underline-offset-4 transition-colors hover:text-white"
        >
          Download Warren
        </a>
        , unzip it and move it to Applications. It isn't notarized yet, so allow
        it once in System Settings › Privacy &amp; Security, or run:
      </p>
      <CopyCommand commands={[quarantineCommand]} class="mt-5" />
    </div>
  </section>
);
