// Dev server for scripts/dev/measure_admin_density.py: admin UI from this checkout,
// API and login served by an already running local backend (default http://127.0.0.1:8080).
// Run from admin-ui/:  npx vite --config ../scripts/dev/admin-density.vite.config.mjs
import base from "../../admin-ui/vite.config.ts";

const backend = process.env.INDOORO_BACKEND_URL ?? "http://127.0.0.1:8080";
const proxy = {
  target: backend,
  changeOrigin: true,
  configure: (server) => server.on("proxyReq", (req) => { if (req.getHeader("origin")) req.setHeader("origin", backend); })
};

export default {
  ...base,
  root: new URL("../../admin-ui", import.meta.url).pathname,
  server: { host: "127.0.0.1", port: 5181, strictPort: true, proxy: { "/api": proxy, "/admin/logout": proxy } }
};
