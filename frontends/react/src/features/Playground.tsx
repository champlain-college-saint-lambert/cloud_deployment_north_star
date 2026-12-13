import { useEffect, useRef, useState } from "react";
import { apiRequest, type ApiResult } from "../api/client";
import { endpoints, type Endpoint } from "../api/endpoints";
import { bearer } from "../auth/token";
import { useSession } from "../auth/session";
import { ResultPanel } from "../shared/ResultPanel";

export function RequestCard({
  endpoint,
  omit,
}: {
  endpoint: Endpoint;
  omit: boolean;
}) {
  const { user, loading } = useSession();
  const [result, setResult] = useState<ApiResult | null>(null);
  const [pending, setPending] = useState(false);
  const running = useRef<AbortController | null>(null);
  const accessToken = () => (endpoint.auth && !omit ? bearer(user) : undefined);
  useEffect(() => () => running.current?.abort(), []);

  async function execute() {
    if (running.current) return;
    const request = new AbortController();
    running.current = request;
    setPending(true);
    try {
      const response = await apiRequest(
        endpoint,
        accessToken(),
        request.signal,
      );
      if (!request.signal.aborted) setResult(response);
    } catch (error) {
      if (!request.signal.aborted) throw error;
    } finally {
      running.current = null;
      if (!request.signal.aborted) setPending(false);
    }
  }

  return (
    <article className="card">
      <h2>{endpoint.title}</h2>
      <code>
        {endpoint.method} {endpoint.path}
      </code>
      <p>
        {endpoint.permission ? (
          <>
            Requires <code>{endpoint.permission}</code>
          </>
        ) : endpoint.auth ? (
          "Requires a signed-in user"
        ) : (
          "Anonymous endpoint"
        )}
      </p>
      <p>Bearer token will be {accessToken() ? "attached" : "omitted"}.</p>
      <div className="actions">
        <button
          type="button"
          disabled={pending || (loading && endpoint.auth)}
          onClick={() => void execute()}
        >
          Execute request
        </button>
      </div>
      <ResultPanel result={result} loading={pending} />
    </article>
  );
}

export function Playground() {
  const { user } = useSession();
  const [omit, setOmit] = useState(false);
  return (
    <>
      <h1>API Playground</h1>
      <p>
        Execute real REST requests. The server checks credentials and
        permissions, even when you reach an endpoint outside its page.
      </p>
      {user && (
        <label>
          <input
            type="checkbox"
            checked={omit}
            onChange={(event) => setOmit(event.target.checked)}
          />{" "}
          Send requests without the bearer token
        </label>
      )}
      <div className="grid">
        {Object.values(endpoints).map((endpoint) => (
          <RequestCard key={endpoint.path} endpoint={endpoint} omit={omit} />
        ))}
      </div>
    </>
  );
}
