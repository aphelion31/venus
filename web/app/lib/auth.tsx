import { createContext, useCallback, useContext, useEffect, useState } from "react";
import { apiFetch, getToken, setToken } from "./api";

export interface AuthUser {
  id: string;
  username: string;
  role: string;
  isAdmin: boolean;
  hasDefaultPassword?: boolean;
  authType?: string;
}

export interface LoginResult {
  requiresTwoFactor?: boolean;
  tempToken?: string;
  token?: string;
  user?: AuthUser;
}

interface AuthContextValue {
  user: AuthUser | null;
  loading: boolean;
  refresh: () => Promise<void>;
  login: (username: string, password: string) => Promise<LoginResult>;
  verifyTwoFactor: (tempToken: string, code: string) => Promise<void>;
  logout: () => void;
}

const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<AuthUser | null>(null);
  const [loading, setLoading] = useState(true);

  const refresh = useCallback(async () => {
    const token = getToken();
    if (!token) {
      setUser(null);
      setLoading(false);
      return;
    }
    try {
      const me = await apiFetch<AuthUser>("/api/auth/verify", { method: "POST" });
      setUser(me);
    } catch {
      setToken(null);
      setUser(null);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const login = useCallback(async (username: string, password: string) => {
    const res = await apiFetch<LoginResult>("/api/auth/login", {
      method: "POST",
      body: { username, password },
    });
    if (res.token) {
      setToken(res.token);
      if (res.user) {
        setUser(res.user);
      } else {
        await refresh();
      }
    }
    return res;
  }, [refresh]);

  const verifyTwoFactor = useCallback(
    async (tempToken: string, code: string) => {
      const res = await apiFetch<{ token: string; user: AuthUser }>("/api/2fa/verify", {
        method: "POST",
        body: { tempToken, code },
      });
      setToken(res.token);
      setUser(res.user);
    },
    [],
  );

  const logout = useCallback(() => {
    void apiFetch("/api/auth/logout", { method: "POST" }).catch(() => {});
    setToken(null);
    setUser(null);
    window.location.assign("/login");
  }, []);

  return (
    <AuthContext.Provider value={{ user, loading, refresh, login, verifyTwoFactor, logout }}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth must be used inside AuthProvider");
  return ctx;
}
