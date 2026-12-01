import recommended from "@interfere/landmines/configs/recommended.json" with { type: "json" };
import restriction from "@interfere/landmines/configs/restriction.json" with { type: "json" };
import style from "@interfere/landmines/configs/style.json" with { type: "json" };
import { defineConfig } from "oxlint";
import antiSlop from "ultracite/oxlint/anti-slop";
import core from "ultracite/oxlint/core";
import solid from "ultracite/oxlint/solid";

export default defineConfig({
  env: core.env,
  extends: [core, solid, antiSlop, recommended, restriction, style],
  ignorePatterns: core.ignorePatterns,
  jsPlugins: recommended.jsPlugins,
  rules: {
    "landmines/no-comments": ["error", { allow: ["WARNING", "SAFETY"] }],
  },
});
