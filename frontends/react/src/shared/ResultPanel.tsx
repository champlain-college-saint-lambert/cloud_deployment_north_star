import { describe, type ApiResult } from "../api/client";

export function ResultPanel({
  result,
  loading,
}: {
  result: ApiResult | null;
  loading: boolean;
}) {
  if (loading)
    return (
      <p className="pending" role="status">
        Sending request…
      </p>
    );
  if (!result) return null;
  return (
    <div className="result" aria-live="polite">
      <p>
        <strong data-status={result.status}>
          {result.status === null
            ? "No HTTP response"
            : `HTTP ${result.status}`}
        </strong>{" "}
        · {result.duration} ms · Bearer{" "}
        {result.attached ? "attached" : "omitted"}
      </p>
      <p>{describe(result)}</p>
      {result.status !== null && (
        <pre>{JSON.stringify(result.body, null, 2)}</pre>
      )}
    </div>
  );
}
