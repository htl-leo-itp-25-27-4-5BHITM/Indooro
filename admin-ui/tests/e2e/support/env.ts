/** Ports and run id of the e2e environment. Defaults are overridable so parallel checkouts do not collide. */
export interface E2eEnv {
  backendUrl: string;
  idpUrl: string;
  runId: string;
}

const runIdFallback = Date.now().toString(36);

export function readEnv(source: NodeJS.ProcessEnv = process.env): E2eEnv {
  return {
    backendUrl: `http://127.0.0.1:${source.E2E_BACKEND_PORT ?? "8089"}`,
    idpUrl: `http://127.0.0.1:${source.E2E_IDP_PORT ?? "4190"}`,
    runId: source.E2E_RUN_ID ?? runIdFallback
  };
}

export const env: E2eEnv = readEnv();
