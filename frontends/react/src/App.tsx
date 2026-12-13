import { Component, useEffect, useState, type ReactNode } from "react";
import { NavLink, Route, Routes, useLocation, useNavigate } from "react-router";
import { Permission } from "./auth/permissions";
import { navigation } from "./navigation";
import { can } from "./auth/token";
import { RequireAccess } from "./auth/RequireAccess";
import { login, logout, useSession } from "./auth/session";
import { useAuth } from "react-oidc-context";
import { returnPath } from "./auth/oidc";
import { Home } from "./features/Home";
import { PublicPage } from "./features/PublicPage";
import { ProtectedPage } from "./features/ProtectedPage";
import { CustomerPage } from "./features/CustomerPage";
import { AdminPage } from "./features/AdminPage";
import { Playground } from "./features/Playground";
import { Profile } from "./features/Profile";
import { observeTheme, setTheme } from "./theme";

function Header() {
  const { user, loading, error: sessionError } = useSession();
  const location = useLocation();
  const [pending, setPending] = useState(false);
  const [error, setError] = useState("");
  const [darkMode, setDarkMode] = useState(false);
  useEffect(() => observeTheme(setDarkMode), []);
  const path = location.pathname + location.search + location.hash;
  async function run(action: () => Promise<void>) {
    setPending(true);
    setError("");
    try {
      await action();
    } catch {
      setError(
        "The sign-in or sign-out request could not be completed. Try again.",
      );
    } finally {
      setPending(false);
    }
  }
  return (
    <header>
      <div>
        <div className="brand">
          <span className="brand-mark" aria-hidden="true" />
          <span>React</span>
        </div>
        <nav aria-label="Main navigation">
          {navigation
            .filter(([, , requirement]) =>
              requirement === true
                ? !!user
                : !requirement || can(user, requirement),
            )
            .map(([path, label]) => (
              <NavLink key={path} to={path} end>
                {label}
              </NavLink>
            ))}
        </nav>
        <div className="actions">
          <button
            type="button"
            className="theme-toggle"
            aria-pressed={darkMode}
            onClick={() => {
              setTheme(!darkMode);
              setDarkMode(!darkMode);
            }}
          >
            Dark mode
          </button>
          <span role="status">
            {loading ? "Restoring session…" : user ? "Signed in" : "Signed out"}
          </span>
          {user ? (
            <button disabled={pending} onClick={() => void run(logout)}>
              Log out
            </button>
          ) : (
            <>
              <button
                disabled={pending || loading}
                onClick={() => void run(() => login(path))}
              >
                Log in
              </button>
            </>
          )}
        </div>
        {error && <p role="alert">{error}</p>}
        {!error &&
          sessionError &&
          !user &&
          location.pathname !== "/callback" && (
            <p role="alert">
              The session could not be restored. Log in to continue.
            </p>
          )}
      </div>
    </header>
  );
}

function Callback() {
  const { error, isLoading: loading, user } = useAuth();
  const navigate = useNavigate();
  useEffect(() => {
    if (loading) return;
    if (user) void navigate(returnPath(user.state), { replace: true });
    else history.replaceState(history.state, "", "/callback");
  }, [loading, navigate, user]);
  if (loading || user) return <p role="status">Completing sign-in…</p>;
  return (
    <>
      <h1>Authentication error</h1>
      <p role="alert">
        {error
          ? "Sign-in could not be completed. Start a new sign-in and try again."
          : "The sign-in callback has no active request."}
      </p>
    </>
  );
}

class PageBoundary extends Component<
  { children: ReactNode },
  { failed: boolean }
> {
  state = { failed: false };
  static getDerivedStateFromError() {
    return { failed: true };
  }
  render() {
    return this.state.failed ? (
      <>
        <h1>Unexpected application error</h1>
        <p>Reload the application to try again.</p>
      </>
    ) : (
      this.props.children
    );
  }
}

export function App({ issuer }: { issuer: string }) {
  const location = useLocation();
  return (
    <>
      <a className="skip" href="#main">
        Skip to content
      </a>
      <Header />
      <main id="main" tabIndex={-1}>
        <PageBoundary key={location.pathname}>
          <Routes>
            <Route index element={<Home issuer={issuer} />} />
            <Route path="public" element={<PublicPage />} />
            <Route
              path="protected"
              element={
                <RequireAccess>
                  <ProtectedPage />
                </RequireAccess>
              }
            />
            {/* UI guards complement backend authorization. See docs/adapting-identity-providers.md. */}
            <Route
              path="customer"
              element={
                <RequireAccess permission={Permission.READ_CUSTOMER}>
                  <CustomerPage />
                </RequireAccess>
              }
            />
            <Route
              path="admin"
              element={
                <RequireAccess permission={Permission.READ_ADMIN_MESSAGES}>
                  <AdminPage />
                </RequireAccess>
              }
            />
            <Route
              path="profile"
              element={
                <RequireAccess>
                  <Profile />
                </RequireAccess>
              }
            />
            <Route path="playground" element={<Playground />} />
            <Route path="callback" element={<Callback />} />
            <Route path="*" element={<h1>404 · Page not found</h1>} />
          </Routes>
        </PageBoundary>
      </main>
    </>
  );
}
