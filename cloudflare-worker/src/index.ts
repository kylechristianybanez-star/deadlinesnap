export interface Env {
  ZERO_COST_MODE?: string;
  ADULT_ADMIN_VERIFIED?: string;
  GROQ_API_KEY?: string;
  GEMINI_API_KEY?: string;
}

const ALLOWED_FREE = new Set(["gemini", "groq", "openrouter", "huggingface", "mistral"]);

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method !== "POST") {
      return Response.json({ error: "Method not allowed" }, { status: 405 });
    }
    if ((env.ADULT_ADMIN_VERIFIED ?? "false") !== "true") {
      return Response.json(
        { error: "Cloud AI providers disabled until adult-admin verification." },
        { status: 403 },
      );
    }

    let body: { provider?: string; sourceText?: string };
    try {
      body = await request.json();
    } catch {
      return Response.json({ error: "Invalid JSON" }, { status: 400 });
    }

    const provider = body.provider ?? "";
    const zeroCost = (env.ZERO_COST_MODE ?? "true") === "true";
    if (zeroCost && !ALLOWED_FREE.has(provider)) {
      return Response.json({ error: "Blocked by Zero-Cost Mode allowlist." }, { status: 403 });
    }
    if (!body.sourceText || body.sourceText.length > 12000) {
      return Response.json({ error: "Invalid sourceText length." }, { status: 400 });
    }

    return Response.json(
      { error: "Configure provider secret in Cloudflare Workers before enabling live route." },
      { status: 403 },
    );
  },
};
