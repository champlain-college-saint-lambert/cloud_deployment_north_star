import { useAuth } from "react-oidc-context";
import type { PublicConfig } from "../config";
import { beginSignIn, signOut, VerifiedUserManager } from "./oidc";

let session: { config: PublicConfig; manager: VerifiedUserManager } | undefined;

export function initializeSession(config: PublicConfig) {
  const manager = new VerifiedUserManager(config);
  manager.events.addAccessTokenExpired(() => manager.removeUser());
  session = { config, manager };
  return manager;
}

export function useSession() {
  const auth = useAuth();
  return {
    user:
      auth.isAuthenticated && auth.user?.expired === false ? auth.user : null,
    loading: auth.isLoading,
    error: auth.error,
  };
}

export async function login(path: string) {
  if (!session) throw new Error("OIDC is not initialized.");
  await beginSignIn(session.manager, session.config, path);
}

export async function logout() {
  if (!session) throw new Error("OIDC is not initialized.");
  await signOut(session.manager, session.config);
}
