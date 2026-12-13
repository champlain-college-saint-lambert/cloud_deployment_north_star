import { backendInfo } from "../api/client";
import { infoEndpoint } from "../api/endpoints";
import { useResponse } from "../api/useApi";
import { useSession } from "../auth/session";

export function Home({ issuer }: { issuer: string }) {
  const { user, loading } = useSession();
  const response = useResponse(homeInfo);
  const info = response && backendInfo(response);
  return (
    <>
      <div className="home">
        <div className="home-intro">
          <h1>OIDC Reference</h1>
          <p>
            Explore OAuth 2.0, OpenID Connect, PKCE, and single sign-on. Use the
            API Playground to see which requests the resource server allows.
          </p>
        </div>
        <dl>
          <div>
            <dt>Frontend</dt>
            <dd>React</dd>
          </div>
          <div>
            <dt>Backend</dt>
            <dd>
              {info?.framework ??
                (response ? "Backend unavailable" : "Loading…")}
            </dd>
          </div>
          <div>
            <dt>Identity provider</dt>
            <dd>{issuer}</dd>
          </div>
          <div>
            <dt>Authentication</dt>
            <dd>
              {loading
                ? "Restoring session…"
                : user
                  ? "Signed in"
                  : "Signed out"}
            </dd>
          </div>
        </dl>
      </div>
      {info && info.provider !== issuer && (
        <p role="alert">Frontend and backend provider configurations differ.</p>
      )}
    </>
  );
}

const homeInfo = { ...infoEndpoint, title: "Backend information" };
