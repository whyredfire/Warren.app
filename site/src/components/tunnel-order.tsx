import { For } from "solid-js";

const tunnels = [
  { name: "Office", allowedIPs: "10.0.0.0/8", carries: "Your office network" },
  {
    name: "Home",
    allowedIPs: "192.168.50.0/24",
    carries: "Your home network",
  },
  { name: "Travel", allowedIPs: "0.0.0.0/0", carries: "Everything else" },
];

export const TunnelOrder = () => (
  <ol class="w-full max-w-sm divide-y divide-white/10 rounded-xl border border-white/15 bg-neutral-900/70 text-sm shadow-2xl backdrop-blur-xl">
    <For each={tunnels}>
      {(tunnel, index) => (
        <li class="flex items-center gap-3 px-4 py-3">
          <span class="w-4 text-white/40 tabular-nums">{index() + 1}</span>
          <span class="size-2 rounded-full bg-emerald-400" />
          <div class="min-w-0 flex-1">
            <p class="font-medium text-white">{tunnel.name}</p>
            <p class="font-mono text-xs text-white/50">{tunnel.allowedIPs}</p>
          </div>
          <span class="text-right text-white/70">{tunnel.carries}</span>
        </li>
      )}
    </For>
  </ol>
);
