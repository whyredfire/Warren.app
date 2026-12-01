import { createSignal, For, Show } from "solid-js";

const CheckIcon = () => (
  <svg
    viewBox="0 0 24 24"
    class="size-4 text-emerald-400"
    fill="none"
    stroke="currentColor"
    stroke-width="2"
    stroke-linecap="round"
    stroke-linejoin="round"
    aria-hidden="true"
  >
    <path d="M20 6 9 17l-5-5" />
  </svg>
);

const CopyIcon = () => (
  <svg
    viewBox="0 0 24 24"
    class="size-4"
    fill="none"
    stroke="currentColor"
    stroke-width="2"
    stroke-linecap="round"
    stroke-linejoin="round"
    aria-hidden="true"
  >
    <rect width="14" height="14" x="8" y="8" rx="2" ry="2" />
    <path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2" />
  </svg>
);

interface CopyCommandProps {
  commands: readonly string[];
  class?: string;
}

/** Terminal commands with a copy button; the `$` prompts are shown but not copied. */
export const CopyCommand = (props: CopyCommandProps) => {
  const [copied, setCopied] = createSignal(false);

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(props.commands.join("\n"));
    } catch {
      return;
    }

    setCopied(true);

    setTimeout(() => setCopied(false), 1500);
  };

  return (
    <div
      class={[
        "flex items-center gap-2 rounded-xl border border-white/10 bg-black/40 py-2 pr-2 pl-3 font-mono text-xs text-white/75",
        props.class,
      ]}
    >
      <code class="min-w-0 flex-1 [scrollbar-width:none] overflow-x-auto whitespace-pre [&::-webkit-scrollbar]:hidden">
        <For each={props.commands}>
          {(command) => (
            <span class="block">
              <span aria-hidden="true" class="text-white/30 select-none">
                {"$ "}
              </span>
              {command}
            </span>
          )}
        </For>
      </code>
      <button
        type="button"
        onClick={copy}
        aria-label={copied() ? "Copied" : "Copy commands"}
        class="self-start rounded-lg p-1.5 text-white/60 transition hover:bg-white/10 hover:text-white"
      >
        <Show when={copied()} fallback={<CopyIcon />}>
          <CheckIcon />
        </Show>
      </button>
    </div>
  );
};
