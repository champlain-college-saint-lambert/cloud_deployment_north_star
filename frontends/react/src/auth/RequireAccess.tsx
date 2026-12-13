import { useState, type ReactNode } from "react";
import { useLocation } from "react-router";
import type { Permission } from "./permissions";
import { login } from "./session";
import { useAuth } from "react-oidc-context";
import { can } from "./token";

export function RequireAccess({
  permission,
  children,
}: {
  permission?: Permission;
  children: ReactNode;
}) {
  const { user, isLoading, isAuthenticated } = useAuth();
  const location = useLocation();
  const [error, setError] = useState(false);
  const [working, setWorking] = useState(false);
  if (isLoading) return <p role="status">Restoring session…</p>;
  if (!isAuthenticated || user?.expired !== false)
    return (
      <>
        <h1>Sign in required</h1>
        <p>Sign in to continue to this page.</p>
        <button
          disabled={working}
          onClick={() => {
            setWorking(true);
            setError(false);
            void login(
              location.pathname + location.search + location.hash,
            ).catch(() => {
              setError(true);
              setWorking(false);
            });
          }}
        >
          Log in
        </button>
        {error && <p role="alert">Sign-in could not start. Try again.</p>}
      </>
    );
  if (permission && !can(user, permission)) {
    return (
      <>
        <h1>403 · Access denied</h1>
        <p>
          This page requires <code>{permission}</code>.
        </p>
      </>
    );
  }
  return children;
}
