import { Download } from "./components/download.tsx";
import { Features } from "./components/features.tsx";
import { Footer } from "./components/footer.tsx";
import { Header } from "./components/header.tsx";
import { Hero } from "./components/hero.tsx";

export const App = () => (
  <>
    <Header />
    <main>
      <Hero />
      <Features />
      <Download />
    </main>
    <Footer />
  </>
);
