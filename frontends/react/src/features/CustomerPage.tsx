import { endpoints } from "../api/endpoints";
import { useResponse } from "../api/useApi";
import { ResultPanel } from "../shared/ResultPanel";

export function CustomerPage() {
  const customer = endpoints.customer;
  const publicMessage = endpoints.public;
  const customerResult = useResponse(customer);
  const publicResult = useResponse(publicMessage);
  return (
    <>
      <h1>Customer</h1>
      <div className="grid">
        <section className="card">
          <h2>Customer message</h2>
          <code>
            {customer.method} {customer.path}
          </code>
          <ResultPanel result={customerResult} loading={!customerResult} />
        </section>
        <section className="card">
          <h2>Public message</h2>
          <code>
            {publicMessage.method} {publicMessage.path}
          </code>
          <ResultPanel result={publicResult} loading={!publicResult} />
        </section>
      </div>
    </>
  );
}
