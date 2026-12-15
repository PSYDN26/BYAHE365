import { createContext, useContext, useState, useEffect, ReactNode } from "react";
import { ByaheUser, getToken, setToken, clearToken, isAuthenticated, decodeToken } from "./auth";
import { getMe, refreshToken, logout as apiLogout } from "./api";
import { useNavigate } from "./router";

const PERSONA_KEY = "byahe_persona";

interface AuthContextType {
  user: ByaheUser | null;
  loading: boolean;
  activePersona: string;
  setActivePersona: (role: string) => void;
  login: (token: string, user: ByaheUser) => void;
  logout: () => Promise<void>;
  refresh: () => Promise<void>;
}

const AuthContext = createContext<AuthContextType>({
  user: null,
  loading: true,
  activePersona: "customer",
  setActivePersona: () => {},
  login: () => {},
  logout: async () => {},
  refresh: async () => {},
});

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<ByaheUser | null>(null);
  const [loading, setLoading] = useState(true);
  const [activePersona, setActivePersonaState] = useState<string>(
    () => localStorage.getItem(PERSONA_KEY) || "customer"
  );
  const navigate = useNavigate();

  useEffect(() => {
    function onUnauthorized(e: Event) {
      const detail = (e as CustomEvent<{ sessionInvalid: boolean }>).detail;
      setUser(null);
      setActivePersonaState("customer");
      localStorage.removeItem(PERSONA_KEY);
      navigate(detail.sessionInvalid ? "/login?reason=session" : "/login", { replace: true });
    }
    window.addEventListener("byahe:unauthorized", onUnauthorized);
    return () => window.removeEventListener("byahe:unauthorized", onUnauthorized);
  }, [navigate]);

  useEffect(() => {
    if (isAuthenticated()) {
      getMe()
        .then(async (u) => {
          setUser(u);
          // Ensure stored persona is still a role the user actually has
          const stored = localStorage.getItem(PERSONA_KEY) || "customer";
          if (!u.roles.includes(stored)) {
            const fallback = u.roles[0] || "customer";
            setActivePersonaState(fallback);
            localStorage.setItem(PERSONA_KEY, fallback);
          }
          // Refresh JWT if roles in token are stale (e.g. new role assigned after login)
          const jwtPayload = decodeToken();
          const jwtRoles: string[] = jwtPayload?.roles ?? [];
          const hasNewRole = u.roles.some((r) => !jwtRoles.includes(r));
          if (hasNewRole) {
            try {
              const res = await refreshToken();
              setToken(res.token);
            } catch {
              // Non-fatal — carry on with existing token
            }
          }
        })
        .catch(() => {
          clearToken();
          setUser(null);
        })
        .finally(() => setLoading(false));
    } else {
      setLoading(false);
    }
  }, []);

  function setActivePersona(role: string) {
    setActivePersonaState(role);
    localStorage.setItem(PERSONA_KEY, role);
  }

  function handleLogin(token: string, userData: ByaheUser) {
    setToken(token);
    setUser(userData);
    // Default persona to customer on login
    const persona = userData.roles.includes(activePersona) ? activePersona : userData.roles[0] || "customer";
    setActivePersona(persona);
  }

  async function handleLogout() {
    await apiLogout();
    localStorage.removeItem(PERSONA_KEY);
    setUser(null);
    setActivePersonaState("customer");
  }

  async function refresh() {
    if (!getToken()) return;
    try {
      const data = await getMe();
      setUser(data);
    } catch {
      clearToken();
      setUser(null);
    }
  }

  return (
    <AuthContext.Provider value={{ user, loading, activePersona, setActivePersona, login: handleLogin, logout: handleLogout, refresh }}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  return useContext(AuthContext);
}
