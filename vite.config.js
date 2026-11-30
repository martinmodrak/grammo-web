import { defineConfig } from "vite";
import elm from "vite-plugin-elm";

export default defineConfig({
  // Emit relative asset URLs, so the build works from any sub-path, such as a
  // GitHub Pages project site at https://<user>.github.io/<repo>/.
  base: "./",
  plugins: [elm()],
  server: {
    // Listen on all interfaces so the host can reach the dev server in Docker.
    host: "0.0.0.0",
    port: 5173,
    // Fail rather than silently move to another port the host can't reach.
    strictPort: true,
  },
});
