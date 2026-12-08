import "../../design-tokens/dist/pilot-showcase.css";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { App } from "./App";
import "./styles/index.css";

// The page follows the OS appearance. Drop a manual choice saved by the
// earlier theme selector, otherwise it would stick with no way to undo it.
try { localStorage.removeItem("indooro-theme"); } catch { /* Storage can be blocked. */ }

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <App />
  </StrictMode>
);
