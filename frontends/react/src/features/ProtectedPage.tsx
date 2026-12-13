import { endpoints } from "../api/endpoints";
import { useResponse } from "../api/useApi";
import { ResultPanel } from "../shared/ResultPanel";

export function ProtectedPage() {
  const endpoint = endpoints.protected;
  const result = useResponse(endpoint);
  return (
    <>
      <h1>{endpoint.title}</h1>
      <code>
        {endpoint.method} {endpoint.path}
      </code>
      <ResultPanel result={result} loading={!result} />
    </>
  );
}
