import { For } from "solid-js";

const features = [
  {
    title: "Several tunnels at once",
    text: "Turn on as many as you like. Your tunnel list is their priority: a tunnel higher up wins the traffic and the DNS where they overlap, and the next one takes over when it stops.",
  },
  {
    title: "On by network",
    text: "Have a tunnel turn itself on over Ethernet, on any Wi-Fi network, only on the ones you name, or on all but those.",
  },
  {
    title: "Split DNS",
    text: "Send only a tunnel's own domains to its DNS servers, and everything else to your usual ones.",
  },
  {
    title: "Hosts for each tunnel",
    text: "Give a tunnel its own table of names and addresses. While it's on, Warren answers for them itself, before any DNS server.",
  },
  {
    title: "Your configs, as they are",
    text: "Import .conf files or a zip of them, edit them with highlighting, and export them all back to a zip.",
  },
  {
    title: "Out of the way",
    text: "It lives in the menu bar and can start at login, turning back on the tunnels that were on.",
  },
  {
    title: "Asks once",
    text: "A small helper runs the tunnels as an administrator, so Warren asks for your password the first time only. Tunnels stop when you quit.",
  },
  {
    title: "Keeps itself current",
    text: "Signed updates, checked automatically or when you ask.",
  },
  {
    title: "Open source",
    text: "Built on the official WireGuard app and wireguard-go, with network code from Tailscale. MIT licensed.",
  },
];

export const Features = () => (
  <section id="features" class="mx-auto max-w-5xl scroll-mt-8 px-6 pt-32">
    <h2 class="text-3xl font-semibold tracking-[-0.02em] text-white sm:text-4xl">
      What it does.
    </h2>
    <dl class="mt-12 grid gap-x-12 sm:grid-cols-2 lg:grid-cols-3">
      <For each={features}>
        {(feature) => (
          <div class="border-t border-white/10 py-6">
            <dt class="font-medium text-white">{feature.title}</dt>
            <dd class="mt-2 leading-relaxed text-neutral-400">
              {feature.text}
            </dd>
          </div>
        )}
      </For>
    </dl>
  </section>
);
