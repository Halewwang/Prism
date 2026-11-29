import { handleRequest } from "./app.ts";
import { D1LicenseStorage } from "./storage.ts";
import type { WorkerEnv } from "./types.ts";

export default {
  async fetch(request: Request, env: WorkerEnv): Promise<Response> {
    if (!env.DB) {
      return new Response(
        JSON.stringify({ error: "server_misconfigured", message: "D1 binding DB is missing." }),
        { status: 500, headers: { "content-type": "application/json; charset=utf-8" } }
      );
    }
    const storage = new D1LicenseStorage(env.DB);
    return handleRequest(request, env, storage);
  },
};
