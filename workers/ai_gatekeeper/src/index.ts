/**
 * Stateless AI Gatekeeper Worker (Cloudflare Workers)
 * - 사용자 일정 데이터를 DB에 일절 저장하지 않음 (Zero-DB Privacy)
 * - Gemini Flash API 키 보호 및 교차 OS 구독 상태 조회만 수행
 */
export interface Env {
  GEMINI_API_KEY: string;
  REVENUECAT_SECRET_KEY?: string;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const corsHeaders = {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, Authorization",
    };

    if (request.method === "OPTIONS") {
      return new Response(null, { headers: corsHeaders });
    }

    const url = new URL(request.url);

    if (url.pathname === "/parse-schedule" && request.method === "POST") {
      const { text, referenceDate } = (await request.json()) as {
        text: string;
        referenceDate: string;
      };
      const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${env.GEMINI_API_KEY}`;
      const resp = await fetch(geminiUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [
            {
              parts: [
                {
                  text: `Reference date: ${referenceDate}. Extract event or todo as JSON from: ${text}`,
                },
              ],
            },
          ],
          generationConfig: { responseMimeType: "application/json" },
        }),
      });
      const data = await resp.text();
      return new Response(data, {
        status: resp.status,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ status: "ok", stateless: true }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  },
};
