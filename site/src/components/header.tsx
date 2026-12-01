import { repositoryURL } from "../links.ts";

export const Header = () => (
  <header class="mx-auto flex max-w-5xl items-center justify-between px-6 py-6">
    <a
      href="#top"
      class="flex items-center gap-2 text-[15px] font-semibold tracking-tight text-white"
    >
      <img src="/icon.png" alt="" class="size-6" />
      Warren
    </a>
    <nav class="flex items-center gap-7 text-sm text-neutral-400">
      <a
        href="#features"
        class="hidden transition-colors hover:text-white sm:block"
      >
        Features
      </a>
      <a
        href="#download"
        class="hidden transition-colors hover:text-white sm:block"
      >
        Download
      </a>
      <a href={repositoryURL} class="transition-colors hover:text-white">
        GitHub
      </a>
    </nav>
  </header>
);
