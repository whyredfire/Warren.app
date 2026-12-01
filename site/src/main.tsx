import { render } from "@solidjs/web";

import { App } from "./app.tsx";

import "./index.css";

const root = document.querySelector("#root");

if (!root) {
  throw new Error("index.html has no #root element");
}

render(() => <App />, root);
