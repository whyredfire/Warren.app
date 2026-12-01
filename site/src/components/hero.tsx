import { brewCommands } from "../links.ts";
import { CopyCommand } from "./copy-command.tsx";
import { TunnelOrder } from "./tunnel-order.tsx";

const Desktop = () => (
  <div class="relative mt-16 overflow-hidden rounded-2xl border border-white/10 sm:mt-20 sm:rounded-3xl">
    <div
      aria-hidden="true"
      class="absolute inset-0"
      style={{
        background:
          "radial-gradient(120% 90% at 15% 0%, #c2652a 0%, transparent 55%), radial-gradient(90% 80% at 100% 100%, #7a2f14 0%, transparent 60%), linear-gradient(160deg, #3a1d10 0%, #24130b 55%, #120a06 100%)",
      }}
    />
    <div class="relative flex flex-col items-center gap-10 px-4 py-10 sm:flex-row sm:justify-between sm:px-16 sm:py-14">
      <div class="flex max-w-xs flex-col items-center text-center sm:items-start sm:text-left">
        <p class="text-lg font-medium text-white">All on at once.</p>
        <p class="mt-2 leading-relaxed text-white/70">
          Your tunnel list is their order. Where tunnels cover the same
          addresses, the one higher up wins, so a tunnel for everything can stay
          on below the ones for your networks.
        </p>
      </div>
      <TunnelOrder />
    </div>
  </div>
);

export const Hero = () => (
  <section id="top" class="mx-auto max-w-5xl px-6 pt-16 sm:pt-24">
    <div class="mx-auto flex max-w-2xl flex-col items-center text-center">
      <img
        src="/icon.png"
        alt=""
        width={112}
        height={112}
        class="size-24 sm:size-28"
      />
      <h1 class="mt-8 text-4xl font-semibold tracking-[-0.03em] text-balance text-white sm:text-6xl">
        Your tunnels, in the menu bar.
      </h1>
      <p class="mt-5 max-w-xl text-lg leading-relaxed text-pretty text-neutral-400">
        A WireGuard client for macOS. Run several tunnels at once, turn them on
        by network, and give each its own DNS.
      </p>
      <CopyCommand
        commands={brewCommands}
        class="mt-10 w-full max-w-xl text-left"
      />
      <p class="mt-4 text-sm text-neutral-500">
        or{" "}
        <a
          href="#download"
          class="text-neutral-300 underline decoration-neutral-600 underline-offset-4 transition-colors hover:text-white"
        >
          download the app
        </a>{" "}
        · Apple silicon, macOS 26 or later
      </p>
    </div>
    <Desktop />
  </section>
);
