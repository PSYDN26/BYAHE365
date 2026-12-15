import {
  createContext,
  useContext,
  useState,
  useEffect,
  useCallback,
  ReactNode,
} from "react";

type RouterContextType = {
  path: string;
  navigate: (to: string, opts?: { replace?: boolean }) => void;
};

const RouterContext = createContext<RouterContextType>({
  path: "/",
  navigate: () => {},
});

export function Router({ children }: { children: ReactNode }) {
  const [path, setPath] = useState(() => window.location.pathname || "/");

  useEffect(() => {
    function onPop() {
      setPath(window.location.pathname || "/");
    }
    window.addEventListener("popstate", onPop);
    return () => window.removeEventListener("popstate", onPop);
  }, []);

  const navigate = useCallback(
    (to: string, opts?: { replace?: boolean }) => {
      if (opts?.replace) {
        window.history.replaceState(null, "", to);
      } else {
        window.history.pushState(null, "", to);
      }
      setPath(to);
    },
    []
  );

  return (
    <RouterContext.Provider value={{ path, navigate }}>
      {children}
    </RouterContext.Provider>
  );
}

export function useRouter() {
  return useContext(RouterContext);
}

export function useNavigate() {
  return useContext(RouterContext).navigate;
}

export function useLocation() {
  return { pathname: useContext(RouterContext).path };
}

export function Link({
  to,
  children,
  style,
  className,
}: {
  to: string;
  children: ReactNode;
  style?: React.CSSProperties;
  className?: string;
}) {
  const { navigate } = useContext(RouterContext);
  return (
    <a
      href={to}
      style={style}
      className={className}
      onClick={(e) => {
        e.preventDefault();
        navigate(to);
      }}
    >
      {children}
    </a>
  );
}

type RouteProps = {
  path: string;
  element: ReactNode;
};

export function Routes({ children }: { children: ReactNode }) {
  return <>{children}</>;
}

export function Route(_props: RouteProps) {
  return null;
}

export function useRoutes(
  routes: Array<{ path: string; element: ReactNode }>
): ReactNode {
  const { path } = useContext(RouterContext);

  for (const route of routes) {
    if (route.path === path || (route.path === "/" && path === "")) {
      return route.element;
    }
  }

  // Prefix matching for routes ending in /*
  for (const route of routes) {
    if (route.path.endsWith("/*")) {
      const prefix = route.path.slice(0, -2);
      if (path.startsWith(prefix + "/") || path === prefix) {
        return route.element;
      }
    }
  }

  // Wildcard fallback
  const fallback = routes.find((r) => r.path === "*");
  return fallback ? fallback.element : null;
}

export function usePathParam(prefix: string): string {
  const { path } = useContext(RouterContext);
  return path.slice(prefix.length).replace(/^\//, "").split("/")[0];
}

export function Navigate({ to, replace }: { to: string; replace?: boolean }) {
  const { navigate } = useContext(RouterContext);
  useEffect(() => {
    navigate(to, { replace });
  }, []);
  return null;
}
